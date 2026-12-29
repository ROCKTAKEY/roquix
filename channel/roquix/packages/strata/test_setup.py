import importlib.util
import io
import json
import os
import sys
import shutil
import subprocess
import tempfile
import unittest
from contextlib import redirect_stderr
from pathlib import Path
from unittest.mock import patch

SOURCE = Path(os.environ['STRATA_SOURCE_DIR'])


class SetupTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.package = self.root / "store/strata"
        for name in ("engine", "serve", "tools", "data", "third_party/strata-gguf-py", "strata_cli"):
            (self.package / name).mkdir(parents=True)
        (self.package / "engine/strata").touch()
        (self.package / "engine/BUILD.json").write_text(
            json.dumps({"backend": "hip", "archs": ["gfx1101"],
                        "lib_dirs": ["/store/rocm/lib"]})
        )
        (self.package / "CMakeLists.txt").touch()
        (self.package / "requirements.txt").touch()
        shutil.copy2(SOURCE / "setup.py", self.package / "setup.py")
        shutil.copy2(SOURCE / "tools/download_source.py", self.package / "tools")
        shutil.copytree(SOURCE / "strata_control", self.package / "strata_control")
        self.addCleanup(setattr, sys, "path", sys.path[:])
        sys.path.insert(0, str(SOURCE))
        spec = importlib.util.spec_from_file_location("strata_setup", self.package / "setup.py")
        self.adapter = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = self.adapter
        spec.loader.exec_module(self.adapter)


    def upstream_setup(self):
        return self.adapter

    def test_setup_script_runs_directly_without_an_adapter(self):
        state = self.root / "cli-state"
        result = subprocess.run(
            [sys.executable, str(self.package / "setup.py"), "--help"],
            env={**os.environ, "STRATA_STATE_DIR": str(state),
                 "XDG_CONFIG_HOME": str(self.root / "config")},
            capture_output=True, text=True,
        )
        self.assertEqual(0, result.returncode, result.stderr)
        self.assertIn("--model", result.stdout)
        self.assertEqual(self.package / "engine", (state / "engine").resolve())

    def test_entrypoint_prepares_state_and_defaults_to_packaged_hip(self):
        state = self.root / "state"
        with patch.dict(os.environ, {"STRATA_STATE_DIR": str(state)}), \
                patch.object(self.adapter, "load_settings", return_value={}):
            arguments = self.adapter.prepare_guix_setup(["--check"])
        self.assertEqual(state, self.adapter.ROOT)
        self.assertEqual(self.package / "engine", (state / "engine").resolve())
        self.assertEqual(["--backend", "hip", "--data-dir", str(state / "models-data"),
                          "--check"], arguments)

    def test_engine_support_comes_from_the_packaged_build_metadata(self):
        manifest = self.package / "engine/BUILD.json"
        metadata = json.loads(manifest.read_text())
        metadata["archs"] = ["gfx1151"]
        manifest.write_text(json.dumps(metadata))
        installed = self.adapter.PackagedStrata.load(self.package)
        self.assertEqual(
            self.package / "engine", installed.engine_for({"arch": "gfx1151"}, "none")
        )

    def test_shape_setup_and_refresh_use_the_same_packaged_engine(self):
        setup = self.adapter
        prepared = setup.PackagedStrata.load(self.package).prepare(self.root / "state")
        setup.ROOT = prepared.state
        for family in (setup.dsv41_family, setup.glimmer_family, setup.hy4_family,
                       setup.inkling_family, setup.nemochonk_family):
            with self.subTest(family=family.FAMILY), patch.dict(
                setup.SHAPE_ENGINE, {"shape": family.SHAPE}
            ), patch.object(setup, "shape_engine_fetch", side_effect=AssertionError):
                (self.package / "engine" / family.EXE).touch()
                _, engine, _, _, _, _ = setup.engine_step(
                    None, {"arch": "gfx1101"}, True, True, None, "none"
                )
                expected = str(prepared.state / "engine" / family.EXE)
                self.assertEqual(expected, setup.engine_exe(engine))
                config = prepared.state / f"strata-{family.FAMILY}.json"
                config.write_text(json.dumps({"arch": family.ARCH, "args": [],
                                              "exe": f"component:{family.EXE}"}))
                prepared.refresh_engine_configurations()
                self.assertEqual(expected, json.loads(config.read_text())["exe"])

    def test_nemochonk_uses_its_builtin_vision_support(self):
        args = ["--family", "nemochonk", "--model", "Compact", "--vision", "gpu"]
        self.assertEqual(tuple(args), self.adapter.SetupRequest.parse(args).arguments)

    def test_qwen4_engines_for_new_and_existing_configs(self):
        setup = self.adapter
        family = setup.qwen4_family
        prepared = setup.PackagedStrata.load(self.package).prepare(self.root / "state")
        setup.ROOT = prepared.state
        directory = prepared.state / "engine" / family.SHAPE
        directory.mkdir()
        program = directory / family.GGUF_PROGRAM
        program.touch()
        with patch.dict(setup.SHAPE_ENGINE, {"shape": family.SHAPE}, clear=True), patch.object(
            setup, "shape_engine_fetch", side_effect=AssertionError
        ):
            _, engine, *_ = setup.engine_step(None, {"arch": "gfx1101"}, True,
                                              True, None, "none")
            self.assertEqual(str(program), setup.engine_exe(engine))
        config = prepared.state / "strata-qwen4.json"
        for old in (str(prepared.state / "engine/strata"), "component:strata-q4-lite"):
            config.write_text(json.dumps({"arch": family.ARCH, "exe": old,
                                          "args": ["--trunk", "model.gguf"]}))
            prepared.refresh_engine_configurations()
            self.assertEqual(str(program), json.loads(config.read_text())["exe"])

    def test_legacy_qwen4_requires_conversion_before_switching_engines(self):
        setup = self.adapter
        family = setup.qwen4_family
        prepared = setup.PackagedStrata.load(self.package).prepare(self.root / "state")
        setup.ROOT = prepared.state
        config = prepared.state / "strata-qwen4.json"
        old = {"arch": family.ARCH, "exe": str(prepared.state / "engine/strata"),
               "backend": "hip", "args": ["--model", "model.strata"]}
        config.write_text(json.dumps(old))
        with patch.object(setup, "warn") as warn:
            prepared.refresh_engine_configurations()
            self.assertIn("--move-to-main", warn.call_args.args[0])
        self.assertEqual(old, json.loads(config.read_text()))

        info = dict(build="Compact", minutes=2, ok=True, pictures=False)
        converted = dict(old, exe="component:strata-q4-lite",
                         args=["--pack", "pack", "--native", "main/Compact.gguf", "--kv-grow"])
        with patch.object(setup.qwen4_move, "of_config", return_value=info) as check, \
             patch.object(setup, "qwen4_main_prepare_if_needed", return_value=converted):
            result = setup.qwen4_route_move(config, tok=self.root)
        self.assertTrue(result["moved"])
        self.assertEqual(family.q4lite_exe_reference(), check.call_args.args[0]["exe"])
        engine = prepared.state / "engine" / family.SHAPE
        self.assertEqual(engine / setup.VEXE, check.call_args.kwargs["reader"])
        saved = json.loads(config.read_text())
        self.assertEqual(str(engine / family.GGUF_PROGRAM), saved["exe"])
        self.assertEqual(["/store/rocm/lib"], saved["lib_dirs"])
        self.assertEqual(old, json.loads(config.with_suffix(".json.bak").read_text()))

    def test_package_requires_runtime_libraries_without_cuda_fallback(self):
        manifest = self.package / "engine/BUILD.json"
        metadata = json.loads(manifest.read_text())
        for libraries in (None, [], [""]):
            with self.subTest(libraries=libraries):
                metadata["lib_dirs"] = libraries
                manifest.write_text(json.dumps(metadata))
                with self.assertRaises(ValueError):
                    self.adapter.PackagedStrata.load(self.package)

    def test_refresh_uses_upstream_model_selection_and_atomic_writer(self):
        prepared = self.adapter.PackagedStrata.load(self.package).prepare(
            self.root / "user-state"
        )
        config = prepared.state / "strata-iq2_xs.json"
        config.write_text('{"exe": "/old/strata", "args": [], "custom": true}')
        others = {
            "strata-iq2_xs.shared-settings.json": '{"exe": "user setting", "args": []}',
            "strata-broken.json": '{"exe":',
            "strata-notes.json": '{"exe": "note"}',
        }
        for name, content in others.items():
            (prepared.state / name).write_text(content)
        upstream = self.upstream_setup()
        upstream.ROOT = prepared.state
        with patch.object(upstream, "write_config", wraps=upstream.write_config) as write:
            upstream.update_installed_engine("https://example.invalid/engine")
        write.assert_called_once_with(config, {
            "exe": str(prepared.state / "engine/strata"), "args": [],
            "custom": True, "lib_dirs": ["/store/rocm/lib"],
        })
        for name, content in others.items():
            self.assertEqual(content, (prepared.state / name).read_text())

    def test_setup_uses_packaged_dependencies_and_a_writable_state_directory(self):
        installed = self.adapter.PackagedStrata.load(self.package)
        state = self.root / "user-state"
        state.mkdir()
        config = state / "strata-iq2_xs.json"
        config.write_text('{"user": "configuration"}')
        prepared = installed.prepare(state)
        events = []
        upstream = self.upstream_setup()
        upstream.ok = events.append
        upstream.ROOT = prepared.state
        upstream.pip_install(["numpy"], "Python packages")
        upstream.update_installed_engine("https://example.invalid/engine", toolkit=13)
        self.assertEqual(state, upstream.ROOT)
        self.assertEqual('{"user": "configuration"}', config.read_text())
        self.assertEqual(self.package / "tools", (state / "tools").resolve())
        engine = upstream.build_engine_hip({"arch": "gfx1101"}, None, "none")
        self.assertEqual(state / "engine", engine)
        self.assertEqual(self.package / "engine", engine.resolve())
        self.assertIsNone(upstream.get_llama_cpp())
        self.assertEqual(["Python packages supplied by Guix"], events)

    def test_package_updates_refresh_engine_paths_without_changing_model_data(self):
        installed = self.adapter.PackagedStrata.load(self.package)
        prepared = installed.prepare(self.root / "user-state")
        config = prepared.state / "strata-iq2_xs.json"
        config.write_text(
            json.dumps(
                {
                    "exe": "/old-store/strata",
                    "lib_dirs": ["/old-store/lib"],
                    "args": ["--pack", "/user/models/pack"],
                    "tokenizer": "/user/models/tokenizer",
                }
            )
        )
        upstream = self.upstream_setup()
        upstream.ROOT = prepared.state
        upstream.update_installed_engine("https://example.invalid/engine")
        updated = json.loads(config.read_text())
        self.assertEqual(str(prepared.state / "engine/strata"), updated["exe"])
        self.assertEqual(["/store/rocm/lib"], updated["lib_dirs"])
        self.assertEqual(["--pack", "/user/models/pack"], updated["args"])
        self.assertEqual("/user/models/tokenizer", updated["tokenizer"])

    def test_setup_rejects_unmanaged_engine_installation_options(self):
        for arguments in (["--build"], ["--backend", "cuda"], ["--prebuilt", "url"],
                          ["--dsv41-package", "engine.tar.gz"]):
            with self.subTest(arguments=arguments):
                self._assert_request_rejected(arguments)

    def test_refresh_updates_deepseek_engine_and_preserves_model_data(self):
        prepared = self.adapter.PackagedStrata.load(self.package).prepare(self.root / "state")
        self.adapter.ROOT = prepared.state
        path = prepared.state / "strata-deepseek-v4.1-flash-ist-das-2.00bpw.json"
        config = {"exe": "/old/strata-dsv41", "arch": "deepseek41",
                  "args": ["--pack", "/models/deepseek"], "tokenizer": "/models/tokenizer"}
        path.write_text(json.dumps(config))
        self.adapter.update_installed_engine("https://example.invalid/engine")
        config["exe"] = str(prepared.state / "engine/strata-dsv41")
        config["lib_dirs"] = ["/store/rocm/lib"]
        self.assertEqual(config, json.loads(path.read_text()))

    def test_setup_preserves_upstream_vision_choices(self):
        request = self.adapter.SetupRequest.parse(["--model", "IQ2_XS"])
        self.assertEqual(("--model", "IQ2_XS"), request.arguments)
        for mode in ("gpu", "cpu", "yes", "no", "none"):
            args = ["--vision", mode]
            self.assertEqual(tuple(args), self.adapter.SetupRequest.parse(args).arguments)

    def _assert_request_rejected(self, arguments):
        output = io.StringIO()
        with redirect_stderr(output), self.assertRaises(SystemExit) as caught:
            self.adapter.SetupRequest.parse(arguments)
        self.assertEqual(2, caught.exception.code)
        self.assertIn("strata-setup: error:", output.getvalue())

    def test_engine_rejects_a_gpu_not_in_the_compiled_architectures(self):
        installed = self.adapter.PackagedStrata.load(self.package)
        with self.assertRaisesRegex(ValueError, "gfx1201"):
            installed.engine_for({"arch": "gfx1201"}, "none")

    def test_engine_rejects_missing_optional_vision_support(self):
        installed = self.adapter.PackagedStrata.load(self.package)
        with self.assertRaisesRegex(ValueError, "vision"):
            installed.engine_for({"arch": "gfx1101"}, "cpu")

    def test_preparation_preserves_conflicting_user_files(self):
        installed = self.adapter.PackagedStrata.load(self.package)
        state = self.root / "user-state"
        state.mkdir()
        (state / "tools").write_text("user file")
        with self.assertRaisesRegex(ValueError, "tools"):
            installed.prepare(state)
        self.assertEqual("user file", (state / "tools").read_text())

    def test_package_metadata_is_parsed_before_creating_user_state(self):
        (self.package / "engine/BUILD.json").write_text(
            json.dumps({"backend": "cuda", "archs": ["gfx1101"]})
        )
        with self.assertRaisesRegex(ValueError, "HIP"):
            self.adapter.PackagedStrata.load(self.package)


if __name__ == "__main__":
    unittest.main()

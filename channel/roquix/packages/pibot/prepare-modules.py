"""Prepare the locked pnpm graph for the offline Linux desktop build."""
import json
import os
import re
import shutil
import subprocess
import sys
from base64 import b64encode
from pathlib import Path

modules = Path("node_modules/.pnpm")
wasm_literal = re.compile(rb"AGFzbQ[A-Za-z0-9+/=]{20,}")


def run(*args, cwd=None):
    subprocess.run(args, cwd=cwd, check=True)


def package(name, version="*"):
    candidates = modules.glob("*/node_modules/" + name + "/package.json")
    result, = {manifest.parent.resolve() for manifest in candidates
               if version == "*" or json.loads(manifest.read_text())["version"] == version}
    return result


def install(source, dest):
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.unlink(missing_ok=True)
    shutil.copy2(source, dest)


def unpack(archive, directory):
    directory.mkdir(parents=True, exist_ok=True)
    run("tar", "xf", archive, "--strip-components=1", "-C", directory)


def rewrite_wasm(root, replacements):
    for directory, _, names in os.walk(root):
        for name in names:
            path = Path(directory, name)
            if path.is_symlink() or path.suffix not in {".js", ".mjs", ".cjs"}:
                continue
            data = path.read_bytes()
            if not wasm_literal.search(data):
                continue
            if "/@vitest/mocker/" in path.as_posix():
                # The desktop build does not use Vitest's browser mocker.
                path.unlink()
                continue
            if name == "build2.js" and "/vite/dist/node/" in path.as_posix():
                for algorithm, factory in [(b"md4", b"createMd4"), (b"xxhash64", b"createXxhash64")]:
                    pattern = rb"//#region [^\n]*loader-utils[^\n]*/" + algorithm + rb"\.js\n.*?//#endregion"
                    data, count = re.subn(pattern, b"var require_" + algorithm + b" = () => hashes." + factory + b";", data, flags=re.S)
                    if count != 1:
                        raise ValueError(f"Missing {algorithm!r} in {path}")
                data = b"import hashes from 'pibot-build-hashes';\n" + data
            def replace(match):
                try:
                    return replacements[match[0]]
                except KeyError:
                    raise ValueError(f"Unrecognized embedded WebAssembly in {path}") from None
            path.chmod(0o644)
            path.write_bytes(wasm_literal.sub(replace, data))


def prepare(inputs):
    location = Path.cwd()
    work = location / "source-build"
    work.mkdir()
    replacements = {}
    for version in ("6.29.0", "7.30.0", "8.10.2"):
        source = work / ("undici-" + version)
        unpack(inputs["undici-" + version] / f"undici-{version}.tgz", source)
        target = package("undici", version) / "lib/llhttp"
        for file in target.glob("*-wasm.js"):
            old, = wasm_literal.findall(file.read_bytes())
            new, = wasm_literal.findall((source / "lib/llhttp" / file.name).read_bytes())
            replacements[old] = new

    vite_config = package("vite") / "dist/node/chunks/config.js"
    old, = wasm_literal.findall(vite_config.read_bytes())
    replacements[old] = b64encode((inputs["lexer-1.7"] / "lexer.wasm").read_bytes())
    rewrite_wasm(modules, replacements)
    lexer_source = work / "lexer-2"
    unpack(inputs["lexer-source"], lexer_source)
    template = (lexer_source / "src/lexer.ts").read_text()
    for suffix, wasm in [("", "lexer.wasm"), (".minimal", "lexer.min.wasm")]:
        data = template.replace("WASM_BINARY", b64encode((inputs["lexer-2"] / wasm).read_bytes()).decode())
        if suffix:
            data = data.replace("MINIMAL = false", "MINIMAL = true")
        entry = lexer_source / "entry.ts"
        entry.write_text(data)
        for fmt, ext in [("esm", "js"), ("cjs", "cjs")]:
            output = package("es-module-lexer") / f"dist/lexer{suffix}.{ext}"
            run(inputs["esbuild-0.28.2"] / "bin/esbuild", entry, "--format=" + fmt,
                "--outfile=" + str(output))

    run("env", "CC=gcc", "bash", "build.sh", cwd=package("@earendil-works/pi-tui") / "native/linux")
    bash = package("tree-sitter-bash")
    out = bash / "prebuilds/linux-x64/tree-sitter-bash.node"
    out.parent.mkdir(parents=True, exist_ok=True)
    for c in ("parser", "scanner"):
        run("gcc", "-std=c11", "-O2", "-fPIC", "-Isrc", "-c", "src/" + c + ".c", cwd=bash)
    run("g++", "-O2", "-shared", "-fPIC", "-std=c++17", "-I../node-addon-api",
        "-I" + str(inputs["node"] / "include/node"), "bindings/node/binding.cc",
        "parser.o", "scanner.o", "-o", out.resolve(), cwd=bash)
    (bash / "parser.o").unlink()
    (bash / "scanner.o").unlink()
    grammars = [("bash", bash, ".")]
    for grammar in Path("packages/execution/node_modules").glob("tree-sitter-*"):
        name = grammar.name.removeprefix("tree-sitter-")
        children = {"typescript": ["typescript", "tsx"], "php": ["php"]}.get(name)
        if children:
            grammars.extend((child, grammar, child) for child in children)
        else:
            grammars.append((name.replace("-", "_"), grammar, "."))
    for name, grammar, child in grammars:
        src = grammar / child / "src"
        run("emcc", "-Os", "-fPIC", "-sSIDE_MODULE=2", "-fno-exceptions", "-I" + str(src),
            "-sEXPORTED_FUNCTIONS=_tree_sitter_" + name, "-o", grammar / ("tree-sitter-" + name + ".wasm"),
            src / "parser.c", *src.glob("scanner.c"))

    web = work / "tree-sitter"
    unpack(inputs["tree-sitter-source"], web)
    runtime = package("web-tree-sitter").resolve()
    for name in ("web-tree-sitter.js", "web-tree-sitter.cjs"):
        (runtime / name).unlink()
    run("node", inputs["tree-sitter-script"], inputs["esbuild-0.28.2"] / "bin/esbuild", runtime, cwd=web)
    for file in ("web-tree-sitter.js", "web-tree-sitter.cjs", "web-tree-sitter.wasm"):
        install(runtime / file, runtime / "debug" / file)

    for file in (inputs["ooxml"] / "bindings").glob("*.wasm"):
        install(file, package("@silurus/ooxml") / "dist" / file.name)
    srt = work / "sandbox-runtime"
    unpack(inputs["sandbox-runtime"], srt)
    for helper, binary in [("seccomp", "x64/apply-seccomp"), ("java-proxy-agent", "srt-proxy-agent.jar")]:
        directory = srt / "vendor" / helper
        script = directory / "build.ts"
        text = script.read_text().replace("build-common.js", "build-common.ts")
        script.write_text(text.replace("'-static', ", ""))
        run("node", "build.ts", cwd=directory)
        install(directory / binary, package("@anthropic-ai/sandbox-runtime") / "vendor" / helper / binary)


if __name__ == "__main__":
    prepare({key: Path(path) for key, path in (arg.split("=", 1) for arg in sys.argv[1:])})

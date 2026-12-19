"""Build DB renderer modules used by Shadow and its publishing target."""
import json
from pathlib import Path
import re
import subprocess
import sys

assets = Path("assets")
modules = Path("node_modules")


def bundle(name, entry, output, *flags, default=False):
    dest = modules / name / output
    dest.unlink(missing_ok=True)
    fmt = "esm" if name == "date-fns" else "cjs"
    if default:
        flags += ("--footer:js=module.exports=module.exports.default",)
    subprocess.run(["esbuild", entry, "--bundle", "--target=es2018", "--packages=external",
                    "--format=" + fmt, "--outfile=" + str(dest), *flags], check=True)


def compile_tree(src, dest, sources):
    # pnpm hardlinks identical files. esbuild writes different module names
    # even for identical inputs, so unlink every target before parallel writes.
    for source in sources:
        (dest / source.relative_to(src).with_suffix(".js")).unlink(missing_ok=True)
    subprocess.run(["esbuild", *sources, "--format=cjs", "--jsx=automatic", "--target=es2018",
                    "--outbase=" + str(src), "--outdir=" + str(dest)], check=True)


def alias(name, path):
    return f"--alias:{name}=./{path}"


# Extract the icon component sources. Only the public aliases from the barrel
# are needed to reconstruct the export list, never the compiled components.
tabler = modules / "@tabler/icons-react/dist/esm"
icons = assets / "tabler-react"
(icons / "icons").mkdir(parents=True, exist_ok=True)
for source in sorted(tabler.rglob("*.mjs.map")):
    if source.name in ("index.mjs.map", "tabler-icons-react.mjs.map", "dynamic-imports.mjs.map"):
        continue
    content, = json.loads(source.read_text())["sourcesContent"]
    (icons / source.relative_to(tabler).with_suffix("").with_suffix(".ts")).write_text(content)
exports = []
for line in (tabler / "tabler-icons-react.mjs").read_text().splitlines():
    match = re.fullmatch(r"export \{ (default as Icon\w+(?:, default as Icon\w+)*) \} from './icons/(Icon\w+).mjs';", line)
    if match:
        names, file = match.groups()
        exports.append(f"export {{ {names} }} from './icons/{file}';")
if len(exports) != len(list((icons / "icons").glob("*.ts"))):
    raise ValueError("Tabler icon export list does not match the sources")
(icons / "index.ts").write_text("\n".join(exports))
(icons / "entry.ts").write_text("""
export * from './index';
export * as icons from './index';
export * as iconsList from './icons-list';
export { default as createReactComponent } from './createReactComponent';
""")
bundle("@tabler/icons-react", icons / "entry.ts", "dist/cjs/tabler-icons-react.cjs")

# These two Capacitor packages do not ship TypeScript in their npm maps.
bundle("@capacitor/synapse", assets / "synapse/src/index.ts", "dist/synapse.cjs")
bundle("@aparajita/capacitor-secure-storage", assets / "secure-storage/src/index.ts",
       "dist/plugin.cjs", "--supported:dynamic-import=false")

# Keep React contexts shared across Base UI subpath imports.
for name in ("utils", "react"):
    src = assets / "base-ui/packages" / name / "src"
    dest = modules / "@base-ui" / name
    if name == "react":
        # Shadow does not resolve package imports. Select Base UI's browser
        # condition, which omits the scripts used for server-side rendering.
        for component in ("tabs/indicator/TabsIndicator", "slider/thumb/SliderThumb"):
            file = src / (component + ".tsx")
            file.write_text(file.read_text().replace("#prehydration/" + component.rsplit("/", 1)[0],
                                                     "../../internals/prehydrationScript.stub"))
    sources = [file for file in sorted(src.rglob("*.ts*"))
               if file.suffix in (".ts", ".tsx") and not file.name.endswith(".d.ts")
               and not any(part in file.name for part in (".test.", ".spec.", ".min."))]
    compile_tree(src, dest, sources)

for name in ("utilities", "accessibility", "core", "sortable"):
    bundle("@dnd-kit/" + name, assets / "dnd-core/packages" / name / "src/index.ts",
           "dist/index.js", "--jsx=automatic")
for name in ("utils", "dom", "core", "react-dom"):
    bundle("@floating-ui/" + name, assets / "floating/packages" / name / "src/index.ts",
           f"dist/floating-ui.{name}.umd.js")
bundle("@floating-ui/utils", assets / "floating/packages/utils/src/dom.ts",
       "dom/floating-ui.utils.dom.umd.js")
bundle("react-hook-form", assets / "react-hook-form/src/index.ts", "dist/index.cjs.js", "--jsx=automatic")
bundle("@hookform/resolvers", assets / "resolvers/src/index.ts", "dist/resolvers.js")
bundle("@hookform/resolvers", assets / "resolvers/yup/src/index.ts", "yup/dist/yup.js")
bundle("yup", assets / "yup/src/index.ts", "index.js")
bundle("react-virtuoso", assets / "virtuoso/packages/react-virtuoso/src/index.tsx",
       "dist/index.cjs", "--jsx=automatic")
bundle("reselect", modules / "reselect/src/index.ts", "dist/cjs/index.js")
bundle("uniqolor", modules / "uniqolor/src/index.js", "dist/uniqolor.js", default=True)
bundle("tiny-pinyin", assets / "tiny-pinyin/src/index.js", "dist/index.js")
bundle("comlink", modules / "comlink/src/comlink.ts", "dist/umd/comlink.js")
bundle("js-cookie", assets / "js-cookie/src/api.mjs", "dist/js.cookie.js", default=True)

dates = assets / "date-fns/pkgs"
bundle("date-fns", dates / "core/src/index.ts", "index.js")
bundle("@date-fns/tz", dates / "tz/src/index.ts", "index.cjs")
bundle("react-day-picker", assets / "react-day-picker/src/index.ts", "dist/cjs/index.js",
       "--jsx=automatic", alias("date-fns/locale", dates / "core/src/locale/index.ts"))
joda = json.loads((modules / "@js-joda/core/dist/js-joda.js.map").read_text())
for path, content in zip(joda["sources"], joda["sourcesContent"], strict=True):
    target = Path(path).relative_to("../src")
    if ".." in target.parts:
        raise ValueError(path)
    output = assets / "joda" / target
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(content)
bundle("@js-joda/core", assets / "joda/js-joda.js", "dist/js-joda.js")

# Amplify imports its own subpaths. Preserve the module layout so that
# the Hub, auth session and configuration all share a single instance.
for name in ("@aws-amplify/core", "@aws-amplify/auth", "aws-amplify"):
    pkg = modules / name
    sources = sorted(f for f in (pkg / "src").rglob("*.ts") if not f.name.endswith(".d.ts"))
    compile_tree(pkg / "src", pkg / "dist/cjs", sources)
    manifest = pkg / "package.json"
    metadata = json.loads(manifest.read_text())
    metadata["module"] = metadata["main"]
    for export in metadata["exports"].values():
        if isinstance(export, dict) and "require" in export:
            export["import"] = export["require"]
    manifest.unlink()
    manifest.write_text(json.dumps(metadata))

for name in ("sha256-js", "util"):
    bundle("@aws-crypto/" + name, modules / "@aws-crypto" / name / "src/index.ts", "build/main/index.js")
for name in ("util-buffer-from", "is-array-buffer", "util-hex-encoding", "util-utf8"):
    repo = "smithy-util-hex-encoding" if name == "util-hex-encoding" else "smithy-util-utf8"
    bundle("@smithy/" + name, assets / repo / "packages" / name / "src/index.ts", "dist-cjs/index.js")
bundle("rxjs", modules / "rxjs/src/index.ts", "dist/cjs/index.js")
for name in ("native", "md5", "rng", "sha1"):
    folder = assets / "uuid/src"
    (folder / (name + ".ts")).write_text((folder / (name + "-browser.ts")).read_text())
bundle("uuid", assets / "uuid/src/index.ts", "dist/cjs-browser/index.js")

# Emoji Mart imports the picker stylesheet as text. Shield CSS color
# functions containing custom properties from libsass's numeric parser.
emoji = assets / "emoji/packages/emoji-mart/src"
picker = emoji / "components/Picker"
style = (picker / "PickerStyles.scss").read_text()
style = re.sub(r"\b(rgb|rgba|hsl|hsla)\(var\(", r"css-\1(var(", style)
css = subprocess.check_output([sys.argv[1], "-s"], text=True, input=style)
(picker / "style.ts").write_text("export default " + json.dumps(css.replace("css-rgb", "rgb").replace("css-hsl", "hsl")))
entry = picker / "index.ts"
entry.write_text(entry.read_text().replace("bundle-text:./PickerStyles.scss", "./style"))
bundle("emoji-mart", emoji / "index.ts", "dist/main.js", "--jsx=automatic", "--jsx-import-source=preact",
       alias("preact/compat", "assets/preact/compat/src/index.js"),
       alias("preact/jsx-runtime", "assets/preact/jsx-runtime/src/index.js"),
       alias("preact/hooks", "assets/preact/hooks/src/index.js"),
       alias("preact", "assets/preact/src/index.js"))

# The Flow signatures are valid TypeScript after naming the unnamed
# callback parameter. Only type annotations are affected by this edit.
packages = assets / "sync-store/packages"
store = packages / "use-sync-external-store"
for file in (store / "src").glob("useSyncExternalStore*.js"):
    file.write_text(file.read_text().replace("subscribe: (() => void)", "subscribe: (callback: () => void)"))
for entry in ("index.js", "with-selector.js"):
    bundle("use-sync-external-store", store / "shim" / entry, "shim/" + entry,
           "--loader:.js=ts", "--define:__DEV__=false", alias("shared", packages / "shared"),
           alias("use-sync-external-store", store))

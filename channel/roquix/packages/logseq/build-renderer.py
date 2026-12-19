"""Compile the renderer libraries before Shadow resolves their entry points."""
import json
from pathlib import Path
import subprocess

modules = Path("node_modules")
assets = Path("assets")
og = (assets / "pixi6").exists()


def manifest(name):
    return json.loads((modules / name / "package.json").read_text())


def build(name, source, *options, default=False, entries=None):
    package = modules / name
    metadata = entries or manifest(name)
    browser = metadata.get("browser")
    if isinstance(browser, dict):
        for key in ("main", "module"):
            original = metadata.get(key, "")
            replacement = browser.get("./" + original.removeprefix("./"))
            if replacement:
                metadata[key] = replacement
    targets = {}
    for field, fmt in (("main", "cjs"), ("module", "esm"), ("browser", "cjs")):
        if isinstance(metadata.get(field), str):
            targets[package / metadata[field]] = fmt
    # Some packages have separate conditional exports for browser imports.
    exports = metadata.get("exports", {}).get(".", {})
    if isinstance(exports, dict):
        for conditions in (exports, exports.get("browser", {})):
            if not isinstance(conditions, dict):
                continue
            for key, fmt in (("import", "esm"), ("default", "cjs")):
                path = conditions.get(key)
                if isinstance(path, dict):
                    path = path.get("default")
                if isinstance(path, str) and path.endswith((".mjs", ".cjs")):
                    targets[package / path] = fmt
    for dest, fmt in targets.items():
        if dest == source:
            continue
        dest.unlink(missing_ok=True)
        flags = ["--footer:js=module.exports=module.exports.default"] if default and fmt == "cjs" else []
        subprocess.run(["esbuild", source, "--bundle", "--packages=external",
                        "--target=es2018", "--format=" + fmt, "--outfile=" + str(dest),
                        "--supported:dynamic-import=false", *flags, *options], check=True)


def original_sources(name, mapping):
    """Only extract original package sources, never bundled dependencies."""
    root = assets / "sources" / name
    data = json.loads((modules / name / mapping).read_text())
    for path, content in zip(data["sources"], data["sourcesContent"], strict=True):
        relative = Path(path.removeprefix("../src/"))
        if not path.startswith("../src/") or relative.is_absolute() or ".." in relative.parts:
            continue
        target = root / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content)
    return root


build("react-is", assets / "react-is/packages/react-is/index.js",
      "--alias:shared=./assets/react-is/packages/shared", "--define:__DEV__=false")
build("codemirror", modules / "codemirror/src/codemirror.js", default=True)
build("react-transition-group", assets / "transition/src/index.js",
      "--loader:.js=jsx", "--alias:dom-helpers=./assets/dom/src", "--tsconfig-raw={}")
if og:
    build("dayjs", assets / "dayjs/src/index.js", default=True)
    build("dayjs", assets / "dayjs/src/plugin/quarterOfYear/index.js",
          entries={"main": "plugin/quarterOfYear.js"}, default=True)
build("chrono-node", modules / "chrono-node/src/index.ts")
build("posthog-js", assets / "posthog/src/loader-module.js", default=True)
build("dompurify", assets / "purify/src/purify.js" if og else modules / "dompurify/src/purify.ts",
      "--define:VERSION=" + json.dumps(manifest("dompurify")["version"]), default=True)

graph = original_sources("graphology", "dist/graphology.cjs.js.map")
original_sources("graphology", "dist/graphology.esm.js.map")
build("graphology", graph / "endpoint.esm.js", default=True)
tweet = original_sources("@logseq/react-tweet-embed", "dist/tweet-embed.es.js.map")
build("@logseq/react-tweet-embed", tweet / "tweet-embed.tsx", default=True)
observer = original_sources("react-intersection-observer", "dist/index.js.map")
build("react-intersection-observer", observer / "index.tsx")

# The browser entry of fflate uses Web Workers instead of worker_threads.
compression = assets / "fflate/src/index.ts"
compression.write_text(compression.read_text().replace("'./node-worker'", "'./worker'"))
build("fflate", compression)
build("ismobilejs", assets / "ismobilejs/src/index.ts")
if og:
    # The 1.2.0 tag omits the browser condition file declared in package.json.
    condition = assets / "use-isomorphic-layout-effect/src/conditions/true.ts"
    condition.parent.mkdir(exist_ok=True)
    condition.write_text("export default true\n")
for hook in ("use-composed-ref", "use-isomorphic-layout-effect", "use-latest"):
    build(hook, assets / hook / "src/index.ts")
build("react-textarea-autosize", assets / "react-textarea-autosize/src/index.tsx")

if og:
    build("deepmerge", modules / "deepmerge/index.js",
          "--alias:is-mergeable-object=./assets/mergeable/index.js")
    build("diff", assets / "diff/src/index.js")
    build("popper.js", modules / "popper.js/src/index.js", default=True)
    # A trailing comma after a rest property is invalid in modern parsers.
    hoc = assets / "react-tippy/src/Tooltip/hoc.js"
    hoc.write_text(hoc.read_text().replace("...props,", "...props"))
    build("react-tippy", assets / "react-tippy/src/Tooltip/index.js", "--loader:.js=jsx")
    build("react-draggable", modules / "react-draggable/lib/umd.js", "--loader:.js=jsx", default=True)
    build("react-resize-context", assets / "react-resize-context/src/index.ts")
    build("hoist-non-react-statics", modules / "hoist-non-react-statics/src/index.js", default=True)
    build("get-blob-duration", modules / "get-blob-duration/src/getBlobDuration.js")
    build("check-password-strength", modules / "check-password-strength/index.js")
    fuse = assets / "fuse.js/src/entry.js"
    fuse.write_text(fuse.read_text().replace("__VERSION__", manifest("fuse.js")["version"]))
    build("fuse.js", fuse, "--define:process.env.EXTENDED_SEARCH_ENABLED=true",
          "--define:process.env.LOGICAL_SEARCH_ENABLED=true", default=True)
else:
    build("tiny-lru", assets / "tiny-lru/src/lru.js",
          entries=manifest("tiny-lru") | {"module": manifest("tiny-lru")["exports"]["import"]})
    build("@pixi/colord", assets / "colord/src/index.ts")
    build("@pixi/colord", assets / "colord/src/plugins/names.ts",
          entries={"main": "plugins/names.js", "module": "plugins/names.mjs"}, default=True)

# Pixi's Rollup build substitutes the release version and imports shaders
# as text. Keep each OG package separate to preserve shared class identity.
shaders = ["--ignore-annotations"] + ["--loader:." + ext + "=text" for ext in ("vert", "frag", "wgsl", "glsl")]
pixi = assets / ("pixi6" if og else "pixi8")
versions = (pixi / "packages/utils/src/browser/hello.ts", pixi / "bundles/pixi.js/src/index.ts") if og else (pixi / "src/utils/const.ts",)
for file in versions:
    file.write_text(file.read_text().replace("$_VERSION", manifest("pixi.js")["version"]))
if og:
    # Ignore the monorepo aliases so imports resolve to shared packages.
    shaders.extend(["--tsconfig-raw={}", "--alias:css-color-names=./assets/colors/css-color-names.json"])
    for package in sorted((modules / "@pixi").iterdir()):
        if not (package / "package.json").is_file():
            continue
        name = package.name
        src = pixi / "packages"
        if name.startswith("filter-"):
            src /= "filters"
        directory = assets / "smooth" if name == "graphics-smooth" else src / name
        build("@pixi/" + name, directory / "src/index.ts", *shaders)
    build("pixi.js", pixi / "bundles/pixi.js/src/index.ts", *shaders)
    viewport = modules / "pixi-viewport/src"
    ease = viewport / "ease.ts"
    ease.write_text(ease.read_text().replace("import Penner from 'penner'",
                                             "import { penner as Penner } from './external/penner'"))
    build("pixi-viewport", viewport / "index.ts")
    build("pixi-graph-fork", modules / "pixi-graph-fork/src/index.ts")
else:
    # Compile image and compressed texture workers first. Pixi expects a constructor exposing
    # the new Worker as .worker, created lazily on the first image load.
    for worker in sorted((pixi / "src").rglob("*.worker.ts")):
        for importer in worker.parent.glob("*.ts"):
            prefix = "worker:./" + worker.name
            if prefix in importer.read_text():
                importer.write_text(importer.read_text().replace(prefix, "./wrapper-" + worker.name))
        code = subprocess.check_output(["esbuild", worker, "--bundle", "--format=iife"], text=True)
        (worker.parent / ("wrapper-" + worker.name)).write_text(
            "const code = " + json.dumps(code) + ";\n"
            "export default class ImageWorker {\n"
            "  constructor() {\n"
            "    const url = URL.createObjectURL(new Blob([code], {type: 'application/javascript'}));\n"
            "    try { this.worker = new Worker(url); } finally { URL.revokeObjectURL(url); }\n"
            "  }\n}\n")
    build("pixi.js", pixi / "src/index.ts", *shaders)

# Only the browser SDK and React error boundary are used. The modern
# browser SDK's exports entry excludes optional replay and feedback bundles.
sentry = assets / "sentry/packages"
packages = ["browser", "core"]
if og:
    packages.extend(["types", "hub", "minimal", "utils"])
aliases = ["--alias:@sentry/" + name + "=./" + str(sentry / name / "src/index.ts")
           for name in packages if og or name != "browser"]
if not og:
    aliases.extend(["--alias:@sentry/browser=./assets/sentry/packages/browser/src/exports.ts",
                    "--alias:@sentry-internal/browser-utils=./assets/sentry/packages/browser-utils/src/index.ts"])
react = sentry / "react/src/index.ts"
if not og:
    react = react.with_name("logseq.ts")
    react.write_text("export { init } from './sdk';\n"
                     "export { ErrorBoundary } from './errorboundary';\n"
                     "export { captureException, getCurrentScope } from '@sentry/browser';\n")
build("@sentry/react", react, *aliases,
      "--define:__SENTRY_DEBUG__=false", "--define:__DEBUG_BUILD__=false",
      "--define:__SENTRY_SDK_VERSION__=" + json.dumps(manifest("@sentry/react")["version"]))

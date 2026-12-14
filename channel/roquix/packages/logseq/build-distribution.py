"""Build the entry points published by a desktop dependency from its sources."""
from pathlib import Path
import json
import re
import subprocess
import sys

name, output = sys.argv[1], Path(sys.argv[2])
dist = output / "dist"


def bundle(source, destination, fmt, *flags):
    subprocess.run(["esbuild", source, "--bundle", "--platform=node", "--packages=external",
                    "--format=" + fmt, "--outfile=" + str(output / destination), *flags],
                   check=True)


def typescript(src, target="", esm=False, base="dist"):
    # The npm manifest and file list define the public surface. Ignore the
    # contents of the published JS, including any private bundler runtime.
    target = Path(base) / target
    sources = []
    for file in sorted((Path(".npm") / target).rglob("*.js")):
        path = file.relative_to(Path(".npm") / target)
        if path.parts[0] in ("_virtual", "cjs", "src", "node_modules"):
            continue
        source = Path(src) / path.with_suffix(".ts")
        if not source.exists():
            source = source.with_suffix(".tsx")
        sources.append(source)
    subprocess.run(["tsc", "--target", "es2022", "--module", "es2022" if esm else "commonjs",
                    "--rootDir", src, "--outDir", output / target, "--esModuleInterop",
                    "false" if name in ("@electron/get", "electron-updater", "builder-util-runtime") else "true",
                    "--noResolve", "--noCheck", "--rewriteRelativeImportExtensions",
                    "--jsx", "react-jsx", "--jsxImportSource", "hono/jsx", *sources],
                   check=True)
    if esm and name == "hono":
        # Hono's source uses extensionless imports. Resolve them in the
        # emitted module tree without bundling duplicate copies of classes.
        for file in (output / target).rglob("*.js"):
            def resolve(match):
                path = match[2]
                for suffix in (".js", "/index.js"):
                    if (file.parent / (path + suffix)).is_file():
                        return match[1] + path + suffix + match[3]
                return match[0]
            file.write_text(re.sub(r"""((?:from\s+|import\s*\(?\s*)['"])(\.[^'"]+)(['"])""",
                                   resolve, file.read_text()))


if name in ("electron-updater", "builder-util-runtime"):
    # The release maps contain the complete TypeScript sources. Derive
    # destinations from output filenames rather than paths in the maps.
    for file in Path("out").rglob("*.js.map"):
        source, = json.loads(file.read_text())["sourcesContent"]
        target = Path("src") / file.relative_to("out").with_suffix("").with_suffix(".ts")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(source)
    typescript("src", base="out")
elif name == "zod":
    typescript("src", base=".")
    for file in list(output.rglob("*.js")):
        code = re.sub(r'require\("(\.[^"]+)\.js"\)', r'require("\1.cjs")', file.read_text())
        file.with_suffix(".cjs").write_text(code)
    typescript("src", base=".", esm=True)
elif name in ("socks", "smart-buffer"):
    typescript("src", base="build")
elif name in ("dugite", "boolean"):
    typescript("lib", base="build/lib")
elif name == "lazy-val":
    typescript("src", base="out")
elif name == "node-fetch":
    bundle("src/index.js", "lib/index.js", "cjs",
           "--footer:js=module.exports=Object.assign(module.exports.default,module.exports)")
    for path in ("lib/index.es.js", "lib/index.mjs"):
        bundle("src/index.js", path, "esm")
elif name == "es6-error":
    bundle("src/index.js", "lib/index.js", "cjs", "--footer:js=module.exports=module.exports.default")
    bundle("src/index.js", "es6/index.js", "esm")
elif name in ("abort-controller", "event-target-shim"):
    source = "src/abort-controller.ts" if name == "abort-controller" else "src/event-target.mjs"
    bundle(source, dist / (name + ".mjs"), "esm")
    bundle(source, dist / (name + ".js"), "cjs",
           "--footer:js=module.exports=Object.assign(module.exports.default,module.exports)")
elif name == "@hono/node-server":
    for file in sorted(Path(".npm/dist").rglob("*.js")):
        path = file.relative_to(".npm/dist")
        for suffix, fmt in ((".mjs", "esm"), (".js", "cjs")):
            bundle(Path("src") / path.with_suffix(".ts"), dist / path.with_suffix(suffix), fmt)
elif name == "dequal":
    for path in ("dist/index", "lite/index"):
        for suffix, fmt in ((".mjs", "esm"), (".js", "cjs")):
            bundle("src/lite.js" if path.startswith("lite") else "src/index.js", path + suffix, fmt)
elif name == "express-rate-limit":
    bundle("source/index.ts", dist / "index.cjs", "cjs",
           "--footer:js=module.exports=Object.assign(rateLimit,module.exports)")
    bundle("source/index.ts", dist / "index.mjs", "esm")
elif name == "github-url-to-object":
    bundle("index.js", dist / "commonjs.js", "cjs")
elif name == "pkce-challenge":
    # The Node branch also uses the browser Web Crypto API when available.
    for suffix, fmt in (("js", "esm"), ("cjs", "cjs")):
        bundle("src/index.ts", dist / ("index.node." + suffix), fmt)
elif name == "tiny-pinyin":
    for file in sorted(Path("src").rglob("*.js")):
        subprocess.run(["esbuild", file, "--outfile=" + str(dist / file.relative_to("src"))],
                       check=True)
elif name == "toad-cache":
    for suffix, fmt in (("mjs", "esm"), ("cjs", "cjs")):
        bundle("index.js", dist / ("toad-cache." + suffix), fmt)
elif name in ("@modelcontextprotocol/sdk", "@electron/get", "zod-to-json-schema", "hono"):
    typescript("src", "" if name == "hono" else "esm", esm=True)
    typescript("src", "cjs")
elif name == "jose":
    typescript("src", "webapi", esm=True)
elif name in ("got", "@szmarczak/http-timer", "defer-to-connect"):
    typescript("source", "source")
elif name in ("@sindresorhus/is", "map-age-cleaner"):
    typescript("source")
else:
    typescript("lib" if name == "ret" else "src")

"""Build Capacitor browser entry points without loading the packaged bundles."""
import json
from pathlib import Path
import subprocess

modules = Path("node_modules")


def bundle(source, destination, fmt):
    subprocess.run(["esbuild", source, "--bundle", "--platform=browser",
                    "--target=es2018", "--packages=external",
                    "--supported:dynamic-import=false", "--loader:.css=empty",
                    "--format=" + fmt, "--outfile=" + str(destination)], check=True)


def library(src, pkg, metadata):
    for field, fmt in (("main", "cjs"), ("module", "esm")):
        bundle(src / "index.ts", pkg / metadata[field], fmt)


core = modules / "@capacitor/core"
library(Path("assets/capacitor/core/src"), core,
        json.loads((core / "package.json").read_text()))

# Capacitor plug-ins include each original TypeScript file in its ESM map.
# Use the map filename, never a path from the map, for the output location.
for manifest in sorted([*modules.glob("*/package.json"), *modules.glob("@*/*/package.json")]):
    metadata = json.loads(manifest.read_text())
    if metadata.get("main") != "dist/plugin.cjs.js":
        continue
    package = manifest.parent
    if metadata["name"] == "@capgo/capacitor-navigation-bar" and Path("assets/navigation").exists():
        library(Path("assets/navigation/src"), package, metadata)
        continue
    src = Path("assets/plugins") / package.relative_to(modules)
    src.mkdir(parents=True, exist_ok=True)
    for file in sorted((package / "dist/esm").glob("*.js.map")):
        mapping = json.loads(file.read_text())
        source, = mapping["sourcesContent"]
        (src / (file.name[:-7] + ".ts")).write_text(source)
    library(src, package, metadata)

wave = modules / "@logseq/simple-wave-record"
if wave.is_dir():
    # Vite emits the stylesheet separately. The JS entry needs no CSS.
    entry = wave / "src/lib.ts"
    entry.write_text(entry.read_text().replace("import '../public/style.css'", ""))
    bundle(wave / "src/lib.ts", wave / "dist/simple-wave-record.es.js", "esm")
if Path("assets/intent").exists():
    bundle("assets/intent/src/index.ts", modules / "send-intent/dist/esm/index.js", "esm")

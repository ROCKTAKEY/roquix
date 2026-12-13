"""Prepare source dependencies for the shared shadow-cljs compiler."""
import json
import os
from pathlib import Path
import sys
from zipfile import ZipFile

# The Maven publications mix JVM classes and Clojure sources. Only put
# source resources on the classpath, never the publisher's JVM bytecode.
with ZipFile(".deps/sources.jar", "w") as sources:
    for archive in sys.argv[1:]:
        with ZipFile(archive) as jar:
            for name in jar.namelist():
                if name.endswith((".clj", ".cljc", ".cljs", ".edn", ".js")):
                    if name not in sources.namelist():
                        sources.writestr(jar.getinfo(name), jar.read(name))

# shadow-cljs 2.19 predates package.json imports. Resolve Base UI's private
# browser imports before shadow walks the CommonJS dependency graph.
base = Path("node_modules/@base-ui/react")
imports = json.loads((base / "package.json").read_text())["imports"]
for path in base.rglob("*.js"):
    original = text = path.read_text()
    for key, target in imports.items():
        if key in text:
            if isinstance(target, dict):
                browser = base / target["browser"]["require"]["default"]
                target = "./" + os.path.relpath(browser, path.parent)
            text = text.replace(key, target)
    if text != original:
        path.unlink()
        path.write_text(text)

# Use JSZip's own readable-stream dependency in the browser build.
manifest = Path("node_modules/jszip/package.json")
config = json.loads(manifest.read_text())
del config["browser"]["readable-stream"]
manifest.unlink()
manifest.write_text(json.dumps(config))

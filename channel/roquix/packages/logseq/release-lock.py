"""Keep the Yarn Classic lock entries used by the installed desktop application."""
import csv
import json
from pathlib import Path
import shlex
import sys

manifest = json.loads(Path("package.json").read_text())
target = sys.argv[1]
manifests = [manifest]
if target == "root":
    del manifest["devDependencies"]["@capacitor/cli"]
    del manifest["devDependencies"]["shadow-cljs"]
    # Parcel and the ClojureScript browser target use these Node polyfills.
    manifest["devDependencies"]["node-libs-browser"] = "^2.2.1"
elif target in ("libs", "ui"):
    del manifest["devDependencies"]
elif target == "desktop":
    del manifest["devDependencies"]
    manifest["resolutions"].update({"string-width": "8.1.0", "wrap-ansi": "9.0.2", "strip-ansi": "7.1.2"})
elif target == "tldraw":
    manifest["workspaces"].remove("demo")
    for pattern in manifest["workspaces"]:
        for path in Path(".").glob(pattern + "/package.json"):
            workspace = json.loads(path.read_text())
            if workspace["name"] == "@tldraw/logseq":
                del workspace["devDependencies"]["shadow-cljs"]
                path.write_text(json.dumps(workspace))
            manifests.append(workspace)
elif target == "excalidraw":
    # The library uses webpack. Its declaration build reads Vite's client types.
    dev = manifest["devDependencies"]
    for name in list(dev):
        if name.startswith(("vite", "@vite")) and name != "vite-plugin-svgr":
            del dev[name]
else:
    raise ValueError(target)
resolutions = {name.removeprefix("**/"): version for name, version in manifest.get("resolutions", {}).items()}
lock = Path("yarn.lock")
text = lock.read_text()
if target == "root":
    # The desktop build consumes the web implementation of send-intent.
    text = text.replace('    "@capacitor/cli" "^5.0.0"\n', '')
header, *blocks = text.strip().split("\n\n")
if target == "root":
    # Root resolutions include Yarn's parent-qualified selectors.
    # Preserve them and drop the three CLI-only lock entries.
    excluded = ('"@capacitor/cli@', 'shadow-cljs@', 'shadow-cljs-jar@')
    lock.write_text("\n\n".join([header] + [block for block in blocks if not block.startswith(excluded)]) + "\n")
    Path("package.json").write_text(json.dumps(manifest))
    sys.exit(0)
by_selector = {}
children = []
for index, block in enumerate(blocks):
    lines = block.strip().splitlines()
    for selector in next(csv.reader([lines[0].removesuffix(":")], skipinitialspace=True)):
        by_selector[selector] = index
    children.append([shlex.split(line) for line in lines[1:] if line.startswith("    ")])

pending = list(resolutions.items())
for package in manifests:
    for field in ("dependencies", "devDependencies", "optionalDependencies"):
        pending.extend(package.get(field, {}).items())
workspaces = {package["name"] for package in manifests[1:]}
used = set()
while pending:
    name, requested = pending.pop()
    if name in workspaces:
        continue
    selector = name + "@" + resolutions.get(name, requested)
    index = by_selector[selector]
    if index not in used:
        used.add(index)
        pending.extend(children[index])
lock.write_text("\n\n".join([header] + [block for i, block in enumerate(blocks) if i in used]) + "\n")
Path("package.json").write_text(json.dumps(manifest))

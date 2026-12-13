"""Stage the compiled DB app without the release's Electron or node_modules."""
import json
from pathlib import Path
import re
import struct
import sys
from zipfile import ZipFile


def extract(files, target):
    target.mkdir()
    for name, entry in files.items():
        if name in ("", ".", "..", "node_modules") or "/" in name:
            raise ValueError(name)
        path = target / name
        if "files" in entry:
            extract(entry["files"], path)
        elif path.suffix != ".map":
            start = payload + int(entry["offset"])
            path.write_bytes(asar[start:start + entry["size"]])


def replace(path, pattern, replacement, expected):
    content, count = re.subn(pattern, replacement, path.read_bytes())
    if count != expected:
        raise ValueError(f"Review {path}: expected {expected} matches, found {count}")
    path.write_bytes(content)


archive, version = sys.argv[1:]
app = Path("app")
with ZipFile(archive) as release:
    asar = release.read("resources/app.asar")

# ASAR stores two Chromium Pickles (header size and JSON) before the payload.
_, size, _, length = struct.unpack_from("<4I", asar)
payload = 8 + size
files = json.loads(asar[16:16 + length])["files"]
del files["node_modules"]
extract(files, app)
manifest = json.loads((app / "package.json").read_text())
source = json.loads(Path("resources/package.json").read_text())
if (app / "VERSION").read_text().strip() != version or any(
        pkg["version"] != version for pkg in (manifest, source)):
    raise ValueError("Logseq source and desktop versions differ")

# Preserve the existing Electron profile and E2EE keyring service across
# the launcher rename. Both are derived from productName.
manifest.update(name="logseq", productName="Logseq Beta")
(app / "package.json").write_text(json.dumps(manifest))
Path("resources/node_modules").rename(app / "node_modules")

# Empty the two goog-define values used by frontend.modules.instrumentation.
main = app / "js/main.js"
replace(main, rb'"phc_[a-zA-Z0-9_-]+"', b'""', 2)
replace(main, rb'"https://[a-f0-9]+@o[0-9]+\.ingest\.sentry\.io/[0-9]+"', b'""', 2)
# Guix manages updates. Leave the OG logseq:// handler alone.
electron = app / "electron.js"
replace(electron, rb'\w+\$\.autoUpdater\.checkForUpdates\(\)', b'Promise.resolve(null)', 2)
replace(electron, rb'\w\.setAsDefaultProtocolClient\("logseq"[^)]*\)', b'false', 2)

# The CLI and bundled worker embed their own copies of graph-lifecycle.
for script in ("logseq-cli.js", "js/logseq-cli.js", "js/db-worker-node.js"):
    replace(app / script, rb'\.userInfo\(\)\.homedir', b'.homedir()', 1)

# Chromium requests a dictionary even before Logseq applies its preferences.
# Limit the lookup to local .bdic files in the beta profile.
replace(electron, rb'^#!/usr/bin/env node\n', b"""#!/usr/bin/env node
require("electron").app.on("session-created", session => {
  const dir = require("node:path").join(require("node:os").homedir(), "dictionaries");
  session.setSpellCheckerDictionaryDownloadURL(require("node:url").pathToFileURL(dir).href + "/");
});
""", 1)

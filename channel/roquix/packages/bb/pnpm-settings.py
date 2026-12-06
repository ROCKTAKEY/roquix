"""Translate bb's pnpm workspace settings and patch digests for pnpm 12."""

import hashlib
import json
from pathlib import Path

import yaml

lock = Path("pnpm-lock.yaml")
document = yaml.safe_load(lock.read_bytes())
workspace = Path("pnpm-workspace.yaml")
settings = yaml.safe_load(workspace.read_bytes())
manifest = Path("package.json")
package = json.loads(manifest.read_text())
settings.update(package.pop("pnpm"))
manifest.write_text(json.dumps(package))
# Guix installs the frozen workspace before running any build scripts.
settings["verifyDepsBeforeRun"] = False
# The Guix input and each archive have already been verified. pnpm 12
# otherwise requests registry metadata even for a frozen offline install.
settings["trustLockfile"] = True
workspace.write_text(yaml.safe_dump(settings, sort_keys=False))
lock_text = yaml.safe_dump(document, sort_keys=False)
for patch in document["patchedDependencies"].values():
    content = Path(patch["path"]).read_text().encode()
    lock_text = lock_text.replace(patch["hash"], hashlib.sha256(content).hexdigest())
lock.write_text(lock_text)

"""Resolve pinned Git crates using the sources provided by Guix."""
from pathlib import Path
import re
import tomllib

# Rune uses unpublished path dependencies and assets from sibling directories.
rune = Path("../rune")
members = {}
for manifest in rune.rglob("Cargo.toml"):
    package = tomllib.loads(manifest.read_text()).get("package", {})
    if "name" in package:
        members[package["name"]] = manifest.parent.resolve()

lock = Path("Cargo.lock")
versions = {p["name"]: p["version"]
            for p in tomllib.loads(lock.read_text())["package"]
            if p.get("source", "").startswith("git+")}

dependency = re.compile(
    r'^(?P<name>[\w-]+) = \{ git = "https://github.com/[\w-]+/'
    r'(?P<repo>[\w-]+)(?:\.git)?", rev = "[0-9a-f]{40}"', re.MULTILINE
)

def guix_dependency(match):
    name, repo = match.group("name", "repo")
    if repo == "rune":
        return f'{name} = {{ path = "{members[name]}"'
    return f'{name} = {{ version = "={versions[name]}"'

for file in ("Cargo.toml", "crates/office-preview/Cargo.toml",
             "../rune/crates/rune-luau/Cargo.toml"):
    manifest = Path(file)
    manifest.chmod(0o644)
    content = manifest.read_text()
    if file == "Cargo.toml":
        # The vendor directory already contains the pinned yrs fork.
        content = re.sub(r'^yrs = \{ git = "https://github.com/openooxml/y-crdt[^\n]+\n',
                         "", content, flags=re.MULTILINE)
    manifest.write_text(dependency.sub(guix_dependency, content))

# Cargo packages the other Git workspaces as registry-format crates.
registry = 'source = "registry+https://github.com/rust-lang/crates.io-index"'
content = re.sub(r'^source = "git\+https://github.com/anomalyco/rune[^"]+"\n',
                 "", lock.read_text(), flags=re.MULTILINE)
content = re.sub(r'^source = "git\+[^"]+"', registry, content, flags=re.MULTILINE)
lock.write_text(re.sub(r'^checksum = "[0-9a-f]+"\n', "", content, flags=re.MULTILINE))

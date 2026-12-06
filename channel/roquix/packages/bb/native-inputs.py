"""Remove binary npm payloads and install source-built WASM in their JS loaders."""

import base64
import hashlib
import os
import re
import sys
from pathlib import Path

_, lexer_dir, http_dir, onig_dir, tsx_dir, http6_dir, action, root = sys.argv
lexer, http, onig = map(Path, (lexer_dir, http_dir, onig_dir))
# Bundled copies (in Vite and the portable diff worker, for example) have
# different filenames but contain the same upstream module.
modules = {
    "b96063c7ce14045f91f17489d8b30a2bf5129308bd801d7dde715579d16d0e21": Path(http6_dir) / "llhttp.wasm",
    "989f2025b23e92ae5093ceb357093df7bdf2e1e7f1f1bf383b0a4dc69a78151d": Path(http6_dir) / "llhttp_simd.wasm",
    "703eb31ab5a3221bdb7b8f1282392ab51bbaa73a1b90ecbbfe7e8b189769fd68": Path(tsx_dir) / "lexer.wasm",
    "6f046f5b5d981e948619b963ba528ac4f19a0a9d1f50672812fee6dbe16c2010": lexer / "lexer.wasm",
    "756bc5d6f0a8554bb5a0ddcf4eea4c8e1d92a7d749a9aae2407883b39c57683f": lexer / "lexer.min.wasm",
    "57184a16144b5bc880e29105fa35d75c93dd318563e1b743e110de845e2ab661": http / "llhttp.wasm",
    "2434215e1f7fa0163f22ce895ddbeb83984fa0aa51e123164e053213e5aca028": http / "llhttp_simd.wasm",
    "fd885c2d12e5951e59d761ebd4a006e06254b1491fd6f530c92b69fb4d8d77d9": onig / "onig.wasm",
}
payload = re.compile(rb"AGFzbQ[A-Za-z0-9+/=]{24,}")
allowed = {hashlib.sha256(p.read_bytes()).hexdigest() for p in modules.values()}


def replace_wasm(match):
    encoded = match.group()
    data = base64.b64decode(encoded)
    digest = hashlib.sha256(data).hexdigest()
    if digest in modules:
        return base64.b64encode(modules[digest].read_bytes())
    # Refuse unknown embedded modules in the application that will ship.
    if digest in allowed:
        return encoded
    if action == "check":
        raise ValueError(f"Unaccounted WebAssembly in {path}: {digest}")
    # Optional npm dependencies embed modules even on platforms where they
    # never run. Make an attempted instantiation of such a module fail.
    return b"BB_UNBUILT_WASM_" + digest.encode()


for directory, _, files in os.walk(root):
    for name in files:
        path = Path(directory, name)
        if path.is_symlink():
            continue
        with path.open("rb") as stream:
            header = stream.read(4)
        is_binary = (
            header in (b"\x7fELF", b"\0asm", b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe")
            or header.startswith(b"MZ")
        )
        if is_binary and action == "prepare":
            path.unlink()
        elif is_binary and action == "prepare-build":
            # node-inputs has already stripped upstream binaries. Its source-built
            # tools must remain executable during the application build.
            continue
        elif is_binary and (header != b"\x7fELF" or name not in {
            "watcher.node", "pty.node", "better_sqlite3.node", "fs-native-extensions.node"
        }):
            raise ValueError(f"Unexpected executable format in installed application: {path}")
        elif path.suffix in {".js", ".mjs", ".cjs", ".map"}:
            original = path.read_bytes()
            if action == "check" and b"BB_UNBUILT_WASM_" in original:
                raise ValueError(f"Application references an unbuilt WebAssembly module in {path}")
            if b"AGFzbQ" in original:
                updated = payload.sub(replace_wasm, original)
                if updated != original:
                    if action == "check":
                        raise ValueError(f"Unrebuilt WebAssembly in {path}")
                    # pnpm hardlinks dependencies to its integrity-checked store.
                    mode = path.stat().st_mode
                    path.unlink()
                    path.write_bytes(updated)
                    path.chmod(mode)

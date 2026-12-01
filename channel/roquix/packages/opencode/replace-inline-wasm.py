"""Replace one npm module's inlined Wasm, retaining its public loader API."""
import base64
from pathlib import Path
import re
import sys

source, *loaders = map(Path, sys.argv[1:])
module = source.read_bytes()
if not module.startswith(b"\0asm\x01\0\0\0"):
    raise ValueError(f"invalid WebAssembly module: {source}")
encoded = base64.b64encode(module)
# The portable diff worker bundles two different modules; identify each by
# the bytes in its own loader so replacement is independent of their order.
[original] = re.findall(rb"AGFzbQ[A-Za-z0-9+/=]{40,}", loaders[0].read_bytes())
for loader in loaders:
    data = loader.read_bytes()
    count = data.count(original)
    if count != 1:
        raise ValueError(f"expected one inlined WebAssembly module in {loader}, found {count}")
    loader.write_bytes(data.replace(original, encoded))

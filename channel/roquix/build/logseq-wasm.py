"""Install source-built codecs in the bundles copied by Logseq's gulp build."""

import base64
import hashlib
from pathlib import Path
import re
import shutil
import sys

assets = Path("static/js")
pica, openjpeg = map(Path, sys.argv[1:])

# Both the main thread and the inline worker carry a copy of Pica's filters.
filters = {
    "d3ed41cd8d8530fff15cccbd4bb2d1759d8001985f4480db473687bf8eca961d": "convolve",
    "c523bb5dec3c3ae4118d4312d156db0e3f55192e367e82bbcdbd729af5c3e940": "unsharp_mask",
}
counts = dict.fromkeys(filters.values(), 0)


def rebuild_filter(match):
    digest = hashlib.sha256(base64.b64decode(match[0], validate=True)).hexdigest()
    name = filters[digest]
    counts[name] += 1
    return base64.b64encode((pica / (name + ".wasm")).read_bytes()).decode("ascii")


for bundle in (assets / "excalidraw-assets").glob("vendor-*.js"):
    source = bundle.read_text()
    result = re.sub(r"AGFzbQE[A-Za-z0-9+/=]+", rebuild_filter, source)
    if result != source:
        bundle.write_text(result)
if set(counts.values()) != {2}:
    raise ValueError(f"Unexpected Pica filter counts: {counts}")

pdf = assets / "pdfjs"
worker = pdf / "pdf.worker.mjs"
source = worker.read_text()
start = source.index(";// CONCATENATED MODULE: ./external/openjpeg/openjpeg.js")
end = source.index(";// CONCATENATED MODULE: ./src/core/jpx.js", start)
shutil.copyfile(openjpeg / "openjpeg.js", pdf / "openjpeg.mjs")
# The concatenated decoder is inside webpack's function. Module imports
# belong in the surrounding ES module scope.
worker.write_text('import openjpeg from "./openjpeg.mjs";\n' + source[:start] + source[end:])

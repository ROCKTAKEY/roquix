"""Build the Wasm, JavaScript-only, and CommonJS entries of es-module-lexer."""
import base64
from pathlib import Path
import re
from shutil import copyfile
from subprocess import run
import sys

output = Path(sys.argv[1])
dist = output / "dist"
dist.mkdir(parents=True)
recipe = Path("chompfile.toml")
if not recipe.exists():
    recipe = Path("Makefile")
# The 0.9.3 header declares an unused parameter absent from the implementation.
header = Path("src/lexer.h")
if "bool parse (uint32_t point);" in header.read_text() and "bool parse ()" in Path("src/lexer.c").read_text():
    header.write_text(header.read_text().replace("bool parse (uint32_t point);", "bool parse (void);"))
flags = re.search(r"--export=parse[^\s\x22]+", recipe.read_text()).group()
run(["emcc", "src/lexer.c", "-Oz", "-flto", "--no-entry",
     "-Wl,-z,stack-size=13312,--no-entry,--strip-all," + flags,
     "-sSTANDALONE_WASM=1", "-sALLOW_MEMORY_GROWTH=1", "-o", "lexer.wasm"], check=True)
source = Path("src/lexer.ts")
if source.exists():
    run(["tsc", "--noCheck", "--declaration", "--target", "es2020", "--module", "esnext",
         "--outDir", "generated", str(source)], check=True)
    source = Path("generated/lexer.js")
    types = Path("generated/lexer.d.ts")
else:
    source = Path("src/lexer.js")
    types = Path("types/lexer.d.ts")
wrapper = source.read_text()
assert wrapper.count("WASM_BINARY") == 1
esm = wrapper.replace("WASM_BINARY", base64.b64encode(Path("lexer.wasm").read_bytes()).decode())
(dist / "lexer.js").write_text(esm)
run(["tsc", "--allowJs", "--noCheck", "--target", "es2020", "--module", "commonjs",
     "--outDir", "cjs", str(dist / "lexer.js")], check=True)
copyfile("cjs/lexer.js", dist / "lexer.cjs")
run(["wasm2js", "lexer.wasm", "-O", "-o", str(dist / "lexer-backend.js")], check=True)
prefix = re.split(r"(?:const getWasmBytes|export const init\s*=)", wrapper, maxsplit=1)[0]
(dist / "lexer.asm.js").write_text("import * as backend from './lexer-backend.js';\n" +
                                    prefix + "\nwasm = backend;\n")
(output / "types").mkdir()
copyfile(types, output / "types/lexer.d.ts")
for name in ["lexer.js", "package.json", "LICENSE", "README.md"]:
    copyfile(name, output / name)

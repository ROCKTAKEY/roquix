"""Build the web-tree-sitter runtime and the side modules loaded by OpenTUI."""
import re
import subprocess
import sys
from pathlib import Path


def run(*args, cwd=None):
    subprocess.run(args, cwd=cwd, check=True)


output = Path(sys.argv[1])
output.mkdir(parents=True)
binding = Path("lib/binding_web")
lib = binding / "lib"
exports = [
    "_" + name
    for path in (Path("lib/src/wasm/stdlib-symbols.txt"), lib / "exports.txt")
    for name in re.findall(r'"([^"]+)"', path.read_text())
]
# Match the public functions, memory layout, and loader hooks of v0.25.10's
# xtask/src/build_wasm.rs. Each loader must match its Emscripten module.
for fmt, suffix, extension in (("esm", "mjs", "js"), ("cjs", "cjs", "cjs")):
    run("emcc", "-O3", "--minify", "0", "-std=c11", "-fno-exceptions",
        "-sMODULARIZE=1", "-sMAIN_MODULE=2", "-sALLOW_MEMORY_GROWTH=1",
        "-sINITIAL_MEMORY=33554432", "-sSUPPORT_BIG_ENDIAN=1", "-sFILESYSTEM=0",
        "-sNODEJS_CATCH_EXIT=0", "-sNODEJS_CATCH_REJECTION=0",
        "-sEXPORTED_FUNCTIONS=" + ",".join(exports),
        "-sEXPORTED_RUNTIME_METHODS=AsciiToString,stringToUTF8,UTF8ToString,lengthBytesUTF8,stringToUTF16,loadWebAssemblyModule,getValue,setValue",
        "-sEXPORT_ES6=" + str(int(fmt == "esm")), "-Dfprintf(...)=", "-DNDEBUG=",
        "-D_POSIX_C_SOURCE=200112L", "-D_DEFAULT_SOURCE=", "-D_DARWIN_C_SOURCE=",
        "-Ilib/src", "-Ilib/include", "--js-library", lib / "imports.js",
        "--pre-js", lib / "prefix.js", "-o", lib / ("tree-sitter." + suffix),
        "lib/src/lib.c", lib / "tree-sitter.c")
    run("esbuild", "src/index.ts", "--bundle", "--platform=node", "--keep-names",
        "--format=" + fmt, "--resolve-extensions=.ts,.js,." + suffix,
        "--outfile=" + str(output / ("tree-sitter." + extension)), cwd=binding)
(output / "tree-sitter.wasm").write_bytes((lib / "tree-sitter.wasm").read_bytes())

grammars = {
    "javascript": ("javascript", "."),
    "typescript": ("typescript", "typescript"),
    "tsx": ("typescript", "tsx"),
    "zig": ("zig", "."),
    "markdown": ("markdown", "tree-sitter-markdown"),
    "markdown_inline": ("markdown", "tree-sitter-markdown-inline"),
}
for language, (project, directory) in grammars.items():
    src = Path("grammars", project, directory, "src")
    run("emcc", "-Os", "-sSIDE_MODULE=2", "-fno-exceptions", "-fvisibility=hidden",
        "-sEXPORTED_FUNCTIONS=_tree_sitter_" + language, "-I.", "parser.c",
        *sorted(src.name for src in src.glob("scanner.*") if src.suffix in (".c", ".cc")),
        "-o", output / ("tree-sitter-" + language + ".wasm"), cwd=src)

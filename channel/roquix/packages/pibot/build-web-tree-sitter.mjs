// Compile the parser runtime and its paired Emscripten loader with the exports
// used by tree-sitter v0.27.1's crates/xtask/src/build_wasm.rs.
import { execFileSync } from "node:child_process";
import { readFileSync, copyFileSync } from "node:fs";
import { resolve } from "node:path";

const [esbuild, destination] = process.argv.slice(2);
const library = "lib/binding_web/lib";
const exported = ["lib/src/wasm-stdlib/imports.txt", library + "/exports.txt"]
  .flatMap(file => readFileSync(file, "utf8").match(/"[^"]+"/g))
  .map(entry => "_" + JSON.parse(entry));
const methods = [
  "AsciiToString", "stringToUTF8", "UTF8ToString", "lengthBytesUTF8",
  "stringToUTF16", "loadWebAssemblyModule", "getValue", "setValue", "HEAPF32",
  "HEAPF64", "HEAP_DATA_VIEW", "HEAP8", "HEAPU8", "HEAP16", "HEAPU16",
  "HEAP32", "HEAPU32", "HEAP64", "HEAPU64", "LE_HEAP_STORE_I64",
];
for (const [format, suffix, ext] of [["esm", "mjs", "js"], ["cjs", "cjs", "cjs"]]) {
  execFileSync("emcc", [
    "-O3", "--minify", "0", "-std=c11", "-fno-exceptions",
    "-sMODULARIZE=1", "-sMAIN_MODULE=2", "-sALLOW_MEMORY_GROWTH=1",
    "-sINITIAL_MEMORY=33554432", "-sSUPPORT_BIG_ENDIAN=1", "-sFILESYSTEM=0",
    "-sNODEJS_CATCH_EXIT=0", "-sNODEJS_CATCH_REJECTION=0",
    "-sEXPORTED_FUNCTIONS=" + exported.join(","),
    "-sEXPORTED_RUNTIME_METHODS=" + methods.join(","),
    "-sEXPORT_ES6=" + Number(format === "esm"),
    "-Dfprintf(...)=", "-Dprintf(...)=", "-DNDEBUG", "-D_POSIX_C_SOURCE=200112L",
    "-D_DEFAULT_SOURCE", "-D_BSD_SOURCE", "-D_DARWIN_C_SOURCE",
    "-Ilib/src", "-Ilib/include", "--js-library", library + "/imports.js",
    "--pre-js", library + "/prefix.js", "-o", library + "/web-tree-sitter." + suffix,
    "lib/src/lib.c", library + "/tree-sitter.c",
  ], { stdio: "inherit" });
  execFileSync(esbuild, [
    "src/index.ts", "--bundle", "--platform=node", "--keep-names",
    "--format=" + format, "--resolve-extensions=.ts,.js,." + suffix,
    ...(format === "cjs" ? ["--footer:js=module.exports.default = module.exports;"] : []),
    "--outfile=" + resolve(destination, "web-tree-sitter." + ext),
  ], { cwd: "lib/binding_web", stdio: "inherit" });
}
copyFileSync(library + "/web-tree-sitter.wasm", destination + "/web-tree-sitter.wasm");

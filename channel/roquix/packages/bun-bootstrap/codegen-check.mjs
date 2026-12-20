// Check the modules before the native JavaScriptCore build. Node cannot
// execute JSC intrinsics, but can parse them as ordinary identifiers.
import assert from "node:assert/strict";
import { globSync, readFileSync } from "node:fs";
import { Script } from "node:vm";

const header = readFileSync("codegen/InternalModuleRegistry+numberOfModules.h", "utf8");
const count = Number(header.match(/#define BUN_NATIVE_MODULE_START_INDEX (\d+)/)[1]);
const modules = globSync("js/**/*.js");
assert(count > 0);
assert.equal(modules.length, count);
for (const filename of modules) {
  const code = readFileSync(filename, "utf8");
  assert(code.length > 0, filename);
  new Script(code.replace(/@([a-zA-Z_$])/g, "__$1"), { filename });
}
console.log("Parsed " + count + " internal modules");

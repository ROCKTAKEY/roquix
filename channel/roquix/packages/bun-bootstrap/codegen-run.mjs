// Only the four codegen_bun edges need an adapter. All other generators
// already support Node's native TypeScript loader.
import { execFileSync } from "node:child_process";
const [command, file, ...args] = process.argv.slice(2);
const run = (program, argv) => execFileSync(program, argv, { stdio: "inherit" });

if (command === "build") {
  run("esbuild", ["--bundle", file, ...args]);
} else if (command === "run" && file === "build-fallbacks") {
  run(process.execPath, ["build-fallbacks.ts", ...args]);
} else if (command === "run" && /\/(bake-codegen|bundle-modules)\.ts$/.test(file)) {
  run("esbuild", [
    file, "--bundle", "--format=esm", "--platform=node",
    "--define:import.meta.main=false", "--define:import.meta.dir=import.meta.dirname",
    '--banner:js=import {createRequire} from "node:module"; const require=createRequire(import.meta.url);',
    "--outfile=" + file + ".mjs",
  ]);
  run(process.execPath, ["--import", import.meta.dirname + "/codegen-shim.mjs", file + ".mjs", ...args]);
} else {
  throw new Error("Unsupported code generator " + command + " " + file);
}

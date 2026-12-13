import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { test } from "node:test";
import {
  mkdtempSync,
  mkdirSync,
  writeFileSync,
  readFileSync,
  existsSync,
  rmSync,
  chmodSync,
} from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
const channel = fileURLToPath(new URL("../channel", import.meta.url));
const driver = fileURLToPath(
  new URL("./t3code-dependencies-driver.scm", import.meta.url),
);
const installOfficeSources = (target, source) =>
  execFileSync("guix", [
    "repl",
    "-L",
    channel,
    "--",
    driver,
    "office",
    target,
    source,
  ]);

test("Office consumers resolve source code with its newly generated WASM bindings", () => {
  const root = mkdtempSync(path.join(tmpdir(), "t3code-wasm-"));
  const write = (file, data) => {
    mkdirSync(path.dirname(path.join(root, file)), { recursive: true });
    writeFileSync(path.join(root, file), data);
  };
  try {
    const manifest = {
      name: "@betteroffice/docx",
      version: "0.5.1",
      exports: {
        ".": {
          types: "./dist/core.d.mts",
          import: "./dist/core.mjs",
          default: "./dist/core.mjs",
        },
      },
      imports: {
        "#session-worker": {
          node: "./dist/sessionWorker.node.mjs",
          default: "./dist/sessionWorker.missing.mjs",
        },
      },
      main: "./dist/core.mjs",
      dependencies: { peer: "1" },
      peerDependencies: { "@betteroffice/fonts": "workspace:^0" },
    };
    write("source/package.json", JSON.stringify(manifest));
    write("source/LICENSE", "License");
    write("source/README.md", "Readme");
    write(
      "source/src/core.ts",
      "export { initSync } from './wasm/generated/module.js';",
    );
    write("source/src/wasm/generated/module.js", "new bindings");
    write("source/src/yrs/sessionWorker.node.ts", "export {};");
    write("source/src/yrs/sessionWorker.missing.ts", "export {};");
    write("source/src/yrs/residentEngineWorker.ts", "export {};");
    write(
      "source/src/yrs/docxWorker.mjs",
      "import './residentEngineWorker.ts';",
    );
    write(
      "source/src/yrs/residentEngineWorkerClient.ts",
      "new Worker(new URL('./docxWorker.mjs', import.meta.url));",
    );
    write("source/shared/media.ts", "export const limit = 42;");
    write(
      "source/src/docx/media.ts",
      "export { limit } from '../../../../shared/media';",
    );
    write(
      "source/src/wasm/generated/module_bg.wasm",
      Buffer.from([0, 97, 115, 109, 1, 0, 0, 0]),
    );
    chmodSync(path.join(root, "source/src/yrs"), 0o555);
    installOfficeSources(path.join(root, "target"), path.join(root, "source"));
    const installed = JSON.parse(
      readFileSync(path.join(root, "target/package.json")),
    );
    assert.deepEqual(
      Object.keys(installed.exports["."]),
      Object.keys(manifest.exports["."]),
    );
    assert.equal(installed.exports["."].import, "./src/core.ts");
    assert.equal(installed.exports["."].types, "./src/core.ts");
    assert.deepEqual(installed.imports["#session-worker"], {
      node: "./src/yrs/sessionWorker.node.ts",
      default: "./src/yrs/sessionWorker.missing.ts",
    });
    assert.deepEqual(installed.dependencies, { peer: "1" });
    assert.equal(installed.peerDependencies["@betteroffice/fonts"], "^0");
    assert.equal(
      readFileSync(
        path.join(root, "target/src/wasm/generated/module.js"),
        "utf8",
      ),
      "new bindings",
    );
    assert.ok(!existsSync(path.join(root, "target/dist")));
    assert.ok(existsSync(path.join(root, "target/src/yrs/docxWorker.mjs")));
    assert.match(
      readFileSync(
        path.join(root, "target/src/yrs/residentEngineWorkerClient.ts"),
        "utf8",
      ),
      /docxWorker\.mjs/,
    );
    assert.equal(
      readFileSync(path.join(root, "target/src/docx/media.ts"), "utf8"),
      "export { limit } from '../../shared/media';",
    );
    assert.ok(existsSync(path.join(root, "target/shared/media.ts")));
  } finally {
    for (const tree of ["source", "target"]) {
      const directory = path.join(root, tree, "src/yrs");
      if (existsSync(directory)) chmodSync(directory, 0o755);
    }
    rmSync(root, { recursive: true, force: true });
  }
});

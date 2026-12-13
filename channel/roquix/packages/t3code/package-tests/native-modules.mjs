// Native dependency probe shared by the Desktop and CLI installed checks.
// Arguments select the application tree, native contract, and optional workspace.
// Resolving from that workspace and making native calls exercises the installed
// JavaScript/native boundary, including peer dependencies and runtime linking,
// which successful bundling alone cannot verify. Callers supply a temporary HOME.

import assert from "node:assert/strict";
import { writeFileSync, mkdirSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";

const [application, name, workspace = ["fff", "onnx"].includes(name) ? "server" : "desktop"] = process.argv.slice(2);
const load = createRequire(path.join(application, "apps", workspace, "package.json"));

// These calls cross the installed JS/native boundary using the packaged runtime.
// No desktop session or real credential store is needed.
switch (name) {
  case "fff": {
    const project = path.join(process.env.HOME, "project");
    mkdirSync(project);
    writeFileSync(path.join(project, "guix-native-contract.txt"), "fixture");
    const { FileFinder } = load("@ff-labs/fff-node");
    const result = FileFinder.create({ basePath: project });
    assert.ok(result.ok, JSON.stringify(result));
    const finder = result.value;
    try {
      const scan = await finder.waitForScan(5000);
      assert.ok(scan.ok && scan.value);
      const search = finder.fileSearch("guix-native-contract");
      assert.ok(search.ok);
      assert.ok(
        search.value.items.some((item) => item.relativePath === "guix-native-contract.txt"),
      );
    } finally {
      finder.destroy();
    }
    break;
  }
  case "onnx": {
    const ort = load("onnxruntime-node");
    // One float goes through a single ONNX Identity node (IR 8, opset 13).
    const model = Buffer.from("CAg6OgoQCgF4EgF5IghJZGVudGl0eRIEdGVzdFoPCgF4EgoKCAgBEgQKAggBYg8KAXkSCgoICAESBAoCCAFCAhAN", "base64");
    const session = await ort.InferenceSession.create(model, { executionProviders: ["cpu"] });
    try {
      const { y } = await session.run({ x: new ort.Tensor("float32", Float32Array.of(3), [1]) });
      assert.deepEqual(Array.from(y.data), [3]);
    } finally {
      await session.release();
    }
    break;
  }
  case "ffi": {
    const ffiLoad = workspace === "server"
      ? createRequire(load.resolve("@ff-labs/fff-node"))
      : load;
    const { open, load: call, close, DataType } = ffiLoad("ffi-rs");
    open({ library: "libc", path: "libc.so.6" });
    try {
      assert.equal(
        call({
          library: "libc",
          funcName: "strlen",
          retType: DataType.U64,
          paramsType: [DataType.String],
          paramsValue: ["guix"],
        }),
        4,
      );
    } finally {
      close("libc");
    }
    break;
  }
  case "keyring": {
    const { Entry, AsyncEntry } = load("@napi-rs/keyring");
    assert.equal(typeof Entry.prototype.getPassword, "function");
    assert.equal(typeof AsyncEntry.prototype.getPassword, "function");
    break;
  }
  case "xa11y": {
    const { _makeTestLocator } = load("@crowecawcaw/xa11y");
    const element = await _makeTestLocator().descendant('button[name="Back"]').element();
    assert.equal(element.name, "Back");
    assert.equal(element.role, "button");
    break;
  }
  default:
    throw new Error(`Unknown native contract: ${name}`);
}
process.stdout.write("native-contract-ok");

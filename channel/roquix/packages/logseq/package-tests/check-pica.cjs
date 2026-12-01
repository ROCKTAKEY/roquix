// Pica shares linear memory with JavaScript and puts the first pixel at zero.
const assert = require("node:assert/strict");
const fs = require("node:fs");

function loadFilter(name) {
  const memory = new WebAssembly.Memory({ initial: 1 });
  const pixels = new Uint8Array(memory.buffer, 0, 24);
  for (let i = 0; i < pixels.length; i++) pixels[i] = i * 77 + 38;
  const module = new WebAssembly.Module(fs.readFileSync(name + ".wasm"));
  const { exports } = new WebAssembly.Instance(module, { env: { memory, exp: Math.exp } });
  return { pixels, exports };
}

const resize = loadFilter("convolve");
// Keep two columns and average the two rows with fixed-point coefficients.
new Int16Array(resize.pixels.buffer, 120, 6).set([0, 1, 16384, 1, 1, 16384]);
new Int16Array(resize.pixels.buffer, 160, 4).set([0, 2, 8192, 8192]);
resize.exports.convolveHV(120, 160, 60, 3, 2, 2, 1);
assert.deepEqual([...resize.pixels.subarray(0, 8)], [116, 65, 142, 91, 168, 117, 194, 143]);

const sharpen = loadFilter("unsharp_mask");
sharpen.exports.hsv_v16(0, 40, 3, 2);
sharpen.exports.blurMono16(40, 60, 80, 100, 180, 3, 2, 1.3);
sharpen.exports.unsharp(0, 0, 40, 60, 3, 2, 100, 0);
assert.deepEqual([...sharpen.pixels], [
  35, 107, 178, 13, 94, 175, 255, 65, 144, 222, 41, 117,
  183, 14, 87, 169, 255, 69, 149, 221, 39, 110, 181, 17,
]);

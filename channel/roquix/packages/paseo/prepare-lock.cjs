// Run in the pinned Paseo source tree before importing or installing the lock.
const fs = require("node:fs");
const path = require("node:path");

const lock = JSON.parse(fs.readFileSync("package-lock.json", "utf8"));
const excluded = new Set(["@expo/logger", "@expo/steps"]);
for (const location of Object.keys(lock.packages)) {
  const name = location.split("node_modules/").pop();
  if (/^@anthropic-ai\/claude-agent-sdk(?:-|$)/.test(name)) excluded.add(name);
}

function removeDependencies(manifest) {
  for (const field of ["dependencies", "devDependencies", "optionalDependencies", "peerDependencies"]) {
    for (const name of excluded) delete manifest[field]?.[name];
  }
}

for (const [location, record] of Object.entries(lock.packages)) {
  if (location.split("node_modules/").some(name => excluded.has(name.replace(/\/$/, "")))) {
    delete lock.packages[location];
    continue;
  }
  removeDependencies(record);
  if (!location.includes("node_modules/")) {
    const file = path.join(location, "package.json");
    const manifest = JSON.parse(fs.readFileSync(file, "utf8"));
    removeDependencies(manifest);
    fs.writeFileSync(file, JSON.stringify(manifest, null, 2) + "\n");
  }
}
fs.writeFileSync("package-lock.json", JSON.stringify(lock, null, 2) + "\n");

// Compatibility surface used by bundle-modules.ts and bake-codegen.ts.
// The native rebuild runs both scripts with Bun's own bundler.
import { existsSync, globSync } from "node:fs";
import { resolve } from "node:path";
import { spawnSync } from "node:child_process";
import { createRequire } from "node:module";
const require = createRequire(import.meta.url);
const ts = require(process.cwd() + "/node_modules/typescript");
globalThis.Bun = {
  env: process.env,
  sleep: (ms) => new Promise((r) => setTimeout(r, ms)),
  resolveSync: (s, f) =>
    [".ts", ".js", ""].map((ext) => resolve(f, s + ext)).find(existsSync) ??
    require.resolve(s, { paths: [f] }),
  Glob: class {
    constructor(pattern) {
      this.pattern = pattern;
    }
    scanSync() {
      return globSync(this.pattern);
    }
  },
  Transpiler: class {
    scan(input) {
      let js = ts.transpileModule(input, {
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ESNext,
        },
      }).outputText;
      let f = ts.createSourceFile("x.js", js, ts.ScriptTarget.Latest);
      return {
        imports: f.statements
          .filter(ts.isImportDeclaration)
          .map((s) => ({
            kind: "import-statement",
            path: s.moduleSpecifier.text,
          })),
        exports: f.statements.flatMap((s) =>
          ts.isExportAssignment(s)
            ? ["default"]
            : ts.isExportDeclaration(s)
              ? s.exportClause?.elements?.map((x) => x.name.text) || []
              : s.modifiers?.some((x) => x.kind === ts.SyntaxKind.ExportKeyword)
                ? [
                    s.modifiers.some(
                      (x) => x.kind === ts.SyntaxKind.DefaultKeyword,
                    )
                      ? "default"
                      : s.name?.text,
                  ]
                : [],
        ),
      };
    }
  },
  spawnSync({ cmd, cwd, env }) {
    if (cmd[1] !== "build") throw new Error("Expected a build command");
    const options = new Map([
      ["--root", "--outbase="],
      ["--outdir", "--outdir="],
      ["--target", "--platform="],
      ["--define", "--define:"],
      ["--external", "--external:"],
    ]);
    const args = [];
    for (let i = 2; i < cmd.length; i++) {
      const key = cmd[i];
      if (!options.has(key)) {
        args.push(key);
        continue;
      }
      const value = cmd[++i];
      if (value === undefined) throw new Error("Missing value for " + key);
      args.push(options.get(key) + (key === "--target" && value === "bun" ? "node" : value));
    }
    const r = spawnSync(
      "esbuild",
      [
        "--bundle",
        "--format=esm",
        "--minify-syntax",
        "--minify-whitespace",
        "--legal-comments=none",
        "--loader:.svg=dataurl",
        ...args,
      ],
      { cwd, env, maxBuffer: 1e7 },
    );
    if (r.error) throw r.error;
    return {
      ...r,
      stdout: cmd[2]?.endsWith(".css")
        ? Buffer.from(JSON.stringify(r.stdout.toString()))
        : r.stdout,
      success: r.status === 0,
      exitCode: r.status,
    };
  },
  async build(o) {
    const args = [
      "--bundle",
      "--format=esm",
      "--platform=" + (o.target === "bun" ? "node" : "browser"),
      ...o.entrypoints,
      ...(o.drop ?? []).map(name => "--pure:" + name),
      ...Object.entries(o.define || {}).map(
        ([k, v]) => "--define:" + k + "=" + v,
      ),
      ...(o.conditions ? ["--conditions=" + o.conditions.join(",")] : []),
      ...(o.minify === true
        ? ["--minify"]
        : o.minify?.syntax
          ? ["--minify-syntax"]
          : []),
    ];
    const r = spawnSync("esbuild", args, { maxBuffer: 1e7 });
    if (r.error) throw r.error;
    if (r.status !== 0) throw Error(r.stderr.toString().slice(0, 750));
    return { success: true, outputs: [{ text: () => r.stdout.toString() }] };
  },
};

// TypeScript 4 builds ordered namespace bundles using the "prepend" project
// reference option. TypeScript 5 can still emit them from the same file lists.
const fs = require('node:fs');
const path = require('node:path');
const ts = require(process.argv[2]);
const output = 'lib';
function config(file) {
  const result = ts.readConfigFile(file, ts.sys.readFile);
  if (result.error) throw new Error(ts.flattenDiagnosticMessageText(result.error.messageText, '\n'));
  return result.config;
}
function files(project, result = new Set()) {
  const dir = path.dirname(project);
  const { references = [], files: sources } = config(project);
  for (const ref of references) files(path.join(dir, ref.path, 'tsconfig.json'), result);
  for (const name of sources) result.add(path.resolve(dir, name));
  return result;
}
const libraries = config('src/lib/libs.json');
for (const name of libraries.libs) {
  const dest = libraries.paths[name] || 'lib.' + name + '.d.ts';
  fs.writeFileSync(path.join(output, dest), ['header', name].map(
    f => fs.readFileSync('src/lib/' + f + '.d.ts', 'utf8')).join('\n\n'));
}
for (const project of ['typescriptServices', 'tsserverlibrary', 'tsc', 'tsserver', 'typingsInstaller', 'watchGuard', 'cancellationToken']) {
  const program = ts.createProgram([...files('src/' + project + '/tsconfig.json')], {
    target: ts.ScriptTarget.ES5, noCheck: true, types: [], preserveConstEnums: true,
    module: project === 'cancellationToken' ? ts.ModuleKind.CommonJS : ts.ModuleKind.None,
    ...(project === 'cancellationToken' ? { outDir: output } : { outFile: output + '/' + project + '.js' }),
    declaration: ['typescriptServices', 'tsserverlibrary'].includes(project), stripInternal: true,
  });
  const emitted = program.emit();
  if (emitted.emitSkipped) throw new Error('Emit failed for ' + project);
}
fs.copyFileSync('lib/typescriptServices.js', 'lib/typescript.js');
for (const name of ['typescriptServices', 'tsserverlibrary']) {
  const dest = 'lib/' + name + '.d.ts';
  let types = fs.readFileSync(dest, 'utf8').replace(/\bconst enum /g, 'enum ');
  fs.writeFileSync(dest, types + (name === 'tsserverlibrary' ? '\nexport = ts;\nexport as namespace ts;\n' : ''));
  if (name === 'typescriptServices') {
    fs.writeFileSync('lib/typescript.d.ts', types + '\nexport = ts;\n');
    fs.writeFileSync('lib/typescript_standalone.d.ts', types.replace(/declare (namespace|module) ts\b/g, 'declare module "typescript"'));
  }
}
fs.copyFileSync('src/server/typesMap.json', 'lib/typesMap.json');
const compat = fs.readFileSync('src/dynamicImportCompat/dynamicImportCompat.ts', 'utf8');
fs.writeFileSync('lib/dynamicImportCompat.js', ts.transpileModule(compat, {
  compilerOptions: { target: ts.ScriptTarget.ESNext, module: ts.ModuleKind.ESNext },
}).outputText);

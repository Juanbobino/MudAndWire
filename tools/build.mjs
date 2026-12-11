import fs from 'node:fs/promises';
import path from 'node:path';
import vm from 'node:vm';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const project = JSON.parse(await fs.readFile(path.join(root, 'src/project.json'), 'utf8'));
const args = process.argv.slice(2);
const outIndex = args.indexOf('--out');
const output = path.resolve(root, outIndex < 0 ? 'index.html' : args[outIndex + 1]);
const checkOnly = args.includes('--check');
const expected = new Set([...project.modules.map(item => item.file), ...project.support]);
if (typeof vm.SourceTextModule !== 'function') {
  throw new Error('Run with node --experimental-vm-modules tools/build.mjs');
}
const digest = value => crypto.createHash('sha256').update(value).digest('hex');
const media = new Map();
for (const item of project.media) {
  const content = await fs.readFile(path.join(root, item.file));
  if (digest(content) !== item.sha256) throw new Error(`Media changed: ${item.file}. Review the asset and update its recorded hash.`);
  media.set(item.token, `data:${item.mime};base64,${content.toString('base64')}`);
}
function embedMedia(text) {
  return text.replace(/@@asset:[^@]+@@/g, token => {
    if (!media.has(token)) throw new Error(`Unknown embedded asset ${token}`);
    return media.get(token);
  });
}
const sources = new Map();
const modules = new Map();
for (const file of expected) {
  const source = embedMedia(await fs.readFile(path.join(root, file), 'utf8'));
  sources.set(file, source);
  modules.set(file, new vm.SourceTextModule(source, { identifier: file }));
}
// Native module linking validates every import/export, including cyclic feature dependencies.
await modules.get(project.entry).link((specifier, referencing) => {
  if (!specifier.startsWith('./')) throw new Error(`External import is forbidden: ${specifier}`);
  const target = path.posix.normalize(path.posix.join(path.posix.dirname(referencing.identifier), specifier));
  if (!modules.has(target)) throw new Error(`Missing module ${target}, imported by ${referencing.identifier}`);
  return modules.get(target);
});
for (const [file, module] of modules) {
  if (module.status !== 'linked') throw new Error(`Unconnected source module: ${file}`);
}
// Flatten this intentionally small ESM subset. Feature modules have no evaluation side
// effects; composition.js calls their installers in the recorded order. Live exported
// bindings therefore remain live variables in the offline bundle, without a loader.
const order = [...project.modules.map(item => item.file), ...project.support];
let bundle = '/* Mud & Wire — generated from src/. Edit source files, then run npm run build. */\n(() => {\n"use strict";\n';
const locations = [];
for (const file of order) {
  let source = sources.get(file);
  const imports = [...source.matchAll(/^import \{[^\n]*\} from ['"][^'"\n]+['"];\r?\n/gm)];
  const dependencies = new Set(imports.map(item => item[0].match(/from ['"]([^'"]+)['"]/)[1]));
  if (dependencies.size !== modules.get(file).dependencySpecifiers.length) throw new Error(`Unsupported import syntax in ${file}`);
  source = source.replace(/^import \{[^\n]*\} from ['"][^'"\n]+['"];\r?\n/gm, '');
  source = source.replace(/^export /gm, '');
  if (/^(?:import|export)\b/m.test(source)) throw new Error(`Unsupported module syntax in ${file}`);
  const line = bundle.split('\n').length + 1;
  bundle += `\n// SOURCE: ${file}\n${source}\n`;
  locations.push({ file, firstBundleLine: line + 1, lines: source.split('\n').length });
}
bundle += '\n})();\n';
new vm.Script(bundle, { filename: 'mud-and-wire.bundle.js' });
let html = await fs.readFile(path.join(root, 'src/page.html'), 'utf8');
if ((html.match(/\/\* MW_BUNDLE \*\//g) || []).length !== 1) throw new Error('The page must contain exactly one bundle placeholder.');
// A literal closing script tag inside an asset or UI string must not close the HTML script.
html = html.replace('/* MW_BUNDLE */', () => bundle.replace(/<\/script/gi, '<\\/script'));
for (let index = 0; index < project.styles.length; index++) {
  const style = project.styles[index];
  const token = `<!-- MW_STYLE:${index} -->`;
  if (!html.includes(token)) throw new Error(`Missing style placeholder ${index}`);
  const css = await fs.readFile(path.join(root, style.file), 'utf8');
  html = html.replace(token, () => `<style${style.attrs}>\n${css.trim()}\n</style>`);
}
if (/MW_STYLE:|MW_BUNDLE|@@asset:/.test(html)) throw new Error('Unresolved build placeholder.');
const report = {
  format: 1,
  entry: project.entry,
  output: path.relative(root, output),
  bytes: Buffer.byteLength(html),
  sha256: digest(html),
  modules: modules.size,
  media: project.media.length,
  styles: project.styles.length,
  originalSha256: project.baseline.sha256,
  sources: locations
};
if (!checkOnly) {
  await fs.mkdir(path.dirname(output), { recursive: true });
  const temporary = output + '.building';
  await fs.writeFile(temporary, html);
  await fs.rename(temporary, output);
  await fs.mkdir(path.join(root, '.build'), { recursive: true });
  await fs.writeFile(path.join(root, '.build/build-report.json'), JSON.stringify(report, null, 2) + '\n');
}
console.log(`${checkOnly ? 'Checked' : 'Built'} ${report.output}: ${modules.size} linked modules, ${project.styles.length} stylesheets, ${project.media.length} embedded assets, ${report.bytes.toLocaleString()} bytes.`);

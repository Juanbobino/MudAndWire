import fs from 'node:fs/promises';
import path from 'node:path';
import http from 'node:http';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const project = JSON.parse(await fs.readFile(path.join(root, 'src/project.json'), 'utf8'));
const require = createRequire(import.meta.url);
let playwright;
try { playwright = require('playwright'); }
catch {
  try { playwright = require('/Applications/ChatGPT.app/Contents/Resources/cua_node/lib/node_modules/playwright'); }
  catch { throw new Error('Verification needs Playwright. Install it locally or set up an available Playwright browser. The game and build do not need it.'); }
}
const candidate = process.argv.slice(2).find(arg => !arg.startsWith('--')) || 'index.html';
const modulesOnly = process.argv.includes('--modules-only');
const hook = `
window.__MW_CHECK__ = {
 state: () => G,
 snapshot: () => JSON.parse(JSON.stringify(G, (key, value) => ['lastFrame','frameId'].includes(key) ? null : value === Infinity ? '__MW_INFINITY__' : value)),
 init: options => init(options), act: (action, arg) => doAct(action, arg),
 tick: dt => { mwFrameLastStep = true; tick(dt); },
 draw: () => draw(), save: () => tourSave(), load: () => tourLoad(),
 tutorial: () => tutorialStart(), skipTutorial: () => tutorialFinish(),
 move: (ids, from, to) => startMove(ids, from, to, 0),
 position: id => posOf(byId(id)), work: type => startTrenchWork(type),
 wound: id => wound(byId(id), 'verification'),
 pump: (frames, speed = 1) => { G.timeSpeed = speed; for (let i=0;i<frames;i++) { window.__mwCheckClock += 1000/60; loop(window.__mwCheckClock); } },
 raid: () => startRaid('wire'),
 cannon: (x,y,kind) => cannonAt(x,y,kind),
 campaignMorning: () => campaignMorning(),
 readSave: () => tourReadSave(),
 settings: () => settingsSnapshot()
};
`;
function instrument(html) {
  return html.replace(/(<script\b[^>]*>)([\s\S]*?)(<\/script>)/, (all, open, js, close) => {
    const body = js.includes('// SOURCE: src/') ? js.replace(/\}\)\(\);\s*$/, hook + '\n})();') : js + hook;
    return open + body + close;
  });
}
const pages = {
 '/baseline': instrument(await fs.readFile(path.resolve(root, modulesOnly ? candidate : project.baseline.file), 'utf8')),
 '/candidate': instrument(await fs.readFile(path.resolve(root, candidate), 'utf8'))
};
// Also execute the actual ESM sources, rather than testing only their flattened build.
pages['/modules'] = pages['/candidate'].replace(/<script\b[^>]*>[\s\S]*?<\/script>/, '<script type="module" src="/__check_module__.js"></script>');
const hookNames = ['G','mwFrameLastStep','tick','init','doAct','draw','tourSave','tourLoad','tutorialStart','tutorialFinish','startMove','posOf','byId','startTrenchWork','wound','loop','startRaid','cannonAt','campaignMorning','tourReadSave','settingsSnapshot'];
const owners = new Map(project.bindingOwners.map(item => [item.name, item.module]));
const hookImports = new Map();
for (const name of hookNames) {
  const file = owners.get(name);
  if (!file) throw new Error(`Unknown verification binding ${name}`);
  if (!hookImports.has(file)) hookImports.set(file, []);
  hookImports.get(file).push(name);
}
const nativeHook = [...hookImports].map(([file,names]) => `import { ${names.join(', ')} } from '/${file}';`).join('\n')
  + `\nimport { write_mwFrameLastStep } from '/src/runtime.js';\nimport '/src/main.js';\n`
  + hook.replace('mwFrameLastStep = true', 'write_mwFrameLastStep(true)');
const sourceFiles = new Map();
for (const file of [...project.modules.map(item => item.file), ...project.support]) {
  let source = await fs.readFile(path.join(root,file),'utf8');
  for (const media of project.media) if (source.includes(media.token)) {
    const bytes = await fs.readFile(path.join(root,media.file));
    source = source.replaceAll(media.token, `data:${media.mime};base64,${bytes.toString('base64')}`);
  }
  sourceFiles.set('/'+file, source);
}
const server = http.createServer((request, response) => {
  if (request.url === '/__check_module__.js' || sourceFiles.has(request.url)) {
    response.setHeader('content-type','text/javascript');
    response.end(request.url === '/__check_module__.js' ? nativeHook : sourceFiles.get(request.url)); return;
  }
  if (!pages[request.url]) { response.writeHead(404); response.end(); return; }
  response.setHeader('content-type', 'text/html'); response.end(pages[request.url]);
});
await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
const port = server.address().port;
const executablePath = process.env.MW_CHROME || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const browser = await playwright.chromium.launch({ headless: true, executablePath });
const errors = [];
const contexts = [];
try {
  for (const name of ['baseline','candidate','modules']) {
    const context = await browser.newContext({ viewport: {width:1440,height:950} });
    contexts.push(context);
    const page = await context.newPage();
    page.on('pageerror', error => errors.push(`${name}: ${error.message}`));
    await page.addInitScript(() => {
      let seed = 1931916;
      Math.random = () => { seed = (Math.imul(seed,1664525) + 1013904223) >>> 0; return seed / 4294967296; };
      window.__mwCheckClock = 1000;
      performance.now = () => window.__mwCheckClock;
      Date.now = () => 1800000000000 + window.__mwCheckClock;
      window.requestAnimationFrame = () => 1;
      window.cancelAnimationFrame = () => {};
    });
    await page.goto(`http://127.0.0.1:${port}/${name}`, {waitUntil:'domcontentloaded'});
    await page.waitForFunction(() => !!window.__MW_CHECK__);
  }
  const [before, after, native] = contexts.map(context => context.pages()[0]);
  const allPages = [before,after,native];
  let comparisons = 0;
  async function same(label, action) {
    if (action) for (const page of allPages) await page.evaluate(action);
    const snapshots = await Promise.all(allPages.map(page => page.evaluate(() => __MW_CHECK__.snapshot())));
    assert.deepEqual(snapshots[1], snapshots[0], `${label}: simulation differs`);
    assert.deepEqual(snapshots[2], snapshots[0], `${label}: native modules differ`);
    assert.deepEqual(errors, [], 'Browser errors');
    comparisons++;
    console.log(`PASS ${label}`);
  }
  await same('initial game state');
  for (const mode of ['classic','scripted']) for (const difficulty of ['reserve','line','front','verdun']) {
    for (const page of allPages) await page.evaluate(options => { __MW_CHECK__.init(options); __MW_CHECK__.act('start'); __MW_CHECK__.act('briefingClose'); }, {mode,difficulty});
    await same(`${mode}, ${difficulty}: normal startup`);
    await same(`${mode}, ${difficulty}: simulation`, () => { for(let i=0;i<100;i++) __MW_CHECK__.tick(.2); __MW_CHECK__.draw(); });
    await same(`${mode}, ${difficulty}: save/load`, () => { __MW_CHECK__.save(); __MW_CHECK__.load(); });
  }
  await same('tutorial startup', () => __MW_CHECK__.tutorial());
  await same('tutorial skip returns to regular game', () => __MW_CHECK__.skipTutorial());
  await same('new line campaign', () => { __MW_CHECK__.init({mode:'classic',difficulty:'line'}); __MW_CHECK__.act('start'); __MW_CHECK__.act('briefingClose'); });
  for (const key of ['Tab','Escape','c','Escape','r','Escape','d','Escape','t','Escape']) {
    for(const page of allPages) await page.keyboard.press(key);
    await same(`keyboard ${key}`);
  }
  await same('soldier selection', () => { const s=__MW_CHECK__.state().men.find(s=>s.alive&&s.side===0&&s.role==='line'&&s.t===0); __MW_CHECK__.act('sel',s.id); });
  await same('trench movement starts', () => { const men=__MW_CHECK__.state().men.filter(s=>s.alive&&s.side===0&&s.role==='line'&&s.t===0).slice(0,2); __MW_CHECK__.move(men.map(s=>s.id),0,1); });
  await same('movement in progress', () => {for(let i=0;i<150;i++)__MW_CHECK__.tick(.2);__MW_CHECK__.draw();});
  for (const speed of [1,2,4,8]) {
    for(const page of allPages) await page.evaluate(speed => __MW_CHECK__.pump(40,speed),speed);
    await same(`frame loop at ×${speed}`);
  }
  await same('wounded evacuation', () => {const s=__MW_CHECK__.state().men.find(s=>s.alive&&s.side===0&&s.role==='line'&&!s.wounded);__MW_CHECK__.wound(s.id);for(let i=0;i<100;i++)__MW_CHECK__.tick(.2);__MW_CHECK__.draw();});
  await same('artillery order', () => {const g=__MW_CHECK__.state();g.ui.radial=null;__MW_CHECK__.cannon(675,260,'shell');for(let i=0;i<100;i++)__MW_CHECK__.tick(.2);__MW_CHECK__.draw();});
  await same('final save/load', () => {__MW_CHECK__.save();__MW_CHECK__.load();});
  for (const page of allPages) await page.setViewportSize({width:390,height:844});
  await same('responsive redraw', () => __MW_CHECK__.draw());
  await fs.mkdir(path.join(root,'.build'), {recursive:true});
  await after.screenshot({path:path.join(root,'.build/verified-mobile.png')});
  await after.setViewportSize({width:1440,height:950});
  await after.evaluate(() => __MW_CHECK__.draw());
  await after.screenshot({path:path.join(root,'.build/verified-desktop.png')});
  console.log(`${comparisons} state comparisons passed; no browser errors.`);
} finally {
  await browser.close();
  await new Promise(resolve => server.close(resolve));
}

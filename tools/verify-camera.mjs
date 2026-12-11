// Run against the shipped file. Test-only state access is injected in memory.
import fs from 'node:fs/promises';
import path from 'node:path';
import http from 'node:http';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..'),require=createRequire(import.meta.url);
let chromium;try{({chromium}=require('playwright'))}catch{({chromium}=require('/Applications/ChatGPT.app/Contents/Resources/cua_node/lib/node_modules/playwright'))}
let html=await fs.readFile(path.join(root,'index.html'),'utf8');
const hook=`window.__CAMERA_TEST__={g:()=>G,draw:()=>draw(),scene:()=>updateScene(),depth:()=>depthRenderer,height:battlefieldGroundHeight,point:battlefieldGroundPoint,inverse:battlefieldGroundUnproject,x:trenchXAt,act:doAct,save:tourSave,load:tourLoad,pos:posOf,move:startMove,launch,screen:screenToMap,view:()=>MW_SETTINGS.battlefieldView,bullet:battlefieldBulletPoint,gun:machineGunPosition,vertical:battlefieldVerticalOffset,tick,pump:dt=>{G.seconds+=dt;simStep(dt)},artilleryPose:mwOrdnanceShellPose,paths:communicationLinkPaths};`;
html=html.replace(/(<script\b[^>]*>)([\s\S]*?)(<\/script>)/,(all,open,js,close)=>open+js.replace(/\}\)\(\);\s*$/,hook+'\n})();')+close);
const server=http.createServer((req,res)=>{res.setHeader('content-type','text/html');res.end(html)});await new Promise(r=>server.listen(0,'127.0.0.1',r));
const browser=await chromium.launch({executablePath:process.env.MW_CHROME||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless:true});
try{
 const page=await browser.newPage({viewport:{width:1440,height:940}}),errors=[];
 page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(m.type()==='warning'&&m.text().includes('trench relief unavailable'))errors.push(m.text())});
 await page.route(/https:\/\//,r=>r.abort());await page.goto('http://127.0.0.1:'+server.address().port,{waitUntil:'domcontentloaded'});
 const choice=v=>page.locator('.campaign-pause-panel [data-battlefield-view="'+v+'"]');
 let count=0;async function check(label,fn){assert.equal(await page.evaluate(fn),true,label);assert.deepEqual(errors,[]);count++;console.log('PASS '+label)}
 await page.locator('.introbox [data-act="start"]').click();await page.locator('[data-act="briefingClose"]').click();await page.locator('.head [data-act="pause"]').click();
 await page.evaluate(()=>{window.originalBattle=__CAMERA_TEST__.g();window.snapshot=JSON.stringify(originalBattle)});
 await choice('angled').click();await page.waitForFunction(()=>document.documentElement.dataset.trenchDepth==='on');
 await check('pause choice changes only presentation, preserving the same paused battle',()=>__CAMERA_TEST__.g()===originalBattle&&JSON.stringify(originalBattle)===snapshot&&!originalBattle.running);
 await check('recessed floor, raised bank and unaltered open ground',()=>{const T=__CAMERA_TEST__,x=T.x(2,212);return T.height(x,212)<-12&&T.height(x+20,212)>0&&T.height(500,260)===0});
 await check('floor coordinates and targeting invert the same projected surface',()=>{const T=__CAMERA_TEST__;return [0,1,2,3,4,5].every(t=>{const p={x:T.x(t,212),y:212},back=T.inverse(T.point(p.x,p.y));return Math.hypot(back.x-p.x,back.y-p.y)<.8})});
 await check('trench troops stand on the lower floor without changing their positions',()=>{const T=__CAMERA_TEST__,s=T.g().men.find(s=>s.side===0&&s.role==='line'),p=T.pos(s),node=document.querySelector('.troop[data-id="'+s.id+'"]');const feet=new DOMPoint(0,17).matrixTransform(node.transform.baseVal.consolidate().matrix),ground=T.point(p.x,p.y);return Math.hypot(feet.x-ground.x,feet.y-ground.y)<.15});
 await check('machine-gun tracer starts at the same lowered muzzle',()=>{const T=__CAMERA_TEST__,gun=T.gun(2,0),x=gun.x+gun.direction*26,y=gun.y-6,b={machineGun:true,side:0,originX:x,originY:y,x,y,tx:500,ty:260},p=T.bullet(b,x,y),offset=T.vertical(T.height(gun.x,gun.y));return Math.hypot(p.x-x-offset.x,p.y-y-offset.y)<.01});
 await check('cached geometry and texture are reused between scene updates',()=>{const T=__CAMERA_TEST__,d=T.depth(),mesh=d.relief,source=d.source;for(let i=0;i<30;i++)T.scene();return d===T.depth()&&mesh===d.relief&&source===d.source});
 for(let i=0;i<3;i++){await choice('top').click();await check('top-down restores original SVG with no relief bitmap '+i,()=>!document.querySelector('.battlefield-plane')&&!document.querySelector('image.depth-viewport')&&!document.documentElement.dataset.trenchDepth);await choice('angled').click();await page.waitForFunction(()=>document.documentElement.dataset.trenchDepth==='on')}
 await check('repeated switches neither duplicate the terrain nor alter battle state',()=>document.querySelectorAll('image.depth-viewport').length===1&&__CAMERA_TEST__.g()===originalBattle&&JSON.stringify(originalBattle)===snapshot);
 await choice('top').focus();await choice('top').press('Enter');assert.equal(await choice('top').getAttribute('aria-pressed'),'true');await choice('angled').click();
 await page.locator('.head [data-act="start"]').click();
 await page.locator('.mg-hit-target').first().click();assert.match(await page.locator('.selection-panel').innerText(),/machine gun/i);
 await page.locator('.dugout-hit').first().click();assert.match(await page.locator('.selection-panel').innerText(),/dugout/i);
 await page.locator('.crate-hit-target').first().click();assert.match(await page.locator('.selection-panel').innerText(),/ammunition|stock/i);
 await page.locator('[data-act="ordersClose"]').first().click();
 await page.locator('.troop[data-act="sel"] .troop-hit').nth(1).click();assert.ok(await page.locator('.selection-panel').count());await page.locator('[data-act="ordersClose"]').first().click();
 await page.locator('.head [data-act="pause"]').click();
 await check('machine guns, dugouts, crates and soldiers remain clickable',()=>!__CAMERA_TEST__.g().running);
 await page.evaluate(()=>{const T=__CAMERA_TEST__;T.g().dayMinute=720;T.draw()});
 for(const speed of [1,8]){await page.evaluate(speed=>{const T=__CAMERA_TEST__;T.g().timeSpeed=speed;for(let i=0;i<30;i++){T.pump(speed/60);T.scene()}},speed);await check('simulation and relief remain live at ×'+speed,()=>Number.isFinite(__CAMERA_TEST__.g().seconds)&&document.documentElement.dataset.trenchDepth==='on')}
 await page.evaluate(()=>{window.beforeCapture=__CAMERA_TEST__.depth().meshKey;const T=__CAMERA_TEST__;T.g().F=3;T.g().trenches[3].captured=true;T.g().trenches[3].consol=100;T.draw()});
 await page.waitForFunction(()=>__CAMERA_TEST__.depth()?.ready&&__CAMERA_TEST__.depth().meshKey!==beforeCapture);
 await check('captured sap rebuilds the continuous recessed network',()=>__CAMERA_TEST__.paths(2).every(route=>{const p=route.pts[Math.floor(route.pts.length/2)];return __CAMERA_TEST__.height(p.x,p.y)<-8}));
 await page.screenshot({path:'/private/tmp/mw-depth-day.png'});
 await page.evaluate(()=>{const T=__CAMERA_TEST__;T.g().dayMinute=0;T.g().weather='Heavy rain';T.g().gas=[{x:430,y:260,age:1,wind:1}];T.draw()});await page.screenshot({path:'/private/tmp/mw-depth-night-rain.png'});
 await check('night, rain and gas leave the terrain and units live',()=>document.documentElement.dataset.trenchDepth==='on'&&document.querySelectorAll('.troop').length>0);
 await page.evaluate(()=>{const T=__CAMERA_TEST__;T.g().gas=[];T.g().dayMinute=720;T.g().weather='Clear';T.save()});
 await choice('top').click();await page.evaluate(()=>__CAMERA_TEST__.load());
 await check('loading preserves the chosen camera and the saved battle',()=>__CAMERA_TEST__.view()==='top'&&__CAMERA_TEST__.g().started&&__CAMERA_TEST__.g().dayMinute===720);
 await page.evaluate(()=>{const T=__CAMERA_TEST__;T.g().running=false;T.g().ui.briefing=false;T.draw()});await choice('angled').click();
 for(const size of [{width:390,height:844},{width:2560,height:1080}]){await page.setViewportSize(size);await page.waitForTimeout(1000);await check('aligned responsive relief '+size.width,()=>{const m=document.querySelector('svg.map').getBoundingClientRect(),c=document.querySelector('image.depth-viewport').getBoundingClientRect();return Math.abs(m.width-c.width)<2&&Math.abs(m.height-c.height)<2});}
 assert.deepEqual(errors,[]);console.log(count+' camera/depth checks passed.');
}finally{await browser.close();await new Promise(r=>server.close(r))}

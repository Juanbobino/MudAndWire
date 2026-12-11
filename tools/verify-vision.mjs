// Controlled browser fixtures exercise the real 2D game functions, not a second sight model.
import fs from 'node:fs/promises';
import path from 'node:path';
import http from 'node:http';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..'),require=createRequire(import.meta.url);
let chromium;try{({chromium}=require('playwright'))}catch{({chromium}=require('/Applications/ChatGPT.app/Contents/Resources/cua_node/lib/node_modules/playwright'))}
const angled = process.argv.includes('--angled');
const candidate = process.argv.slice(2).find(arg => arg !== '--angled') || 'index.html';
let html=await fs.readFile(path.resolve(root,candidate),'utf8');
const hook=`
window.trenchXAt=trenchXAt;window.mwVisionInvalidate=mwVisionInvalidate;
const testOriginalPosition=posOf;
write_posOf(function(s,R){return s?.visionFixturePoint?{...s.visionFixturePoint}:testOriginalPosition(s,R)});
window.__VISION_TEST__={
 reset(){init({mode:'classic',difficulty:'line'});G.started=true;G.seconds=10;G.running=false;G.ui.briefing=false;G.ui.radial=null;G.hit=null;const f=G.men.find(s=>s.side===0&&s.role==='line'),e=G.men.find(s=>s.side===1&&s.role==='line');G.men=[f,e];for(const s of G.men){s.role='line';s.alive=true;s.wounded=false;s.rounds=10;s.morale=75;s.rest=null;delete s.visionFiredAt;delete s.visionExposureUntil}f.t=2;e.t=3;f.visionFixturePoint={x:trenchXAt(2,212),y:212};e.visionFixturePoint={x:600,y:212};G.dayMinute=720;G.weather='Clear';G.fog=0;G.smoke=[];G.gas=[];G.flare=null;G.dead=[];G.bullets=[];G.assault=[null,null];mwVisionReset();mwVisionUpdate(true);return{f:f.id,e:e.id}},
 f:()=>G.men.find(s=>s.side===0),e:()=>G.men.find(s=>s.side===1),g:()=>G,
 advance(seconds=.6){for(let left=seconds;left>1e-8;){const dt=Math.min(.2,left);left-=dt;G.seconds+=dt;window.__visionClock+=dt*1000;mwVisionUpdate(true)}},
 put(s,x,y,t){s.visionFixturePoint={x,y};s.t=t;mwVisionInvalidate()},
 update:()=>mwVisionUpdate(true),detected:(side,s)=>mwTargetDetected(side,s),seen:(a,b)=>mwCanSee(a,b),pair:(a,b)=>mwVisionPair(a,b,true),
 canTarget:(a,b)=>mwCanTarget(a,b),fire:(a,b)=>fireRifleRound(a,b),range:s=>mwVisionRange(s),
 draw:()=>draw(),scene:()=>updateScene(),cache:()=>mwVisionCache(),overlay:()=>mwVisionOverlay(),
 casualty:s=>casualty(s,posOf(s).x,posOf(s).y,'by shellfire'),
 tick:dt=>{window.__visionClock+=dt*1000;tick(dt)},
 gun:(t,index,target)=>mwExtraGunBurst(t,mwGuns(t)[index],target),gunCrew:()=>mwGunCrew(3,1),
 save:()=>tourSave(),load:()=>tourLoad(),act:(a,arg)=>doAct(a,arg),
 assault(){init({mode:'classic',difficulty:'line'});G.started=true;G.seconds=10;G.dayMinute=720;G.running=false;G.ui.briefing=false;const f=G.men.find(s=>s.side===0&&s.t===2&&s.role==='line');launch(0,[f.id]);G.assault[0].pos=.93;beginTrenchFight(0,G.assault[0]);mwVisionUpdate(true);return f.id},
 original:()=>{init({mode:'classic',difficulty:'line'});G.started=true;G.ui.briefing=false;G.running=true;mwVisionReset()},
 pump(frames,speed){G.timeSpeed=speed;for(let i=0;i<frames;i++){window.__visionClock+=1000/60;loop(window.__visionClock)}},
 settings:()=>settingsSnapshot()
 ,launchEnemy(){launch(1,[this.e().id]);mwVisionInvalidate()},alarm(){spotEnemyRaid(G.eraid)},combat:dt=>mwCombatStep(dt)
};`;
html=html.replace(/(<script\b[^>]*>)([\s\S]*?)(<\/script>)/,(all,open,js,close)=>open+js.replace(/\}\)\(\);\s*$/,hook+'\n})();')+close);
const server=http.createServer((req,res)=>{res.setHeader('content-type','text/html');res.end(html)});await new Promise(r=>server.listen(0,'127.0.0.1',r));
const browser=await chromium.launch({executablePath:process.env.MW_CHROME||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless:true});
try{
 const page=await browser.newPage({viewport:{width:1440,height:950}}),errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.addInitScript(()=>{window.__visionClock=1000;performance.now=()=>window.__visionClock;window.requestAnimationFrame=()=>1;window.cancelAnimationFrame=()=>{}});
 await page.goto('http://127.0.0.1:'+server.address().port,{waitUntil:'domcontentloaded'});await page.waitForFunction(()=>!!window.__VISION_TEST__);
 if (angled) {
   await page.locator('[data-battlefield-view="angled"]').click();
   assert.equal(await page.locator('svg.map > .battlefield-plane').count(), 1);
 }
 let checks=0;async function check(label,fn){assert.equal(await page.evaluate(fn),true,label);assert.deepEqual(errors,[]);checks++;console.log('PASS '+label)}
 await page.evaluate(()=>{__VISION_TEST__.reset();__VISION_TEST__.advance()});
 await check('exposed target acquired by a real friendly watchman',()=>__VISION_TEST__.seen(__VISION_TEST__.f(),__VISION_TEST__.e()));
 await check('enemy cannot see concealed friendly trench occupants',()=>!__VISION_TEST__.seen(__VISION_TEST__.e(),__VISION_TEST__.f()));
 await page.evaluate(()=>__VISION_TEST__.put(__VISION_TEST__.f(),450,212,2));await page.evaluate(()=>__VISION_TEST__.advance());
 await check('same sight rules apply to both sides in open ground',()=>__VISION_TEST__.seen(__VISION_TEST__.f(),__VISION_TEST__.e())&&__VISION_TEST__.seen(__VISION_TEST__.e(),__VISION_TEST__.f()));
 await page.evaluate(()=>{__VISION_TEST__.reset();__VISION_TEST__.put(__VISION_TEST__.e(),trenchXAt(3,212),212,3);__VISION_TEST__.advance()});
 await check('enemy behind far parapet is hidden and cannot be fired at',()=>!__VISION_TEST__.detected(0,__VISION_TEST__.e())&&!__VISION_TEST__.canTarget(__VISION_TEST__.f(),__VISION_TEST__.e()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.e().visionFiredAt=T.g().seconds;mwVisionInvalidate();T.advance(.6)});
 await check('firing exposes an observed defender, without revealing later trenches',()=>__VISION_TEST__.detected(0,__VISION_TEST__.e()));
 await page.evaluate(()=>__VISION_TEST__.advance(2));
 await check('firing exposure expires and target becomes concealed again',()=>!__VISION_TEST__.detected(0,__VISION_TEST__.e()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.put(T.f(),-25,95,-1);T.put(T.e(),-135,95,-1);T.advance()});
 await check('command tent blocks both sides',()=>!__VISION_TEST__.seen(__VISION_TEST__.f(),__VISION_TEST__.e())&&!__VISION_TEST__.seen(__VISION_TEST__.e(),__VISION_TEST__.f()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.advance();T.g().smoke=[{x:500,y:212,age:0,wind:0}];T.advance()});
 await check('dense intervening smoke blocks firing and detection',()=>!__VISION_TEST__.detected(0,__VISION_TEST__.e())&&!__VISION_TEST__.canTarget(__VISION_TEST__.f(),__VISION_TEST__.e()));
 await page.evaluate(()=>{__VISION_TEST__.g().smoke=[];__VISION_TEST__.advance()});
 await check('smoke removal invalidates visibility cache',()=>__VISION_TEST__.detected(0,__VISION_TEST__.e()));
 await page.evaluate(()=>{__VISION_TEST__.g().dayMinute=0;__VISION_TEST__.advance()});
 await check('night reduces actual sight independently of rifle range',()=>!__VISION_TEST__.detected(0,__VISION_TEST__.e())&&__VISION_TEST__.range(__VISION_TEST__.f())<130);
 await page.evaluate(()=>{const T=__VISION_TEST__;T.g().flare={lit:true,x:600,y:212,age:3};T.advance()});
 await check('existing Very light allows detection but never bypasses cover',()=>__VISION_TEST__.detected(0,__VISION_TEST__.e()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.put(T.e(),trenchXAt(3,212),212,3);T.g().flare={lit:true,x:675,y:212,age:3};T.advance()});
 await check('flare does not reveal a defender through his parapet',()=>!__VISION_TEST__.detected(0,__VISION_TEST__.e()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.put(T.f(),410,212,2);T.put(T.e(),800,212,3);T.f().visionRange=600;T.e().visionExposureUntil=100;T.advance()});
 // A long unobstructed ray along no man's land isolates sight vs rifle range.
 await page.evaluate(()=>{const T=__VISION_TEST__;T.put(T.f(),450,-15,-1);T.put(T.e(),450,535,-1);T.advance()});
 await check('visible target outside rifle range is not fireable',()=>__VISION_TEST__.detected(0,__VISION_TEST__.e())&&!__VISION_TEST__.canTarget(__VISION_TEST__.f(),__VISION_TEST__.e()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.put(T.e(),trenchXAt(3,212)+20,212,3);T.g().trenches[2].op=false;T.advance()});
 const ordinary=await page.evaluate(()=>__VISION_TEST__.range(__VISION_TEST__.f()));
 await page.evaluate(()=>{__VISION_TEST__.g().trenches[2].op=true;__VISION_TEST__.advance()});
 assert.ok(await page.evaluate(()=>__VISION_TEST__.range(__VISION_TEST__.f()))>ordinary);checks++;console.log('PASS existing observation post extends sight');
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.put(T.f(),trenchXAt(3,212),212,3);T.put(T.e(),trenchXAt(3,224),224,3);T.advance()});
 await check('valid close contact reveals nearby covered defenders',()=>__VISION_TEST__.detected(0,__VISION_TEST__.e()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.put(T.f(),trenchXAt(3,224)-20,224,-1);T.advance()});
 await check('close contact does not see through an intervening bank',()=>!__VISION_TEST__.detected(0,__VISION_TEST__.e()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.advance();T.fire(T.f(),T.e())});
 await check('valid rifle shot spends one real carried round and validates its trajectory',()=>__VISION_TEST__.f().rounds===9&&__VISION_TEST__.g().bullets.at(-1)?.visionValidated);
 await page.evaluate(()=>{const T=__VISION_TEST__;T.g().smoke=[{x:500,y:212,age:0,wind:0}];T.advance();T.fire(T.f(),T.e())});
 await check('concealment prevents new shots and ammunition expenditure',()=>__VISION_TEST__.f().rounds===9);
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.put(T.e(),trenchXAt(3,212),212,3);T.advance();T.casualty(T.e());T.draw()});
 await check('hidden artillery casualty produces no hit marker or corpse confirmation',()=>__VISION_TEST__.g().dead.at(-1)?.witnessed===false&&!__VISION_TEST__.g().hit&&!document.querySelector('.corpse'));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.e().role='mg';T.e().mgGun=1;T.put(T.e(),trenchXAt(3,264)+5,264,3);T.put(T.f(),450,264,2);T.g().trenches[3].extraGuns=[{mgAmmo:120,mgCapacity:120,mgClock:0,mgCondition:100,mgDestroyed:false}];T.advance();T.gun(3,1,T.f())});
 await check('additional MG uses its own actual crew sight and ammunition',()=>__VISION_TEST__.g().trenches[3].extraGuns[0].mgAmmo===115&&__VISION_TEST__.g().bullets.some(b=>b.machineGun));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.g().smoke=[{x:550,y:264,age:0,wind:0}];T.advance();T.gun(3,1,T.f())});
 await check('MG does not spend ammunition on a target hidden by smoke',()=>__VISION_TEST__.g().trenches[3].extraGuns[0].mgAmmo===115);
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.advance();const f=T.f();T.g().selection=[f.id];T.g().ui.radial={type:'troop',arg:f.id,x:0,y:0};T.g().ui.ordersTab='more';T.draw();T.act('visionOverlay')});
 await check('existing More menu offers optional aligned sight overlay',()=>!!document.querySelector('[data-act="visionOverlay"]')&&!!document.querySelector('.mw-sight-layer path'));
 await page.evaluate(()=>{const T=__VISION_TEST__;const cache=T.cache(),n=cache.rays;for(let i=0;i<100;i++)T.seen(T.f(),T.e());window.__visionCached=n===cache.rays});
 await check('unchanged queries reuse pair geometry',()=>window.__visionCached);
 await page.evaluate(()=>{const T=__VISION_TEST__;T.g().captainKnowledge={reports:[{text:'Rumoured troops',source:'Recon',expiresDay:99}],notes:[],forecasts:[],seed:1,serial:1};T.put(T.e(),trenchXAt(3,212),212,3);T.advance()});
 await check('reconnaissance reports do not reveal exact concealed soldiers',()=>!__VISION_TEST__.detected(0,__VISION_TEST__.e()));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.put(T.e(),trenchXAt(3,212),212,3);T.launchEnemy();T.advance()});
 await check('unseen enemy attack is not falsely recorded as visually observed',()=>!__VISION_TEST__.g().calendarEvents.some(e=>e.type==='battleObserved'&&e.side===1));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.put(T.e(),600,212,3);T.advance()});
 await check('enemy attack reaches calendar only after a real sighting',()=>__VISION_TEST__.g().calendarEvents.some(e=>e.type==='battleObserved'&&e.side===1));
 await page.evaluate(()=>{const T=__VISION_TEST__;T.reset();T.f().role='mg';T.f().mgGun=0;T.e().role='raid';T.g().dayMinute=0;T.g().eraid={ids:[T.e().id],slot:{[T.e().id]:0},obj:'wire',from:3,to:2,pos:.3,phase:'out',work:0,spotted:false,done:false,n:1};T.advance(.2);T.alarm()});
 await check('night-raid alarm cannot spend primary MG ammunition on an unseen target',()=>__VISION_TEST__.g().trenches[2].mgAmmo===120);
 await page.evaluate(()=>{const T=__VISION_TEST__;T.g().dayMinute=720;T.g().flare=null;T.put(T.e(),450,212,3);T.advance(.6);T.combat(.2)});
 await check('primary MG continues responding once raiders are actually detected',()=>__VISION_TEST__.g().trenches[2].mgAmmo===115);
 await page.evaluate(()=>{__VISION_TEST__.assault();__VISION_TEST__.advance(.5);__VISION_TEST__.draw()});
 await check('real assault contact reveals defenders without exposing the second line',()=>__VISION_TEST__.g().assault[0]?.engaged&&__VISION_TEST__.g().men.some(s=>s.side===1&&s.t===3&&__VISION_TEST__.detected(0,s))&&!__VISION_TEST__.g().men.some(s=>s.side===1&&s.t===4&&__VISION_TEST__.detected(0,s)));
 await page.evaluate(()=>{__VISION_TEST__.g().running=true;__VISION_TEST__.save();__VISION_TEST__.load();__VISION_TEST__.advance(.6);__VISION_TEST__.draw()});
 await check('save/load preserves campaign and reacquires current contact without stale maps',()=>__VISION_TEST__.g().assault[0]?.engaged&&__VISION_TEST__.cache().game===__VISION_TEST__.g());
 await page.evaluate(()=>__VISION_TEST__.original());
 for(const speed of [1,8]){const result=await page.evaluate(speed=>{const T=__VISION_TEST__,start=T.g().seconds,before=T.cache().version,at=performance.now();T.pump(120,speed);return{seconds:T.g().seconds-start,updates:T.cache().version-before,elapsed:performance.now()-at}},speed);assert.ok(result.seconds>0&&result.updates<=24,JSON.stringify(result));checks++;console.log('PASS ×'+speed+' simulation advances with bounded visibility updates: '+JSON.stringify(result))}
 await page.screenshot({path:path.join(root,'.build/vision-2d-desktop.png')});await page.setViewportSize({width:390,height:844});await page.evaluate(()=>__VISION_TEST__.draw());assert.equal(await page.evaluate(()=>document.documentElement.scrollWidth===innerWidth),true);checks++;console.log('PASS responsive 2D game');
 assert.deepEqual(errors,[]);console.log(checks+' main-game vision checks passed; no browser errors.');
}finally{await browser.close();await new Promise(r=>server.close(r))}

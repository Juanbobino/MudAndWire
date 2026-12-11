import { sortBattlefieldTroops } from './battlefield-camera.js';
// Soldier sight, physical cover and contact. Flat world coordinates; no terrain height.
import { G, app } from './runtime.js';
import { XS, clamp } from './configuration.js';
import { TRENCH_PATHS, cleanConnectionPaths } from './sprite-definitions.js';
import { tPts, tSegDist, centralSapBuilt } from './terrain-art.js';
import { byId, isNight, isRain, owner } from './supplies-and-calendar.js';
import { posOf, trenchXAt } from './movement-and-work.js';
import { connectionTravelPoints } from './movement-and-work.js';
import { flareLightAt } from './night-watch.js';
import { spotEnemyRaid } from './enemy-actions.js';
import { mwGunCrew } from './emplacements-and-wire.js';
import { troopSvg } from './soldier-rendering.js';
import { doAct, write_doAct } from './orders.js';
import { fireRifleRound, tick, write_fireRifleRound, write_tick } from './simulation.js';
import { draw, updateScene, write_updateScene } from './scene-and-interface.js';
import { mapSvg, write_mapSvg } from './trench-and-map-rendering.js';

export const MW_VISION = Object.freeze({ sight:360, night:.34, rain:.70, fog:.45, post:1.25, close:24, engagement:90, acquire:.35, exposure:1.6, interval:.25, minRealMs:100, cell:64, rifleRange:520 });
export let mwVisionState;

export function mwVisionReset() {
  mwVisionState={game:G,at:-Infinity,realAt:-Infinity,geometryKey:'',environment:'',geometry:0,walls:[],floors:[],solids:[],grid:new Map(),points:new Map(),shelter:new Map(),pairs:new Map(),contacts:new Map(),memories:new Map(),detected:[new Set(),new Set()],observers:[[],[]],updating:false,force:true,version:0,rays:0,overlayKey:'',overlay:''};
  return mwVisionState;
}
export function mwVisionCache(){return mwVisionState?.game===G?mwVisionState:mwVisionReset()}
export function mwVisionInvalidate(cover=false){const v=mwVisionCache();v.force=true;v.overlayKey='';if(cover)v.geometryKey=''}
export function mwVisionGeometryKey(){return [G.F,centralSapBuilt(),G.trenches.map(t=>[!!t.dugout,!!t.op,!!t.captured,Math.floor(t.consol/25)].join(':')).join('|'),G.links.map(l=>['top','bottom'].map(k=>Math.floor((l.routes?.[k]?.hp??l.hp)/30)).join(':')).join('|')].join('/')}
export function mwVisionOffset(pts,sign){return pts.map((p,i)=>{const a=pts[Math.max(0,i-1)],b=pts[Math.min(pts.length-1,i+1)],normal=(a,b)=>{const len=Math.hypot(b.x-a.x,b.y-a.y)||1;return{x:-(b.y-a.y)/len,y:(b.x-a.x)/len}},n1=normal(a,i?p:b),n2=normal(i<pts.length-1?p:a,b);let nx=n1.x+n2.x,ny=n1.y+n2.y,len=Math.hypot(nx,ny)||1;nx/=len;ny/=len;const width=12.8/Math.max(.5,nx*n2.x+ny*n2.y);return{x:p.x+nx*width*sign,y:p.y+ny*width*sign}})}
export function mwVisionBuildCover(v){
  v.walls=[];v.grid.clear();v.solids=[];v.shelter.clear();
  const routes=TRENCH_PATHS.map((d,t)=>{const pts=tPts(d);return{t,pts:[{x:pts[0].x,y:-500},...pts,{x:pts.at(-1).x,y:1040}]}});
  for(const d of cleanConnectionPaths())routes.push({t:-1,pts:tPts(d)});
  if(centralSapBuilt())for(const kind of ['top','bottom'])routes.push({t:-1,pts:connectionTravelPoints(2,3,kind)});
  for(const d of ['M65 470L22 470 0 480 -36 480 -60 470 -82 470 -105 455 -105 425 -105 260 -105 95','M65 80L22 80 0 90 -36 90 -60 80 -82 80 -105 95'])routes.push({t:-1,pts:tPts(d)});
  v.floors=routes.flatMap(route=>route.pts.slice(1).map((b,i)=>({a:route.pts[i],b,t:route.t})));
  for(const route of routes)for(const sign of [-1,1]){
    const bank=mwVisionOffset(route.pts,sign);
    for(let i=1;i<bank.length;i++){const a=bank[i-1],b=bank[i],n=Math.max(1,Math.ceil(Math.hypot(b.x-a.x,b.y-a.y)/7));for(let j=0;j<n;j++){
      const p={x:a.x+(b.x-a.x)*j/n,y:a.y+(b.y-a.y)*j/n},q={x:a.x+(b.x-a.x)*(j+1)/n,y:a.y+(b.y-a.y)*(j+1)/n},mid={x:(p.x+q.x)/2,y:(p.y+q.y)/2};
      if(v.floors.some(f=>tSegDist(mid,f.a,f.b)<12.1))continue;
      v.walls.push({a:p,b:q,t:route.t});
    }}
  }
  const box=(x,y,w,h,kind)=>v.solids.push({kind,poly:[{x:x-w,y:y-h},{x:x+w,y:y-h},{x:x+w,y:y+h},{x:x-w,y:y+h}]});
  box(-82,95,34,20,'Command tent');box(-82,425,35,21,'Hospital tent');
  for(let t=0;t<6;t++)if(G.trenches[t].dugout){const y=333,x=trenchXAt(t,y),angle=-Math.atan((trenchXAt(t,y+1)-trenchXAt(t,y-1))/2),sign=t<3?1:-1;v.solids.push({kind:'Dugout earthwork',poly:[[-13,-13],[10,-13],[10,14],[-13,14]].map(([dx,dy])=>({x:x+(dx-23)*sign*Math.cos(angle)-dy*Math.sin(angle),y:y+(dx-23)*sign*Math.sin(angle)+dy*Math.cos(angle)}))})}
  for(let i=0;i<5;i++)for(const kind of ['top','bottom'])if((G.links[i].routes?.[kind]?.hp??G.links[i].hp)<30&&(i!==2||centralSapBuilt())){
    const pts=connectionTravelPoints(i,i+1,kind),p=pts[Math.floor(pts.length/2)];box(p.x,p.y,9,10,'Collapsed communication trench');
  }
  const cell=MW_VISION.cell;
  v.walls.forEach((wall,id)=>{for(let x=Math.floor(Math.min(wall.a.x,wall.b.x)/cell);x<=Math.floor(Math.max(wall.a.x,wall.b.x)/cell);x++)for(let y=Math.floor(Math.min(wall.a.y,wall.b.y)/cell);y<=Math.floor(Math.max(wall.a.y,wall.b.y)/cell);y++){const key=x+':'+y;if(!v.grid.has(key))v.grid.set(key,[]);v.grid.get(key).push(id)}});
  v.geometry++;v.pairs.clear();v.overlayKey='';
}
export function mwVisionInside(p,poly){let inside=false;for(let i=0,j=poly.length-1;i<poly.length;j=i++){const a=poly[i],b=poly[j];if((a.y>p.y)!==(b.y>p.y)&&p.x<(b.x-a.x)*(p.y-a.y)/(b.y-a.y)+a.x)inside=!inside}return inside}
export function mwVisionIntersection(a,b,c,d){const rx=b.x-a.x,ry=b.y-a.y,sx=d.x-c.x,sy=d.y-c.y,den=rx*sy-ry*sx;if(Math.abs(den)<1e-8)return null;const dx=c.x-a.x,dy=c.y-a.y,u=(dx*sy-dy*sx)/den,t=(dx*ry-dy*rx)/den;return u>1e-5&&u<.99999&&t>=-1e-6&&t<=1.000001?u:null}
export function mwVisionShelter(s,p,v=mwVisionCache()){
  const key=s.id+':'+p.x.toFixed(1)+':'+p.y.toFixed(1),cached=v.shelter.get(key);if(cached)return cached;
  const main=XS.findIndex((x,t)=>Math.abs(trenchXAt(t,p.y)-p.x)<13.2);
  const result=main>=0?{main,protected:true}:{main:-1,protected:v.floors.some(f=>tSegDist(p,f.a,f.b)<14)};
  if(v.shelter.size>1024)v.shelter.clear();v.shelter.set(key,result);return result;
}
export function mwVisionParticipant(s){return !!s?.alive&&!['recon','reserve','hospital'].includes(s.role)&&!(s.rest?.shelter&&(s.rest.phase==='sleep'||s.rest.phase==='waking'&&s.rest.wakeInside))}
export function mwVisionObserver(s){return mwVisionParticipant(s)&&!s.wounded&&!['sleep','waking','restTravel','down'].includes(s.role)}
export function mwVisionRecentShot(s){return G.seconds-(s.visionFiredAt??-100)<MW_VISION.exposure}
export function mwVisionExposed(s,p,shelter=mwVisionShelter(s,p)){
  if(mwVisionRecentShot(s))return true;
  if(s.visionExposureUntil>G.seconds)return true;
  return !shelter.protected;
}
export function mwVisionWatch(s){return ['line','mg','assault','assaultAssembly','raid'].includes(s.role)&&!s.wounded}
export function mwVisionProne(s,p){return !!p.cover||s.role==='raid'&&s.side===0&&!!G.raid?.frozen}
export function mwVisionParapetPass(s,p,wall,hit,outgoing){
  if(!s||wall.t<0||mwVisionShelter(s,p).main!==wall.t||Math.hypot(hit.x-p.x,hit.y-p.y)>30)return false;
  if((hit.x-p.x)*(s.side===0?1:-1)<=1)return false;
  return outgoing?mwVisionWatch(s)&&!p.cover:mwVisionExposed(s,p);
}
export function mwVisionBlock(observer,a,b,target=null){
  const v=mwVisionCache(),distance=Math.hypot(b.x-a.x,b.y-a.y);let closest=null;
  for(const solid of v.solids){if(mwVisionInside(a,solid.poly))return{distance:0,reason:solid.kind};for(let i=0;i<solid.poly.length;i++){const u=mwVisionIntersection(a,b,solid.poly[i],solid.poly[(i+1)%solid.poly.length]);if(u!==null&&(!closest||u*distance<closest.distance))closest={distance:u*distance,reason:solid.kind}}}
  const ids=new Set(),cell=MW_VISION.cell;for(let x=Math.floor(Math.min(a.x,b.x)/cell);x<=Math.floor(Math.max(a.x,b.x)/cell);x++)for(let y=Math.floor(Math.min(a.y,b.y)/cell);y<=Math.floor(Math.max(a.y,b.y)/cell);y++)for(const id of v.grid.get(x+':'+y)||[])ids.add(id);
  for(const id of ids){const wall=v.walls[id],u=mwVisionIntersection(a,b,wall.a,wall.b);if(u===null)continue;const hit={x:a.x+(b.x-a.x)*u,y:a.y+(b.y-a.y)*u};if(mwVisionParapetPass(observer,a,wall,hit,true)||target&&mwVisionParapetPass(target,b,wall,hit,false))continue;if(!closest||u*distance<closest.distance)closest={distance:u*distance,reason:'Trench wall'}}
  return closest;
}
export function mwVisionSmoke(a,b){
  let depth=0;const len=Math.hypot(b.x-a.x,b.y-a.y);
  for(const cloud of [...G.smoke.map(c=>({...c,rx:70,ry:84,density:1.5})),...G.gas.map(c=>({...c,rx:56,ry:88,density:.55}))]){
    const ax=(a.x-cloud.x)/cloud.rx,ay=(a.y-cloud.y)/cloud.ry,dx=(b.x-a.x)/cloud.rx,dy=(b.y-a.y)/cloud.ry,A=dx*dx+dy*dy,B=2*(ax*dx+ay*dy),C=ax*ax+ay*ay-1,disc=B*B-4*A*C;if(A<1e-9||disc<=0)continue;const r=Math.sqrt(disc),lo=Math.max(0,(-B-r)/(2*A)),hi=Math.min(1,(-B+r)/(2*A));if(hi>lo)depth+=(hi-lo)*len*cloud.density/55;
  }return depth;
}
export function mwVisionRange(s,targetPoint=null){
  const p=mwVisionCache().points.get(s.id)||posOf(s),main=mwVisionShelter(s,p).main;
  const lit=targetPoint&&flareLightAt(targetPoint.x,targetPoint.y);
  const night=isNight()&&!lit?MW_VISION.night:1,post=main>=0&&G.trenches[main].op?MW_VISION.post:1;
  return (s.visionRange||MW_VISION.sight)*night*(isRain()?MW_VISION.rain:1)*(1-MW_VISION.fog*(G.fog||0))*post;
}
export function mwVisionEngaged(a,b,pa,pb){
  const ta=mwVisionShelter(a,pa).main,tb=mwVisionShelter(b,pb).main;
  return ta>=0&&ta===tb&&G.assault.some(w=>w?.engaged&&w.to===ta);
}
export function mwVisionPair(observer,target,fresh=false){
  const v=mwVisionCache(),a=fresh?posOf(observer):v.points.get(observer.id)||posOf(observer),b=fresh?posOf(target):v.points.get(target.id)||posOf(target);
  const key=observer.id+'>'+target.id,stamp=[a.x.toFixed(1),a.y.toFixed(1),mwVisionProne(observer,a),observer.role,observer.wounded,observer.visionRange,b.x.toFixed(1),b.y.toFixed(1),mwVisionProne(target,b),target.role,mwVisionRecentShot(target),target.visionExposureUntil>G.seconds,v.environment].join(':');
  if(v.pairs.get(key)?.stamp===stamp)return v.pairs.get(key).result;
  v.rays++;const distance=Math.hypot(b.x-a.x,b.y-a.y),contact=distance<=MW_VISION.close||distance<=MW_VISION.engagement&&mwVisionEngaged(observer,target,a,b),range=mwVisionRange(observer,b)*(mwVisionProne(target,b) && !contact ? .48 : 1);let result;
  if(!mwVisionObserver(observer)||!mwVisionParticipant(target)||observer.side===target.side)result={seen:false,reason:'Unavailable observer or target',distance,range};
  else if(distance>range)result={seen:false,reason:isNight()?'Beyond night sight':'Beyond sight',distance,range};
  else{const block=mwVisionBlock(observer,a,b,target),smoke=mwVisionSmoke(a,b),shelter=mwVisionShelter(target,b);
    if(block)result={seen:false,reason:block.reason,distance,range};
    else if(shelter.protected&&!mwVisionExposed(target,b,shelter)&&!contact)result={seen:false,reason:'Concealed in trench',distance,range};
    else if(smoke>1.5||distance>range*Math.exp(-smoke))result={seen:false,reason:'Obscured by smoke or gas',distance,range};
    else result={seen:true,reason:contact?'Close contact':mwVisionRecentShot(target)?'Firing exposure':'Exposed movement',distance,range,smoke,contact};
  }v.pairs.set(key,{stamp,result});return result;
}
export function mwVisionUpdate(force=false){
  if(!G?.men||!G.trenches)return;const v=mwVisionCache();if(v.updating)return;
  const now=performance.now(),elapsed=G.seconds-v.at;
  if(!force&&!v.force&&elapsed<MW_VISION.interval)return;
  if(!force&&!v.force&&now-v.realAt<MW_VISION.minRealMs)return;
  v.updating=true;
  try{
    const key=mwVisionGeometryKey();if(key!==v.geometryKey){mwVisionBuildCover(v);v.geometryKey=key}
    const env=[v.geometry,G.F,isNight(),isRain(),Math.round((G.fog||0)*10),G.flare?.lit?`${Math.round(G.flare.x)},${Math.round(G.flare.y)}`:'dark',G.trenches.map(t=>!!t.op).join(''),G.assault.map(a=>a?.engaged?a.to:'-').join(','),...G.smoke.map(c=>`s${Math.round(c.x/2)},${Math.round(c.y/2)}`),...G.gas.map(c=>`g${Math.round(c.x/2)},${Math.round(c.y/2)}`)].join('|');
    if(env!==v.environment){v.pairs.clear();v.overlayKey='';v.environment=env}
    const dt=Number.isFinite(v.at)?Math.max(0,Math.min(.5,elapsed)):0;
    v.points.clear();v.shelter.clear();for(const s of G.men)if(s.alive)v.points.set(s.id,posOf(s));
    v.observers=[G.men.filter(s=>s.side===0&&mwVisionObserver(s)),G.men.filter(s=>s.side===1&&mwVisionObserver(s))];
    v.detected=[new Set(),new Set()];const valid=new Set();
    for(const side of [0,1])for(const observer of v.observers[side])for(const target of G.men){
      if(target.side===side||!mwVisionParticipant(target))continue;
      const key=observer.id+'>'+target.id,test=mwVisionPair(observer,target),record=v.contacts.get(key)||{progress:0,confirmed:false,clear:false};valid.add(key);
      if(test.seen){record.progress+=dt;record.confirmed=test.contact||record.progress>=MW_VISION.acquire;record.clear=true}else{record.progress=0;record.confirmed=false;record.clear=false}
      v.contacts.set(key,record);if(record.confirmed){v.detected[side].add(target.id);if(side===0){const p=v.points.get(target.id);v.memories.set(target.id,{x:Math.round(p.x/48)*48,y:Math.round(p.y/48)*48,at:G.seconds})}}
    }
    for(const key of v.contacts.keys())if(!valid.has(key))v.contacts.delete(key);
    for(const [id,memory] of v.memories)if(G.seconds-memory.at>7)v.memories.delete(id);
    if(G.eraid&&!G.eraid.spotted&&G.eraid.ids.some(id=>v.detected[0].has(id)))spotEnemyRaid(G.eraid);
    if(G.raid&&!G.raid.spotted&&G.raid.ids.some(id=>v.detected[1].has(id)))G.raid.alert=100;
    const enemyAssault=G.assault[1];
    if(enemyAssault&&!enemyAssault.calendarEventId&&enemyAssault.ids.some(id=>v.detected[0].has(id))){
      const entry={id:'sighted-battle-'+G.dayCount+'-'+G.seconds,type:'battleObserved',day:G.dayCount,title:'Enemy assault observed',status:'Fighting underway',side:1};
      G.calendarEvents.push(entry);enemyAssault.calendarEventId=entry.id;
    }
    if(v.pairs.size>Math.max(256,G.men.length*G.men.length*2))v.pairs.clear();
    v.at=G.seconds;v.realAt=now;v.force=false;v.version++;
  }finally{v.updating=false}
}
export function mwTargetDetected(side,target){if(!mwVisionParticipant(target))return false;mwVisionUpdate();return mwVisionCache().detected[side].has(target.id)}
export function mwCanSee(observer,target){
  if(!mwVisionObserver(observer)||!mwVisionParticipant(target)||observer.side===target.side)return false;
  mwVisionUpdate();const v=mwVisionCache(),record=v.contacts.get(observer.id+'>'+target.id);return !!record?.confirmed&&mwVisionPair(observer,target,true).seen;
}
export function mwCanTarget(observer,target){return mwCanSee(observer,target)&&Math.hypot(posOf(target).x-posOf(observer).x,posOf(target).y-posOf(observer).y)<MW_VISION.rifleRange}
export function mwGunCanSee(t,index,target){return mwGunCrew(t,index).some(s=>mwCanSee(s,target))}
export function mwVisionGunFired(t,index){for(const s of mwGunCrew(t,index))s.visionFiredAt=G.seconds;mwVisionInvalidate()}
export function mwVisionWitnessed(target){return target?.side===0||mwTargetDetected(0,target)&&mwVisionCache().observers[0].some(o=>mwCanSee(o,target))}
export function mwVisionPointSeen(side,x,y){
  mwVisionUpdate();const p={x,y},fake={id:-1,side:1-side,role:'line',alive:true,visionExposureUntil:G.seconds+1};
  return mwVisionCache().observers[side].some(o=>{const a=posOf(o),range=mwVisionRange(o,p);return Math.hypot(a.x-x,a.y-y)<=range&&!mwVisionBlock(o,a,p,fake)&&mwVisionSmoke(a,p)<1.5});
}
export function mwVisionSelection(){return (G.selection||[]).map(byId).find(s=>s?.alive&&s.side===0&&mwVisionObserver(s))}
export function mwVisionSummary(){
  const s=mwVisionSelection();if(!s)return '<p class="orders-detail-note">Sleeping and wounded men are not standing watch. Wake a fit soldier to inspect sight.</p>';
  mwVisionUpdate();const n=G.men.filter(t=>t.side!==s.side&&mwVisionCache().contacts.get(s.id+'>'+t.id)?.confirmed).length;
  return `<p class="orders-detail-note">Watch sight ${Math.round(mwVisionRange(s))} map units${G.trenches[s.t]?.op?' · observation post':''}. ${n?n+' visually confirmed '+(n===1?'contact':'contacts'):'No visually confirmed target'}. Walls, smoke, fog and darkness block or shorten sight; rifle range alone does not permit a shot. Reports remain estimates.</p>`;
}
export function mwVisionOverlay(){
  if(!G.ui.visionOverlay||!G.ui.radial||!['troop','trench','assault','raid'].includes(G.ui.radial.type))return '';
  const s=mwVisionSelection();if(!s)return '';mwVisionUpdate();const v=mwVisionCache(),a=posOf(s),range=mwVisionRange(s),key=[s.id,Math.round(a.x/2),Math.round(a.y/2),v.environment].join('|');
  if(key!==v.overlayKey){const ends=[];for(let i=0;i<64;i++){const angle=i*Math.PI/32,end=d=>({x:a.x+Math.cos(angle)*d,y:a.y+Math.sin(angle)*d}),block=mwVisionBlock(s,a,end(range));let lo=0,hi=Math.min(range,block?Math.max(0,block.distance-.7):range);for(let n=0;n<6;n++){const mid=(lo+hi)/2;if(mid<=range*Math.exp(-mwVisionSmoke(a,end(mid))))lo=mid;else hi=mid}const p=end(lo);ends.push(p.x.toFixed(1)+' '+p.y.toFixed(1))}v.overlay=`<path d="M${a.x.toFixed(1)} ${a.y.toFixed(1)}L${ends.join('L')}Z" fill="#b7b28b" fill-opacity=".075" stroke="#c9bf93" stroke-opacity=".4" stroke-width=".7"/>`;v.overlayKey=key}
  let paths='';for(const target of G.men)if(target.side!==s.side&&v.contacts.get(s.id+'>'+target.id)?.confirmed&&v.detected[0].has(target.id)){const p=v.points.get(target.id);if(p)paths+=`<path d="M${a.x.toFixed(1)} ${a.y.toFixed(1)}L${p.x.toFixed(1)} ${p.y.toFixed(1)}" stroke="#c6b37e" stroke-width=".8" stroke-dasharray="3 4" opacity=".55"/>`}
  const areas=new Set();for(const [id,memory] of v.memories){if(v.detected[0].has(id)||G.seconds-memory.at>7)continue;const key=memory.x+':'+memory.y;if(areas.has(key))continue;areas.add(key);paths+=`<path d="M${memory.x-28} ${memory.y-18}h11m34 0h11m-56 36h11m34 0h11" fill="none" stroke="#c0b087" opacity="${(.4*(1-(G.seconds-memory.at)/7)).toFixed(2)}" stroke-width=".8"/>`}
  return v.overlay+paths;
}
export function mwVisionSyncScene(){
  const map=app.querySelector('svg.map');if(!map)return;
  for(const node of map.querySelectorAll('.troop')){const s=byId(+node.dataset.id);if(s?.side===1&&!mwTargetDetected(0,s))node.remove()}
  const troops = map.querySelector('.battlefield-troops');
  const anchor=map.querySelector('.ordnance-cloud-layer');if(anchor)for(const s of G.men)if(s.side===1&&mwTargetDetected(0,s)&&!map.querySelector(`.troop[data-id="${s.id}"]`)){
    const group=document.createElementNS('http://www.w3.org/2000/svg','g');group.innerHTML=troopSvg(s);const node=group.firstElementChild,p=posOf(s);node.setAttribute('transform',`translate(${p.x.toFixed(1)} ${p.y.toFixed(1)})`);if (troops) troops.appendChild(node); else anchor.parentNode.insertBefore(node,anchor);
  }
  sortBattlefieldTroops(troops);
  const overlay=map.querySelector('.mw-sight-layer');if(overlay){const art=mwVisionOverlay();if(overlay.__art!==art){overlay.innerHTML=art;overlay.__art=art}}
}
export function install_soldier_vision(){
  mwVisionState=null;
  const previousTick=tick;write_tick(function(dt){previousTick(dt);mwVisionUpdate()});
  const previousRifle=fireRifleRound;write_fireRifleRound(function(shooter,target){
    if(!mwCanTarget(shooter,target))return;const count=G.bullets.length;previousRifle(shooter,target);
    if(G.bullets.length>count){shooter.visionFiredAt=G.seconds;const bullet=G.bullets.at(-1);bullet.visionValidated=true;bullet.visionShooter=shooter.id;mwVisionInvalidate()}
  });
  const previousMap=mapSvg;write_mapSvg(function(){return previousMap().replace('<g class="bullet-layer"',`<g class="mw-sight-layer" pointer-events="none">${mwVisionOverlay()}</g><g class="bullet-layer"`)});
  const previousScene=updateScene;write_updateScene(function(){mwVisionUpdate();previousScene();mwVisionSyncScene()});
  const previousAction=doAct;write_doAct(function(action,arg,event){if(action==='visionOverlay'){G.ui.visionOverlay=!G.ui.visionOverlay;mwVisionCache().overlayKey='';draw();return}previousAction(action,arg,event)});
}

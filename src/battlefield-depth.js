import { MW_GRENADE } from './grenades.js';
// Presentation only: a cached, textured trench relief, adapted from v7.2.
// The simulation, routes, visibility and saved world positions remain flat 2D.
import { G } from './runtime.js';
import { angledBattlefield, battlefieldVerticalOffset } from './battlefield-camera.js';
import { TRENCH_PATHS, cleanConnectionPaths } from './sprite-definitions.js';
import { tPts, tSample, centralSapBuilt } from './terrain-art.js';
import { trenchXAt, posOf } from './movement-and-work.js';
import { battlefieldBounds, communicationLinkPaths } from './trench-and-map-rendering.js';
import { updateScene, write_updateScene } from './scene-and-interface.js';

let depthRenderer = null;
let depthUnavailable = false;
const depthTransforms = new WeakMap();
const depthImages = new Map();
const depthBulletOrigins = new WeakMap();
const depthPaths = new WeakMap();
const depthProjection = [Math.cos(-Math.PI/18), Math.sin(-Math.PI/18)*Math.sin(52*Math.PI/180), -Math.sin(-Math.PI/18), Math.cos(-Math.PI/18)*Math.sin(52*Math.PI/180)];

function depthRegion() {
  const b = battlefieldBounds();
  const x = Math.min(-500, Math.floor((b.x-60)/256)*256);
  const y = Math.min(-700, Math.floor((b.y-60)/256)*256);
  return {x, y, w: Math.max(1400, Math.ceil((b.x+b.w+60)/256)*256)-x, h: Math.max(1250, Math.ceil((b.y+b.h+60)/256)*256)-y, step: 5};
}

function depthRelief(region) {
  const {x,y,w,h,step} = region, scale=.5;
  const canvas=document.createElement('canvas');canvas.width=Math.ceil(w*scale);canvas.height=Math.ceil(h*scale);
  const context=canvas.getContext('2d',{willReadFrequently:true});
  context.fillStyle='#000';context.fillRect(0,0,canvas.width,canvas.height);
  context.setTransform(scale,0,0,scale,-x*scale,-y*scale);
  context.lineJoin='round';context.lineCap='round';
  const sap=centralSapBuilt();
  const lines=TRENCH_PATHS.map(d=>{const p=tPts(d);return [{x:p[0].x,y:y-50},...p,{x:p.at(-1).x,y:y+h+50}]});
  cleanConnectionPaths().forEach((d,i)=>{const p=tPts(d);if(sap){p.pop();p.at(-1).x=trenchXAt(i%2===0?2:3,p.at(-1).y)}lines.push(p)});
  if(sap)for(const route of communicationLinkPaths(2))lines.push(route.pts);
  const path=new Path2D();for(const line of lines)line.forEach((p,i)=>i?path.lineTo(p.x,p.y):path.moveTo(p.x,p.y));
  // Raised lips, a sloping earthen face, then a level floor fifteen units down.
  // Draw each course as one network, so junctions never accumulate extra depth.
  for(const [width,colour] of [[48,'rgb(0,65,0)'],[38,'rgb(0,160,0)'],[30,'rgb(40,0,0)'],[24,'rgb(180,0,0)'],[18,'rgb(255,0,0)']]){
    context.strokeStyle=colour;context.lineWidth=width;context.stroke(path);
  }
  // Both rear connections gradually climb to the surface duckwalk.
  for(const d of ['M65 470L22 470 0 480 -36 480','M65 80L22 80 0 90 -36 90']){
    for(const p of tSample(tPts(d),2,0,62)){
      const amount=Math.max(0,1-Math.max(0,p.s-22)/40);
      context.fillStyle=`rgb(${Math.round(255*amount)},0,0)`;
      context.beginPath();context.arc(p.x,p.y,12,0,Math.PI*2);context.fill();
    }
  }
  const pixels=context.getImageData(0,0,canvas.width,canvas.height).data;
  const nx=Math.ceil(w/step)+1,ny=Math.ceil(h/step)+1,heights=new Float32Array(nx*ny);
  for(let j=0;j<ny;j++)for(let i=0;i<nx;i++){
    const u=Math.min(canvas.width-1,Math.round(i*step*scale)),v=Math.min(canvas.height-1,Math.round(j*step*scale)),k=(v*canvas.width+u)*4;
    heights[j*nx+i]=-pixels[k]/255*15+pixels[k+1]/255*4.5;
  }
  return {nx,ny,heights,region};
}

export function battlefieldGroundHeight(x,y) {
  if(!angledBattlefield()||!depthRenderer?.ready)return 0;
  const {nx,ny,heights:H,region:R}=depthRenderer.relief;
  const fx=(x-R.x)/R.step,fy=(y-R.y)/R.step;
  if(fx<0||fy<0||fx>nx-1||fy>ny-1)return 0;
  const i=Math.min(nx-2,Math.floor(fx)),j=Math.min(ny-2,Math.floor(fy)),tx=fx-i,ty=fy-j;
  return (H[j*nx+i]*(1-tx)+H[j*nx+i+1]*tx)*(1-ty)+(H[(j+1)*nx+i]*(1-tx)+H[(j+1)*nx+i+1]*tx)*ty;
}

export function battlefieldGroundPoint(x,y) {
  const offset=battlefieldVerticalOffset(battlefieldGroundHeight(x,y));
  return {x:x+offset.x,y:y+offset.y};
}

export function battlefieldGroundUnproject(point) {
  if(!angledBattlefield()||!depthRenderer?.ready)return point;
  // Search along the viewing ray. Choose the visible, nearest surface at lips.
  const direction=battlefieldVerticalOffset(1);
  let best=null;
  for(let height=5;height>=-16;height-=.25){
    const x=point.x-direction.x*height,y=point.y-direction.y*height;
    const error=Math.abs(battlefieldGroundHeight(x,y)-height);
    if(!best||error<best.error)best={x,y,error};
  }
  return {x:best.x,y:best.y};
}

function depthInit() {
  const canvas=document.createElement('canvas');canvas.className='battlefield-depth-ground';canvas.dataset.uiExtra='depth-ground';canvas.setAttribute('aria-hidden','true');
  const gl=canvas.getContext('webgl',{alpha:false,antialias:true,preserveDrawingBuffer:true});
  if(!gl||!gl.getExtension('OES_element_index_uint'))return null;
  const vertex=`attribute vec2 aW;attribute float aH;attribute float aLight;uniform vec4 uP;uniform vec4 uView;uniform vec4 uScreen;uniform vec4 uRegion;varying vec2 vUV;varying float vLight;
void main(){float gx=uP.x*aW.x+uP.z*aW.y;float gy=uP.y*aW.x+uP.w*aW.y;vec2 screen=(vec2(gx,gy-aH)-uView.xy)*uView.z+uScreen.xy;gl_Position=vec4(screen.x/uScreen.z*2.-1.,1.-screen.y/uScreen.w*2.,-(gy+aH*.8)/6000.,1.);vUV=(aW-uRegion.xy)/uRegion.zw;vLight=aLight;}`;
  const fragment=`precision mediump float;uniform sampler2D uTexture;varying vec2 vUV;varying float vLight;void main(){vec4 c=texture2D(uTexture,vUV);gl_FragColor=vec4(c.rgb*vLight,1.);}`;
  const program=gl.createProgram();
  for(const [kind,source] of [[gl.VERTEX_SHADER,vertex],[gl.FRAGMENT_SHADER,fragment]]){
    const shader=gl.createShader(kind);gl.shaderSource(shader,source);gl.compileShader(shader);
    if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(shader));
    gl.attachShader(program,shader);gl.deleteShader(shader);
  }
  gl.linkProgram(program);if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(program));
  const state={canvas,gl,program,texture:gl.createTexture(),buffers:[],ready:false,busy:false,dirty:true,source:'',meshKey:'',drawKey:'',checked:0};
  canvas.addEventListener('webglcontextlost',event=>{event.preventDefault();depthFail()});
  return state;
}

function depthMesh(state,region,key) {
  const relief=depthRelief(region),{nx,ny,heights:H}=relief,{gl,program}=state;
  const positions=new Float32Array(nx*ny*2),light=new Float32Array(nx*ny),indices=new Uint32Array((nx-1)*(ny-1)*6);
  for(let j=0;j<ny;j++)for(let i=0;i<nx;i++){
    const k=j*nx+i;positions[k*2]=region.x+i*region.step;positions[k*2+1]=region.y+j*region.step;
    const dx=(H[j*nx+Math.min(nx-1,i+1)]-H[j*nx+Math.max(0,i-1)])/(region.step*2),dy=(H[Math.min(ny-1,j+1)*nx+i]-H[Math.max(0,j-1)*nx+i])/(region.step*2);
    // Flat earth retains its exact colours. Only bank faces receive relief shading.
    light[k]=Math.max(.5,Math.min(1.13,.45+.55*(.45*dx+.55*dy+.7)/(.7*Math.hypot(dx,dy,1))));
  }
  let index=0;for(let j=0;j<ny-1;j++)for(let i=0;i<nx-1;i++){const a=j*nx+i,b=a+1,c=a+nx,d=c+1;for(const value of [a,c,b,b,c,d])indices[index++]=value}
  for(const buffer of state.buffers)gl.deleteBuffer(buffer);state.buffers=[];
  gl.useProgram(program);
  for(const [name,data,size] of [['aW',positions,2],['aH',H,1],['aLight',light,1]]){
    const buffer=gl.createBuffer();state.buffers.push(buffer);gl.bindBuffer(gl.ARRAY_BUFFER,buffer);gl.bufferData(gl.ARRAY_BUFFER,data,gl.STATIC_DRAW);
    const location=gl.getAttribLocation(program,name);gl.enableVertexAttribArray(location);gl.vertexAttribPointer(location,size,gl.FLOAT,false,0,0);
  }
  const buffer=gl.createBuffer();state.buffers.push(buffer);gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,buffer);gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,indices,gl.STATIC_DRAW);
  state.relief=relief;state.ready=false;document.documentElement.removeAttribute('data-trench-depth');state.count=indices.length;state.meshKey=key;state.dirty=true;state.source='';state.drawKey='';
}

async function depthTexture(state,map,source) {
  state.busy=true;const meshKey=state.meshKey;
  try{
    const serializer=new XMLSerializer(),seen=new Set(),definitions=[];
    let html=source;
    // Pull in only definitions used by the ground, including nested references.
    for(let pending=html;pending;){
      let added='';
      for(const match of pending.matchAll(/(?:href=["']#|url\(#)([^\s"')]+)/g)){
        const id=match[1];if(seen.has(id))continue;seen.add(id);
        const node=map.querySelector('[id="'+CSS.escape(id)+'"]')||document.getElementById(id);
        if(node){const markup=serializer.serializeToString(node);definitions.push(markup);added+=markup}
      }
      pending=added;
    }
    html='<defs>'+definitions.join('')+'</defs>'+html;
    for(const url of new Set([...html.matchAll(/blob:[^"\s<>]+/g)].map(m=>m[0]))){
      let data=depthImages.get(url);
      if(!data){const blob=await (await fetch(url)).blob();data=await new Promise((resolve,reject)=>{const reader=new FileReader();reader.onload=()=>resolve(reader.result);reader.onerror=reject;reader.readAsDataURL(blob)});depthImages.set(url,data);if(depthImages.size>16)depthImages.delete(depthImages.keys().next().value)}
      html=html.split(url).join(data);
    }
    // Detached SVG images are self-contained; no runtime network or asset imports.
    const R=state.relief.region,scale=Math.min(1.4,4096/Math.max(R.w,R.h)),width=Math.ceil(R.w*scale),height=Math.ceil(R.h*scale);
    const svg=`<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="${R.x} ${R.y} ${R.w} ${R.h}" width="${width}" height="${height}"><rect x="${R.x}" y="${R.y}" width="${R.w}" height="${R.h}" fill="#493c32"/>${html}</svg>`;
    const image=new Image();
    await new Promise((resolve,reject)=>{image.onload=resolve;image.onerror=()=>reject(new Error('Trench texture could not be decoded'));image.src='data:image/svg+xml;charset=utf-8,'+encodeURIComponent(svg)});
    if(depthRenderer!==state||meshKey!==state.meshKey)return;
    const {gl}=state;gl.bindTexture(gl.TEXTURE_2D,state.texture);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
    state.ready=true;state.source=source;state.drawKey='';
    battlefieldDepthSync();
  }catch(error){depthFail(error)}finally{state.busy=false}
}

function depthFail(error) {
  if(error)console.warn('Mud & Wire: trench relief unavailable; keeping the SVG battlefield.',error.message);
  depthUnavailable=true;document.documentElement.removeAttribute('data-trench-depth');
  for(const node of document.querySelectorAll('svg.map [transform]')){const saved=depthTransforms.get(node);if(saved&&node.getAttribute('transform')===saved.applied)node.setAttribute('transform',saved.original)}
  if(depthRenderer){depthRenderer.observer?.disconnect();depthRenderer.canvas.remove();depthRenderer=null}
}

function depthDraw(state,map) {
  const {canvas,gl,program,relief}=state,host=map.querySelector('.depth-viewport');
  if(!host)return;
  const screen=map.getBoundingClientRect(),dpr=Math.min(2,window.devicePixelRatio||1),view=map.viewBox.baseVal;
  const scale=Math.min(screen.width/view.width,screen.height/view.height),width=view.width*scale,height=view.height*scale;
  for(const [name,value] of [['x',view.x],['y',view.y],['width',view.width],['height',view.height]])if(host.getAttribute(name)!==String(value))host.setAttribute(name,value);
  const key=[width,height,dpr,view.x,view.y,view.width,view.height].join('|');if(key===state.drawKey){if(host.__depthImage!==state.imageSource){host.setAttribute('href',state.imageSource);host.__depthImage=state.imageSource}return}state.drawKey=key;
  canvas.width=Math.round(width*dpr);canvas.height=Math.round(height*dpr);
  const ox=0,oy=0;
  gl.viewport(0,0,canvas.width,canvas.height);gl.clearColor(.286,.235,.196,1);gl.clearDepth(1);gl.enable(gl.DEPTH_TEST);gl.depthFunc(gl.LEQUAL);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT);gl.useProgram(program);
  const uniform=name=>gl.getUniformLocation(program,name),R=relief.region;
  gl.uniform4f(uniform('uP'),...depthProjection);gl.uniform4f(uniform('uView'),view.x,view.y,scale,0);gl.uniform4f(uniform('uScreen'),ox,oy,width,height);gl.uniform4f(uniform('uRegion'),R.x,R.y,R.w,R.h);
  gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,state.texture);gl.uniform1i(uniform('uTexture'),0);gl.drawElements(gl.TRIANGLES,state.count,gl.UNSIGNED_INT,0);
  // One cached bitmap participates in SVG lighting/blending reliably, unlike a
  // separate canvas stacking context. Encode only on terrain or camera changes.
  state.imageSource=canvas.toDataURL('image/png');host.setAttribute('href',state.imageSource);host.__depthImage=state.imageSource;
}

function depthLift(node,x,y,feet=0,explicitHeight=null) {
  const previous=depthTransforms.get(node),current=node.getAttribute('transform')||'';
  const original=previous&&current===previous.applied?previous.original:current;
  const offset=battlefieldVerticalOffset(explicitHeight ?? battlefieldGroundHeight(x,y));
  const applied=`translate(${offset.x.toFixed(3)} ${(offset.y-feet).toFixed(3)}) ${original}`;
  if(current!==applied)node.setAttribute('transform',applied);
  depthTransforms.set(node,{original,applied});
}

function depthLiftObjects(map) {
  for(const node of map.querySelectorAll('.troop, .corpse, .trench-rifle-crate, .mg[data-mg-trench], .mg-wreck, .lamp-body, .ordnance-cloud, .ordnance-burst, .grenade-burst, .bullet-impact, .communication-hit, .impact')){
    const saved=depthTransforms.get(node),text=node.getAttribute('transform')||'',base=saved&&saved.applied===text?saved.original:text;
    const match=base.match(/translate\(\s*(-?[\d.]+)[ ,]+(-?[\d.]+)/);if(!match)continue;
    depthLift(node,+match[1],+match[2],node.classList.contains('troop')?17:0);
  }
  for(const node of map.querySelectorAll('.lamp-glow'))depthLift(node,+node.getAttribute('cx'),+node.getAttribute('cy'));
  for(const node of map.querySelectorAll('.aim-mark'))depthLift(node,+node.getAttribute('cx'),+node.getAttribute('cy'));
  for(const node of map.querySelectorAll('.crate-hit-target'))depthLift(node,+node.getAttribute('x')+11,+node.getAttribute('y')+11);
  for(const node of map.querySelectorAll('.mg-hit-target'))depthLift(node,+node.getAttribute('x')+20,+node.getAttribute('y')+15);
  // Dugout artwork is baked into the surface, and its precise outline follows it.
  for(const node of map.querySelectorAll('.dugout-hit')){
    const previous=depthTransforms.get(node),text=node.getAttribute('transform')||'',base=previous&&previous.applied===text?previous.original:text;
    const probe=document.createElementNS('http://www.w3.org/2000/svg','g');probe.setAttribute('transform',base);
    const matrix=probe.transform.baseVal.consolidate()?.matrix;if(matrix){const point=new DOMPoint(0,0).matrixTransform(matrix);depthLift(node,point.x,point.y);}
  }
}

export function battlefieldDepthSync() {
  const map=document.querySelector('svg.map');
  if(!angledBattlefield()||!map?.querySelector('.battlefield-plane')){
    document.documentElement.removeAttribute('data-trench-depth');depthRenderer?.canvas.remove();return;
  }
  if(depthUnavailable)return;
  try{
    const state=depthRenderer||(depthRenderer=depthInit());if(!state){depthUnavailable=true;return}
    const region=depthRegion(),key=[region.x,region.y,region.w,region.h,centralSapBuilt()].join('|');
    if(key!==state.meshKey)depthMesh(state,region,key);
    const ground=map.querySelector('.battlefield-ground');if(!ground)return;
    if(state.ground!==ground){state.observer?.disconnect();state.ground=ground;state.dirty=true;state.observer=new MutationObserver(()=>{state.dirty=true});state.observer.observe(ground,{subtree:true,attributes:true,childList:true})}
    const now=performance.now();
    if(!state.busy&&state.dirty&&(!state.ready||now-state.checked>750)){
      state.checked=now;state.dirty=false;
      const source=ground.innerHTML;
      if(source!==state.source)depthTexture(state,map,source);
    }
    if(state.ready){document.documentElement.dataset.trenchDepth='on';depthDraw(state,map);depthLiftObjects(map);depthLiftEffects(map)}
  }catch(error){depthFail(error)}
}

export function install_battlefield_depth() {
  const previous=updateScene;
  write_updateScene(function(){previous();battlefieldDepthSync()});
}

// Correct visual trajectories only; ammunition, range, accuracy and hit timing
// continue to use their existing unprojected values.
export function battlefieldBulletPoint(bullet,x,y) {
  if(!angledBattlefield()||!depthRenderer?.ready)return {x,y};
  let origin=depthBulletOrigins.get(bullet);
  if(!origin){
    const shooter=G.men.find(s=>s.id===bullet.visionShooter);
    const p=shooter?posOf(shooter):{x:bullet.originX??bullet.x,y:bullet.originY??bullet.y};
    const gunDirection=bullet.side===1?-1:1;
    origin={x:bullet.originX??p.x,y:bullet.originY??p.y,
      height:bullet.machineGun?battlefieldGroundHeight(p.x-gunDirection*26,p.y+6):battlefieldGroundHeight(p.x,p.y)+24};
    depthBulletOrigins.set(bullet,origin);
  }
  const range=Math.hypot(bullet.tx-origin.x,bullet.ty-origin.y)||1;
  const fraction=Math.min(1,Math.hypot(x-origin.x,y-origin.y)/range);
  const targetHeight=battlefieldGroundHeight(bullet.tx,bullet.ty)+(bullet.id?24:0);
  const offset=battlefieldVerticalOffset(origin.height+(targetHeight-origin.height)*fraction);
  return {x:x+offset.x,y:y+offset.y};
}

function depthLiftEffects(map) {
  const shells=map.querySelectorAll('.artillery-round');
  for(let i=0;i<shells.length;i++){
    const shell=G.shells[i];if(!shell)continue;
    const t=Math.max(0,Math.min(1,(shell.elapsed||0)/(shell.flight||1)));
    const height=battlefieldGroundHeight(shell.ox??shell.x,shell.oy??shell.y)*(1-t)+battlefieldGroundHeight(shell.tx,shell.ty??shell.y)*t;
    depthLift(shells[i],shell.x,shell.y,0,height);
  }
  const grenades=map.querySelector('.hand-grenade-layer');
  if(grenades)for(let i=0;i<(G.grenadeShots||[]).length;i++){
    const shot=G.grenadeShots[i],node=grenades.children[i];if(!node)continue;
    const t=Math.max(0,Math.min(1,(G.seconds-shot.at)/MW_GRENADE.flight));
    const height=(battlefieldGroundHeight(shot.ox,shot.oy)+24)*(1-t)+battlefieldGroundHeight(shot.tx,shot.ty)*t;
    depthLift(node,shot.tx,shot.ty,0,height);
  }
  for(const node of map.querySelectorAll('.mw-sight-layer path')){
    const raw=node.getAttribute('d')||'',previous=depthPaths.get(node);
    if(previous?.applied===raw&&previous.mesh===depthRenderer.meshKey)continue;
    const original=previous?.applied===raw?previous.original:raw;
    // Sight polygons and confirmed paths use absolute M/L coordinates. Leave
    // approximate memory brackets alone: they deliberately indicate an area.
    if(/[hlmv]/.test(original))continue;
    const applied=original.replace(/([ML])(-?[\d.]+) (-?[\d.]+)/g,(_,command,x,y)=>{const p=battlefieldGroundPoint(+x,+y);return command+p.x.toFixed(2)+' '+p.y.toFixed(2)});
    node.setAttribute('d',applied);depthPaths.set(node,{original,applied,mesh:depthRenderer.meshKey});
  }
}

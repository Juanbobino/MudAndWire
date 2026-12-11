// Orthographic presentation shared by the map, sprites, and pointer input.
// World positions and the vision grid stay in their original map coordinates.
import { MW_SETTINGS } from './settings.js';

const yaw = -10 * Math.PI / 180;
const pitch = Math.sin(52 * Math.PI / 180);
const cosine = Math.cos(yaw);
const sine = Math.sin(yaw);
const groundMatrix = `matrix(${cosine} ${sine * pitch} ${-sine} ${cosine * pitch} 0 0)`;
const uprightMatrix = `matrix(${cosine} ${-sine} ${sine / pitch} ${cosine / pitch} 0 0)`;

export function angledBattlefield() {
  return MW_SETTINGS?.battlefieldView === 'angled';
}

export function battlefieldProject(x, y) {
  if (!angledBattlefield()) return {x, y};
  return {x: cosine * x - sine * y, y: pitch * (sine * x + cosine * y)};
}

function cameraUnproject(x, y) {
  return {x: cosine * x + sine * y / pitch, y: -sine * x + cosine * y / pitch};
}

function transformedBounds(box, transform) {
  const corners = [box.x, box.x + box.w].flatMap(x => [box.y, box.y + box.h].map(y => transform(x, y)));
  const x = Math.min(...corners.map(p => p.x)), y = Math.min(...corners.map(p => p.y));
  return {x, y, w: Math.max(...corners.map(p => p.x)) - x, h: Math.max(...corners.map(p => p.y)) - y};
}

export function battlefieldViewBox(bounds) {
  if (!angledBattlefield()) return bounds;
  const aspect = bounds.w / bounds.h;
  const narrow = aspect < 1.12;
  const field = narrow ? bounds : {x: -150, y: 0, w: 1150, h: 520};
  const frame = transformedBounds(field, battlefieldProject);
  const height = Math.max(frame.h + 24, frame.w / aspect);
  const width = height * aspect;
  return {x: frame.x + (frame.w - width) / 2, y: frame.y + (frame.h - height) / 2 - 5, w: width, h: height};
}

export function battlefieldPaintBounds(bounds) {
  if (!angledBattlefield()) return bounds;
  const view = battlefieldViewBox(bounds);
  const area = transformedBounds(view, cameraUnproject);
  // A portrait drag updates the viewBox between full draws. Prepaint both ends.
  if (bounds.w / bounds.h < 1.12) {
    area.x -= bounds.x + 150;
    area.w += 1150 - bounds.w;
  }
  return {x: Math.floor(area.x)-4, y: Math.floor(area.y)-4, w: Math.ceil(area.w)+9, h: Math.ceil(area.h)+9};
}

export function battlefieldBoxString(box) {
  return [box.x, box.y, box.w, box.h].map(n => n.toFixed(2)).join(' ');
}

// Keep the sprite's reference pixel fixed on the projected ground (feet or gun muzzle).
export function uprightAt(x = 0, y = 0) {
  if (!angledBattlefield()) return '';
  return ` translate(${x} ${y}) ${uprightMatrix} translate(${-x} ${-y})`;
}

export function battlefieldScene(markup) {
  if (!angledBattlefield()) return markup;
  const start = markup.indexOf('</defs>') + '</defs>'.length;
  const end = markup.lastIndexOf('</svg>');
  return markup.slice(0, start) + '<image class="depth-viewport" pointer-events="none" aria-hidden="true" preserveAspectRatio="none"/>' + `<g class="battlefield-plane" transform="${groundMatrix}">` +
    markup.slice(start, end) + '</g>' + markup.slice(end);
}

export function sortBattlefieldTroops(layer) {
  if (!layer) return;
  const entries = Array.from(layer.children, node => {
    const translation = node.transform.baseVal.getItem(0).matrix;
    return {node, depth: sine * translation.e + cosine * translation.f};
  });
  entries.sort((a, b) => a.depth - b.depth);
  let next = layer.firstElementChild;
  for (const {node} of entries) {
    if (node !== next) layer.insertBefore(node, next);
    else next = next.nextElementSibling;
  }
}

// Draw raised objects inside their real, clickable ground footprint. Heights are
// screen-vertical, converted back into ground coordinates before the group is tilted.
function cameraFace(points, fill, stroke = '#302a20') {
  const coordinates = points.map(([x, y, height = 0]) => {
    const rise = cameraUnproject(0, -height);
    return (x + rise.x).toFixed(2) + ',' + (y + rise.y).toFixed(2);
  });
  return `<polygon points="${coordinates.join(' ')}" fill="${fill}" stroke="${stroke}" stroke-width="1.25" stroke-linejoin="round"/>`;
}

export function angledTentArt(medical) {
  const w = 32, d = 19, h = 30;
  const left = [-w,-d], right = [w,-d], nearRight = [w,d], nearLeft = [-w,d];
  const ridge = [0,-d,h], gable = [0,d,h];
  const cloth = medical ? ['#a69b7c','#91866a','#85795e'] : ['#928565','#726b52','#665d46'];
  const roof = cameraFace([left,ridge,gable,nearLeft],cloth[0]) +
    cameraFace([ridge,right,nearRight,gable],cloth[1]) + cameraFace([nearLeft,gable,nearRight],cloth[2]);
  const entrance = cameraFace([[-8,d],[0,d,17],[8,d]],'#302b24');
  const ties = [-1,1].flatMap(side => [-1,1].map(end => {
    const raised = cameraUnproject(0,-h/2);
    return `<path d="M${side*w/2+raised.x} ${end*d+raised.y}L${side*(w+9)} ${end*(d+6)}" stroke="#ad9c78" fill="none"/>`;
  })).join('');
  const mark = (x1,x2,y1,y2,color) => cameraFace([[x1,y1],[x2,y1],[x2,y2],[x1,y2]].map(([x,y])=>[x,y,h*(1-x/w)+.3]),color,color);
  const emblem = medical ? mark(7,23,-9,9,'#ded4b5')+mark(13,17,-7,7,'#994c3c')+mark(9,21,-2,2,'#994c3c') : '';
  return `<ellipse cx="4" cy="5" rx="43" ry="24" fill="#211c16" opacity=".38"/>${ties}${roof}${entrance}${emblem}`;
}

export function angledCrateArt() {
  const a=[-9,-6,9], b=[9,-6,9], c=[9,7,9], d=[-9,7,9];
  return cameraFace([[-9,-6],a,d,[-9,7]],'#765331') +
    cameraFace([[-9,7],d,c,[9,7]],'#9a683b') + cameraFace([a,b,c,d],'#ba8951') +
    cameraFace([[-8,7,1],[-8,7,3],[8,7,9],[8,7,7]],'#c3955d');
}

export function battlefieldVerticalOffset(height) {
  return angledBattlefield() ? cameraUnproject(0, -height) : {x: 0, y: 0};
}

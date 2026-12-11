import { angledBattlefield, battlefieldProject, uprightAt } from './battlefield-camera.js';
// soldier rendering. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { XPN, XS } from './configuration.js';
import { SOLDIER_FRAME_METRICS } from './sprite-definitions.js';
import { desc, inT, isolated, soldierMorale, tn } from './supplies-and-calendar.js';
import { IDLE_NAMES, posOf, trenchLifeDanger, visibleIdle } from './movement-and-work.js';
import { mwGuns } from './emplacements-and-wire.js';

export let soldierGaits, WALK_ART, WORK_FRAMES, WORK_VIEW, WORK_STROKES;

// ---------- rendering ----------
export function activitySvg(s, a) {
  if (!a || a.kind !== 'smoke') return '';
  return `<g class="idle-cue idle-smoke"><path d="M0 -10l4 -1" stroke="#d8c9a0" stroke-width="1" stroke-linecap="round"/><rect x="3.7" y="-12" width="1.5" height="1.5" fill="#e78b45"/><circle class="smoke-puff p1" cx="6" cy="-15" r="2.2"/><circle class="smoke-puff p2" cx="9" cy="-20" r="2.8"/><circle class="smoke-puff p3" cx="12" cy="-26" r="3.2"/></g>`;
}

export function soldierGait(s, position) {
  let gait = soldierGaits.get(s);
  const face = s.side === 1 !== !!position.flip ? -1 : 1;
  const moving = soldierPose(s, position) === 'walk';
  if (!gait || !moving || !gait.moving || G.seconds < gait.seconds) {
    gait = {
      distance: 0,
      x: position.x,
      y: position.y,
      seconds: G.seconds,
      moving,
      face,
      dx: face,
      dy: 0
    };
    soldierGaits.set(s, gait);
    return gait;
  }
  if (G.seconds === gait.seconds) return gait;
  const dx = position.x - gait.x,
    dy = position.y - gait.y,
    distance = Math.hypot(dx, dy);
  if (distance > .01 && distance <= 24) {
    gait.distance = (gait.distance + distance) % 22;
    const blend = Math.min(1, distance / 3);
    gait.dx += (dx / distance - gait.dx) * blend;
    gait.dy += (dy / distance - gait.dy) * blend;
    // Follow travel across open ground and connections. Keep facing stable on a zigzag vertical trench.
    if (Math.abs(dx) > Math.abs(dy) * .8) gait.face = Math.sign(dx);
  } else if (distance > 24) {
    gait.distance = 0;
    gait.face = face;
    gait.dx = face;
    gait.dy = 0;
  }
  gait.x = position.x;
  gait.y = position.y;
  gait.seconds = G.seconds;
  return gait;
}

export function walkerGeometry(art, gait) {
  const phase = (gait?.distance || 0) / 22;
  const horizontal = Math.abs(gait?.dx ?? 1),
    vertical = gait?.dy ?? 0;
  const bob = -.6 * Math.abs(Math.sin(phase * Math.PI * 2));
  const leg = (offset, near) => {
    const step = (phase + offset) % 1;
    const swing = step >= .5,
      t = swing ? (step - .5) * 2 : step * 2;
    const along = swing ? -5.5 + 11 * t * t * (3 - 2 * t) : 5.5 - 11 * t;
    const lift = swing ? 2.9 * Math.sin(t * Math.PI) : 0;
    const footX = art.hip + (near ? 1.4 : -1.4) + along * horizontal;
    const floor = 15.3 + along * vertical * .67 - lift;
    const kneeX = art.hip + (footX - art.hip) * .54 + (swing ? 1.65 : .45);
    return {
      seam: `M${(art.hip + (near ? .8 : -.8)).toFixed(2)} ${(1 + bob).toFixed(2)}L${kneeX.toFixed(2)} ${((1 + floor) / 2).toFixed(2)} ${footX.toFixed(2)} ${(floor - .6).toFixed(2)}`,
      boot: `M${(footX - 1.2).toFixed(2)} ${floor.toFixed(2)}h3.6`
    };
  };
  return {
    bob,
    far: leg(.5, false),
    near: leg(0, true)
  };
}

export function walkerMarkup(s) {
  const team = s.side === 0 ? 'blue' : 'red',
    art = WALK_ART[team];
  const geometry = walkerGeometry(art, soldierGaits.get(s));
  const leg = (key, shade) => `<g class="walk-${key}" filter="url(#soldier-colours)"><path class="walk-seam" d="${geometry[key].seam}" stroke="${art.outline}" stroke-width="3.55"/>
    <path class="walk-seam" d="${geometry[key].seam}" stroke="${shade}" stroke-width="2"/>
    <path class="walk-boot" d="${geometry[key].boot}" stroke="${art.boot}" stroke-width="2.2"/></g>`;
  return `<g class="soldier-walker" fill="none" stroke-linejoin="round" pointer-events="none">
    ${leg('far', art.shade)}${leg('near', art.cloth)}
    <svg class="walk-torso" x="${art.x}" y="-17" width="${art.torso.split(' ')[2] * 34 / (team === 'blue' ? 334 : 366)}"
      height="${art.torso.split(' ')[3] * 34 / (team === 'blue' ? 334 : 366)}" viewBox="${art.torso}" overflow="hidden"
      transform="translate(0 ${geometry.bob.toFixed(2)})"><use href="#soldier-sheet-${team}"/></svg></g>`;
}

export function updateWalker(node, s, gait) {
  const walker = node.querySelector('.soldier-walker');
  if (!walker) {
    node.querySelector('.flipper')?.insertAdjacentHTML('beforeend', walkerMarkup(s));
    return;
  }
  const geometry = walkerGeometry(WALK_ART[s.side === 0 ? 'blue' : 'red'], gait);
  for (const key of ['near', 'far']) {
    const leg = walker.querySelector('.walk-' + key);
    leg.querySelectorAll('.walk-seam').forEach(path => path.setAttribute('d', geometry[key].seam));
    leg.querySelector('.walk-boot').setAttribute('d', geometry[key].boot);
  }
  walker.querySelector('.walk-torso').setAttribute('transform', `translate(0 ${geometry.bob.toFixed(2)})`);
}
// Tool strokes use the simulation clock and the existing rifle-free crew sprites.

export function workFrameArt(team, task, index) {
  const phase = index / WORK_FRAMES,
    keys = WORK_STROKES[task];
  const next = keys.findIndex(key => key[0] > phase),
    a = keys[next - 1],
    b = keys[next];
  const t = (phase - a[0]) / (b[0] - a[0]),
    ease = t * t * (3 - 2 * t);
  const [lean, x, y, angle] = a.slice(1).map((v, i) => +(v + (b[i + 1] - v) * ease).toFixed(2));
  const rad = angle * Math.PI / 180,
    gripX = (x + 6 * Math.cos(rad)).toFixed(2),
    gripY = (y + 6 * Math.sin(rad)).toFixed(2);
  const cloth = team === 'blue' ? '#555135' : '#595858',
    skin = team === 'blue' ? '#d1c094' : '#d3c3a3';
  const shoulderX = (-1 + Math.sin(lean * Math.PI / 180) * 8).toFixed(2);
  const tool = task === 'dig' ? '<path d="M13 -1.7H17L19 0 17 2H13Z" fill="#878471" stroke="#403f33"/>' : '<rect x="10" y="-3" width="4" height="6" fill="#797164" stroke="#423b30"/>';
  const reach = task === 'dig' ? 15 : 11;
  let soil = '';
  if (task === 'dig' && phase >= .42 && phase < .72) {
    soil = `<path d="M14 -2l2 -2 2 1v2h-4Z" transform="translate(${x} ${y}) rotate(${angle})" fill="#947453"/>`;
  } else if (task === 'dig' && phase >= .72 && phase < .94) {
    const toss = (phase - .72) / .22;
    soil = `<g transform="translate(${(18 + 7 * toss).toFixed(2)} ${(-9 - 5 * toss + 23 * toss * toss).toFixed(2)})" fill="#997754" opacity="${(1 - toss * toss).toFixed(2)}"><rect width="2.5" height="2"/><rect x="-2" y="2" width="1.4" height="1.4"/></g>`;
  }
  return `<symbol id="soldier-frame-${team}-${task}-${index}" viewBox="-12 -18 39 38">
    <use href="#work-base-${team}" clip-path="url(#work-legs)"/>
    <g transform="rotate(${lean} -2 3)"><use href="#work-base-${team}" clip-path="url(#work-torso)"/></g>
    ${task === 'hammer' ? '<path d="M15 6v9" stroke="#705337" stroke-width="2.2"/>' : ''}
    <g transform="translate(${x} ${y}) rotate(${angle})"><path d="M-2 0H${reach}" stroke="#3d3022" stroke-width="2"/><path d="M-2 0H${reach}" stroke="#ae8958" stroke-width="1.1"/>${tool}</g>
    <path d="M${shoulderX} -6L-2 0 ${x} ${y}M${shoulderX} -5L1 1 ${gripX} ${gripY}" fill="none" stroke="#302e25" stroke-width="3.3" stroke-linejoin="bevel"/>
    <path d="M${shoulderX} -6L-2 0 ${x} ${y}M${shoulderX} -5L1 1 ${gripX} ${gripY}" fill="none" stroke="${cloth}" stroke-width="2.1"/>
    <g fill="${skin}"><rect x="-1" y="-1" width="2" height="2" transform="translate(${x} ${y})"/><rect x="-1" y="-1" width="2" height="2" transform="translate(${gripX} ${gripY})"/></g>${soil}
  </symbol>`;
}

export function workSpriteDefs() {
  // The upper crop stops at the sleeve, allowing both hands to grip the moving tool.
  let out = '<clipPath id="work-legs"><rect x="-12" y="3" width="26" height="16"/></clipPath><clipPath id="work-torso"><path d="M-12 -18H13V-5H1V3.6H-12Z"/></clipPath>';
  for (const team of ['blue', 'red']) {
    const frame = SOLDIER_FRAME_METRICS[team + '-gunner'];
    out += `<g id="work-base-${team}"><use href="#soldier-frame-${team}-gunner" x="${frame.x}" y="${frame.y}" width="${frame.width}" height="${frame.height}"/></g>`;
    for (const task of Object.keys(WORK_STROKES)) {
      for (let i = 0; i < WORK_FRAMES; i++) {
        SOLDIER_FRAME_METRICS[`${team}-${task}-${i}`] = WORK_VIEW;
        out += workFrameArt(team, task, i);
      }
    }
  }
  return out;
}

export function workPose(s) {
  const project = s.job.type === 'trenchWork' ? G.trenches[s.job.idx]?.project?.type : s.job.type;
  const task = project === 'wire' || project === 'op' ? 'hammer' : 'dig';
  const period = (task === 'hammer' ? 2.6 : 3.8) + s.id % 5 * .12;
  const phase = (G.seconds / period + s.id * .371) % 1;
  return task + '-' + Math.floor(phase * WORK_FRAMES);
}

export function soldierPose(s, position) {
  if (s.rescuedBy) return 'stretcher';
  if (s.role === 'hospital') {
    const trip = G.hospitalRuns.find(r => r.patient === s.id);
    return trip && (trip.phase === 'out' || trip.walking && trip.phase === 'in') ? position?.walk ? 'walk' : 'stand' : 'stretcher';
  }
  if (s.wounded || s.role === 'down') return 'injured';
  if (s.role === 'mg') return 'gunner';
  if (position?.cover || s.role === 'raid' && (s.side === 1 || G.raid?.frozen)) return 'prone';
  const assembling = G.attackPending && G.attackStage?.ids.includes(s.id);
  if ((assembling || s.role === 'assaultAssembly') && !position?.walk) return 'ready';
  if (s.role === 'work' && s.workTravel?.phase !== 'work') return position?.walk ? 'walk' : 'stand';
  if (s.role === 'work' && s.job && !position?.walk) return workPose(s);
  if (position?.walk) return 'walk';
  if (s.side === 0 && s.role === 'line' && !s.idle && !position?.walk && G.trenches[s.t]?.captured && G.trenches[s.t].consol < 100 && !trenchLifeDanger(s) && inT(s.t, 0).filter(m => m.role === 'line' && !m.wounded).slice(0, 2).some(m => m.id === s.id)) return workPose({
    ...s,
    job: {
      type: 'consolidation'
    }
  });
  return 'stand';
}

export function soldierFrameKey(s, position, forcedPose) {
  const pose = forcedPose || soldierPose(s, position);
  return (s.side === 0 ? 'blue' : 'red') + '-' + (pose === 'walk' ? 'stand' : pose);
}

export function soldierSpriteMarkup(s, position, forcedPose) {
  const key = soldierFrameKey(s, position, forcedPose),
    frame = SOLDIER_FRAME_METRICS[key];
  return `<use class="soldier-sprite" data-pose="${key}" href="#soldier-frame-${key}"
    x="${frame.x}" y="${frame.y}" width="${frame.width}" height="${frame.height}"/>`;
}

export function updateSoldierPose(node, s, position) {
  const sprite = node.querySelector('.soldier-sprite'),
    key = soldierFrameKey(s, position);
  if (!sprite || sprite.getAttribute('data-pose') === key) return;
  const frame = SOLDIER_FRAME_METRICS[key];
  sprite.setAttribute('data-pose', key);
  sprite.setAttribute('href', '#soldier-frame-' + key);
  for (const attribute of ['x', 'y', 'width', 'height']) sprite.setAttribute(attribute, frame[attribute]);
}

export function troopSvg(s) {
  const mine = s.side === 0,
    sel = mine && G.selection.includes(s.id),
    idle = visibleIdle(s),
    idleName = idle ? IDLE_NAMES[idle.kind] : '',
    cue = activitySvg(s, idle),
    pose = posOf(s);
  let marks = '';
  if (mine) {
    for (let k = 0; k < s.xp; k++) marks += `<rect x="${-7 + k * 6}" y="-23" width="5" height="3" fill="#f1d77a" stroke="#26271e" stroke-width="1"/>`;
    if (s.wounded) marks += `<g transform="translate(9 -19)"><rect x="-5" y="-5" width="10" height="10" fill="#f3ead8" stroke="#26271e" stroke-width="1"/><rect x="-1.5" y="-4" width="3" height="8" fill="#c8402f"/><rect x="-4" y="-1.5" width="8" height="3" fill="#c8402f"/></g>`;else {
      if (s.fat >= 35) marks += `<rect x="-9" y="18" width="18" height="3" fill="#10120e"/><rect x="-9" y="18" width="${(18 * s.fat / 100).toFixed(1)}" height="3" fill="${s.fat >= 70 ? '#ba705b' : '#d9b25a'}"/>`;
      if (s.shaken > 0) marks += `<rect x="-13" y="-18" width="3" height="8" fill="#ffb347"/><rect x="-13" y="-8" width="3" height="3" fill="#ffb347"/>`;
    }
  }
  if (mine && !s.wounded && s.role !== 'mg' && s.rounds === 0) marks += `<g transform="translate(-15 -17)"><rect width="7" height="10" fill="#d9caa4" stroke="#29271e"/><path d="M1 2L6 8M6 2L1 8" stroke="#9b4435" stroke-width="1.5"/><title>Empty rifle — order back to rear stock</title></g>`;
  if (sel) marks += `<text y="28" text-anchor="middle" fill="#f1e3b9" stroke="#24241d" stroke-width="2" paint-order="stroke" font-size="8">${s.role === 'mg' ? 'MG crew' : s.rounds + '/10 · ' + Math.round(soldierMorale(s)) + '% morale'}</text>`;
  if (mine && soldierMorale(s) < 20) marks += `<path d="M-10 16h20" stroke="#d48868" stroke-width="2"><title>Morale low · relieve this soldier</title></path>`;
  return `<g class="troop ${soldierPose(s, pose) === 'walk' ? 'walking' : ''} ${pose.cover ? 'taking-cover' : ''} ${mine ? 'selectable' : ''} ${sel ? 'selected' : ''} ${s.wounded ? 'wounded' : ''} ${idle ? `idle-${idle.kind}` : ''}" data-id="${s.id}" ${mine ? `data-act="${s.role === 'assault' ? 'assaultPick' : 'sel'}" data-arg="${s.id}"` : ''}>${angledBattlefield() ? `<ellipse cx="1" cy="17" rx="8" ry="3" fill="#1e1a15" opacity=".37" pointer-events="none"/><g class="standing-art" transform="${uprightAt(0,17)}">` : ''}<rect class="troop-hit" x="-15" y="-20" width="30" height="40"/><circle class="selring" r="16"/><g class="flipper">${soldierSpriteMarkup(s, pose)}${soldierPose(s, pose) === 'walk' ? walkerMarkup(s) : ''}</g>${cue}${marks}${angledBattlefield() ? '</g>' : ''}<title>${mine ? `${desc(s)} · ${XPN[s.xp]} · ${tn(s.t)}${idleName ? ' · ' + idleName : ''}` : 'Enemy soldier'}</title></g>`;
}

export function ownershipFlags() {
  const direction = G.wind === 1 ? 1 : -1;
  // Match the flutter phase across battlefield redraws.
  const phase = (performance.now() % 1600).toFixed(0);
  return XS.map((x, i) => {
    const own = i <= G.F;
    if (angledBattlefield()) return angledOwnershipFlag(x, i, own, direction, phase);
    const [cloth, light, fold] = own ? ['#7090a1', '#91acb3', '#506e80'] : ['#b47762', '#cd9478', '#875346'];
    return `<g class="trench-owner-flag ${own ? 'mine' : ''}" ${own ? `data-act="selT" data-arg="${i}"` : ''} transform="translate(${x - 9} 40)${uprightAt(0,20)}">
      <rect x="-24" y="-5" width="50" height="27" fill="transparent"/>
      <g transform="translate(1 1) scale(${direction} 1)" pointer-events="none">
        <g class="flag-wave" style="--flag-phase:-${phase}ms">
          <path d="M0 0H8L13 2H19L23 1V12L19 14H13L8 12H0Z" fill="${cloth}" stroke="#26231e" stroke-width="2.2" stroke-linejoin="bevel"/>
          <path d="M1 1H8L13 3H19L22 2V4L19 5H13L8 3H1Z" fill="${light}"/>
          <path d="M1 7H8L13 9H19L22 8V11L19 13H13L8 11H1Z" fill="${fold}"/>
          <path d="M13 4h2v2h-2zM18 10h2v1h-2z" fill="${light}" opacity=".45"/>
        </g>
      </g>
      <path d="M-1 -1H3V20H-1Z" fill="#816b50" stroke="#2f271e" stroke-width="2" pointer-events="none"/>
      <path d="M0 0H1V18H0Z" fill="#b29a73" pointer-events="none"/>
      <rect x="-1" y="-2" width="4" height="3" fill="#b6a07a" stroke="#30261c" pointer-events="none"/>
      <title>${own ? 'Your trench — click to select its garrison' : 'Enemy trench'}</title>
    </g>`;
  }).join('');
}

// 2.5D flag: a standing pole with a shaded, folded cloth that runs along the
// projected trench axis, a dug-in base, and shadows on the ground like the
// tents, crates and soldiers. The ground anchor matches the top-down flag.
function angledOwnershipFlag(x, i, own, direction, phase) {
  const cloth = own ? '#7090a1' : '#b47762';
  const axis = battlefieldProject(1, 0);
  const slope = (Math.atan2(axis.y, axis.x) * 180 / Math.PI).toFixed(2);
  const reach = 26 * direction;
  return `<g class="trench-owner-flag ${own ? 'mine' : ''}" ${own ? `data-act="selT" data-arg="${i}"` : ''} transform="translate(${x - 9} 60)">
      <g pointer-events="none">
        <polygon points="${2 * direction},1 ${reach},3 ${reach},7 ${2 * direction},6" fill="#1e1a15" opacity=".34"/>
        <ellipse cx="1" cy="1" rx="7" ry="5" fill="#1e1a15" opacity=".4"/>
        <ellipse cx="0" cy="0" rx="5" ry="4" fill="#4a3c2c" stroke="#2a221a" stroke-width="1"/>
        <ellipse cx="-1" cy="-1" rx="3" ry="2" fill="#5d4b36"/>
      </g>
      <g transform="${uprightAt(0, 0)}">
        <rect x="${direction > 0 ? -6 : -27}" y="-40" width="33" height="44" fill="transparent"/>
        <g transform="translate(0 -35) skewY(${slope}) scale(${direction} 1)" pointer-events="none">
          <g class="flag-wave" style="--flag-phase:-${phase}ms">
            <path d="M1 0H8L13 2H19L25 0V13L19 15H13L8 13H1Z" fill="${cloth}" stroke="#26231e" stroke-width="1.6" stroke-linejoin="bevel"/>
            <polygon points="8,0.8 13,2.8 13,14.2 8,12.2" fill="#10120e" opacity=".3"/>
            <polygon points="13,2.8 19,2.8 19,14.2 13,14.2" fill="#f3ead8" opacity=".16"/>
            <polygon points="19,2.8 24.2,1.1 24.2,12.4 19,14.2" fill="#10120e" opacity=".14"/>
            <polygon points="1.8,0.8 8,0.8 13,2.8 19,2.8 24.2,1.1 24.2,2.6 19,4.2 13,4.2 8,2.2 1.8,2.2" fill="#f3ead8" opacity=".22"/>
            <polygon points="1.8,10.8 8,12.2 13,14.2 19,14.2 24.2,12.4 24.2,11 19,12.6 13,12.6 8,10.6 1.8,9.4" fill="#10120e" opacity=".25"/>
          </g>
        </g>
        <g pointer-events="none">
          <rect x="-1.5" y="-36" width="3" height="37" fill="#816b50" stroke="#2f271e" stroke-width="1.4"/>
          <rect x="-1" y="-35" width="1.2" height="35" fill="#b29a73"/>
          <rect x="0.6" y="-35" width="0.8" height="35" fill="#5b4733"/>
          <circle cx="0" cy="-37.5" r="2.2" fill="#c9a96a" stroke="#30261c" stroke-width="1"/>
          <circle cx="-0.7" cy="-38.2" r=".8" fill="#ecd9a4"/>
        </g>
      </g>
      <title>${own ? 'Your trench — click to select its garrison' : 'Enemy trench'}</title>
    </g>`;
}

export function trenchHud() {
  return XS.map((x, t) => {
    const T = G.trenches[t],
      own = t <= G.F;
    let st = '';
    if (G.assault.some(a => a?.engaged && a.to === t)) st = 'CONTESTED';else if (T.supp > 0) st = 'PINNED';else if (T.consol < 100) st = `DIGGING IN ${Math.floor(T.consol)}%`;else if (own && t > 0 && isolated(t)) st = 'CUT OFF';
    const raidStatus = [];
    if (T.raidWireKnown && !own) raidStatus.push('WIRE ' + Math.round(T.wire || 0) + '%');
    if (T.raidGunKnown && !own) {
      const known = mwGuns(t).filter(g => g.mgObserved);
      if (known.some(g => g.mgDestroyed)) raidStatus.push('MG WRECK OBSERVED');else if (G.seconds < (T.mgJam || 0)) raidStatus.push('MG SILENCED ' + Math.ceil(T.mgJam - G.seconds) + 's');else raidStatus.push('MG STATUS UNCONFIRMED');
    }
    return `<g class="hud" transform="translate(${x} 62)${uprightAt()}" pointer-events="none">${raidStatus.map((text, i) => `<text y="${(st ? 40 : 28) + i * 11}" fill="#ffd27a">${text}</text>`).join('')}${st ? `<text y="17" fill="#ffd27a">${st}</text>` : ''}${T.project && own ? `<text y="${st ? 28 : 17}" fill="#cfe3a8">WORKS</text>` : ''}${T.op ? '<g transform="translate(24 -16)"><rect x="-2" y="-6" width="4" height="12" fill="#6b5a3c" stroke="#171914"/><rect x="-6" y="-10" width="12" height="5" fill="#b7a078" stroke="#171914"/></g>' : ''}</g>`;
  }).join('');
}
// Visual-only construction, keyed to the existing consolidation and route condition.

export function write_troopSvg(value) { return troopSvg = value; }
export function write_soldierPose(value) { return soldierPose = value; }

export function install_soldier_rendering() {
  soldierGaits = new WeakMap();
  WALK_ART = {
    blue: {
      torso: '566 75 239 189',
      x: -7.846,
      hip: -1.3,
      cloth: '#494523',
      shade: '#333116',
      outline: '#25230e',
      boot: '#25230e'
    },
    red: {
      torso: '576 55 209 213',
      x: -6.231,
      hip: -.7,
      cloth: '#5b5957',
      shade: '#464441',
      outline: '#292827',
      boot: '#292827'
    }
  };
  WORK_FRAMES = 32;
  WORK_VIEW = {
    x: -12,
    y: -18,
    width: 39,
    height: 38
  };
  WORK_STROKES = {
    dig: [[0, 3, 2, -4, 44], [.19, 11, 4, -2, 56], [.34, 20, 4, 1, 62], [.42, 18, 4, 1, 61], [.62, 4, 1, -4, 23], [.73, -5, 1, -5, -13], [.83, 0, 1, -4, 20], [.91, 3, 2, -4, 44], [1, 3, 2, -4, 44]],
    hammer: [[0, 4, 3, -3, 5], [.27, -5, 2, -7, -53], [.34, -6, 2, -7, -58], [.45, 15, 5, 0, 30], [.54, 12, 4, -1, 26], [.77, 4, 3, -3, 5], [1, 4, 3, -3, 5]]
  };
}

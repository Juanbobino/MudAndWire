import { angledBattlefield, angledCrateArt } from './battlefield-camera.js';
// terrain art. Installed by composition.js in the original registration order.
import { ART, G } from './runtime.js';
import { XS } from './configuration.js';
import { TB_DEF, TRENCH_PATHS, cleanConnectionPaths } from './sprite-definitions.js';
import { nightStrength, owner, stockLine, wireOff, wireX } from './supplies-and-calendar.js';
import { trenchXAt } from './movement-and-work.js';
import { capturedLinkProgress, communicationLinkPaths } from './trench-and-map-rendering.js';
import { mwDugoutTransform } from './rest-and-dugouts.js';

export let f1;

// ---------- detailed trench art (static, rendered once into a cached vector image) ----------
export function tPts(d) {
  return [...d.matchAll(/(-?[\d.]+) (-?[\d.]+)/g)].map(m => ({
    x: +m[1],
    y: +m[2]
  }));
}

export function tSample(pts, step, start = 0, end = Infinity) {
  const out = [];
  let acc = 0,
    next = start;
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1],
      b = pts[i],
      L = Math.hypot(b.x - a.x, b.y - a.y);
    if (!L) continue;
    const tx = (b.x - a.x) / L,
      ty = (b.y - a.y) / L;
    while (next <= acc + L && next <= end) {
      const u = (next - acc) / L;
      out.push({
        x: a.x + (b.x - a.x) * u,
        y: a.y + (b.y - a.y) * u,
        tx,
        ty,
        s: next
      });
      next += step;
    }
    acc += L;
  }
  return out;
}

export function tLen(pts) {
  let L = 0;
  for (let i = 1; i < pts.length; i++) L += Math.hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y);
  return L;
}

export function tSegDist(p, a, b) {
  const dx = b.x - a.x,
    dy = b.y - a.y,
    l = dx * dx + dy * dy || 1,
    u = Math.max(0, Math.min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l));
  return Math.hypot(p.x - a.x - u * dx, p.y - a.y - u * dy);
}

export function tNearFloor(p, floors, r) {
  for (const pts of floors) for (let i = 1; i < pts.length; i++) if (tSegDist(p, pts[i - 1], pts[i]) < r) return true;
  return false;
}

export function tOffsetLine(samples, d, side) {
  return 'M' + samples.map(q => {
    const nx = -q.ty * side,
      ny = q.tx * side;
    return `${(q.x + nx * d).toFixed(1)} ${(q.y + ny * d).toFixed(1)}`;
  }).join('L');
}

export function trenchArtSvg(top = -420, bottom = 940, withSap = false) {
  let seed = 90211;
  const R = () => {
    seed = seed * 16807 % 2147483647;
    return seed / 2147483647;
  };
  const TOP = top,
    BOT = bottom;
  const lines = TRENCH_PATHS.map((d, t) => {
    const p = tPts(d);
    p.unshift({
      x: p[0].x,
      y: TOP
    });
    p.push({
      x: p[p.length - 1].x,
      y: BOT
    });
    return {
      pts: p,
      t,
      main: true
    };
  });
  const conns = cleanConnectionPaths().map((d, i) => {
    const pts = tPts(d),
      front = i % 2 === 0 ? 2 : 3;
    if (withSap) {
      pts.pop(); // Replace the old cul-de-sac with a junction on the main trench.
      const mouth = pts.at(-1);
      mouth.x = trenchXAt(front, mouth.y);
    }
    return {
      pts,
      main: false,
      front
    };
  });
  if (withSap) for (const {
    pts
  } of communicationLinkPaths(2)) conns.push({
    pts,
    main: false,
    sap: true
  });
  const exitPaths = [tPts('M65 470L22 470 0 480 -36 480 -60 470 -82 470 -105 455 -105 425 -105 260 -105 95'), tPts('M65 80L22 80 0 90 -36 90 -60 80 -82 80 -105 95')];
  const EXIT = 62;
  const exitFloors = exitPaths.map(p => tSample(p, 3, 0, EXIT).map(q => ({
    x: q.x,
    y: q.y
  })));
  const floors = [...lines.map(l => l.pts), ...conns.map(c => c.pts), ...exitFloors];
  const all = [...lines, ...conns];
  // side: +1 means the normal (-ty,tx) points toward the enemy (parapet)
  const sideOf = (l, q) => {
    if (!l.main) return 1;
    const nx = -q.ty;
    return nx > 0 === l.t < 3 ? 1 : -1;
  };
  const out = {
    parapet: [],
    parados: [],
    bank: [],
    shadow: [],
    floor: [],
    step: [],
    rev: [],
    rails: [],
    boards: [],
    puddles: [],
    bags: [],
    ladders: [],
    props: [],
    edge: []
  };
  const bagsBy = {},
    nearT = x => XS.reduce((b, v, i) => Math.abs(v - x) < Math.abs(XS[b] - x) ? i : b, 0);
  let bagKey = 0;
  const bag = (x, y, ang, color, sc = 1) => (bagsBy[bagKey] ||= []).push(`<use href="#tb" transform="translate(${f1(x)} ${f1(y)}) rotate(${ang.toFixed(0)}) scale(${sc.toFixed(2)})" color="${color}"/>`);
  const BAGC = ['#a8916a', '#9d8762', '#b29b72', '#a08a63', '#958060'];
  const pathD = pts => 'M' + pts.map(p => `${f1(p.x)} ${f1(p.y)}`).join('L');
  const junctionMasks = [];
  const maskJunctions = (id, paths, width) => {
    if (!paths.length) return '';
    junctionMasks.push(`<mask id="${id}" maskUnits="userSpaceOnUse" x="-200" y="${TOP}" width="1400" height="${BOT - TOP}">
      <rect x="-200" y="${TOP}" width="1400" height="${BOT - TOP}" fill="white"/>
      <g fill="none" stroke="black" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round">${paths.map(pts => `<path d="${pathD(pts)}"/>`).join('')}</g>
    </mask>`);
    return ` mask="url(#${id})"`;
  };
  for (const [index, l] of all.entries()) {
    const d = pathD(l.pts),
      L = tLen(l.pts);
    bagKey = l.sap ? 'sap' : l.main ? l.t : nearT(l.pts[0].x);
    let joiningFloors = [];
    if (withSap) {
      if (l.main && (l.t === 2 || l.t === 3)) joiningFloors = conns.filter(c => c.sap || c.front === l.t).map(c => c.pts);else if (l.sap) joiningFloors = [lines[2].pts, lines[3].pts];else if (!l.main) joiningFloors = [lines[l.front].pts];
    }
    const wallMask = maskJunctions('wall-mouth-' + index, joiningFloors, 28);
    const railMask = l.main ? '' : maskJunctions('board-mouth-' + index, joiningFloors, 12);
    out.bank.push(`<path d="${d}"/>`);
    out.floor.push(`<path d="${d}"/>`);
    const S = tSample(l.pts, 2);
    // walls: dark edges, and revetment panels in places
    for (const sgn of [1, -1]) {
      const side = l.main ? sideOf(l, S[Math.floor(S.length / 2)]) : 1;
      out.edge.push(`<path d="${tOffsetLine(S, 12.6, sgn)}"${wallMask}/>`);
      let s = R() * 30;
      while (s < L) {
        const len = 18 + R() * 34,
          kind = R();
        const seg = tSample(l.pts, 2, s, s + len);
        if (seg.length > 2 && !seg.some(q => tNearFloor({
          x: q.x - q.ty * sgn * 12,
          y: q.y + q.tx * sgn * 12
        }, floors.filter(f => f !== l.pts), 12.5))) {
          const dd = tOffsetLine(seg, 11.4, sgn);
          out.rev.push(kind < .45 ? `<path d="${dd}" stroke="#6b5236" stroke-width="2.6"/><path d="${dd}" stroke="#2a1f15" stroke-width="2.6" stroke-dasharray=".7 4.3"/>` : kind < .8 ? `<path d="${dd}" stroke="#7a6444" stroke-width="2.4"/><path d="${dd}" stroke="#4b3b28" stroke-width="2.4" stroke-dasharray="1.2 1.2"/>` : `<path d="${dd}" stroke="#6c716e" stroke-width="2.4"/><path d="${dd}" stroke="#3f4442" stroke-width="2.4" stroke-dasharray="1 1.6"/>`);
        }
        s += len + 8 + R() * 40;
      }
    }
    // fire-step (main lines, parapet side)
    if (l.main) {
      const mid = S[Math.floor(S.length / 2)],
        side = sideOf(l, mid);
      out.parapet.push(`<path d="${tOffsetLine(S, 20.5, side)}"/>`);
      out.parados.push(`<path d="${tOffsetLine(S, 19, -side)}"/>`);
      out.step.push(`<path d="${tOffsetLine(S, 8, side)}"${wallMask}/>`);
      out.shadow.push(`<path d="${tOffsetLine(S, 10, side)}"${wallMask}/>`);
    }
    // duckboards with missing runs and puddles
    const B = tSample(l.pts, 3.2);
    let miss = 0;
    out.rails.push(`<path d="${tOffsetLine(S, 3, 1)}"${railMask}/><path d="${tOffsetLine(S, 3, -1)}"${railMask}/>`);
    for (const q of B) {
      if (miss <= 0 && R() < .01 && !tNearFloor(q, floors.filter(f => f !== l.pts), 24)) {
        miss = 3 + R() * 3;
        out.puddles.push(`<ellipse cx="${f1(q.x + q.tx * miss / 2 * 3.2)}" cy="${f1(q.y + q.ty * miss / 2 * 3.2)}" rx="${f1(4.5 + R() * 2)}" ry="${f1(miss * 2 + 2)}" transform="rotate(${(Math.atan2(q.ty, q.tx) * 180 / Math.PI - 90).toFixed(0)} ${f1(q.x + q.tx * miss / 2 * 3.2)} ${f1(q.y + q.ty * miss / 2 * 3.2)})"/>`);
      }
      if (miss > 0) {
        miss--;
        continue;
      }
      const ang = Math.atan2(q.ty, q.tx) * 180 / Math.PI;
      const rotation = (ang + (R() - .5) * 6).toFixed(0),
        colour = R() < .5 ? '#7d6547' : '#73603f';
      if (!l.main && tNearFloor(q, joiningFloors, 6.8)) continue;
      out.boards.push(`<rect x="-1" y="-4.3" width="2.1" height="8.6" transform="translate(${f1(q.x)} ${f1(q.y)}) rotate(${rotation})" fill="${colour}"/>`);
    }
    // sandbags
    const courses = l.main ? [[15.8, 6.5, 0, 1, .985, 0], [20.3, 6.5, 3.25, 1, .985, 0], [24.8, 6.9, 1.6, 1, .8, 0], [-15.8, 6.6, 0, -1, 1, 1]] : [[15.8, 6.6, 0, 1, 1, 1], [-15.8, 6.6, 3.3, -1, 1, 1]];
    for (const [dist, step, off, dir, prob, clustered] of courses) {
      let run = 0;
      for (const q of tSample(l.pts, step, off)) {
        if (clustered) {
          if (run <= 0) {
            if (R() < .16) run = 3 + Math.floor(R() * 5);else continue;
          }
          run--;
        }
        if (R() > prob) continue;
        const side = (l.main ? sideOf(l, q) : 1) * dir,
          nx = -q.ty * side,
          ny = q.tx * side,
          dd = Math.abs(dist) + (R() - .5) * .9;
        const x = q.x + nx * dd,
          y = q.y + ny * dd;
        if (tNearFloor({
          x,
          y
        }, floors, 14.5) || tNearFloor({
          x,
          y
        }, joiningFloors, 18)) continue;
        if (y < TOP + 5 || y > BOT - 5) continue;
        bag(x, y, Math.atan2(q.ty, q.tx) * 180 / Math.PI + (R() - .5) * 9, BAGC[Math.floor(R() * BAGC.length)], .94 + R() * .14);
      }
    }
    // ladders and small props on main lines
    if (l.main) {
      for (let k = 0; k < 2; k++) {
        const sample = tSample(l.pts, 1, 60 + (k + .3 + R() * .4) * (L - 120) / 2)[0];
        if (!sample) continue;
        const side = sideOf(l, sample),
          ang = Math.atan2(sample.ty, sample.tx) * 180 / Math.PI;
        out.ladders.push(`<g transform="translate(${f1(sample.x - sample.ty * side * 11)} ${f1(sample.y + sample.tx * side * 11)}) rotate(${ang.toFixed(0)}) scale(1 ${side})"><path d="M-2.6 -6V7M2.6 -6V7" stroke="#2a1f15" stroke-width="2.2"/><path d="M-2.6 -6V7M2.6 -6V7" stroke="#8a6e4b" stroke-width="1.2"/><path d="M-2.6 -3H2.6M-2.6 0H2.6M-2.6 3H2.6M-2.6 6H2.6" stroke="#9a7c55" stroke-width="1"/></g>`);
      }
      for (let k = 0; k < 3; k++) {
        const sample = tSample(l.pts, 1, 40 + R() * (L - 80))[0];
        if (!sample) continue;
        const side = -sideOf(l, sample),
          x = sample.x - sample.ty * side * 8.5,
          y = sample.y + sample.tx * side * 8.5,
          kind = Math.floor(R() * 3),
          rot = Math.round(R() * 360);
        out.props.push(kind === 0 ? `<g transform="translate(${f1(x)} ${f1(y)}) rotate(${rot})"><path d="M-5 0H3" stroke="#6b4e30" stroke-width="1.2"/><path d="M3 -1.6H6.2V1.6H3Z" fill="#5d625f" stroke="#2b2d2b" stroke-width=".5"/></g>` : kind === 1 ? `<g transform="translate(${f1(x)} ${f1(y)}) rotate(${rot})"><rect x="-3.2" y="-2.2" width="6.4" height="4.4" fill="#5f6036" stroke="#262719" stroke-width=".7"/><path d="M-3.2 -.6H3.2" stroke="#8a8b55" stroke-width=".7"/></g>` : `<g transform="translate(${f1(x)} ${f1(y)})" fill="none" stroke="#7e8785" stroke-width=".7"><circle r="3"/><circle r="2.2" cx=".5"/><circle r="2.6" cx="-.3" cy=".4"/></g>`);
      }
    }
  }

  // ---- the way out: the supply trench shallows, steps up, and becomes a duckwalk on the surface ----
  const exitParts = {
    bank: [],
    floor: [],
    bags: [],
    stairs: [],
    walkBand: [],
    walkRails: [],
    walkBoards: []
  };
  bagKey = 0;
  for (const p of exitPaths) {
    // full-depth trench for the first stretch, then the banks fall away above the stairs
    for (const q of tSample(p, 1.5, 0, EXIT)) {
      const u = Math.max(0, (q.s - 22) / (EXIT - 22));
      exitParts.bank.push(`<circle cx="${f1(q.x)}" cy="${f1(q.y)}" r="${f1(29 * (1 - .75 * u))}"/>`);
    }
    {
      const F = tSample(p, 1, 0, 38.6);
      exitParts.floor.push(`<path d="M${F.map(q => `${f1(q.x)} ${f1(q.y)}`).join('L')}" fill="none" stroke="#3d3127" stroke-width="24.8" stroke-linecap="butt" stroke-linejoin="round"/>`);
    }
    for (const [dist, step, off, maxS] of [[15.8, 6.5, 0, 40], [20.3, 6.5, 3.25, 30], [24.8, 6.9, 1.6, 22]]) for (const side of [1, -1]) for (const q of tSample(p, step, 13 + off, maxS)) {
      const x = q.x - q.ty * side * dist,
        y = q.y + q.tx * side * dist;
      if (tNearFloor({
        x,
        y
      }, lines.map(l => l.pts), 14.5)) continue;
      bag(x, y, Math.atan2(q.ty, q.tx) * 180 / Math.PI + (R() - .5) * 9, BAGC[Math.floor(R() * BAGC.length)], .94 + R() * .14);
    }
    // timber steps climbing out, each a little lighter as it nears the surface
    const tones = ['#5e4b35', '#6c573e', '#7a6447', '#887050'];
    for (let k = 0; k < 4; k++) {
      const q = tSample(p, 1, 25 + k * 4.2)[0],
        ang = Math.atan2(q.ty, q.tx) * 180 / Math.PI;
      exitParts.stairs.push(`<g transform="translate(${f1(q.x)} ${f1(q.y)}) rotate(${ang.toFixed(0)})"><rect x="-2.2" y="-12.4" width="4.6" height="24.8" fill="#1f1812" opacity=".6"/><rect x="-2.2" y="-12" width="3.8" height="24" fill="${tones[k]}" stroke="#33271c" stroke-width=".6"/><path d="M-1.8 -11V11" stroke="#a88a62" stroke-opacity=".6" stroke-width=".7"/></g>`);
    }
    // duckwalk across the surface to the rear positions
    const W = tSample(p, 2, 40),
      WB = tSample(p, 3.4, 42);
    const wd = 'M' + W.map(q => `${f1(q.x)} ${f1(q.y)}`).join('L');
    exitParts.walkBand.push(`<path d="${wd}"/>`);
    exitParts.walkRails.push(`<path d="${tOffsetLine(W, 3.4, 1)}"/><path d="${tOffsetLine(W, 3.4, -1)}"/>`);
    for (const q of WB) {
      if (R() < .04) continue;
      const ang = Math.atan2(q.ty, q.tx) * 180 / Math.PI;
      exitParts.walkBoards.push(`<rect x="-1" y="-4.6" width="2.2" height="9.2" transform="translate(${f1(q.x)} ${f1(q.y)}) rotate(${(ang + (R() - .5) * 7).toFixed(0)})" fill="${R() < .5 ? '#86704f' : '#7a6446'}"/>`);
    }
  }
  // spurs from the duckwalk to the tents and guns
  for (const [y, x2] of [[260, -88], [95, -82], [425, -82]]) {
    const pts = [{
        x: -105,
        y
      }, {
        x: x2 + 6,
        y
      }],
      W = tSample(pts, 2),
      WB = tSample(pts, 3.4);
    exitParts.walkBand.push(`<path d="M-105 ${y}L${x2 + 6} ${y}"/>`);
    exitParts.walkRails.push(`<path d="${tOffsetLine(W, 3.4, 1)}"/><path d="${tOffsetLine(W, 3.4, -1)}"/>`);
    for (const q of WB) exitParts.walkBoards.push(`<rect x="-1" y="-4.6" width="2.2" height="9.2" transform="translate(${f1(q.x)} ${f1(q.y)})" fill="${R() < .5 ? '#86704f' : '#7a6446'}"/>`);
  }
  const camp = [[-82, 95], [-88, 260], [-82, 425]].map(([x, y]) => `<g transform="translate(${x} ${y})"><path d="M-58 -36C-20 -40 30 -39 56 -33C64 -10 63 18 54 42C20 47 -24 46 -58 41C-66 16 -66 -12 -58 -36Z" fill="#665541" stroke="#54453a" stroke-width="2"/><path d="M-30 -24H40V30H-30Z" fill="#1e1812" opacity=".28" transform="translate(-14 5)"/></g>`).join('');
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-200 ${TOP} 1400 ${BOT - TOP}" width="1400" height="${BOT - TOP}" shape-rendering="geometricPrecision"><defs>
${TB_DEF}${junctionMasks.join('')}</defs>
${camp}
<g fill="none" stroke-linejoin="round" stroke-linecap="round">
<g stroke="#4d3f33" stroke-width="66" stroke-opacity=".5">${out.bank.join('')}</g>
<g stroke="#5a4a3b" stroke-width="58">${out.bank.join('')}</g>
<g stroke="#665440" stroke-width="15">${out.parapet.join('')}</g><g stroke="#614f3d" stroke-width="12">${out.parados.join('')}</g>
</g>
<g fill="#5a4a3b">${exitParts.bank.join('')}</g>
<g fill="none" stroke-linecap="round" stroke-linejoin="round"><g stroke="#5f4f3c" stroke-width="15" stroke-opacity=".8">${exitParts.walkBand.join('')}</g><g stroke="#2e241b" stroke-width="1.3">${exitParts.walkRails.join('')}</g></g>${exitParts.walkBoards.join('')}
<g fill="none" stroke-linejoin="round" stroke-linecap="round">
<g stroke="#241b14" stroke-width="27.5">${out.floor.join('')}</g>
<g stroke="#3d3127" stroke-width="24">${out.floor.join('')}</g>
</g>
${exitParts.floor.map(c => c.replace('stroke="#3d3127" stroke-width="24.8"', 'stroke="#241b14" stroke-width="27.6"')).join('')}${exitParts.floor.join('')}
<g fill="none" stroke-linejoin="round"><g stroke="#2b221a" stroke-width="5" stroke-opacity=".7">${out.shadow.join('')}</g><g stroke="#54443a" stroke-width="5">${out.step.join('')}</g><g stroke="#1d1611" stroke-width="1.6">${out.edge.join('')}</g>${out.rev.join('')}<g stroke="#2a2018" stroke-width="1.3">${out.rails.join('')}</g></g>
<g fill="#343833" stroke="#4e5650" stroke-width=".6">${out.puddles.join('')}</g>
${out.boards.join('')}${exitParts.stairs.join('')}${out.props.join('')}${out.ladders.join('')}
</svg>`;
  const head = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-200 ${TOP} 1400 ${BOT - TOP}" width="1400" height="${BOT - TOP}" shape-rendering="geometricPrecision"><defs>${TB_DEF}</defs>`;
  const bags = {};
  for (const k in bagsBy) bags[k] = head + bagsBy[k].join('') + '</svg>';
  return {
    svg,
    bags,
    x: -200,
    y: TOP,
    w: 1400,
    h: BOT - TOP
  };
}

export function trenchArtImage(bounds = {
  y: 0,
  h: 520
}) {
  const url = svg => URL.createObjectURL(new Blob([svg], {
    type: 'image/svg+xml'
  }));
  const top = Math.min(-420, Math.floor((bounds.y - 40) / 256) * 256),
    bottom = Math.max(940, Math.ceil((bounds.y + bounds.h + 40) / 256) * 256);
  if (!ART.trench || ART.trench.top > bounds.y - 4 || ART.trench.bottom < bounds.y + bounds.h + 4) {
    for (const old of Object.values(ART.trench?.variants || {})) {
      URL.revokeObjectURL(old.url);
      for (const bags of Object.values(old.bagUrls)) URL.revokeObjectURL(bags);
    }
    ART.trench = {
      top,
      bottom,
      variants: {}
    };
  }
  const {
      variants
    } = ART.trench,
    withSap = centralSapBuilt(),
    key = (withSap ? 'joined' : 'original') + (angledBattlefield() ? '-angled' : '');
  if (!variants[key]) {
    const art = trenchArtSvg(ART.trench.top, ART.trench.bottom, withSap);
    variants[key] = {
      ...art,
      url: url(art.svg),
      bagUrls: {}
    };
  }
  const a = variants[key],
    img = (u, c) => `<image class="${c}" href="${u}" x="${a.x}" y="${a.y}" width="${a.w}" height="${a.h}" preserveAspectRatio="none" pointer-events="none"/>`;
  // Sandbag courses are the level-1 trench upgrade: each trench shows its bags once it has been sandbagged.
  const bags = Object.keys(a.bags).filter(k => k === 'sap' ? G.trenches[2].upgrade >= 1 && G.trenches[3].upgrade >= 1 : (G.trenches[k]?.upgrade || 0) >= 1).map(k => img(a.bagUrls[k] ||= url(a.bags[k]), 'trench-sandbags')).join('');
  return img(a.url, 'trench-art') + bags;
}

export function trenchNetworkArt(bounds = {
  y: 0,
  h: 520
}) {
  return `<g mask="url(#trench-condition-mask)">${trenchArtImage(bounds)}</g>`;
}

export function trenchUpgradeArt() {
  if (!G.trenches.some(trench => trench.upgrade || trench.dugout)) return '';
  const details = G.trenches.map((trench, t) => {
    const level = trench.upgrade || 0;
    const facing = t < 3 ? 1 : -1;
    // Each station lies on a straight reach. Offset across its bank after aligning to its slope.
    const place = (piece, y, offset) => {
      const x = trenchXAt(t, y),
        slope = (trenchXAt(t, y + 1) - trenchXAt(t, y - 1)) / 2;
      const angle = -Math.atan(slope) * 180 / Math.PI;
      return `<use href="#${piece}" transform="translate(${x.toFixed(2)} ${y}) rotate(${angle.toFixed(2)}) scale(${facing} 1) translate(${offset} 0)"/>`;
    };
    const pieces = [];
    if (level >= 2) {
      for (const y of [163, 225, 289, 389]) {
        pieces.push(place('timber-bay', y, -17));
        if (level >= 3) pieces.push(place('board-landing', y, -8.5));
      }
    }
    if (trench.dugout) pieces.push(`<use href="#trench-dugout" data-dugout-art="${t}" transform="${mwDugoutTransform(t)}"/>`);
    return `<g class="trench-upgrade trench-upgrade-${level}">${pieces.join('')}</g>`;
  }).join('');
  return `<g pointer-events="none" aria-hidden="true"><defs>
    <g id="trench-sandbag">
      <path d="M-2 -4.5H2L3.5 -3V2.8L2 4.5H-2L-3.5 3V-3Z" fill="#ae9671" stroke="#4d3c2d"/>
      <path d="M-2 -2.8L-1 -3.4H1.5" fill="none" stroke="#cfb78e"/>
      <path d="M1.8 1V2.8H-.5" fill="none" stroke="#887154"/>
    </g>
    <g id="sandbag-bay">
      <use href="#trench-sandbag" y="-11"/><use href="#trench-sandbag"/><use href="#trench-sandbag" y="11"/>
    </g>
    <g id="timber-bay">
      <path d="M-3.5 -13H3.5V13H-3.5Z" fill="#795b40" stroke="#392c21"/>
      <path d="M0 -12V12" stroke="#493726"/><path d="M2 -11V11" stroke="#9c7a55"/>
      <path d="M-4 -9H4M-4 9H4" stroke="#433325" stroke-width="4"/>
      <path d="M-4 -9.5H4M-4 8.5H4" stroke="#a18059" stroke-width="2"/>
    </g>
    <g id="board-landing">
      <path d="M-3 -12V12M3 -12V12" stroke="#46392b" stroke-width="2"/>
      <path d="M-4 -10H4M-4 -5H4M-4 0H4M-4 5H4M-4 10H4" stroke="#997a55" stroke-width="3.5"/>
    </g>
    <g id="trench-dugout">
      <path d="M-13 -13H5L10 -8V10L5 13H-13Z" fill="#40392d" stroke="#28251e" stroke-width="2"/><path d="M-10 10H5V14H-10Z" fill="#49473a"/>
      <path d="M-8 -8H6V8H-8Z" fill="#231e19"/>
      <path d="M-8 9V-9H6M-8 9H6" fill="none" stroke="#967552" stroke-width="3"/>
      <path d="M-6 6H3M-6 2H3M-6 -2H3" stroke="#5d503a" stroke-width="1.7"/><path d="M5 -7V6" stroke="#48503b" stroke-width="2"/>
    </g>
  </defs>${details}</g>`;
}

export function rifleCratePositions(t) {
  return [140, 420].map(y => ({
    x: trenchXAt(t, y) - 21,
    y
  }));
}

export function rifleCrateAlcoves() {
  return [0, 1].filter(t => stockLine(t)).flatMap(t => rifleCratePositions(t).map(crate => {
    const x = trenchXAt(t, crate.y);
    return `<g class="rifle-stock-alcove" transform="translate(${x} ${crate.y})" pointer-events="none">
      <path d="M-6 -12H-27L-33 -6V8L-27 14H-6" fill="#433629" stroke="#5c4b3c" stroke-width="6" stroke-linejoin="round"/>
      <path d="M-6 -9H-25L-30 -4V6L-25 10H-6" fill="#433629"/>
      <path d="M-31 -3V6" stroke="#241f1b" stroke-width="2"/></g>`;
  })).join('');
}

export function rifleStockCrates() {
  return [0, 1].filter(t => owner(t) === 0 && t < G.F).flatMap(t => rifleCratePositions(t).map(({
    x,
    y
  }, i) => {
    const n = G.trenches[t].rifleStock;
    return `<g class="trench-rifle-crate selectable" data-act="object" data-arg="stock:${t}" transform="translate(${x} ${y}) scale(.75)" shape-rendering="crispEdges">${angledBattlefield() ? angledCrateArt() : `<ellipse cy="8" rx="12" ry="4" fill="#171511" opacity=".55"/><rect x="-9" y="-8" width="18" height="16" fill="#a76f37" stroke="#3f2a19" stroke-width="2.8"/><path d="M-5 -7V6M0 -7V6M5 -7V6" stroke="#d09a54" stroke-width="2"/><path d="M-7 6L7 -5" stroke="#70411f" stroke-width="2.5"/><path d="M-10 -10H10V-6H-10ZM-10 6H10V10H-10Z" fill="#bb8042" stroke="#50331d" stroke-width="2"/><path d="M-7 -9H7M-7 8H7" stroke="#e0ad68" stroke-width="1"/>`}<title>Rifle ammunition stock · ${n} rounds · ${i === 0 ? 'top' : 'bottom'} crate</title></g>`;
  })).join('');
}

export function trenchLights() {
  const positions = [];
  for (let t = 0; t < XS.length; t++) {
    const rear = t < 3 ? -1 : 1;
    const front = t === G.F || t === G.F + 1;
    const mount = (station, offset, along = 0, kind = 'lamp') => {
      const slope = (trenchXAt(t, station + 1) - trenchXAt(t, station - 1)) / 2;
      const normal = 1 / Math.hypot(1, slope);
      positions.push({
        x: trenchXAt(t, station) + (rear * offset + along * slope) * normal,
        y: station + (-rear * offset * slope + along) * normal,
        rear,
        kind
      });
    };
    // Bracketed wall lamps mark the approaches to both communication trenches.
    // Light discipline: no lamps on the fire trenches facing no-man's-land.
    if (!front) {
      mount(104, 19);
      mount(445, 19);
    }
    if (G.trenches[t].dugout) {
      // A blanket over the dugout door lets only a faint glow escape on the front line.
      mount(333, 32, -9, front ? 'door' : 'lamp');
    } else if (!front) {
      mount(343, 19);
    }
  }
  // Lamps follow the straight banks between junctions, outside the passage itself.
  positions.push({
    x: 175,
    y: 65,
    rear: 1
  }, {
    x: 825,
    y: 65,
    rear: -1
  }, {
    x: 175,
    y: 485,
    rear: 1
  }, {
    x: 825,
    y: 485,
    rear: -1
  });
  const opacity = Math.min(1, nightStrength() / .68);
  return `<g class="trench-lights" pointer-events="none">${positions.map(({
    x,
    y,
    rear,
    kind
  }) => kind === 'door' ? `
    <circle class="lamp-glow" data-base=".5" cx="${x.toFixed(2)}" cy="${y.toFixed(2)}" r="20" fill="url(#lamplight)" opacity="${(opacity * .5).toFixed(3)}" style="mix-blend-mode:screen"/>` : `
    <circle class="lamp-glow" data-base="1" cx="${x.toFixed(2)}" cy="${y.toFixed(2)}" r="42" fill="url(#lamplight)" opacity="${opacity.toFixed(3)}" style="mix-blend-mode:screen"/>
    <g class="lamp-body" opacity="${opacity.toFixed(3)}" transform="translate(${x.toFixed(2)} ${y.toFixed(2)})">
      <path d="M${rear * 4} -7H0V-4" fill="none" stroke="#332b20" stroke-width="1.6"/>
      <path d="M-2 -4v-2h4v2M-3 -3H3V3H-3Z" fill="#51412d" stroke="#2c251c" stroke-width="1"/>
      <rect x="-1.7" y="-2" width="3.4" height="4" fill="#f3c96b"/>
      <path d="M-3 -3H3M-3 3H3" stroke="#a58b59"/>
    </g>`).join('')}</g>`;
}

// A private seed keeps the painted ground stable without consuming simulation randomness.

// A private seed keeps the painted ground stable without consuming simulation randomness.
export function fieldRandom(seed) {
  let state = seed >>> 0;
  return () => {
    state = Math.imul(1664525, state) + 1013904223 >>> 0;
    return state / 4294967296;
  };
}

export function shellHoleArt(x, y, radius, depth, kind, seed) {
  const random = fieldRandom(seed),
    points = [];
  for (let i = 0; i < 13; i++) {
    const angle = (i + random() * .35) * 2 * Math.PI / 13,
      rough = .79 + random() * .30;
    points.push([Math.cos(angle) * radius * rough, Math.sin(angle) * depth * rough]);
  }
  const ring = (scale, dx, dy, ragged = false) => points.map(([px, py]) => {
    const k = scale * (ragged ? .85 + random() * .30 : 1);
    return [Math.round(px * k + dx), Math.round(py * k + dy)].join(' ');
  });
  const slump = Math.floor(random() * 4),
    rim = ring(1, 0, 0),
    lip = ring(1.10, -1, -1, true);
  const slope = ring(.77, 0, 0, true),
    bottom = ring(.42 + random() * .19, 2, 1, true);
  const damp = kind === 'water' || kind === 'mud',
    shallow = radius < 14;
  const crown = 6 + slump;
  let art = `<path fill="${damp ? '#4b4034' : shallow ? '#514436' : '#594937'}" d="M${rim.join('L')}Z"/>
    <path fill="#6b5742" d="M${lip.slice(crown, crown + 3).concat(rim.slice(crown, crown + 3).reverse()).join('L')}Z"/>
    <path fill="${damp ? '#3e382e' : '#44392e'}" d="M${slope.join('L')}Z"/>
    <path fill="${damp ? '#36332b' : '#393229'}" d="M${slope.slice(5 + slump, 12).concat(bottom.slice(5 + slump, 12).reverse()).join('L')}Z"/>`;
  if (kind === 'water') {
    const pool = ring(.64, 1, 1, true);
    art += `<path fill="#535750" d="M${pool.join('L')}Z"/><path d="M${-Math.round(radius * .30)} 2l3 -1h${Math.round(radius * .22)}m2 2h3" fill="none" stroke="#787b70"/>`;
  } else {
    art += `<path fill="${damp ? '#494135' : '#504131'}" d="M${bottom.slice(1, 8 + slump).join('L')}Z"/>
      <path d="M${slope[4]}L${bottom[4]}m4 -1 3 -2M${slope[9]}l3 2" stroke="#69543f" opacity=".65" fill="none"/>`;
  }
  for (const i of [2, 5, 8, 10, 12]) {
    const [px, py] = points[i],
      w = 1 + Math.round(random() * 3);
    art += `<path d="M${Math.round(px * 1.18)} ${Math.round(py * 1.18)}h${w}l-1 2h-${w}Z" fill="${i % 2 ? '#65513e' : '#584736'}"/>`;
  }
  return `<g transform="translate(${Math.round(x)} ${Math.round(y)})">${art}</g>`;
}

export function fieldArt() {
  const random = fieldRandom(191706),
    marks = [];
  // Shallow disturbed patches have irregular edges, with exposed earth showing through.
  for (let i = 0; i < 105; i++) {
    const x = 359 + random() * 281,
      y = random() * 1040,
      w = 7 + random() * 25,
      h = 3 + random() * 9;
    const path = Array.from({
      length: 10
    }, (_, k) => {
      const a = k * Math.PI / 5,
        r = .55 + random() * .5;
      return `${Math.round(x + w * r * Math.cos(a))} ${Math.round(y + h * r * Math.sin(a))}`;
    });
    marks.push(`<path d="M${path.join('L')}Z" fill="${['#352e25', '#5f4b39', '#534434'][i % 3]}" opacity=".38"/>`);
    for (let k = 0; k < 4; k++) {
      const dx = Math.round(x + (random() - .5) * w * 1.7),
        dy = Math.round(y + (random() - .5) * h * 1.7),
        len = 3 + Math.round(random() * 6);
      marks.push(`<path d="M${dx} ${dy}l${len} -2m-3 3h3" fill="none" stroke="${k % 2 ? '#72604a' : '#3c3228'}" opacity=".48"/>`);
    }
  }
  // Clustered strikes with quieter intervals through the middle of the crossing.
  const holes = [[384, 32, 13, 10], [470, 50, 24, 19, 'mud'], [494, 36, 10, 8], [586, 76, 18, 13], [604, 98, 10, 8], [427, 112, 16, 10], [548, 149, 23, 17, 'water'], [564, 171, 8, 6], [383, 189, 11, 9], [457, 217, 23, 16], [479, 231, 12, 10, 'mud'], [622, 244, 16, 12], [525, 274, 11, 8], [401, 317, 21, 15, 'water'], [425, 311, 9, 7], [578, 343, 24, 18, 'mud'], [558, 367, 13, 10], [477, 401, 20, 14], [608, 418, 11, 9], [379, 475, 10, 7], [531, 486, 19, 14, 'mud'], [592, 513, 16, 11]];
  for (let half = 0; half < 2; half++) {
    for (const [x, y, w, h, kind] of holes) {
      const cx = half ? 1000 - x + (random() - .5) * 10 : x,
        cy = half ? 520 + y + (random() - .5) * 12 : y;
      marks.push(shellHoleArt(cx, cy, w, h, kind, Math.floor(random() * 1e7)));
    }
  }
  // Low remnants of turf and wreckage stay below the height and contrast of a soldier.
  for (let i = 0; i < 27; i++) {
    const x = Math.round(368 + random() * 264),
      y = Math.round(random() * 1040);
    marks.push(`<path d="M${x} ${y}l-3 -2m4 2v-3m2 4 3 -2m3 1 1 -2" fill="none" stroke="#6e6850" stroke-width="1.3"/>`);
  }
  for (const [x, y, angle] of [[392, 67, -20], [574, 493, 34], [449, 607, 19], [620, 934, -13]]) {
    marks.push(`<g transform="translate(${x} ${y}) rotate(${angle})"><path d="M-8 2l6 -3 10 5 -3 2Z" fill="#372e25"/>
      <path d="M-5 3l3 -5 -1 -9 2 2 2 -5 1 11 4 -4 -2 6 -3 2 1 4 -3 -2Z" fill="#483a2d" stroke="#322b24" stroke-width="1.2"/>
      <path d="M-1 -2v-7l2 -3M2 -2l3 -3" fill="none" stroke="#917356"/></g>`);
  }
  for (const [x, y, angle] of [[537, 96, -17], [613, 270, 27], [450, 447, -34], [383, 708, 14], [560, 875, 31]]) {
    marks.push(`<g transform="translate(${x} ${y}) rotate(${angle})"><path d="M-8 1l3 -2h12l-2 1 3 1H-7Z" fill="#7b6045" stroke="#413529"/><path d="M-4 5l7 -1 -1 2h-6Z" fill="#69533e"/></g>`);
  }
  return `<pattern id="field-scars" patternUnits="userSpaceOnUse" x="350" y="0" width="300" height="1040" viewBox="350 0 300 1040">${marks.join('')}</pattern>`;
}

export function fieldWire(x, strength, bounds) {
  const pieces = [];
  for (let cell = Math.floor(bounds.y / 64) - 1; cell <= Math.ceil((bounds.y + bounds.h) / 64); cell++) {
    const random = fieldRandom(Math.imul(cell + 9821, 73013) ^ Math.imul(x, 53987));
    const damageRank = random() * 100;
    if (damageRank >= strength) continue;
    const y = cell * 64 + Math.round(random() * 20) - 6,
      len = 24 + Math.round(random() * 34);
    // Keep wire across future sap routes until the captured communication trench is dug.
    if (centralSapBuilt() && (y < 490 && y + len > 438 || y < 94 && y + len > 48)) continue;
    const x0 = Math.round((random() - .5) * 12),
      x1 = Math.round((random() - .5) * 14),
      x2 = Math.round((random() - .5) * 13);
    const half = Math.round(len * .52),
      short = Math.round(len * .77);
    pieces.push(`<g transform="translate(${x} ${y})" fill="none" stroke-linecap="square">
      <path d="M${x0} 0Q${x1 + 5} ${half - 8} ${x1} ${half}T${x2} ${len}" stroke="#312e26" stroke-width="1.7"/>
      <path d="M${x0 - 2} 3Q${x1 - 7} ${half - 5} ${x1 + 1} ${half}L${x2 - 2} ${short}l3 5" stroke="#655c4c" stroke-width="1.2"/>
      <path d="M${x1 - 3} ${half - 4}l5 6m-3 -2 4 -2M${x2 - 2} ${len - 5}l4 4" stroke="#302d25" stroke-width="1.4"/>
      <path d="M${x0 - 2} -3l3 8M${x1 - 2} ${half - 3}l4 9" stroke="#392f25" stroke-width="3.2"/><path d="M${x0 - 2} -3l1 4M${x1 - 2} ${half - 3}l1.5 4" stroke="#826b50" stroke-width="1.5"/>
      ${random() < .38 ? `<path d="M${x2} ${len}q-9 -10 -8 -4t11 4q4 -5 0 -8" stroke="#3a362c" stroke-width="1.3"/>` : ''}</g>`);
  }
  return pieces.join('');
}

export function organicWire(x, ya, yb, strength, seed, skip) {
  const R = fieldRandom(seed >>> 0),
    out = [],
    posts = [],
    ph = seed % 97 / 9;
  const wob = v => 4 * Math.sin(v / 53 + ph) + 2.2 * Math.sin(v / 19 + ph * 2);
  for (let y = ya + R() * 10; y < yb; y += 7 + R() * 8) {
    if (skip && skip(y)) continue;
    const side = posts.length % 2 ? 1 : -1;
    posts.push({
      x: x + wob(y) * .6 + side * (5 + R() * 3.5),
      y,
      lean: (R() - .5) * 50,
      fall: R() < .07
    });
  }
  const f = v => v.toFixed(1),
    steel = '#7e8785';
  let gap = -1;
  for (let i = 0; i < posts.length - 1; i++) {
    const a = posts[i],
      b = posts[i + 1];
    if (b.y - a.y > 40 || skip && skip((a.y + b.y) / 2)) continue;
    if (i > gap && i % 3 === 0) {
      const r = fieldRandom((seed ^ Math.imul(i + 1, 2654435761)) >>> 0)();
      if (r * 100 >= strength) gap = i + 1 + Math.floor(r * 4);
    }
    if (i <= gap) {
      if (R() < .35) {
        const s = R() < .5 ? -1 : 1;
        out.push(`<path d="M${f(a.x)} ${f(a.y)}q${f(s * 4)} ${f(3 + R() * 3)} ${f(s * (1 + R() * 3))} ${f(6 + R() * 4)}" stroke="${steel}" stroke-width=".8"/>`);
      }
      continue;
    }
    const n = R() < .25 ? 2 : 1;
    for (let k = 0; k < n; k++) {
      const o = (k - (n - 1) / 2) * 2.5,
        mx = (a.x + b.x) / 2 + o + (R() - .5) * 7,
        my = (a.y + b.y) / 2 + (R() - .5) * 5,
        ax = a.x + o,
        bx = b.x + o;
      const d = `M${f(ax)} ${f(a.y)}Q${f(mx)} ${f(my)} ${f(bx)} ${f(b.y)}`;
      out.push(`<path d="${d}" stroke="#15120e" stroke-opacity=".32" stroke-width="1.6" transform="translate(1 1.2)"/><path d="${d}" stroke="${steel}" stroke-width="${(.7 + R() * .4).toFixed(2)}"/>`);
      for (let q = 0; q < 2; q++) if (R() < .55) {
        const t = .15 + R() * .7,
          u = 1 - t,
          px = u * u * ax + 2 * u * t * mx + t * t * bx,
          py = u * u * a.y + 2 * u * t * my + t * t * b.y;
        out.push(`<path d="M${f(px - 1.1)} ${f(py - 1.1)}l2.2 2.2m0 -2.2l-2.2 2.2" stroke="#9aa29f" stroke-width=".6"/>`);
      }
    }
    if (R() < .18) {
      const cx = (a.x + b.x) / 2 + (R() - .5) * 10,
        cy = (a.y + b.y) / 2 + (R() - .5) * 8,
        sc = (.8 + R() * .7).toFixed(2);
      out.push(`<path d="M-4 0c2 -6 9 -4 7 1s-9 5 -8 0 7 -6 9 -1" transform="translate(${f(cx)} ${f(cy)}) scale(${sc}) rotate(${Math.round(R() * 360)})" stroke="${steel}" stroke-width=".75"/>`);
    }
    if (i + 2 < posts.length && R() < .8 && posts[i + 2].y - a.y < 40) {
      const c = posts[i + 2],
        d = `M${f(a.x + 3)} ${f(a.y)}Q${f((a.x + c.x) / 2 - 6 + R() * 12)} ${f(b.y)} ${f(c.x - 3)} ${f(c.y)}`;
      out.push(`<path d="${d}" stroke="${steel}" stroke-width=".7" stroke-opacity=".85"/>`);
    }
  }
  for (const p of posts) {
    if (p.fall) {
      const a = p.lean * Math.PI / 180 + 1.2;
      out.push(`<path d="M${f(p.x)} ${f(p.y)}l${f(Math.cos(a) * 7)} ${f(Math.sin(a) * 7)}" stroke="#2c241b" stroke-width="2.2" stroke-linecap="round"/>`);
    } else out.push(`<g transform="translate(${f(p.x)} ${f(p.y)}) rotate(${p.lean.toFixed(0)})"><rect x="-1.8" y="-2.2" width="3.6" height="4.6" rx=".8" fill="#2a2219"/><rect x="-1.8" y="-2.2" width="3.6" height="1.3" rx=".6" fill="#5a4b3c"/></g>`);
  }
  return `<g fill="none" shape-rendering="geometricPrecision">${out.join('')}</g>`;
}

export function centralSapBuilt() {
  if (!G.trenches[3]?.captured || G.F < 3) return false;
  const progress = capturedLinkProgress(2);
  return progress === null || progress >= .75;
}

export function wireSvg(bounds) {
  return G.trenches.map((T, t) => {
    const w = T.wire || 0;
    if (w <= 0) return '';
    const cx = wireX(t),
      xs = wireOff(t) === 75 ? [cx - 20, cx + 20] : [cx];
    return `<g class="barbed-wire" opacity="${(.45 + .55 * w / 100).toFixed(2)}" pointer-events="none">${xs.map((x, k) => {
      const seed = Math.imul(t + 1, 40503) ^ Math.imul(k + 3, 9157) ^ Math.round(x * 13);
      return x > 350 && x < 650 ? organicWire(x, bounds.y - 30, bounds.y + bounds.h + 30, w, seed, y => centralSapBuilt() && (y > 438 && y < 490 || y > 48 && y < 94)) : organicWire(x, -10, 532, w, seed);
    }).join('')}</g>`;
  }).join('');
}

// ---------- state ----------

export function write_wireSvg(value) { return wireSvg = value; }

export function install_terrain_art() {
  f1 = v => v.toFixed(1);
}

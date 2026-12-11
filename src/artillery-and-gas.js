// artillery and gas. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { OPEN_ROLES, XS, clamp, difficultyMoraleLoss, pick, rnd, shuffle } from './configuration.js';
import { SHELL_MORALE_FLOOR, inT, linkState, msg, owner, tn } from './supplies-and-calendar.js';
import { casualty } from './casualties-and-rotation.js';
import { posOf } from './movement-and-work.js';
import { linkVisualFrame, syncShellCraterVisuals } from './trench-and-map-rendering.js';
import { tourReportCut } from './scripted-campaign-and-saves.js';
import { mwDamageRoute, mwNearestRoute, mwRouteHp, mwRouteState } from './routes-and-hospital.js';
import { mwVisionWitnessed } from './soldier-vision.js';

export let MW_CRATER_LIMIT, mwCraterArtCache, gasProtect;

export function addCrater(x, y, shell = {}) {
  if (!Number.isFinite(x) || !Number.isFinite(y)) return;
  // Reuse the two old offset draws for size/shape; rendering never draws simulation randomness.
  const size = rnd(0, 1),
    shape = rnd(0, 1),
    payload = shell.grenade ? 'grenade' : shell.smoke ? 'smoke' : shell.gas ? 'gas' : 'he';
  const radius = payload === 'grenade' ? 5 + size * 3 : payload === 'he' ? 16 + size * 7 : 7 + size * 4,
    seed = Math.floor(shape * 0x7fffffff);
  G.craters.push({
    x,
    y,
    radius,
    depth: radius * (.66 + shape * .13),
    seed,
    kind: payload === 'he' || payload === 'grenade' ? 'mud' : 'dry',
    payload,
    day: G.dayCount
  });
  // Repeated bombardment joins older holes rather than erasing the battlefield's history.
  // Bound the retained artwork so long Classic campaigns cannot grow the SVG indefinitely.
  if (G.craters.length > MW_CRATER_LIMIT) {
    let a = 0,
      b = 1,
      closest = Infinity;
    for (let i = 0; i < G.craters.length - 2; i++) for (let j = i + 1; j < G.craters.length - 1; j++) {
      const p = G.craters[i],
        q = G.craters[j],
        d = (p.x - q.x) ** 2 + (p.y - q.y) ** 2;
      if (d < closest) {
        closest = d;
        a = i;
        b = j;
      }
    }
    const p = G.craters[a],
      q = G.craters[b],
      dx = Math.abs(p.x - q.x) / 2,
      dy = Math.abs(p.y - q.y) / 2;
    G.craters[a] = {
      ...p,
      x: (p.x + q.x) / 2,
      y: (p.y + q.y) / 2,
      radius: Math.min(36, Math.max(p.radius || 14, q.radius || 14) + dx),
      depth: Math.min(27, Math.max(p.depth || 10, q.depth || 10) + dy),
      kind: 'mud',
      payload: 'he'
    };
    G.craters.splice(b, 1);
  }
  syncShellCraterVisuals();
}

export function impact(sh) {
  if (sh.ty !== undefined) sh.y = sh.ty;
  G.blasts.push({
    x: sh.tx,
    y: sh.y,
    age: 0
  });
  addCrater(sh.tx, sh.y, sh);
  const big = sh.side === 0;
  if (sh.smoke) {
    G.smoke.push({
      x: sh.tx,
      y: sh.y,
      age: 0,
      wind: G.wind
    });
    msg('The smoke shell bursts. A grey screen spreads and drifts on the wind; nobody on either side can shoot straight through it.');
    return;
  }
  if (sh.gas) {
    G.gas.push({
      x: sh.tx,
      y: sh.y,
      wind: G.wind,
      age: 0,
      exp: 0,
      seen: {}
    });
    msg(`Gas shell bursts at the target. The cloud drifts ${G.wind === 1 ? 'toward the enemy' : 'back toward your own line'}.`);
    return;
  }
  if (sh.kind === 'trench') {
    const t = sh.idx,
      T = G.trenches[t],
      own = owner(t);
    T.cond = Math.max(0, T.cond - (big ? 35 : 25) * (1 - .12 * (T.upgrade || 0)));
    T.supp = Math.max(T.supp, big ? 5 : 6);
    T.rifleStock = Math.max(0, T.rifleStock - (big ? 10 : 5)); /* Wire is hit locally at the actual shell landing. */
    if (T.op && Math.random() < .25) {
      T.op = false;
      if (own === 0) msg(`The observation post in your ${tn(t)} is destroyed.`);
    }
    {
      const m = G.sides[own].morale,
        hit = T.cond >= 40 ? 2 : 4;
      if (m > SHELL_MORALE_FLOOR) G.sides[own].morale = Math.max(SHELL_MORALE_FLOOR, m - difficultyMoraleLoss(hit, own));
    }
    let n = 0;
    for (const s of shuffle(inT(t, own))) {
      if (n >= 2) break;
      if (Math.random() < (.1 + .12 * (1 - T.cond / 100)) * (T.dugout ? .5 : 1)) {
        casualty(s, XS[t], rnd(120, 400), 'by shellfire');
        n++;
      }
    }
    msg(own === 1 ? 'Shell impact observed on the enemy trench. Smoke and earth obscure the result.' : `Enemy shells hit your ${tn(t)}. The parapet is damaged and the men are pinned.`);
  } else if (sh.kind === 'ground') {
    for (const t of [sh.idx, sh.idx + 1].filter(t => t >= 0 && t < 6)) {
      const occ = inT(t, owner(t));
      for (const s of shuffle(occ)) {
        const p = posOf(s);
        if (Math.abs(p.x - sh.tx) < 55 && Math.abs(p.y - sh.y) < 80 && Math.random() < .34) casualty(s, p.x, p.y, 'by a direct artillery strike');
      }
    }
    let note = 'The shell lands in open ground, throwing mud and debris across the battlefield.';
    for (const s of G.men.filter(s => s.alive && OPEN_ROLES.includes(s.role))) {
      const p = posOf(s);
      if (Math.abs(p.x - sh.tx) < 50 && Math.abs(p.y - sh.y) < 70 && Math.random() < .4) {
        const observed = mwVisionWitnessed(s);
        casualty(s, p.x, p.y, 'by shellfire in the open');
        if (s.side === 1 && observed) note = 'The barrage lands among the observed enemy wave in the open.';
      }
    }
    msg(note);
  } else {
    const i = sh.idx,
      kind = sh.route || mwNearestRoute(i, sh.tx, sh.y),
      before = mwRouteHp(i, kind);
    mwDamageRoute(i, kind, big ? 100 : 60);
    const mine = i < G.F;
    if (!big && mine) tourReportCut(i);
    for (const soldier of G.men.filter(s => s.alive && (s.role === 'move' || s.role === 'work'))) {
      const p = posOf(soldier);
      if (Math.hypot(p.x - sh.tx, p.y - sh.y) < 55 && Math.random() < .2) casualty(soldier, p.x, p.y, 'in a shelled communication trench');
    }
    const v = linkVisualFrame();
    v.hits.push({
      index: i,
      route: kind,
      before,
      at: v.clock,
      x: sh.tx,
      y: sh.y,
      seed: Math.round(sh.tx * 13 + sh.y * 7 + G.seconds * 101)
    });
    msg(mine ? `The ${kind} communication trench behind ${tn(i + 1)} is ${mwRouteState(i, kind)}. ${linkState(i) === 'cut' ? 'Both paths are cut; repair one to restore passage.' : 'The other path remains available; parties reroute.'}` : 'Shell impact on the enemy communication route; its supply situation is uncertain.');
  }
}

export function gasTick(c, dt) {
  c.x += c.wind * 40 * dt;
  c.age += dt;
  c.exp += dt;
  if (c.exp < .9) return;
  c.exp = 0;
  for (let t = 0; t < 6; t++) {
    if (Math.abs(c.x - XS[t]) >= 55) continue;
    const occ = inT(t, owner(t)).filter(s => {
      const p = posOf(s);
      return Math.abs(p.x - c.x) < 58 && Math.abs(p.y - c.y) < 94;
    });
    if (!occ.length) continue;
    if (!c.seen[t]) {
      c.seen[t] = true;
      msg(owner(t) === 0 ? `Gas rolls through your ${tn(t)}. Masks on.` : 'The gas reaches the enemy trench.');
    }
    const v = pick(occ),
      p = posOf(v);
    if (Math.random() >= gasProtect(owner(t))) {
      casualty(v, p.x, p.y, 'by gas');
      G.sides[owner(t)].morale = clamp(G.sides[owner(t)].morale - difficultyMoraleLoss(2, owner(t)));
    }
  }
  for (const s of G.men.filter(s => s.alive && (s.role === 'assault' || s.role === 'move'))) {
    const p = posOf(s);
    if (Math.abs(p.x - c.x) < 56 && Math.abs(p.y - c.y) < 88 && Math.random() >= gasProtect(s.side)) {
      casualty(s, p.x, p.y, 'by gas in the open');
      G.sides[s.side].morale = clamp(G.sides[s.side].morale - difficultyMoraleLoss(2, s.side));
    }
  }
}

// ---------- player orders ----------

export function write_impact(value) { return impact = value; }

export function install_artillery_and_gas() {
  MW_CRATER_LIMIT = 256;
  mwCraterArtCache = new WeakMap();
  gasProtect = side => .8 * clamp(G.sides[side].gasMasks ?? 100) / 100;
}

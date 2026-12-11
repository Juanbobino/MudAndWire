// deployment. Installed by composition.js in the original registration order.
import { G, mwFrameLastStep } from './runtime.js';
import { CAP } from './configuration.js';
import { inT, linkState, msg, tn } from './supplies-and-calendar.js';
import { startMove } from './movement-and-work.js';
import { launch, write_launch } from './assaults.js';
import { doAct, write_doAct } from './orders.js';
import { tick, write_tick } from './simulation.js';
import { draw } from './scene-and-interface.js';
import { tourStep } from './scripted-campaign-and-saves.js';
import { companyEventLog } from './company-events.js';

export let DEPLOYMENT_POSTURES, deploymentReady, deployTickBase, campaignLaunchBase, deployActBase;

export function deploymentPopulation() {
  return G.men.filter(s => s.alive && s.side === 0 && s.t >= 0 && s.t <= G.F && !['hospital', 'medic', 'recon', 'raid', 'assault', 'down'].includes(s.role)).length;
}

export function deploymentPresent(t) {
  return inT(t, 0).length;
}

export function deploymentOccupancy(t) {
  return inT(t, 0).length + G.moves.filter(m => m.side === 0 && m.to === t).reduce((n, m) => n + m.ids.length, 0);
}

export function deploymentShares() {
  const n = G.F + 1;
  if (n <= 1) return [100];
  let raw;
  if (G.ui.deploymentStrategy === 'custom') raw = Array.from({
    length: n
  }, (_, t) => Math.max(0, +G.ui.deploymentTargets?.[t] || 0));else {
    const base = (DEPLOYMENT_POSTURES[G.ui.deploymentStrategy] || DEPLOYMENT_POSTURES.balanced).percent;
    raw = (n <= 3 ? base.slice(0, n) : [base[0], base[1], ...Array(n - 2).fill(base[2] / (n - 2))]).reverse();
  }
  let sum = raw.reduce((a, b) => a + b, 0);
  if (sum <= 0) {
    raw = Array(n).fill(100 / n);
    sum = 100;
  }
  return raw.map(x => x * 100 / sum);
}

export function deploymentTargets() {
  const shares = deploymentShares(),
    n = shares.length,
    total = deploymentPopulation(),
    limit = Math.min(total, n * CAP),
    exact = shares.map(p => p * total / 100),
    targets = Array(n).fill(0);
  for (let i = 0; i < limit; i++) {
    let best = -1,
      score = -Infinity;
    for (let t = 0; t < n; t++) {
      if (targets[t] >= CAP) continue;
      const gap = exact[t] - targets[t];
      if (gap > score) {
        score = gap;
        best = t;
      }
    }
    if (best < 0) break;
    targets[best]++;
  }
  return targets;
}

export function deploymentTransferProposal() {
  const targets = deploymentTargets(),
    present = Array.from({
      length: G.F + 1
    }, (_, t) => deploymentPresent(t)),
    pressure = !!(G.assault[1] && G.assault[1].to <= G.F);
  if (pressure && present[G.F] < Math.min(4, targets[G.F]) && G.F > 0) {
    const from = G.F - 1,
      route = linkState(from),
      ready = deploymentReady(from),
      room = CAP - deploymentOccupancy(G.F),
      n = Math.min(2, ready.length, Math.max(0, present[from] - 1), room);
    if (route === 'cut') return {
      blocked: `Enemy pressure at ${tn(G.F)}, but the communication trench from ${tn(from)} is cut. Repair it before moving men.`
    };
    if (n) return {
      from,
      to: G.F,
      ids: ready.slice().sort((a, b) => a.fat - b.fat).slice(0, n).map(s => s.id),
      urgent: true
    };
  }
  let blocked = '';
  for (let dest = G.F; dest >= 0; dest--) {
    if (present[dest] >= targets[dest]) continue;
    const donors = Array.from({
      length: G.F + 1
    }, (_, t) => t).filter(src => present[src] > targets[src] && deploymentReady(src).length).sort((a, b) => Math.abs(a - dest) - Math.abs(b - dest));
    for (const src of donors) {
      const next = src + Math.sign(dest - src),
        path = Array.from({
          length: Math.abs(dest - src)
        }, (_, i) => Math.min(src, dest) + i);
      if (path.some(link => linkState(link) === 'cut')) {
        blocked = `The route from ${tn(src)} to ${tn(dest)} is cut. Repair the communication trench before completing the formation.`;
        continue;
      }
      const room = CAP - deploymentOccupancy(next);
      if (room < 1) {
        blocked = `${tn(next)} is at capacity (${CAP} men). The formation is waiting for space to clear.`;
        continue;
      }
      const ids = deploymentReady(src).slice().sort((a, b) => a.fat - b.fat).slice(0, Math.min(2, present[src] - targets[src], targets[dest] - present[dest], room)).map(s => s.id);
      if (ids.length) return {
        from: src,
        to: next,
        destination: dest,
        ids
      };
    }
  }
  return blocked ? {
    blocked
  } : null;
}

export function deploymentRecommendation() {
  if (G.deploymentAuto && !G.running) return {
    why: 'Formation selected. Resume the battle to begin automatic movement.'
  };
  if (G.deploymentAuto && G.moves.some(m => m.side === 0)) return {
    why: 'Automatic redistribution is underway. Parties travel one communication trench at a time.'
  };
  if (G.deploymentMessage && !G.deploymentAuto) return {
    why: G.deploymentMessage
  };
  const p = deploymentTransferProposal();
  if (p?.ids?.length) return {
    why: G.deploymentAuto ? p.urgent ? `Enemy pressure at ${tn(G.F)}; rested available soldiers are being sent forward.` : `${tn(p.destination)} is below its ${deploymentShares()[p.destination].toFixed(0)}% share. Fit soldiers are moving there automatically.` : `${tn(p.destination ?? p.to)} is below its preferred share. Select a formation to start the automatic transfer.`
  };
  if (p?.blocked) return {
    why: p.blocked
  };
  return {
    why: G.deploymentAuto ? G.deploymentMessage || 'The selected formation is in place.' : 'Select a formation to automatically move available fit soldiers toward its percentages.'
  };
}

export function initializeCustomShares() {
  const n = G.F + 1,
    total = deploymentPopulation();
  G.ui.deploymentTargets = {};
  if (!total) {
    for (let t = 0; t < n; t++) G.ui.deploymentTargets[t] = 100 / n;
    return;
  }
  let used = 0;
  for (let t = 0; t < n; t++) {
    const p = Math.round(deploymentPresent(t) * 10000 / total) / 100;
    G.ui.deploymentTargets[t] = p;
    used += p;
  }
  G.ui.deploymentTargets[n - 1] = (G.ui.deploymentTargets[n - 1] || 0) + (100 - used);
}

export function deploymentMarkup() {
  if (!G?.ui.deployment) return '';
  const total = deploymentPopulation(),
    targets = deploymentTargets(),
    shares = deploymentShares(),
    strategies = Object.entries(DEPLOYMENT_POSTURES).map(([key, p]) => `<button class="deployment-posture ${G.ui.deploymentStrategy === key ? 'selected' : ''}" data-act="deploymentStrategy" data-arg="${key}" aria-pressed="${G.ui.deploymentStrategy === key}"><b>${p.title}</b><small>${p.trade}</small></button>`).join(''),
    rows = Array.from({
      length: G.F + 1
    }, (_, i) => G.F - i).map(t => {
      const occ = deploymentPresent(t),
        fit = deploymentReady(t).length,
        wounded = inT(t, 0).filter(s => s.wounded).length,
        tired = inT(t, 0).filter(s => s.role === 'line' && !s.wounded && s.fat >= 70).length,
        assigned = inT(t, 0).filter(s => ['mg', 'work'].includes(s.role)).length,
        actual = total ? Math.round(occ * 100 / total) : 0,
        route = t < G.F ? linkState(t) : 'front';
      return `<div class="deployment-line"><div><b>${tn(t)}</b><small>Present ${occ} (${actual}%) · ${fit} fit available · ${wounded} wounded · ${tired} exhausted · ${assigned} assigned · ${occ}/${CAP} capacity · ${route === 'front' ? 'front' : `route ${route}`}</small></div>${G.ui.deploymentStrategy === 'custom' ? `<div class="deployment-count"><button data-act="deploymentTarget" data-arg="${t}:-5" aria-label="Reduce ${tn(t)} share by five points">−</button><b>${shares[t].toFixed(0)}%<br><small>target ${targets[t]}</small></b><button data-act="deploymentTarget" data-arg="${t}:5" aria-label="Increase ${tn(t)} share by five points">+</button></div>` : `<strong>${shares[t].toFixed(0)}% · target ${targets[t]}</strong>`}</div>`;
    }).join(''),
    rec = deploymentRecommendation(),
    over = total > (G.F + 1) * CAP;
  return `<article class="deployment-card"><small>OFFICERS’ TENT · COMPANY POSTURE</small><h2>Troop deployment</h2><p>Selecting a formation automatically issues the moves needed to approach its percentages of the ${total} soldiers currently in friendly trenches. Sleeping riflemen wake before joining the formation. Only available fit soldiers move; they travel one tunnel at a time. No formation is universally correct.</p><div class="deployment-postures">${strategies}</div><div class="deployment-list">${rows}</div><p class="deployment-trade">${DEPLOYMENT_POSTURES[G.ui.deploymentStrategy]?.trade || ''} ${over ? `Company strength exceeds total trench capacity by ${total - (G.F + 1) * CAP}.` : ''}</p><section class="deployment-advice"><h3>${G.deploymentAuto ? 'Automatic deployment' : 'Deployment status'}</h3><p>${rec.why}</p></section><small class="deployment-foot">Shares are percentages of deployed company strength. Wounded, exhausted and assigned soldiers count toward the total but are not moved.</small></article>`;
}

export function deploymentAutoStep() {
  if (!G?.deploymentAuto || !G.running) return;
  if (G.rotation) return;
  if (G.assault[0] || G.assault[1] || G.attackPending || G.raid) {
    G.deploymentAuto = false;
    G.deploymentMessage = 'Reorganisation stopped because fighting began. Select the formation again when the line is quiet.';
    return;
  }
  if (G.moves.some(m => m.side === 0)) return;
  const total = deploymentPopulation();
  if (total > (G.F + 1) * CAP) {
    G.deploymentAuto = false;
    G.deploymentMessage = 'Reorganisation stopped: the company exceeds available trench capacity.';
    return;
  }
  const p = deploymentTransferProposal();
  if (p?.ids?.length) {
    const n = startMove(p.ids, p.from, p.to, 0);
    if (n) {
      G.selection = G.selection.filter(id => !p.ids.includes(id));
      G.deploymentMessage = `Moving ${n} fit ${n === 1 ? 'soldier' : 'soldiers'} from ${tn(p.from)} toward ${tn(p.destination ?? p.to)}.`;
      msg(`Automatic formation order: ${n} fit ${n === 1 ? 'soldier' : 'soldiers'} leave ${tn(p.from)} for ${tn(p.to)} through the communication trench.`);
      return;
    }
  }
  if (p?.blocked) {
    G.deploymentAuto = false;
    G.deploymentMessage = p.blocked;
    msg(`Formation paused: ${p.blocked}`);
    return;
  }
  G.deploymentAuto = false;
  G.deploymentMessage = 'The selected formation is in place.';
  msg('Automatic troop redistribution is complete.');
}

export function write_deploymentAutoStep(value) { return deploymentAutoStep = value; }

export function install_deployment() {
  DEPLOYMENT_POSTURES = {
    protect: {
      title: 'Protect the front',
      percent: [50, 30, 20],
      trade: '50% front · 30% support · 20% reserves. Stronger forward garrisons, fewer rear reserves.'
    },
    balanced: {
      title: 'Balanced defence',
      percent: [40, 35, 25],
      trade: '40% front · 35% support · 25% reserves. A practical spread across the company.'
    },
    reserves: {
      title: 'Hold reserves',
      percent: [25, 30, 45],
      trade: '25% front · 30% support · 45% reserves. More depth behind a thinner front.'
    },
    custom: {
      title: 'Custom',
      percent: [],
      trade: 'Set each trench’s share of company strength; the shares are normalized to 100%.'
    }
  };
  deploymentReady = t => inT(t, 0).filter(s => s.role === 'line' && !s.wounded && s.fat < 70);
  deployTickBase = tick;
  write_tick(function (dt) {
    deployTickBase(dt);
    if (mwFrameLastStep) {
      tourStep();
      deploymentAutoStep();
    }
  });
  campaignLaunchBase = launch;
  write_launch(function (side, ids, stage) {
    const value = campaignLaunchBase(side, ids, stage);
    if (side === 0 && G.tour && G.dayCount >= 14 && G.dayCount <= 20) {
      const op = G.companyEvents?.operations?.find(x => x.kind === 'friendly' && x.status === 'active');
      if (op && !G.tour.offensiveAttackDays?.includes(G.dayCount)) {
        G.tour.offensiveAttackDays ||= [];
        G.tour.offensiveAttackDays.push(G.dayCount);
        G.tour.offensiveDays = G.tour.offensiveAttackDays.length;
        op.attacks = G.tour.offensiveDays;
        const e = G.calendarEvents.find(x => x.type === 'assaultOrder' && x.day === G.dayCount);
        if (e) e.status = 'Assault launched';
        companyEventLog('Daily assault order', `Day ${G.dayCount}: assault launched. Orders met ${G.tour.offensiveDays}/7.`);
      }
    }
    return value;
  });
  deployActBase = doAct;
  write_doAct(function (a, arg, ev) {
    if (a === 'deploymentOpen') {
      if (!G.ui.deploymentTargets || !Object.keys(G.ui.deploymentTargets).length) initializeCustomShares();
      G.ui.deployment = true;
      G.ui.radial = null;
      G.ui.status = false;
      G.ui.calendar = false;
      G.ui.trenchMenu = false;
      G.ui.watch = false;
      G.ui.reconSetup = false;
      draw();
      return;
    }
    if (a === 'deploymentClose') {
      G.ui.deployment = false;
      draw();
      return;
    }
    if (a === 'deploymentStrategy') {
      if (DEPLOYMENT_POSTURES[arg]) {
        G.ui.deploymentStrategy = arg;
        G.deploymentAuto = true;
        G.deploymentMessage = `${DEPLOYMENT_POSTURES[arg].title} selected. Automatic redistribution has begun.`;
        deploymentAutoStep();
      }
      draw();
      return;
    }
    if (a === 'deploymentTarget') {
      const [t, delta] = String(arg).split(':').map(Number),
        shares = deploymentShares(),
        next = Math.max(0, Math.min(100, shares[t] + delta)),
        others = shares.reduce((s, v, i) => s + (i === t ? 0 : v), 0),
        remaining = 100 - next;
      G.ui.deploymentTargets = shares.map((v, i) => i === t ? next : others ? remaining * v / others : remaining / (shares.length - 1));
      G.ui.deploymentStrategy = 'custom';
      G.deploymentAuto = true;
      G.deploymentMessage = 'Custom percentages selected. Automatic redistribution has begun.';
      deploymentAutoStep();
      draw();
      return;
    }
    deployActBase(a, arg, ev);
  });
  // Scripted tour: the company and its conversations are fictional.
}

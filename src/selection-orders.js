// selection orders. Installed by composition.js in the original registration order.
import { G, app } from './runtime.js';
import { bindingLabel } from './settings.js';
import { CAP, RAIDS } from './configuration.js';
import { TRENCH_PATHS } from './sprite-definitions.js';
import { SHELL_INTERVAL, SHELL_RELOAD, byId, crewAll, inT, isNight, label, linkState, owner, rationForecast, soldierMorale, supplyContents, tn } from './supplies-and-calendar.js';
import { toast } from './lighting-and-lifecycle.js';
import { hospitalRouteClear, sectionNco } from './casualties-and-rotation.js';
import { forecast } from './assaults.js';
import { doAct, sel, write_doAct } from './orders.js';
import { attackStateText, campaignDate } from './aiming-and-tour-end.js';
import { draw } from './scene-and-interface.js';
import { deploymentOccupancy } from './deployment.js';
import { tourEscape } from './scripted-campaign-and-saves.js';
import { companyRatControls } from './company-events.js';
import { nightWatchInit } from './night-watch.js';
import { mwUnmannedGuns } from './emplacements-and-wire.js';
import { mwSupportTentMarkup } from './support-negotiations.js';
import { mwVisionSummary } from './soldier-vision.js';

export let actBeforeSelectionPanel;

// Selection orders sit at the bottom of the battlefield and open details only on request.
export function hasSelectionOrders() {
  return ['troop', 'trench', 'assault', 'raid'].includes(G.ui.radial?.type);
}

export function selectionAssaultBlock(selection) {
  if (!G.running) return 'Resume the battle to issue orders.';
  if (G.attackPending || G.assault.some(Boolean)) return attackStateText();
  if (G.raid) return 'A raid is underway.';
  if (G.reliefPending) return 'Relief is due. New assaults are stood down.';
  if (G.F >= 5) return 'The final enemy trench is held.';
  if (selection.t !== G.F || !selection.line) return 'Select riflemen in the front line.';
  if (!selection.fit.length) return 'No selected rifleman is fit and above 20 morale.';
  if (G.sides[0].cool.attack > 0) return `The company is recovering · ${Math.ceil(G.sides[0].cool.attack)}s remaining.`;
  if (G.trenches[G.F].consol < 100) return 'Consolidate this trench before attacking again.';
  return '';
}

export function orderPanelButton(action, text, disabled = false, arg = '') {
  return `<button data-act="${action}" ${arg !== '' ? `data-arg="${arg}"` : ''} ${disabled ? 'disabled' : ''}>${text}</button>`;
}

export function selectionOrdersMarkup() {
  const selection = sel(),
    menu = G.ui.radial,
    tab = G.ui.ordersTab || (menu.type === 'raid' ? 'raid' : '');
  const attacking = menu.type === 'assault';
  const wave = G.assault[0];
  const men = attacking ? (wave?.ids || []).map(byId).filter(s => s?.alive) : selection.men;
  const count = men.length,
    rounds = men.reduce((n, s) => n + s.rounds, 0);
  const average = key => count ? Math.round(men.reduce((n, s) => n + (key === 'morale' ? soldierMorale(s) : s.fat), 0) / count) : 0;
  const trench = attacking ? wave?.from : selection.t >= 0 ? selection.t : menu.type === 'trench' ? menu.arg : -1;
  const title = attacking ? 'Assault party' : trench >= 0 ? tn(trench) : 'Selected soldiers';
  const blocked = selectionAssaultBlock(selection);
  const moveReady = G.running && selection.line && selection.t >= 0;
  const front = trench === G.F;
  const rotateReady = G.running && trench >= 0 && trench <= G.F && !G.rotation;
  let detail = '';
  if (tab === 'move') {
    const destinations = selection.t < 0 ? [] : [selection.t - 1, selection.t + 1].filter(t => t >= 0 && t <= G.F);
    detail = '<p>Click an adjacent highlighted trench, or choose a destination below.</p><div class="orders-secondary">';
    for (const to of destinations) {
      const state = linkState(Math.min(selection.t, to)),
        room = CAP - deploymentOccupancy(to);
      const why = state === 'cut' ? 'Route cut' : room <= 0 ? 'Full' : state === 'damaged' ? 'Damaged route' : 'Route open';
      detail += orderPanelButton('ordersDestination', `${tn(to)} <small>${why} · ${Math.max(0, room)} places</small>`, !moveReady || state === 'cut', to);
    }
    detail += '</div>';
    if (!destinations.length) detail = selection.t < 0 ? '<p>Select riflemen in one trench first.</p>' : '<p>No adjacent friendly trench is available.</p>';
  } else if (tab === 'assault') {
    if (blocked) detail = `<p>${blocked}</p>`;else {
      const forecastResult = forecast(selection.fit);
      detail = `<p><b>Prospects ${forecastResult.rating.toLowerCase()}</b> · ${selection.fit.length} riflemen against the ${tn(G.F + 1)}.</p>
        <p class="orders-detail-note">${forecastResult.why}. Men use their carried rounds. The party assembles at the parapet before crossing.</p>
        <div class="orders-secondary">${orderPanelButton('ordersAssaultConfirm', 'Order assault')}</div>`;
    }
  } else if (tab === 'raid') {
    detail = '<p>Choose a night-raid objective.</p><div class="orders-secondary">';
    const unavailable = !G.running || !isNight() || selection.t !== G.F || !selection.line || selection.fit.length < 2 || selection.fit.length > 4 || !!G.raid || !!G.assault[0] || !!G.assault[1] || G.attackPending;
    for (const [key, title] of Object.entries(RAIDS)) detail += orderPanelButton('raidGo', title, unavailable, key);
    detail += '</div>';
  } else if (tab === 'more') {
    const options = [];
    if (selection.line && selection.fit.length && selection.t >= 0 && mwUnmannedGuns(selection.t).length > 0) options.push(orderPanelButton('mg', 'Crew machine gun', !G.running));
    if (selection.men.some(s => ['mg', 'work'].includes(s.role))) options.push(orderPanelButton('line', 'Return to firing line', !G.running));
    if (selection.line && selection.fit.length) {
      if (selection.t > 0 && G.links[selection.t - 1].hp < 100) options.push(orderPanelButton('linkRear', `Repair rear connection <small>${Math.round(G.links[selection.t - 1].hp)}% condition</small>`, !G.running));
      if (selection.t < G.F && G.links[selection.t].hp < 100) options.push(orderPanelButton('linkFwd', `Repair forward connection <small>${Math.round(G.links[selection.t].hp)}% condition</small>`, !G.running));
      const casualties = G.men.filter(s => s.alive && s.side === 0 && s.role === 'down' && !s.rescuedBy && !G.rescues.some(r => r.target === s.id)).length;
      if (front && casualties) options.push(orderPanelButton('stretcher', `Stretcher party <small>${casualties} waiting</small>`, !G.running));
    }
    if (wave && !wave.returning && wave.pos < .84) options.push(orderPanelButton('recall', 'Recall assault', !G.running));
    if (front && isNight()) options.push(orderPanelButton('ordersRaid', 'Night raid', !G.running || selection.fit.length < 2 || selection.fit.length > 4 || !!G.raid || !!wave || !!G.assault[1] || G.attackPending));
    if (trench >= 0 && trench <= G.F) options.push(orderPanelButton('ordersWorks', 'Trench works'));
    options.push(orderPanelButton('status', 'Company Journal'));
    options.push(orderPanelButton('visionOverlay', G.ui.visionOverlay ? 'Hide sight' : 'Show sight'));
    detail = '<div class="orders-secondary">' + options.join('') + '</div>';
    detail += mwVisionSummary();
    if (front && !isNight()) detail += '<p class="orders-detail-note">Night raids become available after dark.</p>';
  }
  const status = G.rotation && front ? 'Front-line rotation underway.' : attackStateText();
  return `<section class="selection-panel" aria-label="Selected troops and orders">
    <header><div><b>${title}</b><span>${count} selected · Ammo ${rounds}/${count * 10} · Morale ${average('morale')}% · Fatigue ${average('fat')}%${!attacking && trench >= 0 && trench <= G.F ? ` · ${(n => n ? 'Led by ' + label(n) : 'No NCO here')(sectionNco(trench))}` : ''}</span></div>
    <button class="orders-close" data-act="ordersClose" aria-label="Clear selection and close orders">ESC</button></header>
    ${status ? `<p class="orders-state" role="status">${status}</p>` : ''}
    <nav aria-label="Troop orders">${front && isNight() ? `<button data-act="fireFlare" title="1 work munition · 45s reload · ${bindingLabel('flare')}" ${!G.running || G.seconds < nightWatchInit().nextFlareAt || !!G.flare ? 'disabled' : ''}>Very light${G.seconds < nightWatchInit().nextFlareAt ? ' · ' + Math.ceil(nightWatchInit().nextFlareAt - G.seconds) + 's' : ''}</button>` : ''}
      <button data-act="ordersMove" aria-expanded="${tab === 'move'}" class="${tab === 'move' ? 'active' : ''}" ${moveReady ? '' : 'disabled'}>Move</button>
      <button data-act="ordersAssault" aria-expanded="${tab === 'assault'}" class="${tab === 'assault' ? 'active' : ''}">Assault</button>
      <button data-act="rotationMenu" ${rotateReady ? '' : 'disabled'} title="Review an exchange with an adjacent friendly line">Rotate</button>
      <button data-act="ordersMore" aria-expanded="${tab === 'more'}" class="${tab === 'more' ? 'active' : ''}">More</button>
    </nav>
    ${detail ? `<div class="orders-detail">${detail}</div>` : ''}
  </section>`;
}

export function orderMoveTargets() {
  if (!hasSelectionOrders() || G.ui.ordersTab !== 'move') return '';
  const selection = sel();
  if (!selection.line || selection.t < 0) return '';
  return [selection.t - 1, selection.t + 1].filter(t => t >= 0 && t <= G.F && linkState(Math.min(selection.t, t)) !== 'cut').map(t => `<path d="${TRENCH_PATHS[t]}" class="orders-destination" fill="none" stroke="#e5cf8d" stroke-width="28"
      stroke-opacity=".22" pointer-events="stroke" data-act="ordersDestination" data-arg="${t}"><title>Move to ${tn(t)}</title></path>`).join('');
}

export function hasBattlefieldPanel() {
  return !!G?.ui.radial;
}

export function battlefieldObjectPanelMarkup() {
  const menu = G.ui.radial;
  if (!menu) return '';
  const side = G.sides[0],
    selection = sel(),
    tab = G.ui.ordersTab || '';
  const paused = !G.running;
  let title = 'Battlefield position',
    status = '',
    actions = '',
    detail = '';
  const nav = (action, label, disabled = false) => {
    const section = {
      objectMore: 'more',
      objectSupport: 'support',
      objectReports: 'reports',
      objectCare: 'care',
      objectMasks: 'masks'
    }[action];
    const state = section ? ` aria-expanded="${tab === section}" class="${tab === section ? 'active' : ''}"` : '';
    return `<button data-act="${action}"${state} ${disabled ? 'disabled' : ''}>${label}</button>`;
  };
  const more = () => nav('objectMore', 'More');
  const journal = () => orderPanelButton('status', 'Company Journal');
  if (menu.type === 'cannon') {
    title = 'Field artillery';
    status = `${side.shells}/${side.shellCapacity} shells · ${side.gunReload > 0 ? `Reloading ${Math.ceil(side.gunReload)}s` : 'Gun ready'} · Shell wagon ${Math.ceil(SHELL_INTERVAL - G.shellSupply)}s`;
    const unavailable = paused || side.shells < 1 || side.gunReload > 0;
    actions = nav('aimShell', 'Shell', unavailable) + nav('aimGas', 'Gas', unavailable) + nav('aimSmoke', 'Smoke', unavailable) + more();
    if (tab === 'more') detail = `<p>Each shot uses one artillery shell. Reload takes ${SHELL_RELOAD}s. Shells arrive automatically, one every ${SHELL_INTERVAL}s, up to ${side.shellCapacity}.</p>
      <p>Choose a shell type, then click a target on the battlefield. Gas follows the wind shown by the flags. Smoke screens sight lines. Enemy casualties inside concealed trenches remain uncertain.</p><div class="orders-secondary">${journal()}</div>`;else detail = '<p>Choose a shell type, then click its target. One shell per shot. Check the flags before firing gas.</p>';
  } else if (menu.type === 'mg') {
    const t = menu.arg,
      T = G.trenches[t],
      crew = crewAll(t).length;
    const selected = selection.t === t && selection.fit.length > 0;
    title = 'Machine gun · ' + tn(t);
    status = `${crew}/2 crew · ${T.mgAmmo}/${T.mgCapacity} rounds · ${G.seconds < (T.mgJam || 0) ? 'Out of action' : T.mgClock > 0 ? `Reloading ${Math.ceil(T.mgClock)}s` : 'Ready'}`;
    actions = nav('mg', 'Man machine gun', paused || !!crew || !selected) + nav('mwRotateGun', 'Rotate crew', paused || !crew);
    detail = crew ? '<p>This gun fires automatically at visible threats when crewed, loaded and ready. Each burst uses five rounds. It cannot hit soldiers protected inside a trench.</p>' : `<p>${selected ? 'Assign the selected fit riflemen to man this gun.' : 'Select fit riflemen in this trench, then choose Man machine gun.'}</p>`;
  } else if (menu.type === 'hq') {
    title = 'Officers’ tent';
    const incoming = G.calendarEvents.filter(event => event.status === 'expected' && ['arrival', 'reinforcements', 'ammunition'].includes(event.type));
    status = `${incoming.length} expected deliver${incoming.length === 1 ? 'y' : 'ies'} · ${G.hqOrder ? 'Battalion order awaiting acknowledgement' : 'Company reports and support'}`;
    actions = nav('objectSupport', 'Support') + nav('objectReports', 'Reports') + nav('reconSetup', G.reconMission ? 'Recon away' : 'Recon', paused || !!G.reconMission || !G.men.some(s => s.alive && s.side === 0 && s.role === 'line' && !s.wounded)) + more();
    if (tab === 'support') {
      detail = mwSupportTentMarkup();
    } else if (tab === 'reports') {
      const report = G.feed.find(text => text.includes('Morning report:'));
      detail = G.hqOrder ? `<p><b>Battalion order</b> · ${G.hqOrder.type === 'hold' ? 'Hold the sector and conserve strength.' : 'Prepare a night patrol and keep the front alert.'}</p>
        <div class="orders-secondary">${orderPanelButton('ackHQ', 'Acknowledge battalion order', paused)}</div>` : '<p>No battalion order is awaiting acknowledgement.</p>';
      if (report) detail += `<p>${tourEscape(report)}</p>`;
      detail += incoming.length ? '<ul class="orders-report-list">' + incoming.sort((a, b) => a.day - b.day).map(event => {
        const date = campaignDate(event.day).toLocaleDateString('en-GB', {
          weekday: 'long',
          day: 'numeric',
          month: 'short'
        });
        const item = event.type === 'ammunition' ? supplyContents(event) : event.count + ' soldiers';
        return `<li>${tourEscape(item)} · expected ${date}${event.reason ? ' · ' + tourEscape(event.reason) : ''}</li>`;
      }).join('') + '</ul>' : '<p>No support delivery is currently expected.</p>';
      detail += `<div class="orders-secondary">${orderPanelButton('objectCalendar', 'Company calendar')}${G.tour ? orderPanelButton('tourOpen', 'Campaign dispatches') : ''}</div>`;
    } else if (tab === 'more') {
      detail = `<div class="orders-secondary">${orderPanelButton('deploymentOpen', 'Troop deployment')}${journal()}${orderPanelButton('objectCalendar', 'Company calendar')}${G.tour ? orderPanelButton('tourOpen', 'Campaign dispatches') : ''}</div>`;
    } else detail = `<p>${G.hqOrder ? 'A new battalion order is waiting in Reports.' : 'Open Reports for morning updates and expected deliveries. Support submits requests to battalion.'}</p>`;
  } else if (menu.type === 'hospital') {
    title = 'Field hospital';
    const wounded = G.men.filter(s => s.alive && s.side === 0 && s.wounded);
    const inCare = wounded.filter(s => s.role === 'hospital'),
      carried = G.hospitalRuns.filter(run => run.phase === 'in');
    status = `${wounded.length} wounded · ${inCare.length} assigned to hospital · ${carried.length} incoming stretcher parties`;
    actions = nav('objectCare', 'Recovery') + nav('objectMasks', 'Gas masks') + nav('status', 'Journal');
    if (tab === 'masks') {
      const remaining = side.cool.maskService,
        unavailable = paused || remaining > 0 || side.gasMasks >= 100 || side.ammo < 2;
      detail = `<p>Gas masks are ${Math.round(side.gasMasks)}% serviceable. Servicing costs two work munitions and takes 90 simulation seconds.</p>
        <p>${remaining > 0 ? `Next service request in ${Math.ceil(remaining)}s.` : side.gasMasks >= 100 ? 'Masks are fully serviced.' : side.ammo < 2 ? 'Two work munitions are required.' : 'Replacement filters can also arrive with an officers’ supply request.'}</p>
        <div class="orders-secondary">${orderPanelButton('maskService', 'Order mask service', unavailable)}</div>`;
    } else {
      detail = wounded.length ? '<ul class="orders-report-list">' + wounded.map(s => {
        const run = G.hospitalRuns.find(run => run.patient === s.id);
        let note = s.evacWaiting ? s.evacWaiting : s.role === 'down' ? 'Awaiting a stretcher party on the battlefield' : s.role === 'hospital' ? 'Awaiting admission' : s.role === 'retreat' ? 'Being brought back from the lost trench' : !hospitalRouteClear(Math.max(0, s.t)) ? 'Evacuation waiting · communication route cut' : 'Awaiting evacuation';
        if (run?.phase === 'in') note = `Incoming · ${Math.ceil(Math.max(0, 1 - run.progress) * run.duration)}s travel · ${s.recoveryEstimate || 90}s recovery after admission`;else if (run?.phase === 'out') note = `Returning to duty · ${Math.ceil(Math.max(0, 1 - run.progress) * run.duration)}s travel`;else if (s.recoverAt) note = `Recovering · ${Math.ceil(Math.max(0, s.recoverAt - G.adminSeconds))}s remaining at current recovery rate`;
        return `<li><b>${tourEscape(label(s))}</b> · ${note}</li>`;
      }).join('') + '</ul>' : '<p>No wounded men are awaiting treatment.</p>';
      detail += '<p class="orders-detail-note">Select front-line riflemen and open More to send a stretcher party for men lying out.</p>';
    }
  } else if (menu.type === 'stock') {
    const t = menu.arg,
      T = G.trenches[t];
    if (!T || owner(t) !== 0) return '';
    const carried = inT(t, 0).reduce((n, s) => n + s.rounds, 0),
      stock = T.rifleStock || 0,
      belts = T.mgAmmo || 0;
    const grenades = T.grenadeStock || 0,
      carriedGrenades = inT(t, 0).reduce((n, s) => n + (s.grenades || 0), 0);
    title = 'Ammunition · ' + tn(t);
    status = `${stock + carried + belts} rounds · ${grenades} hand grenades in this stock`;
    actions = nav('status', 'Company Journal');
    detail = `<div class="orders-stock"><span><b>${stock}</b>Stored rifle rounds</span><span><b>${carried}</b>Carried rifle rounds</span><span><b>${belts}</b>Machine-gun rounds</span><span><b>${grenades}</b>Stored hand grenades</span><span><b>${carriedGrenades}</b>Carried grenades</span></div>
      <p class="orders-detail-note">Both crates share this stock. Riflemen at a safe stock receive one rifle round every two seconds and one grenade every nine seconds, up to two grenades. Men must be ordered back; no one moves for stores automatically.</p>`;
  } else if (menu.type === 'food') {
    title = 'Ration stores';
    status = `${side.rations.toFixed(1)} rations · ${rationForecast()}`;
    actions = nav('status', 'Company Journal');
    detail = '<p>Submit food requests at the officers’ tent.</p>';
  } else {
    actions = nav('status', 'Company Journal');
  }
  if (menu.type === 'hq' || menu.type === 'hospital') detail += companyRatControls();
  return `<section class="selection-panel" aria-label="${title} orders"><header><div><b>${title}</b><span>${status}</span></div>
    <button class="orders-close" data-act="ordersClose" aria-label="Close battlefield orders">ESC</button></header>
    <nav class="object-panel-actions" aria-label="${title} actions">${actions}</nav>
    ${detail ? `<div class="orders-detail">${detail}</div>` : ''}</section>`;
}

export function radialMarkup() {
  return hasSelectionOrders() ? selectionOrdersMarkup() : battlefieldObjectPanelMarkup();
}

export function write_battlefieldObjectPanelMarkup(value) { return battlefieldObjectPanelMarkup = value; }
export function write_radialMarkup(value) { return radialMarkup = value; }
export function write_selectionOrdersMarkup(value) { return selectionOrdersMarkup = value; }

export function install_selection_orders() {
  actBeforeSelectionPanel = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'ordersClose') {
      G.selection = [];
      G.ui.radial = null;
      G.ui.ordersTab = null;
      draw();
      return;
    }
    const tabs = {
      ordersMove: 'move',
      ordersAssault: 'assault',
      ordersMore: 'more',
      ordersRaid: 'raid',
      objectMore: 'more',
      objectSupport: 'support',
      objectReports: 'reports',
      objectCare: 'care',
      objectMasks: 'masks'
    };
    if (tabs[action]) {
      G.ui.ordersTab = G.ui.ordersTab === tabs[action] ? null : tabs[action];
      draw();
      return;
    }
    if (action === 'selT' && hasSelectionOrders() && G.ui.ordersTab === 'move') action = 'ordersDestination';
    if (action === 'ordersDestination') {
      const selection = sel(),
        to = Number(arg);
      if (!G.running || !selection.line || selection.t < 0 || Math.abs(to - selection.t) !== 1 || to < 0 || to > G.F) {
        toast('Choose an adjacent friendly trench.');
        return;
      }
      if (linkState(Math.min(to, selection.t)) === 'cut') {
        toast('The connection is cut. Repair it before moving.');
        return;
      }
      if (deploymentOccupancy(to) >= CAP) {
        toast('That trench is full. Use Rotate to exchange men between these lines.');
        return;
      }
      G.ui.ordersTab = null;
      actBeforeSelectionPanel(to > selection.t ? 'fwd' : 'back', arg, event);
      return;
    }
    if (action === 'ordersAssaultConfirm') {
      const blocked = selectionAssaultBlock(sel());
      if (blocked) {
        toast(blocked);
        draw();
        return;
      }
      G.ui.ordersTab = null;
      actBeforeSelectionPanel('attack', arg, event);
      return;
    }
    if (action === 'ordersWorks') {
      const selection = sel();
      G.ui.trenchPick = selection.t >= 0 ? selection.t : G.ui.radial?.arg ?? G.F;
      G.ui.trenchMenu = true;
      G.ui.radial = null;
      G.ui.ordersTab = null;
      draw();
      return;
    }
    if (action === 'objectCalendar') {
      G.ui.calendar = true;
      G.ui.calendarShift = 0;
      G.ui.radial = null;
      G.ui.ordersTab = null;
      draw();
      return;
    }
    actBeforeSelectionPanel(action, arg, event);
  });
  app.addEventListener('keydown', event => {
    const button = event.target.closest?.('.selection-panel button[data-act]');
    if (!button || button.disabled || !['Enter', ' '].includes(event.key)) return;
    event.preventDefault();
    doAct(button.dataset.act, button.dataset.arg, event);
  });
  window.addEventListener('keydown', event => {
    if (event.key === 'Escape' && hasBattlefieldPanel() && !G.ui.rotationMenu && !G.ui.tourPanel && !G.ui.trenchMenu) {
      event.preventDefault();
      event.stopImmediatePropagation();
      doAct('ordersClose');
    }
  }, true);
  
  // Company returns are recorded against campaign dates, independently of watch speed.
}

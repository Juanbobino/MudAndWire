// command screen. Installed by composition.js in the original registration order.
import { G } from './runtime.js';
import { doAct, write_doAct } from './orders.js';
import { draw } from './scene-and-interface.js';
import { closeCommandPages, commandSection, openCommandPage } from './company-journal.js';

export let actBeforeRaidDebrief, actBeforeCommandMenu;


export function install_command_screen() {
  actBeforeRaidDebrief = doAct;
  write_doAct(function (action, arg, event) {
    if (action === 'raidDebriefOpen') {
      G.ui.status = false;
      G.ui.radial = null;
      G.ui.ordersTab = null;
      G.ui.aiming = '';
      G.ui.raidDebrief = arg;
      draw();
      return;
    }
    if (action === 'raidDebriefClose') {
      G.ui.raidDebrief = null;
      draw();
      return;
    }
    actBeforeRaidDebrief(action, arg, event);
  });
  window.addEventListener('keydown', event => {
    if (event.key === 'Escape' && document.querySelector('.raid-debrief')) {
      event.preventDefault();
      event.stopImmediatePropagation();
      doAct('raidDebriefClose');
    }
  }, true);
  actBeforeCommandMenu = doAct;
  write_doAct(function (action, arg, event) {
    if (!G) return;
    if (action === 'commandPage') {
      openCommandPage(arg);
      return;
    }
    if (action === 'commandClose') {
      closeCommandPages();
      draw();
      return;
    }
    if (['status', 'object', 'rotationMenu', 'tourOpen', 'journalCommand', 'deploymentOpen'].includes(action)) closeCommandPages();
    if (action === 'watchToggle' && commandSection()) closeCommandPages();
    actBeforeCommandMenu(action, arg, event);
  });
  window.addEventListener('keydown', event => {
    if (!G || event.ctrlKey || event.metaKey || event.altKey) return;
    const key = event.key.toLowerCase(),
      page = commandSection();
    const section = event.target.closest?.('.command-menu'),
      button = event.target.closest?.('button[data-act]');
    if (section && button && ['enter', ' '].includes(key)) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat && !button.disabled) doAct(button.dataset.act, button.dataset.arg, event);
      return;
    }
    if (section && ['arrowup', 'arrowdown', 'arrowleft', 'arrowright'].includes(key)) {
      const buttons = [...section.querySelectorAll('button:not(:disabled)')];
      if (buttons.length) {
        const step = key === 'arrowup' || key === 'arrowleft' ? -1 : 1,
          index = buttons.indexOf(button);
        buttons[(index + step + buttons.length) % buttons.length].focus();
        event.preventDefault();
      }
      return;
    }
    if (key === 'tab') {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat) doAct('status');
    } else if (key === 'escape' && G.ui.watch) {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat) doAct('watchToggle');
    } else if (page && key === 'escape') {
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat) doAct('commandClose');
    } else {
      if (key === 't') {
        event.preventDefault();
        event.stopImmediatePropagation();
        if (!event.repeat) doAct('watchToggle');
        return;
      }
      const next = {
        r: 'works',
        d: 'deployment',
        c: 'calendar'
      }[key];
      if (!next) return;
      event.preventDefault();
      event.stopImmediatePropagation();
      if (!event.repeat) {
        if (page === next) doAct('commandClose');else openCommandPage(next);
      }
    }
  }, true);
}

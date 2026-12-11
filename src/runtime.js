// runtime. Installed by composition.js in the original registration order.


export let app, mwFrameLastStep, G, toastTimer, SID, ART, NAMEPOOL, attackWhistleContext;

export function write_NAMEPOOL(value) { return NAMEPOOL = value; }
export function write_SID(value) { return SID = value; }
export function write_G(value) { return G = value; }
export function write_toastTimer(value) { return toastTimer = value; }
export function write_mwFrameLastStep(value) { return mwFrameLastStep = value; }
export function write_ART(value) { return ART = value; }
export function update_SID(delta, postfix) { const previous = SID; SID += delta; return postfix ? previous : SID; }

export function install_runtime() {
  app = document.getElementById('app');
  mwFrameLastStep = true;
  G = null;
  toastTimer = null;
  SID = 0;
  ART = null;
  NAMEPOOL = [];
  attackWhistleContext = null;
}

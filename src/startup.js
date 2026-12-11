// startup. Installed by composition.js in the original registration order.
import { publishSettings } from './settings.js';
import { init } from './initial-state.js';
import { draw } from './scene-and-interface.js';


export function install_startup() {
  init();
  publishSettings();
  draw();
}

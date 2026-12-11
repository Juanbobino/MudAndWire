// render performance. Installed by composition.js in the original registration order.
import { MW_AUDIO, audioSet, syncRainVisuals, write_audioSet, write_syncRainVisuals } from './atmosphere-and-audio.js';

export let mwRainLastPaint, mwAudioTargets, mwAudioSetBeforePerf, mwRainSyncBeforePerf;


export function install_render_performance() {
  mwRainLastPaint = 0;
  mwAudioTargets = new WeakMap();
  mwAudioSetBeforePerf = audioSet;
  write_audioSet(function (param, value, seconds = .12) {
    if (!param || !MW_AUDIO || !Number.isFinite(value)) return;
    const previous = mwAudioTargets.get(param);
    const beds = MW_AUDIO?.beds;
    const frequencyStep = param === beds?.wind?.filter?.frequency ? 2 : param === beds?.aircraft?.filter?.frequency ? 0.75 : 0;
    const tolerance = frequencyStep || .0005;
    if (previous && previous.seconds === seconds && Math.abs(previous.value - value) < tolerance) return;
    mwAudioTargets.set(param, {
      value,
      seconds
    });
    mwAudioSetBeforePerf(param, value, seconds);
  });
  mwRainSyncBeforePerf = syncRainVisuals;
  write_syncRainVisuals(function () {
    const now = performance.now();
    if (now - mwRainLastPaint < 40) return;
    mwRainLastPaint = now;
    mwRainSyncBeforePerf();
  });
  // Company field book: planning returns use live records, with archives folded away.
}

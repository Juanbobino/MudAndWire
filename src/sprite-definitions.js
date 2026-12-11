// sprite definitions. Installed by composition.js in the original registration order.


export let SOLDIER_FRAME_DEFS, MACHINE_GUN_DEFS, BATTLE_OUTLINE_DEFS, GUNNER_SPRITE_DEFS, SOLDIER_FRAME_METRICS, TRENCH_PATHS, TB_DEF;

export function groundTexture() {
  let seed = 54113;
  const rnd = () => {
    seed = seed * 16807 % 2147483647;
    return seed / 2147483647;
  };
  let colors = ['#4d4135', '#504337', '#4a3e33', '#53463a', '#56493c', '#4f4236', '#463b31', '#594b3d'],
    pixels = Array.from({
      length: 300
    }, () => {
      let x = Math.floor(rnd() * 996),
        y = Math.floor(rnd() * 516),
        w = 2 + Math.floor(rnd() * 10),
        h = 2 + Math.floor(rnd() * 7),
        c = colors[Math.floor(rnd() * colors.length)],
        o = (.2 + rnd() * .25).toFixed(2);
      return `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${c}" opacity="${o}"/>`;
    }).join(''),
    scuffs = Array.from({
      length: 90
    }, () => {
      let x = Math.floor(rnd() * 990),
        y = Math.floor(rnd() * 515),
        w = 4 + Math.floor(rnd() * 17),
        c = rnd() > .5 ? '#3a3129' : '#66563f';
      return `<path d="M${x} ${y}h${w}l${Math.floor(w / 3)} 2" fill="none" stroke="${c}" stroke-width="${1 + Math.floor(rnd() * 2)}" opacity=".3"/>`;
    }).join('');
  return `<g class="ground-texture" shape-rendering="crispEdges">${pixels}${scuffs}</g>`;
}

export function cleanConnectionPaths() {
  return ['M69 470L105 454 145 470 212 470 245 454 285 470 332 470L324 414', 'M931 470L895 454 855 470 788 470 755 454 715 470 668 470L676 414', 'M65 80L105 64 145 80 205 80 245 64 285 80 325 80L325 130', 'M935 80L895 64 855 80 795 80 755 64 715 80 675 80L675 130'];
}


export function install_sprite_definitions() {
  SOLDIER_FRAME_DEFS = "<image filter=\"url(#soldier-colours)\" id=\"soldier-sheet-blue\" href=\"@@asset:soldiers-friendly.png@@\" width=\"1774\" height=\"887\"/><symbol id=\"soldier-frame-blue-stand\" viewBox=\"145 75 225 334\"><use href=\"#soldier-sheet-blue\"/></symbol><symbol id=\"soldier-frame-blue-walk1\" viewBox=\"566 75 239 334\"><use href=\"#soldier-sheet-blue\"/></symbol><symbol id=\"soldier-frame-blue-walk2\" viewBox=\"1006 75 241 334\"><use href=\"#soldier-sheet-blue\"/></symbol><symbol id=\"soldier-frame-blue-ready\" viewBox=\"1429 113 275 296\"><use href=\"#soldier-sheet-blue\"/></symbol><symbol id=\"soldier-frame-blue-prone\" viewBox=\"41 689 384 106\"><use href=\"#soldier-sheet-blue\"/></symbol><symbol id=\"soldier-frame-blue-injured\" viewBox=\"541 615 248 185\"><use href=\"#soldier-sheet-blue\"/></symbol><symbol id=\"soldier-frame-blue-stretcher\" viewBox=\"926 691 334 106\"><use href=\"#soldier-sheet-blue\"/></symbol><symbol id=\"soldier-frame-blue-dead\" viewBox=\"1370 691 363 107\"><use href=\"#soldier-sheet-blue\"/></symbol><image filter=\"url(#soldier-colours)\" id=\"soldier-sheet-red\" href=\"@@asset:soldiers-enemy.png@@\" width=\"1774\" height=\"887\"/><symbol id=\"soldier-frame-red-stand\" viewBox=\"166 56 196 366\"><use href=\"#soldier-sheet-red\"/></symbol><symbol id=\"soldier-frame-red-walk1\" viewBox=\"576 56 209 366\"><use href=\"#soldier-sheet-red\"/></symbol><symbol id=\"soldier-frame-red-walk2\" viewBox=\"1019 56 209 366\"><use href=\"#soldier-sheet-red\"/></symbol><symbol id=\"soldier-frame-red-ready\" viewBox=\"1445 94 228 328\"><use href=\"#soldier-sheet-red\"/></symbol><symbol id=\"soldier-frame-red-prone\" viewBox=\"24 653 399 128\"><use href=\"#soldier-sheet-red\"/></symbol><symbol id=\"soldier-frame-red-injured\" viewBox=\"526 586 252 200\"><use href=\"#soldier-sheet-red\"/></symbol><symbol id=\"soldier-frame-red-stretcher\" viewBox=\"914 689 381 100\"><use href=\"#soldier-sheet-red\"/></symbol><symbol id=\"soldier-frame-red-dead\" viewBox=\"1370 702 375 100\"><use href=\"#soldier-sheet-red\"/></symbol>";
  MACHINE_GUN_DEFS = "<symbol id=\"machine-gun-wwi\" viewBox=\"216 201 1344 621\"><image filter=\"url(#soldier-colours)\" href=\"@@asset:machine-gun.png@@\" width=\"1732\" height=\"908\"/></symbol>";
  BATTLE_OUTLINE_DEFS = '<filter id="battle-outline" x="-25%" y="-25%" width="150%" height="150%" color-interpolation-filters="sRGB"><feMorphology in="SourceAlpha" operator="dilate" radius=".8" result="edge"/><feFlood flood-color="#171914" result="ink"/><feComposite in="ink" in2="edge" operator="in" result="outline"/><feMerge><feMergeNode in="outline"/><feMergeNode in="SourceGraphic"/></feMerge></filter>';
  GUNNER_SPRITE_DEFS = "<image filter=\"url(#soldier-colours)\" id=\"gunner-sheet\" href=\"@@asset:gunners.png@@\" width=\"1774\" height=\"887\"/><symbol id=\"soldier-frame-blue-gunner\" viewBox=\"286 184 354 621\"><use href=\"#gunner-sheet\"/></symbol><symbol id=\"soldier-frame-red-gunner\" viewBox=\"1158 126 320 676\"><use href=\"#gunner-sheet\"/></symbol>";
  SOLDIER_FRAME_METRICS = {
    "blue-stand": {
      "x": -5.556,
      "y": -17.0,
      "width": 22.904,
      "height": 34.0
    },
    "blue-walk1": {
      "x": -7.846,
      "y": -17.0,
      "width": 24.329,
      "height": 34.0
    },
    "blue-walk2": {
      "x": -8.202,
      "y": -17.0,
      "width": 24.533,
      "height": 34.0
    },
    "blue-ready": {
      "x": -10.289,
      "y": -13.132,
      "width": 27.994,
      "height": 30.132
    },
    "blue-prone": {
      "x": -16.142,
      "y": 6.21,
      "width": 39.09,
      "height": 10.79
    },
    "blue-injured": {
      "x": -10.391,
      "y": -1.832,
      "width": 25.246,
      "height": 18.832
    },
    "blue-stretcher": {
      "x": -16.346,
      "y": 6.21,
      "width": 34.0,
      "height": 10.79
    },
    "blue-dead": {
      "x": -16.295,
      "y": 6.108,
      "width": 36.952,
      "height": 10.892
    },
    "red-stand": {
      "x": -3.119,
      "y": -17.0,
      "width": 18.208,
      "height": 34.0
    },
    "red-walk1": {
      "x": -6.231,
      "y": -17.0,
      "width": 19.415,
      "height": 34.0
    },
    "red-walk2": {
      "x": -6.277,
      "y": -17.0,
      "width": 19.415,
      "height": 34.0
    },
    "red-ready": {
      "x": -7.903,
      "y": -13.47,
      "width": 21.18,
      "height": 30.47
    },
    "red-prone": {
      "x": -16.31,
      "y": 5.109,
      "width": 37.066,
      "height": 11.891
    },
    "red-injured": {
      "x": -10.876,
      "y": -1.579,
      "width": 23.41,
      "height": 18.579
    },
    "red-stretcher": {
      "x": -16.032,
      "y": 7.71,
      "width": 35.393,
      "height": 9.29
    },
    "red-dead": {
      "x": -14.87,
      "y": 7.71,
      "width": 34.836,
      "height": 9.29
    },
    "blue-gunner": {
      "x": -8.601,
      "y": -13,
      "width": 17.101,
      "height": 30
    },
    "red-gunner": {
      "x": -5.701,
      "y": -13,
      "width": 14.201,
      "height": 30
    }
  };
  TRENCH_PATHS = ['M65 0L73 35 62 70 72 105 60 140 72 175 61 210 72 245 60 280 72 315 61 350 72 385 60 420 72 455 64 490 68 520', 'M205 0L216 35 201 70 216 105 203 140 216 175 201 210 216 245 201 280 216 315 201 350 216 385 201 420 216 455 207 490 210 520', 'M325 0L336 35 321 70 336 105 321 140 336 175 321 210 336 245 321 280 336 315 321 350 336 385 321 420 336 455 327 490 330 520', 'M675 0L664 35 679 70 664 105 679 140 664 175 679 210 664 245 679 280 664 315 679 350 664 385 679 420 664 455 673 490 670 520', 'M795 0L784 35 799 70 784 105 797 140 784 175 799 210 784 245 799 280 784 315 799 350 784 385 799 420 784 455 793 490 790 520', 'M935 0L924 35 937 70 927 105 939 140 927 175 938 210 927 245 939 280 927 315 938 350 927 385 938 420 927 455 936 490 932 520'];
  TB_DEF = `<g id="tb"><rect x="-3.7" y="-2.4" width="7.4" height="4.8" rx="1.9" fill="#2b2119" transform="translate(.6 .8)" opacity=".7"/><rect x="-3.7" y="-2.4" width="7.4" height="4.8" rx="1.9" fill="currentColor" stroke="#3d3024" stroke-width=".7"/><path d="M-2.4 -1.25H2.3" stroke="#e0cca0" stroke-opacity=".5" stroke-width=".8" stroke-linecap="round"/><path d="M-2.6 1.4H2.5" stroke="#4d3d2b" stroke-opacity=".55" stroke-width=".8" stroke-linecap="round"/><path d="M-3.1 -1.6V1.6" stroke="#4d3d2b" stroke-opacity=".5" stroke-width=".6"/></g>`;
}

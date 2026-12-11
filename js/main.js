import { Game } from "./game.js";
import { Input } from "./input.js";

const DEFAULT_CONFIG = {
  title: "Mud and Wire",
  version: "0.1.0",
  display: {
    width: 960,
    height: 540,
    backgroundColor: "#161412",
  },
  simulation: {
    maxDeltaSeconds: 0.05,
  },
};

async function loadConfig() {
  try {
    const response = await fetch("./data/config.json");
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    return await response.json();
  } catch {
    return DEFAULT_CONFIG;
  }
}

async function bootstrap() {
  const canvas = document.getElementById("game-canvas");
  const ctx = canvas.getContext("2d");
  const statusEl = document.getElementById("hud-status");

  const config = await loadConfig();
  canvas.width = config.display.width;
  canvas.height = config.display.height;
  document.title = config.title;

  const input = new Input(canvas);
  const game = new Game(config);

  const maxDt = config.simulation.maxDeltaSeconds;
  let lastTime = performance.now();

  document.addEventListener("visibilitychange", () => {
    if (document.hidden) {
      game.paused = true;
    } else {
      lastTime = performance.now();
    }
  });

  function frame(now) {
    const dt = Math.min((now - lastTime) / 1000, maxDt);
    lastTime = now;

    game.update(dt, input);
    game.render(ctx);
    input.endFrame();

    if (statusEl) {
      statusEl.textContent = game.paused
        ? "Paused · Press P or Esc to resume"
        : "WASD / Arrows to move · P to pause";
    }

    requestAnimationFrame(frame);
  }

  requestAnimationFrame(frame);
}

bootstrap();

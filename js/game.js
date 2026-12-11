export class Game {
  constructor(config) {
    this.width = config.display.width;
    this.height = config.display.height;
    this.backgroundColor = config.display.backgroundColor;
    this.paused = false;

    // Starter placeholder entity — replace with your actual game world/state
    this.player = {
      x: this.width / 2,
      y: this.height / 2,
      radius: 14,
      speed: 240,
    };
  }

  update(dt, input) {
    if (input.wasPressed("KeyP") || input.wasPressed("Escape")) {
      this.paused = !this.paused;
    }

    if (this.paused) return;

    let moveX = 0;
    let moveY = 0;

    if (input.isDown("KeyW") || input.isDown("ArrowUp")) moveY -= 1;
    if (input.isDown("KeyS") || input.isDown("ArrowDown")) moveY += 1;
    if (input.isDown("KeyA") || input.isDown("ArrowLeft")) moveX -= 1;
    if (input.isDown("KeyD") || input.isDown("ArrowRight")) moveX += 1;

    if (moveX !== 0 || moveY !== 0) {
      const len = Math.hypot(moveX, moveY);
      this.player.x += (moveX / len) * this.player.speed * dt;
      this.player.y += (moveY / len) * this.player.speed * dt;
    }

    const r = this.player.radius;
    this.player.x = Math.max(r, Math.min(this.width - r, this.player.x));
    this.player.y = Math.max(r, Math.min(this.height - r, this.player.y));
  }

  render(ctx) {
    // Background
    ctx.fillStyle = this.backgroundColor;
    ctx.fillRect(0, 0, this.width, this.height);

    // Subtle reference grid
    ctx.strokeStyle = "rgba(255, 255, 255, 0.04)";
    ctx.lineWidth = 1;
    const gridSize = 48;
    for (let x = 0; x <= this.width; x += gridSize) {
      ctx.beginPath();
      ctx.moveTo(x, 0);
      ctx.lineTo(x, this.height);
      ctx.stroke();
    }
    for (let y = 0; y <= this.height; y += gridSize) {
      ctx.beginPath();
      ctx.moveTo(0, y);
      ctx.lineTo(this.width, y);
      ctx.stroke();
    }

    // Starter player marker
    ctx.fillStyle = "#c88a4b";
    ctx.beginPath();
    ctx.arc(this.player.x, this.player.y, this.player.radius, 0, Math.PI * 2);
    ctx.fill();

    if (this.paused) {
      ctx.fillStyle = "rgba(0, 0, 0, 0.55)";
      ctx.fillRect(0, 0, this.width, this.height);
      ctx.fillStyle = "#e9e2d8";
      ctx.font = "600 28px system-ui, sans-serif";
      ctx.textAlign = "center";
      ctx.textBaseline = "middle";
      ctx.fillText("PAUSED", this.width / 2, this.height / 2);
    }
  }
}

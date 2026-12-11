export class Input {
  constructor(targetElement) {
    this.keys = new Set();
    this.justPressed = new Set();
    this.pointer = { x: 0, y: 0, down: false };
    this._target = targetElement;

    this._onKeyDown = (event) => {
      if (!this.keys.has(event.code)) {
        this.justPressed.add(event.code);
      }
      this.keys.add(event.code);

      if (["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Space"].includes(event.code)) {
        event.preventDefault();
      }
    };

    this._onKeyUp = (event) => {
      this.keys.delete(event.code);
    };

    this._onBlur = () => {
      this.keys.clear();
      this.justPressed.clear();
      this.pointer.down = false;
    };

    this._onPointerMove = (event) => {
      const rect = this._target.getBoundingClientRect();
      if (rect.width === 0 || rect.height === 0) return;
      this.pointer.x = ((event.clientX - rect.left) / rect.width) * this._target.width;
      this.pointer.y = ((event.clientY - rect.top) / rect.height) * this._target.height;
    };

    this._onPointerDown = (event) => {
      this._onPointerMove(event);
      this.pointer.down = true;
    };

    this._onPointerUp = () => {
      this.pointer.down = false;
    };

    window.addEventListener("keydown", this._onKeyDown);
    window.addEventListener("keyup", this._onKeyUp);
    window.addEventListener("blur", this._onBlur);
    this._target.addEventListener("pointermove", this._onPointerMove);
    this._target.addEventListener("pointerdown", this._onPointerDown);
    window.addEventListener("pointerup", this._onPointerUp);
  }

  isDown(code) {
    return this.keys.has(code);
  }

  wasPressed(code) {
    return this.justPressed.has(code);
  }

  endFrame() {
    this.justPressed.clear();
  }

  destroy() {
    window.removeEventListener("keydown", this._onKeyDown);
    window.removeEventListener("keyup", this._onKeyUp);
    window.removeEventListener("blur", this._onBlur);
    this._target.removeEventListener("pointermove", this._onPointerMove);
    this._target.removeEventListener("pointerdown", this._onPointerDown);
    window.removeEventListener("pointerup", this._onPointerUp);
  }
}

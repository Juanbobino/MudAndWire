# Mud and Wire — Game Design Document

> Keep design, rules, and data independent from the current HTML/JS implementation so the project can migrate to another language or engine cleanly if needed.

## Overview
- **Title:** Mud and Wire
- **Genre:** _TBD_
- **Target Platform:** Web (HTML5 Canvas) — subject to change
- **Core Hook:** _One-sentence summary of what makes the game fun._

## Core Gameplay Loop
1. _Step 1_
2. _Step 2_
3. _Step 3_

## Controls
- **Move:** `WASD` / Arrow keys
- **Action:** `Space` / Left Click
- **Pause:** `P` or `Escape`

## Art & Audio Direction
- Store visual assets in `assets/images/`
- Store sound effects and music in `assets/audio/`
- Store fonts in `assets/fonts/`

## Technical Notes
- **Current stack:** Vanilla HTML5, CSS3, ES Modules JavaScript (zero build step)
- **Data-driven config:** Shared settings live in `data/config.json`
- **Portability:** Keep core simulation state and rules separated from rendering and input (`js/game.js` vs `js/input.js` / `js/main.js`) so logic can be ported to TypeScript, Rust/WASM, Godot, or another engine later.

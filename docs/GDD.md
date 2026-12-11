# Mud & Wire — Game Design Document

> Keep design, rules, and data independent from the current HTML/JS implementation so the project can migrate to another language or engine cleanly if needed.

## Overview
- **Title:** Mud & Wire
- **Genre:** _TBD_
- **Target Platform:** Web browser (HTML5, SVG, and WebGL)
- **Core Hook:** _One-sentence summary of what makes the game fun._

## Core Gameplay Loop
1. _Step 1_
2. _Step 2_
3. _Step 3_

## Controls
See the default controls table in the [README](../README.md#default-controls). Every key can be rebound in-game under **Settings → Controls**.

## Art & Audio Direction
- Images and audio live in `src/media/` and are embedded into the built game.
- Each media file's SHA-256 hash is recorded in `src/project.json`.

## Technical Notes
- **Stack:** Vanilla HTML, CSS, and ES module JavaScript, bundled into one self-contained `index.html` by `tools/build.mjs`. No runtime dependencies.
- **Architecture:** See [ARCHITECTURE.md](ARCHITECTURE.md).

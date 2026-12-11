# MudAndWire
Mud and Wire lol

An HTML5 video game prototype structured so assets, design docs, and data remain decoupled from the web runtime if the project later migrates to another language or engine.

## Project Structure

```text
MudAndWire/
├── index.html          # Game entry point
├── css/
│   └── style.css       # Viewport, canvas, and HUD styling
├── js/
│   ├── main.js         # Bootstrap and requestAnimationFrame game loop
│   ├── game.js         # Core game state, update(dt), and render(ctx)
│   └── input.js        # Keyboard and pointer input handling
├── data/
│   └── config.json     # Language-agnostic game configuration
├── assets/
│   ├── images/         # Sprites, tiles, UI art
│   ├── audio/          # Sound effects and music
│   └── fonts/          # Custom fonts
├── docs/
│   └── GDD.md          # Game design document template
├── .gitignore
├── .gitattributes
└── .editorconfig
```

## Running Locally

Because `js/main.js` uses ES modules and loads `data/config.json`, serve the project over HTTP rather than opening `index.html` directly via `file://`:

```bash
python3 -m http.server 8000
```

Then open `http://localhost:8000` in your browser.

## Hosting on GitHub Pages

All asset and script paths are relative, so the repo can be deployed directly from the `main` branch root under **Settings → Pages** on GitHub.

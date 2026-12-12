# Mud & Wire

A browser game of trench command. You lead a company holding a line: dig and repair trenches, place wire and machine guns, rotate tired men, send raids and patrols, and keep the company supplied through a campaign calendar.

The playable game is a single self-contained HTML file. Its images and audio are embedded, so it runs offline with no install. Fonts load from Google Fonts when online and fall back to system fonts otherwise.

## Play

Open [`index.html`](index.html) in a desktop browser. Chrome is the tested browser.

Choose a 2D or 2.5D battlefield on the start screen or in the pause menu. Switching views keeps the same battle.

### Default controls

| Action | Key |
| --- | --- |
| Company Journal | `Tab` |
| Company calendar | `C` |
| Trench works | `R` |
| Game speed | `T` |
| Troop deployment | `D` |
| Campaign dispatches | `O` |
| Fire a Very light | `F` |
| Pause / resume | `P` |
| Raid: go to ground / resume | `Space` |
| Close menu / clear selection | `Esc` |
| Select several soldiers (hold) | `Shift` |
| Settings | `F10` |

Every key can be rebound under **Settings → Controls**. Preferences are saved in the browser.

## Repository layout

```text
MudAndWire/
├── index.html          # Built game (generated; do not edit by hand)
├── package.json        # Build and verification scripts
├── src/
│   ├── *.js            # Game source, one ES module per feature
│   ├── page.html       # HTML shell with style and bundle placeholders
│   ├── styles/         # Stylesheets, numbered in cascade order
│   ├── media/          # Images and audio embedded at build time
│   ├── composition.js  # Order in which systems are installed
│   ├── contracts.js    # Startup checks that required systems are connected
│   └── project.json    # Module list, stylesheet order, and media hashes
├── tools/
│   ├── build.mjs       # Bundles src/ into index.html
│   └── verify*.mjs     # Browser checks (need Playwright)
├── godot/              # Godot 4 / GDScript port, in progress (see godot/README.md)
└── docs/
    ├── ARCHITECTURE.md # How the source and build fit together
    └── GDD.md          # Game design document
```

## Development

`index.html` is generated from `src/`. Edit the sources and rebuild. Never edit `index.html` directly: the next build overwrites it.

You need [Node.js](https://nodejs.org/) 20 or newer. The build has no dependencies to install.

```bash
npm run build
```

The build checks every module import and export, embeds the media, keeps the stylesheet order, and replaces `index.html` in one step. It also writes `.build/build-report.json`, which maps lines in the bundle back to source files.

To check the sources without replacing the game:

```bash
npm run check
```

Commit the rebuilt `index.html` together with the source change that produced it, so the playable game always matches the source.

### Adding or changing files

- **New source module:** add it to `src/project.json`, then call its installer from `src/composition.js`. The builder accepts only named relative imports and declaration exports. Unsupported module syntax stops the build.
- **Replacing media:** each file in `src/media/` has a SHA-256 hash in `src/project.json`. After deliberately replacing a file, update its hash there. The build refuses media whose hash does not match.

### Verification

The browser checks need [Playwright](https://playwright.dev/) and Chrome. The game and the build do not.

```bash
npm install --no-save playwright
```

```bash
npm run verify
```

`npm run verify:vision` and `npm run verify:camera` cover soldier sight and the 2.5D camera. If Chrome is not at its default macOS location, set `MW_CHROME` to the browser executable. Screenshots are saved to `.build/`.

## Godot port

A port to Godot 4 and GDScript is under way in [`godot/`](godot/README.md). It reuses the game's art and rules and renders the battlefield as real 3D trenches. The browser game above remains the complete version until the port catches up; see the port's README for what works so far and how to run it.

## Publishing with GitHub Pages

All paths are relative and the game is one file, so the repository can be served as is. Under **Settings → Pages**, deploy from the `main` branch, root folder.

## License

[Apache License 2.0](LICENSE)

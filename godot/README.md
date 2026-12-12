# Mud & Wire — Godot port

A port of the HTML5 game to [Godot 4](https://godotengine.org/) and GDScript. The browser game in the repository root is unchanged and stays the complete, playable version until this port catches up.

## Run it

Install Godot 4.7 or newer (on macOS: `brew install --cask godot`), then from the repository root:

```bash
godot --path godot
```

Or open `godot/project.godot` in the Godot editor and press **Run**.

### Controls so far

| Action | Input |
| --- | --- |
| Select a soldier | Left-click (Shift-click to add or remove) |
| Select several | Left-drag a box |
| Select a line's riflemen | Click a friendly flag |
| Send the selection to a neighbouring line | Right-click that line, or use the buttons in the selection panel |
| Clear selection | `Esc` |
| Pause / resume | `P` |
| Game speed | `T`, or the ×1–×8 buttons |
| Switch 2D / 2.5D | `V`, or the View button |
| Zoom / pan | Mouse wheel / middle-drag |

## Tests

```bash
godot --headless --path godot res://tests/test_runner.tscn
```

The checks compare the ported rules with the original JavaScript: trench geometry, the starting company, billets, movement routes (to the same lengths and connection choice), arrival, and trench capacity. The command exits with code 1 if any check fails.

For visual checks, the game can start a battle, save a screenshot and quit:

```bash
godot --path godot -- --capture=/tmp/shot.png --view=angled --select=1 --move=2
```

## How it is organised

| Location | Responsibility |
| --- | --- |
| `scripts/autoload/config.gd` | Fixed data from `src/configuration.js` and `src/sprite-definitions.js`: trench paths, difficulty levels, works, sprite frames |
| `scripts/autoload/game.gd` | Game state `G` and rules. Keys keep their original names so the remaining systems and the save format port directly |
| `scripts/battlefield/terrain.gd` | Height-field ground with the trenches dug in: duckboard floor, earth walls, parapets, shell holes |
| `scripts/battlefield/soldier_view.gd` | Soldier sprites from the original sheets, shadow and selection ring |
| `scripts/battlefield/trench_flag.gd` | Ownership flags with a wind-driven cloth shader |
| `scripts/battlefield/camera_rig.gd` | Orthographic camera: top-down (2D) and the original 2.5D angle (10° turn, 52° elevation) |
| `scripts/battlefield/battlefield.gd` | Scene assembly, lighting by time of day, selection and orders |
| `scripts/ui/` | Start screen, battle interface, shared theme |
| `tests/` | Headless rule checks |

Both views render one 3D scene, so switching keeps the same battle, as in the original. Map coordinates match the original game's units; `TrenchTerrain.S` converts them to world units.

## Port status

The original is about 20,000 lines across 54 modules in `src/`. The port proceeds in phases; each phase is playable and tested before the next.

| Phase | Systems (original modules) | Status |
| --- | --- | --- |
| 1. Foundation | Configuration, initial state, billets, movement and routes, time of day, selection, move orders, 2D and 2.5D views (`configuration`, `initial-state`, `movement-and-work`, parts of `simulation`, `selection-orders`, `battlefield-camera`) | **Done** |
| 2. Combat | Rifle fire, soldier sight, machine guns, wire, grenades, enemy assaults and AI, wounds and casualties (`simulation`, `soldier-vision`, `emplacements-and-wire`, `grenades`, `assaults`, `enemy-actions`, `casualties-and-rotation`) | Next |
| 3. Battlefield art and sound | Wire, crates, rear camp, hospital, field gun, lanterns, weather, flares, shells and gas, idle animations, audio (`terrain-art`, `trench-and-map-rendering`, `ordnance-effects`, `artillery-and-gas`, `atmosphere-and-audio`, `night-watch`) | |
| 4. Command | Trench works, supplies and calendar, deployment, rest and dugouts, rotations, hospital runs, support requests (`orders`, `supplies-and-calendar`, `deployment`, `rest-and-dugouts`, `rotations-and-surplus`, `routes-and-hospital`, `support-negotiations`) | |
| 5. Intelligence and raids | Raids, patrols, reconnaissance, reports (`friendly-raids`, `patrol-integration`, `captain-intelligence`, `recon-reports`, `planned-recon`) | |
| 6. Campaign | Scripted campaign, saves, company events, journal, field book, service records, closing report, tutorial, settings and accessibility (`scripted-campaign-and-saves`, `company-events`, `company-journal`, `field-book`, `journal-guides`, `service-record-and-closing`, `tutorial`, `settings`) | |

### Known gaps in phase 1

- No combat, enemy activity, supplies or campaign events yet: the battle runs its clock and movement only.
- Audio is not imported yet. The original recordings are AAC (`.m4a`), which Godot does not load; they need converting to Ogg Vorbis in phase 3.
- The original's fonts (Special Elite, Old Standard TT, Cutive Mono) are not bundled; the interface uses Godot's default font.
- Web export is not set up yet. GDScript keeps browser export available.

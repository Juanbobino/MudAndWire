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
| Assault the enemy line | Select front-line riflemen, then **Over the top** in the selection panel |
| Turn an assault back | **Sound the recall** (top right, while the wave is less than 84% across) |
| Field guns | Click the guns in the rear, or `G`; choose **High explosive**, **Smoke** or **Gas**, then click the target (right-click or `Esc` cancels) |
| Very light (at night) | **Fire a Very light**, or `F` |
| Officers' tent: stores and deliveries, trench works, posture, rotations, wounded, battalion talks | **Officers' tent**, `C`, or click the tent (click the aid post for the company page) |
| Rebuild a parapet, dig out a route, rest, send a stretcher party, call men back to duty | Select men in one line, then the buttons in the selection panel |
| Night raid: scout their line, cut their wire, bomb the machine gun | At night, select 2–4 fit riflemen in the front line, then **Raid: …** in the selection panel |
| Keep the raiders flat under a flare | Hold `Space`, or hold **Hold to stay down** in the raid bar; **Abort raid** brings them home |
| Night reconnaissance patrol | Select one fit soldier, then **Send on recon**, or the **Intelligence** page of the officers' tent |
| Sound on / off | `M` |
| Clear selection | `Esc` |
| Pause / resume | `P` |
| Game speed | `T`, or the ×1–×8 buttons |
| Switch 2D / 2.5D | `V`, or the View button |
| Zoom / pan | Mouse wheel / middle-drag |

## Tests

```bash
godot --headless --path godot res://tests/test_runner.tscn
```

The checks compare the ported rules with the original JavaScript: trench geometry, the starting company, billets, movement routes (to the same lengths and connection choice), arrival and trench capacity, soldier sight, fighting weight, crossing time, guns and wire, casualties, trench capture, full friendly and enemy assaults played through to the end, artillery scatter and shell classification, the field gun, trench, route, smoke and gas hits, craters, the battery wagon, weather, Very lights, the sound synthesis, the campaign calendar, rations and hunger, deliveries and replacements, trench works and route repairs, rest in the dugouts, hospital runs, rotations, battalion talks, deployment postures, stretcher parties, night raids (grounding, every task, discovery, abort and daybreak), enemy raids and the night watch, reconnaissance patrols, intelligence reports and the artillery bonus they give, and a 40-minute soak with the enemy active. The command exits with code 1 if any check fails.

For visual checks, the game can start a battle, save a screenshot and quit:

```bash
godot --path godot -- --capture=/tmp/shot.png --view=angled --select=1 --move=2
```

`--attack` orders the front line over the top at noon, `--enemy-attack=SECONDS` sets the enemy's assault timer, and `--when-firing` waits for bullets in the air before saving. `--hour=H` sets the time of day, `--rain` starts heavy rain, `--flare` fires a Very light, `--guns` opens the field-gun panel, `--shell=he|smoke|gas` fires the field gun at the enemy front line, `--when-shelling` waits for a shell in the air, `--at-burst` for it to land and `--burst-delay=SECONDS` a little longer. `--duties` stages a working party, a sleeper, wounded on their way to the aid post, a route repair and a stores party, and `--command=stores|works|company|intel|battalion` opens that page of the officers' tent. `--raid=scout|wire|mg` sends three front-line men on a night raid (`--grounded` holds them flat), and `--enemy-raid=wire|bomb|snatch` sends an enemy raid that our sentries spot.

## How it is organised

| Location | Responsibility |
| --- | --- |
| `scripts/autoload/config.gd` | Fixed data from `src/configuration.js` and `src/sprite-definitions.js`: trench paths, difficulty levels, works, sprite frames |
| `scripts/autoload/game.gd` | Game state `G`, the tick, movement and positions. Keys keep their original names so the remaining systems and the save format port directly |
| `scripts/rules/vision.gd` | Soldier sight and cover (`soldier-vision.js`): trench banks, smoke, night and fog, detection |
| `scripts/rules/combat.gd` | Rifles, machine guns, wire, grenades, casualties, assaults, trench fights, captures and the enemy's attack timer |
| `scripts/rules/duties.gd` | Working parties and trench works, route repairs, rest in the dugouts, rotations, hospital runs, stretcher parties, each man's fatigue and morale |
| `scripts/rules/raids.gd` | Night raids and the raid book, enemy raids and the night watch, the captain's intelligence reports and weather outlook, reconnaissance patrols |
| `scripts/rules/command.gd` | Rations and hunger, the campaign calendar and morning report, deliveries and replacements, support talks with battalion, deployment postures, surplus men, stand-to and dawn mist |
| `scripts/rules/artillery.gd` | Shells and their scatter, impacts on trenches, routes, wire and guns, craters, smoke and gas, the field gun and battery wagon, enemy bombardment and gas, Very lights, weather |
| `scripts/autoload/sound.gd` | Battle sound: the original recordings plus the original's synthesised noises and tones, ambient beds, panning |
| `scripts/battlefield/terrain.gd` | Height-field ground with the trenches dug in: duckboard floor, earth walls, parapets, shell holes |
| `scripts/battlefield/soldier_view.gd` | Soldier sprites from the original sheets, shadow and selection ring |
| `scripts/battlefield/trench_flag.gd` | Ownership flags with a wind-driven cloth shader |
| `scripts/battlefield/camera_rig.gd` | Orthographic camera: top-down (2D) and the original 2.5D angle (10° turn, 52° elevation) |
| `scripts/battlefield/combat_effects.gd` | Tracers, muzzle flashes, impact dust, grenades, the fallen and barbed wire |
| `scripts/battlefield/ordnance_effects.gd` | Shells in flight, gun flashes, shell bursts, craters, smoke and gas clouds, Very lights, trench lamps at night |
| `scripts/battlefield/rear_area.gd` | Officers' tent, field guns and crews, aid post, rifle-ammunition crates |
| `scripts/battlefield/atmosphere_overlay.gd` | Rain and overcast light, distant shellbursts, shells overhead, the spotter plane; schedules the ambient sounds |
| `scripts/battlefield/battlefield.gd` | Scene assembly, lighting by time of day, hiding unseen enemies, selection and orders |
| `scripts/ui/` | Start screen, battle interface, the officers' tent (`command_panel.gd`), shared theme |
| `assets/audio/` | The original recordings, converted from AAC to WAV (mono, 22 kHz) because Godot does not read AAC |
| `tests/` | Headless rule checks |

Both views render one 3D scene, so switching keeps the same battle, as in the original. Map coordinates match the original game's units; `TrenchTerrain.S` converts them to world units.

## Port status

The original is about 20,000 lines across 54 modules in `src/`. The port proceeds in phases; each phase is playable and tested before the next.

| Phase | Systems (original modules) | Status |
| --- | --- | --- |
| 1. Foundation | Configuration, initial state, billets, movement and routes, time of day, selection, move orders, 2D and 2.5D views (`configuration`, `initial-state`, `movement-and-work`, parts of `simulation`, `selection-orders`, `battlefield-camera`) | **Done** |
| 2. Combat | Rifle fire, soldier sight, machine guns, wire, grenades, enemy assaults and AI, wounds and casualties (`simulation`, `soldier-vision`, `emplacements-and-wire`, `grenades`, `assaults`, `enemy-actions`, `casualties-and-rotation`) | **Done** |
| 3. Battlefield art and sound | Wire, crates, rear camp, hospital, field gun, lanterns, weather, flares, shells and gas, audio (`terrain-art`, `trench-and-map-rendering`, `ordnance-effects`, `artillery-and-gas`, `atmosphere-and-audio`, `night-watch`) | **Done** |
| 4. Command | Trench works, supplies and calendar, deployment, rest and dugouts, rotations, hospital runs, support requests (`orders`, `supplies-and-calendar`, `deployment`, `rest-and-dugouts`, `rotations-and-surplus`, `routes-and-hospital`, `support-negotiations`) | **Done** |
| 5. Intelligence and raids | Raids, patrols, reconnaissance, reports (`friendly-raids`, `patrol-integration`, `captain-intelligence`, `recon-reports`, `planned-recon`, enemy raids in `enemy-actions` and `night-watch`) | **Done** |
| 6. Campaign | Scripted campaign, saves, company events, journal, field book, service records, closing report, tutorial, settings and accessibility (`scripted-campaign-and-saves`, `company-events`, `company-journal`, `field-book`, `journal-guides`, `service-record-and-closing`, `tutorial`, `settings`) | Next |

### Known gaps

- A planned reconnaissance patrol leaves from where the scout stands; the original first relieves a front-line scout with a fresh man from the support line so the billet stays manned.
- The thrown grenade of a raid is shown by its burst only, not its flight. Battalion's ordered patrols come with the battalion orders in phase 6, and intelligence about wider enemy operations comes with company events in phase 6.
- Broken communication trenches are not drawn yet, and neither are the communication trenches behind the reserve line, although parties and wounded walk along them.
- A hospital party whose route collapses waits where it stands until the route is repaired; the original walks back to the last junction and tries the other route.
- Orders given to sleeping men are not queued until they wake: select them and use **Back to duty** first. Working parties wake sleepers when they are short of men.
- Deployment offers the three postures; the original's custom shares per trench are not ported. Surplus men join the line as billets open or go to the depot for stores; committing them to a full assault belongs to the scripted campaign (phase 6).
- Weekly objectives, Monday briefings and the ration ledger belong to the campaign and journal in phase 6.
- Soldiers do not yet have idle animations, and the company radio song belongs to company remarks in phase 6.
- The central sap counts as built once the captured enemy front line is 75% consolidated; the original measures the sap's own digging.
- The original's fonts (Special Elite, Old Standard TT, Cutive Mono) are not bundled; the interface uses Godot's default font.
- Web export is not set up yet. GDScript keeps browser export available.

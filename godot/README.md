# Mud & Wire — Godot port

A port of the HTML5 game to [Godot 4](https://godotengine.org/) and GDScript. The browser game in the repository root is unchanged and stays the complete, playable version until this port catches up.

## Run it

Install Godot 4.7 or newer (on macOS: `brew install --cask godot`), then from the repository root:

```bash
godot --path godot
```

Or open `godot/project.godot` in the Godot editor and press **Run**.

### Play in a browser

The port exports to the web (HTML5 and WebAssembly, single-threaded, so any static web server can host it without special headers). With Godot's export templates installed (in the editor: **Editor › Manage Export Templates › Download and Install**):

```bash
godot/tools/export_web.sh --serve
```

This writes `build/web/` and serves it on <http://localhost:8060>. Without `--serve` it only exports. The export preset is `Web` in `godot/export_presets.cfg`; the tests are left out of it.

The **Godot web build** workflow (`.github/workflows/godot-web.yml`) runs the rule checks, builds the web version on every push to `main` that touches `godot/`, attaches the build as the `mud-and-wire-web` artifact, and deploys it to GitHub Pages (set **Settings → Pages → Source** to **GitHub Actions**). If a check fails, nothing is deployed and the online game stays at the last good build; the failed check is named on the run's page. A failed test is run once more first (`--retry`), since battles turn on chance.

### Controls

| Action | Input |
| --- | --- |
| Select a soldier | Left-click (hold `Shift` to add or remove) |
| Select several | Hold `Shift` and drag a box, or `Shift`-click |
| Select a line's riflemen | Click a friendly flag |
| Orders for the selection | The orders panel at the foot of the screen: **Move**, **Assault**, **Rotate** and **More** |
| Send the selection to a neighbouring line | Right-click that line, or **Move** and a destination |
| Assault the enemy line | Select front-line riflemen, then **Assault** and **Order assault**; **More** › **Recall assault** turns the wave back early |
| Repairs, rest, stretcher parties, night raids, reconnaissance, trench works | Select men, then **More** |
| Field guns | Click the cannons in the rear; choose **Shell**, **Gas** or **Smoke**, then click the target (right-click, **Cancel** or `Esc` cancels) |
| Officers' tent: reports, battalion support, reconnaissance, deployment, calendar | Click the tent in the rear |
| Hospital: the wounded and gas masks | Click the aid post |
| Very light (at night) | `F`, or **Very light** in the orders panel with front-line men selected |
| Keep the raiders flat under a flare | Hold `Space`, or **Go to ground** in the raid bar; **Abort** brings them home |
| Company journal: the captain's overview, the day so far, word from outside, the post and the roll of honour; the morale and rations guides with the daily ration ledger | `Tab`, the journal label bottom left |
| Company Command: calendar and orders for the turn / trench works / troop deployment (reconnaissance in the same window) | `C` / `R` / `D` |
| Campaign dispatches (scripted campaign) | `O` |
| Game speed | The clock's controls top right: pause, play, fast. Rest the pointer on fast to set how fast (×2–×8); `T` switches it on and off |
| Pause / resume | `P`, or the controls top right |
| Settings: sound, background effects, colour accessibility, key bindings | **Settings** on the start screen or in the `Esc` menu, or `F10` |
| Close what is open, then clear the selection, then open the game menu (settings, save, load, main menu) | `Esc` |
| Back to the main menu, with or without saving | `Esc`, then **Main menu** |
| Move the view / look closer | Drag the ground (or the arrow keys, or two fingers on a trackpad) / mouse wheel or pinch |

**Sandbox** (a game mode on the start screen) is for trying things out: `F9` opens a panel with a button for everything that can happen, from the hour and the weather to trench fights, floods and mutinies. The buttons are listed in `scripts/rules/sandbox.gd` (`Sandbox.ACTIONS`); a new mechanic should get one. The story dispatches belong to the scripted campaign. It can be fought on any battlefield (**Battlefield** on the start screen); the other modes are fought on the Somme sector.

Each battle opens with the **Orders of the Week**, the battalion's dispatch for the week; acknowledge it to take command.

The keys are the original's. Every key above except `Esc` and `Shift` can be rebound in Settings. Settings are kept in `user://settings.cfg` and the one saved game in `user://mud-and-wire.save` (Godot's user data folder). **Play Tutorial** on the start screen is a practice battle in eight short lessons, each finished by doing it; what to click next glows. In a real game new things (gas, wounded, prisoners, a Battalion order…) are explained in a short note the first time they happen; Settings turns the notes off or shows them again. The battlefield clock is held while the journal is open.

## Tests

```bash
godot --headless --path godot res://tests/test_runner.tscn
```

The checks compare the ported rules with the original JavaScript: trench geometry, the starting company, billets, movement routes (to the same lengths and connection choice), arrival and trench capacity, soldier sight, fighting weight, crossing time, guns and wire, casualties, trench capture, full friendly and enemy assaults played through to the end, artillery scatter and shell classification, the field gun, trench, route, smoke and gas hits, craters, the battery wagon, weather, Very lights, the sound synthesis, the campaign calendar, rations and hunger, deliveries and replacements, trench works and route repairs, rest in the dugouts, hospital runs, rotations, battalion talks, deployment postures, stretcher parties, night raids (grounding, every task, discovery, abort and daybreak), enemy raids and the night watch, reconnaissance patrols, intelligence reports and the artillery bonus they give, the daily ration ledger and the guide pages, men smoking and walking in a quiet trench, the men's remarks, the wireless and the radio song, weekly orders and their rewards, battalion dispatches, the post and news, the scripted tour (reviews, the enemy push, the daily assault orders of the offensive, rats, the rain week and the flooded route, relief on 1 July), company conversations, the closing report, save and load, key bindings and colour modes, and a 40-minute soak with the enemy active. The command exits with code 1 if any check fails.

For visual checks, the game can start a battle, save a screenshot and quit:

```bash
godot --path godot -- --capture=/tmp/shot.png --select=1 --move=2
```

`--attack` orders the front line over the top at noon, `--series=N` also saves N frames a quarter second apart (NAME_0.png …), `--dugouts` digs dugouts in the first three lines, `--walk-strip=PATH` saves one stride of every walking gait for both sides, `--cover-strip=PATH` saves the dive and the crouch for both sides, `--climb-strip=PATH` saves the ladder-climbing frames for both sides, `--captured` hands the enemy front line to us (to see a turned-round trench), `--lost` hands our front line to the enemy, `--pace=rush|steady|cautious` sets the pace of `--attack`, `--pinned` holds the front line's heads down, `--veterans` makes two front-line men veterans, `--dispatch` opens the evening dispatch, `--tour` starts the first-day tour, `--melee` (with `--attack`) carries the assault straight into the enemy trench, `--aim=he|smoke|gas` holds the field gun's aiming mark, `--mutiny` breaks four front-line men and one in support and has them act at once, `--zoom=Z,X,Y` zooms the camera to Z on map point (X, Y), `--upgrades=N` sets every trench to upgrade level N, `--series-gap=S` spaces `--series` frames S seconds apart (`--series-after=S` waits S seconds before the first), `--enemy-attack=SECONDS` sets the enemy's assault timer, and `--when-firing` waits for bullets in the air before saving. `--hour=H` sets the time of day, `--rain` starts heavy rain, `--storm` a thunderstorm with a lightning stroke three seconds in, `--quiet` sets support-line men to a brew and a doze and front-line sentries on the periscope (one sniped at), `--wildlife` blows a hard gust and puts a flock and a far dogfight overhead, `--flare` fires a Very light, `--guns` opens the field-gun panel, `--shell=he|smoke|gas` fires the field gun at the enemy front line, `--when-shelling` waits for a shell in the air, `--at-burst` for it to land and `--burst-delay=SECONDS` a little longer. `--duties` stages a working party, a sleeper, wounded on their way to the aid post, a route repair and a stores party, and `--command=stores|works|company|intel|battalion` opens that page of Company Command. `--raid=scout|wire|mg` sends three front-line men on a night raid (`--grounded` holds them flat), and `--enemy-raid=wire|bomb|snatch` sends an enemy raid that our sentries spot. `--scripted` starts the scripted campaign, `--day=N` runs the campaign on to day N with a battalion order and rats in the stores, `--journal=journal|guides|dispatches` opens the journal, `--scene` opens a soldier's conversation, `--closing=article|memorial|record` ends the command and shows that page of the closing report, `--settings` opens the settings and `--training` starts field training. `--guide=morale|rations` picks the guide shown by `--journal=guides`, `--smoke` lights cigarettes in the support line and `--remark` picks out a front-line soldier so he answers. `--lesson=N` jumps field training to lesson N (from 0), `--object=mg:T:I` opens machine gun I of trench T, `--sight` shows the selected men's watch sight (with `--select=T --tab=more`), `--tired` tires three front-line men and `--attention` marks them from the journal, `--digging` sets two men to rebuild a parapet, `--rats` starts a rat infestation and `--work-strip=PATH` saves the dig and hammer strokes for both sides. `--idle` sits two support-line men down to cards and sets another looking about, `--wounded` lays wounded and fallen men out in no man's land, `--hover=X,Y` shows the hover text at screen point (X, Y), `--at-shot` holds the battle just as one of our riflemen fires (`--at-shot-mg` for a machine gun) `--plane` sends the spotter plane over and `--chase` sets a support-line man running after a rat and `--scouted` lifts the fog over the enemy rear as fresh scouting does and `--rumours` leaves an old look's rumours standing in it. `python3 tools/make_plane_sprite.py` draws the plane and `python3 tools/make_rat_sprite.py` the rat. The at-ease, card and ladder frames come from `python3 tools/make_idle_sprites.py`.

## How it is organised

| Location | Responsibility |
| --- | --- |
| `scripts/autoload/config.gd` | Fixed data from `src/configuration.js` and `src/sprite-definitions.js`: trench paths, difficulty levels, works, sprite frames |
| `scripts/autoload/game.gd` | Game state `G`, the tick, movement and positions. Keys keep their original names so the remaining systems and the save format port directly |
| `scripts/rules/vision.gd` | Soldier sight and cover (`soldier-vision.js`): trench banks, smoke, night and fog, detection |
| `scripts/rules/combat.gd` | Rifles, machine guns, wire, grenades, casualties, assaults, trench fights, captures and the enemy's attack timer |
| `scripts/rules/duties.gd` | Working parties and trench works, route repairs, rest in the dugouts, rotations, hospital runs, stretcher parties, each man's fatigue and morale |
| `scripts/rules/raids.gd` | Night raids and the raid book, enemy raids and the night watch, the captain's intelligence reports and weather outlook, reconnaissance patrols |
| `scripts/rules/campaign.gd` | The orders for each turn, battalion dispatches, the post and news, company events (regional operations, rats, the rain), the scripted tour with its reviews and conversations, the service record and closing report, saved games |
| `scripts/rules/trench_life.gd` | Life in a quiet trench: men having a smoke or walking to another place along the line |
| `scripts/rules/command.gd` | Rations and hunger, the daily ration ledger, the campaign calendar and morning report, deliveries and replacements, support talks with battalion, deployment postures, surplus men, stand-to and dawn mist |
| `scripts/rules/artillery.gd` | Shells and their scatter, impacts on trenches, routes, wire and guns, craters, smoke and gas, the field gun and battery wagon, enemy bombardment and gas, Very lights, weather |
| `scripts/autoload/sound.gd` | Battle sound: the original recordings plus the original's synthesised noises and tones, ambient beds, panning, and the company wireless (Morse and the radio song) |
| `scripts/battlefield/terrain.gd` | The original's relief (trench strokes and rear ramps sampled into a height grid) with its per-vertex light, laid with pixel art earth chosen by its shape |
| `scripts/battlefield/ground_style.gd`, `ground_pieces.gd` | The shared settings of the field's pixel art; everything that lies or stands on the ground, each kind with its own picture |
| `maps/*.tres`, `scripts/maps/field_map.gd` | A battlefield each: its trench lines, connections, shell holes, trees and how high the land lies (below 0 is lower than the camp), how far the front lines bend, and what it has of its own: woods, wheat, cobbles, small ruins, chalk, cellars. The town is inspired by Arras, the wood by Belleau Wood, the fields by the wheat before it, the plateau (theirs) and the heights (ours) by the Chemin des Dames. A new one is listed in `Config.MAPS` |
| `scripts/rules/billets.gd`, `scripts/ui/rest_paper.gd` | The turns in the line: four days played, six at rest on one sheet, three times over in the same trenches; what the rest brings, and what the enemy does meanwhile |
| `scripts/rules/postings.gd`, `scripts/ui/posting_pages.gd`, `scripts/ui/sector_sketch.gd` | "Three Postings", a run of one company through three sectors: the sectors and what each changes (`SECTORS`), their tasks (`TASKS`), what can be taken along (`KIT`), how much quicker works go there (`WORK_TIME`, `UPGRADE_LEVELS`), and the sheets where they are chosen |
| `scripts/rules/ruins.gd` | The ruined houses between the lines (`FieldMap.houses`): how shells bring them down, the way round and through them, and the marksmen both sides put in them. Their pictures are `house_back` and `house_front` |
| `scripts/rules/high_ground.gd` | What height is worth: sight, aim, the crossing, water and gas. All of it is 1 on level ground |
| `scripts/battlefield/map_art.gd` | Where things run and lie, by the original's numbers (connections, saps, shell holes, damage, gaps in the wire), and the places of the field guns |
| `scripts/battlefield/soldier_view.gd` | Soldier sprites from the original sheets, shadow, selection ring, and the cigarette smoke of a man at ease |
| `scripts/battlefield/trench_flag.gd` | Ownership flags with a wind-driven cloth shader |
| `scripts/battlefield/camera_rig.gd` | Orthographic camera at the original 2.5D angle (10° turn, 52° elevation) |
| `scripts/battlefield/combat_effects.gd` | Tracers, muzzle flashes, impact dust, grenades, the fallen and barbed wire |
| `scripts/battlefield/ordnance_effects.gd` | Shells in flight, gun flashes, shell bursts, craters, Very lights, trench lamps at night |
| `scripts/battlefield/smoke_banks.gd` | Smoke and gas: low pixel-art banks that roll over the ground with the wind, with men standing among them |
| `scripts/battlefield/rear_area.gd` | 3D shell boxes and dugouts; rear crews and labels (officers, cannons, hospital); works-in-progress labels |
| `scripts/battlefield/machine_guns.gd` | The machine-gun sprites in their emplacements, dimmed while uncrewed |
| `scripts/battlefield/trench_props.gd` | Models built into the trenches: the scaling ladders on the fire steps, and the trench upgrades (sandbag parapet, timber revetments, plank landings) |
| `scripts/battlefield/atmosphere_overlay.gd` | Rain and overcast light, distant shellbursts, shells overhead, the spotter plane; schedules the ambient sounds |
| `scripts/battlefield/battlefield.gd` | Scene assembly, lighting by time of day, hiding unseen enemies, selection and orders |
| `scripts/ui/` | Start screen, battle interface (`hud.gd`), the orders panel for troops, guns, the officers' tent and the hospital (`orders_panel.gd`), the Orders of the Week (`orders_paper.gd` on `paper_sheet.gd`), the Company Command window (`command_panel.gd`), the company journal (`journal_panel.gd`, its type, stamps and slips in `army_print.gd`), closing report, tutorial, settings and their storage (`user_settings.gd`), the men's remarks (`company_remarks.gd`), shared theme with the original's colours (`ui_theme.gd`) |
| `export_presets.cfg`, `tools/export_web.sh` | The web export |
| `tools/make_march_sprites.py` | Builds `assets/sprites/soldiers-march.png`, the marching frames with the rifle at the slope, from the walking frames |
| `tools/make_ground_textures.py` | Draws the pixel art of the field, one file for each picture (`assets/ground`); the rules are in `CLAUDE.md` |
| `tools/make_press_pictures.py` | Prints a screenshot of the game as a newspaper photograph for the Orders of the Week (`assets/press`) |
| `tools/check_textures.py` | Pictures of the game before and after a change to a texture, side by side with what changed |
| `assets/audio/` | The original recordings, converted from AAC to WAV (mono, 22 kHz; the radio song at 11 kHz with the original's receiver filter applied) because Godot does not read AAC |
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
| 6. Campaign | Scripted campaign, saves, company events, journal, field book, service records, closing report, tutorial, settings and accessibility (`scripted-campaign-and-saves`, `company-events`, `company-journal`, `field-book`, `journal-guides`, `service-record-and-closing`, `tutorial`, `settings`) | **Done** |

### Known gaps

- A planned reconnaissance patrol leaves from where the scout stands; the original first relieves a front-line scout with a fresh man from the support line so the billet stays manned.
- The thrown grenade of a raid is shown by its burst only, not its flight.
- Broken communication trenches are not drawn yet, and neither are the communication trenches behind the reserve line, although parties and wounded walk along them.
- A hospital party whose route collapses waits where it stands until the route is repaired; the original walks back to the last junction and tries the other route.
- Orders given to sleeping men are not queued until they wake: select them and use **Back to duty** first. Working parties wake sleepers when they are short of men.
- Deployment offers the three postures; the original's custom shares per trench are not ported. Surplus men join the line as billets open or go to the depot for stores.
- The journal's "attention" links (click a warning to mark the men concerned) are not ported.
- In the browser, Godot plays sounds through Web Audio samples; stereo position may not be applied there as it is on the desktop.
- In the browser the battle runs at a full 60 frames a second at normal speed but slows at ×8 on modest machines; the desktop build is the smoother way to play long sessions at high speed.
- The tutorial has eight lessons written for this port's controls (`tutorial_guide.gd`, its glow in `tutorial_glow.gd`); the rest of the original's longer list (routes, calendar, supplies, gas, patrols, routine) comes as first-time notes in real games (`field_tips.gd`).
- Colour accessibility changes the flag colours; the original also recolours its interface accents.
- A saved game made by a later version of the port may not load in an earlier one; the save records its version and refuses an unknown one.
- The central sap counts as built once the captured enemy front line is 75% consolidated; the original measures the sap's own digging.
- The original's fonts are bundled in `assets/fonts` with their licences: Old Standard TT (body), Special Elite (headings) and Cutive Mono (labels and figures), all from Google Fonts, backed by a small subset of DejaVu Sans for arrows and symbols they lack.

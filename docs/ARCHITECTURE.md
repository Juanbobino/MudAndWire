# Mud & Wire — Architecture

## Source organization

| Location | Responsibility |
| --- | --- |
| `src/runtime.js` | Shared game reference, identity counter, cached art, and other runtime variables |
| `src/configuration.js` | Constants, difficulty tuning, game modes, and new-game setup |
| `src/initial-state.js` | Starting company, trenches, ammunition, and calendar state |
| `src/settings.js` | Preferences, accessibility, sound settings, and rebindable controls |
| `src/movement-and-work.js`, `src/routes-and-hospital.js` | Movement, billets, engineering journeys, routes, and hospital transport |
| `src/assaults.js`, `src/enemy-actions.js`, `src/simulation.js` | Combat and the simulation loop |
| `src/emplacements-and-wire.js`, `src/grenades.js` | Individual machine guns, wire sectors, and automatic grenades |
| `src/friendly-raids.js`, `src/night-watch.js`, `src/patrol-integration.js` | Raids, flares, enemy patrols, and their integration |
| `src/supplies-and-calendar.js`, `src/company-events.js` | Supplies, deliveries, weekly orders, and company events |
| `src/captain-intelligence.js`, `src/recon-reports.js`, `src/planned-recon.js` | Reconnaissance, reports, and what the calendar can show |
| `src/rest-and-dugouts.js`, `src/support-negotiations.js`, `src/deployment.js` | Rest, support requests, and deployment |
| `src/soldier-vision.js` | Shared sight rules, opaque cover, detection, observation posts, flares, and optional sight shading |
| `src/scripted-campaign-and-saves.js`, `src/tutorial.js` | Scripted campaign, save formats, and tutorial |
| `src/company-journal.js`, `src/field-book.js`, `src/journal-guides.js` | Journal and company returns |
| `src/battlefield-camera.js`, `src/battlefield-depth.js` | Shared projection, recessed trench relief, object alignment, and pointer inversion; presentation only |
| `src/*rendering.js`, `src/scene-and-interface.js`, `src/command-screen.js`, `src/selection-orders.js` | Battlefield and interface presentation |
| `src/atmosphere-and-audio.js`, `src/remarks-and-radio.js`, `src/ordnance-effects.js` | Sound, atmosphere, remarks, and ordnance presentation |
| `src/service-record-and-closing.js` | Service records and the closing newspaper and memorial |
| `src/media/` | The four PNG images and seven audio recordings embedded in the game |
| `src/styles/` | Stylesheets, in numbered cascade order |
| `src/page.html` | HTML shell, stylesheet positions, and bundle placeholder |
| `src/composition.js` | Explicit system installation order |
| `src/contracts.js` | Required connection checks before startup |
| `src/project.json` | Module list, source ownership, media hashes, and stylesheet order |

Each feature is an ES module with named imports and exports. Shared mutable bindings have explicit `write_*` functions where another module needs to replace them. Game state lives in `G`; its save format and storage keys are stable.

Some systems extend earlier functions by wrapping them. Those wrappers run in a fixed order, recorded in `composition.js`.

## How the build works

Modules export their functions and live variables without starting the game when they are evaluated. Their `install_*` functions initialize values and register extensions in sequence. Composition then checks the required simulation, rendering, order, save, rest, reconnaissance, and grenade connections, and starts the game.

`tools/build.mjs` first links the full module graph with Node's native module linker (hence the `--experimental-vm-modules` flag). A missing export or module stops the build. It then flattens the modules into one private scope, preserving live bindings and the installer sequence. The playable HTML has no module loader, framework, or extra network request.

Media placeholders such as `@@asset:rain.m4a@@` are replaced with data URLs during the build. Stylesheet placeholders in `src/page.html` are replaced with the files listed in `src/project.json`, in order.

## Verification

`npm run verify` serves the built `index.html` and the unbundled ES module sources in separate browser contexts. With identical randomness and clocks, it compares their game states through startup, all modes and difficulties, saves, tutorial start and skip, controls, movement, speeds, hospital evacuation, artillery, and responsive redraws. Test accessors are injected only into the verification responses and are absent from the shipped game.

`npm run verify:vision` exercises the sight rules with controlled soldier positions: smoke, walls, reciprocal sight, close contact, ammunition costs, hidden casualties, assault contact, saves, and ×1/×8 timing.

`npm run verify:camera` checks switching views from the pause menu without replacing the battle, floor and targeting alignment, clickable equipment and dugouts, captured saps, save and load, and responsive layouts.

## Soldier vision

The 2D game uses the shared rules in `src/soldier-vision.js`. Base sight is 360 map units. Night reduces it to 34%, rain to 70%, and fog reduces it gradually. An observation post extends local watch sight by 25%. A Very light restores daytime sight toward its illuminated patch, while walls and smoke still block the view.

Trench occupants stay concealed until close contact, local fighting, or brief firing exposure gives an observer a clear view. Observers look out across their own forward fire step; they cannot see through intermediate trench banks, buildings, dugouts, or collapsed passages. Moving soldiers are checked at their actual positions. Going to ground reduces detection distance. Both sides use the same sight checks. Reconnaissance reports are separate from visual detection.

Rifle fire requires the shooter's own sight as well as the 520-unit weapon range. Machine guns require a sighting by their own crew and cannot hit protected trench occupants. Blind artillery and covering fire remain area fire. A projectile already in flight continues to its aim point after contact is lost. Hidden enemy deaths produce no casualty flash, corpse confirmation, or precise casualty report.

To see it in play, select friendly troops, open **More**, then choose **Show sight**. Shading follows the first selected soldier's unobstructed view; dashed paths lead only to current visual contacts. Faded corner marks show a coarse last-seen area for seven simulation seconds.

Visibility is sampled every 0.25 simulation seconds, capped at ten updates per real second under acceleration. Static cover is indexed in a 64-unit grid. Cached pairs refresh when positions, posture, firing exposure, lighting, smoke, fog, observation posts, or cover change. Detection caches are not stored in saves.

## 2.5D camera

The depth renderer caches its mesh and ground picture; moving units and effects stay in the SVG layer. Trench floors are drawn recessed, but gameplay has no elevation. If WebGL is unavailable, the angled SVG battlefield remains playable.

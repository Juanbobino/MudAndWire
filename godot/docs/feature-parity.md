# HTML game vs Godot port: feature by feature

Compared on 13 December 2026, from `mud-and-wire.html`, whose code is the 58 files in `src/` (all 840 of the HTML's functions are in `src/`), and the Godot port in `godot/scripts/`.

**How this was checked.** Each of the 841 JavaScript functions and every action a player can take (128 of them) was traced to Godot by name, by the "Ports …" notes in the Godot code, or by reading both sides. More than 900 on-screen texts from the HTML were also searched for in Godot. Anything the HTML does that Godot does not is listed below.

**Key:** ✅ in Godot and working like the HTML · 🟡 partly there, or done differently · ❌ missing · ⛔ removed on purpose

**Your column:** write **Yes** (bring it back), **No** (leave it out) or **Later** in the last column.

## Summary

| | Count |
|---|---|
| ✅ Present | 130 |
| 🟡 Partial / different | 16 |
| ❌ Missing | 23 |
| ⛔ Removed on purpose | 2 |

The missing and partial features are spread across the game rather than grouped in one system. The biggest gaps are:

1. **Machine-gun panel** (#57–61): you cannot man, unman or rotate the crew of your own machine guns.
2. **Sleeping men** (#93–95): you cannot pick men in the dugout, wake only some of them, or give orders that wait until they wake.
3. **Recon relief** (#110): the scout no longer swaps places with a support rifleman before he leaves.
4. **Status labels over trenches** (#33): CONTESTED, PINNED, DIGGING IN, CUT OFF, WORKS, and the raid findings.
5. **Sight overlay** (#40): "Show sight" for a selected soldier.
6. **Journal warnings that point to the men concerned** (#132).
7. **Training** (#160–165): the Captain Mercer conversation, the practice enemy attack, several lessons, and dragging the lesson panel.
8. **The scripted campaign's enemy-collapse victory** (#152).

---

## 1. Start, game modes, settings, saving

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 1 | Start screen with game mode (Classic / Scripted Campaign) | ✅ | | |
| 2 | Four difficulties (Reserve, Line, Front, Verdun) with their effects on morale, attacks, rations, enemy guns and wagon delays | ✅ | | |
| 3 | Key hints on the start screen | ✅ | | |
| 4 | Start the field training from the start screen | ✅ | | |
| 5 | Settings: three volume sliders, ambient on/off, background effects (aircraft), mute all | ✅ | | |
| 6 | Settings: "Battlefield atmosphere": distant explosions, overhead shells and aircraft, as a separate group | 🟡 | Godot has one "Background effects (aircraft overhead)" box | |
| 7 | Colour accessibility modes (deuteranopia, protanopia, tritanopia) | ✅ | | |
| 8 | Shape markers on the battlefield, so the side that owns a trench never depends on colour alone | 🟡 | Godot changes the flag colours; the separate shape markers drawn by `accessibilityBattlefieldMarkup` are not drawn | |
| 9 | Rebindable keys; a key already in use is swapped | ✅ | | |
| 10 | "Reset all settings" button (sound, colours and keys) | ❌ | Godot only has "Restore default keys" | |
| 11 | Rebindable multi-select key (hold to select several) | 🟡 | Fixed to Shift in Godot | |
| 12 | The game pauses while settings are open, and settings are kept between sessions | ✅ | | |
| 13 | Save and load (one slot) with a load confirmation | ✅ | | |
| 14 | Pause card showing mode, difficulty and day | ✅ | | |
| 15 | Game speed ×1 / ×2 / ×4 / ×8; attacks drop it back to ×1 | ✅ | | |
| 16 | Top-down view and angled (2.5D) view | ⛔ | 2.5D only, as you asked | |

## 2. Battlefield display

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 17 | Six trenches, no man's land, wire belts, craters | ✅ | | |
| 18 | Trench depth (relief) and lighting | ✅ | Godot uses real 3D relief | |
| 19 | Trench upgrade art (sandbags, revetments, landings) | ✅ | 3D props | |
| 20 | Fire step | ✅ | New in Godot: men step up when firing; it turns round when a trench is captured | |
| 21 | Ladders, and soldiers climbing them to go over the top | ✅ | New in Godot | |
| 22 | Communication trenches, each with a top and a bottom route; damage art and rubble | ✅ | | |
| 23 | Consolidation art on a captured line | ✅ | | |
| 24 | The central sap (when dug through) | ✅ | | |
| 25 | Flooded trenches and mud (water art) | ✅ | | |
| 26 | Shell craters; linked shell holes | ✅ | | |
| 27 | Rear area: officers' tent, field guns, hospital, supply route | ✅ | | |
| 28 | Rifle-ammunition crates in alcoves, clickable | ✅ | | |
| 29 | Machine-gun emplacements (sandbag rings) for both sides | ✅ | | |
| 30 | Trench lamps at night, night tint, Very-light glow | ✅ | | |
| 31 | Rain streaks, rain lighting, fog and mist | ✅ | | |
| 32 | Flags on every trench showing who owns it; clicking a flag selects its garrison | ✅ | | |
| 33 | **Status labels over each trench**: CONTESTED, PINNED, DIGGING IN n%, CUT OFF, WORKS, an observation-post marker, and raid findings (WIRE n%, MG WRECK OBSERVED, MG SILENCED n s, MG STATUS UNCONFIRMED) | ❌ | `trenchHud()`; Godot only labels works underway near the rear | |
| 34 | "YOUR SECTOR / ENEMY SECTOR" labels during training | ❌ | | |
| 35 | Rats shown on the battlefield during an infestation | ❌ | `companyRatsSvg()`; the rats are only in the menus in Godot | |
| 36 | Supply and replacement parties walking up the rear route | ✅ | | |
| 37 | Bodies stay where men fell (yours, and enemy dead you saw) | ✅ | | |
| 38 | Bullets, muzzle flashes, impacts, shell bursts, gas and smoke clouds, the shells' flight | ✅ | | |
| 39 | Hover text on soldiers: name, experience, trench, what he is doing; "Empty rifle — order back to rear stock"; "Morale low · relieve this soldier"; "Your trench — click to select its garrison" | ❌ | No hover text on the battlefield in Godot | |
| 40 | **"Show sight" overlay** for a selected soldier: his field of view (walls, smoke, fog and dark cut it short), dashed lines to enemies he has confirmed, and fading marks where enemies were last seen | ❌ | `mwVisionOverlay`; the sight rules work in Godot but cannot be shown | |
| 41 | Watch-sight summary in the orders panel ("Watch sight N map units · n visually confirmed contacts …") | ❌ | `mwVisionSummary` | |
| 42 | Click marker / aim ring for artillery | ✅ | | |
| 43 | Camera pan and zoom | ✅ | | |

## 3. Soldiers and their animation

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 44 | Soldier sprites: standing, ready, prone, injured, stretcher, gunner | ✅ | | |
| 45 | Walking legs driven by distance covered; marching with the rifle at the slope | ✅ | | |
| 46 | Selection outline and glow | ✅ | | |
| 47 | **Working animations**: digging and hammering, with the tool strokes timed to the work | ❌ | `WORK_STROKES` / `workFrameArt`; Godot workers just stand ready | |
| 48 | Cigarette and smoke for a man idling in a quiet trench | ✅ | | |
| 49 | Enemy shows only the head and rifle over the parapet when firing | ✅ | New in Godot | |
| 50 | Status under the selected soldier (rounds, morale) | ✅ | | |
| 51 | Mood notes: a selected man or trench may speak a line ("We'll hold this bit, sir.") | ✅ | | |

## 4. Orders on the battlefield (bottom panel)

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 52 | Select soldiers by click, Shift-click and box; select a garrison from its flag | ✅ | | |
| 53 | Move to an adjacent trench, with destinations lit on the map; "trench full" and "route cut" warnings | ✅ | | |
| 54 | Assault: order it, form at the parapet, see the crossing assessment | 🟡 | The order works. The assessment notes are missing: "long, exposed crossing", "mud slows the crossing", "smoke screens the crossing", "visible wire remains at n%", "% have rifle rounds", "recent enemy report available / strength unconfirmed" | |
| 55 | Recall an assault early in the crossing | ✅ | | |
| 56 | Rotate (relief exchange with an adjacent line), with a plan to review first | ✅ | | |
| 57 | **Machine-gun panel**: click your own gun to see crew, rounds, readiness and condition | ❌ | No friendly machine-gun object panel in Godot | |
| 58 | **Man machine gun**: assign selected fit riflemen as the crew | ❌ | Friendly crews are only set at the start of a game | |
| 59 | **Unman machine gun** | ❌ | | |
| 60 | **Rotate gun crew**: a rested man walks over and exchanges with a tired gunner; the exchange is halted by cut routes or interrupted | ❌ | `mwRotateGun`, `mwGunRelief…` | |
| 61 | "DESTROYED · rebuild required" with a link to "Rebuild in Trench works" | 🟡 | Rebuilding exists in Trench works; the gun panel's link does not | |
| 62 | Rest (send to the dugout), with a reason when it is too dangerous | ✅ | | |
| 63 | Return to firing line | ✅ | | |
| 64 | Rebuild parapet / repair rear or forward connection with the selected men | ✅ | | |
| 65 | Stretcher party for men lying out | ✅ | | |
| 66 | Night raid (scout / cut wire / bomb the gun) | ✅ | | |
| 67 | Very light (flare) with cooldown | ✅ | | |
| 68 | Send on recon from the selection | ✅ | | |
| 69 | Officers' tent: Support / Reports / Recon / More; acknowledge a battalion order | ✅ | | |
| 70 | Cannons: Shell / Gas / Smoke, aiming, gas warning, shell reload and shell wagon | ✅ | | |
| 71 | Hospital: Recovery list / Gas masks / Journal | ✅ | | |
| 72 | **Order mask service** at the hospital (2 work munitions, 10-minute cooldown, masks restored after 90 s) | ❌ | The Godot "Gas masks" tab only shows a percentage | |
| 73 | Rat controls: rat hunt (2 munitions · 120 s) / accept the losses | ✅ | | |
| 74 | Ammunition stock panel (crates) | ✅ | | |
| 75 | Dugout panel showing who is resting | ✅ | | |

## 5. Combat and the enemy

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 76 | Rifle fire with hit chance from morale, experience, fatigue, sight and cover | ✅ | | |
| 77 | Soldier vision: walls, parapet, smoke, fog, night, observation posts, memory of last seen | ✅ | | |
| 78 | Machine guns firing bursts automatically, ammunition, condition, being destroyed | ✅ | | |
| 79 | Extra gun nests (up to three per trench) with covering fire | ✅ | | |
| 80 | Hand grenades: issued at the stock, thrown automatically when safe, enemy grenades | ✅ | | |
| 81 | Enemy AI: assaults, reinforcing lines, crewing guns | ✅ | | |
| 82 | Enemy shelling, gas, raids (wire, bomb, snatch) and sentries spotting raids | ✅ | | |
| 83 | Assault: lanes, taking cover in the open, fight in the trench, capture, consolidation | ✅ | | |
| 84 | Retreat walks, men lying wounded in the open | ✅ | | |
| 85 | Surplus men after an assault or a reinforcement with no billets | ✅ | | |
| 86 | **Surplus: "commit them to a full assault"** (reserve assault forming at the parapet) | ❌ | Only "Send the men elsewhere · take the stores" is in Godot | |
| 87 | Artillery: HE, gas (wind and flags), smoke, scatter, aim improved by fresh scouting | ✅ | | |
| 88 | Pinned trench (suppression) | ✅ | | |

## 6. Duties, rest, movement, hospital

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 89 | Working parties walk to the site, work, walk back; projects progress | ✅ | | |
| 90 | Billets, fixed spots, idle positions in trenches | ✅ | | |
| 91 | Routes: separate top and bottom damage, best route, travel time, men wait when cut | ✅ | | |
| 92 | Rest in dugouts or shelters; waking (6 s) when shelled, gassed or alerted | ✅ | | |
| 93 | **Choose men in the dugout panel** (select sleepers) | ❌ | `sleepSelect` | |
| 94 | **Wake only the selected men / wake all** | 🟡 | Godot has one "Wake resting party" button | |
| 95 | **Orders waiting for sleepers**: an order given to sleeping men is queued and passed on when they wake, and can be cancelled | ❌ | `mwQueueRestOrder`, `sleepCancelOrder`; in Godot, sleepers are woken immediately or the order is refused | |
| 96 | Hospital: walking wounded, stretcher runs, recovery 90 s / 180 s, return to the trench | ✅ | | |
| 97 | Men held for the officers' decision | ✅ | | |
| 98 | NCOs: section leader effect; losing the last NCO | ✅ | | |
| 99 | Individual morale, fatigue, hunger effects | ✅ | | |
| 100 | Snipers | ✅ | | |
| 101 | Stand-to at dawn and dusk | ✅ | | |

## 7. Company Command (R / D / C / Recon pages)

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 102 | Trench works: repair, upgrade, wire, dugout, observation post, drainage, extra machine gun, rebuild a gun | ✅ | | |
| 103 | Front-line wiring only after dark; costs, men and time shown | ✅ | | |
| 104 | Deployment: postures including custom, automatic redistribution, advice | ✅ | | |
| 105 | Calendar: month grid, deliveries, weather, battalion orders, today | ✅ | | |
| 106 | **Calendar: previous / next month** | 🟡 | Godot shows a fixed five weeks from day 1, with no paging | |
| 107 | Battalion support: trust, request rations and replacements, standard stores wagon | ✅ | | |
| 108 | Support negotiation: counteroffers, the quartermaster's reply, accept the allocation, cooldowns, trust costs of repeated demands | ✅ | Rules are ported; the page is plainer than the HTML's "support sheet" | |
| 109 | Reconnaissance: one scout, leaves after dark, two rations, returns at 06:00 with uncertain reports, may not return | ✅ | | |
| 110 | **Recon front-line relief**: before he leaves, a fit support rifleman walks forward to cover the scout's post, and the scout walks back; the patrol waits for relief and a usable route, and is postponed by fighting | 🟡 | Godot holds the patrol during fighting, but there is no relief walk and no front-line cover check | |
| 111 | **Recon setup dialog**: assigned soldier, expected return, the odds (10% complete · 30% one report missing · 40% two missing · 20% killed or captured), Confirm patrol | 🟡 | Godot has a single "Send … on recon" button; the odds text is not shown | |
| 112 | Intelligence: reported preparations, weather outlook, raid book, night watch | ✅ | | |
| 113 | Captain's knowledge: only what has been reported appears in the calendar | ✅ | | |

## 8. Supplies, calendar, events

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 114 | Rations: consumption, ledger, forecast, hunger | ✅ | | |
| 115 | Deliveries at dawn, delays, route disruption, revised dates | ✅ | | |
| 116 | Replacements arriving and taking billets | ✅ | | |
| 117 | Rifle-round rearming at the stock (1 every 2 s); grenades every 9 s | ✅ | | |
| 118 | Automatic artillery shell wagon | ✅ | | |
| 119 | Work munitions as a separate stock | ✅ | | |
| 120 | Weekly battalion orders (casualties, repulse, capture, hold, upgrade, raids) with rewards | ✅ | | |
| 121 | Weekly order "Successful raids" progress line | 🟡 | Check needed: the text is not found in Godot | |
| 122 | Battalion-ordered patrol due before dawn (penalty if missed) | ✅ | | |
| 123 | Rat infestation: spoilage, hunt, accept losses | ✅ | | |
| 124 | Regional offensives (friendly and enemy): extra allocations, delayed reserves, deadlines | ✅ | | |
| 125 | "Support the nearby offensive" choice (+6 munitions · +4 rations · +3 morale / missed deadline −4 morale) | 🟡 | Operations run; this exact choice text is not found | |
| 126 | Weather: rain, mist, forecasts that may be wrong | ✅ | | |
| 127 | Flooding and drying of trenches, with messages ("is flooding", "turning to mud", "has dried out") | 🟡 | Water and drainage work; those messages are not found | |
| 128 | Morning post every third day, letters, news items of June 1916 | ✅ | | |

## 9. Company Journal (Tab)

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 129 | Company Overview cards with changes since 06:00 | ✅ | | |
| 130 | Warnings by sector (urgent / warning) | ✅ | | |
| 131 | Sector returns per trench | ✅ | | |
| 132 | **"Find the men concerned"**: clicking a warning marks those men on the battlefield, lists them, and cycles through them with "Next soldier"; "Show battlefield" | ❌ | `mwAttention…` | |
| 133 | Field book folds: Stores & relief plan, men table, movements & expected arrivals, higher command's schedule, front-line orders | 🟡 | Godot has news and post folds; the other HTML folds are not found by name. Their content may be partly elsewhere | |
| 134 | Morale reference guide and Rations & ledger guide | ✅ | | |
| 135 | Night raid report (debrief) | ✅ | | |
| 136 | Casualty register / fallen list | ✅ | | |
| 137 | The journal pauses the battle and restores the speed when closed | ✅ | | |

## 10. Scripted campaign (30-day tour)

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 138 | Dated battalion dispatches and orders | ✅ | | |
| 139 | Weekly orders briefing ("Orders of the Week") | ✅ | | |
| 140 | Conversations with soldiers and officers, with choices and effects | ✅ | | |
| 141 | Daily assault orders on offensive days | ✅ | | |
| 142 | Operation periods, campaign goals, handover review | ✅ | | |
| 143 | Gas-mask inspection event, mask repairs | 🟡 | The event exists; the repair needs the missing mask service (#72) | |
| 144 | "Response needed this watch" for conversations that expire | ✅ | | |
| 145 | Dispatches pause the battlefield clock | ✅ | | |

## 11. Endings

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 146 | Victory: hold the final enemy trench | ✅ | | |
| 147 | Defeat: supply line overrun | ✅ | | |
| 148 | Defeat: morale collapses | ✅ | | |
| 149 | Defeat: no one left fit to hold the line | ✅ | | |
| 150 | Scripted: relieved after the tour | ✅ | | |
| 151 | Closing report: dispatch, remembrance, service record | ✅ | | |
| 152 | **Scripted-campaign victory when the enemy breaks** ("The enemy company breaks and abandons its trenches" / "has no one left to hold the line") | ❌ | Missing from the Godot end checks | |
| 153 | Closing button "Start regular campaign" after training | 🟡 | Godot ends training with its own page; the wording differs | |

## 12. Sound and atmosphere

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 154 | Ambient sound, battle sounds, interface sounds | ✅ | | |
| 155 | Aircraft overhead, distant explosions, overhead shells | ✅ | | |
| 156 | Attack whistle | ✅ | | |
| 157 | Company wireless (Morse, a song) that goes quiet when attention is needed | ✅ | | |
| 158 | Sounds panned to where they happen | ✅ | | |
| 159 | Rain sound | ✅ | | |

## 13. Training (tutorial)

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 160 | Lesson panel with steps, Next, Hide, Skip | ✅ | 12 lessons in Godot | |
| 161 | **Captain Mercer**: a conversation in each lesson, with a question you can ask ("Ask") and his answer | ❌ | All the Mercer lines are missing | |
| 162 | **Practice enemy attack** at the end ("Practice enemy attack" / "Continue without practice") | ❌ | | |
| 163 | Lessons missing in Godot: **Keep the routes open**, **Relieve the front line** (rotation), **Rations, rounds and requests**, **Use the machine guns**, **Gas, smoke and bad weather**, **Company reports and conversations** | ❌ | The HTML has 18 lessons; Godot has 12 | |
| 164 | **Drag the lesson panel**; it snaps to a corner and remembers where it was | ❌ | | |
| 165 | Fold the lesson panel ("Show lesson" / "Hide lesson") | ✅ | | |

## 14. Behind the scenes (no gameplay effect)

| # | Feature in the HTML | Godot | Notes | Want back? |
|---|---|---|---|---|
| 166 | SVG/WebGL rendering, DOM syncing, render caching | ⛔ | Replaced by Godot's own rendering | |
| 167 | Save-format compatibility with old browser saves | ❌ | The two save formats differ; not needed unless you want to carry over browser saves | |
| 168 | Seeded random streams for events, the captain's reports and the atmosphere | ✅ | | |
| 169 | Gun-crew scene keys, vision cache | ✅ | Ported in another form | |
| 170 | Error messages for broken saves (unsupported format, storage full) | 🟡 | Godot has its own messages | |
| 171 | Assertions that the modules are connected (`contracts.js`) | ✅ | Replaced by the Godot test runner (319 checks) | |

---

## Items to double-check before deciding

Marked 🟡 because the text was not found, but the logic may exist under other wording: #121, #125, #127, #133. I can confirm these in the running game if you want.

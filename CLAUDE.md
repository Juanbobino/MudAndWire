# Mud & Wire

The Godot port is in `godot/`; the original HTML game, which it follows, is in `src/`.

## Textures (Godot port)

The field is pixel art, laid piece by piece. No texture is baked into another, so changing one must not change the rest. Keep it that way.

**Never change the look of the soldiers, the cannons or the tents** unless the user asks for exactly that. If a change would affect them even indirectly (light, scale, draw order, a shared file), say so first.

- **One picture, one file.** `godot/assets/ground/*.png`, drawn by `godot/tools/make_ground_textures.py`: one function per picture, one shared `PALETTE`. Redraw one with `python3 tools/make_ground_textures.py wall`; a hand-drawn PNG of the same size works as well (then drop its function from `ALL`, or it will be overwritten).
- **Shared settings are in one place**, `godot/scripts/battlefield/ground_style.gd`: pixel size, layer order, how far each layer is brought toward the camera. Do not repeat them elsewhere.
- **Pixel size:** one pixel is 0.55 map units (`GroundStyle.PIXEL`). Never scale or rotate a standing picture; draw another frame.
- **No shimmer when the view moves.** Never read a picture with a bare `texture()`: use `cells()` (things lying on the ground) or `upright()` (things standing) from `GroundStyle`, which blend the edges between pixels. The camera slides by whole screen pixels (`CameraRig._apply`). Check a change by panning and zooming, not only in stills. Standing things in one mesh are laid back to front.
- **Light** falls from the upper left. Do not paint the light of a slope into a texture: the ground shader (`TrenchTerrain.SHAPE`) lights it. Standing things carry their own light.
- **Colours** come from `PALETTE`. The ground stays lighter and duller than the soldiers' dark outline, so the men stand out.
- **Outlines:** standing things get a dark one-pixel outline (`edge`). Things lying on the ground get none.
- **What the ground is made of** (dirt, mud, bank, floor, wall, broken earth) is chosen in `terrain.gd` by its shape, never by a painted map.
- **Marks and objects** are laid by `ground_pieces.gd`, trees by `landscape_view.gd`. A new kind of thing gets its own picture, its own `_add` and its own `_lay_if` with only the state it depends on.
- **The howitzers, their shells and the tents** are pictures like the rest, but drawn from simple solid models (`tools/pixel_models.py`). Where they stand is `GroundPieces.CAMP_PIECES`; its `below` must match the picture's. A tent's canvas and the dark inside it (`tent_inside`) are two pictures, and the men who go in pass between them. If their shape changes, move the crew's places, the door and the muzzle with it (`camp_crew.gd`): the shells leave from there, the way the barrel points.
- **The ruined houses** (`house_back`, `house_front`) are three kinds by three states, drawn from solid models like the tents and split in two so that men stand between the walls. `HOUSE` in `tools/pixel_models.py` and `Ruins.HALF` are the same size and must stay so.
- **The flags** are a cloth in greys (`flag`: eight frames by three winds), coloured in the game by `trench_flag.gd`, on a pole of its own (`flag_pole`).
- **Smoke and gas** are not pictures but painted as they move, at the field's pixel size (`smoke_banks.gd`), in the tones of `smoke_tones`. Nothing about a bank may be worked out from its place on the map: it drifts, and would flicker.
- **`assets/soldiers`** holds suggested soldiers of five armies (`tools/soldier_models.py`, and thin ones like the game's own, `tools/thin_soldiers.py`). The game does not use them (`.gdignore`); do not bring them in unless the user asks.
- **Sandbag walls, ladders, crates and dugouts** are 3D models (`trench_props.gd`, `rear_area.gd`), not textures.
- **Thin models and detailed pictures shimmer too.** The ladders soften their own edges (`TrenchProps.ROD`); the machine guns take the mean of their texels (`MachineGuns.SHADER`). Do not go back to plain boxes or nearest filtering for them.

## Battlefields and hills

- Each battlefield is one file, `godot/maps/*.tres` (`FieldMap`), listed in `Config.MAPS`. Do not put a map's numbers in the code.
- **Everything is dug and drawn as if in level ground.** The height of the land is added once, in `TrenchTerrain.world()` for whatever stands on the field and in the ground shader. Never add it a second time; `level()` is the place without it, `sighted(p)` where the camera looks to have p in the middle.
- Trenches lie on level shelves, and no bank may hide the ground behind it: `_test_maps` checks both for every map.
- What a map has of its own (wheat, woods, small ruins, cobbles, chalk, cellars, bent front lines) is set in its file (`FieldMap`) and laid by `GroundPieces._own`, `Landscape._plant_woods` and the ground shader. The town is after Arras, the wood after Belleau Wood, the plateau and the heights after the Chemin des Dames. The wheat stands on the fields alone.
- Slopes are long, steady and gentle enough to walk up (`_test_maps`: under 0.4): no cliffs and no caves. Seen from the side such a slope looks flat, so it is shown by other means: its folds (`folds`), a stronger light on the land than on the works (`land_gain`), low steps that follow one height, and a valley darker than the heights.
- No man's land need not be as wide everywhere: `bend` bows the front lines and their wire. Ask `Game.trench_x_at` and `wire_x(t, y)`, never a fixed x. In the town the gaps between houses stay wider than a trench.
- Anything kept between battles (a mesh, a list of spots) must be made anew when the map changes: put `TrenchTerrain.built_map` or `Config.map.id` in its key, or it hangs at the last map's height.
- Ruined houses are in the map file too (`houses`). Whoever crosses the open must go by `Ruins.way`, `around` or `toward`, or he walks through their walls.
- What height does in the rules is in `high_ground.gd` alone, and is 1 on level ground.

## Checking a texture

After any change to a texture, compare before and after, and look at the picture it makes:

    cd godot
    python3 tools/check_textures.py before     # before the change
    python3 tools/check_textures.py after      # after it: build/textures/compare.png

In the last column the cannons and tents must stay black (no difference), unless they are what was asked for.

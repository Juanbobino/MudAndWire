# Suggested soldiers (not used in the game)

Looked at and turned down: the game keeps the soldiers it has.

`overview.png` shows them all under the men now in the game.
`on_the_field.png` shows them standing on the battlefield.

Seven kits, each with ten poses in one sheet: `british_1`, `british_2`,
`german_1`, `german_2`, `french`, `russian`, `turkish`. The poses, left to
right: aim, walk_1, walk_2, stoop, prone, wounded, stretcher, dead, gunner,
march.

They are drawn by `tools/soldier_models.py` at the field's own pixel size (0.55
map units), so they match the howitzers and the tents. Each cell is 128 by 76
pixels: the feet are 5 rows above the bottom, the man in the middle.

    python3 tools/soldier_models.py            # draw them all again
    python3 tools/soldier_models.py french     # or only one
    python3 tools/soldier_overview.py          # then the overview

`.gdignore` keeps Godot from importing this folder, so nothing here is in the
game or its download. The soldiers in the game are still those of
`assets/sprites`. To bring one of these in, the poses the game makes as it runs
(the twelve steps of a walk, falling, digging, climbing, melee, carrying) must
be drawn from the same models too.

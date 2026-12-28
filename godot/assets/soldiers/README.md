# Suggested soldiers (not used in the game)

## Second suggestions: thin soldiers

Also looked at and turned down: the game keeps the soldiers it has.

Built like the men in the game: the same height, narrow body, stick legs, dark
line and pale face. `thin_overview.png` shows them after the two now in the
game, `thin_on_the_field.png` on the battlefield. Only standing so far: each
sheet (`thin_british_1.png` and so on, the same seven kits) has two cells of 88
by 100 pixels, rifle levelled and rifle at the slope, at the scale of
`assets/sprites/soldiers-friendly.png`.

    python3 tools/thin_soldiers.py             # draw them all again, and the overview
    python3 tools/thin_soldiers.py french      # or only one

## First suggestions

Looked at and turned down (too stout); kept for reference.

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

#!/usr/bin/env python3
"""Shows what a change to the textures did to the game's look.

    python3 tools/check_textures.py before    first, with the old textures
    (change a texture)
    python3 tools/check_textures.py after     then: takes the same views again

`after` writes build/textures/compare.png (before, after, and what changed in
white, view by view) and prints how much of each view changed. The same battle
is staged every time, but the men move a little: up to about 0.5% changes with
no texture touched. Needs Pillow and numpy, and opens the game's window briefly.
"""
import os
import subprocess
import sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.dirname(HERE)
OUT = os.path.join(os.path.dirname(GAME), "build", "textures")
VIEWS = {
    "whole map": ["--hour=12", "--zoom=1"],
    "cannons": ["--hour=12", "--zoom=0.2,-85,255"],
    "tent": ["--hour=12", "--zoom=0.2,-85,420"],
    "front line": ["--hour=12", "--zoom=0.36,350,150"],
    "no man's land": ["--hour=12", "--zoom=0.36,520,260"],
    "damage": ["--hour=12", "--wreckage", "--zoom=0.36,300,200"],
    "captured": ["--hour=12", "--captured=100", "--zoom=0.36,690,250"],
    "flood": ["--hour=12", "--water=60", "--zoom=0.36,215,120"],
    "night": ["--hour=23", "--zoom=0.5,300,250"],
}


def take(which):
    os.makedirs(os.path.join(OUT, which), exist_ok=True)
    for name, args in VIEWS.items():
        path = os.path.join(OUT, which, name.replace(" ", "_").replace("'", "") + ".png")
        if os.path.exists(path):
            os.remove(path)
        try:
            subprocess.run([os.environ.get("GODOT", "godot"), "--path", GAME, "--", "--capture=" + path, "--seed=7"] + args,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=40)
        except subprocess.TimeoutExpired:
            pass
        print(("took " if os.path.exists(path) else "NO PICTURE of ") + name)


def compare():
    rows = []
    for name in VIEWS:
        file = name.replace(" ", "_").replace("'", "") + ".png"
        a, b = (Image.open(os.path.join(OUT, w, file)).convert("RGB") for w in ("before", "after"))
        b = b.resize(a.size)
        d = np.abs(np.asarray(a, int) - np.asarray(b, int)).max(2)
        print("%-14s %5.1f%% changed" % (name, (d > 6).mean() * 100))
        size = (800, 800 * a.height // a.width)
        row = Image.new("RGB", (size[0] * 3, size[1]))
        for i, im in enumerate((a, b, Image.fromarray(np.clip(d * 8, 0, 255).astype(np.uint8)).convert("RGB"))):
            row.paste(im.resize(size), (i * size[0], 0))
        rows.append(row)
    sheet = Image.new("RGB", (rows[0].width, sum(r.height for r in rows)))
    y = 0
    for r in rows:
        sheet.paste(r, (0, y))
        y += r.height
    sheet.save(os.path.join(OUT, "compare.png"))
    print("build/textures/compare.png")


if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in ("before", "after"):
        sys.exit(__doc__)
    if sys.argv[1] == "after" and not os.path.isdir(os.path.join(OUT, "before")):
        sys.exit("There are no pictures from before the change: run it with `before` first.")
    take(sys.argv[1])
    if sys.argv[1] == "after":
        compare()

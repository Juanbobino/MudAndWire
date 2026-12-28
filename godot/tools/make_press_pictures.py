#!/usr/bin/env python3
"""Newspaper photographs for the Orders of the Week (scripts/ui/orders_paper.gd):
views of the game, printed in ink dots. Give it a screenshot and a name:

    python3 tools/make_press_pictures.py guns screenshot.png [left,top,right,bottom]

It writes assets/press/<name>.png, 800 by 400, ink on clear paper."""
import os
import sys

import numpy as np
from PIL import Image, ImageOps

SIZE = (800, 400)
DOT = 5.0
INK = (38, 33, 26)


def main():
    name, source = sys.argv[1:3]
    art = Image.open(source).convert("L")
    if len(sys.argv) > 3:
        art = art.crop(tuple(int(v) for v in sys.argv[3].split(",")))
    art = ImageOps.autocontrast(ImageOps.fit(art, SIZE, Image.LANCZOS), cutoff=(1, 1))
    tone = (np.asarray(art, float) / 255.0) ** 0.72
    y, x = np.mgrid[0:SIZE[1], 0:SIZE[0]].astype(float)
    u, v = (x + y) / np.sqrt(2.0) / DOT, (x - y) / np.sqrt(2.0) / DOT
    screen = 0.5 + 0.25 * (np.cos(2 * np.pi * u) + np.cos(2 * np.pi * v))
    ink = np.clip((screen - tone) * 3.0 + 0.5, 0.0, 1.0) * 0.9
    out = np.zeros((SIZE[1], SIZE[0], 4), np.uint8)
    out[..., :3] = INK
    out[..., 3] = (ink * 255).astype(np.uint8)
    folder = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "press")
    os.makedirs(folder, exist_ok=True)
    Image.fromarray(out).save(os.path.join(folder, name + ".png"))


if __name__ == "__main__":
    main()

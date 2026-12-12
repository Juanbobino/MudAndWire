#!/usr/bin/env python3
"""Builds assets/sprites/soldiers-march.png: soldiers marching with the rifle
sloped over the shoulder, for walking out of battle.

Each frame starts from one of the original walking frames (the stride, the
helmet, pack and pouches), takes the rifle out of the hands, and paints the
rifle at the slope on the near shoulder with the near arm holding the butt.
Prints the FRAME_VIEWBOX and FRAME_METRICS entries for config.gd.

Run from the godot folder:  python3 tools/make_march_sprites.py
"""
import math
from PIL import Image

SPRITES = "assets/sprites/"
PAD_TOP, PAD_LEFT, PAD_RIGHT = 8, 6, 2

TEAMS = {
    "blue": {
        "sheet": "soldiers-friendly.png",
        "frames": {"walk1": ([566, 75, 239, 334], [-7.846, -17.0, 24.329, 34.0]),
                   "walk2": ([1006, 75, 241, 334], [-8.202, -17.0, 24.533, 34.0])},
        "head_rows": 14, "slope": 55,
        "outline": (37, 35, 14), "cloth": (73, 69, 35), "shade": (51, 49, 22), "light": (98, 91, 49),
        "skin": (238, 214, 168), "skin_shade": (196, 174, 136),
    },
    "red": {
        "sheet": "soldiers-enemy.png",
        "frames": {"walk1": ([576, 56, 209, 366], [-6.231, -17.0, 19.415, 34.0]),
                   "walk2": ([1019, 56, 209, 366], [-6.277, -17.0, 19.415, 34.0])},
        "head_rows": 19,
        "outline": (41, 40, 39), "cloth": (91, 89, 87), "shade": (70, 68, 65), "light": (122, 120, 116),
        "skin": (246, 220, 186), "skin_shade": (182, 157, 124),
    },
}
WOOD, WOOD_LIGHT, WOOD_DARK = (126, 80, 40), (162, 110, 60), (88, 56, 28)
METAL, METAL_LIGHT, INK = (58, 58, 56), (104, 104, 100), (24, 22, 18)


def crop(sheet, vb):
    x0, y0 = math.floor(vb[0] / 4), math.floor(vb[1] / 4)
    x1, y1 = math.ceil((vb[0] + vb[2]) / 4), math.ceil((vb[1] + vb[3]) / 4)
    return sheet.crop((x0, y0, x1, y1)), (vb[0] / 4 - x0, vb[1] / 4 - y0)


def opaque(img, x, y):
    return 0 <= x < img.width and 0 <= y < img.height and img.getpixel((x, y))[3] > 110


def remove_rifle(img, team):
    """Clears the rifle and the hands holding it, ahead of the torso."""
    rights = []
    first = PAD_TOP + team["head_rows"] + 3
    for y in range(first, min(PAD_TOP + 50, img.height)):
        xs = [x for x in range(img.width) if opaque(img, x, y)]
        rights.append((y, max(xs) if xs else -1))
    torso = sorted(r for _, r in rights)[len(rights) // 3]
    band = [y for y, r in rights if r > torso + 5]
    top, bottom = min(band), max(band)
    for y in range(top - 1, bottom + 3):
        for x in range(torso + 2, img.width):
            img.putpixel((x, y), (0, 0, 0, 0))
        if opaque(img, torso + 1, y):
            img.putpixel((torso + 1, y), team["outline"] + (255,))
    # Hands left inside the torso become cloth.
    for y in range(top - 2, bottom + 6):
        for x in range(0, torso + 1):
            p = img.getpixel((x, y))
            if p[3] > 110 and p[0] > 150 and p[0] > p[2] + 30:
                img.putpixel((x, y), team["cloth"] + (255,))
    return torso, top


def paint_segment(img, a, b, width, colour, edge=None):
    """A thick line from a to b; `edge` draws a one-pixel outline round it."""
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    length2 = dx * dx + dy * dy
    r = width / 2.0
    reach = r + (1.0 if edge else 0.0)
    for y in range(int(min(ay, by) - reach - 1), int(max(ay, by) + reach + 2)):
        for x in range(int(min(ax, bx) - reach - 1), int(max(ax, bx) + reach + 2)):
            if not (0 <= x < img.width and 0 <= y < img.height):
                continue
            t = max(0.0, min(1.0, ((x + .5 - ax) * dx + (y + .5 - ay) * dy) / length2))
            d = math.hypot(x + .5 - (ax + dx * t), y + .5 - (ay + dy * t))
            if d <= r:
                img.putpixel((x, y), colour + (255,))
            elif edge and d <= reach and img.getpixel((x, y))[3] < 110:
                img.putpixel((x, y), edge + (255,))


def sloped_rifle(img, butt, angle, length):
    """The rifle at the slope: butt low in front, muzzle up and back."""
    ux, uy = -math.cos(angle), -math.sin(angle)
    at = lambda t: (butt[0] + ux * t, butt[1] + uy * t)
    # Outline pass first, then the parts from the muzzle down to the butt.
    paint_segment(img, at(0), at(5), 3.6, INK, INK)
    paint_segment(img, at(5), at(length * .62), 2.4, INK, INK)
    paint_segment(img, at(length * .62), at(length), 1.4, INK, INK)
    paint_segment(img, at(length * .62), at(length - .5), 1.0, METAL_LIGHT)
    paint_segment(img, at(length * .24), at(length * .62), 1.6, WOOD)
    paint_segment(img, at(length * .27), at(length * .6), .7, WOOD_LIGHT)
    paint_segment(img, at(length * .16), at(length * .26), 2.0, METAL)
    paint_segment(img, at(length * .2), at(length * .25), .8, METAL_LIGHT)
    paint_segment(img, at(.6), at(length * .16), 2.8, WOOD)
    paint_segment(img, at(1.4), at(length * .14), 1.0, WOOD_LIGHT)
    paint_segment(img, at(0), at(.8), 3.0, WOOD_DARK)
    return at


def near_arm(img, team, shoulder, elbow, hand):
    paint_segment(img, shoulder, elbow, 3.6, team["cloth"], team["outline"])
    paint_segment(img, elbow, hand, 3.2, team["cloth"], team["outline"])
    paint_segment(img, (shoulder[0] + .6, shoulder[1]), (elbow[0] + .6, elbow[1]), 1.0, team["light"])
    paint_segment(img, (elbow[0] - .8, elbow[1] + .4), (hand[0] - .8, hand[1]), 1.0, team["shade"])
    paint_segment(img, (hand[0] - .5, hand[1]), (hand[0] + 1.2, hand[1] + .4), 2.6, team["skin"], team["outline"])
    img.putpixel((int(hand[0]), int(hand[1] + 1.4)), team["skin_shade"] + (255,))


def march_frame(sheet, team, vb, metrics):
    base, shift = crop(sheet, vb)
    img = Image.new("RGBA", (base.width + PAD_LEFT + PAD_RIGHT, base.height + PAD_TOP), (0, 0, 0, 0))
    img.alpha_composite(base, (PAD_LEFT, PAD_TOP))
    torso, band_top = remove_rifle(img, team)
    head = img.crop((0, 0, img.width, PAD_TOP + team["head_rows"]))
    # Shoulder at the top front of the torso; butt held in front of the chest.
    shoulder = (torso - 2.5, PAD_TOP + team["head_rows"] + 4.0)
    hand = (torso + 2.5, band_top + 2.0)
    elbow = (torso + 1.5, (shoulder[1] + hand[1]) / 2.0 + 2.5)
    sloped_rifle(img, (hand[0] + 1.0, hand[1] + 2.5), math.radians(team.get("slope", 62)), 38.0)
    near_arm(img, team, shoulder, elbow, hand)
    # The helmet and face stay in front of the rifle.
    img.alpha_composite(Image.composite(head, Image.new("RGBA", head.size), head), (0, 0))
    k = (vb[3] / 4) / metrics[3]
    left = metrics[0] - (shift[0] + PAD_LEFT) / k
    top = metrics[1] - (shift[1] + PAD_TOP) / k
    return img, [round(left, 3), round(top, 3), round(img.width / k, 3), round(img.height / k, 3)]


def main():
    frames = []
    for team_key, team in TEAMS.items():
        sheet = Image.open(SPRITES + team["sheet"]).convert("RGBA")
        for i, (vb, metrics) in enumerate(team["frames"].values()):
            img, box = march_frame(sheet, team, vb, metrics)
            frames.append(("%s-march%d" % (team_key, i + 1), img, box))
    width = sum(f[1].width for f in frames) + 2 * len(frames)
    height = max(f[1].height for f in frames)
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    x = 0
    viewbox, placement = [], []
    for key, img, box in frames:
        out.alpha_composite(img, (x, 0))
        viewbox.append('"%s": [%d, 0, %d, %d]' % (key, x * 4, img.width * 4, img.height * 4))
        placement.append('"%s": [%s, %s, %s, %s]' % ((key,) + tuple(box)))
        x += img.width + 2
    out.save(SPRITES + "soldiers-march.png")
    print("FRAME_VIEWBOX:", ", ".join(viewbox))
    print("FRAME_METRICS:", ", ".join(placement))


if __name__ == "__main__":
    main()

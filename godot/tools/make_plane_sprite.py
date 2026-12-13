#!/usr/bin/env python3
"""Builds assets/sprites/plane.png: the spotter biplane crossing the sky, in
the pixel style of the soldier sheets (flat colours, a light and a shade,
a one-pixel ink outline round everything).

The battlefield camera looks down from the south at 52 degrees, so the plane
is drawn as that camera sees it flying level, east to west: mostly from
above, the wings spread north and south (foreshortened by sin 52), the upper
wing standing a little north of the lower one, a sliver of the fuselage's
south side below its top, the fin rising above the tail.

Three frames side by side, each W x H: the plane facing right with its
propeller in two positions, then its shadow on the ground (the same
foreshortened silhouette, soft and dark).

Run from the godot folder:  python3 tools/make_plane_sprite.py
"""
from PIL import Image

W, H = 76, 62
INK = (30, 28, 20)
CANVAS = (176, 164, 128)       # doped linen
CANVAS_LIGHT = (205, 194, 156)
CANVAS_SHADE = (132, 122, 92)
OLIVE = (98, 96, 58)           # painted top surfaces and cowling
OLIVE_LIGHT = (126, 122, 76)
METAL = (86, 86, 80)
METAL_LIGHT = (140, 138, 128)
WOOD = (122, 82, 44)
WOOD_LIGHT = (164, 116, 66)
TYRE = (40, 38, 32)
SKIN = (222, 190, 150)
LEATHER = (92, 64, 40)
RED, WHITE, BLUE = (164, 44, 36), (226, 222, 206), (52, 72, 120)


def rect(img, x0, y0, x1, y1, colour):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if 0 <= x < img.width and 0 <= y < img.height:
                img.putpixel((x, y), colour + (255,))


def line(img, a, b, colour):
    (x0, y0), (x1, y1) = a, b
    steps = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(steps + 1):
        x = round(x0 + (x1 - x0) * i / steps)
        y = round(y0 + (y1 - y0) * i / steps)
        img.putpixel((x, y), colour + (255,))


def outline(img):
    """A one-pixel ink edge round every opaque shape."""
    out = img.copy()
    for y in range(img.height):
        for x in range(img.width):
            if img.getpixel((x, y))[3] > 0:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < img.width and 0 <= ny < img.height and img.getpixel((nx, ny))[3] > 0:
                    out.putpixel((x, y), INK + (255,))
                    break
    return out


YC = 33            # screen row of the fuselage's top centre line
UPPER = 6          # the upper wing stands this many rows north of the lower


def roundel(img, x, y):
    rect(img, x - 2, y - 2, x + 2, y + 2, BLUE)
    rect(img, x - 1, y - 1, x + 1, y + 1, WHITE)
    img.putpixel((x, y), RED + (255,))


def plane(prop):
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # Lower wing first: only its southern edge shows from under the upper.
    rect(img, 40, YC - 21, 51, YC + 22, OLIVE)
    rect(img, 40, YC + 21, 51, YC + 22, CANVAS_SHADE)
    # Tailplane, on top of the rear fuselage.
    rect(img, 5, YC - 9, 13, YC + 9, OLIVE)
    rect(img, 5, YC - 9, 13, YC - 9, OLIVE_LIGHT)
    # Fuselage: its top (doped linen) and, below, the sliver of its south side.
    for x in range(6, 59):
        t = (x - 6) / 52.0
        half = round(1 + 2 * t)
        side = round(2 + 2 * t)
        rect(img, x, YC - half, x, YC + half, CANVAS)
        img.putpixel((x, YC - half), CANVAS_LIGHT + (255,))
        rect(img, x, YC + half + 1, x, YC + half + side, CANVAS_SHADE)
    line(img, (12, YC + 4), (30, YC + 5), WOOD)
    # Fin and rudder rising above the tail, with the national stripes.
    rect(img, 4, YC - 7, 9, YC - 1, CANVAS)
    rect(img, 4, YC - 7, 5, YC - 1, BLUE)
    rect(img, 6, YC - 7, 7, YC - 1, WHITE)
    rect(img, 8, YC - 7, 9, YC - 1, RED)
    # Cockpits seen from above: the observer behind, the pilot under the wing's edge.
    rect(img, 28, YC - 2, 31, YC + 2, METAL)
    rect(img, 29, YC - 1, 30, YC + 1, LEATHER)
    rect(img, 34, YC - 2, 37, YC + 2, METAL)
    rect(img, 35, YC - 1, 36, YC + 1, LEATHER)
    # The wheels just showing below the body.
    rect(img, 49, YC + 7, 53, YC + 9, TYRE)
    # Upper wing over everything, with its roundels near the tips.
    top = YC - UPPER
    rect(img, 38, top - 24, 50, top + 24, OLIVE)
    rect(img, 38, top - 24, 50, top - 23, OLIVE_LIGHT)
    rect(img, 50, top - 24, 50, top + 24, OLIVE_LIGHT)
    rect(img, 38, top + 24, 50, top + 24, CANVAS_SHADE)
    for k in range(-20, 21, 5):
        rect(img, 39, top + k, 49, top + k, OLIVE_LIGHT if k % 2 else OLIVE)
    roundel(img, 44, top - 17)
    roundel(img, 44, top + 17)
    # Engine cowling and the propeller hub.
    rect(img, 57, YC - 3, 63, YC + 5, OLIVE)
    rect(img, 57, YC - 3, 63, YC - 3, OLIVE_LIGHT)
    rect(img, 64, YC - 1, 65, YC + 3, METAL)
    # The propeller, turning across the line of flight: blades, then a blur.
    if prop == 0:
        rect(img, 66, YC - 9, 67, YC, WOOD)
        rect(img, 66, YC + 3, 67, YC + 11, WOOD)
        rect(img, 66, YC - 9, 66, YC - 1, WOOD_LIGHT)
    else:
        for y in range(YC - 8, YC + 12, 2):
            img.putpixel((67, y), WOOD_LIGHT + (255,))
        rect(img, 66, YC, 67, YC + 2, WOOD)
    return outline(img)


def shadow():
    """The plane's silhouette as it falls on the mud, soft-edged."""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    solid = Image.new("L", (W, H), 0)
    def fill(x0, y0, x1, y1):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                solid.putpixel((x, y), 255)
    fill(6, YC - 3, 64, YC + 3)       # body
    fill(39, YC - 24, 51, YC + 24)    # wings (span across, foreshortened)
    fill(5, YC - 9, 13, YC + 9)       # tailplane
    for y in range(H):
        for x in range(W):
            # A one-pixel feather: edge pixels half strength.
            v = solid.getpixel((x, y))
            if not v:
                continue
            edge = any(not (0 <= x + dx < W and 0 <= y + dy < H) or not solid.getpixel((x + dx, y + dy))
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            img.putpixel((x, y), (20, 18, 12, 90 if edge else 170))
    return img


def main():
    out = Image.new("RGBA", (W * 3, H), (0, 0, 0, 0))
    out.alpha_composite(plane(0), (0, 0))
    out.alpha_composite(plane(1), (W, 0))
    out.alpha_composite(shadow(), (W * 2, 0))
    out.save("assets/sprites/plane.png")


if __name__ == "__main__":
    main()

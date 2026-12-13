#!/usr/bin/env python3
"""Builds assets/sprites/plane.png: the spotter biplane crossing the sky, in
the pixel style of the soldier sheets (flat colours, a light and a shade,
a one-pixel ink outline round everything).

Three frames side by side, each W x H: the plane side-on facing right with
its propeller in two positions, then its shadow as seen on the ground (a soft
dark top-down silhouette).

Run from the godot folder:  python3 tools/make_plane_sprite.py
"""
from PIL import Image

W, H = 76, 34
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


def plane(prop):
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # Tail: fin and rudder with the national stripes, the tailplane.
    rect(img, 4, 7, 9, 15, CANVAS)
    rect(img, 4, 7, 5, 15, BLUE)
    rect(img, 6, 7, 7, 15, WHITE)
    rect(img, 8, 7, 9, 15, RED)
    rect(img, 3, 17, 16, 18, CANVAS_SHADE)
    # Fuselage, tapering from the cowling back to the tail.
    for x in range(6, 58):
        t = (x - 6) / 52.0
        top = round(16 - 4 * t)
        bottom = round(19 + 4 * t)
        rect(img, x, top, x, bottom, CANVAS)
        img.putpixel((x, top), CANVAS_LIGHT + (255,))
        img.putpixel((x, bottom), CANVAS_SHADE + (255,))
    # Fuselage roundel and a longeron line.
    rect(img, 30, 15, 34, 19, BLUE)
    rect(img, 31, 16, 33, 18, WHITE)
    img.putpixel((32, 17), RED + (255,))
    line(img, (12, 17), (28, 16), CANVAS_SHADE)
    # Cockpits: the pilot and the observer in leather helmets.
    rect(img, 40, 10, 42, 12, LEATHER)
    rect(img, 41, 11, 42, 12, SKIN)
    rect(img, 47, 9, 49, 11, LEATHER)
    rect(img, 48, 10, 49, 11, SKIN)
    rect(img, 39, 12, 51, 12, METAL)
    # Engine cowling and the propeller hub.
    rect(img, 58, 11, 64, 23, OLIVE)
    rect(img, 58, 11, 64, 12, OLIVE_LIGHT)
    rect(img, 60, 14, 63, 15, METAL_LIGHT)
    rect(img, 65, 15, 66, 19, METAL)
    # Wings side-on: the upper plane over the cockpit, the lower under the body.
    rect(img, 36, 4, 62, 6, OLIVE)
    rect(img, 36, 4, 62, 4, OLIVE_LIGHT)
    rect(img, 38, 23, 60, 25, OLIVE)
    rect(img, 38, 25, 60, 25, CANVAS_SHADE)
    # Interplane and cabane struts, and the bracing wires.
    for x in (40, 58):
        line(img, (x, 7), (x, 22), WOOD)
    line(img, (52, 7), (55, 11), WOOD)
    line(img, (41, 8), (57, 22), METAL_LIGHT)
    # Undercarriage: V legs, axle and wheel.
    line(img, (50, 24), (53, 30), WOOD)
    line(img, (57, 24), (54, 30), WOOD)
    rect(img, 51, 29, 56, 32, TYRE)
    rect(img, 53, 30, 54, 31, METAL_LIGHT)
    rect(img, 6, 20, 7, 22, WOOD)
    # The propeller: blades up-and-down, then a blur of the turning disc.
    if prop == 0:
        rect(img, 67, 6, 68, 16, WOOD)
        rect(img, 67, 18, 68, 28, WOOD)
        rect(img, 67, 6, 67, 15, WOOD_LIGHT)
    else:
        for y in range(8, 27, 2):
            img.putpixel((68, y), WOOD_LIGHT + (255,))
        rect(img, 67, 16, 68, 18, WOOD)
    return outline(img)


def shadow():
    """The cross of wings and body as it falls on the mud, soft-edged."""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    solid = Image.new("L", (W, H), 0)
    def fill(x0, y0, x1, y1):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                solid.putpixel((x, y), 255)
    fill(10, 15, 64, 18)   # body
    fill(40, 2, 52, 31)    # wings (span across)
    fill(4, 11, 12, 22)    # tailplane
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

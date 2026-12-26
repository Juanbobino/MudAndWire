"""Builds assets/sprites/machine-gun-wreck.png: the machine gun knocked out.

The barrel has come down nose first with its water jacket burst open, two of
the tripod's legs have buckled, and the ammunition box lies tipped over with
its belt in the mud. Same view, scale, colours and pixel size as
machine-gun.png, facing right, its lowest edge on the ground.
Run: python3 tools/make_gun_wreck_sprite.py (from godot/).
"""
import math

from PIL import Image

W, H, CELL = 67, 31, 5
INK = (20, 19, 14)
JACKET = [(112, 104, 66), (90, 82, 53), (60, 55, 34), (43, 40, 26)]
BURNT = [(58, 52, 40), (44, 39, 31), (34, 30, 24), (27, 24, 19)]
STEEL = [(78, 75, 62), (61, 57, 45), (46, 43, 34), (34, 32, 25)]
LEG = [(82, 74, 49), (68, 60, 40), (50, 45, 29)]
WOOD = [(120, 88, 56), (100, 81, 51), (74, 54, 35)]
BRASS = [(176, 143, 76), (139, 121, 74), (104, 84, 48)]
HOLE = (13, 12, 10)

art = {}


def part(cells):
    """Lays one piece over the picture with its own dark edge."""
    for (x, y) in cells:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (x + dx, y + dy) not in cells:
                art[(x + dx, y + dy)] = INK
    art.update(cells)


def tube(a, b, half, shades, start=0.0, end=1.0, paint=None):
    """A round bar from a to b, lit from above."""
    length = math.dist(a, b)
    ux, uy = (b[0] - a[0]) / length, (b[1] - a[1]) / length
    if ux < 0:
        nx, ny = uy, -ux
    else:
        nx, ny = -uy, ux
    cells = {}
    for y in range(-2, H + 2):
        for x in range(-2, W + 2):
            dx, dy = x - a[0], y - a[1]
            along, across = (dx * ux + dy * uy) / length, dx * nx + dy * ny
            if start <= along <= end and abs(across) <= half:
                tone = min(len(shades) - 1, int((across + half) / (2 * half + 0.01) * len(shades)))
                colour = shades[tone]
                if paint:
                    colour = paint(along, across, tone, colour)
                if colour:
                    cells[(x, y)] = colour
    part(cells)


def jacket(along, across, tone, colour):
    # Burst open on top about half way: torn edges, scorched all round.
    tear = 0.1 - 0.035 * (across + 3.0) + (0.025 if round(across) % 2 else 0.0)
    off = abs(along - 0.5)
    if across < 1.8 and off < tear:
        return HOLE
    if off < tear + 0.09:
        return BURNT[tone]
    if 0.1 < along < 0.13 or 0.9 < along < 0.93:
        return JACKET[3]
    return colour


def build():
    # The far leg, still standing, and the hub it holds.
    tube((32, 21), (24, 29), 1.0, LEG)
    tube((22, 29), (26, 29), 0.6, LEG)
    # The near leg buckled at the knee.
    tube((34, 22), (41, 24), 1.0, LEG)
    tube((41, 24), (38, 29), 1.0, LEG)
    # The third, torn off and lying in front.
    tube((44, 29), (56, 27.5), 0.9, LEG)
    # Barrel and jacket, nose down in the mud.
    tube((58, 25.6), (63, 27.6), 0.9, STEEL)
    tube((28, 14.2), (58, 25.2), 3.3, JACKET, paint=jacket)
    # The torn metal peeled up and back.
    tube((41.4, 15.6), (39.6, 12), 0.8, BURNT)
    tube((48.4, 18.2), (51.4, 15), 0.8, BURNT)
    tube((29, 14.6), (31, 15.3), 3.9, JACKET)
    tube((56, 24.4), (58, 25.1), 3.9, JACKET)
    # The receiver tipped back over the hub, its lid sprung open.
    tube((29, 20.5), (37, 20.5), 1.6, LEG)
    tube((19, 11), (28, 14.2), 3.4, STEEL)
    tube((22, 8.6), (26, 3.6), 0.8, STEEL)
    # One grip left whole, the other snapped short.
    tube((16.6, 7.6), (14, 15), 1.0, WOOD)
    tube((12, 6.6), (11, 9), 1.0, WOOD)
    tube((11.6, 6), (18, 8.4), 0.6, STEEL)
    # The box on its side, lid hanging.
    tube((3, 25), (12, 25), 3.6, WOOD)
    for y in range(22, 29):
        art[(6, y)] = WOOD[2]
    tube((13.5, 22), (16, 28), 0.7, WOOD)
    # The belt run out along the ground, and spent cases.
    line = [(14, 29), (15, 28), (16, 29), (17, 29), (18, 28), (19, 28), (20, 29), (21, 29)]
    belt = {}
    for i, (x, y) in enumerate(line):
        belt[(x, y)] = BRASS[i % 2]
        belt[(x, y - 1)] = BRASS[2]
    part(belt)
    for x, y in ((29, 29), (31, 28), (41, 29)):
        art[(x, y)] = BRASS[0]
        art[(x + 1, y)] = BRASS[2]


def main():
    build()
    image = Image.new("RGBA", (W, H))
    for (x, y), colour in art.items():
        if 0 <= x < W and 0 <= y < H:
            image.putpixel((x, y), colour + (255,))
    image.resize((W * CELL, H * CELL), Image.NEAREST).save("assets/sprites/machine-gun-wreck.png")


main()

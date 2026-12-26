"""Builds assets/sprites/colonel.png: the colonel's face, turned toward the line.

Five 40x42 frames side by side, from delighted to furious (Standing.MOODS).
He is drawn once, in the soldiers' flat palette with a dark outline; only the
brows, eyes, moustache, mouth and the colour of his cheeks change.
Run: python3 tools/make_colonel_sprite.py (from godot/).
"""
from PIL import Image, ImageDraw

W, H = 40, 42
INK = (23, 21, 16, 255)
HAIR, HAIR_LIGHT = (52, 37, 25, 255), (88, 63, 40, 255)
SKIN = [((226, 184, 146), (190, 143, 107), (241, 207, 172))] * 3 + [
    ((213, 176, 143), (176, 136, 105), (229, 198, 166)),
    ((214, 126, 96), (172, 84, 64), (232, 155, 121)),
]
CLOTH, CLOTH_DARK, CLOTH_LIGHT = (72, 73, 38, 255), (48, 50, 27, 255), (98, 97, 53, 255)
GOLD, GOLD_DARK, RED = (201, 164, 82, 255), (135, 104, 48, 255), (134, 45, 35, 255)
WHITE, TEETH = (238, 228, 205, 255), (240, 232, 212, 255)


def outline(im: Image.Image) -> None:
    """A one-pixel dark edge round everything drawn, like the soldiers'."""
    src = im.copy().load()
    px = im.load()
    for y in range(H):
        for x in range(W):
            if src[x, y][3] == 0 and any(0 <= x + i < W and 0 <= y + j < H and src[x + i, y + j][3]
                                         for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = INK


def bust(d: ImageDraw.ImageDraw, skin, shade, light) -> None:
    # Shoulders with braided straps, the stiff collar and a chain of office.
    d.polygon([(2, 41), (3, 37), (11, 33), (28, 33), (36, 37), (37, 41)], fill=CLOTH)
    d.line([(4, 38), (11, 34)], fill=GOLD)
    d.line([(4, 39), (11, 35)], fill=GOLD_DARK)
    d.line([(29, 34), (35, 37)], fill=GOLD)
    d.line([(29, 35), (35, 38)], fill=GOLD_DARK)
    d.polygon([(11, 29), (27, 31), (28, 36), (22, 37), (11, 35)], fill=RED)
    d.line([(11, 30), (21, 33), (27, 32)], fill=GOLD)
    for x, y in ((13, 32), (15, 34), (17, 33), (19, 35), (25, 34)):
        d.point((x, y), fill=GOLD)
    d.line([(22, 34), (22, 41)], fill=CLOTH_DARK)
    for x, y in ((12, 37), (14, 39), (16, 41), (30, 37), (28, 39)):
        d.point((x, y), fill=GOLD)
    d.rectangle((29, 40, 34, 41), fill=WHITE)
    d.point([(31, 40), (31, 41), (33, 41)], fill=RED)
    # Neck, and the head turned three-quarters to the right.
    d.rectangle((14, 26, 25, 30), fill=shade)
    d.polygon([(11, 10), (14, 5), (25, 4), (30, 8), (31, 14), (31, 24), (28, 29), (23, 31), (17, 29), (12, 23)], fill=skin)
    d.polygon([(11, 14), (14, 14), (14, 22), (18, 28), (17, 29), (12, 23)], fill=shade)
    d.line([(20, 7), (26, 7)], fill=light)
    d.line([(21, 8), (25, 8)], fill=light)
    d.rectangle((22, 29, 26, 29), fill=light)
    # His near ear.
    d.rectangle((9, 14, 11, 19), fill=skin)
    d.rectangle((10, 15, 10, 18), fill=shade)
    # Hair brushed up and over, thick at the side.
    d.polygon([(10, 13), (9, 8), (12, 3), (19, 1), (27, 1), (31, 5), (31, 9), (28, 5), (21, 5), (16, 7), (14, 13), (13, 15), (11, 14)], fill=HAIR)
    d.line([(13, 5), (18, 3), (26, 2)], fill=HAIR_LIGHT)
    d.line([(12, 8), (15, 6)], fill=HAIR_LIGHT)
    # The nose, seen from the side of the turn.
    d.line([(27, 14), (28, 18), (29, 20)], fill=light)
    d.line([(26, 15), (26, 19)], fill=shade)
    d.line([(26, 21), (29, 21)], fill=shade)


def eye(d, x, y, lids: str, skin, shade) -> None:
    if lids == "smile":  # creased shut with pleasure
        d.line([(x, y + 1), (x + 1, y), (x + 2, y), (x + 3, y + 1)], fill=INK)
        return
    d.rectangle((x, y, x + 3, y + 1), fill=WHITE)
    d.rectangle((x + 2, y, x + 2, y + 1), fill=INK)
    d.line([(x, y - 1), (x + 3, y - 1)], fill=INK if lids != "sad" else shade)
    if lids == "sad":
        d.line([(x, y), (x + 3, y)], fill=shade)
        d.point([(x, y + 2), (x + 1, y + 3), (x + 2, y + 3)], fill=shade)
    if lids == "wide":
        d.rectangle((x, y - 1, x + 3, y + 1), fill=WHITE)
        d.rectangle((x + 2, y, x + 2, y), fill=INK)


def moustache(d, tips: int, drop: int) -> None:
    """Waxed points: tips up when he is pleased, hanging when he is not."""
    y = 23 + drop
    d.polygon([(26, y - 1), (20, y), (15, y + 1), (15, y + 2), (21, y + 2), (26, y + 1)], fill=HAIR)
    d.polygon([(27, y - 1), (31, y), (32, y + 1), (29, y + 2), (27, y + 1)], fill=HAIR)
    bend = y + 1 - tips // 3
    d.line([(17, y + 1), (14, bend), (12, y - tips)], fill=HAIR)
    d.line([(17, y + 2), (13, bend + (1 if tips > 0 else 0)), (13, y - tips)], fill=HAIR)
    d.line([(31, y + 1), (34, bend), (35, y - tips)], fill=HAIR)
    d.line([(31, y), (34, bend - 1)], fill=HAIR)
    d.line([(20, y), (25, y - 1)], fill=HAIR_LIGHT)


def frame(mood: int) -> Image.Image:
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    skin, shade, light = (c + (255,) for c in SKIN[mood])
    bust(d, skin, shade, light)
    lx, rx, ey = 17, 28, 15
    if mood == 0:
        eye(d, lx, ey, "smile", skin, shade)
        eye(d, rx, ey, "smile", skin, shade)
        d.line([(16, 11), (18, 10), (21, 11)], fill=HAIR)
        d.line([(27, 11), (29, 10), (30, 10)], fill=HAIR)
        d.rectangle((15, 19, 17, 20), fill=(222, 146, 116, 255))
        d.polygon([(20, 25), (30, 25), (28, 28), (22, 28)], fill=(96, 34, 28, 255))
        d.rectangle((21, 25, 29, 26), fill=TEETH)
        moustache(d, 6, -1)
    elif mood == 1:
        eye(d, lx, ey, "open", skin, shade)
        eye(d, rx, ey, "open", skin, shade)
        d.line([(16, 12), (18, 11), (21, 12)], fill=HAIR)
        d.line([(27, 12), (29, 11), (31, 12)], fill=HAIR)
        d.line([(21, 26), (23, 27), (27, 27), (29, 26)], fill=(124, 62, 48, 255))
        moustache(d, 5, 0)
    elif mood == 2:
        eye(d, lx, ey, "open", skin, shade)
        eye(d, rx, ey, "open", skin, shade)
        d.line([(16, 12), (21, 12)], fill=HAIR)
        d.line([(27, 12), (31, 12)], fill=HAIR)
        d.line([(22, 27), (28, 27)], fill=(124, 62, 48, 255))
        moustache(d, 3, 0)
    elif mood == 3:
        eye(d, lx, ey, "sad", skin, shade)
        eye(d, rx, ey, "sad", skin, shade)
        d.line([(16, 14), (18, 12), (21, 10)], fill=HAIR)
        d.line([(27, 10), (29, 12), (31, 13)], fill=HAIR)
        d.line([(21, 28), (23, 27), (27, 27), (29, 28)], fill=(112, 58, 46, 255))
        moustache(d, -4, 0)
    else:
        eye(d, lx, ey, "wide", skin, shade)
        eye(d, rx, ey, "wide", skin, shade)
        for dy in (0, 1):
            d.line([(16, 10 + dy), (22, 13 + dy)], fill=HAIR)
            d.line([(26, 13 + dy), (31, 10 + dy)], fill=HAIR)
        d.line([(24, 10), (24, 12)], fill=shade)
        d.line([(20, 8), (26, 8)], fill=shade)
        d.polygon([(20, 25), (30, 25), (29, 29), (21, 29)], fill=(74, 22, 18, 255))
        d.line([(21, 25), (29, 25)], fill=TEETH)
        d.line([(22, 29), (28, 29)], fill=TEETH)
        moustache(d, 4, -1)
    outline(im)
    return im


def main() -> None:
    sheet = Image.new("RGBA", (W * 5, H), (0, 0, 0, 0))
    for mood in range(5):
        sheet.paste(frame(mood), (W * mood, 0))
    sheet.save("assets/sprites/colonel.png")


if __name__ == "__main__":
    main()

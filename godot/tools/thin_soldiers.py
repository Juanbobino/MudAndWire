#!/usr/bin/env python3
"""Draws thin soldiers of five armies, built like the ones in the game: the same
height, the same narrow body and stick legs, the same dark line and pale face.
SUGGESTIONS ONLY: nothing in the game reads these (assets/soldiers/README.md).

    python3 tools/thin_soldiers.py                 every kit, and thin_overview.png
    python3 tools/thin_soldiers.py french          only these, and the overview

Each kit gets one sheet, assets/soldiers/thin_KIT.png, at the size of the game's
own sheets (assets/sprites/soldiers-friendly.png): one cell of CELL for each of
POSES. In a cell, (LEFT, TOP) is the corner of the game's own standing picture,
and the soles are 84 rows below it.

As the game's pictures were, a man is drawn large from plain shapes (UP times)
and brought down. All places below are in pixels of the finished picture.
"""
import os
import sys
from multiprocessing import Pool
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "soldiers")
UP = 8
LEFT, TOP = 14, 14
CELL = (88, 100)
POSES = ["aim", "slope"]
INK = "#1b1a0f"

# Dark, middle and light of each stuff.
STUFF = {
    "khaki": ("#33301a", "#4a4726", "#625e33"),
    "khaki_brown": ("#352d1a", "#4f4427", "#695b35"),
    "web": ("#565230", "#7a7544", "#948d56"),
    "brodie": ("#2c3818", "#3c4c20", "#4b5f28"),
    "sacking": ("#4a3f27", "#6a5b39", "#83724a"),
    "jerkin": ("#3a2616", "#563a22", "#704e30"),
    "grey": ("#343634", "#4b4e4b", "#646763"),
    "steel": ("#2d3433", "#424b48", "#58635e"),
    "cover": ("#443d28", "#625940", "#7c7254"),
    "blue": ("#364350", "#4d6072", "#677d90"),
    "steel_blue": ("#323e4a", "#475867", "#5f7383"),
    "green": ("#3b3f22", "#555a32", "#6e7344"),
    "trousers": ("#2f321c", "#43472a", "#565b38"),
    "coat": ("#4a4334", "#686049", "#827a60"),
    "sand": ("#4c4025", "#6e5e38", "#8a784b"),
    "wrap": ("#574a2c", "#7d6c44", "#99875a"),
    "leather": ("#3a2012", "#5a341d", "#74472a"),
    "hide": ("#40291a", "#5d3f29", "#785639"),
    "boot": ("#141410", "#1e1e19", "#2a2a24"),
    "wood": ("#4a2a12", "#6e421c", "#875527"),
    "metal": ("#1d1f20", "#2b2e30", "#404446"),
    "skin": ("#c8a47c", "#eed2a4", "#fbe6c0"),
    "brass": ("#6b5a1e", "#a08a30", "#c8ae44"),
    "red": ("#4a1512", "#74201a", "#8e2a22"),
    "hair": ("#1c140c", "#2a1e12", "#38291a"),
}


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], float)


class Man:
    """One picture in the making. Every part is a filled shape with the light on
    its middle, a little to the left, and most have the dark line around them."""

    def __init__(self):
        size = (CELL[1] * UP, CELL[0] * UP)
        self.colour = np.zeros(size + (3,)) + rgb(INK)
        self.cover = np.zeros(size, bool)

    def part(self, stuff, *shapes, line=1.1, flat=False):
        """Shapes: a list of corners, or (points, width) for a limb, or
        ("o", x0, y0, x1, y1) for an oval."""
        picture = Image.new("1", (CELL[0] * UP, CELL[1] * UP))
        d = ImageDraw.Draw(picture)
        at = lambda p: ((p[0] + LEFT) * UP, (p[1] + TOP) * UP)
        for s in shapes:
            if s[0] == "o":
                d.ellipse(at(s[1:3]) + at(s[3:5]), fill=1)
            elif isinstance(s, tuple):
                points, wide = [at(p) for p in s[0]], s[1] * UP
                d.line(points, fill=1, width=round(wide))
                for x, y in points[(0 if len(s) < 3 else 1):]:
                    d.ellipse((x - wide / 2, y - wide / 2, x + wide / 2, y + wide / 2), fill=1)
            else:
                d.polygon([at(p) for p in s], fill=1)
        mask = np.array(picture)
        if line:
            ring = ndimage.distance_transform_edt(~mask) <= line * UP
            self.colour[ring] = rgb(INK)
            self.cover |= ring
        self.cover |= mask
        dark, middle, light = (rgb(c) for c in STUFF[stuff])
        if flat:
            self.colour[mask] = middle
            return
        # How far in from the edge, seen from the upper left.
        deep = ndimage.distance_transform_edt(mask)
        deep = np.where(mask, np.minimum(deep, np.roll(np.roll(deep, -UP // 2, 0), -UP // 2, 1) + UP * 0.3), 0) / UP
        tone = np.clip(deep / min(max(deep.max(), 0.6), 2.6), 0, 1)[..., None]
        shade = np.where(tone < 0.5, dark + (middle - dark) * tone * 2, middle + (light - middle) * (tone * 2 - 1))
        self.colour[mask] = shade[mask]

    def mark(self, stuff, *shapes):
        """A detail with no line of its own."""
        self.part(stuff, *shapes, line=0, flat=True)

    def done(self):
        a = self.cover[..., None] * 255.0
        big = np.concatenate([self.colour * self.cover[..., None], a], -1)
        small = big.reshape(CELL[1], UP, CELL[0], UP, 4).mean((1, 3))
        alpha = small[..., 3:] / 255.0
        small[..., :3] = np.where(alpha > 0, small[..., :3] / np.maximum(alpha, 1e-6), 0)
        return Image.fromarray(np.clip(small + 0.5, 0, 255).astype(np.uint8), "RGBA")


def box(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


# ---------- the same man under every uniform ----------

def legs(m, cloth, below, wound):
    """Straight thin legs; below the knee puttees (wound) or high boots."""
    for x in (11.2, 17.0):
        m.part(cloth, [(x - 2.0, 42), (x + 2.0, 42), (x + 1.8, 57), (x - 1.6, 57)])
    for x, toe in ((11.0, -1), (17.2, 1)):
        if wound:
            m.part(below, box(x - 1.1, 57, x + 1.1, 79))
            for y in range(60, 79, 5):
                m.mark("khaki", [(x - 1.1, y + 1.0), (x + 1.1, y), (x + 1.1, y + 0.8), (x - 1.1, y + 1.8)])
        else:
            m.part(below, [(x - 1.4, 58), (x + 1.4, 58), (x + 1.1, 79), (x - 1.1, 79)])
        # The feet turned out, as the game's men stand.
        m.part("boot", [(x - toe * 1.3, 79.3), (x + toe * 1.4, 79.3), (x + toe * 4.4, 81.4), (x + toe * 4.4, 82.9), (x - toe * 1.3, 82.9)])


def torso(m, cloth, long=43.5):
    m.part(cloth, [(8.4, 15.5), (17.5, 15.0), (19.0, 19), (18.8, 33), (19.4, long), (8.4, long), (8.8, 33), (7.6, 20)])


def head(m, collar):
    m.part(collar, box(11.6, 13.5, 17.4, 17))
    m.part("hair", box(11.2, 7, 14.2, 13.6))
    m.part("skin", [(12.8, 7), (18.9, 7), (18.9, 10.6), (19.6, 11.6), (18.9, 12.2), (18.4, 14.6), (13.8, 14.6), (12.8, 12.6)])
    m.mark("boot", box(16.0, 9.0, 17.2, 11.2))
    m.mark("boot", box(18.4, 9.0, 19.2, 10.6))
    m.mark("hair", box(12.6, 7, 13.7, 11.4))


def rifle(m, pose, wood_to, muzzle):
    """Levelled, or at the slope: the same rifle, turned."""
    if pose == "aim":
        put = lambda *p: [(x, y) for x, y in p]
    else:
        a = np.radians(-131)
        put = lambda *p: [(24.4 + (x - 14) * np.cos(a) + (y - 16) * np.sin(a), 32.4 + (x - 14) * np.sin(a) - (y - 16) * np.cos(a)) for x, y in p]
        wood_to, muzzle = wood_to - 3, muzzle - 3
    m.part("metal", put((24, 13.6), (muzzle, 13.6), (muzzle, 14.8), (24, 15.4)), line=0.8)
    m.part("wood", put((13.5, 15.8), (23, 14.6), (wood_to, 14.6), (wood_to, 16.4), (25, 16.8), (13.5, 19.6)), line=0.8)
    m.part("metal", put((26, 12.6), (28.5, 12.6), (28.5, 14.6), (26, 14.6)), line=0)
    m.part("metal", put((muzzle - 2.4, 12.2), (muzzle - 1.2, 12.2), (muzzle - 1.2, 14), (muzzle - 2.4, 14)), line=0)


def arms(m, pose, cloth, cuff=None):
    if pose == "aim":
        m.part(cloth, ([(17.5, 21), (25.5, 25.0), (31.5, 20.0)], 3.0))
        m.part("skin", box(31.6, 15.8, 34.6, 19.0), line=0.7)
        m.part(cloth, ([(10.4, 19), (13.2, 25.6), (19.8, 20.6)], 3.6))
        m.part("skin", box(20.4, 16.4, 23.8, 19.6), line=0.7)
    else:
        m.part(cloth, ([(10.4, 19), (10.6, 30.6), (20.0, 30.8)], 3.6))
        m.part("skin", box(21.0, 28.8, 24.6, 32.0), line=0.7)
    if cuff:
        spot = [(17.2, 21.2), (18.8, 23.6), (17.6, 24.4), (16.0, 22.0)] if pose == "aim" else box(18.0, 29, 19.4, 32.6)
        m.mark(cuff, spot)


def pack(m, stuff, x=1.6, top=17, foot=30):
    m.part(stuff, [(x + 1, top), (7.6, top), (7.6, foot), (x + 0.6, foot), (x, top + 3)])


def belt(m, stuff, y=33.4):
    m.part(stuff, box(8.8, y, 18.9, y + 1.8), line=0.5)


# ---------- the uniforms ----------

def british_1(m, pose):
    pack(m, "web", 2.2, 17, 28)
    legs(m, "khaki", "khaki_brown", True)
    torso(m, "khaki")
    m.mark("web", [(9.2, 16), (10.8, 16), (17.6, 33), (16.0, 33)])
    belt(m, "web")
    m.part("web", box(8.8, 35.6, 12.6, 39.4), box(15.2, 35.6, 19.0, 39.4), line=0.8)
    if pose == "slope":
        rifle(m, pose, 46, 55)
    head(m, "khaki")
    brodie(m, "brodie")
    if pose == "aim":
        rifle(m, pose, 46, 55)
    arms(m, pose, "khaki")


def brodie(m, stuff):
    m.part(stuff, [(3.6, 7.6), (8.0, 5.0), (10.2, 1.8), (13.0, 0.9), (17.4, 0.9), (20.2, 1.8), (22.0, 5.0), (26.2, 7.6), (25.6, 8.4), (4.2, 8.4)])


def british_2(m, pose):
    m.part("web", box(3.4, 32, 8.4, 39))
    legs(m, "khaki", "khaki_brown", True)
    torso(m, "khaki")
    # A leather jerkin, open at the neck; the gas bag hangs behind.
    m.part("jerkin", [(9.2, 16), (17.4, 16), (18.6, 20), (18.8, 41), (8.6, 41), (8.2, 20)], line=0.6)
    for y in (24.5, 28.5, 36.8):
        m.mark("brass", box(16.2, y, 17.2, y + 1.0))
    belt(m, "web", 32.4)
    if pose == "slope":
        rifle(m, pose, 46, 55)
    head(m, "khaki")
    brodie(m, "sacking")
    for a, b in (((8, 6.6), (12, 2.2)), ((13, 7.4), (17, 1.6)), ((18.6, 7.2), (20.6, 3.8))):
        m.mark("jerkin", ([a, b], 0.5))
    if pose == "aim":
        rifle(m, pose, 46, 55)
    arms(m, pose, "khaki")


def german_1(m, pose):
    m.part("cover", box(3.4, 34, 8.4, 39.6))
    legs(m, "grey", "boot", False)
    torso(m, "grey", 45.5)
    belt(m, "leather")
    m.part("leather", box(9.4, 33.0, 12.2, 36.4), box(15.4, 33.0, 18.2, 36.4), line=0.6)
    m.mark("brass", box(13.2, 33.4, 14.6, 35.2))
    if pose == "slope":
        rifle(m, pose, 48, 57)
    head(m, "grey")
    # Deep over the neck, with a step at the brow.
    m.part("steel", [(9.6, 10.8), (9.4, 5.0), (11.4, 1.4), (14.6, 0.2), (17.8, 0.8), (20.0, 3.4), (20.4, 6.2), (22.6, 8.0), (13.2, 8.2), (12.4, 10.8)])
    m.mark("boot", box(14.6, 4.2, 15.6, 5.2))
    if pose == "aim":
        rifle(m, pose, 48, 57)
    arms(m, pose, "grey")


def german_2(m, pose):
    pack(m, "hide", 1.0, 17.4, 32)
    m.part("grey", ([(2.0, 17.0), (7.0, 16.6)], 2.6))
    legs(m, "grey", "boot", False)
    torso(m, "grey", 45.5)
    for y in (22, 26, 30, 38):
        m.mark("brass", box(16.4, y, 17.4, y + 1.1))
    belt(m, "leather")
    m.part("leather", box(9.4, 33.0, 12.4, 36.6), line=0.6)
    if pose == "slope":
        rifle(m, pose, 48, 57)
    head(m, "red")
    # The leather helmet under its cloth cover, spike and all.
    m.part("cover", [(14.0, -5.4), (15.0, -5.4), (15.8, -0.4), (13.2, -0.4)], line=0.8)
    m.part("cover", [(9.8, 8.6), (10.0, 4.2), (11.6, 1.0), (14.4, 0.0), (17.2, 0.8), (19.2, 4.0), (19.4, 6.6), (22.0, 8.2), (19.0, 8.4)])
    m.mark("red", box(16.6, 3.4, 18.0, 5.4))
    if pose == "aim":
        rifle(m, pose, 48, 57)
    arms(m, pose, "grey", "red")


def french(m, pose):
    pack(m, "leather", 1.8, 17.6, 29)
    m.part("steel_blue", ([(2.8, 16.8), (7.0, 16.4)], 2.2))
    legs(m, "blue", "steel_blue", True)
    torso(m, "blue", 43)
    # The greatcoat, its corners buttoned back from the knees.
    m.part("blue", [(8.8, 35), (19.0, 35), (20.2, 47), (15.6, 53), (13.8, 45), (11.8, 53), (7.4, 53)])
    m.mark("steel_blue", ([(14.0, 37), (13.8, 45)], 0.7))
    for y in (22, 26, 30, 38, 41.6):
        m.mark("brass", box(16.4, y, 17.4, y + 1.0))
    belt(m, "leather")
    m.part("leather", box(9.4, 33.0, 12.6, 36.6), box(15.2, 33.0, 18.4, 36.6), line=0.6)
    if pose == "slope":
        rifle(m, pose, 49, 59)
    head(m, "blue")
    # The Adrian helmet: a crest along the crown and a sloping brim.
    m.part("steel_blue", [(6.4, 9.4), (9.8, 6.6), (10.6, 3.0), (13.2, 1.0), (17.0, 1.0), (19.4, 3.2), (20.2, 6.4), (23.2, 8.4), (22.6, 9.0), (13.0, 8.2)])
    m.part("steel_blue", ([(11.0, 1.8), (14.0, -0.2), (18.2, 1.0)], 1.5), line=0.8)
    m.mark("brass", box(17.0, 3.6, 18.6, 5.8))
    if pose == "aim":
        rifle(m, pose, 49, 59)
    arms(m, pose, "blue")


def russian(m, pose):
    legs(m, "trousers", "boot", False)
    torso(m, "green", 45.5)
    belt(m, "leather")
    m.part("leather", box(14.8, 33.0, 18.2, 36.6), line=0.6)
    # The greatcoat rolled and tied over the left shoulder.
    m.part("coat", ([(9.6, 17.2), (13.6, 23.0), (17.0, 32.0), (17.4, 39.6)], 3.6))
    m.mark("leather", ([(15.6, 38.4), (19.2, 37.8)], 0.9))
    if pose == "slope":
        rifle(m, pose, 50, 60)
    head(m, "green")
    m.part("green", [(9.6, 5.4), (8.8, 2.0), (11.0, 0.4), (18.8, 0.0), (21.4, 1.8), (20.0, 5.4)])
    m.part("green", box(10.4, 5.0, 19.8, 7.0), line=0.7)
    m.part("boot", [(18.4, 6.6), (22.8, 8.2), (22.4, 9.0), (18.4, 8.2)], line=0.5)
    m.mark("brass", box(17.6, 3.6, 19.0, 5.6))
    if pose == "aim":
        rifle(m, pose, 50, 60)
    arms(m, pose, "green")


def turkish(m, pose):
    pack(m, "hide", 2.0, 18, 29)
    legs(m, "sand", "wrap", True)
    torso(m, "sand")
    belt(m, "leather")
    m.part("leather", box(9.4, 33.0, 12.6, 36.6), box(15.2, 33.0, 18.4, 36.6), line=0.6)
    if pose == "slope":
        rifle(m, pose, 48, 57)
    head(m, "sand")
    # The kabalak: a long cloth wound over a cane frame.
    m.part("wrap", [(7.8, 9.6), (9.4, 5.6), (10.6, 1.8), (13.4, 0.0), (17.0, 0.0), (19.4, 1.8), (20.8, 5.4), (23.2, 8.0), (12.8, 8.4)])
    for a, b in (((9.6, 6.0), (20.8, 4.6)), ((10.6, 3.4), (20.0, 2.0)), ((8.6, 8.4), (21.8, 6.8))):
        m.mark("sand", ([a, b], 0.6))
    if pose == "aim":
        rifle(m, pose, 48, 57)
    arms(m, pose, "sand")


KITS = [
    (british_1, "British 1: the Tommy of 1916", "Brodie helmet, webbing and pouches, puttees, small pack"),
    (british_2, "British 2: months in the line", "Sacking on the helmet, leather jerkin, gas bag"),
    (german_1, "German 1: the steel helmet", "Stahlhelm, plain field-grey, ammunition pouches, high boots"),
    (german_2, "German 2: the covered spike", "Pickelhaube in its drab cover, hide pack with rolled coat"),
    (french, "French", "Adrian helmet, horizon-blue greatcoat buttoned back"),
    (russian, "Russian", "Peaked cap, greatcoat rolled over the shoulder, high boots"),
    (turkish, "Turkish", "Cloth-wound kabalak, sandy khaki, puttees"),
]


def draw(kit):
    sheet = Image.new("RGBA", (CELL[0] * len(POSES), CELL[1]))
    for i, pose in enumerate(POSES):
        m = Man()
        kit(m, pose)
        sheet.paste(m.done(), (i * CELL[0], 0))
    sheet.save(os.path.join(OUT, "thin_%s.png" % kit.__name__))


def overview():
    """All of them after the two in the game, at the size they have on the field."""
    font = lambda name, size: ImageFont.truetype(os.path.join(HERE, "..", "assets", "fonts", name + ".ttf"), size)
    title, small = font("OldStandardTT-Bold", 21), font("OldStandardTT-Regular", 15)
    zoom, wide, high = 3, 520, 352
    sprites = os.path.join(HERE, "..", "assets", "sprites")
    idle, stand = Image.open(os.path.join(sprites, "soldiers-idle.png")), {}
    # Where the game's own men are in their sheets, and how far their left is from LEFT.
    for side, at, ease in (("friendly", (36, 19, 57, 84), (0, 0, 82, 93)), ("enemy", (41, 14, 50, 92), (2536, 0, 70, 100))):
        men = [Image.open(os.path.join(sprites, "soldiers-%s.png" % side)).crop((at[0], at[1], at[0] + at[2], at[1] + at[3])),
               idle.crop((ease[0], ease[1], ease[0] + ease[2], ease[1] + ease[3]))]
        stand[side] = [man.crop(man.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox()) for man in men]
    blocks = [("Now in the game: ours", "", "friendly"), ("Now in the game: theirs", "", "enemy")] + [(t, w, k) for k, t, w in KITS]
    sheet = Image.new("RGB", (wide * 3, high * 3), (104, 90, 71))
    d = ImageDraw.Draw(sheet)
    for i, (head_line, words, what) in enumerate(blocks):
        x, y = i % 3 * wide, i // 3 * high
        d.rectangle((x, y, x + wide - 1, y + high - 1), outline=(84, 72, 57))
        d.text((x + 18, y + 8), head_line, font=title, fill=(238, 226, 196))
        d.text((x + 18, y + 33), words, font=small, fill=(212, 198, 168))
        soles = y + high - 14
        for j in range(2):
            if isinstance(what, str):
                man = stand[what][j]
                # The enemy's sheet is a little finer: 91.5 rows to a man, not 83.5.
                k = zoom * (84 / 92 if what == "enemy" else 1)
                man = man.resize((round(man.width * k), round(man.height * k)), Image.BOX if k != zoom else Image.NEAREST)
                sheet.paste(man, (x + (60, 330)[j], soles - man.height), man)
            else:
                art = Image.open(os.path.join(OUT, "thin_%s.png" % what.__name__)).crop((j * CELL[0], 0, (j + 1) * CELL[0], CELL[1]))
                man = art.resize((art.width * zoom, art.height * zoom), Image.NEAREST)
                sheet.paste(man, (x + (18, 280)[j], soles - (TOP + 84) * zoom), man)
    sheet.save(os.path.join(OUT, "thin_overview.png"))


if __name__ == "__main__":
    with Pool(4) as pool:
        pool.map(draw, [kit for kit, _, _ in KITS if len(sys.argv) < 2 or kit.__name__ in sys.argv[1:]])
    overview()

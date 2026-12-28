#!/usr/bin/env python3
"""Puts the suggested soldiers side by side, under the ones now in the game:
assets/soldiers/overview.png. Run tools/soldier_models.py first."""
import os
from PIL import Image, ImageDraw, ImageFont
from soldier_models import CELL_SIZE, OUT, POSES

GAME = os.path.join(OUT, "..", "..")
font = lambda name, size: ImageFont.truetype(os.path.join(GAME, "assets", "fonts", name + ".ttf"), size)
TITLE, SMALL = font("OldStandardTT-Bold", 26), font("OldStandardTT-Regular", 19)
KITS = [
    ("british_1", "British 1: the Tommy of 1916", "Brodie helmet, webbing, puttees, small pack, short Lee-Enfield"),
    ("british_2", "British 2: months in the line", "Sacking on the helmet, leather jerkin, gas bag on the chest"),
    ("german_1", "German 1: the steel helmet", "Stahlhelm, plain field-grey blouse, marching boots, Gewehr 98"),
    ("german_2", "German 2: the covered spike", "Pickelhaube in its drab cover, hide pack with rolled coat"),
    ("french", "French", "Adrian helmet, horizon-blue greatcoat, Lebel with its needle bayonet"),
    ("russian", "Russian", "Peaked cap, greatcoat rolled over the shoulder, high boots, Mosin"),
    ("turkish", "Turkish", "Cloth-wound kabalak, sandy khaki, puttees, Mauser"),
]
SHOW = ["aim", "walk_1", "stoop", "march", "prone", "wounded"]
Z, ROW, GROUND = 3, 268, (84, 70, 57)
WIDE = {"aim": (48, 116), "walk_1": (46, 126), "stoop": (44, 126), "march": (48, 82), "prone": (22, 126), "wounded": (46, 94)}


def main():
    width = 60 + sum((b - a) * Z + 24 for a, b in WIDE.values())
    sheet = Image.new("RGB", (width, ROW * len(KITS) + 330), GROUND)
    d = ImageDraw.Draw(sheet)
    d.text((40, 18), "Now in the game", font=TITLE, fill=(232, 220, 190))
    x = 40
    for name, boxes in (("friendly", [(36, 19, 57, 84), (141, 19, 60, 84), (357, 28, 69, 75)]), ("enemy", [(41, 14, 50, 92), (144, 14, 53, 92), (361, 23, 58, 83)])):
        art = Image.open(os.path.join(GAME, "assets", "sprites", "soldiers-%s.png" % name))
        for b in boxes:
            man = art.crop((b[0], b[1], b[0] + b[2], b[1] + b[3]))
            # At the size they are drawn on the field, next to the new ones.
            k = Z / 0.55 * 34 / (83.5 if name == "friendly" else 91.5)
            man = man.resize((round(b[2] * k), round(b[3] * k)), Image.LANCZOS)
            sheet.paste(man, (x, 285 - man.height), man)
            x += man.width + 40
    for i, (kit, title, words) in enumerate(KITS):
        y = 320 + i * ROW
        d.line((40, y, width - 40, y), fill=(112, 95, 76))
        d.text((40, y + 8), title, font=TITLE, fill=(232, 220, 190))
        d.text((40 + d.textlength(title, TITLE) + 18, y + 14), words, font=SMALL, fill=(190, 175, 146))
        art, x = Image.open(os.path.join(OUT, kit + ".png")), 40
        for pose in SHOW:
            a, b = WIDE[pose]
            at = list(POSES).index(pose) * CELL_SIZE[0]
            man = art.crop((at + a, 0, at + b, CELL_SIZE[1])).resize(((b - a) * Z, CELL_SIZE[1] * Z), Image.NEAREST)
            sheet.paste(man, (x, y + ROW - man.height + 4), man)
            x += man.width + 24
    sheet.save(os.path.join(OUT, "overview.png"))
    print("overview.png", sheet.size)


if __name__ == "__main__":
    main()

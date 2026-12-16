#!/usr/bin/env python3
"""Builds assets/sprites/soldiers-idle.png: pixel frames in the style of the
original sheets for men out of the fighting, and for climbing the ladders.

- ease:    standing at ease in a rear trench, the rifle sloped on the shoulder
           (the march torso over the straight legs of the standing frame);
- cards0-3: sitting on the trench floor playing cards (the sitting frame with
           the sling taken off, a hand of cards held up and one laid down);
- climb0-7: going up a trench ladder side-on, hands and feet on the rungs in
           turn, the rifle slung across the back;
- climbgrip: at the ladder's foot, bent over it with hands on the top rungs;
- letter0-1, clean0-1: sitting alone, writing home or cleaning his rifle;
- brew0-1, doze0-1: sitting alone over a mess tin of tea, or asleep;
- guard:   hand to hand in a trench, crouched with the bayonet fixed;
- cower:   pinned down, crouched against the trench wall, hands on the helmet.

Everything is painted pixel by pixel at the sheets' own resolution with the
outline, cloth, shade and light colours of each side, so the new frames sit
with the drawn ones. Prints the FRAME_VIEWBOX and FRAME_METRICS entries for
config.gd.

Run from the godot folder:  python3 tools/make_idle_sprites.py
"""
import math
import sys
from PIL import Image

sys.path.insert(0, "tools")
from make_march_sprites import TEAMS, crop, remove_rifle, paint_segment, sloped_rifle, march_frame, opaque, INK  # noqa: E402

SPRITES = "assets/sprites/"
FRAMES = {
    "blue": {"stand": ([145, 75, 225, 334], [-5.556, -17.0, 22.904, 34.0]),
             "walk": ([566, 75, 239, 334], [-7.846, -17.0, 24.329, 34.0]),
             "injured": ([541, 615, 248, 185], [-10.391, -1.832, 25.246, 18.832]),
             "ready": ([1429, 113, 275, 296], [-10.289, -13.132, 27.994, 30.132]),
             "hip": -1.3, "boot": (37, 35, 14), "chest": 0.0},
    "red": {"stand": ([166, 56, 196, 366], [-3.119, -17.0, 18.208, 34.0]),
            "walk": ([576, 56, 209, 366], [-6.231, -17.0, 19.415, 34.0]),
            "injured": ([526, 586, 252, 200], [-10.876, -1.579, 23.41, 18.579]),
            "ready": ([1445, 94, 228, 328], [-7.903, -13.47, 21.18, 30.47]),
            "hip": -0.7, "boot": (30, 29, 28), "chest": 1.6},
}
CARD, CARD_EDGE, CARD_RED = (236, 230, 210), (60, 54, 44), (170, 40, 34)
CLIMB_PHASES = 8


class Canvas:
    """An image with its map-unit frame: unit (0, 0) is the soldier's centre,
    y down, feet at +17; k pixels to the unit."""

    def __init__(self, w, h, origin, k):
        self.img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.origin = origin
        self.k = k

    def px(self, u):
        return (self.origin[0] + u[0] * self.k, self.origin[1] + u[1] * self.k)

    def paste(self, part, vb, metrics):
        """Lays a crop of the sheet at its own place in units."""
        k = (vb[3] / 4) / metrics[3]
        at = self.px((metrics[0], metrics[1]))
        self.img.alpha_composite(part, (round(at[0] - (vb[0] / 4 - math.floor(vb[0] / 4))), round(at[1] - (vb[1] / 4 - math.floor(vb[1] / 4)))))
        return k

    def box(self):
        return [round(-self.origin[0] / self.k, 3), round(-self.origin[1] / self.k, 3),
                round(self.img.width / self.k, 3), round(self.img.height / self.k, 3)]


def recolour(img, test, colour, rows=None):
    for y in rows if rows is not None else range(img.height):
        for x in range(img.width):
            p = img.getpixel((x, y))
            if p[3] > 110 and test(p):
                img.putpixel((x, y), colour + (255,))


def ease_frame(sheet, team, spec):
    """At ease: the march torso, rifle at the slope, on straight standing legs."""
    vb, m = spec["walk"]
    k = (vb[3] / 4) / m[3]
    march, box = march_frame(sheet, team, vb, m)
    c = Canvas(march.width + 4, march.height, (-box[0] * k + 2, -box[1] * k), k)
    hip_row = round(c.px((0, 3.6))[1])
    top = march.crop((0, 0, march.width, hip_row))
    c.img.alpha_composite(top, (2, 0))
    svb, sm = spec["stand"]
    stand, _ = crop(sheet, svb)
    legs = Image.new("RGBA", stand.size)
    sk = (svb[3] / 4) / sm[3]
    cut = round((3.6 - sm[1]) * sk)
    legs.alpha_composite(stand.crop((0, cut, stand.width, stand.height)), (0, cut))
    # The stand frame's legs sit under its body; line their middle up with the march hips.
    c.paste(legs, svb, [sm[0] + 0.6, sm[1], sm[2], sm[3]])
    return c


def strip_sling(img, team, face_rows):
    """The sitting frame without the wounded man's sling and bandage: its pale
    cloth becomes uniform, and the ink lines that edged it inside the body go
    to shade."""
    rows = range(face_rows, img.height - 6)
    pale = lambda p: p[0] + p[1] + p[2] > sum(team["cloth"]) + 150
    # A head bandage under the helmet goes back to bare forehead.
    recolour(img, lambda p: pale(p) and p[0] - p[2] < 40, team["skin"], range(0, face_rows))
    # Below the face everything pale is the sling, except the hand on the ground.
    hand_x = 0
    light = lambda p: pale(p)
    spots = [(x, y) for y in rows for x in range(int(hand_x), img.width) if img.getpixel((x, y))[3] > 110 and light(img.getpixel((x, y)))]
    if not spots:
        return
    x0, x1 = min(x for x, _ in spots) - 2, max(x for x, _ in spots) + 2
    y0, y1 = min(y for _, y in spots) - 2, max(y for _, y in spots) + 2
    inner = []
    for y in range(max(face_rows, y0), min(img.height - 6, y1 + 1)):
        for x in range(max(1, x0), min(img.width - 1, x1 + 1)):
            p = img.getpixel((x, y))
            if p[3] <= 110:
                continue
            if light(p) and x > hand_x:
                img.putpixel((x, y), team["cloth"] + (255,))
            elif sum(p[:3]) < sum(team["shade"]) - 10 and all(opaque(img, x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                inner.append((x, y))
    for x, y in inner:
        img.putpixel((x, y), team["shade"] + (255,))


def cards_frame(sheet, team, spec, step):
    """Sitting at cards: the hand held up, then a card played and laid down."""
    vb, m = spec["injured"]
    base, _ = crop(sheet, vb)
    k = (vb[3] / 4) / m[3]
    pad = 8
    c = Canvas(base.width + pad, base.height + 2, (-m[0] * k, -m[1] * k + 2), k)
    c.paste(base, vb, m)
    strip_sling(c.img, team, round(c.px((0, 4.4))[1]))
    # The near arm: shoulder at the chest, the hand of cards held in front.
    dy = spec["chest"]
    shoulder = c.px((-1.2, 4.6 + dy))
    if step == 2:
        hand = c.px((7.2, 10.6 + dy * 0.5))
    elif step == 1:
        hand = c.px((5.6, 6.6 + dy))
    else:
        hand = c.px((4.4, 5.4 + dy + (0.5 if step == 3 else 0.0)))
    elbow = ((shoulder[0] + hand[0]) / 2 - 0.5, max(shoulder[1], hand[1]) + 2.6)
    # The fan of cards above the hand.
    fan = [(-1.6, -24), (0.0, 0), (1.6, 24)] if step != 2 else [(0.0, 10)]
    for dx, tilt in fan:
        a = math.radians(tilt)
        base_pt = (hand[0] + dx * 0.6, hand[1] - 0.6)
        tip = (base_pt[0] + math.sin(a) * 3.6, base_pt[1] - math.cos(a) * 3.6)
        paint_segment(c.img, base_pt, tip, 2.6, CARD, CARD_EDGE)
    if step != 2:
        c.img.putpixel((round(hand[0]), round(hand[1] - 3)), CARD_RED + (255,))
    paint_segment(c.img, shoulder, elbow, 3.4, team["cloth"], team["outline"])
    paint_segment(c.img, elbow, hand, 3.0, team["cloth"], team["outline"])
    paint_segment(c.img, (shoulder[0] + .5, shoulder[1] - .4), (elbow[0] + .5, elbow[1] - .4), 1.0, team["light"])
    paint_segment(c.img, (hand[0] - .4, hand[1]), (hand[0] + 1.0, hand[1] + .3), 2.4, team["skin"], team["outline"])
    # The card played lies face up on the floor beyond the feet.
    if step in (2, 3):
        ground = c.px((11.0, 16.4))
        paint_segment(c.img, (ground[0] - 1.5, ground[1]), (ground[0] + 1.5, ground[1]), 1.6, CARD, CARD_EDGE)
        c.img.putpixel((round(ground[0]), round(ground[1])), CARD_RED + (255,))
    return c


def seated_frame(sheet, team, spec, task, step):
    """Sitting alone on the trench floor in a quiet hour: writing a letter
    home on his knee (task "letter"), or cleaning his rifle across his lap
    with a rag (task "clean"). Two steps of the hand's work."""
    vb, m = spec["injured"]
    base, _ = crop(sheet, vb)
    k = (vb[3] / 4) / m[3]
    pad = 10
    c = Canvas(base.width + pad, base.height + 2, (-m[0] * k, -m[1] * k + 2), k)
    c.paste(base, vb, m)
    strip_sling(c.img, team, round(c.px((0, 4.4))[1]))
    dy = spec["chest"]
    shoulder = c.px((-1.2, 4.6 + dy))
    if task == "doze":
        # Asleep where he sits: the head nodded down on his chest (lower
        # still as he breathes out), the arms folded on his knees.
        head_rows = round(c.px((0, 4.4 + dy))[1])
        head = c.img.crop((0, 0, c.img.width, head_rows))
        c.img.paste((0, 0, 0, 0), (0, 0, c.img.width, head_rows))
        drop = 2 + step
        c.img.alpha_composite(head, (2, drop))
        hand = c.px((5.0, 9.4 + dy * 0.5))
    elif task == "brew":
        # A mess tin held over the little stove at his feet, given a stir.
        tin = c.px((9.6, 12.6 + dy * 0.3))
        paint_segment(c.img, (tin[0] - 1.6, tin[1]), (tin[0] + 1.6, tin[1]), 2.8, TIN, (40, 40, 36))
        paint_segment(c.img, (tin[0] - 1.0, tin[1] - 1.2), (tin[0] + 1.0, tin[1] - 1.2), 0.8, (150, 140, 110))
        hand = c.px((7.4 + step * 0.6, 11.2 + dy * 0.3 - step * 0.4))
    elif task == "letter":
        # The sheet of paper on his knee, a few lines of writing on it.
        pa, pb = c.px((4.6, 9.0 + dy * 0.5)), c.px((8.8, 9.0 + dy * 0.5))
        paint_segment(c.img, pa, pb, 3.4, CARD, CARD_EDGE)
        for i in range(2):
            y = pa[1] - 0.6 + i * 1.2
            c.img.putpixel((round(pa[0] + 1 + step), round(y)), INK_GREY + (255,))
            c.img.putpixel((round(pa[0] + 2 + step), round(y)), INK_GREY + (255,))
        hand = c.px((6.4 + step * 1.4, 8.2 + dy * 0.5))
        pencil_tip = (hand[0] + 1.2, hand[1] + 1.4)
        paint_segment(c.img, (hand[0] - 0.6, hand[1] - 2.2), pencil_tip, 1.0, PENCIL)
    else:
        # The rifle across his lap, the rag worked along the barrel.
        butt, muzzle = c.px((-3.6, 10.2 + dy * 0.5)), c.px((15.0, 6.4 + dy * 0.5))
        paint_segment(c.img, butt, c.px((3.0, 8.9 + dy * 0.5)), 2.6, STOCK, (40, 30, 20))
        paint_segment(c.img, c.px((3.0, 8.9 + dy * 0.5)), muzzle, 1.6, BARREL, (30, 30, 30))
        f = 0.35 + step * 0.35
        hand = (butt[0] + (muzzle[0] - butt[0]) * f, butt[1] + (muzzle[1] - butt[1]) * f - 0.8)
        paint_segment(c.img, (hand[0] - 1.2, hand[1] + 0.8), (hand[0] + 1.2, hand[1] + 0.8), 2.2, RAG, CARD_EDGE)
    elbow = ((shoulder[0] + hand[0]) / 2 - 0.5, max(shoulder[1], hand[1]) + 2.6)
    paint_segment(c.img, shoulder, elbow, 3.4, team["cloth"], team["outline"])
    paint_segment(c.img, elbow, hand, 3.0, team["cloth"], team["outline"])
    paint_segment(c.img, (shoulder[0] + .5, shoulder[1] - .4), (elbow[0] + .5, elbow[1] - .4), 1.0, team["light"])
    paint_segment(c.img, (hand[0] - .4, hand[1]), (hand[0] + 1.0, hand[1] + .3), 2.4, team["skin"], team["outline"])
    return c


INK_GREY = (90, 86, 80)
PENCIL = (60, 52, 40)
STOCK = (122, 84, 48)
BARREL = (70, 70, 66)
RAG = (200, 192, 170)
TIN = (118, 118, 108)


def _joint(a, b, l1, l2, bend):
    dx, dy = b[0] - a[0], b[1] - a[1]
    d = max(0.01, min(math.hypot(dx, dy), l1 + l2 - 0.01))
    along = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    up = math.sqrt(max(0.0, l1 * l1 - along * along))
    ux, uy = dx / d, dy / d
    return (a[0] + ux * along - uy * up * bend, a[1] + uy * along + ux * up * bend)


def _reach(u, high, low):
    """Hold the rung, pull down past it, then reach up for the next quickly."""
    if u < 0.72:
        return high + (low - high) * (u / 0.72)
    t = (u - 0.72) / 0.28
    return low + (high - low) * t * t * (3 - 2 * t)


def climb_frame(sheet, team, spec, phase, grip=False):
    """On a trench ladder, which on screen lies at about 45 degrees (the
    trench is shallow beside the men): he leans into it like a man on steep
    stairs, hands on its upper rail ahead of him, boots on the rungs of its
    lower rail. The boot rail runs through (BOOT_X, 17), the hand rail
    RAIL_GAP above it; both rise one unit for each unit forward."""
    vb, m = spec["walk"]
    base, _ = crop(sheet, vb)
    k = (vb[3] / 4) / m[3]
    pad_top, pad_x = 10, 30
    c = Canvas(base.width + 2 * pad_x, base.height + pad_top, (-m[0] * k + pad_x, -m[1] * k + pad_top), k)
    body = Canvas(c.img.width, c.img.height, c.origin, k)
    body.paste(base, vb, m)
    # The torso: rifle and hands taken out, the legs cut at the pouches.
    torso_edge, _ = remove_rifle(body.img, {**team, "head_rows": team["head_rows"] + pad_top - 8})
    hip_row = round(body.px((0, 3.4))[1])
    for y in range(hip_row, body.img.height):
        for x in range(body.img.width):
            body.img.putpixel((x, y), (0, 0, 0, 0))
    hip = (spec["hip"] + 0.6, 2.4)
    lean = math.radians(LEAN_GRIP if grip else LEAN)
    pivot = (hip[0], 3.4)

    def leaned(u):
        dx, dy = u[0] - pivot[0], u[1] - pivot[1]
        return (pivot[0] + dx * math.cos(lean) - dy * math.sin(lean),
                pivot[1] + dx * math.sin(lean) + dy * math.cos(lean))

    shoulder = leaned((1.4, -9.4))
    p = phase / CLIMB_PHASES
    limbs = {}
    for near in (False, True):
        u = (p + (0.0 if near else 0.5)) % 1.0
        w = (u + 0.5) % 1.0
        # A boot rides down its rung as he rises (BODY_RISE a cycle), then
        # steps up to a higher one; a hand slides down the rail more slowly
        # and moves up in its turn.
        fy = _reach(w, 17.0 - BODY_RISE * 0.72, 17.0)
        hy = _reach(u, HAND_HIGH, HAND_LOW)
        if grip:
            fy = 17.0
        foot = (BOOT_X + (17.0 - fy) - (0.0 if near or not grip else 2.4), fy)
        hand = (BOOT_X + (17.0 - RAIL_GAP - hy) - (0.0 if near else 1.2), hy)
        if grip:
            # Bent to the ladder's top rungs, which reach about his waist.
            hand = GRIP_NEAR if near else GRIP_FAR
        elbow = _joint(shoulder, hand, 5.4, 5.4, 1.0)
        knee = _joint(hip, foot, 7.6, 7.6, -1.0)
        limbs[near] = (hand, elbow, foot, knee)
    P = c.px

    def leg(near):
        hand, elbow, foot, knee = limbs[near]
        colour = team["cloth"] if near else team["shade"]
        paint_segment(c.img, P(hip), P(knee), 4.6, colour, team["outline"])
        paint_segment(c.img, P(knee), P(foot), 4.0, colour, team["outline"])
        if near:
            paint_segment(c.img, P((hip[0] + .3, hip[1] + .2)), P((knee[0] + .2, knee[1] - .3)), 1.0, team["light"])
        f = P(foot)
        paint_segment(c.img, (f[0] - 2.4, f[1]), (f[0] + 3.6, f[1]), 3.2, spec["boot"], team["outline"])

    def arm(near):
        hand, elbow, foot, knee = limbs[near]
        colour = team["cloth"] if near else team["shade"]
        paint_segment(c.img, P(shoulder), P(elbow), 3.6, colour, team["outline"])
        paint_segment(c.img, P(elbow), P(hand), 3.2, colour, team["outline"])
        if near:
            paint_segment(c.img, P((shoulder[0] + .3, shoulder[1])), P((elbow[0] + .3, elbow[1])), 1.0, team["light"])
        h = P(hand)
        paint_segment(c.img, (h[0] - 1.0, h[1]), (h[0] + 1.0, h[1]), 2.8, team["skin"], team["outline"])
        c.img.putpixel((round(h[0]), round(h[1] + 1)), team["skin_shade"] + (255,))

    # Back to front: far limbs, the leaning torso with the rifle slung across
    # its back, the near limbs.
    arm(False)
    leg(False)
    torso = Image.new("RGBA", c.img.size, (0, 0, 0, 0))
    row = round(P((0, 2.6))[1])
    back = min(x for x in range(body.img.width) if body.img.getpixel((x, row))[3] > 110)
    sloped_rifle(torso, (back + 4.0, row), math.radians(72), 34.0)
    torso.alpha_composite(body.img)
    torso = torso.rotate(-math.degrees(lean), resample=Image.NEAREST, center=P(pivot))
    c.img.alpha_composite(torso)
    leg(True)
    arm(True)
    return c


def bayonet_frame(sheet, team, spec):
    """Hand to hand in the trench: the crouched ready stance with a bayonet
    fixed, the blade past the muzzle."""
    vb, m = spec["ready"]
    base, _ = crop(sheet, vb)
    k = (vb[3] / 4) / m[3]
    pad = 26
    c = Canvas(base.width + pad, base.height, (-m[0] * k, -m[1] * k), k)
    c.paste(base, vb, m)
    img = c.img
    # The muzzle: the right-most dark pixel of the rifle (in the upper half).
    best = None
    for y in range(img.height // 2):
        for x in range(img.width - 1, -1, -1):
            if img.getpixel((x, y))[3] > 110:
                if best is None or x > best[0]:
                    best = (x, y)
                break
    tip = (best[0] + round(4.6 * k), best[1])
    paint_segment(img, (best[0] + 0.5, best[1] + 0.5), (tip[0], tip[1] + 0.5), 1.6, BLADE, INK)
    return c


BLADE = (196, 198, 190)


def cower_frame(sheet, team, spec):
    """Pinned down in the trench: crouched low against the wall, bent over,
    both hands clamped on the helmet."""
    vb, m = spec["walk"]
    base, _ = crop(sheet, vb)
    k = (vb[3] / 4) / m[3]
    pad_top, pad_x = 10, 30
    c = Canvas(base.width + 2 * pad_x, base.height + pad_top, (-m[0] * k + pad_x, -m[1] * k + pad_top), k)
    body = Canvas(c.img.width, c.img.height, c.origin, k)
    body.paste(base, vb, m)
    remove_rifle(body.img, {**team, "head_rows": team["head_rows"] + pad_top - 8})
    hip_row = round(body.px((0, 3.4))[1])
    for y in range(hip_row, body.img.height):
        for x in range(body.img.width):
            body.img.putpixel((x, y), (0, 0, 0, 0))
    drop = COWER_DROP
    lean = math.radians(COWER_LEAN)
    pivot = (spec["hip"] + 0.6, 3.4)

    def placed(u):
        # Bent forward about the hip, then lowered into the crouch.
        dx, dy = u[0] - pivot[0], u[1] - pivot[1]
        return (pivot[0] + dx * math.cos(lean) - dy * math.sin(lean),
                pivot[1] + dx * math.sin(lean) + dy * math.cos(lean) + drop)

    hip = (spec["hip"] + 0.6, 2.4 + drop)
    shoulder = placed((1.4, -9.4))
    P = c.px
    hands = {False: placed((-0.6, -17.6)), True: placed((2.6, -17.0))}
    feet = {False: (-3.2, 17.0), True: (3.4, 17.0)}

    def leg(near):
        colour = team["cloth"] if near else team["shade"]
        foot = feet[near]
        knee = _joint(hip, foot, 7.6, 7.6, -1.0)
        paint_segment(c.img, P(hip), P(knee), 4.6, colour, team["outline"])
        paint_segment(c.img, P(knee), P(foot), 4.0, colour, team["outline"])
        f = P(foot)
        paint_segment(c.img, (f[0] - 2.4, f[1]), (f[0] + 3.6, f[1]), 3.2, spec["boot"], team["outline"])

    def arm(near):
        colour = team["cloth"] if near else team["shade"]
        hand = hands[near]
        elbow = _joint(shoulder, hand, 5.4, 5.4, -1.0)
        paint_segment(c.img, P(shoulder), P(elbow), 3.6, colour, team["outline"])
        paint_segment(c.img, P(elbow), P(hand), 3.2, colour, team["outline"])
        h = P(hand)
        paint_segment(c.img, (h[0] - 1.0, h[1]), (h[0] + 1.0, h[1]), 2.8, team["skin"], team["outline"])

    arm(False)
    leg(False)
    torso = Image.new("RGBA", c.img.size, (0, 0, 0, 0))
    row = round(P((0, 2.6))[1])
    back = min(x for x in range(body.img.width) if body.img.getpixel((x, row))[3] > 110)
    sloped_rifle(torso, (back + 4.0, row), math.radians(72), 34.0)
    torso.alpha_composite(body.img)
    torso = torso.rotate(-math.degrees(lean), resample=Image.NEAREST, center=P(pivot))
    c.img.alpha_composite(torso, (0, round(drop * k)))
    leg(True)
    arm(True)
    return c


COWER_DROP = 7.0    # how far the crouch lowers the body (sprite units)
COWER_LEAN = 30.0   # degrees bent forward over the knees


## Climbing on the 45-degree ladder (sprite units: centre 0, feet at +17).
BOOT_X = 0.5        # where the boot rail meets the level of his feet
RAIL_GAP = 6.5      # the hand rail, this far above the boot rail on screen
BODY_RISE = 13.0    # how far he rises in one full cycle (two steps)
HAND_HIGH = -5.0    # a hand takes the rail this high …
HAND_LOW = 1.5      # … and lets go this low
LEAN = 24.0         # degrees forward while climbing
LEAN_GRIP = 34.0    # and bent over it at the foot, holding on
GRIP_NEAR = (11.5, 5.0)  # his hands then, on the top rungs
GRIP_FAR = (9.5, 7.0)


def main():
    frames = []
    for team_key, team in TEAMS.items():
        spec = FRAMES[team_key]
        sheet = Image.open(SPRITES + team["sheet"]).convert("RGBA")
        frames.append(("%s-ease" % team_key, ease_frame(sheet, team, spec)))
        for i in range(4):
            frames.append(("%s-cards%d" % (team_key, i), cards_frame(sheet, team, spec, i)))
        for i in range(CLIMB_PHASES):
            frames.append(("%s-climb%d" % (team_key, i), climb_frame(sheet, team, spec, i)))
        frames.append(("%s-climbgrip" % team_key, climb_frame(sheet, team, spec, 0, grip=True)))
        frames.append(("%s-cower" % team_key, cower_frame(sheet, team, spec)))
        frames.append(("%s-guard" % team_key, bayonet_frame(sheet, team, spec)))
        for task in ("letter", "clean", "brew", "doze"):
            for i in range(2):
                frames.append(("%s-%s%d" % (team_key, task, i), seated_frame(sheet, team, spec, task, i)))
    width = sum(c.img.width for _, c in frames) + 2 * len(frames)
    height = max(c.img.height for _, c in frames)
    out = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    x = 0
    viewbox, placement = [], []
    for key, c in frames:
        out.alpha_composite(c.img, (x, 0))
        viewbox.append('"%s": [%d, 0, %d, %d]' % (key, x * 4, c.img.width * 4, c.img.height * 4))
        placement.append('"%s": %s' % (key, c.box()))
        x += c.img.width + 2
    out.save(SPRITES + "soldiers-idle.png")
    print("FRAME_VIEWBOX:", ", ".join(viewbox))
    print("FRAME_METRICS:", ", ".join(placement))


if __name__ == "__main__":
    main()

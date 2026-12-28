#!/usr/bin/env python3
"""Draws soldiers of five armies as pixel art, from simple solid models, the way
pixel_models.py draws the howitzers and the tents. SUGGESTIONS ONLY: nothing in
the game reads these pictures (see assets/soldiers/README.md).

    python3 tools/soldier_models.py                    every kit
    python3 tools/soldier_models.py british_1 french   only these

Each kit gets one sheet, assets/soldiers/KIT.png: a row of POSES, each in a cell
of CELL_SIZE pixels with the man's feet FEET rows above its bottom edge and his
middle at the middle of its width. A pixel is GroundStyle.PIXEL (0.55 map
units), as everywhere on the field; a man is 34 units tall. Light falls from
the upper left. They all face right.

A kit is only a list of what a man wears and carries (KITS); a pose only says
where his hips, hands, feet and rifle are (POSES). A new army or a new pose is
one more entry.
"""
import os
import sys
from multiprocessing import Pool
import numpy as np
from PIL import Image
from pixel_models import v, cap, cyl, noise

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "soldiers")
PIXEL = 0.55
SUP = 3
CELL_SIZE = (128, 76)
FEET = 5
TILT = np.radians(9)  # seen a little from above
INK = (29, 27, 17)

# Dark to light, dull and muddy: cloth never so bright as the smoke or the flags.
PALETTE = {
    "khaki": ["#2f2b17", "#433e22", "#57502d", "#6b6339", "#7f7647", "#948a58"],
    "khaki_dark": ["#26230f", "#36321a", "#474224", "#57512e", "#686139", "#7a7246"],
    "webbing": ["#3f3a22", "#575032", "#706843", "#887f55", "#9f9668", "#b4ab7c"],
    "brodie": ["#22291a", "#313b22", "#414d2c", "#526038", "#657446", "#7a8957"],
    "sacking": ["#3d3220", "#54462d", "#6b5b3c", "#82704c", "#98865d", "#ad9b70"],
    "jerkin": ["#2e1e12", "#43301e", "#58402a", "#6d5237", "#826546", "#977a58"],
    "grey": ["#232823", "#343b34", "#464f46", "#586258", "#6c766a", "#828b7d"],
    "grey_dark": ["#1e2220", "#2b302d", "#3a403b", "#49504a", "#59615a", "#6b736a"],
    "steel_grey": ["#22282a", "#323a3a", "#434d4a", "#55605a", "#69756c", "#7f8b80"],
    "cover": ["#36311f", "#4a442c", "#5f583a", "#746c4a", "#89815b", "#9d956e"],
    "blue": ["#29333c", "#3b4954", "#4e5f6b", "#637681", "#7a8d96", "#93a4aa"],
    "blue_dark": ["#232b33", "#323d47", "#424f5a", "#53626d", "#66767f", "#7b8b92"],
    "green": ["#2e301b", "#424528", "#575a36", "#6c6f45", "#818455", "#969967"],
    "green_dark": ["#26280f", "#363919", "#474a25", "#585c32", "#6b6f40", "#7e8250"],
    "coat": ["#322b21", "#473e31", "#5c5141", "#716552", "#867964", "#9a8d77"],
    "sand": ["#3a3019", "#524527", "#6a5a36", "#827046", "#998658", "#ae9b6c"],
    "sand_dark": ["#32290f", "#473b1c", "#5c4e2a", "#716139", "#867549", "#9a895b"],
    "leather": ["#24160e", "#382418", "#4d3323", "#62432f", "#77553d", "#8c694f"],
    "black": ["#14130f", "#1f1e19", "#2b2a24", "#393730", "#49473e", "#5b584d"],
    "metal": ["#1a1c1c", "#2a2e2e", "#3e4443", "#59605e", "#7a827f", "#a0a8a4"],
    "wood": ["#2a1a0f", "#422b19", "#5a3c24", "#734f31", "#8b6440", "#a17a53"],
    "brass": ["#3f321c", "#5b4826", "#786034", "#937944", "#ad9257", "#c4aa6e"],
    "skin": ["#5f3d2a", "#85593e", "#a87756", "#c5946f", "#d9ae88", "#e8c5a1"],
    "hair": ["#1a120c", "#291c12", "#3a291a", "#4c3724", "#5e4630", "#70563d"],
    "linen": ["#5c5442", "#7e755e", "#9f967b", "#bab195", "#cfc7ac", "#dfd8c0"],
    "blood": ["#30100d", "#481915", "#60231d", "#772e26", "#8c3b31", "#9e4a3f"],
    "eye": ["#17110d"] * 6,
}


# ---------- small helpers ----------

def unit(a):
    a = np.asarray(a, float)
    return a / np.linalg.norm(a)


def rbox(q, c, h, r=0.0):
    """A box with rounded edges, middle c, half sizes h."""
    d = np.abs(q - v(*c)) - (v(*h) - r)
    return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - r


def ball(q, c, r):
    """An ellipsoid (nearly a distance)."""
    r = np.broadcast_to(np.asarray(r, float), (3,))
    d = (q - v(*c)) / r
    n = np.linalg.norm(d, axis=-1)
    return (n - 1.0) * r.min()


def bend(a, b, one, two, way):
    """The joint of a limb from a to b, its bones `one` and `two` long, bent `way`."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    n = np.linalg.norm(d)
    if n > one + two - 0.02:
        b = a + d / n * (one + two - 0.02)
        d = b - a
        n = one + two - 0.02
    along = (one * one - two * two + n * n) / (2 * n)
    out = np.asarray(way, float)
    out = out - d * (out @ d) / (n * n)
    return a + d / n * along + unit(out) * np.sqrt(max(0.0, one * one - along * along)), b


# ---------- headgear ----------
# In the head's own frame: a forward, b toward his near side, c up.

def headgear(kind, q):
    a, b, c = np.moveaxis(q, -1, 0)
    flat = np.hypot(a, b)
    if kind in ("brodie", "brodie_sacking"):
        m = "brodie" if kind == "brodie" else "sacking"
        dome = np.maximum(ball(q, (0, 0, 1.0), (3.2, 3.1, 2.5)), 1.0 - c)
        brim = np.maximum(np.abs(c - 1.3 + (flat - 3.0) * 0.16) - 0.27, flat - 5.0)
        o = [(dome, m), (brim * 0.9, m)]
        if kind == "brodie_sacking":
            seam = np.where(noise(q, 1.0, 5) > 0.62, 0.8, -0.3)
            o = [(dome - 0.12, m, seam), (brim * 0.9 - 0.08, m, seam)]
        return o
    if kind == "stahlhelm":
        edge = 0.9 + np.clip(a, -3.5, 3) * 0.2 - np.where(a < 0.5, 0.9, 0) * np.clip((0.5 - a) / 1.0, 0, 1)
        flare = 1.0 + np.clip(1.6 - c, 0, 3) * 0.13
        dome = np.maximum((np.sqrt((a / 3.35) ** 2 + (b / 3.05) ** 2 + ((c - 0.9) / 3.35) ** 2) - flare) * 2.6, edge - c)
        peak = rbox(q, (3.1, 0, 1.3 - 0.1), (1.0, 2.1, 0.28), 0.25)
        return [(dome * 0.85, "steel_grey"), (peak, "steel_grey"), (ball(q, (0.8, 2.85, 2.5), 0.5), "metal")]
    if kind == "pickelhaube":
        dome = np.maximum(ball(q, (0, 0, 1.0), (3.0, 2.8, 3.5)), 0.9 - c)
        o = [(dome, "cover", np.where(np.abs(b) < 0.25, -0.7, 0)), (rbox(q, (2.9, 0, 1.0), (1.2, 2.0, 0.28), 0.25), "cover"),
             (rbox(q, (-2.7, 0, 0.7), (0.9, 1.9, 0.3), 0.25), "cover"),
             (cap(q, (0, 0, 4.2), (0, 0, 6.6), 0.75, 0.32), "cover"), (cyl(q, (0, 0, 4.1), (0, 0, 4.6), 1.15), "cover")]
        front = np.maximum(ball(q, (2.35, 0.9, 2.3), (0.55, 0.95, 0.75)), -5)
        return o + [(front, "blood")]
    if kind == "adrian":
        dome = np.maximum(ball(q, (0, 0, 1.0), (2.95, 2.65, 3.0)), 1.0 - c)
        brim = np.maximum(np.abs(c - 1.2 + (flat - 2.6) * 0.42) - 0.28, np.hypot(a * 0.93, b) - 3.85)
        crest = np.maximum(np.maximum(np.hypot(a * 1.03, c - 1.0) - 3.6, 2.4 - np.hypot(a, c - 1.0)), np.maximum(np.maximum(np.abs(b) - 0.42, 2.2 - c), np.abs(a + 0.2) - 2.1))
        return [(dome, "blue_dark"), (brim * 0.85, "blue_dark"), (crest, "blue_dark", 1.3 * np.ones_like(a)), (ball(q, (2.75, 0.8, 2.3), (0.4, 0.75, 0.85)), "metal")]
    if kind == "furazhka":
        band = np.maximum(np.hypot(a / 1.07, b) - 2.6, np.abs(c - 1.9) - 0.9)
        crown = rbox(q, (0, 0, 3.2 + 0.0), (3.6, 3.3, 0.85), 0.8) + 0
        tip = np.maximum(np.hypot(a / 1.07, b) - 3.55, np.abs(c - 3.2 - a * 0.13) - 0.8)
        return [(band, "green_dark"), (np.maximum(crown, tip), "green"), (rbox(q, (2.9, 0, 1.1), (1.25, 2.0, 0.28), 0.25), "black"),
                (ball(q, (2.7, 0.6, 2.05), (0.4, 0.55, 0.6)), "brass")]
    if kind == "kabalak":
        # Cloth wound round a wicker frame, crossing over the brow; a peak
        # before and a flap behind, none at the sides.
        wound = np.mod(c * 0.95 + np.abs(a) * -0.33, 1.15) < 0.34
        dome = np.maximum(ball(q, (0, 0, 1.1), (3.1, 2.9, 3.9)), 0.9 - c)
        front = rbox(q - np.stack([0 * a, 0 * a, -0.22 * (a - 2.5)], -1), (3.3, 0, 1.0), (1.5, 1.9, 0.33), 0.3)
        back = rbox(q - np.stack([0 * a, 0 * a, 0.35 * (a + 2.5)], -1), (-3.2, 0, 0.9), (1.3, 2.0, 0.36), 0.3)
        return [(dome * 0.9, "sand", np.where(wound, -1.5, 0.2)), (front, "sand"), (back, "sand")]
    return [(ball(q, (-0.4, 0, 0.9), (2.5, 2.3, 2.5)), "hair")]


# ---------- the man ----------

HEAD = 1.1
UPPER, LOWER, THIGH, SHIN, BACK = 5.4, 5.2, 7.5, 7.2, 10.6


def man(kit, pose):
    """The model of one man: a function of points, as in pixel_models.py."""
    K = dict(KITS[kit])
    P = POSES[pose]
    hip = v(P["hip"][0], 0, P["hip"][1])
    lean, turn = np.radians(P.get("lean", 0)), np.radians(P.get("turn", 38))
    up = v(np.sin(lean), 0, np.cos(lean))
    ahead = v(np.cos(lean), 0, -np.sin(lean))
    near = v(0, 1, 0)
    if P.get("supine"):
        up, ahead, near = v(1, 0, 0), v(0, 0, 1), v(0, 1, 0)
        turn = np.radians(25)
    front = ahead * np.cos(turn) + near * np.sin(turn)
    side = -ahead * np.sin(turn) + near * np.cos(turn)
    torso = np.stack([front, side, up])
    neck = hip + up * BACK
    shoulder = {"near": neck + side * 3.5 - up * 1.3, "far": neck - side * 3.5 - up * 1.3}
    # The head looks along the map, a little toward the viewer.
    nod, look = np.radians(P.get("nod", 0)), np.radians(P.get("look", 24))
    h_up = unit(v(np.sin(nod), 0, np.cos(nod)))
    h_ahead = unit(v(np.cos(nod), 0, -np.sin(nod)))
    if P.get("supine"):
        h_up, h_ahead = unit(v(1, 0, 0.12)), unit(v(-0.12, 0, 1))
    h_front = h_ahead * np.cos(look) + near * np.sin(look)
    h_side = -h_ahead * np.sin(look) + near * np.cos(look)
    head = np.stack([h_front, h_side, h_up])
    skull = neck + up * 0.9 + h_up * 2.4 + h_ahead * P.get("chin", 0.5)

    gun = None
    if P.get("rifle"):
        butt, angle = v(*P["rifle"][0]), np.radians(P["rifle"][1])
        gun = (butt, v(np.cos(angle), 0, np.sin(angle)))
    hands = {}
    for w in ("near", "far"):
        h = P["hands"][w]
        hands[w] = gun[0] + gun[1] * h if np.isscalar(h) else v(*h)
    limbs = {}
    for w in ("near", "far"):
        way = P.get("elbows", {}).get(w, (-0.5, 0.35 if w == "near" else -0.35, -1))
        elbow, hand = bend(shoulder[w], hands[w], UPPER, LOWER, way)
        sway = side * (1.75 if w == "near" else -1.75)
        foot = P["feet"][w]
        root = hip + sway
        knee, ankle = bend(root, v(foot[0], sway[1] + (foot[3] if len(foot) > 3 else 0), foot[1]), THIGH, SHIN, P.get("knees", {}).get(w, (1, 0.1, 0.25)))
        toe = np.radians(foot[2] if len(foot) > 2 else 0)
        limbs[w] = (elbow, hand, root, knee, ankle, v(np.cos(toe), 0.25, np.sin(toe)))
    cloth, legs = K["cloth"], K["legs"]
    skirt = K.get("skirt", 3.2)

    def model(p):
        o = []
        q = (p - hip) @ torso.T
        f, s, u = np.moveaxis(q, -1, 0)
        wide = np.clip(u / BACK, 0, 1)
        # The body: a tunic over the chest, belted, its skirt below.
        broad = 3.0 + 0.9 * wide
        deep = 2.35 + 0.35 * np.sin(np.pi * wide)
        flat = np.sqrt((f / deep) ** 2 + (s / broad) ** 2)
        tunic = np.maximum((flat - 1) * 2.2, np.abs(u - BACK / 2 + 0.4) - BACK / 2 - 0.1) * 0.85
        tone = np.zeros_like(f)
        mat = np.full(f.shape, cloth, object)
        if K.get("vest"):
            mat[(u > 0.2) & (u < BACK - 0.3)] = K["vest"]
            tone = np.where((np.abs(s) < 0.22) & (f > 0), -1.2, tone)
        elif K.get("breast"):  # double-breasted: two rows of buttons
            mat = np.where((f > 0) & (np.abs(np.abs(s) - 1.5) < 0.3) & (np.mod(u, 2.1) < 0.62) & (u > 2.2), "brass", mat)
            tone = np.where((f > 0) & (np.abs(s + 0.2) < 0.2), -0.9, tone)
        elif K.get("buttons"):
            mat = np.where((f > 0) & (np.abs(s) < 0.3) & (np.mod(u, 2.0) < 0.6) & (u > 2.6), K["buttons"], mat)
        o.append((tunic, mat, tone))
        if not P.get("low"):
            t = np.clip(-u / skirt, 0, 1)
            r = 1 + 0.16 * t
            hem = np.maximum((np.sqrt((f / 2.5) ** 2 + (s / 3.15) ** 2) - r) * 2.2, np.abs(u + skirt / 2) - skirt / 2) * 0.85
            if K.get("coat"):  # the corners of the greatcoat buttoned back
                hem = np.maximum(hem, -(f * 0.8 + 0.9 * t * 2.2 - 0.6 - (1 - t) * 4.5) * -1 - 3.0)
            o.append((hem, cloth, np.where((np.abs(s) < 0.2) & (f > 0), -0.9, -0.25)))
        belt = np.maximum((flat - 1.09) * 2.2, np.abs(u - 1.5) - 0.62) * 0.85
        o.append((belt, K["belt"]))
        o.append((rbox(q, (deep_at(1.5) + 0.1, 0, 1.5), (0.3, 0.75, 0.62), 0.1), "brass"))
        # Straps over the shoulders.
        if K.get("straps"):
            strap = np.maximum(np.maximum((flat - 1.06) * 2.2, np.abs(np.abs(s) - 1.95) - 0.42), np.abs(u - 6) - 4.6) * 0.85
            o.append((strap, K["belt"] if K["straps"] is True else K["straps"]))
        for c, h, m in K.get("pouches", []):
            o.append((rbox(q, c, h, 0.28), m, np.where(np.abs(q[..., 2] - c[2] - h[2] * 0.25) < 0.17, -1.2, 0.2)))
        for c, h, m in ([] if P.get("no_pack") else K.get("pack", [])):
            o.append((rbox(q, c, h, 0.7), m, np.where(np.abs(np.abs(s - c[1]) - h[1] * 0.5) < 0.2, -0.9, 0)))
        if K.get("gas_bag"):
            o.append((rbox(q, (2.9, 0, 6.6), (0.95, 1.8, 1.35), 0.4), K["gas_bag"], np.where(np.abs(u - 7.1) < 0.18, -1.2, 0.3)))
        if K.get("roll"):  # the greatcoat rolled over one shoulder
            across = s * 0.80 + (u - 5.2) * 0.60
            along = -s * 0.60 + (u - 5.2) * 0.80
            ring = np.hypot(np.sqrt((f / 1.0) ** 2 + (along / 1.75) ** 2) - 3.35, across) - 1.15
            o.append((ring * 0.75, K["roll"], np.where(np.abs(np.mod(np.arctan2(along, f) * 3.2, 2.0) - 1) < 0.14, -1.2, 0.2)))
        # Neck, collar and head.
        o.append((cap(p, neck - up * 0.5, neck + up * 1.6, 1.35), "skin", -0.8 * np.ones_like(f)))
        o.append((cyl(p, neck - up * 0.5, neck + up * 0.75, 1.85), K.get("collar", cloth), 0.3 * np.ones_like(f)))
        g = (p - skull) @ head.T / HEAD
        body = len(o)
        a, b, c = np.moveaxis(g, -1, 0)
        face = np.minimum(ball(g, (0, 0, 0.3), (2.35, 2.05, 2.5)), ball(g, (0.65, 0, -1.0), (1.75, 1.55, 1.5)))
        o.append((face, "skin", np.where(a < -0.3, 0.1, 0.9)))
        o.append((ball(g, (-1.5, 0, 0.0), (1.35, 2.05, 1.9)), "hair"))
        o.append((ball(g, (-0.25, 2.0, -0.1), (0.5, 0.35, 0.75)), "skin"))
        o.append((ball(g, (2.45, 0, -0.35), (0.62, 0.45, 0.65)), "skin", 1.1 * np.ones_like(f)))
        for e in (0.95, -0.95):
            o.append((ball(g, (2.12, e, 0.2), (0.3, 0.3, 0.42)), "eye"))
        if K.get("moustache"):
            o.append((ball(g, (2.12, 0, -1.2), (0.5, 1.2, 0.36)), "hair"))
        if P.get("bandage"):
            o.append((np.maximum(ball(g, (0, 0, 0.8), (2.75, 2.5, 2.6)), np.abs(c - 1.75 + b * 0.12) - 0.9), "linen",))
            o.append((ball(g, (1.5, 1.8, 1.9), (0.6, 0.6, 0.45)), "blood"))
            o.append((ball(g, (-0.3, 0, 1.0), (2.4, 2.2, 2.5)), "hair"))
        elif not P.get("bare"):
            o += headgear(K["hat"], g - v(0, 0, 0.45))
        for j in range(body, len(o)):
            o[j] = (o[j][0] * HEAD,) + o[j][1:]
        # Arms and legs.
        for w in ("near", "far"):
            elbow, hand, root, knee, ankle, toe = limbs[w]
            dull = np.full(f.shape, 0.0 if w == "near" else -0.8)
            o.append((np.minimum(cap(p, shoulder[w], elbow, 1.75, 1.45), cap(p, elbow, hand - unit(hand - elbow) * 0.9, 1.45, 1.2)), K.get("sleeves", cloth), dull))
            o.append((ball(p, hand, 1.15), "skin", dull + 0.6))
            o.append((cap(p, root, knee, 2.15, 1.65), legs, dull))
            shin = unit(ankle - knee)
            t = (p - knee) @ shin
            if K["shins"] == "boots":
                o.append((cap(p, knee, knee + shin * 2.4, 1.65, 1.55), legs, dull))
                o.append((cap(p, knee + shin * 2.4, ankle, 1.75, 1.25), "black" if K.get("boot") is None else K["boot"], dull + 0.5))
            else:
                wrap = np.where(np.mod(t + 0.25 * ((p - knee) @ toe), 1.3) < 0.4, -0.95, 0.15)
                o.append((cap(p, knee, ankle, 1.62, 1.15), K["shins"], dull + wrap))
            boot = K.get("boot") or "black"
            o.append((cap(p, ankle - shin * 0.1, ankle + shin * 0.35 + toe * 2.3, 1.15, 0.95), boot, dull + 0.4))
        if P.get("sling"):
            o.append((np.maximum(np.maximum((flat - 1.12) * 2.2, np.abs(s * 0.75 + (u - 5.5) * 0.66) - 0.9), -f) * 0.8, "linen"))
        if gun is not None:
            o += rifle(p, gun[0], gun[1], K, P.get("fixed", True) and K.get("bayonet", 0))
        if P.get("dropped"):
            o += rifle(p, v(*P["dropped"][0]), unit(v(np.cos(np.radians(P["dropped"][1])), 0, np.sin(np.radians(P["dropped"][1])))), K, 0)
        if P.get("stretcher"):
            z = P["stretcher"]
            for y in (4.6, -4.6):
                o.append((cap(p, (-18, y, z), (18, y, z), 0.55), "wood"))
                for x in (-13, 13):
                    o.append((cap(p, (x, y, z), (x, y, 0.4), 0.5), "wood"))
            o.append((rbox(p, (0, 0, z), (14.5, 4.3, 0.3), 0.2), "linen", -0.9 * np.ones_like(f)))
        return o

    def deep_at(at):
        return 2.35 + 0.35 * np.sin(np.pi * at / BACK)
    return model


def rifle(p, butt, way, K, bayonet):
    """A rifle from its butt, K["rifle"] long, its bolt on the near side."""
    L = K.get("rifle", 21.0)
    down = unit(np.cross(way, v(0, 1, 0)))
    if down[2] > 0:
        down = -down
    o = [(cap(p, butt + down * 0.7, butt + way * 5.2, 0.92, 0.55), "wood"),
         (cap(p, butt + way * 5.2, butt + way * (L - K.get("muzzle", 1.6)), 0.56, 0.44), "wood"),
         (cap(p, butt + way * 5.6 - down * 0.45, butt + way * L - down * 0.3, 0.34, 0.3), "metal"),
         (cap(p, butt + way * 6.8 + v(0, 0.9, 0), butt + way * 6.4 + v(0, 1.4, 0) + down * 0.5, 0.4), "metal"),
         (cyl(p, butt + way * (L * 0.66), butt + way * (L * 0.66 + 0.5), 0.85), "metal")]
    if K.get("magazine"):
        o.append((cap(p, butt + way * 7.6 + down * 0.6, butt + way * 9.0 + down * 1.3, 0.55), "metal"))
    if bayonet:
        r = K.get("blade", 0.34)
        o.append((cap(p, butt + way * (L - 1.2) + down * 0.35, butt + way * (L + bayonet) + down * 0.25, r, r * 0.75), "metal", 1.3 * np.ones(p.shape[:-1])))
    return o


# ---------- what each army wears ----------

def pair(front, side, height, h, m):
    return [((front, side, height), h, m), ((front, -side, height), h, m)]


KITS = {
    # The Tommy of 1916: Brodie helmet, service dress, 1908 webbing, puttees, SMLE.
    "british_1": {"cloth": "khaki", "legs": "khaki", "shins": "khaki_dark", "boot": "leather", "belt": "webbing", "straps": True, "hat": "brodie",
        "buttons": "brass", "skirt": 3.6, "rifle": 20.5, "muzzle": 0.6, "magazine": True, "bayonet": 6.5, "blade": 0.42, "moustache": False,
        "pouches": pair(2.35, 1.75, 2.75, (0.75, 1.15, 1.3), "webbing"),
        "pack": [((-3.7, 0, 7.4), (1.35, 2.5, 2.6), "webbing"), ((-1.0, 3.5, -0.6), (1.4, 0.8, 1.5), "webbing")]},
    # The same man after months in the line: sacking on the helmet, a leather
    # jerkin, his gas helmet bag on the chest.
    "british_2": {"cloth": "khaki", "vest": "jerkin", "legs": "khaki", "shins": "khaki_dark", "boot": "leather", "belt": "webbing", "hat": "brodie_sacking",
        "skirt": 3.6, "rifle": 20.5, "muzzle": 0.6, "magazine": True, "bayonet": 6.5, "blade": 0.42, "moustache": True, "gas_bag": "webbing",
        "pouches": pair(2.35, 1.9, 2.7, (0.75, 1.05, 1.25), "webbing"),
        "pack": [((-1.0, 3.5, -0.6), (1.4, 0.8, 1.5), "webbing")]},
    # The new steel helmet, the plain field blouse, marching boots, Gewehr 98.
    "german_1": {"cloth": "grey", "legs": "grey_dark", "shins": "boots", "belt": "leather", "straps": False, "hat": "stahlhelm", "collar": "grey_dark",
        "skirt": 3.6, "rifle": 22.6, "muzzle": 1.8, "bayonet": 7.0, "blade": 0.42,
        "pouches": [((2.35, y, 2.0), (0.8, 0.62, 1.05), "leather") for y in (1.35, 2.65, -1.35, -2.65)],
        "pack": [((-1.4, 3.6, -0.4), (1.3, 0.9, 1.4), "cover"), ((-1.9, -2.4, -0.6), (1.0, 1.0, 1.7), "metal")]},
    # The spiked helmet under its drab cover, hide pack, greatcoat rolled on it.
    "german_2": {"cloth": "grey", "legs": "grey_dark", "shins": "boots", "belt": "leather", "straps": True, "hat": "pickelhaube", "collar": "blood", "buttons": "brass",
        "skirt": 3.6, "rifle": 22.6, "muzzle": 1.8, "bayonet": 7.0, "blade": 0.42, "moustache": True,
        "pouches": [((2.35, y, 2.0), (0.8, 0.62, 1.05), "leather") for y in (1.35, 2.65, -1.35, -2.65)],
        "pack": [((-3.9, 0, 6.6), (1.5, 2.7, 2.9), "jerkin"), ((-3.9, 0, 9.9), (1.25, 3.1, 0.95), "grey_dark")]},
    # The poilu: Adrian helmet, horizon blue greatcoat buttoned back, Lebel and
    # its long needle bayonet.
    "french": {"cloth": "blue", "legs": "blue_dark", "shins": "blue_dark", "boot": "leather", "belt": "leather", "straps": True, "hat": "adrian", "breast": True, "coat": True,
        "skirt": 7.0, "rifle": 23.6, "muzzle": 1.8, "bayonet": 9.5, "blade": 0.26, "moustache": True,
        "pouches": pair(2.35, 1.8, 2.0, (0.85, 1.1, 1.1), "leather"),
        "pack": [((-3.7, 0, 6.8), (1.3, 2.5, 2.6), "leather"), ((-3.7, 0, 9.8), (1.1, 2.9, 0.95), "blue_dark"), ((-0.6, 3.5, -1.4), (1.6, 0.9, 1.7), "sacking")]},
    # The Russian rifleman: peaked cap, shirt-tunic, greatcoat rolled over the
    # shoulder, high boots, the Mosin with its bayonet always fixed.
    "russian": {"cloth": "green", "legs": "green_dark", "shins": "boots", "belt": "leather", "hat": "furazhka", "roll": "coat", "skirt": 4.2,
        "rifle": 23.6, "muzzle": 1.5, "magazine": True, "bayonet": 8.5, "blade": 0.27, "moustache": True,
        "pouches": pair(2.35, 1.9, 1.7, (0.85, 1.0, 1.05), "leather"),
        "pack": [((-1.2, 3.5, -0.8), (1.4, 0.9, 1.6), "sacking")]},
    # The Ottoman infantryman: cloth-wrapped kabalak, sandy khaki, puttees, Mauser.
    "turkish": {"cloth": "sand", "legs": "sand_dark", "shins": "sand_dark", "boot": "leather", "belt": "leather", "straps": True, "hat": "kabalak", "buttons": "leather",
        "skirt": 3.8, "rifle": 22.4, "muzzle": 1.7, "bayonet": 7.0, "blade": 0.42, "moustache": True,
        "pouches": [((2.35, y, 2.0), (0.8, 0.62, 1.05), "leather") for y in (1.35, 2.65, -1.35, -2.65)],
        "pack": [((-3.5, 0, 6.6), (1.2, 2.4, 2.3), "sacking"), ((-1.0, 3.5, -0.6), (1.3, 0.85, 1.4), "sacking")]},
}

# ---------- poses ----------
# hip (x, z); lean forward in degrees; hands: a place (x, y, z) or so far along
# the rifle; feet: ankle (x, z), toes up or down in degrees; rifle: butt, angle.

POSES = {
    # On the fire step, aiming.
    "aim": {"hip": (-1.5, 15.6), "lean": 5, "turn": 30, "nod": 8, "chin": 1.3, "rifle": ((2.0, 1.4, 25.0), 0), "hands": {"near": 5.6, "far": 13.0},
        "elbows": {"near": (-0.2, 0.9, -0.9), "far": (0, -0.1, -1)}, "feet": {"near": (-5.0, 1.2), "far": (2.8, 1.2)}, "fixed": False},
    "walk_1": {"hip": (-0.5, 15.0), "lean": 7, "rifle": ((-1.6, 3.2, 16.6), 12), "hands": {"near": 5.4, "far": 12.4},
        "feet": {"near": (5.4, 1.4, 14), "far": (-7.0, 2.6, -32)}},
    "walk_2": {"hip": (-0.5, 15.6), "lean": 6, "rifle": ((-1.6, 3.2, 17.2), 12), "hands": {"near": 5.4, "far": 12.4},
        "feet": {"near": (-0.8, 1.2), "far": (-1.4, 4.6, -22)}, "knees": {"far": (1, 0, 0.5)}},
    # Bent low, going forward.
    "stoop": {"hip": (-3.6, 12.2), "lean": 34, "nod": 6, "chin": 1.2, "rifle": ((-0.8, 3.2, 14.8), 4), "hands": {"near": 5.4, "far": 12.0},
        "feet": {"near": (3.6, 1.2), "far": (-9.0, 2.4, -30)}},
    "prone": {"hip": (-4.5, 2.6), "lean": 78, "turn": 20, "nod": 2, "chin": 0.6, "low": True, "rifle": ((8.4, 1.6, 6.0), 0), "hands": {"near": 5.0, "far": 11.0},
        "elbows": {"near": (0.1, 0.6, -1), "far": (0.3, -0.4, -1)}, "feet": {"near": (-18.6, 1.4, -160, 1.6), "far": (-18.2, 1.4, -160, -1.6)}, "knees": {"near": (0, 0.4, -1), "far": (0, -0.4, -1)}, "fixed": False},
    # Sitting wounded, an arm in a sling.
    "wounded": {"hip": (-3.5, 2.5), "lean": -14, "turn": 40, "nod": 12, "low": True, "no_pack": True, "sling": True, "bandage": True, "hands": {"near": (0.6, 3.2, 8.4), "far": (-9.0, -3.0, 1.2)},
        "feet": {"near": (9.6, 1.3, 55), "far": (4.6, 1.4, 25)}, "knees": {"near": (0.2, 0.2, 1), "far": (0.3, 0, 1)}},
    "stretcher": {"hip": (-0.5, 6.6), "supine": True, "low": True, "no_pack": True, "bandage": True, "stretcher": 3.6, "hands": {"near": (3.4, 1.6, 9.8), "far": (1.6, -3.4, 7.0)},
        "elbows": {"near": (-0.3, 1, 0), "far": (0, -1, 0)}, "feet": {"near": (-14.8, 5.9, 90), "far": (-14.8, 5.9, 80)}, "knees": {"near": (0, 0, 1), "far": (0, 0, 1)}},
    "dead": {"hip": (-3.5, 2.7), "lean": 92, "turn": 28, "nod": 82, "chin": 0.3, "low": True, "hands": {"near": (12.6, 5.0, 1.1), "far": (13.2, -3.0, 1.1)},
        "elbows": {"near": (0.4, 1, 0), "far": (0, -1, 0)}, "feet": {"near": (-17.4, 1.4, -170, 2.2), "far": (-15.0, 1.4, -160, -2.4)}, "knees": {"near": (0, 0.4, 1), "far": (0, -1, 0.1)}, "dropped": ((-3.0, 8.2, 0.7), 0)},
    # At a machine gun, or any work with both hands.
    "gunner": {"hip": (-4.4, 11.0), "lean": 22, "nod": 4, "chin": 1.0, "hands": {"near": (6.2, 2.6, 17.4), "far": (6.0, -1.6, 17.8)},
        "feet": {"near": (1.8, 1.2), "far": (-7.6, 1.8, -14)}},
    # At ease, the rifle on the shoulder.
    "march": {"hip": (-0.5, 15.4), "lean": 1, "rifle": ((3.9, 4.3, 16.4), 118), "hands": {"near": 0.9, "far": (3.4, -3.6, 14.4)}, "fixed": False,
        "feet": {"near": (3.4, 1.2, 6), "far": (-4.6, 1.8, -18)}},
}


# ---------- painting ----------

NAMES = list(PALETTE)
COLOURS = np.array([[[int(c[i:i + 2], 16) for i in (1, 3, 5)] for c in PALETTE[n]] for n in NAMES], np.uint8)


def render(f):
    """The model as pixels, as pixel_models.render does it, for men: seen
    nearly side-on, faces and hands kept clear, no shadow on the ground (the
    game lays its own)."""
    W, H = CELL_SIZE
    gw, gh = W * SUP, H * SUP
    X, Y = np.meshgrid((np.arange(gw) + 0.5) / SUP * PIXEL - W / 2 * PIXEL, (H - FEET) * PIXEL - (np.arange(gh) + 0.5) / SUP * PIXEL)
    out, up = v(0, np.cos(TILT), np.sin(TILT)), v(0, -np.sin(TILT), np.cos(TILT))
    O = (X[..., None] * v(1, 0, 0) + Y[..., None] * up + out * 24).reshape(-1, 3)
    light = unit((-0.42, 0.72, 0.72))

    def nearest(p):
        parts = f(p)
        D = np.stack([o[0] for o in parts])
        k = D.argmin(0)
        return parts, k, np.take_along_axis(D, k[None], 0)[0]

    def march(o, way, far, n):
        t = np.zeros(len(o))
        live = np.ones(len(o), bool)
        hit = np.zeros(len(o), bool)
        for _ in range(n):
            i = np.where(live)[0]
            if not len(i):
                break
            d = nearest(o[i] + t[i, None] * way)[2]
            h = d < 0.05
            hit[i[h]] = True
            t[i] += np.where(h, 0, np.maximum(d * 0.85, 0.04))
            live[i[h]] = False
            live[i[t[i] > far]] = False
        return t, hit

    t, hit = march(O, -out, 48, 110)
    i = np.where(hit)[0]
    P = O[i] - t[i, None] * out
    parts, k, _ = nearest(P)
    e = 0.1
    g = np.stack([nearest(P + e * a)[2] - nearest(P - e * a)[2] for a in np.eye(3)], -1)
    g /= np.linalg.norm(g, axis=1)[:, None] + 1e-9
    names = np.empty(len(i), object)
    add = np.zeros(len(i))
    for j, o in enumerate(parts):
        w = k == j
        names[w] = o[1][w] if isinstance(o[1], np.ndarray) else o[1]
        if len(o) > 2:
            add[w] = np.broadcast_to(o[2], w.shape)[w]
    _, dark = march(P + g * 0.45, light, 14, 26)
    lam = np.clip(g @ light, 0, 1) * np.where(dark, np.where(names == "skin", 0.8, 0.5), 1)
    level = 0.75 + 3.7 * lam + add + (noise(P, 2.6, 3) - 0.5) * 0.7
    # Mud on the boots and up the shins, as far as it splashed.
    muddy = (P[:, 2] + (noise(P, 1.9, 5) - 0.5) * 3 < 1.3) & ~np.isin(names.astype(str), ["skin", "linen", "wood", "metal"])
    names[muddy] = "jerkin"
    mat, lev, dep = np.full(len(O), -1), np.zeros(len(O)), np.where(hit, t, 1e3)
    mat[i] = [NAMES.index(n) for n in names]
    lev[i] = level

    def cells(a):
        return a.reshape(H, SUP, W, SUP).transpose(0, 2, 1, 3).reshape(H, W, -1)
    mat, lev, dep = cells(mat), cells(lev), cells(dep)
    count = np.stack([(mat == j).sum(-1) for j in range(len(NAMES))], -1)
    # Small things that make the man (eyes, steel) win a pixel with fewer votes.
    for n, weight in (("eye", 2.0), ("metal", 1.5), ("brass", 1.8)):
        count = count.astype(float)
        count[..., NAMES.index(n)] *= weight
    solid = (mat >= 0).sum(-1) >= 4
    best = count.argmax(-1)
    of = mat == best[..., None]
    tone = (lev * of).sum(-1) / np.maximum(of.sum(-1), 1)
    depth = np.where(mat >= 0, dep, 0).sum(-1) / np.maximum((mat >= 0).sum(-1), 1)
    depth = np.where(solid, depth, 1e3)
    # A darker line where something nearer passes in front.
    seam = np.zeros((H, W))
    for ax, by in ((0, 1), (0, -1), (1, 1), (1, -1)):
        other = np.roll(depth, by, ax)
        seam = np.maximum(seam, np.where(solid & (other < depth - 1.3) & (other < 900), 1.5, 0))
    tone = tone - np.where(best == NAMES.index("skin"), seam * 0.7, seam)
    img = np.zeros((H, W, 4), np.uint8)
    q = np.clip(np.floor(tone), 0, 5).astype(int)
    img[solid] = np.concatenate([COLOURS[best[solid], q[solid]], np.full((solid.sum(), 1), 255, np.uint8)], 1)
    edge = np.zeros_like(solid)
    solid[[0, -1]] = solid[:, [0, -1]] = False
    img[~solid] = 0
    for ax, by in ((0, 1), (0, -1), (1, 1), (1, -1)):
        edge |= np.roll(solid, by, ax)
    img[edge & ~solid] = INK + (255,)
    return img


def cell(job):
    kit, pose = job
    return kit, pose, render(man(kit, pose))


def main():
    os.makedirs(OUT, exist_ok=True)
    args = sys.argv[1:]
    out = OUT
    poses = list(POSES)
    if "--draft" in args:  # a few poses into another folder, to look at
        out = args[args.index("--draft") + 1]
        poses = args[args.index("--draft") + 2].split(",")
        args = args[:args.index("--draft")]
    kits = args or list(KITS)
    sheets = {k: np.zeros((CELL_SIZE[1], CELL_SIZE[0] * len(poses), 4), np.uint8) for k in kits}
    with Pool(max(1, (os.cpu_count() or 4) - 2)) as pool:
        for kit, pose, img in pool.imap_unordered(cell, [(k, p) for k in kits for p in poses]):
            x = poses.index(pose) * CELL_SIZE[0]
            sheets[kit][:, x:x + CELL_SIZE[0]] = img
    for kit, sheet in sheets.items():
        Image.fromarray(sheet, "RGBA").save(os.path.join(out, kit + ".png"))
        print("%s.png" % kit)


if __name__ == "__main__":
    main()

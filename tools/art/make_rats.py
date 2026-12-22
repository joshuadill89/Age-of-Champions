#!/usr/bin/env python3
"""Giant forest rat sprite sheets (issue #227, D-048).

Same method and style as tools/art/make_goblins.py (192 px frames, feet at y=136, 1 px navy outline,
light from the upper left). The rat faces right like the goblins; the game flips it for left.

    python3 tools/art/make_rats.py                       # write the chosen option (B) into assets/ + manifest
    python3 tools/art/make_rats.py --preview /tmp/rats   # also render preview sheets of all three options

The owner picked option B (mangy dark rat) on #227; A and C are kept for the previews.
Animations: idle (8), run (6), attack1 bite (5), death (5, plays once; the game then fades the body out).
"""
import argparse
import json
import math
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_goblins import (CX, FEET_Y, FS, OUT, SMEAR, TOOTH, UNITS, Frame, pal, ROOT,  # noqa: E402
                          _label)

RAT_S = 1.85  # body-unit scale: back ~half a goblin's height, ears ~2/3

PINK = pal((240, 178, 172), (214, 138, 140), (164, 92, 108))

OPTIONS = {
    "A": dict(
        name="Brown-grey rat",
        blurb="classic sewer-rat look: grey-brown fur, pale belly, pink tail/ears/feet, black beady eyes",
        fur=pal((170, 152, 132), (126, 110, 98), (86, 74, 72)),
        belly=pal((214, 200, 176), (186, 170, 148), (140, 126, 112)),
        tail=PINK, skin=PINK, eye=(30, 26, 34, 255), shine=True, extras=()),
    "B": dict(
        name="Mangy dark rat",
        blurb="near-black matted fur with spiky tufts, bald patch, torn ear, sickly tail, glowing red eyes",
        fur=pal((104, 98, 116), (70, 66, 82), (44, 40, 56)),
        belly=pal((132, 124, 128), (104, 96, 104), (76, 70, 82)),
        tail=pal((206, 160, 158), (168, 122, 126), (120, 84, 98)),
        skin=pal((214, 158, 156), (178, 120, 126), (126, 82, 98)),
        eye=(236, 52, 48, 255), shine=False, extras=("tufts", "bald", "torn")),
    "C": dict(
        name="Reddish forest rat",
        blurb="rust-red woodland fur, darker back stripe, cream belly/cheeks, dark ear tips, amber eyes",
        fur=pal((216, 138, 82), (174, 96, 60), (122, 62, 48)),
        belly=pal((246, 226, 184), (228, 204, 158), (184, 156, 120)),
        tail=pal((226, 160, 140), (190, 124, 112), (140, 86, 86)),
        skin=pal((236, 168, 156), (206, 130, 128), (156, 88, 100)),
        eye=(250, 196, 64, 255), shine=True, extras=("stripe", "tips")),
}


class Pose:
    def __init__(self, **kw):
        self.bob = 0.0
        self.lean = 0.0          # head / shoulders forward
        self.hd = 0.0            # head up/down
        self.legs = (0.0, 0.0, 0.0, 0.0)   # hind dx, hind lift, front dx, front lift
        self.ear = 0.0           # ear flick / flatten
        self.tail = 0.0          # tail sway phase (radians)
        self.nose = 0.0          # sniff twitch
        self.mouth = 0.0         # 0 closed .. 1 wide open
        self.squint = False
        self.chomp = 0.0         # bite smear strength
        self.__dict__.update(kw)


class Rat:
    def __init__(self, opt):
        self.o = OPTIONS[opt]
        self.s = RAT_S

    # ---------------------------------------------------------------- parts
    def tail(self, f, p, b):
        o = self.o
        base = (-12.5, -7.5 + b * 0.6)
        pts = []
        n = 14
        for i in range(n + 1):
            t = i / n
            x = base[0] - 23 * t
            y = base[1] + 7.2 * t - 6.5 * t ** 3 + math.sin(p.tail + t * 2.4) * 2.2 * t
            pts.append((x, min(y, -0.6)))
        f.begin()
        for i in range(n):
            w = 2.7 - 1.9 * (i / n)
            f.line([pts[i], pts[i + 1]], o["tail"]["b"], w)
        f.end([o["tail"]])
        f.d = ImageDraw.Draw(f.im)   # faint ring marks
        for i in range(2, n - 2, 3):
            f.pixel(*pts[i], o["tail"]["d"], 0.9)

    def leg(self, f, x, top, dx, lift, col, paw_col, hind):
        f.begin()
        if hind:
            f.rect(x - 1.5 + dx, top, x + 1.5 + dx, -0.8 - lift, col)
            f.ellipse(x + 1.3 + dx, -1.0 - lift, 2.9, 1.15, paw_col)
        else:
            f.rect(x - 1.1 + dx, top, x + 1.1 + dx, -0.8 - lift, col)
            f.ellipse(x + 0.9 + dx, -1.0 - lift, 2.2, 1.05, paw_col)
        f.end([self.o["fur"], self.o["skin"]])

    def frame(self, p, shadow=True):
        o = self.o
        fur, belly, skin = o["fur"], o["belly"], o["skin"]
        f = Frame(self.s)
        b, ln = p.bob, p.lean
        if shadow:
            d = ImageDraw.Draw(f.im)
            x0, y0 = f.T(-14, -2.6)
            x1, y1 = f.T(15 + ln * 0.5, 2.6)
            d.ellipse([round(x0), round(y0), round(x1), round(y1)], fill=(22, 28, 46, 69))

        self.tail(f, p, b)
        hl, hlift, fdx, flift = p.legs
        # far legs (darker)
        self.leg(f, -5.5, -6 + b, -hl * 0.8, hlift * 0.5, fur["d"], skin["d"], True)
        self.leg(f, 7.5 + ln * 0.7, -5 + b, -fdx * 0.8, flift * 0.5, fur["d"], skin["d"], False)

        # far ear (behind head)
        hx, hy = 11.5 + ln, -9.5 + b + p.hd
        f.begin()
        f.ellipse(hx - 4.2, hy - 4.6 - p.ear * 0.5, 2.9, 3.4, fur["d"])
        f.end()

        # body: big hunched haunch, torso, neck, belly
        f.begin()
        f.ellipse(-6, -9.5 + b, 9, 8.2, fur["b"])
        f.ellipse(-0.5 + ln * 0.4, -8 + b, 10, 6.6, fur["b"])
        f.ellipse(6 + ln * 0.8, -7.5 + b + p.hd * 0.4, 6, 5.4, fur["b"])
        if "tufts" in o["extras"]:   # matted spikes along the back
            for x, y, h in ((-11, -15.5, 3.2), (-7.5, -17.2, 3.8), (-3.5, -16.4, 3.4), (0.5, -14.4, 3.0),
                            (4, -12.6, 2.4)):
                f.poly([(x - 1.8, y + 1.6 + b), (x + 0.4, y - h + b), (x + 1.9, y + 1.8 + b)], fur["b"])
        f.ellipse(1 + ln * 0.4, -4.4 + b, 9, 2.6, belly["b"])
        f.ellipse(-6.5, -5.0 + b, 6, 3.0, belly["b"])
        f.end([fur, belly])
        f.d = ImageDraw.Draw(f.im)
        if "stripe" in o["extras"]:     # darker dorsal stripe (no outline)
            f.ellipse(-6, -15.0 + b, 6.2, 1.4, fur["d"])
            f.ellipse(1 + ln * 0.4, -13.2 + b, 5.0, 1.1, fur["d"])
        if "bald" in o["extras"]:
            f.ellipse(-8, -10 + b, 2.6, 1.9, skin["d"])
            f.ellipse(-7.6, -10.3 + b, 1.6, 1.1, skin["b"])
        # haunch fold line
        f.line([(-2.5, -11 + b), (-1.5, -7 + b), (-3, -4.8 + b)], fur["d"], 0.7)

        # head
        f.begin()
        f.ellipse(hx, hy, 5.6, 4.7, fur["b"])
        sn = p.nose
        jaw = p.mouth * 2.2
        f.poly([(hx + 2, hy - 4.2), (hx + 9.2, hy - 0.8 + sn), (hx + 9.4, hy + 0.9 + sn),
                (hx + 6.5, hy + 2.2 - jaw * 0.3), (hx + 1.5, hy + 4.2)], fur["b"])
        if "stripe" in o["extras"] or o["name"].startswith("Brown"):   # pale cheek
            f.ellipse(hx + 1.5, hy + 2.2, 3.4, 2.0, belly["b"])
        f.end([fur, belly])
        if p.mouth > 0.05:   # lower jaw drops open
            f.begin()
            f.poly([(hx + 1.5, hy + 2.6), (hx + 7.2, hy + 2.0 + jaw), (hx + 6.6, hy + 3.4 + jaw),
                    (hx + 1.5, hy + 4.4)], fur["b"])
            f.end([fur])
            f.d = ImageDraw.Draw(f.im)
            f.poly([(hx + 3, hy + 2.4), (hx + 7.6, hy + 1.6), (hx + 7, hy + 2.4 + jaw * 0.9),
                    (hx + 3, hy + 3.3)], (120, 40, 56, 255))
        f.d = ImageDraw.Draw(f.im)
        # big buck teeth
        tx, ty = hx + 7.2, hy + 1.4 - jaw * 0.3 + sn * 0.5
        f.rect(tx - 0.2, ty, tx + 1.3, ty + 1.8 + p.mouth * 0.6, TOOTH)
        if p.mouth > 0.05:
            f.rect(tx - 0.6, hy + 1.6 + jaw, tx + 0.8, hy + 2.8 + jaw, TOOTH)
        # nose
        f.ellipse(hx + 9.4, hy - 0.2 + sn, 1.25, 1.1, skin["b"])
        f.pixel(hx + 9.6, hy - 0.8 + sn, skin["l"], 0.8)

        # near ear: big and round
        ex, ey = hx - 1.6, hy - 5.6 - p.ear
        f.begin()
        f.ellipse(ex, ey, 3.7, 4.2, fur["b"])
        f.end([fur])
        f.d = ImageDraw.Draw(f.im)
        f.ellipse(ex + 0.5, ey + 0.5, 2.3, 2.9, skin["b"])
        f.ellipse(ex + 0.9, ey + 1.2, 1.3, 1.8, skin["d"])
        if "tips" in o["extras"]:
            f.ellipse(ex - 0.6, ey - 3.1, 2.4, 1.1, fur["d"])
        if "torn" in o["extras"]:   # notch bitten out of the ear
            f.poly([(ex + 1.2, ey - 4.6), (ex + 3.8, ey - 3.6), (ex + 1.8, ey - 1.6)], (0, 0, 0, 0))
            f.d.line([tuple(round(v) for v in f.T(ex + 1.2, ey - 4.2)), tuple(round(v) for v in f.T(ex + 1.9, ey - 1.8)),
                      tuple(round(v) for v in f.T(ex + 3.6, ey - 3.2))], fill=OUT, width=1)

        # eye
        ix, iy = hx + 3.2, hy - 1.6
        if p.squint:
            f.line([(ix - 1.4, iy - 0.6), (ix + 1.2, iy + 0.2)], OUT, 0.7)
        else:
            f.ellipse(ix, iy, 1.35, 1.35, OUT)
            f.ellipse(ix, iy, 0.95, 0.95, o["eye"])
            if o["shine"]:
                f.pixel(ix - 0.6, iy - 0.8, (255, 255, 255, 255), 0.8)
            else:
                f.pixel(ix + 0.1, iy - 0.6, (255, 210, 180, 255), 0.7)
        # brow for the menacing ones
        if o["name"].startswith(("Mangy", "Reddish")) and not p.squint:
            f.line([(ix - 1.8, iy - 2.4), (ix + 1.6, iy - 1.3)], OUT, 0.6)
        # whiskers
        wx, wy = hx + 8.2, hy + 0.4 + sn
        wc = (232, 226, 214, 255) if o["name"].startswith("Mangy") else OUT
        for dy in (-1.6, 0.4):
            f.line([(wx, wy), (wx + 5.5, wy + dy - 0.6)], wc, 0.45)

        # near legs on top
        self.leg(f, -4.0, -5.5 + b, hl, hlift, fur["b"], skin["b"], True)
        self.leg(f, 9.0 + ln * 0.8, -4.5 + b + p.hd * 0.3, fdx, flift, fur["b"], skin["b"], False)

        if p.chomp > 0:   # bite smear in front of the snout
            layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
            d = ImageDraw.Draw(layer)
            cx, cy = f.T(hx + 11, hy + 1.5)
            r = 6.5 * f.s
            al = int(200 * p.chomp)
            d.arc([cx - r, cy - r, cx + r, cy + r], 200, 340, fill=SMEAR + (al,), width=max(2, round(1.3 * f.s)))
            d.arc([cx - r, cy - r * 0.6, cx + r, cy + r * 1.4], 20, 160, fill=SMEAR + (al,), width=max(2, round(1.3 * f.s)))
            f.im.alpha_composite(layer)
        return f.im

    def dead_frame(self, settle):
        """lying on its back, feet in the air"""
        o = self.o
        fur, belly, skin = o["fur"], o["belly"], o["skin"]
        f = Frame(self.s)
        d = ImageDraw.Draw(f.im)
        x0, y0 = f.T(-15, -2.4)
        x1, y1 = f.T(16, 2.4)
        d.ellipse([round(x0), round(y0), round(x1), round(y1)], fill=(22, 28, 46, 69))
        b = settle
        # limp tail along the ground
        f.begin()
        pts = [(-12, -3 + b * 0.5), (-18, -1.8), (-25, -1.0), (-31, -1.3), (-34, -2.4)]
        for i in range(len(pts) - 1):
            f.line([pts[i], pts[i + 1]], o["tail"]["b"], 2.6 - 0.45 * i)
        f.end([o["tail"]])
        # legs up (drawn first; body covers their tops)
        for x, ang, L, hind in ((-7, -112, 7.0, True), (-3.5, -78, 6.5, True), (6, -104, 6.0, False), (9.5, -72, 5.6, False)):
            a = math.radians(ang)
            top = (x + math.cos(a) * L, -8 + b + math.sin(a) * L)
            f.begin()
            f.line([(x, -6 + b), top], fur["b"], 2.4 if hind else 1.9)
            f.ellipse(top[0], top[1], 1.6 if hind else 1.3, 1.4, skin["b"])
            f.end([fur, skin])
        f.begin()
        f.ellipse(-2, -4.8 + b, 12.5, 4.8, fur["b"])
        f.ellipse(-2, -7.0 + b, 10.5, 2.6, belly["b"])
        f.end([fur, belly])
        # head tipped back, resting on the ground
        hx, hy = 12.5, -4.4 + b * 0.5
        f.begin()
        f.ellipse(hx - 5, hy + 1.5, 3.4, 2.6, fur["d"])   # flopped ear
        f.end()
        f.begin()
        f.ellipse(hx, hy, 5.0, 4.0, fur["b"])
        f.poly([(hx + 2, hy - 3.4), (hx + 8.6, hy - 1.6), (hx + 8.8, hy + 0.4), (hx + 2, hy + 3.4)], fur["b"])
        f.end([fur])
        f.d = ImageDraw.Draw(f.im)
        f.ellipse(hx + 8.6, hy - 0.6, 1.2, 1.0, skin["b"])
        f.rect(hx + 6.6, hy + 0.6, hx + 7.9, hy + 2.2, TOOTH)
        f.poly([(hx + 5.0, hy + 1.2), (hx + 6.4, hy + 1.4), (hx + 6.2, hy + 3.6), (hx + 5.2, hy + 3.4)], skin["b"])  # tongue
        ix, iy = hx + 2.6, hy - 1.4   # X eye
        f.line([(ix - 1.1, iy - 1.1), (ix + 1.1, iy + 1.1)], OUT, 0.55)
        f.line([(ix - 1.1, iy + 1.1), (ix + 1.1, iy - 1.1)], OUT, 0.55)
        return f.im

    # ---------------------------------------------------------------- animations
    def anims(self):
        A = {}
        idle = []
        for i in range(8):
            t = i / 8 * 2 * math.pi
            bob = -0.5 * (1 - math.cos(t)) * 0.8
            idle.append(self.frame(Pose(bob=bob, tail=t, nose=(-0.4 if i in (2, 3, 6) else 0.0),
                                        ear=(1.0 if i in (5, 6) else 0.0), hd=(0.4 if i in (2, 3) else 0.0))))
        A["idle"] = idle
        run = []
        for i in range(6):
            t = i / 6 * 2 * math.pi
            bob = -abs(math.sin(t)) * 1.8
            legs = (-3.2 * math.sin(t), max(0, -math.cos(t)) * 2.4, 3.6 * math.sin(t), max(0, math.cos(t)) * 2.4)
            run.append(self.frame(Pose(bob=bob, lean=1.2 + 0.6 * math.sin(t), legs=legs, tail=t * 1.5,
                                       ear=-0.6, hd=0.4 * math.cos(t))))
        A["run"] = run
        seq = [dict(bob=0.8, lean=-1.2, ear=-0.8, hd=0.6),
               dict(bob=0.2, lean=-2.2, hd=-1.8, mouth=0.6, ear=-0.4, legs=(0, 0, -1, 0)),
               dict(bob=-1.0, lean=4.0, hd=0.4, mouth=1.0, legs=(-1.5, 0, 3.5, 1.5), chomp=0.7),
               dict(bob=-0.4, lean=3.4, hd=0.8, mouth=0.0, legs=(-1, 0, 3, 0), chomp=1.0, squint=True),
               dict(bob=0.0, lean=1.0, hd=0.3, legs=(-0.5, 0, 1, 0))]
        A["attack1"] = [self.frame(Pose(tail=0.5 * k, **kw)) for k, kw in enumerate(seq)]
        # death: hit -> tip over backwards -> lands on its back, feet up
        hit = self.frame(Pose(lean=-1.5, hd=-1.0, mouth=0.8, squint=True, ear=-1.2, bob=-0.5), shadow=False)
        deaths = [self.frame(Pose(lean=-1.5, hd=-1.0, mouth=0.8, squint=True, ear=-1.2, bob=-0.5))]
        for ang, piv_u in ((30, (-9, -1)), (155, (-1, -9))):
            fr = Frame(self.s)
            sh = ImageDraw.Draw(fr.im)
            x0, y0 = fr.T(-14, -2.6)
            x1, y1 = fr.T(15, 2.6)
            sh.ellipse([round(x0), round(y0), round(x1), round(y1)], fill=(22, 28, 46, 69))
            rot = hit.rotate(ang, resample=Image.NEAREST, center=fr.T(*piv_u))
            bb = rot.getbbox()
            drop = 0 if ang < 90 else (FEET_Y - 4) - bb[3]   # flipped over in mid-air, just above the ground
            fr.im.alpha_composite(rot, (0, drop))
            deaths.append(fr.im)
        deaths.append(self.dead_frame(-1.2))
        deaths.append(self.dead_frame(0.0))
        A["death"] = deaths
        return A


# ───────────────────────── preview sheet ─────────────────────────

PHONE = 1.5
SCALE = {"rat": 0.5, "goblin": 0.5, "villager": 0.5}


def unit_frame(key, anim, i):
    sheet = Image.open(os.path.join(UNITS, key, anim + ".png")).convert("RGBA")
    return sheet.crop((i * FS, 0, i * FS + FS, FS))


def iso_ground(w, h, forest_fn):
    atlas = Image.open(os.path.join(ROOT, "assets", "tilesets", "ts_iso_ground.png")).convert("RGBA")
    tiles = [atlas.crop((k * 64, 0, k * 64 + 64, 34)) for k in range(8)]
    img = Image.new("RGBA", (w, h), (92, 148, 76, 255))
    import random
    rng = random.Random(3)
    for gy in range(-2, h // 16 + 3):
        for gx in range(-2, w // 64 + 3):
            x = gx * 64 + (32 if gy % 2 else 0) - 32
            y = gy * 16 - 17
            img.alpha_composite(tiles[rng.randrange(8)], (x, y)) if 0 <= x + 64 and x < w else None
    return img


def props():
    atlas = Image.open(os.path.join(ROOT, "assets", "tilesets", "ts_props.png")).convert("RGBA")

    def crop(r):
        return atlas.crop((r[0], r[1], r[0] + r[2], r[1] + r[3]))
    return {"pine1": (crop((0, 54, 219, 190)), 0.36), "pine2": (crop((666, 122, 200, 122)), 0.32),
            "bare": (crop((222, 0, 213, 244)), 0.34), "grass": (crop((508, 917, 78, 59)), 0.46),
            "bush": (crop((76, 930, 67, 46)), 0.5)}


def place(img, spr, x, y, z):
    """bottom-centre anchor at (x, y), nearest-neighbour like the game"""
    s = spr.resize((max(1, round(spr.width * z)), max(1, round(spr.height * z))), Image.NEAREST)
    img.alpha_composite(s, (round(x - s.width / 2), round(y - s.height)))


def place_unit(img, fr, x, y, sc, flip=False):
    z = sc * PHONE
    if flip:
        fr = fr.transpose(Image.FLIP_LEFT_RIGHT)
    s = fr.resize((round(FS * z), round(FS * z)), Image.NEAREST)
    img.alpha_composite(s, (round(x - CX * z), round(y - FEET_Y * z)))


def mock_scene(anims, w=620, h=260):
    """in-game scale (phone, camera zoom 1): grass on the left, forest edge on the right"""
    scene = iso_ground(w, h, None)
    P = props()
    fx = 330
    items = [(95, "prop", "pine1", fx + 40), (88, "prop", "pine2", fx + 120), (100, "prop", "pine1", fx + 200),
             (92, "prop", "bare", fx + 270), (140, "prop", "pine1", fx + 85), (150, "prop", "pine2", fx + 175),
             (155, "prop", "pine1", fx + 255), (60, "prop", "pine1", fx + 160), (200, "prop", "bush", fx - 20),
             (240, "prop", "grass", 40)]
    items += [(150, "unit", ("villager", "idle_axe", 0, False), 60),
              (150, "unit", ("goblin", "idle", 0, True), 175),
              (156, "rat", (anims["attack1"][2], True), 118),        # rat biting the villager (mirrored)
              (170, "rat", (anims["idle"][0], True), 250),
              (172, "rat", (anims["run"][1], True), fx + 10),         # pack of 3 leaving the forest
              (196, "rat", (anims["run"][4], True), fx + 70),
              (214, "rat", (anims["idle"][3], True), fx + 15),
              (236, "rat", (anims["death"][4], False), 200)]
    for depth, kind, what, x in sorted(items, key=lambda t: t[0]):
        if kind == "prop":
            spr, z = P[what]
            place(scene, spr, x, depth, z * PHONE)
        elif kind == "unit":
            key, anim, i, flip = what
            place_unit(scene, unit_frame(key, anim, i), x, depth, SCALE[key], flip)
        else:
            fr, flip = what
            place_unit(scene, fr, x, depth, SCALE["rat"], flip)
    return scene


def render_preview(opt, anims, path):
    o = OPTIONS[opt]
    bb = None
    for frs in anims.values():
        for fr in frs:
            q = fr.getbbox()
            bb = q if bb is None else (min(bb[0], q[0]), min(bb[1], q[1]), max(bb[2], q[2]), max(bb[3], q[3]))
    crop = (bb[0] - 4, bb[1] - 4, bb[2] + 4, bb[3] + 4)
    cw, ch = crop[2] - crop[0], crop[3] - crop[1]
    Z = 2
    order = [("idle", "Idle (8 frames, 8 fps)"), ("run", "Walk / run (6 frames, 10 fps)"),
             ("attack1", "Bite attack (5 frames, 12 fps)"), ("death", "Death (5 frames, then lies still)")]
    per_row = 8
    gap = 6
    row_h = ch * Z + 22
    scene = mock_scene(anims)
    W = max(32 + per_row * (cw * Z + gap), 48 + scene.width * 3)
    top_h = 64
    H = top_h + len(order) * row_h + 30 + scene.height * 2 + 40
    img = Image.new("RGBA", (W, H), (40, 46, 60, 255))
    d = ImageDraw.Draw(img)
    _label(d, (16, 10), f"Issue #227 giant forest rat - option {opt}: {o['name']}")
    _label(d, (16, 26), o["blurb"])
    _label(d, (16, 42), "Frames at 2x (192 px frames like the goblins, cropped, facing right; the game mirrors for left).")
    y = top_h
    for key, title in order:
        _label(d, (16, y), title)
        x = 16
        for fr in anims[key]:
            c = fr.crop(crop).resize((cw * Z, ch * Z), Image.NEAREST)
            bg = Image.new("RGBA", c.size, (92, 148, 76, 255))
            bg.alpha_composite(c)
            img.alpha_composite(bg, (x, y + 14))
            x += cw * Z + gap
        y += row_h
    y += 10
    _label(d, (16, y), "In-game size on the phone (zoom 1): villager, goblin, rats; pack of 3 leaving the forest; dead rat")
    _label(d, (32 + scene.width, y), "Same scene zoomed 2x")
    img.alpha_composite(scene, (16, y + 16))
    img.alpha_composite(scene.resize((scene.width * 2, scene.height * 2), Image.NEAREST), (32 + scene.width, y + 16))
    img.convert("RGB").save(path)


CHOSEN = "B"
KEY = "giant_rat"
ANIM_META = {"idle": (8, True), "run": (10, True), "attack1": (12, False), "death": (8, False)}


def write_sheets(anims):
    manifest_path = os.path.join(UNITS, "manifest.json")
    with open(manifest_path) as fh:
        manifest = json.load(fh)
    d = os.path.join(UNITS, KEY)
    os.makedirs(d, exist_ok=True)
    entry = {"anims": {}, "feet_y": FEET_Y, "center_x": CX}
    for name, frames in anims.items():
        sheet = Image.new("RGBA", (FS * len(frames), FS), (0, 0, 0, 0))
        for i, fr in enumerate(frames):
            sheet.alpha_composite(fr, (i * FS, 0))
        sheet.save(os.path.join(d, name + ".png"))
        fps, loop = ANIM_META[name]
        entry["anims"][name] = {"file": name + ".png", "frames": len(frames), "frame_size": FS, "fps": fps, "loop": loop}
    manifest[KEY] = entry
    with open(manifest_path, "w") as fh:
        json.dump(manifest, fh, indent=1)
        fh.write("\n")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", help="directory for preview sheets of all three options")
    ap.add_argument("--no-write", action="store_true", help="do not write sheets/manifest into assets/")
    args = ap.parse_args()
    if not args.no_write:
        write_sheets(Rat(CHOSEN).anims())
    if args.preview:
        os.makedirs(args.preview, exist_ok=True)
        for opt in OPTIONS:
            slug = OPTIONS[opt]["name"].lower().replace(" ", "_").replace("-", "_")
            path = os.path.join(args.preview, f"rat_option_{opt}_{slug}.png")
            render_preview(opt, Rat(opt).anims(), path)
            print(path)


if __name__ == "__main__":
    main()

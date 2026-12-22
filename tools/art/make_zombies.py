#!/usr/bin/env python3
"""Zombie faction art PREVIEWS (issue #228). Nothing here is wired into the game yet.

    python3 tools/art/make_zombies.py                 # write the three preview sheets
    python3 tools/art/make_zombies.py --out some/dir  # ... somewhere else

Writes into docs/previews/zombies-228/:
    zombies_units.png      every class + the boss: idle / walk / attack / death frames
    zombies_buildings.png  Crypt (main base), Grave Mound (spawner, 2 variants), Bone Totem (tower)
    zombies_ingame.png     in-game-scale mock on the game's Tiny Swords grass tiles + a 2x zoom

Everything is drawn from simple shapes, in the same style as the goblins (make_goblins.py /
make_goblin_hall.py): 192 px unit frames, feet at y=136, facing right, 1 px dark navy outline
around every part, light from the upper left (light rim upper-left, dark crescent lower-right).
Only the mock background uses existing repo art (Tiny Swords grass tiles + our own unit sheets).

Units (scale = body units -> px, goblin is 1.45, goblin boss 2.5):
    shambler   basic melee: hunched, arms out, torn blue shirt, claw swipe
    ghoul      fast runner: crawls on all fours, bony spine, pounce + claw
    spitter    ranged: bloated with bile boils, spits a green glob
    brute      heavy: stitched patchwork giant with a butcher's cleaver
    lord       BOSS: the Zombie Lord, ~2x size, tarnished crown, purple robe, skull pauldrons,
               rusted greatsword, glowing green eyes
"""
import argparse
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from make_goblins import (OUT, SHADOW, FS, FEET_Y, CX, pal, shade, outline, Frame, along,
                          WOOD, METAL, BONE, LEATHER, RAG)
from make_goblin_hall import Canvas, curve, stake

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
UNITS = os.path.join(ROOT, "assets", "sprites", "units")
BUILDINGS = os.path.join(ROOT, "assets", "sprites", "buildings")
DEFAULT_OUT = os.path.join(ROOT, "docs", "previews", "zombies-228")

# ───────────────────────── palette ─────────────────────────
ZSKIN = pal((178, 198, 150), (134, 160, 116), (90, 116, 92))        # sickly grey-green
ZSKIN_GREY = pal((184, 178, 192), (140, 134, 156), (96, 90, 118))   # grey-violet (brute patches)
GHOUL_SKIN = pal((172, 184, 178), (126, 140, 138), (84, 96, 104))   # bluish corpse grey
LORD_SKIN = pal((200, 208, 176), (152, 166, 140), (104, 118, 104))
TUNIC = pal((130, 154, 176), (90, 112, 138), (60, 76, 102))         # faded blue shirt
PANTS = pal((152, 130, 106), (114, 96, 80), (80, 66, 60))
APRON = pal((214, 204, 176), (176, 164, 138), (130, 118, 104))
ROYAL = pal((156, 96, 176), (112, 62, 136), (74, 40, 98))           # Zombie Lord purple
TARNISH = pal((236, 216, 124), (190, 162, 72), (122, 120, 62))      # gold gone green
RUST = pal((200, 132, 88), (152, 92, 64), (104, 62, 54))
IRON = pal((156, 162, 176), (108, 114, 132), (72, 76, 96))
BILE = pal((220, 244, 116), (164, 208, 74), (106, 152, 62))
FLESH = pal((220, 136, 136), (172, 90, 100), (118, 56, 76))
HAIR = pal((120, 112, 104), (86, 80, 78), (60, 56, 60))
HAIR_PALE = pal((222, 222, 214), (180, 182, 178), (132, 134, 138))

EYE_Z = (204, 255, 120, 255)      # glowing eyes
SOCKET = (40, 46, 56, 255)
TOOTH = (236, 230, 200, 255)
GLOW = (150, 255, 176)
SMEAR = (214, 255, 214)
STITCH = OUT

# buildings
STONE = pal((190, 186, 200), (144, 140, 160), (100, 96, 120))
STONE_DARK = pal((150, 146, 166), (112, 108, 130), (78, 74, 98))
SLATE = pal((120, 112, 150), (86, 78, 116), (58, 52, 84))
MOSS = pal((150, 186, 96), (108, 146, 72), (72, 104, 60))
DIRT = pal((156, 120, 88), (118, 88, 66), (84, 62, 52))
DIRT_DARK = pal((122, 92, 72), (92, 68, 56), (64, 48, 46))
PIT = (36, 30, 38, 255)
GREEN_FLAME = [(230, 255, 200, 255), (150, 240, 120, 255), (70, 170, 90, 255)]
INNER_GLOW = (96, 200, 120)


# ───────────────────────── helpers ─────────────────────────

def on_top(f):
    """draw straight onto the composed frame (unoutlined details)"""
    f.d = ImageDraw.Draw(f.im)


def arm(f, sh, hand, sk, w=3.0, claws=True, sleeve=None, fist=False):
    f.begin()
    f.line([sh, hand], sk["b"], w)
    if fist:
        f.ellipse(hand[0], hand[1], w * 0.8, w * 0.8, sk["b"])
    else:
        f.ellipse(hand[0], hand[1], w * 0.65, w * 0.65, sk["b"])
    if claws:   # three bony fingers pointing along the arm
        a = math.atan2(hand[1] - sh[1], hand[0] - sh[0])
        for da in (-0.55, 0.0, 0.55):
            tip = (hand[0] + math.cos(a + da) * 3.2, hand[1] + math.sin(a + da) * 3.2)
            f.line([hand, tip], sk["b"], 0.9)
    if sleeve is not None:   # short torn sleeve over the shoulder
        f.ellipse(sh[0], sh[1] + 0.5, w * 0.95, w * 0.85, sleeve["b"])
    f.end([sk] + ([sleeve] if sleeve else []))


def zombie_face(f, hx, hy, rx, ry, sk, mouth_open=False, eye_glow=False, nose=True):
    """sunken glowing eyes, slack jaw, stitched forehead. Drawn on top of the head ellipse."""
    on_top(f)
    # eye sockets: the front one big, the far one small (lopsided rotting face)
    e1 = (hx + rx * 0.35, hy - ry * 0.1)
    e2 = (hx + rx * 0.82, hy - ry * 0.18)
    f.ellipse(e1[0], e1[1], 2.1, 2.0, sk["d"])
    f.ellipse(e2[0], e2[1], 1.4, 1.6, sk["d"])
    if eye_glow:
        lay = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        dd = ImageDraw.Draw(lay)
        for (ex, ey), r in ((e1, 3.4), (e2, 2.6)):
            px, py = f.T(ex, ey)
            rr = r * f.s
            dd.ellipse([px - rr, py - rr, px + rr, py + rr], fill=GLOW + (70,))
        f.im.alpha_composite(lay)
        on_top(f)
    f.ellipse(e1[0] + 0.3, e1[1], 1.1, 1.1, EYE_Z)
    f.ellipse(e2[0] + 0.2, e2[1], 0.8, 0.8, EYE_Z)
    # heavy brow
    f.line([(e1[0] - 2.2, e1[1] - 2.2), (e1[0] + 1.6, e1[1] - 1.6)], OUT, 0.8)
    # nose: two dark holes
    if nose:
        f.pixel(hx + rx * 0.72, hy + ry * 0.22, SOCKET, 0.9)
        f.pixel(hx + rx * 0.9, hy + ry * 0.18, SOCKET, 0.9)
    # mouth
    mx, my = hx + rx * 0.62, hy + ry * 0.58
    if mouth_open:
        f.ellipse(mx, my + 0.6, 2.8, 1.9, SOCKET)
        f.pixel(mx - 1.8, my - 0.6, TOOTH, 0.9)
        f.pixel(mx + 0.6, my - 0.8, TOOTH, 0.9)
        f.pixel(mx - 0.8, my + 1.6, TOOTH, 0.9)
    else:
        f.line([(mx - 2.6, my), (mx + 2.2, my - 0.4)], OUT, 0.7)
        f.pixel(mx - 1.6, my - 0.9, TOOTH, 0.9)
        f.pixel(mx + 0.8, my - 1.1, TOOTH, 0.9)
    # stitches across the forehead
    sx0, sy0 = hx - rx * 0.55, hy - ry * 0.55
    f.line([(sx0, sy0), (sx0 + rx * 0.6, sy0 - ry * 0.12)], sk["d"], 0.6)
    for k in range(3):
        x = sx0 + rx * 0.12 + k * rx * 0.2
        y = sy0 - k * ry * 0.04
        f.line([(x, y - 0.9), (x, y + 0.9)], STITCH, 0.5)


def smear_arc(f, pivot, a0, a1, r_out, r_in):
    lay = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    n = 10
    outer = [f.T(pivot[0] + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * r_out,
                 pivot[1] + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * r_out) for i in range(n + 1)]
    inner = [f.T(pivot[0] + math.cos(math.radians(a0 + (a1 - a0) * i / n)) * (r_in + (r_out - r_in) * 0.6 * (1 - i / n)),
                 pivot[1] + math.sin(math.radians(a0 + (a1 - a0) * i / n)) * (r_in + (r_out - r_in) * 0.6 * (1 - i / n)))
             for i in range(n, -1, -1)]
    d.polygon([tuple(map(round, q)) for q in outer + inner], fill=SMEAR + (180,))
    f.im.alpha_composite(lay)


def glow_blob(f, c, r, strength=1.0):
    lay = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    cx, cy = f.T(*c)
    for k, al in ((1.0, 50), (0.7, 90), (0.42, 150)):
        rr = r * k * f.s
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=GLOW + (int(al * strength),))
    f.im.alpha_composite(lay)


def wisps(f, pts, alpha=200):
    """little rising green soul-wisps (boss aura / death)"""
    lay = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    for (x, y, r) in pts:
        px, py = f.T(x, y)
        rr = max(1.0, r * f.s)
        d.ellipse([px - rr, py - rr, px + rr, py + rr], fill=GLOW + (alpha // 2,))
        d.rectangle([round(px) - 1, round(py) - 1, round(px), round(py)], fill=(230, 255, 230, alpha))
    f.im.alpha_composite(lay)


class Pose:
    def __init__(self, **kw):
        self.bob = 0.0
        self.lean = 0.0
        self.legs = (0.0, 0.0, 0.0, 0.0)    # back dx, back lift, front dx, front lift
        self.hand = (13.0, -17.0)
        self.back_hand = (11.0, -15.0)
        self.wang = -40.0
        self.smear = None
        self.mouth_open = False
        self.tilt = 0.0          # head droop (body units, down/forward)
        self.belly = 0.0         # spitter inhale
        self.glob = None         # spitter projectile (x, y, r)
        self.cheeks = 0.0
        self.glow = 0.0
        self.impact = 0.0        # dust/shock at the weapon's tip
        self.crouch = 0.0        # ghoul
        self.shadow = True
        self.__dict__.update(kw)


# ───────────────────────── the zombies ─────────────────────────

class Zombie:
    SCALE = {"shambler": 1.7, "ghoul": 1.7, "spitter": 1.7, "brute": 2.1, "lord": 2.3}

    def __init__(self, kind):
        self.kind = kind
        self.s = self.SCALE[kind]

    # ---------- shared humanoid pieces ----------
    def legs(self, f, p, sk, cloth, xs=(-3.5, 3.0), w=1.8, top=-9, torn_front=True, feet=None):
        for i, x in ((0, xs[0]), (2, xs[1])):
            dx, lift = p.legs[i], p.legs[i + 1]
            f.begin()
            f.rect(x - w + dx, top + p.bob * 0.5, x + w + dx, -1 - lift, sk["b"] if i else sk["d"])
            # trouser leg, torn short on the front leg so the rotten shin shows
            bottom = (top + 4.5) if (i and torn_front) else -3.0
            f.rect(x - w - 0.4 + dx, top + p.bob * 0.5, x + w + 0.4 + dx, bottom - lift, cloth["b"] if i else cloth["d"])
            f.poly([(x - w - 0.4 + dx, bottom - lift), (x + dx, bottom + 1.4 - lift), (x + w + 0.4 + dx, bottom - lift)],
                   cloth["b"] if i else cloth["d"])
            f.ellipse(x + 0.9 + dx, -1.4 - lift, w + 1.2, 1.6, (feet or sk)["d"])
            f.end([sk, cloth])

    # ---------- per kind ----------
    def frame(self, p):
        f = Frame(self.s)
        if p.shadow:
            f.shadow({"shambler": 12, "ghoul": 15, "spitter": 13, "brute": 13, "lord": 13}[self.kind])
        getattr(self, "_" + self.kind)(f, p)
        return f.im

    def _shambler(self, f, p):
        sk, b, ln = ZSKIN, p.bob, p.lean
        # back arm reaching forward (classic zombie arms)
        arm(f, (-1 + ln, -19 + b), p.back_hand, {"b": sk["d"], "l": sk["d"], "d": sk["d"]}, 2.8)
        self.legs(f, p, sk, PANTS)
        # torso: torn blue shirt
        f.begin()
        f.ellipse(ln * 0.7, -15 + b, 8.5, 9.5, TUNIC["b"])
        f.poly([(-8.5 + ln * 0.6, -12 + b), (8.5 + ln * 0.6, -12 + b), (8, -6.5 + b), (5.5, -8 + b), (3.5, -5 + b),
                (1, -7.5 + b), (-2, -5 + b), (-4.5, -7.5 + b), (-7, -6 + b)], TUNIC["b"])
        f.end([TUNIC])
        on_top(f)
        # rip in the shirt showing ribs
        f.ellipse(2.5 + ln * 0.7, -15 + b, 2.6, 3.0, sk["d"])
        for k in range(3):
            f.line([(1 + ln * 0.7, -17 + k * 1.5 + b), (4 + ln * 0.7, -17.4 + k * 1.5 + b)], sk["l"], 0.5)
        f.rect(-8.6 + ln * 0.5, -9.6 + b, 8.6 + ln * 0.5, -8.4 + b, RAG["d"])     # rope belt
        f.pixel(-6 + ln, -20 + b, FLESH["d"], 1.4)                                 # stain
        # head, tilted forward/down
        hx, hy = 5 + ln + p.tilt * 0.5, -28.5 + b + p.tilt
        f.begin()
        f.ellipse(hx, hy, 8.2, 7.8, sk["b"])
        f.ellipse(hx + 4.5, hy + 4.8, 3.6, 2.4, sk["b"])        # slack jaw
        f.end([sk])
        f.begin()   # thin hair tufts on the back of the head
        f.poly([(hx - 8, hy - 2), (hx - 6, hy - 7), (hx - 1, hy - 8.5), (hx - 3, hy - 6), (hx - 6, hy - 1)], HAIR["b"])
        f.poly([(hx - 2, hy - 8), (hx + 1, hy - 11), (hx + 1, hy - 7.5)], HAIR["b"])
        f.end([HAIR])
        zombie_face(f, hx, hy, 8.2, 7.8, sk, p.mouth_open)
        if p.smear:
            smear_arc(f, (3 + ln, -19 + b), p.smear[0], p.smear[1], 17, 11)
        arm(f, (3 + ln, -19 + b), p.hand, sk, 3.0, sleeve=TUNIC)

    def _ghoul(self, f, p):
        sk, b, ln, cr = GHOUL_SKIN, p.bob, p.lean, p.crouch
        # back leg (far side)
        hip = (-8 + ln * 0.3, -11 + b + cr)
        f.begin()
        knee = (-3 + p.legs[0], -6 - p.legs[1] + cr * 0.5)
        foot = (-9 + p.legs[0], -0.8 - p.legs[1])
        f.line([hip, knee, foot], sk["d"], 2.6)
        f.ellipse(foot[0] + 1.5, foot[1], 2.6, 1.3, sk["d"])
        f.end()
        # back arm (far side)
        sh = (6 + ln, -13 + b + cr)
        f.begin()
        f.line([sh, (sh[0] + 3, sh[1] + 6), p.back_hand], sk["d"], 2.2)
        f.ellipse(p.back_hand[0] + 1, p.back_hand[1], 2.0, 1.2, sk["d"])
        f.end()
        # body: long, low, hunched, ribs and spine
        f.begin()
        f.poly([(-11 + ln * 0.3, -12 + b + cr), (-6 + ln * 0.5, -18 + b + cr), (2 + ln, -19.5 + b + cr),
                (9 + ln, -16 + b + cr), (8 + ln, -10 + b + cr), (0 + ln * 0.6, -8.5 + b + cr), (-9, -8 + b + cr)],
               sk["b"])
        f.end([sk])
        f.begin()   # ragged shorts on the hips
        f.poly([(-12 + ln * 0.3, -13 + b + cr), (-5 + ln * 0.4, -14 + b + cr), (-4 + ln * 0.4, -8 + b + cr),
                (-6, -6.5 + b + cr), (-8, -8 + b + cr), (-10.5, -6.5 + b + cr), (-12.5, -9 + b + cr)], PANTS["b"])
        f.end([PANTS])
        f.begin()   # spine knobs
        for k in range(5):
            x = -4 + k * 2.6 + ln * (0.4 + k * 0.12)
            y = -18.6 + b + cr - math.sin(k / 4 * math.pi) * 1.3
            f.ellipse(x, y, 1.1, 1.0, BONE["b"])
        f.end([BONE])
        on_top(f)
        for k in range(3):   # ribs
            x = 0 + k * 2.4 + ln * 0.8
            f.line([(x, -15 + b + cr), (x + 1, -11 + b + cr)], sk["d"], 0.6)
        # near leg
        f.begin()
        knee = (-1 + p.legs[2], -6.5 - p.legs[3] + cr * 0.5)
        foot = (-6 + p.legs[2], -0.8 - p.legs[3])
        f.line([(-7 + ln * 0.3, -10 + b + cr), knee, foot], sk["b"], 2.8)
        f.ellipse(foot[0] + 1.6, foot[1], 2.8, 1.4, sk["b"])
        f.end([sk])
        # head: low, forward, big jaw, wild hair
        hx, hy = 13 + ln, -15 + b + cr + p.tilt
        f.begin()
        f.poly([(hx - 5, hy - 3), (hx - 9, hy - 8), (hx - 4, hy - 6), (hx - 6, hy - 10), (hx - 1, hy - 6)], HAIR["b"])
        f.end([HAIR])
        f.begin()
        f.ellipse(hx, hy, 5.8, 5.2, sk["b"])
        f.poly([(hx - 1, hy + 2), (hx + 7.5, hy + 1.5), (hx + 6.5, hy + 5.5 + (1.6 if p.mouth_open else 0)),
                (hx + 1, hy + 5)], sk["b"])
        f.end([sk])
        on_top(f)
        f.ellipse(hx + 2.4, hy - 1.2, 1.7, 1.6, sk["d"])
        f.ellipse(hx + 2.7, hy - 1.2, 0.9, 0.9, EYE_Z)
        f.ellipse(hx + 5.2, hy - 1.6, 1.0, 1.1, sk["d"])
        f.pixel(hx + 5.2, hy - 1.8, EYE_Z, 0.8)
        f.line([(hx + 0.6, hy - 3.6), (hx + 4, hy - 2.8)], OUT, 0.8)
        if p.mouth_open:
            f.poly([(hx + 1, hy + 2.6), (hx + 7, hy + 2.2), (hx + 6.4, hy + 5.2), (hx + 1.5, hy + 4.4)], SOCKET)
        else:
            f.line([(hx + 1, hy + 3), (hx + 7, hy + 2.4)], OUT, 0.7)
        for k in range(4):   # jagged teeth
            f.pixel(hx + 1.8 + k * 1.3, hy + 2.6 - k * 0.1, TOOTH, 0.8)
        # near arm with long claws
        if p.smear:
            smear_arc(f, sh, p.smear[0], p.smear[1], 15, 9)
        elbow = ((sh[0] + p.hand[0]) / 2 + 1.5, (sh[1] + p.hand[1]) / 2 + 2)
        f.begin()
        f.line([sh, elbow, p.hand], sk["b"], 2.6)
        a = math.atan2(p.hand[1] - elbow[1], p.hand[0] - elbow[0])
        for da in (-0.6, -0.1, 0.4):
            tip = (p.hand[0] + math.cos(a + da) * 4.2, p.hand[1] + math.sin(a + da) * 4.2)
            f.line([p.hand, tip], BONE["b"], 0.9)
        f.end([sk, BONE])

    def _spitter(self, f, p):
        sk, b, ln = ZSKIN, p.bob, p.lean
        arm(f, (-3 + ln, -19 + b), p.back_hand, {"b": sk["d"], "l": sk["d"], "d": sk["d"]}, 2.6, claws=False, fist=True)
        self.legs(f, p, sk, PANTS, xs=(-4.5, 4.0), w=2.1, top=-8)
        # bloated belly
        bl = p.belly
        f.begin()
        f.ellipse(1 + ln * 0.6, -13 + b, 11 + bl, 10 + bl * 0.8, sk["b"])
        f.end([sk])
        f.begin()   # torn vest over the shoulders
        f.poly([(-7 + ln * 0.6, -19.5 + b), (-3 + ln, -22.5 + b), (1 + ln, -22 + b), (-1 + ln * 0.6, -17 + b),
                (-3, -15 + b), (-5, -17 + b), (-7.5, -15.5 + b)], TUNIC["b"])
        f.end([TUNIC])
        on_top(f)
        # bile boils
        for (x, y, r) in ((5, -12, 2.0), (2, -7.5, 1.5), (7.5, -16.5, 1.3), (-1, -14, 1.1), (8.5, -9, 1.0)):
            x = x + ln * 0.6 + bl * 0.3 * (1 if x > 0 else -1)
            f.ellipse(x, y + b, r + 0.5, r + 0.5, OUT)
            f.ellipse(x, y + b, r, r, BILE["b"])
            f.pixel(x - r * 0.4, y + b - r * 0.5, BILE["l"], 0.9)
        f.line([(-2 + ln, -4.8 + b), (6 + ln, -5.4 + b)], sk["d"], 0.7)            # belly fold
        # small head on top, cheeks puff when it is about to spit
        hx, hy = 5 + ln + p.tilt * 0.3, -26.5 + b + p.tilt
        f.begin()
        f.ellipse(hx, hy, 6.6 + p.cheeks * 0.5, 6.2, sk["b"])
        if p.cheeks:
            f.ellipse(hx + 4, hy + 2.5, 2.6 + p.cheeks, 2.2 + p.cheeks * 0.6, sk["b"])
        f.end([sk])
        f.begin()
        f.poly([(hx - 6, hy - 2), (hx - 3, hy - 6.5), (hx + 1, hy - 6.6), (hx - 3, hy - 4)], HAIR["b"])
        f.end([HAIR])
        zombie_face(f, hx, hy, 6.6, 6.2, sk, p.mouth_open)
        if p.mouth_open:   # green drool
            on_top(f)
            f.ellipse(hx + 4.2, hy + 4.5, 1.5, 1.2, BILE["b"])
            f.line([(hx + 4, hy + 5), (hx + 3.6, hy + 7.5)], BILE["d"], 0.6)
        arm(f, (2 + ln, -19 + b), p.hand, sk, 2.8, claws=False, fist=True, sleeve=TUNIC)
        if p.glob:
            gx, gy, gr = p.glob
            f.begin()
            f.ellipse(gx, gy, gr * 1.2, gr, BILE["b"])
            f.poly([(gx - gr, gy - gr * 0.5), (gx - gr * 3.2, gy - gr * 0.1), (gx - gr, gy + gr * 0.5)], BILE["b"])
            f.end([BILE])
            on_top(f)
            f.pixel(gx - gr * 0.2, gy - gr * 0.5, BILE["l"], 1.2)
            for k in range(2):   # trailing droplets
                f.ellipse(gx - gr * (4.5 + k * 2.2), gy + 1 + k, 0.7, 0.7, BILE["d"])

    def _cleaver(self, f, p):
        h, a = p.hand, p.wang
        L = 18
        f.begin()
        f.poly([along(h, a, -3, -1.1), along(h, a, 6, -1.2), along(h, a, 6, 1.2), along(h, a, -3, 1.1)], WOOD["b"])
        f.end([WOOD])
        f.begin()
        f.poly([along(h, a, 5, -1.6), along(h, a, L, -2.2), along(h, a, L + 1, 0), along(h, a, L, 7.0),
                along(h, a, 6, 6.2), along(h, a, 5, 3)], IRON["b"])
        f.end([IRON])
        on_top(f)
        f.ellipse(*along(h, a, 8, 0.6), 0.9, 0.9, OUT)                  # hanging hole
        for u, v in ((L - 1, 6.0), (L - 4, 6.2), (L - 7, 5.8)):          # blood on the edge
            f.pixel(*along(h, a, u, v), FLESH["d"], 1.3)
        f.line([along(h, a, 6.5, 5.6), along(h, a, L - 0.5, 6.4)], IRON["l"], 0.6)

    def _brute(self, f, p):
        sk, sk2, b, ln = ZSKIN, ZSKIN_GREY, p.bob, p.lean
        behind = p.wang < -90
        sh = (6 + ln, -24 + b)
        if behind:
            self._brute_arm(f, p, sh)
        # back arm: a huge fist wrapped in chain
        f.begin()
        f.line([(-7 + ln, -24 + b), p.back_hand], sk2["d"], 4.4)
        f.ellipse(p.back_hand[0], p.back_hand[1], 3.6, 3.4, sk2["d"])
        f.end()
        self.legs(f, p, sk, PANTS, xs=(-5, 4.5), w=3.0, top=-10, torn_front=False)
        # patchwork torso
        f.begin()
        f.ellipse(1 + ln * 0.7, -18 + b, 12.5, 11.5, sk["b"])
        f.end([sk])
        f.begin()   # grey stitched-on patch
        f.poly([(-11 + ln * 0.7, -22 + b), (-3 + ln * 0.7, -28 + b), (0 + ln * 0.7, -18 + b), (-4 + ln * 0.7, -9 + b),
                (-11.5 + ln * 0.7, -13 + b)], sk2["b"])
        f.end([sk2], do_outline=False)
        on_top(f)
        stitch_pts = [(-3 + ln * 0.7, -28 + b), (0 + ln * 0.7, -18 + b), (-4 + ln * 0.7, -9 + b)]
        f.line(stitch_pts, sk["d"], 0.6)
        for k in range(6):
            t = k / 5
            if t < 0.5:
                x = stitch_pts[0][0] + (stitch_pts[1][0] - stitch_pts[0][0]) * t * 2
                y = stitch_pts[0][1] + (stitch_pts[1][1] - stitch_pts[0][1]) * t * 2
            else:
                x = stitch_pts[1][0] + (stitch_pts[2][0] - stitch_pts[1][0]) * (t - 0.5) * 2
                y = stitch_pts[1][1] + (stitch_pts[2][1] - stitch_pts[1][1]) * (t - 0.5) * 2
            f.line([(x - 1.1, y), (x + 1.1, y)], STITCH, 0.5)
        # bloody butcher's apron
        f.begin()
        f.poly([(-3 + ln * 0.7, -20 + b), (10 + ln * 0.7, -20 + b), (11 + ln * 0.5, -5 + b), (8, -3.5 + b), (5, -5 + b),
                (2, -3.5 + b), (-2.5, -5 + b)], APRON["b"])
        f.end([APRON])
        on_top(f)
        for (x, y, r) in ((6, -12, 1.6), (2, -8, 1.0), (8.5, -7, 1.2), (4, -16, 0.9)):
            f.ellipse(x + ln * 0.6, y + b, r, r * 0.8, FLESH["d"])
        f.line([(-3 + ln * 0.7, -20 + b), (-1 + ln * 0.7, -27 + b)], LEATHER["d"], 0.8)   # apron strap
        f.rect(-12 + ln * 0.6, -10 + b, 12 + ln * 0.6, -8.4 + b, LEATHER["d"])          # belt
        f.ellipse(-4 + ln * 0.6, -9.2 + b, 1.2, 1.0, IRON["b"])
        # small head sunk between the shoulders
        hx, hy = 9 + ln + p.tilt * 0.3, -29 + b + p.tilt
        f.begin()
        f.ellipse(hx, hy, 6.2, 5.8, sk2["b"])
        f.ellipse(hx + 3, hy + 3.6, 3.4, 2.4, sk2["b"])
        f.end([sk2])
        zombie_face(f, hx, hy, 6.2, 5.8, sk2, p.mouth_open)
        on_top(f)
        f.pixel(hx - 4.5, hy - 3.6, IRON["l"], 1.0)     # bolt in the skull
        f.pixel(hx - 3.6, hy - 4.4, IRON["b"], 1.0)
        if not behind:
            self._brute_arm(f, p, sh)

    def _brute_arm(self, f, p, sh):
        sk = ZSKIN
        if p.smear:
            smear_arc(f, p.hand, max(p.smear[0], -60), p.smear[1], 20, 13)
        self._cleaver(f, p)
        f.begin()
        f.line([sh, p.hand], sk["b"], 4.6)
        f.ellipse(p.hand[0], p.hand[1], 3.2, 3.2, sk["b"])
        f.ellipse(sh[0], sh[1] + 1, 4.8, 4.0, sk["b"])
        f.end([sk])
        if p.impact:
            self._dust(f, along(p.hand, p.wang, 18, 6)[0], p.impact)

    def _dust(self, f, x, amt):
        lay = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        d = ImageDraw.Draw(lay)
        for dx, r in ((-5, 3.2), (0, 4.0), (5, 3.0), (9, 2.0)):
            cx, cy = f.T(x + dx * amt, -1.5 - r * 0.4)
            rr = r * f.s * amt
            d.ellipse([cx - rr, cy - rr * 0.7, cx + rr, cy + rr * 0.7], fill=(214, 200, 170, 190))
        f.im.alpha_composite(lay)

    def _greatsword(self, f, p):
        h, a = p.hand, p.wang
        L = 23
        f.begin()   # blade (rusty)
        f.poly([along(h, a, 4, -2.3), along(h, a, L - 3, -2.0), along(h, a, L + 1, 0), along(h, a, L - 3, 2.0),
                along(h, a, 4, 2.3)], IRON["b"])
        f.end([IRON])
        on_top(f)
        f.line([along(h, a, 5, 0), along(h, a, L - 3, 0)], IRON["d"], 0.6)        # fuller
        for u, v in ((10, 2.0), (16, -2.0), (21, 1.8), (13, -1.6)):
            f.pixel(*along(h, a, u, v), RUST["b"], 1.6)
        f.pixel(*along(h, a, 18, 2.2), (0, 0, 0, 0), 1.4)   # notch in the edge
        if p.glow:
            for u in (8, 12, 16, 20):
                f.pixel(*along(h, a, u, -0.4), EYE_Z, 1.0)
            glow_blob(f, along(h, a, 15, 0), 6, p.glow * 0.8)
        f.begin()   # bone crossguard + wrapped grip + skull pommel
        f.poly([along(h, a, 3, -5), along(h, a, 5, -5.5), along(h, a, 5, 5.5), along(h, a, 3, 5)], BONE["b"])
        f.poly([along(h, a, -4, -1.1), along(h, a, 3, -1.1), along(h, a, 3, 1.1), along(h, a, -4, 1.1)], LEATHER["b"])
        f.ellipse(*along(h, a, -5.5, 0), 1.9, 1.9, BONE["b"])
        f.end([BONE, LEATHER])
        on_top(f)
        px, py = along(h, a, -5.5, 0)
        f.pixel(px - 0.6, py - 0.4, OUT, 0.8)

    def _lord(self, f, p):
        sk, b, ln = LORD_SKIN, p.bob, p.lean
        # tattered royal cape behind everything
        f.begin()
        f.poly([(-4 + ln, -30 + b), (6 + ln, -30 + b), (3, -10 + b), (-6, -2), (-8, -5), (-11, -1.5), (-13, -5),
                (-16, -3), (-14, -12 + b)], ROYAL["d"])
        f.end([ROYAL])
        behind = p.wang < -90
        if behind:
            self._lord_arm(f, p)
        # back arm (two-handed grip when swinging)
        f.begin()
        f.line([(-2 + ln, -27 + b), p.back_hand], sk["d"], 2.8)
        f.ellipse(p.back_hand[0], p.back_hand[1], 2.0, 2.0, sk["d"])
        f.end()
        self.legs(f, p, sk, IRON, xs=(-3.5, 3.0), w=1.9, top=-10, torn_front=False, feet=IRON)
        # long robe with a ragged hem and tarnished gold trim
        f.begin()
        f.poly([(-8 + ln, -30 + b), (7 + ln, -30 + b), (11, -5), (8, -3.5), (6, -6), (3, -3), (0, -5.5), (-3, -3),
                (-6, -5.5), (-9, -3.5), (-11, -6)], ROYAL["b"])
        f.end([ROYAL])
        on_top(f)
        f.line([(-10.5, -6.5), (-6, -7), (0, -6.8), (6, -7.2), (10.6, -6.6)], TARNISH["d"], 0.7)
        # open chest: exposed ribcage
        f.begin()
        f.poly([(-1 + ln, -29 + b), (5 + ln, -29 + b), (4 + ln * 0.8, -17 + b), (1 + ln * 0.8, -15 + b),
                (-1.5 + ln * 0.8, -18 + b)], SOCKET)
        f.end(do_outline=False)
        on_top(f)
        for k in range(4):
            y = -27 + k * 2.6 + b
            f.line([(-0.5 + ln, y), (2 + ln, y + 0.8), (4.4 + ln * 0.9, y)], BONE["b"], 0.7)
        f.line([(2 + ln, -28.5 + b), (2 + ln * 0.8, -17 + b)], BONE["d"], 0.6)
        # sash belt with a skull buckle
        f.rect(-9 + ln * 0.5, -15 + b, 9.5 + ln * 0.5, -13.2 + b, TARNISH["d"])
        f.begin()
        f.ellipse(3 + ln * 0.5, -14.2 + b, 1.8, 1.7, BONE["b"])
        f.end([BONE])
        # skull pauldron on the back shoulder
        f.begin()
        f.ellipse(-4 + ln, -28 + b, 3.8, 3.3, BONE["b"])
        f.end([BONE])
        on_top(f)
        f.pixel(-3.6 + ln, -28.5 + b, SOCKET, 1.2)
        f.pixel(-1.6 + ln, -28.5 + b, SOCKET, 1.2)
        # head: gaunt, long hair, exposed jaw bone, crown
        hx, hy = 4 + ln + p.tilt * 0.3, -36 + b + p.tilt
        f.begin()   # long pale hair hanging behind
        f.poly([(hx - 6, hy - 4), (hx + 1, hy - 7), (hx - 2, hy + 2), (hx - 4, hy + 9), (hx - 7, hy + 7),
                (hx - 9, hy + 10), (hx - 9.5, hy + 2)], HAIR_PALE["b"])
        f.end([HAIR_PALE])
        f.begin()
        f.ellipse(hx, hy, 6.8, 6.8, sk["b"])
        f.end([sk])
        f.begin()   # bare jaw bone
        f.poly([(hx - 0.5, hy + 2.5), (hx + 7, hy + 2), (hx + 6.4, hy + 6 + (1.2 if p.mouth_open else 0)),
                (hx + 1, hy + 6.2)], BONE["b"])
        f.end([BONE])
        on_top(f)
        for k in range(5):
            f.line([(hx + 1.3 + k * 1.2, hy + 3.2), (hx + 1.3 + k * 1.2, hy + 4.6)], OUT, 0.45)
        if p.mouth_open:
            f.line([(hx + 1, hy + 4.3), (hx + 6.4, hy + 4)], SOCKET, 0.8)
        # glowing eyes
        glow_blob(f, (hx + 4.2, hy - 1), 4.4, 0.6 + 0.4 * p.glow)
        on_top(f)
        f.ellipse(hx + 2.8, hy - 0.8, 1.9, 1.7, SOCKET)
        f.ellipse(hx + 5.6, hy - 1.1, 1.3, 1.5, SOCKET)
        f.ellipse(hx + 3.0, hy - 0.8, 1.0, 1.0, EYE_Z)
        f.ellipse(hx + 5.7, hy - 1.1, 0.7, 0.8, EYE_Z)
        f.line([(hx + 0.8, hy - 3.6), (hx + 4.2, hy - 2.6)], OUT, 0.8)
        f.pixel(hx + 6.2, hy + 1.0, SOCKET, 0.9)
        # tarnished iron-and-gold crown with purple gems
        f.begin()
        f.poly([(hx - 6, hy - 4.5), (hx - 6.8, hy - 13), (hx - 3.6, hy - 9), (hx - 0.6, hy - 15.5),
                (hx + 2.4, hy - 9), (hx + 5.6, hy - 13.5), (hx + 6.4, hy - 4.5)], TARNISH["b"])
        f.end([TARNISH])
        on_top(f)
        f.ellipse(hx - 0.4, hy - 7, 1.4, 1.4, ROYAL["l"])
        f.pixel(hx - 4.6, hy - 7.2, ROYAL["l"], 1.2)
        f.pixel(hx + 3.4, hy - 7.2, ROYAL["l"], 1.2)
        f.pixel(hx + 1.6, hy - 5.6, MOSS["b"], 1.0)      # green patina
        f.pixel(hx - 5.2, hy - 5.2, MOSS["b"], 1.0)
        if not behind:
            self._lord_arm(f, p)
        if p.impact:
            lay = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
            d = ImageDraw.Draw(lay)
            tipx = along(p.hand, p.wang, 22, 0)[0]
            cx, cy = f.T(tipx, -0.5)
            for k, al in ((1.0, 70), (0.65, 120)):
                rx, ry = 13 * f.s * k * p.impact, 3.4 * f.s * k * p.impact
                d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=GLOW + (al,))
            f.im.alpha_composite(lay)
        if p.glow > 0.2:
            wisps(f, [(-9, -24 + b - p.glow * 4, 1.4), (11, -40 + b - p.glow * 3, 1.2), (-12, -12 - p.glow * 5, 1.0)],
                  int(160 * p.glow))

    def _lord_arm(self, f, p):
        sk, b, ln = LORD_SKIN, p.bob, p.lean
        sh = (2 + ln, -25 + b)
        if p.smear:
            smear_arc(f, p.hand, max(p.smear[0], -50), p.smear[1], 25, 17)
        self._greatsword(f, p)
        f.begin()
        f.line([sh, p.hand], ROYAL["b"], 3.4)
        f.ellipse(p.hand[0], p.hand[1], 2.2, 2.2, sk["b"])
        f.end([sk, ROYAL])
        f.begin()   # front pauldron: tarnished plate with bone spikes
        f.poly([(sh[0] - 2.5, sh[1] - 1), (sh[0] - 3.5, sh[1] - 7.5), (sh[0] - 0.5, sh[1] - 3.2), (sh[0] + 1, sh[1] - 8),
                (sh[0] + 2.4, sh[1] - 3)], BONE["b"])
        f.end([BONE])
        f.begin()
        f.ellipse(sh[0], sh[1], 4.4, 3.4, TARNISH["b"])
        f.end([TARNISH])
        on_top(f)
        f.line([(sh[0] - 3.4, sh[1] + 1.2), (sh[0] + 3.6, sh[1] + 1.2)], TARNISH["d"], 0.6)
        f.pixel(sh[0] + 0.2, sh[1] - 1.2, ROYAL["l"], 1.2)

    # ---------- animations ----------
    def anims(self):
        k = self.kind
        A = {"idle": [], "walk": [], "attack": [], "death": []}
        # idle: slow sway, head droops and snaps back up
        for i in range(8):
            t = i / 8 * 2 * math.pi
            bob = -0.6 - 0.6 * math.sin(t)
            tilt = 1.2 if i in (4, 5) else (0.6 if i in (3, 6) else 0)
            A["idle"].append(self.frame(self._idle_pose(i, t, bob, tilt)))
        for i in range(6):
            t = i / 6 * 2 * math.pi
            A["walk"].append(self.frame(self._walk_pose(i, t)))
        A["attack"] = [self.frame(p) for p in self._attack_poses()]
        A["death"] = self._death()
        return A

    def _idle_pose(self, i, t, bob, tilt):
        k = self.kind
        if k == "shambler":
            return Pose(bob=bob, tilt=tilt, hand=(13, -17 + bob + math.sin(t)), back_hand=(11, -15.5 + bob - math.sin(t) * 0.8),
                        mouth_open=i in (4, 5))
        if k == "ghoul":
            return Pose(bob=bob * 0.6, tilt=tilt * 0.5, hand=(16, -0.8), back_hand=(13, -0.8), mouth_open=i in (2, 3),
                        crouch=0.5 + 0.5 * math.sin(t))
        if k == "spitter":
            return Pose(bob=bob, tilt=tilt * 0.7, belly=0.6 * math.sin(t), hand=(11, -12 + bob), back_hand=(-9, -11 + bob),
                        mouth_open=i in (5,))
        if k == "brute":
            return Pose(bob=bob, tilt=tilt * 0.5, hand=(14, -15 + bob), wang=-40, back_hand=(-11, -11 + bob),
                        mouth_open=i in (4, 5))
        return Pose(bob=bob * 0.8, tilt=tilt * 0.4, hand=(11, -17 + bob), wang=-62, back_hand=(9, -15 + bob),
                    glow=0.35 + 0.25 * math.sin(t))

    def _walk_pose(self, i, t):
        k = self.kind
        s = math.sin(t)
        if k == "ghoul":   # fast gallop on all fours
            return Pose(bob=-abs(s) * 2.0, lean=1.0, legs=(-3 * s, max(0, -math.cos(t)) * 2.5, 3 * s, max(0, math.cos(t)) * 2.5),
                        hand=(16 + 4 * s, -0.8 - max(0, math.cos(t)) * 3), back_hand=(13 - 4 * s, -0.8 - max(0, -math.cos(t)) * 3),
                        mouth_open=i % 3 == 0)
        # dragging shamble: the back foot scrapes, the body lurches
        legs = (-2.5 * s, max(0, -math.cos(t)) * 0.8, 3 * s, max(0, math.cos(t)) * 2.2)
        bob = -abs(s) * 1.2
        lean = 0.8 + 0.8 * s
        if k == "shambler":
            return Pose(bob=bob, lean=lean, legs=legs, hand=(13 + s, -17 + bob), back_hand=(11 - s, -15.5 + bob),
                        tilt=0.6 if i in (1, 4) else 0)
        if k == "spitter":
            return Pose(bob=bob, lean=lean * 0.6, legs=legs, hand=(10 + 2 * s, -12 + bob), back_hand=(-8 - 2 * s, -11 + bob),
                        belly=0.3 * abs(s))
        if k == "brute":
            return Pose(bob=bob * 1.2, lean=lean * 0.8, legs=(legs[0] * 1.2, legs[1], legs[2] * 1.2, legs[3]),
                        hand=(13 + s, -15 + bob), wang=-35, back_hand=(-10 - 2 * s, -11 + bob))
        return Pose(bob=bob * 0.8, lean=lean * 0.6, legs=legs, hand=(11 + s, -17 + bob), wang=-55,
                    back_hand=(9 + s, -15 + bob), glow=0.4)

    def _attack_poses(self):
        k = self.kind
        if k == "shambler":   # both arms up, then a downward claw rake
            return [Pose(hand=(9, -27), back_hand=(6, -25), lean=-1, mouth_open=True),
                    Pose(hand=(11, -30), back_hand=(8, -28), lean=-1.5, mouth_open=True, tilt=-0.5),
                    Pose(hand=(17, -10), back_hand=(14, -12), lean=2.5, smear=(-80, 50), mouth_open=True, legs=(-1, 0, 1.5, 0)),
                    Pose(hand=(14, -9), back_hand=(12, -11), lean=1.5, tilt=1.0, legs=(-1, 0, 1.5, 0))]
        if k == "ghoul":      # crouch, pounce, rake, land
            return [Pose(crouch=2.0, hand=(15, -0.8), back_hand=(12, -0.8), mouth_open=False),
                    Pose(bob=-5, lean=3, legs=(-4, 2, -2, 3), hand=(19, -16), back_hand=(16, -14), mouth_open=True),
                    Pose(bob=-3, lean=4, legs=(-3, 1, -1, 1.5), hand=(20, -4), back_hand=(17, -6), smear=(-70, 45),
                         mouth_open=True),
                    Pose(bob=0, lean=3, hand=(18, -0.8), back_hand=(15, -0.8), mouth_open=True),
                    Pose(crouch=1.0, lean=1, hand=(16, -0.8), back_hand=(13, -0.8))]
        if k == "spitter":    # inhale, puff, spit, glob flies
            return [Pose(lean=-1.5, belly=1.5, hand=(9, -12), back_hand=(-9, -11), tilt=-1),
                    Pose(lean=-2, belly=2.2, cheeks=1.6, hand=(8, -13), back_hand=(-9, -12), tilt=-1.5),
                    Pose(lean=2, belly=0.4, mouth_open=True, hand=(11, -11), back_hand=(-8, -11), tilt=1,
                         glob=(15, -22, 2.4)),
                    Pose(lean=1.5, belly=0, mouth_open=True, hand=(11, -11), back_hand=(-8, -11), tilt=1,
                         glob=(25, -21, 2.2)),
                    Pose(lean=1, belly=0, hand=(11, -11), back_hand=(-8, -11), glob=(35, -19, 2.0)),
                    Pose(lean=0.5, belly=0.3, hand=(11, -12), back_hand=(-9, -11))]
        if k == "brute":      # overhead cleaver smash
            return [Pose(hand=(4, -36), wang=-130, lean=-1.5, back_hand=(-10, -14), mouth_open=True),
                    Pose(hand=(7, -38), wang=-100, lean=-2, back_hand=(-11, -16), mouth_open=True),
                    Pose(hand=(16, -18), wang=10, lean=2.5, smear=(-100, 10), back_hand=(-8, -11), mouth_open=True,
                         legs=(-1, 0, 2, 0)),
                    Pose(hand=(15, -12), wang=48, lean=2.5, back_hand=(-8, -11), impact=1.0, legs=(-1, 0, 2, 0))]
        # lord: two-handed greatsword slash
        return [Pose(hand=(-1, -33), back_hand=(-3, -31), wang=-160, lean=-1.5, glow=0.6, mouth_open=True),
                Pose(hand=(2, -36), back_hand=(0, -34), wang=-138, lean=-2, glow=1.0, mouth_open=True),
                Pose(hand=(13, -20), back_hand=(10, -21), wang=10, lean=2.5, smear=(-100, 10), glow=1.0, mouth_open=True,
                     legs=(-1, 0, 2, 0)),
                Pose(hand=(14, -14), back_hand=(11, -15), wang=52, lean=2.5, glow=0.8, impact=1.0, legs=(-1, 0, 2, 0)),
                Pose(hand=(12, -16), back_hand=(9, -15), wang=-20, lean=1, glow=0.5)]

    def _death(self):
        """topple backwards, hit the ground, then rot away into green wisps"""
        base = self.frame(Pose(shadow=False, mouth_open=True, tilt=-1.0, **self._death_extra()))
        out = []
        steps = [(0, 1.0, 0.0), (20, 1.0, 0.0), (48, 1.0, 0.0), (78, 1.0, 0.0), (90, 1.0, 0.0), (90, 1.0, 0.5),
                 (90, 0.55, 1.0), (90, 0.0, 1.0)]
        rng = np.random.default_rng(3)
        noise = rng.random((FS, FS))
        P = FS // 2
        big = Image.new("RGBA", (FS + 2 * P, FS + 2 * P), (0, 0, 0, 0))
        big.alpha_composite(base, (P, P))
        for ang, keep, wisp in steps:
            if self.kind == "ghoul":   # already low: slump forward and flatten
                t = ang / 90
                r = big.rotate(-12 * t, resample=Image.NEAREST, center=(CX + P, FEET_Y + P))
                hgt = round(r.height * (1 - 0.45 * t))
                sq = r.crop((0, 0, r.width, FEET_Y + P + 4)).resize((r.width, round((FEET_Y + P + 4) * (1 - 0.45 * t))),
                                                                     Image.NEAREST)
                r = Image.new("RGBA", big.size, (0, 0, 0, 0))
                r.alpha_composite(sq, (0, FEET_Y + P + 4 - sq.height))
            else:
                r = big.rotate(ang, resample=Image.NEAREST, center=(CX - 4 * self.s + P, FEET_Y + P))
            a = np.array(r)
            al = a[..., 3] > 0
            if al.any():
                ys, xs = np.nonzero(al)
                dy = min(0, FEET_Y + P + 3 - ys.max())
                cx = (xs.min() + xs.max()) / 2
                dx = round((CX + P - cx) * min(1.0, ang / 90))
                r2 = Image.new("RGBA", big.size, (0, 0, 0, 0))
                r2.alpha_composite(r, (int(dx), int(dy)))
                r = r2
            r = r.crop((P, P, P + FS, P + FS))
            if keep < 1.0:   # crumble: drop pixels, top rows first
                a = np.array(r)
                yy = np.arange(FS)[:, None] / FS
                a[(noise + (1 - yy) * 0.3) > keep + 0.3, 3] = 0
                if keep == 0:
                    a[..., 3] = 0
                r = Image.fromarray(a)
            f = Frame(self.s)
            f.shadow(12 if self.kind != "lord" else 14)
            if keep == 0:   # only a bone pile is left
                f.begin()
                for (x, y, rx, ry) in ((-4, -1.4, 3.2, 1.3), (2, -1.2, 3.6, 1.1), (5, -2.4, 1.8, 1.6), (-1, -2.6, 2.2, 1.0)):
                    f.ellipse(x, y, rx, ry, BONE["b"])
                f.end([BONE])
                on_top(f)
                f.pixel(4.4, -2.8, SOCKET, 1.0)
                f.pixel(5.6, -2.8, SOCKET, 1.0)
            f.im.alpha_composite(r)
            if wisp:
                hgt = {"shambler": 8, "ghoul": 6, "spitter": 9, "brute": 10, "lord": 12}[self.kind]
                wisps(f, [(-6, -hgt * wisp - 2, 1.6), (2, -hgt * wisp - 6, 1.3), (8, -hgt * wisp, 1.5),
                          (-1, -hgt * wisp * 1.6 - 3, 1.0)], int(220 * (1.2 - 0.4 * wisp)))
            out.append(f.im)
        return out

    def _death_extra(self):
        k = self.kind
        if k == "ghoul":
            return dict(hand=(14, -4), back_hand=(11, -3))
        if k == "spitter":
            return dict(hand=(9, -18), back_hand=(-9, -18), belly=1.0)
        if k == "brute":
            return dict(hand=(12, -22), wang=-60, back_hand=(-11, -20))
        if k == "lord":
            return dict(hand=(11, -24), wang=-75, back_hand=(8, -22), glow=0.0)
        return dict(hand=(11, -25), back_hand=(8, -23))


CLASSES = [
    ("shambler", "Shambler", "basic melee - slow, arms out, claw rake"),
    ("ghoul", "Ghoul", "fast runner - crawls on all fours, pounces"),
    ("spitter", "Spitter", "ranged - bloated, spits bile globs"),
    ("brute", "Brute", "heavy - stitched giant with a cleaver"),
    ("lord", "Zombie Lord (BOSS)", "boss - crowned, greatsword, ~2x size"),
]


# ───────────────────────── buildings ─────────────────────────

def green_brazier(c, x, y_top, ground, bowl=True):
    def fn(d):
        d.rectangle([x - 2, y_top + 3, x + 1, ground], fill=IRON["b"])
        d.polygon([(x - 7, y_top - 1), (x + 6, y_top - 1), (x + 3, y_top + 5), (x - 4, y_top + 5)], fill=IRON["b"])
        d.rectangle([x - 5, ground - 3, x + 4, ground], fill=IRON["b"])
    c.part(fn, [IRON], dark=1, light=1)

    def flame(d):
        d.polygon([(x - 6, y_top - 1), (x - 4, y_top - 9), (x - 1, y_top - 17), (x + 2, y_top - 10), (x + 5, y_top - 1)],
                  fill=GREEN_FLAME[2])
    c.part(flame)
    t = c.top()
    t.polygon([(x - 4, y_top - 2), (x - 1, y_top - 11), (x + 3, y_top - 2)], fill=GREEN_FLAME[1])
    t.polygon([(x - 2, y_top - 2), (x - 1, y_top - 7), (x + 1, y_top - 2)], fill=GREEN_FLAME[0])
    lay = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
    ImageDraw.Draw(lay).ellipse([x - 14, y_top - 22, x + 13, y_top + 6], fill=GLOW + (40,))
    c.im.alpha_composite(lay)


def tombstone(c, x, ground, w, h, palette=STONE, cross=True, tilt=0):
    def fn(d):
        pts = [(x, ground), (x, ground - h + w / 2)] + \
              [(x + w / 2 - math.cos(a) * w / 2, ground - h + w / 2 - math.sin(a) * w / 2)
               for a in (i / 8 * math.pi for i in range(1, 8))] + [(x + w, ground - h + w / 2), (x + w, ground)]
        if tilt:
            cx0, cy0 = x + w / 2, ground
            ca, sa = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
            pts = [(cx0 + (px - cx0) * ca - (py - cy0) * sa, cy0 + (px - cx0) * sa + (py - cy0) * ca) for px, py in pts]
        d.polygon(pts, fill=palette["b"])
    c.part(fn, [palette], dark=2, light=1)
    t = c.top()
    cx, top = x + w / 2 + tilt * 0.25 * h / 10, ground - h
    if cross:
        t.line([(cx, top + h * 0.25), (cx, top + h * 0.62)], fill=palette["d"], width=2)
        t.line([(cx - w * 0.22, top + h * 0.36), (cx + w * 0.22, top + h * 0.36)], fill=palette["d"], width=2)
    else:   # cracked
        t.line([(cx - w * 0.2, top + h * 0.3), (cx, top + h * 0.45), (cx - w * 0.1, top + h * 0.6)], fill=palette["d"])
    # moss at the foot
    t.ellipse([x - 1, ground - 4, x + w * 0.5, ground + 1], fill=MOSS["b"])


def iron_fence(c, x0, x1, ground, h=24, step=7):
    def fn(d):
        d.rectangle([x0, ground - h + 5, x1, ground - h + 7], fill=IRON["b"])
        d.rectangle([x0, ground - 7, x1, ground - 5], fill=IRON["b"])
        for x in range(int(x0), int(x1) + 1, step):
            d.rectangle([x, ground - h, x + 1, ground], fill=IRON["b"])
            d.polygon([(x - 2, ground - h), (x + 0.5, ground - h - 5), (x + 3, ground - h)], fill=IRON["b"])
    c.part(fn, [IRON], dark=1, light=1)


def tattered_banner(c, x0, y0, w, h, emblem=True):
    def fn(d):
        pts = [(x0, y0), (x0 + w, y0), (x0 + w, y0 + h - 4), (x0 + w * 0.8, y0 + h + 2), (x0 + w * 0.62, y0 + h - 6),
               (x0 + w * 0.42, y0 + h + 3), (x0 + w * 0.2, y0 + h - 3), (x0, y0 + h + 1)]
        d.polygon(pts, fill=ROYAL["b"])
    c.part(fn, [ROYAL], dark=2, light=1)

    def rod(d):
        d.rectangle([x0 - 3, y0 - 3, x0 + w + 2, y0], fill=IRON["b"])
    c.part(rod, [IRON], dark=1, light=1)
    t = c.top()
    t.rectangle([x0 + 2, y0 + 1, x0 + w - 3, y0 + 2], fill=TARNISH["d"])
    t.point([(x0 + 6, y0 + h * 0.75), (x0 + w - 5, y0 + h * 0.5)], fill=OUT)   # holes
    if emblem:   # little skull in tarnished gold
        cx, cy = x0 + w / 2, y0 + h * 0.36
        r = w * 0.2
        t.ellipse([cx - r, cy - r, cx + r, cy + r * 0.8], fill=TARNISH["b"])
        t.rectangle([cx - r * 0.55, cy + r * 0.5, cx + r * 0.55, cy + r * 1.2], fill=TARNISH["b"])
        t.point([(round(cx - r * 0.4), round(cy)), (round(cx + r * 0.4), round(cy))], fill=OUT)


def bone_skull(c, cx, cy, r, glow=False, horns=False):
    if horns:
        def hfn(d):
            d.polygon(curve((cx - r * 0.7, cy - r * 0.3), (cx - r * 2.0, cy - r * 1.6), -r * 0.4, 6)
                      + [(cx - r * 0.5, cy - r * 0.8)], fill=BONE["b"])
            d.polygon(curve((cx + r * 0.7, cy - r * 0.3), (cx + r * 2.0, cy - r * 1.6), r * 0.4, 6)
                      + [(cx + r * 0.5, cy - r * 0.8)], fill=BONE["b"])
        c.part(hfn, [BONE], dark=2, light=1)

    def sfn(d):
        d.ellipse([cx - r, cy - r, cx + r, cy + r * 0.85], fill=BONE["b"])
        d.rectangle([cx - r * 0.62, cy + r * 0.4, cx + r * 0.62, cy + r * 1.25], fill=BONE["b"])
    c.part(sfn, [BONE], dark=2, light=1)
    t = c.top()
    e = r * 0.32
    for ex in (cx - r * 0.42, cx + r * 0.42):
        t.ellipse([ex - e, cy - e * 0.6, ex + e, cy + e * 1.2], fill=OUT)
        if glow:
            t.ellipse([ex - e * 0.45, cy - e * 0.1, ex + e * 0.45, cy + e * 0.7], fill=EYE_Z)
    t.polygon([(cx, cy + r * 0.35), (cx - r * 0.15, cy + r * 0.62), (cx + r * 0.15, cy + r * 0.62)], fill=OUT)
    for tx in range(-2, 3):
        x = cx + tx * r * 0.22
        t.line([(x, cy + r * 0.9), (x, cy + r * 1.2)], fill=BONE["d"])
    if glow:
        lay = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
        ImageDraw.Draw(lay).ellipse([cx - r * 1.8, cy - r * 1.4, cx + r * 1.8, cy + r * 1.6], fill=GLOW + (36,))
        c.im.alpha_composite(lay)


def stone_blocks(c, x0, y0, x1, y1, palette, row=12, seed=0):
    rng = random.Random(seed)
    t = c.top()
    y = y0 + row
    k = 0
    while y < y1 - 2:
        t.line([(x0 + 2, y), (x1 - 3, y)], fill=palette["d"])
        y += row
        k += 1
    y = y0
    k = 0
    while y < y1 - 4:
        off = 10 if k % 2 else 0
        for x in range(int(x0) + 12 + off, int(x1) - 6, 22):
            t.line([(x, y + 1), (x, min(y + row - 1, y1 - 3))], fill=palette["d"])
        y += row
        k += 1
    # cracks and moss
    for _ in range(3):
        x = rng.uniform(x0 + 6, x1 - 10)
        y = rng.uniform(y0 + 4, y1 - 14)
        t.line([(x, y), (x + 3, y + 4), (x + 1, y + 8), (x + 4, y + 11)], fill=OUT)
    for _ in range(4):
        x = rng.uniform(x0 + 2, x1 - 10)
        y = rng.uniform(y0 + 2, y1 - 6)
        t.ellipse([x, y, x + rng.uniform(4, 8), y + 3], fill=MOSS["b"])
        t.point((round(x + 1), round(y)), fill=MOSS["l"])


def spire_roof(c, cx, base_y, w, h, palette=SLATE):
    def fn(d):
        d.polygon([(cx - w / 2 - 3, base_y), (cx, base_y - h), (cx + w / 2 + 3, base_y)], fill=palette["b"])
    c.part(fn, [palette], dark=3, light=2)
    t = c.top()
    for k in range(1, 5):   # shingle rows
        y = base_y - h * k / 5
        half = (w / 2 + 3) * (1 - k / 5)
        t.line([(cx - half + 1, y), (cx + half - 1, y)], fill=palette["d"])
    # finial with a green orb
    def fin(d):
        d.rectangle([cx - 1, base_y - h - 7, cx, base_y - h + 2], fill=IRON["b"])
        d.ellipse([cx - 3, base_y - h - 12, cx + 2, base_y - h - 7], fill=GREEN_FLAME[1])
    c.part(fin, [IRON], dark=1, light=1)


def crypt():
    """main base: a gothic mausoleum with two spired side towers, glowing green doorway"""
    W, H = 288, 256
    G = 244
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([16, G - 14, W - 16, G + 10], fill=SHADOW)

    # side towers with spires (behind the main block)
    for tx in (22, 218):
        spire_roof(c, tx + 24, 112, 48, 74)

        def tower(d, tx=tx):
            d.rectangle([tx, 110, tx + 48, G - 6], fill=STONE_DARK["b"])
        c.part(tower, [STONE_DARK], dark=3, light=2)
        stone_blocks(c, tx, 110, tx + 48, G - 6, STONE_DARK, 11, seed=tx)

        def win(d, tx=tx):   # narrow lancet window, lit green
            d.rectangle([tx + 19, 138, tx + 29, 166], fill=SOCKET)
            d.ellipse([tx + 19, 132, tx + 29, 144], fill=SOCKET)
        c.part(win)
        t = c.top()
        t.rectangle([tx + 21, 142, tx + 27, 164], fill=(70, 150, 96, 255))
        t.rectangle([tx + 22, 146, tx + 23, 162], fill=(150, 236, 150, 255))
        t.line([(tx + 24, 140), (tx + 24, 165)], fill=OUT)
        tattered_banner(c, tx + 12, 176, 24, 38)

    # main block
    def block(d):
        d.rectangle([66, 118, 222, G - 14], fill=STONE["b"])
    c.part(block, [STONE], dark=3, light=2)
    stone_blocks(c, 66, 118, 222, G - 14, STONE, 13, seed=5)

    # pediment roof
    def roof(d):
        d.polygon([(54, 124), (144, 48), (234, 124)], fill=SLATE["b"])
    c.part(roof, [SLATE], dark=4, light=2)
    t = c.top()
    for k in range(1, 6):
        y = 124 - 76 * k / 6
        half = 90 * (1 - k / 6)
        for x in range(int(144 - half) + 4, int(144 + half) - 2, 9):
            t.line([(x, y), (x + 2, y + 6)], fill=SLATE["d"])
        t.line([(144 - half + 2, y), (144 + half - 2, y)], fill=SLATE["d"])

    def tymp(d):   # stone triangle face in the gable
        d.polygon([(82, 120), (144, 70), (206, 120)], fill=STONE["b"])
    c.part(tymp, [STONE], dark=2, light=1)
    # round rose window glowing green
    def rose(d):
        d.ellipse([128, 86, 160, 116], fill=SOCKET)
    c.part(rose)
    t = c.top()
    t.ellipse([132, 90, 156, 112], fill=(70, 150, 96, 255))
    t.ellipse([138, 95, 150, 107], fill=(150, 236, 150, 255))
    for a in range(0, 360, 60):
        t.line([(144, 101), (144 + math.cos(math.radians(a)) * 12, 101 + math.sin(math.radians(a)) * 11)], fill=OUT)

    # cornice
    def cornice(d):
        d.rectangle([56, 120, 232, 130], fill=STONE_DARK["b"])
    c.part(cornice, [STONE_DARK], dark=2, light=1)
    bone_skull(c, 144, 60, 7, glow=True)

    # columns
    for x in (78, 104, 172, 198):
        def col(d, x=x):
            d.rectangle([x, 136, x + 12, G - 18], fill=STONE["b"])
            d.rectangle([x - 3, 130, x + 15, 137], fill=STONE["b"])
            d.rectangle([x - 3, G - 20, x + 15, G - 14], fill=STONE["b"])
        c.part(col, [STONE], dark=2, light=1)
        t = c.top()
        for k in range(3):
            t.line([(x + 3 + k * 3, 140), (x + 3 + k * 3, G - 22)], fill=STONE["d"])

    # doorway: pointed arch, green glow inside, bent iron gate
    def door(d):
        d.rectangle([122, 166, 166, G - 14], fill=SOCKET)
        d.polygon([(122, 168), (122, 160), (144, 138), (166, 160), (166, 168)], fill=SOCKET)
    c.part(door)
    lay = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
    dl = ImageDraw.Draw(lay)
    for k, al in ((0, 90), (6, 140), (12, 200)):
        dl.ellipse([128 + k, 176 + k, 160 - k, G - 12 + k], fill=INNER_GLOW + (al,))
    c.im.alpha_composite(lay)

    def gate(d):
        for x in range(126, 164, 7):
            bend = 3 if x == 147 else 0
            d.line([(x, 158 if x not in (126, 161) else 166), (x + bend, 200), (x, G - 14)], fill=IRON["b"], width=2)
            d.polygon([(x - 2, 160 if x not in (126, 161) else 168), (x + 1, 152 if x not in (126, 161) else 160),
                       (x + 3, 160 if x not in (126, 161) else 168)], fill=IRON["b"])
        d.rectangle([123, 184, 165, 186], fill=IRON["b"])
        d.rectangle([123, 214, 165, 216], fill=IRON["b"])
    c.part(gate, [IRON], dark=1, light=1)
    # archivolt
    def arch(d):
        d.line(curve((118, 170), (170, 170), 34, 12), fill=STONE_DARK["b"], width=6)
    c.part(arch, [STONE_DARK], dark=1, light=1)
    bone_skull(c, 144, 142, 6)

    # steps
    for k, (x0, x1) in enumerate(((60, 228), (70, 218))):
        def step(d, x0=x0, x1=x1, k=k):
            d.rectangle([x0, G - 14 + (1 - k) * 0 + (0 if k else 7), x1, G - 14 + (7 if not k else 0) + 7], fill=STONE["b"])
        c.part(step, [STONE], dark=2, light=1)

    # braziers, fence, tombstones
    green_brazier(c, 114, 196, G - 12)
    green_brazier(c, 174, 196, G - 12)
    iron_fence(c, 4, 58, G - 2, 22)
    iron_fence(c, 230, 284, G - 2, 22)
    tombstone(c, 10, G + 2, 16, 26, tilt=-8)
    tombstone(c, 34, G + 4, 14, 20, cross=False, tilt=6)
    tombstone(c, 258, G + 2, 16, 26, tilt=7)
    tombstone(c, 238, G + 5, 12, 18, cross=False, tilt=-5)
    return c.im


def grave_mound(variant=0):
    """spawner: open grave with a tombstone; zombies crawl out of it"""
    W, H = 128, 160
    G = 150
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([8, G - 10, W - 8, G + 6], fill=SHADOW)

    # wooden grave marker behind (variant 1) / big tombstone (variant 0)
    if variant == 0:
        tombstone(c, 38, 122, 48, 74, STONE)
        bone_skull(c, 62, 72, 6)
    else:
        def marker(d):
            d.polygon([(54, 124), (56, 56), (62, 56), (62, 124)], fill=WOOD["b"])
            d.polygon([(38, 70), (80, 66), (80, 73), (38, 77)], fill=WOOD["b"])
        c.part(marker, [WOOD], dark=2, light=1)
        t = c.top()
        t.line([(56, 68), (62, 76)], fill=RAG["d"], width=2)   # rope tie
        tattered_banner(c, 66, 76, 12, 22, emblem=False)
        tombstone(c, 86, 128, 22, 32, STONE_DARK, cross=False, tilt=10)

    # dirt mound with the open pit
    def mound(d):
        d.ellipse([14, 104, 114, G], fill=DIRT["b"])
    c.part(mound, [DIRT], dark=3, light=2)
    t = c.top()
    rng = random.Random(variant + 4)
    for _ in range(14):    # clods and stones
        x, y = rng.uniform(22, 104), rng.uniform(110, G - 6)
        t.ellipse([x, y, x + 4, y + 3], fill=DIRT["d"] if rng.random() < 0.6 else STONE["b"])
    def pit(d):
        d.ellipse([36, 116, 92, 138], fill=PIT)
    c.part(pit, do_outline=False)
    t = c.top()
    t.arc([36, 116, 92, 138], 200, 340, fill=DIRT_DARK["d"], width=2)
    # green mist rising out of the grave
    lay = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
    dl = ImageDraw.Draw(lay)
    for (x, y, r, al) in ((50, 122, 10, 70), (70, 118, 12, 60), (60, 110, 8, 50), (80, 124, 7, 60)):
        dl.ellipse([x - r, y - r * 0.6, x + r, y + r * 0.6], fill=GLOW + (al,))
    c.im.alpha_composite(lay)
    if variant == 0:   # a rotten hand clawing out
        def hand(d):
            d.line([(58, 136), (60, 120), (63, 110)], fill=ZSKIN["b"], width=5)
            d.ellipse([58, 103, 68, 113], fill=ZSKIN["b"])
            for (x1, y1) in ((58, 98), (62, 96), (67, 98), (70, 104)):
                d.line([(63, 107), (x1, y1)], fill=ZSKIN["b"], width=2)
            d.rectangle([55, 122, 63, 128], fill=TUNIC["b"])   # torn sleeve
        c.part(hand, [ZSKIN, TUNIC], dark=2, light=1)
    else:   # coffin lid leaning on the mound
        def lid(d):
            d.polygon([(18, 138), (24, 104), (36, 100), (44, 106), (40, 142)], fill=WOOD["b"])
        c.part(lid, [WOOD], dark=2, light=1)
        t = c.top()
        t.line([(30, 108), (28, 136)], fill=WOOD["d"])
        t.line([(24, 116), (38, 116)], fill=WOOD["d"])
    # shovel stuck in the dirt
    def shovel(d):
        d.line([(100, 136), (106, 92)], fill=WOOD["b"], width=3)
        d.rectangle([103, 88, 110, 91], fill=WOOD["b"])
        d.polygon([(95, 134), (104, 134), (103, 146), (99, 148), (95, 146)], fill=IRON["b"])
    c.part(shovel, [WOOD, IRON], dark=1, light=1)
    tombstone(c, 18, G - 2, 12, 18, STONE_DARK, cross=(variant == 1), tilt=-10)
    return c.im


def bone_totem():
    """tower: a pillar of stacked bones and skulls with a floating green orb"""
    W, H = 128, 208
    G = 198
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([14, G - 10, W - 14, G + 6], fill=SHADOW)

    # rubble base
    for (x, y, r, p) in ((32, G - 8, 12, STONE_DARK), (96, G - 8, 12, STONE_DARK), (64, G - 12, 22, STONE),
                         (44, G - 4, 9, STONE), (84, G - 3, 9, STONE)):
        def rock(d, x=x, y=y, r=r, p=p):
            d.ellipse([x - r, y - r * 0.7, x + r, y + r * 0.6], fill=p["b"])
        c.part(rock, [p], dark=2, light=1)

    # rib "wings" arching out from the column
    for sgn in (-1, 1):
        for k in range(3):
            def rib(d, sgn=sgn, k=k):
                y = 128 - k * 16
                pts = curve((64 + sgn * 4, y), (64 + sgn * (30 - k * 4), y + 22 - k * 2), sgn * 8, 8)
                d.line(pts, fill=BONE["b"], width=4)
            c.part(rib, [BONE], dark=1, light=1)

    # vertebrae column
    for k in range(10):
        y = G - 26 - k * 9

        def vert(d, y=y):
            d.ellipse([55, y - 4, 73, y + 4], fill=BONE["b"])
            d.polygon([(55, y), (49, y - 3), (55, y - 2)], fill=BONE["b"])
            d.polygon([(73, y), (79, y - 3), (73, y - 2)], fill=BONE["b"])
        c.part(vert, [BONE], dark=2, light=1)

    # tattered purple strips tied to the column
    tattered_banner(c, 70, 118, 14, 30, emblem=False)
    tattered_banner(c, 42, 140, 12, 24, emblem=False)

    # skull stack and the big horned skull on top
    bone_skull(c, 50, G - 22, 8)
    bone_skull(c, 78, G - 20, 8)
    bone_skull(c, 64, G - 30, 9)
    bone_skull(c, 64, 92, 9)
    bone_skull(c, 64, 64, 12, glow=True, horns=True)

    # floating orb
    lay = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
    dl = ImageDraw.Draw(lay)
    for r, al in ((18, 40), (12, 80), (8, 150)):
        dl.ellipse([64 - r, 26 - r, 64 + r, 26 + r], fill=GLOW + (al,))
    c.im.alpha_composite(lay)

    def orb(d):
        d.ellipse([57, 19, 71, 33], fill=GREEN_FLAME[1])
    c.part(orb)
    t = c.top()
    t.ellipse([60, 21, 66, 27], fill=GREEN_FLAME[0])
    for (x, y) in ((48, 16), (80, 22), (54, 38), (76, 40)):   # sparkles
        t.line([(x - 2, y), (x + 2, y)], fill=(230, 255, 230, 230))
        t.line([(x, y - 2), (x, y + 2)], fill=(230, 255, 230, 230))
    return c.im


BUILDINGS_LIST = [
    ("Crypt (main base)", "crypt", 0.55),
    ("Grave Mound A (spawner)", "grave0", 0.42),
    ("Grave Mound B", "grave1", 0.42),
    ("Bone Totem (tower)", "totem", 0.46),
]


def build_buildings():
    return {"crypt": crypt(), "grave0": grave_mound(0), "grave1": grave_mound(1), "totem": bone_totem()}


# ───────────────────────── preview sheets ─────────────────────────

BG = (52, 60, 70, 255)
BG2 = (64, 74, 86, 255)


def font(size):
    try:
        return ImageFont.load_default(size=size)
    except TypeError:
        return ImageFont.load_default()


def label(d, xy, text, size=16, fill=(250, 250, 240, 255)):
    x, y = xy
    fnt = font(size)
    d.text((x + 1, y + 1), text, fill=(16, 18, 28, 255), font=fnt)
    d.text((x, y), text, fill=fill, font=fnt)


def grass_bg(w, h):
    """the game's Tiny Swords iso grass tiles laid in a diamond grid"""
    atlas = Image.open(os.path.join(ROOT, "assets", "tilesets", "ts_iso_ground.png")).convert("RGBA")
    # only the plain inland grass tiles (0, 5); the others carry shoreline edges
    tiles = [atlas.crop((i * 64, 0, i * 64 + 64, 34)) for i in (0, 5)]
    img = Image.new("RGBA", (w, h), (0, 0, 0, 255))
    rng = random.Random(11)
    n = (w + h) // 16 + 4
    for s_ in range(-n, 2 * n):
        for i in range(-n, 2 * n):
            j = s_ - i
            x = (i - j) * 32 + w // 2 - 32
            y = (i + j) * 16 - h
            if -64 < x < w and -34 < y < h:
                img.alpha_composite(tiles[rng.randrange(len(tiles))], (x, y))
    return img


def units_sheet(sheets, path):
    crop = (2, 0, 190, 150)
    cw, ch = crop[2] - crop[0], crop[3] - crop[1]
    lab_w = 200
    groups_a = ("idle", "walk")
    groups_b = ("attack", "death")
    def row_w(groups, kind):
        return sum(len(sheets[kind][g]) for g in groups) * cw + 14 * len(groups)
    W = lab_w + max(max(row_w(groups_a, k), row_w(groups_b, k)) for k, _, _ in CLASSES) + 20
    lineup_h = 360
    H = 70 + lineup_h + len(CLASSES) * (2 * (ch + 26) + 34) + 20
    img = Image.new("RGBA", (W, H), BG)
    d = ImageDraw.Draw(img)
    label(d, (16, 12), "Issue #228 - ZOMBIES faction, unit preview (not in the game yet)", 28)
    label(d, (16, 46), "Top: line-up at 2x native pixels with the goblin + goblin boss for size. "
                       "Below: every frame at native size (192 px frames, feet at y=136, facing right).", 16)
    # line-up
    gob = Image.open(os.path.join(UNITS, "goblin", "idle.png")).convert("RGBA").crop((0, 0, FS, FS))
    gboss = Image.open(os.path.join(UNITS, "goblin_boss", "idle.png")).convert("RGBA").crop((0, 0, FS, FS))
    y0 = 76
    d.rectangle([10, y0, W - 10, y0 + lineup_h - 10], fill=BG2)
    items = [("Goblin (ref)", gob)] + [(name, sheets[k]["idle"][0]) for k, name, _ in CLASSES] + [("Goblin Boss (ref)", gboss)]
    x = 30
    for name, fr in items:
        big = fr.crop((16, 0, 176, 150)).resize((320, 300), Image.NEAREST)
        img.alpha_composite(big, (x, y0 + 6))
        label(d, (x + 20, y0 + lineup_h - 44), name, 18)
        x += 330
    # frames
    y = y0 + lineup_h + 10
    for kind, name, role in CLASSES:
        d.rectangle([10, y, W - 10, y + 2 * (ch + 26) + 22], fill=BG2)
        label(d, (20, y + 8), name, 22)
        label(d, (20, y + 38), role, 14, (210, 220, 210, 255))
        for r, groups in enumerate((groups_a, groups_b)):
            x = lab_w
            yy = y + 20 + r * (ch + 26)
            for g in groups:
                fr_list = sheets[kind][g]
                label(d, (x + 4, yy - 16), "%s (%d)" % (g, len(fr_list)), 14, (230, 230, 160, 255))
                for fr in fr_list:
                    d.rectangle([x, yy, x + cw - 2, yy + ch - 1], outline=(80, 92, 104, 255))
                    img.alpha_composite(fr.crop(crop), (x, yy))
                    x += cw
                x += 14
        y += 2 * (ch + 26) + 34
    img.save(path)


def buildings_sheet(b, path):
    W, H = 1700, 1060
    img = grass_bg(W, H)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 64], fill=BG)
    label(d, (16, 10), "Issue #228 - ZOMBIES faction, building preview (not in the game yet)", 28)
    label(d, (16, 42), "Top: native pixels x2.  Bottom: in-game size (zoom 1) next to the Goblin Hall and a goblin hut.", 16)
    x = 20
    gy = 640
    for name, key, sc in BUILDINGS_LIST:
        im = b[key]
        big = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
        img.alpha_composite(big, (x, gy - big.height))
        label(d, (x + 10, gy + 8), name, 18)
        label(d, (x + 10, gy + 30), "%dx%d px" % (im.width, im.height), 14)
        x += big.width + 20
    # in-game size row
    d.rectangle([0, 700, W, 730], fill=BG)
    label(d, (16, 704), "In-game size (sprite scale as the goblin buildings: hall 0.55, hut 0.42)", 18)
    hall = Image.open(os.path.join(BUILDINGS, "enemy", "goblin_hall.png")).convert("RGBA")
    hut = Image.open(os.path.join(BUILDINGS, "enemy", "goblin_hut1.png")).convert("RGBA")
    row = [("Goblin Hall (ref)", hall, 0.55), ("Goblin hut (ref)", hut, 0.42)] + \
          [(n, b[k], s) for n, k, s in BUILDINGS_LIST]
    x = 60
    g = 960
    for name, im, sc in row:
        im2 = im.resize((round(im.width * sc), round(im.height * sc)), Image.NEAREST)
        img.alpha_composite(im2, (round(x), round(g - im2.height + 6)))
        label(d, (x - 10, g + 20), name, 16)
        x += max(im2.width, 130) + 110
    img.save(path)


def place_unit(img, fr, scale, gx, gy):
    im = fr.resize((round(FS * scale), round(FS * scale)), Image.NEAREST)
    img.alpha_composite(im, (round(gx - CX * scale), round(gy - FEET_Y * scale + 6 * 0)))


def place_building(img, im, scale, gx, gy):
    im2 = im.resize((round(im.width * scale), round(im.height * scale)), Image.NEAREST)
    img.alpha_composite(im2, (round(gx - im2.width / 2), round(gy - im2.height + 6)))


def flip(fr):
    return fr.transpose(Image.FLIP_LEFT_RIGHT)


def ingame_sheet(sheets, b, path):
    SW, SH = 1280, 720
    scene = grass_bg(SW, SH)

    def unit_frame(key, anim, i):
        sh = Image.open(os.path.join(UNITS, key, anim + ".png")).convert("RGBA")
        return sh.crop((i * FS, 0, i * FS + FS, FS))

    knight = unit_frame("knight", "attack1", 2)
    villager = unit_frame("villager", "idle_axe", 0)
    goblin = unit_frame("goblin", "run", 1)

    # objects sorted back to front by ground y (like the game's y-sort)
    P = [  # (label, kind, image, scale, ground x, ground y)
        ("Bone Totem", "b", b["totem"], 0.46, 840, 350), ("Grave Mound", "b", b["grave1"], 0.42, 470, 345),
        ("Crypt", "b", b["crypt"], 0.55, 660, 385), ("Grave Mound", "b", b["grave0"], 0.42, 920, 430),
        ("Spitter", "u", sheets["spitter"]["attack"][3], 0.5, 850, 470),
        ("Shambler", "u", sheets["shambler"]["walk"][2], 0.5, 560, 445),
        ("Zombie Lord", "u", sheets["lord"]["idle"][0], 0.58, 690, 470),
        ("Brute", "u", sheets["brute"]["idle"][2], 0.5, 760, 490),
        ("Shambler", "u", sheets["shambler"]["attack"][2], 0.5, 470, 520),
        ("Knight", "u", flip(knight), 0.55, 535, 525),
        ("Villager", "u", villager, 0.5, 390, 455),
        ("Goblin", "u", goblin, 0.5, 410, 580),
        ("Ghoul", "u", sheets["ghoul"]["walk"][1], 0.5, 600, 565),
        ("Ghoul (dying)", "u", sheets["ghoul"]["death"][4], 0.5, 720, 585),
        ("Spitter", "u", sheets["spitter"]["walk"][0], 0.5, 900, 555),
    ]
    for _, kind, im, sc, gx, gy in sorted(P, key=lambda o: o[5]):
        (place_building if kind == "b" else place_unit)(scene, im, sc, gx, gy)
    names = [(n, x, y + 4) for n, _, _, _, x, y in P]

    zx0, zy0, zw, zh = 330, 232, 640, 380
    zoom = scene.crop((zx0, zy0, zx0 + zw, zy0 + zh)).resize((zw * 2, zh * 2), Image.NEAREST)

    W, H = SW, 70 + SH + 50 + zh * 2 + 20
    img = Image.new("RGBA", (W, H), BG)
    d = ImageDraw.Draw(img)
    label(d, (16, 10), "Issue #228 - ZOMBIES in-game-scale mock (zoom 1, 1280x720 game view)", 26)
    label(d, (16, 42), "Units at the game's sprite scale (0.5, boss 0.58, knight 0.55) on the Tiny Swords grass tiles.", 16)
    img.alpha_composite(scene, (0, 70))
    for n, x, y in names:
        tw = d.textlength(n, font=font(13))
        label(d, (x - tw / 2, 70 + y + 6), n, 13)
    d.rectangle([zx0, 70 + zy0, zx0 + zw, 70 + zy0 + zh], outline=(255, 230, 120, 255), width=2)
    y2 = 70 + SH + 50
    label(d, (16, y2 - 36), "2x zoom of the yellow box (pinch-zoom 2.0)", 22)
    img.alpha_composite(zoom, (0, y2))
    for n, x, y in names:
        if zx0 <= x <= zx0 + zw and zy0 <= y <= zy0 + zh - 20:
            tw = d.textlength(n, font=font(18))
            label(d, ((x - zx0) * 2 - tw / 2, y2 + (y - zy0) * 2 + 10), n, 18)
    img.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=DEFAULT_OUT, help="folder for the preview PNGs")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    sheets = {k: Zombie(k).anims() for k, _, _ in CLASSES}
    b = build_buildings()
    units_sheet(sheets, os.path.join(args.out, "zombies_units.png"))
    buildings_sheet(b, os.path.join(args.out, "zombies_buildings.png"))
    ingame_sheet(sheets, b, os.path.join(args.out, "zombies_ingame.png"))
    print("wrote previews to", args.out)


if __name__ == "__main__":
    main()

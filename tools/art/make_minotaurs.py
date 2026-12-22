#!/usr/bin/env python3
"""Minotaur faction art PREVIEWS (issue #228). Nothing here is wired into the game.

    python3 tools/art/make_minotaurs.py                        # write the 3 preview sheets
    python3 tools/art/make_minotaurs.py --out some/dir         # somewhere else

Writes into docs/previews/minotaurs-228/ by default:
    minotaurs_units.png      every class + the boss, idle / walk / attack / death, labelled rows
    minotaurs_buildings.png  Labyrinth Gate (main base), War Tent, Horned Totem; in-game size + native x2
    minotaurs_mock.png       1280x720 game view at zoom 1 on the Tiny Swords grass tiles, plus a 2x zoom

Everything is drawn from simple shapes with the same helpers and rules as the goblins
(tools/art/make_goblins.py, make_goblin_hall.py): 192 px frames, feet at y=136, facing right,
1 px navy outline around every part, light from the upper left. Only the mock background uses the
Tiny Swords ground/prop atlases already in the repo; the villager, knight and goblin in the mock are
the game's existing sprites, for scale.

Units (game scale 0.5 like the goblins, boss 0.58):
    minotaur_warrior   young brown bull, single-bit axe, leather harness, red kilt
    minotaur_charger   black bull, iron-capped horns, bronze shoulder plate, rams head-down
    minotaur_hurler    tan bull, javelin quiver on the back, throws javelins
    minotaur_drummer   grey elder, war drum on the hip, blue war paint; drum beats send out rings
    minotaur_king      boss: dark red bull ~1.5x bigger, gold horned crown, bronze armour, red cape,
                       giant double axe (labrys)
"""
import argparse
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_goblins import (OUT, SHADOW, pal, Frame, along, FS, FEET_Y, CX, WOOD, METAL, GOLD, CAPE, BONE,  # noqa: E402
                          LEATHER, EYE, TOOTH, GEM, SMEAR, shade, outline)
from make_goblin_hall import Canvas, curve, HIDE, HIDE_DARK, FLAME, DOORWAY  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
UNITS = os.path.join(ROOT, "assets", "sprites", "units")
BUILDINGS = os.path.join(ROOT, "assets", "sprites", "buildings")
TILES = os.path.join(ROOT, "assets", "tilesets")
DEFAULT_OUT = os.path.join(ROOT, "docs", "previews", "minotaurs-228")

# ───────────────────────── palettes ─────────────────────────
FUR_BROWN = pal((178, 118, 76), (134, 84, 54), (90, 56, 42))
FUR_BLACK = pal((104, 92, 100), (70, 60, 70), (46, 40, 52))
FUR_TAN = pal((222, 178, 118), (186, 138, 86), (134, 96, 64))
FUR_GREY = pal((214, 208, 198), (168, 162, 156), (118, 112, 114))
FUR_KING = pal((164, 80, 60), (122, 52, 46), (80, 34, 40))
MUZZLE = pal((240, 206, 178), (210, 168, 142), (156, 118, 104))
MUZZLE_DARK = pal((150, 130, 130), (114, 98, 100), (80, 68, 76))
HORN = pal((252, 244, 220), (224, 208, 172), (166, 148, 118))
HOOF = pal((96, 90, 100), (64, 58, 70), (42, 38, 50))
BRONZE = pal((242, 196, 116), (200, 136, 66), (140, 88, 48))
KILT = pal((216, 92, 72), (170, 54, 52), (114, 34, 44))        # minotaur faction red
PAINT = (84, 150, 230, 255)
RED_EYE = (255, 96, 64, 255)
STEAM = (236, 240, 244)
DUST = (214, 196, 150)
RING = (255, 176, 84)
INNER_EAR = (206, 136, 130, 255)

STONE = pal((232, 214, 176), (196, 172, 132), (142, 122, 98))
STONE_DARK = pal((182, 164, 136), (146, 128, 106), (104, 90, 80))
BANNER = KILT


def rot(pt, c, deg):
    a = math.radians(deg)
    x, y = pt[0] - c[0], pt[1] - c[1]
    return (c[0] + x * math.cos(a) - y * math.sin(a), c[1] + x * math.sin(a) + y * math.cos(a))


def horn_poly(p0, p1, bulge, w0, t0=0.0, t1=1.0, n=10):
    """a tapering curved horn from p0 (base, width w0) to p1 (tip) bowed by bulge; part t0..t1"""
    (x0, y0), (x1, y1) = p0, p1
    dx, dy = x1 - x0, y1 - y0
    ln = math.hypot(dx, dy) or 1
    nx, ny = dy / ln, -dx / ln
    left, right = [], []
    for i in range(n + 1):
        t = t0 + (t1 - t0) * i / n
        cx = x0 + dx * t + nx * bulge * math.sin(math.pi * t)
        cy = y0 + dy * t + ny * bulge * math.sin(math.pi * t)
        w = w0 * (1 - t) ** 0.8 / 2
        left.append((cx + nx * w, cy + ny * w))
        right.append((cx - nx * w, cy - ny * w))
    return left + right[::-1]


# ───────────────────────── the minotaur body ─────────────────────────

class Pose:
    def __init__(self, **kw):
        self.bob = 0.0
        self.lean = 0.0
        self.legs = (0.0, 0.0, 0.0, 0.0)     # back dx, back lift, front dx, front lift
        self.hand = (12.0, -22.0)
        self.wang = -60.0
        self.back_hand = (-11.0, -17.0)
        self.smear = None
        self.mouth_open = False
        self.head_rot = 0.0                  # + = nose down (charge), - = head thrown back
        self.head_dx = 0.0
        self.head_dy = 0.0
        self.snort = 0.0                     # steam puffs from the nostrils
        self.dust = 0.0                      # charger dust cloud
        self.held = True                     # hurler: javelin in hand
        self.flying = None                   # hurler: (x, y) of a thrown javelin
        self.ring = 0.0                      # drummer: shock ring 0..1
        self.impact = False                  # charger: impact star at the horns
        self.head_front = False              # draw the head over the arm (charger ram)
        self.__dict__.update(kw)


CLASSES = {
    # key: (title, role, scale s, fur, muzzle)
    "warrior": ("Minotaur Warrior", "basic melee - young brown bull, axe, red kilt", 1.6, FUR_BROWN, MUZZLE),
    "charger": ("Minotaur Charger", "fast rammer - black bull, iron-capped horns", 1.66, FUR_BLACK, MUZZLE_DARK),
    "hurler": ("Minotaur Hurler", "ranged - tan bull, throws javelins", 1.5, FUR_TAN, MUZZLE),
    "drummer": ("Minotaur War-Drummer", "support - grey elder, war drum, blue paint", 1.55, FUR_GREY, MUZZLE),
    "king": ("Minotaur King (BOSS)", "boss - gold crown, bronze armour, labrys", 2.05, FUR_KING,
             MUZZLE),
}


class Minotaur:
    def __init__(self, kind):
        self.kind = kind
        _, _, self.s, self.fur, self.muz = CLASSES[kind]

    # ── weapons ──────────────────────────────────────────────────────
    def draw_weapon(self, f, p):
        h, a, k = p.hand, p.wang, self.kind
        if k == "warrior":
            L = 21
            f.begin()
            f.poly([along(h, a, -4, -1.3), along(h, a, L + 1, -1.4), along(h, a, L + 1, 1.4), along(h, a, -4, 1.3)],
                   WOOD["b"])
            f.end([WOOD])
            f.begin()
            f.poly([along(h, a, L - 8, 0.6), along(h, a, L - 12, 7.5), along(h, a, L - 7, 11.5),
                    along(h, a, L + 1.5, 11), along(h, a, L + 1, 0.6)], METAL["b"])
            f.poly([along(h, a, L - 7, -0.6), along(h, a, L - 4, -4.5), along(h, a, L - 1.5, -0.6)], METAL["b"])
            f.end([METAL])
            f.begin()
            f.line([along(h, a, L - 8.5, -1.8), along(h, a, L - 8.5, 1.8)], LEATHER["d"], 1.0)
            f.line([along(h, a, 1, -1.8), along(h, a, 1, 1.8)], LEATHER["d"], 1.0)
            f.end(do_outline=False)
        elif k == "king":
            L = 25
            f.begin()
            f.poly([along(h, a, -8, -1.6), along(h, a, L + 1, -1.7), along(h, a, L + 1, 1.7), along(h, a, -8, 1.6)],
                   WOOD["b"])
            f.poly([along(h, a, L, -1.2), along(h, a, L + 5, 0), along(h, a, L, 1.2)], METAL["b"])   # top spike
            f.end([WOOD, METAL])
            f.begin()
            for sg in (1, -1):    # the two crescent blades of the labrys
                f.poly([along(h, a, L - 11, sg * 1.2), along(h, a, L - 15, sg * 8), along(h, a, L - 14, sg * 13),
                        along(h, a, L - 8, sg * 10.5), along(h, a, L - 2, sg * 13), along(h, a, L - 1, sg * 8),
                        along(h, a, L - 4, sg * 1.2)], METAL["b"])
            f.end([METAL])
            f.begin()   # gold collar between the blades
            f.poly([along(h, a, L - 9, -2.4), along(h, a, L - 5, -2.4), along(h, a, L - 5, 2.4),
                    along(h, a, L - 9, 2.4)], GOLD["b"])
            f.end([GOLD])
            f.d = ImageDraw.Draw(f.im)
            f.pixel(*along(h, a, L - 7.5, -0.5), GEM, 1.2)
        elif k == "hurler" and p.held:
            self.javelin(f, h, a)
        elif k == "drummer":
            f.begin()
            f.line([along(h, a, -2, 0), along(h, a, 9, 0)], BONE["b"], 1.5)
            f.ellipse(*along(h, a, 10.5, 0), 2.3, 2.3, HIDE["b"])
            f.end([BONE, HIDE])

    def javelin(self, f, base, a, u0=-10, u1=22):
        f.begin()
        f.line([along(base, a, u0, 0), along(base, a, u1, 0)], WOOD["b"], 1.0)
        f.end([WOOD])
        f.begin()
        f.poly([along(base, a, u1 - 1, -1.8), along(base, a, u1 + 5.5, 0), along(base, a, u1 - 1, 1.8),
                along(base, a, u1 + 0.5, 0)], METAL["b"])
        f.end([METAL])
        f.begin()   # red wrap + feathers
        f.line([along(base, a, u1 - 3, -0.9), along(base, a, u1 - 3, 0.9)], KILT["b"], 1.0)
        f.poly([along(base, a, u0 + 0.5, 0), along(base, a, u0 + 4, -2), along(base, a, u0 + 3, 0)], KILT["l"])
        f.end(do_outline=False)

    def draw_smear(self, f, p):
        a0, a1 = max(p.smear[0], -60), p.smear[1]
        L = 22 if self.kind != "king" else 27
        layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        steps = 10
        outer = [f.T(*along(p.hand, a0 + (a1 - a0) * i / steps, L + 2, 0)) for i in range(steps + 1)]
        inner = [f.T(*along(p.hand, a0 + (a1 - a0) * i / steps, L - 6 + 4 * i / steps, 0))
                 for i in range(steps, -1, -1)]
        d.polygon([tuple(map(round, q)) for q in outer + inner], fill=SMEAR + (190,))
        f.im.alpha_composite(layer)

    # ── effects ──────────────────────────────────────────────────────
    def puffs(self, f, pts, col, alpha):
        layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        for (x, y, r) in pts:
            cx, cy = f.T(x, y)
            rr = r * f.s
            d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=col + (alpha,))
            d.ellipse([cx - rr * 0.6, cy - rr * 0.9, cx + rr * 0.2, cy - rr * 0.1],
                      fill=tuple(min(255, c + 18) for c in col) + (alpha,))
        f.im.alpha_composite(layer)

    def rings(self, f, c, g):
        layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        cx, cy = f.T(*c)
        for k in range(2):
            t = g - k * 0.4
            if t <= 0:
                continue
            rx, ry = (8 + 22 * t) * f.s, (3 + 8 * t) * f.s
            al = int(230 * (1 - t * 0.6))
            d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], outline=RING + (al,), width=max(2, round(f.s * 1.2)))
        for i in range(5):   # rune sparks
            ang = i * 2 * math.pi / 5 + g * 2
            rr = (6 + 16 * g) * f.s
            sx, sy = cx + math.cos(ang) * rr, cy - abs(math.sin(ang)) * rr * 0.9 - 4 * f.s
            n = max(1, round(f.s))
            d.rectangle([sx - n, sy, sx + n, sy], fill=(255, 236, 170, 230))
            d.rectangle([sx, sy - n, sx, sy + n], fill=(255, 236, 170, 230))
        f.im.alpha_composite(layer)

    def star(self, f, c):
        d = ImageDraw.Draw(f.im)
        cx, cy = f.T(*c)
        pts = []
        for i in range(16):
            r = (7 if i % 2 == 0 else 2.6) * f.s
            a = i * math.pi / 8
            pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
        d.polygon(pts, fill=(255, 244, 170, 255), outline=OUT)

    # ── body ─────────────────────────────────────────────────────────
    def frame(self, p, shadow=True):
        f = Frame(self.s)
        fur, k = self.fur, self.kind
        b, ln = p.bob, p.lean
        if shadow:
            f.shadow(15 if k != "king" else 16)
        if p.dust:
            self.puffs(f, [(-15, -3, 4 * p.dust), (-21, -5, 3.2 * p.dust), (-25, -2, 2.4 * p.dust)], DUST, 170)

        if k == "king":   # royal cape behind everything
            f.begin()
            f.poly([(-7 + ln, -33 + b), (7 + ln, -33 + b), (5, -12 + b), (-6, -3), (-14, -5), (-18, -9 + b)],
                   CAPE["b"])
            f.end([CAPE])
        if k == "hurler":  # quiver of javelins across the back
            f.begin()
            for i, dx in enumerate((-2, 1, 4)):
                f.line([(-14 + dx + ln, -14 + b), (-6 + dx + ln, -47 + b - i)], WOOD["b"], 0.9)
            f.end([WOOD])
            f.begin()
            for i, dx in enumerate((-2, 1, 4)):
                tx, ty = (-6 + dx + ln, -47 + b - i)
                f.poly([(tx - 1.5, ty + 1), (tx + 0.4, ty - 4), (tx + 1.6, ty + 1.4)], METAL["b"])
            f.end([METAL])
            f.begin()
            f.poly([(-16 + ln, -16 + b), (-12 + ln, -38 + b), (-6 + ln, -36 + b), (-10 + ln, -14 + b)], LEATHER["b"])
            f.end([LEATHER])

        # tail with a tuft
        f.begin()
        f.line([(-9 + ln * 0.3, -15 + b), (-15, -11 + b), (-17, -6 + b)], fur["d"], 1.3)
        f.end()
        f.begin()
        f.poly([(-18.5, -7 + b), (-15.5, -7 + b), (-16, -2.5 + b), (-17.2, -1.5 + b), (-18.5, -3 + b)], HIDE_DARK["b"])
        f.end([HIDE_DARK])

        behind = k in ("warrior", "king") and p.wang < -95
        if behind:
            self.draw_front_arm(f, p, b, ln)
        # back arm
        f.begin()
        f.line([(-5 + ln, -28 + b), p.back_hand], fur["d"], 4.4)
        f.ellipse(p.back_hand[0], p.back_hand[1], 2.8, 2.8, fur["d"])
        f.end()
        # legs: thick, with hooves
        for i, x in ((0, -4.5), (2, 4.0)):
            dx, lift = p.legs[i], p.legs[i + 1]
            col = fur["b"] if i else fur["d"]
            f.begin()
            f.poly([(x - 3.2 + dx * 0.4, -14 + b * 0.5), (x + 3.2 + dx * 0.4, -14 + b * 0.5),
                    (x + 2.6 + dx, -3 - lift), (x - 2.4 + dx, -3 - lift)], col)
            f.end([fur])
            f.begin()
            f.poly([(x - 2.8 + dx, -3.6 - lift), (x + 2.8 + dx, -3.6 - lift), (x + 3.4 + dx, -lift),
                    (x - 2.8 + dx, -lift)], HOOF["b"])
            f.end([HOOF])
            f.d = ImageDraw.Draw(f.im)
            f.line([(x + 1.2 + dx, -1.8 - lift), (x + 1.4 + dx, -0.4 - lift)], OUT, 0.5)

        # torso: big chest + belly
        f.begin()
        f.ellipse(ln * 0.5, -17 + b, 10, 6.5, fur["b"])
        f.ellipse(ln + 1, -26 + b, 13.5, 11, fur["b"])
        f.end([fur])
        f.begin()   # lighter chest fur
        f.ellipse(ln + 6, -25 + b, 4.5, 6, fur["l"])
        f.end(do_outline=False)
        f.begin()   # kilt
        kilt = HIDE_DARK if k == "charger" else KILT
        f.poly([(-10, -18 + b), (10 + ln * 0.5, -18 + b), (11, -9), (7, -10.5), (4, -7.5), (0, -10), (-4, -7.5),
                (-7, -10), (-11, -9)], kilt["b"])
        f.end([kilt])
        f.begin()   # belt
        f.rect(-11 + ln * 0.5, -19 + b, 11 + ln * 0.5, -16.5 + b, LEATHER["d"])
        f.end(do_outline=False)
        f.d = ImageDraw.Draw(f.im)
        f.pixel(7 + ln * 0.5, -18.8 + b, GOLD["b"], 2.0)

        if k == "warrior":   # crossed leather harness strap
            f.begin()
            f.line([(-5 + ln, -34 + b), (8 + ln, -19 + b)], LEATHER["b"], 2.0)
            f.end([LEATHER])
            f.d = ImageDraw.Draw(f.im)
            f.pixel(2 + ln, -27 + b, METAL["l"], 1.6)
        if k == "king":      # bronze breastplate with a bull emblem
            f.begin()
            f.poly([(-3 + ln, -33 + b), (11 + ln, -33 + b), (13 + ln, -24 + b), (9 + ln, -18 + b),
                    (-2 + ln, -18 + b), (-5 + ln, -25 + b)], BRONZE["b"])
            f.end([BRONZE])
            f.begin()   # leather straps over the shoulders
            f.line([(-4 + ln, -34 + b), (-2 + ln, -28 + b)], LEATHER["d"], 1.4)
            f.end(do_outline=False)
            f.d = ImageDraw.Draw(f.im)
            ex, ey = 3 + ln, -27 + b
            f.poly([(ex - 3, ey - 3), (ex - 1, ey - 1), (ex + 1, ey - 1), (ex + 3, ey - 3), (ex + 2, ey + 0.5),
                    (ex, ey + 3), (ex - 2, ey + 0.5)], GOLD["d"])
            f.pixel(ex - 0.4, ey - 0.4, GEM, 1.2)
        if k == "drummer":   # bone necklace + war drum on the front hip
            f.begin()
            for i, x in enumerate((0, 3, 6, 9)):
                f.ellipse(x + ln, -33 + b + (1 if i in (1, 2) else 0), 1.1, 1.6, BONE["b"])
            f.end([BONE])
            dx0 = 4 + ln * 0.5
            f.begin()
            f.rect(dx0, -21 + b, dx0 + 12, -9 + b, KILT["b"])
            f.ellipse(dx0 + 6, -9 + b, 6, 1.8, KILT["b"])
            f.end([KILT])
            f.begin()
            f.ellipse(dx0 + 6, -21 + b, 6, 2.0, HIDE["l"])
            f.end()
            f.d = ImageDraw.Draw(f.im)
            for i in range(4):   # rope lacing
                x = dx0 + 1.5 + i * 3
                f.line([(x, -18.5 + b), (x + 1.5, -12 + b)], HIDE["l"], 0.5)
                f.line([(x + 1.5, -12 + b), (x + 3, -18.5 + b)], HIDE["l"], 0.5)
            f.line([(dx0 + 0.5, -18.5 + b), (dx0 + 11.5, -18.5 + b)], GOLD["d"], 0.6)

        if not p.head_front:
            self.draw_head(f, p, b, ln)

        if p.ring:
            self.rings(f, (10 + ln * 0.5, -21 + b), p.ring)
        if not behind:
            self.draw_front_arm(f, p, b, ln)
        if p.flying:
            self.javelin(f, p.flying, -4, -12, 16)
        if p.head_front:
            self.draw_head(f, p, b, ln)
        return f.im

    def draw_head(self, f, p, b, ln):
        fur, k = self.fur, self.kind
        hx, hy = 7 + ln + p.head_dx, -40.5 + b + p.head_dy
        c = (hx, hy)
        hr = p.head_rot

        def R(x, y):
            return rot((hx + x, hy + y), c, hr)

        def RP(pts):
            return [rot(q, c, hr) for q in pts]

        hornpal = HORN
        big = k in ("charger", "king")
        # back horn (behind the head)
        f.begin()
        f.poly(RP(horn_poly((hx - 3, hy - 6), (hx - 16, hy - 17 - (2 if big else 0)), 4, 5.0)), hornpal["d"])
        f.end()
        # ear
        f.begin()
        f.poly(RP([(hx - 6, hy - 3), (hx - 16, hy + 1), (hx - 7, hy + 3)]), fur["b"])
        f.end([fur])
        f.d = ImageDraw.Draw(f.im)
        f.poly(RP([(hx - 7.5, hy - 1.5), (hx - 14, hy + 1), (hx - 8, hy + 1.8)]), INNER_EAR)
        # cranium + muzzle
        f.begin()
        f.ellipse(hx, hy, 10, 9, fur["b"])
        mx, my = R(9.5, 3.8)
        f.ellipse(mx, my, 7.4, 5.6, self.muz["b"])
        f.end([fur, self.muz])
        # forelock tuft between the horns
        f.begin()
        f.poly(RP([(hx - 5, hy - 7), (hx - 3, hy - 12.5), (hx, hy - 9), (hx + 2, hy - 13.5), (hx + 4, hy - 8.5),
                   (hx + 6, hy - 11), (hx + 7, hy - 5), (hx - 3, hy - 4)]), fur["l"] if k != "charger" else fur["b"])
        f.end()
        # front horn
        f.begin()
        f.poly(RP(horn_poly((hx + 1, hy - 6), (hx + 12 + (2 if big else 0), hy - 19 - (3 if big else 0)), -4.5,
                            6.0 if big else 5.4)), hornpal["b"])
        f.end([hornpal])
        if k == "charger":   # iron caps on the horn tips
            f.begin()
            f.poly(RP(horn_poly((hx + 1, hy - 6), (hx + 14, hy - 22), -4.5, 6.0, 0.62, 1.0, 5)), METAL["b"])
            f.end([METAL])
            f.begin()
            f.poly(RP(horn_poly((hx - 3, hy - 6), (hx - 16, hy - 19), 4, 5.0, 0.62, 1.0, 5)), METAL["d"])
            f.end()
        if k == "king":      # gold horned crown
            f.begin()
            f.poly(RP([(hx - 6, hy - 6), (hx - 7, hy - 14), (hx - 3.5, hy - 10.5), (hx - 0.5, hy - 17),
                       (hx + 2.5, hy - 10.5), (hx + 6, hy - 14), (hx + 6, hy - 6)]), GOLD["b"])
            f.end([GOLD])
            f.d = ImageDraw.Draw(f.im)
            gx, gy = R(-0.5, -9)
            f.ellipse(gx, gy, 1.4, 1.4, GEM)
            f.pixel(*R(-4.5, -9), GEM)
            f.pixel(*R(3.5, -9), GEM)
        if k == "drummer":   # feather + bone headdress behind the forelock
            f.begin()
            f.poly(RP([(hx - 3, hy - 8), (hx - 10, hy - 16), (hx - 12, hy - 23), (hx - 6, hy - 19), (hx, hy - 9)]),
                   KILT["b"])
            f.poly(RP([(hx - 1, hy - 9), (hx - 4, hy - 19), (hx - 2, hy - 25), (hx + 1, hy - 18), (hx + 1.5, hy - 9)]),
                   BONE["b"])
            f.end([KILT, BONE])

        # face
        f.d = ImageDraw.Draw(f.im)
        f.line([R(2, -4.2), R(7.5, -2.4)], OUT, 1.1)       # brow
        eye = RED_EYE if k == "king" else EYE
        ex, ey = R(5, -0.2)
        f.ellipse(ex, ey, 2.0, 1.9, eye)
        f.pixel(*R(5.6, -0.9), OUT, 1.4)
        if k == "drummer":
            f.line([R(0, 2.5), R(5, 4)], PAINT, 1.0)
            f.line([R(-0.5, 4.8), R(4, 6.2)], PAINT, 1.0)
        f.pixel(*R(14.2, 2.0), OUT, 1.5)                  # nostril
        if p.mouth_open:
            mx, my = R(11, 7.6)
            f.ellipse(mx, my, 3.4, 1.8, OUT)
            f.pixel(*R(9.4, 6.3), TOOTH, 1.0)
        else:
            f.line([R(7.5, 7.4), R(14, 7.0)], OUT, 0.8)
        # nose ring
        rx, ry = f.T(*R(15, 5.4))
        rr = (2.0 if k == "king" else 1.6) * f.s
        f.d.ellipse([rx - rr, ry - rr * 0.4, rx + rr * 0.6, ry + rr * 1.4], outline=GOLD["b"],
                    width=max(1, round(0.55 * f.s)))
        if p.snort:
            self.puffs(f, [(hx + 19 + 2 * p.snort, hy + 3, 1.6 * p.snort), (hx + 22 + 3 * p.snort, hy + 1, 1.2 * p.snort)],
                       STEAM, 200)
        if p.impact:
            self.star(f, R(16, -21))

    def draw_front_arm(self, f, p, b, ln):
        fur, k = self.fur, self.kind
        sh = (6 + ln, -29 + b)
        if p.smear:
            self.draw_smear(f, p)
        self.draw_weapon(f, p)
        f.begin()
        f.line([sh, p.hand], fur["b"], 4.6)
        f.ellipse(p.hand[0], p.hand[1], 3.0, 3.0, fur["b"])
        f.end([fur])
        f.begin()   # bracer on the forearm
        mx, my = sh[0] + (p.hand[0] - sh[0]) * 0.68, sh[1] + (p.hand[1] - sh[1]) * 0.68
        bracer = BRONZE if k in ("king", "charger") else LEATHER
        f.ellipse(mx, my, 2.6, 2.6, bracer["b"])
        f.end([bracer])
        if k in ("king", "charger"):   # bronze pauldron
            f.begin()
            f.poly([(sh[0] - 5, sh[1] + 2), (sh[0] - 3, sh[1] - 3), (sh[0] + 3, sh[1] - 3.5), (sh[0] + 5.5, sh[1]),
                    (sh[0] + 4, sh[1] + 4), (sh[0] - 3, sh[1] + 4.5)], BRONZE["b"])
            f.end([BRONZE])
            f.d = ImageDraw.Draw(f.im)
            f.pixel(sh[0] - 1, sh[1], GOLD["l"], 1.2)
            f.pixel(sh[0] + 2, sh[1] + 1, GOLD["l"], 1.2)

    # ── animations ───────────────────────────────────────────────────
    def anims(self):
        k = self.kind
        A = {}
        idle_bob = [0, 0, -0.5, -1, -1, -0.5, 0, 0]
        rest = {"warrior": ((12, -21), -40), "king": ((13, -21), -50), "charger": ((11, -19), 0),
                "hurler": ((11, -25), -15), "drummer": ((15, -26), 70)}[k]
        A["idle"] = [self.frame(Pose(bob=idle_bob[i], hand=(rest[0][0], rest[0][1] + idle_bob[i]), wang=rest[1],
                                     back_hand=(-11, -17 + idle_bob[i]),
                                     snort={5: 0.6, 6: 1.0}.get(i, 0.0)))
                     for i in range(8)]
        walk = []
        for i in range(6):
            t = i / 6 * 2 * math.pi
            bob = -abs(math.sin(t)) * 1.6
            stride = 3.5 if k != "charger" else 4.5
            legs = (-stride * math.sin(t), max(0, -math.cos(t)) * 2.6, stride * math.sin(t), max(0, math.cos(t)) * 2.6)
            walk.append(self.frame(Pose(bob=bob, lean=1.5 if k != "charger" else 3, legs=legs,
                                        hand=(rest[0][0] + math.sin(t) * 1.5, rest[0][1] - 1 + bob),
                                        back_hand=(-10 - math.sin(t) * 2.5, -18 + bob),
                                        wang=rest[1] + (10 if k in ("warrior", "king") else 0),
                                        head_rot=8 if k == "charger" else 0,
                                        dust=0.6 if (k == "charger" and i % 3 == 0) else 0.0)))
        A["walk"] = walk

        if k in ("warrior", "king"):
            seq = [((4, -37), -130, -1.5, None, False), ((7, -39), -100, -2, None, True),
                   ((15, -25), 5, 2.5, (-100, 5), True), ((14, -19), 40, 2.5, (-40, 40), False),
                   ((12, -21), -20, 1, None, False)]
            if k == "king":   # the big axe needs the hands a little lower/closer to stay inside the frame
                seq = [((h[0] - 3, h[1] + 4), w, l2, sm, m) for h, w, l2, sm, m in seq]
            A["attack"] = [self.frame(Pose(hand=h, wang=w, lean=l2, smear=sm, mouth_open=m, legs=(-1.5, 0, 2, 0),
                                           head_rot=8 if sm else 0))
                           for h, w, l2, sm, m in seq]
            if k == "king":   # second, sideways sweep
                seq2 = [((-7, -26), -170, -1.5, None, False), ((-3, -28), -145, 0, None, True),
                        ((12, -23), -10, 2, (-70, -10), True), ((11, -21), 25, 1.5, (-40, 25), False)]
                A["attack2"] = [self.frame(Pose(hand=h, wang=w, lean=l2, smear=sm, mouth_open=m,
                                                legs=(-1.5, 0, 2, 0)))
                                for h, w, l2, sm, m in seq2]
        elif k == "charger":
            seq = [dict(lean=-1.5, head_rot=12, bob=1, legs=(-2, 0, 1, 1.5), hand=(6, -21), back_hand=(-12, -19)),
                   dict(lean=4, head_rot=34, head_dx=6, head_dy=9, legs=(-5, 0, 4, 2), hand=(-2, -21),
                        back_hand=(-13, -21), dust=0.8, mouth_open=True, head_front=True),
                   dict(lean=6, head_rot=44, head_dx=8, head_dy=11, legs=(-6, 0, 5, 0), hand=(-3, -21),
                        back_hand=(-14, -21), dust=1.0, impact=True, mouth_open=True, head_front=True),
                   dict(lean=3, head_rot=20, head_dx=4, head_dy=5, legs=(-3, 0, 3, 0), hand=(6, -20),
                        back_hand=(-12, -18), dust=0.5, head_front=True)]
            A["attack"] = [self.frame(Pose(wang=0, **q)) for q in seq]
        elif k == "hurler":
            seq = [dict(hand=(-4, -34), wang=-12, lean=-2, back_hand=(14, -26)),
                   dict(hand=(-1, -38), wang=-8, lean=-1.5, back_hand=(15, -27), mouth_open=True),
                   dict(hand=(15, -33), wang=-6, lean=3, held=False, flying=(30, -37), back_hand=(-10, -20),
                        mouth_open=True),
                   dict(hand=(15, -25), wang=0, lean=2.5, held=False, flying=(36, -38), back_hand=(-11, -18)),
                   dict(hand=(12, -24), wang=-15, lean=1, held=False, back_hand=(-11, -17))]
            A["attack"] = [self.frame(Pose(legs=(-2, 0, 2, 0), **q)) for q in seq]
        elif k == "drummer":
            seq = [dict(hand=(14, -34), wang=-40), dict(hand=(15, -39), wang=-70, mouth_open=True),
                   dict(hand=(15, -28), wang=115, ring=0.35, mouth_open=True),
                   dict(hand=(15, -27), wang=120, ring=0.7), dict(hand=(15, -30), wang=60, ring=1.0)]
            A["attack"] = [self.frame(Pose(**q)) for q in seq]

        A["death"] = self.death()
        return A

    def death(self):
        k = self.kind
        hurt = Pose(head_rot=-24 if k != "king" else -10, mouth_open=True, lean=-2, hand=(9, -36) if k != "king" else (8, -30),
                    wang=-70 if k not in ("drummer", "king") else (35 if k == "king" else -20),
                    back_hand=(-13, -30), legs=(1, 0, -1, 1), held=(k != "hurler"))
        out = [self.frame(hurt)]
        base = self.frame(hurt, shadow=False)
        for ang, settle in ((18, 0), (45, 0), (72, 0), (90, -2), (90, 0)):
            big = Image.new("RGBA", (FS * 3, FS * 3), (0, 0, 0, 0))
            big.alpha_composite(base, (FS, FS))
            r = big.rotate(ang, resample=Image.NEAREST, center=(FS + CX, FS + FEET_Y))
            a = np.array(r)[..., 3]
            ys, xs = np.nonzero(a)
            x0, x1, y1 = xs.min(), xs.max(), ys.max()
            frac = math.sin(math.radians(ang))
            dx = round(((FS + CX) - (x0 + x1) / 2) * frac)
            dy = min(0, (FS + FEET_Y + 2) - y1) + settle
            y0 = ys.min()
            if y0 + dy < FS + 1:   # big weapons swinging over the top: sink a little instead of clipping
                dy = FS + 1 - y0
            fr = Frame(self.s)
            w = max(15, (x1 - x0) / (2 * self.s) * frac + 15 * (1 - frac))
            fr.shadow(w)
            fr.im.alpha_composite(r.crop((FS - dx, FS - dy, 2 * FS - dx, 2 * FS - dy)))
            out.append(fr.im)
        return out


# ───────────────────────── buildings ─────────────────────────

def stone_block(c, x0, y0, x1, y1, palette=STONE, course=8, brick=14, seed=0):
    """a block of masonry with offset mortar courses"""
    c.part(lambda d: d.rectangle([x0, y0, x1, y1], fill=palette["b"]), [palette], dark=3, light=2)
    t = c.top()
    rng = random.Random(seed)
    row = 0
    for y in range(int(y0) + course, int(y1) - 2, course):
        t.line([(x0 + 3, y), (x1 - 4, y)], fill=palette["d"])
        off = (brick // 2) if row % 2 else 0
        for x in range(int(x0) + 3 + off, int(x1) - 4, brick):
            t.line([(x, y - course + 1), (x, y - 1)], fill=palette["d"])
        if rng.random() < 0.35:   # a lighter worn stone
            xx = rng.randrange(int(x0) + 4, max(int(x0) + 5, int(x1) - brick - 4))
            t.rectangle([xx + 1, y - course + 2, xx + brick - 3, y - 2], fill=palette["l"])
        row += 1


def merlons(c, x0, x1, y, w=10, h=8, gap=6, palette=STONE):
    x = x0
    while x + w <= x1 + 1:
        c.part(lambda d, x=x: d.rectangle([x, y - h, x + w, y + 2], fill=palette["b"]), [palette], dark=2, light=1)
        x += w + gap


def bull_horns(c, cx, cy, span, up, w):
    for sg in (-1, 1):
        pts = horn_poly((cx + sg * span * 0.15, cy), (cx + sg * span, cy - up), -sg * span * 0.25, w)
        c.part(lambda d, pts=pts: d.polygon(pts, fill=HORN["b"]), [HORN], dark=2, light=1)


def bull_skull(c, cx, cy, r):
    bull_horns(c, cx, cy - r * 0.4, r * 2.6, r * 1.6, r * 0.9)

    def sk(d):
        d.ellipse([cx - r, cy - r, cx + r, cy + r * 0.6], fill=BONE["b"])
        d.polygon([(cx - r * 0.75, cy), (cx + r * 0.75, cy), (cx + r * 0.42, cy + r * 1.9), (cx - r * 0.42, cy + r * 1.9)],
                  fill=BONE["b"])
    c.part(sk, [BONE], dark=2, light=1)
    t = c.top()
    e = r * 0.3
    for ex in (cx - r * 0.45, cx + r * 0.45):
        t.ellipse([ex - e, cy - e * 0.4, ex + e, cy + e * 1.4], fill=OUT)
    for nx in (cx - r * 0.18, cx + r * 0.18):
        t.ellipse([nx - r * 0.1, cy + r * 1.45, nx + r * 0.1, cy + r * 1.7], fill=OUT)
    t.line([(cx, cy - r * 0.8), (cx, cy - r * 0.2)], fill=BONE["d"])


def greek_key(c, x0, x1, y, h=8, col=GOLD):
    """gold labyrinth (meander) frieze"""
    c.part(lambda d: d.rectangle([x0, y, x1, y + h], fill=col["b"]), [col], dark=1, light=1)
    t = c.top()
    x = x0 + 2
    while x + 7 <= x1 - 1:
        t.line([(x, y + h - 2), (x, y + 2), (x + 5, y + 2), (x + 5, y + h - 4), (x + 2, y + h - 4),
                (x + 2, y + 4)], fill=col["d"])
        t.line([(x + 5, y + h - 2), (x + 8, y + h - 2)], fill=col["d"])
        x += 8


def pennant(c, pole_x, top_y, ground, size, phase=0.0):
    c.part(lambda d: (d.rectangle([pole_x - 2, top_y, pole_x + 1, ground], fill=WOOD["b"]),
                      d.ellipse([pole_x - 3, top_y - 4, pole_x + 2, top_y + 1], fill=GOLD["b"])), [WOOD, GOLD],
           dark=1, light=1)
    L, H = size, size * 0.55
    top = [(pole_x + 2 + L * t, top_y + 3 + math.sin(t * 5 + phase) * 2.2 + H * 0.5 * t) for t in (i / 8 for i in range(9))]
    bot = [(pole_x + 2 + L * t, top_y + 3 + H - H * 0.5 * t + math.sin(t * 5 + phase + 0.6) * 2.2)
           for t in (i / 8 for i in range(8, -1, -1))]
    c.part(lambda d: d.polygon(top + bot, fill=BANNER["b"]), [BANNER], dark=2, light=1)
    t = c.top()
    cx, cy = pole_x + 2 + L * 0.3, top_y + 3 + H * 0.5
    t.line([(cx - 4, cy - 3), (cx - 1, cy), (cx + 1, cy), (cx + 4, cy - 3)], fill=GOLD["l"], width=2)


def hanging_banner(c, x0, y0, w, h):
    c.part(lambda d: d.polygon([(x0, y0), (x0 + w, y0), (x0 + w, y0 + h), (x0 + w / 2, y0 + h - 7), (x0, y0 + h)],
                               fill=BANNER["b"]), [BANNER], dark=2, light=1)
    c.part(lambda d: d.rectangle([x0 - 3, y0 - 3, x0 + w + 2, y0], fill=WOOD["b"]), [WOOD], dark=1, light=1)
    t = c.top()   # gold bull-head emblem
    cx, cy = x0 + w / 2, y0 + h * 0.4
    s = w * 0.22
    t.polygon([(cx - s * 2, cy - s * 1.4), (cx - s, cy - s * 0.3), (cx + s, cy - s * 0.3), (cx + s * 2, cy - s * 1.4),
               (cx + s * 1.1, cy + s * 0.2), (cx, cy + s * 1.6), (cx - s * 1.1, cy + s * 0.2)], fill=GOLD["b"])
    t.point([(round(cx - s * 0.45), round(cy)), (round(cx + s * 0.45), round(cy))], fill=OUT)


def brazier(c, x, ground, h=22, r=8):
    c.part(lambda d: (d.rectangle([x - 3, ground - h, x + 2, ground], fill=STONE_DARK["b"]),
                      d.rectangle([x - 6, ground - 3, x + 5, ground], fill=STONE_DARK["b"])), [STONE_DARK], 2, 1)
    c.part(lambda d: d.chord([x - r, ground - h - r * 0.9, x + r, ground - h + r * 0.5], 0, 180, fill=BRONZE["b"]),
           [BRONZE], 2, 1)
    yt = ground - h - 2
    c.part(lambda d: d.polygon([(x - r + 1, yt), (x - r * 0.6, yt - 9), (x - 1, yt - 17), (x + r * 0.4, yt - 8),
                                (x + 3, yt - 13), (x + r - 1, yt)], fill=FLAME[2]))
    t = c.top()
    t.polygon([(x - r * 0.6, yt), (x - 2, yt - 11), (x + r * 0.5, yt)], fill=FLAME[1])
    t.polygon([(x - 2, yt), (x - 1, yt - 6), (x + 1.5, yt)], fill=FLAME[0])


def labyrinth_gate():
    """main base: stone gate-keep with horned towers, bull skull, labyrinth frieze (288x256 like the Goblin Hall)"""
    W, H = 288, 256
    G = 244
    c = Canvas(W, H)
    ImageDraw.Draw(c.im).ellipse([14, G - 14, W - 14, G + 10], fill=SHADOW)

    pennant(c, 48, 14, 80, 30, 0.0)
    pennant(c, 240, 18, 84, 26, 1.7)
    # central keep
    bull_horns(c, 144, 60, 80, 36, 12)   # huge horns rising from behind the keep roof
    stone_block(c, 80, 58, 208, 200, STONE, seed=1)
    merlons(c, 80, 208, 58, w=12, h=10, gap=7)
    greek_key(c, 80, 208, 70, 9)
    # side towers
    for x0, seed in ((18, 2), (212, 3)):
        stone_block(c, x0, 84, x0 + 58, G - 2, STONE_DARK, seed=seed)
        merlons(c, x0, x0 + 58, 84, w=10, h=9, gap=6, palette=STONE_DARK)
        t = c.top()
        t.rectangle([x0 + 26, 110, x0 + 31, 126], fill=DOORWAY)     # arrow slit
        t.rectangle([x0 + 26, 110, x0 + 31, 111], fill=OUT)
        for sg, hx in ((-1, x0 + 4), (1, x0 + 54)):   # little horns on the tower corners
            pts = horn_poly((hx, 78), (hx + sg * 10, 62), -sg * 3, 5)
            c.part(lambda d, pts=pts: d.polygon(pts, fill=HORN["b"]), [HORN], dark=1, light=1)
        hanging_banner(c, x0 + 17, 140, 24, 46)
    # front wall
    stone_block(c, 72, 160, 216, G - 2, STONE, seed=4)
    merlons(c, 76, 212, 160, w=9, h=7, gap=6)
    # arch + gate
    def arch(d):
        d.rectangle([110, 186, 178, G - 2], fill=STONE_DARK["b"])
        d.ellipse([110, 150, 178, 220], fill=STONE_DARK["b"])
    c.part(arch, [STONE_DARK], dark=2, light=1)
    t = c.top()
    for a in range(200, 341, 20):   # voussoir joints
        r = math.radians(a)
        t.line([(144 + math.cos(r) * 27, 185 + math.sin(r) * 27), (144 + math.cos(r) * 34, 185 + math.sin(r) * 34)],
               fill=STONE_DARK["d"])

    def opening(d):
        d.rectangle([118, 190, 170, G - 2], fill=DOORWAY)
        d.ellipse([118, 162, 170, 216], fill=DOORWAY)
    c.part(opening)
    t = c.top()   # portcullis, half raised
    for x in range(124, 168, 8):
        t.line([(x, 166), (x, 214)], fill=METAL["d"], width=2)
        t.polygon([(x - 2, 214), (x + 2, 214), (x, 219)], fill=METAL["d"])
    for y in (178, 194, 210):
        t.line([(120, y), (168, y)], fill=METAL["d"], width=2)
    # steps
    c.part(lambda d: (d.rectangle([104, G - 8, 184, G - 2], fill=STONE["b"]),
                      d.rectangle([96, G - 3, 192, G + 2], fill=STONE["b"])), [STONE], dark=1, light=1)
    bull_skull(c, 144, 110, 13)
    brazier(c, 96, G - 4)
    brazier(c, 192, G - 4)
    return c.im


def war_tent(variant=0):
    """barracks: big hide tent on a stone ring, crossed horns at the peak, axe rack (128x160 like a goblin hut)"""
    W, H = 128, 160
    G = 150
    c = Canvas(W, H)
    ImageDraw.Draw(c.im).ellipse([8, G - 9, W - 8, G + 7], fill=SHADOW)
    # crossed horns at the top
    bull_horns(c, 64, 34, 22, 14, 6)
    peak, left, right = (64, 28), (10, 128), (118, 128)
    pts = curve(left, peak, 10, 10) + curve(peak, right, 10, 10)[1:] + curve(right, left, -4, 8)[1:]
    c.part(lambda d: d.polygon(pts, fill=HIDE_DARK["b"]), [HIDE_DARK], dark=4, light=2)
    t = c.top()
    for i in range(1, 5):   # red stripes down the hides
        f = i / 5
        bx = left[0] + (right[0] - left[0]) * f
        seam = curve(peak, (bx, 131), (f - 0.5) * -6, 8)
        t.line(seam, fill=KILT["b"] if i % 2 else HIDE_DARK["d"], width=3 if i % 2 else 1)
    # stone ring at the base
    x = 12
    i = 0
    while x < 116:
        c.part(lambda d, x=x, i=i: d.rounded_rectangle([x, 124 + (i % 2), x + 13, G - 1], 3, fill=STONE["b"]),
               [STONE], dark=2, light=1)
        x += 13
        i += 1

    def opening(d):
        d.polygon([(50, G - 2), (64, 82), (78, G - 2)], fill=DOORWAY)
    c.part(opening)
    c.part(lambda d: d.polygon([(64, 82), (48, G - 2), (56, G - 2), (64, 100)], fill=HIDE["b"]), [HIDE], 2, 1)
    c.part(lambda d: d.polygon([(64, 82), (80, G - 2), (73, G - 2), (65, 102)], fill=HIDE["b"]), [HIDE], 2, 1)
    hanging_banner(c, 84, 94, 14, 26) if variant == 0 else None
    # axe rack: a stump with two axes in it
    c.part(lambda d: d.rectangle([14, 132, 30, G - 1], fill=WOOD["b"]), [WOOD], 2, 1)
    for hx, ang in ((19, -110), (26, -70)):
        a = math.radians(ang)
        tip = (hx + math.cos(a) * 20, 132 + math.sin(a) * 20)
        c.part(lambda d, hx=hx, tip=tip: d.line([(hx, 134), tip], fill=WOOD["d"], width=3), [WOOD], 1, 1)
        bx, by = tip
        sg = -1 if ang < -90 else 1
        c.part(lambda d, bx=bx, by=by, sg=sg: d.polygon([(bx, by + 1), (bx + sg * 7, by - 3), (bx + sg * 8, by + 5),
                                                         (bx, by + 7)], fill=METAL["b"]), [METAL], 1, 1)
    return c.im


def horned_totem():
    """watchtower / totem: stone pillar with a carved bull head and a fire bowl (128x192)"""
    W, H = 128, 192
    G = 182
    c = Canvas(W, H)
    ImageDraw.Draw(c.im).ellipse([22, G - 8, W - 22, G + 6], fill=SHADOW)
    # stepped base
    stone_block(c, 30, G - 18, 98, G - 1, STONE_DARK, course=9, brick=12, seed=5)
    stone_block(c, 40, G - 30, 88, G - 17, STONE_DARK, course=7, brick=12, seed=6)
    # pillar
    stone_block(c, 46, 72, 82, G - 29, STONE, course=10, brick=12, seed=7)
    greek_key(c, 44, 84, 150, 8)
    # red cloth strips tied round the pillar
    for x, ln in ((50, 26), (60, 34), (72, 22)):
        c.part(lambda d, x=x, ln=ln: d.polygon([(x, 96), (x + 6, 96), (x + 5, 96 + ln), (x + 3, 96 + ln - 4),
                                                (x + 1, 96 + ln)], fill=KILT["b"]), [KILT], 1, 1)
    c.part(lambda d: d.rectangle([44, 92, 84, 97], fill=LEATHER["d"]))
    # carved bull head
    bull_horns(c, 64, 58, 44, 30, 9)

    def head(d):
        d.ellipse([44, 40, 84, 76], fill=STONE_DARK["b"])
        d.rounded_rectangle([50, 60, 78, 86], 8, fill=STONE_DARK["b"])
    c.part(head, [STONE_DARK], dark=3, light=2)
    t = c.top()
    t.rectangle([52, 54, 57, 57], fill=RED_EYE)
    t.rectangle([71, 54, 76, 57], fill=RED_EYE)
    t.line([(50, 51), (58, 53)], fill=OUT, width=2)
    t.line([(78, 51), (70, 53)], fill=OUT, width=2)
    t.ellipse([56, 76, 60, 80], fill=OUT)
    t.ellipse([68, 76, 72, 80], fill=OUT)
    t.ellipse([58, 80, 70, 92], outline=GOLD["b"], width=2)   # nose ring
    # fire bowl on top
    c.part(lambda d: d.chord([48, 28, 80, 44], 0, 180, fill=BRONZE["b"]), [BRONZE], 2, 1)
    c.part(lambda d: d.polygon([(51, 36), (55, 24), (60, 30), (64, 12), (69, 28), (73, 22), (77, 36)], fill=FLAME[2]))
    t = c.top()
    t.polygon([(55, 36), (60, 26), (64, 18), (68, 28), (73, 36)], fill=FLAME[1])
    t.polygon([(60, 36), (64, 26), (67, 36)], fill=FLAME[0])
    return c.im


# ───────────────────────── preview sheets ─────────────────────────

def font(size, bold=False):
    path = "/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf" % ("-Bold" if bold else "")
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.load_default(size)


def label(d, xy, text, size=14, bold=False, fill=(250, 250, 240, 255)):
    fnt = font(size, bold)
    x, y = xy
    d.text((x + 1, y + 1), text, fill=(20, 24, 36, 255), font=fnt)
    d.text((x, y), text, fill=fill, font=fnt)


def grass(w, h, seed=3):
    """the game's Tiny Swords iso grass tiles (ts_iso_ground.png row 0), laid out like MapGenerator"""
    atlas = Image.open(os.path.join(TILES, "ts_iso_ground.png")).convert("RGBA")
    tiles = [atlas.crop((i * 64, 0, i * 64 + 64, 34)) for i in range(8)]
    rng = random.Random(seed)
    img = Image.new("RGBA", (w, h), (120, 160, 70, 255))
    for row in range(-2, h // 16 + 3):
        for col in range(-1, w // 64 + 2):
            x = col * 64 + (32 if row % 2 else 0) - 32
            y = row * 16 - 17
            r = rng.random()
            idx = 0 if r < 0.55 else 5 if r < 0.85 else 6
            img.alpha_composite(tiles[idx], (x, y)) if 0 <= x + 64 and x < w + 64 else None
    return img


def props():
    import json
    atlas = Image.open(os.path.join(TILES, "ts_props.png")).convert("RGBA")
    with open(os.path.join(TILES, "ts_props.json")) as fh:
        regions = json.load(fh)
    return {k: atlas.crop((v["x"], v["y"], v["x"] + v["w"], v["y"] + v["h"])) for k, v in regions.items()}


def existing_frame(key, anim, i=0):
    sheet = Image.open(os.path.join(UNITS, key, anim + ".png")).convert("RGBA")
    return sheet.crop((i * FS, 0, i * FS + FS, FS))


def place_unit(img, fr, scale, x, y):
    """put a 192 px frame so its feet land on (x, y) at game scale"""
    z = scale
    im = fr.resize((max(1, round(FS * z)), max(1, round(FS * z))), Image.NEAREST)
    img.alpha_composite(im, (round(x - CX * z), round(y - FEET_Y * z)))


def place_building(img, im, scale, cx, ground):
    im2 = im.resize((round(im.width * scale), round(im.height * scale)), Image.NEAREST)
    img.alpha_composite(im2, (round(cx - im2.width / 2), round(ground - im2.height + 6 * scale)))


GAME_SCALE = {"warrior": 0.5, "charger": 0.5, "hurler": 0.5, "drummer": 0.5, "king": 0.64}
ORDER = ("warrior", "charger", "hurler", "drummer", "king")
GROUPS = ("idle", "walk", "attack", "attack2", "death")


def render_units(sheets, path):
    BG = (46, 52, 66, 255)
    crop_small = (22, 18, 176, 150)
    crop_big = (0, 0, 192, 150)
    head_h = 250
    rows = []
    for k in ORDER:
        cr = crop_big if k == "king" else crop_small
        n = sum(len(sheets[k].get(g, [])) for g in GROUPS)
        ngroups = sum(1 for g in GROUPS if g in sheets[k])
        rows.append((k, cr, n * (cr[2] - cr[0]) + ngroups * 14, cr[3] - cr[1]))
    W = 290 + max(r[2] for r in rows) + 20
    H = head_h + sum(r[3] + 46 for r in rows) + 20
    img = Image.new("RGBA", (W, H), BG)
    d = ImageDraw.Draw(img)
    label(d, (16, 12), "Issue #228 - MINOTAUR faction units (preview only, not in the game)", 26, True)
    label(d, (16, 48), "Top: in-game size on grass at zoom 1 next to a villager, the knight and goblins. Rows below: "
                       "every frame at native size (192 px frames, feet baseline, facing right).", 15)
    # line-up strip at game scale (2x so it is readable on a phone, nearest-neighbour)
    strip = grass(W - 32, 170)
    lineup = [("Villager", existing_frame("villager", "idle"), 0.5),
              ("Knight", existing_frame("knight", "idle"), 0.55),
              ("Goblin", existing_frame("goblin", "idle"), 0.5),
              ("Goblin Boss", existing_frame("goblin_boss", "idle"), 0.58)]
    lineup += [(CLASSES[k][0].replace("Minotaur ", "").replace(" (BOSS)", " (boss)"), sheets[k]["idle"][0],
                GAME_SCALE[k]) for k in ORDER]
    z = 2
    sd = ImageDraw.Draw(strip)
    for i, (name, fr, sc) in enumerate(lineup):
        x = 70 + i * 128
        place_unit(strip, fr, sc * z, x, 130)
        label(sd, (x - 40, 142), name, 13)
    label(sd, (8, 4), "in-game size x2", 13)
    img.alpha_composite(strip, (16, 76))

    y = head_h
    for k, cr, rw, rh in rows:
        title, role = CLASSES[k][0], CLASSES[k][1]
        d.rectangle([8, y - 6, W - 8, y + rh + 34], fill=(56, 64, 80, 255) if k != "king" else (78, 52, 52, 255))
        label(d, (18, y + 20), title, 17, True)
        label(d, (18, y + 44), role, 12)
        counts = ["%s %d" % (g, len(sheets[k][g])) for g in GROUPS if g in sheets[k]]
        label(d, (18, y + 62), "frames: " + ", ".join(counts[:3]), 11)
        label(d, (18, y + 78), "        " + ", ".join(counts[3:]), 11)
        x = 290
        for g in GROUPS:
            if g not in sheets[k]:
                continue
            label(d, (x + 4, y - 2), g, 13, True, fill=(255, 220, 140, 255))
            for fr in sheets[k][g]:
                cell = Image.new("RGBA", (cr[2] - cr[0], rh), (88, 138, 74, 255))
                cell.alpha_composite(fr.crop(cr))
                img.alpha_composite(cell, (x, y + 18))
                x += cr[2] - cr[0]
            x += 14
        y += rh + 46
    img.save(path)


def render_buildings(path):
    gate, tent, totem = labyrinth_gate(), war_tent(0), horned_totem()
    hall = Image.open(os.path.join(BUILDINGS, "enemy", "goblin_hall.png")).convert("RGBA")
    hut = Image.open(os.path.join(BUILDINGS, "enemy", "goblin_hut1.png")).convert("RGBA")
    castle = Image.open(os.path.join(BUILDINGS, "player", "castle.png")).convert("RGBA")
    W, H = 1500, 1020
    img = grass(W, H, seed=9)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 70], fill=(46, 52, 66, 235))
    label(d, (16, 10), "Issue #228 - MINOTAUR faction buildings (preview only)", 24, True)
    label(d, (16, 42), "Top: in-game size x1.5 (phone) next to the Town Center, Goblin Hall and a goblin hut. "
                       "Bottom: native pixels x2.", 15)
    PH = 1.5
    g = 330
    for im, sc, cx, name in ((castle, 0.62, 140, "Town Center"), (hall, 0.55, 380, "Goblin Hall"),
                             (hut, 0.42, 560, "Goblin hut"), (gate, 0.55, 800, "Labyrinth Gate (main base)"),
                             (tent, 0.42, 1040, "War Tent (barracks)"), (totem, 0.42, 1240, "Horned Totem (tower)")):
        place_building(img, im, sc * PH, cx, g)
        label(d, (cx - 70, g + 14), name, 14, True)
    y = 380
    x = 20
    for im, name in ((gate, "Labyrinth Gate 288x256"), (tent, "War Tent 128x160"), (totem, "Horned Totem 128x192")):
        big = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
        img.alpha_composite(big, (x, y + 40 + 512 - big.height))
        label(d, (x + 4, y + 10), name, 15, True)
        x += big.width + 40
    img.save(path)


def render_mock(sheets, path):
    W, H = 1280, 720
    scene = grass(W, H, seed=11)
    P = props()
    # some Tiny Swords trees/rocks around the edges
    for k, x, y, sc in (("tree2", 70, 250, 0.45), ("tree1", 1190, 660, 0.42), ("tree3", 160, 690, 0.4),
                        ("rock1", 560, 640, 0.6)):
        if k in P:
            im = P[k]
            im = im.resize((round(im.width * sc), round(im.height * sc)), Image.NEAREST)
            scene.alpha_composite(im, (round(x - im.width / 2), round(y - im.height)))
    # minotaur camp on the right
    place_building(scene, labyrinth_gate(), 0.55, 980, 300)
    place_building(scene, war_tent(0), 0.42, 760, 270)
    place_building(scene, horned_totem(), 0.42, 1160, 400)
    place_building(scene, war_tent(1), 0.42, 820, 450)
    units = []   # (feet_y, frame, scale, x)
    units.append((470, sheets["king"]["idle"][0], 0.58, 900))
    units.append((430, sheets["warrior"]["attack"][2], 0.5, 640))
    units.append((480, sheets["charger"]["walk"][1], 0.5, 700))
    units.append((400, sheets["hurler"]["attack"][1], 0.5, 760))
    units.append((520, sheets["drummer"]["idle"][2], 0.5, 820))
    units.append((540, sheets["warrior"]["idle"][3], 0.5, 960))
    # defenders on the left
    units.append((430, existing_frame("knight", "attack1", 2), 0.55, 590))
    units.append((480, existing_frame("villager", "run", 1), 0.5, 520))
    units.append((400, existing_frame("goblin", "run", 2), 0.5, 470))
    units.append((540, existing_frame("villager", "idle"), 0.5, 420))
    for fy, fr, sc, x in sorted(units, key=lambda u: u[0]):
        place_unit(scene, fr, sc, x, fy)

    zx, zy, zw, zh = 400, 300, 640, 300
    zoom = scene.crop((zx, zy, zx + zw, zy + zh)).resize((zw * 2, zh * 2), Image.NEAREST)
    top = 64
    img = Image.new("RGBA", (W, top + H + 50 + zh * 2), (46, 52, 66, 255))
    d = ImageDraw.Draw(img)
    label(d, (16, 8), "Issue #228 - MINOTAUR mock scene (preview only)", 24, True)
    label(d, (16, 38), "1280x720 game view at zoom 1 on the game's grass tiles: knight, villagers and a goblin "
                       "vs the minotaur camp.", 15)
    img.alpha_composite(scene, (0, top))
    d.rectangle([zx, top + zy, zx + zw, top + zy + zh], outline=(255, 230, 120, 255), width=2)
    label(d, (16, top + H + 14), "2x zoom of the yellow box", 18, True)
    img.alpha_composite(zoom, (0, top + H + 50))
    zd = ImageDraw.Draw(img)
    zt = top + H + 50
    for name, x, y in (("Knight", 590, 430), ("Villager", 520, 480), ("Goblin", 470, 400), ("Villager", 420, 540),
                       ("Warrior", 640, 430), ("Charger", 700, 480), ("Hurler", 760, 400), ("Drummer", 820, 520),
                       ("Minotaur King", 900, 470), ("Warrior", 960, 540)):
        if zx <= x <= zx + zw and zy <= y <= zy + zh:
            label(zd, ((x - zx) * 2 - 26, zt + (y - zy) * 2 + 8), name, 14, True)
    img.convert("RGB").save(path)


def build_all():
    return {k: Minotaur(k).anims() for k in ORDER}


def check_bounds(sheets):
    """warn when a frame touches the frame edge (art would be clipped in game)"""
    for k, anims in sheets.items():
        for g, frames in anims.items():
            for i, fr in enumerate(frames):
                a = np.array(fr)[..., 3] > 0
                if a[0].any() or a[-1].any() or a[:, 0].any() or a[:, -1].any():
                    print("WARN clipped:", k, g, i)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=DEFAULT_OUT, help="folder for the preview PNGs")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    sheets = build_all()
    check_bounds(sheets)
    render_units(sheets, os.path.join(args.out, "minotaurs_units.png"))
    render_buildings(os.path.join(args.out, "minotaurs_buildings.png"))
    render_mock(sheets, os.path.join(args.out, "minotaurs_mock.png"))
    print("wrote previews to", args.out)


if __name__ == "__main__":
    main()

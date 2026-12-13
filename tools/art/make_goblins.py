#!/usr/bin/env python3
"""Generate original pixel-art goblin sprite sheets (issue #88, D-025).

Draws every frame from simple shapes so the art can be regenerated and tweaked:
    python3 tools/art/make_goblins.py            # write sheets + manifest entries
    python3 tools/art/make_goblins.py --preview out.png   # also render a preview sheet

Style follows the Tiny Swords units already in the game: 192 px frames, feet at y=136,
1 px dark navy outline around every part, light from the upper left (light rim on the
upper-left edge, dark crescent on the lower-right).

Units: goblin (club), goblin_warrior (axe, crude armour), goblin_shaman (skull staff,
cast), goblin_boss (the goblin drawn about twice as big, with a gold crown and cape).
"""
import argparse
import json
import math
import os

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
UNITS = os.path.join(ROOT, "assets", "sprites", "units")

FS = 192          # frame size
FEET_Y = 136      # feet line inside the frame (same as knight)
CX = 96           # horizontal centre of the body

OUT = (22, 28, 46, 255)          # Tiny Swords outline navy
SHADOW = (22, 28, 46, 69)        # Tiny Swords ground shadow


def pal(light, base, dark):
    return {"l": light + (255,), "b": base + (255,), "d": dark + (255,)}


SKIN = pal((158, 206, 96), (112, 168, 68), (68, 118, 56))
SKIN_OLIVE = pal((150, 184, 88), (106, 146, 62), (66, 100, 52))
LEATHER = pal((178, 126, 84), (140, 94, 62), (98, 64, 48))
RAG = pal((172, 156, 124), (134, 118, 96), (96, 84, 74))
WOOD = pal((204, 154, 98), (154, 106, 66), (106, 72, 50))
METAL = pal((218, 226, 230), (152, 166, 178), (96, 106, 126))
GOLD = pal((255, 240, 128), (238, 186, 58), (182, 124, 40))
CAPE = pal((214, 72, 64), (168, 44, 52), (112, 30, 48))
ROBE = pal((150, 108, 150), (110, 74, 118), (76, 50, 90))
BONE = pal((246, 240, 214), (214, 204, 172), (160, 148, 124))
FEATHER = pal((236, 104, 84), (196, 64, 60), (140, 42, 48))

EYE = (250, 222, 90, 255)
TOOTH = (244, 238, 214, 255)
GEM = (214, 52, 60, 255)
GLOW = (150, 255, 176)
SMEAR = (232, 244, 222)


# ───────────────────────── low-level drawing helpers ─────────────────────────

def _shift(mask, dx, dy):
    """value of mask at (x+dx, y+dy); False outside the image"""
    h, w = mask.shape
    out = np.zeros_like(mask)
    ys, yd = (slice(dy, h), slice(0, h - dy)) if dy >= 0 else (slice(0, h + dy), slice(-dy, h))
    xs, xd = (slice(dx, w), slice(0, w - dx)) if dx >= 0 else (slice(0, w + dx), slice(-dx, w))
    out[yd, xd] = mask[ys, xs]
    return out


def shade(im, palettes, dark_px=2, light_px=1):
    """Upper-left light rim + lower-right dark crescent on pixels of each palette's base colour."""
    a = np.array(im)
    mask = a[..., 3] > 0
    dark_zone = np.zeros_like(mask)
    for k in range(1, dark_px + 1):
        dark_zone |= ~_shift(mask, k, k) | ~_shift(mask, 0, k + 1)
    light_zone = np.zeros_like(mask)
    for k in range(1, light_px + 1):
        light_zone |= ~_shift(mask, -k, -k) | ~_shift(mask, 0, -k)
    for p in palettes:
        base = np.all(a == np.array(p["b"], dtype=np.uint8), axis=-1)
        a[base & dark_zone] = p["d"]
        a[base & light_zone & ~dark_zone] = p["l"]
    return Image.fromarray(a)


def outline(im):
    a = np.array(im)
    mask = a[..., 3] > 0
    grown = np.zeros_like(mask)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            grown |= _shift(mask, dx, dy)
    a[grown & ~mask] = OUT
    return Image.fromarray(a)


class Frame:
    """One 192x192 frame. Geometry is given in body units around the feet and scaled by s."""

    def __init__(self, s):
        self.s = s
        self.im = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        self.layer = None
        self.d = None

    # coordinates
    def T(self, x, y):
        return (CX + x * self.s, FEET_Y + y * self.s)

    # part management: draw into a layer, then shade + outline + composite
    def begin(self):
        self.layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.layer)

    def end(self, palettes=(), do_outline=True):
        im = self.layer
        if palettes:
            dk = max(2, round(1.1 * self.s))
            lt = max(1, round(0.5 * self.s))
            im = shade(im, palettes, dk, lt)
        if do_outline:
            im = outline(im)
        self.im.alpha_composite(im)
        self.layer = None
        self.d = None

    # primitives (into the current layer)
    def ellipse(self, cx, cy, rx, ry, col):
        x0, y0 = self.T(cx - rx, cy - ry)
        x1, y1 = self.T(cx + rx, cy + ry)
        self.d.ellipse([round(x0), round(y0), round(x1) - 1, round(y1) - 1], fill=col)

    def poly(self, pts, col):
        self.d.polygon([tuple(round(v) for v in self.T(*p)) for p in pts], fill=col)

    def rect(self, x0, y0, x1, y1, col):
        a = self.T(x0, y0)
        b = self.T(x1, y1)
        self.d.rectangle([round(a[0]), round(a[1]), round(b[0]) - 1, round(b[1]) - 1], fill=col)

    def line(self, pts, col, w):
        width = max(1, round(w * self.s))
        P = [tuple(round(v) for v in self.T(*p)) for p in pts]
        self.d.line(P, fill=col, width=width)
        r = width / 2.0
        for x, y in (P[0], P[-1]):
            self.d.ellipse([x - r, y - r, x + r - 1, y + r - 1], fill=col)

    def pixel(self, x, y, col, size=1.0):
        """a small square detail (eye pupil, nail) that grows a little with s"""
        n = max(1, round(size * self.s * 0.75))
        px, py = self.T(x, y)
        self.d.rectangle([round(px), round(py), round(px) + n - 1, round(py) + n - 1], fill=col)

    def shadow(self, rx):
        d = ImageDraw.Draw(self.im)
        x0, y0 = self.T(-rx, -3.2)
        x1, y1 = self.T(rx, 3.2)
        d.ellipse([round(x0), round(y0), round(x1), round(y1)], fill=SHADOW)


def along(hand, ang_deg, u, v):
    """point at distance u along a weapon pointing ang_deg from hand, v to its side"""
    a = math.radians(ang_deg)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    return (hand[0] + dx * u + nx * v, hand[1] + dy * u + ny * v)


# ───────────────────────── the goblin body ─────────────────────────

class Pose:
    def __init__(self, **kw):
        self.bob = 0.0          # body up/down
        self.lean = 0.0         # head/torso forward shift
        self.legs = (0.0, 0.0, 0.0, 0.0)   # back dx, back lift, front dx, front lift
        self.hand = (10.0, -12.0)          # front hand position (body units)
        self.wang = -65.0                  # weapon angle (deg, 0 = right, -90 = up)
        self.back_hand = (-10.0, -9.0)
        self.ear = 0.0          # ear flick
        self.smear = None       # (from_ang, to_ang) swing trail
        self.glow = 0.0         # shaman staff glow 0..1
        self.mouth_open = False
        self.__dict__.update(kw)


class Goblin:
    """kind: goblin | warrior | shaman | boss"""

    def __init__(self, kind):
        self.kind = kind
        self.s = {"goblin": 1.45, "warrior": 1.6, "shaman": 1.5, "boss": 2.5}[kind]
        self.skin = SKIN_OLIVE if kind == "warrior" else SKIN

    # weapon geometry in body units ------------------------------------------------
    def draw_weapon(self, f, p):
        h, a = p.hand, p.wang
        if self.kind in ("goblin", "boss"):
            L = 17 if self.kind == "goblin" else 19
            f.begin()
            pts = [along(h, a, -3, -1.2), along(h, a, 6, -1.4), along(h, a, L - 5, -3.2),
                   along(h, a, L, -2.6), along(h, a, L + 1, 0), along(h, a, L, 2.6),
                   along(h, a, L - 5, 3.2), along(h, a, 6, 1.4), along(h, a, -3, 1.2)]
            f.poly(pts, WOOD["b"])
            if self.kind == "boss":    # iron studs on the king's club
                for u, v in ((L - 4, -3.4), (L - 1, 2.8), (L - 7, 2.6), (L + 1.2, -0.5)):
                    f.ellipse(*along(h, a, u, v), 0.9, 0.9, METAL["b"])
            f.end([WOOD, METAL])
            f.begin()   # nails / knots drawn on top without outline
            f.d = ImageDraw.Draw(f.im)
            f.pixel(*along(h, a, L - 3, 0.6), OUT)
            f.pixel(*along(h, a, L - 7, -1.2), WOOD["d"])
            f.layer = None
        elif self.kind == "warrior":
            L = 19
            f.begin()
            f.poly([along(h, a, -3, -1.1), along(h, a, L, -1.3), along(h, a, L, 1.3), along(h, a, -3, 1.1)],
                   WOOD["b"])
            f.end([WOOD])
            f.begin()
            blade = [along(h, a, L - 7, 0.5), along(h, a, L - 10, 6.5), along(h, a, L - 6, 9.5),
                     along(h, a, L + 1, 9.0), along(h, a, L + 0.5, 0.5)]
            f.poly(blade, METAL["b"])
            back = [along(h, a, L - 6, -0.5), along(h, a, L - 4, -4.0), along(h, a, L - 1.5, -0.5)]
            f.poly(back, METAL["b"])
            f.end([METAL])
            f.begin()   # leather binding
            f.line([along(h, a, L - 7.5, -1.6), along(h, a, L - 7.5, 1.6)], LEATHER["d"], 1.0)
            f.end(do_outline=False)
        elif self.kind == "shaman":
            # vertical staff with a skull on top; held near the middle
            top = (h[0] + 3.0, h[1] - 22)
            bot = (h[0] - 1.0, h[1] + 11)
            f.begin()
            f.line([bot, top], WOOD["b"], 2.2)
            f.end([WOOD])
            f.begin()   # feathers hanging from the staff head
            f.poly([(top[0] - 1, top[1] + 2), (top[0] - 6, top[1] + 9), (top[0] - 3, top[1] + 9.5)], FEATHER["b"])
            f.end([FEATHER])
            f.begin()
            f.ellipse(top[0], top[1] - 2.5, 4.2, 3.8, BONE["b"])
            f.rect(top[0] - 2.2, top[1] - 0.5, top[0] + 2.6, top[1] + 2.2, BONE["b"])
            f.end([BONE])
            f.d = ImageDraw.Draw(f.im)
            f.pixel(top[0] - 2.2, top[1] - 3.2, OUT, 1.6)
            f.pixel(top[0] + 0.8, top[1] - 3.2, OUT, 1.6)
            f.pixel(top[0] - 0.3, top[1] + 0.6, OUT, 1.0)
            if p.glow > 0:
                self.draw_glow(f, (top[0], top[1] - 2.5), p.glow)

    def draw_glow(self, f, c, g):
        layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        cx, cy = f.T(*c)
        for r, al in ((7.5, 60), (5.5, 110), (3.5, 170)):
            rr = r * f.s * (0.6 + 0.6 * g)
            d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=GLOW + (int(al * min(1.0, g + 0.2)),))
        # sparkles
        for i in range(4):
            ang = i * math.pi / 2 + g * 1.3
            rr = (6 + 6 * g) * f.s
            sx, sy = cx + math.cos(ang) * rr, cy + math.sin(ang) * rr
            n = max(1, round(f.s))
            d.rectangle([sx - n, sy, sx + n, sy], fill=(236, 255, 236, 230))
            d.rectangle([sx, sy - n, sx, sy + n], fill=(236, 255, 236, 230))
        f.im.alpha_composite(layer)

    def draw_smear(self, f, p):
        a0, a1 = max(p.smear[0], -45), p.smear[1]
        L = 20 if self.kind != "boss" else 22
        layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        steps = 10
        outer = [f.T(*along(p.hand, a0 + (a1 - a0) * i / steps, L + 2, 0)) for i in range(steps + 1)]
        inner = [f.T(*along(p.hand, a0 + (a1 - a0) * i / steps, L - 5 + 4 * i / steps, 0)) for i in range(steps, -1, -1)]
        d.polygon([tuple(map(round, q)) for q in outer + inner], fill=SMEAR + (190,))
        f.im.alpha_composite(layer)

    # body ----------------------------------------------------------------------------
    def frame(self, p):
        f = Frame(self.s)
        sk = self.skin
        b, ln = p.bob, p.lean
        f.shadow(13 if self.kind != "boss" else 14)

        if self.kind == "boss":     # royal cape behind everything
            f.begin()
            f.poly([(-5 + ln, -22 + b), (6 + ln, -22 + b), (4, -6 + b), (-12, -2), (-14, -6 + b)], CAPE["b"])
            f.end([CAPE])

        behind = self.kind != "shaman" and p.wang < -90
        if behind:   # wind-up: weapon and arm go behind the head
            self.draw_front_arm(f, p, b, ln)
        # back arm
        f.begin()
        f.line([(-6 + ln, -16 + b), p.back_hand], sk["d"], 3.2)
        f.end()
        # legs
        for i, x in ((0, -3.5), (2, 3.0)):
            dx, lift = p.legs[i], p.legs[i + 1]
            f.begin()
            f.rect(x - 1.8 + dx, -9 + b * 0.5, x + 1.8 + dx, -1 - lift, sk["b"] if i else sk["d"])
            f.ellipse(x + 0.8 + dx, -1.6 - lift, 3.0, 1.8, LEATHER["d"])
            f.end([sk])

        # torso
        f.begin()
        if self.kind == "shaman":   # long robe down to the ankles
            f.poly([(-9 + ln, -22 + b), (8 + ln, -22 + b), (11, -3), (6, -1.5), (2, -3), (-3, -1.5), (-8, -3),
                    (-12, -3)], ROBE["b"])
        f.ellipse(ln, -15 + b, 11, 9.5, LEATHER["b"] if self.kind != "shaman" else ROBE["b"])
        if self.kind != "shaman":   # ragged loincloth
            f.poly([(-9, -11 + b), (9, -11 + b), (8, -5), (5, -7), (2, -4), (-1, -7), (-4, -4.5), (-7, -7)],
                   RAG["b"])
        f.end([LEATHER, RAG, ROBE])
        f.begin()   # belt / sash
        f.rect(-10 + ln * 0.5, -12.5 + b, 10 + ln * 0.5, -10.5 + b, LEATHER["d"] if self.kind != "shaman" else RAG["d"])
        f.end(do_outline=False)
        if self.kind == "warrior":  # scrap-metal chest plate
            f.begin()
            f.poly([(-4 + ln, -21 + b), (7 + ln, -21 + b), (9 + ln, -14 + b), (-2 + ln, -13 + b)], METAL["b"])
            f.end([METAL])
            f.d = ImageDraw.Draw(f.im)
            f.pixel(-1 + ln, -19 + b, OUT)
            f.pixel(5 + ln, -16 + b, OUT)
        if self.kind == "shaman":   # bone necklace
            f.begin()
            for i, x in enumerate((-3, 0, 3, 6)):
                f.ellipse(x + ln, -20 + b + (1 if i in (1, 2) else 0), 1.1, 1.4, BONE["b"])
            f.end([BONE])

        # head: ears behind, then the head, then the face
        hx, hy = 4 + ln, -31 + b
        fl = p.ear
        f.begin()
        f.poly([(hx - 8, hy - 3), (hx - 25, hy - 9 - fl), (hx - 21, hy - 6 - fl), (hx - 7, hy + 3)], sk["b"])
        f.poly([(hx + 4, hy - 8), (hx + 17, hy - 17 + fl), (hx + 14, hy - 12 + fl), (hx + 9, hy - 3)], sk["b"])
        f.end([sk])
        f.begin()   # inner ear
        f.poly([(hx - 9, hy - 2), (hx - 20, hy - 7 - fl), (hx - 9, hy + 1)], sk["d"])
        f.end(do_outline=False)

        f.begin()
        f.ellipse(hx, hy, 12, 10, sk["b"])
        f.end([sk])

        if self.kind == "shaman":   # feather headband
            f.begin()
            f.poly([(hx - 4, hy - 8), (hx - 9, hy - 21), (hx - 5, hy - 20), (hx - 1, hy - 9)], FEATHER["b"])
            f.poly([(hx - 1, hy - 9), (hx + 1, hy - 23), (hx + 4, hy - 21), (hx + 2, hy - 9)], BONE["b"])
            f.end([FEATHER, BONE])
            f.begin()
            f.poly([(hx - 10, hy - 6), (hx - 7, hy - 8.5), (hx + 7, hy - 8.5), (hx + 10, hy - 6), (hx + 9, hy - 4.5),
                    (hx - 9, hy - 4.5)], RAG["b"])
            f.end([RAG])
        if self.kind == "boss":     # gold crown
            f.begin()
            f.poly([(hx - 7, hy - 7), (hx - 8, hy - 16), (hx - 4.5, hy - 12), (hx - 1, hy - 18),
                    (hx + 2.5, hy - 12), (hx + 6, hy - 16), (hx + 7, hy - 7)], GOLD["b"])
            f.end([GOLD])
            f.d = ImageDraw.Draw(f.im)
            f.ellipse(hx - 1, hy - 9.5, 1.4, 1.4, GEM)
            f.pixel(hx - 5.5, hy - 9.5, GEM)
            f.pixel(hx + 3.5, hy - 9.5, GEM)

        # face
        f.d = ImageDraw.Draw(f.im)
        f.line([(hx + 1, hy - 4.5), (hx + 6, hy - 2.5)], OUT, 1.0)          # angry brow
        f.line([(hx + 8, hy - 3.5), (hx + 11, hy - 4.5)], OUT, 1.0)
        f.ellipse(hx + 4, hy, 1.9, 1.7, EYE)
        f.ellipse(hx + 9.5, hy - 0.5, 1.6, 1.6, EYE)
        f.pixel(hx + 4.6, hy - 0.6, OUT, 1.3)
        f.pixel(hx + 9.8, hy - 1.0, OUT, 1.3)
        if p.mouth_open:
            f.ellipse(hx + 7, hy + 6, 3.2, 1.8, OUT)
        else:
            f.line([(hx + 3, hy + 6), (hx + 10, hy + 5.5)], OUT, 0.8)
        f.poly([(hx + 4, hy + 6), (hx + 5.5, hy + 6), (hx + 4.8, hy + 8)], TOOTH)   # fang
        f.poly([(hx + 8.5, hy + 5.8), (hx + 9.8, hy + 5.6), (hx + 9.3, hy + 7.5)], TOOTH)
        f.begin()   # big pointy nose
        f.poly([(hx + 9, hy + 0.5), (hx + 17, hy + 3.5), (hx + 9.5, hy + 4.5)], sk["b"])
        f.end([sk])

        if not behind:
            self.draw_front_arm(f, p, b, ln)
        return f.im

    def draw_front_arm(self, f, p, b, ln):
        sk = self.skin
        sh = (5 + ln, -18 + b)
        if p.smear and self.kind != "shaman":
            self.draw_smear(f, p)
        self.draw_weapon(f, p)
        f.begin()
        f.line([sh, p.hand], sk["b"], 3.4)
        f.ellipse(p.hand[0], p.hand[1], 2.4, 2.4, sk["b"])
        f.end([sk])
        if self.kind == "warrior":  # spiked pauldron over the front shoulder
            f.begin()
            f.poly([(sh[0] - 3, sh[1] - 1), (sh[0] - 1, sh[1] - 7), (sh[0] + 1, sh[1] - 3), (sh[0] + 4, sh[1] - 6),
                    (sh[0] + 4.5, sh[1] - 1)], METAL["b"])
            f.ellipse(sh[0] + 0.5, sh[1], 4.5, 3.2, LEATHER["b"])
            f.end([METAL, LEATHER])

    # animations ---------------------------------------------------------------------
    def anims(self):
        A = {}
        idle_bob = [0, 0, -0.5, -1, -1, -0.5, 0, 0]
        A["idle"] = [self.frame(Pose(bob=idle_bob[i], ear=(1.5 if i in (5, 6) else 0),
                                     hand=(12 if self.kind == "shaman" else 10, -11 + idle_bob[i]), back_hand=(-10, -9 + idle_bob[i]),
                                     wang=(-80 if self.kind == "shaman" else -35),
                                     glow=(0.35 + 0.15 * math.sin(i / 8 * 2 * math.pi)) if self.kind == "shaman" else 0))
                     for i in range(8)]
        run = []
        for i in range(6):
            t = i / 6 * 2 * math.pi
            bob = -abs(math.sin(t)) * 1.5
            legs = (-3 * math.sin(t), max(0, -math.cos(t)) * 2.5, 3 * math.sin(t), max(0, math.cos(t)) * 2.5)
            run.append(self.frame(Pose(bob=bob, lean=1.5, legs=legs,
                                       hand=(11 + math.sin(t) * 1.5, -13 + bob),
                                       back_hand=(-9 - math.sin(t) * 2, -10 + bob),
                                       wang=-30 if self.kind != "shaman" else -80, ear=-1 if i % 3 == 0 else 0.5,
                                       glow=0.3 if self.kind == "shaman" else 0)))
        A["run"] = run
        if self.kind == "shaman":
            cast = []
            seq = [  # (hand, glow, lean, mouth)
                ((12, -11), 0.4, 0, False), ((12, -16), 0.6, -1, False), ((13, -20), 0.85, -1.5, True),
                ((16, -18), 1.0, 1.5, True), ((16, -15), 0.8, 2, True), ((13, -12), 0.5, 0.5, False)]
            for hand, g, ln, m in seq:
                cast.append(self.frame(Pose(hand=hand, glow=g, lean=ln, mouth_open=m, ear=1 if g > 0.8 else 0)))
            A["attack1"] = cast
        else:
            # overhead smash
            seq1 = [((4, -24), -130, -1, None, False), ((7, -26), -95, -1.5, None, True),
                    ((14, -15), 5, 2, (-95, 5), True), ((13, -10), 40, 2, (-40, 40), False)]
            A["attack1"] = [self.frame(Pose(hand=h, wang=w, lean=ln, smear=sm, mouth_open=m,
                                            legs=(-1, 0, 1.5, 0)))
                            for h, w, ln, sm, m in seq1]
            # sideways sweep
            seq2 = [((-6, -15), -165, -1, None, False), ((-2, -17), -140, 0, None, True),
                    ((15, -13), -10, 2, (-60, -10), True), ((13, -11), 25, 1.5, (-40, 25), False)]
            A["attack2"] = [self.frame(Pose(hand=h, wang=w, lean=ln, smear=sm, mouth_open=m,
                                            legs=(-1, 0, 1.5, 0)))
                            for h, w, ln, sm, m in seq2]
        return A


# ───────────────────────── output ─────────────────────────

ANIM_META = {"idle": (8, True), "run": (10, True), "attack1": (12, False), "attack2": (12, False)}
# New folders: the old goblin_warrior / goblin_archer folders (tinted Tiny Swords knight/archer
# stand-ins) are left untouched and are no longer referenced by the game.
KINDS = {"goblin": "goblin", "warrior": "goblin_axe_warrior", "shaman": "goblin_shaman", "boss": "goblin_boss"}


def build_all():
    sheets = {}
    for kind in ("goblin", "warrior", "shaman", "boss"):
        sheets[kind] = Goblin(kind).anims()
    return sheets


def write_sheets(sheets, names):
    manifest_path = os.path.join(UNITS, "manifest.json")
    with open(manifest_path) as fh:
        manifest = json.load(fh)
    for kind, anims in sheets.items():
        key = names[kind]
        d = os.path.join(UNITS, key)
        os.makedirs(d, exist_ok=True)
        entry = {"anims": {}, "feet_y": FEET_Y, "center_x": CX}
        for name, frames in anims.items():
            sheet = Image.new("RGBA", (FS * len(frames), FS), (0, 0, 0, 0))
            for i, fr in enumerate(frames):
                sheet.alpha_composite(fr, (i * FS, 0))
            sheet.save(os.path.join(d, name + ".png"))
            fps, loop = ANIM_META[name]
            entry["anims"][name] = {"file": name + ".png", "frames": len(frames), "frame_size": FS,
                                    "fps": fps, "loop": loop}
        manifest[key] = entry
    with open(manifest_path, "w") as fh:
        json.dump(manifest, fh, indent=1)
        fh.write("\n")


# ───────────────────────── preview ─────────────────────────

PHONE = 1.5   # 1280x720 canvas stretched to a ~1080p-tall phone screen
GAME_SCALE = {"knight": 0.55, "villager": 0.5, "goblin": 0.5, "warrior": 0.5, "shaman": 0.5, "boss": 0.58}


def _grass(w, h):
    rng = np.random.default_rng(7)
    a = np.zeros((h, w, 4), dtype=np.uint8)
    a[...] = (92, 148, 76, 255)
    noise = rng.random((h // 3 + 1, w // 3 + 1))
    big = np.kron(noise, np.ones((3, 3)))[:h, :w]
    a[big > 0.82] = (104, 160, 84, 255)
    a[big < 0.10] = (82, 134, 70, 255)
    return Image.fromarray(a)


def _frame_of(key, anim, i):
    sheet = Image.open(os.path.join(UNITS, key, anim + ".png")).convert("RGBA")
    return sheet.crop((i * FS, 0, i * FS + FS, FS))


def _label(d, xy, text, fill=(250, 250, 240, 255)):
    x, y = xy
    d.text((x + 1, y + 1), text, fill=(20, 24, 36, 255))
    d.text((x, y), text, fill=fill)


def render_preview(sheets, path):
    cells = [("Knight (champion)", "knight", None, "idle", 0, GAME_SCALE["knight"]),
             ("Villager", "villager", None, "idle", 0, GAME_SCALE["villager"]),
             ("Goblin", None, "goblin", "idle", 0, GAME_SCALE["goblin"]),
             ("Goblin Warrior", None, "warrior", "idle", 0, GAME_SCALE["warrior"]),
             ("Goblin Shaman", None, "shaman", "idle", 0, GAME_SCALE["shaman"]),
             ("Goblin Boss", None, "boss", "idle", 0, GAME_SCALE["boss"])]

    def get(key, kind, anim, i):
        return sheets[kind][anim][i] if kind else _frame_of(key, anim, i)

    # panel 1: line-up at in-game size on a phone (nearest-neighbour, like the game)
    col_w = 150
    W = col_w * len(cells) + 40
    p1h = 230
    # panel 2: close-up 2x of every animation for the goblins
    rows = [k for k in ("goblin", "warrior", "shaman", "boss")]
    cz = 1.0   # close-up crop scale
    crop = (30, 6, 166, 146)   # region of the frame that holds the unit
    cw, ch = crop[2] - crop[0], crop[3] - crop[1]
    strip_frames = 8 + 6 + 4 + 4
    p2w = 140 + strip_frames * cw
    W = max(W, p2w + 20)
    p2h = len(rows) * (ch + 22) + 30
    img = _grass(W, p1h + p2h + 40)
    d = ImageDraw.Draw(img)
    _label(d, (12, 8), "Issue #88 goblin art preview - top: in-game size on the phone (zoom 1); "
                       "bottom: every animation frame at native size")
    for n, (title, key, kind, anim, i, sc) in enumerate(cells):
        fr = get(key, kind, anim, i)
        z = sc * PHONE
        fr = fr.resize((round(FS * z), round(FS * z)), Image.NEAREST)
        cx = 20 + n * col_w + col_w // 2
        img.alpha_composite(fr, (round(cx - CX * z), round(190 - FEET_Y * z)))
        _label(d, (cx - 50, 205), title)
    # mixed scene: a goblin attacking a knight, the boss behind
    y0 = p1h + 30
    _label(d, (12, y0 - 18), "All animations (idle 8 / run 6 / attack1 / attack2), native 192 px frames, cropped")
    for r, kind in enumerate(rows):
        x = 130
        y = y0 + r * (ch + 22)
        _label(d, (12, y + ch // 2), {"goblin": "Goblin", "warrior": "Warrior", "shaman": "Shaman",
                                      "boss": "Boss"}[kind])
        for anim in ("idle", "run", "attack1", "attack2"):
            for fr in sheets[kind].get(anim, []):
                img.alpha_composite(fr.crop(crop), (x, y))
                x += cw
            x += 6
    img.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", help="write a preview sheet PNG to this path")
    ap.add_argument("--no-write", action="store_true", help="do not write sheets/manifest into assets/")
    args = ap.parse_args()
    sheets = build_all()
    if not args.no_write:
        write_sheets(sheets, KINDS)
    if args.preview:
        render_preview(sheets, args.preview)
        print("preview:", args.preview)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""DRAGONS faction art previews (issue #228). Previews only: nothing here is wired into the game.

    python3 tools/art/make_dragons.py              # write the three preview sheets to docs/previews/dragons-228/
    python3 tools/art/make_dragons.py --out DIR    # write them somewhere else

Every frame is drawn from simple shapes, in the style of tools/art/make_goblins.py and make_goblin_hall.py:
1 px dark navy outline around every part, light from the upper left (light rim upper-left, dark crescent
lower-right), feet on a fixed baseline, units facing right.

Units (192 px frames, feet at y=136, like the goblins and Tiny Swords units):
    kobold   Kobold Spearman   small rust-scaled lizard soldier, bronze spear + round shield (melee)
    wyrm     Wyrmling          small amber dragon that flies and dives to bite (fast flyer)
    drake    Fire Drake        wingless-looking slate drake with a lava belly that breathes fire (ranged)
    priest   Flamecaller       dragonkin cultist in a crimson hood, ember staff, casts fireballs (caster)
Boss (448 px frames, feet at y=376, centre x=196):
    elder    Elder Dragon      huge crimson dragon, black horns, gold crown, gold spines and ruby collar

Animations per unit: idle 8, run (walk / fly) 6, attack 4-6 (fire breath for the drake and the boss), death 6.
Flying units hover above a ground shadow that shrinks with height.

Buildings (front view like the Goblin Hall): Dragon Lair 320x272 (volcano cave mouth, bone arch, horned skull,
gold hoard), Egg Clutch 144x150, Fire Shrine 128x232 (obsidian obelisk with a brazier).
"""
import argparse
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw

from make_goblins import (OUT, SHADOW, pal, shade, outline, along, GOLD, METAL, BONE, WOOD, LEATHER, CAPE, TOOTH,
                          GEM, _label, FS, CX, FEET_Y)
from make_goblin_hall import Canvas, curve, torch, goblin_hall, goblin_hut

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
UNITS = os.path.join(ROOT, "assets", "sprites", "units")
BUILDINGS = os.path.join(ROOT, "assets", "sprites", "buildings")
OUTDIR = os.path.join(ROOT, "docs", "previews", "dragons-228")

# ───────────────────────── palettes ─────────────────────────
KOB = pal((240, 140, 84), (208, 96, 58), (150, 60, 48))          # kobold rust
CREAM = pal((252, 232, 176), (230, 198, 136), (178, 144, 98))    # bellies / jaws
AMBER = pal((255, 200, 100), (236, 146, 58), (176, 90, 46))      # wyrmling
WYRM_MEM = pal((246, 150, 110), (214, 102, 84), (156, 62, 64))
SLATE = pal((126, 116, 138), (88, 80, 100), (56, 50, 68))       # fire drake
LAVA_BELLY = pal((255, 206, 106), (244, 150, 60), (188, 90, 46))
DRAKE_MEM = pal((214, 96, 70), (170, 62, 56), (116, 40, 48))
CRIMSON = pal((216, 72, 76), (164, 40, 56), (106, 26, 48))       # elder dragon
ELDER_BELLY = pal((252, 216, 142), (224, 170, 96), (166, 114, 66))
ELDER_MEM = pal((178, 80, 106), (132, 50, 82), (86, 32, 64))
HORN_BLACK = pal((112, 104, 128), (62, 56, 76), (34, 30, 46))
OBS = pal((116, 106, 144), (64, 58, 88), (36, 32, 52))           # obsidian
PSKIN = pal((216, 98, 92), (172, 62, 66), (116, 40, 54))         # priest scales
ROBE_DK = pal((98, 84, 112), (64, 54, 80), (42, 36, 56))
BRONZE = pal((252, 206, 122), (212, 150, 72), (150, 98, 52))
VOLC = pal((128, 112, 118), (92, 78, 88), (60, 50, 62))          # volcanic rock
VOLC2 = pal((150, 132, 132), (112, 96, 102), (74, 62, 72))
CHAR = pal((120, 92, 74), (82, 60, 52), (52, 38, 38))            # charred sticks
EGG_RED = pal((240, 110, 96), (198, 62, 70), (136, 38, 54))
EGG_GOLD = pal((255, 232, 140), (236, 188, 80), (176, 124, 52))

EYE_D = (255, 214, 64, 255)
MOUTH = (110, 26, 40, 255)
CAVE = (34, 22, 30, 255)
LAVA = [(255, 240, 150, 255), (252, 168, 56, 255), (222, 84, 40, 255), (150, 36, 36, 255)]
FIRE_LAYERS = [((156, 40, 38, 230), 1.0, 1.0), ((230, 96, 44, 240), 0.8, 0.97),
               ((250, 168, 58, 245), 0.58, 0.88), ((255, 238, 150, 250), 0.3, 0.66)]


def dk(p, k=0.74):
    return pal(*[tuple(int(v * k) for v in p[n][:3]) for n in ("l", "b", "d")])


def rot(p, c, deg):
    a = math.radians(deg)
    x, y = p[0] - c[0], p[1] - c[1]
    return (c[0] + x * math.cos(a) - y * math.sin(a), c[1] + x * math.sin(a) + y * math.cos(a))


def lerp(a, b, t):
    if isinstance(a, tuple):
        return tuple(lerp(x, y, t) for x, y in zip(a, b))
    return a + (b - a) * t


# ───────────────────────── frame with a configurable size ─────────────────────────

class Fr:
    """One frame; geometry in body units around the feet, scaled by s (same idea as make_goblins.Frame)."""

    def __init__(self, s, size=FS, cx=CX, feet=FEET_Y):
        self.s, self.size, self.cx, self.feet = s, size, cx, feet
        self.im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        self.layer = self.d = None

    def T(self, x, y):
        return (self.cx + x * self.s, self.feet + y * self.s)

    def begin(self):
        self.layer = Image.new("RGBA", (self.size, self.size), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.layer)

    def end(self, palettes=(), do_outline=True):
        im = self.layer
        if palettes:
            im = shade(im, palettes, max(2, round(1.1 * self.s)), max(1, round(0.5 * self.s)))
        if do_outline:
            im = outline(im)
        self.im.alpha_composite(im)
        self.layer = self.d = None

    def top(self):
        self.layer = None
        self.d = ImageDraw.Draw(self.im)

    def ellipse(self, cx, cy, rx, ry, col):
        x0, y0 = self.T(cx - rx, cy - ry)
        x1, y1 = self.T(cx + rx, cy + ry)
        self.d.ellipse([round(x0), round(y0), max(round(x0), round(x1) - 1), max(round(y0), round(y1) - 1)], fill=col)

    def poly(self, pts, col):
        self.d.polygon([tuple(round(v) for v in self.T(*p)) for p in pts], fill=col)

    def rect(self, x0, y0, x1, y1, col):
        a, b = self.T(x0, y0), self.T(x1, y1)
        self.d.rectangle([round(a[0]), round(a[1]), max(round(a[0]), round(b[0]) - 1), max(round(a[1]), round(b[1]) - 1)],
                         fill=col)

    def line(self, pts, col, w):
        width = max(1, round(w * self.s))
        P = [tuple(round(v) for v in self.T(*p)) for p in pts]
        self.d.line(P, fill=col, width=width)
        r = width / 2.0
        if width > 2:
            for x, y in (P[0], P[-1]):
                self.d.ellipse([x - r, y - r, x + r - 1, y + r - 1], fill=col)

    def pixel(self, x, y, col, size=1.0):
        n = max(1, round(size * self.s * 0.75))
        px, py = self.T(x, y)
        self.d.rectangle([round(px), round(py), round(px) + n - 1, round(py) + n - 1], fill=col)

    def shadow(self, rx, alpha=1.0, ry=3.2):
        d = ImageDraw.Draw(self.im)
        x0, y0 = self.T(-rx, -ry)
        x1, y1 = self.T(rx, ry)
        d.ellipse([round(x0), round(y0), round(x1), round(y1)], fill=SHADOW[:3] + (int(SHADOW[3] * alpha),))


# ───────────────────────── effects ─────────────────────────

def fire(f, M, ang, L, w0, w1, t=0):
    """fire breath cone from mouth M along ang (deg), length L units; no outline, like the shaman glow"""
    if L <= 0.5:
        return
    f.begin()
    for col, wf, lf in FIRE_LAYERS:
        top, bot = [], []
        n = 10
        for i in range(n + 1):
            u = L * lf * i / n
            hw = (w0 + (w1 - w0) * i / n) * wf
            wob = (0.28 if (i + t) % 2 else -0.12) * hw
            top.append(along(M, ang, u, -hw - wob))
            bot.append(along(M, ang, u, hw + wob * 0.8))
        tip = along(M, ang, L * lf + w1 * wf * 0.7, 0)
        f.poly(top + [tip] + bot[::-1], col)
    f.end(do_outline=False)
    rng = random.Random(int(L * 10) + t)
    f.top()
    for _ in range(6):
        u = L * (0.6 + rng.random() * 0.55)
        v = (rng.random() - 0.5) * 2.2 * w1
        f.pixel(*along(M, ang, u, v), LAVA[rng.randrange(3)], 1.1)


def glow(f, c, r, g, cols=((236, 96, 44), (250, 168, 58), (255, 238, 150))):
    """ember orb / fireball with a soft halo"""
    layer = Image.new("RGBA", f.im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = f.T(*c)
    for rr, al in ((2.4, 50), (1.7, 90)):
        R = r * rr * f.s * (0.6 + 0.5 * g)
        d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=(250, 150, 60, int(al * min(1, g + 0.3))))
    for k, col in enumerate(cols):
        R = r * f.s * (1 - k * 0.3)
        d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=col + (255,))
    for i in range(4):
        a = i * math.pi / 2 + g * 1.1
        R = (r * 2.2 + 2.5 * g) * f.s
        sx, sy = cx + math.cos(a) * R, cy + math.sin(a) * R
        n = max(1, round(f.s * 0.8))
        d.rectangle([sx - n, sy, sx + n, sy], fill=(255, 226, 130, 230))
        d.rectangle([sx, sy - n, sx, sy + n], fill=(255, 226, 130, 230))
    f.im.alpha_composite(layer)


def puff(f, c, r, a=150):
    layer = Image.new("RGBA", f.im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = f.T(*c)
    R = r * f.s
    d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=(120, 112, 124, a))
    d.ellipse([cx - R * 0.8, cy - R * 0.9, cx + R * 0.4, cy + R * 0.2], fill=(176, 170, 180, a))
    f.im.alpha_composite(layer)


# ───────────────────────── dragon head (profile, facing right) ─────────────────────────

def head(f, H, k, P, belly, horn, jaw=0.0, eye="open", crown=False, hood=None, horn_s=1.0, frill=None):
    """returns (mouth point, mouth angle in degrees)"""
    hx, hy = H
    hs = k * horn_s

    def horns():
        f.begin()
        f.poly([(hx - 0.5 * k, hy - 3.8 * k), (hx - 3 * k - 5 * hs, hy - 4.5 * k - 3 * hs),
                (hx - 4 * k - 9 * hs, hy - 3 * k - 6.5 * hs), (hx - 3.5 * k - 4.5 * hs, hy - 2 * k - 2 * hs),
                (hx - 3.5 * k, hy - 1.2 * k)], horn["b"])
        f.poly([(hx + 1.2 * k, hy - 3.6 * k), (hx - 0.5 * k - 2.5 * hs, hy - 5 * k - 3.5 * hs),
                (hx - 1.5 * k - 4 * hs, hy - 4.5 * k - 6.5 * hs), (hx - 1.5 * k - 1.5 * hs, hy - 4 * k - 2 * hs),
                (hx - 0.8 * k, hy - 3 * k)], horn["b"])
        f.end([horn])

    if hood is None:
        horns()
    if frill:
        f.begin()
        f.poly([(hx - 3 * k, hy - 0.5 * k), (hx - 8.5 * k, hy + 0.2 * k), (hx - 3.5 * k, hy + 1.6 * k)], frill["b"])
        f.poly([(hx - 3 * k, hy + 1.5 * k), (hx - 7.5 * k, hy + 4 * k), (hx - 2.5 * k, hy + 3.2 * k)], frill["b"])
        f.end([frill])
    hinge = (hx - 1 * k, hy + 1.8 * k)
    ja = jaw * 30
    jaw_tip = rot((hx + 10.6 * k, hy + 2.3 * k), hinge, ja)
    if jaw > 0.08:
        f.begin()
        f.poly([hinge, (hx + 11.8 * k, hy + 1.9 * k), jaw_tip], MOUTH)
        f.end()
    f.begin()
    pts = [(hx - 2.5 * k, hy + 1.0 * k), (hx + 10.5 * k, hy + 2.0 * k), (hx + 10.8 * k, hy + 2.9 * k),
           (hx + 8 * k, hy + 3.7 * k), (hx + 0.5 * k, hy + 4.4 * k), (hx - 2.5 * k, hy + 3.4 * k)]
    f.poly([rot(p, hinge, ja) for p in pts], belly["b"])
    f.end([belly])
    if jaw > 0.3:
        f.top()
        for u in (5.5, 8.5):
            b = rot((hx + u * k, hy + 2.1 * k), hinge, ja)
            f.poly([(b[0] - 0.6 * k, b[1]), (b[0] + 0.6 * k, b[1]), (b[0], b[1] - 1.3 * k)], TOOTH)
    f.begin()
    f.ellipse(hx, hy, 5 * k, 4.3 * k, P["b"])
    f.poly([(hx + 0.5 * k, hy - 3.6 * k), (hx + 6 * k, hy - 3.0 * k), (hx + 11 * k, hy - 1.2 * k),
            (hx + 12.5 * k, hy + 0.6 * k), (hx + 12 * k, hy + 2.1 * k), (hx + 1 * k, hy + 2.6 * k)], P["b"])
    f.poly([(hx - 1 * k, hy - 3.8 * k), (hx + 2.5 * k, hy - 5.0 * k), (hx + 5.5 * k, hy - 3.2 * k),
            (hx + 1 * k, hy - 2.5 * k)], P["b"])
    f.end([P])
    f.top()
    if jaw > 0.3:
        for x in (5, 8, 10.5):
            y = hy + 2.2 * k
            f.poly([(hx + (x - 0.6) * k, y), (hx + (x + 0.6) * k, y), (hx + x * k, y + 1.4 * k)], TOOTH)
    if hood is not None:
        f.begin()
        f.poly([(hx + 3.8 * k, hy - 4.4 * k), (hx + 1 * k, hy - 6.8 * k), (hx - 4 * k, hy - 6.8 * k),
                (hx - 7.5 * k, hy - 3 * k), (hx - 8 * k, hy + 3 * k), (hx - 9.5 * k, hy + 9 * k), (hx - 2 * k, hy + 8.5 * k),
                (hx + 3 * k, hy + 6.5 * k), (hx + 3.2 * k, hy + 3.4 * k), (hx + 1.4 * k, hy + 2.6 * k),
                (hx + 0.6 * k, hy + 0.2 * k), (hx + 1.2 * k, hy - 2.6 * k)], hood["b"])
        f.end([hood])
        horns()
    f.top()
    ex, ey = hx + 2.6 * k, hy - 1.3 * k
    if eye == "open":
        f.ellipse(ex, ey, 1.4 * k, 1.1 * k, EYE_D)
        f.line([(ex + 0.3 * k, ey - 0.9 * k), (ex + 0.3 * k, ey + 0.7 * k)], OUT, 0.45 * k)
        f.line([(hx + 0.4 * k, hy - 3.0 * k), (hx + 4.4 * k, hy - 2.3 * k)], OUT, 0.5 * k)   # angry brow
    elif eye == "glow":
        f.ellipse(ex, ey, 1.4 * k, 1.0 * k, (255, 236, 120, 255))
        f.pixel(ex - 0.3 * k, ey - 0.4 * k, (255, 255, 230, 255), 0.8 * k)
    elif eye == "closed":
        f.line([(ex - 1.4 * k, ey), (ex + 1.4 * k, ey + 0.3 * k)], OUT, 0.5 * k)
    else:   # x
        f.line([(ex - 1.1 * k, ey - 1 * k), (ex + 1.1 * k, ey + 1 * k)], OUT, 0.45 * k)
        f.line([(ex - 1.1 * k, ey + 1 * k), (ex + 1.1 * k, ey - 1 * k)], OUT, 0.45 * k)
    f.pixel(hx + 10.6 * k, hy - 0.7 * k, OUT, 0.9 * k)
    if crown:
        f.begin()
        f.poly([(hx - 3.8 * k, hy - 2.8 * k), (hx - 4.6 * k, hy - 8.8 * k), (hx - 2.4 * k, hy - 6.0 * k),
                (hx - 0.4 * k, hy - 10.0 * k), (hx + 1.6 * k, hy - 6.2 * k), (hx + 3.8 * k, hy - 9.0 * k),
                (hx + 4.0 * k, hy - 3.4 * k)], GOLD["b"])
        f.end([GOLD])
        f.top()
        f.ellipse(hx - 0.3 * k, hy - 5.0 * k, 1.0 * k, 1.0 * k, GEM)
        f.pixel(hx - 3.2 * k, hy - 4.6 * k, (90, 160, 236, 255), 0.9 * k)
        f.pixel(hx + 2.4 * k, hy - 4.8 * k, (90, 160, 236, 255), 0.9 * k)
    M = ((hx + 12.2 * k + jaw_tip[0]) / 2, (hy + 1.7 * k + jaw_tip[1]) / 2)
    return M, ja * 0.5


def tail_shape(f, T0, L, tw, sway, P, spike=None, spade=False, n=12, droop=0.42):
    top, bot, cl = [], [], []
    for i in range(n + 1):
        t = i / n
        x = T0[0] - L * t
        y = T0[1] + L * (droop * t - 0.5 * t * t) + sway * L * 0.25 * t * t
        y = min(y, -(tw * (1 - t) * 0.5 + 0.3))
        cl.append((x, y))
    for i, (x, y) in enumerate(cl):
        a = cl[max(0, i - 1)]
        b = cl[min(n, i + 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(tx, ty) or 1
        nx, ny = -ty / ln, tx / ln
        if ny > 0:
            nx, ny = -nx, -ny
        w = tw * (1 - i / n) * 0.5 + 0.35
        top.append((x + nx * w, y + ny * w))
        bot.append((x - nx * w, y - ny * w))
    if spike is not None:
        f.begin()
        for i in (2, 4, 6, 8):
            p = top[i]
            c2 = cl[i]
            nx, ny = p[0] - c2[0], p[1] - c2[1]
            ln = math.hypot(nx, ny) or 1
            h = tw * 0.55 * (1 - i / n) + 0.9
            f.poly([(p[0] - 1.0, p[1] + 0.3), (p[0] + nx / ln * h - 0.8, p[1] + ny / ln * h), (p[0] + 1.0, p[1] + 0.3)],
                   spike["b"])
        f.end([spike])
    f.begin()
    f.poly(top + bot[::-1], P["b"])
    if spade:
        e, q = cl[-1], cl[-2]
        dx, dy = e[0] - q[0], e[1] - q[1]
        ln = math.hypot(dx, dy) or 1
        dx, dy = dx / ln, dy / ln
        nx, ny = -dy, dx
        f.poly([(e[0] + dx * 3.5, e[1] + dy * 3.5), (e[0] + nx * 2.4 - dx * 0.5, e[1] + ny * 2.4 - dy * 0.5),
                (e[0] - dx * 1.2, e[1] - dy * 1.2), (e[0] - nx * 2.4 - dx * 0.5, e[1] - ny * 2.4 - dy * 0.5)],
               (spike or P)["b"])
    f.end([P] + ([spike] if spike else []))


def wing(f, S, Bk, r, arm, fing, mem, bone, wf=1.0, spread=1.0):
    ang = -90 - 90 * (1 - r)
    sg = 1 if r >= 0 else -1
    W = along(S, ang, arm * wf, 0)
    tips = [along(W, ang - sg * o * spread, L * wf, 0) for o, L in zip((12, 42, 72), fing)]

    def mid(a, b, pull=0.3):
        m = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        return (m[0] + (W[0] - m[0]) * pull, m[1] + (W[1] - m[1]) * pull)

    bw = 1.2 + arm * 0.06
    f.begin()
    f.poly([S, W, tips[0], mid(tips[0], tips[1]), tips[1], mid(tips[1], tips[2]), tips[2], mid(tips[2], Bk, 0.12), Bk],
           mem["b"])
    f.line([S, W], bone["b"], bw)
    for t in tips:
        f.line([W, t], bone["b"], bw * 0.55)
    thumb = along(W, ang + sg * 30, 2.4 * wf, 0)
    f.poly([along(W, ang, -0.8, -0.8), thumb, along(W, ang, 0.8, 0.8)], bone["d"])
    f.end([mem, bone])


# ───────────────────────── four-legged dragons ─────────────────────────

QK = {
    "wyrm": dict(s=1.6, size=FS, cx=CX, feet=FEET_Y, P=AMBER, belly=CREAM, horn=CREAM, mem=WYRM_MEM, spike=CREAM,
                 rx=8, ry=5.2, legh=4.5, lw=1.9, nw=3.6, neck=(5.5, -7), k=0.85, tail=19, tw=3.2, arm=9,
                 fing=(14, 18, 13), flyer=True, alt=28, crown=False, frill=False, spade=False, horn_s=0.9),
    "drake": dict(s=1.75, size=FS, cx=84, feet=FEET_Y, P=SLATE, belly=LAVA_BELLY, horn=BONE, mem=DRAKE_MEM, spike=OBS,
                  rx=12.5, ry=7, legh=6.5, lw=2.9, nw=5, neck=(6.5, -7.5), k=0.92, tail=24, tw=4.4, arm=5,
                  fing=(7, 9, 6), flyer=False, alt=0, crown=False, frill=True, spade=False, horn_s=1.1),
    "elder": dict(s=3.4, size=448, cx=196, feet=376, P=CRIMSON, belly=ELDER_BELLY, horn=HORN_BLACK, mem=ELDER_MEM,
                  spike=GOLD, rx=14, ry=8.5, legh=7.5, lw=3.4, nw=6, neck=(7.5, -10.5), k=1.05, tail=30, tw=5.2,
                  arm=13, fing=(21, 26, 20), flyer=False, alt=0, crown=True, frill=True, spade=True, horn_s=1.25),
}


class QP:
    def __init__(self, **kw):
        self.bob = 0.0
        self.alt = None
        self.legs = [(0, 0)] * 4        # far hind, near hind, far fore, near fore: (dx, lift)
        self.r = 0.6
        self.rfar = None
        self.wf = 1.0
        self.hd = (0.0, 0.0)
        self.jaw = 0.0
        self.sway = 0.0
        self.fire = 0.0
        self.c = 0.0
        self.rear = 0.0
        self.eye = "open"
        self.smoke = 0.0
        self.t = 0
        self.tilt = 0.0
        self.glow = 0.0
        self.__dict__.update(kw)


def gait(t, amp=2.4, lift=2.0):
    def leg(ph):
        return (amp * math.sin(ph), max(0.0, math.cos(ph)) * lift)
    return [leg(t + math.pi), leg(t), leg(t), leg(t + math.pi)]


class Dragon:
    def __init__(self, kind):
        self.kind = kind
        self.K = QK[kind]

    def leg(self, f, hip, dx, lift, hind, P, c, tucked):
        K = self.K
        lw = K["lw"]
        if tucked:
            knee = (hip[0] + (1.5 if hind else 1.0), hip[1] + K["legh"] * 0.45)
            foot = (hip[0] - 2.2, hip[1] + K["legh"] * 0.8)
        else:
            foot = (hip[0] + dx, -lift)
            knee = ((hip[0] + foot[0]) / 2 + (1.8 if hind else -0.8), (hip[1] + foot[1]) / 2)
        if c > 0:
            foot = lerp(foot, (hip[0] + (-4.5 if hind else 4.5), -0.6), c)
            knee = lerp(knee, (hip[0] + (-2.2 if hind else 2.4), (hip[1] - 0.6 + foot[1]) / 2), c)
        f.begin()
        if hind:
            f.ellipse(hip[0], hip[1] - 0.5, lw * 1.5, lw * 1.7, P["b"])
        f.line([hip, knee], P["b"], lw * 1.1)
        f.line([knee, foot], P["b"], lw * 0.85)
        f.ellipse(foot[0] + lw * 0.5, foot[1] - lw * 0.4, lw * 0.95, lw * 0.5, P["b"])
        f.end([P])
        f.top()
        f.pixel(foot[0] + lw * 1.3, foot[1] - lw * 0.3, TOOTH, 0.7)
        f.pixel(foot[0] + lw * 0.6, foot[1] - lw * 0.1, TOOTH, 0.7)

    def frame(self, p, shadow=True):
        K = self.K
        f = Fr(K["s"], K["size"], K["cx"], K["feet"])
        rx, ry, c = K["rx"], K["ry"], p.c
        alt = p.alt if p.alt is not None else K["alt"]
        by = lerp(-(K["legh"] + ry * 0.55) + p.bob - alt, -ry * 0.8, c)
        bx = 0.0
        if shadow:
            f.shadow(rx * 1.35 * max(0.45, 1 - alt / 70), max(0.35, 1 - alt / 60))
        rear = p.rear * (1 - c)
        hipH = (bx - rx * 0.5, by + ry * 0.45)
        hipF = (bx + rx * 0.5, by + ry * 0.45 - rear)
        S = (bx + rx * 0.15, by - ry * 0.75 - rear * 0.6)
        Bk = (bx - rx * 0.6, by - ry * 0.7)
        N0 = (bx + rx * 0.72, by - ry * 0.35 - rear)
        H = (N0[0] + K["neck"][0] + p.hd[0], N0[1] + K["neck"][1] + p.hd[1])
        H = lerp(H, (N0[0] + K["neck"][0] * 1.3 + 2, -K["k"] * 4.0), c)
        r = lerp(p.r, -0.18, c)
        rfar = lerp(p.rfar if p.rfar is not None else min(1.0, p.r + 0.12), -0.05, c)
        tucked = K["flyer"] and alt > 3 and c < 0.5

        wing(f, (S[0] + 1.5, S[1] - 0.6), (Bk[0] + 1.5, Bk[1]), rfar, K["arm"] * 0.95, [x * 0.93 for x in K["fing"]],
             dk(K["mem"]), dk(K["P"]), p.wf)
        Pd = dk(K["P"], 0.8)
        self.leg(f, (hipH[0] + 1.2, hipH[1] - 0.5), *p.legs[0], True, Pd, c, tucked)
        self.leg(f, (hipF[0] + 1.2, hipF[1] - 0.5), *p.legs[2], False, Pd, c, tucked)
        tail_shape(f, (bx - rx * 0.75, by - ry * 0.1), K["tail"], K["tw"], p.sway + c * 0.8, K["P"], K["spike"],
                   K["spade"], droop=0.42 if not K["flyer"] or alt < 3 else 0.2)

        # spines along the back and neck (behind the body)
        f.begin()
        sp = 1.0 + K["rx"] * 0.06
        for u in (-0.55, -0.25, 0.05, 0.35):
            x = bx + rx * u
            y = by - ry * math.sqrt(max(0.0, 1 - u * u)) - rear * (u + 1) / 2 + 0.6
            f.poly([(x - 1.3 * sp, y + 0.4), (x - 1.0 * sp, y - 2.6 * sp), (x + 1.3 * sp, y + 0.4)], K["spike"]["b"])
        for u in (0.3, 0.62):
            x, y = lerp(N0, H, u)
            y -= K["nw"] * 0.45
            f.poly([(x - 1.1 * sp, y + 0.5), (x - 1.3 * sp, y - 2.2 * sp), (x + 1.1 * sp, y + 0.5)], K["spike"]["b"])
        f.end([K["spike"]])

        # body + neck in one layer so they share an outline
        f.begin()
        f.ellipse(bx - rx * 0.32, by, rx * 0.72, ry, K["P"]["b"])
        f.ellipse(bx + rx * 0.32, by - rear * 0.8, rx * 0.72, ry * 1.04, K["P"]["b"])
        f.line([N0, H], K["P"]["b"], K["nw"])
        f.ellipse(bx + rx * 0.15, by + ry * 0.4 - rear * 0.4, rx * 0.72, ry * 0.5, K["belly"]["b"])
        nb0 = (N0[0] + 0.8, N0[1] + K["nw"] * 0.32)
        nb1 = (H[0] + 0.6, H[1] + K["nw"] * 0.3)
        f.line([nb0, nb1], K["belly"]["b"], K["nw"] * 0.42)
        f.end([K["P"], K["belly"]])
        f.top()   # belly plates
        for u in (-0.3, 0.0, 0.3, 0.6):
            x = bx + rx * 0.15 + rx * 0.72 * u
            yb = by + ry * 0.4 - rear * 0.4
            f.line([(x, yb - ry * 0.35), (x + 0.3, yb + ry * 0.35)], K["belly"]["d"], 0.35)
        if K["crown"]:   # ruby collar on the boss
            f.begin()
            c0 = lerp(N0, H, 0.18)
            f.line([(c0[0] - 2.2, c0[1] - K["nw"] * 0.5), (c0[0] + 1.6, c0[1] + K["nw"] * 0.55)], GOLD["b"], 1.1)
            f.ellipse(c0[0] + 1.8, c0[1] + K["nw"] * 0.6 + 0.6, 1.2, 1.4, GOLD["b"])
            f.end([GOLD])
            f.top()
            f.ellipse(c0[0] + 1.8, c0[1] + K["nw"] * 0.6 + 0.6, 0.65, 0.75, GEM)

        self.leg(f, hipH, *p.legs[1], True, K["P"], c, tucked)
        self.leg(f, hipF, *p.legs[3], False, K["P"], c, tucked)

        eye = p.eye if c < 0.55 else ("x" if c > 0.85 else "closed")
        M, ma = head(f, H, K["k"], K["P"], K["belly"], K["horn"], p.jaw, eye, K["crown"], None, K["horn_s"],
                     K["spike"] if K["frill"] else None)
        wing(f, S, Bk, r, K["arm"], K["fing"], K["mem"], K["P"], p.wf)
        if p.glow > 0:   # fire building up in the throat
            glow(f, lerp(N0, H, 0.55), 1.0 + K["nw"] * 0.15, p.glow, cols=((236, 96, 44), (250, 168, 58)))
        if p.fire > 0:
            L = {"wyrm": 10, "drake": 23, "elder": 32}[self.kind]
            fire(f, M, ma + 8, L * p.fire, 1.2 * K["k"], 5.5 * K["k"] * (0.5 + 0.5 * p.fire), p.t)
        if p.smoke > 0:
            n = (H[0] + 11 * K["k"], H[1] - 1.5 * K["k"])
            puff(f, (n[0] + 1.5 * p.smoke, n[1] - 2.5 * p.smoke), 1.0 + 1.3 * p.smoke, int(170 * (1.2 - p.smoke)))
        return f.im

    # animations ---------------------------------------------------------------------
    def anims(self):
        K, A = self.K, {}
        tau = 2 * math.pi
        if K["flyer"]:
            A["idle"] = [self.frame(QP(r=0.2 + 0.8 * math.cos(i / 8 * tau), bob=-1.4 * math.cos(i / 8 * tau + 0.6),
                                       sway=0.3 * math.sin(i / 8 * tau))) for i in range(8)]
            A["run"] = [self.frame(QP(r=0.2 + 0.85 * math.cos(i / 6 * tau), bob=-1.6 * math.cos(i / 6 * tau + 0.6),
                                      hd=(1.2, 1.0), sway=0.5 * math.sin(i / 6 * tau))) for i in range(6)]
            A["attack1"] = [self.frame(QP(alt=26, r=1.0, hd=(-1.5, -1.5), jaw=0.35)),
                            self.frame(QP(alt=20, r=-0.5, hd=(3, 2.5), jaw=1.0)),
                            self.frame(QP(alt=15, r=-0.7, hd=(4.5, 3.5), jaw=0.1, sway=0.6)),
                            self.frame(QP(alt=22, r=0.6, hd=(0.5, 0.5), jaw=0.2))]
            d = []
            for alt, c, tilt, r in ((25, 0.0, -10, 0.9), (18, 0.0, -28, 0.2), (9, 0.2, -40, -0.4),
                                    (0, 0.7, -8, -0.2), (0, 0.95, 0, -0.2), (0, 1.0, 0, -0.2)):
                body = self.frame(QP(alt=alt, c=c, r=r, jaw=0.6, eye="closed" if c < 0.5 else "x"), shadow=False)
                body = body.rotate(tilt, resample=Image.NEAREST, center=(K["cx"], K["feet"] - alt * K["s"] - 10))
                fr = Fr(K["s"], K["size"], K["cx"], K["feet"])
                fr.shadow(K["rx"] * 1.35 * max(0.45, 1 - alt / 70), max(0.35, 1 - alt / 60))
                bb = body.getbbox()
                dy = (K["feet"] + 1) - bb[3] if alt == 0 and bb[3] > K["feet"] + 1 else 0
                fr.im.alpha_composite(body, (0, dy))
                d.append(fr.im)
            A["death"] = d
            return A
        big = self.kind == "elder"
        rest = 0.82 if big else 0.55
        wf = 0.78 if big else 1.0
        A["idle"] = [self.frame(QP(bob=-0.5 * (1 - math.cos(i / 8 * tau)), r=rest, wf=wf,
                                   hd=(0, -0.6 * (1 - math.cos(i / 8 * tau))), sway=0.35 * math.sin(i / 8 * tau),
                                   smoke=((i - 4) / 3 if i >= 5 else 0)))
                     for i in range(8)]
        A["run"] = [self.frame(QP(legs=gait(i / 6 * tau), bob=-0.7 * abs(math.sin(i / 6 * tau)), wf=wf,
                                  r=rest + 0.08 * math.sin(i / 6 * tau), hd=(1.0, 0.8), sway=0.5 * math.sin(i / 6 * tau)))
                    for i in range(6)]
        if big:
            seq = [dict(rear=1.5, r=0.95, wf=0.9, hd=(-2, -2), jaw=0.3, glow=0.3),
                   dict(rear=3.0, r=1.0, wf=1.0, hd=(-3.5, -3.5), jaw=0.5, glow=0.8, legs=[(0, 0), (0, 0), (1, 2), (2, 3)]),
                   dict(rear=2.0, r=0.6, wf=1.0, hd=(2, 1), jaw=1.0, fire=0.55, t=0),
                   dict(rear=1.2, r=0.35, wf=1.0, hd=(3, 2), jaw=1.0, fire=1.0, t=1),
                   dict(rear=1.0, r=0.4, wf=1.0, hd=(3, 2), jaw=1.0, fire=0.95, t=2),
                   dict(rear=0.6, r=0.7, wf=0.85, hd=(1, 0.5), jaw=0.4, fire=0.25, smoke=0.5, t=3)]
        else:
            seq = [dict(hd=(-1.5, -1), jaw=0.25, glow=0.3, r=0.6),
                   dict(hd=(-3, -2.2), jaw=0.5, glow=0.8, r=0.7, rear=1.0),
                   dict(hd=(2, 1), jaw=1.0, fire=0.55, t=0, r=0.5),
                   dict(hd=(3, 1.5), jaw=1.0, fire=1.0, t=1, r=0.45),
                   dict(hd=(3, 1.5), jaw=1.0, fire=0.95, t=2, r=0.45),
                   dict(hd=(1, 0.5), jaw=0.4, fire=0.25, smoke=0.5, t=3, r=0.55)]
        A["attack1"] = [self.frame(QP(**kw)) for kw in seq]
        A["death"] = [self.frame(QP(c=c, r=rest, wf=wf, jaw=j, hd=hd, rear=rr, eye="closed"))
                      for c, j, hd, rr in ((0.0, 1.0, (-3, -3), 1.5), (0.2, 0.8, (-2, -1), 0.5), (0.45, 0.6, (0, 0), 0),
                                           (0.7, 0.4, (0, 0), 0), (0.9, 0.3, (0, 0), 0), (1.0, 0.3, (0, 0), 0))]
        return A


# ───────────────────────── two-legged units: kobold and priest ─────────────────────────

class BP:
    def __init__(self, **kw):
        self.bob = 0.0
        self.lean = 0.0
        self.legs = (0.0, 0.0, 0.0, 0.0)
        self.hand = (9.0, -13.0)
        self.wang = -78.0
        self.back_hand = (-8.0, -10.0)
        self.jaw = 0.0
        self.eye = "open"
        self.glow = 0.0
        self.thrust = False
        self.ball = 0.0
        self.sway = 0.0
        self.tail = True
        self.__dict__.update(kw)


class Biped:
    def __init__(self, kind):
        self.kind = kind
        self.s = {"kobold": 1.6, "priest": 1.6}[kind]

    def spear(self, f, p):
        h, a = p.hand, p.wang
        f.begin()
        f.line([along(h, a, -13, 0), along(h, a, 16, 0)], WOOD["b"], 1.3)
        tq = along(h, a, 14.5, 0)
        f.poly([tq, (tq[0] - 1.4, tq[1] + 3.8), (tq[0] + 0.6, tq[1] + 3.6)], CAPE["b"])
        f.poly([along(h, a, 14.5, -1.6), along(h, a, 19, -2.0), along(h, a, 24.5, 0), along(h, a, 19, 2.0),
                along(h, a, 14.5, 1.6)], BRONZE["b"])
        f.end([WOOD, BRONZE, CAPE])
        if p.thrust:
            f.top()
            for v in (-3.5, 3.2):
                f.line([along(h, a, 0, v), along(h, a, 11, v)], (236, 244, 226, 200), 0.6)
            f.line([along(h, a, -6, -0.2 - 2), along(h, a, 4, -2.2)], (236, 244, 226, 150), 0.5)

    def staff(self, f, p):
        h = p.hand
        top = (h[0] + 2.0, h[1] - 19)
        bot = (h[0] - 1.0, h[1] + 12.5)
        f.begin()
        f.line([bot, top], OBS["b"], 1.9)
        f.end([OBS])
        f.begin()   # gold claw holding the ember
        f.rect(top[0] - 1.6, top[1] - 0.5, top[0] + 1.6, top[1] + 1.5, GOLD["b"])
        for dx, tip in ((-2.8, (-1.6, -7.2)), (2.8, (1.6, -7.2)), (0, (0.3, -7.8))):
            f.poly([(top[0] + dx * 0.5 - 0.7, top[1]), (top[0] + dx, top[1] - 3.5), (top[0] + tip[0], top[1] + tip[1]),
                    (top[0] + dx * 0.7 + 0.5, top[1] - 3.2), (top[0] + dx * 0.5 + 0.7, top[1])], GOLD["b"])
        f.end([GOLD])
        glow(f, (top[0], top[1] - 4.2), 1.9, 0.3 + 0.7 * p.glow)
        if p.ball > 0:
            bc = (top[0] + 5 + 4 * p.ball, top[1] - 7 - 2 * p.ball)
            fire(f, bc, 180 + 20, 4 + 5 * p.ball, 1.0, 2.2 * p.ball + 0.5, int(p.ball * 4))
            glow(f, bc, 1.3 + 1.6 * p.ball, p.ball)

    def frame(self, p, shadow=True):
        f = Fr(self.s)
        b, ln = p.bob, p.lean
        if shadow:
            f.shadow(11)
        if self.kind == "kobold":
            if p.tail:
                tail_shape(f, (-4 + ln * 0.3, -9 + b), 15, 3.6, p.sway, KOB, None, False, n=10, droop=0.55)
            f.begin()
            f.line([(-4 + ln, -17 + b), p.back_hand], dk(KOB)["b"], 2.6)
            f.end([dk(KOB)])
            f.begin()
            f.ellipse(p.back_hand[0] - 1, p.back_hand[1], 4.8, 5.8, WOOD["b"])
            f.end([WOOD])
            f.begin()
            f.ellipse(p.back_hand[0] - 1, p.back_hand[1], 1.7, 1.9, BRONZE["b"])
            f.end([BRONZE])
            f.top()
            f.line([(p.back_hand[0] - 1, p.back_hand[1] - 5.2), (p.back_hand[0] - 1, p.back_hand[1] - 2.4)],
                   WOOD["d"], 0.5)
            for i, x in ((0, -3.0), (2, 3.0)):
                dx, lift = p.legs[i], p.legs[i + 1]
                Pl = KOB if i else dk(KOB, 0.82)
                f.begin()
                f.rect(x - 1.8 + dx, -8 + b * 0.5, x + 1.8 + dx, -1 - lift, Pl["b"])
                f.ellipse(x + 1.0 + dx, -1.4 - lift, 2.9, 1.5, Pl["b"])
                f.end([Pl])
                f.top()
                f.pixel(x + 3.4 + dx, -1.6 - lift, TOOTH, 0.7)
            f.begin()
            f.ellipse(ln, -13 + b, 7.5, 7, KOB["b"])
            f.ellipse(ln + 2.8, -12.5 + b, 3.4, 5.0, CREAM["b"])
            f.poly([(-7, -9 + b), (7, -9 + b), (6, -4), (3, -5.8), (0.5, -3.5), (-2.5, -5.6), (-5, -3.8), (-7, -5)],
                   LEATHER["b"])
            f.end([KOB, CREAM, LEATHER])
            f.begin()
            f.line([(-5 + ln, -19 + b), (5 + ln, -9 + b)], LEATHER["d"], 1.4)
            f.rect(-7.5 + ln * 0.5, -10 + b, 7.5 + ln * 0.5, -8.4 + b, LEATHER["d"])
            f.end(do_outline=False)
            f.top()
            f.pixel(ln - 0.2, -14.5 + b, BRONZE["l"], 1.2)   # buckle
            head(f, (3.5 + ln, -24 + b), 0.95, KOB, CREAM, dk(KOB, 0.7), p.jaw, p.eye, horn_s=0.55)
            self.spear(f, p)
            f.begin()
            f.line([(4 + ln, -16 + b), p.hand], KOB["b"], 2.8)
            f.ellipse(p.hand[0], p.hand[1], 2.0, 2.0, KOB["b"])
            f.end([KOB])
        else:
            if p.tail:
                tail_shape(f, (-6, -4.5 + b * 0.3), 12, 3.4, p.sway, PSKIN, None, False, n=8, droop=0.3)
            f.begin()   # back sleeve
            f.line([(-4 + ln, -21 + b), p.back_hand], dk(ROBE_DK)["b"], 3.6)
            f.end([dk(ROBE_DK)])
            f.begin()
            f.ellipse(p.back_hand[0] + 0.6, p.back_hand[1], 1.8, 1.8, PSKIN["b"])
            f.end([PSKIN])
            if p.glow > 0.5:
                glow(f, (p.back_hand[0] + 2.2, p.back_hand[1] - 1.5), 1.0, p.glow - 0.3)
            f.begin()
            for x in (-3.5, 3.5):
                f.ellipse(x + 1.2, -1.3, 2.6, 1.4, PSKIN["b"])
            f.end([PSKIN])
            f.begin()
            f.ellipse(ln, -19 + b, 8.5, 7.5, ROBE_DK["b"])
            f.poly([(-7.5 + ln, -21 + b), (7.5 + ln, -21 + b), (10.5, -2), (5.5, -1), (0, -2.4), (-5.5, -1),
                    (-10.5, -2.3)], ROBE_DK["b"])
            f.poly([(2 + ln, -25 + b), (6.5 + ln, -24 + b), (7.5, -2.5), (3, -2.2)], CAPE["b"])
            f.end([ROBE_DK, CAPE])
            f.begin()
            f.poly([(-10.5, -2.3), (10.5, -2), (10.8, -0.9), (-10.8, -1.1)], GOLD["b"])
            f.rect(-7.5 + ln * 0.6, -13 + b * 0.8, 8 + ln * 0.6, -11.6 + b * 0.8, GOLD["d"])
            f.end([GOLD])
            f.begin()
            f.ellipse(4 + ln, -18 + b, 1.8, 1.8, GOLD["b"])
            f.end([GOLD])
            f.top()
            f.pixel(3.6 + ln, -18.4 + b, GEM, 1.2)
            head(f, (4 + ln, -31 + b), 0.9, PSKIN, CREAM, BONE, p.jaw, p.eye if p.eye != "open" else "glow",
                 hood=CAPE, horn_s=0.85)
            self.staff(f, p)
            f.begin()
            f.line([(4 + ln, -22 + b), p.hand], ROBE_DK["b"], 3.6)
            f.end([ROBE_DK])
            f.begin()
            f.ellipse(p.hand[0] + 0.3, p.hand[1], 1.9, 1.9, PSKIN["b"])
            f.end([PSKIN])
        return f.im

    def anims(self):
        A = {}
        tau = 2 * math.pi
        bob8 = [0, 0, -0.5, -1, -1, -0.5, 0, 0]
        kob = self.kind == "kobold"
        A["idle"] = [self.frame(BP(bob=bob8[i], hand=(9, -13 + bob8[i]) if kob else (10, -13 + bob8[i]),
                                   back_hand=(-8, -10 + bob8[i]), sway=0.4 * math.sin(i / 8 * tau),
                                   glow=0.25 + 0.15 * math.sin(i / 8 * tau))) for i in range(8)]
        run = []
        for i in range(6):
            t = i / 6 * tau
            bob = -abs(math.sin(t)) * 1.4
            legs = (-3 * math.sin(t), max(0, -math.cos(t)) * 2.5, 3 * math.sin(t), max(0, math.cos(t)) * 2.5)
            if kob:
                run.append(self.frame(BP(bob=bob, lean=1.5, legs=legs, hand=(10 + math.sin(t), -14 + bob), wang=-38,
                                         back_hand=(-7 - math.sin(t) * 1.5, -11 + bob), sway=0.6 * math.sin(t))))
            else:   # robe hides the stride: glide with a small bob, feet shuffle
                run.append(self.frame(BP(bob=bob * 0.6, lean=1.2, legs=(legs[0] * 0.5, 0, legs[2] * 0.5, 0),
                                         hand=(11 + math.sin(t) * 0.8, -13 + bob * 0.6), back_hand=(-7, -10 + bob * 0.6),
                                         sway=0.5 * math.sin(t), glow=0.3)))
        A["run"] = run
        if kob:
            seq = [((4, -15), -10, -1, False, 0.2), ((7, -15), -6, 0, False, 0.6),
                   ((17, -14), -3, 2.5, True, 1.0), ((12, -14), -12, 1.5, False, 0.3)]
            A["attack1"] = [self.frame(BP(hand=h, wang=w, lean=ln, thrust=th, jaw=j, legs=(-1.5, 0, 2, 0),
                                          back_hand=(-8, -11))) for h, w, ln, th, j in seq]
        else:
            seq = [((10, -14), (-8, -10), 0.4, 0, 0, 0.0), ((10, -19), (-4, -18), 0.7, 0, -1, 0.3),
                   ((11, -22), (2, -22), 1.0, 0.35, -1.2, 0.6), ((13, -20), (9, -19), 1.0, 0.75, 1, 0.8),
                   ((14, -17), (11, -16), 0.8, 1.0, 2, 1.0), ((11, -14), (-6, -11), 0.4, 0, 0.5, 0.2)]
            A["attack1"] = [self.frame(BP(hand=h, back_hand=bh, glow=g, ball=bl, lean=ln, jaw=j))
                            for h, bh, g, bl, ln, j in seq]
        A["death"] = []
        for i, ang in enumerate((0, 14, 38, 64, 84, 90)):
            body = self.frame(BP(jaw=0.8 if i < 3 else 0.4, eye="closed" if i < 4 else "x", hand=(9, -13),
                                 back_hand=(-5, -14 - i), wang=-78 - ang * 0.13, glow=0, tail=ang < 30), shadow=False)
            body = body.rotate(ang, resample=Image.NEAREST, center=(CX + 2, FEET_Y))
            fr = Fr(self.s)
            fr.shadow(11 + ang / 12)
            back = (7.0 if kob else 9.5) * self.s * math.sin(math.radians(ang))   # lie on the back, not the tail
            fr.im.alpha_composite(body, (round(ang / 6), -round(back)))
            A["death"].append(fr.im)
        return A


def build_units():
    out = {}
    for kind in ("kobold", "priest"):
        out[kind] = Biped(kind).anims()
    for kind in ("wyrm", "drake", "elder"):
        out[kind] = Dragon(kind).anims()
    return out


# ───────────────────────── buildings ─────────────────────────

def tusk(c, base, tip, w, bulge, palette=BONE):
    cl = curve(base, tip, bulge, 14)
    L, R = [], []
    for i, (x, y) in enumerate(cl):
        a, b = cl[max(0, i - 1)], cl[min(len(cl) - 1, i + 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        ln = math.hypot(tx, ty) or 1
        nx, ny = -ty / ln, tx / ln
        hw = w * 0.5 * (1 - i / (len(cl) - 1)) + 0.5
        L.append((x + nx * hw, y + ny * hw))
        R.append((x - nx * hw, y - ny * hw))
    c.part(lambda d: d.polygon(L + R[::-1], fill=palette["b"]), [palette], 2, 1)


def crystal(c, bx, by, h, w, lean):
    pts = [(bx - w, by), (bx - w * 0.6 + lean * 0.6, by - h * 0.75), (bx + lean, by - h),
           (bx + w * 0.7 + lean * 0.6, by - h * 0.7), (bx + w, by)]
    c.part(lambda d: d.polygon(pts, fill=OBS["b"]), [OBS], 2, 1)
    t = c.top()
    t.line([(bx - w * 0.3, by - 2), (bx + lean * 0.85 - 1, by - h * 0.85)], fill=OBS["l"])


def lava_line(c, pts, w=4):
    t = c.top()
    t.line(pts, fill=LAVA[3], width=w + 2, joint="curve")
    t.line(pts, fill=LAVA[2], width=w, joint="curve")
    t.line(pts, fill=LAVA[1], width=max(1, w - 2), joint="curve")
    t.line(pts, fill=LAVA[0], width=1)


def dragon_banner(c, x, y0, w, h):
    def cloth(d):
        d.polygon([(x - w / 2, y0), (x + w / 2, y0), (x + w / 2, y0 + h), (x, y0 + h - 7), (x - w / 2, y0 + h)],
                  fill=CAPE["b"])
    c.part(cloth, [CAPE], 2, 1)

    def emblem(d):   # gold dragon wings around an eye
        cy = y0 + h * 0.42
        d.polygon([(x, cy + 6), (x - w * 0.38, cy - 6), (x - w * 0.18, cy - 2), (x - w * 0.3, cy - 9), (x, cy - 1),
                   (x + w * 0.3, cy - 9), (x + w * 0.18, cy - 2), (x + w * 0.38, cy - 6)], fill=GOLD["b"])
    c.part(emblem, [GOLD], 1, 1)
    t = c.top()
    t.ellipse([x - 2, y0 + h * 0.42 - 3, x + 1, y0 + h * 0.42], fill=GEM)

    def rod(d):
        d.rectangle([x - w / 2 - 3, y0 - 3, x + w / 2 + 3, y0], fill=OBS["b"])
    c.part(rod, [OBS], 1, 1)


def pole(c, x, top, ground, finial=True):
    c.part(lambda d: d.rectangle([x - 2, top, x + 1, ground], fill=OBS["b"]), [OBS], 1, 1)
    if finial:
        c.part(lambda d: d.polygon([(x - 4, top + 2), (x - 0.5, top - 10), (x + 3, top + 2)], fill=GOLD["b"]), [GOLD], 1, 1)


def smoke(c, puffs):
    layer = Image.new("RGBA", c.im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for x, y, r in puffs:
        d.ellipse([x - r, y - r, x + r, y + r], fill=(104, 96, 108, 170))
        d.ellipse([x - r * 0.8, y - r * 0.9, x + r * 0.3, y + r * 0.1], fill=(160, 152, 164, 170))
    c.im.alpha_composite(layer)


def dragon_lair():
    W, H, G = 320, 272, 258
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([14, G - 14, W - 14, G + 10], fill=SHADOW)
    smoke(c, [(170, 32, 13), (182, 20, 10), (160, 16, 8), (192, 8, 6)])
    mountain = [(18, G - 2), (30, 200), (48, 162), (70, 130), (96, 100), (120, 72), (136, 50), (150, 44), (160, 52),
                (172, 52), (182, 42), (196, 48), (214, 74), (238, 102), (260, 130), (282, 166), (298, 208), (304, G - 2)]
    c.part(lambda d: d.polygon(mountain, fill=VOLC["b"]), [VOLC], 4, 2)
    t = c.top()
    t.ellipse([146, 44, 186, 56], fill=LAVA[3])
    t.ellipse([150, 46, 182, 54], fill=LAVA[2])
    t.ellipse([156, 47, 176, 52], fill=LAVA[1])
    t.line([(160, 49), (172, 49)], fill=LAVA[0])
    for seg in ([(58, 160), (86, 150), (118, 156)], [(206, 104), (232, 114), (254, 108)], [(38, 206), (66, 196)],
                [(246, 192), (282, 186)], [(96, 118), (116, 112)], [(214, 150), (240, 146), (262, 154)]):
        t.line(seg, fill=VOLC["d"], width=2)
    lava_line(c, [(170, 54), (174, 70), (167, 88), (178, 104), (186, 122)], 4)
    lava_line(c, [(156, 54), (148, 72), (136, 90), (128, 104)], 3)
    lava_line(c, [(62, 178), (70, 188), (66, 198)], 2)
    lava_line(c, [(258, 170), (250, 182), (256, 194)], 2)
    for box in ([8, 206, 72, G + 1], [50, 224, 100, G + 2], [248, 202, 314, G + 1], [220, 226, 270, G + 2]):
        c.part(lambda d, box=box: d.ellipse(box, fill=VOLC2["b"]), [VOLC2], 3, 2)
    for bx, by, h, w, lean in ((34, 214, 44, 7, -8), (48, 216, 30, 6, -12), (288, 210, 48, 7, 8), (274, 216, 28, 6, 12),
                               (98, 116, 24, 5, -5), (224, 108, 22, 5, 5), (110, 108, 14, 4, -2)):
        crystal(c, bx, by, h, w, lean)
    # cave mouth with the glow of the hoard and two eyes in the dark
    def cave(d):
        d.rectangle([108, 176, 212, G - 2], fill=CAVE)
        d.ellipse([108, 126, 212, 226], fill=CAVE)
    c.part(cave)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gl = ImageDraw.Draw(layer)
    gl.ellipse([114, 196, 206, G + 14], fill=(150, 62, 40, 150))
    gl.ellipse([128, 210, 192, G + 6], fill=(214, 120, 50, 150))
    cave_mask = Image.new("L", (W, H), 0)
    cm = ImageDraw.Draw(cave_mask)
    cm.rectangle([110, 176, 210, G - 3], fill=255)
    cm.ellipse([110, 128, 210, 224], fill=255)
    layer.putalpha(Image.fromarray(np.minimum(np.array(layer.getchannel("A")), np.array(cave_mask))))
    c.im.alpha_composite(layer)
    t = c.top()
    for ex in (146, 168):
        t.polygon([(ex - 4, 160), (ex + 4, 158), (ex + 3, 162), (ex - 3, 163)], fill=(236, 84, 40, 255))
        t.line([(ex - 2, 161), (ex + 2, 160)], fill=(255, 220, 110, 255))
    # bone arch: two pairs of giant fangs
    tusk(c, (92, G - 2), (130, 122), 16, 16)
    tusk(c, (228, G - 2), (190, 122), 16, -16)
    tusk(c, (110, G - 4), (136, 152), 9, 8)
    tusk(c, (210, G - 4), (184, 152), 9, -8)
    # horned dragon skull above the cave
    tusk(c, (148, 108), (104, 66), 9, 14, HORN_BLACK)
    tusk(c, (172, 108), (216, 66), 9, -14, HORN_BLACK)

    def skull_fn(d):
        d.ellipse([138, 92, 182, 126], fill=BONE["b"])
        d.polygon([(144, 118), (176, 118), (171, 146), (149, 146)], fill=BONE["b"])
        d.polygon([(136, 104), (148, 96), (156, 106)], fill=BONE["b"])
        d.polygon([(184, 104), (172, 96), (164, 106)], fill=BONE["b"])
    c.part(skull_fn, [BONE], 3, 2)
    t = c.top()
    t.ellipse([145, 106, 156, 116], fill=CAVE)
    t.ellipse([164, 106, 175, 116], fill=CAVE)
    t.rectangle([150, 110, 152, 112], fill=(250, 120, 50, 255))
    t.rectangle([168, 110, 170, 112], fill=(250, 120, 50, 255))
    t.rectangle([154, 138, 155, 141], fill=OUT)
    t.rectangle([165, 138, 166, 141], fill=OUT)
    for x in (150, 156, 162, 168):
        t.polygon([(x, 146), (x + 4, 146), (x + 2, 152)], fill=TOOTH)
    t.line([(145, 126), (175, 126)], fill=BONE["d"])
    # gold hoard spilling out
    hoard = [(100, G - 2), (110, 232), (124, 216), (142, 208), (160, 204), (178, 208), (196, 216), (210, 230), (220, G - 2)]
    c.part(lambda d: d.polygon(hoard, fill=GOLD["b"]), [GOLD], 2, 1)
    rng = random.Random(28)
    a = np.array(c.im)
    t = c.top()
    for _ in range(170):
        x, y = rng.randrange(104, 216), rng.randrange(206, G - 3)
        if tuple(a[y, x]) == GOLD["b"] and tuple(a[y + 2, x + 3]) == GOLD["b"]:
            t.rectangle([x, y, x + 2, y], fill=GOLD["l"])
            t.point((x + 1, y + 1), fill=GOLD["d"])
    for x, y, col in ((126, 236, (214, 52, 60)), (150, 222, (80, 150, 230)), (172, 232, (90, 210, 120)),
                      (198, 238, (214, 52, 60)), (140, 246, (180, 90, 220)), (186, 220, (80, 150, 230))):
        t.rectangle([x - 1, y - 1, x + 2, y + 2], fill=OUT)
        t.rectangle([x, y, x + 1, y + 1], fill=col + (255,))
    def chalice(d):
        d.polygon([(178, 196), (194, 196), (191, 204), (187, 206), (187, 210), (192, 213), (180, 213), (185, 210),
                   (185, 206), (181, 204)], fill=GOLD["b"])
    c.part(chalice, [GOLD], 1, 1)

    def sword(d):
        d.line([(134, 222), (126, 184)], fill=METAL["b"], width=4)
        d.line([(120, 190), (134, 186)], fill=GOLD["b"], width=3)
        d.line([(126, 186), (124, 176)], fill=LEATHER["b"], width=3)
        d.ellipse([121, 171, 127, 177], fill=GOLD["b"])
    c.part(sword, [METAL, GOLD, LEATHER], 1, 1)
    # banners and braziers
    for x in (70, 252):
        pole(c, x, 112, G - 8)
        dragon_banner(c, x, 124, 24, 46)
    torch(c, 96, 206, G - 4)
    torch(c, 224, 206, G - 4)
    return c.im


def egg_clutch():
    W, H, G = 144, 150, 140
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([10, G - 10, W - 10, G + 8], fill=SHADOW)
    pole(c, 22, 30, G - 12)
    c.part(lambda d: d.polygon([(24, 34), (54, 42), (24, 52)], fill=CAPE["b"]), [CAPE], 2, 1)
    for box in ([12, 100, 52, 130], [40, 90, 78, 120], [80, 92, 118, 122], [100, 102, 136, 132]):
        c.part(lambda d, box=box: d.ellipse(box, fill=VOLC["b"]), [VOLC], 3, 2)
    crystal(c, 118, 108, 24, 5, 5)
    eggs = [(72, 84, 14, 19, EGG_RED, "gold"), (46, 98, 11, 15, EGG_GOLD, "red"), (100, 96, 12, 16, OBS, "lava")]
    for x, y, rx, ry, P, deco in eggs:
        c.part(lambda d, x=x, y=y, rx=rx, ry=ry, P=P: d.ellipse([x - rx, y - ry, x + rx, y + ry], fill=P["b"]), [P], 3, 2)
        t = c.top()
        rng = random.Random(x)
        if deco == "lava":
            lava_line(c, [(x - 4, y - 12), (x + 1, y - 6), (x - 3, y), (x + 3, y + 6)], 2)
        else:
            col = GOLD["l"] if deco == "gold" else CAPE["b"]
            for _ in range(9):
                px, py = x + rng.randint(-rx + 4, rx - 5), y + rng.randint(-ry + 5, ry - 6)
                t.rectangle([px, py, px + 2, py + 1], fill=col)
    def nest(d):
        d.polygon([(10, 114), (134, 110), (128, 130), (104, G - 2), (40, G - 2), (16, 130)], fill=CHAR["b"])
    c.part(nest, [CHAR], 3, 2)
    t = c.top()
    for (x0, y0), (x1, y1) in (((16, 118), (70, 126)), ((60, 114), (128, 122)), ((30, 128), (96, 134)),
                               ((84, 126), (124, 116)), ((22, 124), (58, 116)), ((50, 134), (110, 128))):
        t.line([(x0, y0), (x1, y1)], fill=CHAR["d"], width=2)
        t.line([(x0, y0 - 1), (x1, y1 - 1)], fill=CHAR["l"], width=1)
    for (x0, y0), (x1, y1) in (((6, 108), (24, 118)), ((138, 104), (120, 116)), ((58, G - 4), (48, G + 2))):
        c.part(lambda d, a=(x0, y0), b=(x1, y1): d.line([a, b], fill=CHAR["b"], width=4), [CHAR], 1, 1)
    for x, y in ((56, 112), (84, 113), (70, 116), (36, 116), (110, 114)):
        t.rectangle([x, y, x + 3, y + 1], fill=LAVA[2])
        t.point((x + 1, y), fill=LAVA[0])
    return c.im


def fire_shrine():
    W, H, G = 128, 232, 222
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([10, G - 9, W - 10, G + 8], fill=SHADOW)
    c.part(lambda d: d.rectangle([18, G - 18, 110, G - 2], fill=VOLC2["b"]), [VOLC2], 3, 2)
    c.part(lambda d: d.rectangle([28, G - 34, 100, G - 18], fill=VOLC2["b"]), [VOLC2], 3, 2)
    t = c.top()
    for x in (40, 64, 88):
        t.line([(x, G - 18), (x, G - 3)], fill=VOLC2["d"])
    for x in (46, 76):
        t.line([(x, G - 34), (x, G - 19)], fill=VOLC2["d"])
    tusk(c, (50, 84), (18, 52), 9, -8)
    tusk(c, (78, 84), (110, 52), 9, 8)
    c.part(lambda d: d.polygon([(40, G - 34), (88, G - 34), (78, 76), (50, 76)], fill=OBS["b"]), [OBS], 3, 2)
    t = c.top()
    t.line([(43, G - 36), (52, 78)], fill=OBS["l"])
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gl = ImageDraw.Draw(layer)
    gl.rectangle([56, 94, 72, 176], fill=(240, 110, 50, 50))
    c.im.alpha_composite(layer)
    for k, y in enumerate(range(98, 176, 16)):
        glyph = [[(58, y), (64, y + 6), (70, y)], [(60, y + 8), (64, y), (68, y + 8)], [(58, y + 4), (70, y + 4)],
                 [(64, y), (64, y + 8)], [(59, y + 1), (69, y + 7)]][k % 5]
        lava_line(c, glyph, 1)
        if k % 2 == 0:
            lava_line(c, [(61, y + 10), (67, y + 10)], 1)
    dragon_banner(c, 64, G - 30, 22, 26)

    def bowl(d):
        d.polygon([(38, 60), (90, 60), (82, 74), (46, 74)], fill=GOLD["b"])
        d.rectangle([50, 74, 78, 80], fill=GOLD["b"])
    c.part(bowl, [GOLD], 2, 1)
    for x0, x1 in ((40, 30), (54, 50), (74, 78), (88, 98)):
        c.part(lambda d, a=x0, b=x1: d.polygon([(a - 3, 66), (b, 52), (a + 3, 64)], fill=GOLD["b"]), [GOLD], 1, 1)
    flame = [(42, 60), (44, 44), (52, 50), (54, 28), (62, 40), (66, 12), (72, 36), (78, 24), (80, 44), (86, 40), (88, 60)]
    c.part(lambda d: d.polygon(flame, fill=LAVA[2]), do_outline=True)
    t = c.top()
    t.polygon([(48, 60), (52, 50), (58, 54), (62, 36), (68, 48), (74, 40), (76, 52), (82, 60)], fill=LAVA[1])
    t.polygon([(56, 60), (60, 52), (64, 56), (66, 46), (70, 54), (72, 60)], fill=LAVA[0])
    for x, y in ((40, 30), (88, 18), (58, 6), (96, 34)):
        t.rectangle([x, y, x + 1, y + 1], fill=LAVA[1])
    return c.im


# ───────────────────────── preview sheets ─────────────────────────

PHONE = 1.5   # 1280x720 canvas on a ~1080p-tall phone
GAME_SCALE = {"knight": 0.55, "villager": 0.5, "goblin": 0.5, "goblin_boss": 0.58,
              "kobold": 0.5, "wyrm": 0.5, "drake": 0.5, "priest": 0.5, "elder": 0.55}
FRAME_GEOM = {"elder": (448, 196, 376)}
NAMES = {"kobold": "Kobold Spearman (melee)", "wyrm": "Wyrmling (flying biter)", "drake": "Fire Drake (ranged)",
         "priest": "Flamecaller, dragon-cult priest (caster)", "elder": "BOSS: Elder Dragon (448 px frames)"}
ANIM_LABEL = {"idle": "idle", "run": "walk", "attack1": "attack", "death": "death"}
BG = (60, 92, 58, 255)


def _grass(w, h):
    rng = np.random.default_rng(7)
    a = np.zeros((h, w, 4), dtype=np.uint8)
    a[...] = (92, 148, 76, 255)
    noise = rng.random((h // 3 + 1, w // 3 + 1))
    big = np.kron(noise, np.ones((3, 3)))[:h, :w]
    a[big > 0.82] = (104, 160, 84, 255)
    a[big < 0.10] = (82, 134, 70, 255)
    return Image.fromarray(a)


def unit_frame(key, anim, i):
    sheet = Image.open(os.path.join(UNITS, key, anim + ".png")).convert("RGBA")
    return sheet.crop((i * FS, 0, i * FS + FS, FS))


def place_unit(img, fr, x, y, sc, geom=(FS, CX, FEET_Y), flip=False):
    size, cx, feet = geom
    z = sc * PHONE
    if flip:
        fr = fr.transpose(Image.FLIP_LEFT_RIGHT)
        cx = size - cx
    s = fr.resize((round(size * z), round(size * z)), Image.NEAREST)
    img.alpha_composite(s, (round(x - cx * z), round(y - feet * z)))


def place(img, spr, x, y, z):
    s = spr.resize((max(1, round(spr.width * z)), max(1, round(spr.height * z))), Image.NEAREST)
    img.alpha_composite(s, (round(x - s.width / 2), round(y - s.height)))


def render_units(U, path):
    W = 2000
    rows = []
    # line-up at in-game size first
    line = [("Knight", unit_frame("knight", "idle", 0), "knight", None), ("Villager", unit_frame("villager", "idle", 0), "villager", None),
            ("Goblin", unit_frame("goblin", "idle", 0), "goblin", None),
            ("Goblin Boss", unit_frame("goblin_boss", "idle", 0), "goblin_boss", None),
            ("Kobold", U["kobold"]["idle"][0], "kobold", None), ("Wyrmling", U["wyrm"]["run"][0], "wyrm", None),
            ("Fire Drake", U["drake"]["idle"][0], "drake", None), ("Flamecaller", U["priest"]["idle"][0], "priest", None),
            ("Elder Dragon", U["elder"]["idle"][0], "elder", FRAME_GEOM["elder"])]
    # layout of the animation strips
    blocks = []
    y = 300
    for kind in ("kobold", "wyrm", "drake", "priest", "elder"):
        frames = [fr for a in ("idle", "run", "attack1", "death") for fr in U[kind][a]]
        bb = [fr.getbbox() for fr in frames]
        box = (min(b[0] for b in bb) - 2, min(b[1] for b in bb) - 2, max(b[2] for b in bb) + 2, max(b[3] for b in bb) + 2)
        cw, ch = box[2] - box[0], box[3] - box[1]
        x = 20
        y += 26
        start_y = y
        items = []
        for a in ("idle", "run", "attack1", "death"):
            n = len(U[kind][a])
            if x + cw > W - 10:
                x, y = 20, y + ch + 22
            items.append(("label", (x, y - 13), ANIM_LABEL[a] if not (kind == "wyrm" and a == "run") else "fly"))
            for fr in U[kind][a]:
                if x + cw > W - 10:
                    x, y = 20, y + ch + 22
                items.append(("img", (x, y), fr.crop(box)))
                x += cw + 2
            x += 16
        blocks.append((kind, start_y, items))
        y += ch + 14
    img = _grass(W, y + 10)
    d = ImageDraw.Draw(img)
    _label(d, (12, 8), "Issue #228 DRAGONS units (preview, not in game) - top: in-game size on the phone next to "
                       "existing units; below: every frame at native size (192 px frames; boss 448 px)")
    for n, (title, fr, key, geom) in enumerate(line):
        x = 70 + n * 200 + (60 if key == "elder" else 0)
        place_unit(img, fr, x, 250, GAME_SCALE[key], geom or (FS, CX, FEET_Y))
        _label(d, (x - 30, 262), title)
    for kind, sy, items in blocks:
        _label(d, (12, sy - 26), NAMES[kind], (255, 236, 150, 255))
        for typ, (x, yy), v in items:
            if typ == "label":
                _label(d, (x, yy), v)
            else:
                img.alpha_composite(v, (x, yy))
    img.save(path)


def render_buildings(path):
    lair, nest, shrine = dragon_lair(), egg_clutch(), fire_shrine()
    tc = Image.open(os.path.join(BUILDINGS, "player", "castle.png")).convert("RGBA")
    hall, hut = goblin_hall(), goblin_hut(0)
    W = 1400
    img = _grass(W, 1020)
    d = ImageDraw.Draw(img)
    _label(d, (12, 8), "Issue #228 DRAGONS buildings (preview) - top: in-game size on the phone next to existing "
                       "buildings; bottom: native pixels x2")
    g = 320
    place(img, tc, 160, g + 9, 0.62 * PHONE); _label(d, (110, g + 14), "Town Center")
    place(img, hall, 430, g + 9, 0.55 * PHONE); _label(d, (390, g + 14), "Goblin Hall")
    place(img, hut, 600, g + 9, 0.42 * PHONE); _label(d, (570, g + 14), "Goblin Hut")
    place(img, lair, 830, g + 9, 0.55 * PHONE); _label(d, (780, g + 14), "Dragon Lair")
    place(img, nest, 1060, g + 9, 0.42 * PHONE); _label(d, (1030, g + 14), "Egg Clutch")
    place(img, shrine, 1230, g + 9, 0.5 * PHONE); _label(d, (1200, g + 14), "Fire Shrine")
    y = 360
    _label(d, (12, y), "Native art x2: Dragon Lair 320x272 (main base), Egg Clutch 144x150, Fire Shrine 128x232")
    x = 20
    for im in (lair, nest, shrine):
        big = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
        img.alpha_composite(big, (x, y + 20 + 544 - big.height))
        x += big.width + 30
    img.save(path)


def iso_ground(w, h):
    atlas = Image.open(os.path.join(ROOT, "assets", "tilesets", "ts_iso_ground.png")).convert("RGBA")
    tiles = [atlas.crop((k * 64, 0, k * 64 + 64, 34)) for k in range(8)]
    img = Image.new("RGBA", (w, h), (92, 148, 76, 255))
    rng = random.Random(3)
    for gy in range(-2, h // 16 + 3):
        for gx in range(-2, w // 64 + 3):
            x = gx * 64 + (32 if gy % 2 else 0) - 32
            y = gy * 16 - 17
            if -64 <= x < w:
                img.alpha_composite(tiles[rng.randrange(8)], (x, y))
    return img


def render_mock(U, path):
    w, h = 1000, 470
    scene = iso_ground(w, h)
    lair, nest, shrine = dragon_lair(), egg_clutch(), fire_shrine()
    E = FRAME_GEOM["elder"]
    items = [  # (depth y, kind, payload, x)
        (190, "b", (lair, 0.55), 800), (176, "b", (shrine, 0.5), 610), (300, "b", (nest, 0.5), 945),
        (250, "u", ("villager", "idle", 0, False), 120), (300, "u", ("knight", "idle", 0, False), 250),
        (400, "u", ("goblin", "idle", 0, False), 150),
        (310, "d", ("drake", "attack1", 3, True), 372), (282, "d", ("wyrm", "attack1", 1, True), 170),
        (210, "d", ("wyrm", "run", 2, True), 470), (380, "d", ("kobold", "run", 1, True), 430),
        (410, "d", ("kobold", "run", 4, True), 480), (440, "d", ("kobold", "idle", 0, True), 410),
        (395, "d", ("priest", "attack1", 4, True), 560), (340, "d", ("elder", "idle", 0, True), 720),
        (430, "d", ("kobold", "death", 5, False), 250),
    ]
    for depth, kind, what, x in sorted(items, key=lambda t: t[0]):
        if kind == "b":
            im, sc = what
            place(scene, im, x, depth + 9, sc * PHONE)
        elif kind == "u":
            key, anim, i, flip = what
            place_unit(scene, unit_frame(key, anim, i), x, depth, GAME_SCALE[key], flip=flip)
        else:
            key, anim, i, flip = what
            place_unit(scene, U[key][anim][i], x, depth, GAME_SCALE[key], FRAME_GEOM.get(key, (FS, CX, FEET_Y)), flip)
    zoom_box = (110, 200, 610, 460)
    zw, zh = zoom_box[2] - zoom_box[0], zoom_box[3] - zoom_box[1]
    zoom = scene.crop(zoom_box).resize((zw * 2, zh * 2), Image.NEAREST)
    W = max(w, zoom.width) + 40
    img = Image.new("RGBA", (W, h + zoom.height + 110), BG)
    d = ImageDraw.Draw(img)
    _label(d, (20, 8), "Issue #228 DRAGONS mock scene at in-game scale (phone, camera zoom 1, Tiny Swords grass tiles). "
                       "Left: knight (champion), villager, goblin. Right: Dragon Lair, Fire Shrine, Egg Clutch, Elder "
                       "Dragon boss,")
    _label(d, (20, 22), "Flamecaller casting, kobold squad, Fire Drake breathing on the knight, Wyrmlings flying "
                        "(one diving at the villager). The yellow box is shown at 2x below.")
    img.alpha_composite(scene, (20, 40))
    d.rectangle([20 + zoom_box[0], 40 + zoom_box[1], 20 + zoom_box[2], 40 + zoom_box[3]], outline=(255, 230, 90, 255))
    _label(d, (20, h + 50), "2x zoom")
    img.alpha_composite(zoom, (20, h + 66))
    img.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=OUTDIR, help="folder for the preview PNGs")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    U = build_units()
    render_units(U, os.path.join(args.out, "dragons_units.png"))
    render_buildings(os.path.join(args.out, "dragons_buildings.png"))
    render_mock(U, os.path.join(args.out, "dragons_mock_scene.png"))
    print("wrote previews to", args.out)


if __name__ == "__main__":
    main()

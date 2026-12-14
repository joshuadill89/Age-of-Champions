#!/usr/bin/env python3
"""Generate original pixel-art goblin camp buildings: the Goblin Hall and a matching Goblin Hut.

    python3 tools/art/make_goblin_hall.py --preview out.png   # render the preview sheet only
    python3 tools/art/make_goblin_hall.py --write             # also write the building PNGs

Style follows the Tiny Swords buildings in the game (front view, dark navy outline around each part,
light from the upper left) and the goblin units from make_goblins.py: crude logs, stitched hide,
spikes, a skull over the gate, hanging banners and green goblin flags.
"""
import argparse
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw

from make_goblins import OUT, SHADOW, pal, shade, outline, WOOD, BONE, METAL, _grass, _label

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BUILDINGS = os.path.join(ROOT, "assets", "sprites", "buildings")

HIDE = pal((222, 186, 128), (186, 146, 96), (134, 100, 70))
HIDE_DARK = pal((168, 120, 84), (132, 90, 62), (94, 62, 48))
HIDE_PALE = pal((236, 214, 168), (206, 180, 134), (160, 134, 100))
LOG = pal((196, 146, 92), (146, 100, 62), (98, 66, 48))
LOG_DARK = pal((170, 124, 80), (122, 84, 56), (84, 56, 44))
CLOTH = pal((120, 186, 82), (78, 146, 58), (48, 98, 50))        # goblin green
BANNER = pal((92, 160, 70), (58, 118, 52), (38, 78, 46))          # goblin-green war banner
FLAME = [(255, 236, 140, 255), (250, 170, 60, 255), (214, 84, 44, 255)]
DOORWAY = (44, 32, 34, 255)
EMBLEM = (240, 206, 84, 255)


class Canvas:
    def __init__(self, w, h):
        self.im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        self.w, self.h = w, h
        self.layer = None
        self.d = None

    def begin(self):
        self.layer = Image.new("RGBA", (self.w, self.h), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.layer)
        return self.d

    def end(self, palettes=(), dark=3, light=2, do_outline=True):
        im = self.layer
        if palettes:
            im = shade(im, palettes, dark, light)
        if do_outline:
            im = outline(im)
        self.im.alpha_composite(im)
        self.layer = self.d = None

    def top(self):
        """draw straight onto the composed image (details: seams, stitches)"""
        return ImageDraw.Draw(self.im)

    def part(self, fn, palettes=(), dark=3, light=2, do_outline=True):
        fn(self.begin())
        self.end(palettes, dark, light, do_outline)


def curve(p0, p1, bulge, n=10):
    """points from p0 to p1 bowed outward by `bulge` px (positive = to the left of the direction)"""
    (x0, y0), (x1, y1) = p0, p1
    dx, dy = x1 - x0, y1 - y0
    ln = math.hypot(dx, dy) or 1
    nx, ny = dy / ln, -dx / ln
    return [(x0 + dx * t + nx * bulge * math.sin(math.pi * t), y0 + dy * t + ny * bulge * math.sin(math.pi * t))
            for t in (i / n for i in range(n + 1))]


# ───────────────────────── shared pieces ─────────────────────────

def stake(c, x, ground, top, w, palette, tip=None):
    """one vertical sharpened log"""
    tip = tip if tip is not None else w * 0.9

    def fn(d):
        d.polygon([(x, ground), (x, top + tip), (x + w / 2, top), (x + w, top + tip), (x + w, ground)],
                  fill=palette["b"])
    c.part(fn, [palette], dark=2, light=1)
    t = c.top()
    # bark rings
    for yy in range(int(top + tip + 9), int(ground) - 4, 17):
        t.line([(x + 2, yy), (x + w - 3, yy + 1)], fill=palette["d"])


def leaning_spike(c, base, ang_deg, length, w=5):
    a = math.radians(ang_deg)
    dx, dy = math.cos(a), math.sin(a)
    nx, ny = -dy, dx
    bx, by = base
    tipx, tipy = bx + dx * length, by + dy * length

    def fn(d):
        d.polygon([(bx + nx * w / 2, by + ny * w / 2), (tipx - dx * 6 + nx * w / 2, tipy - dy * 6 + ny * w / 2),
                   (tipx, tipy), (tipx - dx * 6 - nx * w / 2, tipy - dy * 6 - ny * w / 2),
                   (bx - nx * w / 2, by - ny * w / 2)], fill=LOG["b"])
    c.part(fn, [LOG], dark=2, light=1)
    c.top().polygon([(tipx, tipy), (tipx - dx * 5 + nx * 1.5, tipy - dy * 5 + ny * 1.5),
                     (tipx - dx * 5 - nx * 1.5, tipy - dy * 5 - ny * 1.5)], fill=HIDE_PALE["l"])


def flag(c, pole_x, top_y, ground, size, wave_phase=0.0, skull=True):
    """pole + waving green goblin flag with a white skull mark"""
    def pole(d):
        d.rectangle([pole_x - 2, top_y, pole_x + 1, ground], fill=WOOD["b"])
        d.ellipse([pole_x - 3, top_y - 4, pole_x + 2, top_y + 1], fill=WOOD["b"])
    c.part(pole, [WOOD], dark=1, light=1)
    L, H = size, size * 0.62
    pts_top = [(pole_x + 2 + L * t, top_y + 3 + math.sin(t * 5 + wave_phase) * 2.5) for t in (i / 8 for i in range(9))]
    pts_bot = [(pole_x + 2 + L * t * 0.92, top_y + 3 + H + math.sin(t * 5 + wave_phase + 0.6) * 2.5)
               for t in (i / 8 for i in range(8, -1, -1))]
    # swallow-tail notch
    notch = (pole_x + 2 + L * 0.78, top_y + 3 + H / 2)

    def cloth(d):
        d.polygon(pts_top + [notch] + pts_bot, fill=CLOTH["b"])
    c.part(cloth, [CLOTH], dark=2, light=1)
    if skull:
        t = c.top()
        cx, cy = pole_x + 2 + L * 0.36, top_y + 3 + H * 0.45
        r = max(2.5, size * 0.13)
        t.ellipse([cx - r, cy - r, cx + r, cy + r * 0.8], fill=BONE["l"])
        t.rectangle([cx - r * 0.6, cy + r * 0.5, cx + r * 0.6, cy + r * 1.2], fill=BONE["l"])
        t.point([(round(cx - r * 0.4), round(cy)), (round(cx + r * 0.4), round(cy))], fill=OUT)


def skull(c, cx, cy, r, horns=True):
    if horns:
        def hfn(d):
            d.polygon(curve((cx - r * 0.7, cy - r * 0.3), (cx - r * 2.2, cy - r * 1.4), -r * 0.4, 6)
                      + [(cx - r * 0.5, cy - r * 0.8)], fill=BONE["b"])
            d.polygon(curve((cx + r * 0.7, cy - r * 0.3), (cx + r * 2.2, cy - r * 1.4), r * 0.4, 6)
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
    t.polygon([(cx, cy + r * 0.35), (cx - r * 0.15, cy + r * 0.62), (cx + r * 0.15, cy + r * 0.62)], fill=OUT)
    for tx in range(-2, 3):
        x = cx + tx * r * 0.22
        t.line([(x, cy + r * 0.9), (x, cy + r * 1.2)], fill=BONE["d"])


def banner(c, x0, y0, w, h):
    def fn(d):
        pts = [(x0, y0), (x0 + w, y0), (x0 + w, y0 + h), (x0 + w * 0.75, y0 + h - 5), (x0 + w * 0.5, y0 + h + 1),
               (x0 + w * 0.25, y0 + h - 5), (x0, y0 + h)]
        d.polygon(pts, fill=BANNER["b"])
    c.part(fn, [BANNER], dark=2, light=1)

    def rod(d):
        d.rectangle([x0 - 3, y0 - 3, x0 + w + 2, y0], fill=WOOD["b"])
    c.part(rod, [WOOD], dark=1, light=1)
    # yellow fang emblem
    t = c.top()
    cx, cy = x0 + w / 2, y0 + h * 0.42
    t.polygon([(cx - w * 0.28, cy - h * 0.14), (cx + w * 0.28, cy - h * 0.14), (cx, cy + h * 0.28)], fill=EMBLEM)
    t.polygon([(cx - w * 0.12, cy - h * 0.14), (cx + w * 0.12, cy - h * 0.14), (cx, cy + h * 0.06)], fill=BANNER["b"])


def hide_cone(c, peak, left, right, bulge, seams=3, patches=(), rng=None):
    """a stitched-hide conical roof"""
    rng = rng or random.Random(1)
    pts = curve(left, peak, bulge, 10) + curve(peak, right, bulge, 10)[1:]
    # slightly sagging bottom edge
    pts += curve(right, left, -4, 8)[1:]

    def fn(d):
        d.polygon(pts, fill=HIDE["b"])
    c.part(fn, [HIDE], dark=4, light=2)
    t = c.top()
    for (px, py, pw, ph, p) in patches:   # sewn-on patches of different hide
        t.polygon([(px, py), (px + pw, py + 2), (px + pw - 2, py + ph), (px + 1, py + ph - 1)], fill=p["b"])
        t.line([(px, py), (px + pw, py + 2)], fill=p["l"])
        for k in range(0, int(pw), 3):          # stitches around the patch
            t.point((round(px + k), round(py - 1 + k * 2 / max(pw, 1))), fill=OUT)
            t.point((round(px + 1 + k), round(py + ph)), fill=OUT)
    # seams from the peak down to the base
    for i in range(1, seams + 1):
        f = i / (seams + 1)
        bx = left[0] + (right[0] - left[0]) * f
        by = left[1] + (right[1] - left[1]) * f + 3
        seam = curve(peak, (bx, by), (f - 0.5) * -bulge * 0.6, 8)
        t.line(seam, fill=HIDE["d"])
        for (sx, sy) in seam[2:-1]:              # cross stitches
            t.line([(sx - 1.5, sy - 1), (sx + 1.5, sy + 1)], fill=OUT)


def crossed_poles(c, peak, spread, length):
    for sgn in (-1, 1):
        def fn(d, sgn=sgn):
            a = math.radians(-90 + sgn * spread)
            x1, y1 = peak[0] + math.cos(a) * length, peak[1] + math.sin(a) * length
            x0, y0 = peak[0] - math.cos(a) * 10, peak[1] - math.sin(a) * 10
            d.line([(x0, y0), (x1, y1)], fill=WOOD["b"], width=4)
        c.part(fn, [WOOD], dark=1, light=1)
    # rope binding
    c.top().rectangle([peak[0] - 3, peak[1] - 2, peak[0] + 2, peak[1] + 1], fill=HIDE_DARK["d"])


def torch(c, x, y_top, ground):
    def fn(d):
        d.rectangle([x - 2, y_top, x + 1, ground], fill=WOOD["b"])
        d.rectangle([x - 4, y_top - 2, x + 3, y_top + 3], fill=HIDE_DARK["b"])
    c.part(fn, [WOOD, HIDE_DARK], dark=1, light=1)

    def flame(d):
        d.polygon([(x - 5, y_top - 2), (x - 3, y_top - 10), (x, y_top - 16), (x + 2, y_top - 9), (x + 5, y_top - 2)],
                  fill=FLAME[2])
    c.part(flame, do_outline=True)
    t = c.top()
    t.polygon([(x - 3, y_top - 3), (x - 1, y_top - 10), (x + 3, y_top - 3)], fill=FLAME[1])
    t.polygon([(x - 1, y_top - 3), (x, y_top - 7), (x + 1, y_top - 3)], fill=FLAME[0])


# ───────────────────────── Goblin Hall ─────────────────────────

def goblin_hall():
    W, H = 288, 256
    G = 244          # ground line
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([18, G - 14, W - 18, G + 10], fill=SHADOW)

    # flags flying from the corner towers (behind everything else)
    flag(c, 42, 18, 130, 34, 0.0)
    flag(c, 246, 26, 130, 28, 1.7)

    # the great hide roof
    crossed_poles(c, (144, 34), 24, 34)
    hide_cone(c, (144, 30), (36, 158), (252, 158), 18, seams=4,
              patches=[(92, 98, 22, 16, HIDE_DARK), (170, 76, 16, 14, HIDE_PALE), (186, 120, 24, 16, HIDE_DARK),
                       (120, 132, 18, 12, HIDE_PALE)])
    # smoke hole flap
    def flap(d):
        d.polygon([(134, 46), (154, 46), (158, 62), (130, 62)], fill=HIDE_DARK["b"])
    c.part(flap, [HIDE_DARK], dark=2, light=1)

    # ring beam under the roof
    def beam(d):
        d.rectangle([40, 148, 248, 160], fill=LOG["b"])
    c.part(beam, [LOG], dark=2, light=1)
    t = c.top()
    for x in range(52, 248, 22):
        t.line([(x, 150), (x + 3, 158)], fill=LOG["d"])

    # corner towers: bundles of tall stakes with a lookout platform
    for x0 in (14, 238):
        for k in range(3):
            stake(c, x0 + k * 12, G - 2, 108 + (k % 2) * 6, 12, LOG if k % 2 == 0 else LOG_DARK)

        def plat(d, x0=x0):
            d.rectangle([x0 - 4, 132, x0 + 40, 140], fill=WOOD["b"])
        c.part(plat, [WOOD], dark=2, light=1)
        t = c.top()
        t.line([(x0 + 2, 141), (x0 + 34, 160)], fill=WOOD["d"], width=2)   # cross bracing
        t.line([(x0 + 34, 141), (x0 + 2, 160)], fill=WOOD["d"], width=2)
        skull(c, x0 + 18, 106, 6, horns=False)   # trophy skull on the middle stake

    # palisade front with the gate
    x = 50
    i = 0
    while x < 236:
        if 118 <= x + 6 <= 170:     # leave room for the gate
            x += 12
            continue
        top = 164 + (3 if i % 3 == 1 else 0) - (4 if i % 4 == 0 else 0)
        stake(c, x, G - 2, top, 12, LOG if i % 2 == 0 else LOG_DARK)
        x += 12
        i += 1

    # gate: heavy posts, lintel log, dark opening with a hide flap
    def gate_posts(d):
        d.rectangle([112, 168, 124, G - 2], fill=LOG["b"])
        d.rectangle([164, 168, 176, G - 2], fill=LOG["b"])
        d.polygon([(112, 168), (118, 158), (124, 168)], fill=LOG["b"])
        d.polygon([(164, 168), (170, 158), (176, 168)], fill=LOG["b"])
    c.part(gate_posts, [LOG], dark=2, light=1)

    def opening(d):
        d.rectangle([124, 186, 164, G - 2], fill=DOORWAY)
        d.ellipse([124, 174, 164, 200], fill=DOORWAY)
    c.part(opening, do_outline=True)

    def door_flap(d):
        d.polygon([(124, 186), (148, 182), (150, G - 6), (138, G - 2), (124, G - 2)], fill=HIDE["b"])
    c.part(door_flap, [HIDE], dark=2, light=1)
    t = c.top()
    for yy in range(192, G - 6, 8):
        t.point((140, yy), fill=OUT)

    def lintel(d):
        d.rectangle([104, 170, 184, 180], fill=LOG["b"])
    c.part(lintel, [LOG], dark=2, light=1)
    # banners either side of the gate, skull over it
    banner(c, 74, 186, 24, 40)
    banner(c, 190, 186, 24, 40)
    skull(c, 144, 168, 11)
    torch(c, 104, 196, G - 2)
    torch(c, 184, 196, G - 2)

    # spikes jutting out at the front corners
    for base, ang, ln in (((30, G - 6), -150, 26), ((46, G - 2), -160, 22), ((258, G - 6), -30, 26),
                          ((242, G - 2), -20, 22), ((96, G), -125, 18), ((192, G), -55, 18)):
        leaning_spike(c, base, ang, ln)
    return c.im


# ───────────────────────── Goblin Hut ─────────────────────────

def goblin_hut(variant=0):
    W, H = 128, 160
    G = 150
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([10, G - 9, W - 10, G + 7], fill=SHADOW)
    rng = random.Random(variant)

    if variant != 1:
        flag(c, 96, 10, 70, 18, variant * 1.3, skull=False)
    crossed_poles(c, (62, 30), 22, 20)

    # low log wall
    x = 22
    i = 0
    while x < 104:
        stake(c, x, G - 2, 92 + (i % 2) * 2, 9, LOG if i % 2 == 0 else LOG_DARK, tip=4)
        x += 9
        i += 1

    patches = [(40, 66, 12, 10, HIDE_DARK)] if variant != 2 else [(68, 58, 12, 10, HIDE_PALE)]
    hide_cone(c, (62, 26), (12, 108), (114, 108), 8, seams=2, patches=patches, rng=rng)

    def opening(d):
        d.rectangle([52, 122, 74, G - 2], fill=DOORWAY)
        d.ellipse([52, 114, 74, 130], fill=DOORWAY)
    c.part(opening)

    def door_flap(d):
        d.polygon([(52, 122), (64, 119), (65, G - 5), (52, G - 2)], fill=HIDE["b"])
    c.part(door_flap, [HIDE], dark=2, light=1)
    skull(c, 63, 106, 6, horns=(variant == 0))
    if variant == 1:
        banner(c, 84, 112, 12, 22)
        torch(c, 36, 118, G - 2)
    if variant == 2:
        leaning_spike(c, (22, G - 3), -150, 16, 4)
        leaning_spike(c, (104, G - 3), -30, 16, 4)
    return c.im


# ───────────────────────── preview ─────────────────────────

PHONE = 1.5
TC_SCALE, HOUSE_SCALE = 0.62, 0.42       # BuildingSpriteView.SCALES for TC and house
HALL_SCALE, HUT_SCALE = 0.55, 0.42


def render_preview(path):
    hall = goblin_hall()
    huts = [goblin_hut(v) for v in range(3)]
    tc = Image.open(os.path.join(BUILDINGS, "player", "castle.png")).convert("RGBA")
    house = Image.open(os.path.join(BUILDINGS, "player", "house1.png")).convert("RGBA")
    old_hut = Image.open(os.path.join(BUILDINGS, "enemy", "house1.png")).convert("RGBA")

    W, Hh = 1700, 980
    img = _grass(W, Hh)
    d = ImageDraw.Draw(img)
    _label(d, (12, 8), "Goblin Hall preview - top: in-game size on the phone (zoom 1); bottom: native pixels x2")

    def place(im, scale, cx, ground):
        z = scale * PHONE
        im2 = im.resize((round(im.width * z), round(im.height * z)), Image.NEAREST)
        img.alpha_composite(im2, (round(cx - im2.width / 2), round(ground - im2.height + 6 * PHONE)))
        return im2

    g = 330
    place(tc, TC_SCALE, 190, g); _label(d, (130, g + 14), "Town Center (player)")
    place(house, HOUSE_SCALE, 390, g); _label(d, (360, g + 14), "House")
    place(hall, HALL_SCALE, 680, g); _label(d, (630, g + 14), "Goblin Hall")
    for k, hx in enumerate((900, 1010, 1120)):
        place(huts[k], HUT_SCALE, hx, g)
    _label(d, (960, g + 14), "Goblin Huts (3 variants)")
    place(old_hut, HUT_SCALE, 1330, g); _label(d, (1260, g + 14), "old hut (tinted green in game)")
    # old hall placeholder sketch: a dark box like the current Polygon2D stand-in
    cx = 1500
    box = [(cx - 40 * PHONE, g - 50 * PHONE), (cx + 40 * PHONE, g - 50 * PHONE), (cx + 40 * PHONE, g), (cx - 40 * PHONE, g)]
    d.polygon(box, fill=(84, 76, 66, 255), outline=OUT)
    _label(d, (1440, g + 14), "old hall (placeholder)")

    # native close-ups
    y = 400
    _label(d, (12, y), "Native art x2 (288x256 hall, 128x160 huts)")
    big = hall.resize((hall.width * 2, hall.height * 2), Image.NEAREST)
    img.alpha_composite(big, (20, y + 20))
    x = 20 + big.width + 20
    for h in huts:
        hb = h.resize((h.width * 2, h.height * 2), Image.NEAREST)
        img.alpha_composite(hb, (x, y + 20 + big.height - hb.height))
        x += hb.width + 10
    img.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", help="write a preview sheet PNG to this path")
    ap.add_argument("--write", action="store_true", help="write goblin_hall.png / goblin_hut*.png into assets")
    args = ap.parse_args()
    if args.write:
        d = os.path.join(BUILDINGS, "enemy")
        goblin_hall().save(os.path.join(d, "goblin_hall.png"))
        for v in range(3):
            goblin_hut(v).save(os.path.join(d, "goblin_hut%d.png" % (v + 1)))
    if args.preview:
        render_preview(args.preview)
        print("preview:", args.preview)


if __name__ == "__main__":
    main()

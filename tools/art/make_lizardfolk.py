#!/usr/bin/env python3
"""Lizardfolk faction art PREVIEWS (issue #228). Nothing here is built into the game.

    python3 tools/art/make_lizardfolk.py                  # write the three preview sheets
    python3 tools/art/make_lizardfolk.py --out some/dir   # ... somewhere else

Writes into docs/previews/lizardfolk-228/ by default:
    lizardfolk_units.png      every class + the boss, idle / walk / attack / death frames, labelled rows
    lizardfolk_buildings.png  Sun-Step Temple (main base), Stilt Hut, Serpent Totem & Egg Nest
    lizardfolk_mock.png       in-game-scale mock scene on the game's grass tiles + a 2x zoom

Everything is drawn from simple shapes in the same way as tools/art/make_goblins.py and
make_goblin_hall.py (192 px unit frames, feet at y=136, facing right, 1 px navy outline around
every part, light from the upper left). Only the Tiny Swords ground tiles and the existing
villager / knight / goblin sprites already in the repo are used, as the mock's background and
for comparison.

Units:
    Scaleguard       spear + turtle-shell shield, red head crest (melee)
    Dartfang         blowgun skirmisher, teal scales, yellow frill + feather (ranged)
    Swamp Seer       moss robe, bird-skull mask, jade-orb staff (healer / caster)
    Croc Brute       big crocodile bruiser, stone maul, back scutes (heavy melee)
    Croc King (boss) huge crocodile in a gold feather headdress and collar, obsidian-edged war club
Buildings:
    Sun-Step Temple  stepped mossy jungle temple with a thatched shrine (main base, like the Goblin Hall)
    Stilt Hut        reed hut on stilts over swamp water (house, like the goblin hut)
    Serpent Totem    carved serpent pole guarding a reed nest of eggs (hatchery / spawn point)
"""
import argparse
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_goblins import (FS, FEET_Y, CX, OUT, SHADOW, SMEAR, EYE, TOOTH, pal, shade, outline,  # noqa: E402
                          Frame, along, _grass, WOOD, LEATHER, BONE, GOLD, FEATHER, CAPE)
from make_goblin_hall import Canvas, curve, torch, FLAME, DOORWAY  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
UNITS = os.path.join(ROOT, "assets", "sprites", "units")
TILES = os.path.join(ROOT, "assets", "tilesets", "ts_iso_ground.png")
DEFAULT_OUT = os.path.join(ROOT, "docs", "previews", "lizardfolk-228")

# ───────────────────────── palettes ─────────────────────────
SCALE_G = pal((134, 204, 122), (80, 158, 94), (46, 110, 76))       # Scaleguard green (bluer than goblin)
SCALE_T = pal((122, 200, 190), (66, 152, 152), (38, 102, 114))     # Dartfang teal
SCALE_S = pal((166, 176, 100), (124, 136, 72), (84, 96, 58))       # Swamp Seer muddy olive
CROC = pal((140, 156, 98), (100, 116, 70), (66, 80, 54))           # Croc Brute olive
CROC_K = pal((116, 160, 112), (72, 118, 86), (44, 80, 66))         # Croc King deep green
BELLY = pal((246, 234, 174), (222, 204, 140), (176, 154, 104))
SHELL = pal((184, 164, 98), (138, 118, 68), (94, 80, 52))
OBSID = pal((132, 120, 158), (76, 68, 100), (44, 40, 64))
STONE = pal((206, 204, 182), (160, 160, 138), (110, 114, 100))
STONE_D = pal((170, 170, 150), (128, 130, 112), (90, 94, 84))
REED = pal((236, 216, 140), (200, 172, 98), (150, 124, 72))
REED_D = pal((208, 180, 110), (166, 136, 78), (118, 94, 60))
MOSS = pal((142, 190, 86), (96, 148, 64), (62, 104, 54))
JADE = pal((136, 234, 200), (52, 184, 152), (30, 122, 112))
FRILL = pal((254, 176, 92), (230, 116, 62), (166, 66, 52))
CREST = pal((240, 100, 84), (198, 58, 58), (140, 40, 50))
BANNER_T = pal((96, 196, 186), (44, 146, 146), (30, 96, 106))
EGG = pal((252, 248, 228), (228, 222, 190), (178, 170, 138))
WATER = (64, 120, 120, 255)
WATER_L = (104, 162, 150, 255)
MOUTH = (118, 40, 56, 255)
GLOW_T = (126, 244, 224)

KIN_PALS = [SCALE_G, SCALE_T, SCALE_S, CROC, CROC_K]


# ───────────────────────── the lizard body ─────────────────────────

class Pose:
    def __init__(self, **kw):
        self.bob = 0.0
        self.lean = 0.0
        self.legs = (0.0, 0.0, 0.0, 0.0)   # back dx, back lift, front dx, front lift
        self.hand = (10.0, -12.0)
        self.wang = -70.0
        self.back_hand = (-9.0, -10.0)
        self.tail = 0.0                    # tail-tip sway (body units, +down)
        self.mouth = 0.0                   # 0 closed .. 1 wide open
        self.smear = None                  # (from_ang, to_ang) swing trail
        self.thrust = False                # spear thrust streak
        self.glow = 0.0
        self.dart = None                   # blowgun dart distance past the tube end
        self.puff = 0.0
        self.__dict__.update(kw)


class Lizard:
    """kind: guard | dart | seer | brute | king"""
    SCALE = {"guard": 1.55, "dart": 1.45, "seer": 1.5, "brute": 1.95, "king": 2.55}
    SKIN = {"guard": SCALE_G, "dart": SCALE_T, "seer": SCALE_S, "brute": CROC, "king": CROC_K}

    def __init__(self, kind):
        self.kind = kind
        self.s = self.SCALE[kind]
        self.skin = self.SKIN[kind]
        self.croc = kind in ("brute", "king")

    # ── weapons ──────────────────────────────────────────────
    def draw_weapon(self, f, p):
        h, a = p.hand, p.wang
        k = self.kind
        if k == "guard":            # spear with an obsidian leaf blade and a red tuft
            if p.thrust:
                layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
                d = ImageDraw.Draw(layer)
                pts = [along(h, a, 6, -2.4), along(h, a, 38, 0), along(h, a, 6, 2.4)]
                d.polygon([tuple(round(v) for v in f.T(*q)) for q in pts], fill=SMEAR + (150,))
                f.im.alpha_composite(layer)
            f.begin()
            f.poly([along(h, a, -10, -0.9), along(h, a, 26, -0.9), along(h, a, 26, 0.9), along(h, a, -10, 0.9)],
                   WOOD["b"])
            f.end([WOOD])
            f.begin()
            f.poly([along(h, a, 25, 0), along(h, a, 28, -2.4), along(h, a, 34, 0), along(h, a, 28, 2.4)], OBSID["b"])
            f.end([OBSID])
            f.begin()
            f.poly([along(h, a, 23.5, 0.6), along(h, a, 21, 4.5), along(h, a, 19, 4.0), along(h, a, 22.5, 0.6)],
                   CREST["b"])
            f.end([CREST])
            f.d = ImageDraw.Draw(f.im)
            f.line([along(h, a, 24.5, -1.2), along(h, a, 24.5, 1.2)], LEATHER["d"], 0.9)
        elif k == "dart":           # bamboo blowgun
            f.begin()
            f.poly([along(h, a, -5, -1.0), along(h, a, 24, -1.0), along(h, a, 24, 1.0), along(h, a, -5, 1.0)],
                   REED["b"])
            f.end([REED])
            f.d = ImageDraw.Draw(f.im)
            for u in (4, 12, 20):
                f.line([along(h, a, u, -0.9), along(h, a, u, 0.9)], REED["d"], 0.6)
            f.begin()
            f.ellipse(*along(h, a, -5, 0), 1.6, 1.6, BONE["b"])
            f.end([BONE])
            end = along(h, a, 24, 0)
            if p.puff > 0:
                layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
                d = ImageDraw.Draw(layer)
                for du, dv, r in ((1.5, 0, 2.2), (3.2, -1.6, 1.6), (3.0, 1.8, 1.4)):
                    cx, cy = f.T(*along(h, a, 24 + du * (0.6 + p.puff), dv * (0.6 + p.puff)))
                    rr = r * f.s * (0.5 + p.puff * 0.6)
                    d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=(240, 246, 232, int(200 * p.puff)))
                f.im.alpha_composite(layer)
            if p.dart is not None:      # the dart in flight: thin shaft + red fletching
                f.begin()
                f.line([along(h, a, 24 + p.dart, 0), along(h, a, 30 + p.dart, 0)], BONE["b"], 0.7)
                f.poly([along(h, a, 23 + p.dart, -1.3), along(h, a, 25.5 + p.dart, 0), along(h, a, 23 + p.dart, 1.3)],
                       FEATHER["b"])
                f.end([BONE, FEATHER])
            del end
        elif k == "seer":           # staff with a jade orb held in two claws
            top = (h[0] + 3.0, h[1] - 22)
            bot = (h[0] - 1.0, h[1] + 11)
            f.begin()
            f.line([bot, top], WOOD["b"], 2.0)
            f.end([WOOD])
            f.d = ImageDraw.Draw(f.im)
            for t in (0.25, 0.45, 0.65):      # vine wrapped around the staff
                x = bot[0] + (top[0] - bot[0]) * t
                y = bot[1] + (top[1] - bot[1]) * t
                f.line([(x - 1.2, y + 0.4), (x + 1.2, y - 0.9)], MOSS["d"], 0.7)
            f.begin()
            f.line([top, (top[0] - 3.5, top[1] - 4.5)], WOOD["b"], 1.1)
            f.line([top, (top[0] + 3.5, top[1] - 4.5)], WOOD["b"], 1.1)
            f.end([WOOD])
            f.begin()
            f.ellipse(top[0], top[1] - 4.2, 3.0, 3.0, JADE["b"])
            f.end([JADE])
            f.begin()   # reed charms hanging off the head
            f.poly([(top[0] - 1, top[1] + 1), (top[0] - 4.5, top[1] + 8), (top[0] - 2.5, top[1] + 8.5)], FEATHER["b"])
            f.poly([(top[0] + 0.5, top[1] + 1), (top[0] - 1.5, top[1] + 9), (top[0] + 0.5, top[1] + 9)], JADE["b"])
            f.end([FEATHER, JADE])
            if p.glow > 0:
                self.draw_glow(f, (top[0], top[1] - 4.2), p.glow)
        elif k == "brute":          # stone maul
            L = 18
            f.begin()
            f.poly([along(h, a, -3, -1.3), along(h, a, L, -1.3), along(h, a, L, 1.3), along(h, a, -3, 1.3)], WOOD["b"])
            f.end([WOOD])
            f.begin()
            f.poly([along(h, a, L - 6, -4.8), along(h, a, L + 2.5, -4.2), along(h, a, L + 3, 4.2), along(h, a, L - 6, 4.8)],
                   STONE["b"])
            f.end([STONE])
            f.d = ImageDraw.Draw(f.im)
            f.line([along(h, a, L - 3, -4.4), along(h, a, L - 3, 4.4)], LEATHER["d"], 0.9)
            f.line([along(h, a, L - 1, -4.3), along(h, a, L - 1, 4.3)], LEATHER["d"], 0.9)
            f.pixel(*along(h, a, L + 0.5, -2.5), STONE["d"])
        elif k == "king":           # obsidian-edged war club (wide wooden paddle)
            L = 25
            if p.smear:
                self.draw_smear(f, p, L)
            f.begin()
            f.poly([along(h, a, -4, -1.2), along(h, a, 8, -1.3), along(h, a, 8, 1.3), along(h, a, -4, 1.2)], WOOD["b"])
            f.end([WOOD])
            f.begin()   # obsidian teeth (behind the paddle so the outline frames them)
            for u in range(10, L, 3):
                for sg in (-1, 1):
                    f.poly([along(h, a, u - 1.2, sg * 2.4), along(h, a, u + 0.3, sg * 4.6), along(h, a, u + 1.4, sg * 2.4)],
                           OBSID["b"])
            f.poly([along(h, a, L, -1.5), along(h, a, L + 3.5, 0), along(h, a, L, 1.5)], OBSID["b"])
            f.end([OBSID])
            f.begin()
            f.poly([along(h, a, 7, -1.6), along(h, a, 10, -2.9), along(h, a, L - 1, -2.9), along(h, a, L + 1, -1.2),
                    along(h, a, L + 1, 1.2), along(h, a, L - 1, 2.9), along(h, a, 10, 2.9), along(h, a, 7, 1.6)],
                   WOOD["b"])
            f.end([WOOD])
            f.d = ImageDraw.Draw(f.im)
            for u in (13, 19):       # painted bands
                f.line([along(h, a, u, -2.2), along(h, a, u, 2.2)], CREST["d"], 0.8)
            f.begin()
            f.ellipse(*along(h, a, -4.5, 0), 1.9, 1.9, GOLD["b"])
            f.end([GOLD])
        if k == "brute" and p.smear:
            pass

    def draw_smear(self, f, p, L):
        a0, a1 = max(p.smear[0], -60), p.smear[1]
        layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        steps = 10
        outer = [f.T(*along(p.hand, a0 + (a1 - a0) * i / steps, L + 3, 0)) for i in range(steps + 1)]
        inner = [f.T(*along(p.hand, a0 + (a1 - a0) * i / steps, L - 6 + 5 * i / steps, 0)) for i in range(steps, -1, -1)]
        d.polygon([tuple(map(round, q)) for q in outer + inner], fill=SMEAR + (190,))
        f.im.alpha_composite(layer)

    def draw_glow(self, f, c, g):
        layer = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
        d = ImageDraw.Draw(layer)
        cx, cy = f.T(*c)
        for r, al in ((7.5, 60), (5.5, 110), (3.5, 170)):
            rr = r * f.s * (0.6 + 0.6 * g)
            d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=GLOW_T + (int(al * min(1.0, g + 0.2)),))
        n = max(1, round(f.s))
        for i in range(4):    # rising healing "+" motes
            ang = i * math.pi / 2 + g * 1.1
            rr = (6 + 7 * g) * f.s
            sx, sy = cx + math.cos(ang) * rr, cy + math.sin(ang) * rr - g * 4 * f.s
            d.rectangle([sx - n * 1.5, sy - n * 0.5, sx + n * 1.5, sy + n * 0.5], fill=(226, 255, 240, 230))
            d.rectangle([sx - n * 0.5, sy - n * 1.5, sx + n * 0.5, sy + n * 1.5], fill=(226, 255, 240, 230))
        f.im.alpha_composite(layer)

    # ── body ─────────────────────────────────────────────────
    def frame(self, p, with_shadow=True, parts="all"):
        """parts: all | tail (only the tail) | notail (everything but the tail), used by the death fall"""
        f = Frame(self.s)
        sk = self.skin
        k = self.kind
        b, ln = p.bob, p.lean
        if with_shadow:
            f.shadow(15 if not self.croc else 17)

        if k == "king":     # feather cape behind everything
            f.begin()
            f.poly([(-4 + ln, -24 + b), (5 + ln, -24 + b), (2, -8 + b), (-10, -3), (-16, -5 + b), (-13, -12 + b)],
                   CAPE["b"])
            f.end([CAPE])
            f.d = ImageDraw.Draw(f.im)
            for i, (x, y) in enumerate(((-12, -6), (-8, -5), (-4, -7), (-14, -9), (-10, -10))):
                f.line([(x, y + b), (x + 1.5, y - 3 + b)], (JADE if i % 2 else GOLD)["b"], 0.9)

        if parts == "notail":
            return self._body(f, p, b, ln)
        # tail
        T = 32 if self.croc else 27
        ts = p.tail
        f.begin()
        f.poly([(-2 + ln * 0.3, -20 + b), (-11, -16 + b * 0.6 + ts * 0.2), (-T * 0.68, -9 + ts * 0.6),
                (-T, -2.5 + ts), (-T + 1.5, -0.6 + ts), (-T * 0.6, -3 + ts * 0.5), (-9, -4.5 + b * 0.4),
                (-1, -7 + b)], sk["b"])
        if self.croc:       # scutes along the tail
            for i in range(5):
                t = 0.18 + i * 0.16
                x = -2 - (T - 2) * t
                y = -20 + (17.5) * t + ts * t
                f.poly([(x + 1.6, y + 0.3), (x - 0.2, y - 2.6 + t), (x - 1.8, y + 0.6)], sk["b"])
        f.end([sk])
        if parts == "tail":
            return f.im
        return self._body(f, p, b, ln)

    def _body(self, f, p, b, ln):
        sk = self.skin
        k = self.kind
        behind = self.croc and p.wang < -95
        if behind:
            self.draw_front_arm(f, p, b, ln)
        # back arm
        f.begin()
        f.line([(-5 + ln, -17 + b), p.back_hand], sk["d"], 3.0 if not self.croc else 3.6)
        f.end()

        # legs
        thick = 1.25 if self.croc else 1.0
        for i, x in ((0, -3.5), (2, 3.2)):
            dx, lift = p.legs[i], p.legs[i + 1]
            col = sk["b"] if i else sk["d"]
            f.begin()
            f.ellipse(x + dx * 0.6, -8 + b * 0.5, 3.4 * thick, 3.6, col)
            f.rect(x - 1.6 * thick + dx, -8 + b * 0.5, x + 1.6 * thick + dx, -1 - lift, col)
            f.ellipse(x + 1.6 + dx, -1.5 - lift, 3.4 * thick, 1.7, col)
            f.end([sk])
            f.d = ImageDraw.Draw(f.im)
            f.pixel(x + 4.4 * thick + dx, -1.8 - lift, TOOTH, 1.0)
            f.pixel(x + 3.0 * thick + dx, -0.9 - lift, TOOTH, 1.0)

        # torso
        tw = 11.5 if self.croc else 9.5
        f.begin()
        if k == "seer":     # moss robe down to the ankles with a reed fringe
            f.poly([(-8 + ln, -23 + b), (8 + ln, -23 + b), (11, -3), (7, -1.5), (3, -3), (-1, -1.5), (-5, -3),
                    (-9, -1.5), (-11, -3)], MOSS["b"])
        f.ellipse(ln, -15 + b, tw, 9.8 if not self.croc else 10.5, sk["b"])
        f.ellipse(ln + tw * 0.42, -14 + b, tw * 0.52, 7.6, BELLY["b"])
        if k == "seer":
            f.ellipse(ln + 1, -15 + b, 9.5, 8.8, MOSS["b"])
        f.end([sk, BELLY, MOSS])
        f.d = ImageDraw.Draw(f.im)
        for yy in (-18, -15, -12):       # belly scale bands
            f.line([(ln + tw * 0.18, yy + b), (ln + tw * 0.86, yy + b + 0.3)], BELLY["d"], 0.55)

        if k in ("guard", "brute", "king", "dart"):
            f.begin()   # loincloth / kilt
            cloth = {"guard": LEATHER, "brute": LEATHER, "king": CAPE, "dart": REED}[k]
            f.poly([(-8, -11 + b), (9, -11 + b), (8, -5), (5, -7), (2, -4), (-1, -7), (-4, -4.5), (-7, -7)], cloth["b"])
            f.end([cloth])
            f.begin()
            f.rect(-tw + 1 + ln * 0.5, -12.6 + b, tw - 0.5 + ln * 0.5, -10.4 + b, LEATHER["d"] if k != "king" else GOLD["b"])
            f.end([GOLD] if k == "king" else (), do_outline=(k == "king"))
        if k == "dart":     # bandolier with darts
            f.d = ImageDraw.Draw(f.im)
            f.line([(-5 + ln, -22 + b), (6 + ln, -11 + b)], LEATHER["d"], 1.1)
            for t in (0.25, 0.5, 0.75):
                x, y = -5 + ln + 11 * t, -22 + b + 11 * t
                f.line([(x, y), (x - 1, y - 2.4)], FEATHER["b"], 0.6)
        if k == "brute":    # tooth necklace
            f.begin()
            for i, x in enumerate((-2, 1.5, 5, 8.5)):
                f.poly([(x - 1 + ln, -22 + b + (1 if i in (1, 2) else 0)), (x + 1 + ln, -22 + b + (1 if i in (1, 2) else 0)),
                        (x + ln, -18.5 + b + (1 if i in (1, 2) else 0))], BONE["b"])
            f.end([BONE])
        if k == "seer":     # shell necklace
            f.begin()
            for i, x in enumerate((-3, 0, 3, 6)):
                f.ellipse(x + ln, -20 + b + (1 if i in (1, 2) else 0), 1.2, 1.3, (JADE if i % 2 else BONE)["b"])
            f.end([BONE, JADE])
        if k == "guard":    # turtle-shell shield on the far arm, carried in front of the body
            sx, sy = 6 + ln, -15 + b
            f.begin()
            f.ellipse(sx, sy, 5.4, 8.4, SHELL["b"])
            f.end([SHELL])
            f.d = ImageDraw.Draw(f.im)
            f.poly([(sx - 2, sy - 3), (sx + 2, sy - 3), (sx + 3, sy), (sx + 2, sy + 3), (sx - 2, sy + 3), (sx - 3, sy)],
                   SHELL["d"])
            f.poly([(sx - 1.3, sy - 2.2), (sx + 1.3, sy - 2.2), (sx + 2, sy), (sx + 1.3, sy + 2.2), (sx - 1.3, sy + 2.2),
                    (sx - 2, sy)], SHELL["l"])
            for ang in (-90, -30, 30, 90, 150, 210):
                r = math.radians(ang)
                f.line([(sx + math.cos(r) * 2.8, sy + math.sin(r) * 3.2), (sx + math.cos(r) * 4.8, sy + math.sin(r) * 7.6)],
                       SHELL["d"], 0.6)
        if self.croc:       # scutes down the back
            f.begin()
            for i, (x, y) in enumerate(((-6, -24), (-9.5, -20), (-11.5, -15.5))):
                f.poly([(x + 2, y + b + 1), (x - 1.2, y - 2.8 + b), (x - 1.6, y + 1.8 + b)], sk["b"])
            f.end([sk])
        if k == "king":     # gold collar with jade stones
            f.begin()
            f.poly([(-6 + ln, -24.5 + b), (8 + ln, -24.5 + b), (10 + ln, -20 + b), (4 + ln, -17.5 + b),
                    (-4 + ln, -18.5 + b), (-7 + ln, -21 + b)], GOLD["b"])
            f.end([GOLD])
            f.d = ImageDraw.Draw(f.im)
            for x in (-2, 2, 6):
                f.ellipse(x + ln, -20.8 + b, 1.0, 1.0, JADE["b"])

        self.draw_head(f, p, 3 + ln + (1 if self.croc else 0), -30 + b - (1 if self.croc else 0))

        if not behind:
            self.draw_front_arm(f, p, b, ln)
        return f.im

    def draw_head(self, f, p, hx, hy):
        sk = self.skin
        k = self.kind
        L = 19 if self.croc else 14
        mo = p.mouth
        # headgear that sits behind the head
        if k == "guard":
            f.begin()
            f.poly([(hx - 7, hy - 3), (hx - 8, hy - 10), (hx - 4.5, hy - 7), (hx - 3, hy - 13), (hx - 0.5, hy - 7.5),
                    (hx + 1.5, hy - 11), (hx + 3, hy - 6)], CREST["b"])
            f.end([CREST])
        elif k == "dart":
            f.begin()
            f.poly([(hx - 6, hy - 4), (hx - 13, hy - 16), (hx - 10, hy - 16.5), (hx - 3, hy - 6)], JADE["b"])
            f.poly([(hx - 8, hy - 1), (hx - 13, hy - 7), (hx - 11, hy - 1), (hx - 13, hy + 2), (hx - 6, hy + 4)], FRILL["b"])
            f.end([JADE, FRILL])
        elif k == "seer":
            f.begin()
            f.poly([(hx - 5, hy - 5), (hx - 12, hy - 17), (hx - 8.5, hy - 17), (hx - 2, hy - 7)], FEATHER["b"])
            f.poly([(hx - 3, hy - 6), (hx - 5, hy - 20), (hx - 2, hy - 19), (hx, hy - 7)], JADE["b"])
            f.end([FEATHER, JADE])
        elif k == "king":   # the feather headdress fan
            f.begin()
            cols = [CREST, JADE, GOLD, CREST, JADE, GOLD, CREST]
            for i, ang in enumerate(range(-165, -59, 17)):
                base = (hx - 1, hy - 6)
                ln = 15 - abs(ang + 115) * 0.06
                tip = along(base, ang, ln, 0)
                f.poly([along(base, ang, 2, -1.2), along(base, ang, ln * 0.6, -2.4), tip,
                        along(base, ang, ln * 0.6, 2.4), along(base, ang, 2, 1.2)], cols[i]["b"])
            f.end([CREST, JADE, GOLD])
            f.d = ImageDraw.Draw(f.im)
            for i, ang in enumerate(range(-165, -59, 17)):
                base = (hx - 1, hy - 6)
                f.line([along(base, ang, 4, 0), along(base, ang, 11, 0)], OUT, 0.5)

        # open mouth interior
        if mo > 0:
            f.begin()
            f.poly([(hx + 1, hy + 1.5), (hx + L - 1, hy - 1 - mo * 2), (hx + L - 2, hy + 3 + mo * 3), (hx + 1, hy + 5)],
                   MOUTH)
            f.end(do_outline=False)
        # lower jaw
        f.begin()
        f.poly([(hx - 3, hy + 1.5), (hx + L - 2, hy + 2.2 + mo * 3), (hx + L - 3, hy + 4.6 + mo * 3.6),
                (hx + 2, hy + 6.8)], sk["b"])
        f.poly([(hx, hy + 5.4), (hx + L - 4, hy + 4.0 + mo * 3.4), (hx + L - 3.4, hy + 4.6 + mo * 3.6),
                (hx + 2, hy + 6.8)], BELLY["b"])
        f.end([sk, BELLY])
        # cranium + upper snout
        f.begin()
        f.ellipse(hx, hy, 8, 7.5, sk["b"])
        if self.croc:
            f.poly([(hx, hy - 6.5), (hx + 6, hy - 5), (hx + L - 3, hy - 2.6 - mo * 1.5), (hx + L, hy - 1.2 - mo * 2),
                    (hx + L, hy + 1.6 - mo * 2), (hx + 2, hy + 2.6)], sk["b"])
            f.ellipse(hx + 4, hy - 5.2, 3.4, 2.8, sk["b"])         # raised eye bump
            f.ellipse(hx + L - 2, hy - 1.6 - mo * 2, 2.2, 1.6, sk["b"])   # nostril bump
        else:
            f.poly([(hx - 1, hy - 6.5), (hx + 5, hy - 6), (hx + L - 3, hy - 3 - mo * 1.5), (hx + L, hy - 1 - mo * 2),
                    (hx + L, hy + 1.5 - mo * 2), (hx + 2, hy + 2.6)], sk["b"])
        f.end([sk])
        f.d = ImageDraw.Draw(f.im)
        if self.croc or mo > 0:   # teeth along the upper jaw
            n = 5 if self.croc else 2
            for i in range(n):
                t = (i + 0.5) / n
                x = hx + 4 + (L - 7) * t
                y = hy + 2.5 - (2.5 + mo * 2) * t + (0.2 if self.croc else 0)
                f.poly([(x - 0.7, y), (x + 0.7, y), (x, y + 1.7)], TOOTH)
            if self.croc and mo == 0:   # a croc tooth poking up from the lower jaw too
                f.poly([(hx + L - 5, hy + 2.6), (hx + L - 3.8, hy + 2.6), (hx + L - 4.4, hy + 0.8)], TOOTH)
        if mo == 0:
            f.line([(hx + 1, hy + 2.6), (hx + L - 1, hy + 1.3)], OUT, 0.7)
        # eye with a slit pupil and an angry brow
        ex, ey = (hx + 4, hy - 4.6) if self.croc else (hx + 3.5, hy - 3)
        f.ellipse(ex, ey, 2.2, 1.9, EYE)
        f.rect(ex + 0.3, ey - 1.5, ex + 0.3 + max(0.8, 1.0 / self.s * 1.4), ey + 1.5, OUT)
        f.line([(ex - 2.5, ey - 3.0), (ex + 2.8, ey - 1.6)], OUT, 0.9)
        f.pixel(hx + L - 1.6, hy - 2 - mo * 2, OUT, 1.0)       # nostril
        if not self.croc:
            f.line([(hx - 3, hy + 1), (hx - 1, hy + 3)], sk["d"], 0.5)   # cheek scale line

        # headgear on top of the head
        if k == "seer":     # bird-skull mask over the crown
            f.begin()
            f.ellipse(hx - 0.5, hy - 5, 6, 3.6, BONE["b"])
            f.poly([(hx + 3, hy - 7), (hx + 11, hy - 4.6), (hx + 4, hy - 3)], BONE["b"])
            f.end([BONE])
            f.d = ImageDraw.Draw(f.im)
            f.ellipse(hx + 1.5, hy - 5.4, 1.2, 1.0, OUT)
        elif k == "dart":   # leather headband
            f.begin()
            f.poly([(hx - 7.5, hy - 2), (hx - 6, hy - 5.5), (hx + 5, hy - 6.6), (hx + 6, hy - 5), (hx - 6.5, hy - 0.5)],
                   LEATHER["b"])
            f.end([LEATHER])
        elif k == "king":   # gold band + jade in front of the headdress
            f.begin()
            f.poly([(hx - 7, hy - 4), (hx - 6, hy - 8), (hx + 3, hy - 9), (hx + 7, hy - 7.5), (hx + 7, hy - 5.5),
                    (hx - 6, hy - 2)], GOLD["b"])
            f.end([GOLD])
            f.begin()
            f.ellipse(hx + 1.5, hy - 7, 1.6, 1.6, JADE["b"])
            f.end([JADE])

    def draw_front_arm(self, f, p, b, ln):
        sk = self.skin
        sh = (5 + ln, -18 + b)
        if p.smear and self.kind == "brute":
            self.draw_smear(f, p, 19)
        self.draw_weapon(f, p)
        f.begin()
        f.line([sh, p.hand], sk["b"], 3.2 if not self.croc else 3.8)
        f.ellipse(p.hand[0], p.hand[1], 2.3, 2.3, sk["b"])
        f.end([sk])
        f.d = ImageDraw.Draw(f.im)
        f.pixel(p.hand[0] + 1.6, p.hand[1] - 1.4, TOOTH, 0.9)   # claw
        if self.kind in ("guard", "brute"):     # bone shoulder plate
            f.begin()
            f.poly([(sh[0] - 3.5, sh[1] + 0.5), (sh[0] - 2, sh[1] - 4), (sh[0] + 3, sh[1] - 4.5), (sh[0] + 4.5, sh[1]),
                    (sh[0] + 3, sh[1] + 2)], BONE["b"])
            f.end([BONE])
        if self.kind == "king":
            f.begin()
            f.ellipse(sh[0] + 0.5, sh[1], 4.4, 3.4, GOLD["b"])
            f.end([GOLD])
            f.begin()   # gold arm ring
            mx, my = (sh[0] + p.hand[0]) / 2, (sh[1] + p.hand[1]) / 2
            f.ellipse(mx, my, 2.3, 2.3, GOLD["b"])
            f.end([GOLD])

    # ── animations ───────────────────────────────────────────
    def rest(self):
        """weapon angle + hand while standing"""
        return {"guard": ((10, -12), -78), "dart": ((9, -12), -62), "seer": ((12, -11), -80),
                "brute": ((11, -11), -38), "king": ((12, -11), -40)}[self.kind]

    def anims(self):
        A = {}
        hand0, w0 = self.rest()
        idle_bob = [0, 0, -0.5, -1, -1, -0.5, 0, 0]
        seer = self.kind == "seer"
        A["idle"] = [self.frame(Pose(bob=idle_bob[i], hand=(hand0[0], hand0[1] + idle_bob[i]),
                                     back_hand=(-9, -10 + idle_bob[i]), wang=w0,
                                     tail=1.2 * math.sin(i / 8 * 2 * math.pi),
                                     mouth=0.25 if (i == 5 and self.croc) else 0,
                                     glow=(0.35 + 0.15 * math.sin(i / 8 * 2 * math.pi)) if seer else 0))
                     for i in range(8)]
        walk = []
        for i in range(6):
            t = i / 6 * 2 * math.pi
            bob = -abs(math.sin(t)) * 1.3
            legs = (-3 * math.sin(t), max(0, -math.cos(t)) * 2.3, 3 * math.sin(t), max(0, math.cos(t)) * 2.3)
            walk.append(self.frame(Pose(bob=bob, lean=1.2, legs=legs,
                                        hand=(hand0[0] + math.sin(t) * 1.2, hand0[1] - 1 + bob),
                                        back_hand=(-8 - math.sin(t) * 2, -10 + bob), wang=w0 + 6,
                                        tail=2.0 * math.sin(t + 1.2), glow=0.3 if seer else 0)))
        A["walk"] = walk
        A["attack"] = [self.frame(p) for p in self.attack_poses()]
        A["death"] = self.death()
        return A

    def attack_poses(self):
        k = self.kind
        st = dict(legs=(-1, 0, 1.5, 0))
        if k == "guard":    # spear thrust
            return [Pose(hand=(6, -15), wang=-20, lean=-1, **st),
                    Pose(hand=(1, -15), wang=-4, lean=-1.5, back_hand=(-6, -12), **st),
                    Pose(hand=(17, -14), wang=-2, lean=2.5, thrust=True, mouth=0.7, tail=1.5, **st),
                    Pose(hand=(15, -13), wang=2, lean=2, mouth=0.4, tail=1, **st),
                    Pose(hand=(10, -13), wang=-40, lean=0.5, **st)]
        if k == "dart":     # raise the blowgun under the snout, puff, the dart flies
            aim = dict(hand=(11, -26), wang=-6, lean=0.5, back_hand=(3, -22))
            return [Pose(hand=(9, -17), wang=-35, **st),
                    Pose(**aim, **st),
                    Pose(**aim, puff=1.0, dart=2, **st),
                    Pose(**aim, puff=0.6, dart=14, **st),
                    Pose(**aim, puff=0.25, dart=28, **st),
                    Pose(hand=(9, -14), wang=-45, **st)]
        if k == "seer":     # healing cast
            seq = [((12, -11), 0.4, 0, 0), ((12, -16), 0.6, -1, 0), ((13, -20), 0.85, -1.5, 0.5),
                   ((16, -18), 1.0, 1.5, 0.8), ((16, -15), 0.8, 2, 0.5), ((13, -12), 0.5, 0.5, 0)]
            return [Pose(hand=h, glow=g, lean=ln, mouth=m) for h, g, ln, m in seq]
        # brute + king: overhead smash with a roar
        return [Pose(hand=(4, -25), wang=-130, lean=-1, mouth=0.3, **st),
                Pose(hand=(7, -27), wang=-100, lean=-1.5, mouth=1.0, tail=-1, **st),
                Pose(hand=(14, -15), wang=5, lean=2, smear=(-100, 5), mouth=1.0, tail=1.5, **st),
                Pose(hand=(13, -10), wang=38, lean=2, smear=(-40, 38), mouth=0.6, tail=2, **st),
                Pose(hand=(12, -12), wang=-20, lean=1, mouth=0, **st)]

    def death(self):
        hand0, w0 = self.rest()
        frames = []
        recoil = Pose(lean=-2, bob=0.5, hand=(hand0[0] - 3, hand0[1] - 3), back_hand=(-12, -14), wang=w0 - 15,
                      mouth=0.8, tail=-1)
        # the weapon drops forward so it ends up lying on the ground next to the body
        fall = Pose(lean=-1.5, hand=(9, -9), back_hand=(-12, -12), wang=100, mouth=0.5,
                    legs=(1.5, 1, -1.5, 1.5))
        frames.append(self.frame(recoil))
        body = self.frame(fall, with_shadow=False, parts="notail")
        tail = self.frame(fall, with_shadow=False, parts="tail")
        pivot = (FS // 2 + CX, FS // 2 + FEET_Y - 10 * self.s)
        big = Image.new("RGBA", (FS * 2, FS * 2), (0, 0, 0, 0))
        big.alpha_composite(body, (FS // 2, FS // 2))

        def fallen(ang):
            # the body falls backwards over its tail; the tail stays flat on the ground
            r = Image.new("RGBA", (FS * 2, FS * 2), (0, 0, 0, 0))
            r.alpha_composite(tail, (FS // 2, FS // 2))
            r.alpha_composite(big.rotate(ang, resample=Image.NEAREST, center=pivot))
            return r
        # one horizontal slide, spread over the fall, so the lying body ends up centred in the frame
        bb_end = fallen(90).getbbox()
        slide = (FS // 2 + CX) - (bb_end[0] + bb_end[2]) / 2
        for ang, fade in ((22, 1.0), (52, 1.0), (80, 1.0), (90, 1.0), (90, 0.55)):
            r = fallen(ang)
            bb = r.getbbox()
            dx = -FS // 2 + slide * ang / 90
            # once lying, never sink below the ground line (mid-fall the dropped weapon may poke past it)
            dy = -FS // 2 + (min(0, (FS // 2 + FEET_Y + 3) - bb[3]) if ang >= 80 else 0)
            out = Image.new("RGBA", (FS, FS), (0, 0, 0, 0))
            dsh = ImageDraw.Draw(out)
            wdt = 13 * self.s * (1 + 0.5 * ang / 90)
            dsh.ellipse([CX - wdt, FEET_Y - 3.5 * self.s, CX + wdt, FEET_Y + 3.5 * self.s], fill=SHADOW)
            out.alpha_composite(r.crop((-round(dx), -round(dy), -round(dx) + FS, -round(dy) + FS)))
            if fade < 1:
                a = np.array(out)
                a[..., 3] = (a[..., 3] * fade).astype(np.uint8)
                out = Image.fromarray(a)
            frames.append(out)
        return frames


CLASSES = [
    ("guard", "Scaleguard", "melee: spear + turtle-shell shield, red crest"),
    ("dart", "Dartfang", "ranged: blowgun skirmisher, teal scales, frill + feather"),
    ("seer", "Swamp Seer", "healer/caster: moss robe, bird-skull mask, jade-orb staff"),
    ("brute", "Croc Brute", "heavy melee: crocodile bruiser with a stone maul"),
    ("king", "Croc King (BOSS)", "feather headdress, gold collar, obsidian war club"),
]
GAME_SCALE = {"guard": 0.5, "dart": 0.5, "seer": 0.5, "brute": 0.5, "king": 0.58}
PHONE = 1.5

# ───────────────────────── buildings ─────────────────────────


def stone_blocks(c, x0, y0, x1, y1, row_h=9, blk=18, palette=STONE):
    t = c.top()
    y = y0 + row_h
    r = 0
    while y < y1 - 2:
        t.line([(x0 + 2, y), (x1 - 3, y)], fill=palette["d"])
        y += row_h
        r += 1
    y = y0
    r = 0
    while y < y1 - 2:
        off = (blk // 2) if r % 2 else 0
        for x in range(x0 + 6 + off, x1 - 4, blk):
            t.line([(x, y + 2), (x, min(y + row_h, y1 - 2))], fill=palette["d"])
        y += row_h
        r += 1


def moss_drape(c, x0, x1, y, depth, seed=0):
    import random
    rng = random.Random(seed)
    pts = [(x0, y - 2)]
    x = x0
    while x < x1:
        pts.append((x, y + rng.uniform(1, depth)))
        x += rng.uniform(4, 9)
        pts.append((x, y + rng.uniform(0, 2)))
    pts += [(x1, y + 1), (x1, y - 2)]

    def fn(d):
        d.polygon(pts, fill=MOSS["b"])
    c.part(fn, [MOSS], dark=1, light=1)


def vine(c, x, y0, length, seed=0):
    import random
    rng = random.Random(seed)
    t = c.top()
    pts = [(x + math.sin(i * 0.6 + seed) * 2, y0 + i * 3) for i in range(int(length / 3))]
    t.line(pts, fill=MOSS["d"], width=2)
    for px, py in pts[1::2]:
        s = rng.choice((-1, 1))
        t.ellipse([px + s * 2 - 2, py - 1, px + s * 2 + 2, py + 2], fill=MOSS["l"])


def thatch_roof(c, peak, left, right, bulge=3, palette=REED, lines=7):
    pts = curve(left, peak, bulge, 8) + curve(peak, right, bulge, 8)[1:]
    # ragged straw fringe along the bottom
    x0, x1 = left[0], right[0]
    fr = []
    n = int((x1 - x0) / 5)
    for i in range(n + 1):
        x = x1 - (x1 - x0) * i / n
        fr.append((x, right[1] + (4 if i % 2 else 1)))
    pts += fr

    def fn(d):
        d.polygon(pts, fill=palette["b"])
    c.part(fn, [palette], dark=3, light=2)
    t = c.top()
    for i in range(1, lines):
        f = i / lines
        bx = left[0] + (right[0] - left[0]) * f
        t.line([(peak[0] + (bx - peak[0]) * 0.15, peak[1] + 8), (bx, right[1] - 1)], fill=palette["d"])
    for yy in range(int(peak[1] + 14), int(right[1] - 4), 10):    # binding cords
        w = (yy - peak[1]) / (right[1] - peak[1]) * (right[0] - left[0]) / 2
        t.line([(peak[0] - w + 3, yy), (peak[0] + w - 3, yy)], fill=REED_D["d"])


def serpent_head(c, x, y, face=1, r=9):
    """carved stone serpent head facing left (-1) or right (+1)"""
    def fn(d):
        d.ellipse([x - r, y - r * 0.8, x + r, y + r * 0.8], fill=STONE["b"])
        d.polygon([(x, y - r * 0.6), (x + face * r * 1.9, y - r * 0.15), (x + face * r * 1.9, y + r * 0.55),
                   (x, y + r * 0.8)], fill=STONE["b"])
    c.part(fn, [STONE], dark=2, light=1)
    t = c.top()
    t.ellipse([x + face * r * 0.5 - 2.5, y - r * 0.45 - 2, x + face * r * 0.5 + 2.5, y - r * 0.45 + 2],
              fill=JADE["b"], outline=OUT)
    t.line([(x + face * r * 0.2, y + r * 0.25), (x + face * r * 1.85, y + r * 0.15)], fill=OUT)
    for k in range(3):
        tx = x + face * (r * 0.7 + k * r * 0.4)
        t.polygon([(tx - 1, y + r * 0.2), (tx + 1, y + r * 0.2), (tx, y + r * 0.2 + 3)], fill=TOOTH)


def teal_banner(c, x0, y0, w, h):
    def fn(d):
        d.polygon([(x0, y0), (x0 + w, y0), (x0 + w, y0 + h), (x0 + w / 2, y0 + h - 7), (x0, y0 + h)], fill=BANNER_T["b"])
    c.part(fn, [BANNER_T], dark=2, light=1)

    def rod(d):
        d.rectangle([x0 - 3, y0 - 3, x0 + w + 2, y0], fill=WOOD["b"])
    c.part(rod, [WOOD], dark=1, light=1)
    t = c.top()    # golden slit-eye emblem
    cx, cy = x0 + w / 2, y0 + h * 0.4
    t.ellipse([cx - w * 0.32, cy - h * 0.12, cx + w * 0.32, cy + h * 0.12], fill=GOLD["b"])
    t.ellipse([cx - 1.5, cy - h * 0.11, cx + 1.5, cy + h * 0.11], fill=OUT)


def sun_step_temple():
    W, H = 288, 256
    G = 244
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([14, G - 14, W - 14, G + 10], fill=SHADOW)
    tiers = [(20, 200, 268, G - 2), (46, 158, 242, 200), (76, 120, 212, 158)]
    for i, (x0, y0, x1, y1) in enumerate(tiers):
        pl = STONE if i % 2 == 0 else STONE_D

        def fn(dd, x0=x0, y0=y0, x1=x1, y1=y1, pl=pl):
            dd.rectangle([x0, y0, x1, y1], fill=pl["b"])
        c.part(fn, [pl], dark=3, light=2)
        stone_blocks(c, x0, y0, x1, y1, palette=pl)

        def cap(dd, x0=x0, y0=y0, x1=x1):
            dd.rectangle([x0 - 4, y0 - 6, x1 + 4, y0], fill=STONE["b"])
        c.part(cap, [STONE], dark=2, light=1)
        moss_drape(c, x0 - 4, x1 + 4, y0 - 1, 9 - i * 2, seed=i)
    # carved glyph band on the middle tier
    t = c.top()
    for x in range(58, 236, 20):
        if 118 < x < 170:
            continue
        t.rectangle([x, 172, x + 10, 182], outline=STONE_D["d"])
        t.line([(x + 3, 175), (x + 7, 179)], fill=STONE_D["d"])
        t.point((x + 7, 175), fill=JADE["b"])

    # central stairs
    def stairs(dd):
        dd.polygon([(114, G - 2), (174, G - 2), (164, 116), (124, 116)], fill=STONE["b"])
    c.part(stairs, [STONE], dark=2, light=2)
    t = c.top()
    for yy in range(122, G - 2, 7):
        w = (yy - 116) / (G - 118) * 25 + 20
        t.line([(144 - w, yy), (144 + w, yy)], fill=STONE["d"])
        t.line([(144 - w + 1, yy + 1), (144 + w - 1, yy + 1)], fill=STONE["l"])

    # shrine on top
    def shrine(dd):
        dd.rectangle([106, 74, 182, 118], fill=STONE_D["b"])
    c.part(shrine, [STONE_D], dark=3, light=2)
    stone_blocks(c, 106, 74, 182, 118, row_h=8, blk=14, palette=STONE_D)

    def door(dd):
        dd.rectangle([132, 94, 156, 118], fill=DOORWAY)
        dd.ellipse([132, 84, 156, 104], fill=DOORWAY)
    c.part(door)
    t = c.top()     # gold sun disc over the door with a slit eye
    t.ellipse([136, 76, 152, 90], fill=GOLD["b"], outline=OUT)
    t.ellipse([142, 77, 146, 89], fill=OUT)
    thatch_roof(c, (144, 22), (94, 78), (194, 78), bulge=6, lines=9)

    def ridge(dd):
        dd.polygon([(138, 26), (144, 10), (150, 26)], fill=WOOD["b"])
    c.part(ridge, [WOOD], dark=1, light=1)
    t = c.top()
    t.ellipse([140, 4, 148, 12], fill=JADE["b"], outline=OUT)

    # serpent heads flanking the bottom of the stairs, smaller ones at the top
    serpent_head(c, 106, 226, face=-1, r=10)
    serpent_head(c, 182, 226, face=1, r=10)
    torch(c, 112, 128, 156)
    torch(c, 176, 128, 156)
    teal_banner(c, 62, 206, 22, 34)
    teal_banner(c, 204, 206, 22, 34)
    for x, y, ln, s in ((30, 206, 26, 1), (256, 206, 30, 2), (88, 160, 22, 3), (226, 162, 24, 4), (108, 120, 16, 5)):
        vine(c, x, y, ln, s)
    # reed tufts at the base
    t = c.top()
    for x in (16, 24, 262, 270, 98, 190):
        for k in range(-2, 3):
            t.line([(x, G), (x + k * 2, G - 10 - abs(k) * -1)], fill=MOSS["d"], width=2)
    return c.im


def stilt_hut():
    W, H = 128, 160
    G = 150
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([8, G - 12, W - 8, G + 6], fill=WATER)              # swamp puddle
    d.ellipse([14, G - 9, W - 26, G + 2], fill=WATER_L)
    d.ellipse([20, G - 7, W - 32, G], fill=WATER)
    for x in (24, 46, 82, 104):     # stilts
        def fn(dd, x=x):
            dd.rectangle([x - 3, 100, x + 3, G - 2], fill=WOOD["b"])
        c.part(fn, [WOOD], dark=1, light=1)
    t = c.top()
    t.line([(25, 118), (103, 132)], fill=WOOD["d"], width=2)
    t.line([(25, 132), (103, 118)], fill=WOOD["d"], width=2)

    def deck(dd):
        dd.rectangle([14, 98, 114, 105], fill=WOOD["b"])
    c.part(deck, [WOOD], dark=2, light=1)

    def walls(dd):
        dd.rectangle([24, 66, 104, 98], fill=REED_D["b"])
    c.part(walls, [REED_D], dark=2, light=1)
    t = c.top()
    for x in range(28, 104, 5):
        t.line([(x, 68), (x, 97)], fill=REED_D["d"])
    t.line([(24, 82), (104, 82)], fill=LEATHER["d"], width=2)

    def door(dd):
        dd.rectangle([54, 76, 72, 98], fill=DOORWAY)
        dd.ellipse([54, 70, 72, 84], fill=DOORWAY)
    c.part(door)
    thatch_roof(c, (64, 12), (12, 72), (116, 72), bulge=5, lines=7)
    # croc skull on the roof front
    def skull(dd):
        dd.ellipse([56, 52, 70, 62], fill=BONE["b"])
        dd.polygon([(66, 54), (82, 57), (82, 61), (66, 62)], fill=BONE["b"])
    c.part(skull, [BONE], dark=1, light=1)
    t = c.top()
    t.ellipse([60, 54, 63, 57], fill=OUT)
    for x in (70, 74, 78):
        t.polygon([(x, 61), (x + 2, 61), (x + 1, 63)], fill=TOOTH)
    # ladder down to the water on the right
    t.line([(108, 104), (116, G - 4)], fill=WOOD["d"], width=2)
    t.line([(100, 104), (108, G - 4)], fill=WOOD["d"], width=2)
    for k in range(4):
        y = 112 + k * 9
        t.line([(101 + k * 1.6, y), (109 + k * 1.6, y)], fill=WOOD["b"], width=2)
    # hanging fish drying on the deck rail
    for x in (32, 40):
        t.line([(x, 98), (x, 104)], fill=OUT)
        t.polygon([(x - 2, 104), (x + 2, 104), (x + 1, 112), (x, 114), (x - 1, 112)], fill=(150, 180, 196, 255),
                  outline=OUT)
    # reeds around the puddle
    for x in (10, 16, 112, 118):
        for k in range(-1, 2):
            t.line([(x, G - 2), (x + k * 3, G - 16)], fill=MOSS["d"], width=2)
            t.ellipse([x + k * 3 - 1, G - 20, x + k * 3 + 2, G - 14], fill=LEATHER["b"])
    return c.im


def serpent_totem():
    W, H = 128, 160
    G = 150
    c = Canvas(W, H)
    d = ImageDraw.Draw(c.im)
    d.ellipse([10, G - 10, W - 10, G + 7], fill=SHADOW)

    # the pole: three stacked carved heads, teal paint
    def pole(dd):
        dd.rectangle([56, 26, 74, G - 6], fill=WOOD["b"])
    c.part(pole, [WOOD], dark=2, light=1)
    t = c.top()
    for y0 in (56, 86, 116):
        t.rectangle([56, y0, 73, y0 + 4], fill=BANNER_T["b"], outline=OUT)
        t.ellipse([60, y0 - 12, 64, y0 - 8], fill=EYE, outline=OUT)
        t.ellipse([66, y0 - 12, 70, y0 - 8], fill=EYE, outline=OUT)
        t.line([(60, y0 - 4), (70, y0 - 4)], fill=OUT)
    # coiled serpent on top with open jaws
    def coil(dd):
        dd.ellipse([46, 22, 84, 40], fill=SCALE_G["b"])
        dd.polygon([(58, 26), (66, 4), (76, 2), (78, 10), (70, 14), (66, 28)], fill=SCALE_G["b"])
    c.part(coil, [SCALE_G], dark=2, light=1)

    def jaw(dd):
        dd.polygon([(74, 3), (92, 0), (90, 5), (77, 8)], fill=SCALE_G["b"])
        dd.polygon([(76, 10), (92, 16), (88, 19), (73, 14)], fill=SCALE_G["b"])
    c.part(jaw, [SCALE_G], dark=1, light=1)
    t = c.top()
    t.polygon([(77, 8), (90, 6), (90, 15), (76, 10)], fill=MOUTH)
    t.ellipse([71, 3, 75, 7], fill=EYE, outline=OUT)
    t.line([(50, 32), (80, 32)], fill=SCALE_G["d"])
    for x in (82, 86):
        t.polygon([(x, 5), (x + 2, 5), (x + 1, 8)], fill=TOOTH)
    # side wings / feathers
    for sgn in (-1, 1):
        def wing(dd, sgn=sgn):
            bx = 65 + sgn * 9
            dd.polygon([(bx, 70), (bx + sgn * 26, 58), (bx + sgn * 22, 66), (bx + sgn * 28, 68), (bx + sgn * 20, 74),
                        (bx, 78)], fill=FEATHER["b"] if sgn < 0 else JADE["b"])
        c.part(wing, [FEATHER, JADE], dark=2, light=1)

    # reed nest with eggs at the base
    def nest(dd):
        dd.ellipse([18, G - 24, 112, G + 2], fill=REED["b"])
    c.part(nest, [REED], dark=3, light=2)
    t = c.top()
    for x in range(24, 108, 6):
        t.line([(x, G - 18), (x + 7, G - 4)], fill=REED["d"])
    t.ellipse([28, G - 22, 102, G - 8], fill=REED_D["d"])
    for (ex, ey, r) in ((44, G - 24, 9), (88, G - 24, 9), (66, G - 20, 10)):
        def egg(dd, ex=ex, ey=ey, r=r):
            dd.ellipse([ex - r * 0.75, ey - r * 1.1, ex + r * 0.75, ey + r * 0.6], fill=EGG["b"])
        c.part(egg, [EGG], dark=2, light=1)
        t = c.top()
        for sx, sy in ((-3, -6), (2, -3), (-1, 1), (3, -8)):
            t.rectangle([ex + sx, ey + sy, ex + sx + 1, ey + sy + 1], fill=MOSS["d"])
    # flame bowls either side
    for x in (16, 112):
        def bowl(dd, x=x):
            dd.rectangle([x - 2, G - 40, x + 2, G - 4], fill=WOOD["b"])
            dd.polygon([(x - 8, G - 44), (x + 8, G - 44), (x + 5, G - 38), (x - 5, G - 38)], fill=STONE["b"])
        c.part(bowl, [WOOD, STONE], dark=1, light=1)

        def flame(dd, x=x):
            dd.polygon([(x - 6, G - 44), (x - 3, G - 52), (x, G - 60), (x + 3, G - 52), (x + 6, G - 44)], fill=FLAME[2])
        c.part(flame)
        t = c.top()
        t.polygon([(x - 3, G - 45), (x, G - 54), (x + 3, G - 45)], fill=FLAME[1])
        t.polygon([(x - 1, G - 45), (x, G - 49), (x + 1, G - 45)], fill=FLAME[0])
    return c.im


BUILDINGS = [
    ("Sun-Step Temple", "main base (Goblin Hall equivalent), 288x256", sun_step_temple, 0.55),
    ("Stilt Hut", "house (goblin hut equivalent), 128x160", stilt_hut, 0.42),
    ("Serpent Totem & Egg Nest", "hatchery / spawn point, 128x160", serpent_totem, 0.42),
]

# ───────────────────────── preview sheets ─────────────────────────


def font(sz):
    try:
        return ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", sz)
    except OSError:
        return ImageFont.load_default()


def label(d, xy, text, sz=16, fill=(250, 250, 240, 255)):
    x, y = xy
    f = font(sz)
    d.text((x + 1, y + 1), text, fill=(20, 24, 36, 255), font=f)
    d.text((x, y), text, fill=fill, font=f)


def _frame_of(key, anim, i):
    sheet = Image.open(os.path.join(UNITS, key, anim + ".png")).convert("RGBA")
    return sheet.crop((i * FS, 0, i * FS + FS, FS))


def units_sheet(sheets, path):
    rows = []
    for kind, name, desc in CLASSES:
        A = sheets[kind]
        bb = None
        for frames in A.values():
            for fr in frames:
                b = fr.getbbox()
                bb = b if bb is None else (min(bb[0], b[0]), min(bb[1], b[1]), max(bb[2], b[2]), max(bb[3], b[3]))
        bb = (max(0, bb[0] - 3), max(0, bb[1] - 3), min(FS, bb[2] + 3), min(FS, bb[3] + 3))
        rows.append((kind, name, desc, bb))
    Z = 1      # native pixels
    lab_w = 230
    lines = [("idle", "walk"), ("attack", "death")]
    W = 0
    H = 300
    for kind, name, desc, bb in rows:
        cw, ch = bb[2] - bb[0], bb[3] - bb[1]
        for ln in lines:
            W = max(W, lab_w + sum(len(sheets[kind][a]) * cw + 24 for a in ln))
        H += 2 * (ch + 26) + 34
    img = _grass(W + 20, H)
    d = ImageDraw.Draw(img)
    label(d, (14, 10), "Issue #228  Lizardfolk units - PREVIEW ONLY (not in the game)", 22)
    label(d, (14, 40), "Top: in-game size on the phone (unit scale 0.5, boss 0.58, zoom 1), next to a goblin, "
                       "the goblin boss, a villager and the knight.  Below: every frame at native 192 px "
                       "(cropped), facing right, feet on the baseline.", 14)
    # line-up
    cells = [("Villager", "villager", None, 0.5), ("Knight", "knight", None, 0.55), ("Goblin", "goblin", None, 0.5)]
    cells += [(name.replace(" (BOSS)", ""), None, kind, GAME_SCALE[kind]) for kind, name, _ in CLASSES]
    cells += [("Goblin Boss", "goblin_boss", None, 0.58)]
    x = 70
    for title, key, kind, sc in cells:
        fr = sheets[kind]["idle"][0] if kind else _frame_of(key, "idle", 0)
        z = sc * PHONE
        fr = fr.resize((round(FS * z), round(FS * z)), Image.NEAREST)
        img.alpha_composite(fr, (round(x - CX * z), round(230 - FEET_Y * z)))
        label(d, (x - 40, 244), title, 13)
        x += 150 if kind != "king" and key != "goblin_boss" else 190
    y = 290
    for kind, name, desc, bb in rows:
        cw, ch = bb[2] - bb[0], bb[3] - bb[1]
        d.rectangle([8, y - 4, W + 10, y + 2 * (ch + 26) + 20], outline=(40, 60, 40, 255))
        label(d, (16, y + 8), name, 20, fill=(255, 236, 150, 255) if kind == "king" else (250, 250, 240, 255))
        tw = font(13)
        words, cur, yy = desc.split(" "), "", y + 38
        for w_ in words:      # wrap the description into the label column
            if d.textlength(cur + " " + w_, font=tw) > lab_w - 26:
                label(d, (16, yy), cur.strip(), 13)
                yy += 17
                cur = ""
            cur += " " + w_
        label(d, (16, yy), cur.strip(), 13)
        for li, ln in enumerate(lines):
            xx = lab_w
            yl = y + li * (ch + 26)
            for anim in ln:
                frames = sheets[kind][anim]
                label(d, (xx, yl), "%s (%d)" % (anim, len(frames)), 13, fill=(220, 240, 200, 255))
                for fr in frames:
                    img.alpha_composite(fr.crop(bb).resize((cw * Z, ch * Z), Image.NEAREST), (xx, yl + 18))
                    xx += cw * Z
                xx += 24
        y += 2 * (ch + 26) + 34
    img.save(path)


def buildings_sheet(path):
    ims = [(n, desc, fn(), sc) for n, desc, fn, sc in BUILDINGS]
    hall = Image.open(os.path.join(ROOT, "assets", "sprites", "buildings", "enemy", "goblin_hall.png")).convert("RGBA")
    hut = Image.open(os.path.join(ROOT, "assets", "sprites", "buildings", "enemy", "goblin_hut1.png")).convert("RGBA")
    W, H = 1500, 1000
    img = _grass(W, H)
    d = ImageDraw.Draw(img)
    label(d, (14, 10), "Issue #228  Lizardfolk buildings - PREVIEW ONLY", 22)
    label(d, (14, 40), "Top: in-game size on the phone (zoom 1) beside the Goblin Hall and a goblin hut.  "
                       "Bottom: native pixels x2.", 14)

    def place(im, scale, cx, ground):
        z = scale * PHONE
        im2 = im.resize((round(im.width * z), round(im.height * z)), Image.NEAREST)
        img.alpha_composite(im2, (round(cx - im2.width / 2), round(ground - im2.height + 6 * PHONE)))

    g = 330
    place(hall, 0.55, 150, g); label(d, (95, g + 14), "Goblin Hall", 14)
    place(hut, 0.42, 330, g); label(d, (290, g + 14), "Goblin hut", 14)
    xs = (600, 860, 1060)
    for (n, desc, im, sc), x in zip(ims, xs):
        place(im, sc, x, g)
        label(d, (x - 70, g + 14), n, 14)
    y = 400
    x = 20
    for n, desc, im, sc in ims:
        big = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
        img.alpha_composite(big, (x, y + 30 + 512 - big.height))
        label(d, (x, y + 30 + 512 + 10), n, 18)
        label(d, (x, y + 30 + 512 + 34), desc, 13)
        x += big.width + 40
    img.save(path)


def iso_grass(w, h, tile_px):
    """the game's Tiny Swords iso grass tiles (ts_iso_ground.png row 0) tiled on a diamond grid"""
    atlas = Image.open(TILES).convert("RGBA")
    tiles = [atlas.crop((i * 64, 0, i * 64 + 64, 34)) for i in (0, 5, 0, 0, 5)]
    z = tile_px / 64
    tiles = [t.resize((round(64 * z), round(34 * z)), Image.NEAREST) for t in tiles]
    img = Image.new("RGBA", (w, h), (112, 150, 70, 255))
    hw, hh = 32 * z, 16 * z
    n = int(max(w, h) / hh) + 4
    for i in range(-n, n):
        for j in range(-n, n):
            x = (i - j) * hw + w / 2
            y = (i + j) * hh
            if -70 < x < w + 70 and -40 < y < h + 40:
                t = tiles[(i * 7 + j * 3) % len(tiles)]
                img.alpha_composite(t, (round(x - hw), round(y)))
    return img


def mock_sheet(sheets, path):
    Wd, Hd = 820, 430              # world px at zoom 1
    S = PHONE
    scene = iso_grass(round(Wd * S), round(Hd * S), 64 * S)
    temple, hut, totem = sun_step_temple(), stilt_hut(), serpent_totem()
    items = []   # (ground_y, kind, data)

    def add_building(im, scale, wx, wy):
        items.append((wy, "b", (im, scale, wx, wy)))

    def add_unit(fr, scale, wx, wy, flip=False, text=None):
        items.append((wy, "u", (fr, scale, wx, wy, flip, text)))

    add_building(temple, 0.55, 200, 220)
    add_building(hut, 0.42, 70, 330)
    add_building(hut, 0.42, 360, 160)
    add_building(totem, 0.42, 420, 270)
    A = sheets
    add_unit(A["king"]["idle"][0], GAME_SCALE["king"], 300, 330, text="Croc King")
    add_unit(A["guard"]["walk"][1], 0.5, 400, 350, text="Scaleguard")
    add_unit(A["guard"]["idle"][2], 0.5, 375, 380)
    add_unit(A["dart"]["attack"][3], 0.5, 220, 360, text="Dartfang")
    add_unit(A["seer"]["attack"][3], 0.5, 160, 395, text="Swamp Seer")
    add_unit(A["brute"]["attack"][2], 0.5, 480, 330, text="Croc Brute")
    add_unit(_frame_of("goblin", "idle", 0), 0.5, 470, 400, text="Goblin")
    add_unit(_frame_of("knight", "idle", 0), 0.55, 560, 335, flip=True, text="Knight")
    add_unit(_frame_of("villager", "run_axe", 1), 0.5, 640, 390, flip=True, text="Villager")
    add_unit(A["dart"]["walk"][2], 0.5, 600, 260)
    add_unit(A["brute"]["walk"][0], 0.5, 700, 300)

    labels = []
    for wy, typ, data in sorted(items, key=lambda it: it[0]):
        if typ == "b":
            im, sc, wx, wy = data
            z = sc * S
            im2 = im.resize((round(im.width * z), round(im.height * z)), Image.NEAREST)
            scene.alpha_composite(im2, (round(wx * S - im2.width / 2), round(wy * S - im2.height + 6 * z)))
        else:
            fr, sc, wx, wy, flip, text = data
            if flip:
                fr = fr.transpose(Image.FLIP_LEFT_RIGHT)
            z = sc * S
            fr2 = fr.resize((round(FS * z), round(FS * z)), Image.NEAREST)
            cx = CX if not flip else FS - CX
            scene.alpha_composite(fr2, (round(wx * S - cx * z), round(wy * S - FEET_Y * z)))
            if text:
                labels.append((wx * S, wy * S + 4, text))
    # the 2x zoom is cut before the labels go on
    zx0, zy0, zx1, zy1 = round(120 * S), round(255 * S), round(700 * S), round(420 * S)
    zoom = scene.crop((zx0, zy0, zx1, zy1))
    zoom = zoom.resize((zoom.width * 2, zoom.height * 2), Image.NEAREST)
    d = ImageDraw.Draw(scene)
    for x, y, text in labels:
        tw = d.textlength(text, font=font(12))
        label(d, (x - tw / 2, y), text, 12)
    d.rectangle([zx0, zy0, zx1, zy1], outline=(255, 236, 150, 255), width=2)

    pad = 16
    W = max(scene.width, zoom.width) + 2 * pad
    H = 70 + scene.height + 50 + zoom.height + pad
    img = Image.new("RGBA", (W, H), (30, 36, 48, 255))
    dd = ImageDraw.Draw(img)
    label(dd, (pad, 10), "Issue #228  Lizardfolk mock scene - in-game scale on the phone (zoom 1), game grass tiles", 22)
    label(dd, (pad, 40), "Lizardfolk camp (temple, stilt huts, serpent totem) with their army next to a goblin, "
                         "the knight champion and a villager.  Mock only - nothing is in the game.", 14)
    img.alpha_composite(scene, (pad, 70))
    label(dd, (pad, 70 + scene.height + 16), "2x zoom of the yellow box", 18)
    img.alpha_composite(zoom, (pad, 70 + scene.height + 50))
    img.save(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=DEFAULT_OUT, help="directory for the preview PNGs")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    sheets = {kind: Lizard(kind).anims() for kind, _, _ in CLASSES}
    units_sheet(sheets, os.path.join(args.out, "lizardfolk_units.png"))
    buildings_sheet(os.path.join(args.out, "lizardfolk_buildings.png"))
    mock_sheet(sheets, os.path.join(args.out, "lizardfolk_mock.png"))
    for n in ("lizardfolk_units.png", "lizardfolk_buildings.png", "lizardfolk_mock.png"):
        print(os.path.join(args.out, n))


if __name__ == "__main__":
    main()

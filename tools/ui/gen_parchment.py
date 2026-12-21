#!/usr/bin/env python3
"""Draws the parchment UI art for the medieval theme (#186): original pixel art, no external images.

usage: tools/ui/gen_parchment.py [OUTDIR]   (default assets/ui/theme)
  scroll.png   panel: parchment sheet with rolls across the top and bottom (9-slice; the centre tiles seamlessly)
  hscroll.png  the same turned sideways (rolls at the left and right ends) for toasts and thin bars
  hbar.png     plain sideways scroll for the resource bar: no dark lines behind the text
  button_normal/pressed/disabled.png  parchment buttons
Margins used by tools/ui/build_theme.gd: scroll 36 (left/right) x 48 (top/bottom); hscroll 48 x 36.
"""
import sys, math, random
from PIL import Image
out = sys.argv[1] if len(sys.argv) > 1 else "assets/ui/theme"; S = 2
W, H = 124, 152            # source pixels
ML, MT = 18, 24          # 9-slice margins (source px): left/right, top/bottom
PX, PY = W - 2*ML, H - 2*MT   # centre size = noise period, so tiles join seamlessly
RH, INS = 16, 5          # roll height, sheet inset from the roll ends

def h(ix, iy, seed):     # periodic integer hash -> [0,1)
    ix %= 997; iy %= 991
    n = (ix * 374761393 + iy * 668265263 + seed * 2147483647) & 0xffffffff
    n = (n ^ (n >> 13)) * 1274126177 & 0xffffffff
    return ((n ^ (n >> 16)) & 0xffff) / 65536.0

def vnoise(x, y, cx, cy, seed):  # value noise, periodic over (PX, PY); cell counts cx, cy divide the period
    fx, fy = (x - ML) % PX * cx / PX, (y - MT) % PY * cy / PY
    x0, y0 = int(fx), int(fy); tx, ty = fx - x0, fy - y0
    tx, ty = tx*tx*(3-2*tx), ty*ty*(3-2*ty)
    g = lambda a, b: h(a % cx, b % cy, seed)
    a = g(x0, y0) + (g(x0+1, y0) - g(x0, y0)) * tx
    b = g(x0, y0+1) + (g(x0+1, y0+1) - g(x0, y0+1)) * tx
    return a + (b - a) * ty

LIGHT, MID, DARK = (242, 226, 186), (222, 196, 146), (188, 150, 96)
PAL = [(246, 232, 196), (238, 220, 178), (228, 206, 160), (214, 186, 136), (196, 162, 108), (172, 134, 82)]
OUT = (92, 56, 28)

def paper(x, y, contrast=1.0):
    m = 0.45*vnoise(x, y, 3, 4, 1) + 0.33*vnoise(x, y, 7, 9, 2) + 0.22*vnoise(x, y, 17, 22, 3)  # mottling
    st = vnoise(x, y, 5, 6, 4)                                             # sparse darker stains
    if st > 0.68: m -= (st - 0.68) * 2.2
    m = 0.5 + (m - 0.5) * 1.9 * contrast
    grain = (h((x-ML) % PX, (y-MT) % PY, 7) - 0.5) * 0.18 * contrast
    v = max(0.0, min(0.999, m + grain))
    return v

def shade(v, extra=0):    # quantise to the palette (pixel-art look); extra darkens
    i = min(len(PAL)-1, int(v * 3.2) + extra)
    return PAL[i]

def make(plain=False):
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0)); px = img.load()
    rag = (lambda y: 0) if plain else lambda y: (2 if h(0, (y-MT) % PY, 11) > 0.85 else (1 if h(0, (y-MT) % PY, 11) > 0.5 else 0))   # ragged edge, periodic
    # drop shadow (soft, offset down-right)
    sh = Image.new("RGBA", (W, H), (0, 0, 0, 0)); sp = sh.load()
    for y in range(RH, H-RH):
        for x in range(INS+1, W-INS+1):
            if x < W: sp[x, y] = (30, 18, 8, 70)
    for y in (RH-1, H-RH, H-RH+1):
        for x in range(1, W):
            if 0 <= y < H: sp[x, y] = (30, 18, 8, 60)
    if not plain: img.alpha_composite(sh)
    # sheet
    for y in range(RH-2, H-RH+2):
        l = INS + rag(y); r = W - INS - 1 - rag(y + 37)
        for x in range(l, r+1):
            v = paper(x, y, 0.45 if plain else 1.0)
            d = min(x - l, r - x)
            ex = 0
            if not plain:
                if d == 0: px[x, y] = OUT + (255,); continue
                ex = 3 if d <= 1 else (2 if d <= 3 else (1 if d <= 7 else 0))   # browned, burnt edge
                if (x - ML) % PX in (29, 59) and h(x, y, 5) > 0.3: ex += 1      # faint fold creases
            px[x, y] = shade(v, ex) + (255,)
        if not plain:   # roll shadow falling on the sheet
            pass
    if not plain:
        for x in range(INS+1, W-INS-1):
            px[x, RH] = shade(paper(x, RH), 2) + (255,)
            px[x, H-RH-1] = shade(paper(x, H-RH-1), 1) + (255,)
    # rolls (wider than the sheet), cylinder shading + texture
    band = [OUT, (150, 112, 64), (196, 160, 108), (236, 214, 166), (250, 238, 206), (246, 232, 196), (238, 220, 178),
            (228, 204, 156), (216, 188, 136), (204, 170, 116), (190, 154, 100), (174, 136, 84), (156, 116, 68),
            (134, 96, 54), (108, 72, 38), OUT]
    def roll(y0, flip):
        rows = band[::-1] if flip else band
        for i, c in enumerate(rows):
            y = y0 + i
            for x in range(2, W-2):
                t = (h((x-ML) % PX, i, 9) - 0.5) * 10
                cc = tuple(max(0, min(255, int(k + t))) for k in c) if 0 < i < RH-1 else c
                px[x, y] = cc + (255,)
            # curled lip where the sheet goes into the roll
        lip = y0 + (RH-2 if not flip else 1)
        for x in range(2, W-2):
            px[x, lip] = (138, 98, 56, 255)
        # spiral ends: oval caps with the rolled layers showing as rings
        cy, ry, rx = y0 + (RH-1)/2, RH/2, 3.2
        for side in (0, 1):
            cx = 3.0 if side == 0 else W-4.0
            for y in range(y0, y0+RH):
                for x in range(0, 7) if side == 0 else range(W-7, W):
                    r = math.hypot((x-cx)/rx, (y-cy)/ry)
                    if r > 1.0:
                        if (side == 0 and x < cx) or (side == 1 and x > cx):
                            px[x, y] = (0, 0, 0, 0)
                        continue
                    if r > 0.82: c = OUT
                    elif r > 0.62: c = (232, 208, 160)
                    elif r > 0.48: c = (122, 84, 44)
                    elif r > 0.30: c = (218, 188, 136)
                    elif r > 0.16: c = (122, 84, 44)
                    else: c = (70, 40, 18)
                    px[x, y] = c + (255,)
    roll(0, False); roll(H-RH, True)
    return img.resize((W*S, H*S), Image.NEAREST)

v = make(); v.save(f"{out}/scroll.png")
v.transpose(Image.Transpose.ROTATE_90).save(f"{out}/hscroll.png")
make(plain=True).transpose(Image.Transpose.ROTATE_90).save(f"{out}/hbar.png")

# Buttons: a small framed parchment plaque (16x16 source px, drawn 4x; 9-slice margin 20).
def button(base, seed):
    b = Image.new("RGBA", (16, 16), (0, 0, 0, 0)); bp = b.load(); r = random.Random(seed)
    for y in range(1, 15):
        for x in range(1, 15):
            d = r.randint(-6, 6)
            bp[x, y] = tuple(max(0, min(255, c + d)) for c in base) + (255,)
    for i in range(1, 15):
        for (x, y) in ((i, 0), (i, 15), (0, i), (15, i)):
            bp[x, y] = (92, 58, 30, 255)
    for i, c in enumerate([(176, 132, 78), (205, 172, 115)]):
        for x in range(1+i, 15-i):
            bp[x, 1+i] = c + (255,); bp[x, 14-i] = c + (255,)
        for y in range(1+i, 15-i):
            bp[1+i, y] = c + (255,); bp[14-i, y] = c + (255,)
    for x in range(4, 12):
        bp[x, 4] = (150, 105, 60, 255); bp[x, 11] = (150, 105, 60, 255)
    for y in range(4, 12):
        bp[4, y] = (150, 105, 60, 255); bp[11, y] = (150, 105, 60, 255)
    return b.resize((64, 64), Image.NEAREST)

for name, base in (("normal", (214, 178, 120)), ("pressed", (170, 128, 74)), ("disabled", (176, 166, 146))):
    button(base, 11).save(f"{out}/button_{name}.png")
print("wrote", out)

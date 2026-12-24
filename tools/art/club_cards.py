#!/usr/bin/env python3
"""The six signature club posters (v43): night palettes, noir figures and one story per venue, on the game's own posters.
  python3 tools/art/club_cards.py posters  OUT_DIR           six 1536x2048 posters
  python3 tools/art/club_cards.py install  DIR               DIR/<ID>.png -> assets/art/bars/<ID>.jpg (768x1024). Any artwork works
  python3 tools/art/club_cards.py sheet    DIR OUT.png       the framed collection: six 2:3 cards side by side
Needs: pillow, opencv-python, numpy, cairocffi. The base posters are read from tools/art/club_base/ (the art up to v42)."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cairocffi as cairo
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

from club_figures import (bust, coupe, curve, flapper, limb, put, rgb, singer, trench_man, tux_man, Fig)

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
W, H = 1536, 2048
CLUBS = [
    ("COLIBRI", "THE RAINCHECK", "#0e1730", "#d9b45f"),
    ("COTTON_CLUB", "SCARLET ALIBI", "#3a0b14", "#e0a550"),
    ("HAVANA_BAR", "GREASED PALM", "#2b1a0e", "#c99a4a"),
    ("THE_JUNGLE", "SNITCH GARDEN", "#07231e", "#c9a95c"),
    ("LINCOLNS", "VIOLET BLUFF", "#1d0e2c", "#d6b160"),
    ("JAZZ_HOUSE", "SMOKE & BRASS", "#2a190b", "#dfae55"),
]


def bgr(h):
    return np.array(rgb(h)[::-1]) * 255


def base(bar):
    im = cv2.imread(os.path.join(ROOT, "tools/art/club_base", bar + ".jpg"))
    return cv2.resize(im, (W, H), interpolation=cv2.INTER_LANCZOS4)


def hue_mask(img, lo, hi, smin=60, vmin=0):
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    m = cv2.inRange(hsv, (lo, smin, vmin), (hi, 255, 255))
    return cv2.GaussianBlur(m, (0, 0), 1.2).astype(np.float32)[:, :, None] / 255


def ramp(img, stops):
    """luminance -> colour through stops [(0..255, hex)]"""
    g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    xs = [s[0] for s in stops]
    lut = np.stack([np.interp(np.arange(256), xs, [bgr(s[1])[c] for s in stops]) for c in range(3)], 1).astype(np.uint8)
    return lut[g]


def mix(a, b, m):
    return np.clip(a * (1 - m) + b * m, 0, 255).astype(np.uint8)


def poly_mask(pts, soft=1.0):
    m = np.zeros((H, W), np.uint8)
    cv2.fillPoly(m, [np.int32(pts)], 255, cv2.LINE_AA)
    return cv2.GaussianBlur(m, (0, 0), soft).astype(np.float32)[:, :, None] / 255


def glow(img, x, y, r, col, k):
    yy, xx = np.ogrid[0:H, 0:W]
    d = np.clip(1 - np.sqrt((xx - x) ** 2 + (yy - y) ** 2) / r, 0, 1) ** 2
    img[:] = np.clip(img + d[:, :, None] * bgr(col) * k, 0, 255).astype(np.uint8)


def draw(img, fn):
    """cairo drawing on top of img"""
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    c = cairo.Context(s)
    fn(c)
    a = np.ndarray((H, W, 4), np.uint8, bytearray(s.get_data())).astype(np.float32)
    k = a[:, :, 3:] / 255
    img[:] = np.clip(img * (1 - k) + a[:, :, :3], 0, 255).astype(np.uint8)


def fill(c, col, a=1.0):
    c.set_source_rgba(*rgb(col), a)
    c.fill()


def smoke(img, paths, col="#ffe9c0", a=.13):
    lay = np.zeros((H, W), np.float32)
    for pts, w in paths:
        s = cairo.ImageSurface(cairo.FORMAT_A8, W, H)
        c = cairo.Context(s)
        limb(c, pts, w)
        c.fill()
        m = np.ndarray((H, s.get_stride()), np.uint8, bytearray(s.get_data()))[:, :W].astype(np.float32)
        lay = np.maximum(lay, cv2.GaussianBlur(m, (0, 0), 5) / 255)
    img[:] = np.clip(img + (bgr(col) - img) * (lay * a)[:, :, None], 0, 255).astype(np.uint8)


# ---------------------------------------------------------------- the six scenes

def raincheck():
    b = base("COLIBRI")
    img = mix(b, ramp(b, [(0, "#05070f"), (60, "#0c1530"), (120, "#18294f"), (165, "#274376"), (255, "#7d97bd")]), hue_mask(b, 90, 125, 70))
    glow(img, 770, 900, 760, "#f0b850", .34)
    rim = "#ffd98a"
    put(img, tux_man("#e9dcbc", skin="#c79a62"), 150, 1570, 7.0, "#0a0f1e", rim, tone="#22345f", rim_px=5)
    put(img, flapper(dress="#8d6f3a", skin="#cda06a", glass="#f3dda0", hair="#0c0a10"), 1360, 1590, 6.8, "#0a0f1e", rim, flip=True)
    put(img, tux_man("#f4ead0", skin="#d9a96e", glass="#ffe9b0"), 372, 1850, 9.6, "#0a0f1e", rim, tone="#22345f", rim_px=7)
    put(img, flapper(dress="#d2aa55", skin="#e3b47c", glass="#ffe9b0", hair="#0c0a10"), 1180, 1850, 9.2, "#0a0f1e", "#fff0c0", flip=True, rim_px=6)
    # the big martini glass stays in front of everyone
    m = poly_mask([(505, 1355), (930, 1290), (985, 1290), (1030, 1365), (800, 1640), (800, 1900), (925, 1995), (600, 1995), (735, 1900), (735, 1640)])
    return mix(img, mix(b, img * .0 + ramp(b, [(0, "#05070f"), (90, "#101b3a"), (165, "#31528a"), (255, "#f6ecd2")]), hue_mask(b, 90, 125, 70)), m)


def scarlet():
    b = base("COTTON_CLUB")
    img = mix(b, b * np.array([.62, .55, .80]), hue_mask(b, 0, 8, 90) + hue_mask(b, 170, 180, 90))
    img = mix(img, img * np.array([.80, .90, .98]), hue_mask(b, 14, 30, 60))
    # a pianist in the half light behind her
    def piano(c):
        curve(c, [(985, 1395, 1), (1010, 1330), (1200, 1300), (1420, 1330, 1), (1420, 1480, 1), (985, 1480, 1)]); fill(c, "#120709")
        curve(c, [(1010, 1325, 1), (1420, 1100, 1), (1450, 1130, 1), (1420, 1335, 1)]); fill(c, "#1c0b0e")
        for x in (1010, 1390):
            c.rectangle(x, 1475, 18, 190); fill(c, "#120709")
        c.rectangle(975, 1402, 70, 16); fill(c, "#e9d9b8")
        c.set_line_width(5); c.move_to(1010, 1322); c.line_to(1420, 1097); c.set_source_rgb(*rgb("#d28a3a")); c.stroke()
        c.move_to(985, 1394); c.curve_to(1010, 1330, 1200, 1300, 1420, 1330); c.stroke()
    draw(img, piano)
    f = bust("slick", skin="#c98a50", shirt="#efe0c0", hair="#0c0708")
    f.l([(6, -17), (16, -10), (25, -9)], [3.6, 3, 2]).dot(26, -9, 1.9, "#c98a50")
    f.s([(-13, -1, 1), (12, -1, 1), (22, 8), (24, 30, 1), (17, 30, 1), (13, 14), (-12, 13, 1)])
    put(img, f, 868, 1480, 6.6, "#120709", "#e0963c", tone="#4a1218")
    glow(img, 640, 1150, 640, "#e8902c", .22)
    put(img, singer("#b81d2a", "#5f0c18", "#e8b07a", "#120709", "#f0c869"), 716, 1700, 8.0, "#120709", "#ffd48a", flip=True, rim_px=6)
    # the microphone is between her and us
    m = np.maximum(poly_mask([(598, 1120), (698, 1120), (698, 1400), (598, 1400)]), poly_mask([(630, 1390), (666, 1390), (666, 2048), (630, 2048)]))
    ink = cv2.inRange(b[:, :, 2], 0, 196)                     # its ink, with the highlights inside closed up; not the light behind
    ink = cv2.morphologyEx(ink, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (31, 31)))
    dark = cv2.GaussianBlur(ink, (0, 0), 1).astype(np.float32)[:, :, None] / 255
    img = mix(img, b, m * dark)
    put(img, bust("bob", skin="#b9753f", hair="#0c0708"), 1335, 2070, 10.5, "#16080b", "#e0963c", flip=True, tone="#4a1218")
    put(img, bust("hatback", skin="#8d4f2c", trim="#5f0c18"), 1010, 2090, 10.5, "#16080b", "#e0963c", flip=True, tone="#4a1218")
    return img


def greased():
    b = base("HAVANA_BAR")
    night = ramp(b, [(0, "#070504"), (70, "#1f130b"), (130, "#523116"), (190, "#a06a2c"), (255, "#f0d08a")])
    img = mix(b, night, np.full((H, W, 1), .82, np.float32))
    # marquee bulbs round the arch
    def bulbs(c):
        for i in range(27):
            a = math.pi * (1.02 + .96 * i / 26)
            x, y = 770 + 523 * math.cos(a), 800 + 560 * math.sin(a)
            c.arc(x, y, 17, 0, 7); fill(c, "#e0922c", .35)
            c.arc(x, y, 9, 0, 7); fill(c, "#ffe6a6")
    draw(img, bulbs)
    glow(img, 560, 1050, 620, "#f0a83c", .40)
    # wet street: the light runs down it
    rng = np.random.default_rng(1927)
    def wet(c):
        for i in range(70):
            x, y = rng.uniform(470, 1000), rng.uniform(1560, 2000)
            c.rectangle(x, y, rng.uniform(3, 7), rng.uniform(26, 120)); fill(c, "#f0b45a", rng.uniform(.10, .34))
    draw(img, wet)
    f1 = trench_man("#6b4a22", skin="#b87f45", arm=((4, -73), (13, -58), (23, -58)))
    f2 = trench_man("#54381c", skin="#a8713c", arm=((4, -73), (12, -60), (20, -59)))
    put(img, f2, 905, 1800, 9.0, "#140d09", "#f0b04a", flip=True, tone="#3e2814", rim_px=7)
    put(img, f1, 500, 1800, 9.2, "#17100b", "#f0b04a", tone="#4a3018", rim_px=7)
    def env(c):
        c.translate(716, 1268); c.rotate(-.16)
        c.rectangle(-66, -40, 132, 80); fill(c, "#0a0706")
        for i in range(3):
            c.rectangle(-50 + i * 5, -50 - i * 6, 96, 30); fill(c, ["#7f9a62", "#94ac74", "#a9bf88"][i])
        c.rectangle(-60, -34, 120, 68); fill(c, "#f3e2b8")
        c.move_to(-60, -34); c.line_to(0, 8); c.line_to(60, -34); c.set_line_width(5); c.set_source_rgb(*rgb("#9c7638")); c.stroke()
    draw(img, env)
    tab = poly_mask([(0, 1655), (105, 1640), (105, 1585), (320, 1585), (330, 1660), (340, 1640), (720, 1640), (835, 1745), (610, 1990), (590, 2048), (0, 2048)])
    return mix(img, mix(b, night, np.full((H, W, 1), .6, np.float32)), tab)


def snitch():
    b = base("THE_JUNGLE")
    img = mix(b, ramp(b, [(0, "#020706"), (60, "#06231e"), (110, "#0f4038"), (150, "#24685a"), (255, "#b9cfa6")]), hue_mask(b, 65, 95, 60))
    img = (img * .80).astype(np.uint8)
    glow(img, 768, 1330, 640, "#e8b04a", .42)
    garden = img.copy()
    rim, tone = "#f0c468", "#17473d"
    put(img, bust("hat", skin="#b98a50", trim="#0f3a32", shirt="#d9cfa8"), 800, 1560, 9.6, "#081512", rim, tone=tone, rim_dir=(0, 1), rim_px=5)
    put(img, bust("hat", skin="#d09a58", trim="#17473d", shirt="#e6dcb8"), 455, 1745, 12.2, "#07110f", rim, tone=tone, rot=7, rim_px=7)
    put(img, bust("hat", skin="#d09a58", trim="#17473d"), 1105, 1745, 12.2, "#07110f", rim, flip=True, tone=tone, rot=-7, rim_dir=(-1, -1), rim_px=7)
    def table(c):
        c.save(); c.translate(776, 1780); c.scale(1, .27); c.arc(0, 0, 312, 0, 7); c.restore(); fill(c, "#050b09")
        c.save(); c.translate(776, 1766); c.scale(1, .27); c.arc(0, 0, 302, 0, 7); c.restore(); fill(c, "#5d3f1c")
        c.save(); c.translate(776, 1760); c.scale(1, .27); c.arc(0, 0, 205, 0, 7); c.restore(); fill(c, "#b98638")
        c.rectangle(766, 1590, 20, 160); fill(c, "#caa04e")
        c.save(); c.translate(776, 1752); c.scale(1, .3); c.arc(0, 0, 62, 0, 7); c.restore(); fill(c, "#caa04e")
        curve(c, [(722, 1480, 1), (830, 1480, 1), (884, 1600, 1), (668, 1600, 1)]); fill(c, "#0a0f0c")
        curve(c, [(730, 1488, 1), (822, 1488, 1), (872, 1592, 1), (680, 1592, 1)]); fill(c, "#ffe2a0")
        c.set_line_width(6)
        for x0, x1 in ((752, 726), (776, 776), (800, 826)):
            c.move_to(x0, 1488); c.line_to(x1, 1592); c.set_source_rgb(*rgb("#c08a34")); c.stroke()
        for x, y in ((636, 1775), (916, 1777)):
            c.rectangle(x - 26, y - 52, 52, 56); fill(c, "#e9d6a2", .55)
            c.rectangle(x - 22, y - 26, 44, 28); fill(c, "#c8822a")
    draw(img, table)
    # the garden closes in front of them again
    leaf = cv2.inRange(cv2.cvtColor(b, cv2.COLOR_BGR2GRAY), 88, 255)
    leaf = cv2.morphologyEx(leaf, cv2.MORPH_CLOSE, np.ones((15, 15), np.uint8))
    leaf = cv2.GaussianBlur(cv2.dilate(leaf, np.ones((9, 9), np.uint8)), (0, 0), 1.2).astype(np.float32)[:, :, None] / 255
    zone = np.maximum(poly_mask([(0, 1430), (400, 1450), (540, 1600), (540, 2048), (0, 2048)]), poly_mask([(1090, 1560), (1300, 1430), (1536, 1430), (1536, 2048), (1010, 2048), (1010, 1700)]))
    front = np.clip(garden * 1.12, 0, 255)
    return mix(img, front, leaf * zone * (np.abs(img.astype(int) - garden).max(axis=2, keepdims=True) > 2))


def violet():
    b = base("LINCOLNS")
    img = mix(b, b * np.array([.72, .62, .66]), hue_mask(b, 125, 155, 60))
    glow(img, 768, 980, 720, "#d9962e", .30)
    rim, tone = "#ffd27c", "#3c1d5c"
    for k, x, y, s, fl, o in [
        ("hat", 175, 1560, 8.6, False, dict(skin="#b98455", trim="#3c1d5c", shirt="#e6dcc8")),
        ("slick", 1362, 1560, 8.6, True, dict(skin="#b98455", hair="#0c0812", shirt="#e6dcc8")),
        ("bob", 392, 1500, 8.8, False, dict(skin="#e0ab78", hair="#0c0812")),
        ("bob", 1140, 1500, 8.8, True, dict(skin="#e0ab78", hair="#5a2c14", trim="#b78be0")),
    ]:
        put(img, bust(k, **o), x, y, s, "#120a1a", rim, flip=fl, tone=tone, rim_px=6)
    d = bust("slick", skin="#d59f6a", hair="#0c0812", shirt="#f4ead6")
    d.l([(-13, -15), (-19, -4), (-12, 2)], [3.6, 3, 2.2]).l([(13, -15), (21, -5), (15, 3)], [3.6, 3, 2.2])
    put(img, d, 768, 1365, 9.4, "#120a1a", rim, tone=tone, rim_px=6)
    tab = poly_mask([(430, 1298), (1110, 1298), (1536, 1620), (1536, 2048), (0, 2048), (0, 1620)])
    tb = mix(b, b * np.array([.74, .66, .70]), hue_mask(b, 125, 155, 60))
    img = mix(img, tb, tab)
    def cards(c):
        for i, (x, a) in enumerate([(700, -.35), (755, -.1), (810, .12)]):
            c.save(); c.translate(x, 1850); c.rotate(a)
            c.rectangle(-38, -56, 76, 112); fill(c, "#0c0812"); c.rectangle(-33, -51, 66, 102); fill(c, "#f0e4c8")
            c.move_to(0, -20); c.line_to(14, 0); c.line_to(0, 20); c.line_to(-14, 0); c.close_path(); fill(c, "#8e2a35" if i != 1 else "#1a1020")
            c.restore()
    draw(img, cards)
    smoke(img, [([(300, 1260), (240, 1060), (330, 860), (250, 640), (340, 430)], [6, 24, 34, 40, 26]), ([(1240, 1250), (1310, 1060), (1220, 900), (1300, 700)], [6, 22, 32, 22])], "#e8d4ff", .17)
    return img


def brass():
    """drawn from nothing: the old poster was a lone saxophone; this one is a full house"""
    img = np.zeros((H, W, 3), np.uint8)
    cx, cy = 768, 760
    def bg(c):
        c.rectangle(0, 0, W, H); fill(c, "#120b06")
        for i, (r, col) in enumerate([(900, "#2a190b"), (790, "#120b06"), (740, "#8a5a22"), (640, "#1b1008"), (600, "#b87b30"), (490, "#24150a"), (455, "#d9a24a"), (360, "#6b3f16")]):
            c.arc(cx, cy, r, 0, 7); fill(c, col)
        for i in range(24):
            a = i * math.tau / 24 + .06
            if i % 2:
                c.move_to(cx + 380 * math.cos(a - .018), cy + 380 * math.sin(a - .018)); c.line_to(cx + 1300 * math.cos(a - .045), cy + 1300 * math.sin(a - .045))
                c.line_to(cx + 1300 * math.cos(a + .045), cy + 1300 * math.sin(a + .045)); c.line_to(cx + 380 * math.cos(a + .018), cy + 380 * math.sin(a + .018)); c.close_path(); fill(c, "#d9a24a", .30)
        # stepped proscenium
        for k, (dx, col) in enumerate([(0, "#0c0704"), (54, "#c08a38"), (66, "#1b1008"), (120, "#8a5a22"), (130, "#120b06")]):
            for s in (0, 1):
                x = lambda v: W - v if s else v
                c.move_to(x(0), 0); c.line_to(x(320 - dx), 0); c.line_to(x(320 - dx), 110); c.line_to(x(240 - dx), 110); c.line_to(x(240 - dx), 250); c.line_to(x(180 - dx), 250); c.line_to(x(180 - dx), 1500); c.line_to(x(0), 1500); c.close_path(); fill(c, col)
        c.move_to(700, 0); c.line_to(836, 0); c.line_to(1130, 1500); c.line_to(406, 1500); c.close_path(); fill(c, "#ffe2a0", .20)
        # stage
        c.rectangle(0, 1470, W, 578); fill(c, "#0c0704")
        c.save(); c.translate(cx, 1480); c.scale(1, .16); c.arc(0, 0, 700, 0, 7); c.restore(); fill(c, "#6b3f16")
        c.save(); c.translate(cx, 1472); c.scale(1, .16); c.arc(0, 0, 690, 0, 7); c.restore(); fill(c, "#a56a28")
        c.save(); c.translate(cx, 1472); c.scale(1, .15); c.arc(0, 0, 400, 0, 7); c.restore(); fill(c, "#f0c872")
        c.rectangle(68, 1486, 1400, 96); fill(c, "#24150a")
        for i in range(15):
            c.move_to(110 + i * 94, 1580); c.line_to(150 + i * 94, 1506); c.line_to(190 + i * 94, 1580); c.set_line_width(5); c.set_source_rgb(*rgb("#c08a38")); c.stroke()
        for i in range(12):
            c.arc(140 + i * 114, 1482, 13, 0, 7); fill(c, "#ffe6a6")
    draw(img, bg)
    # halftone falling off from the light
    yy, xx = np.mgrid[0:H, 0:W]
    st = 14
    u, v = ((xx + yy) * .7071) % st - st / 2, ((xx - yy) * .7071) % st - st / 2
    rad = np.clip((np.hypot(xx - cx, yy - cy) - 260) / 900, 0, 1) * 6.4
    dots = np.clip(rad - np.sqrt(u * u + v * v) + .5, 0, 1)[:, :, None] * (yy < 1470)[:, :, None]
    img = mix(img, img * .45, dots.astype(np.float32))
    rim, tone, body = "#ffd27c", "#5a3514", "#140c07"
    gold, gold_d = "#f0c04e", "#a86f20"
    skin = "#c58a4c"

    def player(shirt="#f0e2c0"):
        f = tux_man(shirt, skin=skin)
        f.ops = [o for o in f.ops if not (o[0] == 'l' and o[1][0] == (6, -72)) and not (o[0] == 'dot' and o[3] == 1.9)]
        return f
    # trumpet, left, leaning back
    t = player()
    t.s([(8, -80.6, 1), (27, -84, 1), (34, -90, 1), (36, -79.6, 1), (28, -82, 1), (8.2, -79.2, 1)], gold)
    t.line([(14, -81), (15, -76.6), (22, -77.6), (22, -82)], 1.3, gold_d)
    t.l([(5, -72), (13, -66), (18, -77)], [3.9, 3.2, 2]).dot(18, -78, 2, skin)
    put(img, t, 330, 1486, 7.6, body, rim, tone=tone, rot=-6)
    # double bass, right
    bs = Fig()
    bs.line([(0, -40), (3, -104)], 2.6, "#2a160a")
    bs.s([(-10, -4), (-14, -16), (-8, -28), (-10, -40), (-4, -52), (3, -54), (9, -50), (12, -39), (8, -28), (14, -15), (10, -3), (0, 0)], "#8a4a1c")
    bs.s([(-6, -6), (-9, -16), (-4, -28), (-6, -40), (-2, -48), (2, -30), (2, -8)], "#b46a2a")
    bs.line([(1, -10), (3, -100)], .7, "#f0d8a0")
    bs.line([(-7, -24), (-5, -18)], .9, "#1b0e06").line([(7, -24), (8, -18)], .9, "#1b0e06")
    p = player()
    p.l([(5, -72), (14, -74), (17, -86)], [3.9, 3, 2]).dot(17.4, -87.4, 1.9, skin)
    put(img, p, 1330, 1480, 7.4, body, rim, flip=True, tone=tone)
    put(img, bs, 1180, 1488, 7.2, "#8a4a1c", rim, rot=-7)
    a = Fig().l([(-2, -66), (7, -56), (17, -46)], [3.6, 3, 2]).dot(18, -45, 2, skin)
    put(img, a, 1330, 1480, 7.4, body, rim, flip=True)
    # the saxophonist, in the light
    s = player()
    s.line([(6.4, -81), (11, -82.6), (13.4, -78)], 1.5, gold)
    s.l([(13.2, -79), (14.6, -62), (15.6, -46), (20, -40), (26, -45), (30, -57)], [1.1, 1.7, 2.4, 3, 3.6, 6.2], gold)
    s.l([(14.4, -76), (16, -60), (17, -47)], [.4, .7, .9], gold_d)
    for i in range(6):
        s.dot(14.6 + i * .3, -70 + i * 4.2, .8, "#fff0b8")
    s.s([(24.2, -58.6), (30.6, -61), (36.2, -56), (30, -54.6)], "#5a3510")
    s.l([(5, -72), (11, -60), (15, -65)], [4, 3.3, 2]).dot(15.4, -66, 2, skin)
    s.l([(-6, -68), (6, -52), (16, -51)], [3.6, 3.1, 2]).dot(17, -51, 2, skin)
    put(img, s, 690, 1510, 9.8, "#17100a", "#ffe2a0", tone=tone, rot=-3, rim_px=7)
    glow(img, 768, 1000, 720, "#ffb03c", .22)
    smoke(img, [([(120, 1500), (230, 1250), (110, 1000), (240, 760), (140, 520)], [10, 40, 58, 50, 20]), ([(1420, 1450), (1330, 1200), (1450, 960), (1340, 720), (1430, 480)], [10, 40, 60, 46, 18]), ([(560, 420), (720, 330), (900, 400), (1060, 300)], [14, 40, 44, 14])])
    # the house: glasses up between the heads, then the heads
    for x in (300, 846):
        g = Fig().l([(0, 0), (3, -18), (8, -33)], [3.6, 2.9, 1.8]).dot(8.6, -34.6, 2, "#a86f3a")
        coupe(g, 9, -37, "#ffe6a6")
        put(img, g, x, 2060, 13, "#3f2814", "#e09a3a", rim_px=6)
    for k, x, y, sc, fl, o in [
        ("bob", 592, 1970, 9.6, False, dict(skin="#a86f3a", hair="#0c0704")), ("slick", 1110, 1970, 9.6, True, dict(skin="#a86f3a", hair="#0c0704")),
        ("hatback", 790, 2060, 10.5, False, dict(skin="#6b3f1c", trim="#8a5a22")),
        ("hat", 215, 2080, 12, False, dict(skin="#a86f3a", trim="#8a5a22")), ("bob", 1350, 2080, 12, True, dict(skin="#b87b42", hair="#0c0704"))]:
        put(img, bust(k, **o), x, y, sc, "#0f0805", "#e09a3a", flip=fl, tone="#3e2410", rim_dir=(0, -1), rim_px=6)
    return img


SCENES = {"COLIBRI": raincheck, "COTTON_CLUB": scarlet, "HAVANA_BAR": greased, "THE_JUNGLE": snitch, "LINCOLNS": violet, "JAZZ_HOUSE": brass}


def printed(img, seed):
    """one press for all six: vignette, paper grain, a hair of colour misregistration"""
    yy, xx = np.ogrid[0:H, 0:W]
    v = 1 - .34 * np.clip(np.hypot((xx - W / 2) / (W * .72), (yy - H * .46) / (H * .66)) - .55, 0, 1)
    img = np.clip(img * v[:, :, None], 0, 255).astype(np.uint8)
    img[:, :, 2] = cv2.warpAffine(img[:, :, 2], np.float32([[1, 0, 1.4], [0, 1, 0]]), (W, H), borderMode=cv2.BORDER_REPLICATE)
    r = np.random.default_rng(seed)
    g = cv2.GaussianBlur(r.normal(0, 1, (H, W)).astype(np.float32), (0, 0), 1.1) * 9
    g += cv2.resize(r.normal(0, 1, (H // 24, W // 24)).astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC) * 2.4
    img = np.clip(img.astype(np.float32) + g[:, :, None], 0, 255)
    return np.clip(img * np.array([.955, .985, 1.0]) + np.array([5, 6, 7]), 0, 255).astype(np.uint8)


def posters(out, only=None):
    os.makedirs(out, exist_ok=True)
    for i, (bar, *_r) in enumerate(CLUBS):
        if only and bar not in only:
            continue
        cv2.imwrite(os.path.join(out, bar + ".png"), printed(SCENES[bar](), 1927 + i))
        print(bar)


def install(src):
    for bar, name, *_r in CLUBS:
        hit = [p for p in (os.path.join(src, bar + e) for e in (".png", ".jpg", ".webp")) if os.path.exists(p)]
        if not hit:
            print("skipped (no file):", bar)
            continue
        im = Image.open(hit[0]).convert("RGB")
        w, h = im.size
        if w * 4 > h * 3:                               # cover-crop to 3:4, the centre across and a little above it down
            nw = h * 3 // 4
            im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
        else:
            nh = w * 4 // 3
            y = int((h - nh) * .4)
            im = im.crop((0, y, w, y + nh))
        im.resize((768, 1024), Image.LANCZOS).save(os.path.join(ROOT, "assets/art/bars", bar + ".jpg"), quality=92, subsampling=0)
        print("installed", name)


# ---------------------------------------------------------------- the framed collection (2:3 cards)

CW, CH = 1000, 1500


def framed(art, name, deep, gold):
    S = 2
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, CW * S, CH * S)
    c = cairo.Context(s)
    c.scale(S, S)

    def rr(x, y, w, h, r):
        c.new_sub_path()
        for a, px, py in ((-90, x + w - r, y + r), (0, x + w - r, y + h - r), (90, x + r, y + h - r), (180, x + r, y + r)):
            c.arc(px, py, r, math.radians(a), math.radians(a + 90))
        c.close_path()

    def stepped(x, y, w, h, st, n=2):
        p = []
        for sx, sy in ((0, 0), (1, 0), (1, 1), (0, 1)):
            cor = [(st * n, 0)] + [q for i in range(n) for q in ((st * (n - i - 0), st * (i + 1)), (st * (n - i - 1), st * (i + 1)))]
            cor = [(x + (w - q[0] if sx else q[0]), y + (h - q[1] if sy else q[1])) for q in cor]
            p += cor[::-1] if (sx, sy) in ((0, 0), (1, 1)) else cor
        c.move_to(*p[0])
        for q in p[1:]:
            c.line_to(*q)
        c.close_path()
    G, D = rgb(gold), tuple(v * .5 for v in rgb(gold))
    rr(2, 2, CW - 4, CH - 4, 34); c.set_source_rgb(*rgb(deep)); c.fill_preserve(); c.set_source_rgb(0.03, 0.025, 0.02); c.set_line_width(4); c.stroke()
    rr(16, 16, CW - 32, CH - 32, 24); c.set_source_rgb(*G); c.set_line_width(5); c.stroke()
    rr(26, 26, CW - 52, CH - 52, 18); c.set_source_rgb(*D); c.set_line_width(1.6); c.stroke()
    ax, ay, aw, ah = 52, 52, CW - 104, 1194
    im = Image.fromarray(cv2.cvtColor(art, cv2.COLOR_BGR2RGB)).convert("RGBA").resize((aw * S, ah * S), Image.LANCZOS)
    r, g, b, a = im.split()
    raw = bytearray(Image.merge("RGBA", (b, g, r, a)).tobytes())
    pic = cairo.ImageSurface.create_for_data(raw, cairo.FORMAT_ARGB32, aw * S, ah * S)
    stepped(ax, ay, aw, ah, 15); c.save(); c.clip_preserve(); c.scale(1 / S, 1 / S); c.set_source_surface(pic, ax * S, ay * S); c.paint(); c.restore()
    c.set_source_rgb(0.03, 0.025, 0.02); c.set_line_width(9); c.stroke_preserve(); c.set_source_rgb(*G); c.set_line_width(4); c.stroke()
    # title plaque
    py, ph = 1276, 146
    for sg in (-1, 1):                                   # a fan either side, folding out from behind the plaque
        for i in range(5):
            x0 = CW / 2 + sg * (CW / 2 - 62)
            c.move_to(CW / 2 + sg * 330, py + ph / 2); c.line_to(x0, py + 10 + i * (ph - 20) / 4); c.set_source_rgb(*D); c.set_line_width(2); c.stroke()
    stepped(96, py, CW - 192, ph, 13); c.set_source_rgb(0.045, 0.035, 0.028); c.fill_preserve(); c.set_source_rgb(*G); c.set_line_width(4); c.stroke()
    stepped(108, py + 12, CW - 216, ph - 24, 11); c.set_source_rgb(*D); c.set_line_width(1.6); c.stroke()
    for y in (py - 13, py + ph + 13):
        for sg in (-1, 1):
            c.move_to(CW / 2 + sg * 22, y); c.line_to(CW / 2 + sg * 250, y); c.set_source_rgb(*G); c.set_line_width(2); c.stroke()
        c.move_to(CW / 2, y - 8); c.line_to(CW / 2 + 9, y); c.line_to(CW / 2, y + 8); c.line_to(CW / 2 - 9, y); c.close_path(); c.set_source_rgb(*G); c.fill()
    buf = Image.frombuffer("RGBA", (CW * S, CH * S), bytes(s.get_data()), "raw", "BGRA", 0, 1).copy()
    d = ImageDraw.Draw(buf)
    f = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/PlayfairDisplay.ttf"), 78 * S)
    f.set_variation_by_axes([800])
    track = 5 * S
    tw = sum(d.textlength(ch, f) + track for ch in name) - track
    k = min(1.0, (CW - 268) * S / tw)
    f = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/PlayfairDisplay.ttf"), int(78 * S * k))
    f.set_variation_by_axes([800])
    tw = sum(d.textlength(ch, f) + track for ch in name) - track
    x, base_y = (CW * S - tw) / 2, (py + ph / 2) * S + int(78 * S * k) * .355
    for ch in name:
        d.text((x, base_y + 3 * S), ch, font=f, fill="#0a0706", anchor="ls")
        d.text((x, base_y), ch, font=f, fill="#f1dca8", anchor="ls")
        x += d.textlength(ch, f) + track
    return buf.resize((CW, CH), Image.LANCZOS)


def sheet(src, out):
    gap, pad = 46, 70
    W6 = pad * 2 + CW * 6 + gap * 5
    bg = Image.new("RGB", (W6, CH + pad * 2), "#0b0907")
    for i, (bar, name, deep, gold) in enumerate(CLUBS):
        p = next(q for q in (os.path.join(src, bar + e) for e in (".png", ".jpg")) if os.path.exists(q))
        card = framed(cv2.imread(p), name, deep, gold)
        card.save(os.path.splitext(out)[0] + "_%d_%s.png" % (i + 1, name.replace(" & ", " ").replace(" ", "_").lower()))
        bg.paste(card, (pad + i * (CW + gap), pad), card)
    bg.save(out)
    print(out, bg.size)


if __name__ == "__main__":
    cmd, a = sys.argv[1], sys.argv[2:]
    {"posters": lambda: posters(a[0], a[1:]), "install": lambda: install(a[0]), "sheet": lambda: sheet(a[0], a[1])}[cmd]()

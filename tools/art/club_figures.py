"""Noir silhouette figures for the six club posters: flat ink shapes with one rim light, halftone and an ink outline.
Coordinates: feet at (0,0), y up is negative, a standing adult is 100 units tall. Faces right unless flipped."""
import math
import cairocffi as cairo
import cv2
import numpy as np


def rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def shade(h, k):
    return '#%02x%02x%02x' % tuple(int(c * 255 * k) for c in rgb(h))


def curve(ctx, pts, closed=True, t=0.5):
    """Catmull-Rom through pts; a point given as (x, y, 1) is a sharp corner."""
    n = len(pts)
    P = [(p[0], p[1]) for p in pts]
    S = [len(p) > 2 for p in pts]
    ctx.move_to(*P[0])
    for i in range(n if closed else n - 1):
        a, b = P[i], P[(i + 1) % n]
        pa, nb = P[(i - 1) % n], P[(i + 2) % n]
        if not closed:
            pa = P[max(0, i - 1)]
            nb = P[min(n - 1, i + 2)]
        k = t / 3 * 2
        c1 = a if S[i] else (a[0] + (b[0] - pa[0]) * k / 2, a[1] + (b[1] - pa[1]) * k / 2)
        c2 = b if S[(i + 1) % n] else (b[0] - (nb[0] - a[0]) * k / 2, b[1] - (nb[1] - a[1]) * k / 2)
        ctx.curve_to(*c1, *c2, *b)
    if closed:
        ctx.close_path()


def limb(ctx, pts, ws):
    """a tapering limb along pts with half widths ws"""
    L, R = [], []
    for i, (x, y) in enumerate(pts):
        x0, y0 = pts[max(0, i - 1)]
        x1, y1 = pts[min(len(pts) - 1, i + 1)]
        d = math.hypot(x1 - x0, y1 - y0) or 1
        nx, ny = -(y1 - y0) / d, (x1 - x0) / d
        L.append((x + nx * ws[i], y + ny * ws[i]))
        R.append((x - nx * ws[i], y - ny * ws[i]))
    curve(ctx, L + R[::-1])


class Fig:
    """collects (kind, geometry, colour) and knows how to paint itself"""

    def __init__(self):
        self.ops = []

    def s(self, pts, col=None):
        self.ops.append(('s', pts, col))
        return self

    def l(self, pts, ws, col=None):
        self.ops.append(('l', pts, ws, col))
        return self

    def line(self, pts, w, col):
        self.ops.append(('line', pts, w, col))
        return self

    def dot(self, x, y, r, col=None):
        self.ops.append(('dot', x, y, r, col))
        return self

    def paint(self, ctx, body):
        for o in self.ops:
            col = o[-1] or body
            ctx.set_source_rgb(*rgb(col))
            if o[0] == 's':
                curve(ctx, o[1])
                ctx.fill()
            elif o[0] == 'l':
                limb(ctx, o[1], o[2])
                ctx.fill()
            elif o[0] == 'line':
                curve(ctx, o[1], closed=False)
                ctx.set_line_width(o[2])
                ctx.set_line_cap(cairo.LINE_CAP_ROUND)
                ctx.stroke()
            elif o[0] == 'dot':
                ctx.arc(o[1], o[2], o[3], 0, 7)
                ctx.fill()


# ---------------------------------------------------------------- parts

def fedora(f, x=0, y=0, band='#000000', hat=None):
    f.s([(x - 5, y - 91, 1), (x - 5.3, y - 85), (x - 4, y - 80.6), (x - 2.6, y - 81.4), (x - 2.4, y - 85.4), (x - .8, y - 85, 1), (x - .6, y - 91, 1)], '#0e0a08')
    f.s([(x - 5.6, y - 91), (x - 5.9, y - 96.5), (x - 3.6, y - 100), (x - .4, y - 98.6), (x + 3.4, y - 99.8), (x + 5.4, y - 96), (x + 5.6, y - 91)], hat)
    f.s([(x - 5.8, y - 93.4, 1), (x + 5.7, y - 92.8, 1), (x + 5.8, y - 90.6, 1), (x - 5.8, y - 90.6, 1)], band)
    f.s([(x - 10.5, y - 91.6), (x - 5, y - 91.6), (x + 5, y - 91.2), (x + 11.6, y - 87.6), (x + 5, y - 88.6), (x - 5, y - 89.2)], hat)


def profile(f, x=0, y=0, skin=None):
    f.s([(x - 4.6, y - 90), (x - 5, y - 85), (x - 3.6, y - 80), (x - 3, y - 76), (x + 2, y - 75), (x + 1.8, y - 79),
         (x + 3.8, y - 78.8), (x + 4.9, y - 80), (x + 4.7, y - 81.6), (x + 5.4, y - 82.4), (x + 4.9, y - 83.6), (x + 6.7, y - 84.6, 1), (x + 5.2, y - 87.6), (x + 5, y - 90)], skin)
    if skin:
        d = shade(skin, .7)
        f.s([(x - 4.6, y - 90, 1), (x - 5, y - 85), (x - 3.6, y - 80), (x - 3, y - 76), (x + .4, y - 75.2, 1), (x - .4, y - 80), (x + 1, y - 83.4), (x - .6, y - 86), (x - .2, y - 90, 1)], d)
        f.s([(x + 1.8, y - 87.4, 1), (x + 5.1, y - 87.9, 1), (x + 4.9, y - 86.2, 1), (x + 3, y - 85.6, 1)], shade(skin, .3))
        f.line([(x + 3, y - 81.4), (x + 4.7, y - 81.6)], .5, shade(skin, .4))


def trench_man(belt, shirt=None, arm=((4, -73), (12, -60), (21, -62)), skin=None, back_arm=True):
    f = Fig()
    f.s([(-8, -18, 1), (-1, -18, 1), (-1.6, -3), (2.4, -1), (2.6, 0, 1), (-7.4, 0, 1), (-7, -4)])
    f.s([(1, -18, 1), (8, -18, 1), (7.2, -3), (11.6, -1), (12, 0, 1), (1.8, 0, 1), (2.2, -4)])
    if back_arm:
        f.l([(-8.4, -72), (-11.6, -58), (-9.6, -44)], [3.6, 3.2, 2.5])
    profile(f, 0, 0, skin)
    f.s([(-12.6, -72), (-6, -78), (4, -77.4), (10, -73), (10.8, -60), (9, -50), (12, -32), (14.6, -15, 1), (-14, -14.4, 1), (-11.6, -34), (-9.6, -50), (-12.4, -62)])
    f.s([(-8, -85.4), (-7.4, -77), (0, -72), (5.6, -76), (7.2, -82.4), (3.4, -78.6), (-2, -78.4)])
    f.line([(-9.8, -50.5), (0, -49), (9.2, -51)], 1.5, belt)
    f.line([(3, -74), (3.6, -50), (5.4, -16)], .7, belt)
    f.line([(5.6, -76), (8.4, -69), (4, -64)], .7, belt)
    if arm:
        f.l(list(arm), [4.4, 3.7, 2.3])
        f.dot(arm[-1][0] + 1.2, arm[-1][1], 2.1, skin)
    fedora(f, 0, 0, belt)
    return f


def tux_man(shirt, skin=None, glass=None):
    f = Fig()
    f.s([(-8, -50, 1), (8, -50, 1), (6.4, -4), (10.6, -1), (10.8, 0, 1), (1.6, 0, 1), (.6, -40), (-1.6, -4), (1.4, -1), (1.4, 0, 1), (-8.4, 0, 1), (-7.6, -6)])
    f.s([(-12, -73), (-5, -78.6), (4, -78.6), (10.6, -73.6), (10.4, -58), (8.6, -46), (4, -44), (-9, -42), (-9.4, -56)])
    f.s([(-1, -77.6, 1), (6.4, -77.6, 1), (5.4, -60, 1)], shirt)
    f.s([(1, -76.8, 1), (4, -75.4, 1), (7, -77, 1), (7, -73.6, 1), (4, -75, 1), (1, -73.4, 1)], '#0c0a0a')
    profile(f, 1, 0, skin)
    f.s([(-4.4, -84), (-5.6, -91), (-2, -95.4), (4, -95), (6.6, -91.4), (3, -90.6), (-.6, -88.6), (-2, -83)])
    f.l([(-8.6, -72), (-11, -59), (-7, -50)], [3.4, 3, 2.3])
    f.l([(6, -72), (12.6, -61), (17, -70)], [4, 3.4, 2.1])
    f.dot(17.6, -71.4, 1.9, skin)
    if glass:
        coupe(f, 18.2, -73, glass)
    return f


def coupe(f, x, y, col):
    f.line([(x, y + 3), (x, y - 3)], .7, col)
    f.s([(x - 4.4, y - 7, 1), (x + 4.4, y - 7, 1), (x + 2.6, y - 4), (x, y - 2.8), (x - 2.6, y - 4)], col)


def flapper(dress=None, skin=None, trim='#e8c87a', glass=None, hair=None):
    f = Fig()
    f.l([(-2, -26), (-2.4, -12), (-1.6, -2)], [2.6, 2.1, 1.1], skin)
    f.l([(3, -26), (4.4, -12), (3.6, -2)], [2.6, 2.1, 1.1], skin)
    f.s([(-3.2, -3, 1), (0, -2.4), (3.4, 0, 1), (-1.4, 0, 1), (-3, 0, 1)])
    f.s([(2.2, -3, 1), (5.4, -2.4), (8.8, 0, 1), (4, 0, 1), (2.4, 0, 1)])
    f.s([(-2.4, -80), (2, -80), (2.4, -73), (6.6, -70), (6, -60), (-6.4, -60), (-7, -70), (-2.8, -73)], skin)
    f.s([(-6, -69, 1), (-2, -63), (2, -63), (5.8, -69, 1), (6.4, -58), (6, -48), (8.4, -38), (9.4, -28, 1), (-8.4, -28, 1), (-7.6, -38), (-5.6, -48), (-6.4, -58)], dress)
    for i in range(9):
        x = -8 + i * 2.1
        f.line([(x, -28.4), (x + .5, -22.6 + (i % 2))], .9, dress or trim)
    f.line([(-7.6, -40), (0, -37.6), (8, -40)], .9, trim)
    f.line([(-7.9, -36), (0, -33.6), (8.6, -36)], .6, trim)
    profile(f, -.4, 3, skin)
    f.s([(-5.6, -78.6), (-7, -86), (-4, -91.6), (1.4, -92), (4.6, -89), (4.4, -85.4), (1.6, -86), (.8, -82), (3, -79.4, 1), (-1.4, -78.4)], hair)
    f.line([(-6.4, -87), (-1, -88.6), (4.4, -87)], 1.2, trim)
    f.s([(-5, -87), (-9, -95), (-7.4, -101), (-4.6, -95)], trim)
    for i in range(6):
        f.dot(-2 + i * .9, -74.6 + 1.9 * math.sin(i / 5 * math.pi), .55, trim)
    f.l([(-5.8, -68), (-10, -58), (-6.6, -49)], [2, 1.7, 1.2], skin)
    f.l([(5.4, -68), (11, -60), (14.6, -69)], [2, 1.7, 1.1], skin)
    if glass:
        coupe(f, 15.4, -71.5, glass)
    return f


def singer(dress, shade, skin, hair, trim):
    """long gown, head lifted to the microphone, one hand at the stand, the other opened to the room"""
    f = Fig()
    f.l([(-5, -70), (-13, -63), (-22, -69)], [2, 1.7, 1.1], skin)
    f.s([(-2.4, -81), (2, -81), (2.4, -73), (6.8, -70), (6, -60), (-6.4, -60), (-7, -70), (-2.8, -73)], skin)
    f.s([(-6, -69.6, 1), (-1, -62), (5.9, -69.6, 1), (6.2, -60), (4.4, -50), (8.2, -38), (7, -22), (9.6, -8), (17, 0, 1), (-13, 0, 1), (-7.4, -10), (-6, -24), (-7.4, -38), (-4.4, -50), (-6.4, -60)], dress)
    f.s([(-6, -69.6, 1), (-4, -58), (-2.6, -48), (-4.4, -36), (-2.6, -20), (-6, 0, 1), (-13, 0, 1), (-7.4, -10), (-6, -24), (-7.4, -38), (-4.4, -50), (-6.4, -60)], shade)
    f.line([(4, -48), (2, -30), (5, -14), (10, -1)], .8, shade)
    f.line([(-4.8, -50.4), (0, -48.6), (4.6, -50.4)], 1.2, trim)
    profile(f, 0, 2.4, skin)
    f.s([(-5, -78.4), (-6.6, -86), (-4, -92), (1.4, -92.6), (4.8, -89.4), (4.4, -86), (1.8, -86.6), (1, -82.4), (3, -79.8, 1), (-1.2, -78.8)], hair)
    f.dot(-3, -89, 2.1, trim)
    f.l([(5.4, -69), (11, -60), (15.6, -68)], [2, 1.7, 1.1], skin)
    return f


def bust(kind, skin=None, trim='#e8c87a', hair=None, shirt=None):
    """head and shoulders, seen from behind or in profile, cut at the bottom by whatever is in front (y=0 is the cut)"""
    f = Fig()
    if kind in ('hat', 'hatback'):
        f.s([(-19, 0, 1), (-18, -16), (-11, -23.6), (-4, -26), (4, -26), (11, -23.6), (18, -16), (19, 0, 1)])
        if shirt:
            f.s([(-2, -26, 1), (4.6, -25.6, 1), (3, -8, 1)], shirt)
        if kind == 'hat':
            profile(f, 0, 50, skin)
        else:
            f.s([(-3.8, -24), (-4, -31), (-5.4, -36), (-5, -41, 1), (5, -41, 1), (5.4, -36), (4, -31), (3.8, -24)], skin)
            f.s([(-5.4, -35), (-5.2, -41, 1), (5.2, -41, 1), (5.4, -35), (0, -32.6)], '#0c0a0a')
        fedora(f, 0, 50, trim)
    elif kind == 'slick':
        f.s([(-18, 0, 1), (-17, -16), (-10, -23.6), (-4, -26), (4, -26), (10, -23.6), (17, -16), (18, 0, 1)])
        if shirt:
            f.s([(-3, -26, 1), (4.6, -26, 1), (2, -6, 1)], shirt)
            f.s([(-1.4, -25, 1), (1.6, -23.6, 1), (4.4, -25, 1), (4.4, -21.6, 1), (1.6, -23, 1), (-1.4, -21.6, 1)], '#0c0a0a')
        profile(f, 0, 50, skin)
        f.s([(-4.8, -34), (-6, -41), (-2.4, -45.6), (3.6, -45), (6, -41.4), (2.4, -40.6), (-1, -38.6), (-2.2, -33)], hair)
    elif kind == 'bob':
        f.s([(-13, 0, 1), (-12.6, -14), (-8, -20.6), (-2.6, -23), (2.6, -23), (8, -20.6), (12.4, -14), (13, 0, 1)], skin)
        f.s([(-13, 0, 1), (-11.6, -9), (-7, -13.6, 1), (0, -8), (7, -13.6, 1), (11.6, -9), (13, 0, 1)])
        profile(f, 0, 53, skin)
        f.s([(-5.2, -27), (-6.8, -35), (-4, -41), (1.4, -42), (5, -38.6), (4.6, -34.6), (1.8, -35.4), (1, -31), (3.2, -28.6, 1), (-1.4, -27)], hair)
        f.line([(-6.4, -36), (-1, -37.8), (4.6, -36)], 1.3, trim)
        f.s([(-5, -36), (-9.6, -45), (-7.6, -51), (-4.6, -44)], trim)
        for i in range(7):
            f.dot(-3 + i, -21 + 2.4 * math.sin(i / 6 * math.pi), .6, trim)
    return f


# ---------------------------------------------------------------- compositing (BGR uint8 canvases)

def put(img, fig, x, y, scale, body, rim=None, rim_dir=(1, -1), rim_px=5, flip=False, outline=4, tone=None, rot=0.0, fade=0):
    """paints one figure on img. rim: colour of the light on its edge facing rim_dir. tone: halftone colour on the shadow side"""
    H, W = img.shape[:2]
    surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H)
    ctx = cairo.Context(surf)
    ctx.translate(x, y)
    ctx.rotate(math.radians(rot))
    ctx.scale(-scale if flip else scale, scale)
    fig.paint(ctx, body)
    a = np.ndarray((H, W, 4), np.uint8, bytearray(surf.get_data())).copy()
    mask = a[:, :, 3]
    if fade:                                      # dissolves into the dark at the bottom
        g = np.clip((y - np.arange(H)) / fade, 0, 1)[:, None]
        mask = (mask * g).astype(np.uint8)
        a[:, :, :3] = (a[:, :, :3] * g[:, :, None]).astype(np.uint8)
    if outline:
        k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (outline * 2 + 1,) * 2)
        o = cv2.dilate(mask, k)
        img[:] = (img * (1 - o[:, :, None] / 255.0) + np.array([9, 9, 12]) * (o[:, :, None] / 255.0)).astype(np.uint8)
    col = a[:, :, :3].astype(np.float32)
    if tone:
        yy, xx = np.mgrid[0:H, 0:W]
        step = 9
        u = (xx + yy) * .7071 % step - step / 2
        v = (xx - yy) * .7071 % step - step / 2
        M = np.float32([[1, 0, -rim_dir[0] * 26], [0, 1, -rim_dir[1] * 10]])
        lit = cv2.GaussianBlur(cv2.warpAffine(255 - mask, M, (W, H), borderValue=255), (0, 0), 14) / 255.0
        r = lit * 4.2
        dots = np.clip(r - np.sqrt(u * u + v * v) + .5, 0, 1)[:, :, None] * (mask[:, :, None] / 255.0)
        dark = (col.max(axis=2, keepdims=True) < 60)
        col = np.where(dark, col * (1 - dots) + np.array(rgb(tone)[::-1]) * 255 * dots, col)
    if rim:
        M = np.float32([[1, 0, -rim_dir[0] * rim_px], [0, 1, -rim_dir[1] * rim_px]])
        sh = cv2.warpAffine(mask, M, (W, H))
        e = (cv2.subtract(mask, sh) / 255.0)[:, :, None]
        col = col * (1 - e) + np.array(rgb(rim)[::-1]) * 255 * e
    m = mask[:, :, None] / 255.0
    img[:] = np.clip(img * (1 - m) + (col * m if not fade else col * m), 0, 255).astype(np.uint8)

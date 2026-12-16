#!/usr/bin/env python3
"""v38: put OUR cards into the painted menu scene (assets/art/menu/club_table.jpg).

The illustration came with ordinary playing cards (spades, hearts, a king, a blue back). This lays, in perspective,
  * our card back (assets/art/cards/card_back.jpg) on every card held in a hand or lying face down, and
  * real game card faces (rendered from CardView by tools/design/render_club_faces.gd) on the cards lying face up,
over the painting. Fingers (skin and nail colours inside a card) stay in front of the cards; each card gets the
painting's ink outline and takes the local lamp shading of the card it covers.

  python3 tools/design/club_cards.py            # src: tools/design/src/club_table_src.jpg -> assets/art/menu/club_table.jpg
  python3 tools/design/club_cards.py --debug    # also /tmp/club_cards_debug.png with every quad outlined

Quads are in the source's pixels (1720x1530), corners in the card's own order: top-left, top-right, bottom-right,
bottom-left of the card as printed (for a card lying sideways its printed top points left or right).
"""
import sys
import cv2
import numpy as np

ROOT = __file__.rsplit("/tools/", 1)[0]
SRC = ROOT + "/tools/design/src/club_table_src.jpg"
OUT = ROOT + "/assets/art/menu/club_table.jpg"
BACK = ROOT + "/assets/art/cards/card_back.jpg"
FACES = ROOT + "/tools/design/src/club_faces/"

# drawn in this order: a card later in the list lies over the ones before it
CARDS = [
    # Vito's hand: three backs, fanned (back card first)
    ("back", [(583, 1027), (606, 1017), (598, 1066), (575, 1076)]),
    ("back", [(607, 1012), (635, 1006), (613, 1066), (585, 1072)]),
    ("back", [(631, 1003), (662, 1007), (632, 1072), (601, 1068)]),
    # Lola's hand
    ("back", [(836, 839), (856, 837), (857, 876), (837, 877)]),
    ("back", [(857, 833), (877, 836), (868, 883), (848, 880)]),
    ("back", [(882, 831), (915, 845), (894, 894), (862, 880)]),
    # Dutch's hand
    ("back", [(1366, 1035), (1378, 1030), (1419, 1098), (1407, 1103)]),
    ("back", [(1378, 1024), (1398, 1018), (1422, 1079), (1402, 1085)]),
    ("back", [(1398, 1012), (1445, 1012), (1464, 1080), (1417, 1080)]),
    # face down on the felt by Vito (lying sideways: printed top to the right)
    ("back", [(743, 1144), (715, 1167), (630, 1158), (658, 1135)]),
    ("back", [(720, 1158), (705, 1179), (612, 1162), (648, 1143)]),
    # face up on the felt (sideways: printed top to the left -> corners near-left, far-left, far-right, near-right)
    ("f_jazz", [(790, 1222), (770, 1198), (853, 1185), (885, 1208)]),
    ("f_colibri", [(1228, 1223), (1203, 1199), (1284, 1183), (1310, 1207)]),
    ("f_cotton", [(1208, 1210), (1183, 1187), (1270, 1179), (1296, 1203)]),
    # at the near rail, facing the player
    ("f_havana", [(815, 1291), (875, 1299), (843, 1360), (765, 1340)]),
    ("f_raid", [(878, 1299), (960, 1309), (945, 1370), (845, 1361)]),
]

SS = 4  # supersampling for antialiased edges


def back_texture() -> np.ndarray:
    """Our back with a thin cream card-stock edge and rounded corners, as BGRA."""
    b = cv2.imread(BACK)
    h, w = 728, 520
    b = cv2.resize(b, (w - 28, h - 28), interpolation=cv2.INTER_AREA)
    t = np.zeros((h, w, 4), np.uint8)
    t[:, :, :3] = (176, 205, 222)          # cream edge (BGR)
    t[14:h - 14, 14:w - 14, :3] = b
    t[:, :, 3] = rounded_mask(w, h, 34)
    return t


def rounded_mask(w: int, h: int, r: int) -> np.ndarray:
    m = np.zeros((h, w), np.uint8)
    cv2.rectangle(m, (r, 0), (w - r, h), 255, -1)
    cv2.rectangle(m, (0, r), (w, h - r), 255, -1)
    for cx, cy in [(r, r), (w - r, r), (w - r, h - r), (r, h - r)]:
        cv2.circle(m, (cx, cy), r, 255, -1, cv2.LINE_AA)
    return m


def face_texture(name: str) -> np.ndarray:
    f = cv2.imread(FACES + name + ".png", cv2.IMREAD_UNCHANGED)
    f = cv2.resize(f, (520, 728), interpolation=cv2.INTER_CUBIC)
    a = np.minimum(f[:, :, 3], rounded_mask(520, 728, 26))
    f[:, :, 3] = a
    return f


def skin_mask(img: np.ndarray) -> np.ndarray:
    """Fingers and red nails: warm, saturated pixels (the cards themselves are grey-blue or cream)."""
    hsv = cv2.cvtColor(img, cv2.COLOR_BGR2HSV)
    hch, s, v = hsv[:, :, 0], hsv[:, :, 1], hsv[:, :, 2]
    warm = ((hch <= 22) | (hch >= 170)) & (s >= 70) & (v >= 60)
    m = warm.astype(np.uint8) * 255
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))
    m = cv2.dilate(m, np.ones((3, 3), np.uint8))
    return cv2.GaussianBlur(m, (3, 3), 0)


HELD = 9   # the first nine entries are held in a hand (fingers in front); the rest lie on the felt


def grow(q: np.ndarray, f: float) -> np.ndarray:
    c = q.mean(axis=0)
    return (c + (q - c) * f).astype(np.float32)


def clear_felt(src: np.ndarray) -> np.ndarray:
    """Take the old playing cards off the felt (anything not felt-green round each table card) before ours go down."""
    hsv = cv2.cvtColor(src, cv2.COLOR_BGR2HSV)
    felt = (hsv[:, :, 0] >= 40) & (hsv[:, :, 0] <= 95) & (hsv[:, :, 1] >= 55)
    region = np.zeros(src.shape[:2], np.uint8)
    for _name, quad in CARDS[HELD:]:
        cv2.fillPoly(region, [grow(np.array(quad, np.float32), 1.14).astype(np.int32)], 255)
    m = ((region > 0) & ~felt).astype(np.uint8) * 255
    m = cv2.dilate(m, np.ones((3, 3), np.uint8))
    return cv2.inpaint(src, m, 6, cv2.INPAINT_TELEA)


def main() -> None:
    debug = "--debug" in sys.argv
    src = cv2.imread(SRC)
    H, W = src.shape[:2]
    skin = skin_mask(src).astype(np.float32) / 255.0
    src = clear_felt(src)
    out = src.astype(np.float32)
    lum = cv2.cvtColor(src, cv2.COLOR_BGR2GRAY).astype(np.float32)
    lum_blur = cv2.GaussianBlur(lum, (0, 0), 6)
    warm = np.array([0.86, 0.95, 1.06], np.float32)   # BGR: the lamp's amber
    tex_cache = {}
    dbg = src.copy()
    for idx, (name, quad) in enumerate(CARDS):
        if name not in tex_cache:
            tex_cache[name] = back_texture() if name == "back" else face_texture(name)
        q = grow(np.array(quad, np.float32), 1.07 if idx < HELD else 1.04)   # covers the old card's own edge
        # shrink the texture to about the size it lands at first (warpPerspective has no mipmaps: no shimmer on edges)
        edge = max(np.linalg.norm(q[1] - q[0]), np.linalg.norm(q[2] - q[3]), np.linalg.norm(q[3] - q[0]) / 1.4, np.linalg.norm(q[2] - q[1]) / 1.4)
        tw_t = int(np.clip(edge * SS * 1.2, 24, 520))
        tex = cv2.resize(tex_cache[name], (tw_t, int(tw_t * 1.4)), interpolation=cv2.INTER_AREA)
        th, tw = tex.shape[:2]
        x0, y0 = np.floor(q.min(axis=0)).astype(int) - 3
        x1, y1 = np.ceil(q.max(axis=0)).astype(int) + 3
        x0, y0 = max(0, x0), max(0, y0)
        x1, y1 = min(W, x1), min(H, y1)
        bw, bh = x1 - x0, y1 - y0
        # warp at SS x into the box, then downsample: antialiased edges
        dst = ((q - np.array([x0, y0], np.float32)) * SS).astype(np.float32)
        M = cv2.getPerspectiveTransform(np.array([[0, 0], [tw, 0], [tw, th], [0, th]], np.float32), dst)
        big = cv2.warpPerspective(tex, M, (bw * SS, bh * SS), flags=cv2.INTER_LINEAR, borderValue=(0, 0, 0, 0))
        # the painting's ink outline round the card
        ink = np.zeros((bh * SS, bw * SS), np.uint8)
        cv2.polylines(ink, [dst.astype(np.int32)], True, 255, max(2, int(1.3 * SS)), cv2.LINE_AA)
        small = cv2.resize(big, (bw, bh), interpolation=cv2.INTER_AREA).astype(np.float32)
        ink_s = cv2.resize(ink, (bw, bh), interpolation=cv2.INTER_AREA).astype(np.float32) / 255.0
        rgb, a = small[:, :, :3], small[:, :, 3] / 255.0
        # lamp shading of the card it replaces: brighter/darker in the same places, in the painting's warm light
        region = lum_blur[y0:y1, x0:x1]
        inside = a > 0.5
        ref = float(np.median(region[inside])) if inside.any() else 128.0
        shade = np.clip(region / max(ref, 1.0), 0.78, 1.18)
        level = 0.92 if name == "back" else 0.80                 # face cards sit a little darker, under the lamp's falloff
        rgb = rgb * warm * (shade * level)[:, :, None]
        rgb = rgb * (1 - ink_s[:, :, None] * 0.85) + np.array([16, 20, 24], np.float32) * (ink_s[:, :, None] * 0.85)
        alpha = np.clip(np.maximum(a, ink_s), 0, 1)
        if idx < HELD:
            alpha = alpha * (1.0 - skin[y0:y1, x0:x1])
        out[y0:y1, x0:x1] = out[y0:y1, x0:x1] * (1 - alpha[:, :, None]) + np.clip(rgb, 0, 255) * alpha[:, :, None]
        if debug:
            cv2.polylines(dbg, [q.astype(np.int32)], True, (0, 255, 255), 1, cv2.LINE_AA)
    res = np.clip(out, 0, 255).astype(np.uint8)
    cv2.imwrite(OUT, res, [cv2.IMWRITE_JPEG_QUALITY, 90])
    print("wrote", OUT)
    if debug:
        cv2.imwrite("/tmp/club_cards_debug.png", dbg)


if __name__ == "__main__":
    main()

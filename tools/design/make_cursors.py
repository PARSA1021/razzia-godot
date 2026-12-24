#!/usr/bin/env python3
"""v36: the game's mouse cursors (assets/ui/cursor/), drawn here at 4x and downsampled — no third-party art.
  arrow    an ivory Art Deco arrow, brass rim, a gold diamond at the tail      (hotspot = tip)
  pointer  a white-gloved hand, index finger up (1920s show glove), brass cuff  (hotspot = fingertip)
  text     a brass I-beam for the name field                                   (hotspot = centre)
  busy     a brass hourglass                                                   (hotspot = centre)
Sizes 32 / 48 / 64 (ui/cursor.gd picks one by screen scale). Hotspots in ui/cursor.gd.
    python3 tools/design/make_cursors.py
"""
import os

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "ui", "cursor")
S = 256                      # drawing canvas (64 px * 4)
IVORY = (244, 234, 210, 255)
IVORY_SH = (205, 188, 150, 255)
BRASS = (190, 152, 88, 255)
BRASS_DK = (110, 80, 36, 255)
GOLD = (240, 200, 105, 255)
INK = (18, 13, 9, 255)


def shadowed(layer):
    a = layer.split()[3].filter(ImageFilter.GaussianBlur(6))
    sh = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    sh.putalpha(a.point(lambda v: int(v * 0.55)))
    base = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    base.alpha_composite(sh, (6, 9))
    base.alpha_composite(layer)
    return base


def arrow():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    tip = (14, 10)
    pts = [tip, (14, 178), (58, 138), (88, 206), (118, 192), (90, 128), (150, 126)]
    d.polygon(pts, fill=INK)
    inner = [(26, 38), (26, 150), (60, 118), (92, 186), (104, 180), (74, 116), (120, 114)]
    d.polygon(inner, fill=IVORY)
    # a brass rule down the arrow's spine (Art Deco inlay)
    d.line([(32, 56), (32, 138)], fill=BRASS, width=7)
    d.line([(40, 70), (84, 112)], fill=BRASS, width=5)
    # the shaded lower half of the face
    d.polygon([(26, 150), (60, 118), (92, 186), (104, 180), (74, 116), (70, 116), (58, 112)], fill=IVORY_SH)
    # gold diamond at the tail
    cx, cy, r = 104, 196, 16
    d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=GOLD, outline=INK, width=4)
    return shadowed(im)


def pointer():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # the glove: index finger up, other fingers curled, rounded palm; black outline then white fill
    def glove(fill, grow):
        g = grow
        d.rounded_rectangle([84 - g, 8 - g, 124 + g, 128 + g], radius=20 + g, fill=fill)          # index finger
        d.rounded_rectangle([60 - g, 100 - g, 190 + g, 206 + g], radius=38 + g, fill=fill)        # palm + curled fingers
        d.rounded_rectangle([118 - g, 86 - g, 152 + g, 134 + g], radius=16 + g, fill=fill)        # middle knuckle
        d.rounded_rectangle([146 - g, 94 - g, 178 + g, 138 + g], radius=15 + g, fill=fill)        # ring knuckle
        d.ellipse([32 - g, 112 - g, 86 + g, 168 + g], fill=fill)                                  # thumb
    glove(INK, 8)
    glove(IVORY, 0)
    # glove seams (the three stitched lines on the back of a show glove)
    for x in (110, 136, 160):
        d.line([(x, 150), (x - 4, 190)], fill=IVORY_SH, width=5)
    d.line([(100, 36), (100, 96)], fill=IVORY_SH, width=4)
    # brass cuff
    d.rounded_rectangle([66, 200, 186, 240], radius=10, fill=INK)
    d.rounded_rectangle([72, 204, 180, 234], radius=8, fill=BRASS)
    d.line([(78, 219), (174, 219)], fill=BRASS_DK, width=4)
    d.polygon([(126, 208), (134, 219), (126, 230), (118, 219)], fill=GOLD)
    return shadowed(im)


def text_beam():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for fill, g in ((INK, 7), (BRASS, 0)):
        d.rectangle([120 - g, 44 - g, 136 + g, 212 + g], fill=fill)
        d.rounded_rectangle([84 - g, 36 - g, 172 + g, 54 + g], radius=6, fill=fill)
        d.rounded_rectangle([84 - g, 202 - g, 172 + g, 220 + g], radius=6, fill=fill)
    d.line([(128, 60), (128, 196)], fill=GOLD, width=4)
    return shadowed(im)


def busy():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for fill, g in ((INK, 7), (BRASS, 0)):
        d.rounded_rectangle([64 - g, 22 - g, 192 + g, 44 + g], radius=6, fill=fill)
        d.rounded_rectangle([64 - g, 212 - g, 192 + g, 234 + g], radius=6, fill=fill)
    d.polygon([(80, 44), (176, 44), (136, 128), (176, 212), (80, 212), (120, 128)], fill=INK)
    d.polygon([(92, 52), (164, 52), (128, 122), (164, 204), (92, 204), (128, 134)], fill=(236, 226, 200, 200))
    d.polygon([(104, 70), (152, 70), (128, 112)], fill=GOLD)                    # sand still above
    d.polygon([(100, 200), (156, 200), (128, 168)], fill=GOLD)                  # sand below
    return shadowed(im)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in (("arrow", arrow), ("pointer", pointer), ("text", text_beam), ("busy", busy)):
        big = fn()
        for px in (32, 48, 64):
            big.resize((px, px), Image.LANCZOS).save(os.path.join(OUT, "%s_%d.png" % (name, px)))
    # a preview strip on felt
    prev = Image.new("RGBA", (64 * 4 * 2 + 40, 160), (15, 42, 31, 255))
    x = 10
    for name in ("arrow", "pointer", "text", "busy"):
        im = Image.open(os.path.join(OUT, "%s_64.png" % name))
        prev.alpha_composite(im, (x, 10))
        prev.alpha_composite(Image.open(os.path.join(OUT, "%s_32.png" % name)), (x + 70, 100))
        x += 132
    prev.save("/tmp/cursor_preview.png")
    print("CURSORS", OUT)


if __name__ == "__main__":
    main()

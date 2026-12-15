#!/usr/bin/env python3
"""v30: caption overlays for the trailer (tools/make_trailer.sh). 1920x1080 transparent PNGs:
a dark band at the foot of the frame with a Korean line (Nanum Myeongjo) and its English line (Playfair) under it.
    python3 tools/trailer_captions.py OUT_DIR
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = os.path.join(ROOT, "assets", "fonts")
W, H = 1920, 1080
CREAM = (243, 232, 207, 255)
GOLD = (226, 183, 92, 255)

CAPTIONS = {
    "a": ("시카고, 1927. 여섯 개의 술집.", "Chicago, 1927. Six speakeasies. One night."),
    "b": ("경찰 단속 한 장이면, 판이 뒤집힌다.", "One police raid can flip the whole table."),
    "c": ("나눠 가질까, 결투할까?", "Split the take — or settle it with dice."),
    "d": ("라이벌 7명 · 유물 18종 · 최대 8인 테이블", "7 rivals · 18 relics · tables of up to 8"),
}
END = ("스팀 위시리스트에 추가하세요", "Wishlist on Steam")


def text_layer(lines, y0):
    """lines: [(text, font, colour)] stacked from y0, centred, with a soft shadow; a gold rule after the first."""
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    top = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ds, dt = ImageDraw.Draw(shadow), ImageDraw.Draw(top)
    y = y0
    for i, (txt, font, col) in enumerate(lines):
        w = dt.textlength(txt, font=font)
        ds.text(((W - w) / 2 + 3, y + 4), txt, font=font, fill=(0, 0, 0, 210))
        dt.text(((W - w) / 2, y), txt, font=font, fill=col)
        y += font.size + 22
        if i == 0:
            dt.line([(W / 2 - 160, y + 4), (W / 2 + 160, y + 4)], fill=(226, 183, 92, 220), width=2)
            y += 24
    return Image.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(4)), top)


def band():
    """dark from about 60% of the height down, so the words read over the hand of cards"""
    col = Image.new("L", (1, H), 0)
    for y in range(H):
        t = max(0.0, (y - 640) / (H - 640))
        col.putpixel((0, y), int(225 * min(1.0, t * 1.3)))
    layer = Image.new("RGBA", (W, H), (6, 4, 2, 0))
    layer.putalpha(col.resize((W, H)))
    return layer


def main(out):
    os.makedirs(out, exist_ok=True)
    ko = ImageFont.truetype(os.path.join(FONTS, "NanumMyeongjo-ExtraBold-KS.ttf"), 64)
    en = ImageFont.truetype(os.path.join(FONTS, "PlayfairDisplay.ttf"), 32)
    b = band()
    for key, (k, e) in CAPTIONS.items():
        img = Image.alpha_composite(b, text_layer([(k, ko, CREAM), (e, en, GOLD)], 870))
        img.save(os.path.join(out, "cap_%s.png" % key))
    big_ko = ImageFont.truetype(os.path.join(FONTS, "NanumMyeongjo-ExtraBold-KS.ttf"), 58)
    big_en = ImageFont.truetype(os.path.join(FONTS, "PlayfairDisplay.ttf"), 40)
    end = text_layer([(END[0], big_ko, CREAM), (END[1], big_en, GOLD)], 760)
    end.save(os.path.join(out, "cap_end.png"))
    print("CAPTIONS", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "/tmp/zocari_trailer/work")

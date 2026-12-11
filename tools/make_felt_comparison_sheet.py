#!/usr/bin/env python3
"""
Creates a 3-panel felt color comparison image:
1. Burgundy (#3d121a)
2. Deep Plum (#2e102e)
3. Dark Brown (#2b1c12)
Includes both overall board overview and 1:1 hand crop comparison.
"""

import os
from PIL import Image, ImageDraw, ImageFont

IN_DIR = "tools/screenshots/theme_validation"
OUT_FILE = os.path.join(IN_DIR, "felt_comparison_overview.png")

CANDIDATES = [
    ("felt_cand_1_burgundy.png", "Option 1: 버건디 (Burgundy #3d121a)", (220, 100, 110)),
    ("felt_cand_2_plum.png", "Option 2: 짙은 자두색 (Deep Plum #2e102e)", (200, 120, 210)),
    ("felt_cand_3_dark_brown.png", "Option 3: 짙은 갈색 (Dark Brown #2b1c12)", (210, 170, 120))
]

def make_felt_sheet():
    sheet_w = 1280
    sheet_h = 920

    sheet = Image.new("RGB", (sheet_w, sheet_h), (12, 16, 14))
    draw = ImageDraw.Draw(sheet)

    # Top Banner
    draw.rectangle([0, 0, sheet_w, 60], fill=(18, 24, 20))
    draw.text((36, 14), "CIRCUS THEME: PHASE 3 FELT COLOR COMPARISON (base_color)", fill=(212, 175, 55))
    draw.text((36, 36), "Testing card readability (Scarlet Alibi & RAID) across 3 felt candidates", fill=(170, 180, 175))

    # Top Row: Scaled full board overviews (3 columns)
    # Each image scaled to 380 x 238
    ov_w, ov_h = 380, 238
    gap_x = 30
    start_x = (sheet_w - (3 * ov_w + 2 * gap_x)) // 2
    top_y = 85

    # Bottom Row: 1:1 hand crop area (focusing on RAID + Scarlet Alibi cards)
    # Hand card crop from 1280x800: x=250..650, y=470..790 (width=400, height=320)
    crop_box = (240, 480, 640, 780) # 400x300
    crop_w, crop_h = 380, 285

    for i, (fn, label, col) in enumerate(CANDIDATES):
        x = start_x + i * (ov_w + gap_x)
        p = os.path.join(IN_DIR, fn)
        if not os.path.exists(p):
            continue

        im = Image.open(p)

        # 1. Full board preview
        ov = im.resize((ov_w, ov_h), Image.Resampling.LANCZOS)
        sheet.paste(ov, (x, top_y))
        draw.rectangle([x - 1, top_y - 1, x + ov_w + 1, top_y + ov_h + 1], outline=col, width=2)
        draw.text((x, top_y + ov_h + 8), label, fill=col)

        # 2. Hand area crop
        crop_im = im.crop(crop_box).resize((crop_w, crop_h), Image.Resampling.LANCZOS)
        bot_y = 400
        sheet.paste(crop_im, (x, bot_y))
        draw.rectangle([x - 1, bot_y - 1, x + crop_w + 1, bot_y + crop_h + 1], outline=col, width=2)
        draw.text((x, bot_y + crop_h + 8), f"Zoom: Hand & Felt Contrast ({label.split(':')[0]})", fill=(200, 200, 200))

    sheet.save(OUT_FILE)
    print(f"Saved felt comparison overview to: {OUT_FILE}")

if __name__ == "__main__":
    make_felt_sheet()

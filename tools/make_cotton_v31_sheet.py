#!/usr/bin/env python3
"""
Generates Scarlet Alibi v3.1 Style Comparison Sheet (170x235 in-game hand scale)
Compares v3.1 Candidate #1, Candidate #2, and previous v3 rejected version for style evolution contrast.
"""

import os
from PIL import Image, ImageDraw

CANDIDATES_DIR = "themes/circus/_candidates/zocker_COTTON_CLUB"
REJECTED_DIR = "themes/circus/_candidates/_rejected_v3/zocker_COTTON_CLUB"
OUT_DIR = "tools/screenshots/theme_validation"
OUT_FILE = os.path.join(OUT_DIR, "cotton_club_v31_comparison_sheet.png")

def make_sheet():
    os.makedirs(OUT_DIR, exist_ok=True)
    sheet_w = 1280
    sheet_h = 580

    sheet = Image.new("RGB", (sheet_w, sheet_h), (14, 18, 16))
    draw = ImageDraw.Draw(sheet)

    # Top Banner
    draw.rectangle([0, 0, sheet_w, 64], fill=(22, 28, 24))
    draw.text((36, 14), "CIRCUS THEME v3.1: SCARLET ALIBI STYLE VERIFICATION SHEET", fill=(212, 175, 55))
    draw.text((36, 38), "Vintage 1920s colorful stone lithograph print style (170x235px hand scale with die pip slot overlay)", fill=(170, 180, 175))

    card_w = 170
    card_h = 235
    dw, dh = 46, 46

    # 3 cards displayed:
    # 1: v3.1 Candidate #1 (Colorful Stone Lithograph)
    # 2: v3.1 Candidate #2 (Colorful Stone Lithograph)
    # 3: [Reference] v3 Rejected (Previous Desaturated Noir) for direct contrast
    cards = [
        {
            "title": "v3.1 Candidate #1",
            "subtitle": "Warm carnival bulbs, harlequin pattern",
            "path": os.path.join(CANDIDATES_DIR, "candidate_1.jpg"),
            "badge_col": (230, 80, 90),
            "border_col": (212, 175, 55)
        },
        {
            "title": "v3.1 Candidate #2",
            "subtitle": "Velvet canopy, playful sly diva & pierrot",
            "path": os.path.join(CANDIDATES_DIR, "candidate_2.jpg"),
            "badge_col": (230, 80, 90),
            "border_col": (212, 175, 55)
        },
        {
            "title": "[Ref] v3 Rejected",
            "subtitle": "Previous desaturated noir style (for contrast)",
            "path": os.path.join(REJECTED_DIR, "candidate_1.jpg"),
            "badge_col": (120, 120, 120),
            "border_col": (80, 80, 80)
        }
    ]

    col_xs = [200, 555, 910]
    card_y = 130

    for i, item in enumerate(cards):
        x = col_xs[i]
        p = item["path"]

        # Title & Subtitle
        draw.text((x, card_y - 44), item["title"], fill=item["badge_col"])
        draw.text((x, card_y - 24), item["subtitle"], fill=(180, 180, 180))

        # Card Border
        draw.rectangle([x - 2, card_y - 2, x + card_w + 2, card_y + card_h + 2], outline=item["border_col"], width=2)

        if os.path.exists(p):
            im = Image.open(p).resize((card_w, card_h), Image.Resampling.LANCZOS)
            sheet.paste(im, (x, card_y))
        else:
            draw.rectangle([x, card_y, x + card_w, card_y + card_h], fill=(30, 30, 30))
            draw.text((x + 20, card_y + 100), "Missing", fill=(200, 100, 100))

        # Die Pip Box (Bottom-Right)
        box_x0 = x + card_w - dw - 6
        box_y0 = card_y + card_h - dh - 6
        box_x1 = x + card_w - 6
        box_y1 = card_y + card_h - 6

        draw.rectangle([box_x0, box_y0, box_x1, box_y1], fill=(20, 16, 12), outline=(184, 143, 70), width=2)
        draw.text((box_x0 + 16, box_y0 + 14), "2", fill=(240, 220, 160))

        # Status note under card
        status_text = "READY FOR PICK" if "v3.1" in item["title"] else "REJECTED (TOO NOIR)"
        status_col = (100, 255, 150) if "v3.1" in item["title"] else (160, 160, 160)
        draw.text((x, card_y + card_h + 12), status_text, fill=status_col)

    # Info panel at bottom
    info_y = 440
    draw.rectangle([36, info_y, sheet_w - 36, info_y + 100], fill=(20, 26, 22), outline=(60, 75, 68), width=1)
    draw.text((56, info_y + 14), "STYLE CRITERIA EVALUATION (v3.1 colorful lithograph vs v3 noir)", fill=(212, 175, 55))
    eval_lines = [
        "- Color Palette: Rich crimson red dominant, cream fur, gold & teal diamond accents, warm yellow carnival bulbs.",
        "- Contrast & Outlines: Bold black ink outlines preserved with light halftone texture (stone lithograph feel).",
        "- Corner Usability: Lower-right corner contains natural dark curtain / coat shadow, ensuring die pip '2' is 100% legible."
    ]
    for idx, el in enumerate(eval_lines):
        draw.text((56, info_y + 38 + idx * 20), el, fill=(210, 220, 215))

    sheet.save(OUT_FILE)
    print(f"Saved v3.1 Scarlet Alibi comparison sheet to: {OUT_FILE}")

if __name__ == "__main__":
    make_sheet()

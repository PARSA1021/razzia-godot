#!/usr/bin/env python3
"""
Generates Candidate Comparison Sheet (170x235 in-game hand scale)
for razzia, zocker_COTTON_CLUB, and zocker_COLIBRI (3 candidates each).
"""

import os
from PIL import Image, ImageDraw, ImageFont

CANDIDATES_DIR = "themes/circus/_candidates"
OUT_DIR = "tools/screenshots/theme_validation"
OUT_FILE = os.path.join(OUT_DIR, "candidate_comparison_sheet.png")

CARDS = [
    {
        "id": "razzia",
        "title": "1. RAID / POLICE (razzia.jpg)",
        "accent": (60, 100, 200),
        "corner_symbol": "!",
        "corner_border": (220, 80, 70),
        "corner_fill": (40, 16, 16),
        "corner_text_col": (255, 180, 180)
    },
    {
        "id": "zocker_COTTON_CLUB",
        "title": "2. SCARLET ALIBI (zocker_COTTON_CLUB.jpg)",
        "accent": (210, 50, 70),
        "corner_symbol": "2",
        "corner_border": (184, 143, 70),
        "corner_fill": (20, 16, 12),
        "corner_text_col": (240, 220, 160)
    },
    {
        "id": "zocker_COLIBRI",
        "title": "3. COLIBRI (zocker_COLIBRI.jpg)",
        "accent": (50, 130, 220),
        "corner_symbol": "1",
        "corner_border": (184, 143, 70),
        "corner_fill": (20, 16, 12),
        "corner_text_col": (240, 220, 160)
    }
]

def make_sheet():
    os.makedirs(OUT_DIR, exist_ok=True)
    sheet_w = 1280
    sheet_h = 1000

    sheet = Image.new("RGB", (sheet_w, sheet_h), (12, 16, 14))
    draw = ImageDraw.Draw(sheet)

    # Top Banner
    draw.rectangle([0, 0, sheet_w, 64], fill=(18, 26, 22))
    draw.text((36, 14), "CIRCUS THEME: PHASE 2 CANDIDATE SELECTION SHEET", fill=(212, 175, 55))
    draw.text((36, 38), "Rendered at in-game hand card dimensions: 170x235px (1280x800 native) with die pip slot overlay", fill=(170, 180, 175))

    card_w = 170
    card_h = 235
    dw, dh = 46, 46

    # 3 columns centered in 1280
    # Center positions: col1 = 280, col2 = 640, col3 = 1000
    col_xs = [280 - card_w // 2, 640 - card_w // 2, 1000 - card_w // 2]
    row_ys = [110, 410, 710]

    for r_idx, card_info in enumerate(CARDS):
        c_id = card_info["id"]
        y = row_ys[r_idx]

        # Row Title
        draw.text((36, y), card_info["title"], fill=card_info["accent"])
        draw.line([36, y + 20, sheet_w - 36, y + 20], fill=(40, 50, 45), width=1)

        for c_idx in range(3):
            cand_num = c_idx + 1
            x = col_xs[c_idx]
            card_y = y + 32

            img_path = os.path.join(CANDIDATES_DIR, c_id, f"candidate_{cand_num}.jpg")

            # Border
            draw.rectangle([x - 2, card_y - 2, x + card_w + 2, card_y + card_h + 2], outline=(184, 143, 70), width=2)

            if os.path.exists(img_path):
                im = Image.open(img_path).resize((card_w, card_h), Image.Resampling.LANCZOS)
                sheet.paste(im, (x, card_y))
            else:
                draw.rectangle([x, card_y, x + card_w, card_y + card_h], fill=(30, 30, 30))
                draw.text((x + 20, card_y + 100), "Missing", fill=(200, 100, 100))

            # Die Pip Box (Bottom-Right)
            box_x0 = x + card_w - dw - 6
            box_y0 = card_y + card_h - dh - 6
            box_x1 = x + card_w - 6
            box_y1 = card_y + card_h - 6

            draw.rectangle([box_x0, box_y0, box_x1, box_y1], fill=card_info["corner_fill"], outline=card_info["corner_border"], width=2)
            draw.text((box_x0 + 16, box_y0 + 14), card_info["corner_symbol"], fill=card_info["corner_text_col"])

            # Candidate label badge
            badge_text = f"Candidate #{cand_num}"
            draw.rectangle([x, card_y - 24, x + 110, card_y - 4], fill=(24, 32, 28))
            draw.text((x + 8, card_y - 22), badge_text, fill=(240, 220, 160))

    sheet.save(OUT_FILE)
    print(f"Candidate comparison sheet saved to: {OUT_FILE}")

if __name__ == "__main__":
    make_sheet()

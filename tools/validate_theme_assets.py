#!/usr/bin/env python3
"""
Theme Asset Validator & Hand Preview Sheet Generator (Phase 2)
Validates circus cards in themes/circus/cards/:
- Dimensions: 512x512
- Aspect ratio: 1:1
- Format: JPEG (RGB)
- File naming matching exact case (Linux / Steam compatibility)
- Lower-right corner clarity check (reserved for die pips)
- Generates 1280x800 in-game hand preview sheet (170x235px per card)
"""

import os
import sys
import subprocess
from PIL import Image, ImageDraw, ImageFont

BAR_IDS = [
    "COLIBRI",
    "COTTON_CLUB",
    "HAVANA_BAR",
    "THE_JUNGLE",
    "LINCOLNS",
    "JAZZ_HOUSE"
]

THEME_DIR = "themes/circus/cards"
OUTPUT_DIR = "tools/screenshots/theme_validation"
GODOT_BIN = "/Users/parsa/Downloads/Godot 2.app/Contents/MacOS/Godot"

def validate_assets():
    os.makedirs(OUTPUT_DIR, exist_ok=True)
    print("=" * 65)
    print("🎪 CIRUS THEME ASSET VALIDATION REPORT (Phase 2)")
    print("=" * 65)

    # 0. Check directory files for any case mismatch or unknown files
    if os.path.exists(THEME_DIR):
        existing_files = os.listdir(THEME_DIR)
        for f in existing_files:
            f_lower = f.lower()
            expected_lower = ["razzia.jpg"] + [f"zocker_{b.lower()}.jpg" for b in BAR_IDS]
            if f_lower in expected_lower:
                # Find matching expected
                for exp in ["razzia.jpg"] + [f"zocker_{b}.jpg" for b in BAR_IDS]:
                    if f_lower == exp.lower() and f != exp:
                        print(f"  [WARNING] Case mismatch: Found '{f}', expected exact case '{exp}'")
            elif not f.startswith(".") and not f.endswith(".import"):
                print(f"  [NOTE] Extra file in cards folder: {f}")

    # 1. Check Razzia card
    razzia_path = os.path.join(THEME_DIR, "razzia.jpg")
    check_single_card("RAZZIA", razzia_path)

    # 2. Check 6 Gambler cards
    found_count = 0
    for bar_id in BAR_IDS:
        card_name = f"zocker_{bar_id}.jpg"
        card_path = os.path.join(THEME_DIR, card_name)
        if check_single_card(bar_id, card_path):
            found_count += 1

    print("\n" + "-" * 65)
    print(f"Summary: Gambler cards present: {found_count} / {len(BAR_IDS)}")
    print("-" * 65)

    # 3. Generate hand preview sheet
    generate_hand_preview_sheet()

    # 4. Optional board screenshot generation if requested
    if "--capture-board" in sys.argv:
        capture_board_comparison()


def check_single_card(label: str, path: str) -> bool:
    if not os.path.exists(path):
        print(f"  [WAITING] {label:14s} : Missing ({path}) -> Fallback to Noir active.")
        return False

    try:
        im = Image.open(path)
        w, h = im.size
        issues = []
        if (w, h) != (512, 512):
            issues.append(f"Dimensions {w}x{h} != 512x512")
        if w != h:
            issues.append(f"Aspect ratio {w}:{h} != 1:1")
        if im.format != "JPEG":
            issues.append(f"Format {im.format} != JPEG")
        if im.mode != "RGB":
            issues.append(f"Mode {im.mode} != RGB")

        # Lower-right corner brightness / complexity warning (reserved for die pips)
        # Die pip box occupies roughly 128x128 in 512x512
        lr_box = im.crop((512 - 128, 512 - 128, 512, 512))
        lr_gray = lr_box.convert("L")
        stat = lr_gray.getextrema()
        contrast = stat[1] - stat[0]
        if contrast > 185:
            issues.append(f"Lower-right corner might have complex details (contrast={contrast})")

        if issues:
            print(f"  [WARNING] {label:14s} : {path} - {'; '.join(issues)}")
        else:
            print(f"  [OK]      {label:14s} : {path} (512x512 RGB JPEG, corner clean)")
        return True
    except Exception as e:
        print(f"  [ERROR]   {label:14s} : Corrupt file {path} ({e})")
        return False


def generate_hand_preview_sheet():
    # 1280x800 preview canvas, in-game card dimensions: 170x235px
    sheet_w, sheet_h = 1280, 760
    sheet = Image.new("RGB", (sheet_w, sheet_h), (10, 16, 12))
    draw = ImageDraw.Draw(sheet)

    # Title Banner
    draw.rectangle([0, 0, sheet_w, 56], fill=(16, 26, 20))
    draw.text((30, 18), "CIRCUS THEME: 1280x800 HAND CARD PREVIEW SHEET (170x235px Scale)", fill=(212, 175, 55))

    card_w, card_h = 170, 235
    dw, dh = 46, 46

    # ROW 1: 6 Gambler Cards
    # 6 cards * 170 = 1020px. Remaining = 260px. Gap = 260 / 7 = 37px
    gap_x = 32
    start_x = (sheet_w - (6 * card_w + 5 * gap_x)) // 2
    row1_y = 80

    draw.text((start_x, row1_y - 20), "GAMBLER CARDS (ZOCKER)", fill=(180, 170, 150))

    for i, bar_id in enumerate(BAR_IDS):
        x = start_x + i * (card_w + gap_x)
        y = row1_y
        draw.rectangle([x - 2, y - 2, x + card_w + 2, y + card_h + 2], outline=(184, 143, 70), width=2)
        p = os.path.join(THEME_DIR, f"zocker_{bar_id}.jpg")
        is_circus = os.path.exists(p)
        if is_circus:
            im = Image.open(p).resize((card_w, card_h), Image.Resampling.LANCZOS)
            sheet.paste(im, (x, y))
            status = "CIRCUS ACTIVE"
            col = (100, 255, 150)
        else:
            noir_p = f"assets/art/cards/zocker_{bar_id}.jpg"
            if os.path.exists(noir_p):
                im = Image.open(noir_p).resize((card_w, card_h), Image.Resampling.LANCZOS)
                sheet.paste(im, (x, y))
            status = "FALLBACK NOIR"
            col = (200, 180, 130)

        # Draw die pip placeholder box (lower right)
        draw.rectangle([x + card_w - dw - 6, y + card_h - dh - 6, x + card_w - 6, y + card_h - 6], fill=(20, 16, 12), outline=(184, 143, 70), width=2)
        # Die pip indicator text
        draw.text((x + card_w - dw + 14, y + card_h - dh + 14), str(i + 1), fill=(240, 220, 160))

        # Labels
        draw.text((x + 4, y + card_h + 8), bar_id[:13], fill=(255, 240, 200))
        draw.text((x + 4, y + card_h + 26), status, fill=col)

    # ROW 2: Razzia Card + Summary Info
    row2_y = 420
    draw.text((start_x, row2_y - 20), "RAID CARD (RAZZIA) & SYSTEM STATUS", fill=(180, 170, 150))

    # Razzia Card Slot
    rx = start_x
    ry = row2_y
    draw.rectangle([rx - 2, ry - 2, rx + card_w + 2, ry + card_h + 2], outline=(220, 100, 80), width=2)
    rp = os.path.join(THEME_DIR, "razzia.jpg")
    if os.path.exists(rp):
        im = Image.open(rp).resize((card_w, card_h), Image.Resampling.LANCZOS)
        sheet.paste(im, (rx, ry))
        r_status = "CIRCUS ACTIVE"
        r_col = (100, 255, 150)
    else:
        noir_p = "assets/art/cards/razzia.jpg"
        if os.path.exists(noir_p):
            im = Image.open(noir_p).resize((card_w, card_h), Image.Resampling.LANCZOS)
            sheet.paste(im, (rx, ry))
        r_status = "FALLBACK NOIR"
        r_col = (200, 180, 130)

    draw.rectangle([rx + card_w - dw - 6, ry + card_h - dh - 6, rx + card_w - 6, ry + card_h - 6], fill=(40, 16, 16), outline=(220, 100, 80), width=2)
    draw.text((rx + card_w - dw + 14, ry + card_h - dh + 14), "!", fill=(255, 180, 180))
    draw.text((rx + 4, ry + card_h + 8), "RAZZIA", fill=(255, 240, 200))
    draw.text((rx + 4, ry + card_h + 26), r_status, fill=r_col)

    # System Status & Guidelines Panel
    info_x = start_x + card_w + gap_x
    info_y = row2_y
    info_w = 6 * card_w + 5 * gap_x - (card_w + gap_x)
    info_h = card_h

    draw.rectangle([info_x, info_y, info_x + info_w, info_y + info_h], fill=(16, 24, 20), outline=(80, 100, 90), width=1)
    draw.text((info_x + 20, info_y + 16), "AI GENERATION & SPECIFICATION CRITERIA", fill=(212, 175, 55))

    lines = [
        "1. Resolution & Format : Exactly 512x512 pixels, 1:1 Aspect Ratio, RGB JPEG.",
        "2. Lower-Right Die Area : Reserve ~128x128px at bottom-right (no key faces/text in this corner).",
        "3. File Naming Rules   : Exact match 'zocker_<ID>.jpg' (case-sensitive for Steam/Linux compatibility).",
        "   - Allowed IDs: COLIBRI, COTTON_CLUB, HAVANA_BAR, THE_JUNGLE, LINCOLNS, JAZZ_HOUSE",
        "4. Safe Fallback System: Missing cards automatically fallback to original Noir art without error.",
        "5. In-Game Hand Scaling: Cards are scaled down to 170x235px (1280x800 screen), check readability above."
    ]
    for idx, line in enumerate(lines):
        draw.text((info_x + 20, info_y + 50 + idx * 28), line, fill=(220, 220, 220))

    out_file = os.path.join(OUTPUT_DIR, "circus_hand_preview_sheet.png")
    sheet.save(out_file)
    print(f"\nSaved Hand Preview Sheet to: {out_file}")


def capture_board_comparison():
    if not os.path.exists(GODOT_BIN):
        print(f"Godot binary not found at {GODOT_BIN}, skipping board capture.")
        return
    print("\nRunning Godot board capture script...")
    cmd = [GODOT_BIN, "--path", ".", "--fixed-fps", "30", "--script", "res://tools/capture_theme_demo.gd"]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode == 0:
        print("Board capture complete: tools/screenshots/theme_test/03_noir_board_gameplay.png & 04_circus_board_gameplay.png")
    else:
        print("Board capture failed:", res.stderr)


if __name__ == "__main__":
    validate_assets()

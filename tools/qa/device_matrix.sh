#!/usr/bin/env bash
# v35 (Phase 6): the in-game screens at every display size we ship for, side by side.
#   GODOT=/path/to/godot bash tools/qa/device_matrix.sh [out_dir]
# Real prompts (tools/focus_audit.gd, classic table): card choice, extra money, negotiation, duel, round board,
# game over, pause. One folder per size + sheet_<size>.jpg; python3 + Pillow for the sheets.
set -uo pipefail
G="${GODOT:?set GODOT}"
OUT="${1:-/tmp/device_matrix}"
cd "$(dirname "$0")/../.."
mkdir -p "$OUT"
# Steam Deck, 720p laptop, common laptop, FHD, QHD, 4K, 21:9 ultrawide, 4:3, 16:10 FHD+
for sz in 1280x800 1280x720 1366x768 1920x1080 2560x1440 3840x2160 2560x1080 1024x768 1920x1200; do
  w=${sz%x*}; h=${sz#*x}
  mkdir -p "$OUT/$sz"
  timeout 900 xvfb-run -a -s "-screen 0 ${w}x${h}x24" "$G" --path . --rendering-driver opengl3 \
    --script res://tools/focus_audit.gd -- only=classic shots="$OUT/$sz/s" w=$w h=$h > "$OUT/$sz/log.txt" 2>&1
  echo "$sz $(ls "$OUT/$sz"/*.png 2>/dev/null | wc -l) shots"
done
python3 - "$OUT" <<'PY'
import sys, os, glob
from PIL import Image
out = sys.argv[1]
for d in sorted(glob.glob(os.path.join(out, "*x*"))):
    fs = sorted(glob.glob(os.path.join(d, "*.png")))
    if not fs:
        continue
    cols = 4
    rows = (len(fs) + cols - 1) // cols
    tw = 480
    im0 = Image.open(fs[0])
    th = int(tw * im0.height / im0.width)
    sh = Image.new("RGB", (tw * cols, th * rows))
    for i, f in enumerate(fs):
        sh.paste(Image.open(f).convert("RGB").resize((tw, th)), ((i % cols) * tw, (i // cols) * th))
    sh.save(os.path.join(out, "sheet_%s.jpg" % os.path.basename(d)), quality=85)
print("SHEETS", out)
PY

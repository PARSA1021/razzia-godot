#!/usr/bin/env bash
# v31: the 30-second store trailer, cut from real play (no mock-ups).
#   GODOT=/path/to/Godot_v4.3 bash tools/make_trailer.sh [out_dir]
# 1) tools/trailer_shoot.gd films three takes at 2560x1440 / 30 fps with a "director" playing my seat through the
#    real interface (cursor, hover, clicks): story (staged table: solo win, offer -> refusal -> dice duel, my raid),
#    relic (starter relic, black market, combo x5), classic (eight seats). ~35 min in all; takes already on disk
#    are kept. 2) the animated end card (tools/trailer/logo_anim.gd), the title backdrop (tools/capsule_art.gd),
#    the designed sounds (tools/trailer/sfx_synth.py). 3) the edit (tools/trailer/edl.py) rendered and mixed by
#    tools/trailer/compose.py: push-ins, slow motion, kinetic captions, beat-cut montage, -14 LUFS.
# Needs ffmpeg, xvfb-run, python3 with numpy, opencv-python, Pillow.
set -euo pipefail
G="${GODOT:?set GODOT to the Godot 4.3 binary}"
OUT="${1:-/tmp/zocari_trailer}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
W="$OUT/work"
mkdir -p "$W"
cd "$ROOT"
shoot() {   # name secs extra-args
  if [ ! -f "$W/$1.avi" ]; then
    xvfb-run -a -s "-screen 0 2560x1440x24" "$G" --path . --rendering-driver opengl3 --resolution 2560x1440 \
      --fixed-fps 30 --write-movie "$W/$1.avi" --script res://tools/trailer_shoot.gd -- take="$1" secs="$2" ${3:-} > "$W/$1.log" 2>&1
  fi
}
shoot story 72
shoot relic 138 seed=9
shoot classic 40 players=8
if [ ! -f "$W/logo.avi" ]; then
  xvfb-run -a -s "-screen 0 1920x1080x24" "$G" --path . --rendering-driver opengl3 --resolution 1920x1080 \
    --fixed-fps 30 --write-movie "$W/logo.avi" --script res://tools/trailer/logo_anim.gd -- secs=5.6 > /dev/null 2>&1
fi
xvfb-run -a -s "-screen 0 1920x1080x24" "$G" --path . --rendering-driver opengl3 \
  --script res://tools/capsule_art.gd -- out="$W" only=trailer_title > /dev/null 2>&1
python3 tools/trailer/sfx_synth.py "$W/sfx"
python3 tools/trailer/edl.py "$W"
python3 tools/trailer/compose.py "$W" "$OUT/zocari_trailer.mp4"

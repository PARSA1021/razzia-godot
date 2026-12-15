#!/usr/bin/env bash
# v30: the 30-second store trailer, cut from real play (no mock-ups).
#   GODOT=/path/to/godot bash tools/make_trailer.sh [out_dir]
# 1) films a 5-seat classic game at 1920x1080/30 fps with Godot's movie writer (sound effects only, music off),
# 2) renders the opening and end cards (tools/capsule_art.gd), 3) cuts four moments with captions
#    (Korean + English), 4) lays the menu theme under it. Needs ffmpeg, xvfb-run and python3 + Pillow.
set -euo pipefail
G="${GODOT:?set GODOT to the Godot 4.3 binary}"
OUT="${1:-/tmp/zocari_trailer}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
mkdir -p "$OUT/work"
W="$OUT/work"
cd "$ROOT"

if [ ! -f "$W/play.avi" ]; then
  xvfb-run -a -s "-screen 0 1920x1080x24" "$G" --path . --rendering-driver opengl3 --resolution 1920x1080 \
    --fixed-fps 30 --write-movie "$W/play.avi" --script res://tools/ingame_shots.gd -- \
    w=1920 h=1080 film=1 movie=1 music=0 round=1 secs=80 players=5 seed=11 > "$W/play.log" 2>&1
fi
xvfb-run -a -s "-screen 0 1920x1080x24" "$G" --path . --rendering-driver opengl3 \
  --script res://tools/capsule_art.gd -- out="$W" only=trailer_title,trailer_end > /dev/null 2>&1
python3 tools/trailer_captions.py "$W"

ENC=(-c:v libx264 -crf 18 -preset veryfast -pix_fmt yuv420p -r 30)
# name  start  length  caption
SEGS=("a 0.5 5.6" "b 18.0 5.5" "c 46.0 3.9" "d 70.0 6.5")
LIST="$W/list.txt"; : > "$LIST"

# opening still
ffmpeg -v error -y -framerate 30 -i "$W/trailer_title.png" -vf "format=yuv420p,loop=-1:1,trim=duration=3.0,fade=in:st=0:d=0.6,fade=out:st=2.6:d=0.4" "${ENC[@]}" "$W/s0.tmp.mp4"
mv "$W/s0.tmp.mp4" "$W/s0.mp4"; echo "file 's0.mp4'" >> "$LIST"
i=1
for seg in "${SEGS[@]}"; do
  set -- $seg
  ffmpeg -v error -y -ss "$2" -t "$3" -i "$W/play.avi" -framerate 30 -i "$W/cap_$1.png" -filter_complex \
    "[0:v]fps=30,format=yuv420p,fade=in:st=0:d=0.25,fade=out:st=$(echo "$3-0.25" | bc):d=0.25[v];[1:v]format=rgba,loop=-1:1,trim=duration=$3,fade=in:st=0.35:d=0.4:alpha=1,fade=out:st=$(echo "$3-0.7" | bc):d=0.45:alpha=1[c];[v][c]overlay=format=auto,format=yuv420p" \
    -an "${ENC[@]}" "$W/s$i.tmp.mp4"
  mv "$W/s$i.tmp.mp4" "$W/s$i.mp4"; echo "file 's$i.mp4'" >> "$LIST"
  ffmpeg -v error -y -ss "$2" -t "$3" -i "$W/play.avi" -vn -af "afade=in:st=0:d=0.15,afade=out:st=$(echo "$3-0.3" | bc):d=0.3" -ar 48000 -ac 2 -c:a pcm_s16le "$W/a$i.wav"
  i=$((i+1))
done
# end card
ffmpeg -v error -y -framerate 30 -i "$W/trailer_end.png" -framerate 30 -i "$W/cap_end.png" -filter_complex \
  "[0:v]format=yuv420p,loop=-1:1,trim=duration=5.5,fade=in:st=0:d=0.5[v];[1:v]format=rgba,loop=-1:1,trim=duration=5.5,fade=in:st=0.9:d=0.6:alpha=1[c];[v][c]overlay=format=auto,format=yuv420p,fade=out:st=5.0:d=0.5" \
  "${ENC[@]}" "$W/s5.tmp.mp4"
mv "$W/s5.tmp.mp4" "$W/s5.mp4"; echo "file 's5.mp4'" >> "$LIST"
ffmpeg -v error -y -f concat -safe 0 -i "$LIST" -c copy "$W/video.mp4"

# sound: the table's own effects where the table is on screen, silence over the cards, the menu theme under all of it
ffmpeg -v error -y -f lavfi -t 3.0 -i anullsrc=r=48000:cl=stereo -c:a pcm_s16le "$W/a0.wav"
ffmpeg -v error -y -f lavfi -t 5.5 -i anullsrc=r=48000:cl=stereo -c:a pcm_s16le "$W/a5.wav"
ffmpeg -v error -y -i "$W/a0.wav" -i "$W/a1.wav" -i "$W/a2.wav" -i "$W/a3.wav" -i "$W/a4.wav" -i "$W/a5.wav" \
  -filter_complex "concat=n=6:v=0:a=1[s]" -map "[s]" -c:a pcm_s16le "$W/sfx.wav"
ffmpeg -v error -y -i "$W/sfx.wav" -i assets/audio/menu_theme.ogg -filter_complex \
  "[1:a]atrim=0:30,asetpts=N/SR/TB,aresample=48000,volume=0.55,afade=in:st=0:d=1.0,afade=out:st=27.5:d=2.5[m];[0:a]volume=0.9[s];[s][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.9[a]" \
  -map "[a]" -c:a pcm_s16le "$W/mix.wav"
ffmpeg -v error -y -i "$W/video.mp4" -i "$W/mix.wav" -map 0:v -map 1:a -c:v copy -c:a aac -b:a 192k -shortest -movflags +faststart "$OUT/zocari_trailer.tmp.mp4"
mv "$OUT/zocari_trailer.tmp.mp4" "$OUT/zocari_trailer.mp4"
echo "TRAILER $OUT/zocari_trailer.mp4"

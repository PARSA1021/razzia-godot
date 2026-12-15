#!/usr/bin/env python3
"""v31: the trailer editor. Cuts the director's takes (tools/trailer_shoot.gd, 2560x1440) into a 1920x1080 / 30 fps
trailer: camera moves inside each shot (push-ins, pans, shake on hits), slow motion by frame blending, kinetic
captions, flash and dip transitions, a light film grade; then the sound: the takes' own effects, two music cues cut
to the beat, designed hits (tools/trailer/sfx_synth.py), loudness-normalised for Steam (-14 LUFS, -1 dBTP).

    python3 tools/trailer/compose.py WORK_DIR OUT.mp4 [--only N] [--stills]

WORK_DIR holds story.avi, relic.avi, classic.avi (+ .log), logo.avi, sfx/*.wav. The edit is the EDL below; frame
numbers are the takes' own (MARK / EV lines in the logs). One mp4 per shot, joined with the concat demuxer.
"""
import json
import os
import subprocess
import sys
import wave

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FONTS = os.path.join(ROOT, "assets", "fonts")
AUDIO = os.path.join(ROOT, "assets", "audio")
W, H, FPS = 1920, 1080, 30
SRC_W, SRC_H = 2560, 1440
SR = 48000
CREAM = (243, 232, 207)
GOLD = (226, 183, 92)
RED = (214, 64, 52)

KO = os.path.join(FONTS, "NanumMyeongjo-ExtraBold-KS.ttf")
EN = os.path.join(FONTS, "PlayfairDisplay.ttf")

# ------------------------------------------------------------------------------------------------ the edit
# shot: take, frame (first source frame), dur (output seconds), speed (source frames per output frame),
#   cam: [[cx, cy, zoom] at start, [cx, cy, zoom] at end] in source pixels (zoom 1 = whole 2560x1440 frame),
#   ease: "inout" | "out" | "linear", shake: [[t, strength], ...], flash: [t, ...] (white, 3 frames),
#   text: [{t0, t1, ko, en, style}], dip_in / dip_out: seconds from/to black, card: "black" (no footage)
# music cue times and hits are in AUDIO_PLAN (output seconds).
FULL = [SRC_W / 2, SRC_H / 2, 1.0]
EDL = []          # filled by edl.json in the work dir (written from the takes' logs; see STORE_ASSETS.md)
AUDIO_PLAN = {}


def ease(x, kind):
    x = min(max(x, 0.0), 1.0)
    if kind == "linear":
        return x
    if kind == "out":
        return 1 - (1 - x) ** 3
    if kind == "in":
        return x ** 3
    return x * x * (3 - 2 * x)


# ------------------------------------------------------------------------------------------------ captions
_text_cache = {}


def text_sprite(ko, en, style):
    """RGBA numpy sprite of a caption (Korean line, gold rule, English line) with a soft shadow"""
    key = (ko, en, style)
    if key in _text_cache:
        return _text_cache[key]
    big = {"kinetic": 88, "center": 104, "small": 60, "stamp": 150}[style]
    fk = ImageFont.truetype(KO, big)
    fe = ImageFont.truetype(EN, max(30, int(big * 0.42)))
    pad = 60
    d0 = ImageDraw.Draw(Image.new("RGBA", (10, 10)))
    wk = d0.textlength(ko, font=fk) if ko else 0
    we = d0.textlength(en, font=fe) if en else 0
    tw = int(max(wk, we)) + pad * 2
    th = big + (int(fe.size * 1.9) if en else 0) + pad * 2 + 20
    layer = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    centre = style in ("center", "stamp")
    x_k = (tw - wk) / 2 if centre else pad
    x_e = (tw - we) / 2 if centre else pad + 4
    col = RED if style == "stamp" else CREAM
    if ko:
        d.text((x_k, pad), ko, font=fk, fill=col + (255,))
    y = pad + big + 14
    if en:
        rule = 120 if centre else 90
        rx = (tw - rule * 2) / 2 if centre else pad + 4
        d.line([(rx, y + 4), (rx + rule * 2 if centre else rx + rule, y + 4)], fill=GOLD + (230,), width=3)
        d.text((x_e, y + 16), en, font=fe, fill=GOLD + (255,))
    a = np.array(layer)
    sh = Image.fromarray(a[:, :, 3]).filter(ImageFilter.GaussianBlur(10))
    sha = (np.array(sh).astype(np.float32) * 0.85)
    if style == "kinetic":
        # a soft dark plate behind the words: they read over any part of the table
        plate = Image.new("L", (tw, th), 0)
        pd = ImageDraw.Draw(plate)
        pd.rounded_rectangle([pad * 0.35, pad * 0.45, tw - pad * 0.35, th - pad * 0.35], radius=26, fill=225)
        plate = np.array(plate.filter(ImageFilter.GaussianBlur(16))).astype(np.float32)
        sha = np.maximum(sha, plate)
    out = np.zeros_like(a, dtype=np.float32)
    alpha = a[:, :, 3:4].astype(np.float32) / 255.0
    out[:, :, :3] = a[:, :, :3] * alpha
    out[:, :, 3] = np.maximum(a[:, :, 3], sha)
    # premultiplied colour over a black shadow
    res = np.dstack([out[:, :, :3], out[:, :, 3]]).astype(np.float32)
    _text_cache[key] = res
    return res


def blit(frame, spr, cx, cy, scale, alpha):
    """composite a premultiplied RGBA float sprite centred at (cx, cy)"""
    if alpha <= 0.003:
        return
    if abs(scale - 1.0) > 0.002:
        spr = cv2.resize(spr, None, fx=scale, fy=scale, interpolation=cv2.INTER_LINEAR)
    h, w = spr.shape[:2]
    x0, y0 = int(round(cx - w / 2)), int(round(cy - h / 2))
    xa, ya, xb, yb = max(0, x0), max(0, y0), min(W, x0 + w), min(H, y0 + h)
    if xa >= xb or ya >= yb:
        return
    s = spr[ya - y0:yb - y0, xa - x0:xb - x0]
    roi = frame[ya:yb, xa:xb].astype(np.float32)
    a = (s[:, :, 3:4] / 255.0) * alpha
    rgb = s[:, :, :3][:, :, ::-1] * alpha            # sprite is RGB, frame is BGR
    frame[ya:yb, xa:xb] = np.clip(roi * (1 - a) + rgb, 0, 255).astype(np.uint8)


def draw_text(frame, item, t):
    t0, t1 = item["t0"], item["t1"]
    if t < t0 or t > t1:
        return
    style = item.get("style", "kinetic")
    spr = text_sprite(item.get("ko", ""), item.get("en", ""), style)
    k_in = (t - t0) / 0.22
    k_out = (t1 - t) / 0.2
    alpha = min(1.0, ease(k_in, "out"), ease(k_out, "out"))
    if style == "stamp":
        scale = 1.0 + 0.9 * (1 - ease((t - t0) / 0.13, "out"))
        alpha = min(1.0, (t - t0) / 0.06, ease(k_out, "out"))
    else:
        scale = 1.0 + 0.10 * (1 - ease(k_in, "out"))
    pos = item.get("pos")
    h, w = spr.shape[:2]
    if pos is None:
        pos = [W / 2, H / 2] if style in ("center", "stamp") else [110 + w / 2, H * 0.74]
    # a slow drift keeps the words alive while they hold
    drift = item.get("drift", 14.0) * ((t - t0) / max(0.01, t1 - t0) - 0.5)
    blit(frame, spr, pos[0] + drift, pos[1], scale, alpha)


# ------------------------------------------------------------------------------------------------ picture
class Take:
    def __init__(self, path):
        self.cap = cv2.VideoCapture(path)
        self.n = int(self.cap.get(cv2.CAP_PROP_FRAME_COUNT))
        self.w = int(self.cap.get(cv2.CAP_PROP_FRAME_WIDTH))
        self.h = int(self.cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
        self.pos = -1
        self.cache = {}

    def get(self, i):
        i = int(min(max(i, 0), self.n - 1))
        if i in self.cache:
            return self.cache[i]
        if i != self.pos + 1:
            self.cap.set(cv2.CAP_PROP_POS_FRAMES, i)
        ok, fr = self.cap.read()
        self.pos = i
        if not ok:
            fr = np.zeros((self.h, self.w, 3), np.uint8)
        if len(self.cache) > 6:
            self.cache.pop(next(iter(self.cache)))
        self.cache[i] = fr
        return fr


def source_frame(take, f):
    """fractional source frame: blend neighbours (slow motion without stutter)"""
    a = int(np.floor(f))
    k = f - a
    fa = take.get(a)
    if k < 0.05:
        return fa
    fb = take.get(a + 1)
    if k > 0.95:
        return fb
    return cv2.addWeighted(fa, 1 - k, fb, k, 0)


def camera(src, cx, cy, zoom, dx=0.0, dy=0.0):
    sh, sw = src.shape[:2]
    s = (W / sw) * zoom
    if s < 0.95:
        small = cv2.resize(src, (W, int(round(sh * W / sw))), interpolation=cv2.INTER_AREA)
        k = W / sw
        return camera(small, cx * k, cy * k, zoom, dx, dy)
    vw, vh = W / s, H / s                     # keep the view inside the picture (no smeared borders)
    cx = min(max(cx, vw / 2), sw - vw / 2) if vw <= sw else sw / 2
    cy = min(max(cy, vh / 2), sh - vh / 2) if vh <= sh else sh / 2
    m = np.float32([[s, 0, W / 2 - cx * s + dx], [0, s, H / 2 - cy * s + dy]])
    return cv2.warpAffine(src, m, (W, H), flags=cv2.INTER_LINEAR if s < 1.3 else cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)


def build_grade():
    x = np.arange(256, dtype=np.float32) / 255.0
    s_curve = np.clip(0.5 + (x - 0.5) * 1.08, 0, 1)            # a touch of contrast
    b = np.clip(s_curve * 0.97 + 0.012, 0, 1)                   # cooler shadows stay, warmer highlights
    g = np.clip(s_curve, 0, 1)
    r = np.clip(s_curve * 1.02 + 0.004, 0, 1)
    lut = np.stack([b, g, r], axis=1)
    lut = (lut * 255).astype(np.uint8).reshape(256, 1, 3)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    d = np.sqrt(((xx - W / 2) / (W * 0.62)) ** 2 + ((yy - H / 2) / (H * 0.68)) ** 2)
    vig = np.clip(1.0 - 0.38 * np.clip(d - 0.55, 0, 1) ** 1.6, 0.55, 1.0)
    return lut, cv2.merge([vig, vig, vig])


GRADE_LUT, VIGNETTE = None, None


def grade(frame):
    out = cv2.LUT(frame, GRADE_LUT)
    return cv2.multiply(out.astype(np.float32), VIGNETTE).astype(np.uint8)


def render_shot(i, shot, takes, out_path):
    n = int(round(shot["dur"] * FPS))
    take = takes.get(shot.get("take"))
    if "cam" in shot:
        cam = shot["cam"]
    elif take is not None:
        full = [take.w / 2, take.h / 2, 1.0]
        cam = [full, full]
    else:
        cam = [FULL, FULL]
    bg = None
    if shot.get("bg_image"):
        im = cv2.imread(shot["bg_image"])
        im = cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA)
        im = cv2.GaussianBlur(im, (0, 0), 18)
        bg = (im.astype(np.float32) * shot.get("bg_dim", 0.28)).astype(np.uint8)
    proc = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", "%dx%d" % (W, H),
                             "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-crf", "17", "-preset", "veryfast",
                             "-pix_fmt", "yuv420p", "-r", str(FPS), out_path], stdin=subprocess.PIPE)
    rng = np.random.default_rng(i)
    for k in range(n):
        t = k / FPS
        p = ease(t / max(shot["dur"], 1e-3), shot.get("ease", "inout"))
        cx = cam[0][0] + (cam[1][0] - cam[0][0]) * p
        cy = cam[0][1] + (cam[1][1] - cam[0][1]) * p
        zm = cam[0][2] + (cam[1][2] - cam[0][2]) * p
        dx = dy = 0.0
        for st, amp in shot.get("shake", []):
            if 0 <= t - st < 0.45:
                decay = (1 - (t - st) / 0.45) ** 2
                dx += rng.uniform(-1, 1) * amp * decay
                dy += rng.uniform(-1, 1) * amp * decay
                zm *= 1 + 0.015 * decay * amp / 20
        if shot.get("card") == "black" or take is None:
            fr = np.zeros((H, W, 3), np.uint8) if bg is None else bg.copy()
        else:
            src = source_frame(take, shot["frame"] + k * shot.get("speed", 1.0))
            fr = camera(src, cx, cy, zm, dx, dy)
            fr = grade(fr)
        for item in shot.get("text", []):
            draw_text(fr, item, t)
        for ft in shot.get("flash", []):
            if 0 <= t - ft < 0.12:
                a = 0.85 * (1 - (t - ft) / 0.12)
                fr = cv2.addWeighted(fr, 1 - a, np.full_like(fr, 255), a, 0)
        d_in, d_out = shot.get("dip_in", 0.0), shot.get("dip_out", 0.0)
        a = 1.0
        if d_in > 0:
            a = min(a, t / d_in)
        if d_out > 0:
            a = min(a, (shot["dur"] - t - 1 / FPS) / d_out)
        if a < 1.0:
            fr = (fr.astype(np.float32) * max(0.0, a)).astype(np.uint8)
        proc.stdin.write(fr.tobytes())
    proc.stdin.close()
    if proc.wait() != 0:
        raise SystemExit("ffmpeg failed on shot %d" % i)


# ------------------------------------------------------------------------------------------------ sound
def read_audio(path, start=0.0, dur=None):
    cmd = ["ffmpeg", "-v", "error", "-ss", "%.4f" % start]
    if dur is not None:
        cmd += ["-t", "%.4f" % dur]
    cmd += ["-i", path, "-vn", "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).copy()


def place(mix, clip, t, gain=1.0, fade_in=0.0, fade_out=0.0):
    i = int(round(t * SR))
    if i >= len(mix) or len(clip) == 0:
        return
    c = clip[: len(mix) - i].copy() * gain
    if fade_in > 0:
        m = min(len(c), int(fade_in * SR))
        c[:m] *= np.linspace(0, 1, m)[:, None]
    if fade_out > 0:
        m = min(len(c), int(fade_out * SR))
        c[len(c) - m:] *= np.linspace(1, 0, m)[:, None]
    mix[i:i + len(c)] += c


def build_audio(work, total, plan):
    mix = np.zeros((int(total * SR) + SR, 2), np.float32)
    # the takes' own effects, shot by shot (slow-motion shots stay silent; their sound is designed)
    t = 0.0
    for shot in EDL:
        if shot.get("take") and shot.get("speed", 1.0) == 1.0 and shot.get("sfx_gain", 1.0) > 0:
            clip = read_audio(os.path.join(work, shot["take"] + ".avi"), shot["frame"] / FPS, shot["dur"])
            place(mix, clip, t, shot.get("sfx_gain", 1.0) * 1.1, 0.02, 0.05)
        t += shot["dur"]
    for cue in plan.get("music", []):
        clip = read_audio(os.path.join(AUDIO, cue["file"]), cue.get("from", 0.0), cue["dur"])
        place(mix, clip, cue["at"], cue.get("gain", 0.6), cue.get("fade_in", 0.05), cue.get("fade_out", 0.3))
    for hit in plan.get("hits", []):
        path = hit["file"] if os.path.isabs(hit["file"]) else (
            os.path.join(work, "sfx", hit["file"]) if hit["file"] in ("boom.wav", "riser.wav", "whoosh.wav", "swell.wav")
            else os.path.join(AUDIO, hit["file"]))
        clip = read_audio(path, 0.0, hit.get("dur"))
        place(mix, clip, hit["at"], hit.get("gain", 0.8), 0.0, hit.get("fade_out", 0.02))
    mix = mix[: int(total * SR)]
    mix /= max(1.0, float(np.abs(mix).max()) / 0.98)
    path = os.path.join(work, "mix_raw.wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(mix, -1, 1) * 32767).astype("<i2").tobytes())
    out = os.path.join(work, "mix.wav")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", path, "-af", "acompressor=threshold=0.08:ratio=3:attack=8:release=250:makeup=2,loudnorm=I=-14:TP=-2:LRA=9,alimiter=limit=0.72:level=false", "-ar", str(SR), out], check=True)
    return out


# ------------------------------------------------------------------------------------------------ main
def main():
    global EDL, AUDIO_PLAN, GRADE_LUT, VIGNETTE
    work, out = sys.argv[1], sys.argv[2]
    only = int(sys.argv[sys.argv.index("--only") + 1]) if "--only" in sys.argv else -1
    stills = "--stills" in sys.argv
    with open(os.path.join(work, "edl.json")) as f:
        data = json.load(f)
    EDL, AUDIO_PLAN = data["shots"], data["audio"]
    GRADE_LUT, VIGNETTE = build_grade()
    takes = {}
    for shot in EDL:
        tk = shot.get("take")
        if tk and tk not in takes:
            takes[tk] = Take(os.path.join(work, tk + ".avi"))
    if stills:
        # one still at the busiest moment of every shot (the middle), for a look before the full render
        os.makedirs(os.path.join(work, "stills"), exist_ok=True)
        for i, shot in enumerate(EDL):
            if only >= 0 and i != only:
                continue
            s = dict(shot)
            mid = s.get("still", s["dur"] * 0.5)
            s["frame"] = s.get("frame", 0) + int(mid * FPS * s.get("speed", 1.0))
            n = 1
            tmp = os.path.join(work, "stills", "s%02d.mp4" % i)
            s2 = dict(s, dur=n / FPS)
            # shift text timing so the still shows the caption state at `mid`
            s2["text"] = [dict(x, t0=x["t0"] - mid, t1=x["t1"] - mid) for x in s.get("text", [])]
            s2["flash"], s2["dip_in"], s2["dip_out"], s2["shake"] = [], 0, 0, []
            p = ease(mid / s["dur"], s.get("ease", "inout"))
            tk = takes.get(s.get("take"))
            dflt = [tk.w / 2, tk.h / 2, 1.0] if tk is not None else FULL
            c0, c1 = s.get("cam", [dflt, dflt])
            s2["cam"] = [[c0[j] + (c1[j] - c0[j]) * p for j in range(3)]] * 2
            render_shot(i, s2, takes, tmp)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-frames:v", "1", "-q:v", "3",
                            os.path.join(work, "stills", "s%02d.jpg" % i)], check=True)
            os.remove(tmp)
        print("STILLS", os.path.join(work, "stills"))
        return
    lst = os.path.join(work, "shots.txt")
    with open(lst, "w") as f:
        for i, shot in enumerate(EDL):
            p = os.path.join(work, "shot_%02d.mp4" % i)
            if only < 0 or i == only or not os.path.exists(p):
                tmp = p[:-4] + ".tmp.mp4"
                render_shot(i, shot, takes, tmp)
                os.replace(tmp, p)
                print("SHOT", i, shot.get("name", ""), flush=True)
            f.write("file '%s'\n" % p)
    total = sum(s["dur"] for s in EDL)
    video = os.path.join(work, "video.mp4")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", video], check=True)
    mix = build_audio(work, total, AUDIO_PLAN)
    tmp = out[:-4] + ".tmp.mp4"
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", video, "-i", mix, "-map", "0:v", "-map", "1:a", "-c:v", "copy",
                    "-c:a", "aac", "-b:a", "256k", "-shortest", "-movflags", "+faststart", tmp], check=True)
    os.replace(tmp, out)
    print("TRAILER", out, "%.2fs" % total)


if __name__ == "__main__":
    main()

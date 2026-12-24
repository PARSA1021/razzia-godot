#!/usr/bin/env python3
"""v31: trailer sound design made from scratch (no third-party samples): a sub boom for hits, a riser into the
climax, short whooshes for fast cuts, a reverse swell into the logo. 48 kHz stereo WAV.
    python3 tools/trailer/sfx_synth.py OUT_DIR
"""
import os
import sys
import wave

import numpy as np

SR = 48000
rng = np.random.default_rng(7)


def lowpass(x, cutoff):
    """one-pole low-pass; cutoff may be an array (a sweep)"""
    cutoff = np.broadcast_to(cutoff, x.shape)
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a[i]) * x[i] + a[i] * acc
        y[i] = acc
    return y


def env(n, attack, release_shape=4.0):
    t = np.linspace(0, 1, n)
    a = np.clip(t / max(attack, 1e-6), 0, 1)
    return a * np.exp(-release_shape * t)


def boom(dur=2.2):
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = 30 + 52 * np.exp(-t * 9)              # pitch falls 82 -> 30 Hz
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.2)
    click = lowpass(rng.standard_normal(n), 2200) * np.exp(-t * 60) * 0.9
    tail = lowpass(rng.standard_normal(n), 300) * np.exp(-t * 3.0) * 0.5
    x = body * 1.0 + click + tail
    x = np.tanh(x * 1.6)
    return x / np.abs(x).max() * 0.95


def riser(dur=1.6):
    n = int(SR * dur)
    t = np.arange(n) / SR
    cut = 300 + 7000 * (t / dur) ** 2.2
    noise = lowpass(rng.standard_normal(n), cut)
    tone = np.sin(2 * np.pi * np.cumsum(120 + 500 * (t / dur) ** 2) / SR) * 0.25
    x = (noise * 1.6 + tone) * (t / dur) ** 1.8
    x[-int(SR * 0.01):] *= np.linspace(1, 0, int(SR * 0.01))
    return x / np.abs(x).max() * 0.8


def whoosh(dur=0.45):
    n = int(SR * dur)
    t = np.arange(n) / SR
    shape = np.sin(np.pi * (t / dur)) ** 2
    cut = 600 + 5000 * np.sin(np.pi * (t / dur))
    x = lowpass(rng.standard_normal(n), cut) * shape
    return x / np.abs(x).max() * 0.7


def swell(dur=1.4):
    """a reversed cymbal-like swell that stops dead (into the logo hit)"""
    n = int(SR * dur)
    t = np.arange(n) / SR
    x = lowpass(rng.standard_normal(n), 9000) - lowpass(rng.standard_normal(n), 2500) * 0.6
    x *= np.exp(-(dur - t) * 3.2)
    return x / np.abs(x).max() * 0.6


def save(path, mono, width=0.25):
    # a little stereo width from a 9 ms delayed copy
    d = int(SR * 0.009)
    r = np.concatenate([np.zeros(d), mono[:-d]]) if d else mono
    st = np.stack([mono, mono * (1 - width) + r * width], axis=1)
    st = np.clip(st, -1, 1)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((st * 32767).astype("<i2").tobytes())


def main(out):
    os.makedirs(out, exist_ok=True)
    save(os.path.join(out, "boom.wav"), boom())
    save(os.path.join(out, "riser.wav"), riser())
    save(os.path.join(out, "whoosh.wav"), whoosh())
    save(os.path.join(out, "swell.wav"), swell())
    print("SFX", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "/tmp/zocari_trailer/sfx")

#!/usr/bin/env python3
"""Zocari v3 impact sounds (16-bit 44.1 kHz mono WAV), synthesized so they are ours to ship.
  door_bust.wav   police boot through a speakeasy door: low boom + wood crack + splinters
  cuffs.wav       handcuffs ratchet shut: two metallic clicks + ring
  card_slam.wav   your card slapped onto the felt: short air whoosh + cloth slap + table thump
  seize.wav       the pot is seized: heavy chip stack sliding + register clunk
  spend.wav       paying out: two banknotes peeled off + a low drawer thunk (money leaving, not arriving)
  dice_hit.wav    a die striking the felt mid-bounce: short bone click with a soft table thump
Run: python3 tools/generate_sfx_v3.py   (deterministic, writes into assets/audio)
"""
import os, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
rng = np.random.default_rng(1927)


def t_axis(sec):
    return np.arange(int(SR * sec)) / SR


def env(t, attack, decay):
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-np.maximum(t - attack, 0) / decay)


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - a) * v + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def at(sig, start, length):
    out = np.zeros(length)
    s = int(start * SR)
    n = min(len(sig), length - s)
    out[s:s + n] += sig[:n]
    return out


def write(name, x, peak_db=-1.0):
    x = x / (np.max(np.abs(x)) + 1e-9) * (10 ** (peak_db / 20))
    fade = int(0.004 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data)
    print("wrote", name, "%.2fs" % (len(x) / SR))


def door_bust():
    L = int(SR * 0.9)
    t = t_axis(0.9)
    f = 78 * np.exp(-t * 3.0) + 38                      # boom with a falling pitch
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(t, 0.003, 0.22)
    crack = bandpass(rng.standard_normal(len(t)), 900, 5200) * env(t, 0.001, 0.035) * 1.4
    body = bandpass(rng.standard_normal(len(t)), 120, 700) * env(t, 0.002, 0.12) * 0.9
    x = boom * 1.6 + crack + body
    for k in range(9):                                   # splinters landing
        s = 0.06 + rng.uniform(0, 0.45)
        tt = t_axis(0.05)
        click = bandpass(rng.standard_normal(len(tt)), 1500, 6500) * env(tt, 0.0005, 0.008) * rng.uniform(0.15, 0.4)
        x += at(click, s, L)
    write("door_bust.wav", x)


def cuffs():
    L = int(SR * 0.55)
    x = np.zeros(L)
    for start, gain in [(0.0, 1.0), (0.11, 0.85)]:
        tt = t_axis(0.4)
        tick = bandpass(rng.standard_normal(len(tt)), 2500, 9000) * env(tt, 0.0003, 0.004) * 1.6
        ring = (np.sin(2 * np.pi * 2380 * tt) + 0.6 * np.sin(2 * np.pi * 3710 * tt) + 0.35 * np.sin(2 * np.pi * 5230 * tt)) * env(tt, 0.001, 0.09) * 0.35
        ratchet = np.zeros(len(tt))
        for r in range(5):
            tr = t_axis(0.02)
            ratchet += at(bandpass(rng.standard_normal(len(tr)), 3000, 8000) * env(tr, 0.0003, 0.002) * 0.4, 0.012 + r * 0.011, len(tt))
        x += at((tick + ring + ratchet) * gain, start, L)
    write("cuffs.wav", x, -3.0)


def card_slam():
    L = int(SR * 0.32)
    t = t_axis(0.32)
    whoosh_t = t_axis(0.09)
    w = bandpass(rng.standard_normal(len(whoosh_t)), 600, 3500) * np.sin(np.pi * whoosh_t / 0.09) ** 2 * 0.35
    x = at(w, 0.0, L)
    st = t_axis(0.23)
    slap = bandpass(rng.standard_normal(len(st)), 300, 4200) * env(st, 0.0008, 0.018) * 1.3
    thump = np.sin(2 * np.pi * (110 * np.exp(-st * 18) + 70) * st) * env(st, 0.001, 0.06) * 0.9
    x += at(slap + thump, 0.085, L)
    write("card_slam.wav", x)


def seize():
    L = int(SR * 0.95)
    x = np.zeros(L)
    for k in range(14):                                  # chips sliding into a stack
        s = 0.02 + k * 0.032 + rng.uniform(-0.006, 0.006)
        tt = t_axis(0.12)
        ping = (np.sin(2 * np.pi * rng.uniform(3100, 4300) * tt) * 0.5 + bandpass(rng.standard_normal(len(tt)), 2000, 7000)) * env(tt, 0.0005, 0.02)
        x += at(ping * (0.55 + 0.45 * k / 14), s, L)
    tt = t_axis(0.5)
    clunk = (np.sin(2 * np.pi * 180 * tt) * env(tt, 0.001, 0.08) + bandpass(rng.standard_normal(len(tt)), 400, 2500) * env(tt, 0.0005, 0.03)) * 1.2
    bell = (np.sin(2 * np.pi * 1760 * tt) + 0.5 * np.sin(2 * np.pi * 2640 * tt)) * env(tt, 0.002, 0.25) * 0.45
    x += at(clunk + bell, 0.48, L)
    write("seize.wav", x)


def spend():
    L = int(SR * 0.55)
    x = np.zeros(L)
    for s, g in [(0.0, 1.0), (0.11, 0.8)]:
        tt = t_axis(0.12)
        swish = bandpass(rng.standard_normal(len(tt)), 1800, 7500) * np.sin(np.pi * tt / 0.12) ** 1.5 * 0.55
        snap = bandpass(rng.standard_normal(len(tt)), 2500, 8000) * env(tt, 0.0005, 0.006) * 0.9
        x += at((swish + at(snap, 0.09, len(tt))) * g, s, L)
    tt = t_axis(0.3)
    thunk = np.sin(2 * np.pi * (140 * np.exp(-tt * 6) + 60) * tt) * env(tt, 0.001, 0.07) + bandpass(rng.standard_normal(len(tt)), 200, 1400) * env(tt, 0.0008, 0.025) * 0.6
    x += at(thunk * 0.9, 0.24, L)
    write("spend.wav", x, -2.0)


def dice_hit():
    t = t_axis(0.14)
    click = bandpass(rng.standard_normal(len(t)), 1800, 6000) * env(t, 0.0003, 0.007) * 1.2
    tone = (np.sin(2 * np.pi * 2900 * t) * 0.5 + np.sin(2 * np.pi * 4100 * t) * 0.3) * env(t, 0.0005, 0.018)
    thump = np.sin(2 * np.pi * (170 * np.exp(-t * 30) + 90) * t) * env(t, 0.001, 0.03) * 0.7
    write("dice_hit.wav", click + tone + thump, -3.0)


if __name__ == "__main__":
    door_bust(); cuffs(); card_slam(); seize(); spend(); dice_hit()

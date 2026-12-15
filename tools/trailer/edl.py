#!/usr/bin/env python3
"""v31: the trailer's edit decision list -> WORK_DIR/edl.json (read by tools/trailer/compose.py).

Frame numbers are the director's takes (tools/trailer_shoot.gd, 2560x1440 @ 30 fps):
  story  = take=story  (tutorial table: solo win R1, offer -> refusal -> dice duel R2, my raid + jackpot R3)
  relic  = take=relic seed=9 (starter relic, headline, black market buy + confirmation, relic triggers, act 2)
  classic = take=classic players=8 (a full eight-seat table)
  logo   = tools/trailer/logo_anim.gd (1920x1080; ZOCARI lands 0.55 s in)
Every duration is a whole number of frames; the cut is 900 frames = 30.0 s.

Structure (seconds):  0.0 cold open (the raid stamp, close)  1.5 title  2.7 the table  4.7 one card
  6.5 alone: all yours  8.4 shared: a deal  10.2 no deal: dice  12.8 "and then"  13.5 the raid (wide)
  16.3 montage, cut every two beats of the final-round music (117.5 BPM)  24.47 logo (hit on the beat)
    python3 tools/trailer/edl.py WORK_DIR
"""
import json
import os
import sys

F = 30.0
BEAT = 60.0 / 117.5


def s(frames):
    return frames / F


def shot(name, take, frame, frames, **kw):
    d = {"name": name, "take": take, "frame": frame, "dur": s(frames)}
    d.update(kw)
    return d


def text(t0, t1, ko, en, style="kinetic", **kw):
    d = {"t0": t0, "t1": t1, "ko": ko, "en": en, "style": style}
    d.update(kw)
    return d


def build(work):
    bg = os.path.join(work, "trailer_title.png")
    shots = [
        # 0.0 cold open: the police card slams down, close and loud
        shot("cold_open", "story", 1846, 45, cam=[[1240, 840, 1.55], [1235, 845, 1.78]], ease="out",
             flash=[0.12], shake=[[0.10, 26]], sfx_gain=1.0),
        # 1.5 title
        {"name": "title", "card": "black", "bg_image": bg, "bg_dim": 0.14, "dur": s(36), "dip_in": 0.0,
         "text": [text(0.05, 1.2, "시카고, 1927.", "CHICAGO, 1927", "center")]},
        # 2.7 the table: money cards dealt onto six speakeasies (pan along the venue row)
        shot("table", "story", 196, 60, cam=[[860, 470, 1.62], [1700, 470, 1.62]], ease="linear",
             text=[text(0.15, 1.95, "여섯 개의 술집. 오늘 밤의 판돈.", "Six speakeasies. One night's take.")]),
        # 4.7 one card: hover, pick, PLAY
        shot("one_card", "story", 356, 54, cam=[[1330, 980, 1.55], [1420, 960, 1.62]],
             text=[text(0.1, 1.75, "카드는 한 장.", "Play one card.", pos=[560, 300])]),
        # 6.5 alone on a venue: the whole pot
        shot("alone", "story", 484, 57, cam=[[760, 520, 1.7], [700, 560, 1.85]], ease="out",
             text=[text(0.35, 1.85, "혼자면 — 전부 내 것.", "Alone? Take it all.", pos=[1150, 880])]),
        # 8.4 two on a venue: the deal panel slides in
        shot("deal", "story", 1000, 54, cam=[[1830, 720, 1.3], [1850, 700, 1.45]],
             text=[text(0.2, 1.75, "겹치면 — 협상.", "Share it? Make a deal.", pos=[520, 880])]),
        # 10.2 refused: the dice decide (a touch of slow motion)
        shot("duel", "story", 1184, 78, speed=0.92, cam=[[1760, 720, 1.25], [1800, 720, 1.42]], ease="inout",
             sfx_gain=0.0, flash=[1.48], shake=[[1.48, 10]],
             text=[text(0.15, 2.5, "결렬되면 — 결투.", "No deal? Roll for it.", pos=[420, 900])]),
        # 12.8 the breath before the raid
        {"name": "and_then", "card": "black", "dur": s(21),
         "text": [text(0.0, 0.7, "그런데…", "And then…", "center")]},
        # 13.5 the raid, wide: the card flies in, the stamp, the pot counts up
        shot("raid", "story", 1822, 84, cam=[[1280, 720, 1.0], [1240, 800, 1.25]], ease="out",
             flash=[0.95], shake=[[0.95, 18]], sfx_gain=1.0,
             text=[text(1.3, 2.75, "경찰 한 장이 판을 뒤집는다.", "One raid flips the table.", "small", pos=[960, 150], drift=6)]),
    ]
    # 16.3 montage: two beats a shot
    mont = [31, 30, 31, 30, 31, 30, 31, 31]
    m = [
        shot("m_jackpot", "story", 1925, mont[0], speed=0.6, cam=[[420, 1270, 2.1], [460, 1250, 2.3]], ease="out"),
        shot("m_rivals", "story", 52, mont[1], cam=[[1280, 640, 1.25], [1280, 640, 1.36]],
             text=[text(0.05, 0.98, "라이벌 7명", "7 rivals", pos=[1500, 560], drift=4)]),
        shot("m_relic", "relic", 44, mont[2], cam=[[1280, 720, 1.5], [1290, 715, 1.68]],
             text=[text(0.05, 1.0, "유물 18종", "18 relics", pos=[1600, 190], drift=4)]),
        shot("m_market", "relic", 1997, mont[3], cam=[[1290, 700, 1.75], [1290, 700, 1.95]]),
        shot("m_headline", "relic", 1197, mont[4], cam=[[1260, 760, 1.32], [1260, 760, 1.48]],
             text=[text(0.05, 1.0, "매 라운드, 새 소식", "A new headline every round", pos=[960, 960], drift=4)]),
        shot("m_combo", "relic", 3578, mont[5], cam=[[330, 1150, 2.2], [330, 1150, 2.45]], ease="out", sfx_gain=1.0),
        shot("m_eight", "classic", 522, mont[6], cam=[[1280, 720, 1.0], [1280, 720, 1.08]],
             text=[text(0.05, 1.0, "최대 8인 테이블", "Tables of up to 8", pos=[480, 940], drift=4)]),
        shot("m_rank", "story", 1952, mont[7], cam=[[1980, 900, 1.6], [2000, 880, 1.8]], ease="out"),
    ]
    shots += m
    shots.append({"name": "logo", "take": "logo", "frame": 0, "dur": s(166), "dip_out": 0.6, "sfx_gain": 0.0})

    total = sum(x["dur"] for x in shots)
    t_logo = total - s(166)
    t_mont = s(405 + 84)
    audio = {
        "music": [
            {"file": "tension_loop.ogg", "at": 1.5, "from": 0.0, "dur": 11.3, "gain": 0.9, "fade_in": 0.6, "fade_out": 0.25},
            # the drop: begins with the raid, its beats land on the montage cuts
            {"file": "final_round_loop.ogg", "at": t_mont - 0.557 - 4 * BEAT, "from": 0.0, "dur": 30.0 - (t_mont - 0.557 - 4 * BEAT) - 0.05,
             "gain": 0.75, "fade_in": 0.02, "fade_out": 1.6},
        ],
        "hits": [
            {"file": "boom.wav", "at": 0.10, "gain": 0.9},
            {"file": "whoosh.wav", "at": 1.32, "gain": 0.45},
            {"file": "card_slam.wav", "at": 1.55, "gain": 0.7},
            {"file": "rolling_dice.mp3", "at": 10.2, "gain": 0.8},
            {"file": "drumroll.ogg", "at": 10.25, "gain": 0.55},
            {"file": "boom.wav", "at": 10.2 + 1.48, "gain": 0.55},
            {"file": "duel_win.ogg", "at": 10.2 + 1.5, "gain": 0.8},
            {"file": "riser.wav", "at": 13.5 - 1.6, "gain": 0.8},
            {"file": "police_siren.mp3", "at": 12.9, "gain": 0.55, "dur": 3.4, "fade_out": 0.6},
            {"file": "boom.wav", "at": 13.5 + 0.95, "gain": 1.0},
            {"file": "swell.wav", "at": t_logo + 0.55 - 1.4, "gain": 0.7},
            {"file": "boom.wav", "at": t_logo + 0.55, "gain": 1.0},
            {"file": "card_slam.wav", "at": t_logo + 0.55, "gain": 0.6},
        ],
    }
    for i in range(1, len(m)):
        audio["hits"].append({"file": "whoosh.wav", "at": t_mont + sum(mont[:i]) / F - 0.12, "gain": 0.22})
    with open(os.path.join(work, "edl.json"), "w") as f:
        json.dump({"shots": shots, "audio": audio}, f, ensure_ascii=False, indent=1)
    print("EDL %d shots, %.3f s, logo at %.3f, montage at %.3f" % (len(shots), total, t_logo, t_mont))


if __name__ == "__main__":
    build(sys.argv[1] if len(sys.argv) > 1 else "/tmp/zocari_trailer/work")

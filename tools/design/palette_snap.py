#!/usr/bin/env python3
"""v33 (Phase 4): move hand-typed colours in ui/ onto the palette tokens (ui/tokens.gd).

Each Color("rrggbb[aa]") literal is compared, in CIE Lab, with the palette; when it is a near-duplicate of a token
(ΔE76 below the limit) it becomes T.TOKEN (or Color(T.TOKEN, a) when it carried an alpha). Colours that mean
something of their own are left alone: player identity, venue hues, police blue, character art, card printing.
    python3 tools/design/palette_snap.py [--write] [--limit 12]
Prints what it would change; --write edits the files. Run the parse check afterwards.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
UI = os.path.join(ROOT, "ui")
SKIP = {"tokens.gd", "player_color.gd", "portrait.gd", "raid_fx.gd", "card_view.gd", "felt_table.gd", "casino_die.gd"}

PALETTE = {
    "WALNUT_DEEP": "0d0a07", "BG_DEEP": "0a0907", "BG_PANEL": "15110c", "WALNUT": "1a130d", "BG_PANEL_2": "1f1810",
    "WALNUT_HI": "2a1e13", "FRAME_DARK": "25221f", "CHARCOAL": "26221e", "FRAME_MUTED": "3e3a35", "INK": "120d09",
    "TEXT": "f7f1e1", "IVORY": "eee2c4", "TEXT_DIM": "d2c3a4", "WARM_GRAY": "8c8274",
    "GOLD": "f0c869", "GOLD_LIGHT": "ffe4a3", "BRASS": "be9858", "GOLD_DIM": "9e8455",
    "EMERALD_DEEP": "0b2219", "EMERALD": "1f5c45", "EMERALD_LIGHT": "7cc7a2", "OK": "8ccf99",
    "BURGUNDY": "4d151d", "WINE": "8e2a35", "WINE_LIGHT": "e48c86", "DANGER": "e35a4c", "RAID_RED": "c41624",
}
LIT = re.compile(r'Color\("([0-9a-fA-F]{6})([0-9a-fA-F]{2})?"\)')


def lab(hx):
    r, g, b = (int(hx[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    def lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = lin(r), lin(g), lin(b)
    x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
    y = 0.2126 * r + 0.7152 * g + 0.0722 * b
    z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
    def f(t):
        return t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
    fx, fy, fz = f(x), f(y), f(z)
    return 116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz)


PAL_LAB = {k: lab(v) for k, v in PALETTE.items()}


def nearest(hx):
    l = lab(hx)
    best, bd = None, 1e9
    for k, pl in PAL_LAB.items():
        d = sum((a - b) ** 2 for a, b in zip(l, pl)) ** 0.5
        if d < bd:
            best, bd = k, d
    return best, bd


def main():
    write = "--write" in sys.argv
    limit = float(sys.argv[sys.argv.index("--limit") + 1]) if "--limit" in sys.argv else 12.0
    changed = kept = 0
    kept_list = {}
    for dp, _, fs in os.walk(UI):
        for fn in fs:
            if not fn.endswith(".gd") or fn in SKIP:
                continue
            p = os.path.join(dp, fn)
            src = open(p, encoding="utf-8").read()
            if 'preload("res://ui/tokens.gd")' not in src:
                continue
            alias = re.search(r'const (\w+) = preload\("res://ui/tokens.gd"\)', src).group(1)
            n_file = [0]

            def rep(m):
                nonlocal changed, kept
                hx = m.group(1).lower()
                al = m.group(2)
                tok, d = nearest(hx)
                if d > limit:
                    kept += 1
                    kept_list[hx] = kept_list.get(hx, 0) + 1
                    return m.group(0)
                changed += 1
                n_file[0] += 1
                if al is None or al.lower() == "ff":
                    return "%s.%s" % (alias, tok)
                return "Color(%s.%s, %.2f)" % (alias, tok, int(al, 16) / 255.0)
            out = LIT.sub(rep, src)
            if n_file[0]:
                print("%-45s %3d" % (os.path.relpath(p, ROOT), n_file[0]))
                if write:
                    open(p, "w", encoding="utf-8").write(out)
    print("SNAPPED %d, kept %d (%d distinct)" % (changed, kept, len(kept_list)))
    print("kept:", " ".join("%s×%d" % kv for kv in sorted(kept_list.items(), key=lambda kv: -kv[1])[:40]))


if __name__ == "__main__":
    main()

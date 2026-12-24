#!/usr/bin/env python3
"""v16 font build. Masters live in tools/font_src/ (gdignored, not exported).
  assets/fonts/Pretendard-{Regular,SemiBold}.ttf  = Latin + punctuation/symbol blocks + KS X 1001 Hangul (2,350)
                                                  + every character the game's own text uses
  assets/fonts/Pretendard-HangulExtra.ttf         = the other 8,822 modern Hangul syllables (SemiBold), last fallback
  assets/fonts/Hahmlet-Rare.ttf                   = Hahmlet's 438 syllables outside KS X 1001 (serif/poster fallback)
Run after adding new text:  pip install fonttools && python3 tools/subset_pretendard.py   (then reimport in Godot)
Check only:                 python3 tools/subset_pretendard.py --check   (exit 1 if a game character lost a glyph)"""
import glob, os, subprocess, sys, tempfile
from fontTools.ttLib import TTFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC, OUT = os.path.join(ROOT, "tools", "font_src"), os.path.join(ROOT, "assets", "fonts")
BLOCKS = [(0x20, 0x7E), (0xA0, 0x17F), (0x2000, 0x206F), (0x20A0, 0x20CF), (0x2100, 0x214F), (0x2190, 0x21FF),
	(0x2200, 0x22FF), (0x2300, 0x23FF), (0x2460, 0x24FF), (0x2500, 0x257F), (0x25A0, 0x25FF), (0x2600, 0x26FF),
	(0x2700, 0x27BF), (0x29E0, 0x29FF), (0x3000, 0x303F), (0x3130, 0x318F), (0xFF00, 0xFFEF)]


def is_ks(o):
	return len(chr(o).encode("euc_kr", "ignore")) == 2


def game_chars():
	cs = set()
	files = [f for f in glob.glob(os.path.join(ROOT, "**", "*.gd"), recursive=True) + glob.glob(os.path.join(ROOT, "**", "*.tscn"), recursive=True)
		+ glob.glob(os.path.join(ROOT, "tools", "i18n", "*.py")) if "/.godot/" not in f and "/tests/" not in f]  # tests use rare syllables on purpose
	for f in files:
		cs |= {ord(c) for c in open(f, encoding="utf-8", errors="ignore").read() if ord(c) > 0x7E}
	return cs


def main_set():
	s = set()
	for a, b in BLOCKS:
		s |= set(range(a, b + 1))
	s |= {o for o in range(0xAC00, 0xD7A4) if is_ks(o)}
	return s | game_chars()


def subset(src, out, cps, features="*"):
	with tempfile.NamedTemporaryFile("w", delete=False, suffix=".txt") as t:
		t.write(",".join("U+%04X" % c for c in sorted(cps)))
	subprocess.check_call(["pyftsubset", src, "--unicodes-file=" + t.name, "--layout-features=" + features,
		"--name-IDs=*", "--name-languages=*", "--notdef-outline", "--output-file=" + out])


def check():
	cm = TTFont(os.path.join(OUT, "Pretendard-SemiBold.ttf")).getBestCmap()
	full = TTFont(os.path.join(SRC, "Pretendard-SemiBold.ttf")).getBestCmap()
	extra = TTFont(os.path.join(OUT, "Pretendard-HangulExtra.ttf")).getBestCmap()
	lost = sorted(chr(o) for o in game_chars() if o in full and o not in cm)
	hangul = all(o in cm or o in extra for o in range(0xAC00, 0xD7A4))
	print("game characters lost by the subset:", "".join(lost) or "none", "| all 11,172 syllables covered:", hangul)
	return not lost and hangul


if __name__ == "__main__":
	if "--check" not in sys.argv:
		ms = main_set()
		for w in ["Regular", "SemiBold"]:
			subset(os.path.join(SRC, "Pretendard-%s.ttf" % w), os.path.join(OUT, "Pretendard-%s.ttf" % w), ms)
		subset(os.path.join(SRC, "Pretendard-SemiBold.ttf"), os.path.join(OUT, "Pretendard-HangulExtra.ttf"),
			{o for o in range(0xAC00, 0xD7A4) if o not in ms}, "")
		hh = TTFont(os.path.join(SRC, "Hahmlet.ttf")).getBestCmap()
		subset(os.path.join(SRC, "Hahmlet.ttf"), os.path.join(OUT, "Hahmlet-Rare.ttf"),
			{o for o in hh if 0xAC00 <= o <= 0xD7A3 and not is_ks(o)}, "")
	sys.exit(0 if check() else 1)

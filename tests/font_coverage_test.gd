extends SceneTree
## v16: subset fonts still cover every Hangul syllable (rare ones through Pretendard-HangulExtra) in every font role and the theme.
const T = preload("res://ui/tokens.gd")
func _initialize():
	var ok := true
	for kind in ["ui", "title", "money", "display", "dialogue", "serif", "poster", "stamp"]:
		for w in [400, 700]:
			var f: Font = T.font(kind, w)
			for ch in ["가", "똠", "뷁", "햏", "쌰", "A", "$", "→", "★"]:
				if not f.has_char(ch.unicode_at(0)):
					ok = false
					print("MISSING ", kind, " ", w, " ", ch)
	var th: Theme = load("res://ui/razzia_theme.tres")
	for ch in ["똠", "뷁", "햏"]:
		if not th.default_font.has_char(ch.unicode_at(0)):
			ok = false; print("theme missing ", ch)
	print("FONT COVERAGE TEST: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

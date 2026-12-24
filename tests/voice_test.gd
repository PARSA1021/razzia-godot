extends SceneTree
## v11: the cast's voices. Every named character speaks ONE speech level toward the player (docs/VOICE_GUIDE.md):
##   Vito 하오체 · Dutch 하게체 · Rosie 해요체 · Lola / Mack / Sal / Nico 반말
## and has its own line for every moment, never borrowing another voice. Also: streaks, offer reactions, English for all.
##   godot --headless --fixed-fps 60 --path . --script res://tests/voice_test.gd
const Characters = preload("res://ui/characters.gd")
const T = preload("res://ui/tokens.gd")

var checks := 0
var fails: Array = []
var started := false

const SITUATIONS := ["propose", "accept", "duel", "win", "lose", "win_upset", "win_big", "lose_big", "win_streak", "lose_streak",
	"offer_low", "offer_mid", "offer_good"]
const KINDS := ["intro", "final_lead", "final_chase", "final_even", "duel_win", "duel_lose", "react", "raided", "raiding", "lead",
	"end_win", "end_lose"]
## sentence endings that do NOT belong to a voice (checked on the last word of every sentence)
const FORBID := {
	"Vito": "((?<!거)요|야|어|지|해|네|군|냐|(?<![시이])다)$",
	"Dutch": "(요|소|오|야|어|해|지|다)$",
	"Rosie": "(야|어|지|해|네|다|군|소|오|게|세|자|냐)$",
	"Lola": "(요|니다|소|구려|시오|일세|구먼|하세|하게)$",
	"Mack": "(요|니다|소|구려|시오|일세|구먼|하세|하게)$",
	"Sal": "(요|니다|소|구려|시오|일세|구먼|하세|하게)$",
	"Nico": "(요|니다|소|구려|시오|일세|구먼|하세|하게)$",
}


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _process(_d: float) -> bool:
	if not started:
		started = true
		_run.call_deferred()
	return false


func _all_lines(nm: String) -> Array:
	var out: Array = []
	for k in Characters.BY_NAME.get(nm, {}):
		out.append_array(Characters.BY_NAME[nm][k])
	for k in Characters.SCENES_BY_NAME.get(nm, {}):
		out.append_array(Characters.SCENES_BY_NAME[nm][k])
	return out


func _run() -> void:
	var I18n = load("res://ui/i18n.gd")
	I18n.apply("ko")
	var hangul := RegEx.create_from_string("[가-힣]")
	var word_end := RegEx.create_from_string("([가-힣]+)[^가-힣]*$")
	var ctx := {"total": "$290,000", "bar": "THE RAINCHECK", "pot": "$45,000", "gap": "$20,000", "leader": "Vito"}
	# ---- every character has every moment, in its own voice only
	var holes: Array = []
	for nm in T.AI_NAMES:
		for sit in SITUATIONS:
			if Characters.BY_NAME.get(nm, {}).get(sit, []).is_empty():
				holes.append("%s/%s" % [nm, sit])
		for k in KINDS:
			if Characters.SCENES_BY_NAME.get(nm, {}).get(k, []).is_empty():
				holes.append("%s/%s" % [nm, k])
	_ok("all 7 characters have their own line for every situation and scene", holes.is_empty(), str(holes))
	# a named character never borrows a personality line, whatever personality its seat has
	var borrowed: Array = []
	for nm in T.AI_NAMES:
		var own := _all_lines(nm)
		for pers in ["CONSERVATIVE", "AGGRESSIVE", "OPPORTUNIST"]:
			for n in range(8):
				for k in KINDS:
					var raw_pool: Array = Characters.SCENES_BY_NAME[nm][k]
					var t := Characters.scene_text(k, nm, pers, n, ctx)
					var found := false
					for r in raw_pool:
						if str(r).format(ctx) == t:
							found = true
					if not found:
						borrowed.append("%s/%s: %s" % [nm, k, t])
				for sit in SITUATIONS:
					var l := Characters.line_for(nm, pers, sit, n)
					if not (l in own):
						borrowed.append("%s/%s: %s" % [nm, sit, l])
	_ok("a named character only ever speaks its own lines (any seat personality)", borrowed.is_empty(), str(borrowed.slice(0, 4)))
	# ---- one speech level per character
	var off: Array = []
	for nm in FORBID:
		var bad := RegEx.create_from_string(FORBID[nm])
		for line in _all_lines(nm):
			for sentence in str(line).replace("...", ".").split(".", false):
				for part in sentence.split("!", false):
					for piece in part.split("?", false):
						var m := word_end.search(piece)
						if m != null and m.get_string(1) != "네" and bad.search(m.get_string(1)) != null:          # "..., 네?" is a 해요체 tag
							off.append("%s: %s" % [nm, line])
	_ok("speech level is consistent per character (no 반말/존댓말 mixing)", off.is_empty(), str(off))
	# ---- no two characters share a line (each line carries its own personality)
	var owner := {}
	var shared: Array = []
	for nm in T.AI_NAMES:
		for line in _all_lines(nm):
			if owner.has(line) and owner[line] != nm:
				shared.append("%s & %s: %s" % [owner[line], nm, line])
			owner[line] = nm
	_ok("no line is shared between two characters", shared.is_empty(), str(shared))
	# ---- form: short, no particle glued to a blank
	var particle := RegEx.create_from_string("\\}(가|이 |이$|을|를|은|는|와|과|라고|이라|의 )")
	var long: Array = []
	var glued: Array = []
	for nm in T.AI_NAMES:
		for line in _all_lines(nm):
			if str(line).length() > 48:
				long.append(line)
			if particle.search(str(line)) != null:
				glued.append(line)
	_ok("every line fits a bubble (<= 48 characters)", long.is_empty(), str(long))
	_ok("no Korean particle glued to a blank", glued.is_empty(), str(glued))
	# ---- streaks: the second win in a row is a streak line; a loss breaks it; a new game starts clean
	Characters.reset_runs()
	var a := Characters.mood("Mack", "win")
	var b := Characters.mood("Mack", "win")
	var c := Characters.mood("Mack", "lose")
	var d := Characters.mood("Mack", "lose")
	var e := Characters.mood("Mack", "win_big")
	Characters.reset_runs()
	var f := Characters.mood("Mack", "win")
	_ok("streaks: win, win_streak, lose, lose_streak; big wins keep their own line; reset per game",
		[a, b, c, d, e, f] == ["win", "win_streak", "lose", "lose_streak", "win_big", "win"], str([a, b, c, d, e, f]))
	_ok("offer reactions differ by character", Characters.line_for("Vito", "CONSERVATIVE", "offer_low", 0) != Characters.line_for("Rosie", "AGGRESSIVE", "offer_low", 0))
	_ok("variety: Vito has three different ways to refuse a cheap offer",
		[0, 1, 2].map(func(n): return Characters.line_for("Vito", "CONSERVATIVE", "offer_low", n)).reduce(func(acc, x): return acc if x in acc else acc + [x], []).size() == 3)
	# ---- English: every line translated, blanks kept, reasonably short
	I18n.apply("en")
	var untranslated: Array = []
	var en_long: Array = []
	for nm in T.AI_NAMES:
		for pers in ["CONSERVATIVE", "AGGRESSIVE", "OPPORTUNIST"]:
			for n in range(3):
				for sit in SITUATIONS:
					var l := Characters.line_for(nm, pers, sit, n)
					if hangul.search(l) != null:
						untranslated.append(l)
					if l.length() > 48:
						en_long.append(l)
				for k in KINDS:
					var t := Characters.scene_text(k, nm, pers, n, ctx)
					if t == "" or "{" in t or hangul.search(t) != null:
						untranslated.append(t)
					if t.length() > 60:
						en_long.append(t)
	_ok("English: every character line is translated with its blanks filled", untranslated.is_empty(), str(untranslated.slice(0, 4)))
	_ok("English: lines stay short (bubble 48 / scene 60 characters)", en_long.is_empty(), str(en_long))
	I18n.apply("ko")
	print("VOICE TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

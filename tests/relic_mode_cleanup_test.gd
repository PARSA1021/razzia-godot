extends SceneTree
## v14 Phase 2: what the Syndicate Run no longer has, and the boss / heat / contraband rules that changed.
##   godot --headless --path . --script res://tests/relic_mode_cleanup_test.gd
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const RM = preload("res://engine/relic_manager.gd")
const AI = preload("res://ai/ai.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _initialize() -> void:
	# ---- retired systems leave no trace in real games
	var kinds := {}
	var telegraphs := 0
	var kept := 0
	for g in range(30):
		var s := Eng.create_game({"playerCount": 6, "seed": 4000 + g, "humanPlayerId": null, "aiDifficulty": "NORMAL",
			"names": ["Vito", "Lola", "Mack", "Dutch", "Rosie", "Nico"], "relics": [], "ascension": 6})
		var ctl = Ctl.new(s)
		ctl.run()
		var target := ""
		var boss := ""
		for e in s["events"]:
			if e["type"] == "RELIC_TRIGGERED":
				kinds[str(e["relicId"])] = true
				kinds[str(e.get("detail", ""))] = true
			elif e["type"] == "BOSS_TELEGRAPH":
				target = str(e["barId"])
				boss = str(e["bossId"])
				telegraphs += 1
			elif e["type"] == "CARDS_REVEALED" and target != "":
				for pc in e["cards"]:
					if str(pc["playerId"]) == boss and str(pc["barId"]) == target:
						kept += 1
				target = ""
		_ok("game %d: money conserved" % g, Eng.check_invariants(s).is_empty()) if g == 0 else null
	_ok("no AI-only character cash anywhere", not kinds.has("char_passive"), str(kinds.keys().filter(func(k): return "char" in str(k))))
	_ok("no crowded-table consolation", not kinds.has("DUEL_CONSOLATION") and not kinds.has("consolation"))
	_ok("no set resonance payouts", not kinds.has("SET_DUEL_2") and not kinds.has("SET_SYNERGY_2"))
	_ok("the boss keeps its telegraph promise (plays the announced venue)", telegraphs > 20 and float(kept) / telegraphs >= 0.9, "%d / %d" % [kept, telegraphs])

	# ---- one price for everyone (no underdog deal, no set discount)
	var s2 := Eng.create_game({"playerCount": 4, "seed": 5, "humanPlayerId": "P1", "relics": []})
	s2["round"] = 5
	Eng.get_player(s2, "P2")["money"] = 200000
	s2["totalMoney"] = int(s2["totalMoney"]) + 200000
	for r in ["swiss_account", "protection_racket"]:
		RM.add_relic(s2, "P1", r)
	var off: Array = RM.get_shop_offerings(s2, "P1")
	_ok("a trailing player with two economy relics pays the shelf price", off.all(func(o): return int(o["price"]) == int(RM.RELICS[o["id"]]["price"])))

	# ---- contraband: two jobs, one per round
	var s3 := Eng.create_game({"playerCount": 4, "seed": 9, "humanPlayerId": "P1", "relics": []})
	Eng.get_player(s3, "P1")["money"] = 50000
	s3["totalMoney"] = int(s3["totalMoney"]) + 50000
	var svc: Array = RM.get_contraband_offerings(s3, "P1")
	_ok("two contraband jobs (engraving, forged warrant)", svc.map(func(x): return x["id"]) == ["forge_pip", "forge_raid"])
	var used := RM.use_contraband(s3, "P1", "forge_pip")
	var after: Array = RM.get_contraband_offerings(s3, "P1")
	_ok("after one job, the other is closed for this round", bool(used["ok"]) and not bool(after[1]["canUse"]) and bool(after[1]["usedOther"]))
	_ok("money conserved after a job", Eng.check_invariants(s3).is_empty())

	# ---- heat: each step changes play, not just numbers
	_ok("Heat 2: rivals bargain like HARD", AI.eff_difficulty({"relics": {}, "ascension": 2, "yourProfile": {"aiDifficulty": "NORMAL"}}, true) == "HARD"
		and AI.eff_difficulty({"relics": {}, "ascension": 2, "yourProfile": {"aiDifficulty": "NORMAL"}}) == "NORMAL")
	var s4 := Eng.create_game({"playerCount": 4, "seed": 11, "humanPlayerId": "P1", "relics": [], "ascension": 3})
	s4["round"] = 3
	_ok("Heat 3: the Black Market shows 3 relics", RM.get_shop_offerings(s4, "P1").size() == 3)
	_ok("Heat 8: every rival thinks like HARD", AI.eff_difficulty({"relics": {}, "ascension": 8, "yourProfile": {"aiDifficulty": "EASY"}}) == "HARD")
	_ok("Heat ladder has 10 distinct descriptions", RM.ASCENSION_INFO.size() == 10 and RM.ASCENSION_INFO.map(func(x): return x["ko"]).reduce(func(a, x): return a if x in a else a + [x], []).size() == 10)
	_ok("classic games are untouched by heat", AI.eff_difficulty({"ascension": 8, "yourProfile": {"aiDifficulty": "EASY"}}) == "EASY")

	print("RELIC MODE CLEANUP TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

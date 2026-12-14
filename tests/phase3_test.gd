extends SceneTree
## v15 Phase 3: the Syndicate Run's step-by-step introduction (records -> config flags -> engine).
##   godot --headless --path . --script res://tests/phase3_test.gd
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const RM = preload("res://engine/relic_manager.gd")
const Rec = preload("res://ui/records.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _with_records(patch: Dictionary) -> void:
	var r := Rec.blank()
	r.merge(patch, true)
	Rec.save_records(r)


func _run_game(flags: Dictionary) -> Dictionary:
	var cfg := {"playerCount": 4, "seed": 321, "humanPlayerId": null, "names": ["Vito", "Lola", "Mack", "Rosie"], "relics": [], "aiDifficulty": "NORMAL"}
	cfg.merge(flags, true)
	var s := Eng.create_game(cfg)
	Ctl.new(s).run()
	return s


func _initialize() -> void:
	var keep := Rec.load_records()
	_with_records({"relic_games": 0})
	_ok("first run: relics only", Rec.relic_intro_flags() == {"noHeadlines": true, "noBoss": true})
	_with_records({"relic_games": 1})
	_ok("second run: + Chicago Extras", Rec.relic_intro_flags() == {"noHeadlines": false, "noBoss": true})
	_with_records({"relic_games": 2})
	_ok("third run on: everything", Rec.relic_intro_flags() == {"noHeadlines": false, "noBoss": false})
	_with_records({"relic_games": 0})
	_ok("'all rules' skips the introduction", Rec.relic_intro_flags(true) == {"noHeadlines": false, "noBoss": false})
	_with_records({"max_ascension": 2})
	_ok("a player who climbed Heat is never a newcomer", Rec.relic_intro_stage() == 2)
	_with_records({"codex_relics": {"lucky_coin": 1, "swiss_account": 1, "informant": 1}})
	_ok("records from before v15 with a relic collection count as experienced", Rec.relic_intro_stage() == 2)
	Rec.save_records(keep)

	var intro := _run_game({"noHeadlines": true, "noBoss": true})
	var has_hl: bool = intro["events"].any(func(e): return str(e["type"]) in ["HEADLINE_ANNOUNCED", "HEADLINE"] or (str(e["type"]) == "RELIC_TRIGGERED" and str(e.get("relicId", "")) == "headline"))
	_ok("engine: an intro game has no boss", not RM.has_boss(intro))
	_ok("engine: an intro game never runs a Chicago Extra", intro.get("activeHeadline", null) == null and not has_hl)
	_ok("engine: relics still work in an intro game (black market purchases happen)", intro["events"].any(func(e): return str(e["type"]) == "RELIC_PURCHASED"))
	_ok("engine: money conserved", Eng.check_invariants(intro).is_empty())
	var full := _run_game({})
	_ok("engine: a game without the flags is the full mode (boss present)", RM.has_boss(full))
	print("PHASE3 TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

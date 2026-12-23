extends SceneTree
## v44 on the real board: the eight playtest tables build a legal night, the market shows the choice in words that match the
## engine, cashing in moves money and the meter together, carrying it on keeps it, and a whole game runs with the meter honest.
##   godot --headless --fixed-fps 60 --path . --script res://tests/ui_momentum_test.gd
const Eng = preload("res://engine/engine.gd")
const RM = preload("res://engine/relic_manager.gd")
const AI = preload("res://ai/ai.gd")
const Settings = preload("res://ui/settings.gd")
const T = preload("res://ui/tokens.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, str(x) if not c else ""])


func _initialize() -> void:
	_run.call_deferred()


func _f(n: int) -> void:
	for i in n:
		await process_frame


func _market(g) -> Control:
	for c in g.modal_layer.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("black_market_panel.gd") and not c.is_queued_for_deletion():
			return c
	return null


func _run() -> void:
	root.size = Vector2i(1280, 720)
	Settings.load_settings()
	Settings.sfx_on = false
	Settings.music_on = false
	Settings.reduce_motion = true
	var pt = load("res://playtest/Playtest.tscn").instantiate()
	root.add_child(pt)
	await _f(4)
	for sc in pt.SCENARIOS:
		var s: Dictionary = pt.build(sc)["state"]
		var rank := 1
		for p in s["players"]:
			if p["id"] != "P1" and int(p["money"]) > int(Eng.get_player(s, "P1")["money"]):
				rank += 1
		_ok("table %s: legal, in round %d, place %d, momentum %d" % [sc["id"], maxi(1, int(sc["round"])), int(sc["rank"]), int(sc["lv"])], Eng.check_invariants(s).is_empty()
			and int(s["round"]) == maxi(1, int(sc["round"])) and (int(sc["rank"]) == 0 or rank == int(sc["rank"])) and RM.momentum_level(s, "P1") == int(sc["lv"]), [s["round"], rank, Eng.check_invariants(s)])

	print("== cash in")
	pt.start(pt.SCENARIOS[1])          # B: momentum 3, no relics
	await _f(30)
	var g = pt._game
	var shop := _market(g)
	_ok("the table opens at the market", shop != null)
	var txt: Label = shop.find_child("MomentumText", true, false)
	var words := txt.text.replace(char(0x2060), "")
	_ok("the words name the next step and the fall", T.money(18000) in words and "기세 1" in words, words)
	_ok("the meter behind it says 3 and $10,000", g.combo_meter.momentum and g.combo_meter.combo == 3 and g.combo_meter.pay == 10000)
	var m0 := RM.get_player_money(g.state, "P1")
	var bank: Button = shop.find_child("MomentumBank", true, false)
	bank.pressed.emit()
	await _f(6)
	_ok("cash in: +$10,000, level 0, the button is gone", RM.get_player_money(g.state, "P1") - m0 == 10000 and RM.momentum_level(g.state, "P1") == 0
		and shop.find_child("MomentumBank", true, false) == null)
	shop.closed.emit()
	await _f(20)
	_ok("back at the table the meter and the money agree with the engine", g.combo_meter.combo == 0 and int(g.disp["money"]["P1"]) == RM.get_player_money(g.state, "P1"))

	print("== carry it on, then play a whole night")
	pt.start(pt.SCENARIOS[3])          # D: momentum 3 with the truck and the hot hand
	await _f(30)
	g = pt._game
	shop = _market(g)
	shop.closed.emit()
	await _f(10)
	_ok("leaving without pressing anything keeps it", RM.momentum_level(g.state, "P1") == 3 and g.combo_meter.combo == 3 and g.combo_meter.pay == 15000)
	g.queue_free()
	await _f(4)
	pt._game = null
	var game = pt.PlaytestGame.new()
	game.autosave_enabled = false
	root.add_child(game)
	game.set_anchors_preset(Control.PRESET_FULL_RECT)
	var rng := {"rngState": 5}
	game.bot = func(pending, view, _b):
		var a := {"type": str(pending["type"]), "playerId": "P1"}
		match str(pending["type"]):
			"SELECT_CARD": a["cardId"] = AI.choose_card(view, rng)
			"PLACE_EXTRA_MONEY": a["barId"] = AI.choose_extra_bar(view, rng)
			"MAKE_PROPOSAL": a["allocations"] = AI.make_proposal(view, rng)
			"RESPOND": a["response"] = AI.respond_to_proposal(view, rng)
		return a
	var wrong: Array = []
	var seen := [0]
	game.event_played.connect(func(ev):
		if str(ev["type"]) == "MOMENTUM_CHANGED" and ev["playerId"] == "P1":
			seen[0] += 1
			if game.combo_meter.combo != int(ev["level"]):
				wrong.append(ev))
	var st: Dictionary = pt.build(pt.SCENARIOS[0], 71)["state"]
	RM.add_relic(st, "P1", "lucky_coin")
	game.begin(st)
	var guard := 0
	while str(game.state["phase"]) != "GAME_OVER" and guard < 60000:
		guard += 1
		game.skip = true
		var sh := _market(game)
		if sh != null:
			if RM.momentum_level(game.state, "P1") >= 4:
				sh._on_bank_pressed()
			sh.closed.emit()
		await process_frame
	await _f(60)
	_ok("a whole night: the meter matched the engine every time (%d changes)" % seen[0], str(game.state["phase"]) == "GAME_OVER" and seen[0] >= 6 and wrong.is_empty(), [game.state["phase"], wrong.slice(0, 2)])
	_ok("money still adds up", Eng.check_invariants(game.state).is_empty())
	var log: Dictionary = preload("res://ui/playlog.gd").entry_for(game.state, "P1", 1, false)
	_ok("the play log knows how momentum was used", int(log["momentum"]["ups"]) > 0, log["momentum"])
	print("UI MOMENTUM TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	quit(0 if fails.is_empty() else 1)

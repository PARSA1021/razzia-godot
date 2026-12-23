extends SceneTree
## v45: the table never tells the ending early and never shows a number the engine did not compute. The same night is played three
## ways (normal, skipped, reduced motion): same result every time, and nothing is left on the effects layer.
##   godot --headless --fixed-fps 60 --path . --script res://tests/ui_feel_test.gd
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


## A bot night with the market in it (the board skips it for bots).
class Night extends "res://playtest/playtest.gd".PlaytestGame:
	func _ev_round_ended(ev: Dictionary) -> void:
		await super._ev_round_ended(ev)
		if RM.is_relic_mode(state) and not bool(ev.get("finalRound", false)):
			await _open_black_market({})


func _market(g) -> Control:
	for c in g.modal_layer.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("black_market_panel.gd") and not c.is_queued_for_deletion():
			return c
	return null


func _night(pt, mode: String, sd: int) -> Dictionary:
	Settings.reduce_motion = mode == "reduced"
	var game = Night.new()
	game.autosave_enabled = false
	root.add_child(game)
	game.set_anchors_preset(Control.PRESET_FULL_RECT)
	var rng := {"rngState": 5}
	var bad: Array = []
	var stat := {"idle": 0, "duels": 0, "heat": 0, "slips": 0, "counts": 0, "fx": 0, "banks": 0, "buys": 0}
	game.bot = func(pending, view, _b):
		stat["idle"] += 1
		for p in game.state["players"]:
			if int(game.disp["money"][p["id"]]) != int(p["money"]):
				bad.append("round %d money %s shown %d real %d" % [game.state["round"], p["id"], game.disp["money"][p["id"]], p["money"]])
		if game.combo_meter.combo != RM.momentum_level(game.state, "P1") or (game.combo_meter.stack != null and game.combo_meter.stack.level != game.combo_meter.combo):
			bad.append("momentum")
		if str(pending["type"]) != "PLACE_EXTRA_MONEY" and int(game.disp["deck"]) != (game.state["moneyDeck"] as Array).size():
			bad.append("deck shown %d real %d" % [game.disp["deck"], game.state["moneyDeck"].size()])
		var a := {"type": str(pending["type"]), "playerId": "P1"}
		match str(pending["type"]):
			"SELECT_CARD": a["cardId"] = AI.choose_card(view, rng)
			"PLACE_EXTRA_MONEY": a["barId"] = AI.choose_extra_bar(view, rng)
			"MAKE_PROPOSAL": a["allocations"] = AI.make_proposal(view, rng)
			"RESPOND": a["response"] = "DUEL"
		return a
	var heat := {}
	var owns := {}
	game.event_played.connect(func(ev):
		var pid := str(ev.get("playerId", ""))
		match str(ev["type"]):
			"MOMENTUM_CHANGED": heat[pid] = int(ev["level"])
			"MOMENTUM_BANKED": heat[pid] = 0
			"RELIC_PURCHASED":
				if not owns.has(pid): owns[pid] = []
				owns[pid].append(ev["relicId"])
			"RELIC_SOLD":
				if owns.has(pid): owns[pid].erase(ev["relicId"])
			"DICE_ROLLED":
				if game.nego.visible and game._compact_duel == null and game.nego._die_a != null:
					stat["duels"] += 1
					for sd2 in ["A", "B"]:              # the odds on the card are the engine's own
						var pa := str(game.nego._duel_ev["player" + sd2])
						var pb := str(game.nego._duel_ev["player" + ("B" if sd2 == "A" else "A")])
						var sa: int = int(game.nego._duel_ev["symbol" + sd2]) + game.nego._duel_points(sd2)
						var sb: int = int(game.nego._duel_ev["symbol" + ("B" if sd2 == "A" else "A")]) + game.nego._duel_points("B" if sd2 == "A" else "A")
						var judged: String = game.nego._tie_judge(pa, pb)
						if not (game.state["relics"].get(pa, []) + game.state["relics"].get(pb, [])).has("loaded_dice"):
							var want: float = Eng.duel_win_probability(sa, sb, judged == pa or (judged == "" and str(game.nego._duel_ev["challengerId"]) == pa))
							var got: float = game.nego._duel_prob(pa, int(game.nego._duel_ev["symbol" + sd2]), pb, int(game.nego._duel_ev["symbol" + ("B" if sd2 == "A" else "A")]), str(game.nego._duel_ev["challengerId"]) == pa, null, game.nego._stake)
							if absf(want - got) > 0.001: bad.append("odds shown %.2f real %.2f" % [got, want])
					game.set_meta("pred", [int(game.nego._duel_ev["symbolA"]) + int(ev["rollA"]) + game.nego._duel_points("A"), int(game.nego._duel_ev["symbolB"]) + int(ev["rollB"]) + game.nego._duel_points("B"), game.nego._sum_a.text])
			"DUEL_RESOLVED":
				if game.has_meta("pred"):
					var pr: Array = game.get_meta("pred")
					if pr[0] != int(ev["scoreA"]) or pr[1] != int(ev["scoreB"]) or not str(pr[2]).ends_with("= %d" % int(ev["scoreA"])):
						bad.append("duel shown %s engine %d:%d" % [pr, ev["scoreA"], ev["scoreB"]])
					game.remove_meta("pred")
			"ROUND_ENDED": pass
		game._update_hud()
		for id in game.chips:
			if id == "P1": continue
			stat["heat"] += 1
			if game.chips[id].heat != int(heat.get(id, 0)):
				bad.append("early momentum %s" % id)
			if (game.chips[id].relic_ids as Array).size() != (owns.get(id, []) as Array).size():
				bad.append("early relic %s %s %s" % [id, game.chips[id].relic_ids, owns.get(id, [])])
		if game._tickets != null and is_instance_valid(game._tickets): stat["slips"] = maxi(stat["slips"], game._tickets.count())
		for c in game.fx_layer.get_children():
			if str(c.name).begins_with("CashCount"): stat["counts"] += 1
		stat["fx"] = maxi(stat["fx"], game.fx_layer.get_child_count()))
	var st: Dictionary = pt.build(pt.SCENARIOS[0], sd)["state"]
	for r in ["corrupt_chief", "high_roller", "bribed_judge", "protection_racket"]:
		RM.add_relic(st, "P1", r)
	for p in st["players"]:
		owns[p["id"]] = (st["relics"].get(p["id"], []) as Array).duplicate()
	game.begin(st)
	var guard := 0
	while str(game.state["phase"]) != "GAME_OVER" and guard < 400000:
		guard += 1
		if mode == "skip":
			game.skip = true
		var sh := _market(game)
		if sh != null:
			if RM.momentum_level(game.state, "P1") >= 2:
				sh._on_bank_pressed()
				stat["banks"] += 1
				for i in 3: await process_frame
			for it in RM.get_shop_offerings(game.state, "P1"):            # buy what I can: spending is on the table at once too
				if bool(it.get("canAfford", false)) and not bool(it.get("owned", false)) and RM.buy_relic(game.state, "P1", str(it["id"])).get("ok", false):
					stat["buys"] += 1
					break
			sh.closed.emit()
		await process_frame
	for i in 6000:                                   # the engine finishes long before the table has shown it
		if not game._replaying: break
		if mode == "skip": game.skip = true
		await process_frame
	for i in 240:
		await process_frame
	var out := {"bad": bad, "stat": stat, "left": game.fx_layer.get_child_count(), "names": game.fx_layer.get_children().map(func(c): return "%s %s %s" % [c.name, c.get_class(), c.get("text")]), "over": str(game.state["phase"]) == "GAME_OVER",
		"money": game.state["players"].map(func(p): return int(p["money"])), "seq": int(game.state["seq"]), "rng": str(game.state.get("rngState", ""))}
	game.queue_free()
	for i in 4: await process_frame
	return out


func _run() -> void:
	root.size = Vector2i(1280, 720)
	Settings.load_settings()
	Settings.sfx_on = false
	Settings.music_on = false
	var pt = load("res://playtest/Playtest.tscn").instantiate()
	root.add_child(pt)
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	for sd in [71, 118, 15772]:
		var base := {}
		for mode in ["normal", "skip", "reduced"]:
			var r := await _night(pt, mode, sd)
			print("  seed %d %s: %s" % [sd, mode, r["stat"]])
			_ok("seed %d %s: every number on the table was the engine's, nothing shown early" % [sd, mode], r["over"] and r["bad"].is_empty(), r["bad"].slice(0, 4))
			_ok("seed %d %s: the effects layer is empty afterwards" % [sd, mode], r["left"] == 0, r["names"])
			if base.is_empty(): base = r
			else: _ok("seed %d %s: the night ended exactly as in normal play" % [sd, mode], r["money"] == base["money"] and r["seq"] == base["seq"], [r["money"], base["money"]])
	_ok("no nodes piled up over nine nights", int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - orphans < 40, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - orphans)
	print("UI FEEL TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	quit(0 if fails.is_empty() else 1)

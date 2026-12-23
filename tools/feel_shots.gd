extends SceneTree
## v45 captures from a real night on the real board (the AI's card choices for my seat, normal speed): slips, counted take, duel, chips.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --fixed-fps 30 --script res://tools/feel_shots.gd -- seed=71 lang=ko out=/tmp/feel
const Settings = preload("res://ui/settings.gd")
const RM = preload("res://engine/relic_manager.gd")
const AI = preload("res://ai/ai.gd")
var a := {"seed": "71", "lang": "ko", "out": "/tmp/feel", "relics": "corrupt_chief,high_roller,bribed_judge,protection_racket", "w": "1280", "h": "720", "rounds": "99", "duel": "1", "bank": "3"}
var n := 0
var t0 := 0


func _initialize() -> void:
	_run.call_deferred()


func _snap(tag: String) -> void:
	n += 1
	print("SNAP %d %s frame %d" % [n, tag, Engine.get_process_frames()])
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s_%02d_%s.jpg" % [a["out"], n, tag], 0.92)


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


func _run() -> void:
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.get_slice("=", 1)
	var w := int(a["w"])
	var h := int(a["h"])
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(720, 1280) if h > w else Vector2i(1280, 720)
	var pt = load("res://playtest/Playtest.tscn").instantiate()
	root.add_child(pt)
	Settings.language = a["lang"]
	Settings.coach_on = false
	Settings.reduce_motion = a.get("still", "0") == "1"
	preload("res://ui/i18n.gd").apply(a["lang"])
	for i in 3: await process_frame
	var g = Night.new()
	g.autosave_enabled = false
	pt._game = g
	var rng := {"rngState": 5}
	g.bot = func(pending, view, _b):
		var r := {"type": str(pending["type"]), "playerId": "P1"}
		match str(pending["type"]):
			"SELECT_CARD": r["cardId"] = AI.choose_card(view, rng)
			"PLACE_EXTRA_MONEY": r["barId"] = AI.choose_extra_bar(view, rng)
			"MAKE_PROPOSAL": r["allocations"] = AI.make_proposal(view, rng)
			"RESPOND": r["response"] = "DUEL" if int(view["round"]) % 2 == 1 or a["duel"] == "2" else "ACCEPT"
		return r
	pt._show(g)
	var st: Dictionary = pt.build(pt.SCENARIOS[0], int(a["seed"]))["state"]
	for r in str(a["relics"]).split(",", false):
		RM.add_relic(st, "P1", r)
	g.event_played.connect(func(e): print("EV f%d r%d %s %s" % [Engine.get_process_frames(), int(g.disp["round"]), e["type"], str(e.get("detail", ""))]) if str(e.get("playerId", "")) == "P1" or str(e["type"]).begins_with("D") else null)
	g.begin(st)
	var slips := 0
	var count_f := -1
	var lvl := 0
	var status := ""
	while int(g.state["round"]) <= int(a["rounds"]) and str(g.state["phase"]) != "GAME_OVER" or g._replaying:
		await process_frame
		var tk = g._tickets
		var c := 0 if tk == null or not is_instance_valid(tk) else int(tk.count())
		if c > slips and c >= 2:
			for i in 8: await process_frame
			await _snap("slip%d" % c)
		slips = c
		var cc = null
		for x in g.fx_layer.get_children():
			if str(x.name).begins_with("CashCount"): cc = x
		if cc == null: count_f = -1
		elif count_f < 0:
			count_f = 0
			for k in 3:
				for i in 9: await process_frame
				await _snap("count%d" % k)
		if g.combo_meter != null and g.combo_meter.combo != lvl:
			lvl = g.combo_meter.combo
			for k in 3:
				for i in 3: await process_frame
				await _snap("chips%d_%d" % [lvl, k])
		if g.nego.visible and g.nego._die_a != null and is_instance_valid(g.nego._die_a):
			var s2 := str(g.nego._sum_a.text) + str(g.nego._sum_b.text) + str(g.nego._status.text if "_status" in g.nego else "")
			if s2 != status:
				status = s2
				for i in 4: await process_frame
				await _snap("duel")
		var sh := _market(g)
		if sh != null:
			for i in 6: await process_frame
			if RM.momentum_level(g.state, "P1") >= int(a["bank"]) and sh._mom_btn != null:
				await _snap("market_before")
				sh._on_bank_pressed()
				for k in 4:
					for i in 4: await process_frame
					await _snap("market_push%d" % k)
				for i in 20: await process_frame
				await _snap("market_after")
			sh.closed.emit()
	quit()

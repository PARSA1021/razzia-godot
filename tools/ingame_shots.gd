extends SceneTree
## v22: screenshots of the REAL player prompts (not the bot path, which skips the prompt UI) for design reviews.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/ingame_shots.gd -- w=1280 h=800 \
##       out=/tmp/shots/d [players=5] [round=3] [seed=7] [relic=1]
## Writes <out>_select.png (prompt open, nothing chosen), <out>_picked.png (a card chosen with the pad),
## <out>_police.png (a police card chosen, when the hand has one).
const Settings = preload("res://ui/settings.gd")
const Eng = preload("res://engine/engine.gd")
const AI = preload("res://ai/ai.gd")
const Game = preload("res://ui/game_screen.gd")

var args := {}
var game
var rng := AI.new_rng(3)
var _take := false


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _pad(b: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _shot(tag: String) -> void:
	await _frames(4)
	var p := "%s_%s.png" % [str(args.get("out", "/tmp/ingame")), tag]
	root.get_texture().get_image().save_png(p)
	print("SHOT ", p)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w := int(args.get("w", 1280))
	var h := int(args.get("h", 800))
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(720, 1280) if h > w else Vector2i(1280, 720)
	Settings.load_settings()
	Settings.tutorial_done = true
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.dialogue_on = false
	Settings.coach_on = false
	Settings.speed_name = "fast"
	var n := int(args.get("players", 5))
	var cfg := {"playerCount": n, "seed": int(args.get("seed", 7)), "humanPlayerId": "P1", "aiDifficulty": "NORMAL",
		"names": ["나", "Vito", "Lola", "Mack", "Dutch", "Rosie", "Sal", "Nico"].slice(0, n)}
	if str(args.get("relic", "0")) == "1":
		cfg["relics"] = []
		cfg["ascension"] = 0
		cfg.merge(preload("res://ui/records.gd").relic_intro_flags(true), true)
	if str(args.get("movie", "0")) == "1":
		# v30: trailer footage (godot --write-movie ... --fixed-fps 30): sound on, real speed from the start, a timeline
		# of what happened when (frame numbers) for cutting
		Settings.sfx_on = true
		Settings.music_on = str(args.get("music", "1")) == "1"
		Settings.speed_name = str(args.get("speed", "normal"))
	Engine.time_scale = 4.0 if str(args.get("movie", "0")) != "1" else 1.0
	game = Game.new()
	game.autosave_enabled = false
	game.bot = _bot
	root.add_child(game)
	if str(args.get("rivals", "0")) == "1":
		# v26: a scratch record with a lopsided history against Lola, so the first round shows the rematch line
		var Rec = load("res://ui/records.gd")
		Rec.path = "user://records_film.json"
		var rr: Dictionary = Rec.blank()
		rr["rivals"] = {"Lola": {"games": 6, "beat": 1, "lost": 5, "duel_w": 0, "duel_l": 2}}
		Rec.save_records(rr)
	if str(args.get("film", "0")) == "1":
		# v23: keep the bot playing and film the target round at real speed (venue stamps, rank shifts, nego frame)
		game.begin(Eng.create_game(cfg))
		var t1 := Time.get_ticks_msec()
		if int(args.get("round", 3)) > 1:
			while int(game.state.get("round", 0)) < int(args.get("round", 3)) and Time.get_ticks_msec() - t1 < 120000:
				await _frames(5)
		Engine.time_scale = 1.0
		if str(args.get("movie", "0")) == "1":
			var f0 := Engine.get_process_frames()
			print("MOVIE_START frame=%d round=%d" % [f0, int(game.state.get("round", 0))])
			var seen := int((game.state["events"] as Array).size())
			while Engine.get_process_frames() - f0 < int(float(args.get("secs", 40)) * 30.0):
				await process_frame
				var evs: Array = game.state["events"]
				while seen < evs.size():
					var e: Dictionary = evs[seen]
					seen += 1
					if str(e["type"]) in ["ROUND_STARTED", "CARDS_REVEALED", "BAR_RESOLVED", "NEGOTIATION_STARTED", "DUEL_RESOLVED", "RAZZIA_ACTIVATED", "ROUND_ENDED", "ACT_STARTED", "GAME_ENDED"]:
						print("EV f=%d %s %s %s" % [Engine.get_process_frames(), e["type"], str(e.get("barId", "")), str(e.get("kind", ""))])
			quit()
			return
		for i in int(args.get("frames", 30)):
			await create_timer(float(args.get("every", 0.8)), true, false, true).timeout
			await _shot("f%02d" % i)
		quit()
		return
	game.idle.connect(func(p):
		if str(p["type"]) == "SELECT_CARD" and int(game.state["round"]) >= int(args.get("round", 3)) and game.bot.is_valid():
			game.bot = Callable()
			_take = true)
	game.begin(Eng.create_game(cfg))
	var t0 := Time.get_ticks_msec()
	while not _take and Time.get_ticks_msec() - t0 < 120000:
		await _frames(5)
	Engine.time_scale = 1.0
	await create_timer(1.0, true, false, true).timeout
	await _shot("select")
	if str(args.get("info", "0")) == "1":
		# v28: the venue card window for the venue holding the most money
		var best := ""
		for bid in game.bar_order:
			if best == "" or int(game.disp["bar_money"][bid]) > int(game.disp["bar_money"][best]):
				best = bid
		game._show_bar_info(best)
		await _frames(12)
		await _shot("info")
		for mn in game.modal_layer.get_children():
			mn.queue_free()
		await _frames(4)
	await _pad(JOY_BUTTON_A)                       # choose the focused card
	await _frames(10)
	await _shot("picked")
	if str(args.get("reveal", "0")) == "1":
		# v38: the moment every played card turns face up beside the deck (CARDS_REVEALED)
		var seen := int((game.state["events"] as Array).size())
		await _pad(JOY_BUTTON_A)                   # play the chosen card
		var t2 := Time.get_ticks_msec()
		var found := false
		while not found and Time.get_ticks_msec() - t2 < 20000:
			await process_frame
			var evs: Array = game.state["events"]
			while seen < evs.size():
				if str((evs[seen] as Dictionary)["type"]) == "CARDS_REVEALED":
					found = true
				seen += 1
		print("REVEAL found=", found)
		await create_timer(float(args.get("after", 0.85)), true, false, true).timeout
		await _shot("reveal")
		await create_timer(0.25, true, false, true).timeout
		await _shot("reveal2")
		quit()
		return
	var police := -1
	for i in game.hand_views.size():
		var hv = game.hand_views[i]
		if is_instance_valid(hv) and str(hv.card.get("type", "")) == "RAZZIA":
			police = i
	if police >= 0:
		while game.focus_idx != police:
			await _pad(JOY_BUTTON_DPAD_RIGHT)
		await _pad(JOY_BUTTON_A)
		await _frames(10)
		await _shot("police")
	quit()


func _bot(pending: Dictionary, view: Dictionary, _g) -> Dictionary:
	match pending["type"]:
		"SELECT_CARD":
			return {"type": "SELECT_CARD", "playerId": "P1", "cardId": AI.choose_card(view, rng)}
		"PLACE_EXTRA_MONEY":
			return {"type": "PLACE_EXTRA_MONEY", "playerId": "P1", "barId": AI.choose_extra_bar(view, rng)}
		"MAKE_PROPOSAL":
			return {"type": "MAKE_PROPOSAL", "playerId": "P1", "allocations": AI.make_proposal(view, rng)}
		"RESPOND":
			return {"type": "RESPOND", "playerId": "P1", "response": AI.respond_to_proposal(view, rng)}
	return {}

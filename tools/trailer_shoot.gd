extends SceneTree
## v31: the trailer "director" — plays the human seat through the REAL interface (cursor, hover, clicks), at a human
## pace, so every piece of presentation a player sees is on film (turn prompts, PLAY button, negotiation and dice
## duel, black market and its buy confirmation, round boards, cutscenes). Bot mode skips most of those; this does not.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 2560x1440 --fixed-fps 30 \
##       --write-movie /tmp/take.avi --script res://tools/trailer_shoot.gd -- take=story [secs=90] [w=2560 h=1440]
## Takes:
##   story  the tutorial's staged table (ui/tutorial_plan.gd): R1 I take a venue alone, R2 offer → refusal → dice
##          duel that I win, R3 I deal the extra card and my police raid shuts Mack out; then free play
##   relic  a 5-seat Syndicate Run: starter relic, black market purchases, relic triggers
##   classic  a 6-seat classic table (seed=…)
## Prints "EV f=<frame> <type> …" for every game event and "MARK f=<frame> <what>" for the director's own actions,
## so the edit (tools/make_trailer.py) can cut on exact frames. Same take + seed = same film (fixed fps).
const Settings = preload("res://ui/settings.gd")
const Eng = preload("res://engine/engine.gd")
const AI = preload("res://ai/ai.gd")
const Game = preload("res://ui/game_screen.gd")
const Plan = preload("res://ui/tutorial_plan.gd")

var args := {}
var game
var rng := AI.new_rng(5)
var cursor: Control
var f0 := 0
var ended := false
var bought := {}


class Cursor extends Control:
	var down := 0.0
	func _draw() -> void:
		var s := 1.0 - 0.12 * down
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(0, 26), Vector2(7, 20), Vector2(12, 31), Vector2(17, 29), Vector2(12, 18), Vector2(21, 18)])
		for i in pts.size():
			pts[i] *= s
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(2.5, 3.5))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.45))
		draw_colored_polygon(pts, Color("f6ecd6"))
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, Color("1a120a"), 1.6, true)
		if down > 0.0:
			draw_arc(Vector2.ZERO, 10.0 + 14.0 * (1.0 - down), 0, TAU, 32, Color(0.95, 0.8, 0.45, down * 0.8), 2.0, true)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _secs(s: float) -> void:
	await _frames(int(round(s * 30.0)))


func _f() -> int:
	return Engine.get_process_frames() - f0


func _mark(what: String) -> void:
	print("MARK f=%d %s" % [_f(), what])


func _scr(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _motion(p: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = _scr(p)
	m.global_position = m.position
	Input.parse_input_event(m)


## glide the cursor to a canvas point (ease in-out, a little arc), sending motion so hover states play
func _glide(to: Vector2) -> void:
	var from := cursor.position
	var dist := from.distance_to(to)
	var n := int(clampf(dist / 40.0, 7.0, 17.0))
	var bend := Vector2(-(to - from).y, (to - from).x).normalized() * minf(40.0, dist * 0.08)
	for i in range(1, n + 1):
		var t := float(i) / float(n)
		var e := t * t * (3.0 - 2.0 * t)
		cursor.position = from.lerp(to, e) + bend * sin(PI * e)
		_motion(cursor.position)
		await process_frame
	cursor.position = to


func _click_at(p: Vector2) -> void:
	await _glide(p)
	await _frames(4)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = _scr(p)
		e.global_position = e.position
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		Input.parse_input_event(e)
		cursor.down = 1.0 if down else 0.8
		cursor.queue_redraw()
		await _frames(3)
	for i in 8:
		cursor.down = maxf(0.0, cursor.down - 0.1)
		cursor.queue_redraw()
		await process_frame
	cursor.down = 0.0
	cursor.queue_redraw()


func _click(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	await _click_at(c.get_global_rect().get_center())


func _btn(from: Node, words: Array) -> Button:
	if from == null:
		return null
	for b in from.find_children("*", "Button", true, false):
		if not (b.is_visible_in_tree() and not b.disabled):
			continue
		for t in words:
			if str(t) in b.text:
				return b
	return null


func _child_with_script(from: Node, file: String) -> Node:
	for c in from.find_children("*", "", true, false):
		if c.get_script() != null and str(c.get_script().resource_path).ends_with(file):
			return c
	return null


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w := int(args.get("w", 2560))
	var h := int(args.get("h", 1440))
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(1280, 720)
	Settings.load_settings()
	Settings.tutorial_done = true
	Settings.music_on = false
	Settings.sfx_on = true
	Settings.dialogue_on = str(args.get("dialogue", "1")) == "1"
	Settings.coach_on = false
	Settings.speed_name = "normal"
	Settings.reduce_motion = false
	var take := str(args.get("take", "story"))
	var cfg: Dictionary
	game = Game.new()
	game.autosave_enabled = false
	match take:
		"story":
			cfg = Plan.config()
			cfg["names"][0] = "나"
			game.ai_script = func(kind, pid, _view): return Plan.decide(game.ctl.state, kind, pid)
		"relic":
			cfg = {"playerCount": 5, "seed": int(args.get("seed", 9)), "humanPlayerId": "P1", "aiDifficulty": "NORMAL",
				"names": ["나", "Vito", "Lola", "Mack", "Dutch"], "relics": [], "ascension": 0}
			cfg.merge(preload("res://ui/records.gd").relic_intro_flags(true), true)
		_:
			var n := int(args.get("players", 6))
			cfg = {"playerCount": n, "seed": int(args.get("seed", 11)), "humanPlayerId": "P1", "aiDifficulty": "NORMAL",
				"names": ["나", "Vito", "Lola", "Mack", "Dutch", "Rosie", "Sal", "Nico"].slice(0, n)}
	var Rec = load("res://ui/records.gd")
	Rec.path = "user://records_trailer.json"
	var layer := CanvasLayer.new()
	layer.layer = 120
	cursor = Cursor.new()
	cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cursor.position = Vector2(1180, 640)
	layer.add_child(cursor)
	root.add_child(game)
	root.add_child(layer)
	game.event_played.connect(func(ev):
		var extra := ""
		for k in ["barId", "kind", "outcome", "winnerId", "relicId", "round"]:
			if ev.has(k):
				extra += " %s=%s" % [k, str(ev[k])]
		print("EV f=%d %s%s" % [_f(), str(ev["type"]), extra])
		if str(ev["type"]) == "GAME_ENDED":
			ended = true)
	game.nego_opened.connect(func(): _mark("nego_opened"))
	game.result_board_shown.connect(func(): _mark("round_board"))
	f0 = Engine.get_process_frames()
	if str(args.get("house", "0")) == "1":
		cfg["houseRules"] = true                   # v40: film the house rules
	game.begin(Eng.create_game(cfg))
	await _direct(float(args.get("secs", 90)), int(args.get("until_round", 99)))
	quit()


func _direct(secs: float, until_round: int) -> void:
	var limit := int(secs * 30.0)
	var after_end := -1
	while _f() < limit:
		await process_frame
		if args.has("perf") and _f() % 10 == 0:
			# v35: what one frame costs right now (draw calls, primitives, script/process ms, nodes)
			print("PERF f=%d draws=%d prims=%d proc_ms=%.2f nodes=%d objs=%d orphans=%d" % [_f(),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
				Performance.get_monitor(Performance.OBJECT_COUNT),
				Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)])
		if args.has("debug") and _f() % 150 == 0:
			var names := []
			for b in game.modal_layer.find_children("*", "Button", true, false):
				if b.is_visible_in_tree():
					names.append("%s%s" % [b.text, "(x)" if b.disabled else ""])
			print("DBG f=%d modal=%s sel=%s bar=%s nego=%s" % [_f(), str(names), game._awaiting_select, game._awaiting_bar, game.nego.visible])
		if ended:
			if after_end < 0:
				after_end = _f()
			if _f() - after_end > 150:
				_mark("end")
				return
		if int(game.state.get("round", 0)) > until_round:
			_mark("until_round")
			return
		# starter relic: look, pick the second offer, confirm
		var starter := _child_with_script(game.modal_layer, "starter_relic_modal.gd")
		if starter != null:
			await _secs(1.4)
			var cards: Array = starter._card_btns
			if not cards.is_empty():
				await _click(cards[mini(1, cards.size() - 1)])
				_mark("starter_pick")
				await _secs(0.9)
			await _click(starter._confirm_btn)
			await _secs(1.2)
			continue
		# a cutscene: read it, then click on
		var scene := _child_with_script(game, "dialogue_scene.gd")
		if scene != null and scene.get_parent() == game:
			_mark("cutscene")
			await _secs(2.2)
			if is_instance_valid(scene):
				await _click_at(Vector2(640, 600))
				await _secs(0.6)
			continue
		# black market: buy what I can afford once a round (with the confirmation), then move on
		var shop := _child_with_script(game.modal_layer, "black_market_panel.gd")
		if shop != null:
			await _secs(1.6)
			var rnd := int(game.state.get("round", 0))
			if not bought.has(rnd):
				bought[rnd] = true
				var pick: Button = null
				for b in shop._buy_btns:
					if is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled:
						pick = b
						break
				if pick != null:
					await _click(pick)
					await _secs(1.1)
					var yes := _btn(shop, ["사기 ·", "Buy ·"])
					if yes != null:
						_mark("buy_confirm")
						await _click(yes)
						_mark("bought")
						await _secs(1.8)
			if is_instance_valid(shop) and shop._close_btn != null and is_instance_valid(shop._close_btn):
				await _click(shop._close_btn)
			await _secs(0.5)
			continue
		# negotiation and duel: the action a player would take
		if game.nego.visible and not game.nego.neg.is_empty():
			var box = game.nego._action_box
			var b: Button = null
			for want in ["결과 확인", "주사위", "ROLL", "제안 전달", "MAKE OFFER", "수락", "ACCEPT"]:
				b = _btn(box, [want])
				if b != null:
					break
			if b != null:
				var label := b.text
				var wait := 1.3
				if "결과" in label:
					wait = 2.4
				elif "주사위" in label or "ROLL" in label:
					wait = 1.4
				await _secs(wait)
				if is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled:
					_mark("nego_press " + label.replace(" ", "_"))
					await _click(b)
					await _secs(0.3)
			continue
		# the round board and the final result
		var nxt := _btn(game.modal_layer, ["다음 라운드", "NEXT ROUND", "최종 결과", "FINAL RESULT", "암시장 방문", "Black Market"])
		if nxt != null and not ended:
			await _secs(2.4)
			if is_instance_valid(nxt) and nxt.is_visible_in_tree():
				await _click(nxt)
			await _secs(0.4)
			continue
		# I am the dealer: put the extra card where I will play
		if game._awaiting_bar:
			await _secs(1.0)
			var bid := ""
			if str(args.get("take", "story")) == "story":
				bid = str(Plan.decide(game.state, "PLACE_EXTRA_MONEY", "P1"))
			if bid == "" or bid == "<null>" or not game.bar_views.has(bid):
				bid = AI.choose_extra_bar(Eng.get_public_view(game.state, "P1"), rng)
			_mark("extra_money " + bid)
			await _click(game.bar_views[bid])
			if game._awaiting_bar:
				game._on_bar_chosen(bid)
			await _secs(0.4)
			continue
		# my card: think, hover over the hand, pick, press PLAY / RAID
		if game._awaiting_select:
			await _secs(0.8)
			var cid := ""
			if str(args.get("take", "story")) == "story" and int(game.state["round"]) <= Plan.ROUNDS:
				cid = str(Plan.human_target(game.state).get("id", ""))
			if cid == "":
				cid = AI.choose_card(Eng.get_public_view(game.state, "P1"), rng)
			var cv: Control = null
			for v in game.hand_views:
				if is_instance_valid(v) and str(v.card.get("id", "")) == cid:
					cv = v
			if cv == null:
				continue
			# a glance at another card first, like a player making up their mind
			for v in game.hand_views:
				if is_instance_valid(v) and v != cv:
					await _glide(v.get_global_rect().get_center() + Vector2(0, -10))
					await _secs(0.35)
					break
			await _click(cv)
			if game.selected_view != cv and game._awaiting_select:
				game._on_hand_pressed(cv)
			_mark("picked " + str(cv.card.get("type", "")))
			await _secs(0.6)
			await _click(game.confirm_btn)
			if game._awaiting_select:
				game._on_confirm()
			_mark("played")
			await _secs(0.3)
			continue

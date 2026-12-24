extends SceneTree
## v18 performance probe: plays the menu and a bot-driven game through the REAL board at normal speed and records every frame.
##   xvfb-run -a -s "-screen 0 1280x800x24" godot --path . --rendering-driver opengl3 --script res://tools/perf_probe.gd -- \
##       w=1280 h=800 players=4 relic=0 rounds=3 idle=8 out=/tmp/perf.json [menu=6] [quality=HIGH] [vsync=1] [nowarm=1]
## Per frame: wall frame time, process time (CPU spent in scripts / scene), draw calls, objects drawn, nodes, nodes that process,
## static memory, texture memory. Frames are tagged by what is on screen: menu, idle (waiting for the player), anim (an event
## replays), nego (negotiation open), result (round board), market (black market / starter relic). The bot answers at once; after `rounds` rounds the
## board waits on a real prompt for `idle` seconds (the player thinking).
## In this environment the GPU is llvmpipe (software): absolute fps says little about a real GPU, but process time, draw calls,
## node counts and memory do not depend on it.
const Game = preload("res://ui/game_screen.gd")
const Settings = preload("res://ui/settings.gd")
const Eng = preload("res://engine/engine.gd")
const AI = preload("res://ai/ai.gd")

var args := {}
var game
var rng := AI.new_rng(5)
var tag := "boot"
var frames: Array = []
var last_us := 0
var rounds_done := 0
var last_ev := ""
var started := false
var finished := false


func _process(_d: float) -> bool:
	if not started:
		started = true
		_run.call_deferred()
		return false
	_drive_modals()
	var now := Time.get_ticks_usec()
	if last_us > 0 and tag != "boot":
		frames.append([tag, (now - last_us) / 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.MEMORY_STATIC)),
			int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)), _processing_nodes(), last_ev, Engine.get_frames_drawn()])
	last_us = now
	return false


var _pn_cache := 0
var _pn_frame := -1


## relic mode: the starter pick and the black market wait for a person. The probe looks at them for a few seconds (a person
## reading the shelf), then takes the first relic / leaves the shop, so a run measures the market screen too.
var _modal_seen := {}


func _drive_modals() -> void:
	if game == null or not is_instance_valid(game) or Engine.get_process_frames() % 10 != 0:
		return
	for n in game.find_children("*", "Control", true, false):
		var sp := str(n.get_script().resource_path) if n.get_script() != null else ""
		if not (sp.ends_with("black_market_panel.gd") or sp.ends_with("starter_relic_modal.gd")) or _modal_seen.has(n):
			continue
		_modal_seen[n] = true
		_handle_modal(n, sp.ends_with("black_market_panel.gd"))


func _handle_modal(n: Node, market: bool) -> void:
	var prev := tag
	tag = "market"
	await create_timer(float(args.get("market", 3))).timeout
	if not is_instance_valid(n):
		return
	tag = prev if prev != "market" else "anim"
	if market:
		n.call("_on_close_pressed")
	else:
		n.call("_on_confirm_selected")          # the modal pre-selects its first offer


func _processing_nodes() -> int:
	if Engine.get_process_frames() - _pn_frame < 15:       # walking the tree every frame would itself cost time
		return _pn_cache
	_pn_frame = Engine.get_process_frames()
	var n := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var x: Node = stack.pop_back()
		if x.is_processing() or x.is_physics_processing():
			n += 1
		stack.append_array(x.get_children())
	_pn_cache = n
	return n


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w := int(args.get("w", 1280))
	var h := int(args.get("h", 800))
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(720, 1280) if h > w else Vector2i(1280, 720)
	Settings.load_settings()
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.tutorial_done = true
	Settings.dialogue_on = true
	if args.has("quality"):
		Settings.quality = str(args["quality"])
	var sdm = root.get_node_or_null("SteamDeckManager")
	if sdm != null:
		sdm.apply_quality()
	if not args.has("vsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # measure throughput, not the monitor
		if not args.has("quality"):
			Engine.max_fps = 0
	Engine.time_scale = 1.0
	if args.has("nowarm"):
		ThemeAssets._warmed = true             # A/B: skip the background texture warm-up the menu starts
	# ---- menu
	var menu_secs := float(args.get("menu", 6))
	if menu_secs > 0:
		var main = load("res://ui/main.tscn").instantiate()
		root.add_child(main)
		for i in range(10):
			await process_frame
		tag = "menu"
		await create_timer(menu_secs).timeout
		tag = "boot"
		main.queue_free()
		for i in range(5):
			await process_frame
	# ---- game
	var n := int(args.get("players", 4))
	var relic := str(args.get("relic", "0")) == "1"
	var cfg := {"playerCount": n, "seed": int(args.get("seed", 7)), "humanPlayerId": "P1", "aiDifficulty": "NORMAL",
		"names": ["나", "Vito", "Lola", "Mack", "Dutch", "Rosie", "Sal", "Nico"].slice(0, n)}
	if relic:
		cfg["relics"] = []
		cfg["ascension"] = 0
		cfg.merge(preload("res://ui/records.gd").relic_intro_flags(true), true)      # every rule on: the busiest screen
	var s := Eng.create_game(cfg)
	game = Game.new()
	game.autosave_enabled = false
	game.bot = _bot
	root.add_child(game)
	game.event_played.connect(func(ev):
		last_ev = str(ev["type"])
		if tag == "result":
			tag = "anim"
		if ev["type"] == "ROUND_ENDED":
			rounds_done += 1
		if ev["type"] == "GAME_ENDED":
			_finish())
	game.idle.connect(func(_p):
		if rounds_done >= int(args.get("rounds", 3)) and game.bot.is_valid():
			game.bot = Callable()              # from here the real prompt waits for a click that never comes: a true idle board
			tag = "idle"
			await create_timer(float(args.get("idle", 8))).timeout
			_finish())
	game.nego_opened.connect(func(): tag = "nego")
	game.result_board_shown.connect(func(): tag = "result")
	tag = "anim"
	game.begin(s)
	await create_timer(float(args.get("limit", 240))).timeout
	_finish()


func _bot(pending: Dictionary, view: Dictionary, _g) -> Dictionary:
	var pid := "P1"
	match pending["type"]:
		"SELECT_CARD":
			return {"type": "SELECT_CARD", "playerId": pid, "cardId": AI.choose_card(view, rng)}
		"PLACE_EXTRA_MONEY":
			return {"type": "PLACE_EXTRA_MONEY", "playerId": pid, "barId": AI.choose_extra_bar(view, rng)}
		"MAKE_PROPOSAL":
			return {"type": "MAKE_PROPOSAL", "playerId": pid, "allocations": AI.make_proposal(view, rng)}
		"RESPOND":
			return {"type": "RESPOND", "playerId": pid, "response": AI.respond_to_proposal(view, rng)}
	return {}


func _finish() -> void:
	if finished:
		return
	finished = true
	var out := str(args.get("out", "/tmp/perf.json"))
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"args": args, "renderer": RenderingServer.get_video_adapter_name(),
		"cols": ["tag", "frame_ms", "process_ms", "draw_calls", "objects", "nodes", "static_mem", "tex_mem", "processing_nodes", "after_event", "frames_drawn"],
		"frames": frames}))
	f.close()
	print("PERF: %d frames -> %s" % [frames.size(), out])
	quit(0)

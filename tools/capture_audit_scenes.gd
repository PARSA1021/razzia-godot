extends SceneTree

const Settings = preload("res://ui/settings.gd")
const SaveStore = preload("res://ui/save_store.gd")
const NegoPanel = preload("res://ui/nego_panel.gd")
const SummaryScreen = preload("res://ui/summary_screen.gd")
const Eng = preload("res://engine/engine.gd")

var _prefix := "audit"
var _shots_dir := ""

func _init() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _save_png(name: String) -> void:
	var out_path := "%s/%s_%s.png" % [_shots_dir, _prefix, name]
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(out_path)
		print("Saved screenshot: ", out_path)
	else:
		print("ERROR: Image texture was null for ", name)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("prefix="):
			_prefix = a.substr(7)

	_shots_dir = ProjectSettings.globalize_path("res://tools/screenshots/audit_comparison")
	DirAccess.make_dir_recursive_absolute(_shots_dir)

	Settings.load_settings()
	var s_obj: Object = Settings
	if s_obj.get("theme") != null:
		s_obj.set("theme", "noir")
	Settings.tutorial_done = true
	Settings.dialogue_on = false
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.speed_name = "FAST"
	Settings.reduce_motion = false
	Settings.screen_shake = false

	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	root.content_scale_size = Vector2i(1280, 800)

	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	await _frames(2)

	# =========================================================================
	# Scene 1: Menu Screen
	# =========================================================================
	print("--- Scene 1: Menu Screen ---")
	var main = load("res://ui/main.tscn").instantiate()
	host.add_child(main)
	await _frames(25)
	_save_png("01_menu")

	# Click New Game to check menu transition (can queue_free immediately)
	main.queue_free()
	await _frames(5)

	# =========================================================================
	# Scene 2: Board Screen (Deterministic Seed 42)
	# =========================================================================
	print("--- Scene 2: Board Screen (Deterministic Seed 42) ---")
	var GameScreen = preload("res://ui/game_screen.gd")
	var board_state := Eng.create_game({"playerCount": 4, "seed": 42, "humanPlayerId": "P1"})
	var board_game := GameScreen.new()
	board_game.autosave_enabled = false
	host.add_child(board_game)
	board_game.begin(board_state)
	for i in range(200):
		await process_frame
		if board_game.get("_awaiting_select") == true:
			break
	await _frames(25)
	_save_png("02_board")
	board_game.queue_free()
	await _frames(5)

	# =========================================================================
	# Scene 3: Duel Screen (Deterministic setup)
	# =========================================================================
	print("--- Scene 3: Duel Screen ---")
	NegoPanel.session_first_duel = true
	var nego := NegoPanel.new()
	var names := {"P1": "나", "P2": "Vito", "P3": "Lola", "P4": "Mack"}
	nego.setup(names, "P1", 1.0, 760.0)
	nego.personalities = {"P2": "CONSERVATIVE"}
	host.add_child(nego)

	var ev_duel := {
		"barId": "COLIBRI",
		"prize": 50000,
		"kind": "ZOCKER",
		"claimantIds": ["P1", "P2"],
		"proposerId": "P1",
		"playerA": "P1",
		"playerB": "P2",
		"challengerId": "P2",
		"symbolA": 4,
		"symbolB": 2
	}
	nego.proposal = {"P1": 25000, "P2": 25000}
	nego.begin_duel(ev_duel)
	await _frames(25)
	_save_png("03_duel")
	nego.queue_free()
	await _frames(5)

	# =========================================================================
	# Scene 4: Summary / Result Screen (Deterministic setup)
	# =========================================================================
	print("--- Scene 4: Summary Screen ---")
	var st := Eng.create_game({"playerCount": 4, "seed": 42, "humanPlayerId": "P1"})
	st["events"] = [
		{"type": "ROUND_STARTED", "round": 1},
		{"type": "ROUND_ENDED", "round": 1, "gained": {"P1": 50000, "P2": 0, "P3": 0, "P4": 0}, "money": {"P1": 150000, "P2": 100000, "P3": 100000, "P4": 100000}},
		{"type": "GAME_OVER", "winnerId": "P1"}
	]
	var summ := SummaryScreen.new()
	summ.setup(st, "P1")
	host.add_child(summ)
	await _frames(25)
	_save_png("04_result")
	summ.queue_free()
	await _frames(5)

	print("Audit captures completed for prefix: ", _prefix)
	quit(0)

extends SceneTree

const Settings = preload("res://ui/settings.gd")
const SaveStore = preload("res://ui/save_store.gd")
const ThemeAssets = preload("res://ui/theme_assets.gd")
const Eng = preload("res://engine/engine.gd")
const GameScreen = preload("res://ui/game_screen.gd")

const OUT_DIR := "res://tools/screenshots/theme_validation"

# 3 Felt Candidates
const FELT_CANDIDATES := [
	{
		"id": "felt_cand_1_burgundy",
		"name": "1. 버건디 (Burgundy)",
		"color": Color(0.24, 0.07, 0.10, 1.0) # #3d121a
	},
	{
		"id": "felt_cand_2_plum",
		"name": "2. 짙은 자두색 (Deep Plum)",
		"color": Color(0.18, 0.06, 0.18, 1.0) # #2e102e
	},
	{
		"id": "felt_cand_3_dark_brown",
		"name": "3. 짙은 갈색 (Dark Brown)",
		"color": Color(0.17, 0.11, 0.07, 1.0) # #2b1c12
	}
]

func _init() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in range(n):
		await process_frame

func _run() -> void:
	Settings.load_settings()
	Settings.tutorial_done = true
	Settings.dialogue_on = false
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.speed_name = "FAST"
	(Settings as Object).set("theme", "circus")
	ThemeAssets.clear_cache()
	SaveStore.path = Settings.test_file("capture_felt_save.json")
	SaveStore.clear()

	var abs_out_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_out_dir)

	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	root.content_scale_size = Vector2i(1280, 800)

	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	await _frames(2)

	for cand in FELT_CANDIDATES:
		var c_id: String = cand["id"]
		var c_name: String = cand["name"]
		var c_col: Color = cand["color"]

		print("Capturing board for felt candidate: %s" % c_name)

		var board_state := Eng.create_game({"playerCount": 4, "seed": 42, "humanPlayerId": "P1"})
		var board_game := GameScreen.new()
		board_game.autosave_enabled = false
		host.add_child(board_game)
		board_game.begin(board_state)

		for i in range(200):
			await process_frame
			if board_game.get("_awaiting_select") == true:
				break

		# Apply candidate felt color
		if board_game.get("felt") != null and board_game.felt.material != null:
			var sm: ShaderMaterial = board_game.felt.material
			sm.set_shader_parameter("base_color", c_col)

		# Inject RAID and Scarlet Alibi cards in hand
		if board_game.hand_views.size() >= 2:
			board_game.hand_views[0].card = {"barId": "COLIBRI", "type": "RAZZIA", "dieSymbol": 3}
			board_game.hand_views[0].queue_redraw()
			board_game.hand_views[1].card = {"barId": "COTTON_CLUB", "type": "ZOCKER", "dieSymbol": 2}
			board_game.hand_views[1].queue_redraw()

		await _frames(30)
		var img := root.get_texture().get_image()
		var out_path := "%s/%s.png" % [abs_out_dir, c_id]
		img.save_png(out_path)
		print("Saved: %s" % out_path)

		board_game.queue_free()
		await _frames(5)

	print("All felt candidate screenshots captured successfully.")
	quit(0)

extends SceneTree
## v42: the player's own buttons. Defaults, swap, reserved keys, saving, damaged file, hints that follow; the pad that
## goes away pauses the game; a negotiation can be paused; no screen knows a physical button.
const B = preload("res://platform/input_bindings.gd")
const IMM = preload("res://platform/input_mode_manager.gd")
const Settings = preload("res://ui/settings.gd")
const Eng = preload("res://engine/engine.gd")
const Game = preload("res://ui/game_screen.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _pad(button: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button as JoyButton
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code as Key
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _pads_of(action: String) -> Array:
	return InputMap.action_get_events(action).filter(func(e): return e is InputEventJoypadButton).map(func(e): return int(e.button_index))


func _scan(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and "JOY_BUTTON_" in FileAccess.get_file_as_string(dir + "/" + f):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_scan(dir + "/" + d, out)


func _run() -> void:
	await process_frame
	Settings.load_settings()
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.reduce_motion = true
	var imm: Node = root.get_node("InputModeManager")

	var raw := []
	_scan("res://ui", raw)
	_ok("no screen names a physical pad button (only platform/ does)", raw.is_empty(), str(raw))

	_ok("defaults: A confirms, B cancels", _pads_of("ui_accept") == [JOY_BUTTON_A] and _pads_of("ui_cancel") == [JOY_BUTTON_B], str(_pads_of("ui_accept")))
	var arrows_before := InputMap.action_get_events("ui_up").size()

	# confirm <-> cancel: the layout some players and pads expect
	var r := B.set_pad("accept", JOY_BUTTON_B)
	_ok("taking a used button swaps the two actions", r["swapped"] == "cancel" and _pads_of("ui_accept") == [JOY_BUTTON_B] and _pads_of("ui_cancel") == [JOY_BUTTON_A])
	_ok("the hints follow, on every pad family", IMM.glyph_text(IMM.glyph_in("XBOX", "accept")) == "B" and IMM.glyph_text(IMM.glyph_in("PLAYSTATION", "accept")) == "○" and IMM.glyph_text(IMM.glyph_in("PLAYSTATION", "cancel")) == "×")
	_ok("the keyboard is untouched by it", IMM.glyph_text(IMM.glyph_in("KEYBOARD", "accept")) == "Enter" and InputMap.action_get_events("ui_accept").any(func(e): return e is InputEventKey))
	_ok("moving is untouched", InputMap.action_get_events("ui_up").size() == arrows_before)
	_ok("D-pad, sticks' axes and the guide button are refused", B.set_pad("mute", JOY_BUTTON_DPAD_UP)["error"] != "" and B.set_pad("mute", JOY_BUTTON_GUIDE)["error"] != "")
	_ok("Enter, Esc and the arrows are refused", B.set_key("mute", KEY_ESCAPE)["error"] != "" and B.set_key("mute", KEY_UP)["error"] != "" and B.set_key("accept", KEY_P)["error"] != "")
	_ok("a free key is taken", B.set_key("skip_anim", KEY_F)["error"] == "" and IMM.glyph_text(IMM.glyph_in("KEYBOARD", "skip_anim")) == "F")
	B.set_pad("tab_next", JOY_BUTTON_RIGHT_STICK)
	_ok("shoulder pairs show both halves", IMM.glyph_text(IMM.glyph_in("XBOX", "tabs")) == "LB / R3", IMM.glyph_text(IMM.glyph_in("XBOX", "tabs")))

	# the next start
	B._loaded = false
	B.keys = {}
	B.pads = {}
	B.apply()
	_ok("the choice survives a restart", _pads_of("ui_accept") == [JOY_BUTTON_B] and int(B.keys["skip_anim"]) == KEY_F)
	var f := FileAccess.open(B.path(), FileAccess.WRITE)
	f.store_string("[pads]\naccept=0\ncancel=0\n")
	f.close()
	B._loaded = false
	B.apply()
	_ok("a doubled button in the file -> the defaults", B.all_default() and _pads_of("ui_accept") == [JOY_BUTTON_A])
	f = FileAccess.open(B.path(), FileAccess.WRITE)
	f.store_string("\u0001 not a config {{{")
	f.close()
	B._loaded = false
	B.apply()
	_ok("a damaged file -> the defaults", B.all_default())

	# through the settings page, by pad only
	var panel: Control = load("res://ui/controls_panel.gd").make(1.0)
	root.add_child(panel)
	await _frames(3)
	(panel._btns["skip_anim/pad"] as Button).grab_focus()
	await _pad(JOY_BUTTON_A)
	_ok("A on a row waits for the new button", panel._catcher != null)
	await _pad(JOY_BUTTON_Y)
	_ok("the next button is taken, and only that", panel._catcher == null and int(B.pads["skip_anim"]) == JOY_BUTTON_Y and int(B.pads["venue_info"]) == JOY_BUTTON_X)
	(panel._btns["mute/key"] as Button).pressed.emit()
	await _key(KEY_ESCAPE)
	_ok("Esc leaves the key as it was", int(B.keys["mute"]) == KEY_M and panel._catcher == null)
	panel._reset.pressed.emit()
	_ok("one press restores every default", B.all_default())
	panel.queue_free()
	await _frames(3)

	# a game: the pad goes away
	Settings.coach_on = false
	Settings.dialogue_on = false
	root.size = Vector2i(1280, 800)
	root.content_scale_size = Vector2i(1280, 720)
	var game = Game.new()
	game.autosave_enabled = false
	root.add_child(game)
	game.begin(Eng.create_game({"playerCount": 4, "seed": 5, "humanPlayerId": "P1", "names": ["나", "Vito", "Lola", "Mack"]}))
	var g := 0
	while g < 900 and not game._awaiting_select:
		g += 1
		await process_frame
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	_ok("playing with a pad", imm.mode == IMM.Mode.GAMEPAD)
	imm._on_joy_connection_changed(5, false)
	await _frames(3)
	_ok("another pad unplugged: nothing happens", not paused)
	imm._on_joy_connection_changed(imm.last_device, false)
	await _frames(3)
	var ec: Node = game.modal_layer.get_node_or_null("ExitConfirm")
	_ok("the pad in use unplugged: the game pauses and says why", paused and ec != null and ec.find_child("PauseReason", true, false) != null)
	await _key(KEY_ESCAPE)
	_ok("the keyboard carries on", not paused and game._awaiting_select)
	imm._on_joy_connection_changed(0, false)
	await _frames(3)
	_ok("unplugged while the mouse / keyboard is in use: no interruption", not paused)

	# pause -> notebook -> back, by pad
	await _pad(JOY_BUTTON_START)
	var nbtn: Button = game.modal_layer.get_node("ExitConfirm").find_child("NotebookButton", true, false)
	nbtn.grab_focus()
	await _pad(JOY_BUTTON_A)
	await _frames(8)
	var nb: Node = game.modal_layer.get_child(-1)
	_ok("the notebook opens over a paused game, without the live lesson", nb.get("in_game") == true and nb.find_child("LessonButton", true, false) == null and paused)
	await _pad(JOY_BUTTON_B)
	await _frames(6)
	_ok("B closes only the notebook", paused and game.modal_layer.has_node("ExitConfirm") and game.modal_layer.get_child(-1).name == "ExitConfirm")
	await _pad(JOY_BUTTON_B)
	await _frames(4)
	_ok("B again: back at the table", not paused)
	# an open negotiation can be paused (v41 could not)
	game.nego.visible = true
	await _pad(JOY_BUTTON_START)
	_ok("Start pauses during a negotiation", paused and game.modal_layer.has_node("ExitConfirm"))
	await _pad(JOY_BUTTON_START)
	await _frames(3)
	_ok("Start again: the negotiation goes on", not paused and game.nego.visible)
	game.queue_free()
	await _frames(4)

	print("BINDINGS TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

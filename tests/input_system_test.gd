extends SceneTree
## v19 input system: one action map, the pad family, one glyph table, the drawn prompt.
##   godot --headless --path . --script res://tests/input_system_test.gd
const IMM = preload("res://platform/input_mode_manager.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _initialize() -> void:
	_run.call_deferred()


func _has(action: String, kind: String) -> bool:
	if not InputMap.has_action(action):
		return false
	for e in InputMap.action_get_events(action):
		if kind == "key" and e is InputEventKey:
			return true
		if kind == "pad" and (e is InputEventJoypadButton or e is InputEventJoypadMotion):
			return true
	return false


func _press_joy(button: int, device := 0) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button as JoyButton
	e.device = device
	e.pressed = true
	Input.parse_input_event(e)
	var r := e.duplicate()
	r.pressed = false
	Input.parse_input_event(r)


func _run() -> void:
	await process_frame
	var imm: Node = root.get_node("InputModeManager")

	# 1) every game function works from the keyboard AND a pad (pause: Esc is ui_cancel on the keyboard)
	var missing := []
	for a in ["ui_accept", "ui_cancel", "ui_up", "ui_down", "ui_left", "ui_right", "toggle_mute", "venue_info", "skip_anim", "tab_prev", "tab_next", "peek"]:
		if not (_has(a, "key") and _has(a, "pad")):
			missing.append(a)
	if not _has("pause", "pad"):
		missing.append("pause(pad)")
	_ok("every action has a keyboard key and a pad button", missing.is_empty(), str(missing))

	# 2) no screen reads raw shoulder / Q-E keys or a hard-coded pad 0 any more
	var raw := []
	for f in ["res://ui/components/modal_frame.gd", "res://ui/help_screen.gd", "res://ui/nego_panel.gd"]:
		var src := FileAccess.get_file_as_string(f)
		if "JOY_BUTTON_LEFT_SHOULDER" in src or "JOY_BUTTON_RIGHT_SHOULDER" in src or "KEY_Q" in src or "KEY_E " in src:
			raw.append(f.get_file() + ":shoulder/QE")
		if "is_joy_button_pressed(0," in src:
			raw.append(f.get_file() + ":pad0")
	_ok("tab / amount keys go through tab_prev / tab_next, no pad-0 checks", raw.is_empty(), str(raw))

	# 3) pad family from vendor id and name
	var F = IMM.PadFamily
	var cases := [
		["Xbox Wireless Controller", {"vendor_id": "1118"}, false, F.XBOX],
		["XInput Gamepad (GLFW)", {}, false, F.XBOX],
		["DualSense Wireless Controller", {"vendor_id": "1356", "product_id": "3302"}, false, F.PLAYSTATION],
		["Sony Interactive Entertainment Wireless Controller", {}, false, F.PLAYSTATION],
		["Wireless Controller", {"vendor_id": "0x054c"}, false, F.PLAYSTATION],
		["Steam Deck", {"vendor_id": "10462", "product_id": "4613"}, false, F.STEAM_DECK],
		["Steam Virtual Gamepad", {"vendor_id": "28de", "product_id": "11ff"}, false, F.XBOX],
		["Steam Virtual Gamepad", {"vendor_id": "28de", "product_id": "11ff"}, true, F.STEAM_DECK],
		["Nintendo Switch Pro Controller", {"vendor_id": "1406"}, false, F.GENERIC],
		["USB Gamepad", {}, false, F.GENERIC],
	]
	var wrong := []
	for c in cases:
		var got: int = IMM.family_of(c[0], c[1], c[2])
		if got != int(c[3]):
			wrong.append("%s -> %d (want %d)" % [c[0], got, c[3]])
	_ok("pad family: Xbox, PlayStation, Steam Deck, Steam Input, Nintendo/unknown (%d cases)" % cases.size(), wrong.is_empty(), str(wrong))

	# 4) the glyph table is complete and every character it prints exists in the game font (no ✕ / ☰ tofu)
	var font: Font = load("res://assets/fonts/Pretendard-SemiBold.ttf")
	var holes := []
	var no_glyph := []
	for set_name in IMM.GLYPHS:
		for a in IMM.ACTIONS:
			if not IMM.GLYPHS[set_name].has(a):
				holes.append("%s.%s" % [set_name, a])
			var txt := IMM.glyph_text(IMM.glyph_in(set_name, a, true)) + IMM.glyph_text(IMM.glyph_in(set_name, a, false))
			for ch in txt:
				if ch != " " and not font.has_char(ch.unicode_at(0)):
					no_glyph.append("%s.%s '%s'" % [set_name, a, ch])
	_ok("all 6 tables x %d actions" % IMM.ACTIONS.size(), holes.is_empty(), str(holes))
	_ok("every prompt character is in the game font", no_glyph.is_empty(), str(no_glyph))
	_ok("PlayStation: cross confirms, circle cancels, L1/R1 tabs", IMM.glyph_text(IMM.glyph_in("PLAYSTATION", "accept")) == "×" and IMM.glyph_text(IMM.glyph_in("PLAYSTATION", "cancel")) == "○" and IMM.glyph_text(IMM.glyph_in("PLAYSTATION", "tabs")) == "L1 / R1")
	_ok("Steam Deck uses its own shoulder names (L1 / R1), Xbox LB / RB", IMM.glyph_text(IMM.glyph_in("STEAM_DECK", "tabs")) == "L1 / R1" and IMM.glyph_text(IMM.glyph_in("XBOX", "tabs")) == "LB / RB")
	_ok("DualSense back button is Create, DualShock 4 SHARE", IMM.glyph_in("PLAYSTATION", "mute", true)[0][1] == "만들기" and IMM.glyph_in("PLAYSTATION", "mute", false)[0][1] == "SHARE")

	# 5) last device decides; mode switches; the prompt redraws in place
	var prompt := InputPrompt.make("accept", "확인", 14)
	root.add_child(prompt)
	await process_frame
	var glyph_node: Control = prompt._glyph
	var glyph_id := glyph_node.get_instance_id()
	var k := InputEventKey.new()
	k.keycode = KEY_A
	k.pressed = true
	Input.parse_input_event(k)
	await process_frame
	_ok("a key press -> keyboard prompts", imm.mode == IMM.Mode.KEYBOARD_MOUSE and str(prompt._glyph.parts[0][0]) == "key", prompt.plain_text())
	_press_joy(JOY_BUTTON_A)
	await process_frame
	_ok("a pad button -> pad prompts (unknown pad: words, never guessed letters)", imm.mode == IMM.Mode.GAMEPAD and imm.glyph_set() == "GENERIC" and prompt.plain_text().begins_with(I18N_T("아래 버튼")), prompt.plain_text())
	imm.pad_family = IMM.PadFamily.PLAYSTATION
	imm.input_mode_changed.emit(imm.mode, imm.last_device)
	await process_frame
	_ok("PlayStation pad -> drawn cross", str(prompt._glyph.parts[0][0]) == "ps" and str(prompt._glyph.parts[0][1]) == "cross")
	_ok("switching devices keeps the same nodes (no rebuild, no flicker)", is_instance_valid(glyph_node) and prompt._glyph.get_instance_id() == glyph_id and prompt._glyph.get_combined_minimum_size().x > 0.0)
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(5, 0)
	mm.screen_relative = Vector2(5, 0)       # the OS fills both; `relative` is in canvas units (scaled by the window stretch)
	Input.parse_input_event(mm)
	await process_frame
	_ok("a 5 px mouse nudge does not take over from the pad", imm.mode == IMM.Mode.GAMEPAD, "mode=%s travel=%.1f" % [imm.mode_name(), imm._mouse_travel])
	mm = mm.duplicate()
	mm.relative = Vector2(20, 0)
	mm.screen_relative = Vector2(20, 0)
	Input.parse_input_event(mm)
	await process_frame
	_ok("a real mouse move does", imm.mode == IMM.Mode.KEYBOARD_MOUSE)
	_press_joy(JOY_BUTTON_A, 3)
	await process_frame
	_ok("the pad last pressed is the one tracked", imm.last_device == 3)
	imm._on_joy_connection_changed(3, false)
	await process_frame
	_ok("unplugging the only pad -> back to keyboard prompts", imm.mode == IMM.Mode.KEYBOARD_MOUSE)
	_ok("inline hint uses brackets for keys, parentheses for pads", InputPrompt.glyph_for("cancel", self) == "[Esc]")

	print("INPUT SYSTEM TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)


func I18N_T(s: String) -> String:
	return preload("res://ui/i18n.gd").t(s)

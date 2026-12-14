extends SceneTree
## v20 focus guard (platform/input_mode_manager.gd): the D-pad never leaves an open panel and never stops on a disabled button.
##   godot --headless --path . --script res://tests/focus_guard_test.gd
var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _initialize() -> void:
	_run.call_deferred()


func _pad(b: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		Input.parse_input_event(e)
		for i in 3:
			await process_frame


func _btn(parent: Node, txt: String, pos: Vector2) -> Button:
	var b := Button.new()
	b.text = txt
	b.position = pos
	b.size = Vector2(160, 40)
	parent.add_child(b)
	return b


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	var imm: Node = root.get_node("InputModeManager")
	var host := Control.new()
	host.size = Vector2(1280, 720)
	root.add_child(host)
	var behind := _btn(host, "behind", Vector2(560, 40))          # the screen behind the panel (e.g. the ⎋ button)
	var panel := Control.new()
	panel.position = Vector2(500, 200)
	panel.size = Vector2(300, 400)
	host.add_child(panel)
	var a := _btn(panel, "first", Vector2(60, 20))
	var off := _btn(panel, "disabled", Vector2(60, 90))
	off.disabled = true
	var c := _btn(panel, "third", Vector2(60, 160))
	await process_frame
	a.grab_focus()
	await process_frame

	# no scope yet: the engine moves freely (out of the panel, onto the disabled button) - this is what the guard fixes
	await _pad(JOY_BUTTON_DPAD_UP)
	_ok("without a scope the D-pad leaves the panel (the old behaviour)", root.gui_get_focus_owner() == behind)

	panel.add_to_group("focus_scope")
	a.grab_focus()
	await process_frame
	await _pad(JOY_BUTTON_DPAD_UP)
	_ok("inside a focus scope, up from the top button stays in the panel", root.gui_get_focus_owner() == a, str(root.gui_get_focus_owner()))
	await _pad(JOY_BUTTON_DPAD_DOWN)
	_ok("down skips the disabled button to the next usable one", root.gui_get_focus_owner() == c, str(root.gui_get_focus_owner().text if root.gui_get_focus_owner() is Button else "-"))
	await _pad(JOY_BUTTON_DPAD_UP)
	_ok("and back up skips it again", root.gui_get_focus_owner() == a, str(root.gui_get_focus_owner().text if root.gui_get_focus_owner() is Button else "-"))
	behind.grab_focus()                                            # a mouse click / a screen's own grab_focus()
	await process_frame
	await process_frame
	_ok("a focus change that is not D-pad navigation is never undone", root.gui_get_focus_owner() == behind)
	_ok("the guard counted its corrections", int(imm.corrections) >= 3, str(imm.corrections))
	panel.visible = false
	_ok("a hidden panel is no scope", imm.focus_scope() == null)

	print("FOCUS GUARD TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

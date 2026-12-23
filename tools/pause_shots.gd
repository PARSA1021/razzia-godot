extends SceneTree
## v42: captures of the pause that a lost controller causes, the 조작 tab in a game and Sal's resumed lesson with pad hints.
##   godot --path . --rendering-driver opengl3 --script res://tools/pause_shots.gd -- w=1280 h=800 out=/tmp/dir [sleep=1]
func _initialize() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _snap(p: String) -> void:
	await _wait(3)
	root.get_texture().get_image().save_png(p)


func _run() -> void:
	var a := {"w": "1280", "h": "800", "out": "/tmp"}
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.get_slice("=", 1)
	root.size = Vector2i(int(a["w"]), int(a["h"]))
	root.content_scale_size = Vector2i(720, 1280) if root.size.y > root.size.x else Vector2i(1280, 720)
	var S = load("res://ui/settings.gd")
	S.load_settings()
	S.reduce_motion = true
	S.dialogue_on = false
	var out: String = "%s/%s_" % [a["out"], a["w"]]
	var imm: Node = root.get_node("InputModeManager")
	var Game = load("res://ui/game_screen.gd")
	var g = Game.new()
	root.add_child(g)
	g.autosave_enabled = false
	g.begin(load("res://engine/engine.gd").create_game({"playerCount": 4, "seed": 5, "humanPlayerId": "P1", "names": ["나", "Vito", "Lola", "Mack"]}))
	while not g._awaiting_select:
		await process_frame
	await _wait(10)
	if a.has("sleep"):
		print("SLEEP now round=", g.state["round"], " ms=", Time.get_ticks_msec())
		await create_timer(2.0).timeout
		await _wait(5)
		print("WOKE round=", g.state["round"], " awaiting=", g._awaiting_select, " focus_list=", g._focus_list().size(), " ms=", Time.get_ticks_msec())
		quit()
		return
	imm.mode = imm.Mode.GAMEPAD
	imm.last_device = 0
	imm.pad_family = imm.PadFamily.PLAYSTATION
	imm._on_joy_connection_changed(0, false)
	await _wait(8)
	await _snap(out + "padlost.png")
	imm.mode = imm.Mode.GAMEPAD
	imm.input_mode_changed.emit(imm.mode, 0)
	var tabs: Node = g.modal_layer.find_child("SettingsTabs", true, false)
	(tabs.get_meta("select") as Callable).call(tabs.get_meta("tab_buttons").size() - 2)
	await _wait(5)
	await _snap(out + "pause_controls.png")
	g.queue_free()
	paused = false
	await _wait(5)
	g = Game.new()
	root.add_child(g)
	g.begin_tutorial(2)
	while g.tutorial == null or g.tutorial.mode == "":
		await process_frame
	await _wait(20)
	await _snap(out + "lesson2.png")
	quit()

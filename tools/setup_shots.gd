extends SceneTree
## v41: captures of the table setup window.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/setup_shots.gd -- w=1280 h=720 out=/tmp/s.png [n=4] [mode=RELIC] [lang=en]
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var a := {}
	for x in OS.get_cmdline_user_args():
		var kv: PackedStringArray = x.split("=")
		a[kv[0]] = kv[1]
	root.size = Vector2i(int(a.get("w", "1280")), int(a.get("h", "720")))
	root.content_scale_size = Vector2i(720, 1280) if root.size.y > root.size.x else Vector2i(1280, 720)
	var S = load("res://ui/settings.gd")
	S.load_settings()
	S.reduce_motion = true
	load("res://ui/i18n.gd").apply(str(a.get("lang", "ko")))
	var menu = load("res://ui/menu_screen.gd").new()
	root.add_child(menu)
	for i in 20:
		await process_frame
	menu.player_count = int(a.get("n", "4"))
	menu.game_mode = str(a.get("mode", "RELIC"))
	menu._show_table_setup()
	for i in 20:
		await process_frame
	var p: Rect2 = menu.get_node("TableSetupModal").panel.get_global_rect()
	var sc: ScrollContainer = menu.get_node("TableSetupModal").body_scroll
	print("SETUP panel=", p, " screen=", menu.size, " scrolls=", sc.get_v_scroll_bar().visible)
	root.get_texture().get_image().save_png(str(a.get("out", "/tmp/setup.png")))
	quit()

extends SceneTree
## v36: a picture of the title screen at any size (needs a display):
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/menu_shot.gd -- w=1920 h=1080 out=/tmp/menu.png
func _initialize(): _run.call_deferred()
func _run():
	var w := 1920; var h := 1080; var out := "/tmp/mm/menu.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("w="): w = int(a.substr(2))
		if a.begins_with("h="): h = int(a.substr(2))
		if a.begins_with("out="): out = a.substr(4)
	root.size = Vector2i(w, h)
	var S = load("res://ui/settings.gd"); S.load_settings(); S.tutorial_done = true
	var main = load("res://ui/main.tscn").instantiate() if ResourceLoader.exists("res://ui/main.tscn") else load("res://ui/main.gd").new()
	root.add_child(main)
	for i in 150: await process_frame
	await RenderingServer.frame_post_draw
	var dc := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var t0 := Time.get_ticks_usec()
	for i in 60: await process_frame
	var ms := float(Time.get_ticks_usec() - t0) / 60000.0
	print("DRAWCALLS ", dc, "  FRAME_MS ", snappedf(ms, 0.01), " (software GL, xvfb)")
	root.get_texture().get_image().save_png(out); print("SHOT ", out); quit()

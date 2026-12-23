extends SceneTree
## v42: captures of Sal's notebook, the menu entry and the 조작 settings.
##   godot --path . --rendering-driver opengl3 --script res://tools/learn_shots.gd -- w=1280 h=800 lang=ko out=/tmp/dir [only=seat,duel]
func _initialize() -> void:
	_run.call_deferred()


func _wait(n: int) -> void:
	for i in n:
		await process_frame


func _snap(p: String) -> void:
	await _wait(2)
	root.get_texture().get_image().save_png(p)


func _run() -> void:
	var a := {}
	for x in OS.get_cmdline_user_args():
		var kv: PackedStringArray = x.split("=")
		a[kv[0]] = kv[1]
	root.size = Vector2i(int(a.get("w", "1280")), int(a.get("h", "800")))
	root.content_scale_size = Vector2i(720, 1280) if root.size.y > root.size.x else Vector2i(1280, 720)
	var out := str(a.get("out", "/tmp"))
	var tag := "%d_%s_" % [root.size.x, str(a.get("lang", "ko"))]
	var S = load("res://ui/settings.gd")
	S.load_settings()
	S.reduce_motion = true
	S.language = str(a.get("lang", "ko"))
	load("res://ui/i18n.gd").apply(S.language)
	var L = load("res://ui/learning.gd")
	var menu = load("res://ui/menu_screen.gd").new()
	root.add_child(menu)
	await _wait(20)
	await _snap(out + "/" + tag + "menu.png")
	menu._toggle_help()
	await _wait(12)
	var nb = menu._help
	var right := {"seat": "THE_JUNGLE", "money": "COLIBRI", "raid": "HAVANA_BAR", "nego": "20000", "duel": "DUEL", "rivals": "Mack", "market": "lucky_coin"}
	for id in L.ids():
		if a.has("only") and not id in str(a["only"]).split(","):
			continue
		nb._open(id, true)
		await _wait(12)
		var k: float = nb._fit.k
		print("SHOT ", id, " fit=", snappedf(k, 0.01), " scroll=", nb._frame.body_scroll.get_v_scroll_bar().visible, " panel=", nb._frame.panel.get_global_rect())
		await _snap(out + "/" + tag + id + ".png")
		if id == "duel":
			nb.exercise.forced_roll = [5, 2]
		for key in ([right[id]] if right.has(id) else ["solo", "deal", "raid"]):
			for b in nb.exercise.picks:
				if b.get_meta("pick") == key:
					b.pressed.emit()
			await _wait(6)
		await _wait(6)
		await _snap(out + "/" + tag + id + "_ok.png")
	nb.close()
	await _wait(6)
	menu._show_settings()
	await _wait(10)
	var tabs = menu.find_child("SettingsTabs", true, false)
	var i: int = tabs.get_meta("tab_buttons").size() - 2
	(tabs.get_meta("select") as Callable).call(i)
	await _wait(10)
	await _snap(out + "/" + tag + "controls.png")
	quit()

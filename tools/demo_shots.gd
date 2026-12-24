extends SceneTree
## v29: captures of the demo's own screens (menu badge, table setup limits, the "demo ends here" card).
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/demo_shots.gd -- w=1280 h=800 out=/tmp/demo

const Settings = preload("res://ui/settings.gd")
const Demo = preload("res://ui/demo.gd")

var args := {}


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Demo.force(true)
	var w := int(args.get("w", 1280))
	var h := int(args.get("h", 800))
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(720, 1280) if h > w else Vector2i(1280, 720)
	Settings.load_settings()
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.tutorial_done = true
	if str(args.get("lang", "")) != "":
		Settings.language = str(args["lang"])
		TranslationServer.set_locale(Settings.language)
	var menu = load("res://ui/menu_screen.gd").new()
	root.add_child(menu)
	await _frames(30)
	_save("menu")
	menu.game_mode = "RELIC"
	menu._show_table_setup()
	await _frames(20)
	_save("setup")
	for n in menu.get_children():
		if str(n.name) == "TableSetupModal":
			n.queue_free()
	await _frames(4)
	var st := {"config": {"humanPlayerId": "P1", "relicPool": Demo.RELIC_POOL}, "relics": {"P1": []},
		"players": [{"id": "P1", "money": 160000}, {"id": "P2", "money": 210000}, {"id": "P3", "money": 90000}, {"id": "P4", "money": 120000}]}
	menu.show_demo_end(st)
	await _frames(20)
	_save("end")
	quit()


func _save(tag: String) -> void:
	var p := "%s_%s.png" % [str(args.get("out", "/tmp/demo")), tag]
	root.get_texture().get_image().save_png(p)
	print("SHOT ", p)

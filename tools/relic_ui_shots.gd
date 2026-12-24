extends SceneTree
## v27: captures of the relic dialogs ("이 유물을 살까요?" and "내 유물") with a small made-up state.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/relic_ui_shots.gd -- w=1280 h=800 out=/tmp/rui

const Settings = preload("res://ui/settings.gd")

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
	var w := int(args.get("w", 1280))
	var h := int(args.get("h", 800))
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(720, 1280) if h > w else Vector2i(1280, 720)
	Settings.load_settings()
	Settings.sfx_on = false
	Settings.music_on = false
	var bg := ColorRect.new()
	bg.color = Color("1b3a2a")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var buy = load("res://ui/board/buy_confirm_dialog.gd").new()
	root.add_child(buy)
	buy.open("lucky_coin", 11000, 20000)
	await _frames(10)
	_save("buy")
	buy.queue_free()
	await _frames(2)
	var st := {"players": [{"id": "P1"}, {"id": "P2"}, {"id": "P3"}, {"id": "P4"}], "relics": {"P1": ["lucky_coin", "protection_racket", "informant"]},
		"events": [{"type": "RELIC_TRIGGERED", "playerId": "P1", "relicId": "protection_racket", "amount": 12000, "detail": ""},
			{"type": "RELIC_TRIGGERED", "playerId": "P1", "relicId": "lucky_coin", "amount": 1, "detail": "SCORE_BOOST"}]}
	var mr = load("res://ui/board/my_relics_dialog.gd").new()
	root.add_child(mr)
	mr.open(st, "P1")
	await _frames(10)
	_save("mine")
	quit()


func _save(tag: String) -> void:
	var p := "%s_%s.png" % [str(args.get("out", "/tmp/rui")), tag]
	root.get_texture().get_image().save_png(p)
	print("SHOT ", p)

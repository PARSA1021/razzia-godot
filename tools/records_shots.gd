extends SceneTree
## v26: captures of the records screen with a sample store (rival records, goal progress, card backs).
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/records_shots.gd -- w=1280 h=800 out=/tmp/rec
## Writes <out>_stats.png and <out>_goals.png. Uses a scratch records file; never touches the player's own.

const Settings = preload("res://ui/settings.gd")
const Rec = preload("res://ui/records.gd")
const RecordsScreen = preload("res://ui/records_screen.gd")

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
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.card_back = "sapphire"
	Rec.path = "user://records_shots.json"
	var r := Rec.blank()
	r["games"] = 14
	r["wins"] = 6
	r["best_streak"] = 2
	r["totals"]["razzias"] = 7
	r["totals"]["duels"] = 12
	r["totals"]["duel_wins"] = 9
	for id in ["first_win", "duel_3", "solo_5", "games_10", "wins_5"]:
		r["achievements"][id] = 3
	r["rivals"] = {
		"Vito": {"games": 9, "beat": 6, "lost": 3, "duel_w": 3, "duel_l": 1},
		"Lola": {"games": 8, "beat": 2, "lost": 6, "duel_w": 1, "duel_l": 4},
		"Mack": {"games": 7, "beat": 4, "lost": 3, "duel_w": 0, "duel_l": 0},
		"Dutch": {"games": 5, "beat": 3, "lost": 2, "duel_w": 2, "duel_l": 0},
		"Rosie": {"games": 3, "beat": 1, "lost": 2, "duel_w": 0, "duel_l": 1},
	}
	Rec.save_records(r)
	var bg := ColorRect.new()
	bg.color = Color("0b0d0c")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var rs := RecordsScreen.new()
	root.add_child(rs)
	await _frames(20)
	rs._select_tab(0)
	await _frames(8)
	_scroll_to_end(rs)
	await _frames(8)
	_save("stats")
	rs._select_tab(1)
	await _frames(8)
	_scroll_to_end(rs)
	await _frames(8)
	_save("goals")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Rec.path))
	quit()


func _scroll_to_end(n: Node) -> void:
	for sc in n.find_children("*", "ScrollContainer", true, false):
		(sc as ScrollContainer).scroll_vertical = 100000


func _save(tag: String) -> void:
	var p := "%s_%s.png" % [str(args.get("out", "/tmp/rec")), tag]
	root.get_texture().get_image().save_png(p)
	print("SHOT ", p)

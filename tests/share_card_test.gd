extends SceneTree
## v30: the result card (ui/share_card.gd) — what it says about a finished game, and that it saves a PNG.
## Engine games played to the end by the AI; P1 is read as the player. Headless: the picture itself is checked by
## tools/share_card_shots.gd (needs a display).

const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const ShareCard = preload("res://ui/share_card.gd")

var checks := 0
var fails: Array = []


func _ok(name: String, cond: bool, extra: String = "") -> void:
	checks += 1
	print(("  ok   " if cond else "  FAIL ") + name + ("" if cond else "  " + extra))
	if not cond:
		fails.append(name)


func _initialize() -> void:
	_run()
	print("SHARE CARD TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	quit(0 if fails.is_empty() else 1)


static func play(n: int, relic: bool, seed_v: int) -> Dictionary:
	var names: Array = ["나", "Vito", "Lola", "Mack", "Dutch", "Rosie", "Sal", "Nico"].slice(0, n)
	var c := {"playerCount": n, "seed": seed_v, "humanPlayerId": null, "names": names, "aiDifficulty": "NORMAL"}
	if relic:
		c["relics"] = []
		c["ascension"] = 2
	var ctl = Ctl.new(Eng.create_game(c))
	var pending = ctl.run()
	var guard := 0
	while pending != null and guard < 4000:
		guard += 1
		pending = ctl.run()
	return ctl.state


static func names_of(state: Dictionary) -> Dictionary:
	var m := {}
	for p in state["players"]:
		m[str(p["id"])] = str(p["name"])
	return m


func _run() -> void:
	for spec in [[5, false, 11], [8, true, 4], [3, false, 2]]:
		var s := play(int(spec[0]), bool(spec[1]), int(spec[2]))
		var tag := "%dp %s" % [spec[0], "relic" if spec[1] else "classic"]
		_ok(tag + ": game finished", str(s.get("phase", "")) == "GAME_OVER", str(s.get("phase", "")))
		var d := ShareCard.data_from(s, "P1", names_of(s), 3)
		var rows: Array = d["rows"]
		_ok(tag + ": every player ranked", rows.size() == int(spec[0]))
		var me := 0
		for r in rows:
			me += 1 if bool(r["me"]) else 0
		_ok(tag + ": one row is the player", me == 1)
		_ok(tag + ": the player has no portrait (initial instead)", rows.filter(func(r): return bool(r["me"]) and str(r["face"]) == "").size() == 1)
		var desc := true
		for i in range(1, rows.size()):
			desc = desc and int(rows[i - 1]["money"]) >= int(rows[i]["money"])
		_ok(tag + ": rows richest first", desc)
		_ok(tag + ": rank is a place", int(d["rank"]) >= 1 and int(d["rank"]) <= int(spec[0]))
		_ok(tag + ": title matches the place", (str(d["title"]).contains("1")) == (int(d["rank"]) == 1) or bool(d["won"]) == (int(d["rank"]) == 1))
		_ok(tag + ": total is the player's row", rows.filter(func(r): return bool(r["me"]))[0]["money"] == d["total"])
		_ok(tag + ": at most four highlights", (d["highlights"] as Array).size() <= 4)
		_ok(tag + ": combo shows when it is a combo", (d["highlights"] as Array).any(func(h): return str(h[1]).contains("3")) or (d["highlights"] as Array).size() == 4)
		_ok(tag + ": a venue poster to stand on", ResourceLoader.exists("res://assets/art/bars/%s.jpg" % str(d["bar"])), str(d["bar"]))
		_ok(tag + ": the line names the mode", str(d["line"]).contains("유물" if spec[1] else "클래식"), str(d["line"]))
	# saving: a PNG with a dated name in the folder asked for
	var img := Image.create(ShareCard.W, ShareCard.H, false, Image.FORMAT_RGBA8)
	img.fill(Color.BLACK)
	var dir := ProjectSettings.globalize_path("user://share_test")
	var path := ShareCard.save(img, dir)
	_ok("save: file written", path != "" and FileAccess.file_exists(path), path)
	_ok("save: png named zocari_*", path.get_file().begins_with("zocari_") and path.ends_with(".png"))
	var back := Image.load_from_file(path) if path != "" else null
	_ok("save: 1200x675", back != null and back.get_size() == Vector2i(1200, 675))
	if path != "":
		DirAccess.remove_absolute(path)
	_ok("folder: somewhere real", ShareCard.folder() != "")

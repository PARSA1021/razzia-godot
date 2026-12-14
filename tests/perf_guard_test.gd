extends SceneTree
## v18 performance guards: the fixes of optimization phase 2 stay in place.
##   godot --headless --path . --script res://tests/perf_guard_test.gd
const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _initialize() -> void:
	_run.call_deferred()


## average cost (ms) of adding a container holding one label with this text, as a modal builds its rows
func _add_cost(txt: String, n: int) -> float:
	var total := 0
	for i in range(n):
		var hb := HBoxContainer.new()
		hb.add_child(W.label(txt + str(i), 14, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))
		var t := Time.get_ticks_usec()
		root.add_child(hb)
		total += Time.get_ticks_usec() - t
		hb.queue_free()
	return total / 1000.0 / n


func _run() -> void:
	await process_frame
	# 1) the project's default font can draw Korean. Before v18 it was Godot's Open Sans: every label briefly shaped its
	#    text with it while entering the tree, and each Hangul syllable sent the text server to search the system fonts
	#    (~1 ms a syllable: a 100 ms hitch when the round board opened, 40 ms when a negotiation opened).
	var fb: Font = ThemeDB.fallback_font
	_ok("default font has Hangul (no system font search)", fb.has_char("가".unicode_at(0)) and fb.has_char("잔".unicode_at(0)), fb.get_font_name())
	_add_cost("warm", 3)
	var ko := _add_cost("내 잔액 확인 ", 20)
	var en := _add_cost("my balance check ", 20)
	_ok("a Korean row costs about what an English row does", ko < maxf(en * 4.0, 0.5), "ko %.3f ms, en %.3f ms" % [ko, en])
	# 2) art and portraits import as high-quality lossy WebP (v18: PCK 25.2 -> 15.1 MB, on-screen PSNR 49 dB)
	var lossless := []
	var paths := []
	for dir in ["res://assets/art/bars", "res://assets/art/cards", "res://assets/characters", "res://assets/characters_full"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".import"):
				paths.append(dir + "/" + f)
	for p in paths:
		var cf := ConfigFile.new()
		cf.load(p)
		if int(cf.get_value("params", "compress/mode", -1)) != 1 or float(cf.get_value("params", "compress/lossy_quality", 0)) < 0.95:
			lossless.append(p.get_file())
	_ok("%d art / portrait textures are lossy WebP q0.95" % paths.size(), paths.size() >= 27 and lossless.is_empty(), str(lossless))
	# 3) frame settings
	var keep := Settings.vsync
	Settings.vsync = false
	Settings.save_settings()
	Settings.vsync = true
	Settings._loaded = false              # load_settings() reads the file once per run
	Settings.load_settings()
	_ok("VSync choice is saved and loaded", Settings.vsync == false)
	Settings.vsync = keep
	Settings.save_settings()
	var sdm = root.get_node_or_null("SteamDeckManager")
	_ok("40 fps is not offered on a 60 Hz desktop (it would judder)", sdm != null and not sdm.forty_fps_paces_evenly() and sdm.refresh_rate() == 60)
	print("PERF GUARD TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

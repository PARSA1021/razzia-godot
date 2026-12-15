extends SceneTree
## v31: the trailer's end card, animated (cards fan in, ZOCARI lands, the rules draw out, the tagline and the
## wishlist line come up, the police lights keep swinging). Filmed with Godot's movie writer:
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1920x1080 --fixed-fps 30 \
##       --write-movie /tmp/logo.avi --script res://tools/trailer/logo_anim.gd -- [secs=5.5] [hit=0.55]
## `hit` is when ZOCARI lands (the music's hit is laid on that moment in the edit).

const CA = preload("res://tools/capsule_art.gd")
const T = preload("res://ui/tokens.gd")


func _initialize() -> void:
	_run.call_deferred()


static func _ease(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


func _run() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var secs := float(args.get("secs", 5.5))
	var hit := float(args.get("hit", 0.55))
	root.size = Vector2i(1920, 1080)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var tex := {}
	for k in CA.POSTERS:
		tex[k] = T._load_tex_file(CA.POSTERS[k])
	for n in ["Vito", "Lola", "Mack", "Dutch"]:
		tex["face_" + n] = T._load_tex_file("res://assets/characters_full/%s.png" % n)
	tex["back"] = T._load_tex_file("res://assets/art/cards/card_back.jpg")
	tex["cop"] = T._load_tex_file("res://assets/art/cards/razzia.jpg")
	tex["gam"] = T._load_tex_file("res://assets/art/cards/zocker_COTTON_CLUB.jpg")
	var cap = CA.Capsule.new()
	cap.spec = CA.SPECS["trailer_end"].duplicate(true)
	cap.spec["faces"] = []
	cap.spec["dim"] = 0.7
	cap.spec["logo"] = [0.5, 0.40]
	cap.tex = tex
	cap.size = Vector2(1920, 1080)
	root.add_child(cap)
	var n := int(secs * 30.0)
	for i in n + 2:
		var t := float(i) / 30.0
		cap.dark = 1.0 - _ease((t - 0.0) / 0.45)
		cap.p_cards = _ease((t - (hit - 0.4)) / 0.5)
		cap.p_word = _ease((t - (hit - 0.12)) / 0.14)
		cap.p_rules = _ease((t - hit) / 0.45)
		cap.p_sub = _ease((t - (hit + 0.35)) / 0.5)
		cap.beam_turn = 0.10 * sin(t * 1.3)
		var a1 := _ease((t - (hit + 1.1)) / 0.6)
		var a2 := _ease((t - (hit + 1.7)) / 0.6)
		cap.extra_lines = [
			[T.t("시카고, 1927 — 받을 것인가, 버릴 것인가"), "serif", 700, 34, Color("e9dcc0"), 0.70, a1],
			[T.t("스팀 위시리스트에 추가하세요"), "ui", 800, 44, T.GOLD, 0.82, a2],
			["Wishlist on Steam", "poster", 600, 28, Color("e9dcc0"), 0.875, a2],
		]
		if t > secs - 0.5:
			cap.dark = _ease((t - (secs - 0.5)) / 0.5) * 0.0   # the edit fades; keep the last frame lit
		cap.queue_redraw()
		await process_frame
	quit()

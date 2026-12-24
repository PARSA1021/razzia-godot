extends SceneTree
## v30: Steam store art from the game's own pictures (venue posters, rival portraits, card art) and its title mark.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/capsule_art.gd -- out=/tmp/capsules
## Writes the Steamworks graphical assets at their exact sizes (Store Assets + Library Assets):
##   header_capsule 920x430 · small_capsule 462x174 · main_capsule 1232x706 · vertical_capsule 748x896
##   library_capsule 600x900 · library_hero 3840x1240 (no logo, by Steam's rules) · library_logo 1280x720 (transparent)
## Layout per size is in SPECS. Text on a capsule is the logo only (Steam forbids review quotes / sale words there).

const T = preload("res://ui/tokens.gd")

const POSTERS := {
	"COLIBRI": "res://assets/art/bars/COLIBRI.jpg", "COTTON_CLUB": "res://assets/art/bars/COTTON_CLUB.jpg",
	"HAVANA_BAR": "res://assets/art/bars/HAVANA_BAR.jpg", "JAZZ_HOUSE": "res://assets/art/bars/JAZZ_HOUSE.jpg",
	"LINCOLNS": "res://assets/art/bars/LINCOLNS.jpg", "THE_JUNGLE": "res://assets/art/bars/THE_JUNGLE.jpg",
}

## posters: venues across the back · logo: [cx, cy] as a share of the size, k = logo scale (1 = 600 px wide mark)
## faces: [name, cx, cy, r] (shares of width / height / width) · beams: police lights · dim: how dark the back is
const SPECS := {
	"main_capsule": {"w": 1232, "h": 706, "posters": ["COTTON_CLUB", "COLIBRI", "JAZZ_HOUSE", "LINCOLNS"], "logo": [0.5, 0.40], "k": 1.25,
		"faces": [["Vito", 0.16, 0.80, 0.105], ["Lola", 0.84, 0.80, 0.105], ["Mack", 0.33, 0.86, 0.075], ["Dutch", 0.67, 0.86, 0.075]], "beams": true, "dim": 0.58},
	"header_capsule": {"w": 920, "h": 430, "posters": ["COTTON_CLUB", "COLIBRI", "JAZZ_HOUSE", "LINCOLNS"], "logo": [0.5, 0.42], "k": 0.95,
		"faces": [["Vito", 0.12, 0.74, 0.105], ["Lola", 0.88, 0.74, 0.105]], "beams": true, "dim": 0.58},
	"small_capsule": {"w": 462, "h": 174, "posters": ["COTTON_CLUB", "COLIBRI", "JAZZ_HOUSE"], "logo": [0.5, 0.47], "k": 0.62, "small": true,
		"faces": [], "beams": true, "dim": 0.62},
	"vertical_capsule": {"w": 748, "h": 896, "posters": ["COTTON_CLUB", "JAZZ_HOUSE"], "logo": [0.5, 0.33], "k": 1.0,
		"faces": [["Vito", 0.27, 0.72, 0.19], ["Lola", 0.73, 0.72, 0.19], ["Mack", 0.5, 0.86, 0.13]], "beams": true, "dim": 0.55},
	"library_capsule": {"w": 600, "h": 900, "posters": ["COTTON_CLUB", "JAZZ_HOUSE"], "logo": [0.5, 0.30], "k": 0.82,
		"faces": [["Vito", 0.28, 0.66, 0.2], ["Lola", 0.72, 0.66, 0.2], ["Mack", 0.5, 0.84, 0.15]], "beams": true, "dim": 0.55},
	"library_hero": {"w": 3840, "h": 1240, "posters": ["COLIBRI", "COTTON_CLUB", "HAVANA_BAR", "JAZZ_HOUSE", "LINCOLNS", "THE_JUNGLE"], "logo": [], "k": 0.0,
		"faces": [["Vito", 0.30, 0.58, 0.055], ["Lola", 0.42, 0.62, 0.055], ["Mack", 0.58, 0.62, 0.055], ["Dutch", 0.70, 0.58, 0.055]], "beams": true, "dim": 0.40},
	# v30 trailer cards (tools/make_trailer.sh): the opening still and the end card (its wishlist line is laid on later)
	"trailer_title": {"w": 1920, "h": 1080, "posters": ["COTTON_CLUB", "COLIBRI", "HAVANA_BAR", "JAZZ_HOUSE", "LINCOLNS"], "logo": [0.5, 0.40], "k": 1.9,
		"faces": [["Vito", 0.13, 0.80, 0.085], ["Lola", 0.87, 0.80, 0.085], ["Mack", 0.29, 0.87, 0.06], ["Dutch", 0.71, 0.87, 0.06]], "beams": true, "dim": 0.58},
	"trailer_end": {"w": 1920, "h": 1080, "posters": ["COTTON_CLUB", "COLIBRI", "HAVANA_BAR", "JAZZ_HOUSE", "LINCOLNS"], "logo": [0.5, 0.36], "k": 1.6,
		"faces": [["Vito", 0.12, 0.78, 0.075], ["Lola", 0.88, 0.78, 0.075]], "beams": true, "dim": 0.66},
	"library_logo": {"w": 1280, "h": 720, "posters": [], "logo": [0.5, 0.5], "k": 1.75, "faces": [], "beams": false, "dim": 0.0, "transparent": true},
}


class Capsule extends Control:
	const TK = preload("res://ui/tokens.gd")
	var spec: Dictionary = {}
	var tex: Dictionary = {}
	# v31 animation (tools/trailer/logo_anim.gd); the still capsules leave these at their end values
	var p_cards := 1.0        # the three cards fanning in
	var p_word := 1.0         # ZOCARI landing (scale 1.5 -> 1, alpha)
	var p_rules := 1.0        # the gold rules drawing outwards
	var p_sub := 1.0          # TAKE IT OR LEAVE IT
	var beam_turn := 0.0      # police lights swinging (radians)
	var dark := 0.0           # a black veil over everything (fade in / out)
	var extra_lines: Array = []   # [[text, font kind, weight, px, colour, y share, alpha]]

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var posters: Array = spec.get("posters", [])
		if not posters.is_empty():
			draw_rect(Rect2(0, 0, w, h), Color("0b0907"))
			var pw := w / float(posters.size())
			for i in posters.size():
				var t: Texture2D = tex.get(str(posters[i]))
				if t != null:
					TK.draw_cover(self, t, Rect2(i * pw, 0, pw + 1.0, h), 0.42)
			draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.02, 0.01, float(spec.get("dim", 0.5))))
			# a dark band where the logo sits, and the floor darker (the medallions sit on it)
			_vgrad(0.0, h * 0.18, Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0))
			_vgrad(h * 0.6, h, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.75))
			var lc: Array = spec.get("logo", [])
			if not lc.is_empty():
				var cy: float = h * float(lc[1])
				var band := h * 0.30
				_vgrad(cy - band, cy, Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.55))
				_vgrad(cy, cy + band, Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0))
		if bool(spec.get("beams", false)):
			var src_l := Vector2(-w * 0.02, -h * 0.05)
			var src_r := Vector2(w * 1.02, -h * 0.05)
			_beam(src_l, src_l + (Vector2(w * 0.46, h * 1.05) - src_l).rotated(beam_turn), Color(0.95, 0.18, 0.16), w, h)
			_beam(src_r, src_r + (Vector2(w * 0.54, h * 1.05) - src_r).rotated(-beam_turn), Color(0.2, 0.45, 1.0), w, h)
		for f in spec.get("faces", []):
			_face(str(f[0]), Vector2(w * float(f[1]), h * float(f[2])), w * float(f[3]))
		var lc2: Array = spec.get("logo", [])
		if not lc2.is_empty():
			_logo(Vector2(w * float(lc2[0]), h * float(lc2[1])), float(spec.get("k", 1.0)), bool(spec.get("small", false)))
		for ln in extra_lines:
			var f := TK.font(str(ln[1]), int(ln[2]))
			var px := int(ln[3])
			var tw := f.get_string_size(str(ln[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var c: Color = ln[4]
			draw_string(f, Vector2((w - tw) * 0.5 + 2, h * float(ln[5]) + 3), str(ln[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.8 * float(ln[6])))
			draw_string(f, Vector2((w - tw) * 0.5, h * float(ln[5])), str(ln[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(c, c.a * float(ln[6])))
		if not posters.is_empty():
			draw_rect(Rect2(1, 1, w - 2, h - 2), Color(TK.GOLD, 0.55), false, maxf(2.0, w / 400.0))
		if dark > 0.0:
			draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, dark))

	func _vgrad(y0: float, y1: float, c0: Color, c1: Color) -> void:
		var w := size.x
		draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)]), PackedColorArray([c0, c0, c1, c1]))

	## a police light: a soft cone from a top corner, brightest at its source
	func _beam(src: Vector2, aim: Vector2, col: Color, w: float, h: float) -> void:
		var dir := (aim - src).normalized()
		var n := Vector2(-dir.y, dir.x)
		var length := (aim - src).length()
		var spread := length * 0.34
		var tip := aim + dir * length * 0.1
		for layer in 3:
			var k := 1.0 - float(layer) * 0.3
			var a := 0.16 + 0.06 * float(layer)
			var p := PackedVector2Array([src, tip + n * spread * k, tip - n * spread * k])
			draw_polygon(p, PackedColorArray([Color(col, a), Color(col, 0.0), Color(col, 0.0)]))
		draw_circle(src, maxf(w, h) * 0.05, Color(col, 0.35))

	func _face(name: String, c: Vector2, r: float) -> void:
		var t: Texture2D = tex.get("face_" + name)
		draw_circle(c + Vector2(r * 0.05, r * 0.08), r * 1.06, Color(0, 0, 0, 0.6))
		if t != null:
			draw_texture_rect(t, Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false)
		draw_arc(c, r, 0.0, TAU, 96, TK.GOLD, maxf(2.0, r * 0.05), true)
		draw_arc(c, r * 1.07, 0.0, TAU, 96, Color(TK.GOLD, 0.45), maxf(1.0, r * 0.015), true)

	func _spaced_w(f: Font, txt: String, px: int, track: float) -> float:
		var s := 0.0
		for ch in txt:
			s += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + track
		return s - track

	func _spaced(f: Font, txt: String, px: int, track: float, cx: float, base: float, col: Color) -> void:
		var x := cx - _spaced_w(f, txt, px, track) * 0.5
		for ch in txt:
			draw_string(f, Vector2(x, base), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
			x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + track

	func _card(c: Vector2, rot: float, cw: float, t: Texture2D, edge: Color, line: float) -> void:
		draw_set_transform(c, deg_to_rad(rot), Vector2.ONE)
		var r := Rect2(-cw * 0.5, -cw * 0.7, cw, cw * 1.4)
		draw_rect(Rect2(r.position + Vector2(cw * 0.06, cw * 0.09), r.size), Color(0, 0, 0, 0.6))
		draw_rect(r, Color("120d08"))
		if t != null:
			TK.draw_cover(self, t, r.grow(-line), 0.35, Color(0.92, 0.85, 0.72))
		draw_rect(r, edge, false, line)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## the title mark of the menu (ui/menu_screen.gd TitleMark), drawn at any size around its centre
	func _logo(c: Vector2, k: float, small: bool) -> void:
		var px := int(110.0 * k)
		var f := TK.font("poster", 800)
		var word_w := _spaced_w(f, "ZOCARI", px, px * 0.16)
		var half := word_w * 0.5 + 40.0 * k
		var cards_y := c.y - px * 0.95
		if not small and p_cards > 0.0:
			var cw := 58.0 * k
			var e := 1.0 - pow(1.0 - clampf(p_cards, 0.0, 1.0), 3.0)
			var rise := (1.0 - e) * cw * 2.2
			_card(Vector2(c.x - cw * 0.78 * e, cards_y + cw * 0.12 + rise), -16.0 * e, cw * 0.94, tex.get("cop"), Color("c0503f"), maxf(1.5, 2.5 * k))
			_card(Vector2(c.x + cw * 0.78 * e, cards_y + cw * 0.12 + rise), 16.0 * e, cw * 0.94, tex.get("gam"), TK.BRASS, maxf(1.5, 2.5 * k))
			_card(Vector2(c.x, cards_y + rise), 0.0, cw, tex.get("back"), TK.GOLD, maxf(1.5, 2.5 * k))
		var ly := c.y - px * 0.56
		var pr := clampf(p_rules, 0.0, 1.0)
		if pr > 0.0:
			var reach := 70.0 * k + (half - 70.0 * k) * pr
			draw_line(Vector2(c.x - reach, ly), Vector2(c.x - 70.0 * k, ly), Color(TK.GOLD, 0.8), maxf(1.0, 2.0 * k), true)
			draw_line(Vector2(c.x + 70.0 * k, ly), Vector2(c.x + reach, ly), Color(TK.GOLD, 0.8), maxf(1.0, 2.0 * k), true)
		var base := c.y + px * 0.32
		var pw := clampf(p_word, 0.0, 1.0)
		if pw > 0.0:
			var zs := 1.0 + 0.5 * pow(1.0 - pw, 2.0)
			draw_set_transform(Vector2(c.x, base - px * 0.35) * (1.0 - zs), 0.0, Vector2(zs, zs))
			_spaced(f, "ZOCARI", px, px * 0.16, c.x + px * 0.03, base + px * 0.05, Color(0, 0, 0, 0.85 * pw))
			_spaced(f, "ZOCARI", px, px * 0.16, c.x, base, Color(Color("f3e8cf"), pw))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var ly2 := base + px * 0.2
		if pr > 0.0:
			var reach2 := half * pr
			draw_line(Vector2(c.x - reach2, ly2), Vector2(c.x + reach2, ly2), Color(TK.GOLD, 0.8), maxf(1.0, 2.0 * k), true)
			var d := 8.0 * k * pr
			for xx in [c.x - reach2, c.x + reach2]:
				draw_colored_polygon(PackedVector2Array([Vector2(xx, ly2 - d), Vector2(xx + d, ly2), Vector2(xx, ly2 + d), Vector2(xx - d, ly2)]), TK.GOLD)
		if p_sub > 0.0:
			var tf := TK.font("poster", 600)
			var sub_px := int(maxf(13.0, 27.0 * k))
			var track := sub_px * (0.2 + 0.25 * (1.0 - clampf(p_sub, 0.0, 1.0)))
			_spaced(tf, "TAKE  IT  OR  LEAVE  IT", sub_px, track, c.x, ly2 + sub_px * 1.55, Color(TK.GOLD, 0.98 * clampf(p_sub, 0.0, 1.0)))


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
	var out := str(args.get("out", "/tmp/capsules"))
	DirAccess.make_dir_recursive_absolute(out)
	var tex := {}
	for k in POSTERS:
		tex[k] = T._load_tex_file(POSTERS[k])
	for n in ["Vito", "Lola", "Mack", "Dutch"]:
		tex["face_" + n] = T._load_tex_file("res://assets/characters_full/%s.png" % n)
	tex["back"] = T._load_tex_file("res://assets/art/cards/card_back.jpg")
	tex["cop"] = T._load_tex_file("res://assets/art/cards/razzia.jpg")
	tex["gam"] = T._load_tex_file("res://assets/art/cards/zocker_COTTON_CLUB.jpg")
	var only := str(args.get("only", ""))
	for name in SPECS:
		if only != "" and not (name in only.split(",")):
			continue
		var sp: Dictionary = SPECS[name]
		var vp := SubViewport.new()
		vp.size = Vector2i(int(sp["w"]), int(sp["h"]))
		vp.transparent_bg = bool(sp.get("transparent", false))
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		vp.msaa_2d = Viewport.MSAA_4X
		root.add_child(vp)
		var cap := Capsule.new()
		cap.spec = sp
		cap.tex = tex
		cap.size = Vector2(vp.size)
		vp.add_child(cap)
		await _frames(6)
		var img := vp.get_texture().get_image()
		var p := "%s/%s.png" % [out, name]
		img.save_png(p)
		print("CAPSULE ", p, " ", img.get_size())
		vp.queue_free()
		await _frames(2)
	quit()

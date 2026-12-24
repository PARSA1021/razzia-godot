extends Control
## v37: the title screen's scene — a 1927 speakeasy jazz club, the table at the front (docs/MAIN_MENU_V37.md).
##
## Depth, back to front (one light source: the brass pendant over the table; every shadow falls away from it):
##   back:   coffered ceiling, walnut wall with Art Deco fluting and sconces, the bar (back-bar bottles, mirror, stools)
##           on the left, the bandstand on the right (sunburst arch, a trio in silhouette under a spot)
##   middle: burgundy velvet booths with candle lamps and patrons in silhouette, a warm haze between them and us
##   front:  the four rivals at the far side of the table in brass portrait windows, each with their cards and chips,
##           the table itself (floor shadow, walnut apron, leather rail, brass inlay, emerald felt, printed line),
##           on the felt real game cards (CardView — the in-game faces, never invented ones), chips, two casino dice
##   live:   the pendant lamp and its light, smoke, a police light now and then, my seat, speech bubbles, grain
## The static layers are drawn once per size (no per-frame script cost); only the small live layer animates.
## The menu talks to it: say(who, line), seat(on). Portrait screens: the table runs across the bottom.
##
## Seated illustrations: if res://assets/characters_seated/<Name>.png exists (docs/ART_BRIEF_SEATED.md) the rival is
## drawn as that figure behind the table, with the cards in their hands laid in from the real card back at the
## corners given in <Name>.json. Until then: the portrait window, with their cards held in front of it.

const T = preload("res://ui/tokens.gd")
const Settings = preload("res://ui/settings.gd")
const Die = preload("res://ui/dice/casino_die.gd")
const CardView = preload("res://ui/card_view.gd")

const RIVALS := ["Vito", "Lola", "Mack", "Dutch"]
const POSTERS := ["JAZZ_HOUSE", "COTTON_CLUB"]
## how each rival holds the game, in their manner (docs/VOICE_GUIDE.md): cards held up or laid down, chips tall or neat
const MANNER := {
	"Vito": {"cards": "down", "chips": 7, "chip": 3},     # the Don: his cards lie face down, he does not need to look
	"Lola": {"cards": "peek", "chips": 4, "chip": 1},     # the fox: three cards raised to her chin, peeking
	"Mack": {"cards": "squared", "chips": 5, "chip": 2},  # the bookkeeper: a squared pile, chips in a neat column
	"Dutch": {"cards": "fan", "chips": 3, "chip": 0},     # the professor: a tight fan of two, held close
}
const SEATED_DIR := "res://assets/characters_seated/"
## v37.1: the painted club (the four rivals seated at the table with their cards — the user's illustration). When the
## file is there the scene is that picture; the procedural room stays as the fallback. Points are in its pixels.
const CLUB_ART := "res://assets/art/menu/club_table.jpg"
const CLUB := {
	"size": Vector2(1720, 1530),
	"heads": [Vector2(404, 628), Vector2(753, 634), Vector2(1165, 634), Vector2(1524, 655)],  # top of each head
	"cigar": Vector2(579, 895),
	"lamp": Vector2(1080, 407),
	"table_c": Vector2(900, 1214), "table_rx": 745.0, "table_ry": 185.0,
	"focus_x": 964.0,          # centre of the four, for narrow (portrait) screens
}
var illustrated := false

var portrait := false:
	set(v):
		portrait = v
		if painter:
			queue_redraw()
		else:
			_relayout()

var _tex := {}
var _seated := {}            # name -> {"tex": Texture2D, "cards": Array of 4-point quads (shares of the image)}
var _nap: Array = []
var _cards: Array = []       # CardView children on the felt
## The static picture is painted once per size into a texture (a second instance of this script in painter mode,
## inside a SubViewport that updates once), so each frame costs one textured quad instead of ~500 primitives.
var painter := false
var card_info: Array = []    # painter mode: [centre, rotation, size] of the real cards, for their shadows
var _vp: SubViewport
var _painter: Control
var _dice: Array = []
var _live: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in RIVALS:
		_tex["face_" + n] = T._load_tex_file("res://assets/characters_full/%s.png" % n)
		var sp: String = SEATED_DIR + str(n) + ".png"
		if ResourceLoader.exists(sp):
			var quads: Array = []
			var jp: String = SEATED_DIR + str(n) + ".json"
			if FileAccess.file_exists(jp):
				var j = JSON.parse_string(FileAccess.get_file_as_string(jp))
				if j is Dictionary and j.get("cards", null) is Array:
					quads = j["cards"]
			_seated[n] = {"tex": load(sp), "cards": quads}
	for p in POSTERS:
		_tex[p] = T._load_tex_file("res://assets/art/bars/%s.jpg" % p)
	_tex["back"] = T._load_tex_file("res://assets/art/cards/card_back.jpg")
	if ResourceLoader.exists(CLUB_ART) or FileAccess.file_exists(CLUB_ART):
		_tex["club"] = T._load_tex_file(CLUB_ART)
	illustrated = _tex.get("club") != null
	var r := RandomNumberGenerator.new()
	r.seed = 1927
	for i in 260:
		_nap.append(Vector3(r.randf_range(-1, 1), r.randf_range(-1, 1), r.randf()))
	if painter:
		return
	_vp = SubViewport.new()
	_vp.name = "StaticVP"
	_vp.disable_3d = true
	_vp.transparent_bg = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_painter = (get_script() as GDScript).new()
	_painter.painter = true
	_painter.name = "Painter"
	_vp.add_child(_painter)
	add_child(_vp)
	# real game cards on the felt (the in-game card faces)
	for cd in [{"id": "menu_z", "type": "ZOCKER", "barId": "COTTON_CLUB", "dieSymbol": 5},
			{"id": "menu_r", "type": "RAZZIA", "barId": "JAZZ_HOUSE", "dieSymbol": 2}]:
		var cv := CardView.new()
		cv.name = "MenuCard_" + str(cd["id"])
		cv.card = cd
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(cv)
		_cards.append(cv)
	for face in [6, 3]:
		var d = Die.new()
		d.name = "MenuDie%d" % face
		add_child(d)
		d.land(face)
		_dice.append(d)
	_live = LiveLayer.new()
	_live.name = "Live"
	_live.room = self
	_live.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_live)
	resized.connect(_relayout)
	_relayout()


func on_quality_changed(p: String) -> void:
	if _live != null:
		_live.on_quality_changed(p)


func say(who: String, text: String) -> void:
	if _live != null:
		_live.say(who, text)


func seat(on: bool) -> void:
	if _live != null:
		_live.seat(on)


## ------------------------------------------------------------------ geometry (shared with the live layer)

## Where the painting sits: covers the right of a landscape screen (the menu column on the left), the bottom of a
## portrait one; anchored to the bottom so the table is never cut.
func art_rect() -> Rect2:
	var w := size.x
	var h := size.y
	var src: Vector2 = CLUB["size"]
	var sc: float
	var pos: Vector2
	if portrait:
		sc = maxf(w / (src.x * 0.86), h * 0.42 / src.y)
		pos = Vector2(w * 0.5 - float(CLUB["focus_x"]) * sc, h - src.y * sc + h * 0.05)  # heads below the menu; the near rail runs off the bottom
	else:
		# full height where the screen is wide enough; on narrow ones (4:3) smaller, so Vito stays clear of the menu
		sc = maxf(minf(h / src.y, w * 0.63 / (src.x - 250.0)), w * 0.6 / src.x)
		pos = Vector2(w - src.x * sc, h - src.y * sc)
	return Rect2(pos, src * sc)


func art_point(p: Vector2) -> Vector2:
	var r := art_rect()
	return r.position + p * (r.size.x / float((CLUB["size"] as Vector2).x))


func smoke_origin() -> Vector2:
	if illustrated:
		return art_point(CLUB["cigar"])
	return (seats()[0] as Vector2) + Vector2(face_r() * 0.6, -face_r() * 0.3)


func table() -> Dictionary:
	var w := size.x
	var h := size.y
	if illustrated:
		var k := art_rect().size.x / float((CLUB["size"] as Vector2).x)
		return {"c": art_point(CLUB["table_c"]), "rx": float(CLUB["table_rx"]) * k, "ry": float(CLUB["table_ry"]) * k, "lamp": art_point(CLUB["lamp"])}
	if portrait:
		return {"c": Vector2(w * 0.5, h * 0.91), "rx": w * 0.46, "ry": h * 0.055, "lamp": Vector2(w * 0.5, -h * 0.02)}
	return {"c": Vector2(w * 0.72, h * 0.80), "rx": w * 0.26, "ry": h * 0.13, "lamp": Vector2(w * 0.745, h * 0.25)}


func seats() -> Array:
	if illustrated:                                      # so that the bubble (seat - 1.25 face_r) lands on each head
		var out2: Array = []
		for hp in CLUB["heads"]:
			out2.append(art_point(hp) + Vector2(0, face_r() * 1.25))
		return out2
	var tb := table()
	var c: Vector2 = tb["c"]
	var rx: float = tb["rx"]
	var ry: float = tb["ry"]
	var out: Array = []
	var xs := [-0.78, -0.27, 0.27, 0.78]
	for i in 4:
		var x: float = xs[i]
		var y: float = c.y - ry * sqrt(maxf(0.0, 1.0 - x * x)) - ry * (0.62 if not portrait else 0.95)
		out.append(Vector2(c.x + x * rx * 0.86, y - absf(x) * ry * 0.12))
	return out


func face_r() -> float:
	return minf(size.y * (0.072 if not portrait else 0.04), size.x * (0.048 if not portrait else 0.085))


## Where a shadow falls for something standing on the felt at `p`: away from the point under the lamp.
func shadow_dir(p: Vector2) -> Vector2:
	var tb := table()
	var under := Vector2((tb["lamp"] as Vector2).x, (tb["c"] as Vector2).y - float(tb["ry"]) * 0.15)
	var d := p - under
	return d.normalized() if d.length() > 1.0 else Vector2(0, 1)


func _relayout() -> void:
	if not is_inside_tree() or size.x < 10.0:
		return
	var tb := table()
	var c: Vector2 = tb["c"]
	var rx: float = tb["rx"]
	var ry: float = tb["ry"]
	var ds := minf(size.x, size.y) * 0.062
	for i in _dice.size():
		var d: Control = _dice[i]
		d.visible = not portrait and not illustrated
		d.size = Vector2(ds, ds)
		d.position = c + Vector2(rx * (0.20 + 0.17 * float(i)), ry * (0.12 + 0.12 * float(i))) - d.size / 2.0
	var cw := rx * (0.13 if not portrait else 0.11)
	for i in _cards.size():
		var cv: Control = _cards[i]
		cv.visible = not illustrated
		cv.size = Vector2(cw, cw * 1.4)
		cv.pivot_offset = cv.size / 2.0
		cv.rotation = deg_to_rad(-11.0 + 19.0 * float(i))
		cv.scale = Vector2(1.0, 0.8)                     # lying on the felt, seen from above at an angle
		cv.position = c + Vector2(-rx * (0.36 - 0.15 * float(i)), ry * (0.08 - 0.1 * float(i))) - cv.size / 2.0
	if _vp != null:
		var vs := Vector2i(maxi(1, int(size.x)), maxi(1, int(size.y)))
		_vp.size = vs
		_painter.size = Vector2(vs)
		var info: Array = []
		for cvn in _cards:
			var cv: Control = cvn
			info.append([cv.position + cv.size / 2.0, cv.rotation, cv.size])
		_painter.card_info = info if not illustrated else []
		_painter.portrait = portrait
		_painter.queue_redraw()
		_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()
	if _live != null:
		_live.queue_redraw()


## ------------------------------------------------------------------ the static picture

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 60.0 or h < 60.0:
		return
	if not painter:
		if _vp != null:
			draw_texture(_vp.get_texture(), Vector2.ZERO)
		return
	if illustrated:
		_draw_club(w, h)
		return
	_draw_room(w, h)
	_draw_rivals()
	_draw_table()


func _draw_club(w: float, h: float) -> void:
	draw_rect(Rect2(0, 0, w, h), Color("0d0906"))
	var r := art_rect()
	draw_texture_rect(_tex["club"], r, false)
	var bg := Color("0d0906")
	var clear := Color(bg, 0.0)
	if not portrait:
		# the picture's left edge melts into the dark of the menu column
		var e0 := r.position.x
		var fw := maxf(w * 0.10, 120.0)
		draw_rect(Rect2(0, 0, maxf(0.0, e0), h), bg)
		draw_polygon(PackedVector2Array([Vector2(e0, 0), Vector2(e0 + fw, 0), Vector2(e0 + fw, h), Vector2(e0, h)]),
			PackedColorArray([bg, clear, clear, bg]))
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.47, 0), Vector2(w * 0.47, h), Vector2(0, h)]),
			PackedColorArray([Color(0.02, 0.015, 0.01, 0.75), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0.02, 0.015, 0.01, 0.75)]))
		if r.position.y > 0.5:                           # a gap above (narrow screens): the ceiling melts into it
			draw_rect(Rect2(0, 0, w, r.position.y), bg)
			var t0 := r.position.y
			draw_polygon(PackedVector2Array([Vector2(0, t0), Vector2(w, t0), Vector2(w, t0 + h * 0.1), Vector2(0, t0 + h * 0.1)]),
				PackedColorArray([bg, bg, clear, clear]))
	else:
		# the room behind the menu sinks into the dark; the four at the table stay clear
		var e1 := r.position.y
		var heads := art_point(Vector2(0, (CLUB["heads"][0] as Vector2).y)).y
		draw_rect(Rect2(0, 0, w, maxf(0.0, e1)), bg)
		draw_polygon(PackedVector2Array([Vector2(0, e1), Vector2(w, e1), Vector2(w, heads - h * 0.03), Vector2(0, heads - h * 0.03)]),
			PackedColorArray([bg, bg, Color(bg, 0.0), Color(bg, 0.0)]))
		var dk := heads - h * 0.005
		draw_polygon(PackedVector2Array([Vector2(0, e1), Vector2(w, e1), Vector2(w, dk), Vector2(0, dk)]),
			PackedColorArray([Color(bg, 0.85), Color(bg, 0.85), Color(bg, 0.35), Color(bg, 0.35)]))


func _poly(pts: Array, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array(pts), col)


func _vgrad(r: Rect2, top: Color, bottom: Color) -> void:
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))


func _draw_room(w: float, h: float) -> void:
	var wall_bottom := h * (0.60 if not portrait else 0.80)
	# ceiling and wall
	draw_rect(Rect2(0, 0, w, h), T.WALNUT_DEEP)
	_vgrad(Rect2(0, 0, w, h * 0.07), Color("0a0705"), Color("140e09"))
	for i in 9:                                          # coffered ceiling beams, a brass edge catching the light
		var x := w * (0.38 + 0.08 * float(i))
		draw_line(Vector2(x, 0), Vector2(x + w * 0.01, h * 0.07), Color(T.BRASS, 0.08), 2.0)
	draw_line(Vector2(0, h * 0.07), Vector2(w, h * 0.07), Color(T.BRASS, 0.22), 2.0)
	_vgrad(Rect2(0, h * 0.07, w, wall_bottom - h * 0.07), Color("1b130c"), Color("120c07"))
	# Art Deco fluting on the walnut wall
	for i in 44:
		var x2 := w * float(i) / 44.0
		draw_line(Vector2(x2, h * 0.09), Vector2(x2, wall_bottom - h * 0.02), Color(0, 0, 0, 0.18), 2.0)
		draw_line(Vector2(x2 + 2.0, h * 0.09), Vector2(x2 + 2.0, wall_bottom - h * 0.02), Color(T.BRASS, 0.025), 1.0)
	draw_line(Vector2(0, h * 0.09), Vector2(w, h * 0.09), Color(T.BRASS, 0.15), 1.5)
	# the bar (left, mostly behind the menu column: its warm glow and the bottles' rim light show through)
	if not portrait:
		var bx0 := w * 0.30
		var bx1 := w * 0.535
		var back := Rect2(bx0, h * 0.16, bx1 - bx0, h * 0.28)
		draw_rect(back, Color("1f140a"))
		for k in 10:                                     # mirror glow behind the bottles
			draw_rect(back.grow(-float(k) * 6.0), Color(0.95, 0.62, 0.28, 0.018))
		for shelf in 3:
			var sy := back.position.y + back.size.y * (0.33 + 0.31 * float(shelf))
			draw_line(Vector2(bx0, sy), Vector2(bx1, sy), Color(T.BRASS, 0.35), 2.0)
			var n_b := 13
			for b in n_b:
				var bxx := bx0 + (bx1 - bx0) * (0.04 + 0.92 * float(b) / float(n_b - 1))
				var bh := h * (0.045 + 0.02 * float((b * 7 + shelf * 3) % 4) / 3.0)
				var bw := h * 0.012
				var tint: Color = [Color("2b4a2a"), Color("4a2a16"), Color("3a1a1c"), Color("2a2a3a")][(b + shelf) % 4]
				_poly([Vector2(bxx - bw, sy), Vector2(bxx + bw, sy), Vector2(bxx + bw, sy - bh * 0.6), Vector2(bxx + bw * 0.35, sy - bh * 0.75), Vector2(bxx + bw * 0.35, sy - bh), Vector2(bxx - bw * 0.35, sy - bh), Vector2(bxx - bw * 0.35, sy - bh * 0.75), Vector2(bxx - bw, sy - bh * 0.6)], tint)
				draw_line(Vector2(bxx + bw * 0.6, sy - bh * 0.55), Vector2(bxx + bw * 0.6, sy - 3.0), Color(1.0, 0.78, 0.45, 0.35), 1.5)
		# counter: walnut front, brass foot rail, the top catching light
		var ct := h * 0.47
		_vgrad(Rect2(bx0 - w * 0.02, ct, bx1 - bx0 + w * 0.04, h * 0.1), Color("2a1a0e"), Color("140c06"))
		draw_line(Vector2(bx0 - w * 0.02, ct), Vector2(bx1 + w * 0.02, ct), Color(T.GOLD, 0.35), 2.5)
		draw_line(Vector2(bx0 - w * 0.01, ct + h * 0.085), Vector2(bx1 + w * 0.01, ct + h * 0.085), Color(T.BRASS, 0.4), 2.0)
		for s in 3:                                      # stools in silhouette
			var sx := bx0 + (bx1 - bx0) * (0.2 + 0.3 * float(s))
			draw_set_transform(Vector2(sx, ct + h * 0.035), 0.0, Vector2(1.0, 0.35))
			draw_circle(Vector2.ZERO, h * 0.022, Color("0d0805"))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_line(Vector2(sx, ct + h * 0.04), Vector2(sx, ct + h * 0.1), Color("0d0805"), 4.0)
	# the bandstand (right): a sunburst arch, a spot, a trio in silhouette — bass, sax, piano
	var st_x0 := w * (0.83 if not portrait else 0.62)
	var st_y := h * (0.50 if not portrait else 0.74)
	var arch := Rect2(st_x0, h * 0.12, w - st_x0, st_y - h * 0.12)
	draw_rect(arch, Color("150d08"))
	var sun := Vector2(arch.get_center().x, st_y)
	for k in 15:
		var a := PI + PI * (float(k) + 0.5) / 15.0
		draw_line(sun, sun + Vector2(cos(a), sin(a)) * arch.size.y * 1.1, Color(T.BRASS, 0.10 if k % 2 == 0 else 0.05), 3.0)
	for k in 8:                                          # the spot from above
		var sp := float(k) / 7.0
		var spread := lerpf(arch.size.x * 0.05, arch.size.x * 0.42, sp)
		draw_polygon(PackedVector2Array([Vector2(sun.x - arch.size.x * 0.04, arch.position.y), Vector2(sun.x + arch.size.x * 0.04, arch.position.y), Vector2(sun.x + spread, st_y), Vector2(sun.x - spread, st_y)]),
			PackedColorArray([Color(1, 0.8, 0.5, 0.02), Color(1, 0.8, 0.5, 0.02), Color(1, 0.75, 0.45, 0.0), Color(1, 0.75, 0.45, 0.0)]))
	var u := minf(arch.size.y / 10.0, arch.size.x / 5.0)
	var sil := Color("060403")
	var halo := Color(1.0, 0.7, 0.35, 0.12)
	if portrait:                                         # on a phone the title sits here: the arch alone
		_vgrad(Rect2(arch.position.x, st_y, arch.size.x, h * 0.03), Color("2a1a0e"), Color("120a05"))
		_draw_room_floor(w, h, wall_bottom)
		return
	# double bass and its player
	var pb := Vector2(arch.position.x + arch.size.x * 0.28, st_y)
	for pass_i in 2:
		var col := halo if pass_i == 0 else sil
		var g := 2.0 if pass_i == 0 else 0.0
		draw_circle(pb + Vector2(0, -u * 2.2), u * 1.15 + g, col)
		draw_circle(pb + Vector2(0, -u * 3.6), u * 0.85 + g, col)
		draw_line(pb + Vector2(0, -u * 3.4), pb + Vector2(0, -u * 7.0), col, 3.0 + g)
		draw_circle(pb + Vector2(u * 0.9, -u * 6.6), u * 0.5 + g, col)
		_poly([pb + Vector2(u * 0.4, 0), pb + Vector2(u * 1.4, 0), pb + Vector2(u * 1.5, -u * 5.8), pb + Vector2(u * 0.4, -u * 5.8)], col)
	# saxophonist (centre, leaning back)
	var ps := Vector2(sun.x + arch.size.x * 0.02, st_y)
	for pass_i in 2:
		var col2 := halo if pass_i == 0 else sil
		var g2 := 2.0 if pass_i == 0 else 0.0
		_poly([ps + Vector2(-u * 0.6, 0), ps + Vector2(u * 0.6, 0), ps + Vector2(u * 0.7, -u * 5.6), ps + Vector2(-u * 0.5, -u * 5.8)], col2)
		draw_circle(ps + Vector2(u * 0.1, -u * 6.5), u * 0.55 + g2, col2)
		draw_line(ps + Vector2(u * 0.3, -u * 6.2), ps + Vector2(u * 1.3, -u * 3.4), col2, 4.0 + g2)
		draw_arc(ps + Vector2(u * 1.25, -u * 2.9), u * 0.55 + g2, 0.0, PI, 12, col2, 4.0 + g2)
	# grand piano (right)
	var pp := Vector2(arch.position.x + arch.size.x * 0.82, st_y)
	_poly([pp + Vector2(-u * 2.2, -u * 2.4), pp + Vector2(u * 1.4, -u * 2.4), pp + Vector2(u * 1.8, -u * 2.0), pp + Vector2(u * 1.0, -u * 1.7), pp + Vector2(-u * 2.2, -u * 1.7)], sil)
	_poly([pp + Vector2(-u * 2.0, -u * 2.4), pp + Vector2(u * 0.6, -u * 4.6), pp + Vector2(u * 0.9, -u * 4.4), pp + Vector2(-u * 1.6, -u * 2.4)], sil)
	draw_line(pp + Vector2(-u * 1.9, -u * 1.7), pp + Vector2(-u * 1.9, 0), sil, 3.0)
	draw_line(pp + Vector2(u * 1.2, -u * 1.7), pp + Vector2(u * 1.2, 0), sil, 3.0)
	_vgrad(Rect2(arch.position.x, st_y, arch.size.x, h * 0.03), Color("2a1a0e"), Color("120a05"))
	draw_line(Vector2(arch.position.x, st_y), Vector2(w, st_y), Color(T.GOLD, 0.3), 2.0)
	# wall sconces and two framed posters between the bar and the stage
	if not portrait:
		for sxv in [0.81]:
			var sc := Vector2(w * float(sxv), h * 0.24)
			for k in 5:
				draw_circle(sc, h * (0.06 - 0.01 * float(k)), Color(1.0, 0.72, 0.38, 0.03))
			_poly([sc + Vector2(-h * 0.012, h * 0.02), sc + Vector2(h * 0.012, h * 0.02), sc + Vector2(h * 0.02, -h * 0.015), sc + Vector2(-h * 0.02, -h * 0.015)], Color("8a6a35"))
			draw_circle(sc + Vector2(0, -h * 0.018), h * 0.008, Color("ffe7b8"))
		var pw := minf(h * 0.12, w * 0.06)
		var pxs := [0.585, 0.585 + pw * 1.25 / w]
		for i in POSTERS.size():
			var r := Rect2(w * float(pxs[i]) - pw * 0.5, h * 0.15, pw, pw * 1.33)
			draw_rect(r.grow(6), Color("0b0806"))
			draw_rect(r.grow(6), Color(T.BRASS, 0.45), false, 2.0)
			var tx: Texture2D = _tex.get(POSTERS[i])
			if tx != null:
				T.draw_cover(self, tx, r, 0.4, Color(0.5, 0.45, 0.4))
	_draw_room_floor(w, h, wall_bottom)


func _draw_room_floor(w: float, h: float, wall_bottom: float) -> void:
	# floor: dark boards running toward the stage
	_vgrad(Rect2(0, wall_bottom, w, h - wall_bottom), Color("150e08"), Color("0b0705"))
	draw_line(Vector2(0, wall_bottom), Vector2(w, wall_bottom), Color(T.BRASS, 0.18), 2.0)
	var vpt := Vector2(w * 0.72, wall_bottom - h * 0.35)
	for i in 18:
		var fx := w * (0.2 + 0.07 * float(i))
		var dirv := (Vector2(fx, h) - vpt).normalized()
		var top := vpt + dirv * ((wall_bottom - vpt.y) / maxf(0.01, dirv.y))
		draw_line(top, Vector2(fx, h), Color(0, 0, 0, 0.25), 2.0)
	# the booths: burgundy velvet backs, tufted, a candle lamp, patrons in silhouette
	if not portrait:
		var by := wall_bottom - h * 0.01
		for bk in [[0.47, 0.11], [0.93, 0.09]]:
			var bc := Vector2(w * float(bk[0]), by)
			var bw2 := w * float(bk[1])
			var bh2 := h * 0.11
			_poly([bc + Vector2(-bw2, 0), bc + Vector2(-bw2, -bh2 * 0.8), bc + Vector2(-bw2 * 0.8, -bh2), bc + Vector2(bw2 * 0.8, -bh2), bc + Vector2(bw2, -bh2 * 0.8), bc + Vector2(bw2, 0)], Color("3a1017"))
			for t in 6:
				var tx2 := bc.x - bw2 * 0.8 + bw2 * 1.6 * float(t) / 5.0
				draw_line(Vector2(tx2, bc.y - bh2 * 0.92), Vector2(tx2, bc.y - h * 0.01), Color(0, 0, 0, 0.35), 3.0)
				draw_line(Vector2(tx2 + 3.0, bc.y - bh2 * 0.92), Vector2(tx2 + 3.0, bc.y - h * 0.01), Color(0.7, 0.3, 0.32, 0.12), 1.5)
			draw_line(bc + Vector2(-bw2 * 0.8, -bh2), bc + Vector2(bw2 * 0.8, -bh2), Color(T.BRASS, 0.3), 2.0)
			for pz in 2:
				var pc := bc + Vector2(bw2 * (-0.45 + 0.9 * float(pz)), -bh2 * 0.35)
				var hs := h * 0.022
				_poly([pc + Vector2(-hs * 1.6, hs * 2.6), pc + Vector2(-hs * 1.1, 0), pc + Vector2(hs * 1.1, 0), pc + Vector2(hs * 1.6, hs * 2.6)], Color("080504"))
				draw_circle(pc + Vector2(0, -hs * 0.9), hs, Color("080504"))
				if pz == 0:
					_poly([pc + Vector2(-hs * 1.7, -hs * 1.3), pc + Vector2(hs * 1.7, -hs * 1.3), pc + Vector2(hs * 0.9, -hs * 1.6), pc + Vector2(hs * 0.7, -hs * 2.4), pc + Vector2(-hs * 0.7, -hs * 2.4), pc + Vector2(-hs * 0.9, -hs * 1.6)], Color("080504"))
			var lampc := bc + Vector2(0, -bh2 * 0.1)
			for k in 5:
				draw_circle(lampc, h * (0.05 - 0.009 * float(k)), Color(1.0, 0.7, 0.35, 0.035))
			draw_circle(lampc, h * 0.006, Color("ffe1a8"))
	# haze between the room and the table: the far things sit back
	_vgrad(Rect2(0, h * 0.30, w, h * 0.40), Color(0.06, 0.04, 0.03, 0.0), Color(0.06, 0.04, 0.03, 0.45))
	# the left darkens into the menu column (landscape) / the top into the title (portrait)
	if not portrait:
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.47, 0), Vector2(w * 0.47, h), Vector2(0, h)]),
			PackedColorArray([Color(0.02, 0.015, 0.01, 0.86), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0.02, 0.015, 0.01, 0.86)]))
	else:
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.76), Vector2(0, h * 0.76)]),
			PackedColorArray([Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)]))


## The rivals at the far side: a brass portrait window (or their seated figure, when one is supplied), their cards
## in their manner; their chips are drawn with the table.
func _draw_rivals() -> void:
	var ss := seats()
	var fr := face_r()
	var lamp: Vector2 = table()["lamp"]
	for i in RIVALS.size():
		var n: String = RIVALS[i]
		var p: Vector2 = ss[i]
		var lit := clampf(1.0 - absf(p.x - lamp.x) / (size.x * 0.45), 0.55, 1.0)
		if _seated.has(n):
			_draw_seated(n, p, fr, lit)
			continue
		# shoulders in shadow under the window: the figure continues below the frame, into the table
		_poly([p + Vector2(-fr * 1.35, fr * 2.4), p + Vector2(-fr * 1.0, fr * 0.7), p + Vector2(fr * 1.0, fr * 0.7), p + Vector2(fr * 1.35, fr * 2.4)], Color("0a0706"))
		# the window: a stepped brass frame, a dark recess, the portrait, a rim of lamp light
		var oct := PackedVector2Array()
		for k in 16:
			var a := float(k) / 16.0 * TAU + PI / 16.0
			var rr := fr * (1.2 if k % 2 == 0 else 1.14)
			oct.append(p + Vector2(cos(a), sin(a)) * rr)
		draw_colored_polygon(oct, Color("3c2a14"))
		var oct2 := oct.duplicate()
		oct2.append(oct[0])
		draw_polyline(oct2, Color(T.BRASS, 0.9 * lit), 2.0, true)
		draw_circle(p, fr * 1.04, Color("0b0806"))
		var ft: Texture2D = _tex.get("face_" + n)
		if ft != null:
			draw_texture_rect(ft, Rect2(p - Vector2(fr, fr), Vector2(fr, fr) * 2.0), false, Color(lit, lit * 0.96, lit * 0.9))
		for k in 6:
			draw_arc(p, fr * (1.0 - 0.012 * float(k)), 0, TAU, 64, Color(0, 0, 0, 0.16 - 0.025 * float(k)), 3.0, true)
		var toward := (lamp - p).angle()
		draw_arc(p, fr * 1.02, toward - 0.9, toward + 0.9, 32, Color(1.0, 0.82, 0.5, 0.55 * lit), 3.0, true)
		draw_arc(p, fr * 1.07, 0, TAU, 64, Color(T.GOLD, 0.7 * lit), 1.5, true)
		_draw_held_cards(n, p, fr, lit)


## A card seen at an angle: its back (or the art given), a paper edge for its thickness, a soft shadow away from the lamp.
func _card_at(c: Vector2, rot: float, cw: float, sk: float, lit: float, tex: Texture2D = null) -> void:
	var r := Rect2(-cw * 0.5, -cw * 0.7, cw, cw * 1.4)
	var sd := shadow_dir(c) * cw * 0.12
	draw_set_transform(c + sd, rot, Vector2(1.0, sk))
	draw_rect(r.grow(1.0), Color(0, 0, 0, 0.35))
	draw_set_transform(c, rot, Vector2(1.0, sk))
	draw_rect(Rect2(r.position + Vector2(0, cw * 0.035), r.size), Color("b9a785") * Color(lit, lit, lit))
	draw_rect(r, Color("1a120b"))
	var t: Texture2D = tex if tex != null else _tex.get("back")
	if t != null:
		T.draw_cover(self, t, r.grow(-1.0), 0.4, Color(0.95 * lit, 0.9 * lit, 0.82 * lit))
	draw_rect(r, Color(T.BRASS, 0.7 * lit), false, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_held_cards(n: String, p: Vector2, fr: float, lit: float) -> void:
	var cw := fr * 0.46
	match str(MANNER[n]["cards"]):
		"peek":            # three cards raised to the chin, fanned
			for k in 3:
				_card_at(p + Vector2(fr * (0.42 + 0.12 * float(k)), fr * (0.78 - 0.05 * float(k))), deg_to_rad(-18.0 + 16.0 * float(k)), cw, 1.0, lit)
		"fan":             # a tight fan of two, held close on the left
			for k in 2:
				_card_at(p + Vector2(-fr * (0.55 - 0.13 * float(k)), fr * 0.86), deg_to_rad(-10.0 + 14.0 * float(k)), cw, 1.0, lit)
		_:
			pass           # "down" / "squared": their cards lie on the felt (drawn with the table)


func _draw_seated(n: String, p: Vector2, fr: float, lit: float) -> void:
	var sd: Dictionary = _seated[n]
	var tex: Texture2D = sd["tex"]
	var hgt := fr * 4.4
	var wid := hgt * tex.get_size().x / maxf(1.0, tex.get_size().y)
	var r := Rect2(p.x - wid * 0.5, p.y - fr * 1.3, wid, hgt)
	draw_texture_rect(tex, r, false, Color(lit, lit * 0.97, lit * 0.92))
	# the cards in their hands: the real card back laid in at the corners the illustration supplies
	var back: Texture2D = _tex.get("back")
	for q in sd["cards"]:
		if not (q is Array) or (q as Array).size() != 4:
			continue
		var pts := PackedVector2Array()
		for corner in q:
			pts.append(r.position + Vector2(float(corner[0]), float(corner[1])) * r.size)
		if back != null:
			draw_polygon(pts, PackedColorArray([Color(lit, lit, lit), Color(lit, lit, lit), Color(lit, lit, lit), Color(lit, lit, lit)]),
				PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), back)
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, Color(T.BRASS, 0.7), 1.0, true)


func _chip_stack(base: Vector2, cr: float, count: int, face: int, lit: float) -> void:
	var cols := [Color("e9dcbc"), Color("8e2a35"), Color("1f5c45"), Color("231a12")]
	var col: Color = cols[face % cols.size()]
	var edge := T.IVORY if face != 0 else T.WINE
	var th := cr * 0.26
	var sd := shadow_dir(base) * cr * 0.6
	var lc := Color(lit, lit, lit)
	draw_set_transform(base + sd + Vector2(0, th * 0.4), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, cr * 1.15, Color(0, 0, 0, 0.45))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for k in count:
		var y := -float(k) * th
		var jitter := Vector2(sin(float(k) * 2.3 + float(face)) * cr * 0.05, 0)
		var cc := base + Vector2(0, y) + jitter
		# the side band with its edge inserts, then the top face
		draw_set_transform(cc, 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2(0, th / 0.45 * 0.5), cr, col.darkened(0.45) * lc)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		draw_rect(Rect2(cc.x - cr, cc.y, cr * 2.0, th * 0.5), col.darkened(0.3) * lc)
		for m in 5:
			var ax := -0.8 + 0.4 * float(m)
			draw_rect(Rect2(cc.x + ax * cr - cr * 0.06, cc.y + th * 0.05, cr * 0.12, th * 0.45), Color(edge, 0.85 * lit))
		draw_set_transform(cc, 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, cr, col * lc)
		if k == count - 1:                               # the top chip shows its face
			for m in 6:
				var a := float(m) * TAU / 6.0
				draw_rect(Rect2(Vector2(cos(a), sin(a)) * cr * 0.84 - Vector2(cr * 0.08, cr * 0.08), Vector2(cr * 0.16, cr * 0.16)), Color(edge, 0.9 * lit))
			draw_arc(Vector2.ZERO, cr * 0.62, 0, TAU, 24, Color(T.BRASS, 0.9), maxf(1.0, cr * 0.09), true)
			draw_circle(Vector2.ZERO, cr * 0.14, T.GOLD)
			draw_arc(Vector2(-cr * 0.2, -cr * 0.25), cr * 0.75, PI * 1.05, PI * 1.45, 8, Color(1, 1, 1, 0.18 * lit), maxf(1.0, cr * 0.08), true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_table() -> void:
	var tb := table()
	var c: Vector2 = tb["c"]
	var rx: float = tb["rx"]
	var ry: float = tb["ry"]
	var k := ry / rx
	var thick := ry * 0.32
	# the floor shadow under the whole table
	draw_set_transform(c + Vector2(0, thick + ry * 0.35), 0.0, Vector2(1.0, k * 0.9))
	for i in 4:
		draw_circle(Vector2.ZERO, rx * (1.16 - 0.04 * float(i)), Color(0, 0, 0, 0.18))
	# the walnut apron: the table's thickness, seen below the rail
	draw_set_transform(c + Vector2(0, thick), 0.0, Vector2(1.0, k))
	draw_circle(Vector2.ZERO, rx * 1.06, Color("1c1009"))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_rect(Rect2(c.x - rx * 1.06, c.y, rx * 2.12, thick), Color("1c1009"))
	for g in 7:
		var gy := c.y + thick * (0.15 + 0.12 * float(g))
		draw_line(Vector2(c.x - rx * 1.04, gy), Vector2(c.x + rx * 1.04, gy + 2.0), Color(0.35, 0.2, 0.1, 0.18), 1.0)
	draw_set_transform(c, 0.0, Vector2(1.0, k))
	# the padded leather rail: oxblood, a sheen toward the lamp, stitching
	draw_circle(Vector2.ZERO, rx * 1.06, Color("2b120f"))
	draw_arc(Vector2.ZERO, rx * 1.03, PI * 1.05, PI * 1.95, 64, Color(1.0, 0.75, 0.6, 0.12), rx * 0.03, true)
	draw_arc(Vector2.ZERO, rx * 1.03, PI * 0.1, PI * 0.9, 64, Color(0, 0, 0, 0.35), rx * 0.03, true)
	for s in 72:
		var a := float(s) / 72.0 * TAU
		draw_circle(Vector2(cos(a), sin(a)) * rx * 1.005, maxf(1.0, rx * 0.003), Color(0.85, 0.7, 0.5, 0.35))
	# brass inlay ring, walnut border, felt
	draw_circle(Vector2.ZERO, rx * 0.975, Color("8a6a35"))
	draw_circle(Vector2.ZERO, rx * 0.965, Color("2a190d"))
	draw_circle(Vector2.ZERO, rx * 0.93, T.EMERALD_DEEP)
	for i in 8:                                          # the lamp's pool on the felt
		var kk := float(i) / 7.0
		draw_circle(Vector2(0, -rx * 0.06), rx * lerpf(0.85, 0.18, kk), Color(0.22, 0.5, 0.34, 0.055))
	for nv in _nap:                                      # felt nap
		var np := Vector2(nv.x, nv.y) * rx * 0.9
		if np.length() < rx * 0.9:
			draw_rect(Rect2(np, Vector2(2, 2)), Color(0.5, 0.75, 0.6, 0.05 * nv.z))
	# the printed betting line
	draw_arc(Vector2.ZERO, rx * 0.72, 0, TAU, 96, Color(T.GOLD, 0.28), maxf(1.5, rx * 0.006), true)
	draw_arc(Vector2.ZERO, rx * 0.70, 0, TAU, 96, Color(T.GOLD, 0.14), 1.0, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# the house name printed on the far side of the felt
	var f := T.font("poster", 700)
	var fs := int(clampf(rx * 0.06, 10.0, 26.0))
	var word := "Z O C A R I"
	var tw := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_set_transform(c + Vector2(0, -ry * 0.48), 0.0, Vector2(1.0, minf(1.0, k * 1.6)))
	draw_string(f, Vector2(-tw * 0.5, fs * 0.35), word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(T.GOLD, 0.22))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# each rival's chips and (for those who keep them on the table) cards, at their place on the felt
	var ss := seats()
	var lamp: Vector2 = tb["lamp"]
	for i in RIVALS.size():
		var n: String = RIVALS[i]
		var p: Vector2 = ss[i]
		var place := Vector2(lerpf(p.x, c.x, 0.18), c.y - ry * 0.5 + absf(p.x - c.x) / rx * ry * 0.18)
		var lit := clampf(1.0 - absf(place.x - lamp.x) / (size.x * 0.45), 0.6, 1.0)
		var m: Dictionary = MANNER[n]
		var cw := rx * (0.085 if not portrait else 0.07)
		if str(m["cards"]) == "down":
			for q in 2:
				_card_at(place + Vector2(-cw * 0.9 + float(q) * cw * 0.25, 0.0), deg_to_rad(8.0 + 10.0 * float(q)), cw, 0.55, lit)
		elif str(m["cards"]) == "squared":
			for q in 3:
				_card_at(place + Vector2(-cw * 0.9, -float(q) * 1.5), deg_to_rad(-4.0), cw, 0.55, lit)
		_chip_stack(place + Vector2(cw * 0.8, ry * 0.02), rx * 0.032, int(m["chips"]), int(m["chip"]), lit)
	# the pot in the middle and my own stack at the near rail
	_chip_stack(c + Vector2(rx * 0.02, -ry * 0.22), rx * 0.036, 6, 1, 1.0)
	_chip_stack(c + Vector2(rx * 0.12, -ry * 0.26), rx * 0.036, 4, 0, 1.0)
	_chip_stack(c + Vector2(-rx * 0.08, -ry * 0.18), rx * 0.036, 3, 2, 1.0)
	_chip_stack(c + Vector2(-rx * 0.05, ry * 0.55), rx * 0.04, 5, 3, 0.9)
	# under the real cards on the felt: their paper edge and shadow (the CardViews draw the faces above)
	for ci in card_info:
		var cc: Vector2 = ci[0]
		var rot: float = ci[1]
		var csz: Vector2 = ci[2]
		var sd := shadow_dir(cc) * csz.x * 0.1
		draw_set_transform(cc + sd, rot, Vector2(1.0, 0.8))
		draw_rect(Rect2(-csz / 2.0, csz).grow(2.0), Color(0, 0, 0, 0.4))
		draw_set_transform(cc + Vector2(0, csz.x * 0.04), rot, Vector2(1.0, 0.8))
		draw_rect(Rect2(-csz / 2.0, csz), Color("b9a785"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## ------------------------------------------------------------------ the live layer

class LiveLayer extends Control:
	const T = preload("res://ui/tokens.gd")
	const Settings = preload("res://ui/settings.gd")
	const NAMES := ["Vito", "Lola", "Mack", "Dutch"]
	var room: Control
	var _t := 0.0
	var _anim := true
	var _grain: Array = []
	var _seat := 0.0
	var _seat_want := 0.0
	var _bubble := {}
	var _sweep := -1.0
	var _next_sweep := 9.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var r := RandomNumberGenerator.new()
		r.seed = 27
		for i in 120:
			_grain.append(Vector3(r.randf(), r.randf(), r.randf()))
		on_quality_changed(Settings.quality_effective)

	func on_quality_changed(_p: String) -> void:
		_anim = not Settings.reduce_motion and not (Settings.quality_effective in ["BATTERY", "DECK_40"])
		set_process(true)
		queue_redraw()

	func say(who: String, text: String) -> void:
		_bubble = {} if text == "" else {"who": who, "text": text, "t": 0.0}
		set_process(true)
		queue_redraw()

	func seat(on: bool) -> void:
		_seat_want = 1.0 if on else 0.0
		set_process(true)

	func _process(delta: float) -> void:
		var busy := false
		if _anim:
			_t += delta
			busy = true
			_next_sweep -= delta
			if _sweep < 0.0 and _next_sweep <= 0.0:
				_sweep = 0.0
				_next_sweep = randf_range(14.0, 22.0)
			if _sweep >= 0.0:
				_sweep += delta / 2.6
				if _sweep >= 1.0:
					_sweep = -1.0
		if absf(_seat - _seat_want) > 0.001:
			_seat = move_toward(_seat, _seat_want, delta * (5.0 if _anim else 100.0))
			busy = true
		if not _bubble.is_empty():
			_bubble["t"] = float(_bubble["t"]) + delta
			if float(_bubble["t"]) < 0.4:
				busy = true
		queue_redraw()
		if not busy:
			set_process(false)

	func _p(pts: Array, col: Color) -> void:
		draw_colored_polygon(PackedVector2Array(pts), col)

	func _draw() -> void:
		if room == null:
			return
		var w := size.x
		var h := size.y
		var tb: Dictionary = room.table()
		var c: Vector2 = tb["c"]
		var rx: float = tb["rx"]
		var ry: float = tb["ry"]
		var lamp: Vector2 = tb["lamp"]
		var portrait: bool = room.portrait
		var sway := sin(_t * 0.7) * 0.01 if _anim else 0.0
		var lp := lamp + Vector2(sway * w, 0)
		var sw := minf(w, h) * 0.075
		var flick := 0.93 + (0.07 * sin(_t * 2.3) * sin(_t * 0.9) if _anim else 0.0)
		var painted: bool = room.illustrated
		if painted:                                     # the lamp is in the painting: only its glow breathes
			lp = lamp
			for k in 6:
				draw_circle(lp, sw * (1.5 - 0.2 * float(k)), Color(1.0, 0.78, 0.42, 0.018 * flick))
		# the light: a cone from the shade onto the table, warm amber, soft at its edges
		var far := c + Vector2(0, ry * 0.25)
		for i in (0 if painted else 7):
			var k := float(i) / 6.0
			var spread := lerpf(sw * 0.9, rx * 1.15, k)
			var a := 0.03 * (1.0 - k * 0.6) * flick
			draw_polygon(PackedVector2Array([lp + Vector2(-sw * 0.8, sw * 0.4), lp + Vector2(sw * 0.8, sw * 0.4), far + Vector2(spread, 0), far + Vector2(-spread, 0)]),
				PackedColorArray([Color(1.0, 0.8, 0.48, a * 2.0), Color(1.0, 0.8, 0.48, a * 2.0), Color(1.0, 0.78, 0.45, 0.0), Color(1.0, 0.78, 0.45, 0.0)]))
		if not portrait and not painted:
			# the fitting: a ceiling rose, a brass rod, a stepped Art Deco shade with amber glass panels
			var rose := Vector2(lamp.x, h * 0.07)
			draw_set_transform(rose, 0.0, Vector2(1.0, 0.35))
			draw_circle(Vector2.ZERO, sw * 0.45, Color("5b4424"))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_line(rose, lp + Vector2(0, -sw * 0.45), Color("8a6a35"), 3.0, true)
			draw_line(rose + Vector2(1.5, 0), lp + Vector2(1.5, -sw * 0.45), Color(1.0, 0.85, 0.55, 0.35), 1.0, true)
			for k in 6:                                 # a soft halo round the glass (no harsh bloom)
				draw_circle(lp + Vector2(0, sw * 0.1), sw * (1.4 - 0.18 * float(k)), Color(1.0, 0.75, 0.4, 0.02 * flick))
			var top := lp + Vector2(0, -sw * 0.45)
			_p([top + Vector2(-sw * 0.18, 0), top + Vector2(sw * 0.18, 0), top + Vector2(sw * 0.3, sw * 0.12), top + Vector2(-sw * 0.3, sw * 0.12)], Color("8a6a35"))
			_p([lp + Vector2(-sw * 0.3, -sw * 0.33), lp + Vector2(sw * 0.3, -sw * 0.33), lp + Vector2(sw, sw * 0.38), lp + Vector2(-sw, sw * 0.38)], Color(0.95, 0.66, 0.3, 0.92 * flick))
			_p([lp + Vector2(-sw * 0.22, -sw * 0.3), lp + Vector2(sw * 0.05, -sw * 0.3), lp + Vector2(sw * 0.1, sw * 0.36), lp + Vector2(-sw * 0.62, sw * 0.36)], Color(1.0, 0.86, 0.55, 0.5 * flick))
			for rib in 5:
				var tx := -0.3 + 0.15 * float(rib)
				var bx := -1.0 + 0.5 * float(rib)
				draw_line(lp + Vector2(sw * tx, -sw * 0.33), lp + Vector2(sw * bx, sw * 0.38), Color("6e5228"), 2.0, true)
			draw_line(lp + Vector2(-sw * 0.3, -sw * 0.33), lp + Vector2(sw * 0.3, -sw * 0.33), Color(T.GOLD, 0.9), 2.0, true)
			draw_line(lp + Vector2(-sw * 1.02, sw * 0.38), lp + Vector2(sw * 1.02, sw * 0.38), Color(T.GOLD, 0.95), 3.0, true)
			for k in 3:                                 # the stepped rim
				var yy := sw * (0.44 + 0.05 * float(k))
				var xx := sw * (0.86 - 0.08 * float(k))
				draw_line(lp + Vector2(-xx, yy), lp + Vector2(xx, yy), Color("8a6a35"), 2.0, true)
			draw_circle(lp + Vector2(0, sw * 0.46), sw * 0.12, Color("fff3d6"))
		# a police light now and then, through the window and across the wall
		if _sweep >= 0.0:
			var k2 := sin(_sweep * PI)
			var sx := lerpf(w * 1.05, w * 0.30, _sweep)
			for li in 2:
				var col := Color("e0393e") if li == 0 else Color("3f7bff")
				var ox := sx + float(li) * w * 0.07
				draw_polygon(PackedVector2Array([Vector2(ox - w * 0.05, 0), Vector2(ox + w * 0.05, 0), Vector2(ox + w * 0.10, h * 0.62), Vector2(ox - w * 0.10, h * 0.62)]),
					PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col, 0.06 * k2), Color(col, 0.06 * k2)]))
		# Vito's cigar smoke
		var ss: Array = room.seats()
		var fr: float = room.face_r()
		if ss.size() > 0 and _anim:
			var vp: Vector2 = room.smoke_origin()
			for i in 9:
				var ph := _t * 0.25 + float(i) * 0.55
				var up := fposmod(ph * 40.0, h * 0.32)
				var px2 := vp.x + sin(ph * 1.7) * fr * 0.6 + up * 0.15
				var fade := 1.0 - up / (h * 0.32)
				draw_circle(Vector2(px2, vp.y - up), fr * (0.25 + up / h * 2.0), Color(0.85, 0.8, 0.72, 0.03 * fade))
		# my seat at the near rail
		if _seat > 0.0:
			var seat_c := c + Vector2(0, ry * (0.62 if not room.illustrated else (0.98 if not portrait else 0.55)))
			draw_set_transform(seat_c, 0.0, Vector2(1.0, 0.32))
			for i in 4:
				draw_circle(Vector2.ZERO, rx * (0.32 - 0.06 * float(i)), Color(T.GOLD, 0.06 * _seat))
			draw_arc(Vector2.ZERO, rx * 0.3, 0, TAU, 64, Color(T.GOLD, 0.8 * _seat), 2.0, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			var ff := T.font("serif", 700)
			var lbl := T.t("당신의 자리")
			var fsz := int(clampf(h * 0.02, 13.0, 22.0))
			var lw := ff.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
			var lpos := seat_c + Vector2(-lw * 0.5, ry * 0.1)
			var plate := Rect2(lpos + Vector2(-12, -fsz * 1.05), Vector2(lw + 24, fsz * 1.5))
			draw_rect(plate, Color(0.05, 0.035, 0.02, 0.78 * _seat))
			draw_rect(plate, Color(T.BRASS, 0.7 * _seat), false, 1.0)
			draw_string(ff, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(T.GOLD_LIGHT, _seat))
		# grain and vignette
		var off := floorf(_t * 12.0)
		for g in _grain:
			var gx := fposmod(g.x + off * 0.137, 1.0) * w
			var gy := fposmod(g.y + off * 0.311, 1.0) * h
			draw_rect(Rect2(gx, gy, 1.5, 1.5), Color(1, 0.95, 0.85, 0.04 * g.z))
		for i in 8:
			var e := float(i) * 16.0
			draw_rect(Rect2(e, e, w - 2.0 * e, h - 2.0 * e), Color(0, 0, 0, 0.05), false, 30.0)
		_draw_bubble(ss, fr)

	func _draw_bubble(ss: Array, fr: float) -> void:
		if _bubble.is_empty():
			return
		var who := str(_bubble["who"])
		var idx: int = NAMES.find(who)
		if idx < 0 or idx >= ss.size():
			return
		var p: Vector2 = ss[idx]
		var appear := clampf(float(_bubble["t"]) / 0.18, 0.0, 1.0) if _anim else 1.0
		var f := T.font("serif", 700)
		var fsz := int(clampf(size.y * 0.022, 14.0, 24.0))
		var nsz := maxi(11, int(fsz * 0.7))
		var lines := _wrap(f, str(_bubble["text"]), fsz, minf(size.x * 0.26, 420.0))
		var tw := 0.0
		for ln in lines:
			tw = maxf(tw, f.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x)
		var pad := Vector2(18, 12)
		var bh := float(lines.size()) * fsz * 1.3 + float(nsz) * 1.4 + pad.y * 2.0
		var bw := tw + pad.x * 2.0
		var anchor := p + Vector2(0, -fr * 1.25 - 10.0)
		var minx := 8.0
		if room.illustrated and not room.portrait:      # keep the bubble off the menu column
			minx = maxf(8.0, room.art_rect().position.x + 8.0)
		var bx := clampf(anchor.x - bw * 0.5, minf(minx, size.x - bw - 8.0), size.x - bw - 8.0)
		var r := Rect2(bx, anchor.y - bh - (1.0 - appear) * 8.0, bw, bh)
		var a := appear
		var paper := Color(T.IVORY, 0.97 * a)
		var sb := StyleBoxFlat.new()
		sb.bg_color = paper
		sb.border_color = Color(T.BRASS, a)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		sb.shadow_color = Color(0, 0, 0, 0.5 * a)
		sb.shadow_size = 8
		draw_style_box(sb, r)
		var tip_x := clampf(anchor.x, r.position.x + 18.0, r.end.x - 18.0)
		draw_colored_polygon(PackedVector2Array([Vector2(tip_x - 10, r.end.y - 1), Vector2(tip_x + 10, r.end.y - 1), Vector2(anchor.x, anchor.y + 6)]), paper)
		draw_string(T.font("ui", 800), r.position + Vector2(pad.x, pad.y + nsz), who.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, nsz, Color(T.WINE, a))
		var y := r.position.y + pad.y + float(nsz) * 1.4 + fsz
		for ln in lines:
			draw_string(f, Vector2(r.position.x + pad.x, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(T.INK, a))
			y += fsz * 1.3

	func _wrap(f: Font, txt: String, px: int, maxw: float) -> Array:
		var words := txt.split(" ")
		var lines: Array = []
		var cur := ""
		for wd in words:
			var trial := wd if cur == "" else cur + " " + wd
			if f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > maxw and cur != "":
				lines.append(cur)
				cur = wd
			else:
				cur = trial
		if cur != "":
			lines.append(cur)
		return lines

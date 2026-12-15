extends Control
## v36: the title screen's living scene — the back room of the speakeasy, the game's own world instead of an empty
## black field (docs/MAIN_MENU_V36.md). Back to front:
##   walnut wall with Art Deco fluting · three framed venue posters · window blinds (a police light sweeps through now
##   and then) · the four rivals seated at the far side of the table (portrait medallions, dark suits) · the emerald
##   table with its walnut rail · on the felt: a fanned hand, chip stacks, two casino dice · the pendant lamp and its
##   light · Vito's cigar smoke · vignette and grain.
## The menu talks to it: say(who, line) puts a speech bubble over a rival, seat(true) lights the empty chair that is
## the player's. Landscape: the scene fills the right of the screen (the menu column sits on the left). Portrait: the
## table runs across the bottom. Still with reduced motion or a low-power preset.

const T = preload("res://ui/tokens.gd")
const Settings = preload("res://ui/settings.gd")
const Die = preload("res://ui/dice/casino_die.gd")

const RIVALS := ["Vito", "Lola", "Mack", "Dutch"]
const POSTERS := ["COTTON_CLUB", "JAZZ_HOUSE", "LINCOLNS"]

var portrait := false:
	set(v):
		portrait = v
		_place_dice()
var _t := 0.0
var _anim := true
var _tex := {}
var _grain: Array = []
var _seat := 0.0             # 0..1 the player's chair lit
var _seat_want := 0.0
var _bubble := {}            # {who, text, t}
var _sweep := -1.0           # police light across the wall: -1 idle, else 0..1
var _next_sweep := 9.0
var _dice: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("quality_listeners")
	for n in RIVALS:
		_tex["face_" + n] = T._load_tex_file("res://assets/characters_full/%s.png" % n)
	for p in POSTERS:
		_tex[p] = T._load_tex_file("res://assets/art/bars/%s.jpg" % p)
	_tex["back"] = T._load_tex_file("res://assets/art/cards/card_back.jpg")
	_tex["c1"] = T.art("zocker", "COTTON_CLUB")
	_tex["c2"] = T.art("razzia", "")
	var r := RandomNumberGenerator.new()
	r.seed = 1927
	for i in range(120):
		_grain.append(Vector3(r.randf(), r.randf(), r.randf()))
	for face in [6, 3]:
		var d = Die.new()
		d.name = "MenuDie%d" % face
		add_child(d)
		d.land(face)
		_dice.append(d)
	resized.connect(_place_dice)
	on_quality_changed(Settings.quality_effective)
	_place_dice()


func on_quality_changed(_preset: String) -> void:
	_anim = not Settings.reduce_motion and not (Settings.quality_effective in ["BATTERY", "DECK_40"])
	set_process(true)          # bubbles and the chair fade even when still; _process idles itself
	queue_redraw()


## A line from a rival over their head (menu hover / focus). Empty text clears it.
func say(who: String, text: String) -> void:
	if text == "":
		_bubble = {}
	else:
		_bubble = {"who": who, "text": text, "t": 0.0}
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


## ------------------------------------------------------------------ layout

func _table() -> Dictionary:
	var w := size.x
	var h := size.y
	if portrait:
		return {"c": Vector2(w * 0.5, h * 0.91), "rx": w * 0.46, "ry": h * 0.055, "lamp": Vector2(w * 0.5, 0.0)}
	return {"c": Vector2(w * 0.72, h * 0.80), "rx": w * 0.26, "ry": h * 0.13, "lamp": Vector2(w * 0.745, h * 0.24)}


func _seats() -> Array:
	var tb := _table()
	var c: Vector2 = tb["c"]
	var rx: float = tb["rx"]
	var ry: float = tb["ry"]
	var out: Array = []
	var xs := [-0.78, -0.27, 0.27, 0.78]
	for i in 4:
		var x: float = xs[i]
		var y := c.y - ry * sqrt(maxf(0.0, 1.0 - x * x)) - ry * (0.55 if not portrait else 0.9)
		out.append(Vector2(c.x + x * rx * 0.86, y - absf(x) * ry * 0.15))
	return out


func _face_r() -> float:
	return minf(size.y * (0.075 if not portrait else 0.04), size.x * (0.05 if not portrait else 0.085))


func _place_dice() -> void:
	if _dice.size() < 2:
		return
	for d in _dice:
		d.visible = not portrait             # no room for them on the narrow table
	var tb := _table()
	var c: Vector2 = tb["c"]
	var ds := minf(size.x, size.y) * 0.07
	for i in 2:
		var d: Control = _dice[i]
		d.size = Vector2(ds, ds)
		d.position = c + Vector2(float(tb["rx"]) * (0.18 + 0.2 * float(i)), float(tb["ry"]) * (0.05 + 0.12 * float(i))) - d.size / 2.0


## ------------------------------------------------------------------ drawing

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 60.0 or h < 60.0:
		return
	var tb := _table()
	var c: Vector2 = tb["c"]
	var rx: float = tb["rx"]
	var ry: float = tb["ry"]
	var lamp: Vector2 = tb["lamp"]
	var sway := sin(_t * 0.7) * 0.012 if _anim else 0.0
	# the wall: walnut, darker at the edges, Art Deco fluting
	draw_rect(Rect2(0, 0, w, h), T.WALNUT_DEEP)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.7), Vector2(0, h * 0.7)]),
		PackedColorArray([Color("120d08"), Color("1d140c"), Color("16100a"), Color("0d0906")]))
	var flute_x0 := w * (0.38 if not portrait else 0.0)
	var n_fl := 26
	for i in n_fl:
		var x := flute_x0 + (w - flute_x0) * float(i) / float(n_fl)
		draw_line(Vector2(x, h * 0.04), Vector2(x, h * 0.62), Color(T.BRASS, 0.035), 2.0)
	draw_line(Vector2(flute_x0, h * 0.62), Vector2(w, h * 0.62), Color(T.BRASS, 0.12), 2.0)
	# posters on the wall, framed, caught by the lamp
	if not portrait:
		var pw := minf(h * 0.19, w * 0.1)
		var pxs := [0.50, 0.615, 0.875]          # the lamp's cord hangs in the gap between the second and third
		for i in POSTERS.size():
			var px: float = w * float(pxs[i]) - pw * 0.5
			var r := Rect2(px, h * 0.09 + (10.0 if i == 1 else 0.0), pw, pw * 1.33)
			var lit := clampf(1.0 - absf(r.get_center().x - lamp.x) / (w * 0.32), 0.25, 1.0)
			draw_rect(r.grow(7), Color("0b0806"))
			draw_rect(r.grow(7), Color(T.BRASS, 0.6 * lit), false, 2.0)
			var tx: Texture2D = _tex.get(POSTERS[i])
			if tx != null:
				T.draw_cover(self, tx, r, 0.4, Color(0.55 * lit + 0.12, 0.5 * lit + 0.1, 0.45 * lit + 0.1))
	# window blinds on the far right, and the police light that sometimes crosses the wall
	if not portrait:
		for i in 6:
			var y0 := h * (0.10 + 0.07 * float(i))
			var sc := Color(0.92, 0.82, 0.62, 0.05)
			draw_polygon(PackedVector2Array([Vector2(w * 0.93, y0), Vector2(w, y0 - h * 0.03), Vector2(w, y0 - h * 0.012), Vector2(w * 0.93, y0 + h * 0.018)]),
				PackedColorArray([Color(sc, 0.0), sc, sc, Color(sc, 0.0)]))
	if _sweep >= 0.0:
		var k := sin(_sweep * PI)
		var sx := lerpf(w * 1.05, w * 0.30, _sweep)
		for li in 2:
			var col := Color("e0393e") if li == 0 else Color("3f7bff")
			var ox := sx + float(li) * w * 0.07
			draw_polygon(PackedVector2Array([Vector2(ox - w * 0.05, 0), Vector2(ox + w * 0.05, 0), Vector2(ox + w * 0.10, h * 0.62), Vector2(ox - w * 0.10, h * 0.62)]),
				PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col, 0.07 * k), Color(col, 0.07 * k)]))
	# the rivals: dark shoulders, then the portrait medallion, a brass ring, a name plate
	var seats := _seats()
	var fr := _face_r()
	for i in RIVALS.size():
		var p: Vector2 = seats[i]
		var suit := Color("0e0b09")
		draw_colored_polygon(PackedVector2Array([p + Vector2(-fr * 1.25, fr * 2.3), p + Vector2(-fr * 0.95, fr * 0.75), p + Vector2(fr * 0.95, fr * 0.75), p + Vector2(fr * 1.25, fr * 2.3)]), suit)
		draw_circle(p + Vector2(fr * 0.06, fr * 0.1), fr * 1.06, Color(0, 0, 0, 0.6))
		var ft: Texture2D = _tex.get("face_" + RIVALS[i])
		var lit2 := clampf(1.0 - absf(p.x - lamp.x) / (w * 0.4), 0.45, 1.0)
		if ft != null:
			draw_texture_rect(ft, Rect2(p - Vector2(fr, fr), Vector2(fr, fr) * 2.0), false, Color(lit2, lit2 * 0.97, lit2 * 0.92))
		var talking: bool = not _bubble.is_empty() and str(_bubble["who"]) == RIVALS[i]
		draw_arc(p, fr, 0, TAU, 48, T.GOLD if talking else Color(T.BRASS, 0.85), 3.0 if talking else 2.0, true)
	# the table: walnut rail, emerald felt, brass inlay, the lamp's pool
	draw_set_transform(c + Vector2(0, ry * 0.32), 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx * 1.06, Color(0, 0, 0, 0.7))
	draw_set_transform(c, 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx * 1.05, Color("3a2414"))
	draw_circle(Vector2.ZERO, rx * 1.0, Color("2a190d"))
	draw_circle(Vector2.ZERO, rx * 0.93, T.EMERALD_DEEP)
	for i in 6:
		var k3 := float(i) / 5.0
		draw_circle(Vector2(-rx * 0.05, -rx * 0.08), rx * lerpf(0.75, 0.2, k3), Color(0.25, 0.55, 0.38, 0.06))
	draw_arc(Vector2.ZERO, rx * 0.95, 0, TAU, 96, Color(T.BRASS, 0.5), 2.5, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# my chair: the empty place at the near edge (lit when PLAY has the focus)
	if _seat > 0.0:
		draw_set_transform(c + Vector2(0, ry * 0.62), 0.0, Vector2(1.0, 0.32))
		for i in 4:
			draw_circle(Vector2.ZERO, rx * (0.32 - 0.06 * float(i)), Color(T.GOLD, 0.06 * _seat))
		draw_arc(Vector2.ZERO, rx * 0.3, 0, TAU, 64, Color(T.GOLD, 0.8 * _seat), 2.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var ff := T.font("serif", 700)
		var lbl := T.t("당신의 자리")
		var fsz := int(clampf(h * 0.02, 13.0, 22.0))
		var lw := ff.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		draw_string(ff, c + Vector2(-lw * 0.5, ry * 0.68), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(T.GOLD_LIGHT, _seat))
	# on the felt: a fanned hand and chip stacks (the dice are child nodes)
	var cw := rx * 0.14
	for i in 3:
		var tx3: Texture2D = [_tex.get("c1"), _tex.get("back"), _tex.get("c2")][i]
		var cc := c + Vector2(-rx * 0.38 + float(i) * cw * 0.45, -ry * 0.05 + absf(float(i) - 1.0) * 4.0)
		draw_set_transform(cc, deg_to_rad(-14.0 + 14.0 * float(i)), Vector2(1.0, 0.82))
		var rr := Rect2(-cw * 0.5, -cw * 0.7, cw, cw * 1.4)
		draw_rect(Rect2(rr.position + Vector2(3, 4), rr.size), Color(0, 0, 0, 0.5))
		draw_rect(rr, T.INK)
		if tx3 != null:
			T.draw_cover(self, tx3, rr.grow(-1.5), 0.35, Color(0.92, 0.86, 0.75))
		draw_rect(rr, T.BRASS, false, 1.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var chip_cols := [Color("8e2a35"), Color("e9dcbc"), Color("1f5c45")]
	for s in 3:
		var base := c + Vector2(rx * (-0.05 + 0.13 * float(s)), -ry * 0.28 + float(s) * 3.0)
		var cr := rx * 0.045
		for k in (6 - s):
			var y := -float(k) * cr * 0.28
			draw_set_transform(base + Vector2(0, y), 0.0, Vector2(1.0, 0.45))
			var colc: Color = chip_cols[s]
			draw_circle(Vector2.ZERO, cr, colc.darkened(0.35))
			draw_circle(Vector2(0, -cr * 0.18), cr, colc)
			draw_arc(Vector2(0, -cr * 0.18), cr * 0.66, 0, TAU, 20, Color(T.BRASS, 0.9), 1.5, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# the pendant lamp: cord, brass shade, the cone of light
	var lp := lamp + Vector2(sway * w * 2.0, 0)
	if portrait:
		lp = Vector2(lamp.x, -minf(w, h) * 0.2)          # tall screens: the shade is above the frame, only its light shows
	draw_line(Vector2(lamp.x, 0), lp, Color("2a2016"), 2.0, true)
	var sw := minf(w, h) * 0.07
	draw_colored_polygon(PackedVector2Array([lp + Vector2(-sw * 0.28, -sw * 0.25), lp + Vector2(sw * 0.28, -sw * 0.25), lp + Vector2(sw, sw * 0.35), lp + Vector2(-sw, sw * 0.35)]), Color("5b4424"))
	draw_line(lp + Vector2(-sw, sw * 0.35), lp + Vector2(sw, sw * 0.35), T.GOLD, 2.0, true)
	draw_circle(lp + Vector2(0, sw * 0.38), sw * 0.18, Color("fff0c8"))
	var glow := 0.92 + (0.08 * sin(_t * 2.3) * sin(_t * 0.9) if _anim else 0.0)
	var far := c + Vector2(0, ry * 0.2)
	for i in 7:
		var k4 := float(i) / 6.0
		var spread := lerpf(sw * 0.8, rx * 1.15, k4)
		var a := 0.035 * (1.0 - k4 * 0.6) * glow
		draw_polygon(PackedVector2Array([lp + Vector2(-sw * 0.7, sw * 0.36), lp + Vector2(sw * 0.7, sw * 0.36), far + Vector2(spread, 0), far + Vector2(-spread, 0)]),
			PackedColorArray([Color(1.0, 0.82, 0.5, a * 2.0), Color(1.0, 0.82, 0.5, a * 2.0), Color(1.0, 0.8, 0.45, 0.0), Color(1.0, 0.8, 0.45, 0.0)]))
	# cigar smoke rising from Vito
	if seats.size() > 0:
		var vp: Vector2 = seats[0] + Vector2(fr * 0.9, -fr * 0.2)
		for i in 9:
			var ph := _t * 0.25 + float(i) * 0.55
			var up := fposmod(ph * 40.0, h * 0.35)
			var px2 := vp.x + sin(ph * 1.7) * fr * 0.6 + up * 0.15
			var fade := 1.0 - up / (h * 0.35)
			draw_circle(Vector2(px2, vp.y - up), fr * (0.25 + up / h * 2.0), Color(0.85, 0.8, 0.72, 0.035 * fade))
	# the left of the screen darkens into the menu's column (landscape)
	if not portrait:
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w * 0.46, 0), Vector2(w * 0.46, h), Vector2(0, h)]),
			PackedColorArray([Color(0, 0, 0, 0.72), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.72)]))
	else:
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h * 0.74), Vector2(0, h * 0.74)]),
			PackedColorArray([Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0)]))
	# grain + vignette
	var off := floorf(_t * 12.0)
	for g in _grain:
		var gx := fposmod(g.x + off * 0.137, 1.0) * w
		var gy := fposmod(g.y + off * 0.311, 1.0) * h
		draw_rect(Rect2(gx, gy, 1.5, 1.5), Color(1, 0.95, 0.85, 0.045 * g.z))
	for i in 8:
		var e := float(i) * 16.0
		draw_rect(Rect2(e, e, w - 2.0 * e, h - 2.0 * e), Color(0, 0, 0, 0.05), false, 30.0)
	# the speech bubble last, over everything
	_draw_bubble(seats, fr)


func _draw_bubble(seats: Array, fr: float) -> void:
	if _bubble.is_empty():
		return
	var who := str(_bubble["who"])
	var idx := RIVALS.find(who)
	if idx < 0:
		return
	var p: Vector2 = seats[idx]
	var appear := clampf(float(_bubble["t"]) / 0.18, 0.0, 1.0) if _anim else 1.0
	var f := T.font("serif", 700)
	var fsz := int(clampf(size.y * 0.022, 14.0, 24.0))
	var nsz := maxi(11, int(fsz * 0.7))
	var txt := str(_bubble["text"])
	var maxw := minf(size.x * 0.26, 420.0)
	var lines := _wrap(f, txt, fsz, maxw)
	var tw := 0.0
	for ln in lines:
		tw = maxf(tw, f.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x)
	var pad := Vector2(18, 12)
	var bh := float(lines.size()) * fsz * 1.3 + float(nsz) * 1.4 + pad.y * 2.0
	var bw := tw + pad.x * 2.0
	var anchor := p + Vector2(0, -fr - 14.0)
	var bx := clampf(anchor.x - bw * 0.5, 8.0, size.x - bw - 8.0)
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
	var nf := T.font("ui", 800)
	draw_string(nf, r.position + Vector2(pad.x, pad.y + nsz), who.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, nsz, Color(T.WINE, a))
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

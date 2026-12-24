extends PanelContainer
## v41: the bill of sale a deal ends on. A page of the house ledger: dark walnut leather, a double brass rule with stepped
## deco corners, the venue on top, one dotted line per person, the total under a double rule, and the stamp when it is done.
## The panel builds itself from add_share(); stamp() lets the rubber stamp fall on it.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")

var fs := func(px: float) -> int: return int(px)      # the panel's own font scaling (NegoPanel._fs)
var u := 1.0
var _rows: VBoxContainer
var _stamp := 0.0          # 0 = not yet, 1 = landed


func setup(p_fs: Callable, p_u: float, bar_id: String, total: int, number: String, raid: bool) -> void:
	fs = p_fs
	u = p_u
	name = "DealSlip"
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := float(fs.call(24.0))
	var box := StyleBoxEmpty.new()
	box.content_margin_left = m
	box.content_margin_right = m
	box.content_margin_top = m * 0.72
	box.content_margin_bottom = m * 0.72
	add_theme_stylebox_override("panel", box)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(fs.call(380.0), 0)
	v.add_theme_constant_override("separation", fs.call(4.0))
	add_child(v)
	# letterhead: title in the middle, venue left, number right
	v.add_child(W.label(T.t("거래 명세서"), fs.call(22.0), T.GOLD, "display", HORIZONTAL_ALIGNMENT_CENTER, 800))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", fs.call(6.0))
	var ico := T.venue_icon(bar_id)
	if ico != null:
		head.add_child(W.icon_rect(ico, Vector2(fs.call(14.0), fs.call(14.0)), T.bar_color(bar_id).lightened(0.25)))
	var place := W.label(T.bar_name(bar_id), fs.call(12.0), T.bar_color(bar_id).lightened(0.35), "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(place)
	head.add_child(W.label(number, fs.call(12.0), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 600))
	v.add_child(head)
	v.add_child(_rule(1))
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", fs.call(2.0))
	v.add_child(_rows)
	v.add_child(_rule(2))
	v.add_child(_line(T.t("압수금 합계") if raid else T.t("판돈 합계"), T.money(total), 14.0, 17.0, T.TEXT_DIM, T.TEXT))
	if not Settings.reduce_motion:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, Settings.dur(0.18) + 0.001)


func add_share(who: String, amount: int, mine: bool, ink: Color) -> void:
	_rows.add_child(_line(who, "+" + T.money(amount), 19.0 if mine else 16.0, 26.0 if mine else 19.0, T.GOLD_LIGHT if mine else ink, T.GOLD if mine else T.TEXT))


func stamp() -> void:
	if Settings.reduce_motion:
		_set_stamp(1.0)
		return
	create_tween().tween_method(_set_stamp, 0.01, 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_stamp(v: float) -> void:
	_stamp = v
	queue_redraw()
	if _seal == null:
		_seal = Control.new()
		_seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_seal.top_level = false
		_seal.draw.connect(_draw_stamp)
		add_child(_seal)
	_seal.queue_redraw()


var _seal: Control


func _line(left: String, right: String, lp: float, rp: float, lc: Color, rc: Color) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", fs.call(8.0))
	hb.add_child(W.label(left, fs.call(lp), lc, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
	var dots := Control.new()
	dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dots.draw.connect(func():
		var y := dots.size.y * 0.68
		var x := 2.0
		while x < dots.size.x - 2.0:
			dots.draw_circle(Vector2(x, y), maxf(1.0, 1.1 * u), Color(T.BRASS, 0.65))
			x += maxf(5.0, 6.0 * u))
	hb.add_child(dots)
	hb.add_child(W.label(right, fs.call(rp), rc, "money", HORIZONTAL_ALIGNMENT_RIGHT, 800))
	return hb


func _rule(n: int) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size = Vector2(0, fs.call(4.0 + 4.0 * n))
	c.draw.connect(func():
		for i in n:
			var y := c.size.y * 0.5 + (float(i) - float(n - 1) * 0.5) * maxf(3.0, 4.0 * u)
			c.draw_line(Vector2(0, y), Vector2(c.size.x, y), Color(T.BRASS, 0.8), 1.0))
	return c


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var sh := StyleBoxFlat.new()
	sh.bg_color = T.WALNUT_HI
	sh.set_corner_radius_all(3)
	sh.shadow_color = Color(0, 0, 0, 0.6)
	sh.shadow_size = int(12.0 * u)
	sh.shadow_offset = Vector2(0, 4.0 * u)
	sh.draw(get_canvas_item(), r)
	# leather: lit from the lamp above, darker toward the foot; faint ledger lines
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]),
		PackedColorArray([Color(T.GOLD, 0.10), Color(T.GOLD, 0.10), Color(0, 0, 0, 0.28), Color(0, 0, 0, 0.28)]))
	var step := maxf(14.0, 18.0 * u)
	var y := step
	while y < size.y - 8.0:
		draw_line(Vector2(10, y), Vector2(size.x - 10, y), Color(T.BRASS, 0.055), 1.0)
		y += step
	# double brass rule with stepped corners
	draw_rect(r.grow(-1.0), Color(T.BRASS, 0.95), false, maxf(1.5, 2.0 * u))
	var g := maxf(5.0, 6.0 * u)
	var s := maxf(6.0, 8.0 * u)
	var q := r.grow(-g)
	var pts := PackedVector2Array([
		Vector2(q.position.x + s, q.position.y), Vector2(q.end.x - s, q.position.y), Vector2(q.end.x - s, q.position.y + s), Vector2(q.end.x, q.position.y + s),
		Vector2(q.end.x, q.end.y - s), Vector2(q.end.x - s, q.end.y - s), Vector2(q.end.x - s, q.end.y), Vector2(q.position.x + s, q.end.y),
		Vector2(q.position.x + s, q.end.y - s), Vector2(q.position.x, q.end.y - s), Vector2(q.position.x, q.position.y + s), Vector2(q.position.x + s, q.position.y + s),
		Vector2(q.position.x + s, q.position.y)])
	draw_polyline(pts, Color(T.BRASS, 0.55), 1.0)


## the rubber stamp, on top of the lines: wine-red ink at an angle, in the empty middle between names and sums
func _draw_stamp() -> void:
	if _stamp <= 0.0:
		return
	var c := _seal
	var word := T.t("거래 성사")
	var f := T.font("stamp", 800)
	var px: int = fs.call(24.0)
	var tw := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var bx := Vector2(tw + 22.0 * u, px * 1.55)
	var sc := 1.0 + 1.4 * (1.0 - clampf(_stamp, 0.0, 1.0))
	var a := clampf(_stamp * 1.5, 0.0, 1.0)
	var ink := Color(T.DANGER, 0.92 * a)
	c.draw_set_transform(c.size * Vector2(0.5, 0.56), deg_to_rad(-9.0), Vector2(sc, sc))
	c.draw_rect(Rect2(-bx / 2.0, bx), Color(T.WALNUT_DEEP, 0.55 * a))
	c.draw_rect(Rect2(-bx / 2.0, bx), ink, false, maxf(2.0, 3.0 * u))
	c.draw_rect(Rect2(-bx / 2.0, bx).grow(-4.0 * u), Color(ink, 0.6 * a), false, 1.0)
	T.note_text(c, px, word)
	c.draw_string(f, Vector2(-tw / 2.0, px * 0.36), word, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

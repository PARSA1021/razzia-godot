extends Control
## v24: a rival's one-line reaction on the table ("bark"), in that character's own voice (ui/characters.gd).
## It appears beside the speaker's chip (or under the venue's stamp when the rail is hidden), holds, and fades by itself in _process: no Tween, so it never keeps a
## board "busy" (the round-result board waits for running tweens). Display only: input passes through.

const T = preload("res://ui/tokens.gd")

var speaker := ""
var text := ""
var accent := Color("d8b35a")
var life := 2.4
var tail := "left"             # where the speaker is: "left" (a rail chip) or "up" (the venue's stamp above)
var _t := 0.0
var _lbl: Label
var _name: Label
var _u := 1.0


func setup(u: float, max_w: float, min_px: int = 13) -> void:
	_u = u
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name = Label.new()
	_name.text = speaker
	_name.add_theme_font_override("font", T.font("ui", 800))
	_name.add_theme_font_size_override("font_size", maxi(min_px - 2, int(12.0 * u)))
	_name.add_theme_color_override("font_color", accent)
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)
	_lbl = Label.new()
	_lbl.text = KoreanWrap.wrap_text(text)
	_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lbl.add_theme_font_override("font", T.font("ui", 600))
	_lbl.add_theme_font_size_override("font_size", maxi(min_px, int(15.0 * u)))
	_lbl.add_theme_color_override("font_color", Color("1d1712"))
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lbl)
	var pad := 10.0 * u
	var fs := maxi(min_px, int(15.0 * u))
	var f: Font = T.font("ui", 600)
	var one_line := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var inner_w := clampf(one_line + 4.0, 90.0 * u, max_w - 2.0 * pad)
	# measured, not asked of the Label: an autowrapped Label reports its height for a zero width (one glyph a line)
	var lh := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, inner_w, fs, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND).y
	var nh := maxf(float(min_px) + 2.0, 16.0 * u)
	_name.position = Vector2(pad, pad * 0.55)
	_lbl.position = Vector2(pad, pad * 0.55 + nh)
	_lbl.size = Vector2(inner_w + 2.0, lh + 2.0)
	size = Vector2(inner_w + 2.0 * pad, lh + nh + pad * 1.4)
	modulate.a = 0.0


func _process(delta: float) -> void:
	_t += delta
	var a := 1.0
	if _t < 0.16:
		a = _t / 0.16
	elif _t > life - 0.35:
		a = clampf((life - _t) / 0.35, 0.0, 1.0)
	modulate.a = a
	if _t >= life:
		queue_free()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("f3ead6")
	sb.border_color = accent
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(10.0 * _u))
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = int(6.0 * _u)
	sb.anti_aliasing = true
	draw_style_box(sb, r)
	var t := 9.0 * _u
	var pts: PackedVector2Array
	if tail == "none":
		return
	if tail == "up":
		var cx := size.x * 0.5
		pts = PackedVector2Array([Vector2(cx - t, 1.0), Vector2(cx + t, 1.0), Vector2(cx, -t)])
	else:
		var cy := size.y * 0.5
		pts = PackedVector2Array([Vector2(1.0, cy - t), Vector2(1.0, cy + t), Vector2(-t, cy)])
	draw_colored_polygon(pts, Color("f3ead6"))
	draw_polyline(PackedVector2Array([pts[0], pts[2], pts[1]]), accent, 2.0, true)

extends Control
## v27: "내 차례" — a banner that stays until I act (playtest: as the dealer it was not clear it was my move to place
## the extra money card; a 3.6 s toast and lit venues were easy to miss). Gold frame with a slow pulse (in _process:
## no Tween), a money-card chip on the left, a headline and one instruction. Display only: input passes through.

const T = preload("res://ui/tokens.gd")

var title := ""
var line := ""
var amount := 0
var u := 1.0
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var pulse := 0.5 + 0.5 * sin(_t * 3.2)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.05, 0.03, 0.94)
	sb.border_color = T.GOLD.lerp(Color("fff1b8"), pulse * 0.6)
	sb.set_border_width_all(int(maxf(2.0, 3.0 * u)))
	sb.set_corner_radius_all(int(10.0 * u))
	sb.shadow_color = Color(T.GOLD, 0.18 + 0.22 * pulse)
	sb.shadow_size = int(10.0 * u + 8.0 * u * pulse)
	draw_style_box(sb, r)
	var h := size.y
	# money card chip
	var cw := h * 0.62
	var ch := h * 0.78
	var cr := Rect2(h * 0.18, (h - ch) * 0.5, cw, ch)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color("2b2412")
	csb.border_color = T.GOLD
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(int(6.0 * u))
	draw_style_box(csb, cr)
	var mf := T.font("money", 800)
	var ms := T.money_compact(amount)
	var mfs := int(ch * 0.30)
	while mfs > 8 and mf.get_string_size(ms, HORIZONTAL_ALIGNMENT_LEFT, -1, mfs).x > cw - 6.0:
		mfs -= 1
	draw_string(mf, Vector2(cr.position.x, cr.position.y + ch * 0.5 + mfs * 0.36), ms, HORIZONTAL_ALIGNMENT_CENTER, cw, mfs, T.GOLD)
	# text
	var x := cr.end.x + h * 0.2
	var tw := size.x - x - h * 0.2
	var tf := T.font("title", 800)
	var tfs := int(h * 0.30)
	while tfs > 10 and tf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x > tw:
		tfs -= 1
	draw_string(tf, Vector2(x, h * 0.44), title, HORIZONTAL_ALIGNMENT_LEFT, tw, tfs, Color("ffe7a3"))
	var lf := T.font("ui", 700)
	var lfs := int(h * 0.19)
	while lfs > 9 and lf.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x > tw:
		lfs -= 1
	draw_string(lf, Vector2(x, h * 0.76), line, HORIZONTAL_ALIGNMENT_LEFT, tw, lfs, Color("efe4cc"))

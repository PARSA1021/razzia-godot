extends Control
## v25: a tiny map of the venue row, the contested venue lit. The anchored negotiation panel (PC / Deck / UMPC) can sit
## over that venue; this says WHERE on the board the money under negotiation is, without moving the panel.

const T = preload("res://ui/tokens.gd")

var order: Array = []
var lit := ""
var k := 1.0


func setup(order_: Array, lit_: String, k_: float) -> void:
	order = order_
	lit = lit_
	k = k_
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(float(maxi(1, order.size())) * 22.0 * k, 16.0 * k)
	queue_redraw()


func _draw() -> void:
	var n := order.size()
	if n == 0:
		return
	var gap := 4.0 * k
	var cw := (size.x - float(n - 1) * gap) / float(n)
	var ch := minf(size.y, cw * 0.72)
	var y := (size.y - ch) * 0.5
	for i in n:
		var bid := str(order[i])
		var r := Rect2(float(i) * (cw + gap), y, cw, ch)
		var col := T.bar_color(bid)
		if bid == lit:
			draw_rect(r.grow(2.0 * k), Color(T.GOLD, 0.95), false, 2.0 * k)
			draw_rect(r, col.lightened(0.15))
		else:
			draw_rect(r, Color(col.darkened(0.45), 0.55))
			draw_rect(r, Color(T.FRAME_MUTED, 0.6), false, 1.0)

extends Control
## v41: the table you are setting up, seen from above: who sits where, on the real felt colours. Changes with every choice,
## so "how many players" and "who" are seen, not read. Drawn once per change.

const T = preload("res://ui/tokens.gd")
const Portrait = preload("res://ui/portrait.gd")
const Settings = preload("res://ui/settings.gd")

var players := 4: set = _set_players


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _set_players(v: int) -> void:
	if v != players:
		players = v
		queue_redraw()


func _oval(c: Vector2, rx: float, ry: float, col: Color) -> void:
	draw_set_transform(c, 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	if size.x < 80.0 or size.y < 80.0:
		return
	var r := minf(size.x * 0.085, size.y * 0.125)
	var c := size * Vector2(0.5, 0.49)
	var rx := size.x * 0.5 - r * 1.9
	var ry := size.y * 0.5 - r * 2.1
	_oval(c + Vector2(0, 6), rx + 10.0, ry + 10.0, Color(0, 0, 0, 0.45))
	_oval(c, rx + 9.0, ry + 9.0, Color("5a3218"))
	_oval(c, rx + 3.0, ry + 3.0, T.BRASS)
	_oval(c, rx + 1.0, ry + 1.0, T.EMERALD_DEEP)
	for i in 5:
		_oval(c, rx * (0.92 - 0.16 * float(i)), ry * (0.92 - 0.16 * float(i)), Color(T.EMERALD, 0.22))
	var f := T.font("display", 800)
	var hp := int(clampf(ry * 0.5, 18.0, 40.0))
	var word := T.t("%d명") % players
	while hp > 14 and f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, hp).x > rx * 0.95:
		hp -= 1
	T.note_text(self, hp, word)
	draw_string(f, Vector2(c.x - rx, c.y + hp * 0.36), word, HORIZONTAL_ALIGNMENT_CENTER, rx * 2.0, hp, Color(T.GOLD, 0.92))
	# seats: me nearest, the rivals round the rest in playing order
	var nf := T.font("ui", 800)
	var np := int(clampf(r * 0.52, 12.0, 16.0))
	for i in players:
		var a := PI * 0.5 + TAU * float(i) / float(players)
		var p := c + Vector2(cos(a) * (rx + r * 0.35), sin(a) * (ry + r * 0.35))
		var who: String = T.AI_NAMES[(i - 1) % T.AI_NAMES.size()] if i > 0 else (T.t("나") if Settings.seat_name() == "나" else Settings.seat_name())
		var col := PlayerColor.by_name(who, i - 1) if i > 0 else T.GOLD
		draw_circle(p + Vector2(0, 3), r + 3.0, Color(0, 0, 0, 0.5))
		if i == 0:
			draw_circle(p, r, T.WALNUT_HI)
			var mp := int(r * 0.95)
			var ch := who.substr(0, 1)
			draw_string(f, Vector2(p.x - r, p.y + mp * 0.36), ch, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, mp, T.GOLD)
		else:
			Portrait.paint(self, p, r, "OPPORTUNIST", who)
		draw_arc(p, r + 1.0, 0.0, TAU, 48, col, 2.5, true)
		if i == 0 and who.length() == 1:
			continue                       # "나" is already on the badge
		var ny := p.y + r + np + 1.0
		var tw := nf.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, np).x
		draw_rect(Rect2(p.x - tw / 2.0 - 5.0, ny - np * 0.95, tw + 10.0, np * 1.3), Color(T.WALNUT_DEEP, 0.82))
		T.note_text(self, np, who)
		draw_string(nf, Vector2(p.x - tw / 2.0, ny), who, HORIZONTAL_ALIGNMENT_LEFT, -1, np, T.GOLD_LIGHT if i == 0 else T.TEXT)

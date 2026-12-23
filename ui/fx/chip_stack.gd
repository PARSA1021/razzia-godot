extends Control
## v45 prototype: momentum as a stack of house chips on the rail in front of me. Level N = N chips, always (the number beside it
## says the same). A gain is one chip dropping onto the stack, a failed round knocks the top ones off, cashing in empties it.
## Drawn from the side; the control redraws only while something moves. Presentation only.
const T = preload("res://ui/tokens.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")
const CHIP := [Color("e9dcbc"), Color("1f5c45"), Color("8e2a35"), Color("2a1e13"), Color("c9a24a")]      # ivory, emerald, wine, walnut, brass
const MAX := 5

var u := 1.0
var level := 0
var _t := 1.0                 # 0..1 of the current move; 1 = at rest
var _from := 0                # level before the move
var _tw: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func chip_size() -> Vector2:
	return Vector2(size.x * 0.86, minf(size.y / (float(MAX) + 0.8), size.x * 0.24))


## Where chip i (0 = bottom) rests, in local coordinates (its centre).
func chip_pos(i: int) -> Vector2:
	var cs := chip_size()
	return Vector2(size.x * 0.5 + [0.0, 1.4, -1.0, 0.8, -0.6][i % 5] * u, size.y - cs.y * (float(i) + 0.62))


func set_level(n: int, animated: bool) -> void:
	n = clampi(n, 0, MAX)
	if n == level and (_tw == null or not _tw.is_running()):
		queue_redraw()
		return
	_from = level
	level = n
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_t = 1.0
	var d := Settings.dur(0.26 if level > _from else 0.42)
	if not animated or d <= 0.0 or not is_inside_tree() or _from == level:
		queue_redraw()
		return
	_t = 0.0
	_tw = create_tween()
	_tw.tween_method(func(v: float):
		_t = v
		queue_redraw(), 0.0, 1.0, d)
	if level > _from:
		_tw.tween_callback(func(): Audio.play_combo("chip_clink", level * 2))         # the taller the stack, the higher the note


func _draw() -> void:
	var rest := mini(_from, level) if _t < 1.0 else level
	for i in range(rest):
		draw_chip(self, chip_pos(i), chip_size(), CHIP[i % CHIP.size()], 0.0, 1.0)
	if _t >= 1.0:
		return
	if level > _from:                                     # falling: gravity, so it speeds up into the stack
		for i in range(_from, level):
			var p := chip_pos(i) - Vector2(0, (1.0 - _t * _t) * 70.0 * u)
			draw_chip(self, p, chip_size(), CHIP[i % CHIP.size()], (1.0 - _t) * 0.35, minf(1.0, _t * 4.0))
	else:                                                 # knocked off: out to the side, then down
		for i in range(level, _from):
			var k := float(i - level + 1)
			var p2 := chip_pos(i) + Vector2(_t * (34.0 + 16.0 * k) * u, (_t * _t * 90.0 - _t * 26.0) * u)
			draw_chip(self, p2, chip_size(), CHIP[i % CHIP.size()], _t * (1.6 + 0.5 * k), 1.0 - _t * _t)


static func draw_chip(ci: CanvasItem, c: Vector2, sz: Vector2, col: Color, rot: float, alpha: float) -> void:
	ci.draw_set_transform(c, rot, Vector2.ONE)
	var w := sz.x * 0.5
	var h := sz.y * 0.5
	var ry := h * 0.55            # the visible top ellipse
	var body := PackedVector2Array()
	for i in range(13):
		var a := PI * float(i) / 12.0
		body.append(Vector2(cos(a) * w, h * 0.45 + sin(a) * ry))
	body.append(Vector2(-w, -h * 0.45))
	body.append(Vector2(w, -h * 0.45))
	ci.draw_colored_polygon(body, Color(col.darkened(0.35), alpha))
	var ins := Color(T.IVORY if col.get_luminance() < 0.6 else T.WINE, alpha)
	for x in [-0.62, 0.0, 0.62]:                          # the edge inserts seen from the side
		var sag: float = sqrt(1.0 - x * x) * ry
		ci.draw_rect(Rect2(x * w - w * 0.11, -h * 0.4 + sag, w * 0.22, h * 0.85), ins)
	var top := PackedVector2Array()
	for i in range(20):
		var a2 := TAU * float(i) / 20.0
		top.append(Vector2(cos(a2) * w, -h * 0.45 + sin(a2) * ry))
	ci.draw_colored_polygon(top, Color(col, alpha))
	top.append(top[0])
	ci.draw_polyline(top, Color(T.BRASS, alpha), maxf(1.0, h * 0.14), true)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

extends Control
## v45 prototype: a big take is counted out on the felt. Banded bundles land one by one and the figure steps with each of them; the
## last step is the engine's exact amount. Under it, only what is true and new: a place gained, or the best take of my night.
const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")
const PER := 10000            # one bundle = $10,000 (a very big take: thicker bundles, never more than MAX_N)
const MAX_N := 12

var u := 1.0
var amount := 0
var _n := 1
var _landed := 0.0
var _label: Label
var _note: Label
var _tw: Tween


func _init() -> void:
	name = "CashCount"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func length(a: int, counted: bool) -> float:
	return (0.12 if counted else 0.07 * float(clampi(a / PER, 1, MAX_N))) + 0.5


## counted: the raid shot already counted this pot, so the bundles come down in one drop.
func play(p_amount: int, note: String, from_global: Vector2, to_global: Vector2, counted: bool, still: bool) -> void:
	amount = p_amount
	_n = clampi(amount / PER, 1, MAX_N)
	_from = from_global - global_position
	_label = W.label("+" + T.money(amount), int(round(32.0 * u)), T.GOLD, "money", HORIZONTAL_ALIGNMENT_LEFT, 800)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", int(5.0 * u))
	add_child(_label)
	_note = W.label(note, int(round(maxf(T.MIN_SCREEN_PX, 15.0 * u))), T.IVORY, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	_note.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_note.add_theme_constant_override("outline_size", int(4.0 * u))
	add_child(_note)
	var tx := _pile_x() + _pile_w() + 18.0 * u
	_label.position = Vector2(tx, size.y * 0.5 - 34.0 * u)
	_note.position = Vector2(tx, size.y * 0.5 + 6.0 * u)
	if still:
		_landed = float(_n)
		queue_redraw()
		get_tree().create_timer(1.4).timeout.connect(queue_free)
		return
	_note.modulate.a = 0.0
	_label.text = "+$0"
	var step := 0.12 if counted else 0.07 * float(_n)
	_tw = create_tween()
	_tw.tween_method(_set_landed, 0.0, float(_n), Settings.dur(step) + 0.001)
	_tw.tween_callback(func():
		_label.text = "+" + T.money(amount)
		Audio.play_pitched("cash_big", 1.0 if amount < 100000 else 0.86, 0.0))
	_label.pivot_offset = Vector2(0, 20.0 * u)
	_tw.tween_property(_label, "scale", Vector2(1.14, 1.14), Settings.dur(0.06) + 0.001)
	_tw.tween_property(_label, "scale", Vector2.ONE, Settings.dur(0.14) + 0.001).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_note, "modulate:a", 1.0, Settings.dur(0.1) + 0.001)
	_tw.tween_interval(Settings.dur(0.75 if note != "" else 0.4) + 0.001)
	_tw.tween_property(self, "position", position + (to_global - global_position - Vector2(size.x * 0.5, size.y * 0.5)) * 0.9, Settings.dur(0.24) + 0.001).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tw.parallel().tween_property(self, "modulate:a", 0.0, Settings.dur(0.24) + 0.001).set_ease(Tween.EASE_IN)
	_tw.tween_callback(queue_free)


var _from := Vector2.ZERO


func _set_landed(v: float) -> void:
	if int(v) > int(_landed) and int(v) < _n:
		Audio.play_combo("chip_clink", int(v))
	_landed = v
	_label.text = "+" + T.money(int(float(amount) * floorf(v) / float(_n) / 1000.0) * 1000)
	queue_redraw()


func _bw() -> float:
	return 58.0 * u


func _pile_w() -> float:
	return _bw() * (float(mini(3, ceili(float(_n) / 4.0))) + 0.12)


func _pile_x() -> float:
	return maxf(0.0, (size.x - _pile_w() - 220.0 * u) * 0.5)


func _draw() -> void:
	var bw := _bw()
	var bh := 13.0 * u
	for i in range(_n):
		var col := i / 4
		var row := i % 4
		var at := Vector2(_pile_x() + float(col) * bw * 1.04 + float((i * 7) % 3 - 1) * 1.5 * u, size.y * 0.5 + 24.0 * u - float(row + 1) * bh * 0.94)
		var k := clampf(_landed - float(i) + 0.001, 0.0, 1.0)
		if _landed < float(_n) and k <= 0.0:
			continue
		var p := at if k >= 1.0 else (_from - Vector2(bw, bh) * 0.5).lerp(at, k * k * (3.0 - 2.0 * k))
		draw_rect(Rect2(p + Vector2(2, 3) * u, Vector2(bw, bh)), Color(0, 0, 0, 0.3))
		draw_rect(Rect2(p, Vector2(bw, bh)), Color("8fa585"))
		for l in range(1, 4):
			draw_line(p + Vector2(0, bh * float(l) / 4.0), p + Vector2(bw, bh * float(l) / 4.0), Color("5e7358"), 1.0)
		draw_rect(Rect2(p + Vector2(bw * 0.38, 0), Vector2(bw * 0.24, bh)), Color("e4d3a2"))
		draw_rect(Rect2(p, Vector2(bw, bh)), Color("2f3d2c"), false, 1.0)

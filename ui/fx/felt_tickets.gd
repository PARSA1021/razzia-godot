extends Control
## v45 prototype: what paid me this round, laid on the felt as the house's own slips. The cause goes down first, then every relic
## that answered it, in the order the engine fired them, then the momentum it gave. Each slip arrives the way its kind works:
## muscle and duel relics are slapped down, money relics slide across like a pushed chip, information is laid down quietly.
## The slips stay until the round's momentum lands, then go to my seat together. Nothing here waits or takes input.
const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")
const PAPER := Color("e9dfc6")
const INK := Color("2a2018")
const MAX_SLIPS := 6

var u := 1.0
var _slips: Array = []


func _init() -> void:
	name = "FeltTickets"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func count() -> int:
	return _slips.size()


## gesture: "slam" | "slide" | "lay". from: a global point the slip comes from (the relic tray, the venue), INF = straight down.
func add_slip(icon: Texture2D, title: String, value: String, gesture: String, from: Vector2, still: bool) -> void:
	if _slips.size() >= MAX_SLIPS:
		return
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var first := _slips.is_empty()
	var sb := W.sb(PAPER.darkened(0.16) if first else PAPER, T.BRASS, 1, 3, Vector4(8, 3, 11, 3))
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = int(4.0 * u)
	sb.shadow_offset = Vector2(1, 3) * u
	p.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(7.0 * u))
	p.add_child(hb)
	if icon != null:
		var tile := PanelContainer.new()                  # the relic's own gold mark on a dark tile, as everywhere else in the game
		tile.add_theme_stylebox_override("panel", W.sb(INK, T.BRASS, 1, 3, Vector4(3, 3, 3, 3)))
		tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tile.add_child(W.icon_rect(icon, Vector2(24, 24) * u, T.GOLD))
		hb.add_child(tile)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -1)
	hb.add_child(vb)
	vb.add_child(W.label(title, int(round(maxf(T.MIN_SCREEN_PX, 13.0 * u))), INK, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
	if value != "":
		vb.add_child(W.label(value, int(round(maxf(T.MIN_SCREEN_PX, 18.0 * u))), Color("7a1f22") if value.begins_with("-") else Color("1c5a3c"), "money", HORIZONTAL_ALIGNMENT_LEFT, 800))
	add_child(p)
	p.size = p.get_combined_minimum_size()
	p.pivot_offset = p.size * 0.5
	_slips.append(p)
	_arrange(still)
	var to: Vector2 = p.get_meta("at")
	p.position = to
	p.rotation = p.get_meta("rot")
	var n := _slips.size() - 1
	if still:
		return
	var tw := p.create_tween().set_parallel(true)
	match gesture:
		"slam":
			p.scale = Vector2(1.7, 1.7)
			p.modulate.a = 0.0
			tw.tween_property(p, "modulate:a", 1.0, 0.05)
			tw.tween_property(p, "scale", Vector2.ONE, Settings.dur(0.13) + 0.001).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.chain().tween_callback(func(): Audio.play_pitched("card_slam", 0.95 + 0.07 * float(n), 0.0))
		"slide":
			p.position = (from - global_position - p.size * 0.5) if from != Vector2.INF else to + Vector2(0, -60.0 * u)
			p.rotation = -0.25
			_move(p, to, 0.24)
			tw.tween_property(p, "rotation", float(p.get_meta("rot")), Settings.dur(0.24) + 0.001).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			Audio.play_combo("chip_clink", n * 2)
		_:
			p.modulate.a = 0.0
			p.position = to - Vector2(0, 14.0 * u)
			tw.tween_property(p, "modulate:a", 1.0, Settings.dur(0.14) + 0.001)
			_move(p, to, 0.18)
			Audio.play_pitched("page", 1.0 + 0.05 * float(n), 0.0)


## One row, centred. A row too long for the table breaks into two, so no slip covers another's figure; only a lane too narrow even
## for that lets them overlap.
func _arrange(still: bool) -> void:
	var gap := 8.0 * u
	var total := -gap
	for p in _slips:
		total += p.size.x + gap
	var rows: Array = [_slips]
	if total > size.x and _slips.size() > 2:
		var half := ceili(float(_slips.size()) / 2.0)
		rows = [_slips.slice(0, half), _slips.slice(half)]
	var n := 0
	for ri in range(rows.size()):
		var row: Array = rows[ri]
		var rw := -gap
		var rh := 0.0
		for p in row:
			rw += p.size.x + gap
			rh = maxf(rh, p.size.y)
		var squeeze := 0.0
		if rw > size.x and row.size() > 1:
			squeeze = (rw - size.x) / float(row.size() - 1)
			rw = size.x
		var x := (size.x - rw) * 0.5
		var cy := size.y * 0.5 + (float(ri) - float(rows.size() - 1) * 0.5) * (rh + 3.0 * u)
		for p in row:
			var to := Vector2(x, cy - p.size.y * 0.5 + (0.0 if rows.size() > 1 else (3.0 if n % 2 else -3.0) * u))
			var had: bool = p.has_meta("at")
			var was = p.get_meta("at") if had else to
			p.set_meta("at", to)
			p.set_meta("rot", deg_to_rad([-1.6, 1.2, -0.8, 1.7, -1.3, 0.9][n % 6]) * (0.5 if rows.size() > 1 else 1.0))
			if still:
				p.position = to
				p.rotation = p.get_meta("rot")
			elif had and was != to:
				_move(p, to, 0.12)
			x += p.size.x + gap - squeeze
			n += 1


## One mover per slip: a slip still on its way when the row makes room heads for its new place, not the old one.
func _move(p: Control, to: Vector2, sec: float) -> void:
	var old = p.get_meta("mv") if p.has_meta("mv") else null
	if old != null and old.is_valid():
		old.kill()
	var mv := p.create_tween()
	p.set_meta("mv", mv)
	mv.tween_property(p, "position", to, Settings.dur(sec) + 0.001).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## The free part of the table changed (the negotiation frame came or went): the row takes its new place at once.
func rearrange() -> void:
	_arrange(true)


## All of it goes to my seat, and this control with it.
func sweep(to_global: Vector2, still: bool, hold: float = 0.0) -> void:
	var mine := _slips
	_slips = []
	if still or mine.is_empty() or not is_inside_tree():
		if hold > 0.0 and is_inside_tree() and not mine.is_empty():
			get_tree().create_timer(hold).timeout.connect(queue_free)         # reduced motion: readable, then gone
		else:
			queue_free()
		return
	var to := to_global - global_position
	for p0 in mine:
		if p0.has_meta("mv") and p0.get_meta("mv").is_valid():
			p0.get_meta("mv").custom_step(9.0)
	var d := Settings.dur(0.26) + 0.001
	var tw := create_tween()
	tw.tween_interval(maxf(0.001, Settings.dur(hold)))
	for i in range(mine.size()):
		var p: Control = mine[i]
		var at := float(i) * 0.03
		(tw if i == 0 else tw.parallel()).tween_property(p, "position", to - p.size * 0.5, d).set_delay(at).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(p, "scale", Vector2(0.35, 0.35), d).set_delay(at).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(p, "modulate:a", 0.0, d * 0.4).set_delay(at + d * 0.6)
	tw.tween_callback(queue_free)

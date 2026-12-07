extends Control
## 1920s Chicago Extra Newspaper Headline Banner (Syndicate/Relic Mode).
## Brief, skippable vintage front-page stamp that announces a round-wide special rule.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")

signal finished

var _done := false


func play_headline(round_num: int, title_text: String, desc_text: String, u: float = 1.0) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 55

	# Soft backdrop dim so the vintage newspaper headline pops cleanly off the board
	var bg_dim := ColorRect.new()
	bg_dim.color = Color(0, 0, 0, 0.56)
	bg_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg_dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("ece2c6fa")
	sb.border_color = Color("1e160d")
	sb.set_border_width_all(maxi(2, int(4.0 * u)))
	sb.set_corner_radius_all(int(6.0 * u))
	sb.content_margin_left = 28.0 * u
	sb.content_margin_right = 28.0 * u
	sb.content_margin_top = 18.0 * u
	sb.content_margin_bottom = 20.0 * u
	sb.shadow_color = Color(0, 0, 0, 0.72)
	sb.shadow_size = int(18.0 * u)
	card.add_theme_stylebox_override("panel", sb)
	card.custom_minimum_size = Vector2(minf(680.0 * u, (get_viewport_rect().size.x if is_inside_tree() else 1280.0) - 48.0 * u), 0)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", int(6 * u))
	card.add_child(vb)

	var mast := W.label("★  THE CHICAGO EXTRA  ·  ROUND %02d  ★" % round_num, int(13 * u), Color("4a321a"), "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	mast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(mast)

	var rule1 := ColorRect.new()
	rule1.color = Color("1e160d")
	rule1.custom_minimum_size = Vector2(0, maxf(2.0, 2.5 * u))
	rule1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(rule1)

	var hl := W.label(title_text, int(30 * u), Color("160e08"), "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD
	hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hl)

	var sub := W.label(desc_text, int(16 * u), Color("3c2414"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sub)

	var rule2 := ColorRect.new()
	rule2.color = Color("7a1c14")
	rule2.custom_minimum_size = Vector2(0, maxf(2.0, 2.0 * u))
	rule2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(rule2)

	var dismiss_hint := W.label(tr("클릭 / Space 로 바로 닫기"), int(12 * u), Color("5c4228"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	dismiss_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(dismiss_hint)

	Audio.play("stamp")
	# Comfortable reading duration (3.4s real-time, never halved to a blur; always instant-skippable on click/Space)
	var hold := 0.0 if Settings.reduce_motion else 3.4
	if hold <= 0.0:
		await get_tree().create_timer(1.8, false).timeout
		_finish()
		return

	card.pivot_offset = card.custom_minimum_size / 2.0
	card.scale = Vector2(1.22, 1.22)
	card.rotation = deg_to_rad(-4.5)
	card.modulate.a = 0.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2.ONE, Settings.dur(0.18)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "rotation", deg_to_rad(-1.5), Settings.dur(0.18))
	tw.tween_property(card, "modulate:a", 1.0, Settings.dur(0.12))
	await tw.finished
	if _done or not is_inside_tree():
		return
	await get_tree().create_timer(hold, false).timeout
	if _done or not is_inside_tree():
		return
	var tw2 := create_tween()
	tw2.tween_property(card, "modulate:a", 0.0, Settings.dur(0.22))
	await tw2.finished
	_finish()


func _input(event: InputEvent) -> void:
	if _done:
		return
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed) or event.is_action_pressed("ui_accept") or event.is_action_pressed("skip_anim"):
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()


extends Control
## HeadlineBanner — Screen (4) 라운드 이벤트 배너
## Built on ModalFrame (MEDIUM, vintage cream newspaper styling):
## - Strict VBox layout inside Content: [Masthead | HSeparator | Headline | HSeparator | Rule Callout | Body]
##   so separator lines NEVER cross or strike through the headline text.
## - Single Footer Primary button ("확인 [Space]" / "확인 (A)") with adaptive InputPrompt inside the button;
##   Esc / B continue to dismiss as silent shortcuts without duplicate close controls.
## - BLACKOUT_REVERSE uses crisp 24px die-face SVGs in RichTextLabel (never broken Unicode □).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")

signal finished

var _done := false
var _frame: ModalFrame = null


func _make_ink_sep() -> HSeparator:
	var sep := HSeparator.new()
	var sb := StyleBoxLine.new()
	sb.color = Color("1f170e")
	sb.thickness = 2
	sep.add_theme_stylebox_override("separator", sb)
	sep.custom_minimum_size = Vector2(0, 6)
	return sep


func play_headline(round_num: int, title_text: String, desc_text: String, u: float = 1.0, headline_id: String = "") -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var sc := u * Settings.ui_scale
	# allow_cancel_close = true (Esc/B shortcut works), show_close_button = false (no duplicate top-right X!)
	_frame = ModalFrame.create(ModalFrame.SizePreset.MEDIUM, true, false)
	_frame.cream_newspaper_style = true
	_frame.stack_owner = self
	_frame.close_requested.connect(_finish)
	add_child(_frame)
	_frame.configure("", "", u)
	_frame.set_header_visible(false)

	var body := _frame.body_box
	body.add_theme_constant_override("separation", int(round(12.0 * sc)))

	# 1. Newspaper Masthead
	var masthead := W.label(
		"THE CHICAGO EXTRA  ·  %s" % T.round_label(round_num),
		int(round(maxf(13.0, 15.0 * sc))),
		Color("4a321a"), "title", HORIZONTAL_ALIGNMENT_CENTER, 800
	)
	body.add_child(masthead)

	# 2. Top rule (explicit VBox sibling — never crosses text!)
	body.add_child(_make_ink_sep())

	# 3. Bold Headline
	var hl := W.label(
		KoreanWrap.wrap_text(title_text),
		int(round(maxf(22.0, 28.0 * sc))),
		Color("160e08"), "display", HORIZONTAL_ALIGNMENT_CENTER, 800
	)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hl)

	# 4. Bottom rule
	body.add_child(_make_ink_sep())

	# 5. Visual rule callout for dice inversion (BLACKOUT_REVERSE) using crisp die SVGs (ZERO Unicode □!)
	if headline_id == "BLACKOUT_REVERSE" or "1↔6" in desc_text:
		var rule_box := PanelContainer.new()
		rule_box.add_theme_stylebox_override("panel", W.sb(Color("1f170e"), Color("7a1c14"), 2, 6, Vector4(16, 10, 16, 10)))
		var rtl := RichTextLabel.new()
		rtl.bbcode_enabled = true
		rtl.fit_content = true
		rtl.scroll_active = false
		rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rtl.add_theme_font_override("normal_font", T.font("ui", 800))
		rtl.add_theme_font_size_override("normal_font_size", int(round(maxf(18.0, 20.0 * sc))))
		rtl.add_theme_color_override("default_color", T.GOLD)
		var dpx := int(round(maxf(20.0, 24.0 * sc)))
		rtl.text = "[center]%s ↔ %s     %s ↔ %s     %s ↔ %s[/center]" % [
			T.die_bbcode(1, dpx), T.die_bbcode(6, dpx),
			T.die_bbcode(2, dpx), T.die_bbcode(5, dpx),
			T.die_bbcode(3, dpx), T.die_bbcode(4, dpx),
		]
		rule_box.add_child(rtl)
		body.add_child(rule_box)

	# 6. Body Description
	var sub := W.label(
		KoreanWrap.wrap_text(desc_text),
		int(round(maxf(15.0, 16.0 * sc))),
		Color("3a2414"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 700
	)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(sub)

	# Footer: SINGLE Primary dismiss button containing adaptive input prompt ("확인 [Space]" / "확인 (A)")
	var ok_btn := W.button(tr("확인"), "primary", int(round(maxf(15.0, 16.0 * sc))), Vector2(160.0 * sc, 46.0))
	InputPrompt.bind_button(ok_btn, tr("확인"), "confirm_btn")
	ok_btn.pressed.connect(_finish)
	_frame.footer_right.add_child(ok_btn)
	_frame.refresh_layout()
	W.arm_focus(ok_btn, 0.15)

	Audio.play("stamp")

	if Settings.headline_auto_close:
		var hold := 2.0 if Settings.reduce_motion else 3.0
		await get_tree().create_timer(hold, false).timeout
		if not _done and is_inside_tree():
			_finish()


func _input(event: InputEvent) -> void:
	if _done or not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed:
		_finish()
	elif event is InputEventScreenTouch and event.pressed:
		_finish()
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("skip_anim"):
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	if _frame != null and is_instance_valid(_frame):
		_frame.play_close_and_free()
	queue_free()

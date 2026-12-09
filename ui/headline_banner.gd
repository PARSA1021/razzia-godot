extends Control
## HeadlineBanner — Screen (4) 라운드 이벤트 배너
## Built on ModalFrame (MEDIUM, vintage cream newspaper styling) so all 6 modals share one system
## while preserving the distinct newspaper front-page feel.
## - Uses unified T.round_label(round_num) synced with HUD.
## - Visualizes key rules (e.g. BLACKOUT_REVERSE dice inversion ⚀↔⚅) at body size.
## - Adaptive InputPrompt close cue + optional 3.0s auto-close (Settings.headline_auto_close).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")

signal finished

var _done := false
var _frame: ModalFrame = null


func play_headline(round_num: int, title_text: String, desc_text: String, u: float = 1.0, headline_id: String = "") -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 64

	var sc := u * Settings.ui_scale
	_frame = ModalFrame.create(ModalFrame.SizePreset.MEDIUM, true)
	_frame.cream_newspaper_style = true
	_frame.close_requested.connect(_finish)
	add_child(_frame)
	_frame.configure(
		"THE CHICAGO EXTRA  ·  %s" % T.round_label(round_num),
		"",
		u
	)

	var body := _frame.body_box
	var hl := W.label(title_text, int(round(maxf(24.0, 28.0 * sc))), Color("160e08"), "display", HORIZONTAL_ALIGNMENT_CENTER, 800)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hl)

	# Visual rule callout for dice inversion (BLACKOUT_REVERSE) at full body prominence
	if headline_id == "BLACKOUT_REVERSE" or "1↔6" in desc_text:
		var rule_box := PanelContainer.new()
		rule_box.add_theme_stylebox_override("panel", W.sb(Color("1f170e"), Color("7a1c14"), 2, 6, Vector4(16, 10, 16, 10)))
		var dice_lbl := W.label("⚀ ↔ ⚅     ⚁ ↔ ⚄     ⚂ ↔ ⚃", int(round(maxf(22.0, 26.0 * sc))), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
		rule_box.add_child(dice_lbl)
		body.add_child(rule_box)

	var sub := W.label(desc_text, int(round(maxf(15.0, 16.0 * sc))), Color("3a2414"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(sub)

	# Footer: Adaptive InputPrompt (left) + single Primary dismiss button (right)
	_frame.footer_left.add_child(InputPrompt.make("confirm", tr("닫기"), 12))
	var ok_btn := W.button(tr("확인"), "primary", int(round(maxf(15.0, 16.0 * sc))), Vector2(130.0 * sc, 44.0))
	ok_btn.pressed.connect(_finish)
	_frame.footer_right.add_child(ok_btn)
	W.arm_focus(ok_btn, 0.15)

	Audio.play("stamp")

	if Settings.headline_auto_close:
		var hold := 2.0 if Settings.reduce_motion else 3.0
		await get_tree().create_timer(hold, false).timeout
		if not _done and is_inside_tree():
			_finish()


func _input(event: InputEvent) -> void:
	if _done:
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

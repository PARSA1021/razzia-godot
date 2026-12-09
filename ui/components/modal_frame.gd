extends Control
class_name ModalFrame
## Unified Modal Shell for all 6 Razzia modal/overlay screens:
## - 2 standardized widths: LARGE (80% viewport, max 1100px) / MEDIUM (60% viewport, max 820px)
## - Height: fits content up to 90% of viewport height (respecting safe area + 24px margin); ONLY body scrolls.
## - Uniform full-viewport scrim rgba(0, 0, 0, 0.6) at high z_index (60+) covering every table card & hand.
## - Fixed structure: [Header: Title + Subtitle + HeaderToastSlot + Icon Close + InputPrompt] [Scrollable Body] [Footer: Left Secondary · Right Primary].
## - 0.2s open/close animation (fade-only when Settings.reduce_motion is true).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")

enum SizePreset { MEDIUM, LARGE }

signal close_requested
signal tab_step(delta: int)

@export var size_preset: SizePreset = SizePreset.LARGE
@export var allow_cancel_close: bool = true
@export var cream_newspaper_style: bool = false

@onready var scrim: ColorRect = $Scrim
@onready var safe_margin: MarginContainer = $SafeMargin
@onready var center_box: CenterContainer = $SafeMargin/Center
@onready var panel: PanelContainer = $SafeMargin/Center/Panel
@onready var header_row: HBoxContainer = $SafeMargin/Center/Panel/Root/Header
@onready var title_label: Label = $SafeMargin/Center/Panel/Root/Header/TitleCol/Title
@onready var subtitle_label: Label = $SafeMargin/Center/Panel/Root/Header/TitleCol/Subtitle
@onready var header_right: HBoxContainer = $SafeMargin/Center/Panel/Root/Header/RightSlot
@onready var header_toast_slot: VBoxContainer = $SafeMargin/Center/Panel/Root/HeaderToastSlot
@onready var close_btn: Button = $SafeMargin/Center/Panel/Root/Header/CloseWrap/CloseBtn
@onready var close_prompt_host: Control = $SafeMargin/Center/Panel/Root/Header/CloseWrap/PromptHost
@onready var body_scroll: ScrollContainer = $SafeMargin/Center/Panel/Root/BodyWrap/BodyScroll
@onready var body_box: VBoxContainer = $SafeMargin/Center/Panel/Root/BodyWrap/BodyScroll/Body
@onready var scroll_fade: ColorRect = $SafeMargin/Center/Panel/Root/BodyWrap/ScrollFade
@onready var footer_rule: ColorRect = $SafeMargin/Center/Panel/Root/FooterRule
@onready var footer_row: HBoxContainer = $SafeMargin/Center/Panel/Root/Footer
@onready var footer_left: HBoxContainer = $SafeMargin/Center/Panel/Root/Footer/LeftActions
@onready var footer_right: HBoxContainer = $SafeMargin/Center/Panel/Root/Footer/RightActions

var _closing := false
var _u := 1.0


static func create(p_size: SizePreset = SizePreset.LARGE, p_allow_close: bool = true) -> ModalFrame:
	var mf: ModalFrame = preload("res://ui/components/ModalFrame.tscn").instantiate()
	mf.size_preset = p_size
	mf.allow_cancel_close = p_allow_close
	return mf


func _ready() -> void:
	if theme == null:
		theme = T.app_theme()
	z_index = 62
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.color = Color(0.0, 0.0, 0.0, 0.60)
	add_to_group("active_modals")
	_apply_panel_style()
	close_btn.visible = allow_cancel_close
	close_prompt_host.visible = allow_cancel_close
	if allow_cancel_close:
		close_btn.icon = T.system_icon("close")
		close_btn.text = ""
		close_btn.expand_icon = true
		close_btn.tooltip_text = T.t("닫기")
		W.set_kind(close_btn, "secondary", 14)
		close_btn.custom_minimum_size = Vector2(44, 44)
		close_btn.pressed.connect(func(): close_requested.emit())
		var pr := InputPrompt.make("close", "", 12)
		close_prompt_host.add_child(pr)
	body_scroll.get_v_scroll_bar().value_changed.connect(func(_v): _update_scroll_fade())
	body_box.resized.connect(_fit_to_viewport)
	resized.connect(_fit_to_viewport)
	_fit_to_viewport()
	_play_open_anim()


func configure(title_txt: String, subtitle_txt: String = "", u: float = 1.0) -> void:
	_u = u * Settings.ui_scale
	if not is_node_ready():
		ready.connect(func(): configure(title_txt, subtitle_txt, u), CONNECT_ONE_SHOT)
		return
	var title_px := int(round(maxf(20.0, 24.0 * _u)))
	var sub_px := int(round(maxf(12.0, 14.0 * _u)))
	title_label.text = title_txt
	title_label.add_theme_font_override("font", T.font("display", 800))
	title_label.add_theme_font_size_override("font_size", title_px)
	title_label.add_theme_color_override("font_color", Color("1a120a") if cream_newspaper_style else T.GOLD)
	subtitle_label.visible = subtitle_txt != ""
	subtitle_label.text = subtitle_txt
	subtitle_label.add_theme_font_override("font", T.font("ui", 600))
	subtitle_label.add_theme_font_size_override("font_size", sub_px)
	subtitle_label.add_theme_color_override("font_color", Color("4a321a") if cream_newspaper_style else T.TEXT_DIM)
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_panel_style()
	_fit_to_viewport()


func set_footer_visible(v: bool) -> void:
	if is_node_ready():
		footer_rule.visible = v
		footer_row.visible = v


func _apply_panel_style() -> void:
	if not is_node_ready():
		return
	if cream_newspaper_style:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("efe6ccfa")
		sb.border_color = Color("1f170e")
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 24
		sb.content_margin_right = 24
		sb.content_margin_top = 18
		sb.content_margin_bottom = 18
		sb.shadow_color = Color(0, 0, 0, 0.72)
		sb.shadow_size = 18
		panel.add_theme_stylebox_override("panel", sb)
	else:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("12100ef8")
		sb.border_color = T.FRAME_MUTED
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 22
		sb.content_margin_right = 22
		sb.content_margin_top = 16
		sb.content_margin_bottom = 16
		sb.shadow_color = Color(0, 0, 0, 0.72)
		sb.shadow_size = 18
		panel.add_theme_stylebox_override("panel", sb)


func _safe_insets() -> Vector4:
	var pad := 24.0
	var vp := get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		return Vector4(pad, pad, pad, pad)
	var sa := DisplayServer.get_display_safe_area()
	var win_sz := DisplayServer.window_get_size()
	if sa.size.x > 0 and win_sz.x > 0 and win_sz.y > 0:
		var sx := vp.x / float(win_sz.x)
		var sy := vp.y / float(win_sz.y)
		var l := maxf(pad, float(sa.position.x) * sx)
		var t := maxf(pad, float(sa.position.y) * sy)
		var r := maxf(pad, float(win_sz.x - sa.end.x) * sx)
		var b := maxf(pad, float(win_sz.y - sa.end.y) * sy)
		return Vector4(l, t, r, b)
	return Vector4(pad, pad, pad, pad)


func _fit_to_viewport() -> void:
	if not is_node_ready():
		return
	var vp := size if (size.x > 10.0 and size.y > 10.0) else get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		return
	var ins := _safe_insets()
	safe_margin.add_theme_constant_override("margin_left", int(ins.x))
	safe_margin.add_theme_constant_override("margin_top", int(ins.y))
	safe_margin.add_theme_constant_override("margin_right", int(ins.z))
	safe_margin.add_theme_constant_override("margin_bottom", int(ins.w))

	var avail_w := maxf(280.0, vp.x - ins.x - ins.z)
	var avail_h := maxf(260.0, vp.y - ins.y - ins.w)
	var target_w := minf(avail_w, minf(vp.x * 0.80, 1100.0)) if size_preset == SizePreset.LARGE else minf(avail_w, minf(vp.x * 0.60, 820.0))
	# On narrow 4:3 / portrait viewports allow wider fill so cards stay spacious
	if vp.x <= 1080.0:
		target_w = minf(avail_w, vp.x * (0.92 if size_preset == SizePreset.LARGE else 0.80))
	var max_h := minf(avail_h, vp.y * 0.90)
	panel.custom_minimum_size = Vector2(target_w, 0.0)

	# Cap ScrollContainer height so header + footer stay pinned and modal never exceeds 90% viewport height
	var chrome_h := 130.0
	if header_row.size.y > 10.0:
		chrome_h = header_row.size.y + header_toast_slot.size.y + (footer_row.size.y + 16.0 if footer_row.visible else 0.0) + 56.0
	var max_body_h := maxf(120.0, max_h - chrome_h)
	var want_body_h := body_box.get_combined_minimum_size().y
	body_scroll.custom_minimum_size = Vector2(0.0, minf(max_body_h, maxf(80.0, want_body_h + 6.0)))
	_update_scroll_fade()


func _update_scroll_fade() -> void:
	if not is_node_ready():
		return
	var sb := body_scroll.get_v_scroll_bar()
	var scrollable := sb.max_value > sb.page + 4.0 and (sb.value + sb.page) < (sb.max_value - 4.0)
	scroll_fade.visible = scrollable


func _play_open_anim() -> void:
	if Settings.reduce_motion:
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.2)
		return
	modulate.a = 0.0
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.96, 0.96)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func play_close_and_free() -> void:
	if _closing:
		return
	_closing = true
	if not is_inside_tree():
		queue_free()
		return
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.16)
	tw.finished.connect(queue_free)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if allow_cancel_close and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_requested.emit()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_LEFT_SHOULDER:
			get_viewport().set_input_as_handled()
			tab_step.emit(-1)
		elif event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
			get_viewport().set_input_as_handled()
			tab_step.emit(1)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_Q:
			tab_step.emit(-1)
		elif event.keycode == KEY_E:
			tab_step.emit(1)


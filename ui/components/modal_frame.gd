extends Control
class_name ModalFrame
## Unified Modal Shell for all 6 Razzia modal/overlay screens:
## ModalLayer (CanvasLayer, layer = 10) -> Overlay -> Scrim + SafeArea -> Center -> Frame (clip_contents = true)
##   -> Layout (VBoxContainer): Header | HeaderToastSlot | HeaderSep | Body (ScrollContainer) -> Content | FooterSep | Footer
##
## Key guarantees:
## - ZERO intermediate non-Container wrapper around Body: Body (ScrollContainer) sits directly in Layout.
## - Body.custom_minimum_size.y is computed directly from Content.get_combined_minimum_size().y capped at
##   (90% viewport height - chrome) and recomputed on Content/viewport changes so Frame NEVER collapses or leaks.
## - Registers with ModalStack autoload so only the top modal + one scrim are visible at any time.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")

enum SizePreset { MEDIUM, LARGE }

signal close_requested
signal tab_step(delta: int)

@export var size_preset: SizePreset = SizePreset.LARGE
@export var allow_cancel_close: bool = true
@export var show_close_button: bool = true
@export var cream_newspaper_style: bool = false
@export var manage_stack: bool = true

@onready var modal_layer: CanvasLayer = $ModalLayer
@onready var overlay: Control = $ModalLayer/Overlay
@onready var scrim: ColorRect = $ModalLayer/Overlay/Scrim
@onready var safe_margin: MarginContainer = $ModalLayer/Overlay/SafeArea
@onready var center_box: CenterContainer = $ModalLayer/Overlay/SafeArea/Center
@onready var panel: PanelContainer = $ModalLayer/Overlay/SafeArea/Center/Frame
@onready var layout_box: VBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout
@onready var header_row: HBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header
@onready var title_col: VBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header/TitleCol
@onready var title_label: Label = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header/TitleCol/Title
@onready var subtitle_label: Label = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header/TitleCol/Subtitle
@onready var header_right: HBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header/RightSlot
@onready var close_wrap: HBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header/CloseWrap
@onready var close_btn: Button = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header/CloseWrap/CloseBtn
@onready var close_prompt_host: Control = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header/CloseWrap/PromptHost
@onready var header_toast_slot: VBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/HeaderToastSlot
@onready var header_sep: HSeparator = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/HeaderSep
@onready var body_scroll: ScrollContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Body
@onready var body_box: VBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Body/Content
@onready var footer_sep: HSeparator = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/FooterSep
@onready var footer_row: HBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Footer
@onready var footer_left: HBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Footer/LeftActions
@onready var footer_right: HBoxContainer = $ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Footer/RightActions

var stack_owner: Control = null
var _closing := false
var _u := 1.0
var _fit_queued := false
var _last_body_h := -1.0
var max_body_h_now := -1.0          # the tallest the body may be right now (screens that fit content instead of scrolling read it)


static func create(p_size: SizePreset = SizePreset.LARGE, p_allow_close: bool = true, p_show_close_btn: bool = true) -> ModalFrame:
	var mf: ModalFrame = preload("res://ui/components/ModalFrame.tscn").instantiate()
	mf.size_preset = p_size
	mf.allow_cancel_close = p_allow_close
	mf.show_close_button = p_show_close_btn and p_allow_close
	return mf


func _ready() -> void:
	if theme == null:
		theme = T.app_theme()
	overlay.theme = theme
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.color = Color(0.0, 0.0, 0.0, 0.60)
	panel.clip_contents = true
	body_scroll.clip_contents = true
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_to_group("active_modals")
	_apply_panel_style()
	_setup_close_controls()

	body_box.resized.connect(_schedule_fit)
	body_box.minimum_size_changed.connect(_schedule_fit)
	header_row.minimum_size_changed.connect(_schedule_fit)
	footer_row.minimum_size_changed.connect(_schedule_fit)
	header_toast_slot.child_order_changed.connect(_on_toast_slot_changed)
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_schedule_fit):
		vp.size_changed.connect(_schedule_fit)

	if manage_stack:
		var ms := _modal_stack()
		if ms != null:
			ms.call("push", stack_owner if stack_owner != null else self)

	modal_layer.visible = is_visible_in_tree()
	_fit_to_viewport()
	_schedule_fit()
	_play_open_anim()


func _exit_tree() -> void:
	if manage_stack:
		var ms := _modal_stack()
		if ms != null:
			ms.call("pop", stack_owner if stack_owner != null else self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and modal_layer != null:
		modal_layer.visible = is_visible_in_tree()
		if modal_layer.visible:
			_schedule_fit()


func _modal_stack() -> Node:
	return get_tree().root.get_node_or_null("ModalStack") if is_inside_tree() else null


func _setup_close_controls() -> void:
	var vis := allow_cancel_close and show_close_button
	close_wrap.visible = vis
	close_btn.visible = vis
	close_prompt_host.visible = vis
	if vis:
		close_btn.icon = T.system_icon("close")
		close_btn.text = ""
		close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		close_btn.expand_icon = true
		close_btn.tooltip_text = T.t("닫기")
		W.set_kind(close_btn, "secondary", 14)
		# Give the 24px monochrome close icon generous room inside the 44x44 touch target
		for st_name in ["normal", "hover", "pressed", "focus", "disabled"]:
			var orig := close_btn.get_theme_stylebox(st_name)
			if orig is StyleBoxFlat:
				var cp := (orig as StyleBoxFlat).duplicate() as StyleBoxFlat
				cp.content_margin_left = 10.0
				cp.content_margin_right = 10.0
				cp.content_margin_top = 10.0
				cp.content_margin_bottom = 10.0
				close_btn.add_theme_stylebox_override(st_name, cp)
		close_btn.custom_minimum_size = Vector2(44, 44)
		if not close_btn.pressed.is_connected(_on_close_btn):
			close_btn.pressed.connect(_on_close_btn)
		for c in close_prompt_host.get_children():
			c.queue_free()
		close_prompt_host.add_child(InputPrompt.make("close", "", 12))


func _on_close_btn() -> void:
	close_requested.emit()


func try_cancel_close() -> bool:
	if not allow_cancel_close:
		return false
	close_requested.emit()
	return true


func get_toast_slot() -> VBoxContainer:
	return header_toast_slot


func _on_toast_slot_changed() -> void:
	if not is_node_ready():
		return
	var has_items := false
	for c in header_toast_slot.get_children():
		if not c.is_queued_for_deletion():
			has_items = true
			break
	header_toast_slot.visible = has_items
	_schedule_fit()


func set_peek_hidden(hidden: bool) -> void:
	if not is_node_ready():
		return
	overlay.modulate.a = 0.04 if hidden else 1.0
	scrim.visible = not hidden


func configure(title_txt: String, subtitle_txt: String = "", u: float = 1.0) -> void:
	_u = u * Settings.ui_scale
	if not is_node_ready():
		ready.connect(func(): configure(title_txt, subtitle_txt, u), CONNECT_ONE_SHOT)
		return
	var title_px := int(round(maxf(18.0, 22.0 * _u)))
	var sub_px := int(round(maxf(12.0, 14.0 * _u)))
	title_label.text = KoreanWrap.wrap_text(title_txt)
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_override("font", T.font("display", 800))
	title_label.add_theme_font_size_override("font_size", title_px)
	title_label.add_theme_color_override("font_color", T.WALNUT if cream_newspaper_style else T.GOLD)
	subtitle_label.visible = subtitle_txt != ""
	subtitle_label.text = KoreanWrap.wrap_text(subtitle_txt)
	subtitle_label.add_theme_font_override("font", T.font("ui", 600))
	subtitle_label.add_theme_font_size_override("font_size", sub_px)
	subtitle_label.add_theme_color_override("font_color", Color("4a321a") if cream_newspaper_style else T.TEXT_DIM)
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_panel_style()
	_setup_close_controls()
	_schedule_fit()


func set_footer_visible(v: bool) -> void:
	if is_node_ready():
		footer_sep.visible = v
		footer_row.visible = v
		_schedule_fit()


func set_header_visible(v: bool) -> void:
	if is_node_ready():
		header_row.visible = v
		header_sep.visible = v
		_schedule_fit()


func refresh_layout() -> void:
	_fit_to_viewport()
	_schedule_fit()


func _apply_panel_style() -> void:
	if not is_node_ready():
		return
	var sep_col := T.BG_PANEL_2 if cream_newspaper_style else T.FRAME_MUTED
	var sep_sb := StyleBoxLine.new()
	sep_sb.color = Color(sep_col, 0.55)
	sep_sb.thickness = 1
	header_sep.add_theme_stylebox_override("separator", sep_sb)
	footer_sep.add_theme_stylebox_override("separator", sep_sb)

	if cream_newspaper_style:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(T.IVORY, 0.98)
		sb.border_color = T.BG_PANEL_2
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
		# v33: the room's material — walnut with a brass rim and a fine inner rule, Art Deco corners (drawn below)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(T.WALNUT, 0.98)
		sb.border_color = Color(T.BRASS, 0.85)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 24
		sb.content_margin_right = 24
		sb.content_margin_top = 18
		sb.content_margin_bottom = 16
		sb.shadow_color = Color(0, 0, 0, 0.75)
		sb.shadow_size = 22
		sb.anti_aliasing = true
		panel.add_theme_stylebox_override("panel", sb)
		sep_sb.color = Color(T.BRASS, 0.35)
		if not panel.draw.is_connected(_draw_frame):
			panel.draw.connect(_draw_frame)
		panel.queue_redraw()


## v33: a fine inner rule and stepped Art Deco corners on the walnut frame (the same corners as the duel stage).
func _draw_frame() -> void:
	if cream_newspaper_style or panel == null:
		return
	var sz := panel.size
	if sz.x < 80.0 or sz.y < 60.0:
		return
	# a soft lamp-light from the top: the frame is a lit object in a dark room
	var top := Color(T.GOLD, 0.05)
	panel.draw_polygon(PackedVector2Array([Vector2(2, 2), Vector2(sz.x - 2, 2), Vector2(sz.x - 2, minf(140.0, sz.y * 0.35)), Vector2(2, minf(140.0, sz.y * 0.35))]),
		PackedColorArray([top, top, Color(T.GOLD, 0.0), Color(T.GOLD, 0.0)]))
	panel.draw_rect(Rect2(7, 7, sz.x - 14, sz.y - 14), Color(T.GOLD, 0.16), false, 1.0)
	W.draw_deco_corners(panel, sz, Color(T.BRASS, 0.8), 18.0, 9.0, true, 1.6)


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


func _schedule_fit() -> void:
	if _fit_queued or not is_inside_tree():
		return
	_fit_queued = true
	_run_deferred_fit.call_deferred()


func _run_deferred_fit() -> void:
	_fit_queued = false
	if is_instance_valid(self) and is_inside_tree():
		_fit_to_viewport()


func _fit_to_viewport() -> void:
	if not is_node_ready():
		return
	var vp := get_viewport_rect().size
	if vp.x < 10.0 or vp.y < 10.0:
		vp = size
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
	if vp.x <= 1080.0:
		target_w = minf(avail_w, vp.x * (0.92 if size_preset == SizePreset.LARGE else 0.80))
	target_w = floorf(target_w)
	if absf(panel.custom_minimum_size.x - target_w) > 0.5:
		panel.custom_minimum_size = Vector2(target_w, 0.0)

	# Compute exact vertical chrome inside Frame so Body expands cleanly to fit Content up to 90% viewport height
	var max_frame_h := minf(avail_h, vp.y * 0.90)
	var sb := panel.get_theme_stylebox("panel")
	var pad_v := 36.0
	if sb != null:
		pad_v = sb.content_margin_top + sb.content_margin_bottom + 4.0

	var sep_px := float(layout_box.get_theme_constant("separation"))
	var vis_count := 0
	var chrome_h := pad_v
	for ch in layout_box.get_children():
		if ch is Control and ch.visible:
			vis_count += 1
			if ch != body_scroll:
				chrome_h += maxf((ch as Control).get_combined_minimum_size().y, (ch as Control).size.y)
	chrome_h += sep_px * float(maxi(0, vis_count - 1))

	var max_body_h := maxf(80.0, floorf(max_frame_h - chrome_h))
	max_body_h_now = max_body_h
	var want_body_h := ceilf(body_box.get_combined_minimum_size().y) + 4.0
	var body_h := clampf(want_body_h, minf(48.0, max_body_h), max_body_h)
	if absf(_last_body_h - body_h) > 1.0 or absf(body_scroll.custom_minimum_size.y - body_h) > 1.0:
		_last_body_h = body_h
		body_scroll.custom_minimum_size = Vector2(0.0, body_h)


func _play_open_anim() -> void:
	if Settings.reduce_motion:
		overlay.modulate.a = 0.0
		create_tween().tween_property(overlay, "modulate:a", 1.0, 0.2)
		return
	overlay.modulate.a = 0.0
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.96, 0.96)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(overlay, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func play_close_and_free() -> void:
	if _closing:
		return
	_closing = true
	if not is_inside_tree():
		queue_free()
		return
	var tw := create_tween()
	tw.tween_property(overlay, "modulate:a", 0.0, 0.16)
	tw.finished.connect(queue_free)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not modal_layer.visible:
		return
	var ms := _modal_stack()
	if ms != null and not bool(ms.call("is_top", stack_owner if stack_owner != null else self)):
		return
	if allow_cancel_close and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_requested.emit()
	elif event.is_action_pressed("tab_prev") and not (event is InputEventKey and event.echo):
		get_viewport().set_input_as_handled()      # v19: one action for Q and LB (was two raw checks)
		tab_step.emit(-1)
	elif event.is_action_pressed("tab_next") and not (event is InputEventKey and event.echo):
		get_viewport().set_input_as_handled()
		tab_step.emit(1)

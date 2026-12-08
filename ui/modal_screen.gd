extends Control
## Shared base class for full-screen Art Deco modal overlays (Help, Records & Codex, Game Summary).
## Centralizes backdrop dim, Deco frame, responsive sizing, controller focus restoration, ESC close, and tabs.

signal closed

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")

var _panel: PanelContainer
var _pages: Array = []
var _tabs: VBoxContainer
var _prev_focus: Control = null
var _portrait_tall := true


func _enter_tree() -> void:
	var vp := get_viewport()
	if vp != null:
		_prev_focus = vp.gui_get_focus_owner()


func _build_shell(dim_alpha: float = 0.86) -> VBoxContainer:
	Audio.play("panel_open")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.015, 0.01, dim_alpha)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", W.deco(Color("15110cf8"), T.GOLD, Vector4(30, 22, 30, 22), 1.0))
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_panel.add_child(v)
	resized.connect(_fit)
	return v


func _build_header(parent: VBoxContainer, title_text: String, title_px: int = 30) -> Dictionary:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	var title := W.label(title_text, title_px, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var x := W.button("X", "secondary", 22, Vector2(48, 44))
	x.pressed.connect(close)
	head.add_child(x)
	parent.add_child(head)
	return {"row": head, "title": title, "close": x}


func _build_close_button(parent: VBoxContainer) -> Button:
	var cb := W.button("닫기", "primary", 18, Vector2(0, 48))
	cb.add_theme_font_override("font", T.font("ui", 800))
	cb.pressed.connect(close)
	parent.add_child(cb)
	return cb


func _fit() -> void:
	if _panel == null or not is_instance_valid(_panel):
		return
	var max_h := (680.0 if size.x > size.y else 1240.0) if _portrait_tall else 680.0
	_panel.custom_minimum_size = Vector2(maxf(280.0, minf(980.0, size.x - 40.0)), maxf(300.0, minf(max_h, size.y - 40.0)))


func close() -> void:
	closed.emit()
	var back := _prev_focus
	if back != null and is_instance_valid(back) and back.is_visible_in_tree() and back.focus_mode != Control.FOCUS_NONE:
		back.grab_focus.call_deferred()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _section(text: String) -> Label:
	return W.label(text, 18, T.GOLD_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)


func tab_count() -> int:
	return _pages.size()


func select_tab(i: int) -> void:
	(_tabs.get_meta("select") as Callable).call(i)


extends Control
## Shown when the player tries to buy a relic with all slots full: pick one relic to sell, the trade happens at once.
##
##   const SwapDialog = preload("res://ui/relic_swap_dialog.gd")
##   var res := RelicManager.buy_relic(state, pid, relic_id)
##   if res.get("reason", "") == "SLOTS_FULL":
##       var dlg := SwapDialog.new()
##       add_child(dlg)
##       dlg.swapped.connect(func(_result): refresh_shop())
##       dlg.open(state, pid, relic_id)
##
## Uses the project's own theme and fonts. Touch, mouse, keyboard and gamepad (ui_cancel closes).

signal swapped(result: Dictionary)
signal cancelled

const RelicManager = preload("res://engine/relic_manager.gd")
const Settings = preload("res://ui/settings.gd")
const T = preload("res://ui/tokens.gd")

const INK := T.BG_PANEL
const ROW := T.BG_PANEL_2
const BRASS := T.BRASS
const PAPER := T.IVORY
const MUTED := T.WARM_GRAY
const GAIN := T.OK
const COST := Color("e39a78")

var _state: Dictionary
var _pid := ""
var _buy_id := ""
var _panel: PanelContainer
var _list: VBoxContainer
var _error: Label


func open(state: Dictionary, pid: String, buy_id: String) -> void:
	_state = state
	_pid = pid
	_buy_id = buy_id
	_build()
	_layout.call_deferred()


static func money(v: int) -> String:
	var digits := str(absi(v))
	var out := ""
	for i in range(digits.length()):
		if i > 0 and (digits.length() - i) % 3 == 0:
			out += ","
		out += digits[i]
	return ("-$" if v < 0 else "$") + out


func _box(bg: Color, border: Color, width: int, pad: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(width)
	b.set_corner_radius_all(4)
	b.set_content_margin_all(pad)
	return b


func _label(text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _desc(relic: Dictionary) -> String:
	return str(relic.get("desc_en" if Settings.language == "en" else "desc", ""))


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _box(INK, BRASS, 2, 18))
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)

	var buying: Dictionary = RelicManager.get_definition(_buy_id)
	col.add_child(_label(T.t("유물 칸이 가득 찼어요"), 24, BRASS))
	col.add_child(_label(T.t("새 유물: %s. 하나를 팔아야 살 수 있어요. 팔 유물을 고르세요.") % RelicManager.display_name(_buy_id), 16, PAPER))
	var buy_desc := _label(_desc(buying), 14, MUTED)
	buy_desc.name = "BuyDesc"
	col.add_child(buy_desc)

	# No scroll area (project rule): at most 5 rows; on a short screen the descriptions fold away instead
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	col.add_child(_list)
	var first: Button = null
	for opt in RelicManager.get_swap_options(_state, _pid, _buy_id):
		var b := _row(opt)
		_list.add_child(b)
		if first == null and not b.disabled:
			first = b

	_error = _label("", 14, COST)
	_error.visible = false
	col.add_child(_error)

	var cancel := Button.new()
	cancel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
	cancel.text = T.t("그대로 두기")
	cancel.custom_minimum_size.y = 48
	cancel.add_theme_font_size_override("font_size", 16)
	cancel.pressed.connect(_cancel)
	col.add_child(cancel)
	(first if first != null else cancel).grab_focus()


func _row(opt: Dictionary) -> Button:
	var rid := str(opt["id"])
	var ok: bool = bool(opt["canSwap"])
	var b := Button.new()
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
	b.disabled = not ok
	b.add_theme_stylebox_override("normal", _box(ROW, ROW, 2, 12))
	b.add_theme_stylebox_override("hover", _box(ROW.lightened(0.06), BRASS.darkened(0.3), 2, 12))
	b.add_theme_stylebox_override("pressed", _box(ROW.darkened(0.2), BRASS, 2, 12))
	b.add_theme_stylebox_override("focus", preload("res://ui/widgets.gd").focus_ring(12))
	b.add_theme_stylebox_override("disabled", _box(ROW.darkened(0.3), ROW.darkened(0.3), 2, 12))
	b.pressed.connect(_choose.bind(rid))

	var m := MarginContainer.new()
	m.name = "Body"
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 12)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var h := HBoxContainer.new()
	h.name = "HBox"
	h.add_theme_constant_override("separation", 14)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(h)
	var left := VBoxContainer.new()
	left.name = "Left"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(left)
	left.add_child(_label(RelicManager.display_name(rid), 18, PAPER if ok else MUTED))
	var d := _label(_desc(RelicManager.get_definition(rid)), 14, MUTED)
	d.name = "Desc"
	left.add_child(d)

	var net: int = int(opt["netCost"])
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 116
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(right)
	var lines := [
		_label(T.t("판매 %s") % money(int(opt["refund"])), 14, GAIN),
		_label((T.t("추가 %s") if net >= 0 else T.t("거스름 %s")) % money(absi(net)), 16, PAPER if ok else COST),
	]
	if not ok:
		lines.append(_label(T.t("현금 부족"), 14, COST))
	for l in lines:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		right.add_child(l)
	return b


## Fits phones (portrait/landscape), Steam Deck and desktop without scrolling: when the rows do not fit the screen,
## the relic descriptions fold away (names and prices stay), then the rows shrink to their minimum.
func _layout() -> void:
	if _panel == null or not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	var w := minf(vp.x - 24.0, 600.0)
	_panel.custom_minimum_size.x = w
	for fold in [false, true]:
		for b in _list.get_children():
			b.get_node("Body/HBox/Left/Desc").visible = not fold
		var buy_desc := _panel.find_child("BuyDesc", true, false)
		if buy_desc != null:
			buy_desc.visible = not fold
		_panel.size = Vector2(w, 0)
		for pass_i in range(2):
			await get_tree().process_frame
			if not is_instance_valid(_panel):
				return
			for b in _list.get_children():
				b.custom_minimum_size.y = maxf(52.0 if fold else 64.0, b.get_node("Body").get_combined_minimum_size().y)
		await get_tree().process_frame
		if _panel.get_combined_minimum_size().y <= vp.y - 24.0:
			break
	_panel.size = Vector2(w, 0)
	_panel.position = ((vp - _panel.get_combined_minimum_size()) * 0.5).floor()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _panel != null:
		_layout.call_deferred()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()


func _choose(sell_id: String) -> void:
	var res := RelicManager.swap_relic(_state, _pid, sell_id, _buy_id)
	if bool(res.get("ok", false)):
		swapped.emit(res)
		queue_free()
	else:
		_error.text = RelicManager.reason_text(str(res.get("reason", "")))
		_error.visible = true
		_layout.call_deferred()


func _cancel() -> void:
	cancelled.emit()
	queue_free()

extends Control
## v27: "이 유물을 살까요?" — a purchase in the black market is asked once before the money leaves (playtest request).
## Shows what you get, what it costs and what is left after. Touch, mouse, keyboard and gamepad: the BUY button has focus,
## ui_cancel (Esc / B) backs out. The black market opens it on a CanvasLayer above its own ModalFrame.

signal confirmed
signal cancelled

const RelicManager = preload("res://engine/relic_manager.gd")
const Settings = preload("res://ui/settings.gd")
const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")

var _panel: PanelContainer
var _buy: Button


func open(relic_id: String, price: int, money_now: int) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", W.sb(Color("17120e"), T.GOLD, 2, 10, Vector4(22, 18, 22, 18)))
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_panel.add_child(col)

	var q := W.label(T.t("이 유물을 살까요?"), 22, T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	col.add_child(q)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 10)
	var ico: Texture2D = T.relic_icon(relic_id)
	if ico != null:
		head.add_child(W.icon_rect(ico, Vector2(34, 34), T.GOLD))
	head.add_child(W.label(RelicManager.display_name(relic_id), 20, Color("fff2d6"), "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
	col.add_child(head)
	var def: Dictionary = RelicManager.get_definition(relic_id)
	var desc := W.label(KoreanWrap.wrap_text(T.t(str(def.get("desc_en" if Settings.language == "en" else "desc", "")))), 15, Color("d8ccb4"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 500)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 360
	col.add_child(desc)

	var money_row := HBoxContainer.new()
	money_row.alignment = BoxContainer.ALIGNMENT_CENTER
	money_row.add_theme_constant_override("separation", 18)
	money_row.add_child(_fact(T.t("가격"), T.money(price), Color("e39a78")))
	money_row.add_child(_fact(T.t("지금"), T.money(money_now), Color("eee2cb")))
	money_row.add_child(_fact(T.t("구매 후"), T.money(money_now - price), T.GOLD))
	col.add_child(money_row)

	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 12)
	var no := W.button(T.t("그만두기"), "secondary", 16, Vector2(150, 48))
	no.pressed.connect(_cancel)
	_buy = W.button(T.t("사기 · %s") % T.money(price), "primary", 17, Vector2(190, 48))
	_buy.pressed.connect(_ok)
	btns.add_child(no)
	btns.add_child(_buy)
	col.add_child(btns)
	no.focus_neighbor_right = no.get_path_to(_buy)
	_buy.focus_neighbor_left = _buy.get_path_to(no)
	_layout.call_deferred()
	_buy.grab_focus.call_deferred()


func _fact(label: String, value: String, col: Color) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.add_child(W.label(label, 12, Color("ab9c84"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 600))
	v.add_child(W.label(value, 20, col, "money", HORIZONTAL_ALIGNMENT_CENTER, 800))
	return v


func _layout() -> void:
	if _panel == null or not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	# portrait draws everything at ~0.6x (content scale 720 wide): the dialog grows to stay readable there
	var k := 1.45 if vp.y > vp.x else 1.0
	var w := minf((vp.x - 24.0) / k, 520.0)
	_panel.custom_minimum_size.x = w
	_panel.size = Vector2(w, 0)
	await get_tree().process_frame
	if not is_instance_valid(_panel):
		return
	_panel.size = Vector2(w, 0)
	var sz := _panel.get_combined_minimum_size().max(_panel.size)
	_panel.pivot_offset = Vector2.ZERO
	_panel.scale = Vector2(k, k)
	_panel.position = ((vp - sz * k) * 0.5).floor()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _panel != null:
		_layout.call_deferred()


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_cancel()


func _ok() -> void:
	confirmed.emit()
	queue_free()


func _cancel() -> void:
	cancelled.emit()
	queue_free()

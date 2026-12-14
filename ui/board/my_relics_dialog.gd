extends Control
## v27: "내 유물" — every relic I own, at a glance: icon, name, what it does, what it has done this game.
## Opened from my own chip (its relic icons) or the "내 유물" chip at the head of the status tray (playtest: "which relics
## did I buy?" was hard to answer). Read only. Touch, mouse, keyboard and gamepad (ui_cancel or the button closes).

signal closed

const RelicManager = preload("res://engine/relic_manager.gd")
const Settings = preload("res://ui/settings.gd")
const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")

var _panel: PanelContainer
var _close: Button


func open(state: Dictionary, pid: String) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", W.sb(Color("17120e"), T.GOLD, 2, 10, Vector4(20, 16, 20, 16)))
	add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)

	var relics: Array = RelicManager.get_player_relics(state, pid)
	var slots := RelicManager.max_slots(state)
	col.add_child(W.label(T.t("내 유물  %d / %d") % [relics.size(), slots], 22, T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800))
	if relics.is_empty():
		var e := W.label(KoreanWrap.wrap_text(T.t("아직 유물이 없어요. 라운드가 끝나면 열리는 암시장에서 살 수 있어요.")), 15, Color("d8ccb4"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 500)
		e.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(e)
	var total := 0
	for r in relics:
		var rid := str(r.get("id", ""))
		var st: Dictionary = RelicManager.get_relic_stats(state, pid, rid)
		total += int(st.get("amount", 0))
		col.add_child(_row(r, rid, st))
	if total > 0:
		col.add_child(W.label(T.t("이번 게임 유물 수익 합계 +%s") % T.money(total), 14, T.OK, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
	_close = W.button(T.t("닫기"), "primary", 16, Vector2(160, 46))
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.pressed.connect(_done)
	col.add_child(_close)
	_layout.call_deferred()
	_close.grab_focus.call_deferred()


func _row(r: Dictionary, rid: String, st: Dictionary) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", W.sb(Color("221b14"), Color(T.BRASS, 0.55), 1, 8, Vector4(12, 8, 12, 8)))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	pc.add_child(hb)
	var ico: Texture2D = T.relic_icon(rid)
	if ico != null:
		var ir := W.icon_rect(ico, Vector2(36, 36), T.GOLD)
		ir.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(ir)
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	hb.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var nm := W.label(RelicManager.display_name(rid), 17, Color("fff2d6"), "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	var amt := int(st.get("amount", 0))
	var trig := int(st.get("triggers", 0))
	var stat := ""
	if amt >= 1000:
		stat = "+" + T.money(amt)
	elif trig > 0:
		stat = T.t("%d번 발동") % trig
	if stat != "":
		top.add_child(W.label(stat, 14, T.OK, "money" if amt >= 1000 else "ui", HORIZONTAL_ALIGNMENT_RIGHT, 800))
	vb.add_child(top)
	var d := W.label(KoreanWrap.wrap_text(T.t(str(r.get("desc_en" if Settings.language == "en" else "desc", "")))), 13, Color("c9bda6"), "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(d)
	return pc


func _layout() -> void:
	if _panel == null or not is_inside_tree():
		return
	var vp := get_viewport_rect().size
	# portrait draws everything at ~0.6x (content scale 720 wide): the dialog grows to stay readable there
	var k := 1.45 if vp.y > vp.x else 1.0
	var w := minf((vp.x - 24.0) / k, 560.0)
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
		_done()


func _done() -> void:
	closed.emit()
	queue_free()

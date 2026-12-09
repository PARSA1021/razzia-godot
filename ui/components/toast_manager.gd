extends VBoxContainer
class_name ToastManager
## Dedicated non-blocking toast stack:
## - Never floats over the middle of the table, shop prices, or buttons.
## - On table: positioned in the dedicated top-center zone right beneath the status chip row.
## - When a ModalFrame is open: routes to the active modal's HeaderToastSlot automatically.
## - Max 3 stacked toasts vertically (+ "+N개 더" overflow badge), 2.5s default hold, coalesces consecutive income events.
## - Strictly mouse_filter = IGNORE (never intercepts clicks or focus).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")

const MAX_VISIBLE := 3
const DEFAULT_HOLD := 2.5

var _entries: Array = []   # [{id, text, amount, count, is_income, expires_at}]
var _seq := 0
var _overflow_count := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 5)
	z_index = 68


func push(text: String, sec: float = DEFAULT_HOLD, income_amount: int = 0) -> void:
	var clean := text.strip_edges()
	if clean == "":
		return
	# Coalesce consecutive income toasts into one summary ("유물 보너스 N건 +$X")
	if income_amount > 0:
		for e in _entries:
			if bool(e.get("is_income", false)):
				e["count"] = int(e["count"]) + 1
				e["amount"] = int(e["amount"]) + income_amount
				e["text"] = T.t("유물 보너스 %d건 %s") % [int(e["count"]), T.money_signed(int(e["amount"]))]
				_schedule_expire(int(e["id"]), sec)
				_rebuild()
				return
	if _entries.size() >= MAX_VISIBLE:
		_overflow_count += 1
		_rebuild()
		return
	_seq += 1
	var eid := _seq
	_entries.append({
		"id": eid,
		"text": clean,
		"amount": income_amount,
		"count": 1,
		"is_income": income_amount > 0,
	})
	_schedule_expire(eid, sec)
	_rebuild()


func clear_all() -> void:
	_entries.clear()
	_overflow_count = 0
	_rebuild()


func _schedule_expire(eid: int, sec: float) -> void:
	if not is_inside_tree():
		return
	var hold := clampf(sec, 1.5, 4.0)
	get_tree().create_timer(hold, true, false, true).timeout.connect(func():
		for i in range(_entries.size() - 1, -1, -1):
			if int(_entries[i]["id"]) == eid:
				_entries.remove_at(i)
				if _overflow_count > 0:
					_overflow_count -= 1
				_rebuild()
				break)


func _target_host() -> VBoxContainer:
	if is_inside_tree():
		var modals := get_tree().get_nodes_in_group("active_modals")
		for i in range(modals.size() - 1, -1, -1):
			var m = modals[i]
			if is_instance_valid(m) and m.is_visible_in_tree() and m.has_node("SafeMargin/Center/Panel/Root/HeaderToastSlot"):
				return m.get_node("SafeMargin/Center/Panel/Root/HeaderToastSlot") as VBoxContainer
	return self


func _rebuild() -> void:
	# Clear both self and any active modal header toast slots before drawing into the current target
	for c in get_children():
		c.queue_free()
	if is_inside_tree():
		for m in get_tree().get_nodes_in_group("active_modals"):
			if is_instance_valid(m) and m.has_node("SafeMargin/Center/Panel/Root/HeaderToastSlot"):
				var slot := m.get_node("SafeMargin/Center/Panel/Root/HeaderToastSlot")
				for sc in slot.get_children():
					sc.queue_free()
	var host := _target_host()
	for e in _entries:
		var pill := PanelContainer.new()
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var is_inc := bool(e.get("is_income", false))
		pill.add_theme_stylebox_override("panel", W.sb(Color("141210eb"), T.OK if is_inc else T.FRAME_MUTED, 1, 6, Vector4(14, 5, 14, 5)))
		var lbl := W.label(str(e["text"]), int(T.MIN_SCREEN_PX + 1), T.OK if is_inc else T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(lbl)
		host.add_child(pill)
	if _overflow_count > 0:
		var more := W.label(T.t("+%d개 더") % _overflow_count, int(T.MIN_SCREEN_PX), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
		more.mouse_filter = Control.MOUSE_FILTER_IGNORE
		host.add_child(more)


extends Node
## ModalStack autoload: manages every open modal/overlay so at most ONE modal + ONE scrim
## is ever visible at a time. Opening a child modal (e.g. Result -> Game Summary) hides the
## lower modal without losing state; closing pops the stack and restores visibility & focus.

signal stack_changed(depth: int)

var _stack: Array[Dictionary] = []   # [{node: Control, prev_focus: Control}]


func push(modal: Control) -> void:
	if modal == null or not is_instance_valid(modal):
		return
	_prune_invalid()
	# Deduplicate if already registered
	for entry in _stack:
		if entry["node"] == modal:
			_sync_visibility()
			return
	var prev_focus: Control = null
	var vp := get_viewport()
	if vp != null:
		prev_focus = vp.gui_get_focus_owner()
	_stack.append({"node": modal, "prev_focus": prev_focus})
	if not modal.tree_exiting.is_connected(_on_modal_exiting.bind(modal)):
		modal.tree_exiting.connect(_on_modal_exiting.bind(modal), CONNECT_ONE_SHOT)
	_sync_visibility()
	stack_changed.emit(_stack.size())


func pop(modal: Control = null) -> void:
	_prune_invalid()
	if _stack.is_empty():
		return
	var removed: Dictionary = {}
	if modal == null:
		removed = _stack.pop_back()
	else:
		for i in range(_stack.size() - 1, -1, -1):
			if _stack[i]["node"] == modal:
				removed = _stack[i]
				_stack.remove_at(i)
				break
	_sync_visibility()
	if not removed.is_empty():
		var pf = removed.get("prev_focus", null)
		if pf != null and is_instance_valid(pf) and pf is Control:
			var c := pf as Control
			if c.is_inside_tree() and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE:
				c.grab_focus.call_deferred()
	stack_changed.emit(_stack.size())


func top() -> Control:
	_prune_invalid()
	if _stack.is_empty():
		return null
	return _stack[_stack.size() - 1]["node"]


func is_top(modal: Control) -> bool:
	return top() == modal


func depth() -> int:
	_prune_invalid()
	return _stack.size()


func clear() -> void:
	_stack.clear()
	stack_changed.emit(0)


func _on_modal_exiting(modal: Control) -> void:
	pop(modal)


func _prune_invalid() -> void:
	for i in range(_stack.size() - 1, -1, -1):
		var n = _stack[i].get("node", null)
		if n == null or not is_instance_valid(n) or n.is_queued_for_deletion():
			_stack.remove_at(i)


func _sync_visibility() -> void:
	var n := _stack.size()
	for i in range(n):
		var node: Control = _stack[i]["node"]
		if is_instance_valid(node):
			var is_active := (i == n - 1)
			node.visible = is_active
			if node.has_method("_on_modal_stack_state"):
				node.call("_on_modal_stack_state", is_active)


func _unhandled_input(event: InputEvent) -> void:
	if _stack.is_empty():
		return
	if event.is_action_pressed("ui_cancel"):
		var cur := top()
		if cur != null and is_instance_valid(cur) and cur.is_visible_in_tree():
			if cur.has_method("try_cancel_close") and bool(cur.call("try_cancel_close")):
				get_viewport().set_input_as_handled()


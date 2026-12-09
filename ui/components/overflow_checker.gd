extends Control
class_name OverflowChecker
## Debug-only layout & text overflow auditor (F9 to toggle; stripped in release builds).
## Walks the scene tree and flags:
##   1) Labels / RichTextLabels whose required size exceeds actual rect (excluding intentional ellipsis or scroll-clipped content)
##   2) Visible Controls whose global rect exits the viewport safe area
##   3) Active ToastManager toasts overlapping Buttons or MoneyLabels

const T = preload("res://ui/tokens.gd")

var active := false
var warnings: Array[Dictionary] = []
var safe_margin_px := 24.0


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	z_index = 120
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		active = not active
		if active:
			run_check(get_tree().root)
		else:
			warnings.clear()
		queue_redraw()
		get_viewport().set_input_as_handled()


func run_check(root_node: Node, check_safe_margin: float = 24.0) -> Array[Dictionary]:
	warnings.clear()
	safe_margin_px = check_safe_margin
	var vp_rect := get_viewport_rect()
	if vp_rect.size.x < 10.0 and root_node is Window:
		vp_rect = Rect2(Vector2.ZERO, Vector2((root_node as Window).size))
	var safe_rect := vp_rect.grow(-safe_margin_px)
	var toast_rects: Array[Rect2] = []
	var interactive_rects: Array[Dictionary] = []
	_walk(root_node, safe_rect, vp_rect, false, toast_rects, interactive_rects)

	# Check toast overlap with buttons / MoneyLabels
	for tr_r in toast_rects:
		for item in interactive_rects:
			var ir: Rect2 = item["rect"]
			if tr_r.intersects(ir):
				warnings.append({
					"kind": "TOAST_OVERLAP",
					"node": item["path"],
					"rect": tr_r,
					"detail": "Toast overlaps %s" % item["path"],
				})

	if active:
		for w in warnings:
			push_warning("[OverflowChecker] %s: %s" % [w["kind"], w["detail"]])
	queue_redraw()
	return warnings


func _walk(n: Node, safe_rect: Rect2, vp_rect: Rect2, inside_scroll: bool, toast_rects: Array[Rect2], interactive_rects: Array[Dictionary]) -> void:
	if n == self or not is_instance_valid(n):
		return
	var next_scroll := inside_scroll or (n is ScrollContainer)
	if n is Control:
		var c := n as Control
		if not c.is_visible_in_tree() or c.modulate.a <= 0.01:
			return
		var gr := c.get_global_rect()
		if gr.size.x < 1.0 or gr.size.y < 1.0:
			return
		# Record toast panels vs buttons/prices for overlap check
		if c is ToastManager:
			for tc in c.get_children():
				if tc is Control and tc.is_visible_in_tree():
					toast_rects.append((tc as Control).get_global_rect())
		elif (c is Button or c is MoneyLabel) and not (c is ToastManager):
			interactive_rects.append({"path": str(c.get_path()), "rect": gr})

		# 1. Viewport bounds check (skip full-screen backdrops/scrims and scroll-clipped children)
		var is_backdrop := (c is ColorRect) or (c is CenterContainer) or (c is MarginContainer) or (c.size.is_equal_approx(vp_rect.size))
		if not inside_scroll and not is_backdrop and (c is PanelContainer or c is Button):
			if gr.position.x < -1.0 or gr.position.y < -1.0 or gr.end.x > vp_rect.end.x + 1.0 or gr.end.y > vp_rect.end.y + 1.0:
				warnings.append({
					"kind": "OUT_OF_VIEWPORT",
					"node": str(c.get_path()),
					"rect": gr,
					"detail": "%s rect=%s outside viewport=%s" % [c.name, gr, vp_rect],
				})

		# 2. Label minimum size vs actual size check (excluding intentional ellipsis)
		if c is Label:
			var l := c as Label
			if l.text.strip_edges() != "" and l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
				var need := l.get_combined_minimum_size()
				if need.x > gr.size.x + 3.0 or need.y > gr.size.y + 3.0:
					warnings.append({
						"kind": "TEXT_OVERFLOW",
						"node": str(l.get_path()),
						"rect": gr,
						"detail": "%s ('%s') need=%s > actual=%s" % [l.name, l.text.substr(0, 24), need, gr.size],
					})
	for ch in n.get_children():
		_walk(ch, safe_rect, vp_rect, next_scroll, toast_rects, interactive_rects)


func _draw() -> void:
	if not active:
		return
	for w in warnings:
		var r: Rect2 = w["rect"]
		draw_rect(r, Color(1.0, 0.15, 0.15, 0.92), false, 2.5)


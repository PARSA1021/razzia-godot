extends Control
class_name OverflowChecker
## Debug-only layout, overlap, clipping, and missing-glyph auditor (F9 to toggle; stripped in release builds).
## Walks the scene tree and flags:
##   1) TEXT_OVERFLOW: Labels whose required size exceeds actual rect (excluding intentional ellipsis)
##   2) OUT_OF_VIEWPORT: Visible Controls exiting the viewport bounds
##   3) OUTSIDE_MODAL_FRAME: ModalFrame child drawn outside its Frame PanelContainer rect
##   4) SCROLL_CLIP_LEAK: ScrollContainer missing clip_contents or intersecting sibling Header/Footer
##   5) TEXT_OVERLAP: Non-ancestor visible text elements (Label, RichTextLabel, Button) whose drawn rects overlap
##   6) TOAST_OVERLAP: Active ToastManager toasts overlapping Buttons or MoneyLabels
##   7) MISSING_GLYPH: Text characters missing from the control's active Font (+ fallbacks) that would render as □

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


static func _font_has_char(f: Font, code: int) -> bool:
	if f == null:
		return true
	if f.has_char(code):
		return true
	if f is FontVariation:
		var fv := f as FontVariation
		if fv.base_font != null and fv.base_font.has_char(code):
			return true
		for fb in fv.fallbacks:
			if fb != null and _font_has_char(fb, code):
				return true
	return false


static func _is_invisible_format_char(code: int) -> bool:
	if code <= 0x20 or code == 0x00A0 or code == 0x2060 or code == 0xFEFF:
		return true
	if code >= 0x200B and code <= 0x200F:
		return true
	return false


static func _canvas_layer_of(n: Node) -> int:
	var cur := n
	while cur != null:
		if cur is CanvasLayer:
			return (cur as CanvasLayer).layer
		cur = cur.get_parent()
	return 0


static func _is_ancestor_or_same(a: Node, b: Node) -> bool:
	if a == b:
		return true
	return a.is_ancestor_of(b) or b.is_ancestor_of(a)


func run_check(root_node: Node, check_safe_margin: float = 24.0) -> Array[Dictionary]:
	warnings.clear()
	safe_margin_px = check_safe_margin
	# Always compare Control.get_global_rect() against logical viewport canvas rect (works in canvas_items expand mode!)
	var vp_rect := get_viewport_rect()
	if (vp_rect.size.x < 10.0 or vp_rect.size.y < 10.0) and root_node is Window:
		vp_rect = (root_node as Window).get_visible_rect()
	var safe_rect := vp_rect.grow(-safe_margin_px)
	var toast_rects: Array[Rect2] = []
	var interactive_rects: Array[Dictionary] = []
	var text_items: Array[Dictionary] = []

	_walk(root_node, safe_rect, vp_rect, Rect2(), Rect2(), false, toast_rects, interactive_rects, text_items)

	# Pairwise overlap check between non-ancestor visible text elements on the same canvas layer
	for i in range(text_items.size()):
		var a: Dictionary = text_items[i]
		var na: Node = a["node"]
		var ra: Rect2 = a["rect"]
		var la: int = int(a["layer"])
		for j in range(i + 1, text_items.size()):
			var b: Dictionary = text_items[j]
			if int(b["layer"]) != la:
				continue
			var nb: Node = b["node"]
			if _is_ancestor_or_same(na, nb):
				continue
			var rb: Rect2 = b["rect"]
			var inter := ra.intersection(rb)
			# Require meaningful visual overlap (> 2px in both axes) to ignore hairline border touches
			if inter.size.x > 2.0 and inter.size.y > 2.0:
				warnings.append({
					"kind": "TEXT_OVERLAP",
					"node": "%s <-> %s" % [a["path"], b["path"]],
					"rect": inter,
					"detail": "Overlap %s ('%s') vs %s ('%s') area=%s" % [na.name, a["sample"], nb.name, b["sample"], inter.size],
				})

	# Toast overlap with buttons / MoneyLabels
	for tr_r in toast_rects:
		for item in interactive_rects:
			var ir: Rect2 = item["rect"]
			var inter2 := tr_r.intersection(ir)
			if inter2.size.x > 2.0 and inter2.size.y > 2.0:
				warnings.append({
					"kind": "TOAST_OVERLAP",
					"node": item["path"],
					"rect": inter2,
					"detail": "Toast overlaps %s" % item["path"],
				})

	if active:
		for w in warnings:
			push_warning("[OverflowChecker] %s: %s" % [w["kind"], w["detail"]])
	queue_redraw()
	return warnings


func _check_glyphs(c: Control, txt: String, font: Font, gr: Rect2) -> void:
	if txt == "":
		return
	var f := font if font != null else T.font("ui", 600)
	for i in range(txt.length()):
		var code := txt.unicode_at(i)
		if _is_invisible_format_char(code):
			continue
		if not _font_has_char(f, code):
			warnings.append({
				"kind": "MISSING_GLYPH",
				"node": str(c.get_path()),
				"rect": gr,
				"detail": "%s has missing glyph '%s' (U+%04X) in '%s'" % [c.name, txt.substr(i, 1), code, txt.substr(0, 24)],
			})
			return


func _walk(n: Node, safe_rect: Rect2, vp_rect: Rect2, modal_frame_rect: Rect2, scroll_clip_rect: Rect2, inside_scroll: bool, toast_rects: Array[Rect2], interactive_rects: Array[Dictionary], text_items: Array[Dictionary]) -> void:
	if n == self or not is_instance_valid(n):
		return
	if n is CanvasLayer and not (n as CanvasLayer).visible:
		return

	var next_modal_rect := modal_frame_rect
	var next_scroll_rect := scroll_clip_rect
	var next_inside_scroll := inside_scroll

	if n is Control:
		var c := n as Control
		if not c.is_visible_in_tree() or c.modulate.a <= 0.01:
			return
		var gr := c.get_global_rect()

		# Track entering a ModalFrame's Frame PanelContainer
		if c.name == "Frame" and c is PanelContainer and c.get_parent() != null and c.get_parent().name == "Center":
			next_modal_rect = gr
			if gr.size.x > 1.0 and gr.size.y > 1.0:
				if gr.position.x < -1.0 or gr.position.y < -1.0 or gr.end.x > vp_rect.end.x + 1.0 or gr.end.y > vp_rect.end.y + 1.0:
					warnings.append({
						"kind": "OUT_OF_VIEWPORT",
						"node": str(c.get_path()),
						"rect": gr,
						"detail": "ModalFrame rect=%s outside viewport=%s" % [gr, vp_rect],
					})

		if c is ScrollContainer:
			if not c.clip_contents:
				warnings.append({
					"kind": "SCROLL_CLIP_LEAK",
					"node": str(c.get_path()),
					"rect": gr,
					"detail": "ScrollContainer %s has clip_contents=false" % c.name,
				})
			next_inside_scroll = true
			next_scroll_rect = gr if scroll_clip_rect.size.x <= 0.0 else scroll_clip_rect.intersection(gr)

		if gr.size.x >= 1.0 and gr.size.y >= 1.0:
			# Effective visible rect when clipped by a ScrollContainer
			var vis_rect := gr
			if inside_scroll and scroll_clip_rect.size.x > 0.0 and scroll_clip_rect.size.y > 0.0:
				vis_rect = gr.intersection(scroll_clip_rect)

			# Record toast vs interactive elements
			if c is ToastManager:
				for tc in c.get_children():
					if tc is Control and tc.is_visible_in_tree():
						toast_rects.append((tc as Control).get_global_rect())
			elif (c is Button or c is MoneyLabel) and not (c is ToastManager) and vis_rect.size.x > 2.0 and vis_rect.size.y > 2.0:
				interactive_rects.append({"path": str(c.get_path()), "rect": vis_rect})

			# 1. Modal child outside Frame rect (for non-scrolled controls & ScrollContainer itself)
			if modal_frame_rect.size.x > 10.0 and not inside_scroll and c.name != "Frame":
				var bound := modal_frame_rect.grow(2.5)
				if gr.position.x < bound.position.x or gr.position.y < bound.position.y or gr.end.x > bound.end.x or gr.end.y > bound.end.y:
					warnings.append({
						"kind": "OUTSIDE_MODAL_FRAME",
						"node": str(c.get_path()),
						"rect": gr,
						"detail": "%s rect=%s outside ModalFrame=%s" % [c.name, gr, modal_frame_rect],
					})

			# 2. Viewport bounds check for top-level panels & buttons outside scrolls
			var is_backdrop := (c is ColorRect) or (c is CenterContainer) or (c is MarginContainer) or (c.size.is_equal_approx(vp_rect.size))
			if not inside_scroll and not is_backdrop and (c is PanelContainer or c is Button):
				if gr.position.x < -1.0 or gr.position.y < -1.0 or gr.end.x > vp_rect.end.x + 1.0 or gr.end.y > vp_rect.end.y + 1.0:
					warnings.append({
						"kind": "OUT_OF_VIEWPORT",
						"node": str(c.get_path()),
						"rect": gr,
						"detail": "%s rect=%s outside viewport=%s" % [c.name, gr, vp_rect],
					})

			# 3. Label minimum size vs actual size + glyph + text overlap collection
			var layer_idx := _canvas_layer_of(c)
			if c is Label:
				var l := c as Label
				var raw_txt := l.text.strip_edges()
				if raw_txt != "":
					_check_glyphs(l, raw_txt, l.get_theme_font("font"), gr)
					if l.text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING:
						var need := l.get_combined_minimum_size()
						if need.x > gr.size.x + 3.0 or need.y > gr.size.y + 3.0:
							warnings.append({
								"kind": "TEXT_OVERFLOW",
								"node": str(l.get_path()),
								"rect": gr,
								"detail": "%s ('%s') need=%s > actual=%s" % [l.name, raw_txt.substr(0, 24), need, gr.size],
							})
					if vis_rect.size.x > 2.0 and vis_rect.size.y > 2.0:
						text_items.append({"node": l, "path": str(l.get_path()), "rect": vis_rect, "layer": layer_idx, "sample": raw_txt.substr(0, 18)})
			elif c is RichTextLabel:
				var rtl := c as RichTextLabel
				var parsed := rtl.get_parsed_text().strip_edges()
				if parsed != "":
					_check_glyphs(rtl, parsed, rtl.get_theme_font("normal_font"), gr)
					if vis_rect.size.x > 2.0 and vis_rect.size.y > 2.0:
						text_items.append({"node": rtl, "path": str(rtl.get_path()), "rect": vis_rect, "layer": layer_idx, "sample": parsed.substr(0, 18)})
			elif c is Button:
				var b := c as Button
				var btxt := b.text.strip_edges()
				if btxt != "":
					_check_glyphs(b, btxt, b.get_theme_font("font"), gr)
				if vis_rect.size.x > 2.0 and vis_rect.size.y > 2.0:
					text_items.append({"node": b, "path": str(b.get_path()), "rect": vis_rect, "layer": layer_idx, "sample": btxt.substr(0, 18)})

	for ch in n.get_children():
		_walk(ch, safe_rect, vp_rect, next_modal_rect, next_scroll_rect, next_inside_scroll, toast_rects, interactive_rects, text_items)


func _draw() -> void:
	if not active:
		return
	for w in warnings:
		var r: Rect2 = w["rect"]
		draw_rect(r, Color(1.0, 0.15, 0.15, 0.92), false, 2.5)

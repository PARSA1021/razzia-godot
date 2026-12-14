extends PanelContainer
class_name InputPrompt
## Device-adaptive button hint: a drawn button (keycap, round face button, PlayStation symbol, shoulder, trigger, D-pad,
## stick, Menu / View) plus an optional caption. What it shows comes from InputModeManager.GLYPHS (v19), the same table
## every inline hint reads, so a sentence and its badge can never name different buttons.
## The art is ours (gold on ink, Art Deco bevel), not any console maker's artwork: only the button's shape and letter tell
## the player which one to press. A pad we cannot identify gets words ("아래 버튼"), never guessed letters.
## Switching devices redraws in place: no node is created or freed (no flicker, focus untouched).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const IMM = preload("res://platform/input_mode_manager.gd")

@export var action_key: String = "close"   # an IMM action ("accept", "cancel", "tabs", "peek", ...) or an old alias
@export var label_suffix: String = ""
@export var font_px: int = 12

var _glyph: ButtonGlyph = null
var _lbl: Label = null


static func make(p_action: String, p_suffix: String = "", p_px: int = 12) -> InputPrompt:
	var ip := InputPrompt.new()
	ip.action_key = p_action
	ip.label_suffix = p_suffix
	ip.font_px = maxi(int(T.MIN_SCREEN_PX), p_px)
	return ip


## Kept for older callers: true when the pad in use carries PlayStation symbols.
static func is_playstation(tree: SceneTree = null) -> bool:
	var m: Node = tree.root.get_node_or_null("InputModeManager") if (tree != null and tree.root != null) else null
	return m != null and int(m.get("mode")) == IMM.Mode.GAMEPAD and int(m.get("pad_family")) == IMM.PadFamily.PLAYSTATION


## Inline form, e.g. "[Esc]", "(B)", "(×)", "(LB / RB)", "(아래 버튼)": keys in brackets, pad buttons in parentheses.
static func glyph_for(p_action: String, tree: SceneTree = null) -> String:
	var parts: Array = IMM.glyph_for_tree(tree, p_action)
	var txt := IMM.glyph_text(parts)
	var keyboard := not parts.is_empty() and str(parts[0][0]) == "key"
	if keyboard and IMM.ALIASES.get(p_action, "") == "accept" and p_action == "confirm":
		return "[%s] / %s" % [txt, T.t("클릭")]
	return ("[%s]" % txt) if keyboard else ("(%s)" % txt)


## Binds a Button's text to "<base_text> <device_glyph>" and keeps it updated on input-device switches.
static func bind_button(btn: Button, base_text: String, p_action: String) -> void:
	var apply := func():
		if is_instance_valid(btn):
			var tree := btn.get_tree() if btn.is_inside_tree() else null
			btn.text = "%s %s" % [base_text, glyph_for(p_action, tree)]
	apply.call()
	var hook := func():
		if not is_instance_valid(btn) or not btn.is_inside_tree():
			return
		apply.call()
		var imm: Node = btn.get_tree().root.get_node_or_null("InputModeManager")
		if imm != null and imm.has_signal("input_mode_changed"):
			imm.input_mode_changed.connect(func(_m: int, _d: int): apply.call())
	if btn.is_inside_tree():
		hook.call()
	else:
		btn.tree_entered.connect(hook, CONNECT_ONE_SHOT)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", W.sb(Color("191714e6"), T.FRAME_MUTED, 1, 4, Vector4(6, 2, 7, 2)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_glyph = ButtonGlyph.new()
	_glyph.px = font_px
	row.add_child(_glyph)
	_lbl = W.label("", font_px, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_lbl)
	var imm: Node = get_tree().root.get_node_or_null("InputModeManager") if is_inside_tree() else null
	if imm != null and imm.has_signal("input_mode_changed"):
		imm.input_mode_changed.connect(_on_mode_changed)
	_refresh()


func _on_mode_changed(_m: int, _dev: int) -> void:
	_refresh()


func _refresh() -> void:
	if _lbl == null:
		return
	_glyph.set_parts(IMM.glyph_for_tree(get_tree() if is_inside_tree() else null, action_key))
	_lbl.text = label_suffix
	_lbl.visible = label_suffix != ""


## Text the prompt stands for (tests, screen readers): "(A) 확인".
func plain_text() -> String:
	var g := IMM.glyph_text(_glyph.parts) if _glyph != null else ""
	return (g + " " + label_suffix).strip_edges()


## ------------------------------------------------------------------------------------------------ the drawn button

class ButtonGlyph extends Control:
	const GOLD := Color("d9b25a")
	const INK := Color("17130e")
	const CREAM := Color("efe3c4")
	var parts: Array = []
	var px := 12

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_parts(p: Array) -> void:
		if p == parts:
			return
		parts = p.duplicate(true)
		update_minimum_size()
		queue_redraw()

	func _font() -> Font:
		return T.font("ui", 700)

	func _fs() -> int:
		return int(T.fs(px, 1.5))

	func _h() -> float:
		return roundf(float(_fs()) * 1.55)

	func _part_w(p: Array) -> float:
		var h := _h()
		var cap: String = p[1]
		match str(p[0]):
			"face", "ps", "dpad", "stick":
				return h
			"menu", "view":
				return h * 1.2
			"word":
				return _font().get_string_size(T.t(cap), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs()).x + 2.0
		# key, shoulder, trigger: as wide as the caption needs
		return maxf(h, _font().get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, int(_fs() * 0.86)).x + h * 0.62)

	func _get_minimum_size() -> Vector2:
		var w := 0.0
		for i in parts.size():
			w += _part_w(parts[i]) + (4.0 if i > 0 else 0.0)
		return Vector2(w, _h())

	func _draw() -> void:
		var x := 0.0
		var h := _h()
		var y := (size.y - h) / 2.0
		for i in parts.size():
			if i > 0:
				x += 4.0
			var w := _part_w(parts[i])
			_draw_part(parts[i], Rect2(x, y, w, h))
			x += w

	func _cap(r: Rect2, txt: String, col: Color, scale := 0.86) -> void:
		var fs := int(_fs() * scale)
		var f := _font()
		var sz := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var base := r.position.y + (r.size.y + f.get_ascent(fs) - f.get_descent(fs)) / 2.0
		draw_string(f, Vector2(r.position.x + (r.size.x - sz.x) / 2.0, base), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

	func _bevel_box(r: Rect2, radius: float) -> void:
		var sb := StyleBoxFlat.new()
		sb.bg_color = INK
		sb.border_color = GOLD
		sb.set_border_width_all(1)
		sb.border_width_bottom = 2                     # a keycap's lip: the Art Deco step under the face
		sb.set_corner_radius_all(int(radius))
		sb.anti_aliasing = true
		draw_style_box(sb, r)

	func _draw_part(p: Array, r: Rect2) -> void:
		var shape: String = p[0]
		var cap: String = p[1]
		var c := r.get_center()
		var rad := r.size.y / 2.0 - 1.0
		match shape:
			"key":
				_bevel_box(r.grow(-0.5), 3)
				_cap(r, cap, CREAM)
			"shoulder", "trigger":
				_bevel_box(r.grow(-0.5), int(r.size.y / 2.0) if shape == "shoulder" else 3)
				_cap(r, cap, CREAM, 0.8)
			"face":
				draw_circle(c, rad, INK)
				draw_arc(c, rad, 0, TAU, 32, GOLD, 1.5, true)
				_cap(r, cap, CREAM)
			"ps":
				draw_circle(c, rad, INK)
				draw_arc(c, rad, 0, TAU, 32, GOLD, 1.5, true)
				var k := rad * 0.48
				match cap:
					"cross":
						draw_line(c + Vector2(-k, -k), c + Vector2(k, k), CREAM, 1.8, true)
						draw_line(c + Vector2(-k, k), c + Vector2(k, -k), CREAM, 1.8, true)
					"circle":
						draw_arc(c, k, 0, TAU, 24, CREAM, 1.8, true)
					"square":
						draw_rect(Rect2(c - Vector2(k, k) * 0.9, Vector2(k, k) * 1.8), CREAM, false, 1.8)
					"triangle":
						var pts := PackedVector2Array([c + Vector2(0, -k), c + Vector2(k * 1.05, k * 0.75), c + Vector2(-k * 1.05, k * 0.75), c + Vector2(0, -k)])
						draw_polyline(pts, CREAM, 1.8, true)
			"dpad":
				var a := r.size.y * 0.32
				var b := r.size.y * 0.13
				var col := GOLD
				draw_rect(Rect2(c.x - b, c.y - a, b * 2.0, a * 2.0), col)
				draw_rect(Rect2(c.x - a, c.y - b, a * 2.0, b * 2.0), col)
				draw_circle(c, b * 0.6, INK)
			"stick":
				draw_circle(c, rad, INK)
				draw_arc(c, rad, 0, TAU, 32, GOLD, 1.5, true)
				draw_arc(c, rad * 0.62, 0, TAU, 24, Color(GOLD, 0.7), 1.0, true)
				_cap(r, cap, CREAM, 0.7)
			"menu":
				_bevel_box(r.grow(-0.5), int(r.size.y / 2.0))
				for i in 3:
					var yy := c.y + (float(i) - 1.0) * r.size.y * 0.16
					draw_line(Vector2(c.x - r.size.y * 0.22, yy), Vector2(c.x + r.size.y * 0.22, yy), CREAM, 1.4, true)
			"view":
				_bevel_box(r.grow(-0.5), int(r.size.y / 2.0))
				var s := r.size.y * 0.26
				draw_rect(Rect2(c + Vector2(-s * 0.95, -s * 0.75), Vector2(s * 1.2, s * 1.0)), CREAM, false, 1.3)
				draw_rect(Rect2(c + Vector2(-s * 0.25, -s * 0.25), Vector2(s * 1.2, s * 1.0)), CREAM, false, 1.3)
			_:
				var fs := _fs()
				var f := _font()
				draw_string(f, Vector2(r.position.x + 1.0, r.position.y + (r.size.y + f.get_ascent(fs) - f.get_descent(fs)) / 2.0), T.t(cap), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, T.TEXT_DIM)

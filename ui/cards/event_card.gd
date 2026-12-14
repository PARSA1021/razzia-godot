extends BaseCard
class_name EventCard
## Hazard/Event card (Police Raid) inheriting Card.tscn:
## - Distinct silhouette: chamfered (cut-corner) octagonal frame + diagonal crimson/black hazard stripes.
## - Deep crimson + pitch black palette (distinct from Scarlet Alibi orange and every other venue).
## - Explicitly targets its venue with "→ VENUE NAME" + venue icon.
## - Short entrance shake + warning flash when dealt into hand (skipped if Settings.reduce_motion).

const Settings = preload("res://ui/settings.gd")

var card_data: Dictionary = {}
var die_value: int = 1
var _flash_alpha := 0.0
var _die_canvas: Control = null


func _ready() -> void:
	super._ready()
	bottom_info_bar.visible = false
	status_ribbon.visible = false
	# Transparent PanelContainer background so our custom chamfered hazard polygon renders the silhouette
	var empty_sb := StyleBoxEmpty.new()
	empty_sb.content_margin_left = 7
	empty_sb.content_margin_right = 7
	empty_sb.content_margin_top = 7
	empty_sb.content_margin_bottom = 7
	frame_panel.add_theme_stylebox_override("panel", empty_sb)
	_die_canvas = _RaidDieCorner.new()
	_die_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_die_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_corner.add_child(_die_canvas)
	if not card_data.is_empty():
		setup_event(card_data)


func setup_event(data: Dictionary) -> void:
	card_data = data
	die_value = int(data.get("dieSymbol", 1))
	var bid := str(data.get("barId", ""))
	if not is_node_ready():
		return
	set_venue_identity(bid, "→ ")
	art_texture.texture = T.art("razzia", bid)
	if _die_canvas != null:
		_die_canvas.die_value = die_value
		_die_canvas.queue_redraw()
	tooltip_text = tr("경찰 단속 → %s · 도박꾼을 쫓아내고 판돈 차지 (주사위 %d)") % [T.bar_name(bid), die_value]
	queue_redraw()


func play_entrance_alert() -> void:
	if Settings.reduce_motion or not is_inside_tree():
		return
	var base_x := position.x
	var tw := create_tween()
	tw.tween_method(func(v: float): _flash_alpha = v; queue_redraw(), 0.75, 0.0, 0.32)
	var sh := create_tween()
	sh.tween_property(self, "position:x", base_x - 5.0, 0.045)
	sh.tween_property(self, "position:x", base_x + 5.0, 0.055)
	sh.tween_property(self, "position:x", base_x - 3.0, 0.045)
	sh.tween_property(self, "position:x", base_x, 0.055)


func _refresh_visual_state() -> void:
	if not is_node_ready():
		return
	if card_state == CardState.DISABLED:
		modulate = Color(0.55, 0.55, 0.58, 0.85)
	elif sibling_dimmed and card_state != CardState.SELECTED:
		modulate = Color(0.66, 0.66, 0.68, 1.0)
	else:
		modulate = Color.WHITE
	queue_redraw()


static func chamfer_poly(r: Rect2, cut: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(r.position.x + cut, r.position.y),
		Vector2(r.end.x - cut, r.position.y),
		Vector2(r.end.x, r.position.y + cut),
		Vector2(r.end.x, r.end.y - cut),
		Vector2(r.end.x - cut, r.end.y),
		Vector2(r.position.x + cut, r.end.y),
		Vector2(r.position.x, r.end.y - cut),
		Vector2(r.position.x, r.position.y + cut),
	])


## Shared chamfered octagonal hazard-stripe frame renderer (reused by both EventCard and CardView).
static func draw_hazard_frame(ci: CanvasItem, rect: Rect2, cut: float, border_w: float, rim_col: Color, is_selected: bool, shadow_off: Vector2 = Vector2(3.0, 5.0), shadow_alpha: float = 0.56) -> void:
	var outer := chamfer_poly(rect, cut)
	# 1. Drop shadow
	ci.draw_colored_polygon(chamfer_poly(Rect2(rect.position + shadow_off, rect.size), cut), Color(0, 0, 0, shadow_alpha))
	# 2. Dark outer outline separating from green felt
	var out_ring := chamfer_poly(rect.grow(1.5), cut + 1.0)
	ci.draw_colored_polygon(out_ring, T.FRAME_OUTLINE)
	# 3. Pitch-black base
	ci.draw_colored_polygon(outer, T.RAID_BLACK)
	# 4. Diagonal crimson hazard stripes strictly clipped to the chamfered polygon
	# v22: calmer stripes - deeper red, a little translucent, so the warning frames the art instead of out-shouting
	# every other card on the table (the chamfered shape, the "경찰 단속" band and the red rim still say RAZZIA)
	var stripe_w := maxf(4.5, rect.size.x * 0.05)
	var step := stripe_w * 2.0
	var x := rect.position.x - rect.size.y
	while x < rect.end.x + rect.size.y:
		var band := PackedVector2Array([
			Vector2(x, rect.end.y),
			Vector2(x + stripe_w, rect.end.y),
			Vector2(x + stripe_w + rect.size.y, rect.position.y),
			Vector2(x + rect.size.y, rect.position.y),
		])
		var clipped := Geometry2D.intersect_polygons(band, outer)
		for poly in clipped:
			if poly.size() >= 3:
				ci.draw_colored_polygon(poly, Color(T.RAID_RED.darkened(0.28), 0.72))
		x += step
	# 5. Inner pitch-black mask leaves the hazard stripes strictly in the outer border ring
	var inner := chamfer_poly(rect.grow(-border_w), maxf(4.0, cut - border_w * 0.65))
	ci.draw_colored_polygon(inner, T.RAID_BLACK)
	# 6. Crisp silhouette outline (gold ONLY when selected / hovered)
	var closed := outer.duplicate()
	closed.append(outer[0])
	ci.draw_polyline(closed, rim_col, 3.0 if is_selected else 1.8, true)


func _draw() -> void:
	var cut := maxf(10.0, size.x * 0.11)
	var rim := T.GOLD if card_state == CardState.SELECTED else (Color(T.GOLD, 0.85) if card_state == CardState.HOVER_FOCUS else T.RAID_RED)
	draw_hazard_frame(self, Rect2(Vector2.ZERO, size), cut, 6.0, rim, card_state == CardState.SELECTED)
	if _flash_alpha > 0.01:
		draw_colored_polygon(chamfer_poly(Rect2(Vector2.ZERO, size), cut), Color(T.RAID_RED, _flash_alpha * 0.5))


class _RaidDieCorner extends Control:
	const T2 = preload("res://ui/tokens.gd")
	const W2 = preload("res://ui/widgets.gd")
	var die_value: int = 1

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var k := size.x / 36.0
		W2.sb(Color(0, 0, 0, 0.62), Color(0, 0, 0, 0), 0, int(round(6.0 * k)), Vector4.ZERO).draw(get_canvas_item(), Rect2(1.5 * k, 2.5 * k, size.x, size.y))
		W2.draw_die_pips(self, r, die_value, Color("ffffff"), T2.RAID_RED, Color("140709"), k, 2.2)

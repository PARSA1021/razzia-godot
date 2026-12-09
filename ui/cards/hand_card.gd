extends BaseCard
class_name HandCard
## Player hand card inheriting Card.tscn:
## - Top-left InfoCorner renders a large (~28% card width) high-contrast white die with black pips,
##   always counter-rotated horizontally regardless of hand-fan angle.
## - NameBand shows ONLY venue silhouette icon + venue name (no decorative "Gambler" clutter).
## - Rule-relevant role tooltip is exposed on hover / long-press.

var card_data: Dictionary = {}
var die_value: int = 1
var _die_canvas: Control = null


func _ready() -> void:
	super._ready()
	bottom_info_bar.visible = false
	status_ribbon.visible = false
	_die_canvas = _DieCornerCanvas.new()
	_die_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_die_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_corner.add_child(_die_canvas)
	if not card_data.is_empty():
		setup_card(card_data)


func setup_card(data: Dictionary) -> void:
	card_data = data
	die_value = int(data.get("dieSymbol", 1))
	var bid := str(data.get("barId", ""))
	if not is_node_ready():
		return
	set_venue_identity(bid)
	var tex: Texture2D = T.art("zocker", bid)
	art_texture.texture = tex
	if _die_canvas != null:
		_die_canvas.die_value = die_value
		_die_canvas.queue_redraw()
	# Role explanation only via tooltip / long-press (rule-connected, never decorative art clutter)
	tooltip_text = tr("%s 도박꾼 · 주사위 %d · 혼자면 판돈 독식, 여럿이면 주사위 높은 쪽이 먼저 협상 제안") % [T.bar_name(bid), die_value]


class _DieCornerCanvas extends Control:
	const T2 = preload("res://ui/tokens.gd")
	const W2 = preload("res://ui/widgets.gd")
	var die_value: int = 1

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var k := size.x / 36.0
		# Dark outline shadow so white die pops crisply off any artwork
		W2.sb(Color(0, 0, 0, 0.58), Color(0, 0, 0, 0), 0, int(round(6.0 * k)), Vector4.ZERO).draw(get_canvas_item(), Rect2(1.5 * k, 2.5 * k, size.x, size.y))
		W2.draw_die_pips(self, r, die_value, Color("ffffff"), Color("181512"), Color("0e0c0a"), k, 2.0)


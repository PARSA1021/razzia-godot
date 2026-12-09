extends RefCounted
class_name PlayerColor
## Single source of truth for player colors, line widths, and marker shapes across HUD, tables, and charts.
## CVD-verified palette (avoids red/orange and blue/purple clashes). Human player is ALWAYS gold.

const T = preload("res://ui/tokens.gd")

const HUMAN_COLOR := Color("f0c869")  # Signature Gold (always human)

## 7 widely-separated rival hues (clear contrast between Vito/Mack and Rosie/Lola, CVD-checked)
const RIVAL_COLORS := [
	Color("3b82f6"),  # Cobalt Blue (Vito)
	Color("f43f5e"),  # Crimson Rose (Lola)
	Color("22c55e"),  # Emerald Green (Mack)
	Color("c084fc"),  # Bright Lavender (Dutch)
	Color("fb923c"),  # Vivid Tangerine (Rosie)
	Color("2dd4bf"),  # Turquoise Cyan (Sal)
	Color("e879f9"),  # Fuchsia Orchid (Nico)
]

## Marker shape indices for grayscale / CVD distinction on line charts
## 0 = Circle, 1 = Diamond, 2 = Square, 3 = Triangle, 4 = Cross, 5 = Ring
const MARKER_COUNT := 6


static func for_player(pid: String, players: Array, human_id: String = "") -> Color:
	if human_id != "" and pid == human_id:
		return HUMAN_COLOR
	var rival_idx := 0
	for p in players:
		var cur_id := str(p.get("id", ""))
		if cur_id == human_id:
			continue
		if cur_id == pid:
			return RIVAL_COLORS[rival_idx % RIVAL_COLORS.size()]
		rival_idx += 1
	return RIVAL_COLORS[absi(pid.hash()) % RIVAL_COLORS.size()]


static func marker_for(pid: String, players: Array, human_id: String = "") -> int:
	if human_id != "" and pid == human_id:
		return 1  # Diamond for human
	var idx := 0
	for p in players:
		if str(p.get("id", "")) == pid:
			return idx % MARKER_COUNT
		idx += 1
	return 0


static func draw_marker(ci: CanvasItem, center: Vector2, r: float, shape: int, color: Color) -> void:
	match shape % MARKER_COUNT:
		0:
			ci.draw_circle(center, r, color)
		1:
			ci.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -r * 1.25),
				center + Vector2(r * 1.1, 0),
				center + Vector2(0, r * 1.25),
				center + Vector2(-r * 1.1, 0),
			]), color)
		2:
			ci.draw_rect(Rect2(center - Vector2(r * 0.9, r * 0.9), Vector2(r * 1.8, r * 1.8)), color)
		3:
			ci.draw_colored_polygon(PackedVector2Array([
				center + Vector2(0, -r * 1.2),
				center + Vector2(r * 1.15, r * 0.95),
				center + Vector2(-r * 1.15, r * 0.95),
			]), color)
		4:
			ci.draw_line(center + Vector2(-r, -r), center + Vector2(r, r), color, maxf(1.8, r * 0.45), true)
			ci.draw_line(center + Vector2(r, -r), center + Vector2(-r, r), color, maxf(1.8, r * 0.45), true)
		5:
			ci.draw_circle(center, r, Color("12100e"))
			ci.draw_arc(center, r, 0.0, TAU, 16, color, maxf(1.8, r * 0.45), true)


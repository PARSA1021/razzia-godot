extends Control
## v34: a casino chip for money in flight (venue → my combo meter / a rival's purse). Drawn, not a texture: a disc in one
## of the house colours with six ivory edge inserts, an inner brass ring and an inlaid centre; `spin` turns it on its edge
## (the width follows |cos|), so a cascade glints like real clay chips tossed across the felt. Presentation only.

const T = preload("res://ui/tokens.gd")

## house denominations: ivory (small), wine, emerald, walnut-and-gold (large)
const HOUSE := [Color("e9dcbc"), Color("8e2a35"), Color("1f5c45"), Color("2a1e13")]

var face := 0                 # index into HOUSE
var spin := 0.0               # radians; 0 = facing the viewer
var glint := 0.0              # 0..1 a highlight sweep (set by the flight)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := minf(size.x, size.y) * 0.5
	var c := size * 0.5
	var sx := maxf(0.18, absf(cos(spin)))
	draw_set_transform(c, 0.0, Vector2(sx, 1.0))
	var base: Color = HOUSE[face % HOUSE.size()]
	var dark := base.darkened(0.45)
	# thickness: the rim seen edge-on when the chip turns
	if sx < 0.95:
		draw_circle(Vector2(r * 0.12 * signf(cos(spin) + 0.0001), 0), r, dark)
	draw_circle(Vector2.ZERO, r, base)
	# six edge inserts (the classic clay-chip pattern)
	var ins := T.IVORY if face != 0 else T.WINE
	for i in 6:
		var a := float(i) * TAU / 6.0 + 0.26
		var p := Vector2(cos(a), sin(a))
		var q := Vector2(-p.y, p.x)
		var w := r * 0.2
		draw_colored_polygon(PackedVector2Array([p * r * 0.72 + q * w * 0.5, p * r * 0.98 + q * w * 0.62, p * r * 0.98 - q * w * 0.62, p * r * 0.72 - q * w * 0.5]), ins)
	draw_arc(Vector2.ZERO, r * 0.64, 0, TAU, 28, T.BRASS, maxf(1.0, r * 0.1), true)
	draw_circle(Vector2.ZERO, r * 0.5, base.lightened(0.08))
	draw_circle(Vector2.ZERO, r * 0.16, T.GOLD)
	draw_arc(Vector2.ZERO, r * 0.98, 0, TAU, 28, Color(0, 0, 0, 0.55), maxf(1.0, r * 0.07), true)
	if glint > 0.0:
		draw_arc(Vector2.ZERO, r * 0.86, -2.4, -1.2, 10, Color(1, 1, 1, 0.55 * glint), maxf(1.0, r * 0.12), true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

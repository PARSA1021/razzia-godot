extends PanelContainer
class_name UIBadge
## Replaces all bracketed text tags ([일반], [희귀], [결투], [경제], etc.) with structured badges.
## - Rarity badges distinguish tier by BOTH color AND corner-ornament count (never color-only).
## - Category badges pair a 24px monochrome SVG icon with a crisp Korean/EN label.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")

enum Kind { RARITY, CATEGORY, STATUS }

var badge_kind: Kind = Kind.CATEGORY
var tier_level: int = 0   # 0=COMMON, 1=UNCOMMON, 2=RARE, 3=LEGENDARY
var accent_color: Color = T.FRAME_MUTED

@onready var _row: HBoxContainer = $Row
@onready var _icon: TextureRect = $Row/Icon
@onready var _lbl: Label = $Row/Text


static func make_rarity(rarity: String, u: float = 1.0) -> UIBadge:
	var b: UIBadge = preload("res://ui/components/Badge.tscn").instantiate()
	b.setup_rarity(rarity, u)
	return b


static func make_category(cat: String, u: float = 1.0) -> UIBadge:
	var b: UIBadge = preload("res://ui/components/Badge.tscn").instantiate()
	b.setup_category(cat, u)
	return b


static func make_status(label_text: String, icon_key: String, bg: Color, border: Color, fg: Color, u: float = 1.0) -> UIBadge:
	var b: UIBadge = preload("res://ui/components/Badge.tscn").instantiate()
	b.setup_status(label_text, icon_key, bg, border, fg, u)
	return b


func setup_rarity(rarity: String, u: float = 1.0) -> void:
	badge_kind = Kind.RARITY
	var txt := T.t("일반")
	var bg := Color("1c1a18")
	var bd := Color("8d8373")
	var fg := Color("d6cbb8")
	tier_level = 0
	match rarity.to_upper():
		"UNCOMMON":
			txt = T.t("고급")
			bg = Color("131c28")
			bd = Color("5ba8e6")
			fg = Color("9cd2ff")
			tier_level = 1
		"RARE":
			txt = T.t("희귀")
			bg = Color("261d0e")
			bd = T.GOLD
			fg = T.GOLD
			tier_level = 2
		"LEGENDARY":
			txt = T.t("전설")
			bg = Color("2b1218")
			bd = Color("f28b50")
			fg = Color("ffd599")
			tier_level = 3
	accent_color = bd
	_apply(txt, null, bg, bd, fg, u)


func setup_category(cat: String, u: float = 1.0) -> void:
	badge_kind = Kind.CATEGORY
	tier_level = 0
	var txt := T.t("경제")
	var icon_key := "cat_economy"
	var bg := Color("141b16")
	var bd := Color("4f9468")
	var fg := Color("c6ebd3")
	match cat.to_upper():
		"DUEL":
			txt = T.t("결투")
			icon_key = "cat_duel"
			bg = Color("241315")
			bd = Color("cc5c5c")
			fg = Color("ffc8c8")
		"INFO":
			txt = T.t("정보")
			icon_key = "cat_info"
			bg = Color("121a24")
			bd = Color("5596d6")
			fg = Color("c5e2ff")
		"SYNERGY":
			txt = T.t("시너지")
			icon_key = "cat_synergy"
			bg = Color("1e1428")
			bd = Color("9b6fe0")
			fg = Color("e0ccff")
	accent_color = bd
	_apply(txt, T.system_icon(icon_key), bg, bd, fg, u)


func setup_status(label_text: String, icon_key: String, bg: Color, border: Color, fg: Color, u: float = 1.0) -> void:
	badge_kind = Kind.STATUS
	tier_level = 0
	accent_color = border
	_apply(label_text, T.system_icon(icon_key) if icon_key != "" else null, bg, border, fg, u)


func _apply(txt: String, tex: Texture2D, bg: Color, bd: Color, fg: Color, u: float) -> void:
	var pad_x := int(round(8.0 * u))
	var pad_y := int(round(3.0 * u))
	add_theme_stylebox_override("panel", W.sb(bg, bd, 1 if tier_level < 2 else 2, int(round(4.0 * u)), Vector4(pad_x, pad_y, pad_x, pad_y)))
	var px := int(round(maxf(T.MIN_SCREEN_PX, 12.0 * u)))
	if not is_node_ready():
		ready.connect(func(): _apply_nodes(txt, tex, fg, px, u), CONNECT_ONE_SHOT)
		return
	_apply_nodes(txt, tex, fg, px, u)


func _apply_nodes(txt: String, tex: Texture2D, fg: Color, px: int, u: float) -> void:
	_icon.visible = tex != null
	if tex != null:
		_icon.texture = tex
		_icon.modulate = fg
		var isz := maxf(13.0, 14.0 * u)
		_icon.custom_minimum_size = Vector2(isz, isz)
	_lbl.text = txt
	_lbl.add_theme_font_override("font", T.font("ui", 700))
	_lbl.add_theme_font_size_override("font_size", px)
	_lbl.add_theme_color_override("font_color", fg)
	queue_redraw()


func _draw() -> void:
	# Rarity non-color visual shape cue: 0 ticks=Common, 1 diamond=Uncommon, 2 corner ticks=Rare, 4 corner brackets=Legendary
	if badge_kind != Kind.RARITY or tier_level <= 0:
		return
	var w := size.x
	var h := size.y
	if tier_level == 1:
		draw_circle(Vector2(4.0, h * 0.5), 2.0, accent_color)
	elif tier_level == 2:
		draw_line(Vector2(2.0, 2.0), Vector2(8.0, 2.0), accent_color, 1.8)
		draw_line(Vector2(2.0, 2.0), Vector2(2.0, 8.0), accent_color, 1.8)
		draw_line(Vector2(w - 2.0, h - 2.0), Vector2(w - 8.0, h - 2.0), accent_color, 1.8)
		draw_line(Vector2(w - 2.0, h - 2.0), Vector2(w - 2.0, h - 8.0), accent_color, 1.8)
	else:
		W.draw_deco_corners(self, size, accent_color, 7.0, 2.0, false, 1.8)


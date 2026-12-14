extends PanelContainer
class_name RelicCard
## Unified relic presentation card used across:
## - Black Market shop offerings (grade Badge + category Badge + price + "구매 후 $X" + Secondary/Disabled button)
## - Starter Relic draft (category Badge + icon + name + wrapped desc + 1-line example + Select button)
## - Game Summary Highlights owned relic grid (icon + name + grade Badge + triggers + earned total)

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")

var action_button: Button = null


static func make_summary_card(rdef: Dictionary, triggers: int, earned: int, u: float = 1.0) -> RelicCard:
	var c := RelicCard.new()
	c.setup_summary(rdef, triggers, earned, u)
	return c


func setup_summary(rdef: Dictionary, triggers: int, earned: int, u: float) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rarity := str(rdef.get("rarity", "COMMON"))
	add_theme_stylebox_override("panel", W.sb(Color("161412"), T.FRAME_MUTED, 1, 6, Vector4(12, 10, 12, 10)))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", int(round(6.0 * u)))
	add_child(vb)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", int(round(8.0 * u)))
	vb.add_child(top)

	var rid := str(rdef.get("id", ""))
	top.add_child(W.icon_rect(T.relic_icon(rid), Vector2(26.0 * u, 26.0 * u), T.GOLD))

	var nm := AutoFitLabel.new()
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.preferred_px = int(round(maxf(14.0, 15.0 * u)))
	nm.min_px = 12
	nm.add_theme_color_override("font_color", T.TEXT)
	nm.set_fit_text(str(rdef.get("name" if Settings.language == "en" else "name_ko", rid)))
	top.add_child(nm)

	top.add_child(UIBadge.make_rarity(rarity, u * 0.9))

	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", int(round(10.0 * u)))
	vb.add_child(stats)
	stats.add_child(W.label(T.t("%d회 발동") % triggers, int(round(maxf(12.0, 12.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600))
	var ml := MoneyLabel.new()
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ml.preferred_px = int(round(maxf(13.0, 14.0 * u)))
	ml.min_px = 12
	ml.set_money_value(earned, MoneyLabel.Role.GAIN if earned > 0 else MoneyLabel.Role.MUTED, earned > 0, false)
	stats.add_child(ml)


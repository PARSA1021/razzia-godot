extends BaseCard
class_name LocationCard
## Venue/location card inheriting Card.tscn:
## - Fixed StatusRibbon slot directly beneath the header (priority-sorted: Bonus/Dealer > Top Pot > Intel, max 2).
## - BottomInfoBar shows ONLY large serif lining-figure Amount + meaningful Players-bet badge (person icon + count).
##   Zero decorative coin icons.
## - Stacked venue/role icons show cards already committed to this location this round.

var pot_amount: int = 0
var committed_players: int = 0
var money_cards_count: int = 0
var _statuses: Array = []

@onready var amount_label: Label = $FramePanel/Content/BottomInfoBar/Row/AmountLabel
@onready var players_badge: HBoxContainer = $FramePanel/Content/BottomInfoBar/Row/PlayersBadge
@onready var players_icon: TextureRect = $FramePanel/Content/BottomInfoBar/Row/PlayersBadge/Icon
@onready var players_count: Label = $FramePanel/Content/BottomInfoBar/Row/PlayersBadge/Count
@onready var committed_strip: HBoxContainer = $FramePanel/Content/ArtFrame/CommittedStrip


func _ready() -> void:
	super._ready()
	info_corner.visible = false
	bottom_info_bar.visible = true
	players_icon.texture = T.system_icon("players")
	players_icon.modulate = T.TEXT_DIM
	amount_label.add_theme_font_override("font", T.font("money", 800))
	players_count.add_theme_font_override("font", T.font("ui", 700))
	var bot_sb := StyleBoxFlat.new()
	bot_sb.bg_color = Color("0d0c0b")
	bot_sb.border_width_top = 1
	bot_sb.border_color = T.FRAME_MUTED
	bot_sb.content_margin_left = 8
	bot_sb.content_margin_right = 8
	bot_sb.content_margin_top = 5
	bot_sb.content_margin_bottom = 5
	bottom_info_bar.add_theme_stylebox_override("panel", bot_sb)
	if venue_id != "":
		setup_location(venue_id, pot_amount, committed_players, money_cards_count)


func setup_location(bar_id: String, amount: int, player_cnt: int = 0, card_cnt: int = 0) -> void:
	venue_id = bar_id
	pot_amount = amount
	committed_players = player_cnt
	money_cards_count = card_cnt
	if not is_node_ready():
		return
	set_venue_identity(bar_id)
	art_texture.texture = T.art("bar", bar_id)
	amount_label.text = T.money(pot_amount)
	amount_label.add_theme_font_size_override("font_size", int(round(maxf(16.0, size.x * 0.135))))
	amount_label.add_theme_color_override("font_color", T.GOLD if card_state == CardState.SELECTED else T.TEXT)
	players_count.text = str(committed_players)
	players_count.add_theme_font_size_override("font_size", int(round(maxf(T.MIN_SCREEN_PX, size.x * 0.072))))
	players_badge.tooltip_text = tr("현재 승부 중인 플레이어 %d명 · 돈 카드 %d장") % [committed_players, money_cards_count]


## Priority-sorted StatusRibbon (max 2 badges): priority 0 = Bonus/Dealer, 1 = Top Pot, 2 = Intel.
func set_round_statuses(items: Array) -> void:
	_statuses = items.duplicate()
	_statuses.sort_custom(func(a, b): return int(a.get("priority", 9)) < int(b.get("priority", 9)))
	if not is_node_ready():
		return
	for c in status_ribbon.get_children():
		c.queue_free()
	var shown := mini(2, _statuses.size())
	status_ribbon.visible = shown > 0
	for i in range(shown):
		var it: Dictionary = _statuses[i]
		var badge := PanelContainer.new()
		var bg: Color = it.get("bg", Color("1e1a14"))
		var fg: Color = it.get("fg", T.TEXT)
		var bd: Color = it.get("border", T.FRAME_MUTED)
		badge.add_theme_stylebox_override("panel", W.sb(bg, bd, 1, 3, Vector4(6, 2, 6, 2)))
		var lbl := W.label(str(it.get("text", "")), int(T.MIN_SCREEN_PX), fg, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		badge.add_child(lbl)
		status_ribbon.add_child(badge)


## Stack small monochrome venue/raid icons for cards committed to this venue this round.
func set_committed_cards(cards: Array) -> void:
	if not is_node_ready():
		return
	for c in committed_strip.get_children():
		c.queue_free()
	committed_players = cards.size()
	players_count.text = str(committed_players)
	for cd in cards:
		var is_rz: bool = str(cd.get("type", "")) == "RAZZIA"
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(18, 18)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = T.police_icon() if is_rz else T.venue_icon(venue_id)
		icon.modulate = T.RAID_RED.lightened(0.25) if is_rz else T.bar_color(venue_id).lightened(0.2)
		committed_strip.add_child(icon)


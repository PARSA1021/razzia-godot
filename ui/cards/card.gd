extends Control
class_name BaseCard
## Base card with fixed 4-slot information hierarchy:
##   [InfoCorner (counter-rotated)] + [ArtFrame] + [NameBand] + [BottomInfoBar]
## Enforces consistent dark outer outline, drop shadow, muted neutral frame (gold strictly for active/selected),
## keyboard/gamepad focus navigation, and Theme-driven typography (>= 12px at 1280x800).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")

enum CardState { DEFAULT, HOVER_FOCUS, SELECTED, DISABLED }

signal card_pressed(card_node: BaseCard)
signal card_double_clicked(card_node: BaseCard)
signal card_hover_changed(card_node: BaseCard, is_hovering: bool)

@export var card_state: CardState = CardState.DEFAULT: set = set_card_state
@export var venue_id: String = ""

var hovering := false
var sibling_dimmed := false: set = set_sibling_dimmed

@onready var frame_panel: PanelContainer = $FramePanel
@onready var status_ribbon: HBoxContainer = $FramePanel/Content/StatusRibbon
@onready var art_frame: Control = $FramePanel/Content/ArtFrame
@onready var art_texture: TextureRect = $FramePanel/Content/ArtFrame/ArtTexture
@onready var name_band: PanelContainer = $FramePanel/Content/NameBand
@onready var venue_icon_rect: TextureRect = $FramePanel/Content/NameBand/Row/VenueIcon
@onready var venue_name_label: Label = $FramePanel/Content/NameBand/Row/VenueName
@onready var bottom_info_bar: PanelContainer = $FramePanel/Content/BottomInfoBar
@onready var bottom_row: HBoxContainer = $FramePanel/Content/BottomInfoBar/Row
@onready var info_corner: Control = $InfoCorner


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	set_notify_local_transform(true)


func _ready() -> void:
	if theme == null:
		theme = T.app_theme()
	resized.connect(_on_resized)
	focus_entered.connect(_on_focus_changed)
	focus_exited.connect(_on_focus_changed)
	mouse_entered.connect(func(): _set_hovering(true))
	mouse_exited.connect(func(): _set_hovering(false))
	_on_resized()
	_refresh_visual_state()


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		_sync_counter_rotation()


func _on_resized() -> void:
	pivot_offset = size * 0.5
	_layout_info_corner()
	_sync_counter_rotation()
	queue_redraw()


func _layout_info_corner() -> void:
	if info_corner == null:
		return
	var cw := clampf(size.x * 0.28, 30.0, 56.0)
	var pad := maxf(4.0, size.x * 0.04)
	info_corner.position = Vector2(pad, pad)
	info_corner.size = Vector2(cw, cw)
	info_corner.pivot_offset = info_corner.size * 0.5


func _sync_counter_rotation() -> void:
	if info_corner != null and is_instance_valid(info_corner):
		info_corner.rotation = -rotation


func set_card_state(v: CardState) -> void:
	card_state = v
	_refresh_visual_state()


func set_sibling_dimmed(v: bool) -> void:
	sibling_dimmed = v
	_refresh_visual_state()


func _set_hovering(v: bool) -> void:
	if hovering == v:
		return
	hovering = v
	if card_state != CardState.DISABLED and card_state != CardState.SELECTED:
		card_state = CardState.HOVER_FOCUS if (hovering or has_focus()) else CardState.DEFAULT
	card_hover_changed.emit(self, hovering)


func _on_focus_changed() -> void:
	if card_state != CardState.DISABLED and card_state != CardState.SELECTED:
		card_state = CardState.HOVER_FOCUS if (has_focus() or hovering) else CardState.DEFAULT
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if card_state == CardState.DISABLED:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			card_double_clicked.emit(self)
		else:
			card_pressed.emit(self)
		accept_event()
	elif event is InputEventScreenTouch and event.pressed:
		card_pressed.emit(self)
		accept_event()
	elif event.is_action_pressed("ui_accept") and has_focus():
		card_pressed.emit(self)
		accept_event()


func set_venue_identity(bar_id: String, prefix: String = "") -> void:
	venue_id = bar_id
	if not is_node_ready():
		return
	var col := T.bar_color(bar_id)
	var icon_tex: Texture2D = T.venue_icon(bar_id)
	venue_icon_rect.texture = icon_tex
	venue_icon_rect.modulate = col.lightened(0.20)
	venue_icon_rect.visible = icon_tex != null
	venue_name_label.text = (prefix + T.bar_name(bar_id)) if prefix != "" else T.bar_name(bar_id)
	venue_name_label.add_theme_font_override("font", T.font("title", 700))
	venue_name_label.add_theme_font_size_override("font_size", int(round(maxf(T.MIN_SCREEN_PX, size.x * 0.095))))
	var band_sb := StyleBoxFlat.new()
	band_sb.bg_color = Color("11100ef2")
	band_sb.border_width_top = 3
	band_sb.border_color = col
	band_sb.content_margin_left = 6
	band_sb.content_margin_right = 6
	band_sb.content_margin_top = 3
	band_sb.content_margin_bottom = 3
	name_band.add_theme_stylebox_override("panel", band_sb)


func _refresh_visual_state() -> void:
	if not is_node_ready():
		return
	var border_col := T.FRAME_MUTED
	var border_w := 2
	var glow_col := Color(0, 0, 0, 0.54)
	var glow_sz := 6
	match card_state:
		CardState.SELECTED:
			border_col = T.GOLD
			border_w = 3
			glow_col = Color(T.GOLD, 0.55)
			glow_sz = 12
		CardState.HOVER_FOCUS:
			border_col = Color(T.GOLD, 0.85)
			border_w = 2
			glow_col = Color(T.GOLD, 0.25)
			glow_sz = 8
		CardState.DISABLED:
			border_col = T.DISABLED_BORDER
			border_w = 2
			glow_col = Color(0, 0, 0, 0.30)
			glow_sz = 3
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("121110")
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(6)
	sb.shadow_color = glow_col
	sb.shadow_size = glow_sz
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	frame_panel.add_theme_stylebox_override("panel", sb)
	if card_state == CardState.DISABLED:
		modulate = Color(0.55, 0.55, 0.58, 0.85)
	elif sibling_dimmed and card_state != CardState.SELECTED:
		modulate = Color(0.66, 0.66, 0.68, 1.0)
	else:
		modulate = Color.WHITE
	queue_redraw()


func _draw() -> void:
	# Consistent dark outer outline separating every card from the green felt background
	var out_sb := W.sb(Color(0, 0, 0, 0), T.FRAME_OUTLINE, 2, 7, Vector4.ZERO)
	out_sb.draw(get_canvas_item(), Rect2(-1.0, -1.0, size.x + 2.0, size.y + 2.0))


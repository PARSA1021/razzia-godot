extends Control
## One playing card (hand, table slot, bar stack). Everything is drawn in _draw(), so animations only tween
## ordinary Control properties (position / scale / rotation / modulate).
## Info is never colour-only (docs/05 §6): bar name, ZOCKER/RAZZIA text and the die pips are always drawn.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Rec = preload("res://ui/records.gd")
const EventCardScript = preload("res://ui/cards/event_card.gd")

signal pressed(card_view)
signal double_clicked(card_view)
signal hover_changed(card_view)    # mouse entered / left (the hand fan reacts by lifting the card)

var card: Dictionary = {}: set = _set_card          # {id, type, barId, dieSymbol}
var face_up := true: set = _set_face_up
var back_style := ""          # v26: force a card back (picker previews); "" = Settings.card_back
var selected := false: set = _set_selected
var sibling_dim := false: set = _set_sibling_dim    # gently dims unselected hand cards when another card is selected
var locked := false: set = _set_locked
var lock_text := "LOCKED"        # "" = a quiet veil instead of the plate (tutorial: "not this one yet")
var dimmed := false: set = _set_dimmed
var out_mark := false: set = _set_out
var interactive := false: set = _set_interactive
var hit_exclude: Control = null                  # a control the extended area must not cover (the PLAY button)
var hit_extend := 0.0                              # px below the card that still count as "on the card" (a lifted card leaves its resting footprint)
var art_mini := false                              # card lying on a venue poster: art + die + player name (BarView sets it)
## v38: a card played face up on the table beside the deck (the reveal strip): the card's own art, one venue ribbon,
## a casino die set into the art, the player's brass name plate. `glint` (0..1) sweeps a lamp highlight across it.
var table_style := false: set = _set_table_style
var glint := -1.0: set = _set_glint
var caption := "": set = _set_caption       # small name tag (player name) under compact cards
var hovering := false
var _hover_uv := Vector2(0.5, 0.5)
var lift := 0.0: set = _set_lift                # 0..1 shadow depth, tweened by the hand fan
var focused := false: set = _set_focused    # keyboard / gamepad focus (distinct from `selected`)
var _raid_flash := 0.0
## What the card is worth THIS round when a rule changes it (Chicago Blackout flips 1<->6, Corrupt Chief +1 on raids):
## the die corner shows this value and a "6→1 정전" tag says why. 0 = printed value applies.
var eff_symbol := 0: set = _set_eff_symbol
var eff_reason := ""
var _info_corner: _CounterRotatedDieCorner = null


class _CounterRotatedDieCorner extends Control:
	const T2 = preload("res://ui/tokens.gd")
	const W2 = preload("res://ui/widgets.gd")
	var die_val: int = 1
	var is_raid: bool = false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 2

	func _draw() -> void:
		if size.x <= 2.0 or size.y <= 2.0:
			return
		var k := size.x / 36.0
		var r := Rect2(Vector2.ZERO, size)
		# Drop shadow + dark outline so the high-contrast white die pops over any illustration
		W2.sb(Color(0, 0, 0, 0.65), Color(0, 0, 0, 0), 0, int(round(6.0 * k)), Vector4.ZERO).draw(get_canvas_item(), Rect2(1.5 * k, 2.5 * k, size.x, size.y))
		if is_raid:
			W2.draw_die_pips(self, r, die_val, Color("ffffff"), T2.RAID_RED, Color("140709"), k, 2.3)
		else:
			W2.draw_die_pips(self, r, die_val, T2.IVORY, Color("181512"), Color("0e0c0a"), k, 2.0)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE     # only a card the player can pick takes the mouse (see _set_interactive)
	set_notify_local_transform(true)
	_info_corner = _CounterRotatedDieCorner.new()
	_info_corner.visible = false
	add_child(_info_corner)
	resized.connect(_on_resized)


func _on_resized() -> void:
	pivot_offset = size / 2.0
	_sync_info_corner()
	queue_redraw()


func _set_card(v: Dictionary) -> void:
	card = v
	_update_card_tooltip()
	_sync_info_corner()
	queue_redraw()


func _update_card_tooltip() -> void:
	if card.is_empty():
		tooltip_text = ""
		return
	var bid := str(card.get("barId", ""))
	var sym := int(card.get("dieSymbol", 0))
	if is_razzia():
		tooltip_text = T.t("경찰 단속 → %s · 주사위 %d · 도박꾼을 쫓아내고 판돈 차지") % [T.bar_name(bid), sym]
	else:
		tooltip_text = T.t("%s · 주사위 %d · 혼자면 판돈 독식, 여럿이면 높은 주사위가 먼저 협상 제안") % [T.bar_name(bid), sym]


func _sync_info_corner() -> void:
	if _info_corner == null:
		return
	var show_corner := face_up and not card.is_empty() and not art_mini and size.x >= 84.0
	_info_corner.visible = show_corner
	if not show_corner:
		return
	var k := size.x / 130.0
	var dsz := clampf(size.x * 0.28, 30.0, 58.0)
	var pad := 7.0 * k if is_razzia() else 5.5 * k
	_info_corner.position = Vector2(pad, pad)
	_info_corner.size = Vector2(dsz, dsz)
	_info_corner.pivot_offset = _info_corner.size * 0.5
	_info_corner.rotation = -rotation             # counter-rotation: die stays strictly horizontal in hand fan!
	_info_corner.die_val = eff_symbol if eff_symbol > 0 else int(card.get("dieSymbol", 1))
	_info_corner.is_raid = is_razzia()
	_info_corner.queue_redraw()


## Short danger alert when a Police Raid card enters the hand (skipped when reduce_motion is enabled).
func play_raid_entrance() -> void:
	if not is_razzia() or Settings.reduce_motion or not is_inside_tree():
		return
	var tw := create_tween()
	tw.tween_method(func(v: float): _raid_flash = v; queue_redraw(), 0.72, 0.0, 0.34)
	var orig_x := position.x
	var sh := create_tween()
	sh.tween_property(self, "position:x", orig_x - 4.5, 0.04)
	sh.tween_property(self, "position:x", orig_x + 4.5, 0.05)
	sh.tween_property(self, "position:x", orig_x - 2.5, 0.04)
	sh.tween_property(self, "position:x", orig_x, 0.05)


func _set_eff_symbol(v: int) -> void:
	if v == eff_symbol:
		return
	eff_symbol = v
	_sync_info_corner()
	queue_redraw()


func _set_face_up(v: bool) -> void:
	face_up = v
	_sync_info_corner()
	queue_redraw()


func _set_sibling_dim(v: bool) -> void:
	if sibling_dim == v:
		return
	sibling_dim = v
	_sync_state_modulate()


func _sync_state_modulate() -> void:
	if locked:
		modulate = Color(0.56, 0.56, 0.60, 0.88)
	elif sibling_dim and not selected:
		modulate = Color(0.68, 0.68, 0.71, 1.0)
	else:
		modulate = Color.WHITE


func _set_lift(v: float) -> void:
	lift = v
	queue_redraw()


func _set_focused(v: bool) -> void:
	focused = v
	queue_redraw()


func _set_selected(v: bool) -> void:
	selected = v
	_sync_state_modulate()
	queue_redraw()


func _set_locked(v: bool) -> void:
	locked = v
	_sync_state_modulate()
	queue_redraw()


func _set_dimmed(v: bool) -> void:
	dimmed = v
	queue_redraw()


func _set_out(v: bool) -> void:
	out_mark = v
	queue_redraw()


func _set_table_style(v: bool) -> void:
	table_style = v
	queue_redraw()


func _set_glint(v: float) -> void:
	glint = v
	queue_redraw()


func _set_caption(v: String) -> void:
	caption = v
	queue_redraw()


func is_razzia() -> bool:
	return card.get("type", "") == "RAZZIA"


## Mouse picking follows tree order, not z_index: a face-up card that is only on show (the hand during a negotiation / result board,
## cards lying on a venue) must not swallow clicks meant for the buttons and venues underneath it.
func _set_interactive(v: bool) -> void:
	interactive = v
	mouse_filter = Control.MOUSE_FILTER_PASS if v else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if v else Control.CURSOR_ARROW
	if not v and hovering:
		hovering = false
		queue_redraw()


## A hovered / selected card lifts off its slot: the strip it leaves behind still belongs to it, otherwise the pointer
## at the card's lower edge falls out of the lifted card, the card drops, re-enters and lifts again (clicks get lost).
func _has_point(point: Vector2) -> bool:
	if point.y > size.y and hit_exclude != null and is_instance_valid(hit_exclude) and hit_exclude.is_visible_in_tree():
		if hit_exclude.get_global_rect().has_point(get_global_transform() * point):
			return false
	return point.x >= 0.0 and point.x <= size.x and point.y >= 0.0 and point.y <= size.y + hit_extend


func _gui_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseMotion and hovering and size.x > 1.0 and size.y > 1.0:
		_hover_uv = Vector2(clampf(event.position.x / size.x, 0.0, 1.0), clampf(event.position.y / size.y, 0.0, 1.0))
		queue_redraw()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			double_clicked.emit(self)
		else:
			pressed.emit(self)
		accept_event()
	elif event is InputEventScreenTouch and event.pressed:
		pressed.emit(self)
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		if _info_corner != null and _info_corner.visible:
			_info_corner.rotation = -rotation
	elif what == NOTIFICATION_MOUSE_ENTER:
		hovering = true
		queue_redraw()
		hover_changed.emit(self)
	elif what == NOTIFICATION_MOUSE_EXIT:
		hovering = false
		hover_changed.emit(self)
		queue_redraw()


func _sb(bg: Color, border: Color, bw: float, radius: float) -> StyleBoxFlat:
	return W.sb(bg, border, maxi(0, int(round(bw))), maxi(0, int(round(radius))), Vector4.ZERO)


func _text(s: String, pos: Vector2, font: Font, fsize: float, color: Color, width: float = -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	W.draw_text(self, s, pos, font, fsize, color, width, align)


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 1.0 or h <= 1.0:
		return
	if card.is_empty() or not face_up:
		_draw_back(w, h)
	elif table_style and w >= 40.0:
		_draw_table_face(w, h)
	elif art_mini and w >= 48.0:
		_draw_mini_face(w, h)
	elif w < 84.0:
		_draw_compact(w, h)
	else:
		_draw_face(w, h)
	if dimmed:
		_sb(Color(0, 0, 0, 0.58), Color(0, 0, 0, 0), 0, 8.0 * w / 130.0).draw(get_canvas_item(), Rect2(0, 0, w, h))
	if out_mark:
		var k := w / 130.0
		var f := T.font("stamp")
		var fs := maxf(9.0, 20.0 * k)
		draw_set_transform(Vector2(w / 2.0, h / 2.0), -0.35, Vector2.ONE)
		_sb(Color(0.1, 0.0, 0.0, 0.7), T.DANGER, maxf(1.0, 2.0 * k), 4.0 * k).draw(get_canvas_item(), Rect2(-w * 0.4, -fs * 0.8, w * 0.8, fs * 1.5))
		_text("OUT", Vector2(-w * 0.4, fs * 0.45), f, fs, T.DANGER, w * 0.8, HORIZONTAL_ALIGNMENT_CENTER)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if selected:
		if is_razzia() and face_up and not art_mini and w >= 84.0:
			var cut := maxf(10.0, w * 0.11)
			var glow := EventCardScript.chamfer_poly(Rect2(-4.0, -4.0, w + 8.0, h + 8.0), cut + 2.0)
			glow.append(glow[0])
			draw_polyline(glow, Color(T.GOLD, 0.45), 6.0, true)
			draw_polyline(glow, T.GOLD, 2.8, true)
		else:
			_sb(Color(0, 0, 0, 0), Color(T.GOLD, 0.35), maxf(4.0, 6.0 * w / 130.0), 10.0 * w / 130.0).draw(get_canvas_item(), Rect2(-5, -5, w + 10, h + 10))
			_sb(Color(0, 0, 0, 0), T.GOLD, maxf(2.2, 3.0 * w / 130.0), 8.0 * w / 130.0).draw(get_canvas_item(), Rect2(-2, -2, w + 4, h + 4))
	elif interactive and hovering:
		_sb(Color(0, 0, 0, 0), Color(T.GOLD, 0.72), 2.0, 8.0 * w / 130.0).draw(get_canvas_item(), Rect2(-2, -2, w + 4, h + 4))
	if focused:
		# cream double ring: visible on top of the gold "selected" ring, so focus and selection never look the same
		_sb(Color(0, 0, 0, 0), Color("fff4d6"), maxf(2.0, 2.5 * w / 130.0), 11.0 * w / 130.0).draw(get_canvas_item(), Rect2(-7, -7, w + 14, h + 14))
	if locked and lock_text == "":
		_sb(Color(0.02, 0.02, 0.015, 0.62), Color(0, 0, 0, 0), 0, 9.0 * w / 130.0).draw(get_canvas_item(), Rect2(0, 0, w, h))
	elif locked:
		var k2 := w / 130.0
		_sb(Color(0.05, 0.04, 0.02, 0.88), T.GOLD, 1.0, 4.0 * k2).draw(get_canvas_item(), Rect2(w * 0.12, h * 0.42, w * 0.76, 22.0 * k2))
		_text(lock_text, Vector2(w * 0.12, h * 0.42 + 16.0 * k2), T.font("title", 700), 12.0 * k2, T.GOLD, w * 0.76, HORIZONTAL_ALIGNMENT_CENTER)


## The one police illustration takes on the raided venue's colour: a wash rising from the bottom of the art plus a thin rim.
## Any illustration dropped into razzia.jpg gets it automatically (no per-venue copies to keep in sync).
func _venue_wash(r: Rect2, col: Color) -> void:
	var top := r.position.y + r.size.y * 0.35
	draw_polygon(PackedVector2Array([Vector2(r.position.x, top), Vector2(r.end.x, top), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col, 0.42), Color(col, 0.42)]))
	draw_rect(r, Color(col, 0.55), false, maxf(1.0, 1.5 * size.x / 130.0))


static func _on_color_ink(col: Color) -> Color:
	return Color("100c07") if col.get_luminance() > 0.40 else Color("fff8eb")


## ----- full face (hand / big) — Slot Hierarchy: [Counter-Rotated InfoCorner] + [Art] + [NameBand] -----
## Play Info (28% horizontal white die) -> Identity (venue icon + name / chamfered hazard raid) -> Atmosphere (full art).
func _draw_face(w: float, h: float) -> void:
	var k := w / 130.0
	var col := T.bar_color(card["barId"])
	var razzia := is_razzia()
	var rad := 7.0 * k
	var sh := 4.5 * k + 10.0 * k * lift
	var art: Rect2

	if razzia:
		# EventCard (Police Raid): distinct chamfered cut-corner octagonal silhouette + diagonal crimson/black hazard border
		var cut := maxf(10.0, w * 0.11)
		var border_w := maxf(5.5, 6.5 * k)
		var rim := T.GOLD if selected else (Color(T.GOLD, 0.85) if (hovering or focused) else T.RAID_RED)
		EventCardScript.draw_hazard_frame(self, Rect2(0, 0, w, h), cut, border_w, rim, selected, Vector2(2.5 * k + 3.0 * k * lift, sh), 0.54 + 0.12 * lift)
		art = Rect2(border_w, border_w, w - border_w * 2.0, h - border_w * 2.0)
	else:
		# HandCard (Gambler): dark outer outline + drop shadow + muted neutral frame (gold reserved ONLY for selected/focused)
		_sb(Color(0, 0, 0, 0.52 + 0.12 * lift), Color(0, 0, 0, 0), 0, rad).draw(get_canvas_item(), Rect2(2.5 * k + 3.0 * k * lift, sh, w, h))
		if lift > 0.01:
			_sb(Color(0, 0, 0, 0.22 * lift), Color(0, 0, 0, 0), 0, 12.0 * k).draw(get_canvas_item(), Rect2(-3.0 * k, sh + 3.0 * k, w + 8.0 * k, h + 6.0 * k))
		_sb(T.FRAME_OUTLINE, T.FRAME_OUTLINE, 2.0, rad + 1.0).draw(get_canvas_item(), Rect2(-1.0, -1.0, w + 2.0, h + 2.0))
		var rim_col := T.GOLD if selected else (Color(T.GOLD, 0.80) if (hovering or focused) else T.FRAME_MUTED)
		_sb(Color("141210"), rim_col, maxf(1.8, 2.2 * k), rad).draw(get_canvas_item(), Rect2(0, 0, w, h))
		art = Rect2(3.5 * k, 3.5 * k, w - 7.0 * k, h - 7.0 * k)

	# Fixed slot layout: ArtFrame occupies top area, NameBand occupies fixed bottom band (zero arbitrary overlays on art)
	var band_h := 30.0 * k if not razzia else 36.0 * k
	var art_slot := Rect2(art.position.x, art.position.y, art.size.x, maxf(24.0, art.size.y - band_h))
	var band_slot := Rect2(art.position.x, art_slot.end.y, art.size.x, band_h)

	# 2. ArtFrame slot (preserves full illustration cleanly)
	var tex: Texture2D = T.art("razzia", str(card.get("barId", ""))) if razzia else T.art("zocker", str(card["barId"]))
	if tex != null:
		T.draw_cover(self, tex, art_slot, 0.25)
	else:
		_draw_art_fallback(art_slot, col, razzia, k)
	if razzia:
		_venue_wash(art_slot, col)

	# Top-right Police Star emblem on EventCard (non-blocking danger cue paired with chamfered silhouette)
	if razzia:
		var badge_sz := 22.0 * k
		var br := Rect2(art_slot.end.x - badge_sz - 3.5 * k, art_slot.position.y + 3.5 * k, badge_sz, badge_sz)
		_sb(Color("111216e8"), T.RAID_RED, maxf(1.2, 1.5 * k), 3.0 * k).draw(get_canvas_item(), br)
		var p_icon: Texture2D = T.police_icon()
		if p_icon != null:
			draw_texture_rect(p_icon, br.grow(-3.5 * k), false, Color("ff5c66"))
		else:
			_draw_police_star(br.get_center(), badge_sz * 0.34, Color("ff5c66"))

	# v3: a thin venue-colour inner rim and gold Art-Deco corner ticks frame the illustration, so every gambler reads as
	# "belongs to that club" at a glance (the name and icon still carry it: never colour-only)
	if not razzia:
		draw_rect(art_slot, Color(col, 0.75), false, maxf(1.2, 1.6 * k))
		var tl := 9.0 * k
		var gi := Color(T.GOLD, 0.85)
		var a0 := art_slot.grow(-3.0 * k)
		for cx in [a0.position.x, a0.end.x]:
			for cy in [a0.position.y + (0.0 if true else 0.0), a0.end.y]:
				var sx2: float = 1.0 if cx == a0.position.x else -1.0
				var sy2: float = 1.0 if cy == a0.position.y else -1.0
				if sx2 > 0 and sy2 > 0:
					continue          # top-left holds the die corner
				draw_line(Vector2(cx, cy), Vector2(cx + sx2 * tl, cy), gi, maxf(1.0, 1.4 * k))
				draw_line(Vector2(cx, cy), Vector2(cx, cy + sy2 * tl), gi, maxf(1.0, 1.4 * k))
	# 3. NameBand slot: Venue 24px monochrome icon + Venue Name ONLY (no decorative "Gambler" clutter)
	var band_bg := Color("14090b") if razzia else Color("11100e").lerp(col, 0.16)
	draw_rect(band_slot, band_bg)
	if not razzia:
		# soft vertical shade: the band reads as a lacquered plate, not a flat strip
		draw_rect(Rect2(band_slot.position.x, band_slot.end.y - band_slot.size.y * 0.45, band_slot.size.x, band_slot.size.y * 0.45), Color(0, 0, 0, 0.28))
	else:
		# police light bar: red lamp left, blue lamp right, a red header plate for the warning text
		var hdr := Rect2(band_slot.position.x, band_slot.position.y, band_slot.size.x, 17.0 * k)
		draw_rect(hdr, Color("6e0f15"))
		var lamp := Vector2(9.0 * k, 5.0 * k)
		draw_rect(Rect2(hdr.position.x + 4.0 * k, hdr.get_center().y - lamp.y * 0.5, lamp.x, lamp.y), Color("ff4a3d"))
		draw_rect(Rect2(hdr.end.x - 4.0 * k - lamp.x, hdr.get_center().y - lamp.y * 0.5, lamp.x, lamp.y), Color("4a86ff"))
		draw_circle(Vector2(hdr.position.x + 4.0 * k + lamp.x * 0.5, hdr.get_center().y), 7.0 * k, Color(1.0, 0.3, 0.24, 0.22))
		draw_circle(Vector2(hdr.end.x - 4.0 * k - lamp.x * 0.5, hdr.get_center().y), 7.0 * k, Color(0.3, 0.5, 1.0, 0.22))
	# Crisp CVD-safe venue color accent rail across top of NameBand
	draw_rect(Rect2(band_slot.position.x, band_slot.position.y, band_slot.size.x, 3.0 * k), col)

	var hf := T.font("title", 700)
	var v_icon: Texture2D = T.venue_icon(str(card.get("barId", "")))
	var ico_sz := 16.0 * k
	if razzia:
		# Explicit danger header + target venue ("→ SNITCH GARDEN") so raid target is unmistakable
		var r_tag := T.t("경찰 단속")
		var r_px := int(round(maxf(T.MIN_FLOOR_PX, T.fs(11.0 * k, 1.3))))
		var r_f := T.font("ui", 800)
		while r_px > int(T.MIN_FLOOR_PX) and r_f.get_string_size(r_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, r_px).x > band_slot.size.x - 34.0 * k:
			r_px -= 1
		T.note_text(self, r_px, r_tag)
		draw_string(r_f, Vector2(band_slot.position.x + 4.0 * k, band_slot.position.y + 13.5 * k), r_tag, HORIZONTAL_ALIGNMENT_CENTER, band_slot.size.x - 8.0 * k, r_px, Color("fff1ea"))
		var target_txt := "→ " + T.bar_name(str(card["barId"]))
		var short_txt := "→ " + str(T.BAR_SHORT.get(str(card["barId"]), T.bar_name(str(card["barId"]))))
		var avail_w := band_slot.size.x - (ico_sz + 14.0 * k if v_icon != null else 10.0 * k)
		var t_px := int(round(maxf(T.MIN_SCREEN_PX, T.fs(12.0 * k, 1.3))))
		var chosen_txt := target_txt
		while t_px > int(T.MIN_FLOOR_PX) and hf.get_string_size(chosen_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px).x > avail_w:
			t_px -= 1
		if hf.get_string_size(target_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px).x > avail_w:
			chosen_txt = short_txt
			t_px = int(round(maxf(T.MIN_SCREEN_PX, T.fs(12.0 * k, 1.3))))
			while t_px > int(T.MIN_FLOOR_PX) and hf.get_string_size(chosen_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px).x > avail_w:
				t_px -= 1
		var tw := hf.get_string_size(chosen_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px).x
		var group_w := tw + (ico_sz + 4.0 * k if v_icon != null else 0.0)
		var gx := band_slot.position.x + (band_slot.size.x - group_w) * 0.5
		if v_icon != null:
			draw_texture_rect(v_icon, Rect2(gx, band_slot.end.y - ico_sz - 2.5 * k, ico_sz, ico_sz), false, col.lightened(0.22))
			gx += ico_sz + 4.0 * k
		T.note_text(self, t_px, chosen_txt)
		draw_string(hf, Vector2(gx, band_slot.end.y - 5.0 * k), chosen_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px, Color("fff7e6"))
	else:
		# Gambler NameBand: monochrome 24px venue silhouette icon + venue name ONLY (>= 12px at 1280x800)
		var avail_w := band_slot.size.x - (ico_sz + 14.0 * k if v_icon != null else 10.0 * k)
		var fit := T.fit_bar_name(str(card["barId"]), hf, int(round(maxf(T.MIN_SCREEN_PX, T.fs(12.5 * k, 1.35)))), int(T.MIN_FLOOR_PX), avail_w)
		var t_px: int = int(fit["px"])
		var nm: String = str(fit["text"])
		var tw := hf.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px).x
		var group_w := tw + (ico_sz + 5.0 * k if v_icon != null else 0.0)
		var gx := band_slot.position.x + (band_slot.size.x - group_w) * 0.5
		if v_icon != null:
			draw_texture_rect(v_icon, Rect2(gx, band_slot.position.y + 3.0 * k + (band_slot.size.y - 3.0 * k - ico_sz) * 0.5, ico_sz, ico_sz), false, col.lightened(0.22))
			gx += ico_sz + 5.0 * k
		T.note_text(self, t_px, nm)
		draw_string(hf, Vector2(gx, band_slot.position.y + 3.0 * k + (band_slot.size.y - 3.0 * k) * 0.5 + t_px * 0.36), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, t_px, Color("fff7e6"))

	# Re-stroke neutral/active outer rim cleanly on Gambler cards
	if not razzia:
		var rim_col2 := T.GOLD if selected else (Color(T.GOLD, 0.80) if (hovering or focused) else T.FRAME_MUTED)
		_sb(Color(0, 0, 0, 0), rim_col2, maxf(1.8, 2.2 * k), rad).draw(get_canvas_item(), Rect2(0, 0, w, h))

	# the round's rule changed this card's value: printed -> now, and the rule's name, right beside the die
	if eff_symbol > 0 and eff_symbol != int(card.get("dieSymbol", 0)):
		var tf := T.font("ui", 800)
		var tp := int(round(maxf(T.MIN_FLOOR_PX, 11.0 * k)))
		var tag := "%d→%d %s" % [int(card.get("dieSymbol", 0)), eff_symbol, eff_reason]
		var tw2 := tf.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tp).x + 10.0 * k
		var dsz := clampf(w * 0.28, 30.0, 58.0)
		var tr2 := Rect2(Vector2(minf(dsz + 10.0 * k, w - tw2 - 4.0 * k), 6.0 * k + dsz * 0.5 - (tp + 6.0 * k) * 0.5), Vector2(tw2, tp + 6.0 * k))
		draw_rect(tr2, Color("2a1747f0"))
		draw_rect(tr2, Color("c9a6ff"), false, 1.0)
		draw_string(tf, Vector2(tr2.position.x, tr2.position.y + tr2.size.y * 0.5 + tp * 0.36), tag, HORIZONTAL_ALIGNMENT_CENTER, tr2.size.x, tp, Color("f1e6ff"))

	# Warning flash overlay when a Police Raid enters hand
	if razzia and _raid_flash > 0.01:
		draw_colored_polygon(EventCardScript.chamfer_poly(Rect2(0, 0, w, h), maxf(10.0, w * 0.11)), Color(T.RAID_RED, _raid_flash * 0.45))

	# Tactile foil specular sheen on hovered / selected playable cards (event-driven, zero idle cost)
	if interactive and (hovering or selected) and not locked:
		var sx: float = lerpf(0.18, 0.82, _hover_uv.x if hovering else 0.35) * w
		var band_w: float = w * 0.22
		var skew: float = h * 0.24
		var sheen_col := Color("ffeec4", 0.14 if selected else 0.10) if not razzia else Color("ffc8cc", 0.14)
		var x1 := clampf(sx - band_w * 0.5, art.position.x, art.end.x)
		var x2 := clampf(sx + band_w * 0.5, art.position.x, art.end.x)
		var x3 := clampf(sx + band_w * 0.5 - skew, art.position.x, art.end.x)
		var x4 := clampf(sx - band_w * 0.5 - skew, art.position.x, art.end.x)
		draw_colored_polygon(PackedVector2Array([
			Vector2(x1, art.position.y),
			Vector2(x2, art.position.y),
			Vector2(x3, art.end.y),
			Vector2(x4, art.end.y),
		]), sheen_col)


func _draw_police_star(center: Vector2, r: float, color: Color) -> void:
	var pts: PackedVector2Array = []
	for i in range(10):
		var rad := r if i % 2 == 0 else r * 0.45
		var a := -PI / 2.0 + i * PI / 5.0
		pts.append(center + Vector2(cos(a), sin(a)) * rad)
	draw_colored_polygon(pts, color)


func _draw_die_police(r: Rect2, n: int, k: float, _col: Color = Color("f05245")) -> void:
	W.draw_die_pips(self, r, n, Color("8a1814"), T.GOLD, Color("fff7db"), k, 1.8)


func _draw_art_fallback(art: Rect2, col: Color, razzia: bool, k: float) -> void:
	var top_c := Color(col, 0.55).darkened(0.35)
	var bot_c := Color("0b0806")
	if razzia:
		top_c = Color("3b0f0d")
	draw_polygon(
		PackedVector2Array([art.position, Vector2(art.end.x, art.position.y), art.end, Vector2(art.position.x, art.end.y)]),
		PackedColorArray([top_c, top_c, bot_c, bot_c]))
	# sunburst rays
	var cx := art.position.x + art.size.x / 2.0
	var cy := art.end.y + 6 * k
	for i in range(-5, 6):
		var ang := -PI / 2.0 + i * 0.2
		var p2 := Vector2(cx + cos(ang) * 120.0 * k, cy + sin(ang) * 120.0 * k)
		var p2c := Vector2(clampf(p2.x, art.position.x, art.end.x), clampf(p2.y, art.position.y, art.end.y))
		draw_line(Vector2(cx, cy), p2c, Color(col.lightened(0.3), 0.10), 1.6 * k)
	if razzia:
		_draw_badge(Vector2(cx, art.position.y + art.size.y * 0.5), k)
	else:
		_draw_gambler(Vector2(cx, art.position.y), art, col, k)


func _draw_gambler(top: Vector2, art: Rect2, col: Color, k: float) -> void:
	var cx := top.x
	var base := art.end.y
	var sil := Color("060504")
	# shoulders / suit
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 38 * k, base), Vector2(cx - 34 * k, base - 26 * k), Vector2(cx - 17 * k, base - 36 * k),
		Vector2(cx + 17 * k, base - 36 * k), Vector2(cx + 34 * k, base - 26 * k), Vector2(cx + 38 * k, base)]), sil)
	# shirt / tie accent
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 7 * k, base - 36 * k), Vector2(cx + 7 * k, base - 36 * k), Vector2(cx, base - 20 * k)]), Color("d9cfb8"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 2.5 * k, base - 33 * k), Vector2(cx + 2.5 * k, base - 33 * k), Vector2(cx + 3.5 * k, base - 14 * k), Vector2(cx - 3.5 * k, base - 14 * k)]), Color("8e2118"))
	# head
	var head := Vector2(cx, base - 50 * k)
	draw_circle(head, 14 * k, sil)
	# hat
	draw_colored_polygon(PackedVector2Array([
		Vector2(cx - 15 * k, head.y - 6 * k), Vector2(cx - 12 * k, head.y - 24 * k), Vector2(cx + 12 * k, head.y - 24 * k), Vector2(cx + 15 * k, head.y - 6 * k)]), sil)
	var brim: PackedVector2Array = []
	for i in range(0, 25):
		var a := TAU * i / 24.0
		brim.append(Vector2(cx + cos(a) * 28 * k, head.y - 6 * k + sin(a) * 5.5 * k))
	draw_colored_polygon(brim, sil)
	draw_rect(Rect2(cx - 14 * k, head.y - 13 * k, 28 * k, 4.5 * k), Color(col, 0.9))
	# rim light
	draw_arc(head, 14.5 * k, -PI * 0.15, PI * 0.55, 12, Color(col.lightened(0.4), 0.6), maxf(1.0, 1.4 * k))

	# Venue crest medallion on chest (ensures instant venue recognition in monochrome)
	var med_c := Vector2(cx, base - 20 * k)
	var med_r := 15.0 * k
	draw_circle(med_c, med_r, Color("14100c"))
	draw_circle(med_c, med_r, Color(col, 0.35))
	draw_arc(med_c, med_r, 0, TAU, 24, Color(T.BRASS, 0.85), maxf(1.0, 1.2 * k))
	var v_icon: Texture2D = T.venue_icon(str(card.get("barId", "")))
	if v_icon != null:
		var isz := 20.0 * k
		draw_texture_rect(v_icon, Rect2(med_c - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false, Color(col.lightened(0.5), 0.98))


func _draw_badge(center: Vector2, k: float) -> void:
	# Police raid aura and spotlight
	draw_circle(center, 38 * k, Color(T.DANGER, 0.22))
	draw_circle(center, 28 * k, Color(T.POLICE_BLUE, 0.20))

	# Inked raid stamp circle
	draw_arc(center, 34 * k, 0, TAU, 32, Color(T.DANGER, 0.85), maxf(1.5, 2.0 * k))
	draw_arc(center, 30 * k, 0, TAU, 32, Color(T.DANGER, 0.45), maxf(1.0, 1.0 * k))

	# Chicago Police Star Shield Badge (Vector SVG)
	var p_icon: Texture2D = T.police_icon()
	if p_icon != null:
		var bsz := 46.0 * k
		draw_texture_rect(p_icon, Rect2(center - Vector2(bsz, bsz) * 0.5, Vector2(bsz, bsz)), false, Color("ffd770"))
	else:
		var pts: PackedVector2Array = []
		for i in range(10):
			var r := 26.0 * k if i % 2 == 0 else 11.5 * k
			var a := -PI / 2.0 + i * PI / 5.0
			pts.append(center + Vector2(cos(a), sin(a)) * r)
		draw_colored_polygon(pts, T.GOLD)
		draw_circle(center, 8.5 * k, Color("2a1210"))
		draw_circle(center, 5.0 * k, T.DANGER)

	# Raid siren beams
	draw_line(center + Vector2(-38 * k, -26 * k), center + Vector2(-26 * k, -18 * k), Color(T.POLICE_BLUE, 0.9), 2.2 * k)
	draw_line(center + Vector2(38 * k, -26 * k), center + Vector2(26 * k, -18 * k), Color(T.DANGER, 0.9), 2.2 * k)


func _draw_die(r: Rect2, n: int, k: float) -> void:
	W.draw_die_pips(self, r, n, Color("faf3e0"), T.BRASS, Color("16100a"), k, 1.6)


## ----- poster face: a card lying on a venue poster. Keeps the artwork, the die, ZOCKER/RAZZIA and the PLAYER NAME legible.
func _draw_mini_face(w: float, h: float) -> void:
	var k := w / 100.0
	var col := T.bar_color(card["barId"])
	var razzia := is_razzia()
	_sb(Color(0, 0, 0, 0.5), Color(0, 0, 0, 0), 0, 7.0 * k).draw(get_canvas_item(), Rect2(2.0 * k, 3.5 * k, w, h))
	_sb(Color("17120c") if not razzia else Color("0d1016"), Color("c8d4e3") if razzia else Color("e8d8b5"), maxf(1.8, 2.4 * k), 7.0 * k).draw(get_canvas_item(), Rect2(0, 0, w, h))
	var nfs := T.fs(10.5 * k, 1.6)
	var nb := nfs * 1.35
	var r1 := maxf(nfs * 1.5, h * 0.17)
	var art := Rect2(3.0 * k, 3.0 * k, w - 6.0 * k, h - 3.0 * k - 3.0 * k - r1 - 2.0 * k - nb - 3.0 * k)
	var tex: Texture2D = T.art("razzia", str(card.get("barId", ""))) if razzia else T.art("zocker", str(card["barId"]))
	if tex != null:
		T.draw_cover(self, tex, art, 0.35)
	else:
		_draw_art_fallback(art, col, razzia, art.size.x / 130.0)
	if razzia:
		_venue_wash(art, col)
		# Compact crimson-gold police star crest in top-left (leaves art unobstructed)
		var m_cr := Rect2(art.position.x + 2.5 * k, art.position.y + 2.5 * k, maxf(14.0, 18.0 * k), maxf(14.0, 18.0 * k))
		_sb(Color("7a1317f0"), Color("f2cf78"), maxf(1.0, 1.2 * k), 2.5 * k).draw(get_canvas_item(), m_cr)
		_draw_police_star(m_cr.get_center(), m_cr.size.x * 0.33, Color("ffe28a"))
		draw_rect(art, Color("c8342d", 0.65), false, maxf(1.0, 1.1 * k))
	else:
		draw_rect(art, Color(T.GOLD, 0.48), false, maxf(1.0, 1.0 * k))
	var y1 := art.end.y + 2.5 * k
	# Crisp club-color Art Deco divider bar above mini nameplate
	draw_rect(Rect2(3.0 * k, art.end.y, w - 6.0 * k, 2.2 * k), col)
	var d := minf(r1, w * 0.4)
	if razzia:
		_draw_die_police(Rect2(w - 4.0 * k - d, y1, d, d), int(card["dieSymbol"]), k * 0.9, col)
	else:
		_draw_die(Rect2(w - 4.0 * k - d, y1, d, d), int(card["dieSymbol"]), k * 0.9)
	var label: String = T.t("단속!") if razzia else str(T.BAR_SHORT.get(str(card.get("barId", "")), ""))
	var lf := T.font("stamp" if razzia else "title", 800)
	var lpx := int(round(T.fs(9.5 * k, 1.5)))
	var room := w - 8.0 * k - d - 4.0 * k
	while lpx > 10 and lf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, lpx).x > room:
		lpx -= 1
	var readable_word: bool = lpx * T.phys(self) >= 6.5 and lf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, lpx).x <= room
	if razzia and not readable_word:
		# too small for the word: a police band with a star across the top of the art says RAZZIA by shape, not by colour
		var band := Rect2(art.position, Vector2(art.size.x, maxf(6.0, art.size.y * 0.2)))
		draw_rect(band, Color(col, 0.92))
		var sc := band.get_center()
		var sr := band.size.y * 0.38
		_draw_police_star(sc, sr, Color("fff4d8"))
	elif not razzia and not readable_word:
		var v_ico: Texture2D = T.venue_icon(str(card.get("barId", "")))
		if v_ico != null:
			draw_texture_rect(v_ico, Rect2(5.0 * k, y1 + (d - 12.0 * k) * 0.5, 12.0 * k, 12.0 * k), false, Color(col.lightened(0.4), 0.95))
	if readable_word:
		T.note_text(self, lpx, label)
		draw_string(lf, Vector2(5.0 * k, y1 + d * 0.5 + lpx * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, room, lpx, Color("ffd770") if razzia else T.GOLD)
	if caption != "":
		var by := y1 + r1 + 2.0 * k
		draw_rect(Rect2(4.0 * k, by, w - 8.0 * k, nb), Color(0, 0, 0, 0.66))
		var nf := T.font("ui", 700)
		var npx := int(round(nfs))
		while npx > 10 and nf.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, npx).x > w - 10.0 * k:
			npx -= 1
		T.note_text(self, npx, caption)
		draw_string(nf, Vector2(5.0 * k, by + nb * 0.5 + npx * 0.36), caption, HORIZONTAL_ALIGNMENT_CENTER, w - 10.0 * k, npx, T.TEXT)


## ----- table face (v38): the played card, turned over on the felt beside the deck -----
## Reads top to bottom: WHERE (venue ribbon, or the police band with its target) -> the card's art -> HOW STRONG (the die,
## set into the art's lower edge) -> WHO (brass name plate). Every word appears once.
func _draw_table_face(w: float, h: float) -> void:
	var k := w / 64.0
	var col := T.bar_color(str(card.get("barId", "")))
	var razzia := is_razzia()
	var ci := get_canvas_item()
	var rad := 5.0 * k
	# lying on the felt: a soft two-step shadow toward the player, then a paper edge for its thickness
	_sb(Color(0, 0, 0, 0.28), Color(0, 0, 0, 0), 0, rad * 1.6).draw(ci, Rect2(-1.0 * k, 3.0 * k, w + 2.0 * k, h + 2.5 * k))
	_sb(Color(0, 0, 0, 0.42), Color(0, 0, 0, 0), 0, rad).draw(ci, Rect2(0.6 * k, 1.8 * k, w, h))
	_sb(Color("b9a785"), Color(0, 0, 0, 0), 0, rad).draw(ci, Rect2(0, 1.2 * k, w, h))
	var frame := Color("c8342d") if razzia else col
	_sb(Color("15100b"), frame, maxf(1.5, 2.0 * k), rad).draw(ci, Rect2(0, 0, w, h))
	# the plate at the bottom (who played it) and the art above it
	var plate_h := 15.0 * k if caption != "" else 0.0
	var pad := 2.6 * k
	var art := Rect2(pad, pad, w - pad * 2.0, h - pad * 2.0 - plate_h)
	var tex: Texture2D = T.art("razzia", str(card.get("barId", ""))) if razzia else T.art("zocker", str(card.get("barId", "")))
	if tex != null:
		T.draw_cover(self, tex, art, 0.3)
	else:
		_draw_art_fallback(art, col, razzia, art.size.x / 130.0)
	# the art darkens toward its lower edge so the die stands clear; raid art takes the target's colour
	draw_polygon(PackedVector2Array([Vector2(art.position.x, art.position.y + art.size.y * 0.45), Vector2(art.end.x, art.position.y + art.size.y * 0.45), art.end, Vector2(art.position.x, art.end.y)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0.04, 0.03, 0.02, 0.72), Color(0.04, 0.03, 0.02, 0.72)]))
	if razzia:
		_venue_wash(art, col)
	draw_rect(art, Color(T.GOLD, 0.42), false, maxf(1.0, 0.9 * k))
	# the ribbon across the top of the art
	var rb := Rect2(art.position.x, art.position.y, art.size.x, 13.0 * k)
	var phys := T.phys(self)
	if razzia:
		draw_rect(rb, Color("7d181c"))
		var st := 3.4 * k                               # hazard chevrons at both ends: police by shape, not only colour
		for side in [0, 1]:
			var x0: float = rb.position.x if side == 0 else rb.end.x - st * 2.0
			for j in 2:
				var xx := x0 + float(j) * st
				draw_colored_polygon(PackedVector2Array([Vector2(xx, rb.position.y), Vector2(xx + st * 0.5, rb.position.y), Vector2(xx + st, rb.end.y), Vector2(xx + st * 0.5, rb.end.y)]), Color("f2cf78"))
		draw_rect(Rect2(rb.position.x, rb.end.y, rb.size.x, maxf(1.0, 1.4 * k)), col)     # the target venue's colour under it
	else:
		draw_rect(rb, col)
		draw_rect(Rect2(rb.position.x, rb.end.y - maxf(1.0, 0.8 * k), rb.size.x, maxf(1.0, 0.8 * k)), Color(0, 0, 0, 0.35))
	var label: String = ("→ " + str(T.BAR_SHORT.get(str(card.get("barId", "")), ""))) if razzia else str(T.BAR_SHORT.get(str(card.get("barId", "")), ""))
	var lf := T.font("stamp" if razzia else "title", 800)
	var room := rb.size.x - (15.5 * k if razzia else 4.0 * k)     # raid: clear of the chevrons
	var lpx := int(round(8.4 * k))
	while lpx > 6 and lf.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, lpx).x > room:
		lpx -= 1
	var ink := Color("f6d97e") if razzia else _on_color_ink(col)
	if lpx * phys >= 6.0:
		T.note_text(self, lpx, label)
		draw_string(lf, Vector2(rb.position.x + (rb.size.x - room) / 2.0, rb.get_center().y + lpx * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, room, lpx, ink)
	elif razzia:
		_draw_police_star(rb.get_center(), rb.size.y * 0.36, Color("fff4d8"))
	else:
		var v_ico: Texture2D = T.venue_icon(str(card.get("barId", "")))
		if v_ico != null:
			draw_texture_rect(v_ico, Rect2(rb.get_center() - Vector2(5.0, 5.0) * k, Vector2(10.0, 10.0) * k), false, ink)
	if razzia:                                          # a small police crest under the band
		var cr := Rect2(art.position.x + 2.0 * k, rb.end.y + 2.5 * k, 11.0 * k, 11.0 * k)
		_sb(Color("7a1317f0"), Color("f2cf78"), maxf(1.0, 0.9 * k), 2.0 * k).draw(ci, cr)
		_draw_police_star(cr.get_center(), cr.size.x * 0.33, Color("ffe28a"))
	# the die, set into the lower edge of the art: a casino die with a shadow under it
	var d := minf(w * 0.42, art.size.y * 0.42)
	var dr := Rect2(w / 2.0 - d / 2.0, art.end.y - d * 0.62, d, d)
	_sb(Color(0, 0, 0, 0.45), Color(0, 0, 0, 0), 0, d * 0.22).draw(ci, Rect2(dr.position + Vector2(0.8 * k, 2.2 * k), dr.size))
	if razzia:
		_draw_die_police(dr, int(card.get("dieSymbol", 1)), k * 0.75, col)
	else:
		_draw_die(dr, int(card.get("dieSymbol", 1)), k * 0.75)
	# the brass name plate
	if caption != "":
		var pr := Rect2(pad, h - pad - plate_h + 0.6 * k, w - pad * 2.0, plate_h - 0.6 * k)
		draw_rect(pr, Color("231710"))
		draw_rect(Rect2(pr.position.x, pr.position.y, pr.size.x, maxf(1.0, 1.0 * k)), Color(T.BRASS, 0.9))
		var me := caption == tr("나") or caption == "나"
		var nf := T.font("ui", 800 if me else 700)
		var npx := int(round(8.6 * k))
		while npx > 6 and nf.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, npx).x > pr.size.x - 4.0 * k:
			npx -= 1
		T.note_text(self, npx, caption)
		draw_string(nf, Vector2(pr.position.x + 2.0 * k, pr.get_center().y + npx * 0.38 + 0.4 * k), caption, HORIZONTAL_ALIGNMENT_CENTER, pr.size.x - 4.0 * k, npx, T.GOLD_LIGHT if me else T.TEXT)
	# the inner brass line and, while it turns over, a band of lamp light crossing the card
	_sb(Color(0, 0, 0, 0), Color(T.GOLD, 0.28), maxf(1.0, 0.8 * k), rad * 0.7).draw(ci, Rect2(1.6 * k, 1.6 * k, w - 3.2 * k, h - 3.2 * k))
	if glint >= 0.0 and glint <= 1.0:
		var gx := lerpf(-w * 0.6, w * 1.4, glint)
		var gw := w * 0.28
		var a := sin(glint * PI) * 0.32
		var poly := PackedVector2Array([Vector2(gx, 0), Vector2(gx + gw, 0), Vector2(gx + gw - h * 0.35, h), Vector2(gx - h * 0.35, h)])
		var clipped := Geometry2D.intersect_polygons(poly, PackedVector2Array([Vector2(1, 1), Vector2(w - 1, 1), Vector2(w - 1, h - 1), Vector2(1, h - 1)]))
		for cp in clipped:
			draw_colored_polygon(cp, Color(1.0, 0.92, 0.7, a))


## ----- compact face (stack under a bar, table slots) -----
func _draw_compact(w: float, h: float) -> void:
	var k := w / 52.0
	var col := T.bar_color(card["barId"])
	var razzia := is_razzia()
	_sb(Color(0, 0, 0, 0.45), Color(0, 0, 0, 0), 0, 6.0 * k).draw(get_canvas_item(), Rect2(1.5 * k, 2.5 * k, w, h))
	_sb(Color("17120c") if not razzia else Color("0d1016"), Color("c8d4e3") if razzia else col, 2.2 * k, 6.0 * k).draw(get_canvas_item(), Rect2(0, 0, w, h))
	var f := T.font("stamp" if razzia else "title", 800)
	var label: String = "RAID" if razzia else str(T.BAR_SHORT.get(str(card.get("barId", "")), ""))
	var tcol := Color("f6d97e") if razzia else _on_color_ink(col)
	if razzia:
		draw_rect(Rect2(2.5 * k, 2.5 * k, w - 5.0 * k, 11.5 * k), Color("7d181c"))
	else:
		draw_rect(Rect2(2.5 * k, 2.5 * k, w - 5.0 * k, 11.5 * k), col)
	var phys := T.phys(self)
	var words_ok: bool = 8.2 * k * phys >= 6.0          # too small to read (a played card beside a rail chip on a phone)?
	if words_ok:
		_text(label, Vector2(3 * k, 11.8 * k), f, 7.8 * k if razzia else 8.2 * k, tcol, w - 6 * k, HORIZONTAL_ALIGNMENT_CENTER)
	elif razzia:
		draw_rect(Rect2(3 * k, 3 * k, w - 6 * k, 11 * k), Color(col, 0.95))     # the police band says RAZZIA by shape
		var sc := Vector2(w / 2.0, 8.5 * k)
		_draw_police_star(sc, 4.2 * k, Color("fff4d8"))
	else:
		var v_ico: Texture2D = T.venue_icon(str(card.get("barId", "")))
		if v_ico != null:
			draw_texture_rect(v_ico, Rect2((w - 9.0 * k) / 2.0, 4.0 * k, 9.0 * k, 9.0 * k), false, Color(col.lightened(0.4), 0.95))
	var d := minf(w - 14 * k, h * (0.32 if caption != "" else 0.40))
	if razzia:
		_draw_die_police(Rect2((w - d) / 2.0, 17 * k, d, d), int(card["dieSymbol"]), k * 0.9, T.DANGER)
	else:
		_draw_die(Rect2((w - d) / 2.0, 17 * k, d, d), int(card["dieSymbol"]), k * 0.9)
	if h > 56.0 * k and words_ok:
		var cf := T.font("title", 600)
		var fit := T.fit_bar_name(str(card["barId"]), cf, int(round(T.fs(6.4 * k, 1.6))), int(round(5.0 * k)), w - 4 * k, true)
		T.note_text(self, fit["px"], fit["text"])
		draw_string(cf, Vector2(2 * k, h - (22.0 * k if caption != "" else 5 * k)), fit["text"], HORIZONTAL_ALIGNMENT_CENTER, w - 4 * k, int(fit["px"]), Color(T.TEXT_DIM, 0.9))
	_caption_band(w, h, k)


## Player-name tag: a dark band INSIDE the bottom of the card (readable, never clipped by the tray edge).
func _caption_band(w: float, h: float, k: float) -> void:
	if caption == "":
		return
	var fsz := T.fs(7.4 * k if w < 84.0 else 9.5 * k, 1.9)
	var bh := fsz * 1.45
	draw_rect(Rect2(3.0 * k, h - bh - 3.0 * k, w - 6.0 * k, bh), Color(0, 0, 0, 0.62))
	_text(caption, Vector2(3.0 * k, h - 3.0 * k - bh * 0.24), T.font("ui", 700), fsz, T.TEXT, w - 6.0 * k, HORIZONTAL_ALIGNMENT_CENTER)


## ----- back -----
func _draw_back(w: float, h: float) -> void:
	var k := w / 130.0
	_sb(Color(0, 0, 0, 0.50), Color(0, 0, 0, 0), 0, 8.0 * k).draw(get_canvas_item(), Rect2(2.5 * k, 4.0 * k, w, h))
	_sb(T.FRAME_OUTLINE, T.FRAME_OUTLINE, 2.0, 9.0 * k).draw(get_canvas_item(), Rect2(-1.0, -1.0, w + 2.0, h + 2.0))
	# v26: the chosen back (records CARD_BACKS): a tint of the back art and its frame colour. back_style forces one
	# (the picker in the records screen shows every back); "" = the player's setting.
	var bs: Dictionary = Rec.card_back(back_style if back_style != "" else Settings.card_back)
	var frame_col: Color = bs["frame"] if str(bs["id"]) != "classic" else T.FRAME_MUTED
	_sb(Color("120d09"), frame_col, maxf(1.5, 2.4 * k), 8.0 * k).draw(get_canvas_item(), Rect2(0, 0, w, h))
	var back_tex: Texture2D = T.art("back")
	if back_tex != null:
		var pad := maxf(2.0, 3.0 * k)
		T.draw_cover(self, back_tex, Rect2(pad, pad, w - pad * 2.0, h - pad * 2.0), 0.5, bs["mod"])
		_sb(Color(0, 0, 0, 0), frame_col, maxf(1.5, 2.4 * k), 8.0 * k).draw(get_canvas_item(), Rect2(0, 0, w, h))
		if str(bs["id"]) != "classic":
			draw_rect(Rect2(pad + 3.0 * k, pad + 3.0 * k, w - 2.0 * pad - 6.0 * k, h - 2.0 * pad - 6.0 * k), Color(frame_col, 0.7), false, maxf(1.0, 1.2 * k))
		_caption_band(w, h, w / 52.0 if w < 84.0 else k)
		return
	var inner := Rect2(7 * k, 7 * k, w - 14 * k, h - 14 * k)
	draw_rect(inner, Color(T.GOLD_DIM, 0.55), false, maxf(1.0, 1.2 * k))
	# diamond lattice
	var step := 18.0 * k
	var x := inner.position.x - inner.size.y
	while x < inner.end.x:
		var a := Vector2(x, inner.end.y)
		var b := Vector2(x + inner.size.y, inner.position.y)
		_draw_clipped_line(a, b, inner, Color(T.GOLD_DIM, 0.28), maxf(1.0, k))
		var a2 := Vector2(x, inner.position.y)
		var b2 := Vector2(x + inner.size.y, inner.end.y)
		_draw_clipped_line(a2, b2, inner, Color(T.GOLD_DIM, 0.28), maxf(1.0, k))
		x += step
	var c := Vector2(w / 2.0, h / 2.0)
	var dr := minf(w, h) * 0.26
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -dr), c + Vector2(dr * 0.78, 0), c + Vector2(0, dr), c + Vector2(-dr * 0.78, 0)]), Color("120d09"))
	draw_polyline(PackedVector2Array([c + Vector2(0, -dr), c + Vector2(dr * 0.78, 0), c + Vector2(0, dr), c + Vector2(-dr * 0.78, 0), c + Vector2(0, -dr)]), T.GOLD, maxf(1.0, 1.6 * k))
	_text("Z", Vector2(c.x - dr, c.y + dr * 0.32), T.font("stamp"), dr * 0.95, T.GOLD, dr * 2.0, HORIZONTAL_ALIGNMENT_CENTER)
	_caption_band(w, h, w / 52.0 if w < 84.0 else k)


func _draw_clipped_line(a: Vector2, b: Vector2, r: Rect2, color: Color, width: float) -> void:
	# clip a 45 degree line to the rect (simple parametric clip)
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for axis in [0, 1]:
		var p := a[axis]
		var q := d[axis]
		var lo: float = r.position[axis]
		var hi: float = r.end[axis]
		if absf(q) < 0.0001:
			if p < lo or p > hi:
				return
		else:
			var ta := (lo - p) / q
			var tb := (hi - p) / q
			if ta > tb:
				var tmp := ta
				ta = tb
				tb = tmp
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1:
				return
	draw_line(a + d * t0, a + d * t1, color, width)

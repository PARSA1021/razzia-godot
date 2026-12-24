extends Control
## One bar (venue). Two presentations of the same data:
##   "card": tall venue card + room below it for the cards played there (landscape / casino table mode)
##   "row" : one compact row with the played cards on the right            (portrait / comfortable mode)
## Never colour-only (docs/05 §6): name, icon and amount are always drawn.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const CardView = preload("res://ui/card_view.gd")
const Settings = preload("res://ui/settings.gd")

signal chosen(bar_id)
signal info_requested(bar_id)      # a tap while the venue is not an answer to a prompt: show what is known about it

var bar_id := ""
var mode := "card"
var money := 0                   # target amount (engine truth as last replayed)
var shown := 0.0                 # animated amount
var money_cards := 0: set = _set_money_cards
var highlight := false: set = _set_highlight
var is_hot := false: set = _set_is_hot
var clickable := false: set = _set_clickable
var flash := 0.0: set = _set_flash
var venue_h := 200.0             # card mode: height of the venue card, the rest of `size.y` holds the stack
var mini_size := Vector2(52, 72)
var minis: Array = []
var hovering := false
var focused := false: set = _set_focused
var _tween: Tween
## This round's extra money card (the dealer's free card): stays on the venue as a gold tag until the venue is paid out
## or the next round starts, so "where did the extra money go?" can always be answered by looking at the table.
var extra_amount := 0
var extra_by := ""
## While the human dealer is choosing: the hovered / focused venue previews what the card would do ("+$20,000 → $65,000").
var preview_extra := 0
var intel_target := ""
var boss_target_name := ""
var boss_target_bounty := 0
var _tag: Control = null
## v34: police on the way — a police card has landed here and the raid has not been settled yet. Red and blue
## lamps run round the venue's frame until it is (board_replay clears it). Visual only.
var alarm := false: set = _set_alarm
var _alarm_t := 0.0
var _alarm_k := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND     # v36: a venue can be opened / chosen
	set_process(false)          # v34: only the police alarm animates (it turns processing on while it shows)


func _ready() -> void:
	set_process(alarm or _alarm_k > 0.0)       # Godot turns _process on at ready; only the alarm needs it


func setup(p_bar_id: String) -> void:
	bar_id = p_bar_id
	_update_tooltip()
	queue_redraw()


func _set_money_cards(v: int) -> void:
	money_cards = v
	_update_tooltip()
	queue_redraw()


func _update_tooltip() -> void:
	tooltip_text = tr("돈 카드 %d장") % money_cards


func _set_extra_redraw() -> void:
	queue_redraw()
	_redraw_tag()


func _set_highlight(v: bool) -> void:
	highlight = v
	queue_redraw()
	_redraw_tag()


func _set_is_hot(v: bool) -> void:
	if is_hot != v:
		is_hot = v
		queue_redraw()


func set_extra(amount: int, by: String) -> void:
	extra_amount = amount
	extra_by = by
	_ensure_tag()
	_set_extra_redraw()


func set_preview(amount: int) -> void:
	preview_extra = amount
	_ensure_tag()
	_set_extra_redraw()


func set_intel(target_name: String) -> void:
	intel_target = target_name
	_ensure_tag()
	_set_extra_redraw()


func set_boss_target(b_name: String, bounty: int = 0) -> void:
	boss_target_name = b_name
	boss_target_bounty = bounty
	_ensure_tag()
	_set_extra_redraw()


func sibling_hovered() -> bool:
	var par := get_parent()
	if par == null:
		return false
	for c in par.get_children():
		if c != self and c.get_script() == get_script() and c.hovering and c.clickable:
			return true
	return false


func _ensure_tag() -> void:
	if _tag == null or not is_instance_valid(_tag):
		_tag = ExtraTag.new()
		_tag.bar = self
		add_child(_tag)


func _redraw_tag() -> void:
	if _tag != null and is_instance_valid(_tag):
		_tag.size = size
		_tag.queue_redraw()


## The status ribbon rect (bar-local), for the extra-money flight that lands cleanly in the ribbon slot.
func extra_tag_rect() -> Rect2:
	if mode == "card":
		var k := size.x / 190.0
		return Rect2(6.0 * k, 32.0 * k, size.x - 12.0 * k, 22.0 * k)
	var h := size.y
	return Rect2(size.x * 0.30, h * 0.52, size.x * 0.24, h * 0.40)


## Drawn in row mode only (card mode renders all round statuses in its fixed StatusRibbon slot under the header).
class ExtraTag extends Control:
	var bar: Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 20
		z_as_relative = true

	func _draw() -> void:
		if bar == null or bar.mode == "card":
			return
		# Once cards have landed on the venue for reveal/settlement, hide the tag so it never covers played cards
		if not bar.minis.is_empty():
			return
		var amount: int = bar.extra_amount
		var preview: bool = false
		if amount <= 0 and bar.preview_extra > 0 and bar.clickable and (bar.hovering or (bar.focused and not bar.sibling_hovered())):
			preview = true          # one preview at a time: the mouse wins over the keyboard / pad focus
		var intel: bool = (amount <= 0 and not preview and bar.intel_target != "")
		if amount <= 0 and not preview and not intel:
			return
		var T2 = T
		var r: Rect2 = bar.extra_tag_rect()
		var k: float = r.size.y / 42.0
		var line1 := ""
		var line2 := ""
		if intel:
			line1 = T2.t("정보: %s") % bar.intel_target
			line2 = T2.t("첩보 입수")
		elif preview:
			line1 = "+%s" % T2.money(bar.preview_extra)
			line2 = T2.t("놓으면 %s") % T2.money(bar.money + bar.preview_extra)
		else:
			line1 = T2.t("추가 +%s") % T2.money(amount)
			line2 = (T2.t("딜러 %s") % T2.t(bar.extra_by)) if bar.extra_by != "" else T2.t("딜러의 추가 카드")
		var f1: Font = T2.font("money", 800)
		var f2: Font = T2.font("ui", 700)
		var s1: int = int(round(T2.fs(17.0 * k, 1.3)))
		var s2: int = int(round(T2.fs(12.5 * k, 1.4)))
		# shrink to the plate (never below 10 px)
		while s1 > 10 and f1.get_string_size(line1, HORIZONTAL_ALIGNMENT_LEFT, -1, s1).x > r.size.x - 12.0 * k:
			s1 -= 1
		while s2 > 10 and f2.get_string_size(line2, HORIZONTAL_ALIGNMENT_LEFT, -1, s2).x > r.size.x - 12.0 * k:
			s2 -= 1
		var tw: float = maxf(f1.get_string_size(line1, HORIZONTAL_ALIGNMENT_LEFT, -1, s1).x, f2.get_string_size(line2, HORIZONTAL_ALIGNMENT_LEFT, -1, s2).x) + 16.0 * k
		var plate := Rect2(r.position + Vector2((r.size.x - minf(tw, r.size.x)) / 2.0, 0), Vector2(minf(tw, r.size.x), maxf(r.size.y, s1 + s2 + 8.0)))
		var sb := StyleBoxFlat.new()
		sb.anti_aliasing = true
		sb.set_corner_radius_all(int(7.0 * k))
		if intel:
			sb.bg_color = Color(0.12, 0.08, 0.04, 0.94)
			sb.border_color = T2.BRASS
			sb.set_border_width_all(2)
		elif preview:
			sb.bg_color = Color(0.06, 0.05, 0.03, 0.88)
			sb.border_color = T2.GOLD
			sb.set_border_width_all(2)
		else:
			sb.bg_color = T2.GOLD
			sb.border_color = T.IVORY
			sb.set_border_width_all(1)
			sb.shadow_color = Color(0, 0, 0, 0.55)
			sb.shadow_size = int(5.0 * k)
		sb.draw(get_canvas_item(), plate)
		var c1: Color = T2.GOLD if (preview or intel) else T.WALNUT
		var c2: Color = T.IVORY if (preview or intel) else T.WALNUT_HI
		T2.note_text(self, s1, line1)
		T2.note_text(self, s2, line2)
		draw_string(f1, Vector2(plate.position.x, plate.position.y + 4.0 + s1 * 0.95), line1, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, s1, c1)
		draw_string(f2, Vector2(plate.position.x, plate.position.y + 6.0 + s1 + s2 * 0.9), line2, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x, s2, c2)


func _set_clickable(v: bool) -> void:
	clickable = v
	queue_redraw()
	_redraw_tag()


func _set_flash(v: float) -> void:
	flash = v
	queue_redraw()


func set_money(n: int, dur: float = 0.0) -> void:
	money = n
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if dur <= 0.0 or not is_inside_tree():
		shown = float(n)
		queue_redraw()
		return
	_tween = create_tween()
	_tween.tween_method(func(v: float): shown = v; queue_redraw(), shown, float(n), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func pulse(dur: float = 0.6) -> void:
	if not is_inside_tree() or dur <= 0.0:
		return
	var tw := create_tween()
	tw.tween_property(self, "flash", 1.0, dur * 0.25)
	tw.tween_property(self, "flash", 0.0, dur * 0.75)


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if not pressed:
		return
	if clickable:
		chosen.emit(bar_id)           # placing the extra money card: the venue is the answer to a prompt
	else:
		info_requested.emit(bar_id)   # otherwise a tap just asks about the venue (card count, who is in)
	accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER or what == NOTIFICATION_MOUSE_EXIT:
		hovering = what == NOTIFICATION_MOUSE_ENTER
		queue_redraw()
		var par := get_parent()
		if par != null:                 # the focused venue's preview steps aside while the mouse is on another venue
			for c in par.get_children():
				if c.get_script() == get_script():
					c._redraw_tag()
	elif what == NOTIFICATION_RESIZED:
		layout_minis()
		_place_stamp()
		queue_redraw()
		_redraw_tag()


## ---------- played cards under / beside the bar ----------

var expected := 0                # how many cards will lie here once the reveal is over (so earlier landings never reflow)


## Card mode: cards lie on the lower part of the poster in a grid of 2 columns (no overlap, so art + name + die stay readable);
## the grid is as large as the poster allows and fills from the bottom up. Row mode (list view): a single row on the right.
func mini_rects(n: int) -> Array:
	var out := []
	if n <= 0:
		return out
	if mode == "card":
		var k := size.x / 190.0
		var gap := 5.0 * k
		var ribbon_cnt := mini(2, _active_status_items().size())
		var ribbon_h := (float(ribbon_cnt) * 20.0 * k + 3.0 * k) if ribbon_cnt > 0 else 0.0
		var top := 34.0 * k + ribbon_h
		var bottom := venue_h - 54.0 * k
		var reg_h := maxf(10.0, bottom - top)
		var cols := 1 if n == 1 else 2
		var rows := ceili(float(n) / float(cols))
		# Keep cards comfortably large (full mini-art, never squashed into tiny unreadable boxes); cascade rows cleanly when 5+ cards stack
		var mw := minf(size.x * (0.52 if n == 1 else 0.44), (reg_h - gap) / (2.0 * 1.38) if rows >= 2 else reg_h / 1.38)
		var mh := mw * 1.38
		var step_y := mh + gap if rows <= 1 else minf(mh + gap, maxf(18.0 * k, (reg_h - mh) / float(rows - 1)))
		for i in range(n):
			var r := i / cols                       # row counted from the bottom
			var c := i % cols
			var in_row := mini(cols, n - r * cols)
			var row_w := float(in_row) * mw + float(in_row - 1) * gap
			var x := (size.x - row_w) / 2.0 + float(c) * (mw + gap)
			var y := bottom - mh - float(r) * step_y
			out.append(Rect2(Vector2(x, y), Vector2(mw, mh)))
	else:
		var avail_w := size.x * 0.52
		var step_x := 0.0 if n == 1 else minf(mini_size.x * 1.04, (avail_w - mini_size.x) / float(n - 1))
		var total := mini_size.x + step_x * (n - 1)
		var x0 := size.x - total - 10.0
		for i in range(n):
			out.append(Rect2(Vector2(x0 + step_x * i, (size.y - mini_size.y) / 2.0), mini_size))
	return out


func layout_minis() -> void:
	var rects := mini_rects(maxi(minis.size(), expected))
	for i in range(minis.size()):
		var cv: Control = minis[i]
		cv.size = rects[i].size
		cv.position = rects[i].position
		cv.z_index = i


## Adds a (compact) card to the stack. Returns the CardView.
func add_mini(card: Dictionary, caption: String, face_up := true) -> Control:
	var cv := CardView.new()
	cv.card = card
	cv.face_up = face_up
	cv.caption = caption
	cv.art_mini = mode == "card"
	add_child(cv)
	minis.append(cv)
	layout_minis()
	queue_redraw()
	return cv


func clear_minis() -> void:
	expected = 0
	for m in minis:
		if is_instance_valid(m):
			m.queue_free()
	minis.clear()
	queue_redraw()


## Where card number `index` (of `total` that will lie here) lands, in global coordinates.
func slot_global_rect(index: int, total: int) -> Rect2:
	var rects := mini_rects(maxi(total, index + 1))
	var r: Rect2 = rects[index]
	var xf := get_global_transform_with_canvas()
	return Rect2(xf * r.position, r.size * xf.get_scale())


func global_center() -> Vector2:
	return get_global_transform_with_canvas() * (size / 2.0)


## v25: where the pot readout sits (bottom plate of the poster). Payouts leave from here, so they never cross the
## outcome stamp in the middle of the art, and the eye sees the money leave the pot.
func global_pot() -> Vector2:
	if mode != "card" or venue_h <= 20.0:
		return global_center()
	var k := size.x / 190.0
	var bot_h := 48.0 * k
	return get_global_transform_with_canvas() * Vector2(size.x * 0.5, venue_h - 4.0 * k - bot_h * 0.5)


## ---------- drawing ----------

func _sb(bg: Color, border: Color, bw: float, radius: float) -> StyleBoxFlat:
	return W.sb(bg, border, maxi(0, int(round(bw))), maxi(0, int(round(radius))), Vector4.ZERO)


func _text(s: String, pos: Vector2, font: Font, fsize: float, color: Color, width: float = -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	W.draw_text(self, s, pos, font, fsize, color, width, align)


func _set_focused(v: bool) -> void:
	focused = v
	queue_redraw()
	_redraw_tag()


func _set_alarm(v: bool) -> void:
	alarm = v
	if _alarm_still():
		# v35: low-power presets / reduced motion — the lamps stand still (lit red and blue halves), no animation loop
		_alarm_k = 1.0 if v else 0.0
		set_process(false)
		queue_redraw()
		return
	if v:
		_alarm_k = maxf(_alarm_k, 0.01)
	set_process(true)
	queue_redraw()


func _alarm_still() -> bool:
	return Settings.reduce_motion or Settings.quality_effective in ["BATTERY", "DECK_40"]


func _process(delta: float) -> void:
	if alarm:
		_alarm_t += delta
		_alarm_k = minf(1.0, _alarm_k + delta * 4.0)
	else:
		_alarm_k = maxf(0.0, _alarm_k - delta * 3.0)
		if _alarm_k <= 0.0:
			set_process(false)
	queue_redraw()


## Two lamps (red, blue) chasing each other round the frame, with a soft wash on the edge they light.
func _draw_alarm() -> void:
	if _alarm_k <= 0.0:
		return
	var h := venue_h if mode == "card" else size.y
	var r := Rect2(-3, -3, size.x + 6, h + 6)
	var per := 2.0 * (r.size.x + r.size.y)
	var speed := 0.0 if _alarm_still() else 0.55
	for li in 2:
		var col := Color("e0393e") if li == 0 else Color("3f7bff")
		var head := fmod(_alarm_t * speed + 0.5 * float(li), 1.0)
		var seg := 0.22
		var steps := 14
		for k in steps:
			var t0 := head - seg * float(k) / float(steps)
			var t1 := head - seg * float(k + 1) / float(steps)
			var a := (1.0 - float(k) / float(steps)) * _alarm_k
			draw_line(_perim(r, per, t0), _perim(r, per, t1), Color(col, 0.9 * a), 6.0, true)
			draw_line(_perim(r, per, t0), _perim(r, per, t1), Color(col, 0.25 * a), 18.0, true)
	# the whole frame breathes faintly between the two colours (still: half and half)
	var mix := 0.5 if _alarm_still() else 0.5 + 0.5 * sin(_alarm_t * 5.0)
	draw_rect(r, Color(Color("e0393e").lerp(Color("3f7bff"), mix), 0.35 * _alarm_k), false, 2.0)


func _perim(r: Rect2, per: float, t: float) -> Vector2:
	var d := fposmod(t, 1.0) * per
	if d < r.size.x:
		return r.position + Vector2(d, 0)
	d -= r.size.x
	if d < r.size.y:
		return r.position + Vector2(r.size.x, d)
	d -= r.size.y
	if d < r.size.x:
		return r.position + Vector2(r.size.x - d, r.size.y)
	d -= r.size.x
	return r.position + Vector2(0, r.size.y - d)


func _draw() -> void:
	if bar_id == "":
		return
	if mode == "card":
		_draw_card_mode()
	else:
		_draw_row_mode()
	_draw_alarm()
	if focused:
		var fh := venue_h if mode == "card" else size.y
		_sb(Color(0, 0, 0, 0), T.IVORY, 3.0, 12.0).draw(get_canvas_item(), Rect2(-7, -7, size.x + 14, fh + 14))


func _frame_color() -> Color:
	if highlight or flash > 0.0:
		return T.GOLD.lerp(Color.WHITE, flash * 0.5)
	if clickable and hovering:
		return T.GOLD
	return T.BRASS


func _draw_deco_diamond(center: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(0, -r),
		center + Vector2(r * 0.75, 0),
		center + Vector2(0, r),
		center + Vector2(-r * 0.75, 0)
	]), color)


## Collects round statuses sorted by priority (max 2 displayed in the fixed StatusRibbon slot under the header):
##  -1 = Live dealer hover preview
##   0 = Boss Target Telegraph (counter-play bounty)
##   1 = Informant Intel
##   2 = Bonus / Dealer extra
##   3 = Top Pot
func _active_status_items() -> Array:
	var items: Array = []
	var show_preview: bool = extra_amount <= 0 and preview_extra > 0 and clickable and (hovering or (focused and not sibling_hovered()))
	if show_preview:
		items.append({
			"priority": -1,
			"text": "+%s → %s" % [T.money(preview_extra), T.money(money + preview_extra)],
			"bg": T.BG_PANEL_2,
			"fg": T.GOLD,
			"border": T.GOLD,
		})
	if boss_target_name != "":
		var b_lbl := tr("보스 표적 · +%s") % T.money_compact(boss_target_bounty) if boss_target_bounty > 0 else (tr("보스 표적 · %s") % boss_target_name)
		items.append({
			"priority": 0,
			"text": b_lbl,
			"icon": T.system_icon("status_boss"),
			"bg": T.BURGUNDY,
			"fg": T.GOLD_LIGHT,
			"border": T.RAID_RED.lightened(0.22),
		})
	if intel_target != "":
		items.append({
			"priority": 1,
			"text": T.t("정보: %s") % intel_target,
			"bg": T.FRAME_DARK,
			"fg": T.TEXT,
			"border": T.FRAME_MUTED,
		})
	if not show_preview and extra_amount > 0:
		var who := (" · %s" % T.t(extra_by)) if extra_by != "" else ""
		items.append({
			"priority": 2,
			"text": "+%s%s" % [T.money(extra_amount), who],
			"bg": T.WALNUT_HI,
			"fg": T.GOLD,
			"border": Color(T.GOLD, 0.85),
		})
	if is_hot and money >= 25000:
		items.append({
			"priority": 3,
			"text": tr("★ 최고 판돈"),
			"bg": T.BG_PANEL_2,
			"fg": T.GOLD,
			"border": Color(T.GOLD, 0.72),
		})
	items.sort_custom(func(a, b): return int(a["priority"]) < int(b["priority"]))
	return items


func _draw_card_mode() -> void:
	var w := size.x
	var vh := venue_h
	var k := w / 190.0
	var col := T.bar_color(bar_id)
	var active_emph: bool = highlight or flash > 0.0 or (clickable and hovering) or focused

	# 1. Unified drop shadow + dark outer outline separating every LocationCard from the green felt
	_sb(Color(0, 0, 0, 0.56), Color(0, 0, 0, 0), 0, 7.0 * k).draw(get_canvas_item(), Rect2(2.5 * k, 4.5 * k, w, vh))
	_sb(T.FRAME_OUTLINE, T.FRAME_OUTLINE, 2.0, 8.0 * k).draw(get_canvas_item(), Rect2(-1.0, -1.0, w + 2.0, vh + 2.0))

	# 2. Emphasis glow ONLY when active / targeted / hovered / focused (gold restraint!)
	if active_emph:
		_sb(Color(0, 0, 0, 0), Color(T.GOLD, 0.32 + 0.30 * flash), 6.0 * k, 11.0 * k).draw(get_canvas_item(), Rect2(-4.0 * k, -4.0 * k, w + 8.0 * k, vh + 8.0 * k))
		_sb(Color(0, 0, 0, 0), T.GOLD, 2.5 * k, 8.0 * k).draw(get_canvas_item(), Rect2(-1.5 * k, -1.5 * k, w + 3.0 * k, vh + 3.0 * k))

	# 3. Card base: Muted dark neutral frame by default; gold strictly when highlighted/interactive-active
	var frame_col: Color = T.GOLD.lerp(Color.WHITE, flash * 0.4) if active_emph else T.FRAME_MUTED
	_sb(T.INK, frame_col, maxf(1.8, 2.2 * k), 7.0 * k).draw(get_canvas_item(), Rect2(0, 0, w, vh))

	# 4. Fixed Slot 1 — Header (Venue 24px monochrome icon + Venue Name + CVD-safe accent rail)
	var header_rect := Rect2(4.0 * k, 4.0 * k, w - 8.0 * k, 27.0 * k)
	draw_rect(header_rect, T.BG_PANEL)
	draw_rect(Rect2(header_rect.position.x, header_rect.position.y, header_rect.size.x, 3.5 * k), col)
	draw_line(Vector2(header_rect.position.x, header_rect.end.y), Vector2(header_rect.end.x, header_rect.end.y), T.FRAME_MUTED, maxf(1.0, k))

	var tf := T.font("title", 700)
	var v_icon: Texture2D = T.venue_icon(bar_id)
	var ico_sz := 17.0 * k
	var avail_title_w := header_rect.size.x - (ico_sz + 18.0 * k if v_icon != null else 14.0 * k)
	var fit := T.fit_bar_name(bar_id, tf, int(round(maxf(T.MIN_SCREEN_PX, T.fs(14.0 * k, 1.35)))), int(T.MIN_FLOOR_PX), avail_title_w)
	var hs: int = int(fit["px"])
	var title: String = str(fit["text"])
	var tw := tf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, hs).x
	var grp_w := tw + (ico_sz + 6.0 * k if v_icon != null else 0.0)
	var gx := header_rect.position.x + (header_rect.size.x - grp_w) * 0.5
	var hy := header_rect.position.y + 3.5 * k + (header_rect.size.y - 3.5 * k) * 0.5
	if v_icon != null:
		draw_texture_rect(v_icon, Rect2(gx, hy - ico_sz * 0.5, ico_sz, ico_sz), false, col.lightened(0.22))
		gx += ico_sz + 6.0 * k
	T.note_text(self, hs, title)
	draw_string(tf, Vector2(gx, hy + hs * 0.36), title, HORIZONTAL_ALIGNMENT_LEFT, -1, hs, T.TEXT)

	# 5. Fixed Slot 2 — Unified Status Ribbon right beneath header (priority-sorted, max 2 badges; never floating on art!)
	var cur_y := header_rect.end.y + 2.0 * k
	var statuses := _active_status_items()
	var shown_st := mini(2, statuses.size())
	if shown_st > 0:
		var rf := T.font("ui", 700)
		var row_h := 19.0 * k
		for i in range(shown_st):
			var st: Dictionary = statuses[i]
			var sr := Rect2(5.0 * k, cur_y, w - 10.0 * k, row_h)
			_sb(st["bg"], st["border"], maxf(1.0, 1.1 * k), 3.0 * k).draw(get_canvas_item(), sr)
			var stxt: String = str(st["text"])
			var s_icon: Texture2D = st.get("icon", null) as Texture2D
			var ico_pad := (15.0 * k) if s_icon != null else 0.0
			var spx := int(round(maxf(T.MIN_SCREEN_PX, T.fs(12.0 * k, 1.25))))
			while spx > int(T.MIN_FLOOR_PX) and rf.get_string_size(stxt, HORIZONTAL_ALIGNMENT_LEFT, -1, spx).x > sr.size.x - 10.0 * k - ico_pad:
				spx -= 1
			T.note_text(self, spx, stxt)
			if s_icon != null:
				var tw_s := rf.get_string_size(stxt, HORIZONTAL_ALIGNMENT_LEFT, -1, spx).x
				var isz := 12.0 * k
				var sx0 := sr.position.x + maxf(4.0 * k, (sr.size.x - (tw_s + isz + 4.0 * k)) * 0.5)
				draw_texture_rect(s_icon, Rect2(sx0, sr.position.y + (row_h - isz) * 0.5, isz, isz), false, st["fg"])
				draw_string(rf, Vector2(sx0 + isz + 4.0 * k, sr.position.y + row_h * 0.5 + spx * 0.36), stxt, HORIZONTAL_ALIGNMENT_LEFT, sr.end.x - (sx0 + isz + 6.0 * k), spx, st["fg"])
			else:
				draw_string(rf, Vector2(sr.position.x + 4.0 * k, sr.position.y + row_h * 0.5 + spx * 0.36), stxt, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x - 8.0 * k, spx, st["fg"])
			cur_y += row_h + 2.0 * k

	# 6. Fixed Slot 3 — Art Frame (completely clean of arbitrary overlays; hosts poster + stacked committed icons)
	var bot_h := 48.0 * k
	var bot_rect := Rect2(4.0 * k, vh - bot_h - 4.0 * k, w - 8.0 * k, bot_h)
	var art := Rect2(5.0 * k, cur_y + 1.0 * k, w - 10.0 * k, maxf(24.0, bot_rect.position.y - cur_y - 4.0 * k))
	var poster: Texture2D = T.art("bar", bar_id)
	if poster != null:
		T.draw_cover(self, poster, art, 0.36)
	else:
		var top_c := Color(col, 0.55).darkened(0.45)
		var bot_c := T.BG_DEEP
		draw_polygon(PackedVector2Array([art.position, Vector2(art.end.x, art.position.y), art.end, Vector2(art.position.x, art.end.y)]),
			PackedColorArray([top_c, top_c, bot_c, bot_c]))
		_draw_icon(art.get_center(), minf(art.size.x, art.size.y) * 0.30, col)
	draw_rect(art, T.FRAME_DARK, false, maxf(1.0, 1.2 * k))

	# Small stacked hand/raid icons at bottom-left of art slot showing cards already committed this round
	if not minis.is_empty():
		var chip_sz := 16.0 * k
		var step := 14.0 * k
		var max_icons := mini(minis.size(), 6)
		var strip_w := float(max_icons - 1) * step + chip_sz + 8.0 * k
		var strip_r := Rect2(art.position.x + 4.0 * k, art.position.y + 4.0 * k, strip_w, chip_sz + 6.0 * k)
		_sb(Color(T.WALNUT_DEEP, 0.90), T.FRAME_MUTED, 1.0, 3.0 * k).draw(get_canvas_item(), strip_r)
		for i in range(max_icons):
			var mv = minis[i]
			var is_rz: bool = mv != null and is_instance_valid(mv) and mv.has_method("is_razzia") and mv.is_razzia()
			var ic: Texture2D = T.police_icon() if is_rz else v_icon
			if ic != null:
				var ic_col := Color("ff5c66") if is_rz else col.lightened(0.22)
				draw_texture_rect(ic, Rect2(strip_r.position.x + 4.0 * k + float(i) * step, strip_r.position.y + 3.0 * k, chip_sz, chip_sz), false, ic_col)

	# 7. Fixed Slot 4 — Bottom Info Bar: Large Serif Lining-Figure Amount + Meaningful Players-Bet Icon & Count (NO decorative coins!)
	_sb(T.WALNUT_DEEP, T.GOLD if active_emph else T.FRAME_MUTED, maxf(1.0, 1.2 * k), 4.0 * k).draw(get_canvas_item(), bot_rect)
	draw_line(Vector2(bot_rect.position.x + 2.0 * k, bot_rect.position.y + 1.0), Vector2(bot_rect.end.x - 2.0 * k, bot_rect.position.y + 1.0), Color(col, 0.72), maxf(1.2, 1.8 * k))

	# Players committed badge on the right (person silhouette + tabular count >= 12px)
	var committed_cnt := minis.size()
	var p_ico: Texture2D = T.system_icon("players")
	var pf := T.font("ui", 700)
	var p_px := int(round(maxf(T.MIN_SCREEN_PX, T.fs(13.0 * k, 1.3))))
	var p_str := str(committed_cnt)
	var p_tw := pf.get_string_size(p_str, HORIZONTAL_ALIGNMENT_LEFT, -1, p_px).x
	var p_ico_sz := 15.0 * k
	var p_bw := p_ico_sz + 4.0 * k + p_tw + 10.0 * k
	var p_bh := 24.0 * k
	var p_rect := Rect2(bot_rect.end.x - p_bw - 5.0 * k, bot_rect.position.y + (bot_rect.size.y - p_bh) * 0.5, p_bw, p_bh)
	var p_bg := T.WALNUT_HI if committed_cnt > 0 else T.BG_PANEL
	var p_bd := Color(T.GOLD, 0.7) if committed_cnt > 0 else T.FRAME_MUTED
	_sb(p_bg, p_bd, 1.0, 4.0 * k).draw(get_canvas_item(), p_rect)
	if p_ico != null:
		draw_texture_rect(p_ico, Rect2(p_rect.position.x + 4.5 * k, p_rect.position.y + (p_bh - p_ico_sz) * 0.5, p_ico_sz, p_ico_sz), false, T.GOLD if committed_cnt > 0 else T.TEXT_DIM)
	T.note_text(self, p_px, p_str)
	draw_string(pf, Vector2(p_rect.position.x + 4.5 * k + p_ico_sz + 4.0 * k, p_rect.position.y + p_bh * 0.5 + p_px * 0.36), p_str, HORIZONTAL_ALIGNMENT_LEFT, -1, p_px, T.TEXT if committed_cnt > 0 else T.TEXT_DIM)

	# Large Serif Amount with Lining + Tabular Figures on the left/center
	var mf := T.font("money", 800)
	var disp_m := int(round(shown / 1000.0)) * 1000 if (money % 1000 == 0 and absf(shown - float(money)) > 1.0) else int(round(shown))
	var money_str := T.money(disp_m)
	var amt_avail := maxf(40.0, p_rect.position.x - bot_rect.position.x - 10.0 * k)
	var ms := int(round(maxf(18.0, 24.0 * k)))
	while ms > int(T.MIN_SCREEN_PX) and mf.get_string_size(money_str, HORIZONTAL_ALIGNMENT_LEFT, -1, ms).x > amt_avail:
		ms -= 1
	var amt_col := (T.GOLD if (active_emph or is_hot) else T.TEXT).lerp(Color.WHITE, flash * 0.6)
	T.note_text(self, ms, money_str)
	draw_string(mf, Vector2(bot_rect.position.x + 7.0 * k, bot_rect.position.y + bot_rect.size.y * 0.5 + ms * 0.35), money_str, HORIZONTAL_ALIGNMENT_LEFT, amt_avail, ms, amt_col)


## Banknote strap / money clip badge (used in row mode)
func _draw_money_badge(center: Vector2, k: float, centered: bool) -> void:
	var count_str := "%d" % money_cards
	var uf := T.font("money", 700)
	var us := maxf(11.0, 12.0 * k)
	var tw := uf.get_string_size(count_str, HORIZONTAL_ALIGNMENT_LEFT, -1, int(us)).x
	var icon_w := 14.0 * k
	var icon_h := 14.0 * k
	var gap := 4.0 * k
	var pad_x := 6.0 * k
	var bw := pad_x * 2.0 + icon_w + gap + tw
	var bh := maxf(16.0, 18.0 * k)
	var bx := center.x - bw * 0.5 if centered else center.x
	var by := center.y - bh * 0.5
	var badge_rect := Rect2(bx, by, bw, bh)

	# Banknote badge pill
	_sb(Color("0c140e", 0.92), Color("2e7d44", 0.75), maxf(1.0, k), bh * 0.5).draw(get_canvas_item(), badge_rect)

	# Money clip vector icon
	var icon_tex: Texture2D = T.money_clip_icon()
	var icon_rect := Rect2(bx + pad_x, center.y - icon_h * 0.5, icon_w, icon_h)
	if icon_tex != null:
		draw_texture_rect(icon_tex, icon_rect, false, T.OK)
	else:
		draw_rect(icon_rect, T.OK, false, 1.0)

	# Count text
	var text_pos := Vector2(bx + pad_x + icon_w + gap, center.y + us * 0.38)
	draw_string(uf, text_pos, count_str, HORIZONTAL_ALIGNMENT_LEFT, -1, int(us), T.TEXT)


func _draw_row_mode() -> void:
	var w := size.x
	var h := size.y
	var k := h / 74.0
	var col := T.bar_color(bar_id)
	if highlight or flash > 0.0 or (clickable and hovering):
		_sb(Color(0, 0, 0, 0), Color(col, 0.40 + 0.35 * flash), 5.0, 13.0).draw(get_canvas_item(), Rect2(-4, -4, w + 8, h + 8))
		_sb(Color(0, 0, 0, 0), Color(T.GOLD, 0.85), 2.0, 10.0).draw(get_canvas_item(), Rect2(-2, -2, w + 4, h + 4))
	_sb(T.BG_PANEL, _frame_color(), 2.0, 9.0).draw(get_canvas_item(), Rect2(0, 0, w, h))
	_sb(col, Color(col.lightened(0.3), 0.7), 1.0, 7.0).draw(get_canvas_item(), Rect2(4, 4, 9, h - 8))
	# icon plate
	var plate := Rect2(20, 8, h - 16, h - 16)
	var poster_r: Texture2D = T.art("bar", bar_id)
	if poster_r != null:
		T.draw_cover(self, poster_r, plate, 0.4)
	else:
		draw_polygon(PackedVector2Array([plate.position, Vector2(plate.end.x, plate.position.y), plate.end, Vector2(plate.position.x, plate.end.y)]),
			PackedColorArray([Color(col, 0.55).darkened(0.4), Color(col, 0.55).darkened(0.4), T.BG_DEEP, T.BG_DEEP]))
		_draw_icon(plate.get_center(), plate.size.x * 0.32, col)
	draw_rect(plate, Color(T.BRASS, 0.9), false, 1.4)
	var x0 := plate.end.x + 14.0
	_text(T.bar_name(bar_id), Vector2(x0, h * 0.40), T.font("title", 700), 19.0 * k, T.GOLD)
	_text(T.money(int(round(shown))), Vector2(x0, h * 0.82), T.font("money", 800), 26.0 * k, T.GOLD.lerp(Color.WHITE, flash * 0.6))
	var name_w := T.font("title", 700).get_string_size(T.bar_name(bar_id), HORIZONTAL_ALIGNMENT_LEFT, -1, int(19.0 * k)).x
	_draw_money_badge(Vector2(x0 + name_w + 14.0, h * 0.34), k * 0.9, false)


## Simple venue icons (one per bar) so the bars differ by shape, not only by colour.
func _draw_icon(c: Vector2, u: float, col: Color) -> void:
	var lt := col.lightened(0.45)
	var icon_tex: Texture2D = T.venue_icon(bar_id)
	if icon_tex != null:
		var isz := Vector2(u * 2.0, u * 2.0)
		draw_texture_rect(icon_tex, Rect2(c - isz * 0.5, isz), false, Color(lt, 0.95))
		return
	var line := maxf(1.2, u * 0.07)
	match bar_id:
		"COLIBRI":    # martini glass with olive
			draw_colored_polygon(PackedVector2Array([c + Vector2(-u, -u * 0.9), c + Vector2(u, -u * 0.9), c + Vector2(0, u * 0.15)]), Color(lt, 0.85))
			draw_line(c + Vector2(0, u * 0.15), c + Vector2(0, u * 0.95), lt, line)
			draw_line(c + Vector2(-u * 0.5, u * 0.95), c + Vector2(u * 0.5, u * 0.95), lt, line)
			draw_circle(c + Vector2(u * 0.25, -u * 0.35), u * 0.14, Color("5da04a"))
			draw_line(c + Vector2(u * 0.25, -u * 0.35), c + Vector2(u * 0.75, -u * 1.15), lt, line * 0.7)
		"COTTON_CLUB":    # spotlight cone on a stage
			draw_colored_polygon(PackedVector2Array([c + Vector2(-u * 0.12, -u), c + Vector2(u * 0.12, -u), c + Vector2(u * 0.95, u * 0.85), c + Vector2(-u * 0.95, u * 0.85)]), Color(1, 0.93, 0.7, 0.22))
			draw_circle(c + Vector2(0, -u), u * 0.2, lt)
			draw_line(c + Vector2(-u, u * 0.9), c + Vector2(u, u * 0.9), lt, line * 1.3)
			draw_circle(c + Vector2(0, u * 0.35), u * 0.17, T.BG_DEEP)
		"HAVANA_BAR":    # palm tree
			draw_line(c + Vector2(-u * 0.1, u), c + Vector2(u * 0.1, -u * 0.3), lt, line * 1.4)
			for a in [-2.6, -2.0, -1.2, -0.5, 0.2]:
				var tip := c + Vector2(u * 0.1, -u * 0.3) + Vector2(cos(a), sin(a)) * u * 0.95
				draw_line(c + Vector2(u * 0.1, -u * 0.3), tip, lt, line)
				draw_line(tip, tip + Vector2(0, u * 0.28), lt, line * 0.8)
		"THE_JUNGLE":    # three leaves
			for i in range(3):
				var ang := -PI / 2.0 + (i - 1) * 0.75
				var pts: PackedVector2Array = []
				for j in range(17):
					var t := TAU * j / 16.0
					var p := Vector2(cos(t) * u * 0.28, sin(t) * u * 0.85)
					pts.append(c + Vector2(0, u * 0.2) + (p + Vector2(0, -u * 0.8)).rotated(ang + PI / 2.0 - PI / 2.0))
				draw_colored_polygon(pts, Color(lt, 0.8 - i * 0.12))
		"LINCOLNS":    # spade
			draw_circle(c + Vector2(-u * 0.38, u * 0.05), u * 0.46, lt)
			draw_circle(c + Vector2(u * 0.38, u * 0.05), u * 0.46, lt)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, -u * 1.0), c + Vector2(u * 0.82, u * 0.2), c + Vector2(-u * 0.82, u * 0.2)]), lt)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0, u * 0.2), c + Vector2(u * 0.3, u * 0.95), c + Vector2(-u * 0.3, u * 0.95)]), lt)
		"JAZZ_HOUSE":    # beamed notes
			draw_circle(c + Vector2(-u * 0.55, u * 0.6), u * 0.3, lt)
			draw_circle(c + Vector2(u * 0.5, u * 0.4), u * 0.3, lt)
			draw_line(c + Vector2(-u * 0.27, u * 0.6), c + Vector2(-u * 0.27, -u * 0.8), lt, line * 1.3)
			draw_line(c + Vector2(u * 0.77, u * 0.4), c + Vector2(u * 0.77, -u), lt, line * 1.3)
			draw_line(c + Vector2(-u * 0.27, -u * 0.8), c + Vector2(u * 0.77, -u), lt, line * 2.6)
		_:
			draw_circle(c, u * 0.6, lt)


## ---------- v23: outcome stamp ----------
## How a venue ended is told ON the venue (not by a line of text at the bottom of the table): a lacquer plaque stamps
## onto the venue art ("단독 차지", "합의", "결투 승리", "단속 성공", "단속 허탕") in one short pop and stays until the next
## round (no long-running tween: the result board waits for the board's animations), so a glance at the board says what happened where. Display only: input passes through it.
var _stamp: Control = null


func stamp(title: String, sub: String, col: Color, dur: float = 0.32) -> void:
	clear_stamp()
	var s := OutcomeStamp.new()
	s.title = title
	s.sub = sub
	s.col = col
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.z_index = 3
	add_child(s)
	_stamp = s
	_place_stamp()
	if dur <= 0.0 or not is_inside_tree():
		s.scale = Vector2.ONE * 0.86
		return
	s.modulate.a = 0.0
	s.scale = Vector2.ONE * 1.4
	var tw := s.create_tween()
	tw.set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE * 0.86, dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 1.0, dur * 0.5)


func clear_stamp() -> void:
	if _stamp != null and is_instance_valid(_stamp):
		_stamp.queue_free()
	_stamp = null


func _place_stamp() -> void:
	if _stamp == null or not is_instance_valid(_stamp):
		return
	var area_h := venue_h if (mode == "card" and venue_h > 20.0 and venue_h <= size.y) else size.y
	var w := clampf(size.x * 0.92, 96.0, 260.0)
	var h := clampf(w * 0.40, 44.0, 92.0)
	if mode != "card":
		h = clampf(size.y * 0.78, 30.0, 64.0)
		w = clampf(h * 3.2, 96.0, size.x * 0.6)
	_stamp.size = Vector2(w, h)
	_stamp.pivot_offset = _stamp.size / 2.0
	var cy := area_h * 0.46 if mode == "card" else size.y * 0.5
	var cx := size.x * 0.5 if mode == "card" else size.x - w * 0.5 - 8.0
	_stamp.position = Vector2(cx - w * 0.5, cy - h * 0.5)


class OutcomeStamp extends Control:
	const TK = preload("res://ui/tokens.gd")
	var title := ""
	var sub := ""
	var col := Color.WHITE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_set_transform(size / 2.0, deg_to_rad(-5.0), Vector2.ONE)
		var r := Rect2(-w / 2.0, -h / 2.0, w, h)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.05, 0.04, 0.03, 0.93)
		sb.border_color = col
		sb.set_border_width_all(int(maxf(2.0, h * 0.05)))
		sb.set_corner_radius_all(int(h * 0.12))
		sb.shadow_color = Color(0, 0, 0, 0.6)
		sb.shadow_size = int(h * 0.18)
		draw_style_box(sb, r)
		var inset := r.grow(-h * 0.11)
		draw_rect(inset, Color(col, 0.45), false, 1.0)
		var tf := TK.font("title", 800)
		var sf := TK.font("ui", 700)
		var tsz := int(h * (0.36 if sub != "" else 0.46))
		while tsz > 9 and tf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, tsz).x > inset.size.x - 8.0:
			tsz -= 1
		var ty := (-h * 0.08 if sub != "" else 0.0) + tsz * 0.36
		draw_string(tf, Vector2(r.position.x, ty), title, HORIZONTAL_ALIGNMENT_CENTER, w, tsz, col.lightened(0.25))
		if sub != "":
			var ssz := int(h * 0.22)
			while ssz > 8 and sf.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, ssz).x > inset.size.x - 6.0:
				ssz -= 1
			draw_string(sf, Vector2(r.position.x, h * 0.30), sub, HORIZONTAL_ALIGNMENT_CENTER, w, ssz, T.IVORY)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

extends "res://ui/board/board_base.gd"
## Board layout: building the screen, landscape / portrait placement, the hand fan, the opponents rail, the felt.
## Part of the board, split by topic (Phase 27). The final class is ui/game_screen.gd; each file extends the
## previous one, so every part sees the shared state and helpers below it. Presentation only: the engine decides.


func _fit_viewport() -> void:
	# a Control under the root Window is not anchored automatically in every setup; size it explicitly
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2.ZERO
	size = get_viewport_rect().size


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()
	bar_views.clear()
	chips.clear()
	hand_views.clear()
	strip_views.clear()
	table_cards.clear()
	bar_order.clear()
	disp = {
		"round": 0, "croupier": "", "deck": 0, "final": false,
		"bar_money": {}, "bar_cards": {}, "money": {}, "ready": {},
	}
	for b in state["bars"]:
		if b["active"]:
			bar_order.append(b["id"])
			disp["bar_money"][b["id"]] = 0
			disp["bar_cards"][b["id"]] = 0
	for p in state["players"]:
		disp["money"][p["id"]] = 0
		disp["ready"][p["id"]] = false
	disp["deck"] = 84 if int(state["playerCount"]) >= 4 else 72

	if theme == null:
		theme = T.app_theme()
	# felt table cloth (behind everything; z -1 so the stage backdrop drawn by this node stays on top)
	felt = FeltTable.new()
	felt.z_index = -1
	add_child(felt)
	felt_state = ""

	# bars
	for id in bar_order:
		var bv := BarView.new()
		bv.setup(id)
		bv.chosen.connect(_on_bar_chosen)
		bv.info_requested.connect(_on_bar_info)
		add_child(bv)
		bar_views[id] = bv

	# Clear guidance prompt line above the center stage (separated from the PLAY button!)
	now_label = W.label("", 15, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	now_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	now_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	now_label.visible = true
	add_child(now_label)

	# hand tray: explicit PLAY button (active gold when a card is selected, flat slate gray when disabled)
	confirm_btn = W.button("PLAY", "primary", 22, Vector2(170, 56))
	confirm_btn.set_meta("no_auto_focus", true)
	confirm_btn.disabled = true
	confirm_btn.pressed.connect(_on_confirm)
	add_child(confirm_btn)
	confirm_note = W.label("", 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	confirm_note.name = "ConfirmNote"
	confirm_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	confirm_note.visible = false
	add_child(confirm_note)
	skip_btn = W.button(tr("건너뛰기") + " ▶▶", "secondary", 13, Vector2(108, 44))
	skip_btn.set_meta("no_auto_focus", true)
	skip_btn.pressed.connect(func(): skip = true)
	skip_btn.visible = false
	add_child(skip_btn)

	# HUD
	exit_btn = W.button("⎋", "secondary", 22, Vector2(38, 38))
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var orig_sb := exit_btn.get_theme_stylebox(st)
		if orig_sb is StyleBoxFlat:
			var cp := (orig_sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			cp.content_margin_left = 4.0
			cp.content_margin_right = 4.0
			cp.content_margin_top = 2.0
			cp.content_margin_bottom = 2.0
			exit_btn.add_theme_stylebox_override(st, cp)
	exit_btn.set_meta("no_auto_focus", true)
	exit_btn.pressed.connect(_on_exit_pressed)
	add_child(exit_btn)
	stat_deck = W.StatView.new()
	stat_deck.title = tr("남은 머니카드")          # v28: was "MONEY DECK" (playtest: say what it is)
	stat_deck.short_title = tr("머니카드")
	stat_deck.value = "0"
	add_child(stat_deck)
	pile = W.PileView.new()
	pile.total = int(disp["deck"])
	pile.count = int(disp["deck"])
	add_child(pile)
	stat_round = W.StatView.new()
	stat_round.title = tr("라운드")
	stat_round.value = "0"
	add_child(stat_round)
	stat_table = W.StatView.new()
	stat_table.title = tr("테이블 판돈")
	stat_table.short_title = tr("판돈")
	stat_table.value = "$0"
	add_child(stat_table)
	final_badge = W.label(tr("최종 라운드"), 14, Color("1a120e"), "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	final_badge.add_theme_stylebox_override("normal", W.sb(T.GOLD, Color(0, 0, 0, 0), 0, 9, Vector4(12, 3, 12, 3)))
	final_badge.visible = false
	add_child(final_badge)

	me_chip = _make_chip(human_id, true)
	add_child(me_chip)
	# v27: my chip opens "내 유물" (its relic icons are the hint); nothing happens outside the relic mode
	me_chip.mouse_filter = Control.MOUSE_FILTER_STOP
	me_chip.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and RelicManager.is_relic_mode(state):
			_open_my_relics()
		elif e is InputEventScreenTouch and e.pressed and RelicManager.is_relic_mode(state):
			_open_my_relics())    # (was never added to the tree: the player's own money was not shown anywhere)
	relic_tray = HBoxContainer.new()
	relic_tray.add_theme_constant_override("separation", int(6 * u))
	relic_tray.name = "RelicTray"
	relic_tray.visible = false
	add_child(relic_tray)
	_update_relic_tray()
	opp_btn = W.button("다른 플레이어 정보 보기 ▼", "secondary", 14, Vector2(240, 30))
	opp_btn.set_meta("no_auto_focus", true)
	opp_btn.pressed.connect(func(): _toggle_opp(not _opp_open))
	add_child(opp_btn)
	opp_panel = Control.new()
	opp_panel.visible = false
	add_child(opp_panel)
	for p in state["players"]:
		if p["id"] != human_id:
			opp_panel.add_child(_make_chip(p["id"], false))

	# overlays
	dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.z_index = 40
	add_child(dim)
	nego = NegoPanel.new()
	nego.skipping = func(): return skip
	nego.z_index = 45
	nego.opened.connect(func(): nego_opened.emit())
	add_child(nego)
	add_child(PauseKeys.new(self))
	modal_layer = Control.new()
	modal_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal_layer.z_index = 60
	add_child(modal_layer)
	# 마지막 모달이 어떤 경로로 사라지든(닫기 버튼·B·직접 해제) 빈 레이어가 탁자 입력을 막지 않게
	modal_layer.child_exiting_tree.connect(func(_n):
		(func():
			if is_instance_valid(modal_layer) and modal_layer.get_children().filter(func(c): return not c.is_queued_for_deletion()).is_empty():
				modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE).call_deferred())
	fx_layer = Control.new()
	fx_layer.name = "FxLayer"          # cards and money in flight: moving, never something to read at rest (text audit skips it)
	fx_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_mgr = ToastManager.new()
	toast_mgr.name = "ToastManager"
	add_child(toast_mgr)
	if OS.is_debug_build():
		_overflow_checker = OverflowChecker.new()
		_overflow_checker.name = "OverflowChecker"
		add_child(_overflow_checker)
	fx_layer.z_index = 30
	add_child(fx_layer)
	combo_meter = ComboMeter.new()
	combo_meter.name = "ComboMeter"     # my round take: payouts and relic procs chain into a combo (ui/combo_meter.gd)
	combo_meter.z_index = 50          # above the dim wash (40) and the negotiation / duel panel (45), under modals (60)
	add_child(combo_meter)
	_sync_momentum()
	toast_label = W.label("", 18, Color("fff8e8"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t_sb := W.sb(Color("110d09ec"), T.GOLD, 2, 12, Vector4(22, 8, 22, 8))
	t_sb.shadow_color = Color(0, 0, 0, 0.65)
	t_sb.shadow_size = 10
	toast_label.add_theme_stylebox_override("normal", t_sb)
	toast_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.88))
	toast_label.add_theme_constant_override("outline_size", 2)
	toast_label.visible = false
	add_child(toast_label)
	_built = true


func _make_chip(pid: String, is_me: bool) -> Control:
	var c := W.PlayerChip.new()
	c.player_id = pid
	c.player_name = _nm(pid)
	c.is_me = is_me
	if not is_me:
		for pl in state.get("players", []):
			if pl["id"] == pid and pl.get("personality") != null and not pl.get("isHuman", false):
				c.personality = str(pl["personality"])
		var pinfo := Characters.info(c.personality)
		var tell := Characters.tell_for(c.player_name, c.personality)
		var plbl := str(pinfo.get("label", ""))
		if tell != "":
			c.tooltip_text = ("%s · %s\n%s: %s" % [c.player_name, plbl, tr("성향"), tell]) if plbl != "" else ("%s\n%s: %s" % [c.player_name, tr("성향"), tell])
	chips[pid] = c
	c.set_money(0)
	return c


## SteamDeckManager -> call_group("quality_listeners"): the felt follows the preset without a restart.
func on_quality_changed(preset: String) -> void:
	if felt == null or not is_instance_valid(felt):
		return
	felt.apply_preset(preset)


func _default_felt_state() -> String:
	if bool(disp.get("final", false)):
		return "final"
	var ahl = state.get("activeHeadline", null)
	if ahl is Dictionary:
		var hid: String = str(ahl.get("id", ""))
		if hid == "BLACKOUT_REVERSE":
			return "blackout"
		elif hid == "PROHIBITION_CRACKDOWN":
			return "crackdown"
		elif hid == "JAZZ_GALA" or hid == "HIGH_STAKES_NIGHT":
			return "gala"
	return ""


func _set_felt(state_name: String) -> void:
	var target_name := _default_felt_state() if state_name == "" else state_name
	if felt == null or not is_instance_valid(felt) or target_name == felt_state:
		return
	felt_state = target_name
	var to := 0.0
	if target_name == "razzia":
		to = 0.50
	elif target_name in ["nego", "end"]:
		to = 0.38
	elif target_name in ["final", "blackout", "crackdown", "gala"]:
		to = 0.28
	var target_color: Color = FELT_TINTS.get(target_name, Color.BLACK)
	var dur := 0.0 if (skip or Settings.reduce_motion) else 0.5
	felt.set_state(target_color, to, dur)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if felt == null:
		var top := Color("0f1914")
		var bot := Color("07090a")
		draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]), PackedColorArray([top, top, bot, bot]))
	# Center Table Stage backdrop: frames the active turn stage (submitted cards, raids, payouts) + adjacent deck
	if _table_rect.size.x > 40.0 and _table_rect.size.y > 40.0:
		# v22: an inlaid stage, not a grey box - a darker well in the felt, a brass double rule and Art Deco corner
		# steps (the same stepped corner the posters and modals use), so the centre reads as the place where play happens
		var tr_ := _table_rect
		var well := W.sb(Color(0.015, 0.03, 0.02, 0.55), Color(0, 0, 0, 0), 0, 10, Vector4.ZERO)
		well.shadow_color = Color(0, 0, 0, 0.35)
		well.shadow_size = int(10.0 * u)
		well.draw(get_canvas_item(), tr_)
		W.sb(Color(0, 0, 0, 0), Color(T.BRASS, 0.55), 1, 10, Vector4.ZERO).draw(get_canvas_item(), tr_)
		W.sb(Color(0, 0, 0, 0), Color(T.BRASS, 0.22), 1, 7, Vector4.ZERO).draw(get_canvas_item(), tr_.grow(-4.0 * u))
		var st := 9.0 * u
		var gold := Color(T.GOLD, 0.7)
		for c in [tr_.position, Vector2(tr_.end.x, tr_.position.y), tr_.end, Vector2(tr_.position.x, tr_.end.y)]:
			var sx := 1.0 if c.x <= tr_.position.x + 1.0 else -1.0
			var sy := 1.0 if c.y <= tr_.position.y + 1.0 else -1.0
			draw_polyline(PackedVector2Array([c + Vector2(sx * st * 2.2, sy * 2.0 * u), c + Vector2(sx * st, sy * 2.0 * u), c + Vector2(sx * st, sy * st), c + Vector2(sx * 2.0 * u, sy * st), c + Vector2(sx * 2.0 * u, sy * st * 2.2)]), gold, maxf(1.0, 1.5 * u), true)
	_draw_seat_slots()
	# Subtle guidance backdrop behind prompt line only when prompt text is active
	if now_label != null and now_label.visible and now_label.text.strip_edges() != "":
		var nr := Rect2(now_label.position - Vector2(6.0, 2.0), now_label.size + Vector2(12.0, 4.0))
		if _now_narration:
			W.sb(Color(0.04, 0.05, 0.04, 0.34), Color(T.FRAME_MUTED, 0.0), 0, 6, Vector4.ZERO).draw(get_canvas_item(), nr)
		else:
			W.sb(Color(0.04, 0.05, 0.04, 0.58), Color(T.FRAME_MUTED, 0.55), 1, 6, Vector4.ZERO).draw(get_canvas_item(), nr)


func _relayout() -> void:
	if not _built:
		return
	var W_ := size.x
	var H := size.y
	if W_ < 10.0 or H < 10.0:
		return
	landscape = W_ >= H
	var win := get_window()
	if win != null and win.content_scale_size.x > 0:
		T.screen_scale = minf(float(win.size.x) / float(win.content_scale_size.x), float(win.size.y) / float(win.content_scale_size.y))
	u = clampf(minf(W_ / 1280.0, H / 720.0), 0.5, 1.6) if landscape else clampf(minf(W_ / 720.0, H / 1280.0), 0.5, 1.6)
	var m := 20.0 * u
	if landscape:
		_layout_landscape(W_, H, m)
	else:
		_layout_portrait(W_, H, m)
	nego.personalities = {}
	for pl in state.get("players", []):
		if not pl.get("isHuman", false) and pl.get("personality") != null:
			nego.personalities[pl["id"]] = pl["personality"]
	nego.state_relics = state.get("relics", {}) if (state.get("relics", null) is Dictionary) else {}
	var active_hl = state.get("activeHeadline", null)
	nego.state_headline_id = str(active_hl.get("id", "")) if (active_hl is Dictionary) else ""
	nego.state_blood_pact = state.get("bloodPactStacks", {}) if (state.get("bloodPactStacks", null) is Dictionary) else {}
	nego.state_boss = state.get("boss", {}) if (state.get("boss", null) is Dictionary) else {}
	nego.setup(names, human_id, u, minf(W_ - 2.0 * m, (560.0 if landscape else 720.0) * u))
	nego.dock_limit_y = _grid_bottom + 8.0 * u
	nego.landscape = landscape
	nego.dock_x0 = _land_x0
	nego.dock_x1 = _land_x1
	nego.wide_width = minf(_land_x1 - _land_x0, 760.0 * u)
	nego._queue_fit()
	now_label.add_theme_font_size_override("font_size", int(round(maxf(T.MIN_SCREEN_PX, (14.5 if landscape else 16.0) * u))))
	if combo_meter != null and is_instance_valid(combo_meter) and me_chip != null:
		combo_meter.u = u
		var cm_sz: Vector2 = Vector2(maxf(me_chip.size.x, 180.0 * u), 104.0 * u)
		var cm_pos: Vector2 = me_chip.position + Vector2(me_chip.size.x - cm_sz.x, -cm_sz.y - 14.0 * u)
		if not landscape and _portrait_combo_slot.size.x > 0.0:
			# v28: portrait: the meter has its own third of the stats row (the slim plate); the deck counter stays
			cm_sz = _portrait_combo_slot.size
			cm_pos = _portrait_combo_slot.position
		combo_meter.position = Vector2(clampf(cm_pos.x, m, W_ - m - cm_sz.x), maxf(m if landscape else 0.0, cm_pos.y))
		# landscape: the meter sits in the free left column, so it can stay above the negotiation / duel panel (z 45).
		# portrait: that panel fills the width and its buttons would sit under the meter, so the meter stays below it.
		combo_meter.z_index = 50 if landscape else 31
		combo_meter.size = cm_sz
	_layout_hand()
	_layout_opp()          # before the strip: in the phone layout the played cards sit next to the rail chips
	_layout_strip()
	_place_turn_banner()
	queue_redraw()


func _on_combo_visibility() -> void:
	pass          # v28: the deck counter no longer gives its slot to the combo meter (kept for old connections)

var _portrait_combo_slot := Rect2()


func _place(c: Control, pos: Vector2, sz: Vector2) -> void:
	c.position = pos
	c.size = sz
	c.custom_minimum_size = Vector2.ZERO if not (c is Button) else c.custom_minimum_size


## Landscape = "table mode", laid out like a console card game: a slim info rail on the left (round / deck / table money,
## every opponent, my own money), the venues in the middle, my hand big at the bottom with the PLAY button right next to it.
## Nothing is hidden behind a dropdown, the header rows are gone and the hand gets ~27% of the height.
func _layout_landscape(W_: float, H: float, m: float) -> void:
	var cw_max := minf(W_, H * 2.05)                     # ultrawide: keep the content block compact and centred
	var cx0 := (W_ - cw_max) / 2.0
	# Phone landscape (Phase 29): a 390-pt-high screen shows the 720-high table at ~54 %, so the usual layout had 5-7 px
	# text. Here the screen height goes to what is read and touched: the submission row is dropped (each player's face-down
	# card sits right beside their chip in the rail), the rail chips, the hand and the PLAY button get bigger, the venue
	# posters get shorter.
	compact = T.screen_scale < 0.75
	_chip_k = clampf(0.72 / maxf(0.3, T.screen_scale), 1.0, 1.3) if compact else 1.0
	var rail_w := 188.0 * u * (1.12 if compact else 1.0)
	var rx := cx0 + m
	var ry := 10.0 * u
	var bh := maxf(44.0, 44.0 * u)
	var gap_x := 8.0 * u
	var gap_y := 8.0 * u
	exit_btn.custom_minimum_size = Vector2(bh, bh)
	var exit_w := maxf(bh, exit_btn.get_combined_minimum_size().x)
	_place(exit_btn, Vector2(rx, ry), Vector2(exit_w, bh))
	_place(stat_round, Vector2(rx + exit_w + gap_x, ry), Vector2(maxf(40.0 * u, rail_w - exit_w - gap_x), bh))
	ry += bh + gap_y
	pile.visible = true
	var table_h := maxf(40.0, 40.0 * u)
	_place(stat_table, Vector2(rx, ry), Vector2(rail_w, table_h))
	ry += table_h + 8.0 * u
	# v28: the money deck is counted in the column too (the pile on the stage is small and often behind the stage's
	# panels): "남은 머니카드 63장" with a bar that empties as cards go out
	stat_deck.visible = true
	_place(stat_deck, Vector2(rx, ry), Vector2(rail_w, table_h))
	ry += table_h + 10.0 * u
	opp_rail_pos = Vector2(rx, ry)
	opp_rail_w = rail_w
	var me_h := 64.0 * u * _chip_k              # v22: my own chip is the biggest in the rail (money + rank)
	_place(me_chip, Vector2(rx, H - 12.0 * u - me_h), Vector2(rail_w, me_h))
	final_badge.position = Vector2(rx + rail_w - 110.0 * u, 10.0 * u + bh - 6.0 * u)
	opp_btn.visible = false

	var played_w := (46.0 * u * _chip_k / 1.38 + 14.0 * u) if compact else 0.0     # the face-down card column beside the rail
	var bx0 := rx + rail_w + 22.0 * u + played_w
	var bw := cx0 + cw_max - m - bx0
	var has_tray := relic_tray != null and is_instance_valid(relic_tray) and relic_tray.visible
	if relic_tray != null and is_instance_valid(relic_tray):
		_place(relic_tray, Vector2(bx0, 10.0 * u), Vector2(bw, 32.0 * u))
		_update_relic_tray()
	if toast_mgr != null and is_instance_valid(toast_mgr):
		var tm_w := minf(bw - 24.0 * u, 520.0 * u)
		var tm_y := (44.0 * u) if has_tray else (10.0 * u)
		_place(toast_mgr, Vector2(bx0 + (bw - tm_w) * 0.5, tm_y), Vector2(tm_w, 0.0))
	var pad := 12.0 * u
	var hand_h := clampf(H * 0.29, 136.0 * u, 280.0)
	if compact:
		hand_h = clampf(H * 0.41, 136.0 * u, 340.0)
	hand_h = maxf(hand_h, 136.0 * u)
	var hand_w := hand_h / 1.385
	var hand_n := maxi(5, hand_views.size())
	var hand_gap := 12.0 * u
	var hand_total := float(hand_n) * hand_w + float(hand_n - 1) * hand_gap
	# Explicit PLAY button: compact, high-contrast, >= 44px touch target right beside the hand
	var btn_w := maxf(168.0 * u, _confirm_text_w() + 44.0 * u)
	var btn_gap := 18.0 * u
	var avail_hand_w := maxf(180.0, bw - btn_gap - btn_w)
	if hand_total > avail_hand_w:
		# First tighten card spacing (overlap) before shrinking cards so large hands never hit PLAY or exit viewport
		var overlap_gap := (avail_hand_w - float(hand_n) * hand_w) / float(maxi(1, hand_n - 1))
		if overlap_gap >= -hand_w * 0.35:
			hand_gap = overlap_gap
			hand_total = avail_hand_w
		else:
			var f := maxf(0.45, avail_hand_w / hand_total)
			hand_h *= f
			hand_w *= f
			hand_gap *= f
			hand_total = avail_hand_w
	var group_w := hand_total + btn_gap + btn_w
	var gx := bx0 + (bw - group_w) / 2.0
	# bottom safe area: the fan dips (outer cards) and rotates, so keep the whole fan inside the screen
	var hand_y := H - pad - hand_h - (10.0 * u + hand_h * 0.05) - 4.0 * u
	var now_h := maxf(26.0, 26.0 * u)
	var now_y := hand_y - 34.0 * u - now_h          # clear of the lifted / focused card ring
	# Center Table Stage: holds submitted cards, raid outcomes, and adjacent deck pile
	var strip_h := clampf(H * 0.15, 84.0 * u, 136.0 * u)
	var strip_card_h := strip_h - 14.0 * u
	var strip_y := now_y - strip_h - 8.0 * u
	if compact:
		strip_h = 0.0
		strip_y = now_y
	var y0 := 48.0 * u if has_tray else 16.0 * u
	var confirm_h := maxf(54.0, 62.0 * u)
	confirm_btn.custom_minimum_size = Vector2(btn_w, confirm_h)
	_place(confirm_btn, Vector2(gx + hand_total + btn_gap, hand_y + hand_h * 0.5 - confirm_h * 0.5), Vector2(btn_w, confirm_h))
	confirm_note.add_theme_font_size_override("font_size", int(round(maxf(T.MIN_SCREEN_PX, 13.0 * u))))
	_place(confirm_note, Vector2(confirm_btn.position.x - 12.0 * u, confirm_btn.position.y + confirm_h + 6.0 * u), Vector2(btn_w + 24.0 * u, 22.0 * u))
	var skip_h := maxf(44.0, 44.0 * u)
	skip_btn.custom_minimum_size = Vector2(maxf(100.0, 100.0 * u), skip_h)
	_place(skip_btn, Vector2(bx0 + bw - skip_btn.custom_minimum_size.x, now_y + (now_h - skip_h) * 0.5), skip_btn.custom_minimum_size)
	_place(now_label, Vector2(bx0 + 6.0 * u, now_y), Vector2(bw - skip_btn.custom_minimum_size.x - 18.0 * u, now_h))

	# venues: generous spacing between plaques so the table feels open and uncrowded
	var avail := strip_y - 20.0 * u - y0
	var n := bar_order.size()
	var gap_b := 16.0 * u
	var venue_w := minf((bw - (n - 1) * gap_b) / float(n), 196.0 * u)
	# Layout B ("card-centred"): no reserved landing zone under the posters. Played cards land ON the lower part of the
	# poster (BarView.mini_rects), so every pixel under the venues goes to the submission row and the hand.
	var venue_h := clampf(avail, venue_w * 1.25, venue_w * 1.85)
	if venue_h > avail:
		var f2 := avail / venue_h
		venue_w *= f2
		venue_h *= f2
	var mini_w := venue_w * 0.4
	var mini_h := mini_w * 1.38
	var bars_w := n * venue_w + (n - 1) * gap_b
	var bx := bx0 + (bw - bars_w) / 2.0
	var by := y0
	_land_x0 = bx0
	_land_x1 = bx0 + bw
	for i in range(n):
		var bv: BarView = bar_views[bar_order[i]]
		bv.mode = "card"
		bv.venue_h = venue_h
		bv.mini_size = Vector2(mini_w, mini_h)
		bv.position = Vector2(bx + i * (venue_w + gap_b), by)
		bv.size = Vector2(venue_w, venue_h)
		bv.layout_minis()
		bv.queue_redraw()
	_table_rect = Rect2()
	_grid_bottom = by + venue_h
	_tray_rect = Rect2(bx0 - 10.0 * u, now_y - 6.0 * u, bw + 20.0 * u, H - (now_y - 6.0 * u))
	_set_hand_metrics(hand_w, hand_h, hand_y, hand_total, hand_gap, gx)
	if compact:
		_table_rect = Rect2()
		# the deck sits above the PLAY button; the played cards go beside the rail chips (see _layout_strip)
		var ph2 := clampf(hand_h * 0.5, 60.0 * u, 140.0 * u)
		pile.size = Vector2(ph2 / 1.3135, ph2)
		pile.position = Vector2(confirm_btn.position.x + (btn_w - pile.size.x) / 2.0, confirm_btn.position.y - ph2 - 10.0 * u)
		var ch := 46.0 * u * _chip_k
		_strip_metrics = {"card": Vector2(ch / 1.38, ch), "rail": true, "x": rx + rail_w + 8.0 * u}
		return
	# Center Table Stage + tightly anchored Deck Pile (keeps eye flow connected between stage and deck)
	var pile_h := strip_h * 0.88
	var pile_w := pile_h / 1.3135
	pile.size = Vector2(pile_w, pile_h)
	var stage_card_w := strip_card_h / 1.38
	var stage_slots_w := minf(bw - pile_w - 40.0 * u, 7.0 * (stage_card_w + 10.0 * u) + 20.0 * u)
	var stage_total_w := stage_slots_w + 14.0 * u + pile_w + 20.0 * u
	var stage_x := bx0 + (bw - stage_total_w) * 0.5
	_table_rect = Rect2(stage_x, strip_y, stage_total_w, strip_h)
	pile.position = Vector2(_table_rect.end.x - pile_w - 10.0 * u, strip_y + (strip_h - pile_h) * 0.5)
	_set_strip_metrics(Vector2(stage_card_w, strip_card_h), strip_y, strip_h, stage_slots_w, stage_x + 10.0 * u)


func _layout_portrait(W_: float, H: float, m: float) -> void:
	var y := 10.0 * u
	var h1 := 50.0 * u
	exit_btn.custom_minimum_size = Vector2(h1, h1)
	var p_exit_w := maxf(h1, exit_btn.get_combined_minimum_size().x)
	_place(exit_btn, Vector2(m, y), Vector2(p_exit_w, h1))
	_place(stat_round, Vector2(m + p_exit_w + 8.0 * u, y), Vector2(maxf(40.0 * u, W_ - 2.0 * m - p_exit_w - 232.0 * u - 16.0 * u), h1))
	_place(me_chip, Vector2(W_ - m - 232.0 * u, y), Vector2(232.0 * u, h1 + 4.0 * u))
	var y2 := y + h1 + 8.0 * u
	var h2 := 46.0 * u
	# v28: three fixed slots — money cards left | table pot | combo. The combo used to take the deck counter's slot,
	# so the deck count vanished for the rest of a streak (playtest: "the deck no longer counts down").
	var third := (W_ - 2.0 * m - 16.0 * u) / 3.0
	stat_deck.visible = true
	pile.visible = false
	_place(stat_deck, Vector2(m, y2), Vector2(third, h2))
	_place(stat_table, Vector2(m + third + 8.0 * u, y2), Vector2(third, h2))
	_portrait_combo_slot = Rect2(m + 2.0 * (third + 8.0 * u), y2, third, h2)
	final_badge.position = Vector2((W_ - 120.0 * u) / 2.0, y + h1 - 2.0 * u)
	# v27: the relic / event tray gets its own row under the stats (it used to sit on top of the table-pot stat)
	var tray_h := 0.0
	if relic_tray != null and is_instance_valid(relic_tray) and relic_tray.visible:
		tray_h = 30.0 * u
		_place(relic_tray, Vector2(m, y2 + h2 + 6.0 * u), Vector2(W_ - 2.0 * m, 26.0 * u))
	_place(opp_btn, Vector2((W_ - 290.0 * u) / 2.0, y2 + h2 + 8.0 * u + tray_h), Vector2(290.0 * u, 32.0 * u))
	var y0 := y2 + h2 + 8.0 * u + tray_h + 32.0 * u + 10.0 * u

	# v24: the hand is the thing you touch, so it gets the room: ~4 card widths across the screen (was 5 with gaps), and a
	# 5-card hand overlaps a little like a real hand of cards (the picked / focused card comes to the front, full size).
	# The venue posters give up some of their tall art for it; their name, pot and cards stay the same size.
	var hand_gap := 8.0 * u
	# capped by screen HEIGHT (~19 %), not by u: on phones u is small and a u-cap kept the hand at ~84 px
	var hand_w := minf((W_ - 2.0 * m) / 3.6, H * 0.19 / 1.385)        # tablets: the hand must not eat the posters
	var hand_h := hand_w * 1.385
	var confirm_h := 62.0 * u
	var pad := 16.0 * u
	var hand_y := H - pad - confirm_h - 16.0 * u - hand_h
	var now_y := hand_y - 84.0 * u
	var n_pl: int = state["players"].size()
	var s_gap := 10.0 * u
	var s_w := minf((W_ - 2.0 * m - float(n_pl - 1) * s_gap) / float(n_pl), hand_w * 0.6)    # the played-cards row: readable, not a billboard
	var strip_h := s_w * 1.38 + 16.0 * u
	var strip_y := now_y - strip_h - 4.0 * u
	_tray_rect = Rect2(0, now_y - 6.0 * u, W_, H - (now_y - 6.0 * u))
	var avail := strip_y - 10.0 * u - y0
	var n := bar_order.size()
	# Portrait = a poster GRID (same venue cards as landscape, same design language). 3x2 or 6x1, whichever gives bigger posters.
	var g := 12.0 * u
	var best := {"score": -1.0}
	for cols in [3, 2, 6]:
		var rows := ceili(float(n) / float(cols))
		var pw := minf((W_ - 2.0 * m - float(cols - 1) * g) / float(cols), 240.0 * u)
		var ph_avail := (avail - float(rows - 1) * g) / float(rows)
		var ph := clampf(ph_avail, 0.0, pw * 1.85)
		if ph < pw * 1.12:
			pw = ph / 1.12
		var score := pw * ph * (1.0 if cols != 6 else 0.9)
		if pw >= 70.0 * u and score > float(best["score"]):
			best = {"score": score, "cols": cols, "rows": rows, "pw": pw, "ph": ph}
	if best["score"] < 0.0:
		best = {"score": 0.0, "cols": 3, "rows": 2, "pw": 80.0 * u, "ph": 100.0 * u}
	var cols_b: int = best["cols"]
	var rows_b: int = best["rows"]
	var pw_b: float = best["pw"]
	var ph_b: float = best["ph"]
	var grid_h := float(rows_b) * ph_b + float(rows_b - 1) * g
	var by := y0 + maxf(0.0, (avail - grid_h) / 2.0)
	for i in range(n):
		var bv: BarView = bar_views[bar_order[i]]
		var rr := i / cols_b
		var cc := i % cols_b
		var in_row := mini(cols_b, n - rr * cols_b)
		var row_w := float(in_row) * pw_b + float(in_row - 1) * g
		bv.mode = "card"
		bv.venue_h = ph_b
		bv.mini_size = Vector2(pw_b * 0.44, pw_b * 0.44 * 1.38)
		bv.position = Vector2((W_ - row_w) / 2.0 + float(cc) * (pw_b + g), by + float(rr) * (ph_b + g))
		bv.size = Vector2(pw_b, ph_b)
		bv.layout_minis()
		bv.queue_redraw()
	_table_rect = Rect2()
	_grid_bottom = by + grid_h
	_place(now_label, Vector2(m, now_y), Vector2(W_ - 2.0 * m - 124.0 * u, 62.0 * u))
	confirm_btn.custom_minimum_size = Vector2(W_ - 2.0 * m, confirm_h)
	_place(confirm_btn, Vector2(m, H - pad - confirm_h), Vector2(W_ - 2.0 * m, confirm_h))
	confirm_note.visible = false          # portrait: the wide button itself names the venue (see _update_confirm_note)
	_place(skip_btn, Vector2(W_ - m - 112.0 * u, now_y + 2.0 * u), Vector2(112.0 * u, 38.0 * u))
	_set_hand_metrics(hand_w, hand_h, hand_y, W_, hand_gap, 0.0, W_ - 2.0 * m)
	_set_strip_metrics(Vector2(s_w, s_w * 1.38), strip_y, strip_h, W_)


func _set_hand_metrics(cw: float, ch: float, y: float, W_: float, gap: float, x_off: float = 0.0, fit_w: float = 0.0) -> void:
	_hand_metrics = {"w": cw, "h": ch, "y": y, "W": W_, "gap": gap, "x": x_off, "fit": fit_w}


func _set_strip_metrics(card: Vector2, y: float, h: float, W_: float, x_off: float = 0.0) -> void:
	_strip_metrics = {"card": card, "y": y, "h": h, "W": W_, "x": x_off}

func _hand_target(i: int, n: int) -> Dictionary:
	var cw: float = _hand_metrics["w"]
	var gap: float = _hand_metrics["gap"]
	var step := cw + gap
	var total := n * cw + maxi(0, n - 1) * gap
	var fit: float = float(_hand_metrics.get("fit", 0.0))
	if fit > 0.0 and n > 1 and total > fit:      # v24 portrait: overlap instead of shrinking the cards
		step = (fit - cw) / float(n - 1)
		total = fit
	var x0: float = float(_hand_metrics.get("x", 0.0)) + (float(_hand_metrics["W"]) - total) / 2.0
	var cv: Control = hand_views[i]
	var t := 0.0 if n <= 1 else (float(i) - float(n - 1) / 2.0) / (float(n - 1) / 2.0)    # -1 .. 1 across the hand
	var rot := deg_to_rad(FAN_DEG) * t
	var dy := 10.0 * u * t * t                                                                # outer cards dip a little
	var dy_rest := dy
	var up := 0.0
	var front := false
	var sc := Vector2.ONE
	if cv == selected_view:
		up = -24.0 * u
		front = true
		sc = Vector2(1.07, 1.07)
	elif cv.get("hovering") and cv.interactive:
		up = -13.0 * u
		front = true
		sc = Vector2(1.04, 1.04)
	elif cv.get("focused"):
		up = -9.0 * u
		front = true
		sc = Vector2(1.035, 1.035)
	if front:
		rot *= 0.22            # lifted cards straighten up so their text is easy to read
		dy *= 0.25
	return {"pos": Vector2(x0 + i * step, float(_hand_metrics["y"]) + dy + up), "rot": rot, "scale": sc, "front": front, "rise": ((dy_rest - dy) - up) if front else 0.0}


## Hand cards show what they are worth THIS round (Blackout / Corrupt Chief), with the reason on the card.
func _apply_effective_symbol(cv: Control) -> void:
	if not ("eff_symbol" in cv) or not (cv.card is Dictionary) or cv.card.is_empty() or not RelicManager.is_relic_mode(state):
		return
	var printed := int(cv.card.get("dieSymbol", 0))
	var eff := RelicManager.effective_play_symbol(state, human_id, str(cv.card.get("type", "")), printed)
	if eff == printed:
		cv.eff_symbol = 0
		return
	var blackout := RelicManager.active_headline_id(state) == "BLACKOUT_REVERSE"
	cv.eff_reason = tr("정전") if blackout else RelicManager.display_name("corrupt_chief")
	cv.eff_symbol = eff


func _layout_hand(animate: bool = true) -> void:
	if _hand_metrics.is_empty():
		return
	var n := hand_views.size()
	var cw: float = _hand_metrics["w"]
	var ch: float = _hand_metrics["h"]
	for i in range(n):
		var cv: Control = hand_views[i]
		if not is_instance_valid(cv) or cv.has_meta("intro"):
			continue                # still flying in from the deck; re-laid out when it lands
		cv.size = Vector2(cw, ch)
		cv.pivot_offset = Vector2(cw * 0.5, ch * 0.85)
		_apply_effective_symbol(cv)
		var tg := _hand_target(i, n)
		cv.z_index = 10 if tg["front"] else 0
		cv.hit_extend = (float(tg["rise"]) + 8.0 * u) if tg["front"] else 0.0       # how far the lifted card left its resting footprint (+ a little for the straightening)
		cv.hit_exclude = confirm_btn          # the extended footprint never takes clicks meant for PLAY CARD (it may reach it on a narrow screen)
		var lift_to := (1.0 if cv == selected_view else 0.6) if tg["front"] else 0.0
		var sc_to: Vector2 = tg["scale"]
		var old = cv.get_meta("tw") if cv.has_meta("tw") else null
		if old != null and old.is_valid():
			old.kill()
		if not animate or skip or Settings.reduce_motion or not cv.is_inside_tree():
			cv.position = tg["pos"]
			cv.rotation = tg["rot"]
			cv.scale = sc_to
			cv.lift = lift_to
			continue
		var dur := Settings.dur(0.20 if tg["front"] else 0.16) + 0.001
		var trans := Tween.TRANS_BACK if tg["front"] else Tween.TRANS_CUBIC
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(cv, "position", tg["pos"], dur).set_trans(trans).set_ease(Tween.EASE_OUT)
		tw.tween_property(cv, "rotation", tg["rot"], dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(cv, "scale", sc_to, dur).set_trans(trans).set_ease(Tween.EASE_OUT)
		tw.tween_property(cv, "lift", lift_to, dur)
		cv.set_meta("tw", tw)


func _on_hand_hover(_cv: Control) -> void:
	if _awaiting_select:
		if _cv.get("hovering") and _cv.interactive:
			Audio.play("hover")
		_layout_hand()
		_update_hint()


## Contextual card hint (Balatro-style "what does this do"), shown in the narration line while choosing.
## Wording follows the engine rules: RAZZIA shuts zockers out, a lone claimant takes the bar,
## otherwise a negotiation where the highest die symbol proposes first.
func _card_hint(card: Dictionary) -> String:
	var bn := T.bar_name(str(card.get("barId", "")))
	if card.get("type", "") == "RAZZIA":
		if Eng.house_rules(state):
			return tr("단속 %s · 도박꾼을 쫓아내고 이 바의 돈을 차지 · 없으면 수고비 $5,000") % bn
		return tr("단속 %s · 도박꾼을 쫓아내고 이 바의 돈을 차지 · 도박꾼 없으면 돈 유지") % bn
	# (keep a real space between the raid word and the Korean particle so it never wraps mid-word)
	return tr("%s 도박꾼 · 혼자면 전부 · 여럿이면 협상 · 단속 시 쫓겨남") % bn


func _venue_census(_bar_id: String) -> Dictionary:
	return {}


func _update_hint() -> void:
	if not _awaiting_select:
		return
	if _i_submitted or bool(disp.get("ready", {}).get(human_id, false)):
		return            # v25: my card is in; a late hover / focus update must not bring the card rules back over "기다리는 중"
	var hovered_cv: Control = null
	for v in hand_views:
		if is_instance_valid(v) and v.get("hovering") and v.interactive and not v.locked:
			hovered_cv = v
			break
	var target_cv: Control = hovered_cv
	if target_cv == null and selected_view != null and is_instance_valid(selected_view):
		target_cv = selected_view
	if target_cv == null:
		var fl: Array = hand_views.filter(func(v): return is_instance_valid(v) and not v.locked)
		if focus_idx >= 0 and focus_idx < fl.size():
			target_cv = fl[focus_idx]

	# Highlight the venue targeted by the selected card (and hovered card) for instant visual connection
	var sel_bid: String = str(selected_view.card.get("barId", "")) if (selected_view != null and is_instance_valid(selected_view)) else ""
	var hov_bid: String = str(hovered_cv.card.get("barId", "")) if (hovered_cv != null and is_instance_valid(hovered_cv)) else ""
	for bid in bar_views:
		if is_instance_valid(bar_views[bid]):
			bar_views[bid].highlight = (bid == sel_bid) or (bid == hov_bid)
	_update_confirm_note(sel_bid, str(selected_view.card.get("type", "")) if sel_bid != "" else "")
	_update_stage_preview(target_cv.card if (target_cv != null and is_instance_valid(target_cv)) else {})

	var c_dict: Dictionary = target_cv.card if (target_cv != null and is_instance_valid(target_cv) and not target_cv.card.is_empty()) else {}
	_now_live(func():
		var parts: Array = []
		if not _active_intel.is_empty():
			parts.append(tr("[정보원] %s → %s") % [str(_active_intel.get("targetName", "")), str(_active_intel.get("barName", ""))])
		if not c_dict.is_empty():
			var bid: String = str(c_dict.get("barId", ""))
			var cen: Dictionary = _venue_census(bid)
			var z_left: int = int(cen.get("zocker_left", 0))
			var r_left: int = int(cen.get("razzia_left", 0))
			var sym: int = int(c_dict.get("dieSymbol", 0))
			var top_z: int = int(cen.get("top_symbol", 0))
			var base_hint := _card_hint(c_dict)
			var census_tag := "  [" + (tr("도박꾼 %d장") % z_left) + " · " + (tr("경찰 %d장") % r_left)
			if str(c_dict.get("type", "")) == "ZOCKER" and sym >= top_z and sym > 0:
				census_tag += " ★"
			census_tag += "]"
			parts.append(base_hint + census_tag)
		else:
			if Settings.beginner_hints:
				parts.append(tr("카드를 골라 승부할 술집을 정하세요 · ★ 표시가 지금 가장 큰 판돈이에요"))
			else:
				parts.append(tr("카드를 선택해 이번 라운드 승부처를 고르세요"))
		return "   ·   ".join(parts)
	, true)


## v22: the centre-stage preview follows the card under the cursor / D-pad focus, else the chosen one.
func _update_stage_preview(card: Dictionary = {}) -> void:
	if _stage_preview == null or not is_instance_valid(_stage_preview) or not _stage_preview.visible:
		return
	var ready_n := 0
	for pid in disp["ready"]:
		if bool(disp["ready"][pid]):
			ready_n += 1
	_stage_preview.show_seats(ready_n, disp["ready"].size())
	var bid := str(card.get("barId", ""))
	if bid == "" or not disp["bar_money"].has(bid):
		_stage_preview.show_card("", "", 0, false, 0)
		return
	var pot := int(disp["bar_money"][bid])
	var top := pot > 0
	for other in disp["bar_money"]:
		if other != bid and int(disp["bar_money"][other]) > pot:
			top = false
	var guests := -1.0
	if str(card.get("type", "")) == "RAZZIA" and tutorial == null:
		var bars: Array = []
		for b in disp["bar_money"]:
			bars.append({"id": b, "money": int(disp["bar_money"][b])})
		guests = preload("res://ai/ai.gd").gambler_chance(bars, bid, int(state.get("playerCount", 4)) - 1, Eng.house_rules(state))
	_stage_preview.show_card(bid, str(card.get("type", "")), pot, top, int(card.get("dieSymbol", 0)), guests)


## v22: the PLAY button says where the card goes. Landscape: a line under the button in the venue's colour
## ("→ SCARLET ALIBI", "단속 → SNITCH GARDEN"); before a choice, "카드를 고르세요". Portrait: the wide button carries it.
func _update_confirm_note(bar_id: String, kind: String) -> void:
	if confirm_note == null or not is_instance_valid(confirm_note):
		return
	if not _awaiting_select:
		confirm_note.visible = false
		if not landscape and confirm_btn.text.begins_with("PLAY"):
			confirm_btn.text = "PLAY"
		return
	var txt := ""
	if bar_id != "":
		txt = (tr("단속 → %s") % T.bar_name(bar_id)) if kind == "RAZZIA" else ("→ " + T.bar_name(bar_id))
	if landscape:
		confirm_note.visible = true
		confirm_note.text = txt if txt != "" else tr("카드를 고르세요")
		confirm_note.add_theme_color_override("font_color", (T.RAID_RED.lightened(0.25) if kind == "RAZZIA" else T.bar_color(bar_id).lightened(0.35)) if bar_id != "" else T.TEXT_DIM)
	else:
		confirm_btn.text = ("PLAY  " + txt) if txt != "" else "PLAY"


func _layout_strip() -> void:
	if _strip_metrics.is_empty():
		return
	if _strip_metrics.get("rail", false):
		for pid in strip_views:
			var sv = strip_views[pid]
			if sv != null and is_instance_valid(sv):
				sv.size = _strip_metrics["card"]
				sv.position = strip_slot_pos(pid)
				sv.caption = ""
		return
	var ids: Array = []
	for p in state["players"]:
		ids.append(p["id"])
	var card: Vector2 = _strip_metrics["card"]
	var gap := 12.0 * u
	var n := ids.size()
	var total := n * card.x + (n - 1) * gap
	var x0: float = float(_strip_metrics.get("x", 0.0)) + (float(_strip_metrics["W"]) - total) / 2.0
	var y: float = float(_strip_metrics["y"]) + (float(_strip_metrics["h"]) - card.y) / 2.0
	for i in range(n):
		var sv = strip_views.get(ids[i])
		if sv != null and is_instance_valid(sv):
			sv.size = card
			sv.position = Vector2(x0 + i * (card.x + gap), y)


func strip_slot_pos(pid: String) -> Vector2:
	if _strip_metrics.get("rail", false):
		# phone layout: right beside that player's chip in the rail
		var chip: Control = chips.get(pid)
		var y := 0.0
		if chip != null:
			y = (chip.global_position - global_position).y + (chip.size.y - (_strip_metrics["card"] as Vector2).y) / 2.0
		return Vector2(float(_strip_metrics["x"]), y)
	var ids: Array = []
	for p in state["players"]:
		ids.append(p["id"])
	var card: Vector2 = _strip_metrics["card"]
	var gap := 12.0 * u
	var n := ids.size()
	var total := n * card.x + (n - 1) * gap
	var x0: float = float(_strip_metrics.get("x", 0.0)) + (float(_strip_metrics["W"]) - total) / 2.0
	var y: float = float(_strip_metrics["y"]) + (float(_strip_metrics["h"]) - card.y) / 2.0
	return Vector2(x0 + ids.find(pid) * (card.x + gap), y)


func _layout_opp() -> void:
	var others: Array = []
	for pid in chips:
		if pid != human_id:
			others.append(chips[pid])
	if landscape:
		# always-visible column in the info rail (no dropdown, no extra tap to see standings)
		var chh_l := 46.0 * u * _chip_k
		var gap_l := 6.0 * u
		opp_panel.visible = true
		opp_panel.z_index = 0
		opp_panel.position = opp_rail_pos
		opp_panel.size = Vector2(opp_rail_w, others.size() * (chh_l + gap_l))
		for i in range(others.size()):
			var cl: Control = others[i]
			cl.position = Vector2(0, i * (chh_l + gap_l))
			cl.size = Vector2(opp_rail_w, chh_l)
		opp_btn.visible = false
		return
	opp_btn.visible = true
	opp_panel.visible = _opp_open
	var cw := 190.0 * u
	var chh := 50.0 * u
	var gap := 8.0 * u
	var avail := size.x - 2.0 * 20.0 * u
	var per_row := maxi(1, int((avail + gap) / (cw + gap)))
	var rows := int(ceil(float(others.size()) / float(per_row)))
	var pw := minf(avail, per_row * cw + (per_row - 1) * gap) + 20.0 * u
	var ph := rows * chh + (rows - 1) * gap + 20.0 * u
	opp_panel.size = Vector2(pw, ph)
	opp_panel.position = Vector2((size.x - pw) / 2.0, opp_btn.position.y + opp_btn.size.y + 6.0 * u)
	for i in range(others.size()):
		var c: Control = others[i]
		var row_i := i / per_row
		var col_i := i % per_row
		var in_row := mini(per_row, others.size() - row_i * per_row)
		var row_w := in_row * cw + (in_row - 1) * gap
		c.position = Vector2((pw - row_w) / 2.0 + col_i * (cw + gap), 10.0 * u + row_i * (chh + gap))
		c.size = Vector2(cw, chh)
	opp_panel.queue_redraw()


func _toggle_opp(open: bool) -> void:
	_opp_open = open
	opp_panel.visible = open
	opp_btn.text = "다른 플레이어 정보 접기 ▲" if open else "다른 플레이어 정보 보기 ▼"
	if open:
		opp_panel.z_index = 20
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("120e09f5")
		bg.border_color = T.BRASS
		bg.set_border_width_all(2)
		bg.set_corner_radius_all(12)
		if not opp_panel.has_meta("styled"):
			opp_panel.set_meta("styled", true)
			opp_panel.draw.connect(func(): if not landscape: bg.draw(opp_panel.get_canvas_item(), Rect2(Vector2.ZERO, opp_panel.size)))
		opp_panel.queue_redraw()


## width of the widest label the PLAY button can show, at its current font (1024x768: "PICK A CARD" used to run off the edge)
func _confirm_text_w() -> float:
	var f: Font = confirm_btn.get_theme_font("font")
	var fs: int = confirm_btn.get_theme_font_size("font_size")
	var w := 0.0
	for t in ["PLAY", "RAID", tr("제출 완료"), "PLACED"]:
		w = maxf(w, f.get_string_size(tr(t), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return w


## v25 (portrait): while the round's cards are going in, every seat in the played-cards row shows where its card will land
## (a dashed outline with the player's name) and the row says how many are in. Before, an empty band of felt.
var _seats_open := false


func _draw_seat_slots() -> void:
	if not _seats_open or landscape or _strip_metrics.is_empty() or _strip_metrics.get("rail", false) or state.is_empty():
		return
	var card: Vector2 = _strip_metrics["card"]
	var f := T.font("ui", 700)
	var fs := maxi(10, int(12.0 * u))
	var ready_n := 0
	var n := 0
	for p in state["players"]:
		var pid := str(p["id"])
		n += 1
		var in_ := bool(disp.get("ready", {}).get(pid, false))
		if in_:
			ready_n += 1
		var sv = strip_views.get(pid)
		if sv != null and is_instance_valid(sv):
			continue
		var r := Rect2(strip_slot_pos(pid), card)
		var col := Color(T.GOLD, 0.45) if _is_me(pid) else Color(T.FRAME_MUTED, 0.75)
		draw_rect(r, Color(0, 0, 0, 0.18))
		var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
		for i in 4:
			draw_dashed_line(pts[i], pts[i + 1], col, maxf(1.0, 1.4 * u), 5.0 * u, true)
		var nm := _nm(pid)
		draw_string(f, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + fs * 0.35), nm, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, col.lightened(0.2))
	var row_y: float = float(_strip_metrics["y"])
	var txt := tr("제출 %d / %d") % [ready_n, n]
	var tfs := maxi(11, int(13.0 * u))
	var card_top: float = row_y + (float(_strip_metrics["h"]) - card.y) / 2.0
	draw_string(f, Vector2(0, card_top - 3.0), txt, HORIZONTAL_ALIGNMENT_CENTER, size.x, tfs, Color(T.TEXT_DIM, 0.95))

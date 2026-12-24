extends Control
## Records, achievements, and codex overlay, unified onto ModalFrame + ModalStack.
## Reads user://records.json (ui/records.gd).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Rec = preload("res://ui/records.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")
const Portrait = preload("res://ui/portrait.gd")
const Characters = preload("res://ui/characters.gd")
const CardView = preload("res://ui/card_view.gd")
const Demo = preload("res://ui/demo.gd")

signal closed

const TAB_KEYS := ["전적", "업적", "도감", "최근 게임"]

var highlight: Array = []              # achievement ids to mark as "NEW"
var _frame: ModalFrame
var _tab_btns: Array[Button] = []
var _tab_idx := 0
var _confirm_reset := false
var _prev_focus: Control = null
var _close_btn: Button = null


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := get_viewport()
	if vp != null:
		_prev_focus = vp.gui_get_focus_owner()

	_frame = ModalFrame.create(ModalFrame.SizePreset.LARGE, true, true)
	_frame.stack_owner = self
	add_child(_frame)
	_frame.close_requested.connect(close)
	_frame.tab_step.connect(_step_tab)
	_frame.configure(T.t("기록 · 도감"), T.t("전적, 업적, 18종 유물 도감과 보스 제압 트로피"))

	_build_tab_bar()
	_build_footer()
	_select_tab(0)
	if not _tab_btns.is_empty():
		_tab_btns[0].grab_focus.call_deferred()


func _build_tab_bar() -> void:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_btns.clear()
	for i in range(TAB_KEYS.size()):
		var b := W.button(T.t(TAB_KEYS[i]), "secondary", 15, Vector2(0, 44))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func():
			Audio.play("page")
			_select_tab(idx))
		bar.add_child(b)
		_tab_btns.append(b)
	var prompt_wrap := CenterContainer.new()
	prompt_wrap.add_child(InputPrompt.make("tabs", T.t("탭 전환"), 12))
	bar.add_child(prompt_wrap)
	# v39: on a portrait phone the four tabs fill the width; the Q/E hint pushed the window past both screen edges in English
	prompt_wrap.visible = get_viewport_rect().size.x >= get_viewport_rect().size.y

	_frame.layout_box.add_child(bar)
	var body_idx := _frame.body_scroll.get_index()
	_frame.layout_box.move_child(bar, body_idx)


func _build_footer() -> void:
	_frame.footer_left.add_child(InputPrompt.make("close", T.t("닫기"), 12))
	# v16: the local play log - what it is, and a way to delete it (two presses, like other destructive actions here)
	var Playlog = preload("res://ui/playlog.gd")
	var log_btn := W.button("", "ghost", 12, Vector2(0, 40))
	log_btn.name = "PlaylogClear"
	log_btn.tooltip_text = T.t("이 기기에만 저장되는 익명 플레이 기록이에요. 이름 없이 판별 숫자만 남고, 어디로도 보내지 않아요.")
	var armed := [false]
	var sync_log := func():
		var n: int = Playlog.load_log().size()
		log_btn.text = (T.t("한 번 더 누르면 지워요")) if armed[0] else (T.t("플레이 기록 %d판 · 지우기") % n)
		log_btn.disabled = n == 0 and not armed[0]
	log_btn.pressed.connect(func():
		if armed[0]:
			Playlog.clear()
			armed[0] = false
		else:
			armed[0] = true
		sync_log.call())
	sync_log.call()
	_frame.footer_left.add_child(log_btn)
	_close_btn = W.button(T.t("닫기"), "secondary", 16, Vector2(140, 44))
	_close_btn.name = "RecordsClose"
	_close_btn.pressed.connect(close)
	_frame.footer_right.add_child(_close_btn)


func _step_tab(delta: int) -> void:
	var next := posmod(_tab_idx + delta, TAB_KEYS.size())
	if next != _tab_idx:
		Audio.play("page")
		_select_tab(next)


func _select_tab(idx: int) -> void:
	_tab_idx = clampi(idx, 0, TAB_KEYS.size() - 1)
	for i in range(_tab_btns.size()):
		W.set_kind(_tab_btns[i], "active" if i == _tab_idx else "secondary", 15)
	_rebuild_tab()


func _rebuild_tab() -> void:
	for c in _frame.body_box.get_children():
		c.queue_free()
	_frame.body_scroll.scroll_vertical = 0
	var r := Rec.load_records()
	match _tab_idx:
		0: _build_stats_tab(r)
		1: _build_achievements_tab(r)
		2: _build_codex_tab(r)
		3: _build_history_tab(r)
	_frame.refresh_layout()


func try_cancel_close() -> bool:
	close()
	return true


func close() -> void:
	Audio.play("click")
	closed.emit()
	if _prev_focus != null and is_instance_valid(_prev_focus) and _prev_focus.is_inside_tree() and _prev_focus.is_visible_in_tree():
		_prev_focus.grab_focus.call_deferred()
	queue_free()


## ------------------------------------------------------------------ helpers

func _section(title: String, icon_name: String = "") -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if icon_name != "":
		var tex := T.system_icon(icon_name)
		if tex != null:
			hb.add_child(W.icon_rect(tex, Vector2(18, 18), T.GOLD))
	var l := W.label(title, 15, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	hb.add_child(l)
	var sep := HSeparator.new()
	sep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxLine.new()
	sb.color = Color(T.FRAME_MUTED, 0.55)
	sb.thickness = 1
	sep.add_theme_stylebox_override("separator", sb)
	hb.add_child(sep)
	return hb


func _stat_card(label: String, value: String, lead: bool = false, icon_name: String = "", money_val: int = -1) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.add_theme_stylebox_override("panel", W.sb(
		T.BG_PANEL_2 if lead else T.BG_PANEL,
		Color(T.GOLD, 0.72) if lead else T.FRAME_MUTED,
		1, 8, Vector4(14, 10, 14, 10)))
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)

	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 6)
	if icon_name != "":
		var tex := T.system_icon(icon_name)
		if tex != null:
			top.add_child(W.icon_rect(tex, Vector2(16, 16), T.GOLD if lead else T.TEXT_DIM))
	top.add_child(W.label(label, 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
	vb.add_child(top)

	if money_val >= 0:
		var ml := MoneyLabel.new()
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ml.preferred_px = 26 if lead else 20
		ml.min_px = 13
		ml.set_money_value(money_val, MoneyLabel.Role.BALANCE, false, false)
		vb.add_child(ml)
	else:
		var val_lbl := AutoFitLabel.new()
		val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val_lbl.preferred_px = 26 if lead else 20
		val_lbl.min_px = 13
		val_lbl.add_theme_font_override("font", T.font("money" if lead else "ui", 800))
		val_lbl.add_theme_color_override("font_color", T.GOLD if lead else T.TEXT)
		val_lbl.set_fit_text(value)
		vb.add_child(val_lbl)
	return pc


func _progress_bar(pct: float, fill_col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = clampf(pct * 100.0, 0.0, 100.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 10)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.add_theme_stylebox_override("background", W.sb(T.WALNUT_DEEP, Color(T.FRAME_MUTED, 0.6), 1, 5, Vector4.ZERO))
	pb.add_theme_stylebox_override("fill", W.sb(fill_col, Color(0, 0, 0, 0), 0, 5, Vector4.ZERO))
	return pb


func _empty_state(msg: String) -> Control:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL, T.FRAME_MUTED, 1, 8, Vector4(20, 22, 20, 22)))
	var l := W.label(KoreanWrap.wrap_text(msg), 15, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pc.add_child(l)
	return pc


## ------------------------------------------------------------------ Tab 0: 전적

func _build_stats_tab(r: Dictionary) -> void:
	var root := _frame.body_box
	if int(r["games"]) == 0:
		root.add_child(_empty_state(T.t("아직 끝낸 게임이 없어요. 한 판을 끝내면 여기에 기록과 업적이 쌓여요.")))
		return

	root.add_child(_section(T.t("핵심 전적"), "hl_best_round"))
	var hero := GridContainer.new()
	hero.columns = 3
	hero.add_theme_constant_override("h_separation", 10)
	hero.add_theme_constant_override("v_separation", 10)
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.add_child(_stat_card(T.t("게임"), "%d" % int(r["games"]), true))
	hero.add_child(_stat_card(T.t("우승"), "%d" % int(r["wins"]), true))
	hero.add_child(_stat_card(T.t("승률"), "%d%%" % int(round(Rec.win_rate(r) * 100.0)), true))
	hero.add_child(_stat_card(T.t("현재 연승"), "%d" % int(r["streak"]), false))
	hero.add_child(_stat_card(T.t("최고 연승"), "%d" % int(r["best_streak"]), false))
	hero.add_child(_stat_card(T.t("최고 보유금"), "", false, "hl_big_hit", int(r["best"]["money"])))
	root.add_child(hero)

	var t: Dictionary = r["totals"]
	root.add_child(_section(T.t("누적 기록"), "cat_economy"))
	var totals := GridContainer.new()
	totals.columns = 3
	totals.add_theme_constant_override("h_separation", 10)
	totals.add_theme_constant_override("v_separation", 10)
	totals.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	totals.add_child(_stat_card(T.t("결투"), T.t("%d승 %d패") % [int(t["duel_wins"]), int(t["duels"]) - int(t["duel_wins"])], false, "cat_duel"))
	totals.add_child(_stat_card(T.t("단속 발동"), "%d" % int(t["razzias"]), false, "src_raid"))
	totals.add_child(_stat_card(T.t("독점한 술집"), "%d" % int(t["solo_wins"]), false, "src_solo"))
	totals.add_child(_stat_card(T.t("통과된 제안"), "%d" % int(t["deals"]), false, "award_negotiator"))
	totals.add_child(_stat_card(T.t("최고 한 방"), "", false, "hl_big_hit", int(r["best"]["award"])))
	var prof := Rec.adaptive_profile(5)
	var tier_lbl: String = str(prof["label_en" if Settings.language == "en" else "label_ko"])
	totals.add_child(_stat_card(T.t("적응형 테이블"), tier_lbl, false, "players"))
	root.add_child(totals)

	if not r["by_count"].is_empty():
		root.add_child(_section(T.t("인원별 전적"), "players"))
		var keys: Array = r["by_count"].keys()
		keys.sort_custom(func(a, b): return int(a) < int(b))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		for k in keys:
			var pill := PanelContainer.new()
			pill.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL, T.FRAME_MUTED, 1, 8, Vector4(12, 6, 12, 6)))
			pill.add_child(W.label(T.t("%s인 %d승/%d판") % [k, int(r["by_count"][k]["wins"]), int(r["by_count"][k]["games"])], 13, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
			flow.add_child(pill)
		root.add_child(flow)
	_build_rivals(r)


## v26: one row per regular: games together, who finished higher more often, duels between us.
func _build_rivals(r: Dictionary) -> void:
	var rv: Dictionary = r.get("rivals", {})
	if rv.is_empty():
		return
	var root := _frame.body_box
	root.add_child(_section(T.t("라이벌 전적"), "players"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for nm in Rec.REGULARS:
		var e: Dictionary = rv.get(nm, {})
		var games := int(e.get("games", 0))
		var beat := int(e.get("beat", 0))
		var lost := int(e.get("lost", 0))
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var edge := T.OK if beat > lost else (T.DANGER if lost > beat else Color(T.FRAME_MUTED, 0.6))
		pc.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL, Color(edge, 0.8 if games > 0 else 0.4), 1, 8, Vector4(10, 8, 10, 8)))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		pc.add_child(hb)
		var face := Portrait.new()
		face.character = nm
		face.custom_minimum_size = Vector2(40, 40)
		if games == 0:
			face.modulate = Color(0.5, 0.5, 0.5, 0.8)
		hb.add_child(face)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 2)
		hb.add_child(vb)
		vb.add_child(W.label(nm, 15, T.GOLD if games > 0 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
		var line := T.t("아직 만나지 않았어요")
		if Demo.is_locked_rival(nm):
			line = T.t("정식 버전에서 만나요")
		elif games > 0:
			line = T.t("%d판 · 앞섬 %d · 뒤짐 %d") % [games, beat, lost]
			var dw := int(e.get("duel_w", 0))
			var dl := int(e.get("duel_l", 0))
			if dw + dl > 0:
				line += "  ·  " + T.t("결투 %d승 %d패") % [dw, dl]
		vb.add_child(W.label(line, 12, T.TEXT if games > 0 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600))
		grid.add_child(pc)
	root.add_child(grid)


## ------------------------------------------------------------------ Tab 1: 업적

func _build_achievements_tab(r: Dictionary) -> void:
	var root := _frame.body_box
	var got := 0
	for id in Rec.ORDER:
		if r["achievements"].has(id):
			got += 1
	root.add_child(_section(T.t("업적  %d / %d") % [got, Rec.ORDER.size()], "award_duel_king"))
	root.add_child(_progress_bar(float(got) / float(maxi(1, Rec.ORDER.size())), T.GOLD))

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	for id in Rec.ORDER:
		var info: Array = Rec.ACHIEVEMENTS[id]
		var unlocked: bool = r["achievements"].has(id)
		var is_new: bool = id in highlight

		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if unlocked:
			pc.add_theme_stylebox_override("panel", W.sb(
				T.BG_PANEL_2,
				T.GOLD if is_new else Color(T.BRASS, 0.78),
				2 if is_new else 1, 8, Vector4(14, 10, 14, 10)))
		else:
			pc.add_theme_stylebox_override("panel", W.sb(
				T.BG_PANEL, Color(T.FRAME_MUTED, 0.55), 1, 8, Vector4(14, 10, 14, 10)))

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		pc.add_child(vb)

		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 8)
		vb.add_child(head)

		head.add_child(W.icon_rect(
			T.system_icon("award_duel_king" if unlocked else "lock"),
			Vector2(20, 20),
			T.GOLD if unlocked else T.TEXT_DIM))

		var nm := AutoFitLabel.new()
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.preferred_px = 15
		nm.min_px = 12
		nm.add_theme_font_override("font", T.font("ui", 800))
		nm.add_theme_color_override("font_color", T.GOLD if unlocked else T.TEXT_DIM)
		nm.set_fit_text(T.t(str(info[0])))
		head.add_child(nm)

		if is_new:
			head.add_child(UIBadge.make_status("NEW", "", T.WALNUT_HI, T.GOLD, T.GOLD, 0.85))
		elif unlocked:
			head.add_child(UIBadge.make_status(T.t("달성"), "", T.EMERALD_DEEP, T.OK, T.OK, 0.85))

		var desc := W.label(KoreanWrap.wrap_text(T.t(str(info[1]))), 13, T.TEXT if unlocked else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(desc)

		if not unlocked and info[2] == "total":
			var prog := _progress_pair(id, r)
			prog.x = mini(prog.x, prog.y)          # met but not yet granted: it unlocks (with NEW) at the end of the next game
			var pr_row := HBoxContainer.new()
			pr_row.add_theme_constant_override("separation", 8)
			pr_row.add_child(_progress_bar(float(prog.x) / float(maxi(1, prog.y)), Color(T.BRASS, 0.85)))
			pr_row.add_child(W.label("%d / %d" % [prog.x, prog.y], 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700))
			vb.add_child(pr_row)

		grid.add_child(pc)
	root.add_child(grid)
	_build_card_backs(r)


## v26: card backs unlocked by achievements. Pick one: every face-down card on the table wears it.
func _build_card_backs(r: Dictionary) -> void:
	var root := _frame.body_box
	root.add_child(_section(T.t("카드 뒷면"), "award_duel_king"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 10)
	for b in Rec.CARD_BACKS:
		var id := str(b["id"])
		var open := Rec.back_unlocked(id, r)
		var chosen := Settings.card_back == id
		var btn := Button.new()
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
		btn.custom_minimum_size = Vector2(112, 196)
		btn.focus_mode = Control.FOCUS_ALL
		btn.disabled = not open
		btn.add_theme_stylebox_override("normal", W.sb(T.BG_PANEL, T.GOLD if chosen else Color(T.FRAME_MUTED, 0.5), 2 if chosen else 1, 8, Vector4(6, 6, 6, 6)))
		btn.add_theme_stylebox_override("hover", W.sb(T.BG_PANEL_2, T.GOLD, 2, 8, Vector4(6, 6, 6, 6)))
		btn.add_theme_stylebox_override("focus", W.sb(Color(0, 0, 0, 0), T.GOLD, 2, 8, Vector4(6, 6, 6, 6)))
		btn.add_theme_stylebox_override("disabled", W.sb(T.WALNUT_DEEP, Color(T.FRAME_MUTED, 0.35), 1, 8, Vector4(6, 6, 6, 6)))
		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 4)
		btn.add_child(vb)
		var cv := CardView.new()
		cv.card = {}
		cv.face_up = false
		cv.back_style = id
		cv.interactive = false
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.custom_minimum_size = Vector2(84, 116)
		cv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if not open:
			cv.modulate = Color(0.45, 0.45, 0.45, 0.8)
		vb.add_child(cv)
		vb.add_child(W.label(T.t(str(b["ko"])), 13, T.GOLD if chosen else (T.TEXT if open else T.TEXT_DIM), "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
		var sub := T.t("사용 중") if chosen else (T.t("선택") if open else T.t(str(Rec.ACHIEVEMENTS[str(b["req"])][0])))
		if not open:
			sub = T.t("잠김") + " · " + sub
		var sl := W.label(sub, 11, T.OK if chosen else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
		sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(sl)
		for c in vb.get_children():
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.pressed.connect(func():
			Settings.card_back = id
			Settings.save_settings()
			Audio.play("take")
			_rebuild_tab())
		flow.add_child(btn)
	root.add_child(flow)


## ------------------------------------------------------------------ Tab 2: 도감

func _build_codex_tab(r: Dictionary) -> void:
	var root := _frame.body_box
	var rk := Rec.rank_info(int(r.get("xp", 0)))
	var rk_title: String = str(rk["title_en" if Settings.language == "en" else "title_ko"])
	var max_asc: int = int(r.get("max_ascension", 0))
	var d_today := Rec.today_key()
	var d_map: Dictionary = r.get("daily_best", {}) if (r.get("daily_best", null) is Dictionary) else {}
	var daily_money := -1
	if d_map.has(d_today) and d_map[d_today] is Dictionary:
		daily_money = int(d_map[d_today].get("money", 0))

	root.add_child(_section(T.t("신디케이트 계급 & 승천 진행도"), "status_boss"))
	var prog_grid := GridContainer.new()
	prog_grid.columns = 2
	prog_grid.add_theme_constant_override("h_separation", 12)
	prog_grid.add_theme_constant_override("v_separation", 10)
	prog_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Card 1: Notoriety Rank + XP Bar
	var rank_card := PanelContainer.new()
	rank_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rank_card.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL_2, Color(T.GOLD, 0.72), 1, 8, Vector4(14, 12, 14, 12)))
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	rank_card.add_child(rv)
	var rh := HBoxContainer.new()
	rh.add_theme_constant_override("separation", 8)
	rh.add_child(W.icon_rect(T.system_icon("award_duel_king"), Vector2(22, 22), T.GOLD))
	var rn := W.label(rk_title, 18, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	rn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rh.add_child(rn)
	var xp_cur := int(rk["xp"])
	var xp_next := int(rk["next_xp"])
	var xp_txt := ("%d / %d XP" % [xp_cur, xp_next]) if xp_next > xp_cur else ("%d XP · MAX" % xp_cur)
	rh.add_child(W.label(xp_txt, 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700))
	rv.add_child(rh)
	rv.add_child(_progress_bar(float(rk["pct"]), T.GOLD))
	prog_grid.add_child(rank_card)

	# Card 2: Ascension Heat + Daily Seed
	var asc_card := PanelContainer.new()
	asc_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	asc_card.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL, Color("b85a4e"), 1, 8, Vector4(14, 12, 14, 12)))
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 6)
	asc_card.add_child(av)
	var ah := HBoxContainer.new()
	ah.add_theme_constant_override("separation", 8)
	ah.add_child(W.icon_rect(T.system_icon("status_boss"), Vector2(22, 22), T.DANGER))
	var al := W.label(T.t("열기 승천  Lv.%d / 10") % max_asc, 16, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ah.add_child(al)
	var daily_lbl := W.label(
		(T.t("오늘 시드 %s") % T.money_compact(daily_money)) if daily_money >= 0 else T.t("오늘 시드 미도전"),
		12, T.GOLD if daily_money >= 0 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700)
	ah.add_child(daily_lbl)
	av.add_child(ah)
	av.add_child(_progress_bar(float(max_asc) / 10.0, T.DANGER))
	prog_grid.add_child(asc_card)
	root.add_child(prog_grid)

	# 17-Relic Codex Grid
	var codex_map: Dictionary = r.get("codex_relics", {}) if (r.get("codex_relics", null) is Dictionary) else {}
	var all_rids: Array = RelicManager.all_relic_ids()
	var disc_cnt := 0
	for rid in all_rids:
		if int(codex_map.get(rid, 0)) > 0:
			disc_cnt += 1
	root.add_child(_section(T.t("유물 도감  %d / %d") % [disc_cnt, all_rids.size()], "status_relic"))

	var r_grid := GridContainer.new()
	r_grid.columns = 3 if get_viewport_rect().size.x >= 1150.0 else 2
	r_grid.add_theme_constant_override("h_separation", 10)
	r_grid.add_theme_constant_override("v_separation", 10)
	r_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	for rid_v in all_rids:
		var rid := str(rid_v)
		var def: Dictionary = RelicManager.get_definition(rid)
		var seen: int = int(codex_map.get(rid, 0))
		var rarity := str(def.get("rarity", "COMMON"))
		var cat := str(def.get("category", "ECONOMY"))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel", W.sb(
			T.BG_PANEL_2 if seen > 0 else T.BG_PANEL,
			Color(T.GOLD, 0.55) if seen > 0 else Color(T.FRAME_MUTED, 0.5),
			1, 8, Vector4(12, 10, 12, 10)))

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		cv.add_child(top)
		top.add_child(W.icon_rect(
			T.relic_icon(rid) if seen > 0 else T.system_icon("lock"),
			Vector2(24, 24),
			T.GOLD if seen > 0 else T.TEXT_DIM))
		var nm := AutoFitLabel.new()
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.preferred_px = 14
		nm.min_px = 12
		nm.add_theme_font_override("font", T.font("ui", 800))
		nm.add_theme_color_override("font_color", T.TEXT if seen > 0 else T.TEXT_DIM)
		nm.set_fit_text(RelicManager.display_name(rid) if seen > 0 else "???")
		top.add_child(nm)
		if seen > 0:
			top.add_child(W.label("×%d" % seen, 12, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 800))

		var b_row := HBoxContainer.new()
		b_row.add_theme_constant_override("separation", 6)
		b_row.add_child(UIBadge.make_rarity(rarity, 0.82))
		if seen > 0:
			b_row.add_child(UIBadge.make_category(cat, 0.82))
		cv.add_child(b_row)

		var desc_raw: String = str(def.get("desc" if Settings.language == "en" else "desc_ko", "")) if seen > 0 else T.t("암시장에서 획득하여 해금")
		var dl := W.label(KoreanWrap.wrap_text(desc_raw), 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(dl)

		r_grid.add_child(card)
	root.add_child(r_grid)

	# 7-Boss Trophy Grid
	var boss_map: Dictionary = r.get("defeated_bosses", {}) if (r.get("defeated_bosses", null) is Dictionary) else {}
	var b_names: Array = T.AI_NAMES
	var b_cnt := 0
	for bn in b_names:
		if int(boss_map.get(bn, 0)) > 0:
			b_cnt += 1
	root.add_child(_section(T.t("보스 제압 트로피  %d / %d") % [b_cnt, b_names.size()], "status_boss"))

	var b_grid := GridContainer.new()
	b_grid.columns = 2
	b_grid.add_theme_constant_override("h_separation", 10)
	b_grid.add_theme_constant_override("v_separation", 10)
	b_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	for bn_v in b_names:
		var bn := str(bn_v)
		var bc: int = int(boss_map.get(bn, 0))
		var bp := PanelContainer.new()
		bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bp.add_theme_stylebox_override("panel", W.sb(
			T.WALNUT if bc > 0 else T.BG_PANEL,
			T.DANGER if bc > 0 else Color(T.FRAME_MUTED, 0.5),
			1, 8, Vector4(12, 10, 12, 10)))

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		bp.add_child(hb)

		var face := Portrait.new()
		face.character = bn
		face.custom_minimum_size = Vector2(44, 44)
		if bc <= 0:
			face.modulate = Color(0.55, 0.55, 0.55, 0.85)
		hb.add_child(face)

		var iv := VBoxContainer.new()
		iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		iv.add_theme_constant_override("separation", 3)
		hb.add_child(iv)

		var top_r := HBoxContainer.new()
		top_r.add_theme_constant_override("separation", 6)
		iv.add_child(top_r)
		top_r.add_child(W.icon_rect(T.system_icon("status_boss"), Vector2(16, 16), T.DANGER if bc > 0 else T.TEXT_DIM))
		var bl := W.label(bn, 15, T.GOLD if bc > 0 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_r.add_child(bl)
		if bc > 0:
			top_r.add_child(UIBadge.make_status(T.t("제압 ×%d") % bc, "", T.WALNUT_HI, T.DANGER, T.GOLD, 0.82))
		else:
			top_r.add_child(UIBadge.make_status(T.t("미격파"), "", T.BG_PANEL, T.FRAME_MUTED, T.TEXT_DIM, 0.82))

		var tell := W.label(KoreanWrap.wrap_text(Characters.tell_for(bn, "")), 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		tell.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		iv.add_child(tell)

		b_grid.add_child(bp)
	root.add_child(b_grid)


## ------------------------------------------------------------------ Tab 3: 최근 게임

func _build_history_tab(r: Dictionary) -> void:
	var root := _frame.body_box
	if r["history"].is_empty():
		root.add_child(_empty_state(T.t("아직 끝낸 게임이 없어요. 한 판을 끝내면 여기에 기록과 업적이 쌓여요.")))
		return

	root.add_child(_section(T.t("최근 게임"), "hl_best_round"))
	var hist: Array = r["history"].duplicate()
	hist.reverse()
	for h in hist.slice(0, 10):
		var won := bool(h.get("won", false))
		var row_pc := PanelContainer.new()
		row_pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_pc.add_theme_stylebox_override("panel", W.sb(
			T.BG_PANEL_2 if won else T.BG_PANEL,
			Color(T.GOLD, 0.55) if won else Color(T.FRAME_MUTED, 0.5),
			1, 8, Vector4(14, 9, 14, 9)))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		row_pc.add_child(hb)

		var badge_txt := T.t("우승") if won else (T.t("%d위") % int(h.get("rank", 0)))
		hb.add_child(UIBadge.make_status(
			badge_txt, "",
			T.WALNUT_HI if won else T.WALNUT,
			T.GOLD if won else T.FRAME_MUTED,
			T.GOLD if won else T.TEXT_DIM, 0.9))

		var info_lbl := W.label(
			T.t("%d인 · %d라운드") % [int(h.get("players", 4)), int(h.get("rounds", 12))],
			14, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		info_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(info_lbl)

		var ml := MoneyLabel.new()
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ml.preferred_px = 16
		ml.min_px = 13
		ml.set_money_value(int(h.get("money", 0)), MoneyLabel.Role.BALANCE, false, false)
		hb.add_child(ml)

		root.add_child(row_pc)

	var reset_row := HBoxContainer.new()
	reset_row.alignment = BoxContainer.ALIGNMENT_END
	var rb := W.button(
		T.t("기록 초기화") if not _confirm_reset else T.t("정말 지울까요? 한 번 더 누르면 삭제"),
		"danger", 14, Vector2(0, 44))
	rb.pressed.connect(func():
		if not _confirm_reset:
			_confirm_reset = true
			rb.text = T.t("정말 지울까요? 한 번 더 누르면 삭제")
		else:
			Rec.save_records(Rec.blank())
			_confirm_reset = false
			_rebuild_tab())
	reset_row.add_child(rb)
	root.add_child(reset_row)


func _progress_pair(id: String, r: Dictionary) -> Vector2i:
	return Rec.progress(id, r)

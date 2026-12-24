extends Control
## SummaryScreen — Screen (6) 게임 요약 (ModalFrame LARGE, 3 Tabs: 흐름 / 하이라이트 / 플레이어별)
## - Managed by ModalStack so opening Summary cleanly hides Final Result behind it and restores on pop.
## - Header pins Title + KPI + Tab Bar + adaptive InputPrompt (LB/RB on gamepad, Q/E on keyboard).
## - Uses SummaryStats for canonical metric definitions (단속 카드 사용 vs 단속이 일어난 라운드,
##   DEAL-only negotiations, deduplicated highlights, distinct award icons).
## - Footer: Secondary "← 결과로" + Primary "한 판 더".

signal closed
signal rematch_requested

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")
const Settings = preload("res://ui/settings.gd")
const Stats = preload("res://ui/summary_stats.gd")
const Portrait = preload("res://ui/portrait.gd")
const RelicManager = preload("res://engine/relic_manager.gd")

var state: Dictionary = {}
var human_id: String = ""
var summary: Dictionary = {}
var _names_map: Dictionary = {}
var _ranked: Array = []

var _frame: ModalFrame = null
var _tab_btns: Array = []
var _tab_pages: Array = []
var _active_tab := 0
var _chart: LineChart = null
var _players_hdr_host: VBoxContainer = null
var _player_table_host: VBoxContainer = null
var _sort_key := "money"
var _sort_desc := true
var _expanded_pid := ""


func setup(p_state: Dictionary, p_human: String) -> void:
	state = p_state
	human_id = p_human
	summary = Stats.compute(state.get("events", []), state.get("players", []))
	_names_map.clear()
	var raw_rank: Array = []
	for p in state.get("players", []):
		var pid := str(p["id"])
		_names_map[pid] = p["name"]
		var assets := RelicManager.compute_final_assets(state, pid)
		raw_rank.append({"playerId": pid, "money": int(assets["total"])})
	raw_rank.sort_custom(func(a, b): return int(a["money"]) > int(b["money"]))
	_ranked = Stats.compute_rankings(raw_rank)


func _nm(pid: String) -> String:
	return T.display_name(_names_map, pid)


func _me_tag(pid: String) -> String:
	return T.me_tag(_names_map, pid, human_id)


func _eng_player(pid: String) -> Dictionary:
	for p in state.get("players", []):
		if str(p["id"]) == pid:
			return p
	return {"id": pid, "name": pid}


func _make_avatar(pid: String, sz: int) -> Control:
	var p := _eng_player(pid)
	var pers := str(p.get("personality", "")) if p.get("personality", null) != null else ""
	if pid == human_id or pers == "":
		return W.monogram_badge(_nm(pid), sz)
	var face := Portrait.new()
	face.personality = pers
	face.character = _nm(pid)
	face.custom_minimum_size = Vector2(sz, sz)
	return face


func _ready() -> void:
	Audio.play("panel_open")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var sc := Settings.ui_scale
	_frame = ModalFrame.create(ModalFrame.SizePreset.LARGE, true, true)
	_frame.stack_owner = self
	_frame.close_requested.connect(close)
	_frame.tab_step.connect(func(d: int): _select_tab(posmod(_active_tab + d, 3)))
	add_child(_frame)
	_frame.configure(tr("게임 요약"), tr("%d라운드 종합 리포트") % int(state.get("round", 1)), 1.0)

	# Pinned personal KPI strip in header_right (final assets + rank)
	if human_id != "":
		var my_assets := RelicManager.compute_final_assets(state, human_id)
		var my_rk_txt := ""
		for r in _ranked:
			if str(r["playerId"]) == human_id:
				my_rk_txt = (tr("공동 %d위") if bool(r["tied"]) else tr("%d위")) % int(r["rank"])
				break
		var kpi := HBoxContainer.new()
		kpi.add_theme_constant_override("separation", 10)
		kpi.add_child(W.label(my_rk_txt, int(round(maxf(13.0, 14.0 * sc))), T.GOLD, "title", HORIZONTAL_ALIGNMENT_RIGHT, 800))
		kpi.add_child(W.label(T.money(int(my_assets["total"])), int(round(maxf(16.0, 18.0 * sc))), T.GOLD, "money", HORIZONTAL_ALIGNMENT_RIGHT, 800))
		_frame.header_right.add_child(kpi)

	# Pinned Tab Bar inside ModalFrame Layout (directly above HeaderSep so tabs stay fixed while Body scrolls!)
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 8)
	var titles := [tr("흐름"), tr("하이라이트"), tr("플레이어별")]
	for i in range(titles.size()):
		var tb := W.button(titles[i], "secondary", int(round(maxf(13.0, 14.0 * sc))), Vector2(116.0 * sc, 44.0))
		var idx := i
		tb.pressed.connect(func(): _select_tab(idx))
		tab_bar.add_child(tb)
		_tab_btns.append(tb)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_bar.add_child(spacer)
	tab_bar.add_child(InputPrompt.make("tabs", tr("탭 전환"), 12))
	_frame.layout_box.add_child(tab_bar)
	_frame.layout_box.move_child(tab_bar, _frame.header_sep.get_index())

	# Pinned column header slot for Tab 3 (stays fixed above Body ScrollContainer when scrolling!)
	_players_hdr_host = VBoxContainer.new()
	_players_hdr_host.add_theme_constant_override("separation", 4)
	_players_hdr_host.visible = false
	_frame.layout_box.add_child(_players_hdr_host)
	_frame.layout_box.move_child(_players_hdr_host, _frame.body_scroll.get_index())

	# 3 Tab Pages inside scrollable Content
	for _i in range(3):
		var pg := VBoxContainer.new()
		pg.add_theme_constant_override("separation", 12)
		pg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_frame.body_box.add_child(pg)
		_tab_pages.append(pg)

	_build_flow_tab(_tab_pages[0], sc)
	_build_highlights_tab(_tab_pages[1], sc)
	_build_players_tab(_tab_pages[2], sc)
	_select_tab(0)

	# Footer: Secondary "← 결과로" (unambiguous back-to-result) + Primary "한 판 더"
	var back_btn := W.button(tr("← 결과로"), "secondary", int(round(maxf(14.0, 15.0 * sc))), Vector2(130.0 * sc, 46.0))
	back_btn.pressed.connect(close)
	_frame.footer_left.add_child(back_btn)

	var again_btn := W.button(tr("한 판 더"), "primary", int(round(maxf(15.0, 16.0 * sc))), Vector2(150.0 * sc, 46.0))
	again_btn.pressed.connect(func():
		rematch_requested.emit()
		close())
	_frame.footer_right.add_child(again_btn)

	back_btn.focus_neighbor_right = back_btn.get_path_to(again_btn)
	again_btn.focus_neighbor_left = again_btn.get_path_to(back_btn)
	_frame.refresh_layout()
	W.arm_focus(back_btn, 0.2)


func _select_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, _tab_pages.size() - 1)
	for i in range(_tab_pages.size()):
		_tab_pages[i].visible = (i == _active_tab)
		W.set_kind(_tab_btns[i], "active" if i == _active_tab else "secondary", int(round(maxf(13.0, 14.0 * Settings.ui_scale))))
	if _players_hdr_host != null:
		_players_hdr_host.visible = (_active_tab == 2)
	if _frame != null and is_instance_valid(_frame):
		_frame.body_scroll.scroll_vertical = 0
		_frame.refresh_layout()


## Tab 1 — 흐름 (Responsive LineChart + Player & Event Marker Legend + Distinct-Icon Titles)
func _build_flow_tab(body: VBoxContainer, sc: float) -> void:
	var players: Array = state.get("players", [])
	body.add_child(W.label(tr("라운드별 보유 자산"), int(round(maxf(14.0, 15.0 * sc))), T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))

	var vp_h := get_viewport_rect().size.y if is_inside_tree() else 800.0
	var chart_h := clampf(vp_h * 0.28, 175.0, 235.0)
	_chart = LineChart.new()
	_chart.custom_minimum_size = Vector2(0, chart_h)
	_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chart.series = Stats.money_series(summary, players, state)
	_chart.players = players
	_chart.human_id = human_id
	_chart.names = _names_map.duplicate()
	_chart.round_meta = summary.get("rounds", [])
	body.add_child(_chart)

	# Interactive player legend + explicit red-dot Event Marker legend
	var legend := HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 8)
	legend.add_theme_constant_override("v_separation", 6)
	for r in _ranked:
		var pid := str(r["playerId"])
		var col := PlayerColor.for_player(pid, players, human_id)
		var lb := Button.new()
		lb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
		lb.text = _nm(pid) + _me_tag(pid)
		lb.add_theme_font_override("font", T.font("ui", 700))
		lb.add_theme_font_size_override("font_size", int(round(maxf(12.0, 13.0 * sc))))
		lb.add_theme_color_override("font_color", col)
		lb.add_theme_stylebox_override("normal", W.sb(T.BG_PANEL, Color(col, 0.55), 1, 4, Vector4(8, 3, 8, 3)))
		lb.add_theme_stylebox_override("hover", W.sb(T.CHARCOAL, col, 2, 4, Vector4(8, 3, 8, 3)))
		lb.add_theme_stylebox_override("focus", W.focus_ring(4, 3.0))
		lb.custom_minimum_size = Vector2(0, 30.0)
		lb.mouse_entered.connect(func(): _chart.set_highlight(pid))
		lb.mouse_exited.connect(func(): _chart.set_highlight(""))
		lb.focus_entered.connect(func(): _chart.set_highlight(pid))
		lb.focus_exited.connect(func(): _chart.set_highlight(""))
		legend.add_child(lb)

	# Event marker legend pill explaining the red dots above the chart
	var ev_pill := PanelContainer.new()
	ev_pill.add_theme_stylebox_override("panel", W.sb(T.WALNUT, Color(T.RAID_RED, 0.55), 1, 4, Vector4(8, 4, 8, 4)))
	var ev_hb := HBoxContainer.new()
	ev_hb.add_theme_constant_override("separation", 6)
	var dot := ColorRect.new()
	dot.color = T.RAID_RED
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ev_hb.add_child(dot)
	ev_hb.add_child(W.label(tr("단속이 일어난 라운드"), int(round(maxf(12.0, 12.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600))
	ev_pill.add_child(ev_hb)
	legend.add_child(ev_pill)
	body.add_child(legend)

	# Card-style Titles (distinct icon per award via SummaryStats!)
	var awards: Array = summary.get("awards", [])
	if not awards.is_empty():
		body.add_child(W.label(tr("이번 판의 칭호"), int(round(maxf(14.0, 15.0 * sc))), T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for a in awards:
			var pids: Array = a.get("pids", [str(a["pid"])])
			var is_mine := human_id in pids
			var icon_k := str(a.get("icon", "award_duel_king"))
			var card := PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL_2 if is_mine else T.BG_PANEL, T.GOLD if is_mine else T.FRAME_MUTED, 2 if is_mine else 1, 6, Vector4(12, 8, 12, 8)))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			card.add_child(row)
			row.add_child(W.icon_rect(T.system_icon(icon_k), Vector2(22.0 * sc, 22.0 * sc), T.GOLD if is_mine else T.TEXT_DIM))
			row.add_child(_make_avatar(str(pids[0]), int(round(32.0 * sc))))
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.add_theme_constant_override("separation", 2)
			var winner_names: Array = []
			for wp in pids:
				winner_names.append(_nm(str(wp)) + _me_tag(str(wp)))
			var title_line := T.t(str(a["title"])) + ((" · " + tr("공동 수상")) if bool(a.get("tied", false)) else "")
			info.add_child(W.label(title_line, int(round(maxf(13.0, 14.0 * sc))), T.GOLD if is_mine else T.TEXT, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
			var sub_desc := W.label(KoreanWrap.wrap_text("%s (%s)" % [", ".join(winner_names), str(a["desc"])]), int(round(maxf(12.0, 13.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
			sub_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			info.add_child(sub_desc)
			row.add_child(info)
			grid.add_child(card)
		body.add_child(grid)


## Tab 2 — 하이라이트 (Deduplicated Events, Consistent Terminology, Strict Gold = Human Discipline)
func _build_highlights_tab(body: VBoxContainer, sc: float) -> void:
	var players: Array = state.get("players", [])
	var hl_grid := GridContainer.new()
	hl_grid.columns = 2
	hl_grid.add_theme_constant_override("h_separation", 10)
	hl_grid.add_theme_constant_override("v_separation", 10)
	hl_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(hl_grid)

	# 1. 가장 큰 한 방 (single largest payout)
	var ba: Dictionary = summary.get("biggest_award", {})
	if int(ba.get("amount", 0)) > 0:
		var b_pid := str(ba["pid"])
		var b_bar := tr("유물 보너스") if str(ba["barId"]) == "" else T.bar_name(str(ba["barId"]))
		var ep := _eng_player(b_pid)
		hl_grid.add_child(HighlightCard.make(
			"hl_big_hit", tr("가장 큰 한 방"), T.money(int(ba["amount"])),
			"%s · %s · %s" % [_nm(b_pid), b_bar, T.round_label(int(ba["round"]))],
			PlayerColor.for_player(b_pid, players, human_id),
			{"is_me": b_pid == human_id, "personality": str(ep.get("personality", "")), "name": _nm(b_pid)}, sc
		))

	# 2. 가장 큰 협상 (strictly agreed DEAL and NEVER duplicates biggest_award; gold ONLY if human!)
	var bp: Dictionary = summary.get("biggest_deal", {})
	if int(bp.get("prize", 0)) > 0:
		var prop_id := str(bp.get("proposerId", ""))
		var deal_accent := T.FRAME_MUTED
		var deal_av := {}
		if prop_id != "":
			deal_accent = PlayerColor.for_player(prop_id, players, human_id)
			var dep := _eng_player(prop_id)
			deal_av = {"is_me": prop_id == human_id, "personality": str(dep.get("personality", "")), "name": _nm(prop_id)}
		hl_grid.add_child(HighlightCard.make(
			"hl_big_deal", tr("가장 큰 협상"), T.money(int(bp["prize"])),
			"%s · %s · %s" % [T.bar_name(str(bp["barId"])), T.round_label(int(bp["round"])), tr("합의 성사")],
			deal_accent, deal_av, sc
		))

	# 3. 단속이 일어난 라운드 (game-wide metric clearly distinguished from per-player 단속 카드 사용)
	var total_rnds: int = summary.get("rounds", []).size()
	var rr: int = int(summary.get("raid_rounds_count", 0))
	hl_grid.add_child(HighlightCard.make(
		"hl_raid_count", tr("단속이 일어난 라운드"), tr("%d개 라운드") % rr,
		tr("전체 %d라운드 중 경찰 단속 발생") % total_rnds,
		T.RAID_RED.lightened(0.2), {}, sc
	))

	# 4. 나의 최고 라운드 (human -> gold)
	if human_id != "":
		var br := Stats.best_round(summary, human_id)
		hl_grid.add_child(HighlightCard.make(
			"hl_best_round", tr("나의 최고 라운드"),
			T.money_signed(int(br["gained"])) if int(br["gained"]) > 0 else "$0",
			T.round_label(int(br["round"])) if int(br["round"]) > 0 else tr("기록 없음"),
			T.GOLD, {"is_me": true, "name": _nm(human_id)}, sc
		))

		# Duel Record
		var me: Dictionary = summary["players"].get(human_id, {})
		var dw := int(me.get("duel_wins", 0))
		var dl := int(me.get("duels", 0)) - dw
		var duel_box := PanelContainer.new()
		duel_box.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL, T.FRAME_MUTED, 1, 6, Vector4(14, 10, 14, 10)))
		var dv := VBoxContainer.new()
		dv.add_theme_constant_override("separation", 3)
		duel_box.add_child(dv)
		dv.add_child(W.label(tr("나의 결투 전적 · %d승 %d패") % [dw, dl], int(round(maxf(15.0, 17.0 * sc))), T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
		dv.add_child(W.label(tr("제안 %d · 수락 %d · 결투 선언 %d") % [int(me.get("proposals", 0)), int(me.get("accepts", 0)), int(me.get("duel_calls", 0))], int(round(maxf(12.0, 13.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600))
		body.add_child(duel_box)

		# Owned Relics: RelicCard Grid
		if RelicManager.is_relic_mode(state):
			body.add_child(W.label(tr("나의 보유 유물"), int(round(maxf(14.0, 15.0 * sc))), T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
			var my_relics: Array = RelicManager.get_player_relics(state, human_id)
			if my_relics.is_empty():
				body.add_child(W.label(tr("가진 유물이 없어요."), int(round(maxf(13.0, 14.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500))
			else:
				var rgrid := GridContainer.new()
				rgrid.columns = 2
				rgrid.add_theme_constant_override("h_separation", 10)
				rgrid.add_theme_constant_override("v_separation", 8)
				rgrid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var total_trig := 0
				var total_earn := 0
				for item in my_relics:
					var rid := str(item.get("id", "")) if (item is Dictionary) else str(item)
					var rdef: Dictionary = RelicManager.get_definition(rid)
					if rdef.is_empty() and item is Dictionary:
						rdef = item
					var st := RelicManager.get_relic_stats(state, human_id, rid)
					var tc := int(st.get("triggers", 0))
					var ea := int(st.get("amount", 0))
					total_trig += tc
					total_earn += ea
					rgrid.add_child(RelicCard.make_summary_card(rdef, tc, ea, sc))
				body.add_child(rgrid)
				var tot_lbl := W.label(tr("합계: %d회 발동 · 누적 %s") % [total_trig, T.money_signed(total_earn)], int(round(maxf(13.0, 14.0 * sc))), T.OK if total_earn > 0 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700)
				body.add_child(tot_lbl)


## Tab 3 — 플레이어별 (Pinned Column Header + Uniform Row Structure + Expandable Breakdown)
func _build_players_tab(body: VBoxContainer, sc: float) -> void:
	_player_table_host = VBoxContainer.new()
	_player_table_host.add_theme_constant_override("separation", 4)
	_player_table_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_player_table_host)
	_rebuild_players_table(sc)


func _rebuild_players_table(sc: float) -> void:
	for c in _players_hdr_host.get_children():
		c.queue_free()
	for c in _player_table_host.get_children():
		c.queue_free()

	# Pinned Sortable Column Headers above Body ScrollContainer
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var col_specs := [
		["rank", tr("순위"), 64.0 * sc, HORIZONTAL_ALIGNMENT_CENTER, ""],
		["name", tr("플레이어"), 0.0, HORIZONTAL_ALIGNMENT_LEFT, ""],
		["money", tr("최종"), 114.0 * sc, HORIZONTAL_ALIGNMENT_RIGHT, ""],
		["duel_wins", tr("결투 승"), 68.0 * sc, HORIZONTAL_ALIGNMENT_CENTER, ""],
		["duel_losses", tr("결투 패"), 68.0 * sc, HORIZONTAL_ALIGNMENT_CENTER, ""],
		["raid_cards_used", tr("단속 사용"), 78.0 * sc, HORIZONTAL_ALIGNMENT_CENTER, tr("단속 카드 사용 횟수")],
		["solo_wins", tr("독점"), 60.0 * sc, HORIZONTAL_ALIGNMENT_CENTER, ""],
	]
	for cs in col_specs:
		var k: String = str(cs[0])
		var lbl_txt: String = str(cs[1]) + ((" ▼" if _sort_desc else " ▲") if _sort_key == k else "")
		var b := W.button(lbl_txt, "ghost", int(round(maxf(12.0, 13.0 * sc))), Vector2(float(cs[2]), 34.0))
		if str(cs[4]) != "":
			b.tooltip_text = str(cs[4])
		if float(cs[2]) <= 0.0:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			if _sort_key == k:
				_sort_desc = not _sort_desc
			else:
				_sort_key = k
				_sort_desc = (k != "rank" and k != "name")
			_rebuild_players_table(sc))
		hdr.add_child(b)
	_players_hdr_host.add_child(hdr)
	_players_hdr_host.add_child(W.rule(sc, 1))

	var rows := _ranked.duplicate()
	rows.sort_custom(func(a, b):
		var pa := str(a["playerId"])
		var pb := str(b["playerId"])
		var da: Dictionary = summary["players"].get(pa, {})
		var db: Dictionary = summary["players"].get(pb, {})
		var va := 0
		var vb := 0
		match _sort_key:
			"rank":
				va = int(a["rank"]); vb = int(b["rank"])
			"money":
				va = int(a["money"]); vb = int(b["money"])
			"duel_wins":
				va = int(da.get("duel_wins", 0)); vb = int(db.get("duel_wins", 0))
			"duel_losses":
				va = int(da.get("duels", 0)) - int(da.get("duel_wins", 0))
				vb = int(db.get("duels", 0)) - int(db.get("duel_wins", 0))
			"raid_cards_used":
				va = int(da.get("raid_cards_used", 0)); vb = int(db.get("raid_cards_used", 0))
			"solo_wins":
				va = int(da.get("solo_wins", 0)); vb = int(db.get("solo_wins", 0))
			"name":
				var na := _nm(pa); var nb := _nm(pb)
				return (na > nb) if _sort_desc else (na < nb)
		return (va > vb) if _sort_desc else (va < vb))

	var players: Array = state.get("players", [])
	for idx in range(rows.size()):
		var r: Dictionary = rows[idx]
		var pid := str(r["playerId"])
		var d: Dictionary = summary["players"].get(pid, {})
		var is_me := (pid == human_id)
		var is_exp := (_expanded_pid == pid)

		var row_btn := Button.new()
		row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
		row_btn.custom_minimum_size = Vector2(0, 48.0)
		var bg := T.WALNUT_HI if is_me else (T.BG_PANEL if idx % 2 == 0 else T.BG_PANEL)
		row_btn.add_theme_stylebox_override("normal", W.sb(bg, Color(T.GOLD, 0.5) if is_me else Color(0, 0, 0, 0), 1 if is_me else 0, 4, Vector4(8, 4, 8, 4)))
		row_btn.add_theme_stylebox_override("hover", W.sb(bg.lightened(0.08), T.FRAME_MUTED, 1, 4, Vector4(8, 4, 8, 4)))
		row_btn.add_theme_stylebox_override("focus", W.focus_ring(4, 3.0))
		row_btn.pressed.connect(func():
			_expanded_pid = "" if _expanded_pid == pid else pid
			_rebuild_players_table(sc))

		var hb := HBoxContainer.new()
		hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 8)
		row_btn.add_child(hb)

		var rk_txt := (tr("공동 %d위") if bool(r["tied"]) else tr("%d위")) % int(r["rank"])
		var rl := W.label(rk_txt, int(round(maxf(12.0, 13.0 * sc))), T.GOLD if int(r["rank"]) == 1 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		rl.custom_minimum_size = Vector2(64.0 * sc, 0)
		rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(rl)

		var name_cell := HBoxContainer.new()
		name_cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_cell.add_theme_constant_override("separation", 8)
		var av := _make_avatar(pid, int(round(32.0 * sc)))
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_cell.add_child(av)
		var nm := AutoFitLabel.new()
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.preferred_px = int(round(maxf(14.0, 15.0 * sc)))
		nm.min_px = 12
		nm.add_theme_color_override("font_color", PlayerColor.for_player(pid, players, human_id))
		nm.set_fit_text(_nm(pid) + _me_tag(pid))
		name_cell.add_child(nm)
		hb.add_child(name_cell)

		var ml := MoneyLabel.new()
		ml.custom_minimum_size = Vector2(114.0 * sc, 0)
		ml.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ml.preferred_px = int(round(maxf(14.0, 15.0 * sc)))
		ml.min_px = 12
		ml.set_money_value(int(r["money"]), MoneyLabel.Role.ACCENT if is_me else MoneyLabel.Role.BALANCE, false, false)
		hb.add_child(ml)

		var dw := int(d.get("duel_wins", 0))
		var dl := int(d.get("duels", 0)) - dw
		for pair in [[str(dw), 68.0 * sc], [str(dl), 68.0 * sc], [str(int(d.get("raid_cards_used", 0))), 78.0 * sc], [str(int(d.get("solo_wins", 0))), 60.0 * sc]]:
			var cl := W.label(str(pair[0]), int(round(maxf(13.0, 14.0 * sc))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
			cl.custom_minimum_size = Vector2(float(pair[1]), 0)
			cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(cl)

		_player_table_host.add_child(row_btn)

		if is_exp:
			var drawer := PanelContainer.new()
			drawer.add_theme_stylebox_override("panel", W.sb(T.INK, T.FRAME_MUTED, 1, 4, Vector4(12, 8, 12, 8)))
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 10)
			flow.add_theme_constant_override("v_separation", 4)
			for rnd in summary.get("rounds", []):
				var g_v := int(rnd.get("gained", {}).get(pid, 0))
				var r_lbl := "%s %s" % [T.round_label(int(rnd["round"])), T.money_signed(g_v, true) if g_v != 0 else "$0"]
				flow.add_child(W.label(r_lbl, int(round(maxf(12.0, 12.0 * sc))), T.OK if g_v > 0 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600))
			drawer.add_child(flow)
			_player_table_host.add_child(drawer)

	if _frame != null and is_instance_valid(_frame):
		_frame.refresh_layout()


func close() -> void:
	closed.emit()
	queue_free()

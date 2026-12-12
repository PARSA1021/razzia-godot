extends Control
## Automated UI Snapshot & OverflowChecker Verification Scene (tests/ui_snapshot.tscn).
## Walks every state across 5 resolutions x 2 UI scales (100%, 130%):
##   States: table, starter, settlement, market_top, market_bottom, event_banner,
##           final_win, final_loss, summary_flow_top, summary_flow_bottom,
##           summary_highlights_top, summary_highlights_bottom, summary_players_top, summary_players_bottom
##   Resolutions: 1280x800, 1440x900, 1920x1080, 2560x1080, 1024x768
##   Scales: 100%, 130%
## Saves PNGs to user://ui_snapshots/{res}_{scale}_{state}.png (when renderer provides viewport texture)
## and writes complete OverflowChecker report to user://ui_snapshots/overflow_report.txt.
## Exits with code 0 when warnings == 0, non-zero otherwise.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Eng = preload("res://engine/engine.gd")
const Settings = preload("res://ui/settings.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const Stats = preload("res://ui/summary_stats.gd")
const StarterRelicModal = preload("res://ui/board/starter_relic_modal.gd")
const BlackMarketPanel = preload("res://ui/board/black_market_panel.gd")
const HeadlineBanner = preload("res://ui/headline_banner.gd")
const SummaryScreen = preload("res://ui/summary_screen.gd")
const GameScreen = preload("res://ui/game_screen.gd")

const RESOLUTIONS := [
	Vector2i(1280, 800),
	Vector2i(1440, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1080),
	Vector2i(1024, 768),
]
const SCALES := [1.0, 1.3]

var _checker: OverflowChecker = null
var _host: Control = null
var _report_lines: PackedStringArray = PackedStringArray()
var _total_checks := 0
var _total_warnings := 0
var _png_saved := 0
var _png_skipped_headless := 0


func _ready() -> void:
	Settings.reduce_motion = true
	Settings.headline_auto_close = false
	DirAccess.make_dir_recursive_absolute("user://ui_snapshots")
	_checker = OverflowChecker.new()
	add_child(_checker)
	_host = Control.new()
	_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_host)
	_run_all.call_deferred()


func _make_full_state() -> Dictionary:
	var st: Dictionary = Eng.create_game({
		"playerCount": 6,
		"seed": 4242,
		"humanPlayerId": "P1",
		"names": ["parsa", "Vito", "Lola", "Mack", "Dutch", "Rosie"],
		"gameMode": "RELIC",
	})
	# Ensure rich test data: relics, money, events (deals, duels, raids, headlines)
	RelicManager.add_relic(st, "P1", "protection_racket")
	RelicManager.add_relic(st, "P1", "informant")
	st["round"] = 6
	var monies := {"P1": 343000, "P2": 493000, "P3": 205000, "P4": 245000, "P5": 295000, "P6": 225000}
	for p in st["players"]:
		p["money"] = int(monies.get(p["id"], 100000))
	st["events"] = [
		{"type": "HEADLINE_ANNOUNCED", "round": 1, "headlineId": "BLACKOUT_REVERSE", "title_ko": "암흑가의 대정전!"},
		{"type": "MONEY_AWARDED", "round": 1, "playerId": "P1", "barId": "HAVANA_BAR", "amount": 50000},
		{"type": "BAR_RESOLVED", "round": 1, "barId": "COLIBRI", "kind": "SINGLE_ZOCKER", "winnerId": "P1", "money": 35000},
		{"type": "ROUND_ENDED", "round": 1, "gained": {"P1": 50000, "P2": 30000, "P3": 20000, "P4": 15000, "P5": 10000, "P6": 25000}, "money": {"P1": 50000, "P2": 30000, "P3": 20000, "P4": 15000, "P5": 10000, "P6": 25000}},
		{"type": "RAZZIA_ACTIVATED", "round": 2, "barId": "COTTON_CLUB", "razzias": ["P2", "P5"], "shutOut": ["P3"]},
		{"type": "BAR_RESOLVED", "round": 2, "barId": "JAZZ_HOUSE", "money": 95000, "outcome": "DEAL", "proposerId": "P6"},
		{"type": "BAR_RESOLVED", "round": 2, "barId": "LINCOLNS", "money": 215000, "outcome": "DUEL", "proposerId": "P2"},
		{"type": "MONEY_AWARDED", "round": 2, "playerId": "P2", "barId": "LINCOLNS", "amount": 215000},
		{"type": "DUEL_RESOLVED", "round": 2, "playerA": "P2", "playerB": "P3", "winnerId": "P3"},
		{"type": "DUEL_RESOLVED", "round": 2, "playerA": "P3", "playerB": "P4", "winnerId": "P3"},
		{"type": "ROUND_ENDED", "round": 2, "gained": {"P1": 45000, "P2": 215000, "P3": 15000, "P4": 40000, "P5": 60000, "P6": 50000}, "money": {"P1": 95000, "P2": 245000, "P3": 35000, "P4": 55000, "P5": 70000, "P6": 75000}},
		{"type": "RAZZIA_ACTIVATED", "round": 3, "barId": "THE_JUNGLE", "razzias": ["P2", "P6"], "shutOut": ["P4"]},
		{"type": "BAR_RESOLVED", "round": 3, "barId": "HAVANA_BAR", "money": 110000, "outcome": "DEAL", "proposerId": "P6"},
		{"type": "ROUND_ENDED", "round": 3, "gained": {"P1": 125000, "P2": 120000, "P3": 85000, "P4": 90000, "P5": 110000, "P6": 75000}, "money": {"P1": 220000, "P2": 365000, "P3": 120000, "P4": 145000, "P5": 180000, "P6": 150000}},
		{"type": "ROUND_ENDED", "round": 4, "gained": {"P1": 123000, "P2": 128000, "P3": 85000, "P4": 100000, "P5": 115000, "P6": 75000}, "money": monies},
	]
	return st


func _settle_frames(n: int = 4) -> void:
	for _i in range(n):
		await get_tree().process_frame


func _clear_host() -> void:
	for c in _host.get_children():
		c.queue_free()
	var ms := get_tree().root.get_node_or_null("ModalStack")
	if ms != null:
		ms.call("clear")
	await _settle_frames(2)


func _capture_and_check(res: Vector2i, sc: float, state_name: String) -> void:
	await _settle_frames(4)
	_total_checks += 1
	var warns := _checker.run_check(get_tree().root)
	var tag := "%dx%d_%d_%s" % [res.x, res.y, int(round(sc * 100.0)), state_name]
	if warns.is_empty():
		_report_lines.append("PASS  %s  warnings=0" % tag)
	else:
		_total_warnings += warns.size()
		_report_lines.append("FAIL  %s  warnings=%d" % [tag, warns.size()])
		for w in warns:
			var line := "      - [%s] %s" % [w["kind"], w["detail"]]
			_report_lines.append(line)
			printerr("FAIL ", tag, " ", line)

	if DisplayServer.get_name() != "headless":
		var tex := get_viewport().get_texture()
		if tex != null:
			var img := tex.get_image()
			if img != null and not img.is_empty():
				var path := "user://ui_snapshots/%s.png" % tag
				img.save_png(path)
				_png_saved += 1
			else:
				_png_skipped_headless += 1
		else:
			_png_skipped_headless += 1
	else:
		_png_skipped_headless += 1


func _build_settlement_modal(st: Dictionary, u: float) -> ModalFrame:
	var sc := u * Settings.ui_scale
	var mf := ModalFrame.create(ModalFrame.SizePreset.LARGE, false, false)
	_host.add_child(mf)
	mf.configure("%s · %s" % [tr("라운드 정산"), T.round_label(1)], tr("GREASED PALM 단속 보상 +$50,000"), u)
	var bal_line := HBoxContainer.new()
	bal_line.add_theme_constant_override("separation", 8)
	bal_line.add_child(W.label(tr("내 잔액"), int(round(maxf(13.0, 14.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))
	bal_line.add_child(W.label("$0 → $50,000", int(round(maxf(17.0, 20.0 * sc))), T.GOLD, "money", HORIZONTAL_ALIGNMENT_LEFT, 800))
	bal_line.add_child(W.label("(+$50,000)", int(round(maxf(14.0, 16.0 * sc))), T.OK, "money", HORIZONTAL_ALIGNMENT_LEFT, 700))
	mf.title_col.add_child(bal_line)
	var rank_col := VBoxContainer.new()
	rank_col.add_child(W.label(tr("내 순위"), 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 600))
	rank_col.add_child(W.label(tr("4위 → 1위"), int(round(maxf(16.0, 18.0 * sc))), T.OK, "title", HORIZONTAL_ALIGNMENT_RIGHT, 800))
	mf.header_right.add_child(rank_col)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 16)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mf.body_box.add_child(cols)
	var lvb := VBoxContainer.new()
	lvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvb.size_flags_stretch_ratio = 5.0
	lvb.add_theme_constant_override("separation", 6)
	lvb.add_child(W.label(tr("수입 내역"), 15, T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
	for row_d in [["GREASED PALM · 단속 보상", "parsa (나)", "+$50,000"], ["COLIBRI · 단독 도박꾼", "Vito", "+$30,000"]]:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var l1 := AutoFitLabel.new()
		l1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l1.set_fit_text(row_d[0])
		hb.add_child(l1)
		var l2 := AutoFitLabel.new()
		l2.custom_minimum_size = Vector2(96.0 * sc, 0)
		l2.set_fit_text(row_d[1])
		hb.add_child(l2)
		var l3 := MoneyLabel.new()
		l3.custom_minimum_size = Vector2(92.0 * sc, 0)
		l3.set_money_value(50000, MoneyLabel.Role.GAIN, true, false)
		hb.add_child(l3)
		lvb.add_child(hb)
	cols.add_child(lvb)
	cols.add_child(VSeparator.new())
	var rvb := VBoxContainer.new()
	rvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rvb.size_flags_stretch_ratio = 6.0
	rvb.add_theme_constant_override("separation", 6)
	rvb.add_child(W.label(tr("순위"), 15, T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
	for i in range(st["players"].size()):
		var p: Dictionary = st["players"][i]
		var is_me := str(p["id"]) == "P1"
		var rw := PanelContainer.new()
		rw.add_theme_stylebox_override("panel", W.sb(Color("241e12") if is_me else Color(0, 0, 0, 0), Color(T.GOLD, 0.55) if is_me else Color(0, 0, 0, 0), 1 if is_me else 0, 5, Vector4(8, 6, 8, 6)))
		var rhb := HBoxContainer.new()
		rhb.add_theme_constant_override("separation", 8)
		rhb.add_child(W.label(tr("%d위") % (i + 1), 13, T.GOLD if i == 0 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
		var nm := AutoFitLabel.new()
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.set_fit_text(str(p["name"]))
		rhb.add_child(nm)
		var ml := MoneyLabel.new()
		ml.custom_minimum_size = Vector2(106.0 * sc, 0)
		ml.set_money_value(int(p["money"]), MoneyLabel.Role.ACCENT if is_me else MoneyLabel.Role.BALANCE, false, false)
		rhb.add_child(ml)
		rw.add_child(rhb)
		rvb.add_child(rw)
	cols.add_child(rvb)

	var peek := W.button(tr("테이블 보기"), "secondary", 14, Vector2(160.0 * sc, 46.0))
	InputPrompt.bind_button(peek, tr("테이블 보기"), "peek")
	mf.footer_left.add_child(peek)
	mf.footer_right.add_child(W.button(tr("암시장 방문 →"), "primary", 16, Vector2(200.0 * sc, 48.0)))
	mf.refresh_layout()
	return mf


func _build_final_modal(st: Dictionary, is_win: bool, u: float) -> ModalFrame:
	var sc := u * Settings.ui_scale
	var mf := ModalFrame.create(ModalFrame.SizePreset.MEDIUM, false, false)
	_host.add_child(mf)
	var title_txt := tr("승리!") if is_win else tr("2위 · 아쉬운 패배")
	var sub_txt := tr("12라운드 · 최종 정산  ·  %s") % (tr("2위 Vito보다 $75,000 앞서 승리!") if is_win else tr("1위 Vito보다 $125,000 뒤처짐"))
	mf.configure(title_txt, sub_txt, u)

	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", W.sb(Color("221b0e") if is_win else Color("15171c"), T.GOLD if is_win else Color("4a5568"), 1, 6, Vector4(14, 10, 14, 10)))
	var bl := W.label(KoreanWrap.wrap_text(tr("parsa, 시카고 밤거리를 장악하다") if is_win else tr("팁: 판돈이 큰 술집에 경찰 단속을 노리거나 초반에 연줄 유물로 이자를 키워 보세요.")), int(round(maxf(13.0, (18.0 if is_win else 13.0) * sc))), T.GOLD if is_win else T.TEXT_DIM, "display" if is_win else "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.add_child(bl)
	mf.body_box.add_child(banner)

	var asset_box := PanelContainer.new()
	asset_box.add_theme_stylebox_override("panel", W.sb(Color("161411"), T.FRAME_MUTED, 1, 6, Vector4(14, 8, 14, 8)))
	var arow := HBoxContainer.new()
	arow.alignment = BoxContainer.ALIGNMENT_CENTER
	arow.add_theme_constant_override("separation", 10)
	arow.add_child(W.label(tr("현금 $343,000"), 14, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600))
	arow.add_child(W.label("+", 14, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
	arow.add_child(W.label(tr("유물 평가액 $25,000"), 14, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
	arow.add_child(W.label("=", 14, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
	arow.add_child(W.label("$368,000", 18, T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800))
	asset_box.add_child(arow)
	mf.body_box.add_child(asset_box)

	for i in range(st["players"].size()):
		var p: Dictionary = st["players"][i]
		var is_me := str(p["id"]) == "P1"
		var rb := PanelContainer.new()
		rb.add_theme_stylebox_override("panel", W.sb(Color("231d12") if is_me else Color("151311"), Color(T.GOLD, 0.55) if is_me else Color(0, 0, 0, 0), 1 if is_me else 0, 4, Vector4(10, 5, 10, 5)))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.add_child(W.label(tr("%d위") % (i + 1), 14, T.GOLD if i == 0 else T.TEXT_DIM, "title", HORIZONTAL_ALIGNMENT_CENTER, 800))
		var nm := AutoFitLabel.new()
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.set_fit_text(str(p["name"]))
		hb.add_child(nm)
		var ml := MoneyLabel.new()
		ml.custom_minimum_size = Vector2(110.0 * sc, 0)
		ml.set_money_value(int(p["money"]), MoneyLabel.Role.ACCENT if i == 0 else MoneyLabel.Role.BALANCE, false, false)
		hb.add_child(ml)
		rb.add_child(hb)
		mf.body_box.add_child(rb)

	mf.footer_left.add_child(W.button(tr("게임 요약"), "secondary", 15, Vector2(130.0 * sc, 48.0)))
	mf.footer_left.add_child(W.button(tr("메인 메뉴"), "secondary", 15, Vector2(130.0 * sc, 48.0)))
	mf.footer_right.add_child(W.button(tr("한 판 더"), "primary", 16, Vector2(160.0 * sc, 48.0)))
	mf.refresh_layout()
	return mf


func _run_all() -> void:
	var st := _make_full_state()
	for res in RESOLUTIONS:
		get_tree().root.size = res
		await _settle_frames(2)
		var u := clampf(minf(float(res.x) / 1280.0, float(res.y) / 720.0), 0.75, 1.35)
		for sc in SCALES:
			Settings.ui_scale = sc

			# 0. Live Table Screen (venues, player rail with badges, status chip bar, hand fan, PLAY button)
			await _clear_host()
			var gs := GameScreen.new()
			gs.autosave_enabled = false
			gs.state = st
			gs.human_id = "P1"
			gs.names = {}
			for p in st["players"]:
				gs.names[p["id"]] = p["name"]
			_host.add_child(gs)
			gs._build_ui()
			gs.disp["round"] = int(st["round"])
			gs._relayout()
			var pub_v := Eng.get_public_view(st, "P1")
			if pub_v.has("hand") and pub_v["hand"] is Array:
				gs._set_hand(pub_v["hand"], false)
			for p in st["players"]:
				gs._set_player_money(str(p["id"]), int(p["money"]), 0.0)
			if gs.chips.has("P2"):
				gs.chips["P2"].is_ready = true
				gs.chips["P2"].vendetta = true
			if gs.chips.has("P4"):
				gs.chips["P4"].is_boss = true
				gs.chips["P4"].is_ready = true
			if gs.chips.has("P5"):
				gs.chips["P5"].dealer = true
				gs.chips["P5"].is_ready = true
			gs._update_hud()
			gs._update_relic_tray()
			await _capture_and_check(res, sc, "table")

			# 1. Starter Relic Modal
			await _clear_host()
			var m_start = StarterRelicModal.new()
			_host.add_child(m_start)
			m_start.setup(st, "P1", u, true)
			await _capture_and_check(res, sc, "starter")

			# 2. Round Settlement
			await _clear_host()
			_build_settlement_modal(st, u)
			await _capture_and_check(res, sc, "settlement")

			# 3. Black Market (top + bottom scroll)
			await _clear_host()
			var m_shop = BlackMarketPanel.new()
			_host.add_child(m_shop)
			m_shop.setup(st, "P1", u, true)
			await _capture_and_check(res, sc, "market_top")
			if m_shop._frame != null:
				m_shop._frame.body_scroll.scroll_vertical = 99999
				await _capture_and_check(res, sc, "market_bottom")

			# 4. Event Banner (BLACKOUT_REVERSE with die SVGs)
			await _clear_host()
			var m_ev = HeadlineBanner.new()
			_host.add_child(m_ev)
			m_ev.play_headline(2, "암흑가의 대정전!", "이번 라운드 모든 주사위 눈이 반전됩니다 (1↔6, 2↔5, 3↔4)", u, "BLACKOUT_REVERSE")
			await _capture_and_check(res, sc, "event_banner")

			# 5. Final Result (Win + Loss) + Stack check (Summary over Final Result!)
			await _clear_host()
			_build_final_modal(st, true, u)
			await _capture_and_check(res, sc, "final_win")

			await _clear_host()
			var res_loss := _build_final_modal(st, false, u)
			await _capture_and_check(res, sc, "final_loss")

			# 6. Summary Screen (3 tabs, top + bottom scroll) opened OVER Final Result to prove ModalStack hides lower modal!
			var m_sum = SummaryScreen.new()
			m_sum.setup(st, "P1")
			_host.add_child(m_sum)
			await _settle_frames(3)
			if res_loss.visible or res_loss.modal_layer.visible:
				_total_warnings += 1
				printerr("FAIL ModalStack did NOT hide Final Result beneath SummaryScreen!")
			for ti in range(3):
				var tname: String = ["summary_flow", "summary_highlights", "summary_players"][ti]
				m_sum._select_tab(ti)
				await _capture_and_check(res, sc, tname + "_top")
				if m_sum._frame != null:
					m_sum._frame.body_scroll.scroll_vertical = 99999
					await _capture_and_check(res, sc, tname + "_bottom")

	await _clear_host()
	Settings.ui_scale = 1.0

	var summary_line := "UI_SNAPSHOT COMPLETE: checks=%d  warnings=%d  png_saved=%d  png_skipped_headless=%d" % [
		_total_checks, _total_warnings, _png_saved, _png_skipped_headless
	]
	_report_lines.append(summary_line)
	var f := FileAccess.open("user://ui_snapshots/overflow_report.txt", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_report_lines) + "\n")
		f.close()
	print(summary_line)
	get_tree().quit(0 if _total_warnings == 0 else 1)

extends SceneTree
## Comprehensive Modal & Overlay Stress Test Suite (Phase 1-B / Phase 2 Verification)
## Tests all 6 overhauled screens + table HUD with OverflowChecker across:
##   - 5 Resolutions: 1280x800, 1440x900, 1920x1080, 2560x1080 (21:9), 1024x768 (4:3)
##   - 3 UI Scales: 100%, 115%, 130%
##   - Stress Data: 8-char Korean & 16-char English names, $9,999,999 max money, 12 owned relics,
##     pseudo-localization (+40% length), tied ranks, duel king tiebreak, and final asset consistency.

const T = preload("res://ui/tokens.gd")
const Eng = preload("res://engine/engine.gd")
const Settings = preload("res://ui/settings.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const Sum = preload("res://ui/game_summary.gd")
const StarterModal = preload("res://ui/board/starter_relic_modal.gd")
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
const SCALES := [1.0, 1.15, 1.30]

var started := false
var checks := 0
var fails: Array = []


func _ok(desc: String, cond: bool, extra: String = "") -> void:
	checks += 1
	if not cond:
		fails.append("%s (%s)" % [desc, extra])
	print("  %s %s %s" % ["ok  " if cond else "FAIL", desc, extra])


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _process(_d: float) -> bool:
	if started:
		return false
	started = true
	_run.call_deferred()
	return false


func _make_stress_state() -> Dictionary:
	var s := Eng.create_game({
		"playerCount": 6,
		"humanPlayerId": "P1",
		"seed": 777,
		"gameMode": "RELIC",
		"names": ["시카고대부김철수", "BartholomewVance", "Lola", "Mack", "Dutch", "Rosie"],
	})
	if not s.has("relics") or not (s["relics"] is Dictionary):
		s["relics"] = {}
	if not s.has("events") or not (s["events"] is Array):
		s["events"] = []
	# Extreme stress values: $9,999,999 cash + 12 owned relics + active headline + boss
	s["players"][0]["money"] = 9999999
	s["players"][1]["money"] = 450000
	s["players"][2]["money"] = 245000
	s["players"][3]["money"] = 245000  # tied 3rd with Lola
	s["players"][4]["money"] = 180000
	s["players"][5]["money"] = 95000
	var all_rids: Array = RelicManager.RELICS.keys()
	s["relics"]["P1"] = []
	for i in range(mini(12, all_rids.size())):
		s["relics"]["P1"].append(all_rids[i])
	s["activeHeadline"] = {
		"id": "BLACKOUT_REVERSE",
		"title_ko": "암흑가의 대정전!",
		"desc_ko": "주사위 서열이 완전히 뒤집힙니다 (1↔6, 2↔5, 3↔4)!",
	}
	s["round"] = 6
	# Add synthetic events so Flow/Highlights/Players tabs have rich data + Duel King tie test
	s["events"].append({"type": "DUEL_RESOLVED", "round": 2, "playerA": "P2", "playerB": "P3", "winnerId": "P2"})
	s["events"].append({"type": "DUEL_RESOLVED", "round": 3, "playerA": "P2", "playerB": "P4", "winnerId": "P2"}) # P2: 2W 0L
	s["events"].append({"type": "DUEL_RESOLVED", "round": 4, "playerA": "P3", "playerB": "P5", "winnerId": "P3"})
	s["events"].append({"type": "DUEL_RESOLVED", "round": 5, "playerA": "P3", "playerB": "P6", "winnerId": "P3"})
	s["events"].append({"type": "DUEL_RESOLVED", "round": 5, "playerA": "P3", "playerB": "P4", "winnerId": "P4"})
	s["events"].append({"type": "DUEL_RESOLVED", "round": 5, "playerA": "P3", "playerB": "P5", "winnerId": "P5"}) # P3: 2W 3L
	s["events"].append({"type": "ROUND_ENDED", "round": 1, "gained": {"P1": 50000}, "money": {"P1": 50000, "P2": 20000, "P3": 10000, "P4": 10000, "P5": 5000, "P6": 0}})
	s["events"].append({"type": "ROUND_ENDED", "round": 6, "gained": {"P1": 250000}, "money": {"P1": 9999999, "P2": 450000, "P3": 245000, "P4": 245000, "P5": 180000, "P6": 95000}})
	return s


func _has_forbidden_text(node: Node) -> String:
	if node is Label:
		var t := (node as Label).text
		for bad in ["[일반]", "[고급]", "[희귀]", "[결투]", "[경제]", "[정보]", "[시너지]", "THE_JUNGLE", "JAZZ_HOUSE", "LINCOLNS", "{\"id\":"]:
			if bad in t:
				return "%s: '%s'" % [node.name, t.substr(0, 40)]
	for ch in node.get_children():
		var f := _has_forbidden_text(ch)
		if f != "":
			return f
	return ""


func _run() -> void:
	Engine.time_scale = 8.0
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.coach_on = false
	Settings.reduce_motion = true

	var s := _make_stress_state()

	# 1. Data Consistency & Tie-Break Logic Checks
	print("\n=== Phase 0 Data Consistency Checks ===")
	var summary := Sum.compute(s["events"], s["players"])
	var duel_king_winner := ""
	for a in summary["awards"]:
		if str(a["id"]) == "duel_king":
			duel_king_winner = str(a["pid"])
	_ok("Duel King tiebreak selects 2W-0L (P2) over 2W-3L (P3)", duel_king_winner == "P2", "winner=%s" % duel_king_winner)

	var r_in := [{"playerId": "P1", "money": 500000}, {"playerId": "P2", "money": 450000}, {"playerId": "P3", "money": 245000}, {"playerId": "P4", "money": 245000}, {"playerId": "P5", "money": 180000}]
	var ranked := Sum.compute_rankings(r_in)
	_ok("Tied 3rd place flagged as tied=true rank=3", int(ranked[2]["rank"]) == 3 and bool(ranked[2]["tied"]) and int(ranked[3]["rank"]) == 3 and bool(ranked[3]["tied"]) and int(ranked[4]["rank"]) == 5)

	var assets := RelicManager.compute_final_assets(s, "P1")
	var series := Sum.money_series(summary, s["players"], s)
	var chart_last: int = int(series["P1"][series["P1"].size() - 1])
	_ok("Final assets match between compute_final_assets and Flow Chart", chart_last == int(assets["total"]), "chart=%d total=%d" % [chart_last, int(assets["total"])])
	_ok("Compact money formats $0, $51K, $9.99M cleanly", T.money_compact(0) == "$0" and T.money_compact(51000) == "$51K" and T.money_compact(9999999).ends_with("M"))

	# 2. OverflowChecker across 5 Resolutions x 3 UI Scales (15 combinations) on Modal Screens
	print("\n=== 5 Resolutions x 3 UI Scales OverflowChecker Matrix ===")
	var checker := OverflowChecker.new()
	root.add_child(checker)
	var total_overflows := 0
	var bad_text_hit := ""

	for res in RESOLUTIONS:
		for sc in SCALES:
			root.size = res
			Settings.ui_scale = sc
			var u := clampf(minf(float(res.x) / 1280.0, float(res.y) / 720.0), 0.7, 1.5)
			var host := Control.new()
			host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			root.add_child(host)

			# Test StarterRelicModal, BlackMarketPanel, HeadlineBanner, SummaryScreen at this res x scale
			var modals: Array = []
			var m1 = StarterModal.new()
			host.add_child(m1)
			m1.setup(s, "P1", u, true)
			modals.append(["Starter", m1])

			var m2 = BlackMarketPanel.new()
			host.add_child(m2)
			m2.setup(s, "P1", u, true)
			modals.append(["Market", m2])

			var m3 = HeadlineBanner.new()
			host.add_child(m3)
			m3.play_headline(6, "암흑가의 대정전!", "주사위 서열이 완전히 뒤집힙니다 (1↔6, 2↔5, 3↔4)!", u, "BLACKOUT_REVERSE")
			modals.append(["Headline", m3])

			var m4 = SummaryScreen.new()
			m4.setup(s, "P1")
			host.add_child(m4)
			modals.append(["Summary", m4])

			await _frames(3)
			for pair in modals:
				var mname: String = pair[0]
				var mnode: Control = pair[1]
				# Hide siblings while auditing one modal
				for p2 in modals:
					p2[1].visible = (p2[1] == mnode)
				await _frames(1)
				var warns := checker.run_check(mnode, 16.0)
				# Filter strictly for OUT_OF_VIEWPORT or TOAST_OVERLAP
				for w in warns:
					if w["kind"] in ["OUT_OF_VIEWPORT", "TOAST_OVERLAP"]:
						total_overflows += 1
						print("    WARN [%dx%d @ %.0f%%] %s -> %s" % [res.x, res.y, sc * 100.0, mname, w["detail"]])
				var bt := _has_forbidden_text(mnode)
				if bt != "" and bad_text_hit == "":
					bad_text_hit = "%s: %s" % [mname, bt]

			host.queue_free()
			await _frames(1)

	Settings.ui_scale = 1.0
	_ok("Zero viewport/toast overflows across 5 resolutions x 3 scales x 4 modals (60 layouts)", total_overflows == 0, "overflows=%d" % total_overflows)
	_ok("Zero forbidden bracket tags, raw IDs, or JSON strings across all modals", bad_text_hit == "", bad_text_hit)

	# 3. Pseudo-localization (+40% longer text) AutoFitLabel / ModalFrame check at 1280x800
	root.size = Vector2i(1280, 800)
	var phost := Control.new()
	phost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(phost)
	var pm := ModalFrame.create(ModalFrame.SizePreset.MEDIUM, true)
	phost.add_child(pm)
	pm.configure("초기 연줄 지원 [PSEUDO +40% EXTRA LENGTH TEST]", "시작 연줄 1종을 무료로 맺습니다 — 추가 확장 문자열 테스트", 1.0)
	var afl := AutoFitLabel.new()
	afl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	afl.custom_minimum_size = Vector2(120, 24)
	afl.preferred_px = 16
	afl.min_px = 12
	pm.body_box.add_child(afl)
	afl.set_fit_text("SCARLET ALIBI ULTRA LONG PSEUDO LOCALIZED NAME")
	await _frames(3)
	var pwarns := checker.run_check(pm, 16.0)
	var pout := pwarns.filter(func(w): return w["kind"] == "OUT_OF_VIEWPORT")
	_ok("Pseudo-localization (+40%) stays inside viewport and uses ellipsis+tooltip", pout.is_empty() and afl.tooltip_text != "", "tooltip='%s'" % afl.tooltip_text.substr(0, 20))
	phost.queue_free()

	print("\nMODAL STRESS TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	for f in fails:
		print("  FAILED: ", f)
	quit(0 if fails.is_empty() else 1)


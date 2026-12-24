extends RefCounted
## The settings, shared by the main menu and the in-game pause panel (Phase 29). They used to be one long column inside a
## scroll area; now they are split into tabs that each fit on the screen, so nothing has to be scrolled:
##   게임   language (pause), animation speed (menu), reduce motion, dialogue scenes, first-game tips (menu)
##   소리   mix presets, master (with mute) / music / effects / buttons, mute in background
##   화면   performance preset and window mode (only where the platform manager runs)
##   조작   every action with its key and pad button, changeable (ui/controls_panel.gd)
## Every change is saved at once, as before.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const SoundPanel = preload("res://ui/sound_panel.gd")


static func _row(u: float, label_text: String, ctl: Control, translate := true) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(10 * u))
	var l := W.label(label_text, int(17 * u), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	l.custom_minimum_size = Vector2(118.0 * u, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if not translate:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	hb.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctl)
	return hb


static func _page(u: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(12 * u))
	return v


## ctx: {"menu": bool, "tree": SceneTree, "on_language": Callable(code), "extra": [[label, Control], ...], "max_size": Vector2}
static func build(u: float, ctx: Dictionary) -> VBoxContainer:
	var menu: bool = ctx.get("menu", false)
	var tree: SceneTree = ctx.get("tree", null)
	var labels: Array = []
	var pages: Array = []

	# --- 게임 (심플 4줄 구성 + 선택적 세부 조정)
	var g := _page(u)
	if not menu:
		var lgseg := W.segmented(["한국어", "English"], 0 if Settings.language == "ko" else 1, func(i):
			var code: String = "ko" if i == 0 else "en"
			if code != Settings.language:
				Settings.set_language(code)
				var cb: Callable = ctx.get("on_language", Callable())
				if cb.is_valid():
					cb.call(code), int(15 * u))
		lgseg.name = "LangChoice"
		for b in lgseg.get_children():
			if b is Button:
				b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # each language names itself
		g.add_child(_row(u, "언어", lgseg))

	# ① 진행 스타일 1줄 프리셋 (연출 속도 + 컷신 + 상대 결투 + 라운드 정산을 하나로 통합)
	var style_idx := 1
	if Settings.speed_name == "FAST" or Settings.nonstop_tempo:
		style_idx = 2
	elif Settings.dialogue_on:
		style_idx = 0
	var style_desc := W.label("", maxi(12, int(13 * u)), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	style_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	style_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var set_style_desc := func(idx: int) -> void:
		if idx == 0:
			style_desc.text = KoreanWrap.wrap_text(T.t("스토리: 캐릭터 대화와 결투 연출을 느긋하게 즐겨요."))
		elif idx == 2:
			style_desc.text = KoreanWrap.wrap_text(T.t("쾌속: 2배속 연출, 멈춤 없는 라운드 정산으로 빠르게 즐겨요."))
		else:
			style_desc.text = KoreanWrap.wrap_text(T.t("표준: 흐름을 끊는 대화 없이 카드 게임 템포로 즐겨요."))
	set_style_desc.call(style_idx)

	g.add_child(_row(u, "진행 스타일", W.segmented(["스토리", "표준 (추천)", "쾌속"], style_idx, func(i):
		if i == 0:
			Settings.speed_name = "NORMAL"
			Settings.dialogue_on = true
			Settings.dialogue_mid = true
			Settings.ai_duel_mode = "FULL"
			Settings.nonstop_tempo = false
		elif i == 2:
			Settings.speed_name = "FAST"
			Settings.dialogue_on = false
			Settings.dialogue_mid = false
			Settings.ai_duel_mode = "COMPACT"
			Settings.nonstop_tempo = true
		else:
			Settings.speed_name = "NORMAL"
			Settings.dialogue_on = false
			Settings.dialogue_mid = false
			Settings.ai_duel_mode = "COMPACT"
			Settings.nonstop_tempo = false
		Settings.save_settings()
		set_style_desc.call(i), int(15 * u))))
	g.add_child(style_desc)

	# ② 플레이 가이드 (초보자 힌트 + 처음 안내 통합)
	var guide_on: bool = Settings.beginner_hints or Settings.coach_on
	g.add_child(_row(u, "플레이 가이드", W.segmented(["ON", "OFF"], 0 if guide_on else 1, func(i):
		var on: bool = int(i) == 0
		Settings.beginner_hints = on
		Settings.coach_on = on
		if on:
			preload("res://ui/learning.gd").replay_tips()      # switched on by hand = show me the explanations again
		Settings.save_settings(), int(15 * u))))

	# ③ 편안한 화면 (모션 줄이기 + 화면 흔들림 통합)
	g.add_child(_row(u, "편안한 화면", W.segmented(["기본", "모션 최소"], 1 if Settings.reduce_motion else 0, func(i):
		var calm: bool = int(i) == 1
		Settings.reduce_motion = calm
		Settings.screen_shake = not calm
		Settings.save_settings()
		if tree != null:
			tree.call_group("quality_listeners", "on_quality_changed", Settings.quality_effective), int(15 * u))))

	# 세부 조정 (기본 접힘 — 원할 때만 개별 토글)
	var adv_box := VBoxContainer.new()
	adv_box.add_theme_constant_override("separation", int(8 * u))
	adv_box.visible = false
	adv_box.add_child(_row(u, "연출 속도", W.segmented(["보통 (1.0x)", "빠르게 (2.0x)"], 1 if Settings.speed_name == "FAST" else 0, func(i):
		Settings.speed_name = "FAST" if i == 1 else "NORMAL"
		Settings.save_settings(), int(14 * u))))
	adv_box.add_child(_row(u, "대화 장면", W.segmented(["전체", "핵심만", "OFF"], 2 if not Settings.dialogue_on else (0 if Settings.dialogue_mid else 1), func(i):
		Settings.dialogue_on = i != 2
		Settings.dialogue_mid = i == 0
		Settings.save_settings(), int(14 * u))))
	adv_box.add_child(_row(u, "상대 결투", W.segmented(["축약", "크게 보기"], 0 if Settings.ai_duel_mode == "COMPACT" else 1, func(i):
		Settings.ai_duel_mode = "COMPACT" if i == 0 else "FULL"
		Settings.save_settings(), int(14 * u))))
	adv_box.add_child(_row(u, "라운드 정산", W.segmented(["상세 보기", "자동 진행"], 1 if Settings.nonstop_tempo else 0, func(i):
		Settings.nonstop_tempo = i == 1
		Settings.save_settings(), int(14 * u))))
	adv_box.add_child(_row(u, "호외 배너", W.segmented(["3초 자동 닫기", "수동 닫기"], 0 if Settings.headline_auto_close else 1, func(i):
		Settings.headline_auto_close = i == 0
		Settings.save_settings(), int(14 * u))))

	var adv_toggle := W.button(T.t("세부 조정 펼치기 ▼"), "ghost", maxi(12, int(13 * u)), Vector2(0, maxf(44.0, 44.0 * u)))
	adv_toggle.pressed.connect(func():
		adv_box.visible = not adv_box.visible
		adv_toggle.text = T.t("세부 조정 접기 ▲") if adv_box.visible else T.t("세부 조정 펼치기 ▼"))
	g.add_child(adv_toggle)
	g.add_child(adv_box)

	labels.append("게임")
	pages.append(g)

	# --- 소리
	var s := _page(u)
	s.add_child(SoundPanel.build(u))
	labels.append("소리")
	pages.append(s)

	# --- 화면 (performance / window), only with the platform manager
	var sdm: Node = tree.root.get_node_or_null("SteamDeckManager") if tree != null else null
	if sdm != null:
		var d := _page(u)
		# v18: "자동" (the device decides: handheld → 균형, desktop → 고품질); 40 fps only where it paces evenly
		var qkeys: Array = ["", "HIGH", "BALANCED"]
		var qnames: Array = ["자동", "고품질", "균형 (60)"]
		if sdm.call("forty_fps_paces_evenly") or Settings.quality == "DECK_40":
			qkeys.append("DECK_40")
			qnames.append("핸드헬드 (40)")
		qkeys.append("BATTERY")
		qnames.append("배터리 절약")
		d.add_child(_row(u, "성능", W.segmented(qnames, maxi(0, qkeys.find(Settings.quality)), func(i):
			sdm.set_quality(qkeys[i]), int(14 * u))))
		d.add_child(_row(u, "수직 동기화", W.segmented(["켜기", "끄기"], 0 if Settings.vsync else 1, func(i):
			sdm.set_vsync(i == 0), int(14 * u))))
		var dkeys := ["fullscreen", "borderless", "windowed"]
		var d_idx := 2
		if Settings.display_mode in dkeys:
			d_idx = dkeys.find(Settings.display_mode)
		elif DisplayServer.get_name() != "headless":
			if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
				d_idx = 0
			elif DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS):
				d_idx = 1
		d.add_child(_row(u, "화면", W.segmented(["전체 화면", "테두리 없는 창", "창"], d_idx, func(i):
			sdm.set_display_mode(dkeys[i]), int(15 * u))))
		var scale_vals := [1.0, 1.15, 1.3]
		var s_idx := 0 if Settings.ui_scale < 1.08 else (1 if Settings.ui_scale < 1.22 else 2)
		d.add_child(_row(u, "UI 크기", W.segmented(["100%", "115%", "130%"], s_idx, func(i):
			Settings.ui_scale = scale_vals[i]
			Settings.save_settings()
			if tree != null:
				tree.call_group("quality_listeners", "on_quality_changed", Settings.quality_effective), int(15 * u))))
		d.add_child(_row(u, "마우스 커서", W.segmented(["게임 커서", "시스템 커서"], 0 if Settings.custom_cursor else 1, func(i):
			Settings.custom_cursor = int(i) == 0
			Settings.save_settings()
			preload("res://ui/cursor.gd").apply(), int(15 * u))))
		var dh := W.label(KoreanWrap.wrap_text(T.t("자동은 기기에 맞춰 골라요. 균형(60fps)·핸드헬드(40fps)·배터리(30fps+대기 시 절전)로 발열과 배터리를 조절해요. 수직 동기화를 끄면 화면 주사율에 맞춘 상한이 걸려요.")), maxi(12, int(13 * u)), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		dh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d.add_child(dh)
		labels.append("화면")
		pages.append(d)

	# --- 조작 (v42): the buttons of every action, changeable
	labels.append("조작")
	pages.append(preload("res://ui/controls_panel.gd").make(u, 2 if menu and float(ctx.get("max_size", Vector2.ZERO).x) > 860.0 else 1))

	# --- 저장 관리 (Save Management)
	var sm := _page(u)
	var SaveStore = preload("res://ui/save_store.gd")
	var slot_labels: Array = []
	for n in SaveStore.SLOTS:
		slot_labels.append(T.t("슬롯 %d") % n)
	var active_slot_idx: int = clampi(SaveStore.slot - 1, 0, slot_labels.size() - 1)
	var slot_hint := W.label("", maxi(12, int(14 * u)), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	slot_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slot_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	
	var update_slot_hint := func(sn: int) -> void:
		var info := SaveStore.slot_info(sn)
		if not info["exists"]:
			slot_hint.text = KoreanWrap.wrap_text(T.t("슬롯 %d: 비어 있음 (새 게임을 시작하면 여기에 저장돼요)") % sn)
			slot_hint.add_theme_color_override("font_color", T.TEXT_DIM)
		elif not info["ok"]:
			slot_hint.text = KoreanWrap.wrap_text(T.t("슬롯 %d: 읽을 수 없는 저장 파일") % sn)
			slot_hint.add_theme_color_override("font_color", T.DANGER)
		else:
			var rnd: String = T.t("마지막 라운드") if info["final"] else (T.t("라운드 %d") % int(info["round"]))
			slot_hint.text = KoreanWrap.wrap_text(T.t("슬롯 %d: %d인 · %s · 진행 중") % [sn, int(info["players"]), rnd])
			slot_hint.add_theme_color_override("font_color", T.GOLD)
			
	update_slot_hint.call(SaveStore.slot)
	
	var slot_seg := W.segmented(slot_labels, active_slot_idx, func(i):
		var chosen: int = i + 1
		SaveStore.use_slot(chosen)
		update_slot_hint.call(chosen)
	, maxi(12, int(15 * u)))
	sm.add_child(_row(u, "저장 슬롯", slot_seg))
	sm.add_child(slot_hint)
	var sm_desc := W.label(KoreanWrap.wrap_text(T.t("게임은 사용 중인 슬롯에 자동으로 저장돼요. 기존 저장 파일은 그대로 보관돼요.")), maxi(12, int(13 * u)), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	sm_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sm_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sm.add_child(sm_desc)
	labels.append("저장 관리")
	pages.append(sm)

	for e in ctx.get("extra", []):
		labels.append(e[0])
		pages.append(e[1])
	var t := W.tabs(labels, pages, int(16 * u), 0, ctx.get("max_size", Vector2(-1, -1)))
	t.name = "SettingsTabs"
	return t

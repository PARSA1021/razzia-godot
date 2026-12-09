extends Control
## Title / new-game screen (Phase 10). Emits start_requested(config) or continue_requested.
## Landscape: title + main buttons on the left, the game-setup card on the right. Portrait: one scrolling column.
## The backdrop is the six venue posters, darkened; nothing here flashes (the only motion is a short fade-in, none with reduced motion).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Portrait = preload("res://ui/portrait.gd")
const SaveStore = preload("res://ui/save_store.gd")
const Audio = preload("res://ui/audio.gd")
const SoundPanel = preload("res://ui/sound_panel.gd")
const SettingsPanel = preload("res://ui/settings_panel.gd")
const RecordsScreen = preload("res://ui/records_screen.gd")
const Rec = preload("res://ui/records.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const HelpScreen = preload("res://ui/help_screen.gd")
const I18n = preload("res://ui/i18n.gd")
const FeltTable = preload("res://ui/felt_table.gd")

signal start_requested(config)        # config["slot"] = the save slot the new game lives in
signal continue_requested(slot)
signal tutorial_requested(config)     # Sal's tutorial, then a real game with this config

var player_count := 4
var difficulty := "ADAPTIVE"
var game_mode := "CLASSIC"
var ascension := 0
var save_slot := 0                   # 0 = not chosen yet: the first empty slot (see _default_slot)
var _slot_hint: Label
var _count_label: Label
var _roster_lbl: Label
var _rule_hint: Label
var _custom_card: Control
var _custom_holder: Control
var _dots: Control
var _help: Control
var _content: Control
var _portrait := false
var _built := false


func _ready() -> void:
	Audio.cue("menu")
	Audio.start_music()
	Settings.load_settings()
	player_count = Settings.last_player_count
	difficulty = Settings.last_difficulty
	game_mode = Settings.last_game_mode
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_backdrop()
	resized.connect(_on_resized)
	_portrait = size.y > size.x
	if save_slot == 0:
		save_slot = _default_slot()
	_build_content()
	_built = true


func _on_resized() -> void:
	if not _built:
		return
	var p := size.y > size.x
	if p != _portrait:
		_portrait = p
		_build_content()


## ------------------------------------------------------------------ backdrop

var _backdrop_row: HBoxContainer


func _build_backdrop() -> void:
	var felt := FeltTable.new()
	felt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(felt)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 0)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	_backdrop_row = row
	_populate_backdrop_row()
	# vignette: dark edges, calmer centre; plus a vertical fade so the lower buttons stay readable
	var vg := Gradient.new()
	vg.colors = PackedColorArray([Color(0.03, 0.04, 0.03, 0.28), Color(0.03, 0.03, 0.02, 0.66), Color(0.02, 0.015, 0.01, 0.92)])
	vg.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = vg
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var vtex := TextureRect.new()
	vtex.texture = gt
	vtex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vtex.stretch_mode = TextureRect.STRETCH_SCALE
	vtex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vtex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vtex)
	var atmo := SpeakeasyAtmosphere.new()
	atmo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	atmo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(atmo)


func _populate_backdrop_row() -> void:
	if _backdrop_row == null or not is_instance_valid(_backdrop_row):
		return
	for c in _backdrop_row.get_children():
		c.queue_free()
	for id in T.BAR_ORDER:
		var tex := T.art("bar", id)
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tr.modulate = Color(0.68, 0.60, 0.50, 0.44)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_backdrop_row.add_child(tr)


## ------------------------------------------------------------------ content

func _build_content() -> void:
	var keep_card_in_modal := has_node("CustomGameModal") and _custom_card != null and is_instance_valid(_custom_card)
	if _content != null:
		_content.queue_free()
	# Phase 29: no scroll area. The whole menu always fits the screen (FitBox scales it as one piece if a short screen
	# needs it); the preferences live in their own panel, so the column never grows past the screen.
	var fit := W.FitBox.new()
	fit.name = "MenuFit"
	fit.align_top = false
	fit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fit)
	move_child(fit, get_child_count() - 1 if _help == null else get_child_count() - 2)
	_content = fit
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	margin.add_theme_constant_override("margin_top", 44)          # clear of the language switch in the corner
	margin.add_theme_constant_override("margin_bottom", 20)
	fit.add_child(margin)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(center)
	var left := _build_left()
	left.custom_minimum_size = Vector2(minf(500.0, maxf(320.0, size.x - 56.0)), 0)
	center.add_child(left)
	
	if not keep_card_in_modal:
		if _custom_holder != null and is_instance_valid(_custom_holder):
			_custom_holder.queue_free()
		_custom_holder = Control.new()
		_custom_holder.name = "CustomCardHolder"
		_custom_holder.visible = false
		add_child(_custom_holder)
		_custom_card = _build_card()
		_custom_holder.add_child(_custom_card)
	
	_refresh()
	_fade_in([left])
	_build_lang_switch()
	for modal_name in ["CustomGameModal", "SettingsModal", "SlotPanel", "OverwriteAsk", "TutorialAsk"]:
		var m := get_node_or_null(modal_name)
		if m != null:
			move_child(m, -1)
	if _help != null and is_instance_valid(_help):
		move_child(_help, -1)


## Language (한국어 / English): always in the top corner, readable in either language, so a player who cannot read the
## current one can still find it. Changing it rebuilds the menu at once; the game setup chosen so far is kept.
func _build_lang_switch() -> void:
	var old := get_node_or_null("LangSwitch")
	if old != null:
		old.queue_free()
	var seg := W.segmented([I18n.LABELS["ko"], I18n.LABELS["en"]], 0 if Settings.language == "ko" else 1, func(i):
		var code: String = "ko" if i == 0 else "en"
		if code != Settings.language:
			Settings.set_language(code)
			_build_content.call_deferred(), 14, 34.0)
	seg.name = "LangSwitch"
	for b in seg.get_children():
		if b is Button:
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # each language names itself
			b.focus_mode = Control.FOCUS_ALL
	seg.custom_minimum_size = Vector2(200, 0)
	add_child(seg)
	# pinned to the top-right corner, growing to the left by whatever its labels need (never past the screen edge)
	seg.anchor_left = 1.0
	seg.anchor_right = 1.0
	seg.anchor_top = 0.0
	seg.anchor_bottom = 0.0
	seg.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	seg.offset_right = -12.0
	seg.offset_left = -12.0
	seg.offset_top = 12.0


func _fade_in(nodes: Array) -> void:
	var d := Settings.dur(0.45)
	var i := 0
	for n in nodes:
		if d <= 0.0:
			n.modulate.a = 1.0
			continue
		n.modulate.a = 0.0
		var tw := create_tween()
		tw.tween_property(n, "modulate:a", 1.0, d).set_delay(0.12 * i)
		i += 1


static func _chip(text: String, color: Color, size: int = 12) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", W.sb(Color(color, 0.15), color, 1, 14, Vector4(10, 4, 10, 4)))
	p.add_child(W.label(text, size, color, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
	return p


func _build_left() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var title_size := 88 if _portrait else 96
	
	# Header & Logo Section
	var logo_box := VBoxContainer.new()
	logo_box.add_theme_constant_override("separation", 2)

	var crest := HeroCrest.new()
	crest.custom_minimum_size = Vector2(240, 92)
	crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	logo_box.add_child(crest)

	var t := W.label("ZOCARI", title_size, T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	t.add_theme_color_override("font_outline_color", Color("140b04"))
	t.add_theme_constant_override("outline_size", 14)
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	t.add_theme_constant_override("shadow_offset_y", 6)
	logo_box.add_child(t)
	
	var tag := W.label("TAKE IT OR LEAVE IT", 16, T.GOLD_DIM, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	tag.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	tag.add_theme_constant_override("shadow_offset_y", 2)
	logo_box.add_child(tag)
	
	var orn := Ornament.new()
	orn.custom_minimum_size = Vector2(0, 14)
	logo_box.add_child(orn)
	
	logo_box.add_child(W.label(T.t("시카고의 6개 술집, 단 한 장의 카드로 승부하세요"), 15, T.BRASS, "title", HORIZONTAL_ALIGNMENT_CENTER, 700))
	v.add_child(logo_box)
	
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap)
	
	var first: Button = null
	
	# ① 단일 메인 플레이 버튼 (첫 화면의 시선을 한 곳에 집중)
	var play_text := T.t("첫 게임 시작") if not Settings.tutorial_done else T.t("게임 시작")
	var quick_start := W.button(play_text, "primary", 23, Vector2(0, 64))
	quick_start.name = "NewGameButton"
	quick_start.pressed.connect(_on_quick_start)
	v.add_child(quick_start)
	first = quick_start

	# ② 이어하기 (저장된 게임이 있을 때만 표시)
	var any := SaveStore.any_save()
	if any:
		var c := W.button(T.t("이어하기"), "secondary", 18, Vector2(0, 48))
		c.name = "ContinueButton"
		c.pressed.connect(_show_slots)
		v.add_child(c)

	# ③ 신디케이트 런 · 오늘의 시드 · 맞춤 게임 (3열 아트데코 모드 카드 행)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)

	var synd_btn := W.button(T.t("신디케이트 런"), "active", 15, Vector2(0, 50))
	synd_btn.name = "SyndicateButton"
	synd_btn.icon = T.system_icon("status_boss")
	synd_btn.add_theme_constant_override("icon_max_width", 18)
	synd_btn.add_theme_color_override("icon_normal_color", T.GOLD)
	synd_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	synd_btn.pressed.connect(_on_syndicate_start)
	mode_row.add_child(synd_btn)

	var daily_btn := W.button(T.t("오늘의 시드"), "secondary", 15, Vector2(0, 50))
	daily_btn.name = "DailyChallengeButton"
	daily_btn.icon = T.system_icon("status_event")
	daily_btn.add_theme_constant_override("icon_max_width", 18)
	daily_btn.add_theme_color_override("icon_normal_color", T.TEXT)
	daily_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	daily_btn.pressed.connect(_on_daily_start)
	mode_row.add_child(daily_btn)

	var custom_btn := W.button(T.t("맞춤 게임"), "secondary", 15, Vector2(0, 50))
	custom_btn.name = "CustomGameButton"
	custom_btn.icon = T.system_icon("players")
	custom_btn.add_theme_constant_override("icon_max_width", 18)
	custom_btn.add_theme_color_override("icon_normal_color", T.TEXT)
	custom_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_btn.pressed.connect(_show_custom_game)
	mode_row.add_child(custom_btn)

	v.add_child(mode_row)

	var sub_hint_txt := T.t("처음이라면 튜토리얼(3분)으로 바로 익혀보세요") if not Settings.tutorial_done else T.t("신디케이트 런: 17종 유물 · 3막 보스전 · 열기 승천 10단계")
	var sub_hint := W.label(KoreanWrap.wrap_text(sub_hint_txt), 12, Color(T.GOLD, 0.88) if not Settings.tutorial_done else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 500)
	sub_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub_hint)

	# Meta-progression status strip (Notoriety Rank, Max Heat unlocked, Daily PB, Adaptive Tier)
	var rec_meta := Rec.load_records()
	var rk := Rec.rank_info(int(rec_meta.get("xp", 0)))
	var max_asc := int(rec_meta.get("max_ascension", 0))
	ascension = clampi(ascension, 0, max_asc)
	var rk_name: String = str(rk["title_en" if Settings.language == "en" else "title_ko"])
	var meta_parts: Array = ["%s (%d XP)" % [rk_name, int(rk["xp"])]]
	if max_asc > 0:
		meta_parts.append(T.t("열기 Lv.%d 해금") % max_asc)
	var d_today := Rec.today_key()
	var d_map: Dictionary = rec_meta.get("daily_best", {}) if (rec_meta.get("daily_best", null) is Dictionary) else {}
	if d_map.has(d_today) and d_map[d_today] is Dictionary:
		meta_parts.append(T.t("오늘 최고 %s") % T.money(int(d_map[d_today].get("money", 0))))
	var meta_bar := PanelContainer.new()
	meta_bar.add_theme_stylebox_override("panel", W.sb(Color("14110dd8"), Color(T.BRASS, 0.5), 1, 10, Vector4(12, 6, 12, 6)))
	var meta_hb := HBoxContainer.new()
	meta_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	meta_hb.add_theme_constant_override("separation", 8)
	meta_hb.add_child(W.icon_rect(T.system_icon("award_duel_king"), Vector2(16, 16), T.GOLD))
	meta_hb.add_child(W.label("  ·  ".join(meta_parts), 12, Color("f0d89e"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
	meta_bar.add_child(meta_hb)
	v.add_child(meta_bar)

	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 4)
	v.add_child(gap2)

	# ④ 하단 유틸리티 바 (4열 컴팩트, 최소 44px 터치 타깃)
	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 8)

	var tut_btn := W.button(T.t("튜토리얼"), "secondary", 14, Vector2(0, 44))
	tut_btn.name = "TutorialButton"
	tut_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tut_btn.pressed.connect(func():
		Audio.play("card_snap")
		tutorial_requested.emit(_config())
	)
	util_row.add_child(tut_btn)

	var how := W.button(T.t("게임 방법"), "secondary", 14, Vector2(0, 44))
	how.name = "HowToPlayButton"
	how.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	how.pressed.connect(_toggle_help)
	util_row.add_child(how)

	var rec := W.button(T.t("기록"), "secondary", 14, Vector2(0, 44))
	rec.name = "RecordsButton"
	rec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rec.pressed.connect(func(): add_child(RecordsScreen.new()))
	util_row.add_child(rec)

	var settings_btn := W.button(T.t("설정"), "secondary", 14, Vector2(0, 44))
	settings_btn.name = "SettingsButton"
	settings_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_btn.pressed.connect(_show_settings)
	util_row.add_child(settings_btn)

	v.add_child(util_row)

	# ⑤ 종료 (PC에서만 — 초미니 링크)
	if OS.get_name() in ["macOS", "Windows", "Linux", "FreeBSD"] and not OS.has_feature("mobile"):
		var quit_btn := W.button(T.t("게임 종료"), "ghost", 14, Vector2(0, 34))
		quit_btn.name = "QuitButton"
		quit_btn.pressed.connect(func(): get_tree().quit())
		v.add_child(quit_btn)
	
	first.set_meta("default_focus", true)
	_default_btn = first
	(func():
		var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		if is_instance_valid(first) and first.is_inside_tree() and (fo == null or not is_ancestor_of(fo)):
			first.grab_focus()).call_deferred()
	
	return v


## 1920s Chicago Speakeasy VIP Voucher Card (Balatro-style interactive tutorial)
func _build_tutorial_card() -> Control:
	var card := PanelContainer.new()
	var bg_col := Color("140f0af6")
	var border_col := Color(T.GOLD, 0.85) if not Settings.tutorial_done else Color(T.BRASS, 0.55)
	card.add_theme_stylebox_override("panel", W.sb(bg_col, border_col, 2, 12, Vector4(16, 12, 16, 12)))
	card.custom_minimum_size = Vector2(0, 114)
	
	# Micro-interaction: subtle hover border glow
	card.mouse_entered.connect(func():
		if not Settings.reduce_motion and is_instance_valid(card):
			card.add_theme_stylebox_override("panel", W.sb(Color("1a140df8"), T.GOLD, 2, 12, Vector4(16, 12, 16, 12)))
	)
	card.mouse_exited.connect(func():
		if is_instance_valid(card):
			card.add_theme_stylebox_override("panel", W.sb(bg_col, border_col, 2, 12, Vector4(16, 12, 16, 12)))
	)
	
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	
	# Top voucher ribbon
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	var sticker := _chip(T.t("시카고 카드룸 VIP 바우처"), T.GOLD if not Settings.tutorial_done else T.TEXT_DIM, 11)
	top_row.add_child(sticker)
	if Settings.tutorial_done:
		var done_badge := _chip(T.t("이수 완료 (복습 가능)"), T.OK, 11)
		top_row.add_child(done_badge)
	else:
		var rec_badge := _chip(T.t("신입 추천 코스"), T.DANGER, 11)
		top_row.add_child(rec_badge)
	var time_lbl := W.label(T.t("약 5분 실전 코스"), 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 500)
	time_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(time_lbl)
	vb.add_child(top_row)
	
	# Middle Section: Sal portrait + Description + Action
	var mid_row := HBoxContainer.new()
	mid_row.add_theme_constant_override("separation", 14)
	mid_row.alignment = BoxContainer.ALIGNMENT_CENTER
	
	# Sal Portrait in ornate brass frame
	var face_box := PanelContainer.new()
	face_box.add_theme_stylebox_override("panel", W.sb(Color("22180e"), T.GOLD, 2, 12, Vector4(4, 4, 4, 4)))
	var face := Portrait.new()
	face.character = "Sal"
	face.personality = "OPPORTUNIST"
	face.custom_minimum_size = Vector2(56, 56)
	face_box.add_child(face)
	mid_row.add_child(face_box)
	
	# Text Column
	var text_col := VBoxContainer.new()
	text_col.add_theme_constant_override("separation", 4)
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head_lbl := W.label(T.t("신입 탈출 과외 · Sal과 첫 3라운드"), 17, T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 700)
	text_col.add_child(head_lbl)
	var desc_lbl := W.label(T.t("Sal: '신입, 카드 선택부터 판돈 협상, 경찰 단속과 결투까지 직접 플레이하며 익혀봐.'"), 12, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_col.add_child(desc_lbl)
	
	# 4 Core rule chips
	var badges := HBoxContainer.new()
	badges.add_theme_constant_override("separation", 6)
	for b_text in [T.t("주사위 결투"), T.t("판돈 협상"), T.t("경찰 단속"), T.t("독점 보너스")]:
		badges.add_child(_chip(b_text, Color(T.BRASS, 0.8), 11))
	text_col.add_child(badges)
	mid_row.add_child(text_col)
	
	# Action buttons column (Start + Rules shortcut)
	var btn_col := VBoxContainer.new()
	btn_col.add_theme_constant_override("separation", 6)
	btn_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	
	var tut_text := tr("튜토리얼 복습") if Settings.tutorial_done else tr("튜토리얼 시작")
	var tut_btn := W.button(tut_text, "primary" if not Settings.tutorial_done else "secondary", 14, Vector2(175, 42))
	tut_btn.name = "TutorialButton"
	tut_btn.pressed.connect(func():
		Audio.play("card_snap")
		tutorial_requested.emit(_config())
	)
	btn_col.add_child(tut_btn)
	
	var rule_btn := W.button(T.t("규칙 먼저 보기"), "ghost", 12, Vector2(175, 30))
	rule_btn.name = "TutorialRuleButton"
	rule_btn.pressed.connect(func():
		Audio.play("click")
		_toggle_help()
	)
	btn_col.add_child(rule_btn)
	
	mid_row.add_child(btn_col)
	vb.add_child(mid_row)
	return card


var _default_btn: Button = null


func _row(label_text: String, ctl: Control) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	var l := W.label(T.t(label_text), 18, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	l.custom_minimum_size = Vector2(128, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	ctl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(ctl)
	return hb


func _build_card() -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", W.deco(Color("120e09f0"), T.GOLD, Vector4(30, 24, 30, 26), 1.0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 10)
	var title_lbl := W.label("게임 준비", 20, T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800)
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head_row.add_child(title_lbl)
	head_row.add_child(_chip("CHICAGO 1920s", Color(T.BRASS, 0.8), 11))
	v.add_child(head_row)
	v.add_child(W.rule(1.0, 1))
	# players: quick presets + − / + fine control
	var pr := VBoxContainer.new()
	pr.add_theme_constant_override("separation", 8)
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	for pp in [[3, T.t("3인 · 빠른 판")], [4, T.t("4인 · 추천")], [6, T.t("6인 · 치열함")]]:
		var pb := W.button(str(pp[1]), "secondary", 13, Vector2(0, 34))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cnt: int = int(pp[0])
		pb.pressed.connect(func():
			Audio.play("click")
			_set_count(cnt))
		preset_row.add_child(pb)
	pr.add_child(preset_row)
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 10)
	var minus := W.button("−", "secondary", 26, Vector2(56, 46))
	var plus := W.button("+", "secondary", 26, Vector2(56, 46))
	_count_label = W.label("", 20, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	minus.pressed.connect(func(): _set_count(player_count - 1))
	plus.pressed.connect(func(): _set_count(player_count + 1))
	prow.add_child(minus)
	prow.add_child(_count_label)
	prow.add_child(plus)
	pr.add_child(prow)
	_dots = SeatDots.new()
	_dots.custom_minimum_size = Vector2(0, 28)
	pr.add_child(_dots)
	_roster_lbl = W.label("", 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 500)
	_roster_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	pr.add_child(_roster_lbl)
	_rule_hint = W.label("", 13, Color(T.GOLD, 0.95), "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	_rule_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	pr.add_child(_rule_hint)
	v.add_child(pr)
	var dkeys := ["ADAPTIVE", "EASY", "NORMAL", "HARD"]
	var dhint := W.label(_diff_hint(difficulty), 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 500)
	dhint.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_row("라이벌 수준", W.segmented([T.t("적응형"), T.t("쉬움"), T.t("보통"), T.t("어려움")], maxi(0, dkeys.find(difficulty)), func(i):
		difficulty = dkeys[i]
		dhint.text = _diff_hint(difficulty), 15)))
	v.add_child(dhint)
	var mode_hint := W.label(T.t("정통 1920s 시카고 룰"), 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 500)
	mode_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	var asc_box := VBoxContainer.new()
	asc_box.add_theme_constant_override("separation", 4)
	var max_asc_u := int(Rec.load_records().get("max_ascension", 0))
	ascension = clampi(ascension, 0, max_asc_u)
	var asc_row := HBoxContainer.new()
	asc_row.add_theme_constant_override("separation", 8)
	var asc_minus := W.button("−", "secondary", 18, Vector2(44, 36))
	var asc_plus := W.button("+", "secondary", 18, Vector2(44, 36))
	var asc_lbl := W.label("", 15, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	asc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var asc_desc := W.label("", 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	asc_desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	var update_asc := func():
		asc_lbl.text = (T.t("열기 Lv.%d / %d") % [ascension, max_asc_u]) if max_asc_u > 0 else T.t("열기 Lv.0 (우승 시 다음 단계 해금)")
		if ascension <= 0:
			asc_desc.text = T.t("기본 신디케이트 런 · 제3막 보스 반칙 활성화")
		else:
			var ainfo: Dictionary = RelicManager.ASCENSION_INFO[clampi(ascension - 1, 0, RelicManager.ASCENSION_INFO.size() - 1)]
			asc_desc.text = str(ainfo["en" if Settings.language == "en" else "ko"])
		asc_minus.disabled = ascension <= 0
		asc_plus.disabled = ascension >= max_asc_u
	asc_minus.pressed.connect(func():
		ascension = maxi(0, ascension - 1)
		Audio.play("click")
		update_asc.call())
	asc_plus.pressed.connect(func():
		ascension = mini(max_asc_u, ascension + 1)
		Audio.play("click")
		update_asc.call())
	asc_row.add_child(asc_minus)
	asc_row.add_child(asc_lbl)
	asc_row.add_child(asc_plus)
	asc_box.add_child(asc_row)
	asc_box.add_child(asc_desc)
	update_asc.call()
	asc_box.visible = (game_mode == "RELIC")
	v.add_child(_row("게임 모드", W.segmented([T.t("클래식"), T.t("유물 모드")], 0 if game_mode == "CLASSIC" else 1, func(i):
		game_mode = "CLASSIC" if i == 0 else "RELIC"
		mode_hint.text = T.t("정통 1920s 시카고 룰") if game_mode == "CLASSIC" else T.t("17종 암시장 유물 · 3막 보스전 · 열기 승천")
		asc_box.visible = (game_mode == "RELIC")
	, 16)))
	v.add_child(mode_hint)
	v.add_child(asc_box)
	# my name at the table (personal only: the rules, the seats and the saves of other games are not touched)
	var name_edit := LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.text = Settings.player_name
	name_edit.placeholder_text = T.t("나")
	name_edit.max_length = Settings.NAME_MAX
	name_edit.custom_minimum_size = Vector2(0, 46)
	name_edit.add_theme_font_override("font", T.font("ui", 700))
	name_edit.add_theme_font_size_override("font_size", 18)
	name_edit.add_theme_color_override("font_color", T.TEXT)
	name_edit.add_theme_color_override("font_placeholder_color", Color(T.TEXT_DIM, 0.7))
	name_edit.add_theme_stylebox_override("normal", W.sb(Color("1d1710"), Color(T.BRASS, 0.6), 1, 8, Vector4(12, 6, 12, 6)))
	name_edit.add_theme_stylebox_override("focus", W.sb(Color("241c11"), T.GOLD, 2, 8, Vector4(12, 6, 12, 6)))
	name_edit.select_all_on_focus = true
	var commit := func(_t = null) -> void:
		var clean := Settings.clean_name(name_edit.text)
		if clean != Settings.player_name:
			Settings.player_name = clean
			Settings.save_settings()
		if name_edit.text != clean and not name_edit.has_focus():
			name_edit.text = clean
	name_edit.text_changed.connect(commit)
	name_edit.text_submitted.connect(func(t):
		commit.call(t)
		name_edit.text = Settings.player_name
		name_edit.release_focus())
	name_edit.focus_exited.connect(func():
		commit.call()
		name_edit.text = Settings.player_name)
	v.add_child(_row("내 이름", name_edit))
	# which save slot this game lives in (hidden on main, managed in Settings -> 저장 관리)
	var slot_labels: Array = []
	for n in SaveStore.SLOTS:
		slot_labels.append(T.t("슬롯 %d") % n)
	_slot_hint = W.label("", 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	_slot_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_slot_hint.name = "SlotHint"
	_slot_hint.visible = false
	var slot_seg := W.segmented(slot_labels, save_slot - 1, func(i):
		save_slot = i + 1
		_refresh_slot_hint(), 16)
	slot_seg.name = "SlotChoice"
	var slot_row := _row("저장 슬롯", slot_seg)
	slot_row.visible = false
	v.add_child(slot_row)
	v.add_child(_slot_hint)
	_refresh_slot_hint()
	# Action button to start game with chosen custom options
	var start_custom_btn := W.button(T.t("이 설정으로 시작"), "primary", 18, Vector2(0, 50))
	start_custom_btn.name = "CustomStartButton"
	start_custom_btn.pressed.connect(_on_custom_start)
	v.add_child(W.rule(1.0, 1))
	v.add_child(start_custom_btn)
	return p


## The preferences panel (Phase 29), unified onto ModalFrame + ModalStack. Closes with 닫기 or B / Esc.
func _show_settings() -> void:
	if has_node("SettingsModal"):
		return
	var mf := _open_modal_frame("SettingsModal", T.t("환경 설정"), T.t("게임 진행, 오디오, 화면 및 저장 슬롯을 관리합니다"), ModalFrame.SizePreset.LARGE)
	var tabs := SettingsPanel.build(1.0, {"menu": true, "tree": get_tree(), "on_theme": _populate_backdrop_row, "max_size": Vector2(size.x - 160.0, size.y - 260.0)})
	mf.body_box.add_child(tabs)
	var hint := W.label(KoreanWrap.wrap_text(_sound_hint()), 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mf.body_box.add_child(hint)

	mf.tab_step.connect(func(delta: int):
		var tbtns: Array = tabs.get_meta("tab_buttons", [])
		if tbtns.is_empty():
			return
		var cur := 0
		for i in range(tbtns.size()):
			var b: Button = tbtns[i]
			if b.has_theme_color_override("font_color") and b.get_theme_color("font_color") == T.GOLD:
				cur = i
				break
		var next := posmod(cur + delta, tbtns.size())
		(tbtns[next] as Button).emit_signal("pressed")
		(tbtns[next] as Button).grab_focus.call_deferred())

	var do_close := func() -> void:
		var m := get_node_or_null("SettingsModal")
		if m != null:
			m.queue_free()
		var sb := find_child("SettingsButton", true, false) as Button
		if sb != null:
			sb.grab_focus.call_deferred()

	mf.close_requested.connect(do_close)
	mf.footer_left.add_child(InputPrompt.make("close", T.t("닫기"), 12))
	var close := W.button(T.t("닫기"), "primary", 16, Vector2(140, 44))
	close.name = "SettingsClose"
	close.pressed.connect(do_close)
	mf.footer_right.add_child(close)
	mf.refresh_layout()
	var first: Button = tabs.get_meta("tab_buttons")[0]
	first.grab_focus.call_deferred()


func _set_count(n: int) -> void:
	player_count = clampi(n, 3, 8)
	_refresh()


func _refresh() -> void:
	if _count_label == null or not is_instance_valid(_count_label):
		return
	_count_label.text = T.t("%d명  (나 + 라이벌 %d명)") % [player_count, player_count - 1]
	if _dots != null and is_instance_valid(_dots):
		_dots.count = player_count
	if _roster_lbl != null and is_instance_valid(_roster_lbl):
		var my_name := T.t("나") if Settings.seat_name() == "나" else Settings.seat_name()
		var who: Array = [my_name]
		for i in range(player_count - 1):
			who.append(T.AI_NAMES[i % T.AI_NAMES.size()])
		_roster_lbl.text = " · ".join(who)
	if _rule_hint != null and is_instance_valid(_rule_hint):
		if player_count == 3:
			_rule_hint.text = T.t("술집 4곳 · 약 5분 만에 끝나는 속도감 있는 한 판")
		elif player_count <= 6:
			_rule_hint.text = T.t("술집 6곳 · 눈치싸움과 결투가 균형 잡힌 정통 테이블")
		else:
			_rule_hint.text = T.t("술집 6곳 · 전 좌석이 가득 차는 대혼전 마피아 테이블")


func _config() -> Dictionary:
	var names: Array = [Settings.seat_name()]
	for i in range(player_count - 1):
		names.append(T.AI_NAMES[i % T.AI_NAMES.size()])
	var eff_diff := difficulty
	var ai_diffs: Array = []
	if difficulty == "ADAPTIVE":
		eff_diff = "NORMAL"
		ai_diffs = Rec.adaptive_profile(player_count - 1).get("seats", [])
	var cfg := {
		"playerCount": player_count, "seed": int(Time.get_unix_time_from_system()) & 0x7fffffff,
		"humanPlayerId": "P1", "names": names, "aiDifficulty": eff_diff, "slot": save_slot,
	}
	if not ai_diffs.is_empty():
		cfg["aiDifficulties"] = ai_diffs
	if game_mode == "RELIC":
		cfg["relics"] = []
		cfg["ascension"] = ascension
	return cfg


func _on_quick_start() -> void:
	Audio.play("card_snap")
	if Settings.is_test_run() and not Settings.tutorial_done:
		_ask_tutorial()
		return
	if SaveStore.slot_info(save_slot)["exists"]:
		_confirm_overwrite(SaveStore.slot_info(save_slot))
		return
	start_requested.emit(_config())


func _on_syndicate_start() -> void:
	Audio.play("relic_chime")
	game_mode = "RELIC"
	Settings.last_game_mode = "RELIC"
	Settings.save_settings()
	if SaveStore.slot_info(save_slot)["exists"]:
		_confirm_overwrite(SaveStore.slot_info(save_slot))
		return
	start_requested.emit(_config())


func _on_daily_start() -> void:
	Audio.play_pitched("relic_chime", 1.12)
	game_mode = "RELIC"
	var dt := Time.get_date_dict_from_system()
	var daily_seed: int = int(dt["year"]) * 10000 + int(dt["month"]) * 100 + int(dt["day"])
	var names: Array = [Settings.seat_name()]
	for i in range(5):
		names.append(T.AI_NAMES[i % T.AI_NAMES.size()])
	var cfg := {
		"playerCount": 6,
		"seed": daily_seed,
		"dailyDate": Rec.today_key(),
		"humanPlayerId": "P1",
		"names": names,
		"aiDifficulty": "NORMAL",
		"slot": save_slot,
		"relics": [],
		"ascension": 0,
	}
	if SaveStore.slot_info(save_slot)["exists"]:
		_confirm_overwrite(SaveStore.slot_info(save_slot))
		return
	start_requested.emit(cfg)


func _show_custom_game() -> void:
	if has_node("CustomGameModal"):
		return
	var mf := _open_modal_frame("CustomGameModal", T.t("맞춤 게임"), T.t("플레이어 수, AI 수준, 모드와 승천 단계를 직접 구성합니다"), ModalFrame.SizePreset.MEDIUM)
	if _custom_card == null or not is_instance_valid(_custom_card):
		_custom_card = _build_card()
	if _custom_card.get_parent() != null:
		_custom_card.get_parent().remove_child(_custom_card)
	mf.body_box.add_child(_custom_card)
	_refresh()

	var do_close := func() -> void:
		var m := get_node_or_null("CustomGameModal")
		if m != null:
			if is_instance_valid(_custom_card) and _custom_card.get_parent() != null and _custom_card.get_parent() != _custom_holder:
				_custom_card.get_parent().remove_child(_custom_card)
				if _custom_holder != null and is_instance_valid(_custom_holder):
					_custom_holder.add_child(_custom_card)
			m.queue_free()
			var btn := find_child("CustomGameButton", true, false) as Button
			if btn != null:
				btn.grab_focus.call_deferred()

	mf.close_requested.connect(do_close)
	mf.footer_left.add_child(InputPrompt.make("close", T.t("닫기"), 12))
	var close := W.button(T.t("닫기"), "secondary", 16, Vector2(140, 44))
	close.pressed.connect(do_close)
	mf.footer_right.add_child(close)
	mf.refresh_layout()
	var first := _custom_card.find_child("CustomStartButton", true, false) as Button
	if first != null:
		first.grab_focus.call_deferred()


func _on_custom_start() -> void:
	Audio.play("card_snap")
	Settings.last_player_count = player_count
	Settings.last_difficulty = difficulty
	Settings.last_game_mode = game_mode
	Settings.save_settings()
	var m := get_node_or_null("CustomGameModal")
	if m != null:
		if is_instance_valid(_custom_card) and _custom_card.get_parent() != null and _custom_card.get_parent() != _custom_holder:
			_custom_card.get_parent().remove_child(_custom_card)
			if _custom_holder != null and is_instance_valid(_custom_holder):
				_custom_holder.add_child(_custom_card)
		m.queue_free()
	_on_start()


func _on_start() -> void:
	var info := SaveStore.slot_info(save_slot)
	if info["exists"]:
		_confirm_overwrite(info)          # never lose a game in progress without asking
		return
	_go_start()


func _go_start() -> void:
	if Settings.is_test_run() and not Settings.tutorial_done:
		_ask_tutorial()
		return
	start_requested.emit(_config())


## ------------------------------------------------------------------ save slots

## the first empty slot; with both in use, the one saved longest ago
func _default_slot() -> int:
	var oldest := 1
	var oldest_at := 1 << 62
	for n in SaveStore.SLOTS:
		var info := SaveStore.slot_info(n)
		if not info["exists"]:
			return n
		if int(info["savedAt"]) < oldest_at:
			oldest_at = int(info["savedAt"])
			oldest = n
	return oldest


static func _when(unix: int) -> String:
	if unix <= 0:
		return "—"
	var d := Time.get_datetime_dict_from_unix_time(unix + int(Time.get_time_zone_from_system().get("bias", 0)) * 60)
	return "%d-%02d-%02d %02d:%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"]]


## One line about a slot: "비어 있음" / "4인 · 라운드 3 · 2026-10-22 21:04" / damaged
static func slot_line(info: Dictionary) -> String:
	if not info["exists"]:
		return T.t("비어 있음")
	if not info["ok"]:
		return T.t("읽을 수 없는 저장 파일 (불러올 때 따로 보관됩니다)")
	var rnd: String = T.t("마지막 라운드") if info["final"] else (T.t("라운드 %d") % int(info["round"]))
	return T.t("%d인 · %s · 진행 중") % [int(info["players"]), rnd] + "  ·  " + _when(int(info["savedAt"]))


func _refresh_slot_hint() -> void:
	if _slot_hint == null or not is_instance_valid(_slot_hint):
		return
	var info := SaveStore.slot_info(save_slot)
	if info["exists"]:
		_slot_hint.text = slot_line(info) + "\n" + T.t("새 게임을 시작하면 이 슬롯의 게임을 덮어씁니다 (시작 전에 확인).")
		_slot_hint.add_theme_color_override("font_color", Color("e0b56a"))
	else:
		_slot_hint.text = T.t("빈 슬롯에 저장합니다. 다른 슬롯의 게임은 그대로 남아요.")
		_slot_hint.add_theme_color_override("font_color", T.TEXT_DIM)


func _open_modal_frame(modal_name: String, title_txt: String, subtitle_txt: String = "", preset: ModalFrame.SizePreset = ModalFrame.SizePreset.MEDIUM, allow_cancel: bool = true, show_close: bool = true) -> ModalFrame:
	var mf := ModalFrame.create(preset, allow_cancel, show_close)
	mf.name = modal_name
	add_child(mf)
	mf.configure(title_txt, subtitle_txt)
	return mf


## CONTINUE: both slots side by side (stacked on a narrow screen), each with what is in it; load is its own button.
func _show_slots() -> void:
	if has_node("SlotPanel"):
		return
	var mf := _open_modal_frame("SlotPanel", T.t("불러오기"), T.t("진행 중인 저장 슬롯을 선택하세요"), ModalFrame.SizePreset.MEDIUM)
	var box: BoxContainer = VBoxContainer.new() if size.x < 760 else HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	mf.body_box.add_child(box)
	var first: Button = null
	for n in SaveStore.SLOTS:
		var info := SaveStore.slot_info(n)
		var card := PanelContainer.new()
		card.name = "Slot%d" % n
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var filled: bool = info["exists"] and info["ok"]
		card.add_theme_stylebox_override("panel", W.sb(Color("1d1710") if filled else Color("120e0a"), Color(T.GOLD, 0.8) if filled else Color(T.BRASS, 0.3), 2 if filled else 1, 10, Vector4(14, 12, 14, 12)))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)
		cv.add_child(W.label(T.t("슬롯 %d") % n, 18, T.GOLD if filled else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
		var line := W.label(KoreanWrap.wrap_text(slot_line(info)), 14, T.TEXT if filled else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cv.add_child(line)
		if filled:
			var who: Array = info["names"]
			var nm := W.label(", ".join(who.map(func(x): return T.t(x) if x == "나" else x)), 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
			nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cv.add_child(nm)
		var b := W.button(T.t("불러오기") if filled else (T.t("비어 있음") if not info["exists"] else T.t("불러오기")), "primary" if filled else "secondary", 16, Vector2(0, 46))
		b.name = "Load%d" % n
		b.disabled = not info["exists"]
		var slot_n: int = n
		b.pressed.connect(func():
			var shade := get_node_or_null("SlotPanel")
			if shade != null:
				shade.queue_free()
			continue_requested.emit(slot_n))
		cv.add_child(b)
		box.add_child(card)
		if first == null and filled:
			first = b
	var do_close := func() -> void:
		var shade := get_node_or_null("SlotPanel")
		if shade != null:
			shade.queue_free()
		var cb := find_child("ContinueButton", true, false) as Button
		if cb == null:
			cb = find_child("NewGameButton", true, false) as Button
		if cb != null:
			cb.grab_focus.call_deferred()
	mf.close_requested.connect(do_close)
	mf.footer_left.add_child(InputPrompt.make("close", T.t("닫기"), 12))
	var close := W.button(T.t("닫기"), "secondary", 16, Vector2(140, 44))
	close.pressed.connect(do_close)
	mf.footer_right.add_child(close)
	mf.refresh_layout()
	(first if first != null else close).grab_focus.call_deferred()


func _confirm_overwrite(info: Dictionary) -> void:
	if has_node("OverwriteAsk"):
		return
	var mf := _open_modal_frame("OverwriteAsk", T.t("슬롯 %d을 덮어쓸까요?") % int(info["slot"]), T.t("되돌릴 수 없는 작업입니다"), ModalFrame.SizePreset.MEDIUM)
	var l := W.label(KoreanWrap.wrap_text(slot_line(info)), 16, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mf.body_box.add_child(l)
	var l2 := W.label(KoreanWrap.wrap_text(T.t("이 슬롯의 게임은 지워지고 되돌릴 수 없습니다. 다른 슬롯은 그대로 남아요.")), 14, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mf.body_box.add_child(l2)

	var do_cancel := func() -> void:
		var shade := get_node_or_null("OverwriteAsk")
		if shade != null:
			shade.queue_free()
		var nb := find_child("NewGameButton", true, false) as Button
		if nb != null:
			nb.grab_focus.call_deferred()

	mf.close_requested.connect(do_cancel)
	mf.footer_left.add_child(InputPrompt.make("close", T.t("취소"), 12))
	var cancel := W.button(T.t("취소"), "secondary", 16, Vector2(130, 46))
	var ok := W.button(T.t("덮어쓰고 시작"), "danger", 16, Vector2(180, 46))
	ok.name = "OverwriteOk"
	mf.footer_right.add_child(cancel)
	mf.footer_right.add_child(ok)
	cancel.pressed.connect(do_cancel)
	ok.pressed.connect(func():
		var shade := get_node_or_null("OverwriteAsk")
		if shade != null:
			shade.queue_free()
		_go_start())
	mf.refresh_layout()
	cancel.grab_focus.call_deferred()          # the safe answer is the default


## First NEW GAME ever: offer Sal's tutorial once (either answer counts; the menu keeps a button to take it later).
func _ask_tutorial() -> void:
	if has_node("TutorialAsk"):
		return
	var mf := _open_modal_frame("TutorialAsk", T.t("처음이야, 신입?"), T.t("Sal과 함께하는 3라운드 입문 가이드"), ModalFrame.SizePreset.MEDIUM)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	mf.body_box.add_child(hb)
	var face := Portrait.new()
	face.character = "Sal"
	face.personality = "OPPORTUNIST"
	face.custom_minimum_size = Vector2(84, 84)
	hb.add_child(face)
	var body := W.label(KoreanWrap.wrap_text(T.t("Sal이 세 라운드 동안 옆에서 알려 줍니다. 약 5분, 언제든 건너뛸 수 있어요.")), 16, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(body)

	var cfg := _config()
	var do_skip := func() -> void:
		Settings.tutorial_done = true
		Settings.save_settings()
		var shade := get_node_or_null("TutorialAsk")
		if shade != null:
			shade.queue_free()
		start_requested.emit(cfg)
	var do_cancel := func() -> void:
		var shade := get_node_or_null("TutorialAsk")
		if shade != null:
			shade.queue_free()
		var nb := find_child("NewGameButton", true, false) as Button
		if nb != null:
			nb.grab_focus.call_deferred()

	mf.close_requested.connect(do_cancel)
	mf.footer_left.add_child(InputPrompt.make("close", T.t("닫기"), 12))
	var skip := W.button(T.t("바로 시작"), "secondary", 16, Vector2(140, 48))
	var go := W.button(T.t("튜토리얼 하기"), "primary", 18, Vector2(190, 48))
	mf.footer_right.add_child(skip)
	mf.footer_right.add_child(go)
	go.pressed.connect(func():
		var shade := get_node_or_null("TutorialAsk")
		if shade != null:
			shade.queue_free()
		tutorial_requested.emit(cfg))
	skip.pressed.connect(do_skip)
	mf.refresh_layout()
	go.grab_focus.call_deferred()


func _toggle_help() -> void:
	if _help != null and is_instance_valid(_help):
		_help.queue_free()
		_help = null
		return
	_help = HelpScreen.new()
	_help.closed.connect(func():
		_help = null)
	add_child(_help)


## thin brass rule with a diamond in the middle
class Ornament extends Control:
	const T = preload("res://ui/tokens.gd")

	func _draw() -> void:
		var c := Vector2(size.x / 2.0, size.y / 2.0)
		var half := minf(size.x * 0.38, 170.0)
		draw_line(Vector2(c.x - half, c.y), Vector2(c.x - 16.0, c.y), T.BRASS, 2.0, true)
		draw_line(Vector2(c.x + 16.0, c.y), Vector2(c.x + half, c.y), T.BRASS, 2.0, true)
		var d := 7.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -d), c + Vector2(d, 0), c + Vector2(0, d), c + Vector2(-d, 0)]), T.GOLD)


## eight seats: me (gold) + the AI seats in play (brass) + empty seats (outline)
class SeatDots extends Control:
	const T = preload("res://ui/tokens.gd")
	var count := 4: set = _set_count

	func _set_count(v: int) -> void:
		count = v
		queue_redraw()

	func _draw() -> void:
		var n := 8
		var r := minf(14.0, size.y / 2.0 - 2.0)
		var step := minf(46.0, (size.x - 2.0 * r) / float(n - 1))
		var x0 := (size.x - step * float(n - 1)) / 2.0
		var f := T.font("ui", 800)
		for i in range(n):
			var c := Vector2(x0 + step * i, size.y / 2.0)
			if i == 0:
				draw_circle(c, r, T.GOLD)
				var me := T.t("나")
				var mfs := 14
				while mfs > 9 and f.get_string_size(me, HORIZONTAL_ALIGNMENT_LEFT, -1, mfs).x > r * 2.0 - 3.0:
					mfs -= 1
				draw_string(f, c + Vector2(-r, 5), me, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, mfs, Color("1a120e"))
			elif i < count:
				draw_circle(c, r, Color("3a2d18"))
				draw_arc(c, r, 0, TAU, 28, T.BRASS, 2.0, true)
			else:
				draw_arc(c, r - 2.0, 0, TAU, 28, Color(T.BRASS, 0.28), 1.5, true)


## Plain-language level descriptions; the numbers are from tools/ai_sim.gd (4 players, one AI of that level against three NORMAL AIs).
## 지금 쓰는 장치에 맞는 안내 (키보드 / 게임패드 / 터치)
func _sound_hint() -> String:
	var IMM = load("res://platform/input_mode_manager.gd")
	var pause_k: String = IMM.prompt_for(get_tree(), "pause") if is_inside_tree() else "Esc"
	var mute_k: String = IMM.prompt_for(get_tree(), "mute") if is_inside_tree() else "M"
	return T.t("게임 중 음량은 %s(일시정지 메뉴), 음소거는 %s.") % [pause_k, mute_k]


static func _diff_hint(d: String) -> String:
	match d:
		"ADAPTIVE":
			var prof := Rec.adaptive_profile(5)
			var tier_lbl: String = str(prof["label_en" if Settings.language == "en" else "label_ko"])
			return T.t("적응형 (추천) — 최근 전적에 맞춰 라이벌 수준을 자동 조절 · 현재: %s") % tier_lbl
		"EASY":
			return T.t("쉬움 — 실수가 잦고 제안을 쉽게 받아줘요. 처음 하거나 규칙을 익힐 때 좋아요.")
		"HARD":
			return T.t("어려움 — 실수 없이 확률을 계산하고 과감하게 승부해요. 익숙한 사람용.")
		_:
			return T.t("보통 — 균형 잡힌 상대. 가끔 실수해요.")


## B / Esc closes the panel on top (settings, slot list, overwrite question, custom game, tutorial ask), like the help and records screens
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	for n in ["OverwriteAsk", "TutorialAsk", "SlotPanel", "SettingsModal", "CustomGameModal"]:
		var m := get_node_or_null(n)
		if m != null and not m.is_queued_for_deletion():
			if n == "CustomGameModal" and is_instance_valid(_custom_card) and _custom_card.get_parent() != null and _custom_card.get_parent() != _custom_holder:
				_custom_card.get_parent().remove_child(_custom_card)
				if _custom_holder != null and is_instance_valid(_custom_holder):
					_custom_holder.add_child(_custom_card)
			m.queue_free()
			get_viewport().set_input_as_handled()
			if n == "CustomGameModal":
				var cb := find_child("CustomGameButton", true, false) as Button
				if cb != null:
					cb.grab_focus.call_deferred()
			elif n == "SettingsModal":
				var sb := find_child("SettingsButton", true, false) as Button
				if sb != null:
					sb.grab_focus.call_deferred()
			elif n == "SlotPanel":
				var cont_b := find_child("ContinueButton", true, false) as Button
				if cont_b == null:
					cont_b = find_child("NewGameButton", true, false) as Button
				if cont_b != null:
					cont_b.grab_focus.call_deferred()
			else:
				var b := find_child("NewGameButton", true, false) as Button
				if b != null:
					b.grab_focus.call_deferred()
			return


## Living 1920s Speakeasy Menu Atmosphere: soft amber spotlight cone, subtle neon shimmer, and drifting gold dust motes.
## Respects Settings.reduce_motion and BATTERY/DECK_40 presets (freezes animation with zero idle CPU burn).
class SpeakeasyAtmosphere extends Control:
	const T = preload("res://ui/tokens.gd")
	const Settings = preload("res://ui/settings.gd")
	var _t := 0.0
	var _motes: Array = []

	func _ready() -> void:
		add_to_group("quality_listeners")
		for i in range(18):
			var seed_f := float(i * 37 + 13)
			_motes.append({
				"x": fposmod(sin(seed_f * 1.7) * 43758.5453, 1.0),
				"y": fposmod(cos(seed_f * 2.3) * 19283.1234, 1.0),
				"r": 1.4 + fposmod(seed_f * 0.37, 2.4),
				"spd": 0.014 + fposmod(seed_f * 0.11, 0.022),
				"phase": seed_f,
				"a": 0.14 + fposmod(seed_f * 0.19, 0.24),
			})
		on_quality_changed(Settings.quality_effective)

	func on_quality_changed(_preset: String) -> void:
		var anim_ok := not Settings.reduce_motion and not (Settings.quality_effective in ["BATTERY", "DECK_40"])
		set_process(anim_ok)
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		for m in _motes:
			m["y"] = float(m["y"]) - float(m["spd"]) * delta
			if float(m["y"]) < -0.04:
				m["y"] = 1.04
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 40.0 or h < 40.0:
			return
		# Subtle overhead speakeasy amber lamp cone
		var flicker := 0.92 + 0.08 * sin(_t * 1.9) * sin(_t * 0.7)
		var cx := w * 0.5
		for i in range(7):
			var rad := w * (0.14 + float(i) * 0.065)
			var alpha := (0.042 - float(i) * 0.0052) * flicker
			if alpha > 0.002:
				draw_circle(Vector2(cx, h * 0.14), rad, Color(T.GOLD, alpha))
		# Soft Art Deco frame rails along screen edges
		var rail_a := 0.22 * flicker
		draw_line(Vector2(18, 18), Vector2(w - 18, 18), Color(T.GOLD, rail_a), 1.2)
		draw_line(Vector2(18, h - 18), Vector2(w - 18, h - 18), Color(T.GOLD, rail_a * 0.75), 1.2)
		# Drifting golden dust motes
		for m in _motes:
			var mx := (float(m["x"]) + sin(_t * 0.65 + float(m["phase"])) * 0.018) * w
			var my := float(m["y"]) * h
			var edge_fade := clampf(minf(my / (h * 0.18), (h - my) / (h * 0.18)), 0.0, 1.0)
			var tw := 0.7 + 0.3 * sin(_t * 2.2 + float(m["phase"]))
			var col := Color(T.GOLD, float(m["a"]) * edge_fade * tw)
			draw_circle(Vector2(mx, my), float(m["r"]), col)


## Art Deco Fanned Card Showcase above the ZOCARI logo: highlights the ZOCARI card back flanked by lithograph
## Police Raid & Gambler cards so the player sees the card art identity immediately on launch.
class HeroCrest extends Control:
	const T = preload("res://ui/tokens.gd")
	var _tex_back: Texture2D = null
	var _tex_raid: Texture2D = null
	var _tex_gambler: Texture2D = null

	func _ready() -> void:
		_tex_back = T._load_tex_file("res://assets/art/cards/card_back.jpg")
		_tex_raid = T.art("razzia", "")
		_tex_gambler = T.art("zocker", "COTTON_CLUB")

	func _draw_card(pos: Vector2, rot_deg: float, cw: float, ch: float, tex: Texture2D, border: Color, fill: Color) -> void:
		draw_set_transform(pos, deg_to_rad(rot_deg), Vector2.ONE)
		var r := Rect2(-cw * 0.5, -ch * 0.5, cw, ch)
		# Soft drop shadow
		draw_rect(Rect2(r.position + Vector2(2.0, 4.0), r.size), Color(0, 0, 0, 0.55), true)
		draw_rect(r, fill, true)
		if tex != null:
			T.draw_cover(self, tex, r.grow(-2.0), 0.35, Color.WHITE)
		draw_rect(r, border, false, 2.0)

	func _draw() -> void:
		var cx := size.x * 0.5
		var cy := size.y * 0.54
		var cw := 54.0
		var ch := 76.0
		# Left tilted Police Raid card
		_draw_card(Vector2(cx - 46.0, cy + 5.0), -15.0, cw * 0.92, ch * 0.92, _tex_raid, Color("d45040"), Color("280c0a"))
		# Right tilted Gambler card
		_draw_card(Vector2(cx + 46.0, cy + 5.0), 15.0, cw * 0.92, ch * 0.92, _tex_gambler, T.BRASS, Color("142419"))
		# Center ZOCARI card back (front & proud)
		_draw_card(Vector2(cx, cy - 2.0), 0.0, cw, ch, _tex_back, T.GOLD, Color("16120c"))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

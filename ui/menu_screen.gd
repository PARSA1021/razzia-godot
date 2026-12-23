extends Control
## Title / new-game screen (Phase 10). Emits start_requested(config) or continue_requested.
## Landscape: title + main buttons on the left, the game-setup card on the right. Portrait: one scrolling column.
## The backdrop is the six venue posters, darkened; nothing here flashes (the only motion is a short fade-in, none with reduced motion).

const Demo = preload("res://ui/demo.gd")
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
const Notebook = preload("res://ui/learn/notebook.gd")
const Learning = preload("res://ui/learning.gd")
const I18n = preload("res://ui/i18n.gd")
const BackRoom = preload("res://ui/menu/back_room.gd")

## v36: who answers when an item is pointed at (each in their own voice — docs/VOICE_GUIDE.md)
## v38.1: Vito keeps his cigar and says nothing on the title screen (the user's call) — no bubble of his here.
const HOVER_LINES := {
	"ContinueButton": ["Lola", "어머, 다시 왔네? 하던 판 마저 할래?"],
	"DailyChallengeButton": ["Dutch", "오늘의 시드일세. 모두가 같은 패로 시작하지."],
	"LearnButton": ["Mack", "처음이면 Sal의 수첩부터. 손해 볼 일 없어."],
	"HowToPlayButton": ["Mack", "규칙은 간단해. 살아남는 게 어렵지."],
	"RecordsButton": ["Dutch", "장부는 거짓말을 안 하네, 자네."],
	"SettingsButton": ["Lola", "분위기 좀 바꿔 볼까?"],
}
## and what the table says while nobody points at anything
const IDLE_LINES := [
	["Lola", "경찰 냄새 안 나? 기분 탓인가."],
	["Mack", "숫자는 맞춰야지. 언제나."],
	["Dutch", "자네 자리는 비워 뒀네."],
]

signal start_requested(config)        # config["slot"] = the save slot the new game lives in
signal continue_requested(slot)
signal tutorial_requested(config, from_round)     # Sal's tutorial, then a real game with this config

var player_count := 4
var difficulty := "ADAPTIVE"
var game_mode := "CLASSIC"
var ascension := 0
var save_slot := 0                   # 0 = not chosen yet: the first empty slot (see _default_slot)
var _slot_hint: Label
var _count_label: Label
var _roster_lbl: Label
var _rule_hint: Label
var _dots: Control
var _help: Control
var _content: Control
var _portrait := false
var _built := false
var _room: Control = null
var _idle_i := 0
var _quiet := 0.0            # seconds since the last hover / focus line


func _ready() -> void:
	preload("res://engine/relic_manager.gd").use_rule_text({})          # the collection always shows today's rules
	Audio.cue("menu")
	Audio.start_music()
	Settings.load_settings()
	player_count = Settings.last_player_count
	if Demo.on():
		player_count = mini(player_count, Demo.MAX_PLAYERS)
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

## v9 "family table" backdrop: a black room, one warm lamp over a card table, blinds throwing slats of light, cigar
## smoke, film grain and thin letterbox bars. Mood borrowed from 1970s crime cinema (black field, a single light, a
## serif title); every shape is drawn here, no film imagery is used.
func _build_backdrop() -> void:
	# v36: the back room (ui/menu/back_room.gd) replaces the empty black room
	var bd := BackRoom.new()
	bd.name = "BackRoom"
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bd.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bd)
	_room = bd


## The rival who answers when an item is pointed at; after a quiet spell the table talks among itself.
func _talk_on_hover(b: Button) -> void:
	var line: Array = HOVER_LINES.get(str(b.name), [])
	var say := func():
		if _room == null or not is_instance_valid(_room):
			return
		_quiet = 0.0
		_room.seat(str(b.name) == "PlayButton")
		if line.is_empty():
			_room.say("", "")
			return
		_room.say(str(line[0]), T.t(str(line[1])))
	b.mouse_entered.connect(say)
	b.focus_entered.connect(say)


func _process(delta: float) -> void:
	if _room == null or not is_instance_valid(_room) or Settings.reduce_motion:
		return
	_quiet += delta
	if _quiet > 9.0:
		_quiet = 0.0
		var l: Array = IDLE_LINES[_idle_i % IDLE_LINES.size()]
		_idle_i += 1
		_room.say(str(l[0]), T.t(str(l[1])))
		_room.seat(false)


## ------------------------------------------------------------------ content

func _build_content() -> void:
	if _content != null:
		_content.queue_free()
	# no scroll area: the whole menu always fits the screen (FitBox scales it as one piece on a short screen)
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
	margin.add_theme_constant_override("margin_top", 56)          # clear of the language switch
	margin.add_theme_constant_override("margin_bottom", 40)
	fit.add_child(margin)
	if _room != null and is_instance_valid(_room):
		_room.portrait = _portrait
		_room.queue_redraw()
	var left := _build_left()
	if _portrait:
		var center := CenterContainer.new()
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(center)
		left.custom_minimum_size = Vector2(minf(560.0, maxf(320.0, size.x - 56.0)), 0)
		center.add_child(left)
	else:
		# v36: the menu is a column on the left; the back room (the table, the rivals) fills the right
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_child(row)
		var col := CenterContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.custom_minimum_size = Vector2(clampf(size.x * 0.38, 420.0, 600.0), 0)
		row.add_child(col)
		left.custom_minimum_size = Vector2(clampf(size.x * 0.34, 380.0, 540.0), 0)
		col.add_child(left)
		var spacer := Control.new()
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
	_fade_in([left])
	_build_lang_switch()
	for modal_name in ["TableSetupModal", "SettingsModal", "SlotPanel", "OverwriteAsk", "TutorialAsk"]:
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


## The title screen, composed like a film poster: one centred column on black. Title first, then one gold PLAY,
## then a short list of quiet text items; utilities sit on one line at the bottom. Nothing competes with PLAY.
func _build_left() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)

	var title := TitleMark.new()
	title.name = "TitleMark"
	title.custom_minimum_size = Vector2(0, 236 if not _portrait else 220)
	v.add_child(title)
	if Demo.on():
		# v29: the demo says so, under the title
		var badge := W.label(T.t("무료 데모 · 정식 버전은 스팀에서"), 15, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
		badge.name = "DemoBadge"
		v.add_child(badge)

	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	v.add_child(gap)

	var first_time := not Settings.tutorial_done
	var play := _menu_item(T.t("플레이"), true)
	play.name = "PlayButton"
	play.pressed.connect(_show_table_setup)
	v.add_child(play)
	var play_sub := W.label(_last_table_line(), 13, T.GOLD_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	play_sub.name = "LastTableLine"
	v.add_child(play_sub)

	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap2)

	if SaveStore.any_save():
		var c := _menu_item(T.t("이어하기"))
		c.name = "ContinueButton"
		c.pressed.connect(_show_slots)
		v.add_child(c)

	if not Demo.on():            # the daily seed is a six-seat Syndicate Run: full version only
		var daily := _menu_item(T.t("오늘의 시드"))
		daily.name = "DailyChallengeButton"
		daily.pressed.connect(_on_daily_start)
		v.add_child(daily)

	# v42: one way in for learning: Sal's notebook (his live lesson, the exercises and the rules)
	var tut := _menu_item(T.t("게임 배우기") + ("  ·  " + T.t("처음이라면 여기부터") if first_time and Learning.count() == 0 else "  ·  %d / %d" % [Learning.count(), Learning.total()]))
	tut.name = "LearnButton"
	tut.pressed.connect(_toggle_help)
	v.add_child(tut)

	var gap3 := Control.new()
	gap3.custom_minimum_size = Vector2(0, 14)
	v.add_child(gap3)
	v.add_child(_thin_rule())

	# one quiet line of utilities
	var util := HBoxContainer.new()
	util.alignment = BoxContainer.ALIGNMENT_CENTER
	util.add_theme_constant_override("separation", 4)
	var utils := [["RecordsButton", T.t("기록"), func(): add_child(RecordsScreen.new())], ["SettingsButton", T.t("설정"), _show_settings]]
	if OS.get_name() in ["macOS", "Windows", "Linux", "FreeBSD"] and not OS.has_feature("mobile"):
		utils.append(["QuitButton", T.t("게임 종료"), func(): get_tree().quit()])
	for k in range(utils.size()):
		var u: Array = utils[k]
		var ub := _menu_item(str(u[1]), false, 16)
		ub.name = str(u[0])
		ub.custom_minimum_size = Vector2(0, 44)
		ub.pressed.connect(u[2])
		util.add_child(ub)
		if k < utils.size() - 1:
			var dot := W.label("·", 16, Color("6d5a3a"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
			dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			util.add_child(dot)
	v.add_child(util)

	# reputation line (rank, heat unlocked, today's best): small, at the foot like a credit line
	var rec_meta := Rec.load_records()
	var rk := Rec.rank_info(int(rec_meta.get("xp", 0)))
	var max_asc := int(rec_meta.get("max_ascension", 0))
	ascension = clampi(ascension, 0, max_asc)
	var rk_name: String = str(rk["title_en" if Settings.language == "en" else "title_ko"])
	var meta_parts: Array = ["%s · %d XP" % [rk_name, int(rk["xp"])]]
	if max_asc > 0:
		meta_parts.append(T.t("열기 Lv.%d 해금") % max_asc)
	var best_combo := int((rec_meta.get("best", {}) as Dictionary).get("combo", 0)) if rec_meta.get("best", null) is Dictionary else 0
	if best_combo >= 2:
		meta_parts.append(T.t("최고 콤보 ×%d") % best_combo)
	var d_map: Dictionary = rec_meta.get("daily_best", {}) if (rec_meta.get("daily_best", null) is Dictionary) else {}
	if d_map.has(Rec.today_key()) and d_map[Rec.today_key()] is Dictionary:
		meta_parts.append(T.t("오늘 최고 %s") % T.money(int(d_map[Rec.today_key()].get("money", 0))))
	var credit := W.label("   ·   ".join(meta_parts), 12, T.GOLD_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	credit.name = "CreditLine"
	v.add_child(credit)
	# v36: progress to the next rank, a thin brass gauge under the credit line
	var gauge := XpGauge.new()
	gauge.name = "XpGauge"
	gauge.pct = float(rk["pct"])
	gauge.custom_minimum_size = Vector2(220, 10)
	gauge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	gauge.tooltip_text = T.t("다음 등급까지 %d XP") % maxi(0, int(rk["next_xp"]) - int(rk["xp"]))
	v.add_child(gauge)

	play.set_meta("default_focus", true)
	_default_btn = play
	(func():
		var fo := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
		if is_instance_valid(play) and play.is_inside_tree() and (fo == null or not is_ancestor_of(fo)):
			play.grab_focus()).call_deferred()
	return v


## Serif for the title screen: Hahmlet when the text has Hangul, Playfair Display otherwise.
static func _serif_for(text: String, weight: int) -> Font:
	for ch in text:
		var c := ch.unicode_at(0)
		if c >= 0xAC00 and c <= 0xD7A3:
			return T.font("serif", weight)
	return T.font("poster", weight)


## A title-screen item: serif text on nothing. Hover / focus: it turns gold, a thin gold rule and two diamonds frame it.
## The hero item (PLAY) is larger and always gold-edged. Keeps the project's click sound and press squash.
func _menu_item(text: String, hero := false, size_px := -1) -> Button:
	var fs := size_px if size_px > 0 else (34 if hero else 21)
	var b := W.button(text, "ghost", fs, Vector2(0, 62 if hero else 46))
	b.add_theme_font_override("font", _serif_for(text, 800 if hero else 600))
	b.add_theme_font_size_override("font_size", fs)
	var ivory := T.IVORY
	b.add_theme_color_override("font_color", T.GOLD if hero else Color(ivory, 0.86))
	b.add_theme_color_override("font_hover_color", T.GOLD_LIGHT)
	b.add_theme_color_override("font_focus_color", T.GOLD_LIGHT)
	b.add_theme_color_override("font_pressed_color", T.GOLD_LIGHT)
	var none := StyleBoxEmpty.new()
	var on := StyleBoxFlat.new()
	on.bg_color = Color(0.85, 0.65, 0.3, 0.07)
	on.border_color = Color(T.GOLD, 0.9)
	on.border_width_bottom = 2
	on.border_width_top = 0
	on.content_margin_left = 18
	on.content_margin_right = 18
	var hero_sb := StyleBoxFlat.new()
	# v36: PLAY is a brass-framed plaque on walnut (stepped Art Deco corners drawn over it), not a flat gold slab
	hero_sb.bg_color = Color(T.WALNUT_HI, 0.92)
	hero_sb.border_color = Color(T.GOLD, 0.7)
	hero_sb.set_border_width_all(2)
	hero_sb.shadow_color = Color(0, 0, 0, 0.5)
	hero_sb.shadow_size = 10
	hero_sb.content_margin_left = 40
	hero_sb.content_margin_right = 40
	for st in ["normal", "disabled"]:
		b.add_theme_stylebox_override(st, hero_sb if hero else none)
	for st in ["hover", "focus", "pressed"]:
		b.add_theme_stylebox_override(st, on if not hero else _hero_on())
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if not hero else Control.SIZE_SHRINK_CENTER
	if hero:
		b.custom_minimum_size.x = 300
	b.mouse_entered.connect(func(): Audio.play("hover"))
	b.ready.connect(func(): _talk_on_hover(b))
	# v36: pointed at / focused — two brass diamonds close in on the words (a marquee's pointer, not a box)
	b.draw.connect(func():
		var on_it := b.has_focus() or b.is_hovered()
		if hero:
			W.draw_deco_corners(b, b.size, Color(T.GOLD, 0.95 if on_it else 0.7), 14.0, 7.0, true, 1.6)
		if not on_it or b.size.x < 40.0:
			return
		var f2: Font = b.get_theme_font("font")
		var tw := f2.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
		var cy := b.size.y * 0.5
		var gap := 16.0
		var dd := 5.5 if not hero else 7.0
		for sx in [-1.0, 1.0]:
			var x: float = b.size.x * 0.5 + float(sx) * (tw * 0.5 + gap)
			b.draw_colored_polygon(PackedVector2Array([Vector2(x, cy - dd), Vector2(x + dd, cy), Vector2(x, cy + dd), Vector2(x - dd, cy)]), T.GOLD))
	for sig in ["mouse_entered", "mouse_exited", "focus_entered", "focus_exited"]:
		b.connect(sig, b.queue_redraw)     # named by the caller after creation: wire once it is in the tree
	return b


func _hero_on() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(T.WALNUT_HI.lightened(0.08), 0.96)
	s.border_color = T.GOLD
	s.set_border_width_all(2)
	s.content_margin_left = 40
	s.content_margin_right = 40
	s.shadow_color = Color(T.GOLD, 0.25)
	s.shadow_size = 14
	return s


func _thin_rule() -> Control:
	var o := Ornament.new()
	o.custom_minimum_size = Vector2(0, 14)
	return o


## Under PLAY: the table you sat at last, so a returning player knows what one more press will start.
func _last_table_line() -> String:
	var style := T.t("신디케이트 런") if game_mode == "RELIC" else T.t("클래식")
	return T.t("지난 테이블: %d명 · %s · %s") % [player_count, style, _diff_name(difficulty)]


static func _diff_name(d: String) -> String:
	return {"ADAPTIVE": T.t("적응형"), "EASY": T.t("쉬움"), "NORMAL": T.t("보통"), "HARD": T.t("어려움")}.get(d, T.t("보통"))


## ------------------------------------------------------------------ PLAY -> table setup

var _seat_btns: Array = []
var _style_cards: Dictionary = {}
var _setup_summary: Label
var _asc_box: Control
var _diff_hint_lbl: Label
var _rule_cards: Dictionary = {}
var _diff_cards: Dictionary = {}
var _preview: Control
const TablePreview = preload("res://ui/menu/table_preview.gd")


## PLAY opens one panel: the choices on the left, the table they make on the right (ui/menu/table_preview.gd). Every choice is
## the same kind of tile (what it is, one line on what it means, a tick on the chosen one), so nothing has to be read twice.
## The last choices are preselected: "PLAY, then SIT DOWN" is two presses.
func _show_table_setup() -> void:
	if has_node("TableSetupModal"):
		return
	Audio.play("card_snap")
	var wide := get_viewport_rect().size.x > get_viewport_rect().size.y
	var mf := _open_modal_frame("TableSetupModal", T.t("오늘 밤의 테이블"), T.t("고르면 오른쪽 테이블이 바로 바뀌어요") if wide else "", ModalFrame.SizePreset.LARGE)
	var cols: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	cols.add_theme_constant_override("separation", 20 if wide else 8)
	mf.body_box.add_child(cols)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 6)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_stretch_ratio = 1.75
	cols.add_child(body)

	# 1 seats
	body.add_child(_setup_heading("1", T.t("몇 명이 앉을까요?")))
	var seats := HBoxContainer.new()
	seats.add_theme_constant_override("separation", 6)
	_seat_btns = []
	for n in range(3, 9):
		var locked := Demo.on() and n > Demo.MAX_PLAYERS
		var sb := _choice_button("%d" % n, T.t("정식 버전") if locked else (T.t("추천") if n == 4 or n == 5 else (T.t("집중") if n == 3 else T.t("파티"))), 26)
		sb.name = "Seats%d" % n
		sb.custom_minimum_size = Vector2(0, 58)
		sb.disabled = locked
		if locked:
			sb.modulate = Color(1, 1, 1, 0.45)
		var cnt: int = n
		sb.pressed.connect(func():
			_set_count(cnt)
			_sync_setup())
		seats.add_child(sb)
		_seat_btns.append(sb)
	body.add_child(seats)

	# 2 style
	body.add_child(_setup_heading("2", T.t("어떤 판으로 할까요?")))
	var styles := HBoxContainer.new()
	styles.add_theme_constant_override("separation", 6)
	_style_cards = {}
	var relic_sub := T.t("데모: 1막 + 보스의 밤 (5라운드) · 유물 8종") if Demo.on() else T.t("암시장 유물로 규칙을 비트는 확장판 · 보스전")
	for st in [["CLASSIC", T.t("클래식"), T.t("유물 없이 카드와 눈치만으로 승부")], ["RELIC", T.t("신디케이트 런"), relic_sub]]:
		var card := _choice_button(str(st[1]), str(st[2]), 20)
		card.name = "Style" + str(st[0])
		card.custom_minimum_size = Vector2(0, 62)
		var mode: String = st[0]
		card.pressed.connect(func():
			game_mode = mode
			Audio.play("relic_chime" if mode == "RELIC" else "click")
			_sync_setup())
		styles.add_child(card)
		_style_cards[mode] = card
	body.add_child(styles)
	_asc_box = _build_ascension_row()
	body.add_child(_asc_box)

	# 3 rules
	body.add_child(_setup_heading("3", T.t("규칙")))
	var rules := HBoxContainer.new()
	rules.name = "HouseRulesChoice"
	rules.add_theme_constant_override("separation", 6)
	_rule_cards = {}
	for rl in [[true, T.t("하우스 룰"), T.t("추천 · 막판에 큰돈 · 허탕 단속도 $5,000")], [false, T.t("원작 룰"), T.t("1992년 보드게임 그대로")]]:
		var rc := _choice_button(str(rl[1]), str(rl[2]), 17)
		rc.name = "RulesHouse" if rl[0] else "RulesOriginal"
		rc.custom_minimum_size = Vector2(0, 54)
		var house: bool = rl[0]
		rc.pressed.connect(func():
			Settings.house_rules = house
			Settings.save_settings()
			_sync_setup())
		rules.add_child(rc)
		_rule_cards[house] = rc
	body.add_child(rules)

	# 4 rivals
	body.add_child(_setup_heading("4", T.t("라이벌 수준")))
	var dbox := HBoxContainer.new()
	dbox.name = "DifficultyChoice"
	dbox.add_theme_constant_override("separation", 6)
	_diff_cards = {}
	for dk in [["ADAPTIVE", T.t("추천 · 내 전적에 맞춤")], ["EASY", T.t("실수가 잦아요")], ["NORMAL", T.t("균형 잡힌 상대")], ["HARD", T.t("확률을 다 계산해요")]]:
		var key: String = dk[0]
		var dc := _choice_button(_diff_name(key), str(dk[1]), 17)
		dc.name = "Diff" + key
		dc.custom_minimum_size = Vector2(0, 54)
		dc.tooltip_text = _diff_hint(key)
		dc.pressed.connect(func():
			difficulty = key
			_sync_setup())
		dbox.add_child(dc)
		_diff_cards[key] = dc
	body.add_child(dbox)
	_diff_hint_lbl = null
	_count_label = null
	_roster_lbl = null
	_dots = null

	# the table itself, and what tonight will be like
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 8)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(side)
	_preview = null
	if wide:
		_preview = TablePreview.new()
		_preview.name = "TablePreview"
		_preview.custom_minimum_size = Vector2(240, 236)
		_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		side.add_child(_preview)
	_rule_hint = W.label("", 14, T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	_rule_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_rule_hint)
	side.add_child(_name_row())

	# footer: what will start, and the one button that starts it
	_setup_summary = W.label("", 15, T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	_setup_summary.name = "SetupSummary"
	_setup_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_setup_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_setup_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mf.footer_left.add_child(_setup_summary)
	var close := W.button(T.t("닫기"), "secondary", 16, Vector2(110, 48))
	close.pressed.connect(_close_table_setup)
	var go := W.button(T.t("테이블에 앉기"), "primary", 19, Vector2(220, 52))
	go.name = "NewGameButton"
	go.pressed.connect(_on_setup_start)
	mf.footer_right.add_child(close)
	mf.footer_right.add_child(go)
	mf.close_requested.connect(_close_table_setup)
	mf.refresh_layout()
	_sync_setup()
	go.grab_focus.call_deferred()


func _name_row() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	var l := W.label(T.t("내 이름"), 15, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	var name_edit := LineEdit.new()
	name_edit.name = "NameEdit"
	name_edit.text = Settings.player_name
	name_edit.placeholder_text = T.t("나")
	name_edit.max_length = Settings.NAME_MAX
	name_edit.custom_minimum_size = Vector2(0, 42)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_override("font", T.font("ui", 700))
	name_edit.add_theme_font_size_override("font_size", 17)
	name_edit.add_theme_color_override("font_color", T.TEXT)
	name_edit.add_theme_color_override("font_placeholder_color", Color(T.TEXT_DIM, 0.7))
	name_edit.add_theme_stylebox_override("normal", W.sb(T.BG_PANEL_2, Color(T.BRASS, 0.6), 1, 8, Vector4(12, 6, 12, 6)))
	name_edit.add_theme_stylebox_override("focus", W.sb(T.WALNUT_HI, T.GOLD, 2, 8, Vector4(12, 6, 12, 6)))
	name_edit.select_all_on_focus = true
	var commit := func(_t = null) -> void:
		var clean := Settings.clean_name(name_edit.text)
		if clean != Settings.player_name:
			Settings.player_name = clean
			Settings.save_settings()
		if name_edit.text != clean and not name_edit.has_focus():
			name_edit.text = clean
	name_edit.focus_entered.connect(func():
		var imm: Node = get_node_or_null("/root/InputModeManager")
		if imm != null and imm.mode == imm.Mode.GAMEPAD:
			imm.open_text_keyboard(get_tree(), name_edit))
	name_edit.text_changed.connect(commit)
	name_edit.text_submitted.connect(func(t):
		commit.call(t)
		name_edit.text = Settings.player_name
		name_edit.release_focus())
	name_edit.focus_exited.connect(func():
		commit.call()
		name_edit.text = Settings.player_name)
	hb.add_child(name_edit)
	return hb


func _setup_heading(num: String, text: String) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var n := W.label(num, 16, T.WALNUT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	var np := PanelContainer.new()
	np.add_theme_stylebox_override("panel", W.sb(T.GOLD, T.GOLD, 0, 12, Vector4(8, 1, 8, 1)))
	np.add_child(n)
	np.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(np)
	var l := W.label(text, 19, T.IVORY, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	l.add_theme_font_override("font", _serif_for(text, 700))
	hb.add_child(l)
	return hb


## a big selectable tile: main text + one short line; the chosen one is gold-framed (and says so to screen readers)
func _choice_button(main_txt: String, sub_txt: String, main_px: int) -> Button:
	var b := Button.new()
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_ALL
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 62)
	b.text = ""
	b.pressed.connect(func(): Audio.play("click"))
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	var m := W.label(main_txt, main_px, T.IVORY, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	m.add_theme_font_override("font", _serif_for(main_txt, 700))
	m.name = "Main"
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := W.label(sub_txt, 12, T.WARM_GRAY, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	s.name = "Sub"
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(m)
	vb.add_child(s)
	b.add_child(vb)
	var tick := W.label("✓", 14, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 800)
	tick.name = "Tick"
	tick.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tick.offset_left = -24.0
	tick.offset_right = -7.0
	tick.offset_top = 3.0
	tick.offset_bottom = 21.0
	tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(tick)
	b.tooltip_text = main_txt + " — " + sub_txt
	return b


func _style_choice(b: Button, on: bool) -> void:
	var sb := W.sb(T.WALNUT_HI if on else T.BG_PANEL, T.GOLD if on else Color(T.BRASS, 0.35), 2 if on else 1, 8, Vector4(10, 8, 10, 8))
	if on:
		sb.shadow_color = Color(T.GOLD, 0.18)
		sb.shadow_size = 10
	var hv := W.sb(T.BG_PANEL_2, Color(T.GOLD, 0.8), 2, 8, Vector4(10, 8, 10, 8))
	for st in ["normal", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, sb)
	for st in ["hover", "focus", "hover_pressed"]:
		b.add_theme_stylebox_override(st, hv if not on else sb)
	b.set_pressed_no_signal(on)
	var m := b.find_child("Main", true, false) as Label
	if m != null:
		m.add_theme_color_override("font_color", T.GOLD if on else T.IVORY)
	var s := b.find_child("Sub", true, false) as Label
	if s != null:
		s.add_theme_color_override("font_color", T.TEXT if on else T.TEXT_DIM)
	var tick := b.find_child("Tick", true, false) as Control      # chosen = a tick as well, never colour alone
	if tick != null:
		tick.visible = on


func _sync_setup() -> void:
	for sb in _seat_btns:
		if is_instance_valid(sb):
			_style_choice(sb, str(sb.name) == "Seats%d" % player_count)
	for k in _style_cards:
		if is_instance_valid(_style_cards[k]):
			_style_choice(_style_cards[k], k == game_mode)
	for k in _rule_cards:
		if is_instance_valid(_rule_cards[k]):
			_style_choice(_rule_cards[k], k == Settings.house_rules)
	for k in _diff_cards:
		if is_instance_valid(_diff_cards[k]):
			_style_choice(_diff_cards[k], k == difficulty)
	if _preview != null and is_instance_valid(_preview):
		_preview.players = player_count
		_preview.queue_redraw()
	if _asc_box != null and is_instance_valid(_asc_box):
		_asc_box.visible = game_mode == "RELIC" and not Demo.on()      # heat levels: full version
	if _diff_hint_lbl != null and is_instance_valid(_diff_hint_lbl):
		_diff_hint_lbl.text = _diff_hint(difficulty)
	_refresh()
	if _setup_summary != null and is_instance_valid(_setup_summary):
		var style := T.t("신디케이트 런") if game_mode == "RELIC" else T.t("클래식")
		var heat := (" · " + T.t("열기 Lv.%d") % ascension) if game_mode == "RELIC" and ascension > 0 else ""
		_setup_summary.text = T.t("%d명 · %s%s · %s · 라이벌 %s") % [player_count, style, heat, T.t("하우스 룰") if Settings.house_rules else T.t("원작 룰"), _diff_name(difficulty)]


func _build_ascension_row() -> Control:
	var asc_box := HBoxContainer.new()
	asc_box.name = "AscensionRow"
	asc_box.alignment = BoxContainer.ALIGNMENT_CENTER
	asc_box.add_theme_constant_override("separation", 10)
	var max_asc_u := int(Rec.load_records().get("max_ascension", 0))
	ascension = clampi(ascension, 0, max_asc_u)
	var asc_row := HBoxContainer.new()
	asc_row.alignment = BoxContainer.ALIGNMENT_CENTER
	asc_row.add_theme_constant_override("separation", 8)
	var asc_minus := W.button("−", "secondary", 18, Vector2(44, 36))
	var asc_plus := W.button("+", "secondary", 18, Vector2(44, 36))
	var asc_lbl := W.label("", 15, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	asc_lbl.custom_minimum_size = Vector2(150, 0)
	var asc_desc := W.label("", 12, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	asc_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	asc_desc.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	asc_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART      # v40: its one long line pushed the window past a portrait phone
	asc_desc.custom_minimum_size = Vector2(120, 0)
	var update_asc := func():
		asc_lbl.text = (T.t("열기 Lv.%d / %d") % [ascension, max_asc_u]) if max_asc_u > 0 else T.t("열기 Lv.0")
		var stage := Rec.relic_intro_stage(Settings.relic_all_rules)
		if ascension <= 0 and stage < 2:
			# v15 step-by-step introduction: say what this run has, and what comes next
			asc_desc.text = T.t("입문 1판째 · 유물만 · 다음 판에 호외가 열려요") if stage == 0 else T.t("입문 2판째 · 유물과 호외 · 다음 판에 보스가 와요")
		elif ascension <= 0:
			asc_desc.text = T.t("기본 신디케이트 런 · 제3막 보스 반칙 활성화") + ("" if max_asc_u > 0 else "  ·  " + T.t("우승하면 다음 열기 단계가 열려요"))
		else:
			var ainfo: Dictionary = RelicManager.ASCENSION_INFO[clampi(ascension - 1, 0, RelicManager.ASCENSION_INFO.size() - 1)]
			asc_desc.text = str(ainfo["en" if Settings.language == "en" else "ko"])
		asc_minus.disabled = ascension <= 0
		asc_plus.disabled = ascension >= max_asc_u
		_sync_setup_summary_only()
	asc_minus.pressed.connect(func():
		ascension = maxi(0, ascension - 1)
		update_asc.call())
	asc_plus.pressed.connect(func():
		ascension = mini(max_asc_u, ascension + 1)
		update_asc.call())
	asc_row.add_child(asc_minus)
	asc_row.add_child(asc_lbl)
	asc_row.add_child(asc_plus)
	asc_box.add_child(asc_row)
	asc_box.add_child(asc_desc)
	if Rec.relic_intro_stage(false) < 2:
		# returning players (or anyone who wants it) can skip the introduction
		var all_btn := W.button("", "ghost", 12, Vector2(0, 32))
		all_btn.name = "AllRulesToggle"
		var sync_all := func():
			all_btn.text = T.t("모든 규칙 켜짐 ✓") if Settings.relic_all_rules else T.t("모든 규칙으로 시작")
		all_btn.pressed.connect(func():
			Settings.relic_all_rules = not Settings.relic_all_rules
			Settings.save_settings()
			sync_all.call()
			update_asc.call())
		sync_all.call()
		asc_box.add_child(all_btn)
	asc_box.custom_minimum_size = Vector2(0, 36)
	update_asc.call()
	return asc_box


func _sync_setup_summary_only() -> void:
	if _setup_summary != null and is_instance_valid(_setup_summary):
		_sync_setup()


func _close_table_setup() -> void:
	var m := get_node_or_null("TableSetupModal")
	if m != null:
		remove_child(m)            # gone at once (its buttons must not be found while it waits to be freed)
		m.queue_free()
	var pb := find_child("PlayButton", true, false) as Button
	if pb != null:
		pb.grab_focus.call_deferred()


func _on_setup_start() -> void:
	Audio.play("card_snap")
	Settings.last_player_count = player_count
	Settings.last_difficulty = difficulty
	Settings.last_game_mode = game_mode
	Settings.save_settings()
	var m := get_node_or_null("TableSetupModal")
	if m != null:
		remove_child(m)            # gone at once (its buttons must not be found while it waits to be freed)
		m.queue_free()
	if not Settings.tutorial_done and Learning.count() < 3:      # a first-time player is met at the door (once; "바로 앉기" never asks again)
		_ask_tutorial()
		return
	_on_start()


var _default_btn: Button = null


## The preferences panel (Phase 29), unified onto ModalFrame + ModalStack. Closes with 닫기 or B / Esc.
func _show_settings() -> void:
	if has_node("SettingsModal"):
		return
	var mf := _open_modal_frame("SettingsModal", T.t("환경 설정"), T.t("게임 진행, 소리, 화면, 저장 슬롯 설정"), ModalFrame.SizePreset.LARGE)
	var tabs := SettingsPanel.build(1.0, {"menu": true, "tree": get_tree(), "max_size": Vector2(size.x - 160.0, maxf(140.0, size.y * 0.9 - 330.0))})          # v15: pages fit the modal body, so it never shows a scroll bar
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
	player_count = clampi(n, 3, Demo.MAX_PLAYERS if Demo.on() else 8)
	_refresh()


func _refresh() -> void:
	if _count_label != null and is_instance_valid(_count_label):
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
		# v14: 3-5 is the recommended table (AI simulations show decisions still decide games there); 6-8 is a party table
		if player_count == 3:
			_rule_hint.text = T.t("술집 4곳 · 15라운드. 한 수의 무게가 가장 커요")
		elif player_count <= 5:
			_rule_hint.text = T.t("술집 6곳 · 12라운드. 눈치싸움과 결투가 고루 나와요")
		else:
			_rule_hint.text = T.t("술집 6곳 · 12라운드. 북적이고 운이 크게 작용해요")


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
		"humanPlayerId": "P1", "names": names, "aiDifficulty": eff_diff, "slot": save_slot, "houseRules": Settings.house_rules,
	}
	if not ai_diffs.is_empty():
		cfg["aiDifficulties"] = ai_diffs
	if game_mode == "RELIC":
		cfg["relics"] = []
		cfg["ascension"] = ascension
		cfg["momentum"] = true          # v44: the Syndicate Run plays with 기세 (docs/MOMENTUM_V44.md)
		cfg.merge(Rec.relic_intro_flags(Settings.relic_all_rules or ascension > 0), true)
	return cfg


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
		"momentum": true,
		"houseRules": true,          # everyone plays the same night
	}
	if SaveStore.slot_info(save_slot)["exists"]:
		_confirm_overwrite(SaveStore.slot_info(save_slot))
		return
	start_requested.emit(cfg)


func _on_start() -> void:
	var info := SaveStore.slot_info(save_slot)
	if info["exists"]:
		_confirm_overwrite(info)          # never lose a game in progress without asking
		return
	_go_start()


func _go_start() -> void:
	if not Settings.tutorial_done and Learning.count() < 3:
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
		return T.t("읽을 수 없는 저장 파일 (불러오면 따로 보관돼요)")
	var rnd: String = T.t("마지막 라운드") if info["final"] else (T.t("라운드 %d") % int(info["round"]))
	return T.t("%d인 · %s · 진행 중") % [int(info["players"]), rnd] + "  ·  " + _when(int(info["savedAt"]))


func _refresh_slot_hint() -> void:
	if _slot_hint == null or not is_instance_valid(_slot_hint):
		return
	var info := SaveStore.slot_info(save_slot)
	if info["exists"]:
		_slot_hint.text = slot_line(info) + "\n" + T.t("새 게임을 시작하면 이 슬롯의 게임을 덮어써요 (시작 전에 한 번 더 물어봐요).")
		_slot_hint.add_theme_color_override("font_color", T.GOLD)
	else:
		_slot_hint.text = T.t("빈 슬롯에 저장해요. 다른 슬롯의 게임은 그대로 남아요.")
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
		card.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL_2 if filled else T.INK, Color(T.GOLD, 0.8) if filled else Color(T.BRASS, 0.3), 2 if filled else 1, 10, Vector4(14, 12, 14, 12)))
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
	var mf := _open_modal_frame("OverwriteAsk", T.t("슬롯 %d을 덮어쓸까요?") % int(info["slot"]), T.t("되돌릴 수 없어요"), ModalFrame.SizePreset.MEDIUM)
	var l := W.label(KoreanWrap.wrap_text(slot_line(info)), 16, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mf.body_box.add_child(l)
	var l2 := W.label(KoreanWrap.wrap_text(T.t("이 슬롯의 게임이 지워지고 되돌릴 수 없어요. 다른 슬롯은 그대로 남아요.")), 14, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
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
	cancel.name = "OverwriteCancel"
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


## v29 (demo): a finished demo game ends here - how it went, what the full version adds, and the store.
func show_demo_end(state: Dictionary = {}) -> void:
	if has_node("DemoEnd"):
		return
	var mf := _open_modal_frame("DemoEnd", T.t("데모는 여기까지예요"), T.t("끝까지 해 주셔서 고마워요"), ModalFrame.SizePreset.MEDIUM)
	var me := str(state.get("config", {}).get("humanPlayerId", "P1"))
	var place := 0
	var my_money := -1
	for p in state.get("players", []):
		if str(p["id"]) == me:
			my_money = int(p["money"])
	if my_money >= 0:
		place = 1
		for p in state.get("players", []):
			if int(p["money"]) > my_money:
				place += 1
	var relic := RelicManager.is_relic_mode(state)
	if place > 0:
		var head := T.t("%s · %d위로 마쳤어요") % [T.t("신디케이트 런 1막") if relic else T.t("클래식"), place]
		mf.body_box.add_child(W.label(head, 18, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
	mf.body_box.add_child(W.label(T.t("정식 버전에는"), 16, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
	for line in [
		T.t("3~8명 테이블, 단골 7명 모두 (Rosie · Sal · Nico 합류)"),
		T.t("신디케이트 런 3막 전체 · 유물 18종 · 열기 승천 10단계"),
		T.t("오늘의 시드: 매일 모두가 같은 판에 도전"),
		T.t("업적 20개와 카드 뒷면 6종, 라이벌 전적"),
	]:
		var l := W.label("·  " + line, 15, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mf.body_box.add_child(l)
	var note := W.label(KoreanWrap.wrap_text(T.t("데모 기록은 이 데모 안에만 남아요.")), 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mf.body_box.add_child(note)
	var close_it := func() -> void:
		var shade := get_node_or_null("DemoEnd")
		if shade != null:
			shade.queue_free()
		var pb := find_child("PlayButton", true, false) as Button
		if pb != null:
			pb.grab_focus.call_deferred()
	mf.close_requested.connect(close_it)
	var again := W.button(T.t("데모 한 판 더"), "secondary", 16, Vector2(170, 48))
	again.name = "DemoAgain"
	again.pressed.connect(close_it)
	mf.footer_right.add_child(again)
	var first: Button = again
	if Demo.STORE_URL != "":
		var wish := W.button(T.t("스팀 위시리스트에 추가"), "primary", 17, Vector2(240, 48))
		wish.name = "DemoWishlist"
		wish.pressed.connect(func(): OS.shell_open(Demo.STORE_URL))
		mf.footer_right.add_child(wish)
		first = wish
	else:
		mf.footer_left.add_child(W.label(T.t("곧 스팀 상점에서 만나요"), 15, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))
	mf.refresh_layout()
	Audio.play("relic_chime")
	first.grab_focus.call_deferred()


## First NEW GAME ever: offer Sal's tutorial once (either answer counts; the menu keeps a button to take it later).
## "Welcome to the Underground": the first time a player sits down, Sal meets them at the door with an invitation.
## Three ways in, none forced: follow Sal (3 real rounds, ~5 min), skip straight to the chosen table, or read the rules
## first. Whatever they pick, the offer never comes back (the menu keeps a Tutorial item for later).
func _ask_tutorial() -> void:
	if has_node("TutorialAsk"):
		return
	var mf := _open_modal_frame("TutorialAsk", T.t("지하에 오신 걸 환영합니다"), T.t("초대장 · 시카고, 1927"), ModalFrame.SizePreset.MEDIUM)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	mf.body_box.add_child(hb)
	var face := Portrait.new()
	face.character = "Sal"
	face.personality = "OPPORTUNIST"
	face.custom_minimum_size = Vector2(96, 96)
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hb.add_child(face)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(col)
	var who := W.label(T.t("정보원 Sal"), 14, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	col.add_child(who)
	var line := W.label(KoreanWrap.wrap_text(T.t("처음이군. 여긴 운만으로는 못 버텨. 세 판만 옆에서 보여 줄게. 직접 해 보는 게 제일 빨라.")), 18, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	line.add_theme_font_override("font", _serif_for(line.text, 800))
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(line)
	# what the three rounds teach, as a row of numbered tickets
	var lessons := HBoxContainer.new()
	lessons.add_theme_constant_override("separation", 8)
	for k in range(3):
		var txt: String = [T.t("혼자 먹기"), T.t("협상과 결투"), T.t("경찰 단속")][k]
		var tp := PanelContainer.new()
		tp.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL_2, Color(T.GOLD, 0.6), 1, 6, Vector4(10, 5, 10, 5)))
		tp.add_child(W.label("%d  %s" % [k + 1, txt], 14, T.IVORY, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
		lessons.add_child(tp)
	col.add_child(lessons)
	col.add_child(W.label(T.t("약 5분 · 언제든 건너뛸 수 있어요 · 다 마치면 업적과 XP"), 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600))

	var cfg := _config()
	var do_skip := func() -> void:
		Settings.tutorial_done = true
		Settings.save_settings()
		var shade := get_node_or_null("TutorialAsk")
		if shade != null:
			remove_child(shade)
			shade.queue_free()
		_on_start()                    # the table they chose (overwrite question included)
	var do_cancel := func() -> void:
		var shade := get_node_or_null("TutorialAsk")
		if shade != null:
			remove_child(shade)
			shade.queue_free()
		var pb := find_child("PlayButton", true, false) as Button
		if pb != null:
			pb.grab_focus.call_deferred()

	mf.close_requested.connect(do_cancel)
	var rules := W.button(T.t("Sal의 수첩 먼저"), "ghost", 15, Vector2(0, 48))
	rules.pressed.connect(func():
		do_cancel.call()
		_toggle_help())
	mf.footer_left.add_child(rules)
	var skip := W.button(T.t("규칙은 알아요 · 바로 앉기"), "secondary", 16, Vector2(0, 48))
	var go := W.button(T.t("Sal 따라 입장 · 튜토리얼"), "primary", 18, Vector2(0, 50))
	mf.footer_right.add_child(skip)
	mf.footer_right.add_child(go)
	go.pressed.connect(func():
		var shade := get_node_or_null("TutorialAsk")
		if shade != null:
			remove_child(shade)
			shade.queue_free()
		tutorial_requested.emit(cfg, 1))
	skip.pressed.connect(do_skip)
	mf.refresh_layout()
	go.grab_focus.call_deferred()


func _toggle_help() -> void:
	if _help != null and is_instance_valid(_help):
		_help.queue_free()
		_help = null
		return
	_help = Notebook.new()
	_help.closed.connect(func():
		_help = null
		var lb := find_child("LearnButton", true, false) as Button
		if lb != null:
			lb.text = T.t("게임 배우기") + "  ·  %d / %d" % [Learning.count(), Learning.total()])
	_help.lesson_requested.connect(func(from_round: int):
		tutorial_requested.emit(_config(), from_round))
	_help.play_requested.connect(func():
		_help.queue_free()
		_help = null
		_show_table_setup.call_deferred())
	add_child(_help)


## thin brass rule with a diamond in the middle
class XpGauge extends Control:
	const T = preload("res://ui/tokens.gd")
	var pct := 0.0

	func _draw() -> void:
		var r := Rect2(0, size.y * 0.5 - 2.5, size.x, 5)
		draw_rect(r, Color(T.BRASS, 0.18))
		draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(pct, 0.0, 1.0), r.size.y)), T.GOLD)
		draw_rect(r, Color(T.BRASS, 0.5), false, 1.0)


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
				draw_string(f, c + Vector2(-r, 5), me, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, mfs, T.WALNUT)
			elif i < count:
				draw_circle(c, r, T.WALNUT_HI)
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
	for n in ["OverwriteAsk", "TutorialAsk", "SlotPanel", "SettingsModal", "TableSetupModal"]:
		var m := get_node_or_null(n)
		if m != null and not m.is_queued_for_deletion():
			if n == "TableSetupModal":
				remove_child(m)
			m.queue_free()
			get_viewport().set_input_as_handled()
			var back: String = {"SettingsModal": "SettingsButton", "SlotPanel": "ContinueButton"}.get(n, "PlayButton")
			var b := find_child(back, true, false) as Button
			if b == null:
				b = find_child("PlayButton", true, false) as Button
			if b != null:
				b.grab_focus.call_deferred()
			return


## The title screen's room. Layers, back to front: black; a warm lamp pool over the table (it breathes very slowly);
## light through window blinds (slanted slats, right side); two drifting veils of cigar smoke; film grain; vignette;
## thin letterbox bars. Mood taken from 1970s crime-film posters (a black field, one light, a serif title); every
## shape is drawn here and no film imagery or logo is used. Static with reduced motion or a low-power preset.
class FamilyBackdrop extends Control:
	const T = preload("res://ui/tokens.gd")
	const Settings = preload("res://ui/settings.gd")
	var _t := 0.0
	var _grain: Array = []
	var _intro := 0.0          # 0 -> 1 in the first second: the lamp comes on (a film's first shot), then stays

	func _ready() -> void:
		add_to_group("quality_listeners")
		if Settings.reduce_motion:
			_intro = 1.0
		var r := RandomNumberGenerator.new()
		r.seed = 1927
		for i in range(140):
			_grain.append(Vector3(r.randf(), r.randf(), r.randf()))
		on_quality_changed(Settings.quality_effective)

	func on_quality_changed(_preset: String) -> void:
		var anim := not Settings.reduce_motion and not (Settings.quality_effective in ["BATTERY", "DECK_40"])
		if not anim:
			_intro = 1.0
		set_process(anim)
		queue_redraw()

	func _process(delta: float) -> void:
		_t += delta
		_intro = minf(1.0, _intro + delta / 1.1)
		queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if w < 40.0 or h < 40.0:
			return
		draw_rect(Rect2(0, 0, w, h), T.BG_DEEP)
		# the lamp: a cone from the top centre down to a pool on the table
		var on := ease(_intro, 0.4) * (0.85 + 0.15 * absf(sin(_intro * 21.0)) if _intro < 0.5 else 1.0)    # a brief flicker as it warms up
		var breathe := (1.0 + 0.04 * sin(_t * 0.6)) * (0.6 + 0.4 * on)
		var lamp := Vector2(w * 0.5, -h * 0.05)
		var pool := Vector2(w * 0.5, h * 0.64)
		for i in range(9):
			var k := float(i) / 8.0
			var rw := lerpf(w * 0.10, w * 0.55, k) * breathe
			var a := 0.055 * (1.0 - k) * 0.55 * on
			var lc := Color(0.95, 0.68, 0.32, a)
			var far := Vector2(w * 0.5, h * 1.02)
			var rw2 := rw * (far.y - lamp.y) / (pool.y - lamp.y)
			# the light thins out toward the floor: no hard edge where the cone meets the table
			draw_polygon(PackedVector2Array([lamp + Vector2(-w * 0.025, 0), lamp + Vector2(w * 0.025, 0), far + Vector2(rw2, 0), far + Vector2(-rw2, 0)]),
				PackedColorArray([lc, lc, Color(lc, 0.0), Color(lc, 0.0)]))
		draw_set_transform(pool, 0.0, Vector2(1.0, 0.32))
		for i in range(12):
			var k2 := float(i) / 11.0
			var rad := lerpf(w * 0.05, w * 0.42, k2) * breathe
			draw_circle(Vector2.ZERO, rad, Color(0.93, 0.62, 0.28, 0.05 * (1.0 - k2) * on))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# the table edge catching the light
		draw_set_transform(pool + Vector2(0, h * 0.06), 0.0, Vector2(1.0, 0.2))
		draw_arc(Vector2.ZERO, w * 0.36, PI * 0.08, PI * 0.92, 48, Color(0.75, 0.52, 0.25, 0.18), 6.0, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# blinds: slanted slats of pale light on the right wall
		var slat_a := 0.045 + 0.01 * sin(_t * 0.3)
		for i in range(7):
			var y0 := h * (0.10 + 0.075 * float(i))
			var x0 := w * 0.70
			var sc := Color(0.92, 0.82, 0.62, slat_a)
			draw_polygon(PackedVector2Array([Vector2(x0, y0), Vector2(w * 1.02, y0 - h * 0.09), Vector2(w * 1.02, y0 - h * 0.09 + h * 0.03), Vector2(x0, y0 + h * 0.03)]),
				PackedColorArray([Color(sc, 0.0), sc, sc, Color(sc, 0.0)]))
		# smoke: two slow veils (soft blobs drifting up and sideways)
		for s in range(2):
			for i in range(10):
				var ph := _t * (0.05 + 0.02 * float(s)) + float(i) * 0.7 + float(s) * 3.1
				var px := w * (0.3 + 0.4 * float(s)) + sin(ph * 1.3) * w * 0.08 + float(i) * w * 0.012
				var py := h * 0.55 - fposmod(ph * 40.0 + float(i) * 37.0, h * 0.6)
				var rr := w * (0.05 + 0.006 * float(i))
				var fade := clampf((py + h * 0.05) / (h * 0.6), 0.0, 1.0)
				draw_circle(Vector2(px, py), rr, Color(0.8, 0.74, 0.66, 0.018 * fade))
		# film grain (a new sprinkle a dozen times a second, very faint)
		var off := floorf(_t * 12.0)
		for g in _grain:
			var gx := fposmod(g.x + off * 0.137, 1.0) * w
			var gy := fposmod(g.y + off * 0.311, 1.0) * h
			draw_rect(Rect2(gx, gy, 1.5, 1.5), Color(1, 0.95, 0.85, 0.05 * g.z))
		# vignette
		for i in range(10):
			var e := float(i) * 14.0
			draw_rect(Rect2(e, e, w - 2.0 * e, h - 2.0 * e), Color(0, 0, 0, 0.055), false, 28.0)
		# letterbox bars
		var bar := clampf(h * 0.045, 18.0, 40.0)
		draw_rect(Rect2(0, 0, w, bar), Color(0, 0, 0, 0.92))
		draw_rect(Rect2(0, h - bar, w, bar), Color(0, 0, 0, 0.92))
		draw_line(Vector2(0, bar), Vector2(w, bar), Color(T.GOLD, 0.16), 1.0)
		draw_line(Vector2(0, h - bar), Vector2(w, h - bar), Color(T.GOLD, 0.16), 1.0)


## ZOCARI, set like a film title: wide-tracked serif capitals in ivory between gold hairlines, a small fanned-cards
## mark above, the tagline in spaced gold capitals and one line of copy below.
class TitleMark extends Control:
	const T = preload("res://ui/tokens.gd")
	var _back: Texture2D
	var _cop: Texture2D
	var _gam: Texture2D

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_back = T._load_tex_file("res://assets/art/cards/card_back.jpg")
		_cop = T.art("razzia", "")
		_gam = T.art("zocker", "COTTON_CLUB")

	func _spaced(f: Font, txt: String, px: int, track: float) -> float:
		var wsum := 0.0
		for ch in txt:
			wsum += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + track
		return wsum - track

	func _draw_spaced(f: Font, txt: String, px: int, track: float, cy: float, col: Color) -> void:
		var x := (size.x - _spaced(f, txt, px, track)) * 0.5
		for ch in txt:
			draw_string(f, Vector2(x, cy), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
			x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + track

	func _card(c: Vector2, rot: float, cw: float, tex: Texture2D, edge: Color) -> void:
		draw_set_transform(c, deg_to_rad(rot), Vector2.ONE)
		var r := Rect2(-cw * 0.5, -cw * 0.7, cw, cw * 1.4)
		draw_rect(Rect2(r.position + Vector2(2, 3), r.size), Color(0, 0, 0, 0.6))
		draw_rect(r, T.INK)
		if tex != null:
			T.draw_cover(self, tex, r.grow(-1.5), 0.35, Color(0.85, 0.78, 0.66))
		draw_rect(r, edge, false, 1.5)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _draw() -> void:
		var w := size.x
		var cx := w * 0.5
		var my := 34.0
		_card(Vector2(cx - 24, my + 4), -16.0, 30.0, _cop, Color("b8473a"))
		_card(Vector2(cx + 24, my + 4), 16.0, 30.0, _gam, T.BRASS)
		_card(Vector2(cx, my), 0.0, 32.0, _back, T.GOLD)
		var ly := my + 32.0
		var half := minf(w * 0.42, 230.0)
		draw_line(Vector2(cx - half, ly), Vector2(cx - 40, ly), Color(T.GOLD, 0.7), 1.0, true)
		draw_line(Vector2(cx + 40, ly), Vector2(cx + half, ly), Color(T.GOLD, 0.7), 1.0, true)
		var f := T.font("poster", 800)
		var px := int(clampf(w * 0.16, 56.0, 92.0))
		var ty := ly + 10.0 + float(px) * 0.84
		_draw_spaced(f, "ZOCARI", px, float(px) * 0.16, ty + 4.0, Color(0, 0, 0, 0.8))
		_draw_spaced(f, "ZOCARI", px, float(px) * 0.16, ty, T.IVORY)
		var ly2 := ty + 16.0
		draw_line(Vector2(cx - half, ly2), Vector2(cx + half, ly2), Color(T.GOLD, 0.7), 1.0, true)
		var d := 4.5
		for xx in [cx - half, cx + half]:
			draw_colored_polygon(PackedVector2Array([Vector2(xx, ly2 - d), Vector2(xx + d, ly2), Vector2(xx, ly2 + d), Vector2(xx - d, ly2)]), T.GOLD)
		var tf := T.font("poster", 600)
		_draw_spaced(tf, "TAKE  IT  OR  LEAVE  IT", 15, 3.0, ly2 + 28.0, Color(T.GOLD, 0.95))
		var copy := T.t("시카고, 1927 — 받을 것인가, 버릴 것인가")
		var sf := T.font("serif", 400) if copy.unicode_at(0) >= 0xAC00 else T.font("poster", 400)
		draw_string(sf, Vector2(0, ly2 + 58.0), copy, HORIZONTAL_ALIGNMENT_CENTER, w, 16, T.TEXT_DIM)

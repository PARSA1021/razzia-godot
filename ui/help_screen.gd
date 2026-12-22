extends Control
## HOW TO PLAY (Phase 10): a paged, illustrated rules guide, unified onto ModalFrame + ModalStack.
## Rules text follows docs/02_RULEBOOK (RULE-001..028). Pure presentation; opens as an overlay and emits `closed`.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")
const Settings = preload("res://ui/settings.gd")
const CardView = preload("res://ui/card_view.gd")
const Eng = preload("res://engine/engine.gd")
const Characters = preload("res://ui/characters.gd")
const Portrait = preload("res://ui/portrait.gd")

signal closed

var _frame: ModalFrame
var _fit = null
var _settled := false
var _details: Array = []           # this page's bullet blocks (folded when the page would not fit at a readable size)
var _details_open := false
var _more_btn: Button = null
var _page := 0
var _counter: Label
var _body: VBoxContainer
var _dots: Control
var _built := false
var _prev: Button
var _next: Button
var _prev_focus: Control = null
## page builders by id (_page_<id>); the reading order and the eight chapters below decide where each one sits
const PAGE_TITLES := ["목표", "한 라운드의 흐름", "카드 고르고 내기", "주사위 눈과 결과 읽기", "혼자면 전부 · 단속", "협상", "결투", "술집에 쌓이는 돈", "예시 한 판", "헷갈리기 쉬운 점", "라이벌 소개", "신디케이트 런 (유물 · 호외)", "콤보와 연속 수익"]
## v10: eight chapters, one idea per page, in the order a new player meets them at the table
const ORDER := [0, 1, 2, 10, 3, 6, 5, 4, 7, 8, 12, 9, 11]
const CATEGORIES := [
	{"name": "기초", "pages": [0, 1]},
	{"name": "카드·인물", "pages": [2, 10]},
	{"name": "주사위·결투", "pages": [3, 6]},
	{"name": "협상", "pages": [5]},
	{"name": "단속", "pages": [4]},
	{"name": "돈", "pages": [7, 8]},
	{"name": "콤보·전략", "pages": [12, 9]},
	{"name": "암시장", "pages": [11]},
]
## the one line to remember from each page (shown first, in gold): read only this and you can still play
const KEY_LINE := {
	0: "판이 끝날 때 돈이 가장 많은 사람이 이겨요.",
	1: "모두 한 장씩 동시에 내고, 술집마다 따로 정산해요.",
	2: "카드에 적힌 술집에만 낼 수 있어요.",
	3: "카드의 눈은 협상 순서와 결투 점수가 돼요.",
	4: "혼자면 전부, 경찰이 오면 도박꾼은 빈손.",
	5: "눈이 가장 높은 사람이 제안, 나머지는 수락 또는 결투.",
	6: "눈 + 주사위, 높은 쪽이 남은 돈을 전부.",
	7: "아무도 못 가져간 돈은 술집에 남아 다음 라운드로 쌓여요.",
	8: "한 판을 처음부터 끝까지 따라가 봐요.",
	9: "자주 막히는 순간을 모았어요.",
	10: "라이벌마다 성격과 고유 능력이 있어요.",
	11: "유물로 규칙을 비틀고, 3막 보스를 넘어서요.",
	12: "돈을 벌 때마다 콤보 +1, 못 벌면 끊겨요.",
}
var _titles: Array = []         # in reading order (tests and the counter read this)
var _cat_btns: Array[Button] = []


func _ready() -> void:
	_titles = ORDER.map(func(id): return PAGE_TITLES[id])
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := get_viewport()
	if vp != null:
		_prev_focus = vp.gui_get_focus_owner()

	_frame = ModalFrame.create(ModalFrame.SizePreset.LARGE, true, true)
	_frame.stack_owner = self
	add_child(_frame)
	_frame.close_requested.connect(close)
	_frame.tab_step.connect(_step_category)

	_counter = W.label("", 15, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 800)
	_frame.header_right.add_child(_counter)

	# Pinned category quick-navigation bar directly above body_scroll
	var cat_bar := _build_cat_bar()
	_frame.layout_box.add_child(cat_bar)
	_frame.layout_box.move_child(cat_bar, _frame.body_scroll.get_index())

	# v15: every page is built inside a FitBox capped at the room the modal body has, so a long page is scaled down as one
	# piece instead of scrolling or spilling off small screens (1280x720 pages 4/7, portrait phones)
	_fit = W.FitBox.new()
	_fit.min_scale = 0.62
	_fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame.body_box.add_child(_fit)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 14)
	_fit.add_child(_body)

	# Footer: Previous | Dots | Next (Primary)
	_prev = W.button(T.t("◀  이전"), "secondary", 16, Vector2(130, 44))
	_ko(_prev)
	_prev.pressed.connect(_back)
	_frame.footer_left.add_child(_prev)

	_dots = Dots.new()
	_dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dots.custom_minimum_size = Vector2(120, 32)          # v15: narrower floor so the footer fits a portrait phone
	_frame.footer_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame.footer_left.add_child(_dots)

	_next = W.button(T.t("다음  ▶"), "primary", 16, Vector2(140, 44))
	_ko(_next)
	_next.pressed.connect(func():
		if _page >= _titles.size() - 1:
			close()
		else:
			_go(_page + 1))
	_frame.footer_right.add_child(_next)

	_go(0)
	_next.grab_focus.call_deferred()


func close() -> void:
	Audio.play("click")
	closed.emit()
	if _prev_focus != null and is_instance_valid(_prev_focus) and _prev_focus.is_inside_tree() and _prev_focus.is_visible_in_tree():
		_prev_focus.grab_focus.call_deferred()
	queue_free()


## Korean labels: the title face (Cinzel) has no Hangul, so use the UI face for those buttons
func _ko(b: Button) -> void:
	b.add_theme_font_override("font", T.font("ui", 800))


func _step_category(delta: int) -> void:
	for i in range(CATEGORIES.size()):
		if CATEGORIES[i]["pages"].has(ORDER[_page]):
			var next_cat := clampi(i + delta, 0, CATEGORIES.size() - 1)
			if next_cat != i:
				_go(ORDER.find(CATEGORIES[next_cat]["pages"][0]))
			return


func _input(event: InputEvent) -> void:
	# the overlay owns the keyboard while it is open (the game screen would otherwise move its card focus)
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		close()
	elif event.is_action_pressed("ui_left"):
		_back()
	elif event.is_action_pressed("ui_right"):
		if _page < _titles.size() - 1:
			_go(_page + 1)
	elif event.is_action_pressed("tab_prev"):
		_step_category(-1)                 # v19: LB / L1 and, new, Q on the keyboard (the hint always said "Q / E")
	elif event.is_action_pressed("tab_next"):
		_step_category(1)
	elif event is InputEventJoypadButton:
		return
	elif event is InputEventKey and event.pressed and event.keycode in [KEY_UP, KEY_DOWN, KEY_ENTER, KEY_SPACE]:
		return
	else:
		return
	get_viewport().set_input_as_handled()


func _back() -> void:
	if _page > 0:
		_go(_page - 1)


func _go(i: int, _last_part: bool = false) -> void:
	var np := clampi(i, 0, _titles.size() - 1)
	if np != _page and _built:
		Audio.play("page")
	_page = np
	for c in _body.get_children():
		c.queue_free()
	_details.clear()
	_details_open = false
	_more_btn = null
	_frame.body_scroll.scroll_vertical = 0
	var cat_name := ""
	var pid: int = ORDER[_page]
	var chap := 0
	for ci in range(CATEGORIES.size()):
		if CATEGORIES[ci]["pages"].has(pid):
			cat_name = T.t(str(CATEGORIES[ci]["name"]))
			chap = ci + 1
			break
	_frame.configure(T.t(_titles[_page]), T.t("게임 방법 · %d장 %s") % [chap, cat_name])
	_counter.text = "%d / %d" % [_page + 1, _titles.size()]
	_prev.disabled = _page == 0
	_next.text = T.t("시작하기") if _page == _titles.size() - 1 else T.t("다음  ▶")
	(_dots as Dots).set_state(_titles.size(), _page)
	_key_line(T.t(str(KEY_LINE.get(pid, ""))))
	call("_page_%d" % pid)
	_update_nav()
	_built = true
	_frame.refresh_layout()
	_fit_page.call_deferred()
	if not _settled:
		_fit_when_settled()


## v39: on the very first page the frame has no width yet: its header wraps into a tall column and leaves the page almost no
## room, so "목표" opened as a cut-off strip until the player turned the page. Measure again once the layout has run.
func _fit_when_settled() -> void:
	_settled = true
	for i in 3:
		if not is_inside_tree():
			await tree_entered
		await get_tree().process_frame
	if is_inside_tree():
		_fit_page()


func _fit_page() -> void:
	if not is_instance_valid(_fit):
		return
	_frame.refresh_layout()
	var room := _frame.max_body_h_now - 4.0
	if room <= 40.0:
		return
	# v15: the key line, the lead and the picture always show; when the whole page would have to shrink below a readable
	# size, the detail bullets fold behind "자세히 보기" (open them and the page scales to fit instead)
	var need := _body.get_combined_minimum_size().y
	if not _details_open and not _details.is_empty() and need > room / 0.86:
		for d in _details:
			(d as Control).visible = false
		if _more_btn == null:
			_more_btn = W.button(T.t("자세히 보기  ▼"), "ghost", 14, Vector2(0, 36))
			_more_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_more_btn.pressed.connect(func():
				_details_open = true
				for d in _details:
					(d as Control).visible = true
				_more_btn.visible = false
				_fit_page.call_deferred())
			_body.add_child(_more_btn)
	_fit.set_max(Vector2(-1.0, room))
	_frame.refresh_layout()


func _build_cat_bar() -> Control:
	# v15: a flow row - one line on wide screens, two on a portrait phone (an 8-button row made the modal wider than 430px)
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cat_btns.clear()
	for i in range(CATEGORIES.size()):
		var cat: Dictionary = CATEGORIES[i]
		var b := W.button(T.t(cat["name"]), "secondary", 13, Vector2(64, 44))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var target_page: int = ORDER.find(cat["pages"][0])
		b.pressed.connect(func():
			Audio.play("page")
			_go(target_page))
		row.add_child(b)
		_cat_btns.append(b)
	var pw := CenterContainer.new()
	pw.add_child(InputPrompt.make("tabs", "", 12))
	row.add_child(pw)
	return row


func _update_nav() -> void:
	_prev.disabled = _page == 0
	_next.text = T.t("시작하기") if _page >= _titles.size() - 1 else T.t("다음  ▶")
	_counter.text = "%d / %d" % [_page + 1, _titles.size()]
	for i in range(CATEGORIES.size()):
		if i < _cat_btns.size():
			var is_active: bool = CATEGORIES[i]["pages"].has(ORDER[_page])
			W.set_kind(_cat_btns[i], "active" if is_active else "secondary", 13)


## ------------------------------------------------------------------ helpers

## the page's one line to remember, first and in gold (basic level); the illustration and bullets are the "more"
func _key_line(text: String) -> void:
	if text == "":
		return
	var p := PanelContainer.new()
	p.name = "KeyLine"
	p.add_theme_stylebox_override("panel", W.sb(T.WALNUT_HI, T.GOLD, 2, 8, Vector4(16, 8, 16, 8)))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var tag := W.label(T.t("핵심"), 13, T.WALNUT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	var tp := PanelContainer.new()
	tp.add_theme_stylebox_override("panel", W.sb(T.GOLD, T.GOLD, 0, 10, Vector4(8, 1, 8, 1)))
	tp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tp.add_child(tag)
	hb.add_child(tp)
	var l := W.label(text, 19, T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(l)
	p.add_child(hb)
	_body.add_child(p)

func _lead(text: String) -> void:
	var l := W.label(text, 21, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(l)


func _bullets(items: Array) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		var dot := W.label("◆", 12, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		dot.custom_minimum_size = Vector2(18, 0)
		dot.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		hb.add_child(dot)
		var l := W.label(it, 18, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(l)
		box.add_child(hb)
	box.name = "Details"
	_details.append(box)
	_body.add_child(box)


func _illus(children: Array, sep: int = 14) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", W.sb(T.EMERALD_DEEP, Color(T.BRASS, 0.5), 1, 12, Vector4(14, 14, 14, 14)))
	var hb := HFlowContainer.new()
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_theme_constant_override("h_separation", sep)
	hb.add_theme_constant_override("v_separation", 10)
	hb.alignment = FlowContainer.ALIGNMENT_CENTER
	for ch in children:
		hb.add_child(ch)
	p.add_child(hb)
	_body.add_child(p)


func _card(type: String, bar: String, sym: int, w: float = 96.0) -> CardView:
	var cv := CardView.new()
	cv.card = {"id": "help-%s-%s-%d" % [type, bar, sym], "type": type, "barId": bar, "dieSymbol": sym}
	cv.face_up = true
	cv.custom_minimum_size = Vector2(w, w * 1.385)
	cv.size = cv.custom_minimum_size
	return cv


func _tile(title: String, body: String, accent: Color = T.GOLD, w: float = 220.0) -> Control:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(w, 0)
	p.add_theme_stylebox_override("panel", W.sb(T.WALNUT, accent, 2, 10, Vector4(14, 12, 14, 14)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	v.add_child(W.label(title, 20, accent, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
	var b := W.label(body, 16, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD
	b.custom_minimum_size = Vector2(w - 28.0, 0)
	v.add_child(b)
	return p


func _arrow(text: String = "→") -> Label:
	var l := W.label(text, 34, T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	l.custom_minimum_size = Vector2(36, 0)
	return l


func _chip(text: String, color: Color, size: int = 18) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", W.sb(Color(color, 0.18), color, 2, 20, Vector4(16, 6, 16, 6)))
	p.add_child(W.label(text, size, color, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
	return p


## a venue poster with the cards lying on it
func _bar_scene(bar: String, money: String, cards: Array, out: Array = []) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var poster := PosterView.new()
	poster.bar = bar
	poster.custom_minimum_size = Vector2(150, 96)
	v.add_child(poster)
	var m := W.label(money, 24, T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
	v.add_child(m)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	for i in range(cards.size()):
		var c: Array = cards[i]
		var cv := _card(c[0], bar, c[1], 64.0)
		if i in out:
			cv.dimmed = true
			cv.out_mark = true
		row.add_child(cv)
	v.add_child(row)
	return v


## ------------------------------------------------------------------ pages

func _page_0() -> void:
	_lead("돈이 가장 많은 사람이 이겨요.")
	var chips: Array = []
	for amt in ["$5,000", "$20,000", "$50,000"]:
		chips.append(_chip(amt, T.GOLD, 22))
	chips.append(_arrow())
	chips.append(_chip("마지막에 가장 부자 = 승리", T.OK, 20))
	_illus(chips)
	_bullets([
		"3~8명이 술집 여섯 곳(THE RAINCHECK · SCARLET ALIBI · GREASED PALM · SNITCH GARDEN · VIOLET BLUFF · SMOKE & BRASS)에 쌓인 돈을 두고 겨뤄요.",
		"매 라운드 손패 5장 중 카드 1장을 비밀리에 내고, 같은 술집에 낸 사람들끼리 그 술집의 돈을 차지해요.",
		"머니 덱이 거의 바닥나면 마지막 라운드가 시작돼요(화면에 FINAL ROUND 표시). 마지막 라운드가 끝났을 때 돈이 가장 많은 사람이 승리!",
	])


func _page_1() -> void:
	_lead("한 라운드는 세 단계로 흘러가요.")
	var t: Array = [
		_tile("① 돈 배치", "딜러가 머니카드를 술집 위에 올려요. 아무도 안 가져간 돈은 다음 라운드에도 그 술집에 남아 쌓여요.", T.GOLD),
		_arrow(),
		_tile("② 비밀 선택", "손패 5장 중 1장을 몰래 골라 내요. 다른 사람이 무엇을 냈는지는 공개 전까지 알 수 없어요.", PlayerColor.RIVAL_COLORS[0]),
		_arrow(),
		_tile("③ 공개 · 정산", "모두 동시에 카드를 공개하고, 술집마다 따로 결판을 내요. 끝나면 카드를 1장 받아 손패를 다시 5장으로 채워요.", T.OK),
	]
	_illus(t, 8)
	_bullets([
		"딜러(DEALER 표시)는 라운드마다 다음 사람에게 넘어가요.",
		"내 차례가 되면 손패에서 카드를 눌러 고른 뒤 PLAY를 누르면 확정돼요.",
	])


func _die(v: int, sz: float = 54.0) -> Control:
	var d := W.DieView.new()
	d.custom_minimum_size = Vector2(sz, sz)
	d.value = v
	return d


func _ctr(c: Control) -> Control:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(c)
	return h


func _eq(parts: Array) -> Control:
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 8)
	f.alignment = BoxContainer.ALIGNMENT_CENTER
	for p in parts:
		f.add_child(p if p is Control else W.label(str(p), 30, T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800))
	return f


func _cap(text: String, color: Color = T.TEXT_DIM) -> Label:
	return W.label(text, 16, color, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)


## 카드 아래 설명이 붙은 카드 한 장
func _card_cap(type: String, bar: String, sym: int, caption: String, color: Color = T.GOLD) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.add_child(_ctr(_card(type, bar, sym, 112.0)))
	v.add_child(W.label(caption, 16, color, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
	return v


func _page_2() -> void:
	_lead("손패 5장 중 1장을 몰래 골라 내세요. 확정하기 전에는 얼마든지 바꿀 수 있어요.")
	var hand: Array = []
	var defs := [["ZOCKER", "COLIBRI", 4], ["ZOCKER", "THE_JUNGLE", 2], ["RAZZIA", "HAVANA_BAR", 3], ["ZOCKER", "LINCOLNS", 5], ["ZOCKER", "JAZZ_HOUSE", 1]]
	for d in defs:
		hand.append(_card(d[0], d[1], d[2], 84.0))
	_illus(hand, 8)
	_illus([_tile("① 고르기", "카드를 클릭·터치하거나 ← → 로 옮겨 Enter. 고른 카드는 위로 올라와요.", T.GOLD, 210.0), _arrow(),
		_tile("② 확정하기", "PLAY 버튼(또는 고른 카드를 다시 Enter)을 누르면 확정돼요. 확정 뒤에는 바꿀 수 없어요.", T.OK, 210.0), _arrow(),
		_tile("③ 공개 대기", "모두 낼 때까지 기다렸다가 한꺼번에 공개돼요. 그 전에는 남의 카드를 알 수 없어요.", PlayerColor.RIVAL_COLORS[0], 210.0)], 8)
	_bullets([
		"카드에 적힌 술집(색·이름)이 내가 노리는 술집이에요. 같은 술집에 카드를 낸 사람끼리 그 돈을 두고 겨뤄요.",
		"카드는 종류(도박꾼 / 경찰)와 주사위 눈(1~6)이 있어요.",
	])


func _page_3() -> void:
	_lead("카드의 점(주사위 눈)은 두 군데에 쓰여요. 이 게임에 별표는 없어요.")
	_illus([_card_cap("ZOCKER", "HAVANA_BAR", 5, "눈 5"), _card_cap("ZOCKER", "HAVANA_BAR", 2, "눈 2")], 36)
	var win := Eng.duel_win_probability(5, 2, true)
	var f := _eq([W.label("눈", 17, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700), "5", "+", _die(4, 46), "=", "9"])
	_illus([_tile("용도 ①  제안 순서", "협상에서 눈이 가장 높은 사람이 먼저 돈을 나눠 제안해요. 눈이 같으면 딜러에게서 더 먼 자리의 사람이 먼저예요.", T.GOLD, 300.0),
		_tile("용도 ②  결투 점수", "결투에서 점수 = 카드의 눈 + 굴린 주사위(1~6). 점수가 높은 쪽이 이겨요.", T.DANGER, 300.0)], 12)
	_illus([W.label("결투 점수 계산 예 (카드 눈 5, 주사위 4)", 17, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700), f], 16)
	_bullets([
		T.t("예: 눈 5 대 눈 2 결투에서 눈 5 쪽이 결투를 선언했다면 이길 확률은 약 %d%%예요(엔진이 36가지 주사위 조합을 모두 센 값). 눈 차이가 클수록 유리하지만, 주사위 운이 남아 있어요.") % roundi(win * 100.0),
		"동점이면 결투를 선언한 사람이 이겨요.",
		"결과는 색만으로 알려주지 않아요. 승/패 글자와 ▲▼ 표시, 점수 숫자가 함께 나와요.",
	])


func _page_4() -> void:
	_lead("술집마다 따로 결판을 내요. 먼저 혼자인지, 경찰이 있는지를 봐요.")
	var s1 := _bar_scene("HAVANA_BAR", "$35,000", [["ZOCKER", 4]])
	var r1 := VBoxContainer.new()
	r1.add_child(_chip("도박꾼 혼자 → 돈 전부", T.OK, 17))
	var s2 := _bar_scene("COTTON_CLUB", "$30,000", [["ZOCKER", 4], ["ZOCKER", 2], ["RAZZIA", 3]], [0, 1])
	var r2 := VBoxContainer.new()
	r2.add_child(_chip("도박꾼 퇴장", T.DANGER, 17))
	r2.add_child(_chip("단속한 사람이 돈 차지", T.OK, 17))
	var s3 := _bar_scene("LINCOLNS", "$20,000", [["RAZZIA", 5]])
	var r3 := VBoxContainer.new()
	r3.add_child(_chip("도박꾼 없음 → 돈 그대로", T.TEXT_DIM, 17))
	_illus([s1, r1, _spacer(20), s2, r2, _spacer(20), s3, r3], 10)
	_bullets([
		"도박꾼이 한 명뿐이면 그 술집의 돈이 전부 그 사람 몫이에요.",
		"경찰 카드와 도박꾼이 함께 있으면 도박꾼은 한 푼도 못 받고, 경찰 카드를 낸 사람들끼리 돈을 두고 겨뤄요(경찰 카드가 여럿이면 눈이 가장 높은 사람이 먼저 제안).",
		"경찰 카드만 있고 도박꾼이 없으면 아무도 돈을 못 받고 돈은 술집에 남아요.",
		"아무도 카드를 내지 않은 술집의 돈도 그대로 남아 다음 라운드에 쌓여요.",
	])


func _page_5() -> void:
	_lead("한 술집에 도박꾼이 둘 이상이면 협상이 열려요.")
	_illus([
		_tile("① 제안", "눈이 가장 높은 사람이 술집의 돈을 나눠 제안해요. 자기 몫도 정할 수 있어요.", T.GOLD, 200.0),
		_arrow(),
		_tile("② 응답", "나머지는 각자 수락하거나 결투를 선언해요.", PlayerColor.RIVAL_COLORS[0], 200.0),
		_arrow(),
		_tile("③ 정산", "모두 수락하면 제안대로 받아요. 거절이 있으면 결투로 남은 돈을 가려요.", T.OK, 200.0),
	], 8)
	_bullets([
		"수락한 사람은 제안받은 금액을 받고 빠져요. 나머지 돈은 결투 승자가 가져가요.",
		"협상 화면은 단계(제안 → 응답 → 결투 → 정산)를 위에 보여주고, 지금 내가 할 일을 한 줄로 알려줘요.",
		"제안할 때는 상대가 결투를 걸었을 때의 기대값(화면에 표시)보다 후하게 주면 수락될 가능성이 높아요.",
	])


func _page_6() -> void:
	_lead("결투는 각자 주사위를 한 번 굴려 점수를 비교해요.")
	var a := VBoxContainer.new()
	a.add_theme_constant_override("separation", 6)
	a.add_child(_ctr(_card("ZOCKER", "THE_JUNGLE", 5, 96.0)))
	a.add_child(_eq(["5", "+", _die(3, 44), "=", "8"]))
	a.add_child(_chip("동점 · 패", T.DANGER, 16))
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", 6)
	b.add_child(_ctr(_card("ZOCKER", "THE_JUNGLE", 2, 96.0)))
	b.add_child(_eq(["2", "+", _die(6, 44), "=", "8"]))
	b.add_child(_chip("결투 선언 · 동점이라 승", T.OK, 16))
	var a2 := a
	_illus([a2, W.label("VS", 30, T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800), b], 26)
	_bullets([
		"점수 = 카드의 눈 + 굴린 주사위. 높은 쪽이 이기고, 위 예처럼 동점이면 결투를 선언한 사람이 이겨요(위 그림은 눈 2 쪽이 선언한 경우).",
		"승자는 그 술집에 남은 돈을 전부 가져가요.",
		"3명 이상이 거절하면 결투가 이어져요. 셋이 모두 거절하면 눈이 가장 높은 사람과 가장 낮은 사람이 먼저 겨루고, 이긴 쪽이 남은 한 명과 겨뤄요. 넷 이상이면 눈이 낮은 순서대로 현재 승자와 차례로 겨뤄요.",
		"결투 화면은 (1) 누가 왜 겨루는지 (2) 주사위 굴리기 (3) 결과 공개 (4) 점수 계산 (5) 승패 (6) 돈이 어떻게 움직였는지 순서로 보여줘요. 결과를 보기 전에는 넘어가지 않아요.",
	])


func _page_7() -> void:
	_lead("안 가져간 돈은 술집에 남고, 딜러가 7번째 머니카드를 얹을 술집을 고를 수 있어요.")
	var before := _bar_scene("JAZZ_HOUSE", "$20,000", [])
	var plus := _chip("+ $10,000 (딜러가 올림)", T.GOLD, 18)
	var after := _bar_scene("JAZZ_HOUSE", "$30,000", [])
	_illus([before, _arrow(), plus, _arrow(), after], 10)
	_bullets([
		"라운드 시작에 딜러가 머니카드를 뽑아 왼쪽 술집부터 한 장씩 올려요(4~8명 기준 6장).",
		"남는 한 장(총 7장)은 딜러가 고른 술집에 올려요. 화면에는 \"전 → +금액 → 후\"로 보여요.",
		"누가 얼마를 얹었는지 기록되는 것은 딜러의 이 한 장뿐이에요. 플레이어들이 따로 돈을 보태는 규칙은 없어서 그런 표시는 하지 않아요.",
		"3명일 때는 쓰는 술집과 장수가 달라요(활성 술집만 사용).",
	])


func _page_8() -> void:
	_lead("한 라운드를 처음부터 끝까지 따라가 봅시다.")
	_illus([_bar_scene("THE_JUNGLE", "$30,000", [["ZOCKER", 5], ["ZOCKER", 2]]), _arrow("①"), _chip("눈 5가 제안", T.GOLD, 17)], 10)
	_bullets([
		"1. 스니치 가든에 $30,000이 쌓였고, 나(눈 5)와 상대(눈 2)가 모두 ZOCKER를 냈어요.",
		"2. 눈이 더 높은 내가 제안자예요. 나 $20,000 / 상대 $10,000으로 제안했어요.",
		"3a. 상대가 수락 → 나 +$20,000, 상대 +$10,000. 스니치 가든은 $0.",
		"3b. 상대가 결투 선언 → 눈 5 + 주사위 대 눈 2 + 주사위. 높은 쪽이 $30,000 전부를 가져가요(동점이면 결투를 선언한 상대 승).",
		"4. 라운드가 끝나면 카드를 1장 받고 딜러가 다음 사람으로 넘어가요.",
		"5. 머니 덱이 바닥나는 마지막 라운드까지 끝났을 때 가장 부자가 승리!",
	])


func _page_9() -> void:
	_lead("처음 하면 많이 헷갈리는 점들")
	var rows := [
		["별표가 있나요?", "없어요. 카드의 점(주사위 눈)과 굴린 주사위 숫자만 써요.", T.GOLD],
		["내 눈이 높으면 항상 이기나요?", "아니에요. 결투 점수에는 주사위(1~6)가 더해져 눈 차이가 작으면 뒤집혀요.", T.DANGER],
		["동점이면?", "결투를 선언한 사람이 이겨요.", T.OK],
		["경찰 카드만 내면?", "도박꾼이 없으면 돈을 못 받아요. 돈은 술집에 남아요.", T.POLICE_BLUE.lightened(0.3)],
		["건너뛰기는?", "연출만 빠르게 넘겨요. 결과는 바뀌지 않고, 이긴 사람·금액은 항상 화면에 남아요.", T.TEXT_DIM],
	]
	var sum := VBoxContainer.new()
	sum.add_theme_constant_override("separation", 10)
	for r in rows:
		var hb := VBoxContainer.new()
		hb.add_child(W.label(r[0], 18, r[2], "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
		var l := W.label(r[1], 17, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		hb.add_child(l)
		sum.add_child(hb)
	_illus([sum])
	_bullets(["조작: 카드는 클릭/터치 또는 ←→ + Enter, 취소는 Esc, 소리 끄기는 M."])


func _spacer(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	return c


func _page_10() -> void:
	_lead("라이벌들은 저마다 다른 스타일과 성향을 지니고 있어요. 협상 중 대사와 반응을 통해 상대의 성향을 파악해 보세요.")
	# duel-call share measured by tools/cast_sim.gd (the real cast, 6 players, all NORMAL, 600 games, v39; the old 51/69/86 predated the v13 negotiation model): how often each archetype answers an offer with DUEL
	var stat := {"CONSERVATIVE": 28, "OPPORTUNIST": 34, "AGGRESSIVE": 48}
	var tiles: Array = []
	var cols := {"CONSERVATIVE": PlayerColor.RIVAL_COLORS[0], "OPPORTUNIST": T.GOLD, "AGGRESSIVE": T.DANGER}
	for k in ["CONSERVATIVE", "OPPORTUNIST", "AGGRESSIVE"]:
		var inf: Dictionary = Characters.info(k)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		var face := Portrait.new()
		face.personality = k
		face.character = {"CONSERVATIVE": "Rosie", "OPPORTUNIST": "Lola", "AGGRESSIVE": "Mack"}[k]      # v39: the real rivals (was a cartoon face from another game)
		face.custom_minimum_size = Vector2(72, 72)
		face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(face)
		col.add_child(_tile("%s" % inf["label"], T.t("%s\n제안에 결투로 답하는 비율: 약 %d%%") % [inf["blurb"], stat[k]], cols[k], 280.0))
		tiles.append(col)
	_illus(tiles, 12)
	_bullets([
		"수치는 6인·보통 난이도 기준 평균이에요. 실제로는 판돈과 상황에 따라 달라져요.",
		"라이벌 수준은 쉬움 / 보통 / 어려움이에요. 어려움은 확률을 꼼꼼히 읽고 과감하게 승부해요.",
		"성향은 인물마다 정해져 있어서, 같은 라이벌은 어느 자리에 앉아도 자기 스타일대로 맞서요.",
	])


func _page_11() -> void:
	_lead("신디케이트 런은 암시장 유물 18종, 시카고 호외, 3막 보스전, 원한 현상금이 더해진 확장 모드예요.")
	var t: Array = [
		_tile("① 시작 유물 선택", "게임을 시작할 때 결투형·경제형·정보형 중 유물 하나를 무료로 골라요.", T.GOLD, 210.0),
		_arrow(),
		_tile("② 암시장 & 시카고 호외", "라운드 사이 암시장에서 유물을 사고팔고, 짝수 라운드의 호외에 대비해요.", PlayerColor.RIVAL_COLORS[0], 210.0),
		_arrow(),
		_tile("③ 원한 현상금 & 50% 정산", "원한 라이벌을 꺾으면 현상금을 받고, 가진 유물은 게임이 끝날 때 값의 절반으로 돌려받아요.", T.OK, 210.0),
	]
	_illus(t, 8)
	_bullets([
		"시작 유물 3종: 행운의 동전(결투 +1), 보호세 수금원(혼자 차지한 술집 판돈 +15%), 비밀 정보원(라이벌 1명의 행선지).",
		"유물은 일반·고급·희귀·전설 4등급. 전설은 2막(4라운드)부터 드물게 나와요. 유물 결투 보너스는 합쳐서 최대 +3.",
		"유물 자산: 유물은 최대 5칸(3인전 4칸)까지 가질 수 있어요. 팔거나 게임이 끝나면 값의 50%를 돌려받으니, 늦게 사는 유물은 신중히 고르세요.",
		"클래식 모드: 유물과 호외 없이 1992년 보드게임 규칙 그대로 즐겨요.",
		"크레딧 및 라이선스: 게임 원작 Stefan Dorra (1992) · 벡터 아이콘 game-icons.net (CC BY 3.0: Delapouite, Lorc, Andy Meneely, Skoll). 상세 내용은 CREDITS.md 파일 참조.",
	])


## ------------------------------------------------------------------ small drawn controls

class Dots extends Control:
	const T = preload("res://ui/tokens.gd")
	var n := 1
	var cur := 0

	func set_state(p_n: int, p_cur: int) -> void:
		n = p_n
		cur = p_cur
		queue_redraw()

	func _draw() -> void:
		var step := 26.0
		var x0 := (size.x - step * float(n - 1)) / 2.0
		for i in range(n):
			var c := Vector2(x0 + step * i, size.y / 2.0)
			if i == cur:
				draw_circle(c, 7.0, T.GOLD)
			else:
				draw_circle(c, 5.0, Color(T.BRASS, 0.45))


## venue poster (cover-cropped) with a coloured frame
class PosterView extends Control:
	const T = preload("res://ui/tokens.gd")
	var bar := "COLIBRI"

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var col := T.bar_color(bar)
		var tex := T.art("bar", bar)
		if tex != null:
			T.draw_cover(self, tex, r, 0.35)
		else:
			draw_rect(r, col.darkened(0.5))
		draw_rect(r, col, false, 3.0)
		var f := T.font("title", 800)
		var name := T.bar_name(bar)
		var band := Rect2(0, size.y - 24.0, size.x, 24.0)
		draw_rect(band, Color(0, 0, 0, 0.62))
		draw_string(f, Vector2(0, size.y - 7.0), name, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14, T.GOLD)


## v10: the combo meter, shown as the real widget at three moments of a streak
func _page_12() -> void:
	_lead("내가 돈을 받을 때마다 콤보가 한 칸씩 쌓여요. 라운드를 넘어 이어지고, 결투·협상·단속 중에도 계속 보여요.")
	var CM = load("res://ui/combo_meter.gd")
	var shots := []
	for spec in [[[[55000, "THE RAINCHECK"]], 0, ""], [[[30000, "거래 성사"], [5000, "부패한 경관"], [20000, "결투 승리"]], 0, ""], [[], 0, "break"]]:
		var m: Control = CM.new()
		m.custom_minimum_size = Vector2(206, 104)
		m.size = m.custom_minimum_size
		for e in spec[0]:
			m.add(int(e[0]), "%s  +%s" % [T.t(str(e[1])), T.money(int(e[0]))], true)
		m.shown_total = float(m.total)
		if str(spec[2]) == "break":
			m.set_meta("help_break", true)
		m.modulate.a = 1.0
		shots.append(m)
	shots[2].show_broken_static(4, T.t("결투 패배"))
	_illus([shots[0], _arrow(), shots[1], _arrow(), shots[2]], 10)
	_illus([
		_chip("+1  돈을 받음 (술집 · 거래 · 결투 · 단속 · 유물 현금)", T.OK, 15),
		_chip("끊김  돈 못 번 라운드 · 결투 패배 · 단속에 걸림", T.DANGER, 15),
	], 10)
	_bullets([
		"미터의 큰 숫자는 이번 라운드 수익이에요. 라운드가 끝나면 라운드 결과 화면과 같은 숫자로 맞춰져요.",
		"콤보는 보여주는 기록이에요. 돈 계산은 바뀌지 않아요. 3·5·7라운드 연속 수익이면 축하 연출이 나와요.",
		"한 게임의 최고 콤보는 결과 화면과 기록에 남아요. 지난 기록을 넘으면 신기록!",
	])

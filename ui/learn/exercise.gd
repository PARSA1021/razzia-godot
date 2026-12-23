extends VBoxContainer
## v42: one hands-on exercise of Sal's notebook. A small situation on the felt, a few things to pick, and what then happens.
## Nothing can be lost; a wrong pick shows its consequence and the player picks again. Every number that a rule decides comes
## from the engine (duel odds, the raid fee), so an exercise can never teach something the game does not do.

signal solved(id: String)

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")
const Settings = preload("res://ui/settings.gd")
const Eng = preload("res://engine/engine.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const CardView = preload("res://ui/card_view.gd")
const Portrait = preload("res://ui/portrait.gd")
const HelpScreen = preload("res://ui/help_screen.gd")
const ComboMeter = preload("res://ui/combo_meter.gd")

const COMBO_GOAL := 3

var id := ""
var picks: Array[Button] = []
var result := ""                    # "" | "ok" | "no" (the last pick)
var _ask: Label
var _rows: VBoxContainer
var _stage: HFlowContainer          # the row being filled
var _say: Label
var _say_box: PanelContainer
var _face: Portrait
var _judge: Callable = Callable()
var _busy := false


func setup(p_id: String) -> void:
	id = p_id
	add_theme_constant_override("separation", 12)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	add_child(top)
	_face = Portrait.new()
	_face.character = "Sal"
	_face.personality = "OPPORTUNIST"
	_face.custom_minimum_size = Vector2(66, 66)
	_face.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_face)
	_ask = W.label("", 18, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	_ask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ask.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ask.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_ask)
	var felt := PanelContainer.new()
	felt.add_theme_stylebox_override("panel", W.sb(T.EMERALD_DEEP, Color(T.BRASS, 0.5), 1, 10, Vector4(12, 12, 12, 12)))
	add_child(felt)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 12)
	felt.add_child(_rows)
	_row_break()
	_say_box = PanelContainer.new()
	_say_box.custom_minimum_size = Vector2(0, 62)
	add_child(_say_box)
	_say = W.label("", 16, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	_say.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_say.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_say_box.add_child(_say)
	_speak("하나를 골라 봐. 틀려도 잃는 건 없어.", "")
	call("_ex_" + id)


func _question(text: String) -> void:
	_ask.text = KoreanWrap.wrap_text(text)


## tone: "" neutral | "ok" | "no"
func _speak(text: String, tone: String) -> void:
	_say.text = KoreanWrap.wrap_text(T.t(text))
	var line: Color = {"ok": T.OK, "no": T.WINE_LIGHT}.get(tone, Color(T.BRASS, 0.45))
	_say_box.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL_2 if tone == "" else T.WALNUT_HI, line, 2 if tone != "" else 1, 8, Vector4(16, 8, 16, 8)))


func _finish(ok: bool, text: String, key := "") -> void:
	result = "ok" if ok else "no"
	_face.emotion = "CONFIDENT" if ok else "NEUTRAL"
	_speak(("✓  " if ok else "✕  ") + text, result)
	for b in picks:
		if b.get_meta("pick", "") == key:
			_mark(b, T.OK if ok else T.WINE_LIGHT)
	if ok:
		Audio.play("tutorial_bell")
		for b in picks:
			b.disabled = b.get_meta("pick", "") != key
		solved.emit(id)
	else:
		Audio.play("click")


func _mark(b: Button, col: Color) -> void:
	for st in ["normal", "hover"]:
		b.add_theme_stylebox_override(st, W.sb(T.WALNUT_HI, col, 3, 10, Vector4(8, 8, 8, 8)))


## A pickable tile around any drawn content: one real Button, so mouse, touch, keyboard and pad all work the same.
func _pick(key: String, content: Control) -> Button:
	var b := Button.new()
	b.name = "Pick_" + key
	b.set_meta("pick", key)
	b.add_theme_stylebox_override("normal", W.sb(T.WALNUT, Color(T.BRASS, 0.55), 1, 10, Vector4(8, 8, 8, 8)))
	b.add_theme_stylebox_override("hover", W.sb(T.WALNUT_HI, T.BRASS, 2, 10, Vector4(8, 8, 8, 8)))
	b.add_theme_stylebox_override("pressed", W.sb(T.WALNUT_DEEP, T.GOLD, 2, 10, Vector4(8, 8, 8, 8)))
	b.add_theme_stylebox_override("disabled", W.sb(T.DISABLED_BG, T.DISABLED_BORDER, 1, 10, Vector4(8, 8, 8, 8)))
	b.add_theme_stylebox_override("focus", W.focus_ring(10, -3.0))
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 10)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in content.find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		(c as Control).focus_mode = Control.FOCUS_NONE
	m.add_child(content)
	b.add_child(m)
	var fit := func(): b.custom_minimum_size = m.get_combined_minimum_size()
	m.minimum_size_changed.connect(fit)
	b.ready.connect(fit)
	b.mouse_entered.connect(func(): Audio.play("hover"))
	b.pressed.connect(func():
		if not _busy and _judge.is_valid():
			_judge.call(key))
	picks.append(b)
	_stage.add_child(b)
	return b


func _col(parts: Array, sep := 4) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	for p in parts:
		v.add_child(p)
	return v


func _line(text: String, px := 15, col: Color = T.TEXT, weight := 700) -> Label:
	return W.label(text, px, col, "ui", HORIZONTAL_ALIGNMENT_CENTER, weight)


func _cash(n: int, px := 22) -> Label:
	return W.label(T.money(n), px, T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)


func _poster(bar: String, w := 136.0, h := 74.0) -> Control:
	var p = HelpScreen.PosterView.new()
	p.bar = bar
	p.custom_minimum_size = Vector2(w, h)
	return p


func _card(type: String, bar: String, eye: int, w := 72.0) -> Control:
	var cv := CardView.new()
	cv.card = {"id": "learn-%s-%s-%d" % [type, bar, eye], "type": type, "barId": bar, "dieSymbol": eye}
	cv.face_up = true
	cv.custom_minimum_size = Vector2(w, w * 1.385)
	cv.size = cv.custom_minimum_size
	cv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return cv


func _head(who: String, px := 62.0) -> Control:
	var f := Portrait.new()
	f.character = who
	f.custom_minimum_size = Vector2(px, px)
	f.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return f


func _row_break() -> void:
	_stage = HFlowContainer.new()
	_stage.alignment = FlowContainer.ALIGNMENT_CENTER
	_stage.add_theme_constant_override("h_separation", 12)
	_stage.add_theme_constant_override("v_separation", 10)
	_rows.add_child(_stage)


## ------------------------------------------------------------------ 1 자리에 앉기

const SEAT_POTS := {"HAVANA_BAR": 50000, "THE_JUNGLE": 30000, "COLIBRI": 10000, "LINCOLNS": 15000}
const SEAT_HAND := [["COLIBRI", 4], ["THE_JUNGLE", 2], ["LINCOLNS", 5]]


static func seat_answer() -> String:
	var best := ""
	for c in SEAT_HAND:
		if best == "" or int(SEAT_POTS[c[0]]) > int(SEAT_POTS[best]):
			best = c[0]
	return best


func _ex_seat() -> void:
	_question(T.t("돈이 제일 많은 술집을 노리고 싶지? 네 손패는 이 세 장이야. 어느 카드를 낼래?"))
	var pots := HBoxContainer.new()
	pots.add_theme_constant_override("separation", 10)
	for b in SEAT_POTS:
		pots.add_child(_col([_poster(b, 124.0, 52.0), _cash(SEAT_POTS[b], 20)], 2))
	_stage.add_child(pots)
	_row_break()
	for c in SEAT_HAND:
		_pick(c[0], _card("ZOCKER", c[0], c[1], 80.0))
	_judge = func(key: String) -> void:
		var top := "HAVANA_BAR"
		if key == seat_answer():
			_finish(true, T.t("그거야. %s가 걸린 %s에는 낼 카드가 없으니 그림의 떡이지. 갈 수 있는 곳 중엔 여기가 제일 커.") % [T.money(SEAT_POTS[top]), T.bar_name(top)], key)
		else:
			_finish(false, T.t("그 카드로는 %s에만 갈 수 있어. 거긴 %s뿐이야. 카드에 적힌 술집과 위의 돈을 맞춰 봐.") % [T.bar_name(key), T.money(SEAT_POTS[key])], key)


## ------------------------------------------------------------------ 2 돈이 쌓이는 곳

const DEALER_POTS := {"COTTON_CLUB": 10000, "COLIBRI": 15000, "JAZZ_HOUSE": 40000}
const DEALER_CARD := "COLIBRI"
const DEALER_EXTRA := 20000


func _ex_money() -> void:
	_question(T.t("이번 라운드 딜러는 너야. 머니카드 %s 한 장을 원하는 술집에 얹을 수 있어. 넌 이 카드를 낼 생각이고. 어디에 얹을래?") % T.money(DEALER_EXTRA))
	_stage.add_child(_col([_card("ZOCKER", DEALER_CARD, 4, 86.0), _line(T.t("내가 낼 카드"), 13, T.TEXT_DIM)]))
	var cash := {}
	for b in DEALER_POTS:
		cash[b] = _cash(DEALER_POTS[b])
		_pick(b, _col([_poster(b), cash[b]]))
	_judge = func(key: String) -> void:
		for b in DEALER_POTS:
			cash[b].text = T.money(DEALER_POTS[b] + (DEALER_EXTRA if b == key else 0))
		if key == DEALER_CARD:
			_finish(true, T.t("%s → %s. 네가 갈 판을 네 손으로 키웠어. 아무도 못 가져가면 그 돈은 다음 라운드까지 남아.") % [T.money(DEALER_POTS[key]), T.money(DEALER_POTS[key] + DEALER_EXTRA)], key)
		else:
			_finish(false, T.t("거긴 네가 안 갈 판이잖아. 남 좋은 일이지. 미끼로 쓰는 고수도 있지만, 먼저 네 판부터 키워."), key)


## ------------------------------------------------------------------ 3 경찰 단속

const RAID_SPOTS := {"HAVANA_BAR": [40000, ["Lola", "Mack"]], "LINCOLNS": [60000, []], "COLIBRI": [20000, ["Dutch"]]}


## what a lone police card brings home under the house rules
static func raid_take(money: int, gamblers: int) -> int:
	return money if gamblers > 0 else mini(Eng.HOUSE_RAID_FEE, money)


func _ex_raid() -> void:
	_question(T.t("소문을 들었어. 누가 어디로 갈지 다 나왔지. 경찰 카드가 한 장 있어. 어디를 덮칠래?"))
	for b in RAID_SPOTS:
		var heads := HBoxContainer.new()
		heads.alignment = BoxContainer.ALIGNMENT_CENTER
		heads.custom_minimum_size = Vector2(0, 50)
		for who in RAID_SPOTS[b][1]:
			heads.add_child(_head(who, 48.0))
		if (RAID_SPOTS[b][1] as Array).is_empty():
			heads.add_child(_line(T.t("아무도 없음"), 14, T.TEXT_DIM))
		_pick(b, _col([_poster(b, 150.0), _cash(RAID_SPOTS[b][0]), heads]))
	_judge = func(key: String) -> void:
		var best := 0
		for b in RAID_SPOTS:
			best = maxi(best, raid_take(RAID_SPOTS[b][0], RAID_SPOTS[b][1].size()))
		var got := raid_take(RAID_SPOTS[key][0], RAID_SPOTS[key][1].size())
		if (RAID_SPOTS[key][1] as Array).is_empty():
			_finish(false, T.t("허탕이야. 잡을 도박꾼이 없으면 수고비 %s뿐이고 나머지 돈은 그대로 남아. 경찰은 사람이 모인 곳에 써.") % T.money(got), key)
		elif got == best:
			_finish(true, T.t("단속 성공. 둘 다 빈손으로 쫓겨나고 %s는 전부 네 거야. 남이 키운 판을 뺏는 칼이지.") % T.money(got), key)
		else:
			_finish(false, T.t("단속은 됐어. %s를 챙겼지. 그런데 사람도 돈도 더 많은 데가 있었어.") % T.money(got), key)


## ------------------------------------------------------------------ 4 협상

const NEGO_POT := 40000
const NEGO_ME := 4
const NEGO_RIVAL := 3
const NEGO_OFFERS := [5000, 10000, 20000, 35000]


## what the duel is worth to the one who calls it
static func duel_worth(caller_eye: int, other_eye: int, pot: int) -> int:
	return int(round(Eng.duel_win_probability(caller_eye, other_eye, true) * pot / 100.0)) * 100


static func nego_answer() -> int:
	for o in NEGO_OFFERS:
		if o >= duel_worth(NEGO_RIVAL, NEGO_ME, NEGO_POT):
			return o
	return -1


func _ex_nego() -> void:
	var worth := duel_worth(NEGO_RIVAL, NEGO_ME, NEGO_POT)
	_question(T.t("판돈 %s를 두고 Vito와 마주쳤어. 네 눈이 %d, Vito가 %d라서 네가 먼저 제안해. Vito에게 얼마를 줄래? 받아들일 만큼만, 아깝지 않게.") % [T.money(NEGO_POT), NEGO_ME, NEGO_RIVAL])
	_stage.add_child(_col([_card("ZOCKER", "JAZZ_HOUSE", NEGO_ME, 66.0), _line(T.t("나"), 14, T.GOLD)]))
	_stage.add_child(_col([_card("ZOCKER", "JAZZ_HOUSE", NEGO_RIVAL, 66.0), _line("Vito", 14)]))
	_row_break()
	for o in NEGO_OFFERS:
		_pick(str(o), _col([_line(T.t("Vito 몫"), 13, T.TEXT_DIM), _cash(o), _line(T.t("내 몫 %s") % T.money(NEGO_POT - o), 14)]))
	_judge = func(key: String) -> void:
		var o := int(key)
		if o == nego_answer():
			_finish(true, T.t("Vito가 받았어. 결투를 걸어도 평균 %s인데 그보다 많이 주니까. 넌 %s를 확실히 챙겼고.") % [T.money(worth), T.money(NEGO_POT - o)], key)
		elif o < worth:
			_finish(false, T.t("Vito가 결투를 걸었어. 결투가 평균 %s짜리인데 %s를 받을 리가 없지. 조금 더 줘 봐.") % [T.money(worth), T.money(o)], key)
		else:
			_finish(false, T.t("받긴 받았어. 그런데 넌 %s만 남았네. 평균 %s짜리 상대에게 너무 후했어.") % [T.money(NEGO_POT - o), T.money(worth)], key)


## ------------------------------------------------------------------ 5 결투

const DUEL_POT := 40000
const DUEL_OFFER := 5000
const DUEL_ME := 4
const DUEL_RIVAL := 5
var forced_roll: Array = []             # tests only: [mine, hers]


func _ex_duel() -> void:
	var p := Eng.duel_win_probability(DUEL_ME, DUEL_RIVAL, true)
	var worth := duel_worth(DUEL_ME, DUEL_RIVAL, DUEL_POT)
	_question(T.t("판돈 %s. Lola가 너한테 %s만 주겠대. 눈은 Lola가 %d, 네가 %d. 받을래, 결투를 걸래?") % [T.money(DUEL_POT), T.money(DUEL_OFFER), DUEL_RIVAL, DUEL_ME])
	var dice := []
	for side in [["나", DUEL_ME, T.GOLD], ["Lola", DUEL_RIVAL, T.TEXT]]:
		var d := W.DieView.new()
		d.custom_minimum_size = Vector2(58, 58)
		d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var sum := _line(T.t("눈 %d + ?") % side[1], 16)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		hb.add_child(_card("ZOCKER", "THE_JUNGLE", side[1], 66.0))
		hb.add_child(d)
		_stage.add_child(_col([hb, _line(T.t(side[0]), 14, side[2]), sum]))
		dice.append([d, sum])
	_row_break()
	_pick("ACCEPT", _col([_line(T.t("수락"), 18), _line(T.t("확실한 %s") % T.money(DUEL_OFFER), 14, T.TEXT_DIM)]))
	_pick("DUEL", _col([_line(T.t("결투"), 18, T.WINE_LIGHT), _line(T.t("이기면 %s · 지면 $0") % T.money(DUEL_POT), 14, T.TEXT_DIM)]))
	_judge = func(key: String) -> void:
		if key == "ACCEPT":
			_finish(false, T.t("%s는 확실해. 하지만 결투로 이길 확률이 %d%%니까 평균 %s짜리 권리를 헐값에 넘긴 거야.") % [T.money(DUEL_OFFER), roundi(p * 100.0), T.money(worth)], key)
			return
		_busy = true
		var mine: int = forced_roll[0] if forced_roll.size() == 2 else randi_range(1, 6)
		var hers: int = forced_roll[1] if forced_roll.size() == 2 else randi_range(1, 6)
		Audio.play("dice")
		var secs := 0.9 if not Settings.reduce_motion else 0.0
		if secs > 0.0:
			dice[0][0].tumble(mine, secs, 1.0)
			dice[1][0].tumble(hers, secs, -1.0)
			await get_tree().create_timer(secs + 0.15).timeout
			if not is_inside_tree():
				return
		dice[0][0].value = mine
		dice[1][0].value = hers
		var a := DUEL_ME + mine
		var b := DUEL_RIVAL + hers
		dice[0][1].text = "%d + %d = %d" % [DUEL_ME, mine, a]
		dice[1][1].text = "%d + %d = %d" % [DUEL_RIVAL, hers, b]
		_busy = false
		if a > b:
			_finish(true, T.t("%d 대 %d. 네가 %s를 다 먹었어! 이길 확률 %d%%, 헐값 제안보다 훨씬 나은 승부였지.") % [a, b, T.money(DUEL_POT), roundi(p * 100.0)], key)
		elif a == b:
			_finish(true, T.t("%d 대 %d, 동점. 동점이면 결투를 건 쪽이 이겨. %s는 네 거야.") % [a, b, T.money(DUEL_POT)], key)
		else:
			_finish(true, T.t("%d 대 %d, 이번엔 졌어. 그래도 맞는 선택이었어. 평균으로는 %s짜리 승부를 %s와 바꿀 순 없지.") % [a, b, T.money(worth), T.money(DUEL_OFFER)], key)


## ------------------------------------------------------------------ 6 라이벌 읽기

const RIVALS := {"Rosie": "CONSERVATIVE", "Lola": "OPPORTUNIST", "Mack": "AGGRESSIVE"}


static func rivals_answer() -> String:
	var best := "Rosie"
	for w in RIVALS:
		if int(HelpScreen.DUEL_SHARE[RIVALS[w]]) > int(HelpScreen.DUEL_SHARE[RIVALS[best]]):
			best = w
	return best


func _ex_rivals() -> void:
	_question(T.t("셋에게 똑같이 조금 짠 제안을 한다고 쳐. 누가 제일 먼저 결투로 받아칠까?"))
	for who in RIVALS:
		_pick(who, _col([_head(who, 92.0), _line(who, 18), _line(T.t(str(preload("res://ui/characters.gd").info(RIVALS[who])["label"])), 14, T.TEXT_DIM)]))
	_judge = func(key: String) -> void:
		var share := int(HelpScreen.DUEL_SHARE[RIVALS[key]])
		var top := rivals_answer()
		if key == top:
			_finish(true, T.t("맞아, %s. 제안 열 번 중 여섯 번 가까이(%d%%) 결투로 답하는 친구야. 넉넉히 주거나, 싸울 각오를 하거나.") % [key, share], key)
		else:
			_finish(false, T.t("%s 쪽은 결투로 답하는 게 %d%% 정도야. 더 욱하는 친구가 있어. 이름 아래 성향을 봐.") % [key, share], key)


## ------------------------------------------------------------------ 7 콤보

## [key, text, amount (0 = breaks the streak)]
const COMBO_EVENTS := [["solo", "술집 독차지", 20000], ["lost", "결투 패배", 0], ["deal", "협상 수락", 10000], ["empty", "돈 못 번 라운드", 0], ["raid", "경찰 단속 성공", 30000]]


func _ex_combo() -> void:
	_question(T.t("콤보 ×%d을 만들어 봐. 순서대로 눌러. 돈을 받으면 쌓이고, 끊기는 일을 고르면 처음부터야.") % COMBO_GOAL)
	var holder := CenterContainer.new()
	var m := ComboMeter.new()
	m.name = "Meter"
	m.custom_minimum_size = Vector2(230, 112)
	m.size = m.custom_minimum_size
	holder.add_child(m)
	_stage.add_child(holder)
	_row_break()
	for e in COMBO_EVENTS:
		_pick(e[0], _col([_line(T.t(e[1]), 15)]))
	_judge = func(key: String) -> void:
		for e in COMBO_EVENTS:
			if e[0] != key:
				continue
			if int(e[2]) == 0:
				m.break_combo(T.t(e[1]))
				for b in picks:
					b.disabled = false
				_finish(false, T.t("끊겼어. 콤보는 돈을 못 번 라운드, 결투 패배, 내 도박꾼이 단속에 걸렸을 때 사라져."), "")
				return
			m.add(int(e[2]), "%s  +%s" % [T.t(e[1]), T.money(int(e[2]))])
		for b in picks:
			if b.get_meta("pick") == key:
				b.disabled = true
				_focus_next(b)
		if m.combo >= COMBO_GOAL:
			_finish(true, T.t("콤보 ×%d. 이렇게 라운드를 넘어서도 이어져. 돈 계산은 그대로지만 기록에 남고 축하도 받지.") % COMBO_GOAL, key)
		else:
			_speak(T.t("좋아, ×%d. 계속 이어 가.") % m.combo, "")


func _focus_next(from: Button) -> void:
	if get_viewport().gui_get_focus_owner() != from:
		return
	for b in picks:
		if not b.disabled:
			b.grab_focus()
			return


## ------------------------------------------------------------------ 8 암시장

const RELIC_ME := 4
const RELIC_RIVAL := 5


func _ex_market() -> void:
	var before := Eng.duel_win_probability(RELIC_ME, RELIC_RIVAL, true)
	var after := Eng.duel_win_probability(RELIC_ME + 1, RELIC_RIVAL, true)
	_question(T.t("곧 눈 %d로 눈 %d짜리에게 결투를 걸어야 해. 지금 승률은 %d%%. 셋 중 이 결투에 도움이 되는 유물은?") % [RELIC_ME, RELIC_RIVAL, roundi(before * 100.0)])
	for rid in RelicManager.STARTER_RELICS:
		var d: Dictionary = RelicManager.get_definition(rid)
		var en: bool = Settings.language == "en"
		var desc := W.label(KoreanWrap.wrap_text(str(d["desc_en"] if en else d["desc"])), 14, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.custom_minimum_size = Vector2(152, 58)
		var ic := W.icon_rect(T.relic_icon(rid), Vector2(46, 46), T.GOLD)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_pick(rid, _col([ic, _line(str(d["name"] if en else d["name_ko"]), 16), desc], 6))
	_judge = func(key: String) -> void:
		if key == "lucky_coin":
			_finish(true, T.t("결투 점수 +1. 승률이 %d%%에서 %d%%로 뛰었어. 유물은 이렇게 조건이 맞으면 알아서 발동해.") % [roundi(before * 100.0), roundi(after * 100.0)], key)
		elif key == "protection_racket":
			_finish(false, T.t("그건 술집을 혼자 차지했을 때 돈을 더 주는 유물이야. 이 결투는 그대로 %d%%.") % roundi(before * 100.0), key)
		else:
			_finish(false, T.t("그건 라이벌이 갈 곳을 알려 줘. 쓸모는 많지만 주사위는 못 바꿔. 승률은 그대로 %d%%.") % roundi(before * 100.0), key)

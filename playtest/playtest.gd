extends Control
## v44 playtest: sit down in the middle of a night where the thing to judge happens at once. Not part of any export
## (export_presets.cfg excludes playtest/*). Your saves, records and settings are never touched.
##   Godot: open playtest/Playtest.tscn and press F6      or      godot --path . res://playtest/Playtest.tscn
## docs/PLAYTEST_V44.md says what to look for in each one.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const AI = preload("res://ai/ai.gd")
const RM = preload("res://engine/relic_manager.gd")
const PlayLog = preload("res://ui/playlog.gd")
const LOG := "user://playtest_v44.json"

## round 0 = a new night from the first card. "market": it opens at the Black Market. rank: my place when it starts.
const SCENARIOS := [
	{"id": "A", "name": "처음부터 한 판", "look": "기세가 저절로 이해되는지, 몇 번이나 고민하는지", "round": 0, "relics": [], "lv": 0, "last": "", "rank": 0, "market": false},
	{"id": "B", "name": "챙길까, 키울까", "look": "기세 3 · 유물 없음 · 7라운드. $10,000을 챙길지 $18,000을 노릴지", "round": 7, "relics": [], "lv": 3, "last": "SOLO", "rank": 3, "market": true},
	{"id": "C", "name": "경찰로 밀어붙이기", "look": "뜨거운 손 + 부패한 경관. 허탕도 무섭지 않은 플레이가 되는지", "round": 4, "relics": ["hot_hand", "dirty_cop"], "lv": 1, "last": "RAID", "rank": 3, "market": true},
	{"id": "D", "name": "잡혀도 웃는 도박꾼", "look": "뜨거운 손 + 밀주 트럭. 위험한 술집에 일부러 들어가고 싶은지", "round": 4, "relics": ["hot_hand", "bootleg_truck"], "lv": 3, "last": "DEAL", "rank": 3, "market": true},
	{"id": "E", "name": "피로 쓴 계약", "look": "검은 장부 + 피의 맹세. 합의로 힘을 모아 결투로 터뜨리는지, 너무 센지", "round": 4, "relics": ["black_ledger", "blood_pact"], "lv": 1, "last": "DEAL", "rank": 3, "market": true},
	{"id": "F", "name": "돈 유물 다섯", "look": "가장 강했던 조합. 아직도 너무 쉬운지", "round": 5, "relics": ["protection_racket", "black_ledger", "swiss_account", "syndicate_crest", "golden_scale"], "lv": 1, "last": "SOLO", "rank": 2, "market": true},
	{"id": "G", "name": "막판 2위", "look": "두 라운드 남기고 기세 4. 확실한 $18,000과 $30,000 사이", "round": 11, "relics": ["lucky_coin", "corrupt_chief"], "lv": 4, "last": "RAID", "rank": 2, "market": true},
	{"id": "H", "name": "비교용: v43 규칙", "look": "기세가 없던 때. A와 번갈아 해 보면 차이가 보여요", "round": 0, "relics": [], "lv": 0, "last": "", "rank": 0, "market": false, "old": true},
]
const QUESTIONS := [["기세를 챙길지 키울지 고민됐나요?", "전혀", "아주 많이"], ["유물끼리 이어지는 느낌이 들었나요?", "전혀", "분명히"], ["난이도는 어땠나요?", "너무 쉬움", "너무 어려움"], ["한 판 더 하고 싶나요?", "아니요", "바로"]]

var _screen: Control = null
var _game: Control = null
var _now := {}
var _t0 := 0


## the real board; the only difference is that it can open at the market
class PlaytestGame extends "res://ui/game_screen.gd":
	var market_first := false

	func _flow(pending) -> void:
		if market_first:
			market_first = false
			await get_tree().process_frame
			await _open_black_market({})
			if not _alive:
				return
		await super._flow(pending)


func _ready() -> void:
	Settings.load_settings()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu()


func _show(c: Control) -> void:
	if _screen != null and is_instance_valid(_screen):
		_screen.queue_free()
	_screen = c
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _page() -> VBoxContainer:
	var bg := ColorRect.new()
	bg.color = T.WALNUT_DEEP
	var cc := CenterContainer.new()
	bg.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.custom_minimum_size = Vector2(minf(860.0, get_viewport_rect().size.x - 40.0), 0)
	cc.add_child(v)
	_show(bg)
	return v


func _menu() -> void:
	var v := _page()
	v.add_child(W.label("v44 시험 테이블", 26, T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800))
	v.add_child(W.label("고른 상황에서 바로 시작해요. 저장과 기록은 건드리지 않아요.", 14, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600))
	var first: Button = null
	for sc in SCENARIOS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var b := W.button("%s. %s" % [sc["id"], sc["name"]], "secondary", 16, Vector2(250, 46))
		b.name = "Scenario" + str(sc["id"])
		b.pressed.connect(func(): start(sc))
		row.add_child(b)
		var l := W.label(str(sc["look"]), 14, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
		v.add_child(row)
		if first == null:
			first = b
	var n := _load_log().size()
	var copy := W.button("적어 둔 결과 %d건 복사" % n, "ghost", 14, Vector2(0, 44))
	copy.disabled = n == 0
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(JSON.stringify(_load_log()))
		copy.text = "복사했어요. 대화창에 붙여 넣으면 돼요")
	v.add_child(copy)
	first.grab_focus.call_deferred()


## The state a scenario starts from: a real night played by the AI up to that round, then my seat is set as described.
static func build(sc: Dictionary, seed_v: int = 0) -> Dictionary:
	var target := int(sc["round"])
	var cfg := {"playerCount": 5, "names": ["나", "Vito", "Lola", "Mack", "Rosie"], "humanPlayerId": "P1", "aiDifficulty": "NORMAL", "relics": [],
		"houseRules": true, "momentum": not bool(sc.get("old", false)), "ascension": 0, "seed": seed_v if seed_v != 0 else (2700 + target * 13)}
	var s := Eng.create_game(cfg)
	if target == 0:
		return {"state": s, "rng": null}
	var ctl = Ctl.new(s)
	var rng := {"rngState": 77}
	var ask = ctl.run()
	while ask != null and not (int(s["round"]) >= target and str(ask["type"]) in ["SELECT_CARD", "PLACE_EXTRA_MONEY"]):
		var view := Eng.get_public_view(s, "P1")
		var act := {"type": str(ask["type"]), "playerId": "P1"}
		match str(ask["type"]):
			"SELECT_CARD": act["cardId"] = AI.choose_card(view, rng)
			"PLACE_EXTRA_MONEY": act["barId"] = AI.choose_extra_bar(view, rng)
			"MAKE_PROPOSAL": act["allocations"] = AI.make_proposal(view, rng)
			"RESPOND": act["response"] = AI.respond_to_proposal(view, rng)
		ask = ctl.submit(act)["pending"]
	s["relics"]["P1"] = (sc["relics"] as Array).duplicate()
	if RM.momentum_on(s):
		s["momentum"]["lv"]["P1"] = int(sc["lv"])
		s["momentum"]["last"]["P1"] = str(sc["last"])
	# my money: just under the player I start behind
	var others: Array = s["players"].filter(func(p): return p["id"] != "P1").map(func(p): return int(p["money"]))
	others.sort()
	others.reverse()
	var above := int(others[int(sc["rank"]) - 2])
	var want: int = maxi(5000, int((above + int(others[int(sc["rank"]) - 1])) / 10000.0) * 5000)          # halfway between my two neighbours
	var me := Eng.get_player(s, "P1")
	s["totalMoney"] = int(s["totalMoney"]) + want - int(me["money"])
	if s.get("roundStartMoney", null) is Dictionary:
		s["roundStartMoney"]["P1"] = int(s["roundStartMoney"]["P1"]) + want - int(me["money"])
	me["money"] = want
	return {"state": s, "rng": int(ctl.ai_rng["rngState"])}


func start(sc: Dictionary) -> void:
	_now = sc
	_t0 = Time.get_ticks_msec()
	var b := build(sc)
	_game = PlaytestGame.new()
	_game.autosave_enabled = false
	_game.market_first = bool(sc["market"])
	_game.exit_requested.connect(_after)
	_game.new_game_requested.connect(func(): start(_now))
	_show(_game)
	if b["rng"] == null:
		_game.begin(b["state"])
	else:
		_game.begin(b["state"], true, b["rng"])


func _after() -> void:
	var st: Dictionary = _game.state
	var entry := PlayLog.entry_for(st, "P1", int((Time.get_ticks_msec() - _t0) / 1000.0), false)
	entry["scenario"] = str(_now["id"])
	entry["finished"] = str(st.get("phase", "")) == "GAME_OVER"
	entry["answers"] = [0, 0, 0, 0]
	_game = null
	var v := _page()
	v.add_child(W.label("%s. %s" % [_now["id"], _now["name"]], 24, T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800))
	var m: Dictionary = entry.get("momentum", {})
	if not m.is_empty():
		v.add_child(W.label("기세를 챙길 수 있던 라운드 %d번 · 직접 챙긴 단계 %s · 기세로 번 돈 %s" % [int(m["choices"]), str(m["banked"]), T.money(int(m["cash"]))], 14, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600))
	for i in QUESTIONS.size():
		var q: Array = QUESTIONS[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var l := W.label(str(q[0]), 16, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(W.label(str(q[1]), 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 600))
		row.add_child(W.segmented(["1", "2", "3", "4", "5"], -1, func(k): entry["answers"][i] = k + 1, 16, 44.0))
		row.add_child(W.label(str(q[2]), 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600))
		v.add_child(row)
	var note := LineEdit.new()
	note.placeholder_text = "한마디 (안 적어도 돼요)"
	note.custom_minimum_size = Vector2(0, 44)
	v.add_child(note)
	var ok := W.button("적어 두고 돌아가기", "primary", 17, Vector2(260, 50))
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(func():
		entry["note"] = note.text
		var all := _load_log()
		all.append(entry)
		var f := FileAccess.open(LOG, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(all))
			f.close()
		_menu())
	v.add_child(ok)
	ok.grab_focus.call_deferred()


func _load_log() -> Array:
	if not FileAccess.file_exists(LOG):
		return []
	var d = JSON.parse_string(FileAccess.get_file_as_string(LOG))
	return d if d is Array else []

extends SceneTree
## v27: a black-market purchase asks first. Pressing "구매" opens "이 유물을 살까요?" and buys nothing; "그만두기" (or Esc)
## leaves money and relics as they were; "사기" buys exactly that relic once.

const Eng = preload("res://engine/engine.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const Settings = preload("res://ui/settings.gd")
const MarketPanel = preload("res://ui/board/black_market_panel.gd")

var checks := 0
var fails: Array = []


func _ok(name: String, cond: bool, extra: String = "") -> void:
	checks += 1
	print(("  ok   " if cond else "  FAIL ") + name + ("" if cond else "  " + extra))
	if not cond:
		fails.append(name)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _buttons(text_part: String) -> Array:
	var out: Array = []
	for b in root.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and not (b as Button).disabled and text_part in (b as Button).text:
			out.append(b)
	return out


func _dialog() -> Node:
	for n in root.find_children("*", "Control", true, false):
		if n.get_script() != null and str(n.get_script().resource_path).ends_with("buy_confirm_dialog.gd"):
			return n
	return null


func _run() -> void:
	root.size = Vector2i(1280, 800)
	Settings.load_settings()
	Settings.sfx_on = false
	Settings.music_on = false
	var s := Eng.create_game({"playerCount": 4, "seed": 3, "humanPlayerId": "P1", "relics": []})
	RelicManager.init_game_relics(s, [], "P1")
	for p in s["players"]:
		if str(p["id"]) == "P1":
			p["money"] = 200000
	var panel = MarketPanel.new()
	root.add_child(panel)
	panel.setup(s, "P1", 1.0, true)
	await _frames(12)
	var buys := _buttons("구매")
	_ok("the market offers something to buy", not buys.is_empty())
	if buys.is_empty():
		_finish()
		return
	var m0: int = RelicManager.get_player_money(s, "P1")
	var r0: int = RelicManager.get_player_relics(s, "P1").size()
	(buys[0] as Button).emit_signal("pressed")
	await _frames(6)
	_ok("pressing 구매 opens the question", _dialog() != null)
	_ok("... and buys nothing yet", RelicManager.get_player_money(s, "P1") == m0 and RelicManager.get_player_relics(s, "P1").size() == r0)
	var no := _buttons("그만두기")
	_ok("the question has 그만두기", not no.is_empty())
	if not no.is_empty():
		(no[0] as Button).emit_signal("pressed")
	await _frames(6)
	_ok("그만두기 closes it", _dialog() == null)
	_ok("그만두기 keeps money and relics", RelicManager.get_player_money(s, "P1") == m0 and RelicManager.get_player_relics(s, "P1").size() == r0)
	buys = _buttons("구매")
	(buys[0] as Button).emit_signal("pressed")
	await _frames(6)
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	Input.parse_input_event(ev)
	await _frames(6)
	_ok("Esc backs out too", _dialog() == null and RelicManager.get_player_relics(s, "P1").size() == r0)
	buys = _buttons("구매")
	(buys[0] as Button).emit_signal("pressed")
	await _frames(6)
	var yes := _buttons("사기")
	_ok("the question has 사기 · price", not yes.is_empty())
	if not yes.is_empty():
		(yes[0] as Button).emit_signal("pressed")
	await _frames(8)
	_ok("사기 buys one relic", RelicManager.get_player_relics(s, "P1").size() == r0 + 1)
	_ok("... and takes its price", RelicManager.get_player_money(s, "P1") < m0)
	_finish()


func _finish() -> void:
	print("BUY CONFIRM TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	quit(0 if fails.is_empty() else 1)

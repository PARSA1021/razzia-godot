extends SceneTree
## v29: the demo's limits (ui/demo.gd) — table size, cast, the short Syndicate Run and its relic set — and that the full
## game is untouched when the switch is off. Engine games played to the end by the AI (no UI).

const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const Demo = preload("res://ui/demo.gd")
const Settings = preload("res://ui/settings.gd")

var checks := 0
var fails: Array = []


func _ok(name: String, cond: bool, extra: String = "") -> void:
	checks += 1
	print(("  ok   " if cond else "  FAIL ") + name + ("" if cond else "  " + extra))
	if not cond:
		fails.append(name)


func _initialize() -> void:
	_run()
	print("DEMO TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	quit(0 if fails.is_empty() else 1)


func _play(state: Dictionary) -> Dictionary:
	var ctl = Ctl.new(state)
	var pending = ctl.run()
	var guard := 0
	while pending != null and guard < 4000:
		guard += 1
		pending = ctl.run()
	return ctl.state


func _base(n: int, relic: bool, seed_v: int) -> Dictionary:
	var names: Array = ["나"]
	for i in range(n - 1):
		names.append(["Vito", "Lola", "Mack", "Dutch", "Rosie", "Sal", "Nico"][i % 7])
	var c := {"playerCount": n, "seed": seed_v, "humanPlayerId": null, "names": names, "aiDifficulty": "NORMAL"}
	if relic:
		c["relics"] = []
		c["ascension"] = 3
	return c


func _run() -> void:
	# --- switch off: the full game is exactly as before
	Demo.force(false)
	var full := Demo.apply(_base(8, true, 11))
	_ok("off: config untouched", full == _base(8, true, 11))
	_ok("off: save files keep their names", not Settings.test_file("records.json").contains("demo_"))

	# --- switch on
	Demo.force(true)
	_ok("on: save files are the demo's own", Settings.test_file("records.json").contains("demo_records.json"))
	var c8 := Demo.apply(_base(8, false, 5))
	_ok("on: 8 seats become 5", int(c8["playerCount"]) == 5)
	_ok("on: the cast is Vito, Lola, Mack, Dutch", (c8["names"] as Array).slice(1) == ["Vito", "Lola", "Mack", "Dutch"], str(c8["names"]))
	_ok("on: classic has no relic limits", not c8.has("relicPool") and not c8.has("moneyDeckLimit"))
	var c3 := Demo.apply(_base(3, false, 5))
	_ok("on: 3 seats stay 3", int(c3["playerCount"]) == 3)

	# classic demo game: a normal full-length game
	var cs := Eng.create_game(Demo.apply(_base(4, false, 21)))
	var cdeck := (cs["moneyDeck"] as Array).size()
	var cend := _play(cs)
	_ok("classic demo: whole deck (84, round 1 already dealt), game finishes", cdeck == 84 - int(cs["perRound"]) and str(cend["phase"]) == "GAME_OVER", "%d %s" % [cdeck, cend["phase"]])

	# short Syndicate Run, for 3, 4 and 5 at the table
	for spec in [[3, 7], [4, 13], [5, 29], [5, 41]]:
		var n: int = spec[0]
		var rc := Demo.apply(_base(n, true, spec[1]))
		_ok("[%d] run: ascension off" % n, int(rc["ascension"]) == 0)
		var s := Eng.create_game(rc)
		_ok("[%d] run: deck of %d cards (round 1 already dealt)" % [n, int(rc["moneyDeckLimit"])], (s["moneyDeck"] as Array).size() == int(rc["moneyDeckLimit"]) - int(s["perRound"]), str((s["moneyDeck"] as Array).size()))
		_ok("[%d] run: the limits are kept in the state (resume / play again)" % n, s["config"].get("relicPool", []) == Demo.RELIC_POOL and int(s["config"].get("moneyDeckLimit", 0)) == int(rc["moneyDeckLimit"]) and bool(s["config"].get("demo", false)))
		var total := int(s["totalMoney"])
		var dsum := 0
		for m in s["moneyDeck"]:
			dsum += int(m["value"])
		for e in s["events"]:
			if str(e["type"]) == "MONEY_PLACED":
				dsum += int(e["value"])
		if s.get("extraMoneyCard", null) is Dictionary:
			dsum += int(s["extraMoneyCard"]["value"])        # the dealer's extra card, held until placed
		_ok("[%d] run: total money is the shorter deck's" % n, total == dsum)
		var end := _play(s)
		_ok("[%d] run: finishes" % n, str(end["phase"]) == "GAME_OVER", str(end["phase"]))
		_ok("[%d] run: %d rounds" % [n, Demo.RELIC_ROUNDS], int(end["round"]) == Demo.RELIC_ROUNDS, str(end["round"]))
		var outside: Array = []
		var any := 0
		for pid in end.get("relics", {}):
			for rid in end["relics"][pid]:
				any += 1
				if not (str(rid) in Demo.RELIC_POOL):
					outside.append(rid)
		_ok("[%d] run: every relic owned is from the demo's 8" % n, outside.is_empty(), str(outside))
		var acts: Array = []
		for e in end["events"]:
			if str(e["type"]) == "ACT_STARTED":
				acts.append(int(e["act"]))
		_ok("[%d] run: Act I, then Boss Night (%s)" % [n, str(acts)], acts.size() >= 1 and acts[0] == 1 and (acts.is_empty() or acts.back() == 3) or acts == [1])
		print("    [%d] relics owned: %d, acts %s" % [n, any, str(acts)])
	# the shop and buy_relic refuse the rest
	var s2 := Eng.create_game(Demo.apply(_base(4, true, 3)))
	var offer := RelicManager._shop_offer(s2, "P1")
	var off_out: Array = []
	for id in offer["ids"]:
		if not (str(id) in Demo.RELIC_POOL):
			off_out.append(id)
	_ok("shop: only the demo's relics on the shelf", off_out.is_empty(), str(off_out))
	_ok("shop: a relic outside the set cannot be bought", not bool(RelicManager.buy_relic(s2, "P1", "golden_scale")["ok"]))
	Demo.force(false)

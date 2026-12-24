extends SceneTree
## v40: house rules (docs/HOUSE_RULES_V40.md) and the crowd model behind them.
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const AI = preload("res://ai/ai.gd")
const T = preload("res://ui/tokens.gd")
const Preview = preload("res://ui/board/stage_preview.gd")
var fails := 0


func _ok(what: String, ok: bool, detail: String = "") -> void:
	print(("  ok   " if ok else "  FAIL ") + what + ("" if ok or detail == "" else "  -> " + detail))
	if not ok:
		fails += 1


func _tail(deck: Array, per: int, rounds: int) -> int:
	var t := 0
	for i in rounds * per:
		t += int(deck[i]["value"])
	return t


func _cfg(n: int, seed_v: int, house: bool) -> Dictionary:
	var names := ["Sal"]
	for i in n - 1:
		names.append(["Vito", "Lola", "Mack", "Dutch", "Rosie", "Nico", "Kim"][i])
	return {"playerCount": n, "seed": seed_v, "humanPlayerId": null, "names": names, "aiDifficulty": "NORMAL", "houseRules": house}


func _initialize() -> void:
	# the deck: same cards, same total, later money
	for n in [3, 4, 8]:
		var a := Eng.create_game(_cfg(n, 5, false))
		var b := Eng.create_game(_cfg(n, 5, true))
		_ok("%d seats: the total money is unchanged" % n, int(a["totalMoney"]) == int(b["totalMoney"]))
		var per := int(a["perRound"])
		_ok("%d seats: the last 3 rounds hold more" % n, _tail(b["moneyDeck"], per, 3) > _tail(a["moneyDeck"], per, 3))
		_ok("%d seats: the flag is kept for saves and play again" % n, Eng.house_rules(b) and not Eng.house_rules(a))
	_ok("a 5-round demo night has a 1-round finale, 12 and 15 rounds have 3", Eng.finale_rounds(35, 7) == 1 and Eng.finale_rounds(84, 7) == 3 and Eng.finale_rounds(75, 5) == 3)

	# a whole batch: money conserved, every empty raid is paid, only from that venue
	var whiffs := 0
	var bad := []
	var hits := {"희박": [0, 0], "낮음": [0, 0], "높음": [0, 0]}
	for g in 60:
		var n: int = [4, 6, 8][g % 3]
		var s := Eng.create_game(_cfg(n, 100 + g, true))
		Ctl.new(s).run()
		if not Eng.check_invariants(s).is_empty():
			bad.append(["invariant", g])
		var bars := {}
		for b in s["bars"]:
			if b["active"]:
				bars[b["id"]] = 0
		var evs: Array = s["events"]
		for i in evs.size():
			var e: Dictionary = evs[i]
			match str(e["type"]):
				"MONEY_PLACED": bars[e["barId"]] += int(e["value"])
				"MONEY_AWARDED": bars[e["barId"]] -= int(e["amount"])
				"CARDS_REVEALED":
					var list: Array = []
					for b in bars:
						list.append({"id": b, "money": bars[b]})
					for b in bars:
						var came := false
						for c in e["cards"]:
							came = came or (str(c["playerId"]) != "P1" and c["barId"] == b and c["type"] == "ZOCKER")
						var w := Preview.guest_word(AI.gambler_chance(list, b, n - 1, true))
						hits[w][0] += 1
						hits[w][1] += 1 if came else 0
				"BAR_RESOLVED":
					if str(e["kind"]) == "RAZZIA_NO_ZOCKER":
						whiffs += 1
						var paid := 0
						for k in range(1, (e["razzias"] as Array).size() + 1):
							var p: Dictionary = evs[i + k]
							if str(p["type"]) == "MONEY_AWARDED" and p["barId"] == e["barId"] and int(p["amount"]) <= Eng.HOUSE_RAID_FEE:
								paid += int(p["amount"])
						if paid != mini(int(e["money"]), Eng.HOUSE_RAID_FEE * (e["razzias"] as Array).size()):
							bad.append(["fee", g, e, paid])
	_ok("money conserved and every empty raid paid (%d of them)" % whiffs, whiffs > 20 and bad.is_empty(), str(bad.slice(0, 2)))
	var rate := func(w: String) -> float: return float(hits[w][1]) / maxf(1.0, float(hits[w][0]))
	print("  gamblers came: slim %.0f%% (%d)  low %.0f%% (%d)  high %.0f%% (%d)" % [100 * rate.call("희박"), hits["희박"][0], 100 * rate.call("낮음"), hits["낮음"][0], 100 * rate.call("높음"), hits["높음"][0]])
	_ok("the raid hint tells the truth: slim < 10%, low < 40%, high > 45%, in order", rate.call("희박") < 0.10 and rate.call("낮음") < 0.40 and rate.call("높음") > 0.45 and rate.call("희박") < rate.call("낮음") and rate.call("낮음") < rate.call("높음"))
	print("HOUSE RULES: ", "PASS" if fails == 0 else "FAIL")
	quit(1 if fails > 0 else 0)

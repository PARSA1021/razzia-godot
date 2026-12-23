extends SceneTree
## v44: before / after numbers for the momentum rules and the relics tied to them. AI against AI: it does not adapt its cards
## to relics or momentum, so read the results as "how the rules move the money", never as "is it fun".
##   godot --headless --path . --script res://tools/momentum_sim.gd -- mode=sets sets="black_ledger;black_ledger+blood_pact" mom=1 games=400 part=0/2 out=/tmp/a.csv
##   mode=sets   seat P1 holds a fixed set from round 1 and never shops, rivals shop. One line per set, "wins" = one digit per seed.
##   mode=table  everybody shops: money flow, momentum use by final rank, what is bought, how often the lead changes.
## policy=raid|deal: seat P1 does one thing over and over (the exploit check).  at=N: seat P1 cashes in at level N (default: by temper).
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const RM = preload("res://engine/relic_manager.gd")
const T = preload("res://ui/tokens.gd")


func _initialize() -> void:
	var a := {"games": "200", "n": "5", "mode": "sets", "part": "0/1", "out": "", "sets": "none", "mom": "1", "at": "0", "diff": "NORMAL", "seed": "50000", "policy": ""}
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.substr(x.find("=") + 1)
	var pi := int(a["part"].get_slice("/", 0))
	var pk := int(a["part"].get_slice("/", 1))
	var lines: Array = []
	if a["mode"] == "table":
		lines = [_table(a, pi, pk)]
	else:
		lines.append("name,win,money,relic_cash,mom_cash,banks,lv_mean,duels,trig,wins")
		var sets: Array = a["sets"].split(";")
		if a["sets"] == "singles":
			sets = ["none"] + RM.RELICS.keys()
		for i in sets.size():
			if i % pk == pi:
				lines.append(_set_line(str(sets[i]), a))
	var out := "\n".join(lines)
	if a["out"] != "":
		FileAccess.open(a["out"], FileAccess.WRITE).store_string(out + "\n")
	else:
		print(out)
	quit()


func _play(g: int, a: Dictionary, relics: Array, fixed: bool) -> Dictionary:
	var n := int(a["n"])
	var names: Array = ["P"] if fixed else [T.AI_NAMES[(g + 5) % T.AI_NAMES.size()]]
	for i in n - 1:
		names.append(T.AI_NAMES[(g + i) % T.AI_NAMES.size()])
	var s: Dictionary = Eng.create_game({"playerCount": n, "seed": int(a["seed"]) + g, "humanPlayerId": null, "names": names, "aiDifficulty": a["diff"],
		"relics": [], "houseRules": true, "momentum": a["mom"] == "1"})
	if fixed:
		s["noShop"] = ["P1"]
		for r in relics:
			RM.add_relic(s, "P1", r)
	if int(a["at"]) > 0:
		s["players"][0]["bankAt"] = int(a["at"])
	var ctl = Ctl.new(s)
	if a["policy"] != "":
		ctl.script_ai = func(kind, pid, view): return _abuse(str(a["policy"]), kind, pid, view)
	ctl.run()
	return s


## Does doing one thing over and over pay? raid: always a police card (the richest venue it can reach); deal: never duel, always sign.
func _abuse(policy: String, kind: String, pid: String, view: Dictionary):
	if pid != "P1":
		return null
	if policy == "raid" and kind == "SELECT_CARD":
		var best = null
		var top := -1
		for c in view["hand"]:
			if c["type"] == "RAZZIA":
				for b in view["bars"]:
					if b["id"] == c["barId"] and int(b["money"]) > top:
						top = int(b["money"])
						best = c["id"]
		return best
	if policy == "deal" and kind == "RESPOND":
		return "ACCEPT"
	return null


func _set_line(name: String, a: Dictionary) -> String:
	var games := int(a["games"])
	var relics: Array = [] if name == "none" else Array(name.split("+"))
	var t := {"win": 0.0, "money": 0, "cash": 0, "mom": 0, "banks": 0, "lv": 0, "rounds": 0, "duels": 0, "trig": 0}
	var ws := ""
	for g in games:
		var s := _play(g, a, relics, true)
		var w := 0.0
		var prev := {}
		for e in s["events"]:
			match str(e["type"]):
				"GAME_ENDED":
					if "P1" in e["winnerIds"]:
						w = 1.0 / e["winnerIds"].size()
				"DUEL_RESOLVED":
					if "P1" in [str(e["playerA"]), str(e["playerB"])]:
						t["duels"] += 1
				"MOMENTUM_CHANGED":
					if e["playerId"] == "P1":
						t["lv"] += int(e["level"])
						t["rounds"] += 1
				"MOMENTUM_BANKED":
					if e["playerId"] == "P1":
						t["mom"] += int(e["amount"])
						t["banks"] += 1
				"RELIC_TRIGGERED":
					if str(e["playerId"]) == "P1" and RM.RELICS.has(str(e["relicId"])) and str(e["detail"]) != "ASSET_LIQUIDATION":
						t["trig"] += 1
						# cash = the twin MONEY_AWARDED just before, or the Double Down loss
						if (str(prev.get("type", "")) == "MONEY_AWARDED" and int(prev["amount"]) == int(e.get("amount", 0))) or str(e["detail"]) == "DOUBLE_DOWN_LOSS":
							t["cash"] += int(e.get("amount", 0))
			prev = e
		t["win"] += w
		t["money"] += int(Eng.get_player(s, "P1")["money"])
		ws += "1" if w > 0 else "0"
	var d := float(games)
	return "%s,%.2f,%d,%d,%d,%.2f,%.2f,%.2f,%.2f,%s" % [name, 100.0 * t["win"] / d, t["money"] / games, t["cash"] / games, t["mom"] / games, t["banks"] / d,
		float(t["lv"]) / maxi(1, t["rounds"]), t["duels"] / d, t["trig"] / d, ws]


func _table(a: Dictionary, pi: int, pk: int) -> String:
	var games := int(a["games"])
	var o := {"games": 0, "money": 0, "first": 0, "last": 0, "relic": 0, "mom_by_rank": {}, "level_hist": {}, "bank_hist": {}, "why": {}, "kind": {}, "bought": {}, "owned_win": {},
		"owned": {}, "lead_changes": 0, "spent": 0, "seats": 0, "repeat": 0, "repeat_n": 0, "comeback_wins": 0}
	var add := func(d: Dictionary, k, v = 1): d[str(k)] = d.get(str(k), 0) + v
	for g in games:
		if g % pk != pi:
			continue
		var s := _play(g, a, [], false)
		o["games"] += 1
		var ranks := {}
		var mom := {}
		var leader := ""
		var mid_last := ""
		var last_kind := {}
		var prev := {}
		var wins: Array = []
		for e in s["events"]:
			match str(e["type"]):
				"GAME_ENDED":
					wins = e["winnerIds"]
					for i in e["ranking"].size():
						ranks[e["ranking"][i]["playerId"]] = i + 1
					o["first"] += int(e["ranking"][0]["money"])
					o["last"] += int(e["ranking"][-1]["money"])
				"ROUND_ENDED":
					var top := ""
					var low := ""
					for pid in e["money"]:
						if top == "" or int(e["money"][pid]) > int(e["money"][top]):
							top = pid
						if low == "" or int(e["money"][pid]) < int(e["money"][low]):
							low = pid
					if leader != "" and top != leader:
						o["lead_changes"] += 1
					leader = top
					if int(e["round"]) == 6:
						mid_last = low
				"MOMENTUM_CHANGED":
					add.call(o["level_hist"], e["level"])
					add.call(o["why"], e["why"])
					add.call(o["kind"], e["kind"])
				"MOMENTUM_BANKED":
					mom[e["playerId"]] = int(mom.get(e["playerId"], 0)) + int(e["amount"])
					add.call(o["bank_hist"], e["from"])
				"RELIC_PURCHASED":
					add.call(o["bought"], e["relicId"])
					o["spent"] += int(e["price"])
				"RELIC_TRIGGERED":
					if RM.RELICS.has(str(e["relicId"])) and str(e["detail"]) != "ASSET_LIQUIDATION" and str(prev.get("type", "")) == "MONEY_AWARDED" and int(prev["amount"]) == int(e.get("amount", 0)):
						o["relic"] += int(e["amount"])
			prev = e
		if mid_last in wins:
			o["comeback_wins"] += 1
		for p in s["players"]:
			o["seats"] += 1
			o["money"] += int(p["money"])
			add.call(o["mom_by_rank"], ranks[p["id"]], int(mom.get(p["id"], 0)))
			for r in RM.get_player_relics(s, p["id"]):
				add.call(o["owned"], r["id"])
				if p["id"] in wins:
					add.call(o["owned_win"], r["id"])
	return JSON.stringify(o)

extends SceneTree
## v13 negotiation model (ai/nego_model.gd) and the AI that uses it.
##   godot --headless --path . --script res://tests/nego_model_test.gd
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const AI = preload("res://ai/ai.gd")
const M = preload("res://ai/nego_model.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _view(resp_name: String, pers: String, diff: String, offer: int, prize: int, sym_me: int, sym_prop: int, money_me: int = 20000) -> Dictionary:
	return {
		"you": "P2", "round": 3, "perRound": 5, "finalRound": false, "moneyDeckCount": 60, "croupierId": "P3",
		"yourProfile": {"aiDifficulty": diff, "personality": pers},
		"players": [{"id": "P1", "name": "P", "isHuman": true, "money": 20000}, {"id": "P2", "name": resp_name, "isHuman": false, "money": money_me},
			{"id": "P3", "name": "Sal", "isHuman": false, "money": 20000}],
		"negotiation": {"barId": "COLIBRI", "claimantIds": ["P1", "P2"], "proposerId": "P1", "prize": prize,
			"symbols": {"P1": sym_prop, "P2": sym_me}, "proposal": {"P1": prize - offer, "P2": offer}},
		"tableMemory": {},
	}


func _initialize() -> void:
	# ---- the curve
	_ok("acceptance is 50/50 right at the estimate", is_equal_approx(M.accept_chance(9000, 10000.0, 0.9, 0.12), 0.5))
	_ok("acceptance rises with the offer", M.accept_chance(5000, 10000.0, 0.9, 0.12) < M.accept_chance(10000, 10000.0, 0.9, 0.12)
		and M.accept_chance(10000, 10000.0, 0.9, 0.12) < M.accept_chance(15000, 10000.0, 0.9, 0.12))
	_ok("tiers: very poor / poor / workable / attractive", [M.tier(0.1), M.tier(0.3), M.tier(0.6), M.tier(0.9)] == [0, 1, 2, 3])
	# ---- the proposer's choice
	var b := M.best_offer(40000, 10000.0, 0.9, 0.12, 30000.0 * 0.9, 0.0)
	_ok("best offer lands near the rival's price, not at zero or the whole pot", int(b["offer"]) >= 5000 and int(b["offer"]) <= 15000, str(b))
	var b_strong := M.best_offer(40000, 25000.0, 0.9, 0.12, 15000.0 * 0.9, 0.0)
	_ok("a stronger rival (better duel odds) gets a bigger offer", int(b_strong["offer"]) > int(b["offer"]), "%d > %d" % [b_strong["offer"], b["offer"]])
	var b_safe := M.best_offer(40000, 10000.0, 0.9, 0.12, 30000.0 * 0.75, 0.0)
	_ok("a proposer who fears its own duel offers at least as much", int(b_safe["offer"]) >= int(b["offer"]))
	var b_greedy := M.best_offer(40000, 10000.0, 0.9, 0.12, 30000.0 * 0.9, 0.3)
	_ok("greed lowers the offer", int(b_greedy["offer"]) <= int(b["offer"]))
	# ---- the responder: compares the sure offer with the duel's certainty equivalent
	# P2 symbol 3 vs proposer 4, prize $40,000: duel value about $14k
	_ok("a cheap offer is refused (duel)", AI.respond_to_proposal(_view("Mack", "OPPORTUNIST", "HARD", 5000, 40000, 3, 4), {"rngState": 1}) == "DUEL")
	_ok("a fair-but-safe offer is taken", AI.respond_to_proposal(_view("Mack", "OPPORTUNIST", "HARD", 15000, 40000, 3, 4), {"rngState": 1}) == "ACCEPT")
	var cons := 0
	var aggr := 0
	for off in range(5000, 25001, 5000):
		cons += 1 if AI.respond_to_proposal(_view("Dutch", "CONSERVATIVE", "HARD", off, 40000, 3, 4), {"rngState": 7}) == "ACCEPT" else 0
		aggr += 1 if AI.respond_to_proposal(_view("Nico", "AGGRESSIVE", "HARD", off, 40000, 3, 4), {"rngState": 7}) == "ACCEPT" else 0
	_ok("a cautious rival accepts more offers than an aggressive one", cons > aggr, "%d vs %d" % [cons, aggr])
	# the same $25,000 offer on a $60,000 pot: a big leader banks it, a player far behind in the final round gambles
	var lead_v := _view("Mack", "OPPORTUNIST", "HARD", 25000, 60000, 3, 4, 120000)
	var tail_v := _view("Mack", "OPPORTUNIST", "HARD", 25000, 60000, 3, 4, 20000)
	tail_v["players"][0]["money"] = 120000
	tail_v["finalRound"] = true
	var lead_ans := AI.respond_to_proposal(lead_v, {"rngState": 1})
	var tail_ans := AI.respond_to_proposal(tail_v, {"rngState": 1})
	_ok("standing matters: a big leader takes the sure money, a player far behind in the last round duels",
		lead_ans == "ACCEPT" and tail_ans == "DUEL", "%s / %s" % [lead_ans, tail_ans])
	# ---- a real table: deals and duels both happen, and the offer decides which
	var resp := 0
	var acc := 0
	var low_acc := 0
	var low_n := 0
	var high_acc := 0
	var high_n := 0
	for g in range(40):
		var s := Eng.create_game({"playerCount": 4, "seed": 900 + g, "humanPlayerId": null, "names": ["Vito", "Lola", "Mack", "Rosie"], "aiDifficulty": "NORMAL"})
		var ctl = Ctl.new(s)
		ctl.run()
		var last_prop := {}
		var last_prize := 0
		var syms := {}
		var prop_id := ""
		for e in s["events"]:
			if e["type"] == "NEGOTIATION_STARTED":
				syms = e["symbols"]
			elif e["type"] == "PROPOSAL_MADE":
				prop_id = str(e["proposerId"])
				last_prop = e["proposal"]
				last_prize = int(e["prize"])
			elif e["type"] in ["PROPOSAL_ACCEPTED", "DUEL_CALLED"]:
				resp += 1
				var a: bool = e["type"] == "PROPOSAL_ACCEPTED"
				acc += 1 if a else 0
				# v39: "bigger" = against what the duel is worth to this seat. As a share of the pot the check only passed because
				# hopeless hands were offered $0 (and refused); now they get $5,000, more than their duel is worth, and take it.
				var me := str(e["playerId"])
				var pot := last_prize
				for o in last_prop:
					if str(o) != me and str(o) != prop_id:
						pot -= int(last_prop[o])
				var ev := Eng.duel_win_probability(int(syms[me]), int(syms[prop_id]), true) * float(pot)
				var share := float(last_prop.get(me, 0)) / maxf(1.0, ev)
				if share < 0.85:
					low_n += 1
					low_acc += 1 if a else 0
				elif share >= 1.0:
					high_n += 1
					high_acc += 1 if a else 0
		_ok("game %d: money conserved" % g, Eng.check_invariants(s).is_empty()) if g == 0 else null
	var rate := float(acc) / maxf(1.0, resp)
	_ok("named NORMAL table: both deals and duels are common (accept 45-85%%)", rate >= 0.45 and rate <= 0.85, "%.0f%% of %d" % [rate * 100.0, resp])
	_ok("better offers (against the duel value) are accepted more often than poor ones", float(high_acc) / maxf(1.0, high_n) > float(low_acc) / maxf(1.0, low_n),
		"%d/%d vs %d/%d" % [high_acc, high_n, low_acc, low_n])
	print("NEGO MODEL TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

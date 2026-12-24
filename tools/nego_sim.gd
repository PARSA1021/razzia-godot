extends SceneTree
## Negotiation measurement (engine only, all seats AI). For every proposal it records, per responder:
##   the offer, the responder's fair duel value EV = P(win the duel as caller) x pot it would fight for,
##   the answer, and what the responder actually walked away with from that venue.
##   godot --headless --path . -s tools/nego_sim.gd -- n=4 games=300 relic=0 diffs=HARD,NORMAL,NORMAL,EASY
## Difficulties rotate over the seats each game so seat and personality bias cancel out.
## All numbers are AI-vs-AI: they describe the AI, not human players.
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const RM = preload("res://engine/relic_manager.gd")
const T = preload("res://ui/tokens.gd")

const BUCKETS := [0.70, 0.85, 1.00, 1.15]          # offer / EV edges


func _initialize() -> void:
	var n := 4
	var games := 300
	var relic := false
	var diffs: Array = []
	var plain := false          # plain=1: unnamed seats (no character tactics), like the JS reference AI
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		match kv[0]:
			"n": n = int(kv[1])
			"games": games = int(kv[1])
			"relic": relic = kv[1] in ["1", "true"]
			"diffs": diffs = Array(kv[1].split(","))
			"plain": plain = kv[1] in ["1", "true"]
	if diffs.is_empty():
		for i in range(n):
			diffs.append("NORMAL")
	var negs := 0
	var deals := 0                         # negotiations where every responder accepted
	var resp := 0
	var acc := 0
	var by_diff := {}
	var by_pers := {}
	var by_bucket := {}
	var by_rank := {"lead": [0, 0], "mid": [0, 0], "last": [0, 0]}
	var prop_take := 0.0
	var prop_fair := 0.0
	var resp_take_acc := 0.0
	var resp_ev_acc := 0.0
	var duel_callers := 0
	var duel_result := 0.0
	var duel_refused := 0.0
	var duel_ev := 0.0
	var offer_share_sum := 0.0
	var wins_by_diff := {}
	var seats_by_diff := {}
	for g in range(games):
		var names: Array = ["P"]
		for i in range(n - 1):
			names.append(("AI %d" % (i + 2)) if plain else T.AI_NAMES[(g + i) % T.AI_NAMES.size()])
		var cfg := {"playerCount": n, "seed": 70000 + g, "humanPlayerId": null, "names": names, "aiDifficulty": "NORMAL"}
		if relic:
			cfg["relics"] = []
		var s := Eng.create_game(cfg)
		for i in range(n):
			s["players"][i]["aiDifficulty"] = diffs[(i + g) % diffs.size()]
		var ctl = Ctl.new(s)
		ctl.run()
		var money := {}
		var info := {}
		for p in s["players"]:
			money[p["id"]] = 0
			info[p["id"]] = {"d": str(p.get("aiDifficulty", "NORMAL")), "p": str(p.get("personality", ""))}
			seats_by_diff[info[p["id"]]["d"]] = int(seats_by_diff.get(info[p["id"]]["d"], 0)) + 1
		var evs: Array = s["events"]
		var i := 0
		var syms := {}
		while i < evs.size():
			var e: Dictionary = evs[i]
			match str(e["type"]):
				"MONEY_AWARDED":
					money[str(e["playerId"])] = int(money.get(str(e["playerId"]), 0)) + int(e["amount"])
				"NEGOTIATION_STARTED":
					syms = e.get("symbols", {})
				"GAME_ENDED":
					var w: Array = e.get("winnerIds", [])
					for wid in w:
						var dd: String = info[str(wid)]["d"]
						wins_by_diff[dd] = float(wins_by_diff.get(dd, 0.0)) + 1.0 / float(w.size())
				"PROPOSAL_MADE":
					negs += 1
					var bar_id := str(e["barId"])
					var prop_id := str(e["proposerId"])
					var prize := int(e["prize"])
					var proposal: Dictionary = e["proposal"]
					# answers and the venue's payouts until it resolves
					var answers := {}
					var got := {}
					var j := i + 1
					while j < evs.size():
						var f: Dictionary = evs[j]
						var ft := str(f["type"])
						if ft == "PROPOSAL_ACCEPTED" and str(f["barId"]) == bar_id:
							answers[str(f["playerId"])] = "A"
						elif ft == "DUEL_CALLED" and str(f["barId"]) == bar_id:
							answers[str(f["playerId"])] = "D"
						elif ft == "MONEY_AWARDED" and str(f.get("barId", "")) == bar_id:
							got[str(f["playerId"])] = int(got.get(str(f["playerId"]), 0)) + int(f["amount"])
						elif ft == "BAR_RESOLVED" and str(f["barId"]) == bar_id:
							break
						j += 1
					var ranked: Array = money.keys()
					ranked.sort_custom(func(a, b): return int(money[a]) > int(money[b]))
					var all_acc := true
					var fair_prop := float(prize)
					for rid in answers:
						resp += 1
						var offer := int(proposal.get(rid, 0))
						var pot := prize
						for oid in proposal:
							if str(oid) != rid and str(oid) != prop_id:
								pot -= int(proposal[oid])
						var p_win := Eng.duel_win_probability(int(syms.get(rid, 1)), int(syms.get(prop_id, 1)), true)
						if relic and s.get("relics", null) is Dictionary:
							p_win = RM.duel_win_probability(s["relics"], rid, int(syms.get(rid, 1)), prop_id, int(syms.get(prop_id, 1)), true, {"prize": prize})
						var ev := p_win * float(pot)
						fair_prop -= ev
						var a: bool = answers[rid] == "A"
						if a:
							acc += 1
							resp_take_acc += offer
							resp_ev_acc += ev
						else:
							all_acc = false
							duel_callers += 1
							duel_result += float(got.get(rid, 0))
							duel_refused += offer
							duel_ev += ev
						offer_share_sum += float(offer) / maxf(1.0, float(prize))
						var dd: String = info[rid]["d"]
						var pp: String = info[rid]["p"]
						for pair in [[by_diff, dd], [by_pers, pp]]:
							var m: Dictionary = pair[0]
							if not m.has(pair[1]):
								m[pair[1]] = [0, 0]
							m[pair[1]][0] += 1
							m[pair[1]][1] += 1 if a else 0
						var ratio := float(offer) / maxf(1.0, ev)
						var b := 0
						while b < BUCKETS.size() and ratio >= BUCKETS[b]:
							b += 1
						if not by_bucket.has(b):
							by_bucket[b] = [0, 0]
						by_bucket[b][0] += 1
						by_bucket[b][1] += 1 if a else 0
						var rk := ranked.find(rid)
						var rkey := "lead" if rk == 0 else ("last" if rk == ranked.size() - 1 else "mid")
						by_rank[rkey][0] += 1
						by_rank[rkey][1] += 1 if a else 0
					if all_acc:
						deals += 1
					prop_take += float(got.get(prop_id, 0))
					prop_fair += maxf(0.0, fair_prop)
			i += 1
	var pct := func(x, y): return 100.0 * float(x) / float(maxi(1, y))
	print("nego_sim n=%d games=%d relic=%s diffs=%s" % [n, games, str(relic), ",".join(diffs)])
	print("  negotiations/game %.2f   responses %d   accepted %.1f%%   all-accept deals %.1f%%" % [float(negs) / games, resp, pct.call(acc, resp), pct.call(deals, negs)])
	print("  offer = %.1f%% of the pot on average" % (100.0 * offer_share_sum / maxf(1.0, resp)))
	print("  accept rate by offer/EV:  <0.70 %s | 0.70-0.85 %s | 0.85-1.00 %s | 1.00-1.15 %s | >=1.15 %s" % [
		_r(by_bucket, 0), _r(by_bucket, 1), _r(by_bucket, 2), _r(by_bucket, 3), _r(by_bucket, 4)])
	print("  accept rate by difficulty: ", _fmt(by_diff), "   by personality: ", _fmt(by_pers))
	print("  accept rate by standing:   lead %s  mid %s  last %s" % [_r(by_rank, "lead"), _r(by_rank, "mid"), _r(by_rank, "last")])
	print("  proposer: takes %.0f per negotiation (fair duel value %.0f)" % [prop_take / maxf(1, negs), prop_fair / maxf(1, negs)])
	print("  responder accepted: %.0f per answer vs duel value %.0f   called duel: got %.0f (refused %.0f, duel value %.0f)" % [
		resp_take_acc / maxf(1, acc), resp_ev_acc / maxf(1, acc), duel_result / maxf(1, duel_callers), duel_refused / maxf(1, duel_callers), duel_ev / maxf(1, duel_callers)])
	var wtxt: Array = []
	for d in seats_by_diff:
		wtxt.append("%s %.1f%%" % [d, 100.0 * float(wins_by_diff.get(d, 0.0)) / float(seats_by_diff[d])])
	print("  win rate by difficulty (fair %.1f%%): %s" % [100.0 / n, ", ".join(wtxt)])
	quit(0)


func _r(m: Dictionary, k) -> String:
	if not m.has(k) or int(m[k][0]) == 0:
		return "-"
	return "%.0f%% (%d)" % [100.0 * float(m[k][1]) / float(m[k][0]), int(m[k][0])]


func _fmt(m: Dictionary) -> String:
	var out: Array = []
	for k in m:
		out.append("%s %s" % [k, _r(m, k)])
	return ", ".join(out)

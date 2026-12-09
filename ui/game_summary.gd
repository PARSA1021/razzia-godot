extends RefCounted
## Game summary (Phase 13): everything the end-of-game board, the records and the achievements need, computed from the engine's
## own event log (state["events"]) — a pure function, no UI, no randomness, never touches the engine.
##
## compute(events, players) -> {
##   "rounds":  [{round, gained{pid:int}, money{pid:int}, razzia:bool}],        one entry per ROUND_ENDED
##   "players": {pid: {earned, duels, duel_wins, razzias, shut_out, solo_wins, deals, proposals, accepts, duel_calls, best_award, best_bar}},
##   "biggest_award": {pid, amount, barId, round}, "biggest_prize": {barId, prize, round, outcome},
##   "awards":  [{id, title, desc, pid}]      titles of the game (at most 4, each player at most 2)
## }

const T = preload("res://ui/tokens.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const TITLE_MIN := {"duel_king": 2, "razzia": 2, "solo": 2, "dealer": 2}


## Standard competition ranking with explicit tie detection (e.g. 1, 2, 공동 3위, 공동 3위, 5).
static func compute_rankings(ranking: Array) -> Array:
	var out: Array = []
	var counts := {}
	for r in ranking:
		var m := int(r.get("money", 0))
		counts[m] = int(counts.get(m, 0)) + 1
	var cur_rank := 1
	for i in range(ranking.size()):
		var r: Dictionary = ranking[i]
		var m := int(r.get("money", 0))
		if i > 0 and m < int(ranking[i - 1].get("money", 0)):
			cur_rank = i + 1
		out.append({
			"playerId": str(r.get("playerId", "")),
			"money": m,
			"rank": cur_rank,
			"tied": int(counts.get(m, 1)) > 1,
		})
	return out


static func _blank() -> Dictionary:
	return {"earned": 0, "duels": 0, "duel_wins": 0, "razzias": 0, "shut_out": 0, "solo_wins": 0, "deals": 0, "proposals": 0,
		"accepts": 0, "duel_calls": 0, "best_award": 0, "best_bar": "", "relic_earned": 0, "relic_triggers": 0}


static func compute(events: Array, players: Array) -> Dictionary:
	var st := {}
	for p in players:
		st[p["id"]] = _blank()
	var rounds: Array = []
	var biggest_award := {"pid": "", "amount": 0, "barId": "", "round": 0}
	var biggest_prize := {"barId": "", "prize": 0, "round": 0, "outcome": ""}
	var razzia_round := false
	var round_headline := ""
	var proposer_of := {}
	for e in events:
		match e["type"]:
			"MONEY_AWARDED":
				var pid: String = e["playerId"]
				if not st.has(pid):
					continue
				var amt := int(e["amount"])
				st[pid]["earned"] += amt
				if amt > int(st[pid]["best_award"]):
					st[pid]["best_award"] = amt
					st[pid]["best_bar"] = e["barId"]
				if amt > int(biggest_award["amount"]):
					biggest_award = {"pid": pid, "amount": amt, "barId": e["barId"], "round": int(e["round"])}
			"RAZZIA_ACTIVATED":
				razzia_round = true
				for pid in e["razzias"]:
					if st.has(pid):
						st[pid]["razzias"] += 1
				for pid in e["shutOut"]:
					if st.has(pid):
						st[pid]["shut_out"] += 1
			"BAR_RESOLVED":
				if e.get("kind", "") == "SINGLE_ZOCKER" and st.has(e["winnerId"]):
					st[e["winnerId"]]["solo_wins"] += 1
				if e.has("outcome"):
					if int(e.get("money", 0)) > int(biggest_prize["prize"]):
						biggest_prize = {"barId": e["barId"], "prize": int(e["money"]), "round": int(e["round"]), "outcome": e["outcome"]}
					if e["outcome"] == "DEAL" and st.has(e.get("proposerId", "")):
						st[e["proposerId"]]["deals"] += 1
			"PROPOSAL_MADE":
				if st.has(e["proposerId"]):
					st[e["proposerId"]]["proposals"] += 1
			"PROPOSAL_ACCEPTED":
				if st.has(e["playerId"]):
					st[e["playerId"]]["accepts"] += 1
			"DUEL_CALLED":
				if st.has(e["playerId"]):
					st[e["playerId"]]["duel_calls"] += 1
			"DUEL_RESOLVED":
				for pid in [e["playerA"], e["playerB"]]:
					if st.has(pid):
						st[pid]["duels"] += 1
				if st.has(e["winnerId"]):
					st[e["winnerId"]]["duel_wins"] += 1
			"RELIC_TRIGGERED":
				var r_pid: String = str(e.get("playerId", ""))
				if st.has(r_pid):
					st[r_pid]["relic_triggers"] = int(st[r_pid]["relic_triggers"]) + 1
					st[r_pid]["relic_earned"] = int(st[r_pid]["relic_earned"]) + int(e.get("amount", 0))
			"HEADLINE_ANNOUNCED":
				round_headline = str(e.get("title_ko", e.get("headlineId", "")))
			"ROUND_ENDED":
				rounds.append({
					"round": int(e["round"]),
					"gained": e["gained"].duplicate(),
					"money": e["money"].duplicate(),
					"razzia": razzia_round,
					"headline": round_headline,
				})
				razzia_round = false
				round_headline = ""
	return {"rounds": rounds, "players": st, "biggest_award": biggest_award, "biggest_prize": biggest_prize, "awards": _awards(st, players)}


## Returns all players tied for first on `key` (>= minimum).
## For `duel_king`, breaks ties strictly by: wins desc -> win_rate desc -> losses asc; remaining ties share a co-award.
static func _top_winners(st: Dictionary, players: Array, key: String, minimum: int, is_duel_king: bool) -> Array:
	var best_pids: Array = []
	var best_v := minimum - 1
	var best_rate := -1.0
	var best_losses := 999999
	for p in players:
		var pid: String = str(p["id"])
		var v := int(st[pid][key])
		if v < minimum:
			continue
		if is_duel_king:
			var duels := maxi(1, int(st[pid]["duels"]))
			var losses := int(st[pid]["duels"]) - v
			var rate := float(v) / float(duels)
			var better := false
			var equal := false
			if v > best_v:
				better = true
			elif v == best_v:
				if rate > best_rate + 0.0001:
					better = true
				elif absf(rate - best_rate) <= 0.0001:
					if losses < best_losses:
						better = true
					elif losses == best_losses:
						equal = true
			if better:
				best_v = v
				best_rate = rate
				best_losses = losses
				best_pids = [pid]
			elif equal:
				best_pids.append(pid)
		else:
			if v > best_v:
				best_v = v
				best_pids = [pid]
			elif v == best_v:
				best_pids.append(pid)
	return best_pids


static func _awards(st: Dictionary, players: Array) -> Array:
	var out: Array = []
	var count := {}
	var specs := [
		["duel_king", "결투왕", "duel_wins", "duel_king", true, func(d):
			var w := int(d["duel_wins"])
			var l := int(d["duels"]) - w
			return T.t("결투 %d승 %d패") % [w, l]],
		["razzia", "단속반장", "razzias", "razzia", false, func(d): return T.t("단속 발동 %d회") % int(d["razzias"])],
		["solo", "독점왕", "solo_wins", "solo", false, func(d): return T.t("혼자 차지한 술집 %d곳") % int(d["solo_wins"])],
		["dealer", "협상가", "deals", "dealer", false, func(d): return T.t("제안이 그대로 통과된 협상 %d번") % int(d["deals"])],
	]
	for sp in specs:
		var winners := _top_winners(st, players, sp[2], int(TITLE_MIN[sp[3]]), bool(sp[4]))
		var eligible: Array = []
		for pid in winners:
			if int(count.get(pid, 0)) < 2:
				eligible.append(pid)
		if eligible.is_empty():
			continue
		for pid in eligible:
			count[pid] = int(count.get(pid, 0)) + 1
		var primary_pid: String = str(eligible[0])
		out.append({
			"id": sp[0],
			"title": sp[1],
			"desc": sp[5].call(st[primary_pid]),
			"pid": primary_pid,
			"pids": eligible,
			"tied": eligible.size() > 1,
		})
	return out


## Money of every player after each round, for the line chart.
## When `state` is passed, aligns the final point with RelicManager.compute_final_assets() so chart == modal == HUD.
static func money_series(summary: Dictionary, players: Array, state: Dictionary = {}) -> Dictionary:
	var s := {}
	for p in players:
		var pid: String = str(p["id"])
		s[pid] = []
		for r in summary["rounds"]:
			s[pid].append(int(r["money"].get(pid, 0)))
		if not state.is_empty() and not s[pid].is_empty():
			var assets := RelicManager.compute_final_assets(state, pid)
			s[pid][s[pid].size() - 1] = int(assets["total"])
	return s


## The round in which `pid` gained the most (0 when never).
static func best_round(summary: Dictionary, pid: String) -> Dictionary:
	var best := {"round": 0, "gained": 0}
	for r in summary["rounds"]:
		var g := int(r["gained"].get(pid, 0))
		if g > int(best["gained"]):
			best = {"round": int(r["round"]), "gained": g}
	return best

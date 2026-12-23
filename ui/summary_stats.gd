extends RefCounted
class_name SummaryStats
## Single canonical aggregation source for Game Summary, Settlement, Result Modal, and Records.
## Every metric name and exact definition is fixed here so no two screens can ever disagree:
##
## - 단속 카드 사용 (`raid_cards_used`, per-player):
##     Number of times this player played a Police Raid (RAZZIA) card that participated in an activated raid.
## - 단속이 일어난 라운드 (`raid_rounds_count`, game-wide):
##     Number of distinct rounds in which at least one Police Raid activated.
## - 협상 성사 (`deals`, per-player & `biggest_deal`):
##     Negotiations resolved strictly by peaceful agreement (`outcome == "DEAL"`). Duels are NEVER counted here.
## - 결투 (`duels`, `duel_wins`, `duel_losses`):
##     Resolved duels (`DUEL_RESOLVED`). Duel King tie-breaker: wins desc -> win rate desc -> losses asc -> co-award.
## - 가장 큰 한 방 (`biggest_award`):
##     Single largest payout awarded to one player at once (`MONEY_AWARDED`).
## - 하이라이트 중복 금지:
##     `biggest_deal` only counts `outcome == "DEAL"` AND skips any event sharing `(round, barId)` with `biggest_award`.
##     If no distinct agreed negotiation exists, `biggest_deal` returns `{}` so the card is hidden cleanly.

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
	return {
		"earned": 0,
		"duels": 0,
		"duel_wins": 0,
		"razzias": 0,          # alias of raid_cards_used for backward compatibility
		"raid_cards_used": 0,  # 단속 카드 사용 (플레이어별)
		"shut_out": 0,
		"solo_wins": 0,
		"deals": 0,            # 협상 성사 (합의로 끝난 건만)
		"proposals": 0,
		"accepts": 0,
		"duel_calls": 0,
		"best_award": 0,
		"best_bar": "",
		"relic_earned": 0,
		"relic_triggers": 0,
	}


static func compute(events: Array, players: Array) -> Dictionary:
	var st := {}
	for p in players:
		st[p["id"]] = _blank()

	var rounds: Array = []
	var all_awards: Array = []
	var all_deals: Array = []      # strictly outcome == "DEAL"
	var razzia_round := false
	var round_headline := ""
	var raid_rounds_count := 0

	for e in events:
		match e.get("type", ""):
			"MONEY_AWARDED":
				var pid: String = str(e["playerId"])
				if not st.has(pid):
					continue
				var amt := int(e["amount"])
				var bid := str(e.get("barId", ""))
				var rnd := int(e.get("round", 0))
				st[pid]["earned"] = int(st[pid]["earned"]) + amt
				if amt > int(st[pid]["best_award"]):
					st[pid]["best_award"] = amt
					st[pid]["best_bar"] = bid
				if amt > 0:
					all_awards.append({"pid": pid, "amount": amt, "barId": bid, "round": rnd})
			"RAZZIA_ACTIVATED":
				razzia_round = true
				for pid in e.get("razzias", []):
					var spid := str(pid)
					if st.has(spid):
						st[spid]["razzias"] = int(st[spid]["razzias"]) + 1
						st[spid]["raid_cards_used"] = int(st[spid]["raid_cards_used"]) + 1
				for pid in e.get("shutOut", []):
					var spid := str(pid)
					if st.has(spid):
						st[spid]["shut_out"] = int(st[spid]["shut_out"]) + 1
			"BAR_RESOLVED":
				if str(e.get("kind", "")) == "SINGLE_ZOCKER":
					var wid := str(e.get("winnerId", ""))
					if st.has(wid):
						st[wid]["solo_wins"] = int(st[wid]["solo_wins"]) + 1
				if e.has("outcome"):
					var oc := str(e.get("outcome", ""))
					# 협상 성사: strictly agreed DEAL (never DUEL / ONE_REJECTS / BOTH_REJECT / TOURNAMENT)
					if oc == "DEAL":
						var prop_id := str(e.get("proposerId", ""))
						if st.has(prop_id):
							st[prop_id]["deals"] = int(st[prop_id]["deals"]) + 1
						all_deals.append({
							"barId": str(e.get("barId", "")),
							"prize": int(e.get("money", 0)),
							"round": int(e.get("round", 0)),
							"outcome": oc,
							"proposerId": prop_id,
						})
			"PROPOSAL_MADE":
				var pid := str(e.get("proposerId", ""))
				if st.has(pid):
					st[pid]["proposals"] = int(st[pid]["proposals"]) + 1
			"PROPOSAL_ACCEPTED":
				var pid := str(e.get("playerId", ""))
				if st.has(pid):
					st[pid]["accepts"] = int(st[pid]["accepts"]) + 1
			"DUEL_CALLED":
				var pid := str(e.get("playerId", ""))
				if st.has(pid):
					st[pid]["duel_calls"] = int(st[pid]["duel_calls"]) + 1
			"DUEL_RESOLVED":
				for pid in [str(e.get("playerA", "")), str(e.get("playerB", ""))]:
					if st.has(pid):
						st[pid]["duels"] = int(st[pid]["duels"]) + 1
				var wid := str(e.get("winnerId", ""))
				if st.has(wid):
					st[wid]["duel_wins"] = int(st[wid]["duel_wins"]) + 1
			"RELIC_TRIGGERED":
				var r_pid: String = str(e.get("playerId", ""))
				if st.has(r_pid) and str(e.get("relicId", "")) != "momentum":
					st[r_pid]["relic_triggers"] = int(st[r_pid]["relic_triggers"]) + 1
					st[r_pid]["relic_earned"] = int(st[r_pid]["relic_earned"]) + int(e.get("amount", 0))
			"HEADLINE_ANNOUNCED":
				round_headline = str(e.get("title_ko", e.get("headlineId", "")))
			"ROUND_ENDED":
				if razzia_round:
					raid_rounds_count += 1
				rounds.append({
					"round": int(e["round"]),
					"gained": e["gained"].duplicate(),
					"money": e["money"].duplicate(),
					"razzia": razzia_round,
					"headline": round_headline,
				})
				razzia_round = false
				round_headline = ""

	# Pick biggest_award (가장 큰 한 방)
	all_awards.sort_custom(func(a, b): return int(a["amount"]) > int(b["amount"]))
	var biggest_award: Dictionary = all_awards[0] if not all_awards.is_empty() else {"pid": "", "amount": 0, "barId": "", "round": 0}
	var used_key := "%d:%s" % [int(biggest_award.get("round", 0)), str(biggest_award.get("barId", ""))]

	# Pick biggest_deal (가장 큰 협상 — strictly DEAL, and NEVER duplicates biggest_award's event!)
	all_deals.sort_custom(func(a, b): return int(a["prize"]) > int(b["prize"]))
	var biggest_deal: Dictionary = {}
	for d in all_deals:
		var dk := "%d:%s" % [int(d.get("round", 0)), str(d.get("barId", ""))]
		if int(biggest_award.get("amount", 0)) > 0 and dk == used_key:
			continue
		biggest_deal = d
		break

	return {
		"rounds": rounds,
		"players": st,
		"raid_rounds_count": raid_rounds_count,
		"biggest_award": biggest_award,
		"biggest_prize": biggest_deal,   # backward-compatible key, now strictly deduplicated DEAL
		"biggest_deal": biggest_deal,
		"awards": _awards(st, players),
	}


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
		["duel_king", "결투왕", "duel_wins", "duel_king", true, "award_duel_king", func(d):
			var w := int(d["duel_wins"])
			var l := int(d["duels"]) - w
			return T.t("결투 %d승 %d패") % [w, l]],
		["razzia", "단속반장", "raid_cards_used", "razzia", false, "award_raid_chief", func(d):
			return T.t("단속 카드 사용 %d회") % int(d["raid_cards_used"])],
		["solo", "독점왕", "solo_wins", "solo", false, "award_monopolist", func(d):
			return T.t("혼자 차지한 술집 %d곳") % int(d["solo_wins"])],
		["dealer", "협상가", "deals", "dealer", false, "award_negotiator", func(d):
			return T.t("협상 성사 %d회") % int(d["deals"])],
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
			"icon": sp[5],
			"desc": sp[6].call(st[primary_pid]),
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


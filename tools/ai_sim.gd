extends SceneTree
## AI-only simulation (no UI): difficulty ladder, personality profile, and solo engagement tension metrics.
##   godot --headless --path . --script res://tools/ai_sim.gd -- n=4 games=300 diffs=HARD,NORMAL,NORMAL,NORMAL
## Difficulties rotate over the seats every game so seat/personality bias cancels out.
## Prints per-difficulty, per-personality tables, plus solo pacing metrics:
##   - lead_changes_avg: average leader changes per game (higher = tighter tug-of-war)
##   - final3_comeback_rate: % of games won by someone NOT in 1st place entering the final 3 rounds
##   - avg_margin_pct: average (1st - 2nd) / 1st final money gap (lower = closer finishes)

const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const T = preload("res://ui/tokens.gd")


func _initialize() -> void:
	var n := 4
	var games := 100
	var diffs: Array = []
	var base_seed := 1000
	var relic_mode := false
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		match kv[0]:
			"n": n = int(kv[1])
			"games": games = int(kv[1])
			"diffs": diffs = Array(kv[1].split(","))
			"seed": base_seed = int(kv[1])
			"relic": relic_mode = (kv[1] == "1" or kv[1] == "true")
	if diffs.is_empty():
		for i in range(n):
			diffs.append("NORMAL")
	var by_diff := {}
	var by_pers := {}
	var total_lead_changes := 0
	var final3_comebacks := 0
	var margin_pct_sum := 0.0
	var boss_telegraphs := 0
	var boss_counters := 0

	var cast_names: Array = []
	for i in range(n):
		cast_names.append(T.AI_NAMES[i % T.AI_NAMES.size()])

	for g in range(games):
		# Use non-resonant seed stride so init_boss() distributes Boss evenly across every difficulty seat
		var sim_seed := base_seed + g * 17 + (g / n)
		var cfg := {"playerCount": n, "seed": sim_seed, "humanPlayerId": null, "names": cast_names}
		if relic_mode:
			cfg["relics"] = []
			cfg["ascension"] = 2
		var s := Eng.create_game(cfg)
		var assign := {}
		for i in range(n):
			var d: String = diffs[(i + g) % n]
			s["players"][i]["aiDifficulty"] = d
			assign[s["players"][i]["id"]] = {"d": d, "p": s["players"][i]["personality"]}
		Ctl.new(s).run()
		var winners: Array = []
		var round_leaders: Array = []
		for e in s["events"]:
			match e["type"]:
				"GAME_ENDED":
					winners = e["winnerIds"]
				"BOSS_TELEGRAPH":
					boss_telegraphs += 1
				"BOSS_COUNTERED":
					boss_counters += 1
				"ROUND_ENDED":
					var mm: Dictionary = e["money"]
					var best_m := -1
					var leaders: Array = []
					for pid in mm:
						var v := int(mm[pid])
						if v > best_m:
							best_m = v
							leaders = [str(pid)]
						elif v == best_m:
							leaders.append(str(pid))
					round_leaders.append(leaders[0] if leaders.size() == 1 else "")

		# Compute lead changes & final-3 comeback
		var prev_l := ""
		for l in round_leaders:
			if l != "":
				if prev_l != "" and l != prev_l:
					total_lead_changes += 1
				prev_l = l
		if round_leaders.size() >= 4:
			var f3_leader: String = str(round_leaders[round_leaders.size() - 4])
			if f3_leader != "" and not (f3_leader in winners):
				final3_comebacks += 1

		var money := {}
		var sorted_m: Array = []
		for p in s["players"]:
			var pm := int(p["money"])
			money[p["id"]] = pm
			sorted_m.append(pm)
		sorted_m.sort()
		sorted_m.reverse()
		if sorted_m.size() >= 2 and sorted_m[0] > 0:
			margin_pct_sum += float(sorted_m[0] - sorted_m[1]) / float(sorted_m[0])

		var total := 0
		for id in money:
			total += money[id]
		for p in s["players"]:
			var id: String = p["id"]
			var d: String = assign[id]["d"]
			var pe: String = assign[id]["p"]
			for key in [[by_diff, d], [by_pers, pe]]:
				var t: Dictionary = key[0].get(key[1], {"seats": 0, "wins": 0.0, "share": 0.0, "resp": 0, "duel": 0, "prop": 0, "prop_keep": 0.0, "duels": 0, "duel_won": 0})
				t["seats"] += 1
				if id in winners:
					t["wins"] += 1.0 / winners.size()
				t["share"] += float(money[id]) / maxf(1.0, float(total))
				key[0][key[1]] = t
		for e in s["events"]:
			match e["type"]:
				"PROPOSAL_MADE":
					var a: Dictionary = assign[e["proposerId"]]
					for t in [by_diff[a["d"]], by_pers[a["p"]]]:
						t["prop"] += 1
					var alloc: Dictionary = e["proposal"] if e.has("proposal") else {}
					if alloc.has(e["proposerId"]):
						var tot := 0
						for k in alloc:
							tot += int(alloc[k])
						for t in [by_diff[a["d"]], by_pers[a["p"]]]:
							t["prop_keep"] += float(alloc[e["proposerId"]]) / maxf(1.0, float(tot))
				"PROPOSAL_ACCEPTED":
					var a2: Dictionary = assign[e["playerId"]]
					for t in [by_diff[a2["d"]], by_pers[a2["p"]]]:
						t["resp"] += 1
				"DUEL_CALLED":
					var a3: Dictionary = assign[e["playerId"]]
					for t in [by_diff[a3["d"]], by_pers[a3["p"]]]:
						t["resp"] += 1
						t["duel"] += 1
				"DUEL_RESOLVED":
					var w: String = e["winnerId"]
					for pid in [e["playerA"], e["playerB"]]:
						var a4: Dictionary = assign[pid]
						for t in [by_diff[a4["d"]], by_pers[a4["p"]]]:
							t["duels"] += 1
							if pid == w:
								t["duel_won"] += 1

	for title in ["난이도", "성격"]:
		var tab: Dictionary = by_diff if title == "난이도" else by_pers
		print("== %s (n=%d, games=%d, fair share = %.1f%%)" % [title, n, games, 100.0 / n])
		for k in tab:
			var t: Dictionary = tab[k]
			print("  %-12s seats=%4d win=%5.1f%% moneyShare=%5.1f%% duelCall=%5.1f%% (of %d responses) propKeep=%5.1f%% duelWin=%5.1f%% (%d duels)" % [
				k, t["seats"], 100.0 * t["wins"] / t["seats"], 100.0 * t["share"] / t["seats"],
				100.0 * t["duel"] / maxf(1.0, t["resp"]), t["resp"], 100.0 * t["prop_keep"] / maxf(1.0, t["prop"]),
				100.0 * t["duel_won"] / maxf(1.0, t["duels"]), t["duels"]])
	print("== 솔로 긴장감 지표 (n=%d, games=%d, relic=%s)" % [n, games, str(relic_mode)])
	print("  lead_changes_avg=%.2f  final3_comeback_rate=%.1f%%  avg_margin_pct=%.1f%%" % [
		float(total_lead_changes) / float(maxi(1, games)),
		100.0 * float(final3_comebacks) / float(maxi(1, games)),
		100.0 * margin_pct_sum / float(maxi(1, games)),
	])
	if relic_mode:
		print("  boss_telegraphs=%d  boss_counters=%d (%.1f%%)" % [
			boss_telegraphs, boss_counters, 100.0 * float(boss_counters) / float(maxi(1, boss_telegraphs))
		])
	quit()

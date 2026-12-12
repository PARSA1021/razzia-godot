extends SceneTree
## Relic balance simulation (engine only, no UI). The test seat P1 is played by the NORMAL AI; its relics are fixed by
## the scenario (it never shops), the rivals are the real cast (names -> signature passives) and shop as in a real game.
## Every scenario runs on the SAME seeds, so differences between scenarios are paired, not noise between deals.
##   godot --headless --path . -s tools/relic_sim.gd -- games=300 n=5 set=singles
## Assumption to keep in mind: the AI does not change how it plays because of its relics (a human would).
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const RM = preload("res://engine/relic_manager.gd")
const T = preload("res://ui/tokens.gd")

const LATE_ROUND := 6


func _scenarios(set_name: String) -> Array:
	var out: Array = [["none", [], []]]
	match set_name:
		"singles":
			for id in RM.RELICS.keys():
				out.append([id, [id], []])
		"late":
			for id in RM.RELICS.keys():
				out.append([id + "@late", [], [id]])
		"builds":
			out.append_array([
				["duel_lock", ["lucky_coin", "blood_pact", "loaded_dice", "high_roller"], []],
				["duel_lock+dd", ["lucky_coin", "blood_pact", "loaded_dice", "high_roller", "double_down"], []],
				["econ_engine", ["syndicate_crest", "golden_scale", "swiss_account", "protection_racket", "black_ledger"], []],
				["crest+scale", ["syndicate_crest", "golden_scale"], []],
				["police", ["corrupt_chief", "dirty_cop", "informant"], []],
				["duel_all", ["lucky_coin", "blood_pact", "loaded_dice", "high_roller", "poker_face"], []],
				["streak", ["hot_hand", "protection_racket", "black_ledger"], []],
				["high_risk", ["double_down", "high_roller"], []],
				["commons", ["lucky_coin", "protection_racket", "bootleg_truck"], []],
				["bad_mix", ["poker_face", "bootleg_truck", "hot_hand"], []],
				["one_strong_early", ["informant"], []],
				["late_engine", [], ["syndicate_crest", "golden_scale", "swiss_account"]],
				["econ_engine@late", [], ["syndicate_crest", "golden_scale", "swiss_account", "protection_racket", "black_ledger"]],
				["duel_lock+dd@late", [], ["lucky_coin", "blood_pact", "loaded_dice", "high_roller", "double_down"]],
			])
	return out


func _initialize() -> void:
	var games := 200
	var n := 5
	var set_name := "singles"
	var only := ""
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		match kv[0]:
			"games": games = int(kv[1])
			"n": n = int(kv[1])
			"set": set_name = kv[1]
			"only": only = kv[1]
	print("relic_sim n=%d games=%d set=%s (fair share %.1f%%)" % [n, games, set_name, 100.0 / n])
	print("%-22s %7s %9s %9s %7s %7s %8s %8s" % ["scenario", "win%", "money", "relic$", "duels", "duelW%", "raidLost", "trig/g"])
	for sc in _scenarios(set_name):
		if only != "":
			var hit := false
			for o in only.split(","):
				if o in str(sc[0]):
					hit = true
			if not hit:
				continue
		_run(sc, games, n)
	quit(0)


func _run(sc: Array, games: int, n: int) -> void:
	var win := 0.0
	var money := 0
	var relic_cash := 0
	var duels := 0
	var duel_wins := 0
	var raid_lost := 0
	var trig := 0
	var by_relic := {}
	for g in range(games):
		var names: Array = ["P"]
		for i in range(n - 1):
			names.append(T.AI_NAMES[(g + i) % T.AI_NAMES.size()])
		var s := Eng.create_game({"playerCount": n, "seed": 50000 + g, "humanPlayerId": null, "names": names,
			"aiDifficulty": "NORMAL", "relics": []})
		s["noShop"] = ["P1"]
		for r in sc[1]:
			RM.add_relic(s, "P1", r)
		var ctl = Ctl.new(s)
		var late: Array = sc[2]
		if not late.is_empty():
			ctl.on_action = func(st, _a):
				if int(st.get("round", 1)) >= LATE_ROUND and not bool(st.get("_lateDone", false)):
					st["_lateDone"] = true
					for r in late:
						RM.add_relic(st, "P1", r)
		ctl.run()
		for e in s["events"]:
			match str(e["type"]):
				"GAME_ENDED":
					var w: Array = e.get("winnerIds", [])
					if "P1" in w:
						win += 1.0 / float(w.size())
				"DUEL_RESOLVED":
					if str(e.get("playerA", "")) == "P1" or str(e.get("playerB", "")) == "P1":
						duels += 1
						if str(e.get("winnerId", "")) == "P1":
							duel_wins += 1
				"RELIC_TRIGGERED":
					if str(e.get("playerId", "")) == "P1" and RM.RELICS.has(str(e.get("relicId", ""))):
						trig += 1
						if str(e.get("detail", "")) not in ["SCORE_BOOST", "STACK_GAINED", "STACKS_RESET", "DIE_UPGRADED", "HIGH_STAKES_BOOST", "TIE_OVERRULED", "ASSET_LIQUIDATION", "DUEL_CAP", "SMALL_POT_PENALTY", "INTEREST_SKIPPED", "STREAK_RESET"]:
							relic_cash += int(e.get("amount", 0))
							by_relic[str(e["relicId"])] = int(by_relic.get(str(e["relicId"]), 0)) + int(e.get("amount", 0))
				"RAZZIA_ACTIVATED":
					if "P1" in e.get("shutOut", []):
						raid_lost += 1
		money += int(Eng.get_player(s, "P1")["money"])
	print("%-22s %6.1f%% %9d %9d %7.2f %6.1f%% %8.2f %8.2f" % [sc[0], 100.0 * win / games, money / games, relic_cash / games,
		float(duels) / games, 100.0 * duel_wins / maxi(1, duels), float(raid_lost) / games, float(trig) / games])
	if by_relic.size() > 1:
		var parts: Array = []
		for k in by_relic:
			parts.append("%s %d" % [k, by_relic[k] / games])
		print("    cash by relic/game: ", ", ".join(parts))

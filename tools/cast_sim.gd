extends SceneTree
## v39: how the real cast behaves, by name (engine only, AI against AI; it says nothing about human players):
##   how often each rival answers an offer with a duel, its win rate, and how many offers are worth $0.
##   godot --headless --path . -s tools/cast_sim.gd -- n=6 games=600 [diff=NORMAL] [rot=1] [house=1]
## Seat P1 stands in for the human seat ("나", played by the AI). rot=1 deals the cast to different seats every game.
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const T = preload("res://ui/tokens.gd")
func _initialize() -> void:
	var a := {}
	for x in OS.get_cmdline_user_args():
		var kv := x.split("="); a[kv[0]] = kv[1]
	var n := int(a.get("n","6")); var games := int(a.get("games","200"))
	var st := {}; var off := 0; var zero := 0; var zero_live := 0; var negs := 0; var pers := {}
	for g in games:
		var names := ["나"]
		for i in n - 1: names.append(T.AI_NAMES[i % T.AI_NAMES.size()] if a.get("rot","0")=="0" else T.AI_NAMES[(g+i) % T.AI_NAMES.size()])
		var s := Eng.create_game({"playerCount": n, "seed": 90000 + g, "humanPlayerId": null, "names": names, "aiDifficulty": a.get("diff","NORMAL"), "houseRules": a.get("house", "0") == "1"})
		var nm := {}
		for p in s["players"]:
			nm[p["id"]] = p["name"]; pers[p["name"]] = p.get("personality","")
			if not st.has(p["name"]): st[p["name"]] = [0,0,0,0.0]
			st[p["name"]][0] += 1
		Ctl.new(s).run()
		var syms := {}
		for e in s["events"]:
			match str(e["type"]):
				"NEGOTIATION_STARTED": syms = e.get("symbols", {})
				"PROPOSAL_MADE":
					negs += 1
					for q in e["proposal"]:
						if q != e["proposerId"]:
							off += 1
							if int(e["proposal"][q]) == 0:
								zero += 1
								if Eng.duel_win_probability(int(syms[q]), int(syms[e["proposerId"]]), true) > 0.0: zero_live += 1
				"PROPOSAL_ACCEPTED": st[nm[e["playerId"]]][1] += 1
				"DUEL_CALLED": st[nm[e["playerId"]]][2] += 1
				"GAME_ENDED":
					for w in e["winnerIds"]: st[nm[w]][3] += 1.0 / e["winnerIds"].size()
	print("CAST n=%d games=%d offers=%d zero=%d (%.1f%%) zero_with_chance=%d" % [n, games, off, zero, 100.0*zero/off, zero_live])
	var byp := {}
	for k in st:
		var r: Array = st[k]
		print("  %-6s %-13s duel %.0f%% (%d)  win %.1f%% (fair %.1f)" % [k, pers[k], 100.0*r[2]/maxi(1,r[1]+r[2]), r[1]+r[2], 100.0*r[3]/r[0], 100.0/n])
		if not byp.has(pers[k]): byp[pers[k]] = [0,0]
		byp[pers[k]][0] += r[2]; byp[pers[k]][1] += r[1]+r[2]
	for k in byp: print("  PERS %s duel %.0f%%" % [k, 100.0*byp[k][0]/byp[k][1]])
	quit()

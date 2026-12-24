extends SceneTree
## v39: a rival is one person everywhere: temperament follows the name (not the seat), the ink is the same on every screen
## and never confused with another, and no rival ever "offers" $0 when it could put money on the table.
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const T = preload("res://ui/tokens.gd")
const NegoPanel = preload("res://ui/nego_panel.gd")
var fails := 0


func _ok(what: String, ok: bool, detail: String = "") -> void:
	print(("  ok   " if ok else "  FAIL ") + what + ("" if ok or detail == "" else "  -> " + detail))
	if not ok:
		fails += 1


func _initialize() -> void:
	var seen := {}
	for shift in 7:
		var names := ["나"]
		for i in 5:
			names.append(T.AI_NAMES[(i + shift) % 7])
		var s := Eng.create_game({"playerCount": 6, "seed": 5, "humanPlayerId": "P1", "names": names})
		for p in s["players"]:
			if not p["isHuman"]:
				if not seen.has(p["name"]):
					seen[p["name"]] = {}
				seen[p["name"]][p["personality"]] = true
	var stable := seen.size() == 7
	for k in seen:
		stable = stable and seen[k].size() == 1
	_ok("temperament follows the character, whatever the seat", stable, str(seen))
	_ok("Rosie is the peaceful one, Nico and Mack the duelists", seen["Rosie"].has("CONSERVATIVE") and seen["Nico"].has("AGGRESSIVE") and seen["Mack"].has("AGGRESSIVE"))
	var plain := Eng.create_game({"playerCount": 4, "seed": 5, "humanPlayerId": "P1", "names": []})
	_ok("unnamed seats keep the seat order", plain["players"][1]["personality"] == "CONSERVATIVE" and plain["players"][2]["personality"] == "AGGRESSIVE")

	var empty := []
	var offers := 0
	for diff in ["EASY", "NORMAL", "HARD"]:
		for g in 25:
			var s := Eng.create_game({"playerCount": 5, "seed": 700 + g, "humanPlayerId": null, "names": ["Sal", "Vito", "Lola", "Mack", "Nico"], "aiDifficulty": diff})
			Ctl.new(s).run()
			for e in s["events"]:
				if str(e["type"]) != "PROPOSAL_MADE":
					continue
				var sum := 0
				for id in e["proposal"]:
					offers += 1
					sum += int(e["proposal"][id])
					if int(e["proposal"][id]) == 0 and id != e["proposerId"] and int(e["proposal"][e["proposerId"]]) >= 10000:
						empty.append([diff, g, e["proposal"]])
				if sum != int(e["prize"]):
					empty.append(["sum", e])
	_ok("no $0 offer while the proposer keeps $10,000 or more (%d shares)" % offers, offers > 500 and empty.is_empty(), str(empty.slice(0, 2)))

	var players := [{"id": "P1", "name": "나"}, {"id": "P2", "name": "Lola"}, {"id": "P3", "name": "Vito"}]
	var np := NegoPanel.new()
	np.human_id = "P1"
	np.names = {"P1": "나", "P2": "Lola", "P3": "Vito"}
	np.neg = {"claimantIds": ["P3", "P1"]}
	var same := true
	for id in ["P1", "P2", "P3"]:
		same = same and np._pcolor(id) == PlayerColor.for_player(id, players, "P1")
	_ok("one ink per rival: negotiation panel = tables and chart", same and PlayerColor.by_name("Lola") == PlayerColor.for_player("P2", players, "P1"))
	np.free()
	print("CAST IDENTITY: ", "PASS" if fails == 0 else "FAIL")
	quit(1 if fails > 0 else 0)

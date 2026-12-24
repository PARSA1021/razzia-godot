extends SceneTree
## v16 local play log (ui/playlog.gd): what it stores, that it stays anonymous and small, and that it can be deleted.
##   godot --headless --path . --script res://tests/playlog_test.gd
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const AI = preload("res://ai/ai.gd")
const Playlog = preload("res://ui/playlog.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _play() -> Dictionary:
	var s := Eng.create_game({"playerCount": 4, "seed": 88, "humanPlayerId": "P1", "names": ["Secret Name", "Vito", "Lola", "Mack"],
		"aiDifficulty": "NORMAL", "relics": [], "noHeadlines": true, "noBoss": true})
	var ctl = Ctl.new(s)
	var rng := AI.new_rng(3)
	for _i in range(2000):
		var p = ctl.run()
		if p == null:
			break
		var v := Eng.get_public_view(s, "P1")
		match p["type"]:
			"SELECT_CARD": ctl.submit({"type": "SELECT_CARD", "playerId": "P1", "cardId": AI.choose_card(v, rng)})
			"PLACE_EXTRA_MONEY": ctl.submit({"type": "PLACE_EXTRA_MONEY", "playerId": "P1", "barId": AI.choose_extra_bar(v, rng)})
			"MAKE_PROPOSAL": ctl.submit({"type": "MAKE_PROPOSAL", "playerId": "P1", "allocations": AI.make_proposal(v, rng)})
			"RESPOND": ctl.submit({"type": "RESPOND", "playerId": "P1", "response": AI.respond_to_proposal(v, rng)})
	return s


func _initialize() -> void:
	Playlog.clear()
	var s := _play()
	_ok("the game finished", str(s["phase"]) == "GAME_OVER" or s["events"].any(func(e): return e["type"] == "GAME_ENDED"))
	var e := Playlog.entry_for(s, "P1", 600, false)
	_ok("mode / players / intro stage recorded", e["mode"] == "RELIC" and e["players"] == 4 and e["intro"] == "relics")
	var c: Dictionary = e["counts"]
	var my_resp := 0
	var my_props := 0
	for ev in s["events"]:
		if ev["type"] in ["PROPOSAL_ACCEPTED", "DUEL_CALLED"] and str(ev["playerId"]) == "P1":
			my_resp += 1
		if ev["type"] == "PROPOSAL_MADE" and str(ev["proposerId"]) == "P1":
			my_props += 1
	_ok("negotiation counts match the event log", int(c["accepted"]) + int(c["duelCalls"]) == my_resp and int(c["proposals"]) == my_props,
		"%d+%d / %d, %d/%d" % [c["accepted"], c["duelCalls"], my_resp, c["proposals"], my_props])
	_ok("rank and win agree", (e["rank"] == 1) == e["won"] or not e["won"])
	var blob := JSON.stringify(e)
	_ok("anonymous: no player names, no seed, month-level date only", not ("Secret Name" in blob) and not ("Vito" in blob) and not ("seed" in blob) and str(e["date"]).length() == 7)
	_ok("record writes the device-local file", Playlog.record(s, "P1", 600, false) and Playlog.load_log().size() == 1)
	for i in range(Playlog.MAX_ENTRIES + 5):
		Playlog.record(s, "P1", 600, false)
	_ok("capped at %d entries" % Playlog.MAX_ENTRIES, Playlog.load_log().size() == Playlog.MAX_ENTRIES)
	var bytes := FileAccess.get_file_as_string(Playlog.path()).length()
	_ok("small on disk (< 400 KB at the cap)", bytes < 400000, "%d bytes" % bytes)
	_ok("tutorial / no human: nothing recorded", not Playlog.record(s, "", 1, false))
	_ok("clear() deletes it", Playlog.clear() and Playlog.load_log().is_empty())
	print("PLAYLOG TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

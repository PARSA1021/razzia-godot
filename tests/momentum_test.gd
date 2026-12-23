extends SceneTree
## v44 momentum (기세), the relics tied to it, the idle-income limit, the true links, and that older games keep their rules.
##   godot --headless --path . --script res://tests/momentum_test.gd
const Eng = preload("res://engine/engine.gd")
const Ctl = preload("res://controller/match_controller.gd")
const RM = preload("res://engine/relic_manager.gd")
const T = preload("res://ui/tokens.gd")
const SaveStore = preload("res://ui/save_store.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, str(x) if not c else ""])


func _game(relics: Array = [], on := true, seed_v := 7, n := 4) -> Dictionary:
	var s := Eng.create_game({"playerCount": n, "seed": seed_v, "relics": [], "humanPlayerId": "P1", "momentum": on, "houseRules": true, "noHeadlines": true, "noBoss": true})
	for r in relics:
		RM.add_relic(s, "P1", r)
	s["roundStartMoney"] = Eng.money_map(s)
	return s


func _money(s: Dictionary, pid := "P1") -> int:
	return int(Eng.get_player(s, pid)["money"])


func _set_money(s: Dictionary, pid: String, m: int) -> void:
	s["totalMoney"] = int(s["totalMoney"]) + m - _money(s, pid)
	Eng.get_player(s, pid)["money"] = m


## one round that ended this way for P1; returns the level after it
func _round(s: Dictionary, kind: String) -> int:
	s["roundStartMoney"] = Eng.money_map(s)
	if kind != "":
		RM.momentum_note(s, "P1", kind)
	RM.handle_round_cleanup(s)
	return RM.momentum_level(s, "P1")


func _rounds(s: Dictionary, kinds: Array) -> Array:
	return kinds.map(func(k): return _round(s, k))


func _bar(s: Dictionary, money: int) -> Dictionary:
	var b: Dictionary = Eng.active_bars(s)[0]
	s["totalMoney"] = int(s["totalMoney"]) + money - int(b["money"])
	b["money"] = money
	return b


func _last(s: Dictionary, type: String) -> Dictionary:
	for i in range(s["events"].size() - 1, -1, -1):
		if str(s["events"][i]["type"]) == type:
			return s["events"][i]
	return {}


func _initialize() -> void:
	print("== steps")
	_ok("a different success each round: 1 2 3 4 5, never above 5", _rounds(_game(), ["SOLO", "DEAL", "RAID", "DUEL", "SOLO", "DEAL"]) == [1, 2, 3, 4, 5, 5])
	_ok("the same success again and again stays at 1", _rounds(_game(), ["SOLO", "SOLO", "SOLO", "SOLO"]) == [1, 1, 1, 1])
	for f in ["BUST", "EMPTY", "LOST"]:
		_ok("%s takes 2, never below 0" % f, _rounds(_game(), ["SOLO", "DEAL", "RAID", f, f]) == [1, 2, 3, 1, 0])
	_ok("a round where nothing happened to me changes nothing", _rounds(_game(), ["SOLO", "DEAL", "", ""]) == [1, 2, 2, 2])
	var s := _game()
	RM.momentum_note(s, "P1", "RAID")
	RM.handle_duel_outcome(s, "P2", "P1", "COLIBRI", 3, 40000)
	_ok("the last word counts: a raid that then loses its duel is a failure", _round(s, "") == 0 and str(_last(s, "MOMENTUM_CHANGED").get("kind", "")) in ["LOST", "DUEL"])
	s = _game()
	RM.handle_deal_outcome(s, ["P1", "P2"], "COLIBRI", {"P1": 0, "P2": 40000})
	_ok("exploit closed: signing for a $0 share is not a success", _round(s, "") == 0 and RM.momentum_level(s, "P2") == 1)

	print("== cashing in")
	s = _game()
	_rounds(s, ["SOLO", "DEAL", "RAID"])
	_ok("the ladder pays 0 0 4 10 18 30", range(6).map(func(l): return RM.momentum_pay(s, "P1", l)) == [0, 0, 4000, 10000, 18000, 30000])
	s["phase"] = "PROPOSAL"
	_ok("not in the middle of a round", not RM.bank_momentum(s, "P1")["ok"])
	s["phase"] = "CARD_SELECTION"
	s["roundStartMoney"] = Eng.money_map(s)
	var m0 := _money(s)
	var res := RM.bank_momentum(s, "P1")
	_ok("level 3 pays $10,000 and starts again at 0", res["ok"] and _money(s) - m0 == 10000 and RM.momentum_level(s, "P1") == 0)
	_ok("it cannot be cashed twice", not RM.bank_momentum(s, "P1")["ok"])
	_ok("it is not this round's take (no comeback, no streak, no gain on the round sheet)", int(s["roundStartMoney"]["P1"]) == _money(s))
	_ok("money is accounted for", Eng.check_invariants(s).is_empty(), Eng.check_invariants(s))
	_ok("after cashing in any success counts again, also the same kind", _round(s, "RAID") == 1)
	s = _game()
	_rounds(s, ["SOLO"])
	_ok("level 1 cannot be cashed", not RM.bank_momentum(s, "P1")["ok"])
	s = _game()
	_rounds(s, ["SOLO", "DEAL"])
	s["finalRound"] = true
	m0 = _money(s)
	_round(s, "RAID")
	_ok("the last round settles by itself, once", _money(s) - m0 == 10000 and RM.momentum_level(s, "P1") == 0 and _last(s, "MOMENTUM_BANKED").get("final", false))
	s = _game(["golden_scale", "swiss_account", "syndicate_crest"])
	_set_money(s, "P2", 300000)
	_rounds(s, ["SOLO", "DEAL"])
	m0 = _money(s)
	RM.bank_momentum(s, "P1")
	_ok("no relic feeds on the payout", _money(s) - m0 == 4000)

	print("== the five relics, before and after")
	s = _game(["hot_hand"])
	_ok("Hot Hand: the same kind climbs too", _rounds(s, ["SOLO", "SOLO", "SOLO"]) == [1, 2, 3])
	_ok("Hot Hand: cashing in pays half as much again, and no streak cash any more", RM.momentum_pay(s, "P1") == 15000 and _last(s, "RELIC_TRIGGERED").is_empty())
	s = _game(["dirty_cop"])
	var b := _bar(s, 60000)
	RM.handle_failed_raid(s, b, ["P1"])
	_ok("Dirty Cop: an empty raid pays 25% and is a success", _money(s) == 15000 and _round(s, "") == 1)
	s = _game()
	RM.handle_failed_raid(s, _bar(s, 60000), ["P1"])
	_ok("without it an empty raid is a failure", _round(s, "") == 0 and str(_last(s, "MOMENTUM_CHANGED")["why"]) == "FAIL")
	s = _game(["bootleg_truck"])
	_rounds(s, ["SOLO", "DEAL"])
	b = _bar(s, 60000)
	RM.handle_raid_success(s, b, ["P2"], ["P1"])
	_ok("Bootleg Truck: busted, away with 25% of the pot, momentum holds", _money(s) == 15000 and int(b["money"]) == 45000 and _round(s, "") == 2 and Eng.check_invariants(s).is_empty())
	s = _game(["bootleg_truck"])
	b = _bar(s, 200000)
	RM.handle_raid_success(s, b, ["P2"], ["P1"])
	_ok("Bootleg Truck: never more than $15,000", _money(s) == 15000)
	s = _game(["bootleg_truck"])
	m0 = _money(s)
	_round(s, "")
	_ok("Bootleg Truck: no consolation cash any more", _money(s) == m0)
	s = _game(["black_ledger", "blood_pact"])
	for i in 4:
		RM.handle_deal_outcome(s, ["P1", "P2"], "COLIBRI", {"P1": 20000, "P2": 20000})
	_ok("Ledger + Pact: deals stack the pact, up to 3", RM.get_blood_pact_stacks(s, "P1") == 3 and _money(s) == 40000)
	RM.handle_duel_outcome(s, "P2", "P1", "COLIBRI", 3, 40000)
	_ok("Ledger + Pact: one lost duel ends it", RM.get_blood_pact_stacks(s, "P1") == 0)
	s = _game(["blood_pact"])
	RM.handle_duel_outcome(s, "P1", "P2", "COLIBRI", 3, 40000)
	RM.handle_duel_outcome(s, "P2", "P1", "COLIBRI", 3, 40000)
	_ok("Pact alone: unchanged (a lost duel keeps it, a deal wipes it)", RM.get_blood_pact_stacks(s, "P1") == 1)
	RM.handle_deal_outcome(s, ["P1", "P2"], "COLIBRI", {"P1": 20000, "P2": 20000})
	_ok("   ... wiped", RM.get_blood_pact_stacks(s, "P1") == 0)

	print("== idle income limit ($5,000 a round for interest + dividend + catch-up)")
	s = _game(["swiss_account", "syndicate_crest", "golden_scale"])
	_set_money(s, "P1", 200000)
	_set_money(s, "P2", 400000)
	s["round"] = 3
	m0 = _money(s)
	RM.handle_round_start(s)
	s["roundStartMoney"] = Eng.money_map(s)
	RM.handle_round_cleanup(s)
	_ok("all three together stop at $5,000", _money(s) - m0 == 5000, _money(s) - m0)
	RM.handle_round_start(s)
	_ok("the next round pays again", _money(s) - m0 > 5000)
	s = _game(["swiss_account"])
	_set_money(s, "P1", 200000)
	RM.handle_round_cleanup(s)
	_ok("Swiss alone still pays its $4,000", _money(s) == 204000)

	print("== links: every pair the market calls linked really does something together")
	_links()

	print("== older games keep their rules and their words")
	_legacy()

	print("== whole games")
	for n in [3, 4, 5, 6, 8]:
		var bad: Array = []
		var banked := 0
		for sd in 6:
			var g := Eng.create_game({"playerCount": n, "seed": 900 + sd, "humanPlayerId": null, "relics": [], "momentum": true, "houseRules": sd % 2 == 0, "aiDifficulty": ["EASY", "NORMAL", "HARD"][sd % 3], "ascension": sd * 2})
			var c = Ctl.new(g)
			c.run()
			bad += Eng.check_invariants(g)
			if str(g["phase"]) != "GAME_OVER":
				bad.append("not finished")
			for e in g["events"]:
				if str(e["type"]) == "MOMENTUM_BANKED":
					banked += 1
			if range(n).any(func(i): return RM.momentum_pay(g, "P%d" % (i + 1)) > 0):
				bad.append("money left on the table")
		_ok("%d players: finish, conserve money, leave nothing uncashed (%d cash-ins)" % [n, banked], bad.is_empty() and banked > 0, bad)
	var one := Eng.create_game({"playerCount": 5, "seed": 4, "humanPlayerId": null, "relics": [], "momentum": true})
	var two := Eng.create_game({"playerCount": 5, "seed": 4, "humanPlayerId": null, "relics": [], "momentum": true})
	Ctl.new(one).run()
	Ctl.new(two).run()
	_ok("the same seed plays the same night", JSON.stringify(one) == JSON.stringify(two))

	print("MOMENTUM TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	for f in fails:
		print("  - " + f)
	quit(0 if fails.is_empty() else 1)


func _links() -> void:
	var played := {}
	var duel := func(rel: Array, pot: int, called_on_me: bool) -> float:
		var s := _game(rel)
		return RM.duel_win_probability(s["relics"], "P1", 3, "P2", 3, not called_on_me, {"prize": pot, "bloodPactStacks": {"P1": 1 if rel.has("blood_pact") else 0}})
	# more wins feed Double Down's jackpot
	for d in [["high_roller", 70000, false], ["blood_pact", 40000, false]]:
		var with: float = duel.call([d[0], "double_down"], d[1], d[2])
		var alone: float = duel.call(["double_down"], d[1], d[2])
		played["%s+double_down" % d[0]] = with > alone + 0.05
	# scale: another relic's cash is what it multiplies
	for r in ["protection_racket", "black_ledger", "corrupt_chief", "double_down", "vendetta_contract"]:
		var pay: Array = []
		for rel in [[r], [r, "golden_scale"]]:
			var s := _game(rel)
			_set_money(s, "P2", 200000)
			var m0 := _money(s)
			match r:
				"protection_racket": RM.handle_solo_bar_bonus(s, "P1", "COLIBRI", 60000)
				"black_ledger": RM.handle_deal_outcome(s, ["P1", "P3"], "COLIBRI", {"P1": 1, "P3": 1})
				"corrupt_chief": RM.handle_raid_success(s, _bar(s, 60000), ["P1"], ["P3"])
				"double_down": RM.handle_duel_outcome(s, "P1", "P3", "COLIBRI", 3, 40000)
				"vendetta_contract": RM.handle_duel_outcome(s, "P1", "P2", "COLIBRI", 3, 40000)
			pay.append(_money(s) - m0)
		played["golden_scale+%s" % r] = int(pay[1]) > int(pay[0]) and int(pay[0]) > 0
	# one raid on the leader sets both off
	var s2 := _game(["corrupt_chief", "vendetta_contract"])
	_set_money(s2, "P2", 200000)
	RM.handle_raid_success(s2, _bar(s2, 60000), ["P1"], ["P2"])
	var ids: Array = s2["events"].filter(func(e): return e["type"] == "RELIC_TRIGGERED").map(func(e): return e["relicId"])
	played["corrupt_chief+vendetta_contract"] = ids.has("corrupt_chief") and ids.has("vendetta_contract")
	# momentum pairs
	var climb := func(rel: Array) -> int:
		var s := _game(rel)
		for i in 3:
			RM.handle_failed_raid(s, _bar(s, 60000), ["P1"])
			_round(s, "")
		return RM.momentum_level(s, "P1")
	played["hot_hand+dirty_cop"] = climb.call(["hot_hand", "dirty_cop"]) == 3 and climb.call(["hot_hand"]) == 0 and climb.call(["dirty_cop"]) == 1
	var kept := func(rel: Array) -> int:
		var s := _game(rel)
		_rounds(s, ["SOLO", "DEAL", "RAID", "BUST"])
		return RM.momentum_pay(s, "P1")
	played["hot_hand+bootleg_truck"] = kept.call(["hot_hand", "bootleg_truck"]) == 15000 and kept.call(["hot_hand"]) == 0 and kept.call(["bootleg_truck"]) == 10000
	var stacks := func(rel: Array) -> int:
		var s := _game(rel)
		RM.handle_deal_outcome(s, ["P1", "P2"], "COLIBRI", {"P1": 1, "P2": 1})
		return RM.get_blood_pact_stacks(s, "P1")
	played["black_ledger+blood_pact"] = stacks.call(["black_ledger", "blood_pact"]) == 1 and stacks.call(["blood_pact"]) == 0
	# the informant's word is about the venue the partner needs
	var inf := _game(["informant"])
	var c = Ctl.new(inf)
	var ask = c.run()
	if ask != null and str(ask["type"]) == "PLACE_EXTRA_MONEY":
		c.submit(_simple(ask, inf))
	var intel: Dictionary = RM.get_informant_intel(inf, "P1")
	for r in ["protection_racket", "corrupt_chief"]:
		played["informant+%s" % r] = str(intel.get("barId", "")) != ""
	for k in RM.RELIC_LINKS:
		_ok(k, bool(played.get(k, false)))
	var on := _game(["lucky_coin"])
	_ok("one raid sets off only one of them, rivals fold to the other: no badge", RM.link_between(on, "corrupt_chief", "dirty_cop").is_empty() and RM.link_between(on, "poker_face", "double_down").is_empty())
	_ok("same type or 'both add duel score' is no link", RM.synergy_partners_owned(on, "P1", "loaded_dice").is_empty() and RM.synergy_partners_owned(on, "P1", "high_roller").is_empty())
	var off := _game(["blood_pact"], false)
	_ok("a link that needs momentum is not shown in an older game", RM.synergy_partners_owned(off, "P1", "black_ledger").is_empty()
		and RM.synergy_partners_owned(_game(["blood_pact"]), "P1", "black_ledger") == ["blood_pact"])


func _legacy() -> void:
	var s := _game(["hot_hand", "bootleg_truck", "swiss_account"], false)
	RM.use_rule_text(s)
	_ok("an older state: no momentum, old words", not RM.momentum_on(s) and "$8,000" in str(RM.get_definition("hot_hand")["desc"]) and "$5,000" in str(RM.get_definition("bootleg_truck")["desc"]))
	_set_money(s, "P1", 0)
	s["roundStartMoney"] = Eng.money_map(s)
	RM.handle_round_cleanup(s)
	_ok("   ... an empty round still pays the truck $5,000", _money(s) in range(5000, 5500), _money(s))
	# defect 2: the squad's $5,000 fee is not a take
	s["roundStartMoney"] = Eng.money_map(s)
	var m0 := _money(s)
	_set_money(s, "P1", m0 + 5000)
	s["raidFees"] = {"P1": 5000}
	RM.handle_round_cleanup(s)
	_ok("   ... also after an empty raid that only paid the fee", _money(s) - m0 >= 10000, _money(s) - m0)
	RM.use_rule_text({})
	_ok("the collection shows today's words", "기세" in str(RM.get_definition("hot_hand")["desc"]))
	# defect 1: a loss reaches the board
	s = _game(["double_down"])
	_set_money(s, "P1", 30000)
	RM.handle_duel_outcome(s, "P2", "P1", "COLIBRI", 3, 40000)
	_ok("Double Down's loss is written in the event", int(_last(s, "RELIC_TRIGGERED").get("amount", 0)) == -10000)
	# a real v43 save (tests/fixtures/save_v43_relic.json, written by the v43 build in round 6)
	var r := SaveStore.parse_save(FileAccess.get_file_as_string("res://tests/fixtures/save_v43_relic.json"))
	_ok("a save written by v43 loads", bool(r["ok"]), r.get("error", ""))
	if r["ok"]:
		var st: Dictionary = r["state"]
		var rnd := int(st["round"])
		var c = Ctl.new(st)
		c.ai_rng["rngState"] = r["aiRngState"]
		var pending = c.run()
		var guard := 0
		while pending != null and guard < 200:
			guard += 1
			pending = c.submit(_simple(pending, st))["pending"]
		_ok("   ... and plays to the end by its own rules (from round %d)" % rnd, str(st["phase"]) == "GAME_OVER" and not RM.momentum_on(st) and Eng.check_invariants(st).is_empty()
			and not st["events"].any(func(e): return str(e["type"]).begins_with("MOMENTUM")), [st["phase"], c.error])
	# and today's save carries the momentum through
	s = _game(["hot_hand"])
	_rounds(s, ["SOLO", "DEAL", "RAID"])
	var back := Eng.load_game(Eng.serialize_game(s))
	_ok("a save keeps the level and the last kind", back["ok"] and RM.momentum_level(back["state"], "P1") == 3 and RM.momentum_last(back["state"], "P1") == "RAID" and RM.momentum_pay(back["state"], "P1") == 15000)


func _simple(p: Dictionary, st: Dictionary) -> Dictionary:
	var me := "P1"
	match str(p["type"]):
		"SELECT_CARD":
			return {"type": "SELECT_CARD", "playerId": me, "cardId": Eng.get_player(st, me)["hand"][0]}
		"PLACE_EXTRA_MONEY":
			return {"type": "PLACE_EXTRA_MONEY", "playerId": me, "barId": Eng.active_bars(st)[0]["id"]}
		"MAKE_PROPOSAL":
			var neg: Dictionary = st["activeNegotiation"]
			var a := {}
			for id in neg["claimantIds"]:
				a[id] = 0
			a[me] = int(neg["prize"])
			return {"type": "MAKE_PROPOSAL", "playerId": me, "allocations": a}
	return {"type": "RESPOND", "playerId": me, "response": "ACCEPT"}

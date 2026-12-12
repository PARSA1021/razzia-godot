extends SceneTree
## v12 relic overhaul: every reworked rule, the house duel cap, rarity weights, save migration, money conservation.
##   godot --headless --path . --script res://tests/relic_v12_test.gd
const Eng = preload("res://engine/engine.gd")
const RM = preload("res://engine/relic_manager.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _game(relics: Array, n: int = 4, seed_v: int = 7) -> Dictionary:
	var s := Eng.create_game({"playerCount": n, "seed": seed_v, "relics": [], "humanPlayerId": "P1"})
	for r in relics:
		RM.add_relic(s, "P1", r)
	return s


func _set_money(s: Dictionary, pid: String, m: int) -> void:
	var p := Eng.get_player(s, pid)
	s["totalMoney"] = int(s["totalMoney"]) + m - int(p["money"])
	p["money"] = m


func _inv(s: Dictionary) -> bool:
	return Eng.check_invariants(s).is_empty()


func _initialize() -> void:
	# ---- catalogue: 18 relics, 4 rarities with a role each, every text present in both languages
	_ok("18 relics, Phantom Badge retired, Hot Hand + Poker Face added", RM.RELICS.size() == 18 and not RM.RELICS.has("phantom_badge")
		and RM.RELICS.has("hot_hand") and RM.RELICS.has("poker_face"))
	var by_rar := {}
	for id in RM.RELICS:
		var r: String = RM.RELICS[id]["rarity"]
		by_rar[r] = int(by_rar.get(r, 0)) + 1
	_ok("rarity spread 5 Common / 6 Uncommon / 5 Rare / 2 Legendary", by_rar == {"COMMON": 5, "UNCOMMON": 6, "RARE": 5, "LEGENDARY": 2}, str(by_rar))
	var bad_text: Array = []
	for id in RM.RELICS:
		var d: Dictionary = RM.RELICS[id]
		if str(d["desc"]).length() > 70 or str(d["desc_en"]) == "" or "니다" in str(d["desc"]):
			bad_text.append(id)
	_ok("descriptions short (<= 70 chars), 해요체/명사형, English present", bad_text.is_empty(), str(bad_text))
	_ok("every relic has its own icon", RM.RELICS.keys().all(func(id): return ResourceLoader.exists(str(preload("res://ui/tokens.gd").RELIC_ICONS.get(id, "")))))
	_ok("synergy table and AI shopping lists name only real relics", RM.RELIC_SYNERGIES.keys().all(func(k): return RM.RELICS.has(k))
		and RM.AI_RELIC_ARCHETYPES.values().all(func(l): return l.all(func(k): return RM.RELICS.has(k))) and RM.RELIC_POWER.size() == 18)

	# ---- house duel cap: relic bonuses add to at most +3; the die always matters
	var s := _game(["lucky_coin", "blood_pact", "high_roller", "poker_face"])
	s["bloodPactStacks"] = {"P1": 3}
	_ok("cap: coin 1 + pact 3 + roller 2 + poker 2 = 8 -> +3", RM.apply_duel_score_bonus(s, "P1", 60000, true) == 3)
	_ok("High Roller -1 under $30,000 comes after the cap", RM.apply_duel_score_bonus(s, "P1", 20000, true) == 2)
	var p_engine := RM.relic_duel_parts(["lucky_coin", "poker_face"], 0, 40000, true)
	_ok("Poker Face only when the other side called the duel", int(p_engine["total"]) == 3
		and int(RM.relic_duel_parts(["lucky_coin", "poker_face"], 0, 40000, false)["total"]) == 1)
	var odds_def := RM.duel_win_probability({"P1": ["poker_face"]}, "P1", 3, "P2", 3, false)
	var odds_call := RM.duel_win_probability({"P1": ["poker_face"]}, "P1", 3, "P2", 3, true)
	var base_call := RM.duel_win_probability({}, "P1", 3, "P2", 3, true)
	_ok("odds use the same rule (Poker Face helps the defender, not the caller)", odds_def > 0.7 and is_equal_approx(odds_call, base_call))

	# ---- Double Down: both sides of the bet, money conserved
	s = _game(["double_down"])
	_set_money(s, "P1", 30000)
	RM.handle_duel_outcome(s, "P2", "P1", "COLIBRI", 4, 40000)
	_ok("Double Down: losing a duel costs $10,000", int(Eng.get_player(s, "P1")["money"]) == 20000 and _inv(s))
	var before := int(Eng.get_player(s, "P1")["money"])
	RM.handle_duel_outcome(s, "P1", "P2", "COLIBRI", 4, 40000)
	_ok("Double Down: winning pays 50% of the pot", int(Eng.get_player(s, "P1")["money"]) - before >= 20000 and _inv(s))

	# ---- Swiss Account: hold vs spend
	s = _game(["swiss_account"])
	_set_money(s, "P1", 60000)
	s["roundStartMoney"] = {}
	RM.handle_round_cleanup(s)
	_ok("Swiss: 5% interest capped at $4,000", int(Eng.get_player(s, "P1")["money"]) == 63000)
	_set_money(s, "P1", 80000)
	var buy := RM.buy_relic(s, "P1", "lucky_coin")
	var after_buy := int(Eng.get_player(s, "P1")["money"])
	RM.handle_round_cleanup(s)
	_ok("Swiss: no interest in a round you spent at the Black Market", bool(buy["ok"]) and int(Eng.get_player(s, "P1")["money"]) == after_buy)
	RM.handle_round_cleanup(s)
	_ok("Swiss: interest resumes the next round", int(Eng.get_player(s, "P1")["money"]) > after_buy and _inv(s))

	# ---- Hot Hand: streak of earning rounds, reset on an empty one
	s = _game(["hot_hand"])
	var paid: Array = []
	for earned in [5000, 5000, 5000, 5000, 5000, 0, 5000]:
		s["roundStartMoney"] = {"P1": int(Eng.get_player(s, "P1")["money"])}
		_set_money(s, "P1", int(Eng.get_player(s, "P1")["money"]) + earned)
		var m0 := int(Eng.get_player(s, "P1")["money"])
		RM.handle_round_cleanup(s)
		paid.append(int(Eng.get_player(s, "P1")["money"]) - m0)
	_ok("Hot Hand pays 2k, 4k, 6k, 8k, 8k (cap), 0 after an empty round, then 2k", paid == [2000, 4000, 6000, 8000, 8000, 0, 2000], str(paid))

	# ---- Golden Scale: +30% only when not leading; catch-up cash when far behind
	s = _game(["golden_scale", "protection_racket"])
	_set_money(s, "P1", 10000)
	_set_money(s, "P2", 90000)
	var g0 := int(Eng.get_player(s, "P1")["money"])
	RM.handle_solo_bar_bonus(s, "P1", "COLIBRI", 60000)
	_ok("Golden Scale: behind -> relic cash +30% ($9,000 -> $12,000)", int(Eng.get_player(s, "P1")["money"]) - g0 == 12000)
	_set_money(s, "P1", 200000)
	g0 = int(Eng.get_player(s, "P1")["money"])
	RM.handle_solo_bar_bonus(s, "P1", "COLIBRI", 60000)
	_ok("Golden Scale: leading -> no boost", int(Eng.get_player(s, "P1")["money"]) - g0 == 9000)
	_set_money(s, "P1", 10000)
	s["round"] = 3
	g0 = int(Eng.get_player(s, "P1")["money"])
	RM.handle_round_start(s)
	_ok("Golden Scale: $40,000+ behind at round start pays +$4,000", int(Eng.get_player(s, "P1")["money"]) - g0 >= 4000 and _inv(s))

	# ---- Crest cap, Corrupt Chief formula and +1 pip, Dirty Cop only on own raids
	s = _game(["syndicate_crest", "lucky_coin", "loaded_dice", "bribed_judge", "hot_hand"])
	g0 = int(Eng.get_player(s, "P1")["money"])
	RM.handle_round_start(s)
	_ok("Crest: 5 relics pay the $3,000 cap", int(Eng.get_player(s, "P1")["money"]) - g0 == 3000 + RM.SET_SYNERGY_CASH * int(RM.has_set_bonus(s, "P1", "SYNERGY")))
	s = _game(["corrupt_chief"])
	g0 = int(Eng.get_player(s, "P1")["money"])
	RM.handle_raid_success(s, s["bars"][0], ["P1"], ["P2", "P3"])
	_ok("Corrupt Chief: 2 busted = $10,000 + $5,000 (matches its text)", int(Eng.get_player(s, "P1")["money"]) - g0 == 15000)
	_ok("Corrupt Chief: police cards +1 (max 6)", RM.effective_play_symbol(s, "P1", "RAZZIA", 3) == 4 and RM.effective_play_symbol(s, "P1", "RAZZIA", 6) == 6
		and RM.effective_play_symbol(s, "P1", "ZOCKER", 3) == 3)

	# ---- Bounty Contract: the leader is the target
	s = _game(["vendetta_contract"])
	_set_money(s, "P1", 10000)
	_set_money(s, "P2", 90000)
	_set_money(s, "P3", 40000)
	g0 = int(Eng.get_player(s, "P1")["money"])
	RM.handle_duel_outcome(s, "P1", "P2", "COLIBRI", 4, 20000)
	_ok("Bounty Contract: beating the leader pays $20,000", int(Eng.get_player(s, "P1")["money"]) - g0 == 20000)
	g0 = int(Eng.get_player(s, "P1")["money"])
	RM.handle_duel_outcome(s, "P1", "P3", "COLIBRI", 4, 20000)
	_ok("Bounty Contract: beating someone else pays nothing extra", int(Eng.get_player(s, "P1")["money"]) - g0 == 0 and _inv(s))

	# ---- shelf: Legendary only from round 4, Commons most frequent
	var counts := {}
	var legendary_early := 0
	for seed_v in range(300):
		var sh := _game([], 5, 1000 + seed_v)
		sh["round"] = 2 + (seed_v % 6)
		for id in RM._select_shop_ids(sh, "P1"):
			var rr: String = RM.RELICS[id]["rarity"]
			counts[rr] = int(counts.get(rr, 0)) + 1
			if rr == "LEGENDARY" and int(sh["round"]) < RM.LEGENDARY_FROM_ROUND:
				legendary_early += 1
	_ok("no Legendary on the shelf before round 4", legendary_early == 0)
	_ok("shelf frequency per relic: Common > Uncommon > Rare > Legendary",
		float(counts.get("COMMON", 0)) / 5.0 > float(counts.get("UNCOMMON", 0)) / 6.0 and float(counts.get("UNCOMMON", 0)) / 6.0 > float(counts.get("RARE", 0)) / 5.0
		and float(counts.get("RARE", 0)) / 5.0 > float(counts.get("LEGENDARY", 0)) / 2.0, str(counts))

	# ---- old saves: Phantom Badge becomes Corrupt Chief, or its resale value when Chief is already owned
	s = _game([])
	s["relics"]["P1"] = ["phantom_badge", "lucky_coin"]
	s["relics"]["P2"] = ["phantom_badge", "corrupt_chief"]
	var p2m := int(Eng.get_player(s, "P2")["money"])
	var json := Eng.serialize_game(s)
	var loaded := Eng.load_game(json)
	var st: Dictionary = loaded["state"]
	_ok("save migration: P1 Phantom Badge -> Corrupt Chief", (st["relics"]["P1"] as Array) == ["lucky_coin", "corrupt_chief"], str(st["relics"]["P1"]))
	_ok("save migration: P2 already had the Chief -> refunded $4,000, books still balance",
		(st["relics"]["P2"] as Array) == ["corrupt_chief"] and int(Eng.get_player(st, "P2")["money"]) == p2m + 4000 and _inv(st))
	RM.migrate_retired_relics(st)
	_ok("migration is idempotent", int(Eng.get_player(st, "P2")["money"]) == p2m + 4000)

	print("RELIC V12 TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)

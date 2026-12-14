extends SceneTree
## Automated test suite for Phase 2 & 3 Relic System.
## Run headless: godot --headless --path . --script res://tests/relic_system_test.gd

const Eng = preload("res://engine/engine.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const MatchController = preload("res://controller/match_controller.gd")

var _checks := 0
var _failed := 0


func _init() -> void:
	print("--- Running Relic System Test Suite ---")
	test_relic_definitions_and_common()
	test_starter_choices()
	test_informant_relic()
	test_bribed_judge_relic()
	test_dirty_cop_relic()
	test_lucky_coin_relic()
	test_loaded_dice_relic()
	test_protection_racket_relic()
	test_swiss_account_relic()
	test_syndicate_crest_relic()
	test_save_load_persistence()
	test_classic_mode_isolation()
	test_duel_win_probability_and_stats()
	test_new_relics_sell_liquidation_headlines_and_vendettas()

	print("\nRELIC TEST SUMMARY: %d checks, %d failed" % [_checks, _failed])
	if _failed > 0:
		print("RESULT: FAILED")
		quit(1)
	else:
		print("RESULT: PASS")
		quit(0)


func assert_eq(actual, expected, msg: String) -> void:
	_checks += 1
	if actual != expected:
		_failed += 1
		print("FAIL: %s (expected %s, got %s)" % [msg, str(expected), str(actual)])


func assert_true(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failed += 1
		print("FAIL: %s" % msg)


func test_relic_definitions_and_common() -> void:
	print("\n[Group 1: Relic Definitions & Common Management]")
	var all_ids: Array = RelicManager.all_relic_ids()
	assert_eq(all_ids.size(), 18, "Exactly 18 relics defined in catalog (v12)")
	var seen := {}
	for id in all_ids:
		assert_true(not seen.has(id), "Relic ID '%s' is not duplicated" % id)
		seen[id] = true
		var def: Dictionary = RelicManager.get_definition(id)
		assert_true(def.has("rarity"), "Relic '%s' has rarity defined" % id)
		assert_true(def.has("price"), "Relic '%s' has price defined" % id)
		assert_true(int(def["price"]) > 0, "Relic '%s' price is positive" % id)

	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 42})
	var invalid_res: bool = RelicManager.add_relic(s, "P1", "nonexistent_super_gun")
	assert_eq(invalid_res, false, "Adding invalid relic ID returns false")
	assert_eq(RelicManager.has_relic(s, "P1", "nonexistent_super_gun"), false, "Invalid relic not present")

	var r1: bool = RelicManager.add_relic(s, "P1", "informant")
	assert_eq(r1, true, "First addition of valid relic returns true")
	var r2: bool = RelicManager.add_relic(s, "P1", "informant")
	assert_eq(r2, false, "Duplicate addition of same relic returns false")
	assert_eq(RelicManager.get_player_relics(s, "P1").size(), 1, "Player holds exactly 1 copy")

	RelicManager.add_relic(s, "P2", "bribed_judge")
	assert_true(RelicManager.has_relic(s, "P1", "informant"), "P1 has informant")
	assert_true(not RelicManager.has_relic(s, "P1", "bribed_judge"), "P1 does not have bribed judge")
	assert_true(RelicManager.has_relic(s, "P2", "bribed_judge"), "P2 has bribed judge")


func test_starter_choices() -> void:
	print("\n[Group 2: Starter Relic Draft]")
	var starters: Array = RelicManager.get_starter_choices()
	assert_eq(starters.size(), 3, "Starter draft provides exactly 3 choices")
	var s_ids := []
	for st in starters:
		s_ids.append(st["id"])
	assert_true(s_ids.has("lucky_coin"), "Starter includes lucky_coin (Duel)")
	assert_true(s_ids.has("protection_racket"), "Starter includes protection_racket (Economy)")
	assert_true(s_ids.has("informant"), "Starter includes informant (Intel)")


func test_informant_relic() -> void:
	print("\n[Group 3: Relic 01 — The Informant]")
	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 777, "relics": ["informant"], "humanPlayerId": "P1", "firstCroupierId": "P2"})
	var ctl = MatchController.new(s)
	var p = ctl.run()
	assert_true(p != null, "Controller paused for human input")
	assert_eq(p["type"], "SELECT_CARD", "Human input is SELECT_CARD")

	var intel: Dictionary = RelicManager.get_informant_intel(s, "P1")
	assert_true(not intel.is_empty(), "Informant intel available when human chooses card")
	assert_eq(intel.get("relicId"), "informant", "Intel relicId is informant")
	assert_true(intel.has("targetId"), "Intel includes targetId")
	assert_true(intel.has("barId"), "Intel includes barId")

	var target_pid: String = intel["targetId"]
	var target_p = Eng.get_player(s, target_pid)
	assert_true(not target_p["isHuman"], "Target is an AI player")
	var card = s["cards"][target_p["selectedCardId"]]
	assert_eq(card["barId"], intel["barId"], "Intel accurately reported the target bar")

	var p2_intel: Dictionary = RelicManager.get_informant_intel(s, "P2")
	assert_true(p2_intel.is_empty(), "P2 without Informant receives empty intel")


func test_bribed_judge_relic() -> void:
	print("\n[Group 4: Relic 02 — Bribed Judge]")
	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 101, "relics": ["bribed_judge"], "humanPlayerId": "P1"})
	# P2 challenges P1. Standard tie rule: P2 wins. Bribed Judge rule: P1 wins.
	var winner1: String = RelicManager.resolve_duel_tie(s, "P1", "P2", "P2")
	assert_eq(winner1, "P1", "Defender P1 with Bribed Judge wins tie against challenger P2")

	# P1 challenges P2. Challenger P1 wins naturally and judge overrule is not needed.
	var winner2: String = RelicManager.resolve_duel_tie(s, "P1", "P2", "P1")
	assert_eq(winner2, "P1", "Challenger P1 wins tie")

	# Both players have Bribed Judge: falls back to challenger rule
	RelicManager.add_relic(s, "P2", "bribed_judge")
	var winner3: String = RelicManager.resolve_duel_tie(s, "P1", "P2", "P2")
	assert_eq(winner3, "P2", "Both bribed: falls back to challenger P2")


func test_dirty_cop_relic() -> void:
	print("\n[Group 5: Relic 03 — Dirty Cop]")
	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 202, "relics": ["dirty_cop"], "humanPlayerId": "P1"})
	var bar: Dictionary = s["bars"][0]
	var p1 = Eng.get_player(s, "P1")
	p1["money"] = 0
	var old_money: int = int(bar["money"])
	bar["money"] = 100000
	s["totalMoney"] += (100000 - old_money)

	var awarded = RelicManager.handle_failed_raid(s, bar, ["P1"])
	assert_eq(awarded.size(), 1, "Extortion event generated on failed raid")
	var cut := RelicManager.dirty_cop_cut(100000)
	assert_eq(cut, 20000, "v12: 25% of $100,000 is capped at $20,000")
	assert_eq(p1["money"], cut, "P1 received the Dirty Cop cut on its own failed raid")
	assert_eq(bar["money"], 100000 - cut, "Bar safe reduced by exactly the cut")

	var inv_errs = Eng.check_invariants(s)
	assert_eq(inv_errs.size(), 0, "INV-002 strictly preserved after Dirty Cop bribe")


func test_lucky_coin_relic() -> void:
	print("\n[Group 6: Relic 04 — Lucky Coin]")
	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 303, "relics": ["lucky_coin"], "humanPlayerId": "P1"})
	var boost_p1: int = RelicManager.apply_duel_score_bonus(s, "P1")
	assert_eq(boost_p1, 1, "Lucky Coin grants +1 score boost")

	var boost_p2: int = RelicManager.apply_duel_score_bonus(s, "P2")
	assert_eq(boost_p2, 0, "P2 without Lucky Coin receives 0 boost")


func test_loaded_dice_relic() -> void:
	print("\n[Group 7: Relic 05 — Loaded Dice]")
	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 404, "relics": ["loaded_dice"], "humanPlayerId": "P1"})
	assert_eq(RelicManager.apply_duel_die_bonus(s, "P1", 1), RelicManager.LOADED_DICE_FLOOR, "Roll of 1 upgraded to the Loaded Dice floor")
	assert_eq(RelicManager.apply_duel_die_bonus(s, "P1", 2), RelicManager.LOADED_DICE_FLOOR, "Roll of 2 upgraded to the Loaded Dice floor")
	assert_eq(RelicManager.apply_duel_die_bonus(s, "P1", 4), 4, "Roll of 4 unchanged")
	assert_eq(RelicManager.apply_duel_die_bonus(s, "P1", 6), 6, "Roll of 6 unchanged")

	assert_eq(RelicManager.apply_duel_die_bonus(s, "P2", 1), 1, "P2 roll of 1 not upgraded")


func test_protection_racket_relic() -> void:
	print("\n[Group 8: Relic 06 — Protection Racket]")
	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 505, "relics": ["protection_racket"], "humanPlayerId": "P1"})
	var p1 = Eng.get_player(s, "P1")
	s["totalMoney"] += 10000
	p1["money"] = 10000
	var bonus: int = RelicManager.handle_solo_bar_bonus(s, "P1", "COLIBRI", 40000)
	assert_eq(bonus, 6000, "v12: Protection racket awards 15% of a $40,000 solo venue")
	assert_eq(p1["money"], 16000, "P1 money updated to $16,000")
	assert_eq(RelicManager.protection_cut(5000), RelicManager.PROTECTION_MIN, "small venue: floor")
	assert_eq(RelicManager.protection_cut(500000), RelicManager.PROTECTION_MAX, "huge venue: cap")

	var inv_errs = Eng.check_invariants(s)
	assert_eq(inv_errs.size(), 0, "INV-002 strictly preserved across solo bonus")

	var p2_bonus: int = RelicManager.handle_solo_bar_bonus(s, "P2", "COLIBRI")
	assert_eq(p2_bonus, 0, "P2 without relic receives 0 bonus")


func test_swiss_account_relic() -> void:
	print("\n[Group 9: Relic 07 — Swiss Account]")
	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 606, "relics": ["swiss_account"], "humanPlayerId": "P1"})
	var p1 = Eng.get_player(s, "P1")
	s["totalMoney"] += 50000
	p1["money"] = 50000
	var evs = RelicManager.handle_round_cleanup(s)
	assert_eq(evs.size(), 1, "Interest event generated")
	assert_eq(p1["money"], 50000 + mini(RelicManager.SWISS_CAP, int(50000 * RelicManager.SWISS_RATE)), "interest awarded on $50,000")

	# Check cap at $12,000
	s["totalMoney"] += (200000 - int(p1["money"]))
	p1["money"] = 200000 # 10% would be $20k, capped at $12k
	RelicManager.handle_round_cleanup(s)
	assert_eq(p1["money"], 200000 + RelicManager.SWISS_CAP, "Interest capped at SWISS_CAP")

	var inv_errs = Eng.check_invariants(s)
	assert_eq(inv_errs.size(), 0, "INV-002 strictly preserved across interest")


func test_syndicate_crest_relic() -> void:
	print("\n[Group 10: Relic 08 — Syndicate Crest]")
	var s: Dictionary = Eng.create_game({
		"playerCount": 3, "seed": 707,
		"relics": [],
		"humanPlayerId": "P1"
	})
	RelicManager.init_game_relics(s, ["syndicate_crest", "lucky_coin", "loaded_dice"], "P1")
	var p1 = Eng.get_player(s, "P1")
	var initial_p1_money: int = int(p1["money"])
	# 3 relics owned -> 3 * $3,000 = $9,000 dividend
	var evs = RelicManager.handle_round_start(s)
	assert_eq(evs.size(), 1, "Dividend event generated")
	assert_eq(p1["money"], initial_p1_money + 3 * RelicManager.CREST_PER_RELIC, "Received CREST_PER_RELIC x3 dividend for 3 owned relics")

	var inv_errs = Eng.check_invariants(s)
	assert_eq(inv_errs.size(), 0, "INV-002 strictly preserved across dividend")


func test_save_load_persistence() -> void:
	print("\n[Group 11: Save/Load Persistence]")
	var s: Dictionary = Eng.create_game({
		"playerCount": 3, "seed": 808,
		"relics": ["informant", "bribed_judge", "lucky_coin", "loaded_dice"],
		"humanPlayerId": "P1",
	})
	var json_str: String = Eng.serialize_game(s)
	assert_true(json_str.length() > 0, "Serialization produces valid JSON string")

	var loaded = Eng.load_game(json_str)
	assert_true(loaded["ok"], "load_game succeeds")
	var restored_state: Dictionary = loaded["state"]

	assert_true(RelicManager.has_relic(restored_state, "P1", "informant"), "P1 has informant")
	assert_true(RelicManager.has_relic(restored_state, "P1", "bribed_judge"), "P1 has bribed_judge")
	assert_true(RelicManager.has_relic(restored_state, "P1", "lucky_coin"), "P1 has lucky_coin")
	assert_true(RelicManager.has_relic(restored_state, "P1", "loaded_dice"), "P1 has loaded_dice")
	assert_true(not RelicManager.has_relic(restored_state, "P1", "dirty_cop"), "P1 does not have dirty_cop")


func test_classic_mode_isolation() -> void:
	print("\n[Group 12: Classic Mode 100% Isolation]")
	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 999})
	assert_true(not s.has("relics"), "Classic mode state does not have relics dictionary")
	assert_eq(RelicManager.has_relic(s, "P1", "lucky_coin"), false, "No lucky_coin in classic mode")
	assert_eq(RelicManager.has_relic(s, "P1", "loaded_dice"), false, "No loaded_dice in classic mode")
	assert_eq(RelicManager.has_relic(s, "P1", "protection_racket"), false, "No protection_racket in classic mode")

	var roll = RelicManager.apply_duel_die_bonus(s, "P1", 1)
	assert_eq(roll, 1, "Classic mode die roll unchanged")
	var boost = RelicManager.apply_duel_score_bonus(s, "P1")
	assert_eq(boost, 0, "Classic mode duel boost is 0")
	var solo = RelicManager.handle_solo_bar_bonus(s, "P1", "COLIBRI")
	assert_eq(solo, 0, "Classic mode solo bonus is 0")

	var res = RelicManager.resolve_duel_tie(s, "P1", "P2", "P2")
	assert_eq(res, "P2", "Classic mode tie always awards to challenger")


func test_duel_win_probability_and_stats() -> void:
	print("\n[Group 13: Relic Duel Probability, Dirty Cop Table-Wide Trigger & Stats]")
	var empty_relics := {}
	var base_prob: float = RelicManager.duel_win_probability(empty_relics, "P1", 3, "P2", 3, false)
	var coin_prob: float = RelicManager.duel_win_probability({"P1": ["lucky_coin"]}, "P1", 3, "P2", 3, false)
	var dice_prob: float = RelicManager.duel_win_probability({"P1": ["loaded_dice"]}, "P1", 3, "P2", 3, false)
	var judge_prob: float = RelicManager.duel_win_probability({"P1": ["bribed_judge"]}, "P1", 3, "P2", 3, false)
	assert_true(coin_prob > base_prob, "Lucky Coin increases duel win probability")
	assert_true(dice_prob > base_prob, "Loaded Dice increases duel win probability")
	assert_true(judge_prob > base_prob, "Bribed Judge increases defender duel win probability on ties")

	var s: Dictionary = Eng.create_game({"playerCount": 3, "seed": 2026, "relics": ["dirty_cop"], "humanPlayerId": "P1"})
	var bar: Dictionary = s["bars"][0]
	var old_m: int = int(bar["money"])
	bar["money"] = 60000
	s["totalMoney"] += (60000 - old_m)
	# v12: only your OWN failed police card pays (v11 paid on anyone's failed raid at the table)
	var none_awarded: Array = RelicManager.handle_failed_raid(s, bar, ["P2"])
	assert_eq(none_awarded.size(), 0, "Dirty Cop ignores other players' failed raids")
	var awarded: Array = RelicManager.handle_failed_raid(s, bar, ["P1"])
	assert_eq(awarded.size(), 1, "Dirty Cop triggers on its owner's failed raid")
	assert_eq(int(awarded[0]["amount"]), RelicManager.dirty_cop_cut(60000), "P1 collected the Dirty Cop cut of $60,000 (5,000 steps)")
	var stats: Dictionary = RelicManager.get_relic_stats(s, "P1", "dirty_cop")
	assert_eq(int(stats["triggers"]), 1, "get_relic_stats tracks trigger count")
	assert_eq(int(stats["amount"]), RelicManager.dirty_cop_cut(60000), "get_relic_stats tracks cumulative money earned")


func _check_inv002(s: Dictionary, label: String) -> void:
	var sum := 0
	for c in s.get("moneyDeck", []):
		sum += int(c.get("value", 0))
	for b in s.get("bars", []):
		sum += int(b.get("money", 0))
	for p in s.get("players", []):
		sum += int(p.get("money", 0))
	if s.get("extraMoneyCard", null) != null:
		sum += int(s["extraMoneyCard"].get("value", 0))
	sum += int(s.get("blackMarketVault", 0))
	assert_eq(sum, int(s.get("totalMoney", 0)), "INV-002 money conservation: %s" % label)


func test_new_relics_sell_liquidation_headlines_and_vendettas() -> void:
	print("\n[Group 14: New Relics, Sell 70%, 100% Liquidation, Headlines & Vendetta]")
	var s: Dictionary = Eng.create_game({
		"playerCount": 3, "seed": 2027,
		"relics": ["blood_pact", "corrupt_chief", "black_ledger", "vendetta_contract", "high_roller", "bootleg_truck"],
		"humanPlayerId": "P1",
	})

	# 1. Blood Pact stacking on duel win + reset on peaceful deal
	assert_eq(RelicManager.get_blood_pact_stacks(s, "P1"), 0, "Blood Pact starts at 0 stacks")
	RelicManager.handle_duel_outcome(s, "P1", "P2", "COLIBRI", 4)
	assert_eq(RelicManager.get_blood_pact_stacks(s, "P1"), 1, "Blood Pact increments to 1 on duel win")
	assert_eq(RelicManager.apply_duel_score_bonus(s, "P1", 40000), 1, "Blood Pact adds +1 duel score (mid pot: High Roller neutral)")
	assert_eq(RelicManager.apply_duel_score_bonus(s, "P1", 20000), 0, "v12: High Roller -1 under $30,000 cancels the stack")
	assert_eq(RelicManager.apply_duel_score_bonus(s, "P1", 60000), 3, "Blood Pact (+1) + High Roller (+2) = +3 on $60k pot")
	var hr_prob_low: float = RelicManager.duel_win_probability({"P1": ["high_roller"]}, "P1", 3, "P2", 3, false, {"prize": 20000})
	var hr_prob_high: float = RelicManager.duel_win_probability({"P1": ["high_roller"]}, "P1", 3, "P2", 3, false, {"prize": 60000})
	assert_true(hr_prob_high > hr_prob_low, "High Roller: strong in big pots, weak in small ones")

	# 2. Black Ledger + Blood Pact reset on peaceful deal
	var p1_before_deal: int = int(s["players"][0]["money"])
	RelicManager.handle_deal_outcome(s, ["P1", "P2"], "COLIBRI")
	assert_eq(RelicManager.get_blood_pact_stacks(s, "P1"), 0, "Blood Pact resets to 0 on peaceful deal")
	assert_true(int(s["players"][0]["money"]) >= p1_before_deal + 6000, "Black Ledger pays at least +$6,000 on peaceful deal")
	_check_inv002(s, "after deal")

	# 3. Corrupt Chief + Vendetta Bounty on multi-bust raid
	RelicManager.register_vendetta(s, "P1", "P2")
	assert_eq(RelicManager.get_vendetta_target(s, "P1"), "P2", "Vendetta target registered")
	var p1_before_raid: int = int(s["players"][0]["money"])
	RelicManager.handle_raid_success(s, s["bars"][0], ["P1"], ["P2", "P3"])
	# v12 Corrupt Chief: $10k + $5k for the 2nd busted gambler = $15k; Vendetta bounty $10k + contract $15k => at least +$40k
	assert_true(int(s["players"][0]["money"]) >= p1_before_raid + 40000, "Corrupt Chief + Vendetta Contract pay full raid/bounty bonuses")
	_check_inv002(s, "after raid")

	# 4. Bootleg Truck ($0 round salvage)
	s["roundStartMoney"] = {}
	for p in s["players"]:
		s["roundStartMoney"][p["id"]] = int(p["money"])
	var p1_before_truck: int = int(s["players"][0]["money"])
	RelicManager.handle_round_cleanup(s)
	assert_true(int(s["players"][0]["money"]) >= p1_before_truck + RelicManager.BOOTLEG_CASH, "Bootleg Truck salvages BOOTLEG_CASH on $0 round")
	_check_inv002(s, "after bootleg truck")

	# 5. Chicago Headline: BLACKOUT_REVERSE die inversion
	s["activeHeadline"] = RelicManager.HEADLINES["BLACKOUT_REVERSE"].duplicate(true)
	# Blackout now inverts the printed card symbol (a real swing), not the uniform die roll
	assert_eq(RelicManager.effective_play_symbol(s, "P2", "ZOCKER", 1), 6, "BLACKOUT_REVERSE inverts card symbol 1 -> 6")
	assert_eq(RelicManager.effective_play_symbol(s, "P2", "ZOCKER", 6), 1, "BLACKOUT_REVERSE inverts card symbol 6 -> 1")
	s["activeHeadline"] = null

	# 6. Sell Relic (70% refund) & 100% Asset Liquidation at Game End
	var s2: Dictionary = Eng.create_game({"playerCount": 3, "seed": 2028, "relics": [], "humanPlayerId": "P1"})
	s2["players"][0]["money"] = 100000
	s2["totalMoney"] += 100000
	var b1: Dictionary = RelicManager.buy_relic(s2, "P1", "lucky_coin")
	var b2: Dictionary = RelicManager.buy_relic(s2, "P1", "high_roller")
	assert_true(bool(b1["ok"]) and bool(b2["ok"]), "Bought two relics cleanly")
	_check_inv002(s2, "after buying 2 relics")
	var sell_res: Dictionary = RelicManager.sell_relic(s2, "P1", "lucky_coin")
	assert_true(bool(sell_res["ok"]), "sell_relic succeeds")
	assert_eq(int(sell_res["refund"]), RelicManager.sell_price("lucky_coin"), "sell_relic refunds the resale ratio rounded to $1,000")
	assert_true(not RelicManager.has_relic(s2, "P1", "lucky_coin"), "Sold relic removed from player")
	_check_inv002(s2, "after selling relic")

	var p1_pre_liq: int = int(s2["players"][0]["money"])
	var liq_evs: Array = RelicManager.liquidate_relics_at_game_end(s2)
	assert_true(liq_evs.size() >= 1, "End-of-game liquidation triggers for remaining relics")
	assert_eq(int(s2["players"][0]["money"]), p1_pre_liq + RelicManager.sell_price("high_roller"), "relic resale value added to final player money")
	_check_inv002(s2, "after end-of-game liquidation")

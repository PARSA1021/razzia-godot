extends RefCounted
## Razzia Mobile AI (docs/06_AI_DESIGN.md), GDScript port of tools/js/ai.js + Solo Engagement Upgrade:
## Rule-based, deterministic given its RNG, and strictly limited to the public view (Engine.get_public_view).
## Levels: EASY, NORMAL, HARD (plus ADAPTIVE seat mixes via menu/records).
## Tactical intelligence (headline/relic awareness, endgame desperation, leader pressure, 7-character tells,
## and public tableMemory adaptation) activates for HARD and all human/relic/named-cast NORMAL matches,
## while preserving bit-exact JS golden parity on Classic unnamed EASY/NORMAL fixtures.
##
## PORTING NOTE: every division below is a float division on purpose (GDScript int / int truncates).
## The `rng` argument is a Dictionary {"rngState": int}; Rng.rng_float(rng) is the JS closure's `rng()`.

const Eng = preload("res://engine/engine.gd")
const Rng = preload("res://engine/rng.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const NegoModel = preload("res://ai/nego_model.gd")

const DIFFICULTY := {
	"EASY": {"alpha": 0.4, "noise": 0.45, "useUnseen": false, "accept": 0.70, "greed": 0.25, "propNoise": 0.25},
	# HARD: no noise, sharper opponent model, exact accept threshold, risk-seeking + full tactical intelligence.
	"HARD": {"alpha": 2.0, "noise": 0.0, "useUnseen": true, "accept": 1.0, "greed": 0.12, "propNoise": 0.0, "riskMul": 0.0, "riskAdd": -0.3},
	"NORMAL": {"alpha": 1.4, "noise": 0.10, "useUnseen": true, "accept": 0.95, "greed": 0.12, "propNoise": 0.05},
}
const PERSONALITY := {
	"CONSERVATIVE": {"risk": 0.30, "accept": -0.12, "greed": -0.04, "alphaMul": 1.0},
	"AGGRESSIVE": {"risk": -0.10, "accept": 0.15, "greed": 0.06, "alphaMul": 1.0},
	"OPPORTUNIST": {"risk": 0.10, "accept": 0.0, "greed": 0.0, "alphaMul": 1.0},
}
## Signature readable tendencies per named rival so solo players can read & counter-play each cast member.
const CHARACTER_BIAS := {
	"Vito":  {"raidBias": 0.18, "greed": 0.05, "accept": 0.18},      # careful with his cards, hard at the table (his tell says so)
	"Lola":  {"alphaMul": 1.25, "accept": -0.08},
	"Mack":  {"vendettaMul": 1.32, "holdMul": 1.20},
	"Dutch": {"soloBias": 0.15, "alphaMul": 0.85},
	"Rosie": {"accept": -0.10, "greed": -0.05},
	"Sal":   {"croupierRisk": -0.10, "raidGuard": 0.10},
	"Nico":  {"risk": -0.18},
}
const HOLD_COST := 0.01    # scarce high symbols are worth keeping a little


static func new_rng(seed_value: int) -> Dictionary:
	return {"rngState": seed_value & 0xFFFFFFFF}


static func _my_name(view: Dictionary) -> String:
	var me_id: String = str(view.get("you", ""))
	for p in view.get("players", []):
		if str(p.get("id", "")) == me_id:
			return str(p.get("name", ""))
	return ""


static func _has_human(view: Dictionary) -> bool:
	for p in view.get("players", []):
		if bool(p.get("isHuman", false)):
			return true
	return false


## 0.0 for EASY or Classic unnamed all-AI NORMAL (keeps 52 JS golden fixtures bit-exact),
## 0.55 for NORMAL in real solo/relic/named-cast matches, 1.0 for HARD.
static func _tactical_weight(view: Dictionary, dname: String) -> float:
	if dname == "EASY":
		return 0.0
	if dname == "HARD":
		return 1.0
	if _has_human(view) or view.has("relics") or CHARACTER_BIAS.has(_my_name(view)):
		return 0.55
	return 0.0


static func _has_relic(view: Dictionary, pid: String, rid: String) -> bool:
	var rmap = view.get("relics", null)
	if not (rmap is Dictionary) or not rmap.has(pid):
		return false
	var lst = rmap[pid]
	if lst is Array:
		for item in lst:
			if item is String and item == rid:
				return true
			if item is Dictionary and str(item.get("id", "")) == rid:
				return true
	return false


static func _board_context(view: Dictionary) -> Dictionary:
	var me_id: String = str(view.get("you", ""))
	var my_m := 0
	var leader_id := ""
	var leader_m := -1
	var second_m := -1
	for p in view.get("players", []):
		var m := int(p.get("money", 0))
		var pid := str(p.get("id", ""))
		if pid == me_id:
			my_m = m
		if m > leader_m:
			second_m = leader_m
			leader_m = m
			leader_id = pid
		elif m > second_m:
			second_m = m
	var deck_n := int(view.get("moneyDeckCount", 99))
	var per_r := maxi(1, int(view.get("perRound", 5)))
	var is_endgame := bool(view.get("finalRound", false)) or deck_n <= per_r * 3
	return {
		"myMoney": my_m,
		"leaderId": leader_id,
		"leaderMoney": maxi(0, leader_m),
		"secondMoney": maxi(0, second_m),
		"gapToLeader": maxi(0, leader_m - my_m),
		"leadMargin": maxi(0, leader_m - maxi(0, second_m)),
		"isEndgame": is_endgame,
		"isFinal": bool(view.get("finalRound", false)),
	}


## The level a seat thinks at: Heat 8+ makes every rival think like HARD (skill, not hidden bonuses).
## `for_nego`: from Heat 2 rivals already bargain like HARD.
static func eff_difficulty(view: Dictionary, for_nego: bool = false) -> String:
	var me: Dictionary = view.get("yourProfile", {})
	var dname: String = str(me.get("aiDifficulty", "NORMAL")) if me.get("aiDifficulty", null) != null else "NORMAL"
	var asc := int(view.get("ascension", 0))
	if view.has("relics") and (asc >= 8 or (for_nego and asc >= 2)):
		return "HARD"
	return dname


static func _cfg_for(view: Dictionary) -> Dictionary:
	var me: Dictionary = view.get("yourProfile", {})
	var dname: String = eff_difficulty(view)
	var pname: String = str(me.get("personality", "CONSERVATIVE")) if me.get("personality", null) != null else "CONSERVATIVE"
	var d: Dictionary = DIFFICULTY.get(dname, DIFFICULTY["NORMAL"])
	var per: Dictionary = PERSONALITY.get(pname, PERSONALITY["CONSERVATIVE"])
	var w := _tactical_weight(view, dname)
	var cname := _my_name(view)
	var cb: Dictionary = CHARACTER_BIAS.get(cname, {}) if w > 0.0 else {}

	var alpha_mul: float = float(per["alphaMul"]) * lerpf(1.0, float(cb.get("alphaMul", 1.0)), w)
	var risk: float = float(per["risk"]) * float(d.get("riskMul", 1.0)) + float(d.get("riskAdd", 0.0)) + float(cb.get("risk", 0.0)) * w
	if w > 0.0 and str(view.get("croupierId", "")) == str(view.get("you", "")):
		risk += float(cb.get("croupierRisk", 0.0)) * w
	var accept: float = float(d["accept"]) + float(per["accept"]) + float(cb.get("accept", 0.0)) * w
	var greed: float = maxf(0.0, float(d["greed"]) + float(per["greed"]) + float(cb.get("greed", 0.0)) * w)

	if w >= 1.0:
		risk = 0.35        # v40: HARD sees the crowd coming (reply_mix); chasing variance (-0.3) only walked it into the raids
	var ctx := _board_context(view)
	if w > 0.0 and bool(ctx["isEndgame"]):
		var gap := int(ctx["gapToLeader"])
		if gap >= 20000:
			# Trailing in the final stretch: seek high-variance comeback pots
			risk -= clampf(float(gap) / 100000.0, 0.15, 0.45) * w
		elif str(ctx["leaderId"]) == str(view.get("you", "")) and int(ctx["leadMargin"]) >= 35000:
			# Comfortably ahead late: protect lead without reckless variance
			risk += 0.20 * w

	return {
		"alpha": float(d["alpha"]) * alpha_mul,
		"noise": float(d["noise"]),
		"useUnseen": bool(d["useUnseen"]),
		"risk": risk,
		"accept": accept,
		"greed": greed,
		"propNoise": float(d["propNoise"]),
		"w": w,
		"raidBias": float(cb.get("raidBias", 0.0)) * w,
		"soloBias": float(cb.get("soloBias", 0.0)) * w,
		"raidGuard": float(cb.get("raidGuard", 0.0)) * w,
		"holdMul": lerpf(1.0, float(cb.get("holdMul", 1.0)), w),
		"vendettaMul": lerpf(1.18, float(cb.get("vendettaMul", 1.18)), w),
		"ctx": ctx,
	}


static func _binom(n: int, k: int) -> float:
	var r := 1.0
	for i in range(1, k + 1):
		r = r * float(n - k + i) / float(i)
	return r


static func _share_frac(sym: int, k: int) -> float:
	return clampf(1.0 / float(k) + 0.045 * (float(sym) - 3.5), 0.08, 0.8)


## Probability that one opponent plays at a bar, from public bar money only.
static func _bar_probabilities(bars: Array, cfg: Dictionary) -> Dictionary:
	var w := {}
	var total := 0.0
	for b in bars:
		w[b["id"]] = pow(float(b["money"]) / 1000.0 + 3.0, cfg["alpha"])
		total += w[b["id"]]
	var p := {}
	for b in bars:
		p[b["id"]] = w[b["id"]] / total
	return p


static func _zocker_share(view: Dictionary, cfg: Dictionary) -> float:
	if not cfg["useUnseen"]:
		return 2.0 / 3.0
	var z: int = view["unseen"]["ZOCKER"]
	var r: int = view["unseen"]["RAZZIA"]
	return float(z) / float(z + r) if z + r > 0 else 2.0 / 3.0


## v40: what the others will really do. The JS model lets every opponent chase the money and be a gambler two times in three,
## whatever the pot. Everyone who believes that raids the richest venue, so nobody gambled there (6% at 8 seats, police 55%)
## and the raids whiffed. Here each opponent answers the same way we do: a mixed reply over (venue, gambler | police), every
## option weighted by how good it is against the others' mix (quantal response, damped fixed point). Public money only.
## Returns {bar: {"p": chance that one opponent comes, "q": chance that such a visitor is a gambler}}.
const REPLY_TAU := 0.30            # how loosely they pick the best option, as a share of the average pot
const REPLY_STEPS := 10
static var _reply_key := ""
static var _reply_val := {}


static func reply_mix(bars: Array, n_others: int, z_share: float, tau_frac: float = REPLY_TAU, failed_raid_k: float = 0.0) -> Dictionary:
	var key := "%d|%.3f|%.2f|%.1f" % [n_others, z_share, tau_frac, failed_raid_k]
	for b in bars:
		key += "|%s:%d" % [b["id"], int(b["money"])]
	if key == _reply_key:
		return _reply_val
	var k := bars.size()
	var avg := 0.0
	for b in bars:
		avg += float(b["money"]) / 1000.0 / float(k)
	var tau := maxf(1.0, avg * tau_frac)
	var pz: Array = []
	var pr: Array = []
	for b in bars:
		pz.append(z_share / float(k))
		pr.append((1.0 - z_share) / float(k))
	# value of each option per dollar of pot, against n hidden opponents who each come here as a gambler with chance z and as
	# police with chance r (closed forms of _evaluate_card for a middling die, one loop instead of two: this runs every turn)
	var n := n_others
	var binom: Array = []
	var share: Array = []
	for c in range(n + 1):
		binom.append(_binom(n, c))
		share.append(1.0 if c == 0 else _share_frac(4, c + 1) * 0.95)
	for _step in range(REPLY_STEPS):
		var wz: Array = []
		var wr: Array = []
		var total := 0.0
		for i in range(k):
			var z: float = pz[i]
			var r: float = pr[i]
			var none := 1.0 - z - r
			var mk := float(bars[i]["money"]) / 1000.0
			var ez := 0.0                     # gambler: alone takes all, with other gamblers a share, police = nothing
			var er := 0.0                     # police: needs a gambler there; shares with other police
			for c in range(n + 1):
				ez += float(binom[c]) * pow(z, c) * pow(none, n - c) * float(share[c])
				er += float(binom[c]) * pow(r, c) * (pow(1.0 - r, n - c) - pow(none, n - c)) * float(share[c])
			var a: float = z_share * exp(clampf(ez * mk / tau, 0.0, 30.0))
			var b2: float = (1.0 - z_share) * exp(clampf((er * mk + failed_raid_k * pow(1.0 - z, n)) / tau, 0.0, 30.0))
			wz.append(a)
			wr.append(b2)
			total += a + b2
		for i in range(k):
			pz[i] = lerpf(pz[i], wz[i] / total, 0.5)
			pr[i] = lerpf(pr[i], wr[i] / total, 0.5)
	var out := {}
	for i in range(k):
		var p2: float = pz[i] + pr[i]
		out[bars[i]["id"]] = {"p": p2, "q": pz[i] / maxf(0.0001, p2)}
	_reply_key = key
	_reply_val = out
	return out


## Chance (0..1) that at least one of `n_others` opponents goes to `bar_id` as a gambler, from public money alone.
## The police-card preview shows it in words (ui/board/stage_preview.gd).
static func gambler_chance(bars: Array, bar_id: String, n_others: int, house: bool = false) -> float:
	var m: Dictionary = reply_mix(bars, n_others, 0.65, REPLY_TAU, 5.0 if house else 0.0)
	if not m.has(bar_id):
		return 0.0
	return 1.0 - pow(1.0 - float(m[bar_id]["p"]) * float(m[bar_id]["q"]), n_others)


## Expected value and spread of playing `card` against the n-1 hidden opponent cards.
## When tactical weight `w > 0`, incorporates active Chicago Extra headlines, AI's own relics, and boss targets.
static func _evaluate_card(card: Dictionary, money_k: float, p: float, q: float, n_others: int, mods: Dictionary = {}) -> Dictionary:
	var ev := 0.0
	var ev2 := 0.0
	var sym: int = int(card["dieSymbol"])
	var w: float = float(mods.get("w", 0.0))
	if w > 0.0:
		if bool(mods.get("reverseDice", false)):
			sym = 7 - sym
		if card["type"] == "RAZZIA" and bool(mods.get("chiefPips", false)):
			sym = mini(6, sym + RelicManager.CHIEF_RAID_PIPS)

	var solo_bonus_k: float = float(mods.get("soloBonusK", 0.0)) * w
	var raid_bonus_k: float = float(mods.get("raidBonusK", 0.0)) * w
	var raid_extra_per_bust_k: float = float(mods.get("raidPerBustK", 0.0)) * w
	var failed_raid_k: float = float(mods.get("failedRaidK", 0.0)) * w
	var duel_bonus_k: float = float(mods.get("duelBonusK", 0.0)) * w
	var raid_mult: float = 1.0 + float(mods.get("raidMultAdd", 0.0))
	var solo_mult: float = 1.0 + float(mods.get("soloMultAdd", 0.0))

	for a in range(n_others + 1):
		var pa := _binom(n_others, a) * pow(p, a) * pow(1.0 - p, n_others - a)
		for zc in range(a + 1):
			var rc := a - zc
			var pr := pa * _binom(a, zc) * pow(q, zc) * pow(1.0 - q, rc)
			var pay: float
			if card["type"] == "ZOCKER":
				if rc > 0:
					pay = 0.0
				elif zc == 0:
					pay = (money_k + solo_bonus_k) * solo_mult
				else:
					pay = (money_k * _share_frac(sym, zc + 1) * 0.95) + duel_bonus_k * 0.35
			else:
				if zc == 0:
					pay = failed_raid_k
				elif rc == 0:
					var extra_b := raid_extra_per_bust_k * float(zc) if zc >= 2 else 0.0
					pay = (money_k + raid_bonus_k + extra_b) * raid_mult
				else:
					var extra_b2 := raid_extra_per_bust_k * float(zc) if zc >= 2 else 0.0
					pay = (money_k * _share_frac(sym, rc + 1) * 0.95 + raid_bonus_k + extra_b2) * raid_mult
			ev += pr * pay
			ev2 += pr * pay * pay
	return {"ev": ev, "sd": sqrt(maxf(0.0, ev2 - ev * ev))}


static func _card_values(view: Dictionary, cfg: Dictionary, extra_bar_id, extra_value: int) -> Array:
	var bars := []
	var top_bar_id := ""
	var top_bar_m := -1
	for b in view["bars"]:
		if b["active"]:
			var m_now: int = int(b["money"]) + (extra_value if b["id"] == extra_bar_id else 0)
			bars.append({"id": b["id"], "money": m_now})
			if m_now > top_bar_m:
				top_bar_m = m_now
				top_bar_id = str(b["id"])

	var pb := _bar_probabilities(bars, cfg)
	var base_q := _zocker_share(view, cfg)
	var n_others: int = int(view["playerCount"]) - 1
	var money := {}
	var avg := 0.0
	for b in bars:
		money[b["id"]] = float(b["money"]) / 1000.0
		avg += float(b["money"]) / 1000.0
	avg = avg / float(bars.size())

	var w: float = float(cfg["w"])
	var me_id: String = str(view.get("you", ""))
	var hl = view.get("activeHeadline", null)
	var hl_id: String = str(hl.get("id", "")) if (hl is Dictionary) else ""
	var ctx: Dictionary = cfg["ctx"]

	# Estimate recent opponent raid tendency from public tableMemory
	var opp_raid_pressure := 0.0
	if w > 0.0 and view.get("tableMemory", null) is Dictionary:
		var tmem: Dictionary = view["tableMemory"]
		var r_sum := 0.0
		var r_cnt := 0
		for pid in tmem:
			if str(pid) == me_id:
				continue
			var m: Dictionary = tmem[pid]
			if int(m.get("samples", 0)) >= 2:
				r_sum += float(m.get("raidRate", 0.0))
				r_cnt += 1
		if r_cnt > 0:
			opp_raid_pressure = clampf(r_sum / float(r_cnt), 0.0, 0.5)

	var boss_dict = view.get("boss", null)
	var boss_target_bar: String = str(boss_dict.get("targetBarId", "")) if (boss_dict is Dictionary) else ""
	var boss_bounty_k: float = float(int(boss_dict.get("bounty", 20000))) / 1000.0 if (boss_dict is Dictionary) else 0.0
	var is_boss_me: bool = (boss_dict is Dictionary) and str(boss_dict.get("id", "")) == me_id

	var has_corrupt := _has_relic(view, me_id, "corrupt_chief")
	var has_prot := _has_relic(view, me_id, "protection_racket")
	var has_dirty := _has_relic(view, me_id, "dirty_cop")
	var has_high := _has_relic(view, me_id, "high_roller")
	var has_blood := _has_relic(view, me_id, "blood_pact")
	var has_chief_pips := has_corrupt          # v12: Phantom Badge's +pip on police cards now belongs to Corrupt Chief

	var leader_pressure: bool = (w > 0.0 and int(ctx["leadMargin"]) >= 40000 and str(ctx["leaderId"]) != me_id)

	var house_fee_k := 5.0 if bool(view.get("houseRules", false)) else 0.0
	var mix := reply_mix(bars, n_others, snappedf(base_q, 0.05), REPLY_TAU, house_fee_k) if w > 0.0 else {}

	var out := []
	for card in view["hand"]:
		var bid: String = str(card["barId"])
		var mk: float = float(money[bid])
		var bar_q := base_q
		var bar_p: float = float(pb[bid])
		var mods := {}
		if w > 0.0:
			bar_p = float(mix[bid]["p"])
			bar_q = float(mix[bid]["q"])
			# Anticipate police raids at the hottest bar when tableMemory shows frequent raiders
			if bid == top_bar_id and opp_raid_pressure > 0.0:
				bar_q = clampf(bar_q - opp_raid_pressure * (0.28 + float(cfg["raidGuard"])) * w, 0.35, 0.85)
			var solo_k := (10.0 if hl_id == "SOLO_RUSH" else 0.0) + (float(RelicManager.protection_cut(int(mk * 1000.0))) / 1000.0 if has_prot else 0.0)
			var raid_k := (15.0 if hl_id == "PROHIBITION_CRACKDOWN" else 0.0) + (10.0 if has_corrupt else 0.0)
			var raid_per_b := 5.0 if has_corrupt else 0.0
			var fail_k := float(RelicManager.dirty_cop_cut(int(mk * 1000.0))) / 1000.0 if has_dirty else 0.0
			fail_k += house_fee_k / w                      # (the mods are scaled by w; the fee is paid in full)
			var duel_k := (15.0 if hl_id == "HIGH_STAKES_NIGHT" else 0.0) + (8.0 if (has_high and mk >= 60.0) else (-4.0 if (has_high and mk < 30.0) else 0.0)) + (6.0 if has_blood else 0.0)
			var raid_m := float(cfg["raidBias"])
			var solo_m := float(cfg["soloBias"])
			# Leader pressure: rivals sharpen police raids on the richest venue when someone is running away
			if leader_pressure and bid == top_bar_id:
				raid_m += 0.22 * w
			# Boss telegraph synergy: Boss contests its telegraphed bar; rivals chase the counter-play bounty
			if boss_target_bar != "" and bid == boss_target_bar:
				if is_boss_me:
					solo_m += 0.18 * w
					duel_k += 6.0 * w
				else:
					raid_k += boss_bounty_k * 0.40
					duel_k += boss_bounty_k * 0.25
			mods = {
				"w": w,
				"reverseDice": hl_id == "BLACKOUT_REVERSE",    # card symbols really are inverted this round
				"chiefPips": has_chief_pips,
				"soloBonusK": solo_k,
				"raidBonusK": raid_k,
				"raidPerBustK": raid_per_b,
				"failedRaidK": fail_k,
				"duelBonusK": duel_k,
				"raidMultAdd": raid_m,
				"soloMultAdd": solo_m,
			}
		var r := _evaluate_card(card, mk, bar_p, bar_q, n_others, mods)
		var eff_hold_sym: float = float(card["dieSymbol"])
		out.append({
			"card": card,
			"value": r["ev"] - cfg["risk"] * r["sd"] - HOLD_COST * float(cfg["holdMul"]) * eff_hold_sym * avg,
			"scale": avg,
		})
	return out


## NOTE: consumes one rng() per entry even when noise is 0 (the JS does the same; the stream must stay aligned).
static func _pick_best(list: Array, noise: float, rng: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_v := -INF
	for x in list:
		var v: float = x["value"] + (Rng.rng_float(rng) - 0.5) * 2.0 * noise * maxf(1.0, x["scale"])
		if v > best_v:
			best_v = v
			best = x
	return best


## v14: a boss keeps its telegraph promise (it plays a gambler card at its announced venue when it holds one).
static func _boss_promise_card(view: Dictionary) -> String:
	var boss = view.get("boss", null)
	if not (boss is Dictionary) or str(boss.get("id", "")) != str(view.get("you", "")) or str(boss.get("targetBarId", "")) == "":
		return ""
	var best := ""
	var best_sym := -1
	for c in view.get("hand", []):
		if str(c.get("type", "")) == "ZOCKER" and str(c.get("barId", "")) == str(boss["targetBarId"]) and int(c.get("dieSymbol", 0)) > best_sym:
			best_sym = int(c["dieSymbol"])
			best = str(c["id"])
	return best


static func choose_card(view: Dictionary, rng: Dictionary) -> String:
	var promised := _boss_promise_card(view)
	if promised != "":
		return promised
	var cfg := _cfg_for(view)
	return _pick_best(_card_values(view, cfg, null, 0), cfg["noise"], rng)["card"]["id"]


## The Croupier places the extra money card before choosing a card (docs/03 §9).
static func choose_extra_bar(view: Dictionary, rng: Dictionary) -> String:
	var cfg := _cfg_for(view)
	var best_id := ""
	var best_v := -INF
	for b in view["bars"]:
		if not b["active"]:
			continue
		var top := _pick_best(_card_values(view, cfg, b["id"], int(view["extraMoneyCard"]["value"])), 0.0, rng)
		var v: float = top["value"] + (Rng.rng_float(rng) - 0.5) * 2.0 * cfg["noise"] * maxf(1.0, top["scale"])
		if v > best_v:
			best_v = v
			best_id = b["id"]
	return best_id


static func _round_to_step(x: float) -> int:
	return int(floor(x / float(Eng.MONEY_STEP) + 0.5)) * Eng.MONEY_STEP    # JS Math.round: half up


static func _duel_win_prob(view: Dictionary, a_id: String, sym_a: int, b_id: String, sym_b: int, a_is_challenger: bool) -> float:
	var eff_a := sym_a
	var eff_b := sym_b
	var boss_dict = view.get("boss", null)
	if boss_dict is Dictionary:
		var b_pid := str(boss_dict.get("id", ""))
		var b_bon := int(boss_dict.get("duelBonus", 0))
		if b_bon > 0:
			if a_id == b_pid:
				eff_a += b_bon
			elif b_id == b_pid:
				eff_b += b_bon
	if view.has("relics") and (view["relics"] is Dictionary):
		var neg = view.get("negotiation", null)
		var opts := {
			"prize": int(neg.get("prize", 0)) if (neg is Dictionary) else 0,
			"bloodPactStacks": view.get("bloodPactStacks", {}),
		}
		return RelicManager.duel_win_probability(view["relics"], a_id, eff_a, b_id, eff_b, a_is_challenger, opts)
	return Eng.duel_win_probability(eff_a, eff_b, a_is_challenger)


## Always returns a proposal the engine accepts: whole steps summing exactly to the prize.
## Public standing of any seat (the money is on the table for everyone): the model's standing_shift for `pid`.
static func standing_shift_for(view: Dictionary, pid: String, pot: int) -> float:
	var my_m := 0
	var top_id := ""
	var top_m := -1
	var second := -1
	for p in view.get("players", []):
		var m := int(p.get("money", 0))
		if str(p["id"]) == pid:
			my_m = m
		if m > top_m:
			second = top_m
			top_m = m
			top_id = str(p["id"])
		elif m > second:
			second = m
	var deck_n := int(view.get("moneyDeckCount", 99))
	var endgame := bool(view.get("finalRound", false)) or deck_n <= maxi(1, int(view.get("perRound", 5))) * 3
	return NegoModel.standing_shift(my_m, maxi(0, top_m), top_id == pid, maxi(0, top_m - maxi(0, second)), pot, endgame)


## Cash a duel win is really worth to `rid` beyond the pot (public: relics, headline, grudges). Shared by both sides.
static func duel_bonus_cash(view: Dictionary, rid: String, opp_id: String, prize: int) -> float:
	if not (view.get("relics", null) is Dictionary):
		return 0.0
	var bonus := 0.0
	if _has_relic(view, rid, "double_down"):
		bonus += minf(float(RelicManager.DOUBLE_DOWN_CAP), float(prize) * RelicManager.DOUBLE_DOWN_RATE)
	var hl_now = view.get("activeHeadline", null)
	if hl_now is Dictionary and str(hl_now.get("id", "")) == "HIGH_STAKES_NIGHT":
		bonus += 15000.0
	var grudge = view.get("vendettas", null)
	if grudge is Dictionary and grudge.get(rid, null) is Dictionary and str(grudge[rid].get("target", "")) == opp_id:
		bonus += float(RelicManager.VENDETTA_BOUNTY) + (float(RelicManager.VENDETTA_CONTRACT_CASH) if _has_relic(view, rid, "vendetta_contract") else 0.0)
	return bonus


## v13 proposer (tactical seats): for each rival, the offer that maximises the proposer's own value given an estimated
## chance of acceptance (ai/nego_model.gd). Uses only public information about the rival.
static func _model_proposal(view: Dictionary, rng: Dictionary, cfg: Dictionary) -> Dictionary:
	var neg: Dictionary = view["negotiation"]
	var me: String = view["you"]
	var my_sym: int = neg["symbols"][me]
	var prize: int = neg["prize"]
	var others := []
	for id in neg["claimantIds"]:
		if id != me:
			others.append(id)
	var me_p: Dictionary = view.get("yourProfile", {})
	var dname := eff_difficulty(view, true)
	var pname := str(me_p.get("personality", "CONSERVATIVE")) if me_p.get("personality", null) != null else "CONSERVATIVE"
	var sigma: float = float(NegoModel.SIGMA.get(dname, 0.12))
	var self_m: float = NegoModel.responder_m(dname, pname, 0.0, standing_shift_for(view, me, prize))
	var tmem = view.get("tableMemory", {})
	var n_c: int = neg["claimantIds"].size()
	var scale := 1.0          # each refusal is a 1-on-1 duel for what is left (see respond_to_proposal)
	# start from a fair split, then improve each offer once against the others (two passes are plenty)
	var offers := {}
	for o in others:
		offers[o] = 0
	for _pass in range(2):
		for o in others:
			var pot := prize
			for x in others:
				if x != o:
					pot -= int(offers[x])
			pot = maxi(MONEY_STEP_I, pot)
			var p_o := _duel_win_prob(view, o, neg["symbols"][o], me, my_sym, true)
			var dv := p_o * (float(pot) + duel_bonus_cash(view, o, me, prize)) * scale
			var dr := 0.0
			var samples := 0
			if tmem is Dictionary and tmem.has(o):
				samples = int(tmem[o].get("duelCalls", 0)) + int(tmem[o].get("accepts", 0))
				dr = float(tmem[o].get("duelCallRate", 0.0))
			var m_est := NegoModel.estimate_m("", dr, samples, standing_shift_for(view, o, pot))
			# the proposer holds the initiative: it weighs its own duel risk only half as heavily as a responder would
			var my_dv := (1.0 - p_o) * (float(pot) + duel_bonus_cash(view, me, o, prize)) * scale * (0.5 + 0.5 * self_m)
			var greed: float = maxf(0.0, float(cfg["greed"]) - 0.12)          # level greed is baked into the model; keep temperament
			var best := NegoModel.best_offer(pot, dv, m_est, sigma, my_dv, greed)
			offers[o] = int(best["offer"])
	var total := 0
	for o in others:
		if float(cfg["propNoise"]) > 0.0:
			offers[o] = maxi(0, int(offers[o]) + MONEY_STEP_I * (Rng.rng_int(rng, 0, 2) - 1) * (1 if Rng.rng_float(rng) < float(cfg["propNoise"]) * 4.0 else 0))
		total += int(offers[o])
	var cap := _round_to_step(float(prize) * 0.9)
	while total > cap:
		var big: String = others[0]
		for o in others:
			if offers[o] > offers[big]:
				big = o
		if offers[big] <= 0:
			break
		offers[big] -= MONEY_STEP_I
		total -= MONEY_STEP_I
	var alloc := {}
	alloc[me] = prize - total
	for o in others:
		alloc[o] = offers[o]
	return alloc


const MONEY_STEP_I := 5000


static func make_proposal(view: Dictionary, rng: Dictionary) -> Dictionary:
	var alloc := _raw_proposal(view, rng)
	if _has_human(view) or CHARACTER_BIAS.has(_my_name(view)):
		_no_empty_offers(alloc, str(view["you"]))
	return alloc


## v39: an offer of $0 is not an offer: the duel can only pay more, so accepting is never right and the answer is no choice
## at all. One in ten offers at 4 seats and one in five at 8 were like that. A rival now puts at least one step on the table
## for everyone, unless that would leave the proposer itself with nothing. (Unnamed all-AI tables keep the JS rules.)
static func _no_empty_offers(alloc: Dictionary, me: String) -> void:
	for id in alloc:
		if str(id) != me and int(alloc[id]) <= 0 and int(alloc[me]) >= MONEY_STEP_I * 2:
			alloc[id] = MONEY_STEP_I
			alloc[me] = int(alloc[me]) - MONEY_STEP_I


static func _raw_proposal(view: Dictionary, rng: Dictionary) -> Dictionary:
	var neg: Dictionary = view["negotiation"]
	var cfg := _cfg_for(view)
	var w: float = float(cfg["w"])
	if w > 0.0:
		return _model_proposal(view, rng, cfg)
	var ctx: Dictionary = cfg["ctx"]
	var tmem = view.get("tableMemory", {})
	var me: String = view["you"]
	var my_sym: int = neg["symbols"][me]
	var others := []
	for id in neg["claimantIds"]:
		if id != me:
			others.append(id)
	var n_c: int = neg["claimantIds"].size()
	var scale: float
	if n_c == 2:
		scale = 1.0
	elif n_c == 3:
		scale = 0.8
	else:
		scale = maxf(0.35, 2.4 / float(n_c))    # more claimants = a duel is worth less to each of them
	var prize: int = neg["prize"]
	var offers := {}
	var total := 0
	for o in others:
		var p_win := _duel_win_prob(view, o, neg["symbols"][o], me, my_sym, true)
		var eff_greed: float = float(cfg["greed"])
		if w > 0.0:
			# Leader pressure: squeeze the runaway leader slightly harder in deals
			if str(o) == str(ctx["leaderId"]) and int(ctx["leadMargin"]) >= 40000:
				eff_greed += 0.06 * w
			# Table memory adaptation: sweeten offer against trigger-happy duelists, squeeze passive acceptors
			if tmem is Dictionary and tmem.has(o):
				var om: Dictionary = tmem[o]
				var resps: int = int(om.get("duelCalls", 0)) + int(om.get("accepts", 0))
				if resps >= 2:
					var dr: float = float(om.get("duelCallRate", 0.0))
					if dr >= 0.55:
						eff_greed = maxf(0.0, eff_greed - 0.06 * w)
					elif dr <= 0.20 and resps >= 3:
						eff_greed += 0.05 * w
		var raw: float = float(prize) * p_win * (1.0 - eff_greed) * scale * (1.0 + (Rng.rng_float(rng) - 0.5) * 2.0 * cfg["propNoise"])
		offers[o] = maxi(0, _round_to_step(raw))
		total += offers[o]
	var cap := _round_to_step(float(prize) * 0.9)
	while total > cap:
		var big: String = others[0]    # first maximum, like a stable descending sort
		for o in others:
			if offers[o] > offers[big]:
				big = o
		if offers[big] <= 0:
			break
		offers[big] -= Eng.MONEY_STEP
		total -= Eng.MONEY_STEP
	var alloc := {}
	alloc[me] = prize - total
	for o in others:
		alloc[o] = offers[o]
	return alloc


## "DUEL" is the rule action; the AI calls it when the expected duel value beats the offer.
static func respond_to_proposal(view: Dictionary, rng: Dictionary) -> String:
	var neg: Dictionary = view["negotiation"]
	var cfg := _cfg_for(view)
	var w: float = float(cfg["w"])
	var ctx: Dictionary = cfg["ctx"]
	var me: String = view["you"]
	var offer: int = neg["proposal"][me]
	var prize: int = neg["prize"]
	for id in neg["claimantIds"]:
		if id != me and id != neg["proposerId"]:
			prize -= int(neg["proposal"][id])    # assume the others accept
	var prop_id: String = str(neg["proposerId"])
	var p_duel_win := _duel_win_prob(view, me, neg["symbols"][me], prop_id, neg["symbols"][prop_id], true)
	var eff_pot := float(prize)
	# Boss bounty incentive: scale bounty strictly by actual win probability (never suicide-duel a strong boss!)
	var boss_dict = view.get("boss", null)
	if w > 0.0 and boss_dict is Dictionary and prop_id == str(boss_dict.get("id", "")) and str(neg.get("barId", "")) == str(boss_dict.get("targetBarId", "")):
		eff_pot += float(int(boss_dict.get("bounty", 20000))) * 0.65 * w
	# Cash this rival really collects on a duel win or on a deal (own relics, public headline, own grudge)
	var deal_bonus := 0.0
	if w > 0.0 and view.get("relics", null) is Dictionary:
		var hl_now = view.get("activeHeadline", null)
		var win_bonus := 0.0
		if _has_relic(view, me, "double_down"):
			win_bonus += minf(float(RelicManager.DOUBLE_DOWN_CAP), float(neg["prize"]) * RelicManager.DOUBLE_DOWN_RATE)
		if hl_now is Dictionary and str(hl_now.get("id", "")) == "HIGH_STAKES_NIGHT":
			win_bonus += 15000.0
		var grudge = view.get("vendettas", null)
		if grudge is Dictionary and grudge.get(me, null) is Dictionary and str(grudge[me].get("target", "")) == prop_id:
			win_bonus += float(RelicManager.VENDETTA_BOUNTY) + (float(RelicManager.VENDETTA_CONTRACT_CASH) if _has_relic(view, me, "vendetta_contract") else 0.0)
		eff_pot += win_bonus * w
		if _has_relic(view, me, "black_ledger"):
			deal_bonus = float(RelicManager.LEDGER_CASH) * w
	var duel_ev := p_duel_win * eff_pot
	# Vendetta: rivals holding a grudge against the proposer are fiercer and more likely to call DUEL
	var vmap = view.get("vendettas", null)
	if vmap is Dictionary and vmap.has(me) and vmap[me] is Dictionary and str(vmap[me].get("target", "")) == prop_id:
		duel_ev *= float(cfg["vendettaMul"])
	# Endgame desperation: on the final round (or deep deficit in last 3 rounds), refuse small deals that can't catch 1st
	if w > 0.0 and bool(ctx["isEndgame"]) and int(ctx["gapToLeader"]) > 0:
		var my_m: int = int(ctx["myMoney"])
		var leader_m: int = int(ctx["leaderMoney"])
		if bool(ctx["isFinal"]) and (my_m + offer) < leader_m and (my_m + prize) >= leader_m:
			duel_ev *= 1.0 + 0.35 * w
		elif int(ctx["gapToLeader"]) >= 30000 and offer < int(float(prize) * 0.45):
			duel_ev *= 1.0 + 0.16 * w
	var jitter := 0.0
	if cfg["noise"] > 0.3:
		jitter = (Rng.rng_float(rng) - 0.5) * 0.3 * float(neg["prize"])
	if w <= 0.0:
		return "ACCEPT" if float(offer) + deal_bonus + jitter >= duel_ev * cfg["accept"] else "DUEL"
	# v13 tactical responder: compare the sure offer with the duel's certainty equivalent (ai/nego_model.gd)
	var me_p: Dictionary = view.get("yourProfile", {})
	var dname := eff_difficulty(view, true)
	var pname := str(me_p.get("personality", "CONSERVATIVE")) if me_p.get("personality", null) != null else "CONSERVATIVE"
	var cb: Dictionary = CHARACTER_BIAS.get(_my_name(view), {})
	var m := NegoModel.responder_m(dname, pname, float(cb.get("accept", 0.0)) * w, standing_shift_for(view, me, prize))
	# no crowd discount here: if this seat alone refuses while the others take their offers, it duels the proposer 1-on-1
	# for what is left (v13 discounted crowded duels and let lowball proposers exploit big tables - fixed in v14)
	if dname != "HARD":
		jitter = (Rng.rng_float(rng) - 0.5) * 0.08 * duel_ev          # a little human doubt; HARD is exact
	return "ACCEPT" if float(offer) + deal_bonus + jitter >= duel_ev * m else "DUEL"

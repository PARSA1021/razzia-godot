extends RefCounted
## v13 negotiation model: the one place where "is this offer worth taking?" is computed.
## Used by the AI proposer, the AI responder and the player's proposal screen (ui/nego_panel.gd), so the three can never
## disagree. Pure functions: callers pass in the duel odds they already compute (AI._duel_win_prob / NegoPanel._duel_prob).
##
## Why the old AI almost always dueled: a responder's fair duel value is EV = P(win) x pot. The proposer offered
## EV x (1 - greed) while the responder demanded EV x accept (~0.95 or more), so for most pairs NO offer the proposer was
## willing to make could ever be accepted. Risk-neutral players have no bargaining zone at all; a deal only makes sense
## because a sure amount is worth more than a gamble of the same average. So here:
##   - the responder takes an offer when it beats the duel's certainty equivalent CE = EV x m, where m < 1 is how much
##     it values safety (its temperament, its standing, how big the pot is next to its bankroll);
##   - the proposer does not know m. It estimates it from what everyone can see (money, standing, how often that rival
##     has called duels at this table, and its temperament where the table shows it), turns that into a chance of
##     acceptance, and picks the offer that maximises its own value: deal money if accepted, its own duel value if not.

const MONEY_STEP := 5000

## responder's safety factor m by AI level and temperament (lower = takes smaller sure money)
const ACCEPT_BASE := {"EASY": 0.80, "NORMAL": 0.88, "HARD": 0.92}
const ACCEPT_PERSONALITY := {"CONSERVATIVE": -0.10, "OPPORTUNIST": 0.0, "AGGRESSIVE": 0.10}
## how sure a proposer is about a rival's m (spread of the acceptance curve, as a fraction of the duel value)
const SIGMA := {"EASY": 0.20, "NORMAL": 0.15, "HARD": 0.10}
## what a seat with no visible temperament and no history is assumed to want
const PRIOR_M := 0.90

## player-facing tiers for an offer, from the responder's point of view
const TIER_TEXT := ["매우 불리한 제안", "불리한 제안", "협상 가능한 제안", "매력적인 제안"]
const TIER_EDGE := [0.20, 0.45, 0.75]


## Situation adjustment both sides can see: a leader protects its lead (takes sure money), a big pot next to one's
## bankroll makes anyone more careful, and a trailing player in the last rounds wants variance.
static func standing_shift(my_money: int, leader_money: int, is_leader: bool, lead_margin: int, pot: int, endgame: bool) -> float:
	var sh := 0.0
	if is_leader and lead_margin >= 30000:
		sh -= 0.06
	var gap := leader_money - my_money
	if endgame and gap >= 30000:
		sh += 0.08
	elif pot >= 30000 and float(pot) >= 0.4 * float(maxi(1, my_money)):
		sh -= 0.04
	return sh


## The responder's own m (it knows its temperament exactly).
static func responder_m(difficulty: String, personality: String, character_shift: float, shift: float) -> float:
	var m: float = float(ACCEPT_BASE.get(difficulty, 0.88)) + float(ACCEPT_PERSONALITY.get(personality, 0.0)) + character_shift + shift
	return clampf(m, 0.62, 1.10)


## A proposer's estimate of a rival's m: temperament if the table shows it, then corrected by what that rival actually did
## (its duel-call rate at this table), plus the public standing shift.
static func estimate_m(personality: String, duel_rate: float, samples: int, shift: float) -> float:
	var base := PRIOR_M
	if personality != "":
		base = float(ACCEPT_BASE["NORMAL"]) + float(ACCEPT_PERSONALITY.get(personality, 0.0))
	if samples >= 2:
		var observed := 0.78 + 0.24 * clampf(duel_rate, 0.0, 1.0)
		base = lerpf(base, observed, minf(1.0, float(samples) / 6.0))
	return clampf(base + shift, 0.62, 1.10)


## Chance that an offer is accepted, given the rival's duel value and the estimated m (a smooth logistic, not a coin flip:
## an offer right at the estimate is 50/50, one sigma above is ~85%).
static func accept_chance(offer: int, duel_value: float, m_est: float, sigma: float) -> float:
	if duel_value <= 1.0:
		return 1.0 if offer > 0 else 0.9
	var x := (float(offer) / duel_value - m_est) / maxf(0.02, sigma)
	return 1.0 / (1.0 + exp(-1.7 * x))


static func tier(p: float) -> int:
	var t := 0
	while t < TIER_EDGE.size() and p >= TIER_EDGE[t]:
		t += 1
	return t


static func tier_text(p: float) -> String:
	return TIER_TEXT[tier(p)]


## The proposer's best offer to ONE rival. pot = what that rival would fight for; fallback = what the proposer itself
## expects to keep if this rival duels instead (already discounted for the proposer's own taste for risk).
## Greed makes a proposer think rivals are easier to please than they are (an aggressive proposer lowballs more often).
static func best_offer(pot: int, duel_value: float, m_est: float, sigma: float, fallback: float, greed: float) -> Dictionary:
	var m_eff := m_est - greed * 0.5
	var best := 0
	var best_u := -INF
	var best_p := 0.0
	var top := int(floor(float(pot) * 0.9 / MONEY_STEP)) * MONEY_STEP
	var o := 0
	while o <= top:
		var p := accept_chance(o, duel_value, m_eff, sigma)
		var u := p * float(pot - o) + (1.0 - p) * fallback
		if u > best_u + 0.5:
			best_u = u
			best = o
			best_p = p
		o += MONEY_STEP
	return {"offer": best, "value": best_u, "chance": best_p}

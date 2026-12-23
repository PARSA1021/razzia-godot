extends RefCounted
## RelicManager (Phase 2 & 3): Roguelike Black Market & Relic System.
## Pure rules & state logic for relics; keeps classic mode 100% untouched.
##
## Balance v2: every tunable number lives in the BAL_* block below. Prices live in RELICS.
## If you change a number here, update the matching desc / desc_en text in RELICS as well.


const Rng = preload("res://engine/rng.gd")

## ---------------------------------------------------------------- Balance v2 knobs
const MAX_RELIC_SLOTS := 5            # hard cap on purchases (human and AI share the same limit)
const MAX_RELIC_SLOTS_3P := 4         # 3-player games last 15 rounds instead of 12, so relics pay off longer
const RELIC_RESALE_RATIO := 0.50      # used for BOTH selling and end-of-game liquidation
const SELL_RATIO := RELIC_RESALE_RATIO  # kept so existing references still compile
const CREST_PER_RELIC := 1000
const CREST_CAP := 3000
const GOLDEN_SCALE_BONUS := 0.30       # v12: only while you are NOT in first (a catch-up lens, never a snowball multiplier)
const SWISS_RATE := 0.05
const SWISS_CAP := 4000                # v12: skipped in a round you spent at the Black Market (hold vs spend)
const DOUBLE_DOWN_RATE := 0.50
const DOUBLE_DOWN_CAP := 25000
const DOUBLE_DOWN_LOSS := 10000        # v12: the other half of the bet
const BOOTLEG_CASH := 5000
const LEDGER_CASH := 10000
const VENDETTA_CONTRACT_CASH := 15000  # v12: revenge bonus on top of the table's own vendetta bounty
const CONTRACT_LEADER_CASH := 20000    # v12: Bounty Contract also pays for taking down the money leader
const DUEL_RELIC_CAP := 3              # v12 house limit: relic duel-score bonuses add up to at most +3 (the die always matters)
const POKER_FACE_BONUS := 2
const HIGH_ROLLER_BIG := 60000         # +2 at or above
const HIGH_ROLLER_SMALL := 30000       # -1 below (in between: nothing)
const SCALE_GAP := 40000               # Golden Scale: this far behind the leader at round start ...
const SCALE_GAP_CASH := 4000           # ... pays this (so the scale is never a dead slot)
const PROTECTION_RATE := 0.15
const PROTECTION_MIN := 3000
const PROTECTION_MAX := 12000
const HOT_HAND_STEP := 2000
const HOT_HAND_CAP := 8000
## ---- v44 momentum (기세). On only when create_game got "momentum": true (kept in the state), so classic games, older saves and
## every earlier test keep their rules to the letter. See docs/MOMENTUM_V44.md.
const MOMENTUM_MAX := 5
const MOMENTUM_PAY := [0, 0, 4000, 10000, 18000, 30000]     # cashing in at this level; 0 and 1 cannot be cashed
const MOMENTUM_FAIL := 2                                     # a failed round takes this many levels
const MOMENTUM_KINDS := ["SOLO", "DEAL", "DUEL", "RAID"]     # the four ways to succeed
const MOMENTUM_HOT_HAND_MULT := 1.5
const MOMENTUM_AI_BANK := {"CONSERVATIVE": 3, "OPPORTUNIST": 4, "AGGRESSIVE": 5}
const TRUCK_RATE := 0.25                                     # Bootleg Truck (momentum rules): share of the pot it gets away with
const TRUCK_CAP := 15000
const IDLE_CAP := 5000                 # momentum rules, house limit: what relics pay for just sitting there (interest, dividend, catch-up), per round
const CHIEF_RAID_PIPS := 1             # v12: Phantom Badge merged into Corrupt Chief
const LEGENDARY_FROM_ROUND := 4        # Legendary relics reach the shelf from Act II
const RARITY_WEIGHT := {"COMMON": 4, "UNCOMMON": 3, "RARE": 2, "LEGENDARY": 1}
## Relics that no longer exist, for old saves: what each becomes (or "" = refunded at its last resale value).
const RETIRED_RELICS := {"phantom_badge": {"into": "corrupt_chief", "refund": 4000}}
const BAR_MONEY_STEP := 5000          # must match Engine.MONEY_STEP
const DIRTY_COP_RATE := 0.25
const DIRTY_COP_CAP := 20000
const LOADED_DICE_FLOOR := 4          # rolls of 1-2 become this
const LAST_CALL_CASH := 15000         # added to every venue in the final round
const COMEBACK_MIN_STREAK := 2        # empty-handed rounds before the comeback bonus arms
const COMEBACK_PER_ROUND := 5000      # paid per empty round once you finally earn money
const COMEBACK_CAP := 20000
const FORGED_WARRANT_CASH := 10000    # paid once when the forger lands a raid with the forged card
const STREET_TIP_STREAK := 2          # empty-handed rounds before a free informant tip arrives
const JUDGE_TIE_CASH := 10000         # Bribed Judge: paid when a tie is won
const BOSS_TAKEDOWN_CASH := 10000     # beating the boss away from the telegraphed venue


const CONTRABAND_SERVICES := {
	"forge_pip": {
		"id": "forge_pip",
		"price": 3000,
		"name_ko": "주사위 각인",
		"name_en": "Loaded Engraving",
		"desc_ko": "손패에서 가장 낮은 카드 눈 +2 영구 강화 (최대 6)",
		"desc_en": "Permanently boost your lowest hand card die by +2 (max 6)",
	},
	"forge_raid": {
		"id": "forge_raid",
		"price": 4000,
		"name_ko": "영장 위조",
		"name_en": "Forged Warrant",
		"desc_ko": "가장 약한 도박꾼 카드를 경찰 단속(눈 4+)으로 위조. 그 카드로 단속에 성공하면 +$10,000",
		"desc_en": "Forge your weakest Gambler into a Police Raid (4+). Land that raid for +$10,000",
	},
}
const CONTRABAND_ORDER := ["forge_pip", "forge_raid"]          # v14: Back-Alley Swap retired (same job as the engraving)


## RELIC_DEFS holds the texts of the original rules. RELICS is what the game reads: use_rule_text() lays the momentum texts over it.
static var RELICS: Dictionary = _with_momentum_text(true)


static func _with_momentum_text(on: bool) -> Dictionary:
	var out: Dictionary = RELIC_DEFS.duplicate(true)
	if on:
		for id in MOMENTUM_TEXT:
			out[id].merge(MOMENTUM_TEXT[id], true)
	return out


## The board calls this for the game it shows (an older save keeps the old rules, so it must keep the old texts too).
static func use_rule_text(s: Dictionary) -> void:
	RELICS = _with_momentum_text(momentum_on(s) or not is_relic_mode(s))


const MOMENTUM_TEXT := {
	"hot_hand": {
		"desc": "같은 방식으로 이어서 성공해도 기세가 올라요. 기세를 챙길 때 정산금 +50%.",
		"desc_en": "Repeating the same kind of success also raises Momentum. Cashing in pays +50%.",
	},
	"dirty_cop": {
		"desc": "내 경찰이 허탕이어도 그 판돈의 25%를 챙겨요 (최대 $20,000). 단속 성공으로 쳐서 기세도 올라요.",
		"desc_en": "Your empty raids still take 25% of the pot (max $20,000) and count as a raid success for Momentum.",
	},
	"bootleg_truck": {
		"desc": "내 도박꾼이 단속에 걸려도 판돈의 25%를 싣고 빠져나와요 (최대 $15,000). 기세도 지켜요.",
		"desc_en": "When your gambler is busted, the truck gets away with 25% of the pot (max $15,000) and your Momentum holds.",
	},
	"black_ledger": {
		"desc": "내가 낀 협상이 합의로 끝나면 +$10,000. 피의 맹세가 있으면 합의도 맹세로 쌓여요.",
		"desc_en": "Every deal you are part of pays +$10,000. With Blood Pact, deals stack the pact too.",
	},
	"blood_pact": {
		"desc": "결투에서 이길 때마다 결투 점수 +1 (최대 +3). 합의하면 사라져요. 검은 장부가 있으면 결투에서 질 때만 사라져요.",
		"desc_en": "Each duel win: +1 duel score (max +3). A deal wipes it; with Black Ledger only a lost duel does.",
	},

}

const RELIC_DEFS := {
	"lucky_coin": {
		"id": "lucky_coin",
		"icon": "lucky_coin",
		"name": "Lucky Coin",
		"name_ko": "행운의 동전",
		"type": "DUEL",
		"rarity": "COMMON",
		"price": 9000,
		"desc": "결투 점수 +1.",
		"desc_en": "+1 to your duel score.",
	},
	"loaded_dice": {
		"id": "loaded_dice",
		"icon": "loaded_dice",
		"name": "Loaded Dice",
		"name_ko": "조작된 주사위",
		"type": "DUEL",
		"rarity": "COMMON",
		"price": 9000,
		"desc": "결투 주사위 1·2가 4로 바뀌어요. 큰 실수가 줄어요.",
		"desc_en": "Your duel die never shows 1 or 2: those become 4.",
	},
	"bribed_judge": {
		"id": "bribed_judge",
		"icon": "bribed_judge",
		"name": "Bribed Judge",
		"name_ko": "매수한 판사",
		"type": "DUEL",
		"rarity": "COMMON",
		"price": 8000,
		"desc": "결투가 동점이면 내가 이기고, 합의금 +$10,000.",
		"desc_en": "You win every duel tie and pocket +$10,000.",
	},
	"protection_racket": {
		"id": "protection_racket",
		"icon": "protection_racket",
		"name": "Protection Racket",
		"name_ko": "보호세 수금원",
		"type": "ECONOMY",
		"rarity": "COMMON",
		"price": 10000,
		"desc": "술집을 혼자 차지하면 그 판돈의 15%를 더 받아요 ($3,000~$12,000).",
		"desc_en": "Take a venue alone: +15% of its money on top ($3,000-$12,000).",
	},
	"bootleg_truck": {
		"id": "bootleg_truck",
		"icon": "bootleg_truck",
		"name": "Bootleg Truck",
		"name_ko": "밀주 트럭",
		"type": "ECONOMY",
		"rarity": "COMMON",
		"price": 8000,
		"desc": "한 푼도 못 번 라운드 끝에 +$5,000.",
		"desc_en": "+$5,000 at the end of any round you earned nothing.",
	},
	"informant": {
		"id": "informant",
		"icon": "informant",
		"name": "The Informant",
		"name_ko": "비밀 정보원",
		"type": "INFO",
		"rarity": "UNCOMMON",
		"price": 12000,
		"desc": "카드를 고르기 전에 라이벌 한 명이 갈 술집을 알려 줘요.",
		"desc_en": "Before you pick a card, learn where one rival is going.",
	},
	"swiss_account": {
		"id": "swiss_account",
		"icon": "swiss_account",
		"name": "Swiss Account",
		"name_ko": "스위스 비밀계좌",
		"type": "ECONOMY",
		"rarity": "UNCOMMON",
		"price": 15000,
		"desc": "라운드가 끝날 때 현금의 5% 이자 (최대 $4,000). 그 사이 암시장에서 돈을 쓰면 이자 없음.",
		"desc_en": "5% interest on your cash each round (max $4,000), unless you spent at the Black Market since the last payout.",
	},
	"black_ledger": {
		"id": "black_ledger",
		"icon": "black_ledger",
		"name": "Black Ledger",
		"name_ko": "검은 장부",
		"type": "ECONOMY",
		"rarity": "UNCOMMON",
		"price": 10000,
		"desc": "내가 낀 협상이 합의로 끝나면 +$10,000.",
		"desc_en": "+$10,000 whenever a negotiation you are in ends in a deal.",
	},
	"dirty_cop": {
		"id": "dirty_cop",
		"icon": "dirty_cop",
		"name": "Dirty Cop",
		"name_ko": "부패한 경관",
		"type": "ECONOMY",
		"rarity": "UNCOMMON",
		"price": 14000,
		"desc": "내 경찰 카드가 허탕(도박꾼 없음)이면 그 판돈의 25%를 챙겨요 ($5,000 단위, 최대 $20,000).",
		"desc_en": "When your police card finds no gamblers, take 25% of that venue's money ($5,000 steps, max $20,000).",
	},
	"corrupt_chief": {
		"id": "corrupt_chief",
		"icon": "corrupt_chief",
		"name": "Corrupt Chief",
		"name_ko": "부패 서장",
		"type": "SYNERGY",
		"rarity": "UNCOMMON",
		"price": 14000,
		"desc": "내 경찰 카드 눈 +1. 단속에 성공하면 +$10,000, 쫓아낸 도박꾼이 한 명 더 있을 때마다 +$5,000.",
		"desc_en": "Your police cards get +1. A successful raid pays +$10,000, plus $5,000 per extra gambler busted.",
	},
	"hot_hand": {
		"id": "hot_hand",
		"icon": "hot_hand",
		"name": "Hot Hand",
		"name_ko": "뜨거운 손",
		"type": "SYNERGY",
		"rarity": "UNCOMMON",
		"price": 12000,
		"desc": "돈을 번 라운드가 이어지면 라운드 끝 보너스가 +$2,000씩 커져요 (최대 $8,000). 빈손이면 처음부터.",
		"desc_en": "Each earning round in a row pays $2,000 more at round end (max $8,000). An empty round resets it.",
	},
	"high_roller": {
		"id": "high_roller",
		"icon": "high_roller",
		"name": "High Roller Ring",
		"name_ko": "하이롤러 반지",
		"type": "DUEL",
		"rarity": "RARE",
		"price": 14000,
		"desc": "판돈 $60,000 이상 결투 +2. $30,000 미만 결투 -1.",
		"desc_en": "+2 in duels for $60,000+ pots, -1 in duels under $30,000.",
	},
	"double_down": {
		"id": "double_down",
		"icon": "double_down",
		"name": "Double Down",
		"name_ko": "더블 다운",
		"type": "DUEL",
		"rarity": "RARE",
		"price": 14000,
		"desc": "결투에서 이기면 판돈의 50%를 더 받고 (최대 $25,000), 지면 $10,000을 잃어요.",
		"desc_en": "Win a duel: +50% of the pot (max $25,000). Lose one: pay $10,000.",
	},
	"blood_pact": {
		"id": "blood_pact",
		"icon": "challenger",
		"name": "Blood Pact",
		"name_ko": "피의 맹세",
		"type": "SYNERGY",
		"rarity": "RARE",
		"price": 12000,
		"desc": "결투에서 이길 때마다 결투 점수 +1이 쌓여요 (최대 +3). 협상을 수락하면 사라져요.",
		"desc_en": "Every duel win adds a lasting +1 to your duel score (max +3). Accepting a deal wipes it.",
	},
	"poker_face": {
		"id": "poker_face",
		"icon": "poker_face",
		"name": "Poker Face",
		"name_ko": "포커페이스",
		"type": "DUEL",
		"rarity": "RARE",
		"price": 14000,
		"desc": "상대가 나에게 결투를 걸면 그 결투 점수 +2. 내 제안을 거절하기가 무서워져요.",
		"desc_en": "+2 in any duel someone calls on you. Turning down your offers gets risky.",
	},
	"vendetta_contract": {
		"id": "vendetta_contract",
		"icon": "defender",
		"name": "Bounty Contract",
		"name_ko": "현상금 계약서",
		"type": "DUEL",
		"rarity": "RARE",
		"price": 12000,
		"desc": "1위를 결투로 이기거나 단속으로 쫓아내면 +$20,000. 원수에게 되갚을 때도 +$15,000.",
		"desc_en": "Beat the leader in a duel or bust them in a raid: +$20,000. Paying back your Vendetta rival: +$15,000 more.",
	},
	"syndicate_crest": {
		"id": "syndicate_crest",
		"icon": "syndicate_crest",
		"name": "Syndicate Crest",
		"name_ko": "신디케이트 문장",
		"type": "SYNERGY",
		"rarity": "LEGENDARY",
		"price": 20000,
		"desc": "라운드가 시작될 때 가진 유물 1개당 +$1,000 (최대 $3,000).",
		"desc_en": "At each round start, +$1,000 per relic you own (max $3,000).",
	},
	"golden_scale": {
		"id": "golden_scale",
		"icon": "golden_scale",
		"name": "Golden Scale",
		"name_ko": "황금 저울",
		"type": "SYNERGY",
		"rarity": "LEGENDARY",
		"price": 18000,
		"desc": "1위가 아닐 때 유물이 벌어 주는 돈 +30%. 라운드 시작에 1위보다 $40,000 이상 뒤져 있으면 +$4,000.",
		"desc_en": "While not in first, your relics pay +30%. Start a round $40,000+ behind the leader: +$4,000.",
	},
}

## 1920s Chicago Extra Headlines (table-wide round modifiers in Syndicate/Relic Mode, even rounds >= 2)
const HEADLINES := {
	"PROHIBITION_CRACKDOWN": {
		"id": "PROHIBITION_CRACKDOWN",
		"title_ko": "금주법 특별 단속령!",
		"title_en": "PROHIBITION CRACKDOWN!",
		"desc_ko": "이번 라운드 경찰 단속 성공 시 연방 압수 보너스 +$15,000 지급",
		"desc_en": "Successful police raids earn a +$15,000 federal seizure bonus this round.",
	},
	"JAZZ_GALA": {
		"id": "JAZZ_GALA",
		"title_ko": "비밀 파티 잭팟!",
		"title_en": "SPEAKEASY GALA JACKPOT!",
		"desc_ko": "최고 인기 술집에 즉시 잭팟 보너스 +$20,000 투하!",
		"desc_en": "An extra +$20,000 jackpot drops onto the headline venue right now!",
	},
	"BLACKOUT_REVERSE": {
		"id": "BLACKOUT_REVERSE",
		"title_ko": "암흑가의 대정전!",
		"title_en": "CHICAGO BLACKOUT!",
		"desc_ko": "이번 라운드는 카드 눈이 모두 뒤집혀요 (1↔6, 2↔5, 3↔4). 가장 약한 카드가 왕!",
		"desc_en": "Every card symbol is inverted this round (1↔6, 2↔5, 3↔4). Your worst card is king!",
	},
	"HIGH_STAKES_NIGHT": {
		"id": "HIGH_STAKES_NIGHT",
		"title_ko": "하이롤러의 밤!",
		"title_en": "HIGH STAKES NIGHT!",
		"desc_ko": "이번 라운드 모든 결투 승자에게 추가 상금 +$15,000!",
		"desc_en": "Every duel winner claims an extra +$15,000 side bounty this round!",
	},
	"SOLO_RUSH": {
		"id": "SOLO_RUSH",
		"title_ko": "빈집 털이의 밤!",
		"title_en": "SOLO RUSH NIGHT!",
		"desc_ko": "이번 라운드 술집을 혼자 차지하면 독점 보너스 +$10,000!",
		"desc_en": "Claiming any venue alone pays an extra +$10,000 bonus this round!",
	},
	"TAX_THE_BOSS": {
		"id": "TAX_THE_BOSS",
		"title_ko": "마피아 상납일!",
		"title_en": "SYNDICATE TRIBUTE DAY!",
		"desc_ko": "1위가 가진 돈의 10%($10,000~$30,000)가 판돈이 가장 적은 술집으로 넘어가요!",
		"desc_en": "The current #1 leader pays 10% of their cash ($10,000-$30,000) into the poorest venue's pot!",
	},
	"LAST_CALL": {
		"id": "LAST_CALL",
		"title_ko": "마지막 영업!",
		"title_en": "LAST CALL!",
		"desc_ko": "마지막 라운드! 모든 술집에 판돈 +$15,000가 쏟아져요. 뒤집을 기회!",
		"desc_en": "Final round! Every venue's pot grows by +$15,000. One last shot at the crown!",
	},
}
## LAST_CALL is not in the rotation: it always opens the final round.
const HEADLINE_ORDER := ["PROHIBITION_CRACKDOWN", "JAZZ_GALA", "BLACKOUT_REVERSE", "HIGH_STAKES_NIGHT", "SOLO_RUSH", "TAX_THE_BOSS"]

## Character signature passives (active in Relic/Syndicate Mode for living rivals)
const STARTER_RELICS := ["lucky_coin", "protection_racket", "informant"]
const REROLL_PRICE := 5000
const VENDETTA_BOUNTY := 10000
const BOSS_BOUNTY := 20000

## ---------------------------------------------------------------- Acts, Boss tricks & Ascension (Heat 0-10)
## 3-Act story arc in Syndicate/Relic Mode: ACT I (rounds 1-4), ACT II (5-8), ACT III (9+ / final).
## One rival is seeded as the Run Boss and uses signature cheats once active; defeating them pays Boss Bounty!
## Classic Mode and all 52 golden games never touch any of this.
const MAX_ASCENSION := 10
const BOSS_TRICK_ORDER := ["SHAKEDOWN", "HEIST", "RIGGED"]
const BOSS_TRICK_BY_NAME := {"Vito": "SHAKEDOWN", "Lola": "HEIST", "Mack": "RIGGED", "Dutch": "HEIST", "Rosie": "SHAKEDOWN", "Sal": "RIGGED", "Nico": "RIGGED"}
const BOSS_TRICKS := {
	"SHAKEDOWN": {
		"title_ko": "보스 상납 요구!", "title_en": "BOSS SHAKEDOWN!",
		"desc_ko": "보스가 1위의 돈을 뜯어 가요. 예고된 술집에서 보스를 꺾으면 최대 현상금!",
		"desc_en": "The Boss shakes down #1! Beat the Boss at the marked venue for the full bounty!",
	},
	"HEIST": {
		"title_ko": "보스 금고 강탈!", "title_en": "BOSS VAULT HEIST!",
		"desc_ko": "보스가 판돈이 가장 큰 술집에서 돈을 빼 가요. 예고된 술집에서 보스를 꺾으면 최대 현상금!",
		"desc_en": "The Boss skims the richest venue! Beat the Boss at the marked venue for the full bounty!",
	},
	"RIGGED": {
		"title_ko": "보스 조작된 판!", "title_en": "BOSS RIGGED TABLE!",
		"desc_ko": "이번 라운드 보스는 결투 점수 보너스를 받아요. 예고된 술집에서 보스를 꺾으면 최대 현상금!",
		"desc_en": "The Boss gains a duel score bonus this round. Beat them at the marked venue for the full bounty!",
	},
}
const ACT_INFO := {
	1: {"title_ko": "제1막 · 뒷골목", "title_en": "ACT I · BACK ALLEYS", "desc_ko": "보스 세력을 파악하고 초기 유물을 모으세요.", "desc_en": "Scout the Boss and assemble your opening relics."},
	2: {"title_ko": "제2막 · 시카고 루프", "title_en": "ACT II · THE LOOP", "desc_ko": "판돈이 커져요. 암시장 공작으로 손패를 키우세요.", "desc_en": "Stakes escalate. Upgrade your hand at the Black Market."},
	3: {"title_ko": "제3막 · 보스의 밤", "title_en": "ACT III · BOSS NIGHT", "desc_ko": "보스가 반칙을 쓰기 시작해요! 되받아치고 현상금을 챙기세요.", "desc_en": "The Boss starts cheating! Counter-strike for huge bounties."},
}
## v14: each step changes how the night plays, not only a number (rule / rivals / market / boss alternate).
const ASCENSION_INFO := [
	{"ko": "보스가 2막부터 반칙을 써요", "en": "Boss cheats starting in Act II"},
	{"ko": "라이벌의 협상이 날카로워져요", "en": "Rivals bargain like experts"},
	{"ko": "암시장 진열이 3칸으로 줄어요", "en": "The Black Market shows only 3 relics"},
	{"ko": "보스 결투 점수 +1 · 반칙 위력 ×1.5", "en": "Boss duel score +1 · tricks ×1.5"},
	{"ko": "보스가 $10,000를 쥐고 시작", "en": "Boss starts with +$10,000"},
	{"ko": "보스가 1막부터 반칙을 써요", "en": "Boss cheats starting in Act I"},
	{"ko": "시카고 호외가 매 라운드 발행", "en": "Chicago Extra every round"},
	{"ko": "라이벌 전원이 고수처럼 판단해요", "en": "Every rival thinks like an expert"},
	{"ko": "보스가 반칙 두 가지를 한꺼번에 써요", "en": "Boss fires 2 tricks per round"},
	{"ko": "보스 결투 점수 +2 · 반칙 위력 ×2", "en": "Boss duel score +2 · tricks ×2"},
]


static func ascension_params(level: int) -> Dictionary:
	var l := clampi(level, 0, MAX_ASCENSION)
	return {
		"level": l,
		"trick_start_act": 1 if l >= 6 else (2 if l >= 1 else 3),
		"duel_bonus": 2 if l >= 10 else (1 if l >= 4 else 0),
		"contraband_mult": 1.0,
		"strength": 2.0 if l >= 10 else (1.5 if l >= 4 else 1.0),
		"nego_sharp": l >= 2,
		"shelf": 3 if l >= 3 else 4,
		"rivals_hard": l >= 8,
		"boss_cash": 10000 if l >= 5 else 0,
		"headline_all": l >= 7,
		"tricks": 2 if l >= 9 else 1,
	}


static func has_boss(s: Dictionary) -> bool:
	return s.get("boss", null) is Dictionary and not (s["boss"] as Dictionary).is_empty()


static func boss_id(s: Dictionary) -> String:
	return str((s["boss"] as Dictionary).get("id", "")) if has_boss(s) else ""


static func act_for(s: Dictionary) -> int:
	var r := int(s.get("round", 1))
	var deck_n: int = (s["moneyDeck"] as Array).size() if s.get("moneyDeck", null) is Array else 999
	if r >= 9 or (r >= 2 and deck_n <= int(s.get("perRound", 5))):
		return 3
	return 2 if r >= 5 else 1


static func _pd(s: Dictionary, pid: String) -> Dictionary:
	for p in s.get("players", []):
		if str(p["id"]) == pid:
			return p
	return {}


static func init_boss(s: Dictionary, ascension: int = 0) -> void:
	s["ascension"] = clampi(ascension, 0, MAX_ASCENSION)
	s["act"] = 0
	s["bossDefeated"] = false
	var human: String = str(s.get("config", {}).get("humanPlayerId", ""))
	var pool: Array = []
	for p in s.get("players", []):
		if str(p["id"]) != human and not bool(p.get("isHuman", false)):
			pool.append(p)
	if pool.is_empty():
		return
	var seed_v: int = int(s.get("config", {}).get("seed", 0))
	var idx: int = absi(seed_v * 7 + 13) % pool.size()
	var bp: Dictionary = pool[idx]
	var primary: String = str(BOSS_TRICK_BY_NAME.get(str(bp.get("name", "")), BOSS_TRICK_ORDER[idx % BOSS_TRICK_ORDER.size()]))
	var secondary: String = BOSS_TRICK_ORDER[(BOSS_TRICK_ORDER.find(primary) + 1) % BOSS_TRICK_ORDER.size()]
	s["boss"] = {
		"id": str(bp["id"]),
		"name": str(bp.get("name", "")),
		"trick": primary,
		"trick2": secondary,
		"duelBonus": 0,
		"targetBarId": "",
		"bounty": BOSS_BOUNTY,
		"stunnedRounds": 0,
	}


static func boss_duel_bonus(s: Dictionary, pid: String) -> int:
	if not has_boss(s) or str((s["boss"] as Dictionary).get("id", "")) != pid:
		return 0
	return int((s["boss"] as Dictionary).get("duelBonus", 0))


static func _emit_raw(s: Dictionary, type: String, fields: Dictionary) -> Dictionary:
	s["seq"] = int(s.get("seq", 0)) + 1
	var ev := {"seq": s["seq"], "type": type, "round": s.get("round", 1)}
	for k in fields:
		ev[k] = fields[k]
	s["events"].append(ev)
	return ev


static func _richest_player(s: Dictionary, exclude_id: String) -> Dictionary:
	var best: Dictionary = {}
	for p in s.get("players", []):
		if str(p["id"]) == exclude_id:
			continue
		if best.is_empty() or int(p.get("money", 0)) > int(best.get("money", 0)):
			best = p
	return best


## A boss who already leads cannot simply run away with the game: the loot goes into the venue he telegraphed,
## where everyone can fight him for it. Money only moves, so INV-002 holds.
static func _boss_takes(s: Dictionary, boss_p: Dictionary, amount: int, from_bar: String = "") -> String:
	var rival: Dictionary = _richest_player(s, str(boss_p["id"]))
	if not rival.is_empty() and int(boss_p["money"]) > int(rival["money"]):
		var t_bar := str((s["boss"] as Dictionary).get("targetBarId", ""))
		for b in s.get("bars", []):
			if str(b["id"]) == t_bar and t_bar != from_bar:
				b["money"] = int(b["money"]) + amount
				_emit_raw(s, "MONEY_PLACED", {"barId": t_bar, "value": amount, "cardId": "BOSS_STASH_%d" % int(s.get("round", 1)), "extra": false})
				return t_bar
	boss_p["money"] = int(boss_p["money"]) + amount
	return ""


static func _apply_boss_trick(s: Dictionary, boss_pid: String, kind: String, strength: float) -> bool:
	var boss_p: Dictionary = _pd(s, boss_pid)
	if boss_p.is_empty():
		return false
	var def: Dictionary = BOSS_TRICKS[kind]
	var human: String = str(s.get("config", {}).get("humanPlayerId", ""))
	var step: int = 5000
	var fields := {"trick": kind, "bossId": boss_pid, "bossName": str(boss_p.get("name", "")), "victimId": "", "amount": 0, "barId": "", "bonus": 0,
		"title_ko": def["title_ko"], "title_en": def["title_en"], "desc_ko": def["desc_ko"], "desc_en": def["desc_en"]}
	if kind == "SHAKEDOWN":
		var victim: Dictionary = _richest_player(s, boss_pid)
		if victim.is_empty():
			return false
		var cap: int = int(floor((15000.0 if int(s.get("act", 1)) >= 3 else 10000.0) * strength / float(step))) * step
		var amt: int = mini(cap, int(floor(float(victim.get("money", 0)) * 0.20 / float(step))) * step)
		if amt < step:
			return false
		victim["money"] = int(victim["money"]) - amt
		fields["barId"] = _boss_takes(s, boss_p, amt)
		fields["victimId"] = str(victim["id"])
		fields["amount"] = amt
		_emit_raw(s, "BOSS_TRICK", fields)
		register_vendetta(s, str(victim["id"]), boss_pid)
		return true
	if kind == "HEIST":
		var target: Dictionary = {}
		for b in s.get("bars", []):
			if bool(b.get("active", false)) and (target.is_empty() or int(b.get("money", 0)) > int(target.get("money", 0))):
				target = b
		if target.is_empty() or int(target.get("money", 0)) < 35000:
			return false
		var cap2: int = int(floor(15000.0 * strength / float(step))) * step
		var amt2: int = mini(cap2, int(floor(float(target["money"]) * 0.15 / float(step))) * step)
		if amt2 < step:
			return false
		target["money"] = int(target["money"]) - amt2
		var stash := _boss_takes(s, boss_p, amt2, str(target["id"]))
		fields["amount"] = amt2
		fields["barId"] = str(target["id"])
		if stash == "":
			_emit_raw(s, "MONEY_AWARDED", {"playerId": boss_pid, "amount": amt2, "barId": str(target["id"])})
		_emit_raw(s, "BOSS_TRICK", fields)
		if human != "" and human != boss_pid:
			register_vendetta(s, human, boss_pid)
		return true
	fields["bonus"] = int((s["boss"] as Dictionary).get("duelBonus", 0))
	_emit_raw(s, "BOSS_TRICK", fields)
	return true


static func _pick_boss_target_bar(s: Dictionary, rnd: int) -> String:
	# v14: the boss only telegraphs a venue it holds a gambler card for, and its AI then plays there (ai.gd choose_card):
	# the telegraph is a promise, so meeting the boss there is a real decision (bounty vs risk), not a lottery.
	var bp: Dictionary = _pd(s, boss_id(s))
	var boss_bars := {}
	for cid in bp.get("hand", []):
		var c = s.get("cards", {}).get(cid, null)
		if c is Dictionary and str(c.get("type", "")) == "ZOCKER":
			boss_bars[str(c.get("barId", ""))] = true
	if boss_bars.is_empty() and not bp.is_empty():
		return ""          # no gambler card in hand: no promise this round (the tricks still run)
	var active: Array = []
	for b in s.get("bars", []):
		if bool(b.get("active", false)) and (boss_bars.is_empty() or boss_bars.has(str(b.get("id", "")))):
			active.append(b)
	if active.is_empty():
		return ""
	active.sort_custom(func(a, b): return int(a.get("money", 0)) > int(b.get("money", 0)))
	var pool_n := mini(2, active.size())
	var seed_v := int(s.get("config", {}).get("seed", 1))
	var idx := absi(seed_v * 13 + rnd * 17) % pool_n
	return str(active[idx].get("id", ""))


static func _boss_round_start(s: Dictionary) -> void:
	if not has_boss(s):
		return
	var prm := ascension_params(int(s.get("ascension", 0)))
	var boss: Dictionary = s["boss"]
	var bpid: String = str(boss["id"])
	var act := act_for(s)
	var rnd := int(s.get("round", 1))
	boss["duelBonus"] = 0
	boss["targetBarId"] = ""
	if rnd <= 1 and int(prm["boss_cash"]) > 0:
		_grant_bonus_cash(s, bpid, int(prm["boss_cash"]), "", "boss", "BOSS_STAKE")
	if int(s.get("act", 0)) != act:
		s["act"] = act
		var info: Dictionary = ACT_INFO[act]
		_emit_raw(s, "ACT_STARTED", {"act": act, "bossId": bpid, "bossName": str(boss.get("name", "")), "tricksActive": act >= int(prm["trick_start_act"]),
			"title_ko": info["title_ko"], "title_en": info["title_en"], "desc_ko": info["desc_ko"], "desc_en": info["desc_en"]})
	if act < int(prm["trick_start_act"]) or rnd < 2:
		return
	# If the boss was countered last round, skip this round's tricks (counter-play reward!)
	if int(boss.get("stunnedRounds", 0)) > 0:
		boss["stunnedRounds"] = int(boss["stunnedRounds"]) - 1
		return
	# Telegraph the boss's target venue and counter-play bounty before players pick cards
	var t_bar := _pick_boss_target_bar(s, rnd)
	var raw_bounty := BOSS_BOUNTY + (10000 if act >= 3 else 0)
	var bounty := mini(35000, raw_bounty)
	boss["targetBarId"] = t_bar
	boss["bounty"] = bounty
	if t_bar != "":
		_emit_raw(s, "BOSS_TELEGRAPH", {
			"bossId": bpid,
			"bossName": str(boss.get("name", "")),
			"barId": t_bar,
			"bounty": bounty,
			"title_ko": "보스 표적 예고",
			"title_en": "Boss Target Telegraph",
		})
	var kinds: Array = [str(boss["trick"])]
	if int(prm["tricks"]) >= 2:
		kinds.append(str(boss["trick2"]))
	var rigged := kinds.has("RIGGED")
	boss["duelBonus"] = int(prm["duel_bonus"]) + (1 if rigged else 0)
	for k in kinds:
		_apply_boss_trick(s, bpid, str(k), float(prm["strength"]))


## Golden Scale: +50% on what your relics pay, but only while someone else leads (ties for first count as leading).
static func golden_scale_mult(s: Dictionary, pid: String) -> float:
	if not has_relic(s, pid, "golden_scale"):
		return 1.0
	var mine := get_player_money(s, pid)
	for p in s.get("players", []):
		if str(p.get("id", "")) != pid and int(p.get("money", 0)) > mine:
			return 1.0 + GOLDEN_SCALE_BONUS
	return 1.0


## Effective die symbol for a played card: Chicago Blackout inverts it first, then Corrupt Chief adds +1 to raids (max 6).
## The UI should also call this to show the real value of hand cards.
static func effective_play_symbol(s: Dictionary, pid: String, card_type: String, base_sym: int) -> int:
	if not is_relic_mode(s):
		return base_sym
	var sym := base_sym
	if active_headline_id(s) == "BLACKOUT_REVERSE":
		sym = 7 - clampi(sym, 1, 6)
	if card_type == "RAZZIA" and has_relic(s, pid, "corrupt_chief"):
		sym = mini(6, sym + CHIEF_RAID_PIPS)
	return sym


static func all_relic_ids() -> Array:
	return RELICS.keys()


## The relics this game can see: all of them, or the demo's set (config "relicPool", ui/demo.gd). The shop, the AI
## buyers and buy_relic all read it, so a relic outside the pool never appears in that game.
static func relic_pool(s: Dictionary) -> Array:
	var cfg_pool = s.get("config", {}).get("relicPool", null)
	if cfg_pool is Array and not (cfg_pool as Array).is_empty():
		var out: Array = []
		for id in cfg_pool:
			if RELICS.has(str(id)):
				out.append(str(id))
		if not out.is_empty():
			return out
	return all_relic_ids()


const BAR_DISPLAY_NAMES := {
	"COLIBRI": "THE RAINCHECK",
	"COTTON_CLUB": "SCARLET ALIBI",
	"HAVANA_BAR": "GREASED PALM",
	"THE_JUNGLE": "SNITCH GARDEN",
	"LINCOLNS": "VIOLET BLUFF",
	"JAZZ_HOUSE": "SMOKE & BRASS",
}


static func _bar_display_name(bar_id: String) -> String:
	return str(BAR_DISPLAY_NAMES.get(bar_id, bar_id))


## Single source of truth for relic display names across all UI screens.
static func display_name(relic_id: String, lang: String = "") -> String:
	var rdef: Dictionary = get_definition(relic_id)
	var use_en: bool = (lang == "en") if lang != "" else (preload("res://ui/settings.gd").language == "en")
	if relic_id == "momentum":
		return "Momentum" if use_en else "기세"
	if relic_id == "comeback":
		return "Comeback" if use_en else "재기의 한 방"
	if relic_id == "consolation":
		return "Saving Face" if use_en else "체면치레"
	if relic_id == "contraband":
		return "Forged Warrant" if use_en else "영장 위조"
	if rdef.is_empty():
		return relic_id
	return str(rdef.get("name" if use_en else "name_ko", rdef.get("name", relic_id)))


## Single source of truth for final asset valuation (cash + relic resale value = total).
## Used identically by Final Result modal, HUD, Flow LineChart, and Summary Per-Player table.
static func compute_final_assets(s: Dictionary, pid: String) -> Dictionary:
	var p: Dictionary = _pd(s, pid)
	var cur_money: int = int(p.get("money", 0)) if not p.is_empty() else 0
	var relic_val := 0
	if is_relic_mode(s):
		for r in get_player_relics(s, pid):
			relic_val += sell_price(str(r["id"]))
	var liquidated := str(s.get("phase", "")) == "GAME_OVER"
	if not liquidated:
		for ev in s.get("events", []):
			if str(ev.get("type", "")) == "RELIC_TRIGGERED" and str(ev.get("detail", "")) == "ASSET_LIQUIDATION" and str(ev.get("playerId", "")) == pid:
				liquidated = true
				break
	if liquidated:
		var cash_part := maxi(0, cur_money - relic_val)
		return {"cash": cash_part, "relic_value": cur_money - cash_part, "total": cur_money}
	return {"cash": cur_money, "relic_value": relic_val, "total": cur_money + relic_val}


static func get_definition(id: String) -> Dictionary:
	return RELICS.get(id, {})


static func is_relic_mode(s: Dictionary) -> bool:
	return s.has("relics") and (s["relics"] is Dictionary)


static func get_starter_choices() -> Array:
	var out: Array = []
	for id in STARTER_RELICS:
		if RELICS.has(id):
			out.append(RELICS[id].duplicate(true))
	return out


static func get_player_money(s: Dictionary, pid: String) -> int:
	for p in s.get("players", []):
		if p["id"] == pid:
			return int(p.get("money", 0))
	return 0


## v44: a link is written down only when one relic's effect is what the other one waits for or uses. Same type is no reason, and
## neither is "both add duel score". Left out on purpose: Corrupt Chief + Dirty Cop (one raid can only
## set off one of them) and Poker Face + Double Down (rivals fold instead of duelling, so the jackpot comes up less often).
## tests/momentum_test.gd plays every pair out and fails when a link does nothing.
##   pair -> [ko, en] : the sentence the market shows.  rules: "" both · "momentum" only with 기세
const RELIC_LINKS := {
	"black_ledger+blood_pact": {"ko": "합의할 때도 맹세가 쌓여요", "en": "Deals stack the pact too", "rules": "momentum"},
	"hot_hand+dirty_cop": {"ko": "허탕만 이어져도 기세가 올라요", "en": "Even empty raids in a row raise Momentum", "rules": "momentum"},
	"hot_hand+bootleg_truck": {"ko": "단속에 걸려도 지킨 기세를 50% 더 받아요", "en": "The truck saves Momentum that pays +50%", "rules": "momentum"},
	"corrupt_chief+vendetta_contract": {"ko": "1위를 덮치면 한 번에 둘 다 터져요", "en": "Raid the leader and both pay at once", "rules": ""},
	"high_roller+double_down": {"ko": "큰 판에서 +2로 이기고 50%를 더 받아요", "en": "+2 on the big pots that pay 50% more", "rules": ""},
	"blood_pact+double_down": {"ko": "이길수록 다음 결투가 유리해져 배당이 이어져요", "en": "Each win makes the next jackpot likelier", "rules": ""},
	"golden_scale+protection_racket": {"ko": "뒤질 때 보호세 +30%", "en": "Behind: protection money +30%", "rules": ""},
	"golden_scale+black_ledger": {"ko": "뒤질 때 합의 보상 +30%", "en": "Behind: ledger cash +30%", "rules": ""},
	"golden_scale+corrupt_chief": {"ko": "뒤질 때 단속 보상 +30%", "en": "Behind: raid bonus +30%", "rules": ""},
	"golden_scale+double_down": {"ko": "뒤질 때 결투 배당 +30%", "en": "Behind: duel jackpot +30%", "rules": ""},
	"golden_scale+vendetta_contract": {"ko": "1위를 잡으면 현상금 +30%", "en": "Take the leader: bounty +30%", "rules": ""},
	"informant+protection_racket": {"ko": "행선지를 알고 빈 술집을 골라요", "en": "Know where they go, pick the empty venue", "rules": ""},
	"informant+corrupt_chief": {"ko": "행선지를 알고 덮쳐요", "en": "Know where they go, then raid it", "rules": ""},
}


static func link_between(s: Dictionary, a: String, b: String) -> Dictionary:
	for key in ["%s+%s" % [a, b], "%s+%s" % [b, a]]:
		if RELIC_LINKS.has(key):
			var l: Dictionary = RELIC_LINKS[key]
			return l if str(l["rules"]) == "" or momentum_on(s) else {}
	return {}

## Signature relic build priorities per rival character so AI rivals build readable, counterable archetypes
const AI_RELIC_ARCHETYPES := {
	"Vito": ["corrupt_chief", "dirty_cop", "vendetta_contract", "poker_face", "bribed_judge", "lucky_coin"],
	"Lola": ["high_roller", "double_down", "bribed_judge", "swiss_account", "black_ledger", "lucky_coin"],
	"Mack": ["blood_pact", "lucky_coin", "loaded_dice", "vendetta_contract", "double_down", "high_roller"],
	"Dutch": ["protection_racket", "swiss_account", "bootleg_truck", "hot_hand", "syndicate_crest", "lucky_coin"],
	"Rosie": ["black_ledger", "poker_face", "protection_racket", "hot_hand", "swiss_account", "bribed_judge"],
	"Sal": ["informant", "vendetta_contract", "dirty_cop", "black_ledger", "corrupt_chief", "golden_scale"],
	"Nico": ["high_roller", "double_down", "blood_pact", "loaded_dice", "hot_hand", "lucky_coin"],
}


## Returns owned relic IDs that directly synergize with `candidate_id`.
static func synergy_partners_owned(s: Dictionary, pid: String, candidate_id: String) -> Array:
	var out: Array = []
	for r in get_player_relics(s, pid):
		if not link_between(s, candidate_id, str(r["id"])).is_empty():
			out.append(str(r["id"]))
	return out


## Relic counts per category (shown in the rival tooltip and used by the shop layout).
static func get_category_counts(s: Dictionary, pid: String) -> Dictionary:
	var counts := {"DUEL": 0, "ECONOMY": 0, "SYNERGY": 0, "INFO": 0}
	for r in get_player_relics(s, pid):
		var tp := str(r.get("type", "ECONOMY")).to_upper()
		counts[tp] = int(counts.get(tp, 0)) + 1
	return counts


## v14: one price for everyone. The 2-set discount and the back-alley underdog deal were retired (comeback help now
## lives in the comeback bonus, the street tip and the player's own relic choices). The flag stays for old callers.
static func effective_relic_price(_s: Dictionary, _pid: String, relic_id: String, _legacy_underdog: bool = false) -> Dictionary:
	var base_p: int = int(RELICS.get(relic_id, {}).get("price", 0))
	return {"base": base_p, "final": base_p, "discountPct": 0, "reason": ""}


## The four relics on sale are rolled once per round (and per reroll) and then stay put: buying one no longer
## reshuffles the shelf, and spending money can no longer talk the dealer into an underdog discount.
## Once you own a relic, one slot is always something that combos with your build.
static func _shop_offer(s: Dictionary, pid: String) -> Dictionary:
	var rnd: int = int(s.get("round", 1))
	var key := "%d_%d_%s" % [rnd, int(s.get("shopRerolls", 0)), pid]
	var cur = s.get("shopOffer", null)
	if cur is Dictionary and str(cur.get("key", "")) == key:
		return cur
	var deal_used: bool = cur is Dictionary and int(cur.get("round", -1)) == rnd and str(cur.get("pid", "")) == pid and bool(cur.get("dealUsed", false))

	# Private RNG stream: never touches s["rngState"], so card and dice results stay reproducible.
	var roll := {"rngState": (int(s.get("config", {}).get("seed", 0)) * 31 + rnd * 7919 + int(s.get("shopRerolls", 0)) * 104729 + 17) & 0xFFFFFFFF}
	var unowned: Array = []
	for id in relic_pool(s):
		if not has_relic(s, pid, id) and (rnd >= LEGENDARY_FROM_ROUND or str(RELICS[id]["rarity"]) != "LEGENDARY"):
			unowned.append(id)
	unowned = _weighted_order(roll, unowned)
	var ids: Array = []
	for id in unowned:
		if not synergy_partners_owned(s, pid, str(id)).is_empty():
			ids.append(id)
			break
	for id in unowned:
		if ids.size() >= int(ascension_params(int(s.get("ascension", 0)))["shelf"]):
			break
		if not ids.has(id):
			ids.append(id)
	if ids.is_empty():
		ids = relic_pool(s).slice(0, int(ascension_params(int(s.get("ascension", 0)))["shelf"]))

	var deal_id := ""
	var offer := {"key": key, "round": rnd, "pid": pid, "ids": ids, "dealId": deal_id, "dealUsed": deal_used}
	s["shopOffer"] = offer
	return offer


## Shelf order by rarity weight (Common 4 : Uncommon 3 : Rare 2 : Legendary 1), drawn without replacement.
static func _weighted_order(roll: Dictionary, ids: Array) -> Array:
	var pool: Array = Rng.shuffle(roll, ids)          # stable tie-break, then weighted picks
	var out: Array = []
	while not pool.is_empty():
		var total := 0
		for id in pool:
			total += int(RARITY_WEIGHT.get(str(RELICS[id]["rarity"]), 1))
		var r := Rng.rng_int(roll, 0, total - 1)
		for i in range(pool.size()):
			r -= int(RARITY_WEIGHT.get(str(RELICS[pool[i]]["rarity"]), 1))
			if r < 0:
				out.append(pool[i])
				pool.remove_at(i)
				break
	return out


## Old saves: a relic that no longer exists becomes its successor (or its resale value in cash). Idempotent.
static func migrate_retired_relics(s: Dictionary) -> Array:
	var notes: Array = []
	if not (s.get("relics", null) is Dictionary):
		return notes
	for pid in s["relics"].keys():
		var list: Array = s["relics"][pid]
		for old in RETIRED_RELICS:
			if not list.has(old):
				continue
			list.erase(old)
			var into := str(RETIRED_RELICS[old]["into"])
			if into != "" and RELICS.has(into) and not list.has(into):
				list.append(into)
				notes.append({"playerId": pid, "from": old, "to": into})
			else:
				var p: Dictionary = _pd(s, str(pid))
				if not p.is_empty():
					_vault_refund(s, p, str(pid), int(RETIRED_RELICS[old]["refund"]), false)
				notes.append({"playerId": pid, "from": old, "refund": int(RETIRED_RELICS[old]["refund"])})
	return notes


static func _underdog_slot_relic_id(_s: Dictionary, _pid: String) -> String:
	return ""          # v14: the underdog deal is retired


static func _select_shop_ids(s: Dictionary, pid: String) -> Array:
	return (_shop_offer(s, pid)["ids"] as Array).duplicate()


static func max_slots(s: Dictionary) -> int:
	return MAX_RELIC_SLOTS_3P if (s.get("players", []) as Array).size() == 3 else MAX_RELIC_SLOTS


static func slots_full(s: Dictionary, pid: String) -> bool:
	return get_player_relics(s, pid).size() >= max_slots(s)


static func can_afford(s: Dictionary, pid: String, relic_id: String) -> bool:
	if not RELICS.has(relic_id) or has_relic(s, pid, relic_id) or slots_full(s, pid):
		return false
	var is_ud: bool = (relic_id == _underdog_slot_relic_id(s, pid))
	var price: int = int(effective_relic_price(s, pid, relic_id, is_ud)["final"])
	return get_player_money(s, pid) >= price


static func can_afford_reroll(s: Dictionary, pid: String) -> bool:
	return get_player_money(s, pid) >= REROLL_PRICE


## Vault helpers: keep INV-002 money conservation and roundStartMoney delta exact in one place.
static func _vault_charge(s: Dictionary, p: Dictionary, pid: String, amount: int, is_shopping: bool = true) -> void:
	if is_shopping:
		if not (s.get("shopSpent", null) is Dictionary):
			s["shopSpent"] = {}
		s["shopSpent"][pid] = true        # Swiss Account pays no interest for this round
	p["money"] = int(p.get("money", 0)) - amount
	s["blackMarketVault"] = int(s.get("blackMarketVault", 0)) + amount
	if s.has("roundStartMoney") and s["roundStartMoney"] is Dictionary and s["roundStartMoney"].has(pid):
		s["roundStartMoney"][pid] = int(s["roundStartMoney"][pid]) - amount


static func _vault_refund(s: Dictionary, p: Dictionary, pid: String, amount: int, adjust_round_start: bool) -> void:
	p["money"] = int(p.get("money", 0)) + amount
	if adjust_round_start and s.has("roundStartMoney") and s["roundStartMoney"] is Dictionary and s["roundStartMoney"].has(pid):
		s["roundStartMoney"][pid] = int(s["roundStartMoney"][pid]) + amount
	var vault: int = int(s.get("blackMarketVault", 0))
	var from_vault: int = mini(vault, amount)
	s["blackMarketVault"] = vault - from_vault
	var minted: int = amount - from_vault
	if minted > 0:
		s["totalMoney"] = int(s.get("totalMoney", 0)) + minted


static func buy_relic(s: Dictionary, pid: String, relic_id: String) -> Dictionary:
	if not RELICS.has(relic_id) or not (relic_id in relic_pool(s)):
		return {"ok": false, "reason": "INVALID_RELIC"}
	if has_relic(s, pid, relic_id):
		return {"ok": false, "reason": "ALREADY_OWNED"}
	if slots_full(s, pid):
		return {"ok": false, "reason": "SLOTS_FULL", "slots": max_slots(s)}
	var def: Dictionary = RELICS[relic_id]
	var target_p: Dictionary = _pd(s, pid)
	if target_p.is_empty():
		return {"ok": false, "reason": "PLAYER_NOT_FOUND"}
	var is_ud: bool = bool(target_p.get("isHuman", false)) and (relic_id == _underdog_slot_relic_id(s, pid))
	var pinfo := effective_relic_price(s, pid, relic_id, is_ud)
	var price: int = int(pinfo["final"])
	if int(target_p.get("money", 0)) < price:
		return {"ok": false, "reason": "INSUFFICIENT_FUNDS"}

	_vault_charge(s, target_p, pid, price)
	add_relic(s, pid, relic_id)
	if is_ud:
		_shop_offer(s, pid)["dealUsed"] = true    # one back-alley deal per round

	var ev := _emit_raw(s, "RELIC_PURCHASED", {
		"playerId": pid, "relicId": relic_id, "price": price, "remainingMoney": target_p["money"],
	})
	return {"ok": true, "event": ev, "price": price}


## One resale value for selling and final liquidation, so last-round sell-offs gain nothing
## and the lowest shop price (35% off) can never be flipped for profit.
static func sell_price(relic_id: String) -> int:
	if not RELICS.has(relic_id):
		return 0
	var p: int = int(RELICS[relic_id].get("price", 0))
	return maxi(1000, int(round(float(p) * RELIC_RESALE_RATIO / 1000.0)) * 1000)


## Player-facing text for every "reason" returned by buy / sell / swap / reroll / contraband.
static func reason_text(reason: String, lang: String = "", slots: int = MAX_RELIC_SLOTS) -> String:
	var use_en: bool = (lang == "en") if lang != "" else (preload("res://ui/settings.gd").language == "en")
	match reason:
		"SLOTS_FULL":
			return ("Relic slots are full (%d/%d). Sell one to make room." if use_en else "유물 칸이 가득 찼어요 (%d/%d). 하나를 팔아야 새 유물을 살 수 있어요.") % [slots, slots]
		"INSUFFICIENT_FUNDS":
			return "Not enough cash." if use_en else "현금이 모자라요."
		"ALREADY_OWNED":
			return "You already own this relic." if use_en else "이미 가진 유물이에요."
		"NOT_OWNED":
			return "You don't own this relic." if use_en else "가지고 있지 않은 유물이에요."
		"UNAVAILABLE", "NO_TARGET":
			return "This job isn't available right now." if use_en else "지금은 쓸 수 없는 공작이에요."
	return "That can't be done right now." if use_en else "지금은 할 수 없어요."


## Everything the swap dialog needs: what each owned relic sells for and what the trade costs after the sale.
static func get_swap_options(s: Dictionary, pid: String, buy_id: String) -> Array:
	var out: Array = []
	for r in get_player_relics(s, pid):
		var rid := str(r["id"])
		var price := _price_after_selling(s, pid, rid, buy_id)
		var refund := sell_price(rid)
		out.append({"id": rid, "refund": refund, "price": price, "netCost": price - refund, "canSwap": get_player_money(s, pid) + refund >= price})
	return out


## Selling an Economy relic can break the 15% set discount, so the price is computed without it.
static func _price_after_selling(s: Dictionary, pid: String, sell_id: String, buy_id: String) -> int:
	var list: Array = s["relics"][pid]
	var at := list.find(sell_id)
	var is_ud: bool = bool(_pd(s, pid).get("isHuman", false)) and buy_id == _underdog_slot_relic_id(s, pid)
	if at >= 0:
		list.remove_at(at)
	var price: int = int(effective_relic_price(s, pid, buy_id, is_ud)["final"])
	if at >= 0:
		list.insert(at, sell_id)
	return price


## Sell one relic and buy another in a single step. Nothing changes unless the whole trade is possible.
static func swap_relic(s: Dictionary, pid: String, sell_id: String, buy_id: String) -> Dictionary:
	if not RELICS.has(buy_id):
		return {"ok": false, "reason": "INVALID_RELIC"}
	if not has_relic(s, pid, sell_id):
		return {"ok": false, "reason": "NOT_OWNED"}
	if has_relic(s, pid, buy_id):
		return {"ok": false, "reason": "ALREADY_OWNED"}
	if get_player_money(s, pid) + sell_price(sell_id) < _price_after_selling(s, pid, sell_id, buy_id):
		return {"ok": false, "reason": "INSUFFICIENT_FUNDS"}
	var sold := sell_relic(s, pid, sell_id)
	var bought := buy_relic(s, pid, buy_id)
	return {"ok": bool(bought.get("ok", false)), "reason": str(bought.get("reason", "")), "refund": sold["refund"], "price": bought.get("price", 0)}


static func sell_relic(s: Dictionary, pid: String, relic_id: String) -> Dictionary:
	if not has_relic(s, pid, relic_id):
		return {"ok": false, "reason": "NOT_OWNED"}
	var target_p: Dictionary = _pd(s, pid)
	if target_p.is_empty():
		return {"ok": false, "reason": "PLAYER_NOT_FOUND"}
	var refund: int = sell_price(relic_id)
	var list: Array = s["relics"][pid]
	list.erase(relic_id)
	_vault_refund(s, target_p, pid, refund, true)
	var ev := _emit_raw(s, "RELIC_SOLD", {
		"playerId": pid, "relicId": relic_id, "refund": refund, "remainingMoney": target_p["money"],
	})
	return {"ok": true, "event": ev, "refund": refund}


## Liquidate all owned relics at resale value at game end. Late purchases now cost real score (INV-002 safe).
static func liquidate_relics_at_game_end(s: Dictionary) -> Array:
	var events: Array = []
	if not is_relic_mode(s):
		return events
	for p in s.get("players", []):
		var pid: String = str(p["id"])
		var owned: Array = get_player_relics(s, pid)
		var total_val := 0
		for r in owned:
			total_val += sell_price(str(r["id"]))
		if total_val > 0:
			_vault_refund(s, p, pid, total_val, false)
			_emit_raw(s, "MONEY_AWARDED", {"playerId": pid, "amount": total_val, "barId": ""})
			events.append(_emit_relic(s, pid, "syndicate_crest", "ASSET_LIQUIDATION", total_val))
	return events


static func active_headline_id(s: Dictionary) -> String:
	var h = s.get("activeHeadline", null)
	if h is Dictionary:
		return str(h.get("id", ""))
	return ""


static func get_headline_def(hid: String) -> Dictionary:
	return HEADLINES.get(hid, {})


static func get_vendetta_target(s: Dictionary, pid: String) -> String:
	var vmap = s.get("vendettas", null)
	if vmap is Dictionary and vmap.has(pid) and vmap[pid] is Dictionary:
		return str(vmap[pid].get("target", ""))
	return ""


static func register_vendetta(s: Dictionary, victim_id: String, culprit_id: String) -> void:
	if not is_relic_mode(s) or victim_id == "" or culprit_id == "" or victim_id == culprit_id:
		return
	if not s.has("vendettas") or not (s["vendettas"] is Dictionary):
		s["vendettas"] = {}
	s["vendettas"][victim_id] = {"target": culprit_id, "ttl": 2}
	s["seq"] = int(s.get("seq", 0)) + 1
	s["events"].append({
		"seq": s["seq"], "type": "VENDETTA_SET", "round": s.get("round", 1),
		"victimId": victim_id, "targetId": culprit_id,
	})


static func get_blood_pact_stacks(s: Dictionary, pid: String) -> int:
	var bm = s.get("bloodPactStacks", null)
	if bm is Dictionary:
		return int(bm.get(pid, 0))
	return 0


static func _grant_bonus_cash(s: Dictionary, pid: String, amount: int, bar_id: String, relic_id: String, detail: String, apply_scale: bool = true) -> Dictionary:
	if amount <= 0:
		return {}
	var p: Dictionary = _pd(s, pid)
	if p.is_empty():
		return {}
	var final_amt := amount
	var idle: bool = momentum_on(s) and detail in ["INTEREST_AWARDED", "DIVIDEND_AWARDED", "SCALE_CATCH_UP"]
	if apply_scale and RELICS.has(relic_id) and has_relic(s, pid, "golden_scale"):    # relic income only (not headlines or bounties)
		var mult := golden_scale_mult(s, pid)
		final_amt = maxi(amount, int(round(float(amount) * mult / 1000.0)) * 1000)
	if idle:
		var idle_paid: Dictionary = s["momentum"].get("idle", {})
		final_amt = mini(final_amt, IDLE_CAP - int(idle_paid.get(pid, 0)))
		if final_amt <= 0:
			return {}
		idle_paid[pid] = int(idle_paid.get(pid, 0)) + final_amt
		s["momentum"]["idle"] = idle_paid
	p["money"] = int(p.get("money", 0)) + final_amt
	s["totalMoney"] = int(s.get("totalMoney", 0)) + final_amt
	_emit_raw(s, "MONEY_AWARDED", {"playerId": pid, "amount": final_amt, "barId": bar_id})
	return _emit_relic(s, pid, relic_id, detail, final_amt, bar_id)


static func _check_boss_takedown(s: Dictionary, winner_id: String, loser_id: String, bar_id: String) -> void:
	if not is_relic_mode(s) or not has_boss(s):
		return
	if loser_id != boss_id(s) or winner_id == "" or winner_id == loser_id:
		return
	var prm := ascension_params(int(s.get("ascension", 0)))
	if int(s.get("act", 1)) < int(prm["trick_start_act"]):
		return
	var boss: Dictionary = s["boss"]
	var is_counter := (bar_id != "" and bar_id == str(boss.get("targetBarId", "")))
	var pay := int(boss.get("bounty", BOSS_BOUNTY)) if is_counter else BOSS_TAKEDOWN_CASH
	s["bossDefeated"] = true
	_grant_bonus_cash(s, winner_id, pay, bar_id, "boss_bounty", "BOSS_COUNTER" if is_counter else "BOSS_TAKEDOWN")
	if is_counter:
		boss["targetBarId"] = ""
		boss["stunnedRounds"] = 1
		_emit_raw(s, "BOSS_COUNTERED", {
			"winnerId": winner_id,
			"bossId": loser_id,
			"bossName": str(boss.get("name", "")),
			"barId": bar_id,
			"bounty": pay,
		})


static func _check_vendetta_bounty(s: Dictionary, winner_id: String, loser_id: String, bar_id: String) -> void:
	if not is_relic_mode(s) or winner_id == "" or loser_id == "" or winner_id == loser_id:
		return
	var w_target := get_vendetta_target(s, winner_id)
	# Revenge only: the bounty goes to the player who was wronged, never to a repeat aggressor.
	if w_target != loser_id:
		return
	_grant_bonus_cash(s, winner_id, VENDETTA_BOUNTY, bar_id, "vendetta", "VENDETTA_BOUNTY")
	if has_relic(s, winner_id, "vendetta_contract"):
		_grant_bonus_cash(s, winner_id, VENDETTA_CONTRACT_CASH, bar_id, "vendetta_contract", "VENDETTA_BOUNTY")
	if s.has("vendettas") and s["vendettas"] is Dictionary:
		s["vendettas"].erase(winner_id)


## Bounty Contract: taking down whoever holds the most money (not yourself) pays. Checked before the pot moves.
static func _check_leader_contract(s: Dictionary, winner_id: String, loser_id: String, bar_id: String) -> void:
	if winner_id == "" or loser_id == "" or winner_id == loser_id or not has_relic(s, winner_id, "vendetta_contract"):
		return
	var top_id := ""
	var top_m := -1
	for p in s.get("players", []):
		var pid := str(p.get("id", ""))
		if pid != winner_id and int(p.get("money", 0)) > top_m:
			top_m = int(p.get("money", 0))
			top_id = pid
	if top_id == loser_id and top_m > get_player_money(s, winner_id):
		_grant_bonus_cash(s, winner_id, CONTRACT_LEADER_CASH, bar_id, "vendetta_contract", "LEADER_BOUNTY")


static func handle_raid_success(s: Dictionary, bar: Dictionary, razzia_pids: Array, shut_out_pids: Array) -> void:
	if not is_relic_mode(s):
		return
	var bar_id: String = str(bar.get("id", ""))
	var is_crackdown: bool = active_headline_id(s) == "PROHIBITION_CRACKDOWN"
	if momentum_on(s):
		for sp in shut_out_pids:
			momentum_note(s, str(sp), "BUST")
			_truck_getaway(s, str(sp), bar)
		for rp in razzia_pids:
			momentum_note(s, str(rp), "RAID")
	for rpid_v in razzia_pids:
		var rpid := str(rpid_v)
		for pc in s.get("playedCards", []):
			var fid := str(pc.get("cardId", ""))
			if str(pc.get("playerId", "")) == rpid and s.get("forgedWarrants", null) is Dictionary and str(s["forgedWarrants"].get(fid, "")) == rpid:
				s["forgedWarrants"].erase(fid)
				_grant_bonus_cash(s, rpid, FORGED_WARRANT_CASH, bar_id, "contraband", "FORGED_WARRANT", false)
		if has_relic(s, rpid, "corrupt_chief"):
			# +$10,000, and $5,000 for each gambler beyond the first (v11 paid $5,000 for every one once 2+ were busted)
			var bonus := 10000 + maxi(0, shut_out_pids.size() - 1) * 5000
			_grant_bonus_cash(s, rpid, bonus, bar_id, "corrupt_chief", "RAID_SEIZURE_BONUS")
		var busted_leader := false
		for spid_c in shut_out_pids:
			if not busted_leader:
				var before := get_player_money(s, rpid)
				_check_leader_contract(s, rpid, str(spid_c), bar_id)
				busted_leader = get_player_money(s, rpid) != before
		if is_crackdown:
			_grant_bonus_cash(s, rpid, 15000, bar_id, "headline", "HEADLINE_CRACKDOWN")
		for spid_v in shut_out_pids:
			_check_vendetta_bounty(s, rpid, str(spid_v), bar_id)
			_check_boss_takedown(s, rpid, str(spid_v), bar_id)
	for spid_v in shut_out_pids:
		var spid := str(spid_v)
		if not razzia_pids.is_empty():
			register_vendetta(s, spid, str(razzia_pids[0]))


static func handle_deal_outcome(s: Dictionary, claimant_ids: Array, bar_id: String, shares: Dictionary = {}) -> void:
	if not is_relic_mode(s):
		return
	for pid_v in claimant_ids:
		var pid := str(pid_v)
		if has_relic(s, pid, "black_ledger"):
			_grant_bonus_cash(s, pid, LEDGER_CASH, bar_id, "black_ledger", "DEAL_KICKBACK")
		var on_v44 := momentum_on(s)
		var worth := int(shares.get(pid, 1)) > 0          # signing away your whole share is not a success
		if on_v44 and worth:
			momentum_note(s, pid, "DEAL")
		if on_v44 and has_relic(s, pid, "black_ledger") and has_relic(s, pid, "blood_pact"):
			if worth:
				_stack_pact(s, pid, bar_id)          # the ledger writes the deal into the pact
			continue
		# Blood Pact resets stacks if you accept a peaceful deal
		if has_relic(s, pid, "blood_pact") and s.has("bloodPactStacks") and s["bloodPactStacks"] is Dictionary:
			if int(s["bloodPactStacks"].get(pid, 0)) > 0:
				s["bloodPactStacks"][pid] = 0
				_emit_relic(s, pid, "blood_pact", "STACKS_RESET", 0, bar_id)


static func _stack_pact(s: Dictionary, pid: String, bar_id: String) -> void:
	if not (s.get("bloodPactStacks", null) is Dictionary):
		s["bloodPactStacks"] = {}
	var cur := mini(3, int(s["bloodPactStacks"].get(pid, 0)) + 1)
	s["bloodPactStacks"][pid] = cur
	_emit_relic(s, pid, "blood_pact", "STACK_GAINED", cur, bar_id)


static func handle_duel_outcome(s: Dictionary, winner_id: String, loser_id: String, bar_id: String, _winner_roll: int, pot_val: int = 0) -> void:
	if not is_relic_mode(s):
		return
	if has_relic(s, winner_id, "blood_pact"):
		_stack_pact(s, winner_id, bar_id)
	if momentum_on(s):
		momentum_note(s, winner_id, "DUEL")
		momentum_note(s, loser_id, "LOST")
		if has_relic(s, loser_id, "blood_pact") and has_relic(s, loser_id, "black_ledger") and get_blood_pact_stacks(s, loser_id) > 0:
			s["bloodPactStacks"][loser_id] = 0          # the price of a pact that deals can feed: one lost duel ends it
			_emit_relic(s, loser_id, "blood_pact", "STACKS_RESET", 0, bar_id)
	_check_leader_contract(s, winner_id, loser_id, bar_id)
	if has_relic(s, winner_id, "double_down") and pot_val > 0:
		var dd_bonus: int = mini(DOUBLE_DOWN_CAP, int(round(float(pot_val) * DOUBLE_DOWN_RATE / 1000.0)) * 1000)
		if dd_bonus >= 1000:
			_grant_bonus_cash(s, winner_id, dd_bonus, bar_id, "double_down", "DOUBLE_DOWN_JACKPOT")
	if has_relic(s, loser_id, "double_down"):
		var lp: Dictionary = _pd(s, loser_id)
		var cost: int = mini(DOUBLE_DOWN_LOSS, int(lp.get("money", 0)))
		if cost > 0:
			_vault_charge(s, lp, loser_id, cost, false)          # the house keeps the lost bet (money stays accounted for)
			_emit_relic(s, loser_id, "double_down", "DOUBLE_DOWN_LOSS", -cost, bar_id)
	if active_headline_id(s) == "HIGH_STAKES_NIGHT":
		_grant_bonus_cash(s, winner_id, 15000, bar_id, "headline", "HEADLINE_HIGH_STAKES")
	_check_vendetta_bounty(s, winner_id, loser_id, bar_id)
	_check_boss_takedown(s, winner_id, loser_id, bar_id)
	register_vendetta(s, loser_id, winner_id)


## Simulated full-game value of each relic in thousands; only HARD rivals shop by raw strength.
const RELIC_POWER := {
	# v12: (single-relic win share - no-relic win share) x 5, from tools/relic_sim.gd (5 players, 400 paired games each)
	"lucky_coin": 31, "loaded_dice": 24, "bribed_judge": 20, "protection_racket": 23, "bootleg_truck": 19,
	"informant": 9, "swiss_account": 26, "black_ledger": 13, "dirty_cop": 19, "corrupt_chief": 24, "hot_hand": 12,          # hot_hand and bootleg_truck: v44 (momentum rules)
	"high_roller": 35, "double_down": 20, "blood_pact": 26, "poker_face": 25, "vendetta_contract": 15,
	"syndicate_crest": 15, "golden_scale": 12,
}


static func _ai_buy_relics(s: Dictionary) -> void:
	var rnd: int = int(s.get("round", 1))
	if rnd < 2:
		return
	var asc: int = int(s.get("ascension", 0))
	var cfg_diff: String = str(s.get("config", {}).get("aiDifficulty", "NORMAL")).to_upper()
	var seed_v: int = int(s.get("config", {}).get("seed", 0))
	var players: Array = s.get("players", [])
	if players.is_empty():
		return
	var human_id: String = str(s.get("config", {}).get("humanPlayerId", "P1"))
	var human_relics_n: int = get_player_relics(s, human_id).size()
	var run_boss_id: String = boss_id(s)

	# Build shopping order: Run Boss first (if active), then rotated seats so every rival gets fair turns
	var order: Array = []
	var n := players.size()
	var rot := absi(seed_v + rnd * 5) % n
	for i in range(n):
		var p: Dictionary = players[(rot + i) % n]
		if bool(p.get("isHuman", false)):
			continue
		if str(p["id"]) == run_boss_id:
			order.push_front(p)
		else:
			order.append(p)

	var max_buyers_this_round := 1 if (cfg_diff == "EASY" and asc == 0) else 2
	if cfg_diff != "EASY" and human_relics_n >= 3:
		max_buyers_this_round = 3
	if cfg_diff == "HARD":
		max_buyers_this_round = n
	var bought_total := 0
	for p in order:
		if bought_total >= max_buyers_this_round:
			break
		var pid: String = str(p["id"])
		if pid in s.get("noShop", []):
			continue          # balance simulations: a seat whose relics are fixed by the experiment
		var seat_diff: String = str(p.get("aiDifficulty", cfg_diff)).to_upper()
		var is_boss_p: bool = (pid == run_boss_id and run_boss_id != "")

		# Per-difficulty cadence & fair relic cap so Easy stays welcoming while Hard/High Heat scales smoothly
		var cap := 2
		var reserve := 12000
		var allow_round := (rnd % 2 == 0)
		var allow_finishers := false
		if seat_diff == "EASY" and not is_boss_p and asc < 3:
			cap = 1
			reserve = 15000
			allow_round = (rnd in [4, 8])
		elif seat_diff == "HARD" or asc >= 4 or is_boss_p:
			cap = clampi(human_relics_n, 4 if (asc >= 6 or is_boss_p) else 3, MAX_RELIC_SLOTS)
			reserve = 10000
			allow_round = true
			allow_finishers = true
			if seat_diff == "HARD":
				cap = MAX_RELIC_SLOTS
				reserve = 3000
		else:
			# NORMAL: pace gently with the human's own relic momentum (2 to 4)
			cap = clampi(human_relics_n, 2, 4)
			reserve = 12000
			allow_round = (rnd % 2 == 0) or (human_relics_n >= 3 and rnd >= 3)
			if n == 3:
				# Only two rivals to stop the human over 15 rounds: they shop every round, up to the same slot limit
				cap = MAX_RELIC_SLOTS
				reserve = 6000
				allow_round = true

		if not allow_round:
			continue
		var owned_list: Array = get_player_relics(s, pid)
		if owned_list.size() >= mini(cap, max_slots(s)):
			continue
		var cur_m: int = int(p.get("money", 0))
		if cur_m < reserve + 7000:
			continue

		# Build character-archetype candidate list and score by archetype fit + synergy + 2-set completion
		var pname: String = str(p.get("name", ""))
		var prefs: Array = AI_RELIC_ARCHETYPES.get(pname, ["lucky_coin", "protection_racket", "loaded_dice", "bribed_judge", "black_ledger", "bootleg_truck"])
		if seat_diff == "HARD":
			# Keep the character's signature picks first, then consider everything else on the market
			prefs = prefs.duplicate()
			for extra_id in RELIC_POWER:
				if not prefs.has(extra_id):
					prefs.append(extra_id)
		var best_rid := ""
		var best_score := -1.0
		for i in range(prefs.size()):
			var rid: String = str(prefs[i])
			if rid == "informant" or has_relic(s, pid, rid) or not (rid in relic_pool(s)):
				continue
			if not allow_finishers and rid in ["double_down", "golden_scale"]:
				continue
			var price: int = int(effective_relic_price(s, pid, rid, false)["final"])
			if cur_m - price < reserve:
				continue
			var sc := float(prefs.size() - i) * 2.0
			if seat_diff == "HARD" or (n == 3 and seat_diff == "NORMAL" and rnd >= 6):
				sc = (6.0 if i < 3 else 0.0) + float(RELIC_POWER.get(rid, 10)) * 0.6
			var partners := synergy_partners_owned(s, pid, rid)
			sc += float(partners.size()) * 5.5
			if sc > best_score:
				best_score = sc
				best_rid = rid

		if best_rid != "":
			var res := buy_relic(s, pid, best_rid)
			if res.get("ok", false):
				bought_total += 1


static func _trigger_round_headline(s: Dictionary) -> void:
	var rnd: int = int(s.get("round", 1))
	s["activeHeadline"] = null
	if bool(s.get("config", {}).get("noHeadlines", false)):
		return          # v15: a first Syndicate Run is played without Chicago Extras
	var all_rounds: bool = bool(ascension_params(int(s.get("ascension", 0)))["headline_all"])
	var is_last: bool = rnd >= 2 and s.get("moneyDeck", null) is Array and (s["moneyDeck"] as Array).size() <= int(s.get("perRound", 5))
	if rnd < 2 or ((rnd % 2) != 0 and not all_rounds and not is_last):
		return
	var seed_v: int = int(s.get("config", {}).get("seed", 0))
	var idx: int = absi(seed_v + ((rnd * 5) if all_rounds else ((rnd / 2) * 5))) % HEADLINE_ORDER.size()
	var hid: String = "LAST_CALL" if is_last else str(HEADLINE_ORDER[idx])
	var def: Dictionary = HEADLINES[hid].duplicate(true)
	var extra_bar_id := ""
	var taxed_pid := ""
	if hid == "JAZZ_GALA":
		var target_bar = null
		for b in s.get("bars", []):
			if bool(b.get("active", false)):
				if str(b.get("id", "")) == "JAZZ_HOUSE":
					target_bar = b
					break
				if target_bar == null or int(b.get("money", 0)) > int(target_bar.get("money", 0)):
					target_bar = b
		if target_bar != null:
			target_bar["money"] = int(target_bar.get("money", 0)) + 20000
			s["totalMoney"] = int(s.get("totalMoney", 0)) + 20000
			extra_bar_id = str(target_bar["id"])
			s["seq"] = int(s.get("seq", 0)) + 1
			s["events"].append({
				"seq": s["seq"], "type": "MONEY_PLACED", "round": rnd,
				"barId": extra_bar_id, "value": 20000, "cardId": "HEADLINE_GALA_%d" % rnd, "extra": false,
			})
	elif hid == "LAST_CALL":
		for b in s.get("bars", []):
			if bool(b.get("active", false)):
				b["money"] = int(b.get("money", 0)) + LAST_CALL_CASH
				s["totalMoney"] = int(s.get("totalMoney", 0)) + LAST_CALL_CASH
				_emit_raw(s, "MONEY_PLACED", {"barId": str(b["id"]), "value": LAST_CALL_CASH, "cardId": "HEADLINE_LAST_%s" % str(b["id"]), "extra": false})
	elif hid == "TAX_THE_BOSS":
		var richest = null
		for p in s.get("players", []):
			if richest == null or int(p.get("money", 0)) > int(richest.get("money", 0)):
				richest = p
		var poorest_bar = null
		for b in s.get("bars", []):
			if bool(b.get("active", false)):
				if poorest_bar == null or int(b.get("money", 0)) < int(poorest_bar.get("money", 0)):
					poorest_bar = b
		if richest != null and poorest_bar != null and int(richest.get("money", 0)) >= 10000:
			var tax: int = clampi(int(floor(float(richest["money"]) * 0.10 / 5000.0)) * 5000, 10000, 30000)
			richest["money"] = int(richest["money"]) - tax
			poorest_bar["money"] = int(poorest_bar["money"]) + tax
			extra_bar_id = str(poorest_bar["id"])
			taxed_pid = str(richest["id"])
			s["seq"] = int(s.get("seq", 0)) + 1
			s["events"].append({
				"seq": s["seq"], "type": "MONEY_PLACED", "round": rnd,
				"barId": extra_bar_id, "value": tax, "cardId": "HEADLINE_TAX_%d" % rnd, "extra": false,
			})
	def["barId"] = extra_bar_id
	def["taxedPlayerId"] = taxed_pid
	s["activeHeadline"] = def
	s["seq"] = int(s.get("seq", 0)) + 1
	s["events"].append({
		"seq": s["seq"], "type": "HEADLINE_ANNOUNCED", "round": rnd,
		"headlineId": hid, "title_ko": def["title_ko"], "title_en": def["title_en"],
		"desc_ko": def["desc_ko"], "desc_en": def["desc_en"],
		"barId": extra_bar_id, "taxedPlayerId": taxed_pid,
	})


static func reroll_shop(s: Dictionary, pid: String) -> Dictionary:
	var target_p: Dictionary = _pd(s, pid)
	if target_p.is_empty():
		return {"ok": false, "reason": "PLAYER_NOT_FOUND"}
	if int(target_p.get("money", 0)) < REROLL_PRICE:
		return {"ok": false, "reason": "INSUFFICIENT_FUNDS"}

	_vault_charge(s, target_p, pid, REROLL_PRICE)
	s["shopRerolls"] = int(s.get("shopRerolls", 0)) + 1
	var ev := _emit_raw(s, "SHOP_REROLLED", {"playerId": pid, "price": REROLL_PRICE, "remainingMoney": target_p["money"]})
	return {"ok": true, "event": ev, "remainingMoney": target_p["money"]}


static func get_shop_offerings(s: Dictionary, pid: String) -> Array:
	var offerings: Array = []
	var cur_m: int = get_player_money(s, pid)
	var selected_ids := _select_shop_ids(s, pid)
	var ud_id := _underdog_slot_relic_id(s, pid)
	var full := slots_full(s, pid)

	for id in selected_ids:
		var rid := str(id)
		var def: Dictionary = RELICS[rid].duplicate(true)
		var owned: bool = has_relic(s, pid, rid)
		var is_ud: bool = (not owned) and (rid == ud_id)
		var pinfo := effective_relic_price(s, pid, rid, is_ud)
		var final_price: int = int(pinfo["final"])
		var partners := synergy_partners_owned(s, pid, rid)
		var cat := str(def.get("type", "ECONOMY")).to_upper()
		var completes_set := false          # v14: set resonance retired
		def["basePrice"] = int(pinfo["base"])
		def["price"] = final_price
		def["discountPct"] = int(pinfo["discountPct"])
		def["discountReason"] = str(pinfo["reason"])
		def["synergyWith"] = partners
		def["completesSet"] = completes_set
		def["owned"] = owned
		def["slotsFull"] = full
		def["canAfford"] = (not owned) and (not full) and (cur_m >= final_price)
		offerings.append(def)
	return offerings


## Initializes relic state in game state dictionary.
static func init_game_relics(s: Dictionary, relic_ids: Array = [], target_pid: String = "") -> void:
	if not s.has("relics"):
		s["relics"] = {}
	var pid: String = target_pid
	if pid == "":
		pid = str(s.get("config", {}).get("humanPlayerId", "P1"))
	if not s["relics"].has(pid):
		s["relics"][pid] = []
	for rid in relic_ids:
		add_relic(s, pid, str(rid))


static func add_relic(s: Dictionary, pid: String, relic_id: String) -> bool:
	if not RELICS.has(relic_id):
		return false
	if not s.has("relics"):
		s["relics"] = {}
	if not s["relics"].has(pid):
		s["relics"][pid] = []
	var list: Array = s["relics"][pid]
	if not list.has(relic_id):
		list.append(relic_id)
		return true
	return false


static func has_relic(s: Dictionary, pid: String, relic_id: String) -> bool:
	if not s.has("relics"):
		return false
	var list = s["relics"].get(pid, null)
	return list != null and (list is Array) and list.has(relic_id)


static func get_player_relics(s: Dictionary, pid: String) -> Array:
	if not s.has("relics"):
		return []
	var list = s["relics"].get(pid, [])
	var out: Array = []
	for id in list:
		if RELICS.has(id):
			out.append(RELICS[id].duplicate(true))
	return out


## Relic: The Informant. Also works for free ("source": "STREET_TIP") after two empty-handed rounds in a row.
static func get_informant_intel(s: Dictionary, human_id: String) -> Dictionary:
	var owns: bool = has_relic(s, human_id, "informant")
	var tip: bool = is_relic_mode(s) and s.get("dryStreak", null) is Dictionary and int(s["dryStreak"].get(human_id, 0)) >= STREET_TIP_STREAK
	if not owns and not tip:
		return {}
	var ais: Array = []
	for p in s.get("players", []):
		if not bool(p.get("isHuman", false)) and p.get("selectedCardId") != null:
			ais.append(p)
	if ais.is_empty():
		return {}
	var seed_v: int = int(s.get("config", {}).get("seed", 0))
	var rnd: int = int(s.get("round", 1))
	var target = ais[(rnd + seed_v) % ais.size()]
	var card = s.get("cards", {}).get(target.get("selectedCardId", ""), {})
	if card.is_empty():
		return {}
	var bar_id: String = card.get("barId", "")
	var bar_name: String = ""
	for b in s.get("bars", []):
		if b.get("id", "") == bar_id:
			bar_name = _bar_display_name(bar_id)
			break
	return {
		"ok": true,
		"relicId": "informant",
		"source": "RELIC" if owns else "STREET_TIP",
		"targetId": target["id"],
		"targetName": target["name"],
		"barId": bar_id,
		"barName": bar_name,
	}


## Relic: Loaded Dice (upgrade 1 or 2 to 4)
static func apply_duel_die_bonus(s: Dictionary, pid: String, roll: int) -> int:
	var out: int = roll
	if has_relic(s, pid, "loaded_dice") and out < 3:
		_emit_relic(s, pid, "loaded_dice", "DIE_UPGRADED", out)
		return LOADED_DICE_FLOOR
	return out


## The relic part of a duel score, shared by the engine and every odds display so they can never disagree.
## Lucky Coin +1, Blood Pact +stacks, High Roller +2 (pot >= $50,000), Poker Face +2 (when the other side called the duel);
## together at most DUEL_RELIC_CAP. High Roller's -1 on smaller pots comes after the cap.
static func relic_duel_parts(list: Array, stacks: int, pot: int, defending: bool) -> Dictionary:
	var parts := {}
	if list.has("lucky_coin"):
		parts["lucky_coin"] = 1
	if list.has("blood_pact") and stacks > 0:
		parts["blood_pact"] = mini(3, stacks)
	if list.has("high_roller") and pot >= HIGH_ROLLER_BIG:
		parts["high_roller"] = 2
	if list.has("poker_face") and defending:
		parts["poker_face"] = POKER_FACE_BONUS
	var plus := 0
	for k in parts:
		plus += int(parts[k])
	var total := mini(plus, DUEL_RELIC_CAP)
	var penalty := 1 if (list.has("high_roller") and pot < HIGH_ROLLER_SMALL) else 0
	return {"parts": parts, "plus": plus, "capped": plus > DUEL_RELIC_CAP, "total": total - penalty}


static func _raw_relic_ids(s: Dictionary, pid: String) -> Array:
	var out: Array = []
	if s.get("relics", null) is Dictionary:
		for id in s["relics"].get(pid, []):
			if RELICS.has(str(id)):
				out.append(str(id))
	return out


## Duel score bonus for `pid` (boss rigging + relics). `defending` = the other side called this duel.
static func apply_duel_score_bonus(s: Dictionary, pid: String, pot: int = 0, defending: bool = false) -> int:
	var bonus := 0
	var boss_b := boss_duel_bonus(s, pid)
	if boss_b > 0:
		_emit_relic(s, pid, "boss_rigged", "BOSS_RIGGED", boss_b)
		bonus += boss_b
	var r := relic_duel_parts(_raw_relic_ids(s, pid), get_blood_pact_stacks(s, pid), pot, defending)
	for k in r["parts"]:
		_emit_relic(s, pid, str(k), "HIGH_STAKES_BOOST" if k == "high_roller" else "SCORE_BOOST", int(r["parts"][k]))
	if bool(r["capped"]):
		_emit_relic(s, pid, "lucky_coin", "DUEL_CAP", DUEL_RELIC_CAP)
	if _raw_relic_ids(s, pid).has("high_roller") and pot < HIGH_ROLLER_SMALL:
		_emit_relic(s, pid, "high_roller", "SMALL_POT_PENALTY", -1)
	return bonus + int(r["total"])


## Relic: Bribed Judge (win tie on defense)
static func resolve_duel_tie(s: Dictionary, a_id: String, b_id: String, challenger_id: String) -> String:
	var a_bribed: bool = has_relic(s, a_id, "bribed_judge")
	var b_bribed: bool = has_relic(s, b_id, "bribed_judge")

	if a_bribed and not b_bribed:
		if challenger_id != a_id:
			_emit_relic(s, a_id, "bribed_judge", "TIE_OVERRULED")
		_grant_bonus_cash(s, a_id, JUDGE_TIE_CASH, "", "bribed_judge", "TIE_SETTLEMENT")
		return a_id
	elif b_bribed and not a_bribed:
		if challenger_id != b_id:
			_emit_relic(s, b_id, "bribed_judge", "TIE_OVERRULED")
		_grant_bonus_cash(s, b_id, JUDGE_TIE_CASH, "", "bribed_judge", "TIE_SETTLEMENT")
		return b_id
	return challenger_id


## Exact duel win probability accounting for active duel relics. Symbols passed in are already effective ones.
static func duel_win_probability(relics_map: Dictionary, a_id: String, sym_a: int, b_id: String, sym_b: int, a_is_challenger: bool, opts: Dictionary = {}) -> float:
	var a_list: Array = relics_map.get(a_id, []) if (relics_map is Dictionary and relics_map.get(a_id, null) is Array) else []
	var b_list: Array = relics_map.get(b_id, []) if (relics_map is Dictionary and relics_map.get(b_id, null) is Array) else []
	var a_loaded: bool = a_list.has("loaded_dice")
	var b_loaded: bool = b_list.has("loaded_dice")
	var pot: int = int(opts.get("prize", 0))
	var stacks: Dictionary = opts.get("bloodPactStacks", {}) if (opts.get("bloodPactStacks", null) is Dictionary) else {}
	var a_bonus: int = int(relic_duel_parts(a_list, int(stacks.get(a_id, 0)), pot, not a_is_challenger)["total"])
	var b_bonus: int = int(relic_duel_parts(b_list, int(stacks.get(b_id, 0)), pot, a_is_challenger)["total"])
	if str(opts.get("bossId", "")) != "":
		if str(opts["bossId"]) == a_id:
			a_bonus += int(opts.get("bossBonus", 0))
		if str(opts["bossId"]) == b_id:
			b_bonus += int(opts.get("bossBonus", 0))
	var a_bribed: bool = a_list.has("bribed_judge")
	var b_bribed: bool = b_list.has("bribed_judge")

	var tie_goes_to_a: bool = a_is_challenger
	if a_bribed and not b_bribed:
		tie_goes_to_a = true
	elif b_bribed and not a_bribed:
		tie_goes_to_a = false

	var win := 0
	for raw_a in range(1, 7):
		var base_a: int = raw_a
		var ra: int = LOADED_DICE_FLOOR if (a_loaded and base_a < 3) else base_a
		var sa: int = sym_a + ra + a_bonus
		for raw_b in range(1, 7):
			var base_b: int = raw_b
			var rb: int = LOADED_DICE_FLOOR if (b_loaded and base_b < 3) else base_b
			var sb: int = sym_b + rb + b_bonus
			if sa > sb or (sa == sb and tie_goes_to_a):
				win += 1
	return float(win) / 36.0


## Cumulative trigger count and money earned by a relic in the current game (computed from event log).
static func get_relic_stats(s: Dictionary, pid: String, relic_id: String) -> Dictionary:
	var triggers := 0
	var amount := 0
	for ev in s.get("events", []):
		if str(ev.get("type", "")) == "RELIC_TRIGGERED" and str(ev.get("playerId", "")) == pid and str(ev.get("relicId", "")) == relic_id:
			var detail := str(ev.get("detail", ""))
			# Set bonuses and liquidation borrow a relic id for their icon; they are not that relic's earnings.
			if detail == "ASSET_LIQUIDATION" or detail.begins_with("SET_"):
				continue
			triggers += 1
			# Score boosts and stack counts are points, not dollars.
			if not (detail in ["SCORE_BOOST", "HIGH_STAKES_BOOST", "STACK_GAINED", "SMALL_POT_PENALTY", "DUEL_CAP", "DIE_UPGRADED"]):
				amount += int(ev.get("amount", 0))
	return {"triggers": triggers, "amount": amount}


## Bribe size, always a multiple of BAR_MONEY_STEP: an uneven pot makes every proposal illegal and locks the game.
static func dirty_cop_cut(bar_money: int) -> int:
	if bar_money < BAR_MONEY_STEP * 2:
		return 0
	return clampi(int(round(float(bar_money) * DIRTY_COP_RATE / BAR_MONEY_STEP)) * BAR_MONEY_STEP, BAR_MONEY_STEP, DIRTY_COP_CAP)


## Relic: Dirty Cop (15% bribe on empty raid — triggers on any failed raid at the table for the Dirty Cop owner)
static func handle_failed_raid(s: Dictionary, bar: Dictionary, razzia_pids: Array) -> Array:
	var awarded: Array = []
	if int(bar.get("money", 0)) <= 0:
		return awarded

	# v12: only the players whose OWN police card came up empty (v11 paid any owner on any failed raid at the table)
	var candidates: Array = []
	for pid in razzia_pids:
		var sp := str(pid)
		if not candidates.has(sp):
			candidates.append(sp)

	for pid in candidates:
		momentum_note(s, str(pid), "RAID" if has_relic(s, str(pid), "dirty_cop") else "EMPTY")
		if has_relic(s, str(pid), "dirty_cop"):
			var cur_money: int = int(bar.get("money", 0))
			if cur_money <= 0:
				break
			var cut: int = dirty_cop_cut(cur_money)
			if cut > 0:
				bar["money"] -= cut
				var p: Dictionary = _pd(s, str(pid))
				if not p.is_empty():
					p["money"] += cut
				_emit_raw(s, "MONEY_AWARDED", {"playerId": str(pid), "amount": cut, "barId": bar["id"]})
				awarded.append(_emit_relic(s, str(pid), "dirty_cop", "BRIBE_COLLECTED", cut, bar["id"]))
	return awarded


## Relic: Protection Racket (+$5,000) + SOLO_RUSH headline (+$10,000) + Rosie passive (+$5,000)
static func protection_cut(prize: int) -> int:
	return clampi(int(round(float(prize) * PROTECTION_RATE / 1000.0)) * 1000, PROTECTION_MIN, PROTECTION_MAX)


static func handle_solo_bar_bonus(s: Dictionary, pid: String, bar_id: String, prize: int = 0) -> int:
	var total_bonus := 0
	if momentum_on(s) and not (s["momentum"]["hit"] as Dictionary).has(pid):          # a lone raider was already noted as RAID
		momentum_note(s, pid, "SOLO")
	if has_relic(s, pid, "protection_racket"):
		var cut := protection_cut(prize)
		_grant_bonus_cash(s, pid, cut, bar_id, "protection_racket", "SOLO_VENUE_BONUS")
		total_bonus += cut
	if active_headline_id(s) == "SOLO_RUSH":
		_grant_bonus_cash(s, pid, 10000, bar_id, "headline", "HEADLINE_SOLO_RUSH")
		total_bonus += 10000
	return total_bonus


## Relic: Swiss Account (5% interest, max $4k) + Bootleg Truck ($4k on $0 round)
static func handle_round_cleanup(s: Dictionary) -> Array:
	var events: Array = []
	var start_map: Dictionary = s.get("roundStartMoney", {}) if (s.get("roundStartMoney", null) is Dictionary) else {}
	var on_v44 := momentum_on(s)
	var fees: Dictionary = s.get("raidFees", {}) if (s.get("raidFees", null) is Dictionary) else {}
	s.erase("raidFees")
	if on_v44:
		momentum_round_end(s, start_map)
	for p in s.get("players", []):
		var pid: String = p["id"]
		# Comeback: after 2+ empty-handed rounds, the next score pays extra (everyone, human and AI alike).
		if start_map.has(pid):
			if not (s.get("dryStreak", null) is Dictionary):
				s["dryStreak"] = {}
			var streak: int = int(s["dryStreak"].get(pid, 0))
			if int(p.get("money", 0)) > int(start_map[pid]):
				if streak >= COMEBACK_MIN_STREAK:
					var ev_c := _grant_bonus_cash(s, pid, mini(COMEBACK_CAP, streak * COMEBACK_PER_ROUND), "", "comeback", "COMEBACK", false)
					if not ev_c.is_empty():
						events.append(ev_c)
				s["dryStreak"][pid] = 0
			else:
				s["dryStreak"][pid] = streak + 1
		var earned: int = int(p.get("money", 0)) - int(start_map.get(pid, int(p.get("money", 0))))
		if not (s.get("hotStreak", null) is Dictionary):
			s["hotStreak"] = {}
		var hs_prev: int = int(s["hotStreak"].get(pid, 0))
		var hs: int = hs_prev + 1 if earned > 0 else 0
		s["hotStreak"][pid] = hs
		if has_relic(s, pid, "hot_hand") and not on_v44:
			if hs > 0:
				var ev_h := _grant_bonus_cash(s, pid, mini(HOT_HAND_CAP, hs * HOT_HAND_STEP), "", "hot_hand", "HOT_STREAK")
				if not ev_h.is_empty():
					events.append(ev_h)
			elif hs_prev >= 2:
				_emit_relic(s, pid, "hot_hand", "STREAK_RESET", 0)
		if has_relic(s, pid, "bootleg_truck") and not on_v44:
			var gained_so_far: int = earned - int(fees.get(pid, 0))          # v44: the squad's $5,000 fee is not a take (HOUSE-002)
			if gained_so_far <= 0:
				var ev_b := _grant_bonus_cash(s, pid, BOOTLEG_CASH, "", "bootleg_truck", "BOOTLEG_CONSOLATION")
				if not ev_b.is_empty():
					events.append(ev_b)
		var spent: bool = s.get("shopSpent", null) is Dictionary and bool(s["shopSpent"].get(pid, false))
		if s.get("shopSpent", null) is Dictionary:
			s["shopSpent"].erase(pid)
		if has_relic(s, pid, "swiss_account") and spent:
			_emit_relic(s, pid, "swiss_account", "INTEREST_SKIPPED", 0)
		elif has_relic(s, pid, "swiss_account"):
			var cur_m: int = int(p.get("money", 0))
			var interest: int = mini(SWISS_CAP, int(floor(float(cur_m) * SWISS_RATE)))
			if interest > 0:
				var ev_s := _grant_bonus_cash(s, pid, interest, "", "swiss_account", "INTEREST_AWARDED")
				if not ev_s.is_empty():
					events.append(ev_s)
	if on_v44 and bool(s.get("finalRound", false)):
		for p in s.get("players", []):          # nothing is lost for forgetting: the last round settles by itself
			bank_momentum(s, str(p["id"]), true)
	return events


## Relic: Syndicate Crest (+$1,500/relic) + Dutch dealer commission + Vendetta TTL + AI Black Market + Even-round Chicago Headline
static func handle_round_start(s: Dictionary) -> Array:
	var events: Array = []
	# Decay expired vendettas
	if s.has("vendettas") and s["vendettas"] is Dictionary:
		var expired: Array = []
		for vid in s["vendettas"]:
			var entry = s["vendettas"][vid]
			if entry is Dictionary:
				entry["ttl"] = int(entry.get("ttl", 1)) - 1
				if int(entry["ttl"]) <= 0:
					expired.append(vid)
		for vid in expired:
			s["vendettas"].erase(vid)
	_ai_bank_momentum(s)
	if momentum_on(s):
		s["momentum"]["idle"] = {}
	# AI rivals also shop at the Black Market on rounds 3, 6, 9
	_ai_buy_relics(s)
	# Roll Chicago Extra Headline on even rounds (2, 4, 6, 8, ...; or every round at Heat 7+)
	_trigger_round_headline(s)
	# 3-Act story progression, Run Boss, and Boss cheats
	_boss_round_start(s)
	for p in s.get("players", []):
		var pid: String = p["id"]
		if has_relic(s, pid, "syndicate_crest"):
			var count: int = get_player_relics(s, pid).size()
			var div: int = mini(CREST_CAP, count * CREST_PER_RELIC)
			if div > 0:
				var ev_d := _grant_bonus_cash(s, pid, div, "", "syndicate_crest", "DIVIDEND_AWARDED")
				if not ev_d.is_empty():
					events.append(ev_d)
		if has_relic(s, pid, "golden_scale") and int(s.get("round", 1)) >= 2:
			var top := 0
			for q in s.get("players", []):
				top = maxi(top, int(q.get("money", 0)))
			if top - int(p.get("money", 0)) >= SCALE_GAP:
				var ev_g := _grant_bonus_cash(s, pid, SCALE_GAP_CASH, "", "golden_scale", "SCALE_CATCH_UP", false)
				if not ev_g.is_empty():
					events.append(ev_g)
	return events


static func _emit_relic(s: Dictionary, pid: String, relic_id: String, detail: String, amount: int = 0, bar_id: String = "") -> Dictionary:
	s["seq"] = int(s.get("seq", 0)) + 1
	var ev := {
		"seq": s["seq"],
		"type": "RELIC_TRIGGERED",
		"round": s.get("round", 1),
		"relicId": relic_id,
		"playerId": pid,
		"detail": detail,
	}
	if amount != 0:          # v44: a loss is written down too (Double Down's -$10,000 never reached the board before)
		ev["amount"] = amount
	if bar_id != "":
		ev["barId"] = bar_id
	s["events"].append(ev)
	return ev


## --------------------------------------------------------------------- Contraband Services (Active Hand Mods)

static func _contraband_used_key(s: Dictionary, pid: String) -> String:
	return "%d_%s" % [int(s.get("round", 1)), pid]


static func _pick_lowest_hand_card(s: Dictionary, hand: Array, only_type: String = "", max_sym: int = 6) -> String:
	var cards: Dictionary = s.get("cards", {})
	var best_id := ""
	var best_sym := 99
	for cid in hand:
		var c = cards.get(cid, null)
		if not (c is Dictionary):
			continue
		if only_type != "" and str(c.get("type", "")) != only_type:
			continue
		var sym := int(c.get("dieSymbol", 0))
		if sym > max_sym:
			continue
		if sym < best_sym:
			best_sym = sym
			best_id = str(cid)
	return best_id


static func get_contraband_offerings(s: Dictionary, pid: String) -> Array:
	var out: Array = []
	if not is_relic_mode(s):
		return out
	var p: Dictionary = _pd(s, pid)
	if p.is_empty():
		return out
	var cur_m: int = int(p.get("money", 0))
	var hand: Array = p.get("hand", [])
	var cards: Dictionary = s.get("cards", {})
	var used_map: Dictionary = s.get("contrabandUsed", {}) if (s.get("contrabandUsed", null) is Dictionary) else {}
	var ukey := _contraband_used_key(s, pid)
	var used_list: Array = used_map.get(ukey, []) if (used_map.get(ukey, null) is Array) else []

	var cmult: float = float(ascension_params(int(s.get("ascension", 0)))["contraband_mult"])
	for sid in CONTRABAND_ORDER:
		var def: Dictionary = CONTRABAND_SERVICES[sid].duplicate(true)
		var price: int = int(round(float(def["price"]) * cmult / 1000.0)) * 1000
		def["price"] = price
		var used: bool = sid in used_list
		var valid := false
		var preview := ""
		var target_card_id := ""
		var old_die := 0
		var new_die := 0
		var bar_disp := ""
		if sid == "forge_pip":
			var cid := _pick_lowest_hand_card(s, hand, "", 5)
			if cid != "":
				valid = true
				target_card_id = cid
				var c: Dictionary = cards[cid]
				old_die = int(c["dieSymbol"])
				new_die = mini(6, old_die + 2)
				bar_disp = _bar_display_name(str(c["barId"]))
				preview = "%s %d → %d" % [bar_disp, old_die, new_die]
		elif sid == "forge_raid":
			var cid := _pick_lowest_hand_card(s, hand, "ZOCKER", 6)
			if cid != "":
				valid = true
				target_card_id = cid
				var c: Dictionary = cards[cid]
				old_die = int(c["dieSymbol"])
				new_die = maxi(4, old_die)
				bar_disp = _bar_display_name(str(c["barId"]))
				preview = "%s → 단속 %d" % [bar_disp, new_die]
		def["used"] = used
		def["valid"] = valid
		var used_other: bool = not used_list.is_empty() and not used          # v14: one contraband job per round (a real choice)
		def["usedOther"] = used_other
		def["canUse"] = (not used) and (not used_other) and valid and (cur_m >= price)
		def["preview"] = preview
		def["targetCardId"] = target_card_id
		def["barName"] = bar_disp
		def["oldDie"] = old_die
		def["newDie"] = new_die
		out.append(def)
	return out


static func use_contraband(s: Dictionary, pid: String, service_id: String) -> Dictionary:
	if not is_relic_mode(s) or not CONTRABAND_SERVICES.has(service_id):
		return {"ok": false, "reason": "INVALID_SERVICE"}
	var p: Dictionary = _pd(s, pid)
	if p.is_empty():
		return {"ok": false, "reason": "PLAYER_NOT_FOUND"}
	var offerings := get_contraband_offerings(s, pid)
	var found: Dictionary = {}
	for o in offerings:
		if str(o["id"]) == service_id:
			found = o
			break
	if found.is_empty() or not bool(found.get("canUse", false)):
		return {"ok": false, "reason": "UNAVAILABLE"}
	var price: int = int(found["price"])
	var hand: Array = p.get("hand", [])
	var cards: Dictionary = s.get("cards", {})
	var note := ""

	if service_id == "forge_pip":
		var cid := _pick_lowest_hand_card(s, hand, "", 5)
		if cid == "":
			return {"ok": false, "reason": "NO_TARGET"}
		var c: Dictionary = cards[cid]
		var old_s := int(c["dieSymbol"])
		var new_s := mini(6, old_s + 2)
		c["dieSymbol"] = new_s
		note = "%s %d → %d" % [_bar_display_name(str(c["barId"])), old_s, new_s]
	elif service_id == "forge_raid":
		var cid := _pick_lowest_hand_card(s, hand, "ZOCKER", 6)
		if cid == "":
			return {"ok": false, "reason": "NO_TARGET"}
		var c: Dictionary = cards[cid]
		c["type"] = "RAZZIA"
		c["dieSymbol"] = maxi(4, int(c["dieSymbol"]))
		if not (s.get("forgedWarrants", null) is Dictionary):
			s["forgedWarrants"] = {}
		s["forgedWarrants"][cid] = pid
		note = "%s → 단속 %d" % [_bar_display_name(str(c["barId"])), int(c["dieSymbol"])]

	# Deduct cost & conserve total money in blackMarketVault (INV-002 safe)
	_vault_charge(s, p, pid, price)
	if not s.has("contrabandUsed") or not (s["contrabandUsed"] is Dictionary):
		s["contrabandUsed"] = {}
	var ukey := _contraband_used_key(s, pid)
	var used_map: Dictionary = s["contrabandUsed"]
	if not used_map.has(ukey):
		used_map[ukey] = []
	var used_arr: Array = used_map[ukey]
	used_arr.append(service_id)
	return {"ok": true, "price": price, "note": note, "remainingMoney": int(p["money"])}


## --------------------------------------------------------------------- v44 Momentum (기세)
## A state of its own: {"lv": {pid: 0..5}, "last": {pid: kind}, "hit": {pid: this round's result}}. One step per round at most:
##   a success of another kind than your last one +1 · the same kind again: stays · a failed round -2 · nothing happened: stays.
## Between rounds you cash it in (MOMENTUM_PAY, back to 0) or carry it. The payout is never relic income, never this round's
## take and never a success itself, so nothing can feed on it.

static func momentum_on(s: Dictionary) -> bool:
	return s.get("momentum", null) is Dictionary


static func init_momentum(s: Dictionary) -> void:
	s["momentum"] = {"lv": {}, "last": {}, "hit": {}}
	s["config"]["momentum"] = true


static func momentum_level(s: Dictionary, pid: String) -> int:
	return int((s["momentum"]["lv"] as Dictionary).get(pid, 0)) if momentum_on(s) else 0


static func momentum_last(s: Dictionary, pid: String) -> String:
	return str((s["momentum"]["last"] as Dictionary).get(pid, "")) if momentum_on(s) else ""


## What cashing in pays at `level` (default: the level held now).
static func momentum_pay(s: Dictionary, pid: String, level: int = -1) -> int:
	var l := clampi(momentum_level(s, pid) if level < 0 else level, 0, MOMENTUM_MAX)
	var pay: int = MOMENTUM_PAY[l]
	if has_relic(s, pid, "hot_hand"):
		pay = int(floor(float(pay) * MOMENTUM_HOT_HAND_MULT / 1000.0)) * 1000
	return pay


## This round's result for `pid`. The last word counts (a raid that then loses its duel is a lost duel).
static func momentum_note(s: Dictionary, pid: String, kind: String) -> void:
	if momentum_on(s):
		s["momentum"]["hit"][pid] = kind


static func momentum_round_end(s: Dictionary, start_map: Dictionary) -> void:
	var m: Dictionary = s["momentum"]
	for p in s.get("players", []):
		var pid := str(p["id"])
		var kind := str(m["hit"].get(pid, ""))
		if kind == "" and int(p.get("money", 0)) > int(start_map.get(pid, p.get("money", 0))):
			kind = "DEAL"          # took a share while the others went on to duel
		if kind == "":
			continue
		var was := momentum_level(s, pid)
		var now := was
		var why := ""
		if kind in MOMENTUM_KINDS:
			if kind != momentum_last(s, pid):
				why = "NEW"
			elif has_relic(s, pid, "hot_hand"):
				why = "HOT_HAND"
			else:
				why = "SAME"
			if why != "SAME":
				now = mini(MOMENTUM_MAX, was + 1)
			m["last"][pid] = kind
		elif kind == "BUST" and has_relic(s, pid, "bootleg_truck"):
			why = "TRUCK"
		else:
			why = "FAIL"
			now = maxi(0, was - MOMENTUM_FAIL)
		m["lv"][pid] = now
		_emit_raw(s, "MOMENTUM_CHANGED", {"playerId": pid, "from": was, "level": now, "kind": kind, "why": why})
	m["hit"] = {}


## Cash in: only between rounds (the market) or at the very end. Returns {"ok", "amount", "level"}.
static func bank_momentum(s: Dictionary, pid: String, at_end: bool = false) -> Dictionary:
	if not momentum_on(s):
		return {"ok": false, "reason": "UNAVAILABLE"}
	var p := _pd(s, pid)
	var l := momentum_level(s, pid)
	var pay := momentum_pay(s, pid)
	if p.is_empty() or pay <= 0:
		return {"ok": false, "reason": "UNAVAILABLE"}
	if not at_end and str(s.get("phase", "")) not in ["ROUND_START", "MONEY_DISTRIBUTION", "CARD_SELECTION"]:
		return {"ok": false, "reason": "UNAVAILABLE"}
	p["money"] = int(p["money"]) + pay
	s["totalMoney"] = int(s.get("totalMoney", 0)) + pay
	if not at_end and s.get("roundStartMoney", null) is Dictionary and s["roundStartMoney"].has(pid):
		s["roundStartMoney"][pid] = int(s["roundStartMoney"][pid]) + pay          # market money, not this round's take
	s["momentum"]["lv"][pid] = 0
	s["momentum"]["last"][pid] = ""
	if at_end:
		_emit_raw(s, "MONEY_AWARDED", {"playerId": pid, "amount": pay, "barId": ""})
		_emit_relic(s, pid, "momentum", "MOMENTUM_FINAL", pay)
	_emit_raw(s, "MOMENTUM_BANKED", {"playerId": pid, "from": l, "amount": pay, "final": at_end})
	return {"ok": true, "amount": pay, "level": l}


static func _ai_bank_momentum(s: Dictionary) -> void:
	if not momentum_on(s):
		return
	for p in s.get("players", []):
		if bool(p.get("isHuman", false)):
			continue
		var at := int(p.get("bankAt", MOMENTUM_AI_BANK.get(str(p.get("personality", "")), 4)))
		if momentum_level(s, str(p["id"])) >= at:
			bank_momentum(s, str(p["id"]))


## Bootleg Truck (momentum rules): a busted gambler's cut leaves by the back door before the police count the pot.
static func _truck_getaway(s: Dictionary, pid: String, bar: Dictionary) -> void:
	if not has_relic(s, pid, "bootleg_truck"):
		return
	var cut := mini(TRUCK_CAP, int(round(float(bar.get("money", 0)) * TRUCK_RATE / BAR_MONEY_STEP)) * BAR_MONEY_STEP)
	if cut <= 0 or cut >= int(bar.get("money", 0)):
		return
	bar["money"] = int(bar["money"]) - cut
	var p := _pd(s, pid)
	p["money"] = int(p["money"]) + cut
	_emit_raw(s, "MONEY_AWARDED", {"playerId": pid, "amount": cut, "barId": str(bar["id"])})
	_emit_relic(s, pid, "bootleg_truck", "TRUCK_GETAWAY", cut, str(bar["id"]))

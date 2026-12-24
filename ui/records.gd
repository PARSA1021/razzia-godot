extends RefCounted
## Records and achievements (Phase 13): what the human player has done over all games. Stored in user://records.json.
## Presentation-side only: it reads the finished game (GameSummary + the engine's event log) and never touches the engine, the AI
## or the save format of a running game. Each finished game is recorded once (key = seed + player count), so replays / resumes
## can never count a game twice.

const Sum = preload("res://ui/game_summary.gd")

static var path := preload("res://ui/settings.gd").test_file("records.json")        # tests point this at a scratch file
const VERSION := 1
const HISTORY_MAX := 20

## id -> [title, description, kind]; kind "game" = decided by one finished game, "total" = by the totals over all games
const ACHIEVEMENTS := {
	"first_win": ["첫 승리", "게임에서 처음으로 우승", "game"],
	"first_razzia": ["경찰을 불러라", "한 판에서 경찰 단속(RAID)을 한 번 발동", "game"],
	"duel_3": ["결투의 맛", "한 판에서 결투 3승", "game"],
	"duel_flawless": ["무패의 결투사", "결투를 2번 이상 하고 모두 승리", "game"],
	"solo_5": ["독점 사업", "한 판에서 혼자 차지한 술집 5곳 이상", "game"],
	"big_hit": ["대박", "한 번에 $150,000 이상 획득", "game"],
	"big_round": ["풍년", "한 라운드에서 $200,000 이상 획득", "game"],
	"dealmaker": ["협상의 달인", "내 제안이 그대로 통과된 협상 3번 이상", "game"],
	"comeback": ["역전극", "6라운드 종료 때 꼴찌였다가 우승", "game"],
	"full_table": ["만원 테이블", "8인 게임에서 우승", "game"],
	"relic_win": ["암시장의 지배자", "유물 모드에서 우승", "game"],
	"boss_slayer": ["보스 처단자", "신디케이트 보스를 제압하고 우승", "game"],
	"games_10": ["단골손님", "게임 10판 완료", "total"],
	"wins_5": ["이 구역의 주인", "누적 5승", "total"],
	"streak_3": ["연승 행진", "3연승", "total"],
	"graduate": ["지하 입문", "Sal의 입문 3라운드를 끝까지 마침", "total"],
	# v26: long goals over many games (progress shown in the records screen)
	"razzia_10": ["경찰청장", "누적 경찰 단속 10번", "total"],
	"duel_wins_15": ["주사위의 신", "누적 결투 15승", "total"],
	"nemesis_5": ["숙적", "같은 상대보다 높은 순위로 5번 끝내기", "total"],
	"rival_all": ["밤거리의 주인", "단골 7명 모두를 한 번 이상 순위로 앞서기", "total"],
}
const ORDER := ["graduate", "first_win", "first_razzia", "duel_3", "duel_flawless", "solo_5", "big_hit", "big_round", "dealmaker", "comeback", "full_table", "relic_win", "boss_slayer", "games_10", "wins_5", "streak_3", "razzia_10", "duel_wins_15", "nemesis_5", "rival_all"]

## v26: the regulars of the speakeasy (ui/characters.gd BY_NAME). Rival records are kept per name.
const REGULARS := ["Vito", "Lola", "Mack", "Dutch", "Rosie", "Sal", "Nico"]

## v26: card backs, unlocked by achievements ("" = from the start). A look only: tint of the back art + frame colour.
const CARD_BACKS := [
	{"id": "classic", "ko": "클래식", "req": "", "mod": Color(1, 1, 1), "frame": Color("6b5a44")},
	{"id": "emerald", "ko": "에메랄드", "req": "solo_5", "mod": Color(0.62, 1.0, 0.78), "frame": Color("3fae7a")},
	{"id": "sapphire", "ko": "사파이어", "req": "duel_3", "mod": Color(0.66, 0.82, 1.0), "frame": Color("5b8fd6")},
	{"id": "crimson", "ko": "크림슨", "req": "razzia_10", "mod": Color(1.0, 0.62, 0.62), "frame": Color("c0392b")},
	{"id": "noir", "ko": "누아르", "req": "rival_all", "mod": Color(0.55, 0.55, 0.58), "frame": Color("cfcfd4")},
	{"id": "gilded", "ko": "금박", "req": "wins_5", "mod": Color(1.0, 0.88, 0.55), "frame": Color("e2b84a")},
]


static func card_back(id: String) -> Dictionary:
	for b in CARD_BACKS:
		if str(b["id"]) == id:
			return b
	return CARD_BACKS[0]


static func back_unlocked(id: String, r: Dictionary) -> bool:
	var req := str(card_back(id)["req"])
	return req == "" or (r.get("achievements", {}) as Dictionary).has(req)


## Progress toward a "total" achievement: Vector2i(now, goal).
static func progress(id: String, r: Dictionary) -> Vector2i:
	var t: Dictionary = r.get("totals", {})
	match id:
		"games_10": return Vector2i(int(r["games"]), 10)
		"wins_5": return Vector2i(int(r["wins"]), 5)
		"streak_3": return Vector2i(int(r["best_streak"]), 3)
		"razzia_10": return Vector2i(int(t.get("razzias", 0)), 10)
		"duel_wins_15": return Vector2i(int(t.get("duel_wins", 0)), 15)
		"nemesis_5":
			var best := 0
			for nm in r.get("rivals", {}):
				best = maxi(best, int(r["rivals"][nm].get("beat", 0)))
			return Vector2i(best, 5)
		"rival_all":
			var n := 0
			for nm in REGULARS:
				if int((r.get("rivals", {}) as Dictionary).get(nm, {}).get("beat", 0)) >= 1:
					n += 1
			return Vector2i(n, REGULARS.size())
	return Vector2i(0, 1)


static func total_done(id: String, r: Dictionary) -> bool:
	var p := progress(id, r)
	return p.y > 0 and p.x >= p.y

const RANKS := [
	{"xp": 0, "ko": "길거리 초짜", "en": "Street Rookie"},
	{"xp": 150, "ko": "뒷골목 브로커", "en": "Alley Broker"},
	{"xp": 400, "ko": "신디케이트 간부", "en": "Syndicate Enforcer"},
	{"xp": 800, "ko": "시카고 카포", "en": "Chicago Capo"},
	{"xp": 1500, "ko": "암흑가의 대부", "en": "Underworld Don"},
]


static func blank() -> Dictionary:
	return {"version": VERSION, "games": 0, "wins": 0, "streak": 0, "best_streak": 0,
		"xp": 0, "max_ascension": 0, "relic_games": 0, "codex_relics": {}, "defeated_bosses": {}, "daily_best": {},
		"totals": {"rounds": 0, "earned": 0, "duels": 0, "duel_wins": 0, "razzias": 0, "shut_out": 0, "solo_wins": 0, "deals": 0, "proposals": 0, "accepts": 0, "duel_calls": 0},
		"best": {"money": 0, "award": 0, "round_gain": 0},
		"by_count": {}, "achievements": {}, "history": [], "keys": [], "rivals": {}}


static func rank_info(xp: int) -> Dictionary:
	var tier := 0
	for i in range(RANKS.size()):
		if xp >= int(RANKS[i]["xp"]):
			tier = i
	var cur_min: int = int(RANKS[tier]["xp"])
	var next_xp: int = int(RANKS[tier + 1]["xp"]) if tier + 1 < RANKS.size() else cur_min
	var pct: float = 1.0 if next_xp <= cur_min else clampf(float(xp - cur_min) / float(next_xp - cur_min), 0.0, 1.0)
	return {
		"tier": tier,
		"title_ko": str(RANKS[tier]["ko"]),
		"title_en": str(RANKS[tier]["en"]),
		"xp": xp,
		"next_xp": next_xp,
		"pct": pct,
	}


static func today_key() -> String:
	var dt := Time.get_date_dict_from_system()
	return "%04d%02d%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


## Computes an adaptive AI seat-difficulty mix from the player's recent 5-game history & win streak
## so solo runs stay tense without snowball boredom or hopeless losing streaks.
static func adaptive_profile(ai_count: int = 5) -> Dictionary:
	var r := load_records()
	var games := int(r.get("games", 0))
	var streak := int(r.get("streak", 0))
	var hist: Array = r.get("history", [])
	var recent_n := mini(5, hist.size())
	var recent_wins := 0
	for i in range(recent_n):
		var h = hist[i]
		if h is Dictionary and int(h.get("rank", 99)) == 1:
			recent_wins += 1
	var win_rate := float(recent_wins) / float(maxi(1, recent_n))

	var tier := "MID"
	var label_ko := "치열한 테이블"
	var label_en := "Competitive Table"
	var pattern: Array = ["HARD", "NORMAL", "NORMAL", "EASY", "NORMAL", "HARD", "NORMAL"]

	if (recent_n >= 3 and win_rate >= 0.60) or streak >= 2:
		tier = "HIGH"
		label_ko = "고수 테이블"
		label_en = "Shark Table"
		pattern = ["HARD", "HARD", "NORMAL", "HARD", "HARD", "NORMAL", "HARD"]
	elif games < 2 or (recent_n >= 2 and recent_wins == 0):
		tier = "LOW"
		label_ko = "입문 테이블"
		label_en = "Rookie Table"
		pattern = ["NORMAL", "EASY", "NORMAL", "EASY", "EASY", "NORMAL", "EASY"]

	var seats: Array = []
	for i in range(maxi(1, ai_count)):
		seats.append(pattern[i % pattern.size()])
	return {
		"tier": tier,
		"label_ko": label_ko,
		"label_en": label_en,
		"seats": seats,
		"recent_wins": recent_wins,
		"recent_n": recent_n,
		"streak": streak,
	}


## v15 progressive reveal of the Syndicate Run: the first run is relics only, the second adds the Chicago Extras, the third
## brings the boss. Anyone who has climbed Heat, finished two runs, or asked for every rule plays the full mode.
## Returns the config flags to merge into a new RELIC game.
static func relic_intro_flags(all_rules: bool = false) -> Dictionary:
	var stage := relic_intro_stage(all_rules)
	return {"noHeadlines": stage < 1, "noBoss": stage < 2}


static func relic_intro_stage(all_rules: bool = false) -> int:
	if all_rules:
		return 2
	var r := load_records()
	if int(r.get("max_ascension", 0)) > 0 or not (r.get("defeated_bosses", {}) as Dictionary).is_empty():
		return 2
	# records from before v15 have no run counter: someone who already collected relics is not a newcomer
	if int(r.get("relic_games", 0)) == 0 and (r.get("codex_relics", {}) as Dictionary).size() >= 3:
		return 2
	return clampi(int(r.get("relic_games", 0)), 0, 2)


static func load_records() -> Dictionary:
	if not FileAccess.file_exists(path):
		return blank()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return blank()
	var r := blank()
	for k in r:
		if parsed.has(k) and (typeof(parsed[k]) == typeof(r[k]) or (typeof(parsed[k]) in [TYPE_INT, TYPE_FLOAT] and typeof(r[k]) in [TYPE_INT, TYPE_FLOAT])):
			r[k] = parsed[k]
	# JSON numbers come back as floats
	for k in ["games", "wins", "streak", "best_streak", "xp", "max_ascension", "relic_games"]:
		r[k] = int(r[k])
	for sub in ["totals", "best"]:
		for k in r[sub]:
			r[sub][k] = int(r[sub][k])
	return r


static func save_records(r: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(r))
	f.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path)) == OK


static func game_key(state: Dictionary) -> String:
	return "%s-%s" % [str(state["config"]["seed"]), str(state["players"].size())]


## Pure: which "game" achievements this finished game earns.
static func game_achievements(summary: Dictionary, state: Dictionary, human_id: String) -> Array:
	var out: Array = []
	if not summary["players"].has(human_id):
		return out
	var me: Dictionary = summary["players"][human_id]
	var ranking: Array = []
	var winners: Array = []
	for e in state["events"]:
		if e["type"] == "GAME_ENDED":
			ranking = e["ranking"]
			winners = e["winnerIds"]
	var won := human_id in winners
	if won:
		out.append("first_win")
	if int(me["razzias"]) >= 1:
		out.append("first_razzia")
	if int(me["duel_wins"]) >= 3:
		out.append("duel_3")
	if int(me["duels"]) >= 2 and int(me["duel_wins"]) == int(me["duels"]):
		out.append("duel_flawless")
	if int(me["solo_wins"]) >= 5:
		out.append("solo_5")
	if int(me["best_award"]) >= 150000:
		out.append("big_hit")
	if int(Sum.best_round(summary, human_id)["gained"]) >= 200000:
		out.append("big_round")
	if int(me["deals"]) >= 3:
		out.append("dealmaker")
	if won and summary["rounds"].size() >= 6:
		var after6: Dictionary = summary["rounds"][5]["money"]
		var lowest := true
		var mine := int(after6.get(human_id, 0))
		for pid in after6:
			if pid != human_id and int(after6[pid]) <= mine:
				lowest = false
		if lowest:
			out.append("comeback")
	if won and state["players"].size() >= 8:
		out.append("full_table")
	if won and state.has("relics") and (state["relics"] is Dictionary):
		out.append("relic_win")
		if bool(state.get("bossDefeated", false)):
			out.append("boss_slayer")
	return out


## Records one finished game. Returns {"recorded": bool, "new": [achievement ids unlocked now]}.
## best_combo: the longest combo the combo meter saw this game (presentation-side, so the board passes it in).
## The tutorial was played to the end: the "graduate" achievement and +50 XP, once per profile. True if granted now.
static func grant_graduation() -> bool:
	var r := load_records()
	if not (r.get("achievements", null) is Dictionary):
		r["achievements"] = {}
	if r["achievements"].has("graduate"):
		return false
	r["achievements"]["graduate"] = int(r.get("games", 0))
	r["xp"] = int(r.get("xp", 0)) + 50
	save_records(r)
	return true


static func record_game(state: Dictionary, human_id: String, best_combo: int = 0) -> Dictionary:
	if human_id == "":
		return {"recorded": false, "new": []}
	var r := load_records()
	var key := game_key(state)
	if key in r["keys"]:
		return {"recorded": false, "new": []}
	var summary := Sum.compute(state["events"], state["players"])
	var me: Dictionary = summary["players"][human_id]
	var winners: Array = []
	var ranking: Array = []
	for e in state["events"]:
		if e["type"] == "GAME_ENDED":
			winners = e["winnerIds"]
			ranking = e["ranking"]
	var won := human_id in winners
	r["games"] += 1
	if won:
		r["wins"] += 1
		r["streak"] += 1
		r["best_streak"] = maxi(int(r["best_streak"]), int(r["streak"]))
	else:
		r["streak"] = 0
	var t: Dictionary = r["totals"]
	t["rounds"] += summary["rounds"].size()
	for k in ["earned", "duels", "duel_wins", "razzias", "shut_out", "solo_wins", "deals", "proposals", "accepts", "duel_calls"]:
		t[k] = int(t[k]) + int(me[k])
	var final_money := 0
	var rank := 0
	var i := 0
	for x in ranking:
		i += 1
		if x["playerId"] == human_id:
			final_money = int(x["money"])
			rank = i
	r["best"]["money"] = maxi(int(r["best"]["money"]), final_money)
	r["best"]["award"] = maxi(int(r["best"]["award"]), int(me["best_award"]))
	r["best"]["round_gain"] = maxi(int(r["best"]["round_gain"]), int(Sum.best_round(summary, human_id)["gained"]))
	var c := str(state["players"].size())
	var bc: Dictionary = r["by_count"].get(c, {"games": 0, "wins": 0})
	bc["games"] = int(bc["games"]) + 1
	bc["wins"] = int(bc["wins"]) + (1 if won else 0)
	r["by_count"][c] = bc
	r["history"].append({"players": state["players"].size(), "rank": rank, "money": final_money, "won": won, "rounds": summary["rounds"].size()})
	while r["history"].size() > HISTORY_MAX:
		r["history"].pop_front()
	# v26: per-rival record (by character name): games together, who finished higher, duels between the two
	var place := {}
	var pi := 0
	for x in ranking:
		pi += 1
		place[str(x["playerId"])] = pi
	for p in state["players"]:
		var pid := str(p["id"])
		if pid == human_id or bool(p.get("isHuman", false)):
			continue
		var nm := str(p.get("name", ""))
		if nm == "":
			continue
		var rv: Dictionary = r["rivals"].get(nm, {"games": 0, "beat": 0, "lost": 0, "duel_w": 0, "duel_l": 0})
		for kk in rv:
			rv[kk] = int(rv[kk])
		rv["games"] += 1
		if place.has(pid) and place.has(human_id):
			if int(place[human_id]) < int(place[pid]):
				rv["beat"] += 1
			elif int(place[human_id]) > int(place[pid]):
				rv["lost"] += 1
		for e in state["events"]:
			if e["type"] != "DUEL_RESOLVED":
				continue
			var a := str(e.get("playerA", ""))
			var b := str(e.get("playerB", ""))
			if not ((a == human_id and b == pid) or (a == pid and b == human_id)):
				continue
			if str(e.get("winnerId", "")) == human_id:
				rv["duel_w"] += 1
			else:
				rv["duel_l"] += 1
		r["rivals"][nm] = rv
	r["keys"].append(key)
	while r["keys"].size() > 200:
		r["keys"].pop_front()
	# achievements: per game, then totals (after the totals above were updated)
	var newly: Array = []
	var earned: Array = game_achievements(summary, state, human_id)
	if int(r["games"]) >= 10:
		earned.append("games_10")
	if int(r["wins"]) >= 5:
		earned.append("wins_5")
	if int(r["best_streak"]) >= 3:
		earned.append("streak_3")
	for tid in ["razzia_10", "duel_wins_15", "nemesis_5", "rival_all"]:
		if total_done(tid, r):
			earned.append(tid)
	for id in ORDER:
		if id in earned and not r["achievements"].has(id):
			r["achievements"][id] = int(r["games"])
			newly.append(id)

	# Meta-progression: Notoriety XP, Ascension unlock, Relic Codex, Boss Takedowns & Daily PB
	var old_tier: int = int(rank_info(int(r["xp"]))["tier"])
	var asc_lv: int = int(state.get("ascension", 0))
	var is_relic: bool = state.has("relics") and (state["relics"] is Dictionary)
	if is_relic:
		r["relic_games"] = int(r.get("relic_games", 0)) + 1
	var boss_slain: bool = is_relic and bool(state.get("bossDefeated", false))
	var xp_gain: int = 30 + (60 if won else 15) + asc_lv * 15 + (35 if boss_slain else 0) + mini(40, final_money / 10000)
	r["xp"] = int(r["xp"]) + xp_gain
	var new_tier: int = int(rank_info(int(r["xp"]))["tier"])

	var unlocked_asc: int = -1
	if is_relic and won and asc_lv >= int(r["max_ascension"]) and int(r["max_ascension"]) < 10:
		r["max_ascension"] = int(r["max_ascension"]) + 1
		unlocked_asc = int(r["max_ascension"])

	if is_relic:
		var my_relics: Array = (state["relics"] as Dictionary).get(human_id, [])
		for rid in my_relics:
			var srid := str(rid)
			r["codex_relics"][srid] = int(r["codex_relics"].get(srid, 0)) + 1
		if (won or boss_slain) and state.get("boss", null) is Dictionary:
			var bname: String = str((state["boss"] as Dictionary).get("name", ""))
			if bname != "":
				r["defeated_bosses"][bname] = int(r["defeated_bosses"].get(bname, 0)) + 1

	var is_daily_pb := false
	var dkey: String = str((state.get("config", {}) as Dictionary).get("dailyDate", ""))
	if dkey != "":
		var prev_d = r["daily_best"].get(dkey, null)
		if prev_d == null or not (prev_d is Dictionary) or final_money > int(prev_d.get("money", -1)):
			r["daily_best"][dkey] = {"money": final_money, "rank": rank, "won": won}
			is_daily_pb = true

	var prev_combo := int(r["best"].get("combo", 0))
	var combo_record := best_combo >= 3 and best_combo > prev_combo
	r["best"]["combo"] = maxi(prev_combo, best_combo)

	save_records(r)
	return {
		"recorded": true,
		"best_combo": int(r["best"]["combo"]),
		"combo_record": combo_record,
		"new": newly,
		"xp_gain": xp_gain,
		"rank_up": new_tier > old_tier,
		"ascension_unlocked": unlocked_asc,
		"daily_pb": is_daily_pb,
	}


static func win_rate(r: Dictionary) -> float:
	return float(r["wins"]) / float(r["games"]) if int(r["games"]) > 0 else 0.0

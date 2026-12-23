extends RefCounted
## v16 local play log: one small anonymous line per finished game, kept ON THIS DEVICE ONLY (user://playlog.json).
## Purpose: answer the design questions the simulations cannot (how long a game takes for a person, how often people
## accept offers, which relics and contraband jobs they actually use, how the step-by-step Syndicate Run goes).
## Never sent anywhere. No names, no seeds, no device data: only counts from the game's own public event log.
## Records screen -> "플레이 기록 지우기" deletes it. tools/playlog_report.py summarises a copied file.

const Settings = preload("res://ui/settings.gd")
const VERSION := 1
const MAX_ENTRIES := 300          # ~60 KB at most


static func path() -> String:
	return Settings.test_file("playlog.json")


static func load_log() -> Array:
	if not FileAccess.file_exists(path()):
		return []
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path()))
	if parsed is Dictionary and parsed.get("entries", null) is Array:
		return parsed["entries"]
	return []


static func clear() -> bool:
	if FileAccess.file_exists(path()):
		return DirAccess.remove_absolute(ProjectSettings.globalize_path(path())) == OK
	return true


## Builds the entry from the finished state (pure: tests call it directly).
static func entry_for(state: Dictionary, human_id: String, session_secs: int, resumed: bool) -> Dictionary:
	var cfg: Dictionary = state.get("config", {})
	var is_relic: bool = state.get("relics", null) is Dictionary
	var mom := {"ups": 0, "falls": 0, "choices": 0, "banked": [], "cash": 0}          # v44: how the 기세 choice was really used
	var c := {"proposals": 0, "offersToMe": 0, "accepted": 0, "duelCalls": 0, "duels": 0, "duelWins": 0, "raids": 0,
		"shutOut": 0, "soloWins": 0, "rivalAccepts": 0, "rivalDuels": 0, "relicsBought": 0, "relicsSold": 0, "rerolls": 0,
		"bossCounters": 0}
	var relics_bought: Array = []
	var my_bar_props := {}
	var winners: Array = []
	for e in state.get("events", []):
		var t := str(e.get("type", ""))
		match t:
			"PROPOSAL_MADE":
				if str(e.get("proposerId", "")) == human_id:
					c["proposals"] += 1
					my_bar_props[str(e.get("barId", ""))] = true
				elif (e.get("proposal", {}) as Dictionary).has(human_id):
					c["offersToMe"] += 1
					my_bar_props.erase(str(e.get("barId", "")))
			"PROPOSAL_ACCEPTED", "DUEL_CALLED":
				var pid := str(e.get("playerId", ""))
				var acc := t == "PROPOSAL_ACCEPTED"
				if pid == human_id:
					c["accepted" if acc else "duelCalls"] += 1
				elif my_bar_props.has(str(e.get("barId", ""))):
					c["rivalAccepts" if acc else "rivalDuels"] += 1          # how rivals answered MY offers
			"DUEL_RESOLVED":
				if str(e.get("playerA", "")) == human_id or str(e.get("playerB", "")) == human_id:
					c["duels"] += 1
					if str(e.get("winnerId", "")) == human_id:
						c["duelWins"] += 1
			"CARDS_REVEALED":
				for pc in e.get("cards", []):
					if str(pc.get("playerId", "")) == human_id and str(pc.get("type", "")) == "RAZZIA":
						c["raids"] += 1
			"RAZZIA_ACTIVATED":
				if human_id in e.get("shutOut", []):
					c["shutOut"] += 1
			"BAR_RESOLVED":
				if str(e.get("kind", "")) == "SINGLE_ZOCKER" and str(e.get("winnerId", "")) == human_id:
					c["soloWins"] += 1
			"RELIC_PURCHASED":
				if str(e.get("playerId", "")) == human_id:
					c["relicsBought"] += 1
					relics_bought.append(str(e.get("relicId", "")))
			"RELIC_SOLD":
				if str(e.get("playerId", "")) == human_id:
					c["relicsSold"] += 1
			"SHOP_REROLLED":
				if str(e.get("playerId", "")) == human_id:
					c["rerolls"] += 1
			"BOSS_COUNTERED":
				if str(e.get("winnerId", "")) == human_id:
					c["bossCounters"] += 1
			"MOMENTUM_CHANGED":
				if str(e.get("playerId", "")) == human_id:
					mom["ups"] += 1 if int(e["level"]) > int(e["from"]) else 0
					mom["falls"] += 1 if int(e["level"]) < int(e["from"]) else 0
					mom["choices"] += 1 if int(e["level"]) >= 2 else 0          # rounds that ended with something to cash in
			"MOMENTUM_BANKED":
				if str(e.get("playerId", "")) == human_id:
					mom["cash"] += int(e["amount"])
					if not bool(e.get("final", false)):
						mom["banked"].append(int(e["from"]))
			"GAME_ENDED":
				winners = e.get("winnerIds", [])
	var contraband := {}
	var cu = state.get("contrabandUsed", null)
	if cu is Dictionary:
		for k in cu:
			if str(k).ends_with("_" + human_id):
				for sid in cu[k]:
					contraband[str(sid)] = int(contraband.get(str(sid), 0)) + 1
	var players: Array = state.get("players", [])
	var ranked := players.duplicate()
	ranked.sort_custom(func(a, b): return int(a.get("money", 0)) > int(b.get("money", 0)))
	var rank := 1
	for i in range(ranked.size()):
		if str(ranked[i].get("id", "")) == human_id:
			rank = i + 1
	var d := Time.get_date_dict_from_system()
	return {
		"v": VERSION,
		"date": "%04d-%02d" % [int(d["year"]), int(d["month"])],          # month only
		"mode": "RELIC" if is_relic else "CLASSIC",
		"players": players.size(),
		"difficulty": str(cfg.get("aiDifficulty", "NORMAL")),
		"adaptive": cfg.has("aiDifficulties"),
		"heat": int(cfg.get("ascension", 0)),
		"intro": ("relics" if bool(cfg.get("noHeadlines", false)) else ("extras" if bool(cfg.get("noBoss", false)) else "full")) if is_relic else "",
		"house": bool(cfg.get("houseRules", false)),
		"daily": cfg.has("dailyDate"),
		"rounds": int(state.get("round", 0)),
		"secs": session_secs,
		"resumed": resumed,
		"won": human_id in winners,
		"rank": rank,
		"counts": c,
		"relics": relics_bought,
		"contraband": contraband,
		"momentum": mom if state.get("momentum", null) is Dictionary else {},
	}


static func record(state: Dictionary, human_id: String, session_secs: int, resumed: bool) -> bool:
	if human_id == "":
		return false
	var entries := load_log()
	entries.append(entry_for(state, human_id, session_secs, resumed))
	if entries.size() > MAX_ENTRIES:
		entries = entries.slice(entries.size() - MAX_ENTRIES)
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"version": VERSION, "note": "local only, never sent", "entries": entries}))
	f.close()
	return true

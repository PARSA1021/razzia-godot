extends RefCounted
## v42: what this player has learned. One small file of its own (user://learning.json): not in the settings, not in a save.
##   practiced  the exercise in Sal's notebook was solved, or the thing was done at Sal's table
##   played     it was done in a real game (read from the engine's events)
##   tips       the one-time explanations already shown (by the moment they explain)
##   lesson     Sal's three rounds finished so far (0..3): the lesson resumes from the next one
## Opening a menu or a page never counts as learning.

const Settings = preload("res://ui/settings.gd")

## [id, title, the one line to remember, pages of the rules guide (ui/help_screen.gd)]
const CHAPTERS := [
	["seat", "자리에 앉기", "카드에 적힌 술집에만 낼 수 있어요.", [1, 2]],
	["money", "돈이 쌓이는 곳", "아무도 못 가져간 돈은 술집에 남아 다음 라운드로 쌓여요.", [7]],
	["raid", "경찰 단속", "혼자면 전부, 경찰이 오면 도박꾼은 빈손.", [4]],
	["nego", "협상", "눈이 가장 높은 사람이 제안, 나머지는 수락 또는 결투.", [5]],
	["duel", "결투", "눈 + 주사위, 높은 쪽이 남은 돈을 전부.", [6]],
	["rivals", "라이벌 읽기", "라이벌마다 성격과 고유 능력이 있어요.", [10]],
	["combo", "콤보", "돈을 벌 때마다 콤보 +1, 못 벌면 끊겨요.", [12]],
	["market", "암시장과 유물", "유물로 규칙을 비틀고, 3막 보스를 넘어서요.", [11]],
]
const LESSONS := 3
## what each round at Sal's table makes the player do
const LESSON_TEACHES := {1: ["seat"], 2: ["nego", "duel"], 3: ["money", "raid"]}
## a tip is not needed once its chapter was learned by doing
const TIP_CHAPTER := {"card": "seat", "extra": "money", "extra_ai": "money", "razzia": "raid", "nego": "nego", "respond": "nego", "duel": "duel", "combo": "combo"}

static var practiced := {}
static var played := {}
static var tips := {}
static var lesson := 0
static var _loaded := false


static func path() -> String:
	return Settings.test_file("learning.json")


static func ids() -> Array:
	return CHAPTERS.map(func(c): return c[0])


static func load_state() -> void:
	if _loaded:
		return
	_loaded = true
	practiced = {}
	played = {}
	tips = {}
	lesson = 0
	var raw = null
	if FileAccess.file_exists(path()):
		var js := JSON.new()                         # a damaged file is simply a blank notebook, never an error for the player
		if js.parse(FileAccess.get_file_as_string(path())) == OK:
			raw = js.data
	if raw is Dictionary:
		for pair in [["practiced", practiced], ["played", played]]:
			var src = raw.get(pair[0], [])
			if src is Array:
				for id in src:
					if id in ids():
						pair[1][id] = true
		var t = raw.get("tips", [])
		if t is Array:
			for k in t:
				tips[str(k)] = true
		var l = raw.get("lesson", 0)
		lesson = clampi(int(l), 0, LESSONS) if (l is float or l is int) else 0
		return
	# first start of this version: the graduation achievement is the only honest proof that Sal's rounds were PLAYED
	# (`tutorial_done` was also set by skipping them)
	var ach = preload("res://ui/records.gd").load_records().get("achievements", {})
	if ach is Dictionary and ach.has("graduate"):
		for i in range(1, LESSONS + 1):
			finish_lesson(i)


static func save() -> void:
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"version": 1, "practiced": practiced.keys(), "played": played.keys(), "tips": tips.keys(), "lesson": lesson}))


static func learned(id: String) -> bool:
	load_state()
	return practiced.has(id) or played.has(id)


static func count() -> int:
	load_state()
	return ids().filter(func(id): return learned(id)).size()


static func total() -> int:
	return CHAPTERS.size()


## the first chapter not learned yet ("" = all of them are)
static func next_chapter() -> String:
	for id in ids():
		if not learned(id):
			return id
	return ""


static func mark_practiced(id: String) -> bool:
	load_state()
	if practiced.has(id) or not (id in ids()):
		return false
	practiced[id] = true
	save()
	return true


static func mark_played(id: String) -> bool:
	load_state()
	if played.has(id) or not (id in ids()):
		return false
	played[id] = true
	save()
	return true


static func finish_lesson(n: int) -> void:
	load_state()
	for id in LESSON_TEACHES.get(n, []):
		practiced[id] = true
	lesson = maxi(lesson, clampi(n, 0, LESSONS))
	save()


## the round Sal's lesson continues from (1 when it was finished: then it is a repeat)
static func resume_round() -> int:
	load_state()
	return lesson + 1 if lesson < LESSONS else 1


## True once per player for each moment, and never for something he already learned by doing it.
static func wants_tip(key: String) -> bool:
	load_state()
	if tips.has(key):
		return false
	return not (TIP_CHAPTER.has(key) and learned(TIP_CHAPTER[key]))


static func tip_shown(key: String) -> void:
	load_state()
	tips[key] = true
	save()


static func replay_tips() -> void:
	load_state()
	tips = {}
	save()


## A real game's event: did `me` just do one of these things himself?
static func note_event(ev: Dictionary, me: String, combo := 0) -> void:
	if me == "":
		return
	match str(ev.get("type", "")):
		"BAR_RESOLVED":
			if str(ev.get("kind", "")) == "SINGLE_ZOCKER" and str(ev.get("winnerId", "")) == me:
				mark_played("seat")
			if str(ev.get("outcome", "")) == "DEAL" and str(ev.get("proposerId", "")) == me:
				mark_played("rivals")              # everyone took my offer: I read them right
		"MONEY_AWARDED":
			if str(ev.get("playerId", "")) == me and combo >= 3:
				mark_played("combo")
		"RAZZIA_ACTIVATED":
			if me in ev.get("razzias", []) and not (ev.get("shutOut", []) as Array).is_empty():
				mark_played("raid")
		"PROPOSAL_ACCEPTED":
			if str(ev.get("playerId", "")) == me:
				mark_played("nego")
		"PROPOSAL_MADE":
			if str(ev.get("proposerId", "")) == me:
				mark_played("nego")
		"DUEL_RESOLVED":
			if me in [str(ev.get("playerA", "")), str(ev.get("playerB", ""))]:
				mark_played("duel")
		"RELIC_TRIGGERED":
			if str(ev.get("playerId", "")) == me and str(ev.get("detail", "")) != "ASSET_LIQUIDATION":
				mark_played("market")

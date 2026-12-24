extends SceneTree
## v42: Sal's notebook. The exercises agree with the engine; only doing counts; progress is kept, repaired and migrated;
## Sal's lesson resumes at the round after the last finished one; everything works with a pad.
const L = preload("res://ui/learning.gd")
const Ex = preload("res://ui/learn/exercise.gd")
const Notebook = preload("res://ui/learn/notebook.gd")
const Settings = preload("res://ui/settings.gd")
const Eng = preload("res://engine/engine.gd")
const Plan = preload("res://ui/tutorial_plan.gd")
const Rec = preload("res://ui/records.gd")
const Game = preload("res://ui/game_screen.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
	print("  %s %s %s" % ["ok  " if c else "FAIL", n, x])


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _pad(button: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button as JoyButton
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _pick(nb, key: String) -> void:
	for b in nb.exercise.picks:
		if b.get_meta("pick") == key:
			b.pressed.emit()
	await _frames(3)


func _fresh(text = null) -> void:
	if FileAccess.file_exists(L.path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(L.path()))
	if text != null:
		var f := FileAccess.open(L.path(), FileAccess.WRITE)
		f.store_string(text)
		f.close()
	L._loaded = false
	L.load_state()


func _run() -> void:
	await process_frame
	Settings.load_settings()
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.reduce_motion = true
	root.size = Vector2i(1280, 800)
	root.content_scale_size = Vector2i(1280, 720)

	# ---- the answers come from the rules
	_ok("raid: the fee and the take match the engine", Ex.raid_take(60000, 0) == Eng.HOUSE_RAID_FEE and Ex.raid_take(40000, 2) == 40000)
	var worth := Ex.duel_worth(Ex.NEGO_RIVAL, Ex.NEGO_ME, Ex.NEGO_POT)
	_ok("deal: the answer is the smallest offer worth more than the duel", Ex.nego_answer() == 20000 and worth > 10000 and worth < 20000, str(worth))
	_ok("duel: calling is worth more than the offer", Ex.duel_worth(Ex.DUEL_ME, Ex.DUEL_RIVAL, Ex.DUEL_POT) > Ex.DUEL_OFFER)
	_ok("rivals: the measured hot-head", Ex.rivals_answer() == "Mack")
	_ok("relic: the coin helps", Eng.duel_win_probability(Ex.RELIC_ME + 1, Ex.RELIC_RIVAL, true) > Eng.duel_win_probability(Ex.RELIC_ME, Ex.RELIC_RIVAL, true))

	# ---- only doing counts
	_fresh()
	Settings.tutorial_done = true
	_ok("a new player has learned nothing, also when the tutorial was skipped", L.count() == 0 and L.lesson == 0)
	var nb = Notebook.new()
	root.add_child(nb)
	await _frames(8)
	for id in L.ids():
		nb._open(id)
		await _frames(2)
	nb._open_rules()
	await _frames(6)
	root.get_child(-1).close()
	await _frames(6)
	_ok("opening every chapter and the rules marks nothing", L.count() == 0)
	_ok("the notebook is back on top after the rules close", nb.visible)
	var wrong := {"seat": "LINCOLNS", "money": "JAZZ_HOUSE", "raid": "LINCOLNS", "nego": "5000", "duel": "ACCEPT", "rivals": "Rosie", "combo": "lost", "market": "informant"}
	var right := {"seat": ["THE_JUNGLE"], "money": ["COLIBRI"], "raid": ["HAVANA_BAR"], "nego": ["20000"], "duel": ["DUEL"], "rivals": ["Mack"], "combo": ["solo", "deal", "raid"], "market": ["lucky_coin"]}
	var bad := []
	for id in L.ids():
		nb._open(id)
		await _frames(2)
		await _pick(nb, wrong[id])
		if L.learned(id) or nb.exercise.result != "no":
			bad.append(id + ": wrong pick counted")
		for k in right[id]:
			await _pick(nb, k)
		if not L.practiced.has(id) or nb.exercise.result != "ok":
			bad.append(id + ": right pick did not count")
	_ok("every chapter: a wrong pick explains and can be retried, the right one is stamped", bad.is_empty(), str(bad))
	_ok("a lost practice duel still counts (the choice was right)", await _lost_duel(nb))
	_ok("all done: the button leads to a real game", nb._next.text == Settings.I18n.t("진짜 게임 시작"))
	nb.close()
	await _frames(4)

	# ---- kept, repaired, migrated
	L._loaded = false
	L.load_state()
	_ok("progress survives a restart", L.count() == L.total())
	_fresh("{ half written")
	_ok("a damaged file is a blank notebook", L.count() == 0)
	_fresh('{"practiced": "x", "played": [3, "duel", "nonsense"], "lesson": 99, "tips": null}')
	_ok("odd values are dropped, good ones kept", L.count() == 1 and L.learned("duel") and L.lesson == L.LESSONS)
	Rec.path = Settings.test_file("learn_records.json")
	Rec.grant_graduation()
	_fresh()
	_ok("an old graduate keeps Sal's three rounds", L.lesson == 3 and L.learned("seat") and L.learned("raid") and not L.learned("market"))

	# ---- a real game's events
	_fresh('{"practiced": []}')
	L.note_event({"type": "BAR_RESOLVED", "kind": "SINGLE_ZOCKER", "winnerId": "P2"}, "P1")
	L.note_event({"type": "RAZZIA_ACTIVATED", "razzias": ["P1"], "shutOut": []}, "P1")
	L.note_event({"type": "MONEY_AWARDED", "playerId": "P1", "amount": 5000}, "P1", 2)
	_ok("what others did, or what did not work, is not mine", L.count() == 0)
	L.note_event({"type": "BAR_RESOLVED", "kind": "SINGLE_ZOCKER", "winnerId": "P1"}, "P1")
	L.note_event({"type": "RAZZIA_ACTIVATED", "razzias": ["P1"], "shutOut": ["P3"]}, "P1")
	L.note_event({"type": "MONEY_AWARDED", "playerId": "P1", "amount": 5000}, "P1", 3)
	L.note_event({"type": "DUEL_RESOLVED", "playerA": "P4", "playerB": "P1"}, "P1")
	_ok("what I did in a game is marked as played", L.played.keys() == ["seat", "raid", "combo", "duel"], str(L.played.keys()))

	# ---- the lesson resumes
	_fresh('{"practiced": []}')
	for r in [2, 3]:
		var st := Plan.state_at(r)
		_ok("Sal's table can be set up at round %d as planned" % r, not st.is_empty() and int(st["round"]) == r and not Plan.human_target(st).is_empty())
	L.finish_lesson(1)
	_ok("leaving after round 1 resumes at round 2", L.resume_round() == 2 and L.learned("seat") and not L.learned("duel"))
	var game = Game.new()
	root.add_child(game)
	game.begin_tutorial(2)
	var g := 0
	while g < 1500 and (game.tutorial == null or game.tutorial.mode == ""):
		g += 1
		await process_frame
	_ok("the resumed lesson speaks at round 2, round 1 already stamped", int(game.disp.get("round", 0)) == 2 and game.tutorial._track.done == [true, false, false], str(game.disp.get("round", 0)))
	game.queue_free()
	await _frames(4)
	L.finish_lesson(2)
	L.finish_lesson(3)
	_ok("a finished lesson starts again from round 1", L.resume_round() == 1 and L.lesson == 3)

	# ---- by pad only
	_fresh('{"practiced": []}')
	nb = Notebook.new()
	root.add_child(nb)
	await _frames(10)
	_ok("the first exercise has the focus", root.gui_get_focus_owner() in nb.exercise.picks)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A)
	_ok("D-pad + A solves it, focus moves on to the next chapter", L.practiced.has("seat") and root.gui_get_focus_owner() == nb._next)
	await _pad(JOY_BUTTON_A)
	await _frames(6)
	_ok("A opens the next chapter", nb.chapter == "money" and root.gui_get_focus_owner() in nb.exercise.picks)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(6)
	_ok("RB turns the page", nb.chapter == "raid")
	await _pad(JOY_BUTTON_B)
	await _frames(4)
	_ok("B closes it", not is_instance_valid(nb) or nb.is_queued_for_deletion())

	print("LEARNING TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)


func _lost_duel(nb) -> bool:
	nb._open("duel")
	await _frames(2)
	nb.exercise.forced_roll = [1, 6]
	await _pick(nb, "DUEL")
	return nb.exercise.result == "ok" and "11" in KoreanWrap.strip(nb.exercise._say.text)

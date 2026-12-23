extends SceneTree
## v20 focus audit: opens every screen a controller player meets and walks it with real D-pad presses.
##   godot --headless --path . --script res://tools/focus_audit.gd -- [w=1280 h=800] [only=menu|classic|relic] [out=/tmp/focus.json] [shots=/tmp/fa]
## Exits 1 when any screen has a problem (run_all_tests.sh runs the menu and the classic game; the relic run takes ~4 min).
## Per screen:
##  * start   - is something focused when the screen opens (or after the first D-pad press: InputModeManager's recovery)?
##  * reach   - every visible, enabled, focusable control on the screen that the D-pad can get to from the start
##             (breadth-first: focus a control, press up / down / left / right, see where focus goes)
##  * missed  - the ones it cannot reach (a pad player can never press them)
##  * escaped - a press that moved focus OUT of a modal to the screen behind it
##  * dead    - focus landing on a hidden / disabled control, or on nothing
##  * nofocus - buttons whose theme draws no focus frame (a pad player cannot see where they are)
## A screen's "scope" is the top modal when one is open, else the screen.
const Settings = preload("res://ui/settings.gd")
const SaveStore = preload("res://ui/save_store.gd")
const Eng = preload("res://engine/engine.gd")
const AI = preload("res://ai/ai.gd")
const Game = preload("res://ui/game_screen.gd")

var args := {}
var report: Array = []
var main: Control
var rng := AI.new_rng(11)
var shots := ""


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _pad(b: int) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b as JoyButton
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _focus() -> Control:
	return root.gui_get_focus_owner()


static func _focusable(c: Control, vp_rect: Rect2) -> bool:
	if not c.is_visible_in_tree() or c.focus_mode == Control.FOCUS_NONE or c.is_queued_for_deletion():
		return false
	if c is BaseButton and (c as BaseButton).disabled:
		return false
	if c.has_meta("no_auto_focus") and not (c is BaseButton):
		return false
	if not (c is BaseButton or c is Range or c is LineEdit or c is ItemList or c is TabBar):
		return false
	var r := c.get_global_rect()
	return r.size.x > 2.0 and r.size.y > 2.0 and vp_rect.intersects(r)


func _label(c: Control) -> String:
	if c == null:
		return "<none>"
	var t := ""
	if c is Button:
		t = (c as Button).text.strip_edges().replace("\n", " ")
	if t == "" and c.tooltip_text != "":
		t = c.tooltip_text.left(24)
	return "%s%s" % [c.name, (" '%s'" % t.left(30)) if t != "" else ""]


func _draws_focus(c: Control) -> bool:
	if not (c is BaseButton):
		return true
	if c.has_method("_draw") and c.get_script() != null:
		return true                       # custom-drawn controls draw their own focus (card views, bar views)
	var sb := c.get_theme_stylebox("focus")
	return sb != null and not (sb is StyleBoxEmpty)


## the scope a pad player is confined to: the top ModalStack entry, or an open ModalFrame / panel on the board
func _scope(screen: Node) -> Node:
	var ms: Node = root.get_node_or_null("ModalStack")
	if ms != null and ms.has_method("top"):
		var t = ms.call("top")
		if t != null and is_instance_valid(t) and (t as Control).is_visible_in_tree():
			return t
	return screen


func audit(name: String, screen: Node, opts := {}) -> void:
	# prompts arm their focus after a short guard (W.arm_focus: 0.45 s of real time, whatever the frame rate)
	await create_timer(float(opts.get("settle", 0.8)), true, false, true).timeout
	await _frames(3)
	var sc = opts.get("scope", null)
	if sc != null and not is_instance_valid(sc):
		print("FOCUS %-26s (closed before it could be audited)" % name)
		return
	var scope: Node = sc if sc != null else _scope(screen)
	var vp := root.get_visible_rect()
	var all: Array = []
	for n in scope.find_children("*", "Control", true, false):
		if _focusable(n, vp):
			all.append(n)
	var start := _focus()
	var start_ok := start != null and scope.is_ancestor_of(start) and _focusable(start, vp)
	var recovered := false
	if not start_ok:
		await _pad(JOY_BUTTON_DPAD_DOWN)
		start = _focus()
		recovered = start != null and scope.is_ancestor_of(start)
	var reached := {}
	var escaped: Array = []
	var dead: Array = []
	var queue: Array = []
	if start != null and scope.is_ancestor_of(start):
		queue.append(start)
		reached[start] = true
	var steps := 0
	while not queue.is_empty() and steps < 400:
		var qc = queue.pop_front()
		if not is_instance_valid(qc):
			continue                      # a page that rebuilt itself on the last press (help pages)
		var c: Control = qc
		for dir in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
			if not is_instance_valid(c) or not c.is_visible_in_tree():
				break
			c.grab_focus()
			await _frames(1)
			await _pad(dir)
			steps += 1
			var f := _focus()
			if f == null:
				dead.append("%s -%d-> <none>" % [_label(c), dir])
				continue
			if not scope.is_ancestor_of(f) and f != scope:
				escaped.append("%s -> %s" % [_label(c), _label(f)])
				continue
			if not _focusable(f, vp):
				dead.append("%s -> %s (hidden/disabled)" % [_label(c), _label(f)])
				continue
			if not reached.has(f):
				reached[f] = true
				queue.append(f)
	var missed: Array = []
	for c in all:
		if not reached.has(c) and is_instance_valid(c):
			missed.append(_label(c))
	var nofocus: Array = []
	for c in all:
		if is_instance_valid(c) and not _draws_focus(c):
			nofocus.append(_label(c))
	var row := {"screen": name, "controls": all.size(), "reached": reached.size(), "start": _label(start),
		"start_ok": start_ok, "recovered_by_first_press": recovered, "missed": missed, "escaped": escaped, "dead": dead, "nofocus": nofocus}
	report.append(row)
	print("FOCUS %-26s %2d/%2d reached  start=%s%s  missed=%d escaped=%d dead=%d nofocus=%d" % [name, reached.size(), all.size(),
		"ok" if start_ok else ("recovered" if recovered else "NONE"), "" if start_ok else (" (" + _label(start) + ")"), missed.size(), escaped.size(), dead.size(), nofocus.size()])
	for m in missed:
		print("      missed  ", m)
	for e in escaped.slice(0, 4):
		print("      escaped ", e)
	for d in dead.slice(0, 4):
		print("      dead    ", d)
	if shots != "":
		if start != null and is_instance_valid(start):
			start.grab_focus()
		await _frames(3)
		root.get_texture().get_image().save_png("%s_%s.png" % [shots, name])


## the table's hand / venues are not GUI-focus controls: the board moves its own highlight (focus_idx) with the D-pad
func audit_board(name: String) -> void:
	await create_timer(0.8, true, false, true).timeout
	var lst: Array = _game._focus_list()
	var start_ok: bool = _game.focus_idx >= 0
	var seen := {}
	for i in range(lst.size() + 1):
		if _game.focus_idx >= 0:
			seen[_game.focus_idx] = true
		await _pad(JOY_BUTTON_DPAD_RIGHT)
	for i in range(lst.size() + 1):
		await _pad(JOY_BUTTON_DPAD_LEFT)
		if _game.focus_idx >= 0:
			seen[_game.focus_idx] = true
	var missed := []
	for i in lst.size():
		if not seen.has(i):
			missed.append("item %d" % i)
	var f := _focus()
	var stray: Array = [] if f == null or not (f is Button) else ["gui focus on %s while the hand is driven by the D-pad" % _label(f)]
	report.append({"screen": name, "controls": lst.size(), "reached": seen.size(), "start": "focus_idx=%d" % _game.focus_idx,
		"start_ok": start_ok, "recovered_by_first_press": not start_ok and not seen.is_empty(), "missed": missed, "escaped": [], "dead": stray, "nofocus": []})
	print("FOCUS %-26s %2d/%2d reached  start=%s  missed=%d (board highlight, D-pad cycles)%s" % [name, seen.size(), lst.size(), "ok" if start_ok else "NONE", missed.size(), (" STRAY " + str(stray)) if not stray.is_empty() else ""])
	if shots != "":
		await _frames(3)
		root.get_texture().get_image().save_png("%s_%s.png" % [shots, name])


func _btn(from: Node, names: Array) -> Button:
	for b in from.find_children("*", "Button", true, false):
		if not (b.is_visible_in_tree() and not b.disabled):
			continue
		for t in names:
			if b.name == t or t in (b as Button).text:
				return b
	return null


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.split("=")
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	shots = str(args.get("shots", ""))
	var w := int(args.get("w", 1280))
	var h := int(args.get("h", 800))
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(720, 1280) if h > w else Vector2i(1280, 720)
	Settings.load_settings()
	Settings.tutorial_done = true
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.dialogue_on = false
	Settings.speed_name = "fast"
	SaveStore.path = Settings.test_file("focus_audit.json")
	SaveStore.clear()
	await _pad(JOY_BUTTON_A)                  # the player holds a pad from the start
	var only := str(args.get("only", ""))
	if only in ["", "menu"]:
		await _menu_screens()
	if only in ["", "classic"]:
		await _game_screens(false)
	if only in ["", "relic"]:
		await _game_screens(true)
	var out := str(args.get("out", "/tmp/focus_audit.json"))
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	var bad := 0
	for r in report:
		bad += r["missed"].size() + r["escaped"].size() + r["dead"].size() + (0 if (r["start_ok"] or r["recovered_by_first_press"]) else 1)
	print("FOCUS AUDIT: %d screens, %d problems -> %s" % [report.size(), bad, out])
	quit(0 if bad == 0 and not report.is_empty() else 1)


func _menu_screens() -> void:
	main = load("res://ui/main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	await audit("menu", main.current)
	var play := main.current.find_child("PlayButton", true, false) as Button
	if play != null:
		play.grab_focus()
		await _pad(JOY_BUTTON_A)
		await _frames(20)
		await audit("menu_table_setup", main.current)
		await _pad(JOY_BUTTON_B)
		await _frames(20)
	for spec in [["menu_help", ["LearnButton", "게임 배우기"]], ["menu_records", ["RecordsButton", "기록"]], ["menu_settings", ["SettingsButton", "환경 설정", "설정"]]]:
		var b := _btn(main.current, spec[1])
		if b == null:
			print("FOCUS %-26s (button not found)" % spec[0])
			continue
		b.grab_focus()
		await _pad(JOY_BUTTON_A)
		await _frames(25)
		await audit(spec[0], main.current)
		if spec[0] == "menu_help":
			main.current._help._open_rules()          # v42: the rules guide opens from the notebook
			await _frames(25)
			await audit("menu_rules", main.current)
			await _help_tabs()
			await _pad(JOY_BUTTON_B)
			await _frames(25)
		await _pad(JOY_BUTTON_B)
		await _frames(25)
		var back := _focus()
		report[-1]["focus_after_close"] = _label(back)
		print("      focus after closing: %s" % _label(back))
	main.queue_free()
	await _frames(5)


## the help's category row is driven by LB / RB (tab_prev / tab_next), like every tab row in the game
func _help_tabs() -> void:
	var help := _find_script(main, "help_screen.gd")
	if help == null:
		return
	var seen := {}
	for i in 10:                                  # from the first chapter (the D-pad audit above may have turned pages)
		await _pad(JOY_BUTTON_LEFT_SHOULDER)
		await _frames(2)
	for i in 10:
		seen[str(help.get("_page"))] = true
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		await _frames(4)
	var row: Dictionary = report[-1]
	row["tabs_reached_by_shoulder"] = seen.size()
	var cats := []
	for m in row["missed"]:
		cats.append(m)
	if seen.size() >= row["missed"].size():
		row["missed_but_on_shoulders"] = row["missed"]
		row["missed"] = []
	print("      category row by LB/RB: %d categories reached -> %s" % [seen.size(), "the D-pad-missed category buttons are covered" if row["missed"].is_empty() else "STILL MISSING"])


## plays bot games and stops on each human prompt type once, hands it to a real prompt, audits it, answers it by pad
var _game
var _want := {}
var _stop_at := ""


func _game_screens(relic: bool) -> void:
	var tag := "relic_" if relic else ""
	_want = {"SELECT_CARD": tag + "card_select", "PLACE_EXTRA_MONEY": tag + "extra_money", "MAKE_PROPOSAL": tag + "nego_propose", "RESPOND": tag + "nego_respond"}
	var cfg := {"playerCount": 4, "seed": int(args.get("seed", 21)) + (100 if relic else 0), "humanPlayerId": "P1", "aiDifficulty": "NORMAL",
		"names": ["나", "Vito", "Lola", "Mack"]}
	if relic:
		cfg["relics"] = []
		cfg["ascension"] = 0
		cfg.merge(preload("res://ui/records.gd").relic_intro_flags(true), true)
	Engine.time_scale = 4.0
	_game = Game.new()
	_game.autosave_enabled = false
	_game.bot = _bot
	root.add_child(_game)
	var seen_result := [false]
	_game.result_board_shown.connect(func():
		if not seen_result[0]:
			seen_result[0] = true
			_game.bot = Callable())               # the board now waits for a real press
	_game.idle.connect(_on_idle)
	_game.begin(Eng.create_game(cfg))
	var t0 := Time.get_ticks_msec()
	var targets := [tag + "round_result", tag + "duel_roll"] + ([tag + "starter_relic", tag + "black_market"] if relic else [tag + "game_over"])
	_game_over_wait = not relic
	_game.event_played.connect(func(ev):
		if str(ev["type"]) == "GAME_ENDED":
			_ended = true
			_game.bot = Callable())                       # the final board waits for a real press
	while is_instance_valid(_game) and Time.get_ticks_msec() - t0 < int(args.get("budget_ms", 240000)):
		if _want.is_empty() and _stop_at == "" and targets.all(func(k): return _audited.has(k)):
			break
		await _frames(5)
		var starter := _find_script(_game, "starter_relic_modal.gd")
		if starter != null and not _audited.has(tag + "starter_relic"):
			_audited[tag + "starter_relic"] = true
			await audit(tag + "starter_relic", _game, {"scope": starter})
			await _answer_modal(starter)
		var market := _find_script(_game, "black_market_panel.gd")
		if market != null and not _audited.has(tag + "black_market"):
			_audited[tag + "black_market"] = true
			await audit(tag + "black_market", _game, {"scope": market})
			await _pad(JOY_BUTTON_B)                # leave the market the pad way
			await _frames(10)
			if is_instance_valid(market) and market.is_inside_tree() and not bool(market.get("_closed_once")):
				market.call("_on_close_pressed")
				report[-1]["dead"].append("B did not close the black market")
			_game.bot = _bot
		if seen_result[0] and not _audited.has(tag + "round_result"):
			_audited[tag + "round_result"] = true
			await audit(tag + "round_result", _game)
			var next := _focus()
			if next is Button:
				(next as Button).grab_focus()
				await _pad(JOY_BUTTON_A)            # the board's primary button, pressed by pad
			if not relic:
				_game.bot = _bot                    # relic: the black market opens only for a real player; bot after it
		if _stop_at != "":
			var key := _stop_at
			_stop_at = ""
			if key.ends_with("card_select") or key.ends_with("extra_money"):
				await audit_board(key)
			else:
				await audit(key, _game, {"scope": _board_scope()})
			if not _audited.has(tag + "pause_panel") and key.ends_with("card_select"):
				_audited[tag + "pause_panel"] = true
				await _pad(JOY_BUTTON_START)
				await _frames(10)
				var ex: Node = _game.modal_layer.get_node_or_null("ExitConfirm")
				if ex != null:
					await audit(tag + "pause_panel", _game, {"scope": ex})
					await _pad(JOY_BUTTON_B)
					await _frames(10)
					report[-1]["focus_after_close"] = "board highlight focus_idx=%d, gui=%s" % [_game.focus_idx, _label(_focus())]
					print("      focus after closing: %s" % report[-1]["focus_after_close"])
			if key.ends_with("nego_propose"):
				await _press_text(_game.nego, ["제안 전달"])        # answer the way a pad player does
				_game.bot = _bot
			elif key.ends_with("nego_respond"):
				await _press_kind(_game.nego, "DUEL")             # call the duel: the roll prompt is audited next
				_await_roll = true
			else:
				_game.bot = _bot
				_game._human_action.emit(_answer(_pending))
		if _await_roll:
			var rb := _find_button(_game.nego, ["주사위 던지기"])
			if rb != null:
				_await_roll = false
				_audited[tag + "duel_roll"] = true
				await audit(tag + "duel_roll", _game, {"scope": _game.nego})
				rb.grab_focus()
				await _pad(JOY_BUTTON_A)
				_game.bot = _bot
		if _game_over_wait and _ended and not _audited.has(tag + "game_over"):
			var over := _find_game_over()
			if over != null:
				_audited[tag + "game_over"] = true
				await audit(tag + "game_over", _game, {"scope": over})
	var left := targets.filter(func(k): return not _audited.has(k))
	if not left.is_empty() and is_instance_valid(_game):
		var open := []
		for n in _game.find_children("*", "Control", true, false):
			if (n is ModalFrame or n.get_script() != null and str(n.get_script().resource_path).contains("panel")) and (n as Control).is_visible_in_tree():
				open.append("%s(%s)" % [n.name, str(n.get_script().resource_path).get_file() if n.get_script() != null else ""])
		print("FOCUS (not reached in time: %s; round %s phase %s; open: %s; focus %s)" % [left, _game.state.get("round"), _game.state.get("phase"), open, _label(_focus())])
	if is_instance_valid(_game):
		_game.queue_free()
	await _frames(5)
	Engine.time_scale = 1.0


var _audited := {}
var _await_roll := false
var _game_over_wait := false
var _ended := false


func _find_button(from: Node, texts: Array) -> Button:
	if from == null or not is_instance_valid(from):
		return null
	for b in from.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and not (b as Button).disabled:
			for t in texts:
				if t in (b as Button).text:
					return b
	return null


func _press_text(from: Node, texts: Array) -> void:
	var b := _find_button(from, texts)
	if b != null:
		b.grab_focus()
		await _pad(JOY_BUTTON_A)
		await _frames(4)


func _press_kind(from: Node, kind: String) -> void:
	for b in from.find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and str(b.get_meta("kind", "")) == kind:
			(b as Button).grab_focus()
			await _pad(JOY_BUTTON_A)
			await _frames(4)
			if is_instance_valid(b) and str(b.get_meta("kind", "")) == kind and (b as Button).is_visible_in_tree():
				await _pad(JOY_BUTTON_A)                   # a two-step answer (select, then confirm)
			return


## the end-of-game board: the newest visible ModalFrame on the game screen once GAME_ENDED has played
func _find_game_over() -> Node:
	var best: Node = null
	for n in _game.find_children("*", "Control", true, false):
		if n is ModalFrame and (n as Control).is_visible_in_tree():
			best = n
	return best
var _pending: Dictionary = {}


func _board_scope() -> Node:
	if _game.nego != null and _game.nego.visible:
		return _game.nego
	return _game


func _on_idle(p: Dictionary) -> void:
	var t := str(p["type"])
	if _want.has(t) and _game.bot.is_valid():
		_stop_at = _want[t]
		_want.erase(t)
		_pending = p
		_game.bot = Callable()                   # this prompt waits for real input


func _answer(p: Dictionary) -> Dictionary:
	var v := Eng.get_public_view(_game.state, "P1")
	return _bot(p, v, _game)


func _bot(pending: Dictionary, view: Dictionary, _g) -> Dictionary:
	match pending["type"]:
		"SELECT_CARD":
			return {"type": "SELECT_CARD", "playerId": "P1", "cardId": AI.choose_card(view, rng)}
		"PLACE_EXTRA_MONEY":
			return {"type": "PLACE_EXTRA_MONEY", "playerId": "P1", "barId": AI.choose_extra_bar(view, rng)}
		"MAKE_PROPOSAL":
			return {"type": "MAKE_PROPOSAL", "playerId": "P1", "allocations": AI.make_proposal(view, rng)}
		"RESPOND":
			return {"type": "RESPOND", "playerId": "P1", "response": AI.respond_to_proposal(view, rng)}
	return {}


func _answer_modal(m: Node) -> void:
	if m.has_method("_on_confirm_selected"):
		m.call("_on_confirm_selected")
	await _frames(5)


func _find_script(from: Node, file: String) -> Node:
	if not is_instance_valid(from):
		return null
	for n in from.find_children("*", "Control", true, false):
		var s = n.get_script()
		if s != null and str(s.resource_path).ends_with(file) and (n as Control).is_visible_in_tree():
			return n
	return null

extends SceneTree
## QA: Menu modal stress + live theme/language switch + full Relic Mode UI flow (real mouse clicks).
##   godot --headless --fixed-fps 60 --path . --script res://tests/qa_relic_and_menu_test.gd
const Settings = preload("res://ui/settings.gd")
const SaveStore = preload("res://ui/save_store.gd")
const RelicManager = preload("res://engine/relic_manager.gd")

var checks := 0
var fails: Array = []
var started := false


func _ok(label: String, cond: bool, info: String = "") -> void:
	checks += 1
	if not cond:
		fails.append(label)
	print("  %s %s %s" % ["ok  " if cond else "FAIL", label, info])


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _click_at(canvas_pos: Vector2) -> void:
	var pos: Vector2 = root.get_final_transform() * canvas_pos
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	Input.parse_input_event(m)
	await _frames(2)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = pos
		e.global_position = pos
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		Input.parse_input_event(e)
		await _frames(2)


func _click(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	await _click_at(c.get_global_rect().get_center())


func _process(_d: float) -> bool:
	if started:
		return false
	started = true
	_run.call_deferred()
	return false


func _run() -> void:
	Settings.load_settings()
	var saved := [Settings.music_on, Settings.sfx_on, Settings.dialogue_on, Settings.tutorial_done, Settings.speed_name, Settings.theme, Settings.language, Settings.last_game_mode, Settings.coach_on]
	Settings.music_on = false
	Settings.sfx_on = false
	Settings.dialogue_on = false
	Settings.tutorial_done = true
	Settings.coach_on = false
	Settings.speed_name = "FAST"
	Settings.set_language("ko")
	Settings.theme = "noir"
	Engine.time_scale = 4.0
	SaveStore.path = Settings.test_file("qa_relic_menu.json")
	SaveStore.clear()

	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	var main: Control = load("res://ui/main.tscn").instantiate()
	root.add_child(main)
	await _frames(20)

	# 1. PLAY opens the table setup; it closes by its button and by Esc, and reopens intact (seats, styles, start)
	var menu: Control = main.current
	var play_btn: Button = menu.find_child("PlayButton", true, false)
	await _click(play_btn)
	await _frames(8)
	_ok("TableSetupModal opens from PLAY", menu.has_node("TableSetupModal"))
	var close_btn: Button = null
	for b in menu.get_node("TableSetupModal").find_children("*", "Button", true, false):
		if b.text == "닫기":
			close_btn = b
	await _click(close_btn)
	await _frames(8)
	_ok("TableSetupModal closes cleanly", not menu.has_node("TableSetupModal"))
	await _click(play_btn)
	await _frames(8)
	_ok("TableSetupModal reopens with seats 3-8, two styles and a start button", menu.has_node("TableSetupModal") and menu.find_child("Seats8", true, false) != null and menu.find_child("StyleRELIC", true, false) != null and menu.find_child("NewGameButton", true, false) != null)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames(8)
	_ok("TableSetupModal closes via Esc", not menu.has_node("TableSetupModal"))

	# 2. SettingsModal: circus theme removed, noir fixed, modal stays clickable after menu rebuild
	var set_btn: Button = menu.find_child("SettingsButton", true, false)
	await _click(set_btn)
	await _frames(8)
	_ok("SettingsModal opens", menu.has_node("SettingsModal"))
	var circus_btn: Button = null
	for b in menu.get_node("SettingsModal").find_children("*", "Button", true, false):
		if "서커스" in b.text:
			circus_btn = b
	_ok("Circus theme option is removed and theme stays noir", circus_btn == null and Settings.theme == "noir")
	# Trigger _build_content while SettingsModal is open (simulates language switch or orientation change)
	menu._build_content()
	await _frames(8)
	var sclose: Button = menu.find_child("SettingsClose", true, false)
	_ok("SettingsClose button exists after menu rebuild", sclose != null)
	await _click(sclose)
	await _frames(8)
	_ok("SettingsClose click works after menu rebuild (not blocked by MenuFit)", not menu.has_node("SettingsModal"))

	# 3. PLAY -> Syndicate Run -> Take a seat -> Relic Mode -> StarterRelicModal -> Round 1 -> BlackMarketPanel -> Round 2
	await _click(menu.find_child("PlayButton", true, false))
	await _frames(8)
	var synd_card: Button = menu.find_child("StyleRELIC", true, false)
	_ok("the Syndicate Run style is offered in the table setup", synd_card != null and synd_card.is_visible_in_tree())
	await _click(synd_card)
	await _frames(6)
	await _click(menu.find_child("NewGameButton", true, false))
	await _frames(25)

	var game: Control = main.current
	_ok("Entered main game in Relic Mode", game != menu and game.get("state") != null and RelicManager.is_relic_mode(game.state))
	var starter_btn: Button = null
	for i in range(60):
		for b in game.modal_layer.find_children("*", "Button", true, false):
			if b.name == "SelectButton" and b.is_visible_in_tree():
				starter_btn = b
				break
		if starter_btn != null:
			break
		await _frames(2)
	_ok("StarterRelicModal appears with clickable SelectButton", starter_btn != null)
	await _click(starter_btn)
	await _frames(30)
	_ok("Starter relic granted to human player", not RelicManager.get_player_relics(game.state, game.human_id).is_empty())

	# Play through Round 1 until BlackMarketPanel opens and closes
	var saw_market := false
	var saw_sell_strip := false
	var saw_headline := false
	var reached_r2 := false
	for step in range(450):
		await _frames(4)
		if not is_instance_valid(game) or main.current != game:
			break
		if game.state.get("activeHeadline", null) != null:
			saw_headline = true
		if int(game.disp.get("round", 0)) >= 2 and game._awaiting_select:
			reached_r2 = true
			break
		# Skip HeadlineBanner if it's playing
		for c in game.get_children():
			if c.get_script() != null and str(c.get_script().resource_path).ends_with("headline_banner.gd"):
				saw_headline = true
				await _click_at(Vector2(640, 360))
				await _frames(6)
				break
		# Check BlackMarketPanel
		var market_close: Button = null
		for b in game.modal_layer.find_children("*", "Button", true, false):
			if b.is_visible_in_tree() and not b.disabled:
				if "물품 새로고침" in b.text or "구매" in b.text:
					saw_market = true
				if "매각" in b.text:
					saw_sell_strip = true
				if "암시장 방문" in b.text or "다음 라운드로" in b.text or "최종 결과" in b.text:
					market_close = b
		if market_close != null:
			# Detect if BlackMarketPanel is open (has _money_label / reroll)
			for c in game.modal_layer.get_children():
				if c.get_script() != null and str(c.get_script().resource_path).ends_with("black_market_panel.gd"):
					saw_market = true
			await _click(market_close)
			await _frames(10)
			continue
		if game.nego != null and game.nego.visible:
			var clicked_nego := false
			for b in game.nego._action_box.find_children("*", "Button", true, false):
				if not b.is_visible_in_tree() or b.disabled:
					continue
				var txt: String = str(b.text)
				for lbl in b.find_children("*", "Label", true, false):
					txt += " " + str(lbl.text)
				if "제안 전달" in txt or "수락" in txt or "주사위" in txt or "결과 확인" in txt:
					await _click(b)
					await _frames(8)
					clicked_nego = true
					break
			if clicked_nego:
				continue
			continue
		if game._awaiting_bar:
			await _click(game.bar_views[game.bar_order[0]])
			await _frames(8)
			continue
		if game._awaiting_select:
			if game.selected_view == null and not game.hand_views.is_empty():
				await _click(game.hand_views[0])
				await _frames(4)
			elif not game.confirm_btn.disabled:
				await _click(game.confirm_btn)
				await _frames(8)
			continue
	_ok("BlackMarketPanel opened after Round 1 in Relic Mode", saw_market)
	_ok("BlackMarketPanel displays owned relic 70% sell strip", saw_sell_strip)
	_ok("Round 2 Chicago Headline triggered cleanly", saw_headline)
	_ok("Closed BlackMarketPanel and reached Round 2 SELECT_CARD cleanly", reached_r2)

	# Restore settings
	Settings.music_on = saved[0]
	Settings.sfx_on = saved[1]
	Settings.dialogue_on = saved[2]
	Settings.tutorial_done = saved[3]
	Settings.speed_name = saved[4]
	Settings.theme = saved[5]
	Settings.set_language(saved[6])
	Settings.last_game_mode = saved[7]
	Settings.coach_on = saved[8]
	Settings.save_settings()
	SaveStore.clear()
	print("QA RELIC & MENU: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	if not fails.is_empty():
		print("FAILED: ", fails)
	quit(0 if fails.is_empty() else 1)


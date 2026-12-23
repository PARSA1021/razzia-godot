extends Control
## Board base: shared state, the views, small helpers. Everything else builds on it.
## Part of the board, split by topic (Phase 27). The final class is ui/game_screen.gd; each file extends the
## previous one, so every part sees the shared state and helpers below it. Presentation only: the engine decides.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const SaveStore = preload("res://ui/save_store.gd")
const Notebook = preload("res://ui/learn/notebook.gd")
const Learning = preload("res://ui/learning.gd")
const Records = preload("res://ui/records.gd")
const DialogueScene = preload("res://ui/dialogue_scene.gd")
const Characters = preload("res://ui/characters.gd")
const SummaryScreen = preload("res://ui/summary_screen.gd")
const Trace = preload("res://ui/flow_trace.gd")
const SoundPanel = preload("res://ui/sound_panel.gd")
const SettingsPanel = preload("res://ui/settings_panel.gd")
const Audio = preload("res://ui/audio.gd")
const IMM = preload("res://platform/input_mode_manager.gd")
const FeltTable = preload("res://ui/felt_table.gd")
const CardView = preload("res://ui/card_view.gd")
const BarView = preload("res://ui/bar_view.gd")
const MoneyCard = preload("res://ui/money_card_view.gd")
const RaidFX = preload("res://ui/raid_fx.gd")
const ComboMeter = preload("res://ui/combo_meter.gd")
const NegoPanel = preload("res://ui/nego_panel.gd")
const Eng = preload("res://engine/engine.gd")
const RelicManager = preload("res://engine/relic_manager.gd")
const Util = preload("res://engine/util.gd")
const Ctl = preload("res://controller/match_controller.gd")

signal exit_requested
signal new_game_requested
signal idle(pending)              # the board waits for the human (used by tests)
signal event_played(ev)
signal nego_opened                 # event panel opened (used by screenshot tests)
signal result_board_shown          # the round-result board is on screen (used by screenshot tests)
signal tutorial_finished(choice)    # "play" | "menu" (Sal's tutorial is over or was skipped)
signal _human_action(action)

# ---- game
var state: Dictionary = {}
var ctl
var human_id := "P1"
var names := {}
var bot: Callable = Callable()    # test hook: func(pending, view, screen) -> action
var ai_script: Callable = Callable()   # test hook: MatchController.script_ai for a staged table (the tutorial sets its own)
var tutorial: Control = null      # Sal's tutorial director (Phase 24), only on the tutorial table
const TutorialDirector = preload("res://ui/tutorial_director.gd")
const TutorialPlan = preload("res://ui/tutorial_plan.gd")
var autosave_enabled := true

# ---- display model (what the screen currently shows; advanced only by replayed events)
var disp := {}

# ---- layout
var landscape := true
var u := 1.0
var _built := false
var _table_rect := Rect2()
var _tray_rect := Rect2()

# ---- nodes
var bar_order: Array = []
var bar_views := {}
var chips := {}
var hand_views: Array = []
var strip_views := {}
var table_cards := {}
var selected_view: Control = null
var my_selected_id := ""
var stat_deck
var pile
var stat_round
var stat_table
var me_chip
var exit_btn: Button
var opp_btn: Button
var opp_panel: Control
var now_label: Label
var relic_tray: HBoxContainer
var felt: FeltTable
var felt_state := ""
var confirm_btn: Button
var _stage_preview: Control = null   # v22: ui/board/stage_preview.gd, the left end of the centre stage while choosing
var confirm_note: Label = null     # v22: under PLAY: where the chosen card goes ("→ SCARLET ALIBI"), or what to do first
var skip_btn: Button
var dim: ColorRect
var nego
var fx_layer: Control
var combo_meter: Control = null
var modal_layer: Control
var _peek_frame: Node = null          # v19: the open round board, which the "peek" action (Tab / LT / L2) lifts while held
var toast_label: Label
var toast_mgr: ToastManager = null
var _overflow_checker: OverflowChecker = null
var _relic_popup: Control = null
var final_badge: Label

# ---- flow flags
var skip := false: set = _set_skip
var _alive := true
var _session_ms := 0                 # v16 play log: when this session of the game began
var _resumed_session := false
var _grid_bottom := 0.0
var _land_x0 := 0.0
var _land_x1 := 0.0
var _round_reason := {}         # barId -> short Korean reason, derived from BAR_RESOLVED (display only)
var _round_awards := {}        # playerId -> [{bar, amount}] for this round (display only; the engine owns the money)
var _round_relic_awards := {}  # playerId -> [{relic_id, name, amount}] for accurate settlement display
var _round_triggered_relics := {} # relic_id -> true for status chip priority sorting
var _round_top_bar := ""       # v40: the richest venue when the cards were turned over
var _my_duel := {}             # v40: my last duel this round: {"won", "chance"} (for the look-back line)
var _round_plays: Array = []   # this round's revealed cards (public): [{playerId, barId, type, dieSymbol}]
var _money_flying := 0          # money cards still flying deck -> venue (the next prompt waits for them, see _settle_money_flights)
var _awaiting_select := false
var _awaiting_bar := false
var _opp_open := false
var focus_idx := -1        # keyboard / gamepad focus: hand card index (select phase) or bar index (extra-money phase)
var _active_intel: Dictionary = {}   # The Informant's intel for the current SELECT_CARD phase (kept visible across hover/focus)


func _set_skip(v: bool) -> void:
	if v != skip:
		Trace.log("skip", "%s -> %s  by %s  (select=%s bar=%s)" % [skip, v, Trace.caller(), _awaiting_select, _awaiting_bar])
	skip = v


## Keys for the pause panel. The game screen does not process while the tree is paused, so Esc / B / Start would not
## reach it; this small node runs always and closes the panel - unless something opened on top of it (help) has the key.
class PauseKeys extends Node:
	var screen: Control

	func _init(s: Control) -> void:
		screen = s
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _input(event: InputEvent) -> void:
		if not screen.is_inside_tree() or not screen.get_tree().paused:
			return
		var ml: Control = screen.modal_layer
		if not ml.has_node("ExitConfirm") or ml.get_child(ml.get_child_count() - 1).name != "ExitConfirm":
			return
		var pause: bool = InputMap.has_action("pause") and event.is_action_pressed("pause")
		if (event.is_action_pressed("ui_cancel") or pause) and not (event is InputEventKey and event.echo):
			Audio.play("panel_close")
			screen._close_pause()
			get_viewport().set_input_as_handled()


## A pause that really pauses: the table, the AI turn and every animation stop where they are, so the round cannot end
## behind the panel. The panel itself keeps running (PROCESS_MODE_ALWAYS on modal_layer), and so does the audio host.
func _set_paused(on: bool) -> void:
	if not is_inside_tree():
		return
	modal_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = on


## Is a full-screen overlay up right now? (cutscene / help / records / summary sit at z_index >= 60; the round-result and
## game-over boards live in modal_layer; the negotiation panel answers for itself.)
func _overlay_open() -> bool:
	if nego != null and nego.visible:
		return true
	if modal_layer != null:
		for c in modal_layer.get_children():
			if c.name != "Coach" and not c.is_queued_for_deletion():
				return true          # the first-game tip does not count: it never blocks the table
	for c in get_children():
		# Layers that are always on screen are not overlays: the (empty) modal layer is checked above, toasts never take
		# input, and the debug overflow checker only draws. Counting them blocked keyboard / gamepad card picks.
		if c == modal_layer or c == toast_mgr or c == _overflow_checker:
			continue
		if c is Control and c.visible and c.z_index >= 60:
			return true
	return false


## ===================================================================== setup

## `actions`: human actions recorded after the checkpoint (SaveStore); they are re-applied so nothing already decided is asked again.
var tutorial_mode := false
var tutorial_from := 1            # the round Sal's lesson starts at


var _tutorial_halted := false


## ===================================================================== layout

## State tint of the felt: the whole table subtly shifts mood (police blue/red, tense amber, gold at the end, climax & headlines).
const FELT_TINTS := {
	"razzia": Color("1b3a6b"),
	"nego": Color("6b4a14"),
	"end": Color("7a5f1c"),
	"final": Color("691c18"),
	"blackout": Color("101b3d"),
	"crackdown": T.BURGUNDY,
	"gala": Color("6b4f18"),
}


var opp_rail_pos := Vector2.ZERO
var opp_rail_w := 0.0
var _hand_metrics := {}
var _strip_metrics := {}
var compact := false              # phone landscape (Phase 29): see board_layout _layout_landscape
var _chip_k := 1.0                 # rail chips grow by this in the phone layout


## Hand = a gentle fan. Layout (targets) is computed here; the cards just tween towards their targets, so selection,
## hover, focus, removal and re-sorting all share one code path and never snap.
const FAN_DEG := 5.0


## ===================================================================== helpers

func _is_fast_forward_held() -> bool:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return true
	if Input.is_action_pressed("ui_accept") or Input.is_action_pressed("ui_select") or Input.is_action_pressed("skip_anim"):
		return true
	if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_ENTER):
		return true
	if Input.is_action_pressed("tab_next"):
		return true
	for pad in Input.get_connected_joypads():
		if Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > 0.5:
			return true
	return false


func _tween() -> Tween:
	var tw := create_tween()
	if skip or Settings.reduce_motion:
		tw.set_speed_scale(100.0)
	elif Settings.speed_name == "FAST":
		tw.set_speed_scale(2.0)
	return tw


func _wait(sec: float) -> void:
	var t := Settings.hold(sec)
	while t > 0.0 and not skip and _alive:
		await get_tree().process_frame
		if get_tree().paused:
			continue                      # the pause panel is open: the clock stops with the table
		var dt := get_process_delta_time()
		if _is_fast_forward_held():
			dt *= 4.0
		t -= dt


var _now_fn: Callable = Callable()        # how the current narration line was built (re-run when the language changes)


## v23: the line has two voices. A prompt (what to do now) stays bright; a narration (what just happened, from the
## engine replay) is dimmer, because the venue itself now shows the outcome (BarView.stamp) and the line is only a log.
var _now_narration := false
var _i_submitted := false          # v25: PLAY pressed this round (the engine's CARD_SELECTED comes a moment later)
var _rank_at_round_start := {}      # v23: places when the round began (board_results._show_rank_shifts)


func _set_now_voice(narration: bool) -> void:
	_now_narration = narration
	now_label.add_theme_color_override("font_color", T.TEXT_DIM.darkened(0.12) if narration else T.TEXT)


func _now(text: String) -> void:
	_now_fn = Callable()
	_set_now_voice(false)
	now_label.text = text              # a fixed line is a translation key: the label translates it by itself, live
	queue_redraw()


## A narration line put together from values: kept as a function, so a language switch rebuilds it in the new language
## at once (Phase 29) instead of waiting for the next event.
func _now_live(fn: Callable, prompt := false) -> void:
	_now_fn = fn
	_set_now_voice(not prompt)
	now_label.text = str(fn.call())
	queue_redraw()


func _refresh_now() -> void:
	if _now_fn.is_valid():
		now_label.text = str(_now_fn.call())
		queue_redraw()


var _toast_token := 0
var _toast_queue: Array = []


func _hide_toast() -> void:
	_toast_token += 1
	_toast_queue.clear()
	if toast_mgr != null and is_instance_valid(toast_mgr):
		toast_mgr.clear_all()
	if toast_label != null and is_instance_valid(toast_label):
		toast_label.visible = false


func _toast(text: String, sec: float = 2.5, income_amount: int = 0) -> void:
	if toast_mgr != null and is_instance_valid(toast_mgr):
		toast_mgr.push(text, clampf(sec, 1.8, 3.5), income_amount)
		return
	var hold := clampf(sec, 2.0, 4.5)
	if toast_label == null or not is_instance_valid(toast_label):
		return
	if toast_label.visible and toast_label.text != text:
		if _toast_queue.size() < 2:
			_toast_queue.append({"text": text, "sec": clampf(sec, 2.0, 3.6)})
		return
	_show_toast_now(text, hold)


func _show_toast_now(text: String, sec: float) -> void:
	if toast_label == null or not is_instance_valid(toast_label):
		return
	_toast_token += 1
	var tok := _toast_token
	toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tfs := int(round(17.0 * u))
	toast_label.add_theme_font_size_override("font_size", tfs)
	var tf: Font = toast_label.get_theme_font("font")
	var lane_x0: float = _land_x0 if (landscape and _land_x1 > _land_x0 + 120.0) else 20.0 * u
	var lane_x1: float = _land_x1 if (landscape and _land_x1 > _land_x0 + 120.0) else (size.x - 20.0 * u)
	var lane_w: float = maxf(260.0 * u, lane_x1 - lane_x0)
	var max_w := minf(700.0 * u, lane_w - 24.0 * u)
	var line_w: float = tf.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs).x if tf != null else 340.0
	var pad_x := 48.0 * u
	var want_w := clampf(line_w + pad_x, minf(240.0 * u, max_w), max_w)
	var inner_w := maxf(120.0, want_w - pad_x)
	var text_h := float(tfs) * 1.4
	if tf != null:
		text_h = tf.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, inner_w, tfs, 2).y
	# Hard-clamp toast height so Godot Label autowrap can NEVER balloon vertically over the board
	var want_h := clampf(text_h + 18.0 * u, 38.0 * u, 76.0 * u)
	# Set explicit size BEFORE text to avoid width=0 single-char-per-line reflow glitches
	toast_label.custom_minimum_size = Vector2(want_w, want_h)
	toast_label.size = Vector2(want_w, want_h)
	toast_label.text = text
	toast_label.visible = true
	toast_label.modulate.a = 1.0
	# Park in the open green-felt corridor right below the 6 club posters (never covering clubs or hand)
	var px := lane_x0 + (lane_w - want_w) * 0.5
	var py := clampf(10.0 * u, 8.0, 22.0)
	if _grid_bottom > 20.0:
		py = _grid_bottom + 14.0 * u
		if _tray_rect.size.y > 0.0 and py + want_h > _tray_rect.position.y - 6.0 * u:
			py = maxf(_grid_bottom + 4.0 * u, _tray_rect.position.y - want_h - 6.0 * u)
	toast_label.position = Vector2(clampf(px, 8.0, maxf(8.0, size.x - want_w - 8.0)), clampf(py, 8.0, maxf(8.0, size.y - want_h - 8.0)))
	toast_label.z_index = 52
	# Token-guarded timer: older toasts can NEVER wipe out newer toasts early
	get_tree().create_timer(sec, true, false, true).timeout.connect(func():
		if tok != _toast_token or not is_instance_valid(toast_label):
			return
		if not _toast_queue.is_empty():
			var nxt: Dictionary = _toast_queue.pop_front()
			_show_toast_now(str(nxt["text"]), float(nxt["sec"]))
		else:
			toast_label.visible = false)


## "  (나)" / "  (you)" after MY name when I chose one; nothing when the name already is the default "나" / "You"
func _me_tag(pid) -> String:
	return T.me_tag(names, str(pid), human_id)


func _nm(pid) -> String:
	return T.display_name(names, str(pid))


## ===================================================================== first-game guide (Phase 19)

## A short tip at the moment it is needed, shown at most once per game and only while `Settings.coach_on` is on
## (it turns itself off after one finished game). The card body ignores the mouse, so it never swallows a click on the
## board underneath; only its own button does. Each tip disappears as soon as the move it explains is made.
var _coach_shown := {}
var _coach_panel: Control = null


func _is_me(pid) -> bool:
	return pid == human_id


## v28: how long the game lasts. A round is the last one when the money cards left at its start are no more than one
## round's deal (engine RULE-028: perRound = venues + 1), so from the deck left AFTER this round's deal:
## total rounds = this round + ceil(left / perRound). Set at ROUND_STARTED (replay) and on resume (board_info).
var _total_rounds := 0
var _deck_full := 0


func _rounds_total_from(round_n: int, deck_after_deal: int) -> int:
	var per := maxi(1, int(state.get("perRound", 7)))
	return round_n + int(ceil(float(maxi(0, deck_after_deal)) / float(per)))


## v45: what the TABLE has shown so far. The engine is always ahead of the replay (it has already dealt the next round while this
## one is still being turned over), so a HUD that reads the live state tells the ending early: rivals' new relics and momentum,
## next round's headline, a feud nobody has seen yet. While events are replayed the HUD reads this copy, moved forward by the
## events themselves (_shown_event); the rest of the time it is simply the live state.
const SHOWN_KEYS := ["relics", "momentum", "vendettas", "bloodPactStacks", "activeHeadline", "boss", "act"]
var _replaying := false
var _shown := {}


func _shown_dict(key: String) -> Dictionary:
	var v = shown_state().get(key, null)
	return v if v is Dictionary else {}


func shown_state() -> Dictionary:
	return _shown if (_replaying and not _shown.is_empty()) else state


## Taken right before my answer goes to the engine: the table as I saw it when I decided.
func _hold_shown() -> void:
	_shown = state.duplicate(false)
	for k in SHOWN_KEYS:
		if _shown.has(k) and (_shown[k] is Dictionary or _shown[k] is Array):
			_shown[k] = _shown[k].duplicate(true)
	_shown["events"] = (state.get("events", []) as Array).slice(0)


## One replayed event moves the shown table forward.
func _shown_event(ev: Dictionary) -> void:
	if _shown.is_empty():
		return
	(_shown["events"] as Array).append(ev)
	var pid := str(ev.get("playerId", ""))
	match str(ev["type"]):
		"ROUND_STARTED":
			for k in ["boss", "act", "bloodPactStacks", "vendettas"]:       # the round everybody is about to see
				if state.has(k):
					_shown[k] = state[k].duplicate(true) if (state[k] is Dictionary or state[k] is Array) else state[k]
			_shown["activeHeadline"] = null
		"HEADLINE_ANNOUNCED":
			var hl = state.get("activeHeadline", null)
			if hl is Dictionary:
				_shown["activeHeadline"] = (hl as Dictionary).duplicate(true)
		"RELIC_PURCHASED", "RELIC_SOLD":
			if not _is_me(pid) and _shown.get("relics", null) is Dictionary:         # mine: taken from the market at once
				var own: Array = _shown["relics"].get(pid, []) if _shown["relics"].get(pid, null) is Array else []
				own.erase(str(ev.get("relicId", "")))
				if str(ev["type"]) == "RELIC_PURCHASED":
					own.append(str(ev.get("relicId", "")))
				_shown["relics"][pid] = own
		"MOMENTUM_CHANGED":
			if RelicManager.momentum_on(_shown):
				_shown["momentum"]["lv"][pid] = int(ev.get("level", 0))
		"MOMENTUM_BANKED":
			if RelicManager.momentum_on(_shown):
				_shown["momentum"]["lv"][pid] = 0
		"VENDETTA_SET":
			if not (_shown.get("vendettas", null) is Dictionary):
				_shown["vendettas"] = {}
			_shown["vendettas"][str(ev.get("victimId", ""))] = {"target": str(ev.get("targetId", "")), "ttl": 2}
		"RELIC_TRIGGERED":
			if str(ev.get("detail", "")) == "VENDETTA_BOUNTY" and _shown.get("vendettas", null) is Dictionary:
				_shown["vendettas"].erase(pid)


## The market is played on the live table: what I bought, sold and cashed in there is mine from that moment.
func _shown_take_mine() -> void:
	if _shown.is_empty() or human_id == "":
		return
	for k in ["relics"]:
		if state.get(k, null) is Dictionary and _shown.get(k, null) is Dictionary and state[k].has(human_id):
			_shown[k][human_id] = state[k][human_id].duplicate(true)
	if RelicManager.momentum_on(state) and RelicManager.momentum_on(_shown):
		_shown["momentum"]["lv"][human_id] = RelicManager.momentum_level(state, human_id)


## v44: the meter shows my momentum as the engine holds it now (sitting down, resuming, leaving the market).
func _sync_momentum() -> void:
	if combo_meter == null or not is_instance_valid(combo_meter):
		return
	combo_meter.momentum = RelicManager.momentum_on(state)
	if combo_meter.momentum and human_id != "":
		combo_meter.set_momentum(RelicManager.momentum_level(state, human_id), RelicManager.momentum_pay(state, human_id))


const MOMENTUM_KIND := {"SOLO": "독차지", "DEAL": "합의", "DUEL": "결투 승리", "RAID": "단속 성공", "BUST": "단속에 걸림", "EMPTY": "단속 허탕", "LOST": "결투 패배"}


func _update_hud() -> void:
	var vs := shown_state()
	var rnd := int(disp["round"])
	var tot := maxi(_total_rounds, rnd)
	stat_round.value = ("%d / %d" % [rnd, tot]) if _total_rounds > 0 else "%d" % rnd
	stat_round.progress = (float(rnd) / float(tot)) if _total_rounds > 0 else -1.0
	stat_deck.value = tr("%d 장") % int(disp["deck"])
	if _deck_full <= 0:
		_deck_full = maxi(1, int(pile.total))
	stat_deck.progress = clampf(float(disp["deck"]) / float(_deck_full), 0.0, 1.0)
	stat_deck.tooltip_text = tr("남은 머니카드 %d장 · 라운드마다 %d장씩 술집에 깔려요") % [int(disp["deck"]), int(state.get("perRound", 7))]
	pile.count = int(disp["deck"])
	var total := 0
	for id in bar_order:
		total += int(disp["bar_money"][id])
	stat_table.value = T.money(total)
	var is_final := bool(disp["final"])
	var left := tot - rnd                      # rounds after this one
	stat_round.title = tr("최종 라운드") if is_final else (tr("%d라운드 남음") % (left + 1) if (_total_rounds > 0 and left + 1 <= 3) else tr("라운드"))
	stat_round.tooltip_text = (tr("라운드 %d / %d · 이번 라운드 뒤 %d라운드 남음") % [rnd, tot, left]) if _total_rounds > 0 else ""
	stat_round.short_title = tr("최종") if is_final else (tr("%d 남음") % (left + 1) if (_total_rounds > 0 and left + 1 <= 3) else "")
	stat_round.accent = is_final or (_total_rounds > 0 and left + 1 <= 3)
	final_badge.visible = false
	var my_v_target: String = RelicManager.get_vendetta_target(vs, human_id) if RelicManager.is_relic_mode(state) else ""
	var run_boss_id: String = RelicManager.boss_id(vs) if RelicManager.is_relic_mode(state) else ""
	for pid in chips:
		var c = chips[pid]
		c.dealer = pid == disp["croupier"]
		c.is_ready = bool(disp["ready"].get(pid, false))
		c.is_boss = (run_boss_id != "" and pid == run_boss_id)
		if RelicManager.is_relic_mode(state):
			var their_target: String = RelicManager.get_vendetta_target(vs, pid)
			c.vendetta = (pid != human_id) and (their_target == human_id or my_v_target == pid)
			var raw_rels: Array = vs.get("relics", {}).get(pid, []) if (vs.get("relics", null) is Dictionary and vs["relics"].get(pid, null) is Array) else []
			c.relic_ids = raw_rels
			if pid != human_id:
				var tip_lines: Array = []
				var plbl := str(Characters.info(c.personality).get("label", ""))
				var tell := Characters.tell_for(c.player_name, c.personality)
				tip_lines.append(("%s · %s" % [c.player_name, plbl]) if plbl != "" else c.player_name)
				if tell != "":
					tip_lines.append("%s: %s" % [tr("성향"), tell])
				var heat_n := RelicManager.momentum_level(vs, pid)
				c.heat = heat_n
				if heat_n > 0:
					tip_lines.append(tr("기세 %d") % heat_n + (" · " + tr("챙기면 %s") % T.money(RelicManager.momentum_pay(vs, pid)) if RelicManager.momentum_pay(vs, pid) > 0 else ""))
				if not raw_rels.is_empty():
					var rnames: Array = []
					for rid_v in raw_rels:
						rnames.append(RelicManager.display_name(str(rid_v)))
					tip_lines.append("%s: %s" % [tr("보유 유물"), ", ".join(rnames)])
				c.tooltip_text = "\n".join(tip_lines)
		else:
			c.vendetta = false
			c.relic_ids = []
	if me_chip != null and is_instance_valid(me_chip):
		var mine: Array = vs.get("relics", {}).get(human_id, []) if (RelicManager.is_relic_mode(state) and vs.get("relics", null) is Dictionary and vs["relics"].get(human_id, null) is Array) else []
		me_chip.relic_ids = mine
		me_chip.tooltip_text = (tr("내 유물 보기") + " · " + str(mine.size())) if not mine.is_empty() else ""
	_update_relic_tray()


## v27: the list of my relics (ui/board/my_relics_dialog.gd), above every modal layer.
var _my_relics_open := false


func _open_my_relics() -> void:
	if _my_relics_open or not RelicManager.is_relic_mode(state):
		return
	_my_relics_open = true
	_close_relic_popup()
	var layer := CanvasLayer.new()
	layer.layer = 12
	add_child(layer)
	var dlg = preload("res://ui/board/my_relics_dialog.gd").new()
	layer.add_child(dlg)
	var focus_back: Control = get_viewport().gui_get_focus_owner()
	dlg.tree_exited.connect(func():
		_my_relics_open = false
		layer.queue_free()
		if focus_back != null and is_instance_valid(focus_back) and focus_back.is_visible_in_tree():
			focus_back.grab_focus())
	Audio.play("page")
	dlg.open(state, human_id)


func _close_relic_popup() -> void:
	if _relic_popup != null and is_instance_valid(_relic_popup):
		_relic_popup.queue_free()
		_relic_popup = null


func _update_relic_tray() -> void:
	var vs := shown_state()
	if relic_tray == null or not is_instance_valid(relic_tray):
		return
	_close_relic_popup()
	for c in relic_tray.get_children():
		c.queue_free()
	if not RelicManager.is_relic_mode(state):
		relic_tray.visible = false
		return
	var relics: Array = RelicManager.get_player_relics(vs, human_id)
	var hl = vs.get("activeHeadline", null)
	var has_hl: bool = hl is Dictionary and not hl.is_empty()
	var has_boss: bool = RelicManager.has_boss(vs)
	var was_vis := relic_tray.visible
	if relics.is_empty() and not has_hl and not has_boss:
		relic_tray.visible = false
		if was_vis and _built and has_method("_relayout"):
			call_deferred("_relayout")
		return
	relic_tray.visible = true
	if not was_vis and _built and has_method("_relayout"):
		call_deferred("_relayout")

	# Build priority-sorted status chips: 0=Boss, 1=This Round Event, 2=Triggered Relics, 3=Other Relics
	var specs: Array = []
	if has_boss:
		var act_n: int = clampi(int(vs.get("act", RelicManager.act_for(vs))), 1, 3)
		var asc_n: int = int(state.get("ascension", 0))
		var b_info: Dictionary = vs["boss"]
		var b_name: String = str(b_info.get("name", ""))
		var trick_k: String = str(b_info.get("trick", "SHAKEDOWN"))
		var t_def: Dictionary = RelicManager.BOSS_TRICKS.get(trick_k, {})
		var t_title: String = str(t_def.get("title_en" if Settings.language == "en" else "title_ko", trick_k))
		var t_desc: String = str(t_def.get("desc_en" if Settings.language == "en" else "desc_ko", ""))
		var act_lbl: String = (tr("제%d막") % act_n) + ((" · " + (tr("열기 %d") % asc_n)) if asc_n > 0 else "") + (" · " + b_name)
		specs.append({
			"priority": 0, "group": "boss", "icon": T.system_icon("status_boss"),
			"text": act_lbl, "tip": "%s: %s" % [t_title, t_desc],
			"bg": T.WALNUT, "border": T.RAID_RED if act_n >= 3 else Color("a84b42"), "fg": Color("ffd7d7"),
			"on_click": func(): _toast("%s · %s — %s" % [b_name, t_title, t_desc], 3.2),
		})
	if has_hl:
		var hl_title: String = str(hl.get("title_en" if Settings.language == "en" else "title_ko", ""))
		var hl_desc: String = str(hl.get("desc_en" if Settings.language == "en" else "desc_ko", ""))
		specs.append({
			"priority": 1, "group": "event", "icon": T.system_icon("status_event"),
			"text": hl_title, "tip": hl_desc,
			"bg": T.WALNUT_HI, "border": T.GOLD, "fg": T.GOLD_LIGHT,
			"on_click": func(): _toast("%s — %s" % [hl_title, hl_desc], 3.2),
		})
	if not relics.is_empty():
		# v27: the head of the tray says what I own and opens the full list (playtest: "which relics did I buy?")
		var r_ico: Texture2D = T.relic_icon(str(relics[0].get("id", "")))
		specs.append({
			"priority": -1, "group": "mine", "icon": r_ico,
			"text": tr("내 유물 %d") % relics.size(), "tip": tr("내 유물 보기") + " (E / RB)",
			"bg": T.WALNUT_HI, "border": T.GOLD, "fg": T.GOLD_LIGHT,
			"on_click": func(): _open_my_relics(),
		})
	for r in relics:
		var rid: String = str(r.get("id", ""))
		var r_name: String = RelicManager.display_name(rid)
		var r_desc: String = tr(str(r.get("desc_en" if Settings.language == "en" else "desc", "")))
		var stats: Dictionary = RelicManager.get_relic_stats(vs, human_id, rid)
		var trig_cnt: int = int(stats.get("triggers", 0))
		var earned_amt: int = int(stats.get("amount", 0))
		var stat_suffix := ""
		if earned_amt >= 1000:
			stat_suffix = " +%s" % T.money_compact(earned_amt)
		elif trig_cnt > 0:
			stat_suffix = " ×%d" % trig_cnt
		var triggered_now := bool(_round_triggered_relics.get(rid, false))
		specs.append({
			"priority": 2 if triggered_now else 3, "group": "relic", "icon": T.relic_icon(rid),
			"text": r_name + stat_suffix, "tip": r_desc,
			"bg": T.BG_PANEL_2 if triggered_now else T.BG_PANEL,
			"border": T.GOLD if triggered_now else T.FRAME_MUTED,
			"fg": T.GOLD if triggered_now else T.TEXT,
			"on_click": func():
				var s_now: Dictionary = RelicManager.get_relic_stats(vs, human_id, rid)
				var extra_txt := ""
				if int(s_now.get("amount", 0)) >= 1000:
					extra_txt = " · +" + T.money(int(s_now["amount"]))
				elif int(s_now.get("triggers", 0)) > 0:
					extra_txt = " · ×%d" % int(s_now["triggers"])
				_toast("%s — %s%s" % [r_name, r_desc, extra_txt], 3.2),
		})
	specs.sort_custom(func(a, b): return int(a["priority"]) < int(b["priority"]))

	# Measure strictly against relic_tray width and collapse overflow into a single "+N" chip (never clips right edge!)
	var avail_w := relic_tray.size.x if relic_tray.size.x > 60.0 else (maxf(320.0, size.x - 240.0 * u))
	var chip_px := int(round(maxf(T.MIN_SCREEN_PX, 12.0 * u)))
	var chip_f := T.font("ui", 700)
	var sep := 6.0 * u
	var reserve_more := 58.0 * u
	var used_w := 0.0
	var hidden_specs: Array = []

	var make_chip := func(sp: Dictionary) -> Button:
		var b := Button.new()
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
		b.text = str(sp["text"])
		b.icon = sp["icon"]
		b.expand_icon = true
		b.tooltip_text = str(sp["tip"])
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_PASS
		b.add_theme_font_override("font", chip_f)
		b.add_theme_font_size_override("font_size", chip_px)
		b.add_theme_color_override("font_color", sp["fg"])
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_stylebox_override("normal", W.sb(sp["bg"], sp["border"], 1, 5, Vector4(8, 3, 8, 3)))
		b.add_theme_stylebox_override("hover", W.sb((sp["bg"] as Color).lightened(0.12), T.GOLD, 1, 5, Vector4(8, 3, 8, 3)))
		b.add_theme_stylebox_override("pressed", W.sb((sp["bg"] as Color).darkened(0.1), T.GOLD, 1, 5, Vector4(8, 3, 8, 3)))
		b.custom_minimum_size = Vector2(0, maxf(26.0, 28.0 * u))
		b.pressed.connect(sp["on_click"])
		return b

	for i in range(specs.size()):
		var sp: Dictionary = specs[i]
		var est_w := chip_f.get_string_size(str(sp["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, chip_px).x + 38.0 * u
		var has_more_after := i < specs.size() - 1
		var budget := avail_w - (reserve_more if has_more_after else 0.0)
		if used_w + est_w <= budget or i == 0:
			relic_tray.add_child(make_chip.call(sp))
			used_w += est_w + sep
		else:
			hidden_specs.append(sp)

	if not hidden_specs.is_empty():
		var more_btn := Button.new()
		more_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
		more_btn.text = "+%d" % hidden_specs.size()
		more_btn.tooltip_text = tr("숨겨진 상태 칩 %d개 모두 보기") % hidden_specs.size()
		more_btn.add_theme_font_override("font", chip_f)
		more_btn.add_theme_font_size_override("font_size", chip_px)
		more_btn.add_theme_color_override("font_color", T.GOLD)
		more_btn.add_theme_stylebox_override("normal", W.sb(T.BG_PANEL_2, T.GOLD, 1, 5, Vector4(10, 3, 10, 3)))
		more_btn.add_theme_stylebox_override("hover", W.sb(T.WALNUT_HI, T.GOLD, 2, 5, Vector4(10, 3, 10, 3)))
		more_btn.custom_minimum_size = Vector2(44.0, maxf(26.0, 28.0 * u))
		more_btn.pressed.connect(func():
			if _relic_popup != null and is_instance_valid(_relic_popup):
				_close_relic_popup()
				return
			var pop := PanelContainer.new()
			pop.z_index = 58
			pop.add_theme_stylebox_override("panel", W.sb(Color(T.INK, 0.96), T.GOLD, 1, 6, Vector4(12, 10, 12, 10)))
			var flow := HFlowContainer.new()
			flow.add_theme_constant_override("h_separation", 6)
			flow.add_theme_constant_override("v_separation", 6)
			for sp2 in specs:
				flow.add_child(make_chip.call(sp2))
			pop.add_child(flow)
			var pw := minf(avail_w, 680.0 * u)
			pop.custom_minimum_size = Vector2(pw, 0)
			pop.position = Vector2(clampf(relic_tray.position.x + avail_w - pw, 12.0, maxf(12.0, size.x - pw - 12.0)), relic_tray.position.y + relic_tray.size.y + 6.0)
			add_child(pop)
			_relic_popup = pop)
		relic_tray.add_child(more_btn)


func _update_hot_bars() -> void:
	var max_m := 0
	for bid in bar_views:
		var m := int(disp.get("bar_money", {}).get(bid, 0))
		if m > max_m:
			max_m = m
	for bid in bar_views:
		var bv: BarView = bar_views[bid]
		if is_instance_valid(bv):
			var m := int(disp.get("bar_money", {}).get(bid, 0))
			bv.is_hot = (max_m >= 25000 and m == max_m)


func _set_bar_money(id: String, amount: int, dur: float = 0.25) -> void:
	disp["bar_money"][id] = amount
	var bv: BarView = bar_views[id]
	if amount <= 0:
		disp["bar_cards"][id] = 0
		if bv.extra_amount > 0:
			bv.set_extra(0, "")          # paid out: this round's extra money has left the venue with the rest
	bv.money_cards = int(disp["bar_cards"][id])
	bv.set_money(amount, Settings.dur(dur) if not skip else 0.0)
	_update_hot_bars()
	_update_hud()


func _set_player_money(pid: String, amount: int, dur: float = 0.4) -> void:
	disp["money"][pid] = amount
	if chips.has(pid):
		chips[pid].set_money(amount, Settings.dur(dur) if not skip else 0.0)
	_update_my_rank()


## v22: my place at the table on my own chip ("2위"): the number a player checks most, next to my money.
func _update_my_rank() -> void:
	if human_id == "" or not chips.has(human_id) or not is_instance_valid(chips[human_id]):
		return
	var mine := int(disp["money"].get(human_id, 0))
	var ahead := 0
	var anyone := mine > 0
	for pid in disp["money"]:
		if int(disp["money"][pid]) > 0:
			anyone = true
		if pid != human_id and int(disp["money"][pid]) > mine:
			ahead += 1
	chips[human_id].rank = (ahead + 1) if anyone else 0          # nothing to rank while every purse is still empty


## v23: places at the table, competition style (equal purses share a place). Empty while every purse is still $0.
func _table_ranks() -> Dictionary:
	var out := {}
	var any := false
	for pid in disp["money"]:
		if int(disp["money"][pid]) > 0:
			any = true
	if not any:
		return out
	for pid in disp["money"]:
		var mine := int(disp["money"][pid])
		var ahead := 0
		for q in disp["money"]:
			if int(disp["money"][q]) > mine:
				ahead += 1
		out[pid] = ahead + 1
	return out


## Small scale bump on a control (score feedback). Purely visual.
func _pop(c) -> void:
	if c == null or not is_instance_valid(c) or skip or Settings.reduce_motion:
		return
	c.pivot_offset = c.size / 2.0
	var tw := create_tween()
	tw.tween_property(c, "scale", Vector2(1.07, 1.07), Settings.dur(0.12) + 0.001).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "scale", Vector2.ONE, Settings.dur(0.2) + 0.001).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _float_text(text: String, from_global: Vector2, color: Color, size_k: float = 1.0, drift: float = 60.0) -> void:
	var l := W.label(text, int(round(26.0 * u * size_k)), color, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 6)
	fx_layer.add_child(l)
	l.size = Vector2(160.0 * u, 36.0 * u)
	l.position = from_global - fx_layer.global_position - Vector2(l.size.x / 2.0, 0)
	if Settings.reduce_motion:
		# reduced motion: no drifting, but the amount stays readable for a moment (a real timer: tweens are collapsed)
		get_tree().create_timer(1.2).timeout.connect(l.queue_free)
		return
	var tw := _tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - drift * u, Settings.dur(0.9) + 0.001)
	tw.tween_property(l, "modulate:a", 0.0, Settings.dur(0.9) + 0.001).set_delay(Settings.dur(0.5))
	tw.chain().tween_callback(l.queue_free)


func _float_pot_to_winner(amount: int, from_global: Vector2, to_global: Vector2) -> void:
	var l := W.label("+" + T.money(amount), int(round(20.0 * u)), T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	l.add_theme_constant_override("outline_size", 5)
	fx_layer.add_child(l)
	l.size = Vector2(140.0 * u, 30.0 * u)
	l.position = from_global - fx_layer.global_position - Vector2(l.size.x / 2.0, l.size.y / 2.0)
	if Settings.reduce_motion:
		get_tree().create_timer(0.8).timeout.connect(l.queue_free)
		return
	var tw := _tween()
	tw.set_parallel(true)
	var target := to_global - fx_layer.global_position - Vector2(l.size.x / 2.0, l.size.y / 2.0)
	tw.tween_property(l, "position", target, Settings.dur(0.55) + 0.001).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(l, "modulate:a", 0.0, Settings.dur(0.2) + 0.001)
	tw.chain().tween_callback(l.queue_free)



func _clear_highlights() -> void:
	for id in bar_views:
		bar_views[id].highlight = false
		bar_views[id].z_index = 0


func _card_dict(pc: Dictionary) -> Dictionary:
	return {"id": pc["cardId"], "type": pc["type"], "barId": pc["barId"], "dieSymbol": pc["dieSymbol"]}


## ===================================================================== venue info (Phase 17)

## What the board has SHOWN so far about the venue cards. Kept in step with the replay (not with the engine, which is
## already ahead while the board animates), and rebuilt from the event log on Continue. Nothing here is hidden state.
var _shown_discard := {}      # card id -> true: revealed in an earlier round, now on the discard pile (since the last reshuffle)
var _shown_table: Array = []  # card ids revealed this round (still on the table)
var _reshuffles := 0          # how often the discard pile went back into the deck


## Public play history, built from the events the board has already shown (CARDS_REVEALED): playerId -> [{bar, type, symbol}].
var _seen_plays := {}


## ---------------------------------------------------------------- dialogue scenes (Phase 14)

var _scene_big_duels := 0
var _scene_last_round := -9
var scenes_shown: Array = []          # kinds shown this game (tests read it)


func _ai_players() -> Array:
	var out := []
	for pl in state.get("players", []):
		if not pl.get("isHuman", false) and pl.get("personality") != null:
			out.append(pl)
	return out


## Mid-game scenes (big duel, raid, lead change) share one budget: at most 3 a game and never two rounds in a row,
## so the story punctuates the game instead of interrupting it. The opening, the last round and the end always play.
const MID_SCENES_MAX := 3
var _scene_mid := 0
var _leader_id := ""            # who was strictly first after the last round ("" = tie / nobody yet)


var _dealt_note_round := -1


## Await a tween, but let SKIP cut it short (a pause just holds it: the tween belongs to this screen).
func _run_tween(tw: Tween) -> void:
	while _alive and tw.is_valid() and tw.is_running():
		if skip:
			tw.kill()
			return
		await get_tree().process_frame


## The human dealer's extra card, shown while they choose (it then flies from there).
var _extra_held: Control = null


## Mouse/touch picking follows tree order, so cards created later (every round) must sit BELOW the dim layer, the negotiation
## panel and the modal layer, or they swallow clicks meant for a window drawn over them (the "back to menu?" panel bug).
func _add_below_overlays(n: Node) -> void:
	add_child(n)
	if dim != null and dim.get_parent() == self:
		move_child(n, dim.get_index())


var settle_mismatch := 0        # display record vs engine ROUND_ENDED totals (tests assert it stays 0)


var new_achievements: Array = []
var last_share_path := ""      # v30: where the result card was saved last (tests read it)
var last_extra: Dictionary = {}      # achievement ids unlocked by the game that just ended


## ---------------------------------------------------------------- defined in the parts above (ui/board/*.gd)
## The parts lower in the chain call these; the real bodies override them higher up.


func _add_strip_back(pid: String, animate: bool) -> void:
	pass


func _ev_game_ended(ev: Dictionary) -> void:
	pass


func _ev_round_ended(ev: Dictionary) -> void:
	pass


func _input(event: InputEvent) -> void:
	pass


func _on_bar_chosen(bar_id: String) -> void:
	pass


func _on_bar_info(bar_id: String) -> void:
	pass


func _on_confirm() -> void:
	pass


func _on_exit_pressed() -> void:
	pass


func _set_hand(cards: Array, animate: bool) -> void:
	pass


## ===================================================================== v27: "내 차례" banner (dealer's extra money)
const TurnBanner = preload("res://ui/board/turn_banner.gd")
var _turn_banner: Control = null


func _show_turn_banner(title: String, line: String, amount: int) -> void:
	_hide_turn_banner()
	var b := TurnBanner.new()
	b.title = title
	b.line = line
	b.amount = amount
	b.u = u
	b.z_index = 30
	add_child(b)
	_turn_banner = b
	_place_turn_banner()
	_coach_below_banner()


## a first-time note that was already open moves under the banner (it never covers "내 차례")
func _coach_below_banner() -> void:
	if _coach_panel == null or not is_instance_valid(_coach_panel) or _turn_banner == null or not is_instance_valid(_turn_banner):
		return
	var cr := Rect2(_coach_panel.position, _coach_panel.size)
	var br := Rect2(_turn_banner.position, _turn_banner.size)
	if cr.intersects(br):
		_coach_panel.position.y = br.end.y + 8.0 * u


func _place_turn_banner() -> void:
	if _turn_banner == null or not is_instance_valid(_turn_banner):
		return
	var h := clampf(84.0 * u, 64.0, 120.0)
	var r: Rect2
	if landscape and _table_rect.size.x > 200.0:
		# the top of the centre stage, right under the venues the player is about to touch (first-time notes go
		# under it: board_input._coach)
		h = clampf(70.0 * u, 58.0, 100.0)
		var w := minf(_table_rect.size.x - 24.0 * u, 620.0 * u)
		r = Rect2(_table_rect.get_center().x - w * 0.5, _table_rect.position.y + 8.0 * u, w, h)
	else:
		# portrait / small: just above the hand, the place the eye goes for "my move"
		var w := minf(size.x - 24.0 * u, 640.0 * u)
		var hy: float = float(_hand_metrics.get("y", size.y * 0.7)) if not _hand_metrics.is_empty() else size.y * 0.7
		h = maxf(h, 110.0)
		r = Rect2((size.x - w) * 0.5, hy - h - 16.0 * u, w, h)
	_turn_banner.position = r.position
	_turn_banner.size = r.size
	_coach_below_banner()


func _hide_turn_banner() -> void:
	if _turn_banner != null and is_instance_valid(_turn_banner):
		_turn_banner.queue_free()
	_turn_banner = null


## the hand steps back while the move is somewhere else (the dealer's extra money)
func _dim_hand(on: bool) -> void:
	for v in hand_views:
		if is_instance_valid(v):
			v.modulate = Color(1, 1, 1, 0.38) if on else Color.WHITE


func _note_my_duel(ev: Dictionary) -> void:
	var a := _is_me(str(ev["playerA"]))
	var mine := int(ev["scoreA"] if a else ev["scoreB"]) - int(ev["rollA"] if a else ev["rollB"])
	var theirs := int(ev["scoreB"] if a else ev["scoreA"]) - int(ev["rollB"] if a else ev["rollA"])
	_my_duel = {"won": _is_me(str(ev["winnerId"])), "chance": Eng.duel_win_probability(mine, theirs, str(ev["challengerId"]) == human_id)}

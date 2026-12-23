extends PanelContainer
## Negotiation + duel board shown over the table (docs/05 §11-14).
## It only DISPLAYS what the engine decided (RULE-034) and collects the human's answer:
##   ask_proposal(view)  -> allocations Dictionary      (human is the proposer)
##   ask_response(view)  -> "ACCEPT" | "DUEL"           (human answers an offer)
##   ask_roll()          -> returns when ROLL is tapped (human takes part in a duel)
## Everything else (open / set_proposal / set_mark / begin_duel / set_rolls / finish_duel) replays engine events.

const DealSlip = preload("res://ui/components/deal_slip.gd")
const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Eng = preload("res://engine/engine.gd")
const AI = preload("res://ai/ai.gd")
const NegoModel = preload("res://ai/nego_model.gd")
const Audio = preload("res://ui/audio.gd")
const Characters = preload("res://ui/characters.gd")
const Portrait = preload("res://ui/portrait.gd")
const RelicManager = preload("res://engine/relic_manager.gd")

signal decided(value)
signal opened                      # the panel has just been opened (used by screenshot tests)

var names := {}              # playerId -> display name
var human_id := ""
var u := 1.0                 # ui scale
var panel_width := 560.0
var landscape := false
var dock_x0 := 0.0             # landscape bottom dock: horizontal range the panel is centred in
var dock_x1 := 0.0
var wide_width := 700.0        # landscape bottom dock: panel width (canvas px)
var dock_limit_y := -1.0       # >= 0 (portrait): dock the panel to the bottom, never above this y, so the venue grid stays visible
var side := ""                # landscape: "left" / "right" = park the panel at that side of [side_x0, side_x1] so the target venue stays uncovered
## v23: "one place for one thing". On PC / Steam Deck / UMPC screens the panel is ANCHORED: always the right side, always the
## full table height, never narrower than the widest stage it has shown this session. Offer, answer, duel and settlement
## swap content inside that frame; the frame itself never moves (it used to go bottom -> side -> centre, and left / right by
## venue). The contested venue stays lit above the dim, and the panel's own header carries its art, name and pot.
var anchored := false
var _anchor_w := 0.0
var venue_order: Array = []       # v25: the board's venue order, for the little venue map in the header (anchored only)
const VenueMap = preload("res://ui/components/venue_map.gd")


func _venue_map(bar_id: String) -> Control:
	var mp := VenueMap.new()
	mp.setup(venue_order, bar_id, _fs(10) / 10.0)
	mp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mp.tooltip_text = ""
	return mp
var side_x0 := 0.0
var side_x1 := 0.0
var skipping: Callable = Callable()    # returns true while the player asked to skip

static var session_first_duel := true

var neg := {}                # NEGOTIATION_STARTED event
var proposal := {}           # playerId -> amount (empty until PROPOSAL_MADE)
var marks := {}              # playerId -> "ACCEPT" | "DUEL"

var _row_faces := {}
var _proposal_active := false
var _proposal_adjust: Callable
var _proposal_warn: Callable
var _proposal_presets: Array = []
var _proposal_preset_idx := 0
var _proposal_apply_preset: Callable

var _header: VBoxContainer
var _rows: VBoxContainer
var _split: Control
var _duel_box: VBoxContainer
var _action_box: VBoxContainer
var _dueled := false              # dice were rolled in this negotiation
var _slip: DealSlip          # the deal slip shown at the settlement
var _status: Label
var _speech: Label
var _speech_box: HBoxContainer
var _speech_face: Control
var _die_a: Control
var _die_b: Control
var _verdict_a: Label
var _src_a: Label
var _src_b: Label
var _verdict_b: Label
var _sum_a: Label
var _sum_b: Label
var _duel_banner: Label
## Duel stages (spec A..G). Each transition happens once; late / duplicate callbacks and stale tweens are ignored (token).
enum DuelPhase { NONE, INTRO, ROLLING, REVEAL, SETTLEMENT, REACTION, WAITING, DONE }
var duel_phase := DuelPhase.NONE
var _duel_token := 0
var _pot_label: Label
var _duel_tag: Label
var _bubble_a: Label
var _bubble_b: Label
var _flash := 0.0: set = _set_flash
var _card_a: PanelContainer
var _card_b: PanelContainer
var _face_a: Control
var _face_b: Control
var _duel_ev := {}
var _stake := 0                # what the duel winner takes (both proposals added; 0 = not known)
var _stage := 0                # 0 offer, 1 answer, 2 duel, 3 payout (the step bar in the header)
var _stage_box: HBoxContainer
var _roll_hint_label: Label = null
var _proposal_hint_label: Label = null


func _ready() -> void:
	add_to_group("focus_scope")               # v20: while the negotiation is open, the D-pad stays inside it
	var imm: Node = get_tree().root.get_node_or_null("InputModeManager") if get_tree() != null else null
	if imm != null and imm.has_signal("input_mode_changed"):
		imm.input_mode_changed.connect(_on_input_mode_changed)


func _current_input_mode() -> String:
	var imm: Node = get_tree().root.get_node_or_null("InputModeManager") if (is_inside_tree() and get_tree() != null) else null
	return str(imm.mode_name()) if (imm != null and imm.has_method("mode_name")) else "KEYBOARD_MOUSE"


func _roll_hint_text() -> String:
	var m := _current_input_mode()
	if m == "TOUCH":
		return tr("버튼을 길게 누르면 흔들기 · 떼면 굴리기")
	var g := InputPrompt.glyph_for("confirm_btn", get_tree() if is_inside_tree() else null)
	if m == "GAMEPAD":
		return tr("%s 길게 누르면 흔들기 · 놓으면 굴리기") % g
	return tr("클릭 / %s 길게 누르면 흔들기 · 놓으면 굴리기") % g


func _proposal_hint_text() -> String:
	var m := _current_input_mode()
	if m == "TOUCH":
		return T.t("슬라이더 · ±$5K로 금액 조절 · [제안 전달] 확정")
	elif m == "GAMEPAD":
		var tab_g := InputPrompt.glyph_for("tabs", get_tree() if is_inside_tree() else null)
		var ok_g := InputPrompt.glyph_for("confirm_btn", get_tree() if is_inside_tree() else null)
		var b_g := InputPrompt.glyph_for("close", get_tree() if is_inside_tree() else null)
		return T.t("D-패드 프리셋 · %s ±$5,000 · %s 확정 · %s 취소 불가") % [tab_g, ok_g, b_g]
	var kb_tab := InputPrompt.glyph_for("tabs", get_tree() if is_inside_tree() else null)
	return T.t("슬라이더 · %s ±$5,000 · [Enter] 확정") % kb_tab


func _on_input_mode_changed(_mode: int, _dev: int) -> void:
	if _roll_hint_label != null and is_instance_valid(_roll_hint_label):
		_roll_hint_label.text = _roll_hint_text()
	if _proposal_hint_label != null and is_instance_valid(_proposal_hint_label):
		_proposal_hint_label.text = _proposal_hint_text()


func _init() -> void:
	W.ensure_pad_bindings()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_style(false)
	minimum_size_changed.connect(_queue_fit)
	resized.connect(_queue_fit)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	add_child(vb)
	_header = VBoxContainer.new()
	vb.add_child(_header)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	vb.add_child(_rows)
	_split = Control.new()
	vb.add_child(_split)
	_duel_box = VBoxContainer.new()
	vb.add_child(_duel_box)
	_speech_box = HBoxContainer.new()
	_speech_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_speech_box.add_theme_constant_override("separation", 10)
	_speech_box.visible = false
	_speech_face = Portrait.new()
	_speech_face.custom_minimum_size = Vector2(64, 64)
	_speech_box.add_child(_speech_face)
	_speech = W.label("", 17, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD
	_speech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speech_box.add_child(_speech)
	vb.add_child(_speech_box)
	_status = W.label("", 17, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_status)
	_action_box = VBoxContainer.new()
	_action_box.add_theme_constant_override("separation", 8)
	vb.add_child(_action_box)


## v20 (Godot 4.8 check): a row of buttons is linked left <-> right explicitly. Left to the engine, the step row
## "−20K −5K [amount] +5K +20K" could not cross the amount label in Godot 4.7+ (its neighbour search changed), so the
## +5K / +20K buttons were out of a pad player's reach there; 4.3 happened to cross it. Explicit links hold on every version.
static func _link_row(btns: Array) -> void:
	var live: Array = btns.filter(func(b): return b != null and is_instance_valid(b) and (b as Control).is_inside_tree())
	var n := live.size()
	for i in n:
		var b: Control = live[i]
		b.focus_neighbor_left = b.get_path_to(live[(i - 1 + n) % n])
		b.focus_neighbor_right = b.get_path_to(live[(i + 1) % n])


## v19: the old check read only joypad device 0, so only the first pad counted. A pad that connects as device 1 (a second
## controller, a Steam Deck with a pad plugged in, Steam Input's virtual pad after a reconnect) could not fast-forward.
func _any_pad_a() -> bool:
	return preload("res://platform/input_mode_manager.gd").accept_held()                 # v42: the action, whatever button the player gave it


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _proposal_active:
		# v19: the amount steps are the tab actions (LB / RB, and on the keyboard Q / E, as the hint shows)
		if event.is_action_pressed("tab_prev", true) and _proposal_adjust.is_valid():
			_proposal_adjust.call(-Eng.MONEY_STEP)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("tab_next", true) and _proposal_adjust.is_valid():
			_proposal_adjust.call(Eng.MONEY_STEP)
			get_viewport().set_input_as_handled()
			return
		if event is InputEventJoypadButton or event is InputEventJoypadMotion:       # v42: D-pad and stick alike
			var step := ""
			for pair in [["ui_up", "up"], ["ui_down", "down"], ["ui_cancel", "cancel"]]:
				# a stick sends an event for every small movement: only the moment it crosses counts
				if event.is_action_pressed(pair[0]) and (event is InputEventJoypadButton or Input.is_action_just_pressed(pair[0])):
					step = pair[1]
			match step:
				"up":
					if not _proposal_presets.is_empty():
						_proposal_preset_idx = (_proposal_preset_idx - 1 + _proposal_presets.size()) % _proposal_presets.size()
						if _proposal_apply_preset.is_valid():
							_proposal_apply_preset.call(_proposal_preset_idx)
						get_viewport().set_input_as_handled()
				"down":
					if not _proposal_presets.is_empty():
						_proposal_preset_idx = (_proposal_preset_idx + 1) % _proposal_presets.size()
						if _proposal_apply_preset.is_valid():
							_proposal_apply_preset.call(_proposal_preset_idx)
						get_viewport().set_input_as_handled()
				"cancel":
					if _proposal_warn.is_valid():
						_proposal_warn.call()
						get_viewport().set_input_as_handled()



## The panel grows with its content (offer steppers, duel dice…). If it would not fit on a short screen
## (landscape phone, Steam Deck) it is scaled down so the action buttons are never pushed off-screen.
var _fit_queued := false
const MIN_READ_K := 0.9       # docked fit scale x screen scale below this -> the smallest text would drop under ~11px: undock
var _bottom := false          # this event uses the bottom dock (always in portrait; landscape only when the text stays readable)
var _stage_mode := false      # the duel is shown as a centred 'stage' (header / rows hidden, big dice)
var _compact := false         # landscape bottom dock: one-line header, smaller dice
var _eff_w := 560.0
var slide := 0.0: set = _set_slide     # extra downward offset used by the slide-in / slide-out motion (visual only)
var _base_pos := Vector2.ZERO
var _motion: Tween


## Frame: Art Deco obsidian-lacquer card with venue Risograph poster banner (negotiation) or luxury casino-felt stage (duel).
func _apply_style(felt: bool) -> void:
	var sb: StyleBoxFlat
	if felt:
		sb = W.sb(Color(T.EMERALD_DEEP, 0.97), T.GOLD, 3, 18, Vector4(24, 16, 24, 18))
		sb.shadow_color = Color(0, 0, 0, 0.78)
		sb.shadow_size = 26
	else:
		sb = W.sb(Color(T.WALNUT_DEEP, 0.96), T.GOLD, 3, 16, Vector4(24, 18, 24, 18))
		sb.shadow_color = Color(0, 0, 0, 0.72)
		sb.shadow_size = 22
	add_theme_stylebox_override("panel", sb)
	queue_redraw()


func _set_flash(v: float) -> void:
	_flash = v
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 40.0 or h < 40.0:
		return
	var vc := T.bar_color(str(neg.get("barId", ""))) if (not neg.is_empty() and neg.has("barId")) else T.GOLD
	if _stage_mode:
		# Luxury emerald-velvet speakeasy casino baize with warm overhead spotlight & Art Deco geometric rail
		var top := Color("163f2b")
		var mid := T.EMERALD_DEEP
		var bot := T.BG_DEEP
		draw_polygon(PackedVector2Array([Vector2(6, 6), Vector2(w - 6, 6), Vector2(w - 6, h * 0.52), Vector2(6, h * 0.52)]), PackedColorArray([top, top, mid, mid]))
		draw_polygon(PackedVector2Array([Vector2(6, h * 0.52), Vector2(w - 6, h * 0.52), Vector2(w - 6, h - 6), Vector2(6, h - 6)]), PackedColorArray([mid, mid, bot, bot]))
		# Overhead warm speakeasy lamp glow
		var lamp_c := Vector2(w * 0.5, h * 0.36)
		for i in range(18):
			draw_circle(lamp_c, w * (0.05 + 0.025 * i), Color(1.0, 0.90, 0.65, 0.009))
		# Subtle Art Deco sunburst rays behind the center VS duel arena
		var ray_o := Vector2(w * 0.5, h * 0.46)
		for k in range(12):
			var a0 := float(k) * (TAU / 12.0)
			var a1 := a0 + (TAU / 24.0)
			var r_far := maxf(w, h) * 0.44
			draw_polygon(
				PackedVector2Array([ray_o, ray_o + Vector2(cos(a0), sin(a0)) * r_far, ray_o + Vector2(cos(a1), sin(a1)) * r_far]),
				PackedColorArray([Color(T.GOLD, 0.032), Color(T.GOLD, 0.0), Color(T.GOLD, 0.0)])
			)
		# Top venue jewel-tone accent ribbon + inset brass casino baize rail
		draw_rect(Rect2(8, 6, w - 16, 4), vc)
		draw_rect(Rect2(13, 13, w - 26, h - 26), Color(T.GOLD, 0.24), false, 1.2)
	elif not neg.is_empty() and neg.has("barId"):
		var tex: Texture2D = T.art("bar", str(neg["barId"]))
		var bh := 6.0
		if _header != null and _header.get_parent() != null:
			bh = (_header.get_parent() as Control).position.y + _header.position.y + _header.size.y + _fs(12)
		bh = clampf(bh, 48.0, h * 0.52)
		if tex != null:
			T.draw_cover(self, tex, Rect2(6, 6, w - 12, bh), 0.30, Color(1, 1, 1, 0.88))
		var bg := T.WALNUT_DEEP
		draw_polygon(PackedVector2Array([Vector2(6, 6), Vector2(w - 6, 6), Vector2(w - 6, 6 + bh), Vector2(6, 6 + bh)]), PackedColorArray([Color(bg, 0.34), Color(bg, 0.34), Color(bg, 0.96), Color(bg, 0.96)]))
		# Warm golden radial highlight behind pot header
		for i in range(8):
			draw_circle(Vector2(w * 0.5, 6.0 + bh * 0.46), w * (0.04 + 0.03 * i), Color(vc.lightened(0.25), 0.012))
		# Top venue jewel-tone accent strip + delicate gold header divider
		draw_rect(Rect2(8, 6, w - 16, 5), vc)
		draw_line(Vector2(20, 6 + bh), Vector2(w - 20, 6 + bh), Color(T.GOLD, 0.38), 1.4, true)
		draw_rect(Rect2(12, 12, w - 24, h - 24), Color(T.BRASS, 0.20), false, 1.0)
	if _flash > 0.01:
		draw_rect(Rect2(6, 6, w - 12, h - 12), Color(T.GOLD, 0.24 * _flash))
	# Art Deco stepped Gatsby corners with diamond studs
	W.draw_deco_corners(self, size, T.GOLD, 24.0, 10.0, true, 2.2)


func _queue_fit() -> void:
	queue_redraw()
	if not _fit_queued:
		_fit_queued = true
		_fit_to_screen.call_deferred()


func _fit_to_screen() -> void:
	_fit_queued = false
	var par := get_parent() as Control
	var pw: float = par.size.x if par != null and par.size.x > 10.0 else get_viewport_rect().size.x
	var ph: float = par.size.y if par != null and par.size.y > 10.0 else get_viewport_rect().size.y
	var m := get_combined_minimum_size()
	var target := Vector2(maxf(m.x, _eff_w), m.y)
	if anchored:
		# reserve the duel's width from the first frame (the duel felt is the widest stage): no growth mid-negotiation
		_anchor_w = maxf(_anchor_w, maxf(maxf(m.x, panel_width), minf(minf(pw * 0.54, 680.0 * u), pw - 16.0)))
		target = Vector2(_anchor_w, maxf(m.y, ph - 16.0))
		if not size.is_equal_approx(target):
			size = target
		var ka := minf(1.0, minf((ph - 16.0) / maxf(1.0, target.y), (pw - 16.0) / maxf(1.0, target.x)))
		pivot_offset = target / 2.0
		scale = Vector2(ka, ka)
		var right := side_x1 if side_x1 > side_x0 else pw - 8.0
		_base_pos = Vector2(right - target.x * (1.0 + ka) / 2.0, (ph - target.y) / 2.0)
		position = _base_pos + Vector2(slide, 0.0)
		return
	if _stage_mode:
		target.x = maxf(m.x, minf(pw - 24.0, 860.0 * u))
	if not size.is_equal_approx(target):
		size = target
	var room := ph - 16.0
	if _bottom and not _stage_mode:
		room = minf(room, ph - dock_limit_y - 12.0)
	var k := minf(1.0, minf(room / maxf(1.0, target.y), (pw - 16.0) / maxf(1.0, target.x)))
	# 가독성 우선 (Steam Deck 1280x800 기준 최소 글자 크기): 아래쪽 도킹 공간에 맞추느라 글자가 너무 작아지면
	# 도킹을 풀고 옆자리(목표 술집 반대편)로 옮겨 화면 높이 전체를 씁니다. 내용·규칙은 그대로, 위치만 바뀝니다.
	if _bottom and landscape and not _stage_mode and side != "" and k * T.screen_scale < MIN_READ_K:
		_bottom = false
		_eff_w = panel_width
		_fit_to_screen()
		return
	# portrait (Phase 28): on a phone the bottom dock left the panel at ~5 px text. When docking would make it unreadable,
	# the panel takes the whole screen height instead (the venue and the pot are in its own header)
	if _bottom and not landscape and not _stage_mode and k * T.screen_scale < MIN_READ_K:
		_bottom = false
		_fit_to_screen()
		return
	pivot_offset = target / 2.0
	scale = Vector2(k, k)
	var cy := (ph - target.y) / 2.0
	var px := (pw - target.x) / 2.0
	if _stage_mode:
		pass
	elif _bottom:
		cy = ph - 12.0 - target.y * k / 2.0 - target.y / 2.0       # visual bottom edge 12px above the screen edge
		if landscape and dock_x1 > dock_x0:
			px = (dock_x0 + dock_x1) / 2.0 - target.x / 2.0
	elif side == "left":
		px = side_x0 - target.x * (1.0 - k) / 2.0
	elif side == "right":
		px = side_x1 - target.x * (1.0 + k) / 2.0
	_base_pos = Vector2(px, cy)
	position = _base_pos + Vector2(0.0, slide)


func _set_slide(v: float) -> void:
	slide = v
	position = _base_pos + (Vector2(v * 1.6, 0.0) if anchored else Vector2(0.0, v))      # anchored: in from the right edge


## Slide-in / slide-out is purely visual: engine state and the game flow never wait for it.
func _present(show_it: bool) -> void:
	if _motion != null and _motion.is_valid():
		_motion.kill()
	var d := Settings.dur(0.25 if show_it else 0.18)
	if d <= 0.0 or _skip() or not is_inside_tree():
		slide = 0.0
		modulate.a = 1.0 if show_it else 0.0
		if not show_it:
			_finish_close()
		return
	_motion = create_tween()
	_motion.set_parallel(true)
	if show_it:
		slide = 56.0 * u
		modulate.a = 0.0
		_motion.tween_property(self, "slide", 0.0, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_motion.tween_property(self, "modulate:a", 1.0, d * 0.8)
	else:
		_motion.tween_property(self, "slide", 56.0 * u, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_motion.tween_property(self, "modulate:a", 0.0, d)
		_motion.chain().tween_callback(_finish_close)


var personalities := {}      # playerId -> personality (AI only; display label only)
var state_relics := {}       # playerId -> [relicId, ...] when in Relic Mode
## Why a duel score is not just "symbol + die": per player, the named sources of every bonus this duel
## ({"bonus": [["행운의 동전", 1], ...], "die": [from, to, name]}), filled from RELIC_TRIGGERED by the board.
var duel_notes := {}
var state_headline_id := ""  # active Chicago Headline ID in Relic Mode
var state_blood_pact := {}   # playerId -> blood_pact stacks in Relic Mode
var state_boss := {}         # active Run Boss dict ({id, name, duelBonus}) in Relic Mode


## The pot the duel relics are judged by: the whole negotiated pot (engine _run_duel), not what is left for the two who fight.
func _rule_pot(fallback: int) -> int:
	return int(neg.get("prize", fallback)) if not neg.is_empty() else fallback


func _duel_prob(a_id: String, sym_a: int, b_id: String, sym_b: int, a_is_challenger: bool, view_relics = null, prize: int = 0, view_ref = null) -> float:
	prize = _rule_pot(prize)
	var rmap: Dictionary = view_relics if (view_relics is Dictionary and not view_relics.is_empty()) else state_relics
	var hl_id := state_headline_id
	var bp: Dictionary = state_blood_pact
	var binfo: Dictionary = state_boss
	if view_ref is Dictionary:
		var ahl = view_ref.get("activeHeadline", null)
		if ahl is Dictionary:
			hl_id = str(ahl.get("id", ""))
		var vbp = view_ref.get("bloodPactStacks", null)
		if vbp is Dictionary:
			bp = vbp
		var vbs = view_ref.get("boss", null)
		if vbs is Dictionary:
			binfo = vbs
	var bid: String = str(binfo.get("id", ""))
	var bbon: int = int(binfo.get("duelBonus", 0))
	if not rmap.is_empty() or hl_id != "" or not bp.is_empty() or (bid != "" and bbon > 0):
		return RelicManager.duel_win_probability(rmap, a_id, sym_a, b_id, sym_b, a_is_challenger, {
			"prize": prize,
			"headlineId": hl_id,
			"bloodPactStacks": bp,
			"bossId": bid,
			"bossBonus": bbon,
		})
	return Eng.duel_win_probability(sym_a, sym_b, a_is_challenger)


func setup(p_names: Dictionary, p_human: String, p_u: float, p_width: float) -> void:
	names = p_names
	human_id = p_human
	u = p_u
	panel_width = p_width
	custom_minimum_size = Vector2(p_width, 0)


func _me_tag(pid: String) -> String:
	return T.me_tag(names, pid, human_id)


func _nm(pid: String) -> String:
	return T.display_name(names, pid)


func _fs(base: float) -> int:
	return maxi(int(T.MIN_SCREEN_PX), int(round(T.fs(base * u, 1.6))))


func _pcolor(pid: String) -> Color:
	if pid == human_id:
		return PlayerColor.HUMAN_COLOR
	# the same ink as in the tables, the chart and the cutscenes (v38 numbered the claimants of this one negotiation)
	var seat := 0
	for id in names:
		if str(id) == human_id:
			continue
		if str(id) == pid:
			break
		seat += 1
	return PlayerColor.by_name(str(names.get(pid, "")), seat)


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _skip() -> bool:
	return skipping.is_valid() and bool(skipping.call())


func _pause(sec: float) -> void:
	var d := Settings.hold(sec)
	var t := d
	while t > 0.0 and not _skip():
		await get_tree().process_frame
		t -= get_process_delta_time()


## ---------------------------------------------------------------- replay of engine events

func open(ev: Dictionary) -> void:
	neg = ev
	proposal = {}
	marks = {}
	_duel_ev = {}
	_clear(_header)
	_clear(_duel_box)
	_clear(_action_box)
	_clear_split()
	_stage_mode = false
	_apply_style(false)
	_header.visible = true
	_rows.visible = true
	_split.visible = true
	_decide_dock()
	visible = true
	var bar_col := T.bar_color(str(ev["barId"]))
	var title_row := HBoxContainer.new()
	title_row.alignment = BoxContainer.ALIGNMENT_CENTER
	title_row.add_theme_constant_override("separation", _fs(8))
	var v_ico: Texture2D = T.venue_icon(str(ev["barId"]))
	if v_ico != null:
		title_row.add_child(W.icon_rect(v_ico, Vector2(_fs(24), _fs(24)), bar_col.lightened(0.28)))
	var title := W.label(T.bar_name(ev["barId"]), _fs(28), T.TEXT, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	title.add_theme_constant_override("outline_size", 8)
	title.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
	title_row.add_child(title)
	var prize_pill := PanelContainer.new()
	prize_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prize_pill.add_theme_stylebox_override("panel", W.sb(Color(T.BG_PANEL, 0.89), Color(T.GOLD, 0.85), 2, 16, Vector4(18, 2, 18, 4)))
	var prize := W.label(T.money(int(ev["prize"])), _fs(42 if not _compact else 36), T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
	prize.add_theme_constant_override("outline_size", 6)
	prize.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
	prize_pill.add_child(prize)
	if _compact:
		var hrow := HBoxContainer.new()
		hrow.alignment = BoxContainer.ALIGNMENT_CENTER
		hrow.add_theme_constant_override("separation", _fs(18))
		hrow.add_child(title_row)
		hrow.add_child(prize_pill)
		_header.add_child(hrow)
	else:
		if anchored and venue_order.size() > 1:
			_header.add_child(_venue_map(str(ev["barId"])))
		_header.add_child(title_row)
		_header.add_child(prize_pill)
	var kind_text := "도박꾼들이 이 술집의 돈을 두고 다퉈요"
	if ev["kind"] == "RAZZIA":
		kind_text = "단속 — 도박꾼은 쫓겨나고, 경찰 카드를 낸 사람들이 돈을 나눠요"
	var kl := W.label(KoreanWrap.wrap_text(T.t(kind_text)), _fs(14), T.DANGER if ev["kind"] == "RAZZIA" else T.IVORY, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kl.add_theme_constant_override("outline_size", 4)
	kl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	if not (_compact and ev["kind"] != "RAZZIA"):
		_header.add_child(kl)
	_stage_box = HBoxContainer.new()
	_stage_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_stage_box.add_theme_constant_override("separation", _fs(6))
	_header.add_child(_stage_box)
	_stage = 0
	_dueled = false
	_slip = null
	_render_stage()
	_render_rows()
	set_status(T.t("%s 님이 먼저 제안해요 (가장 높은 눈).") % _nm(ev["proposerId"]))
	Audio.focus(true)
	Audio.play("nego_open")
	reset_size()
	_present(true)
	opened.emit()


## Step bar: 제안 -> 응답 -> 결투 -> 정산. Past steps are ticked, the current one is lit.
func set_stage(i: int) -> void:
	if i == 2:
		_dueled = true
	if i > _stage:
		Audio.play("stage")
	_stage = i
	_render_stage()


func _render_stage() -> void:
	if _stage_box == null or not is_instance_valid(_stage_box):
		return
	_clear(_stage_box)
	var labels := ["제안", "응답", "결투", "정산"]
	for i in range(labels.size()):
		var col := T.WARM_GRAY
		var txt: String = "%d %s" % [i + 1, T.t(labels[i])]
		var bg := Color(T.BG_PANEL, 0.88)
		var border := Color(T.BRASS, 0.30)
		if i == 2 and _stage > 2 and not _dueled:      # settled without dice: the step is struck out, not ticked
			txt = "– " + T.t(labels[i])
			bg = Color(T.BG_PANEL, 0.6)
			border = Color(T.BRASS, 0.15)
		elif i < _stage:
			col = T.OK
			txt = "✓ " + T.t(labels[i])
			bg = Color(T.OK, 0.14)
			border = Color(T.OK, 0.65)
		elif i == _stage:
			col = T.BG_PANEL
			bg = T.GOLD
			border = T.GOLD_LIGHT
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", W.sb(bg, border, 2 if i == _stage else 1, 14, Vector4(12, 3, 12, 3)))
		chip.add_child(W.label(txt, _fs(13), col, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
		_stage_box.add_child(chip)
		if i < labels.size() - 1:
			_stage_box.add_child(W.label("›", _fs(14), Color(T.GOLD, 0.65) if i < _stage else Color(T.BRASS, 0.4), "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))


## Portrait: always docked at the bottom. Landscape: docked at the bottom when its text would stay readable (>= 70 % of the
## designed size after fitting under the venue row), otherwise parked at the side away from the target venue.
func _decide_dock() -> void:
	_bottom = dock_limit_y >= 0.0
	_compact = false
	_eff_w = panel_width
	if anchored:
		_bottom = false
		return
	if landscape and dock_limit_y >= 0.0:
		var room := get_viewport_rect().size.y - dock_limit_y - 12.0
		var par := get_parent() as Control
		if par != null and par.size.y > 10.0:
			room = par.size.y - dock_limit_y - 12.0
		var est := room / (470.0 * u)
		_bottom = minf(1.0, est) * T.screen_scale >= 0.7
		_compact = _bottom
		if _bottom:
			_eff_w = wide_width


func _clear_split() -> void:
	for c in _split.get_children():
		c.queue_free()
	_split.custom_minimum_size = Vector2.ZERO


func _render_rows() -> void:
	_clear(_rows)
	_row_faces.clear()
	if neg.is_empty():
		return
	var total_prize: int = maxi(1, int(neg.get("prize", 0)))
	for pid in neg["claimantIds"]:
		var row := PanelContainer.new()
		var is_prop: bool = pid == neg["proposerId"]
		var is_me: bool = pid == human_id
		var pcol := _pcolor(pid)
		var row_bg := Color(T.WALNUT_HI, 0.95) if is_prop else (Color(T.WALNUT, 0.93) if is_me else Color(T.BG_PANEL, 0.91))
		var rs := W.sb(row_bg, Color(T.GOLD, 0.72) if is_me else Color(T.BRASS, 0.36), 2 if is_me else 1, 12, Vector4(12, 7, 14, 7))
		rs.border_width_left = 6
		rs.border_color = pcol
		row.add_theme_stylebox_override("panel", rs)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", _fs(12))
		row.add_child(hb)
		var fb := CenterContainer.new()
		fb.custom_minimum_size = Vector2(_fs(54), _fs(54))
		if personalities.has(pid) and pid != human_id:
			var p_frame := PanelContainer.new()
			p_frame.add_theme_stylebox_override("panel", W.sb(T.WALNUT_DEEP, Color(pcol, 0.75), 2, _fs(27), Vector4(2, 2, 2, 2)))
			var face := Portrait.new()
			face.personality = personalities[pid]
			face.character = _nm(pid)
			face.custom_minimum_size = Vector2(_fs(48), _fs(48))
			p_frame.add_child(face)
			fb.add_child(p_frame)
			_row_faces[pid] = face
		else:
			fb.add_child(W.monogram_badge(_nm(pid), _fs(48)))
		hb.add_child(fb)
		var nv := VBoxContainer.new()
		nv.alignment = BoxContainer.ALIGNMENT_CENTER
		nv.add_theme_constant_override("separation", 3)
		var name_row := HBoxContainer.new()
		name_row.add_theme_constant_override("separation", _fs(6))
		var nm := _nm(pid) + _me_tag(pid)
		name_row.add_child(W.label(nm, _fs(19), T.TEXT if (is_me or is_prop) else T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
		if is_prop:
			var pbadge := PanelContainer.new()
			pbadge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pbadge.add_theme_stylebox_override("panel", W.sb(Color(T.GOLD, 0.18), Color(T.GOLD, 0.78), 1, 6, Vector4(6, 1, 7, 1)))
			var pb_hb := HBoxContainer.new()
			pb_hb.add_theme_constant_override("separation", 4)
			var ev_ico := T.system_icon("status_event")
			if ev_ico != null:
				pb_hb.add_child(W.icon_rect(ev_ico, Vector2(_fs(12), _fs(12)), T.GOLD))
			pb_hb.add_child(W.label(T.t("제안자"), _fs(12), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
			pbadge.add_child(pb_hb)
			name_row.add_child(pbadge)
		if str(state_boss.get("id", "")) == pid and str(state_boss.get("targetBarId", "")) == str(neg.get("barId", "")) and str(neg.get("barId", "")) != "":
			var bbadge := PanelContainer.new()
			bbadge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bbadge.add_theme_stylebox_override("panel", W.sb(T.BURGUNDY, T.RAID_RED.lightened(0.2), 1, 6, Vector4(6, 1, 7, 1)))
			var bb_hb := HBoxContainer.new()
			bb_hb.add_theme_constant_override("separation", 4)
			var b_ico := T.system_icon("status_boss")
			if b_ico != null:
				bb_hb.add_child(W.icon_rect(b_ico, Vector2(_fs(12), _fs(12)), T.GOLD_LIGHT))
			bb_hb.add_child(W.label(T.t("보스 표적"), _fs(12), T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
			bbadge.add_child(bb_hb)
			name_row.add_child(bbadge)
		var row_rels: Array = state_relics.get(pid, []) if (state_relics.get(pid, null) is Array) else []
		if not row_rels.is_empty():
			var r_wrap := HBoxContainer.new()
			r_wrap.add_theme_constant_override("separation", 3)
			r_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var r_names: Array = []
			for r_i in range(row_rels.size()):
				var rid_s := str(row_rels[r_i])
				r_names.append(RelicManager.display_name(rid_s))
				if r_i < 3:
					var rt := T.relic_icon(rid_s)
					if rt != null:
						var ir := W.icon_rect(rt, Vector2(_fs(14), _fs(14)), T.GOLD)
						ir.tooltip_text = RelicManager.display_name(rid_s)
						r_wrap.add_child(ir)
			if row_rels.size() > 3:
				r_wrap.add_child(W.label("+%d" % (row_rels.size() - 3), _fs(12), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))
			r_wrap.tooltip_text = "%s: %s" % [T.t("보유 유물"), ", ".join(r_names)]
			name_row.add_child(r_wrap)
		nv.add_child(name_row)
		if not is_me and personalities.has(pid):
			var tell_txt := Characters.tell_for(_nm(pid), personalities[pid])
			if tell_txt != "":
				var tl := W.label(tell_txt, _fs(12), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
				tl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				tl.tooltip_text = tell_txt
				nv.add_child(tl)
		hb.add_child(nv)
		var die_wrap := PanelContainer.new()
		die_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		die_wrap.add_theme_stylebox_override("panel", W.sb(Color(T.BG_DEEP, 0.85), Color(T.BRASS, 0.42), 1, 8, Vector4(4, 4, 4, 4)))
		var die := W.DieView.new()
		die.custom_minimum_size = Vector2(_fs(34), _fs(34))
		die.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		die.value = int(neg["symbols"][pid])
		die.tooltip_text = T.t("카드 눈 %d") % int(neg["symbols"][pid])
		die_wrap.add_child(die)
		hb.add_child(die_wrap)
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(sp)
		var amt_box := VBoxContainer.new()
		amt_box.alignment = BoxContainer.ALIGNMENT_CENTER
		amt_box.add_theme_constant_override("separation", -2)
		if proposal.has(pid):
			var p_amt: int = int(proposal[pid])
			var pct: int = int(round(float(p_amt) * 100.0 / float(total_prize)))
			amt_box.add_child(W.label(T.money(p_amt), _fs(26), T.GOLD, "money", HORIZONTAL_ALIGNMENT_RIGHT, 800))
			amt_box.add_child(W.label("%d%%" % pct, _fs(12), Color(pcol.lightened(0.28), 0.92), "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700))
		hb.add_child(amt_box)
		var mk := ""
		var mc := T.TEXT_DIM
		if pid != neg["proposerId"] and not proposal.is_empty():
			match marks.get(pid, ""):
				"ACCEPT":
					mk = "✓ " + tr("수락")
					mc = T.OK
				"DUEL":
					mk = tr("결투")
					mc = T.DANGER
				_:
					mk = "대기…"
		if mk != "":
			var mp := PanelContainer.new()
			mp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			mp.add_theme_stylebox_override("panel", W.sb(Color(mc, 0.18), Color(mc, 0.85), 2, 12, Vector4(10, 3, 10, 3)))
			var ml2 := W.label(mk, _fs(14), mc, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
			ml2.custom_minimum_size = Vector2(_fs(62), 0)
			mp.add_child(ml2)
			hb.add_child(mp)
		_rows.add_child(row)


## A short in-character line from an AI player ("situation": propose / accept / duel / win / lose). Deterministic per event; never for the human.
func say(pid: String, situation: String, seed_n: int) -> void:
	if pid == human_id or not personalities.has(pid):
		return
	if _stage_mode and situation in ["win", "lose"]:
		return                                  # the duel stage shows these inside the player cards
	situation = Characters.mood(_nm(pid), situation)          # a second win (or loss) in a row reads differently
	var line := Characters.line_for(_nm(pid), personalities[pid], situation, seed_n)
	if line == "":
		return
	_speech.text = "%s: \"%s\"" % [_nm(pid), line]
	_speech.add_theme_font_size_override("font_size", _fs(16))
	_speech_face.personality = personalities[pid]
	_speech_face.character = _nm(pid)
	_speech_face.emotion = Characters.emotion_for(situation, personalities[pid])
	_speech_face.custom_minimum_size = Vector2(_fs(64), _fs(64))
	_speech_box.visible = true
	Audio.bark(_nm(pid), situation)


func set_status(text: String) -> void:
	_status.text = text
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", _fs(16))


## v39/v41: a deal ends on the house ledger's bill of sale (ui/components/deal_slip.gd): who leaves with what, mine in gold.
## Called once per payout. After a duel the duel stage already shows the result, so there is no slip.
func add_deal_share(pid: String, amount: int) -> void:
	if _dueled:
		return
	if not has_deal_slip():
		_clear(_action_box)
		_slip = DealSlip.new()
		var bar_id := str(neg.get("barId", ""))
		_slip.setup(_fs, u, bar_id, int(neg.get("prize", 0)), "No. %02d-%d" % [int(neg.get("round", 0)), maxi(0, venue_order.find(bar_id)) + 1], str(neg.get("kind", "")) == "RAZZIA")
		_action_box.add_child(_slip)
	_slip.add_share(_nm(pid), amount, pid == human_id, _pcolor(pid))


func has_deal_slip() -> bool:
	return _slip != null and is_instance_valid(_slip) and not _slip.is_queued_for_deletion()


func set_proposal(ev: Dictionary) -> void:
	proposal = ev["proposal"]
	_render_rows()
	_draw_split(proposal)
	set_stage(1)
	# say WHY this player proposes: highest die symbol first (a tie goes to the one sitting farther from the croupier)
	var syms: Dictionary = neg.get("symbols", {}) if (neg.get("symbols", null) is Dictionary) else {}
	var why := ""
	var my_sym := int(syms.get(str(ev["proposerId"]), 0))
	if my_sym > 0:
		var tied := false
		for k in syms:
			if str(k) != str(ev["proposerId"]) and int(syms[k]) == my_sym:
				tied = true
		why = (T.t("눈 %d 동점 · 딜러에게서 더 먼 자리라 먼저 제안") % my_sym) if tied else (T.t("눈 %d로 가장 높아 먼저 제안") % my_sym)
	set_status(T.t("%s 님의 제안이에요. 나머지는 수락하거나 결투를 걸 수 있어요.") % _nm(ev["proposerId"]) + ("  (" + why + ")" if why != "" else ""))
	reset_size()


## "거래 성사" (deal struck): a rubber stamp lands across the panel with a slap and a gavel, holds a moment, fades.
## Shown only when the negotiation ends in a deal; it sits above the rows and never takes input.
func play_deal_stamp() -> void:
	if not is_inside_tree() or not visible:
		return
	if has_deal_slip():
		_slip.stamp()                # v41: the stamp lands on the bill itself
		if not _skip():
			Audio.play_pitched("card_slam", 0.9, 1.0)
			Audio.play("gavel")
			await get_tree().create_timer(Settings.dur(0.55), true, false, true).timeout
		return
	if _skip():
		return
	var s := DealStamp.new()
	s.u = u
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(s)
	Audio.play_pitched("card_slam", 0.9, 1.0)
	Audio.play("gavel")
	var tw := s.create_tween()
	if Settings.reduce_motion:
		s.k = 1.0
	else:
		tw.tween_property(s, "k", 1.0, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_panel_shake(Vector2(0, 4.0))
	tw.tween_interval(0.75)
	tw.tween_property(s, "modulate:a", 0.0, 0.3)
	tw.tween_callback(s.queue_free)


class DealStamp extends Control:
	const T = preload("res://ui/tokens.gd")
	var u := 1.0
	var k := 0.0:
		set(v):
			k = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if k <= 0.001:
			return
		var word := T.t("거래 성사")
		var f := T.font("stamp")
		var px := int(round(54.0 * u))
		var tw := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var box := Vector2(tw + 56.0 * u, px * 1.25 + 24.0 * u)
		var sc := 1.0 + 1.2 * (1.0 - clampf(k, 0.0, 1.0))
		draw_set_transform(size * 0.5, deg_to_rad(-7.0), Vector2(sc, sc))
		var al := clampf(k * 1.6, 0.0, 1.0)
		var col := Color(T.GOLD, 0.95 * al)
		var r := Rect2(-box / 2.0, box)
		draw_rect(r, Color(0.05, 0.07, 0.04, 0.85 * al))
		draw_rect(r, col, false, maxf(3.0, 5.0 * u))
		draw_rect(r.grow(-8.0 * u), Color(col, 0.7 * al), false, maxf(1.5, 2.0 * u))
		draw_string(f, Vector2(-tw / 2.0, r.end.y - box.y * 0.3), word, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func set_mark(pid: String, resp: String) -> void:
	marks[pid] = resp
	_render_rows()
	reset_size()


func _draw_split(alloc: Dictionary) -> void:
	_clear_split()
	var bar := SplitBar.new()
	bar.u = u
	var total := 0
	for pid in neg["claimantIds"]:
		total += int(alloc.get(pid, 0))
	for pid in neg["claimantIds"]:
		bar.segments.append({"label": _nm(pid), "amount": int(alloc.get(pid, 0)), "color": _pcolor(pid), "total": total})
	bar.custom_minimum_size = Vector2(0, _fs(34))
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_split.custom_minimum_size = Vector2(0, _fs(36))


## --- duel -------------------------------------------------------------

func begin_duel(ev: Dictionary) -> void:
	if not visible:
		visible = true
		_present(true)
	_duel_ev = ev
	_duel_token += 1
	duel_notes = {}
	duel_phase = DuelPhase.INTRO
	_flash = 0.0
	_clear(_duel_box)
	_clear(_action_box)
	# the duel is the highlight: the offer rows / header step aside and the panel becomes a centred stage with big dice
	_stage_mode = true
	_speech_box.visible = false                 # the stage shows reactions inside the player cards
	_apply_style(true)
	_header.visible = false
	_rows.visible = false
	_split.visible = false
	var big := not _compact_screen()
	var dsz := _fs(140 if big else 100)
	var psz := _fs(104 if big else 78)
	var bar_id_d: String = str(neg.get("barId", ev.get("barId", "")))          # the duel event names its venue too
	var bar_col_d: Color = T.bar_color(bar_id_d)
	var hdr_row := HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", _fs(8))
	var v_ico_d: Texture2D = T.venue_icon(bar_id_d)
	if v_ico_d != null:
		hdr_row.add_child(W.icon_rect(v_ico_d, Vector2(_fs(20), _fs(20)), bar_col_d.lightened(0.3)))
	var title := W.label("%s  ·  %s" % [tr("결투"), T.bar_name(bar_id_d)], _fs(20), T.TEXT, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	title.add_theme_constant_override("outline_size", 6)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	hdr_row.add_child(title)
	if anchored and venue_order.size() > 1:
		_duel_box.add_child(_venue_map(bar_id_d))
	_duel_box.add_child(hdr_row)
	var stake := 0
	if proposal.has(ev["playerA"]) and proposal.has(ev["playerB"]):
		stake = int(proposal[ev["playerA"]]) + int(proposal[ev["playerB"]])
	_stake = stake
	if stake > 0:
		var plaque := PanelContainer.new()
		var psb := W.sb(Color(T.BG_PANEL, 0.94), T.GOLD, 3, 18, Vector4(28, 5, 28, 7))
		psb.shadow_color = Color(0, 0, 0, 0.55)
		psb.shadow_size = 10
		plaque.add_theme_stylebox_override("panel", psb)
		plaque.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", -2)
		pv.add_child(W.label(tr("판돈 (승자 독식)"), _fs(12), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
		_pot_label = W.label(T.money(stake), _fs(38), T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
		_pot_label.add_theme_constant_override("outline_size", 5)
		_pot_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		pv.add_child(_pot_label)
		plaque.add_child(pv)
		_duel_box.add_child(plaque)

	var tie_pill := PanelContainer.new()
	tie_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tie_pill.add_theme_stylebox_override("panel", W.sb(Color(T.WALNUT, 0.88), Color(T.GOLD, 0.45), 1, 10, Vector4(12, 3, 12, 3)))
	var judge := _tie_judge(str(ev["playerA"]), str(ev["playerB"]))
	var tie_notice := W.label(KoreanWrap.wrap_text((T.t("동점 시 %s 승리 · 매수한 판사") % _nm(judge)) if judge != "" else (T.t("동점 시 도전자(%s) 승리") % _nm(ev["challengerId"]))), _fs(13), T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	tie_pill.add_child(tie_notice)
	_duel_box.add_child(tie_pill)

	# Boss counter-play bounty callout when fighting the Boss on their telegraphed venue
	var duel_boss_id := str(state_boss.get("id", ""))
	var is_boss_counter_duel := (
		duel_boss_id != ""
		and (str(ev["playerA"]) == duel_boss_id or str(ev["playerB"]) == duel_boss_id)
		and bar_id_d != ""
		and bar_id_d == str(state_boss.get("targetBarId", ""))
	)
	if is_boss_counter_duel:
		var bc_bounty := int(state_boss.get("bounty", 20000))
		var bc_pill := PanelContainer.new()
		bc_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bc_pill.add_theme_stylebox_override("panel", W.sb(Color(T.BURGUNDY, 0.93), T.RAID_RED.lightened(0.25), 2, 8, Vector4(12, 4, 12, 4)))
		var bc_hb := HBoxContainer.new()
		bc_hb.add_theme_constant_override("separation", 6)
		var b_ico_d := T.system_icon("status_boss")
		if b_ico_d != null:
			bc_hb.add_child(W.icon_rect(b_ico_d, Vector2(_fs(16), _fs(16)), T.GOLD_LIGHT))
		bc_hb.add_child(W.label(KoreanWrap.wrap_text(tr("보스 표적 결투 · 승리 시 현상금 +%s + 다음 라운드 반칙 차단") % T.money(bc_bounty)), _fs(12), T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
		bc_pill.add_child(bc_hb)
		_duel_box.add_child(bc_pill)

	# Visual die-inversion reminder on BLACKOUT_REVERSE rounds using 24px die SVGs
	if state_headline_id == "BLACKOUT_REVERSE":
		var inv_pill := PanelContainer.new()
		inv_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		inv_pill.add_theme_stylebox_override("panel", W.sb(Color(T.BG_PANEL_2, 0.91), Color("8a241b"), 1, 8, Vector4(12, 4, 12, 4)))
		var inv_rtl := RichTextLabel.new()
		inv_rtl.bbcode_enabled = true
		inv_rtl.fit_content = true
		inv_rtl.scroll_active = false
		inv_rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
		inv_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inv_rtl.add_theme_font_override("normal_font", T.font("ui", 800))
		inv_rtl.add_theme_font_size_override("normal_font_size", _fs(13))
		inv_rtl.add_theme_color_override("default_color", T.GOLD)
		var dp := _fs(16)
		inv_rtl.text = "%s  %s↔%s  %s↔%s  %s↔%s" % [
			tr("주사위 역전"),
			T.die_bbcode(1, dp), T.die_bbcode(6, dp),
			T.die_bbcode(2, dp), T.die_bbcode(5, dp),
			T.die_bbcode(3, dp), T.die_bbcode(4, dp),
		]
		inv_pill.add_child(inv_rtl)
		_duel_box.add_child(inv_pill)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", _fs(18))
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	_duel_box.add_child(hb)
	var sides := []
	for side in ["A", "B"]:
		var pid: String = ev["player" + side]
		var is_ch: bool = pid == ev["challengerId"]
		var role_col := T.WINE_LIGHT if is_ch else T.EMERALD_LIGHT
		var card_bg := Color(T.BURGUNDY.darkened(0.35), 0.94) if is_ch else Color(T.EMERALD_DEEP.darkened(0.2), 0.94)
		var card := PanelContainer.new()
		var csb := W.sb(card_bg, Color(role_col, 0.62), 2, 16, Vector4(12, 10, 12, 10))
		csb.border_width_top = 4
		csb.shadow_color = Color(0, 0, 0, 0.48)
		csb.shadow_size = 10
		card.add_theme_stylebox_override("panel", csb)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		vb.custom_minimum_size = Vector2(_fs(236 if big else 172), 0)
		card.add_child(vb)
		# portrait (AI) or a gold monogram ring (me) inside an Art Deco medallion ring
		var face_box := CenterContainer.new()
		var face: Control = null
		if personalities.has(pid) and pid != human_id:
			var f_ring := PanelContainer.new()
			f_ring.add_theme_stylebox_override("panel", W.sb(T.WALNUT_DEEP, Color(role_col, 0.8), 2, psz / 2 + 3, Vector4(3, 3, 3, 3)))
			face = Portrait.new()
			face.personality = personalities[pid]
			face.character = _nm(pid)
			face.custom_minimum_size = Vector2(psz, psz)
			f_ring.add_child(face)
			face_box.add_child(f_ring)
		else:
			face_box.add_child(W.monogram_badge(_nm(pid), psz))
		vb.add_child(face_box)
		var role_pill := PanelContainer.new()
		role_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		role_pill.add_theme_stylebox_override("panel", W.sb(Color(role_col, 0.16), Color(role_col, 0.72), 1, 10, Vector4(10, 2, 10, 2)))
		var role_box := HBoxContainer.new()
		role_box.alignment = BoxContainer.ALIGNMENT_CENTER
		role_box.add_theme_constant_override("separation", int(_fs(5)))
		var role_icon_tex := T.system_icon("challenger" if is_ch else "defender")
		if role_icon_tex != null:
			role_box.add_child(W.icon_rect(role_icon_tex, Vector2(_fs(13), _fs(13)), role_col))
		role_box.add_child(W.label(tr("도전자") if is_ch else tr("방어자"), _fs(12), role_col, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
		if is_ch and judge == "":
			role_box.add_child(W.label("· " + tr("동점 승"), _fs(12), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
		role_pill.add_child(role_box)
		vb.add_child(role_pill)
		# 0.5-second glanceable active duel modifier badges (Boss cheat / Duel relics, >= 12px, monochrome icons)
		var mod_tags: Array = []
		if str(state_boss.get("id", "")) == pid and int(state_boss.get("duelBonus", 0)) > 0:
			mod_tags.append(["BOSS +%d" % int(state_boss["duelBonus"]), T.DANGER, "status_boss"])
		var p_rels: Array = state_relics.get(pid, []) if (state_relics.get(pid, null) is Array) else []
		if judge == pid:
			mod_tags.append([tr("동점 승"), T.GOLD, ""])
		if p_rels.has("loaded_dice"):
			mod_tags.append(["1·2→3", Color("7cc4ff"), ""])
		if p_rels.has("lucky_coin"):
			mod_tags.append(["+1", T.GOLD, ""])
		if p_rels.has("high_roller") and _rule_pot(_stake) >= RelicManager.HIGH_ROLLER_BIG:
			mod_tags.append(["+2", T.GOLD, ""])
		elif p_rels.has("high_roller") and _rule_pot(_stake) < RelicManager.HIGH_ROLLER_SMALL:
			mod_tags.append(["-1", T.DANGER, ""])
		if p_rels.has("poker_face") and not is_ch:
			mod_tags.append(["+%d" % RelicManager.POKER_FACE_BONUS, T.GOLD, ""])
		if p_rels.has("double_down"):
			mod_tags.append(["×1.5$", T.OK, ""])
		var bp_stacks: int = int(state_blood_pact.get(pid, 0)) if (p_rels.has("blood_pact") and state_blood_pact is Dictionary) else 0
		if bp_stacks > 0:
			mod_tags.append(["+%d" % bp_stacks, T.DANGER, "cat_duel"])
		var duel_cat_cnt := 0
		for rid_d in p_rels:
			if str(RelicManager.get_definition(str(rid_d)).get("type", "")).to_upper() == "DUEL":
				duel_cat_cnt += 1
		if duel_cat_cnt >= 2:
			mod_tags.append(["+$5K", T.GOLD, "cat_duel"])
		if not mod_tags.is_empty():
			var m_row := HFlowContainer.new()
			m_row.alignment = FlowContainer.ALIGNMENT_CENTER
			m_row.add_theme_constant_override("h_separation", _fs(4))
			m_row.add_theme_constant_override("v_separation", 4)
			for mt in mod_tags:
				var mp := PanelContainer.new()
				var mc: Color = mt[1]
				mp.add_theme_stylebox_override("panel", W.sb(Color(mc, 0.16), Color(mc, 0.72), 1, 8, Vector4(6, 2, 6, 2)))
				var mhb := HBoxContainer.new()
				mhb.add_theme_constant_override("separation", 3)
				var ik: String = str(mt[2])
				if ik != "" and T.system_icon(ik) != null:
					mhb.add_child(W.icon_rect(T.system_icon(ik), Vector2(_fs(12), _fs(12)), mc))
				mhb.add_child(W.label(str(mt[0]), _fs(12), mc, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
				mp.add_child(mhb)
				m_row.add_child(mp)
			vb.add_child(m_row)
		vb.add_child(W.label(_nm(pid) + (_me_tag(pid)), _fs(23 if big else 18), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
		# Visual card die SVG + text badge
		var sym_val := int(ev["symbol" + side])
		var sym_row := HBoxContainer.new()
		sym_row.alignment = BoxContainer.ALIGNMENT_CENTER
		sym_row.add_theme_constant_override("separation", _fs(6))
		var die_svg := T.die_icon(sym_val)
		if die_svg != null:
			sym_row.add_child(W.icon_rect(die_svg, Vector2(_fs(22), _fs(22)), Color.WHITE))
		else:
			var mini_die := W.DieView.new()
			mini_die.custom_minimum_size = Vector2(_fs(22), _fs(22))
			mini_die.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			mini_die.value = sym_val
			sym_row.add_child(mini_die)
		sym_row.add_child(W.label(T.t("카드 눈 %d") % sym_val, _fs(14), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
		vb.add_child(sym_row)
		var other_sym: int = int(ev["symbolB" if side == "A" else "symbolA"])
		var other_pid: String = str(ev["playerB" if side == "A" else "playerA"])
		var chance := _duel_prob(pid, sym_val, other_pid, other_sym, is_ch, null, _stake)
		if Settings.beginner_hints:
			vb.add_child(W.label(T.t("이길 확률 약 %d%%") % int(round(chance * 100.0)), _fs(14), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
		var die := W.DieView.new()
		die.custom_minimum_size = Vector2(dsz, dsz)
		die.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		die.idle = true
		vb.add_child(die)
		var sum_pill := PanelContainer.new()
		sum_pill.add_theme_stylebox_override("panel", W.sb(Color(T.BG_DEEP, 0.88), Color(T.GOLD, 0.36), 1, 10, Vector4(10, 3, 10, 3)))
		var sum := W.label(T.t("눈 %d + ?") % sym_val, _fs(26 if big else 21), T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
		sum.pivot_offset = Vector2(_fs(105), _fs(15))
		sum_pill.add_child(sum)
		vb.add_child(sum_pill)
		var src := W.label(" ", _fs(12.5), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)       # v45: where each extra point comes from
		src.autowrap_mode = TextServer.AUTOWRAP_WORD
		src.custom_minimum_size = Vector2(_fs(204 if big else 150), 0)
		vb.add_child(src)
		var verdict := W.label(" ", _fs(22 if big else 17), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
		vb.add_child(verdict)
		var bubble := W.label(" ", _fs(13), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		bubble.autowrap_mode = TextServer.AUTOWRAP_WORD
		bubble.custom_minimum_size = Vector2(_fs(204 if big else 150), _fs(34))
		vb.add_child(bubble)
		sides.append({"vb": card, "die": die, "sum": sum, "verdict": verdict, "card": card, "src": src, "bubble": bubble, "face": face, "chance": chance})
	hb.add_child(sides[0]["vb"])
	var vs_med := VsMedallion.new()
	vs_med.u = u
	vs_med.custom_minimum_size = Vector2(_fs(72 if big else 54), _fs(72 if big else 54))
	vs_med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(vs_med)
	hb.add_child(sides[1]["vb"])
	_bubble_a = sides[0]["bubble"]
	_bubble_b = sides[1]["bubble"]
	_card_a = sides[0]["card"]
	_card_b = sides[1]["card"]
	_die_a = sides[0]["die"]
	_die_b = sides[1]["die"]
	_sum_a = sides[0]["sum"]
	_sum_b = sides[1]["sum"]
	_src_a = sides[0]["src"]
	_src_b = sides[1]["src"]
	_verdict_a = sides[0]["verdict"]
	_verdict_b = sides[1]["verdict"]
	_face_a = sides[0].get("face", null)
	_face_b = sides[1].get("face", null)
	if _face_a != null:
		var ch_a: float = sides[0].get("chance", 0.5)
		_face_a.emotion = "CONFIDENT" if ch_a >= 0.55 else ("NERVOUS" if ch_a < 0.45 else "NEUTRAL")
	if _face_b != null:
		var ch_b: float = sides[1].get("chance", 0.5)
		_face_b.emotion = "CONFIDENT" if ch_b >= 0.55 else ("NERVOUS" if ch_b < 0.45 else "NEUTRAL")
	_duel_banner = W.label("", _fs(28 if big else 22), T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	_duel_banner.add_theme_constant_override("outline_size", 6)
	_duel_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	_duel_box.add_child(_duel_banner)
	_duel_tag = W.label(" ", _fs(15), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	_duel_box.add_child(_duel_tag)
	set_stage(2)
	Audio.tension(true)
	if state_headline_id == "BLACKOUT_REVERSE":
		set_status(tr("결투! [대정전 호외] 주사위 눈이 뒤집혀요 (1↔6, 2↔5, 3↔4)!"))
	elif session_first_duel:
		session_first_duel = false
		set_status(tr("결투! 각자 주사위를 한 번 굴려 카드 눈에 더해요. 점수가 높은 쪽이 남은 돈을 가져가요."))
	else:
		set_status(tr("결투! 주사위와 카드 눈을 더해요."))
	reset_size()
	_queue_fit()
	_standoff.call_deferred(_duel_token, vs_med)


## v32 Stage 1 — the standoff: the two players slide in from their sides, the VS plate slams down between them,
## the pot counts up. ~0.6 s, skippable (any skip / reduced motion shows the end state at once). Visual only.
func _standoff(token: int, vs_med: Control) -> void:
	if token != _duel_token or _card_a == null or not is_inside_tree():
		return
	if Settings.reduce_motion or _skip() or Settings.dur(0.3) <= 0.0:
		return
	await get_tree().process_frame                  # let the containers place the cards first
	if token != _duel_token or not is_instance_valid(_card_a) or not is_instance_valid(_card_b):
		return
	var d := Settings.dur(0.34)
	var pairs := [[_card_a, -1.0], [_card_b, 1.0]]
	for pr in pairs:
		var cd: Control = pr[0]
		var home := cd.position
		cd.position = home + Vector2(float(pr[1]) * cd.size.x * 0.55, 0)
		cd.modulate.a = 0.0
		var tw := create_tween().set_parallel()
		tw.tween_property(cd, "position", home, d).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.tween_property(cd, "modulate:a", 1.0, d * 0.7)
		tw.chain().tween_callback(func():
			if is_instance_valid(cd) and cd.get_parent() is Container:
				(cd.get_parent() as Container).queue_sort())     # a resize during the slide must not leave it off its slot
	if is_instance_valid(vs_med):
		vs_med.pivot_offset = vs_med.size / 2.0
		vs_med.scale = Vector2(2.6, 2.6)
		vs_med.modulate.a = 0.0
		var vt := create_tween()
		vt.tween_interval(d * 0.75)
		vt.tween_property(vs_med, "modulate:a", 1.0, 0.05)
		vt.parallel().tween_property(vs_med, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		vt.tween_callback(func():
			if token != _duel_token:
				return
			Audio.play("duel")
			Audio.play_pitched("card_slam", 0.8, -2.0)
			_panel_shake(Vector2(0, 5.0)))
		vt.tween_property(vs_med, "scale", Vector2(1.08, 1.08), 0.06)
		vt.tween_property(vs_med, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _pot_label != null and _stake > 0:
		var stake := _stake
		var pt := create_tween()
		pt.tween_method(func(v: float):
			if token == _duel_token and is_instance_valid(_pot_label):
				_pot_label.text = T.money(int(round(v / float(Eng.MONEY_STEP))) * Eng.MONEY_STEP)
		, 0.0, float(stake), Settings.dur(0.5)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).set_delay(d * 0.6)
		pt.tween_callback(func():
			if token == _duel_token and is_instance_valid(_pot_label):
				_pot_label.text = T.money(stake))


## small / short screens keep the compact stage (smaller dice and type)
func _compact_screen() -> bool:
	var par := get_parent() as Control
	var ph: float = par.size.y if par != null and par.size.y > 10.0 else get_viewport_rect().size.y
	var pw: float = par.size.x if par != null and par.size.x > 10.0 else get_viewport_rect().size.x
	return ph < 640.0 or pw < 520.0


var _shake_tw: Tween
var _shake_home := Vector2.ZERO


## Overlapping shakes (the duel strike and the big-pot kick can land together) must not leave the panel displaced:
## a new shake first puts the panel back where the previous one started, and always ends there.
func _panel_shake(off: Vector2) -> void:
	if not Settings.screen_shake or Settings.reduce_motion or not is_inside_tree():
		return
	if _shake_tw != null and _shake_tw.is_valid() and _shake_tw.is_running():
		_shake_tw.kill()
		position = _shake_home
	_shake_home = position
	var orig := _shake_home
	_shake_tw = create_tween()
	_shake_tw.tween_property(self, "position", orig + off * u, 0.04)
	_shake_tw.tween_property(self, "position", orig - off * u * 0.6, 0.04)
	_shake_tw.tween_property(self, "position", orig, 0.04)


## Tumbling dice: Defender lands and reveals first, then Challenger lands and reveals second.
## Timings scale with Settings.speed_name; A/Space fast-forwards cleanly while keeping numbers readable.
func set_rolls(ev: Dictionary) -> void:
	if _die_a == null or duel_phase != DuelPhase.INTRO:
		return
	duel_phase = DuelPhase.ROLLING
	if _face_a != null:
		_face_a.emotion = "NERVOUS"
	if _face_b != null:
		_face_b.emotion = "NERVOUS"
	var token := _duel_token

	# Defender lands first; Challenger lands second
	var def_side := "B" if _duel_ev.get("playerA", "") == _duel_ev.get("challengerId", "") else "A"
	var ch_side := "A" if def_side == "B" else "B"

	var def_die: Control = _die_a if def_side == "A" else _die_b
	var ch_die: Control = _die_b if def_side == "A" else _die_a
	var def_sum: Label = _sum_a if def_side == "A" else _sum_b
	var ch_sum: Label = _sum_b if def_side == "A" else _sum_a
	var def_roll := int(ev.get("roll" + def_side, 1))
	var ch_roll := int(ev.get("roll" + ch_side, 1))
	var def_sym := int(_duel_ev.get("symbol" + def_side, 1))
	var ch_sym := int(_duel_ev.get("symbol" + ch_side, 1))
	var def_face: Control = _face_a if def_side == "A" else _face_b
	var ch_face: Control = _face_b if def_side == "A" else _face_a

	var ta := Settings.dur(1.05)
	var tb := Settings.dur(1.85)          # still rolling while the first result and "what it takes" are read

	if _skip() or ta <= 0.0:
		def_die.land(def_roll)
		_land_text(def_sum, def_sym, def_roll)
		ch_die.land(ch_roll)
		_land_text(ch_sum, ch_sym, ch_roll)
	else:
		# v32: the cup rattles, both dice leave the hand; every strike on the felt is the die's own sound
		Audio.play("dice_cup")
		Audio.play("dice")
		def_die.tumble(def_roll, ta, 1.0)
		ch_die.tumble(ch_roll, tb, -1.0)
		for dd in [def_die, ch_die]:
			dd.impact.connect(func(n: int, _st: float):
				if n == 1 and token == _duel_token:
					_panel_shake(Vector2(0, 2.0)))
		var t := 0.0
		var fast_forward := false
		while t < ta + 0.15 and not _skip() and is_instance_valid(def_die) and not fast_forward:
			if t > 0.1 and (Input.is_action_just_pressed("ui_accept") or Input.is_key_pressed(KEY_SPACE) or _any_pad_a()):
				fast_forward = true
				break
			await get_tree().process_frame
			t += get_process_delta_time()

		# Defender lands and reveals first
		if is_instance_valid(def_die) and not _skip():
			def_die.land(def_roll)
			_land_text(def_sum, def_sym, def_roll)
			if Settings.screen_shake and not Settings.reduce_motion:
				_panel_shake(Vector2(0, 3.5))
			if def_face != null:
				def_face.emotion = "CONFIDENT" if def_roll >= 4 else "NERVOUS"

		await _count_bonus(def_side, def_sym, def_roll, token)
		# v45: say what the second die still has to do. If nothing it can show changes the winner, say that and do not drag it out.
		var need := _roll_needed(ch_side, def_sym + def_roll + _duel_points(def_side))
		_say_need(ch_side, need)
		var pause_dur := 0.2 if (fast_forward or need <= 1 or need > 6) else maxf(Settings.dur(0.75), 0.3)
		var pt := 0.0
		while pt < pause_dur and not _skip():
			await get_tree().process_frame
			pt += get_process_delta_time()

		# Challenger lands and reveals second
		if is_instance_valid(ch_die) and not _skip():
			ch_die.land(ch_roll)
			_land_text(ch_sum, ch_sym, ch_roll)
			if Settings.screen_shake and not Settings.reduce_motion:
				_panel_shake(Vector2(0, 4.5))
			if ch_face != null:
				ch_face.emotion = "CONFIDENT" if ch_roll >= 4 else "NERVOUS"
			await _count_bonus(ch_side, ch_sym, ch_roll, token)

		if _skip():
			def_die.land(def_roll)
			_land_text(def_sum, def_sym, def_roll)
			ch_die.land(ch_roll)
			_land_text(ch_sum, ch_sym, ch_roll)

	if _die_a == null or token != _duel_token:
		return
	_show_score(def_side, def_sym, def_roll, _duel_points(def_side))
	_show_score(ch_side, ch_sym, ch_roll, _duel_points(ch_side))
	duel_phase = DuelPhase.REVEAL


## The points added to a side's card and die, from the notes the engine's own events left (relics, the boss), after the +3 cap.
func _duel_points(side: String) -> int:
	var plus := 0
	var minus := 0
	var boss := 0
	for b in (duel_notes.get(str(_duel_ev.get("player" + side, "")), {}) as Dictionary).get("bonus", []):
		if str(b[0]) == tr("보스 조작"):
			boss += int(b[1])
		elif int(b[1]) >= 0:
			plus += int(b[1])
		else:
			minus += int(b[1])
	return mini(plus, RelicManager.DUEL_RELIC_CAP) + minus + boss


## Who takes a tie because of the Bribed Judge ("" = the plain rule: the challenger). Both or neither: the plain rule.
func _tie_judge(a: String, b: String) -> String:
	var ja: bool = state_relics.get(a, null) is Array and (state_relics[a] as Array).has("bribed_judge")
	var jb: bool = state_relics.get(b, null) is Array and (state_relics[b] as Array).has("bribed_judge")
	return "" if ja == jb else (a if ja else b)


## The lowest face with which `side` still beats `score` (1 = any, 7 = none). Loaded dice count a 1 or 2 as their floor.
func _roll_needed(side: String, score: int) -> int:
	var pid := str(_duel_ev.get("player" + side, ""))
	var other := str(_duel_ev.get("playerB" if side == "A" else "playerA", ""))
	var judge := _tie_judge(pid, other)
	var tie_wins: bool = judge == pid or (judge == "" and str(_duel_ev.get("challengerId", "")) == pid)
	var loaded: bool = state_relics.get(pid, null) is Array and (state_relics[pid] as Array).has("loaded_dice")
	for face in range(1, 7):
		var f: int = RelicManager.LOADED_DICE_FLOOR if (loaded and face < 3) else face
		var mine := int(_duel_ev.get("symbol" + side, 0)) + f + _duel_points(side)
		if mine > score or (mine == score and tie_wins):
			return face
	return 7


func _say_need(side: String, need: int) -> void:
	var line := ""
	var pid := str(_duel_ev.get("player" + side, ""))
	var other := str(_duel_ev.get("playerB" if side == "A" else "playerA", ""))
	if need > 1 and need <= 6:
		line = (T.t("%s, %d 이상이면 승리") % [_nm(pid), need])
	else:
		line = (T.t("주사위와 상관없이 %s 승리") % _nm(pid if need <= 1 else other))
	if _duel_tag != null and is_instance_valid(_duel_tag):
		_duel_tag.add_theme_font_size_override("font_size", _fs(20))
		_duel_tag.text = line


## "눈 6 + 2 - 1 = 7": the same numbers the engine compared.
func _show_score(side: String, sym: int, roll: int, bonus: int) -> void:
	var lbl: Label = _sum_a if side == "A" else _sum_b
	var src: Label = _src_a if side == "A" else _src_b
	if lbl == null or not is_instance_valid(lbl):
		return
	lbl.text = T.t("눈 %d + %d") % [sym, roll] + ((" + %d" if bonus > 0 else " - %d") % absi(bonus) if bonus != 0 else "") + " = %d" % (sym + roll + bonus)
	var parts: Array = []
	var dn: Dictionary = duel_notes.get(str(_duel_ev.get("player" + side, "")), {})
	if (dn.get("die", []) as Array).size() == 3:
		parts.append(T.t("주사위 %d→%d %s") % [int(dn["die"][0]), int(dn["die"][1]), str(dn["die"][2])])
	var plus := 0
	for b in dn.get("bonus", []):
		parts.append(("%s +%d" if int(b[1]) >= 0 else "%s %d") % [str(b[0]), int(b[1])])
		plus += int(b[1]) if (int(b[1]) > 0 and str(b[0]) != tr("보스 조작")) else 0
	if plus > RelicManager.DUEL_RELIC_CAP:
		parts.append(T.t("최대 +%d") % RelicManager.DUEL_RELIC_CAP)
	src.text = " · ".join(parts) if not parts.is_empty() else " "


## After a die lands: the running score, then each relic's point on its own beat, so it is clear which one did what.
func _count_bonus(side: String, sym: int, roll: int, token: int) -> void:
	var notes: Array = (duel_notes.get(str(_duel_ev.get("player" + side, "")), {}) as Dictionary).get("bonus", [])
	var lbl: Label = _sum_a if side == "A" else _sum_b
	if notes.is_empty() or _skip() or Settings.reduce_motion:
		return
	var total := sym + roll
	var shown_plus := 0
	for i in range(notes.size()):
		await _pause(0.2)
		if _skip() or token != _duel_token or lbl == null or not is_instance_valid(lbl):
			return
		var v := int(notes[i][1])
		if v > 0 and str(notes[i][0]) != tr("보스 조작"):
			v = mini(v, RelicManager.DUEL_RELIC_CAP - shown_plus)
			shown_plus += v
		total += v
		lbl.text = "%d  (%s%d)" % [total, "+" if v >= 0 else "", v]
		(_src_a if side == "A" else _src_b).text = str(notes[i][0])
		Audio.play_combo("chip_clink", 3 + i * 2) if v >= 0 else Audio.play_pitched("chip_clink", 0.8)
		lbl.scale = Vector2(1.18, 1.18)
		lbl.create_tween().tween_property(lbl, "scale", Vector2.ONE, 0.14)
	await _pause(0.2)
	if token == _duel_token and lbl != null and is_instance_valid(lbl):
		_show_score(side, sym, roll, _duel_points(side))


func add_duel_note(pid: String, kind: String, a, b = null, name: String = "") -> void:
	if not duel_notes.has(pid):
		duel_notes[pid] = {"bonus": [], "die": []}
	if kind == "die":
		duel_notes[pid]["die"] = [int(a), int(b), name]
	else:
		duel_notes[pid]["bonus"].append([name, int(a)])


func _land_text(lbl: Label, sym: int, roll: int) -> void:
	lbl.text = T.t("눈 %d + %d") % [sym, roll]
	# a relic changed the die: say from what, and which relic (never a silent number swap)
	var side_pid := ""
	if _sum_a != null and lbl == _sum_a:
		side_pid = str(_duel_ev.get("playerA", ""))
	elif _sum_b != null and lbl == _sum_b:
		side_pid = str(_duel_ev.get("playerB", ""))
	var dn: Array = (duel_notes.get(side_pid, {}) as Dictionary).get("die", []) if duel_notes.get(side_pid, null) is Dictionary else []
	if dn.size() == 3 and _src_a != null:
		(_src_a if lbl == _sum_a else _src_b).text = T.t("주사위 %d→%d %s") % [int(dn[0]), int(dn[1]), str(dn[2])]
	if Settings.reduce_motion or not lbl.is_inside_tree():
		return
	lbl.scale = Vector2(1.25, 1.25)
	create_tween().tween_property(lbl, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func finish_duel(ev: Dictionary) -> void:
	if _die_a == null or duel_phase >= DuelPhase.SETTLEMENT:
		return                                  # settlement is shown exactly once
	var token := _duel_token
	if duel_phase < DuelPhase.REVEAL:           # skipped / replayed fast: land the dice first
		_die_a.land(int(ev.get("rollA", 0)))
		_die_b.land(int(ev.get("rollB", 0)))
	duel_phase = DuelPhase.SETTLEMENT
	var sym_a := int(_duel_ev.get("symbolA", 0))
	var sym_b := int(_duel_ev.get("symbolB", 0))
	var roll_a := int(ev.get("rollA", 0))
	var roll_b := int(ev.get("rollB", 0))
	var score_a := int(ev.get("scoreA", sym_a + roll_a))
	var score_b := int(ev.get("scoreB", sym_b + roll_b))
	var bonus_a := score_a - (sym_a + roll_a)
	var bonus_b := score_b - (sym_b + roll_b)
	_show_score("A", sym_a, roll_a, bonus_a)
	_show_score("B", sym_b, roll_b, bonus_b)
	_die_a.glow = ev["winnerId"] == ev["playerA"]
	_die_b.glow = ev["winnerId"] == ev["playerB"]
	_die_a.dim = not _die_a.glow
	_die_b.dim = not _die_b.glow
	var win_side := "A" if _die_a.glow else "B"
	var winner_card: PanelContainer = _card_a if win_side == "A" else _card_b
	var loser_card: PanelContainer = _card_b if win_side == "A" else _card_a
	for pair in [[_card_a, _die_a.glow], [_card_b, _die_b.glow]]:
		if pair[0] != null:
			var w_sb: StyleBoxFlat
			if pair[1]:
				w_sb = W.sb(Color(T.WALNUT_HI, 0.93), T.GOLD, 4, 16, Vector4(12, 10, 12, 10))
				w_sb.shadow_color = Color(T.GOLD, 0.32)
				w_sb.shadow_size = 14
			else:
				w_sb = W.sb(Color(T.BG_DEEP, 0.85), Color(T.BRASS, 0.25), 1, 16, Vector4(12, 10, 12, 10))
			pair[0].add_theme_stylebox_override("panel", w_sb)
	# how surprising / how big: shown as words, from the real symbols and the real pot (the rules and the odds are untouched)
	var loser_id: String = ev["playerB"] if win_side == "A" else ev["playerA"]
	var win_face: Control = _face_a if win_side == "A" else _face_b
	var lose_face: Control = _face_b if win_side == "A" else _face_a
	if win_face != null:
		win_face.emotion = "TRIUMPHANT"
	if lose_face != null:
		lose_face.emotion = Characters.emotion_for("lose", str(personalities.get(loser_id, "")))
	var chance_w := _duel_prob(str(ev["winnerId"]), int(_duel_ev["symbol" + win_side]), loser_id, int(_duel_ev["symbol" + ("B" if win_side == "A" else "A")]), ev["winnerId"] == _duel_ev["challengerId"], null, _stake)
	var upset := chance_w < 0.3 and not bool(ev["tie"])
	var photo_finish := absi(score_a - score_b) == 1
	var big_pot := _stake >= 40000
	# verdict: words + arrows, never colour alone; the winner's gain counts up
	for side in ["A", "B"]:
		var won: bool = ev["winnerId"] == ev["player" + side]
		var lbl: Label = _verdict_a if side == "A" else _verdict_b
		lbl.add_theme_color_override("font_color", T.OK if won else T.DANGER)
		lbl.text = T.t("▲ 승리" if won else "▼ 패배") + ("  $0" if (not won and _stake > 0) else "")
	var who := _nm(ev["winnerId"]) + (_me_tag(ev["winnerId"]))
	_duel_tag.add_theme_font_size_override("font_size", _fs(15))
	_duel_banner.text = T.t("%s · 결투 승리!") % who.to_upper()
	_duel_tag.text = T.t("역전승!  승률 %d%%였던 쪽이 이겼어요") % int(round(chance_w * 100.0)) if upset else (T.t("아슬아슬한 1점 차 극적 승부!") if photo_finish else (T.t("큰 판돈의 승부") if big_pot else " "))
	if loser_id == human_id and chance_w <= 0.4:       # I had the better odds: the loss was the dice, not the decision
		_duel_tag.text = T.t("승률 %d%%로 이길 결투였어요. 주사위가 등을 돌렸네요") % int(round((1.0 - chance_w) * 100.0))
	var d := Settings.dur(0.7)
	var win_lbl: Label = _verdict_a if win_side == "A" else _verdict_b
	var motion := not Settings.reduce_motion and not _skip() and d > 0.0 and is_inside_tree()
	if _stake > 0 and motion:
		var tw := create_tween()
		tw.tween_method(func(v: float):
			if token == _duel_token and is_instance_valid(win_lbl):
				win_lbl.text = T.t("▲ 승리  +%s") % T.money(int(round(v / float(Eng.MONEY_STEP))) * Eng.MONEY_STEP)
			if token == _duel_token and _pot_label != null and is_instance_valid(_pot_label):
				_pot_label.text = T.money(int(round((float(_stake) - v) / float(Eng.MONEY_STEP))) * Eng.MONEY_STEP)
		, 0.0, float(_stake), d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.finished.connect(func(): _enter_reaction(token))
	else:
		if _stake > 0:
			win_lbl.text = T.t("▲ 승리  +%s") % T.money(_stake)
			if _pot_label != null:
				_pot_label.text = T.money(0)
		_enter_reaction(token)
	# winner steps forward, loser steps back
	if motion:
		# v5 strike rhythm: wind-up (winner draws back) -> strike (winner surges, tilting toward the loser) -> impact
		# (loser jolts away in a red flash, the panel kicks, a slap / boom by stake) -> short hold -> both settle.
		# Scale and rotation only: the cards stay in their container slots, so layout never fights the motion.
		var toward := 1.0 if win_side == "A" else -1.0          # A sits on the left, B on the right
		var heavy := upset or big_pot or photo_finish
		winner_card.pivot_offset = winner_card.size / 2.0
		loser_card.pivot_offset = loser_card.size / 2.0
		var st := create_tween()
		st.tween_property(winner_card, "scale", Vector2(0.95, 0.95), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		st.parallel().tween_property(winner_card, "rotation", deg_to_rad(-3.0 * toward), 0.07)
		st.tween_property(winner_card, "scale", Vector2(1.12, 1.12), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		st.parallel().tween_property(winner_card, "rotation", deg_to_rad(5.0 * toward), 0.07)
		st.tween_callback(func():
			if token != _duel_token or not is_instance_valid(loser_card):
				return
			Audio.play_pitched("card_slam", 0.85 if heavy else 1.0, 2.0 if heavy else 0.0)
			if heavy:
				Audio.play_pitched("door_bust", 1.15, -4.0)
			loser_card.modulate = Color(1.7, 0.55, 0.5, 1.0)
			loser_card.scale = Vector2(0.9, 0.9)
			loser_card.rotation = deg_to_rad(6.0 * toward)
			_panel_shake(Vector2(9.0, 3.0) if heavy else Vector2(5.0, 2.0))
			var lt := create_tween()
			lt.tween_interval(0.05)                                     # a breath of hit-stop
			lt.tween_property(loser_card, "rotation", deg_to_rad(-2.0 * toward), 0.09)
			lt.parallel().tween_property(loser_card, "modulate", Color(0.8, 0.8, 0.8, 1.0), 0.28)
			lt.tween_property(loser_card, "rotation", 0.0, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			lt.parallel().tween_property(loser_card, "scale", Vector2(0.95, 0.95), 0.2).set_trans(Tween.TRANS_QUAD))
		st.tween_interval(0.06)
		st.tween_property(winner_card, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		st.parallel().tween_property(winner_card, "rotation", 0.0, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if heavy:
			_flash = 1.0
			create_tween().tween_property(self, "_flash", 0.0, 0.8)
			_panel_shake(Vector2(6.0, 3.0))
		_duel_banner.pivot_offset = _duel_banner.size / 2.0
		_duel_banner.scale = Vector2(0.6, 0.6)
		_duel_banner.modulate.a = 0.0
		var bt := create_tween().set_parallel()
		bt.tween_property(_duel_banner, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		bt.tween_property(_duel_banner, "modulate:a", 1.0, 0.2)
	if not motion:
		loser_card.modulate = Color(0.8, 0.8, 0.8, 1.0)
	# in-character reactions: the winner and the loser each say one line (AI players only; the human has no scripted lines)
	var seed_n := int(ev.get("seq", 0))
	var win_sit := "win_upset" if upset else ("win_big" if big_pot else "win")
	var lose_sit := "lose_big" if big_pot else "lose"
	_bubble(ev["winnerId"], win_sit, seed_n, _bubble_a if win_side == "A" else _bubble_b)
	_bubble(loser_id, lose_sit, seed_n + 1, _bubble_b if win_side == "A" else _bubble_a)
	if ev["tie"]:
		Audio.play("tie")
		if ev["winnerId"] == _duel_ev["challengerId"]:
			set_status(T.t("동점 (%d vs %d) — 룰에 따라 결투를 선언한 도전자(%s) 승리!") % [int(ev["scoreA"]), int(ev["scoreB"]), _nm(ev["winnerId"])])
		else:
			set_status(T.t("동점 (%d vs %d) — 매수한 판사 판정으로 %s 승리!") % [int(ev["scoreA"]), int(ev["scoreB"]), _nm(ev["winnerId"])])
			_duel_tag.text = T.t("매수한 판사 판정! 동점 규칙 무효화")
	else:
		set_status(T.t("점수 비교 (%d vs %d) — 점수가 높은 %s 승리!") % [int(ev["scoreA"]), int(ev["scoreB"]), _nm(ev["winnerId"])])


func _enter_reaction(token: int) -> void:
	if token == _duel_token and duel_phase == DuelPhase.SETTLEMENT:
		duel_phase = DuelPhase.REACTION


func _bubble(pid: String, situation: String, seed_n: int, lbl: Label) -> void:
	if lbl == null or pid == human_id or not personalities.has(pid):
		return
	situation = Characters.mood(_nm(pid), situation)
	var text := Characters.line_for(_nm(pid), personalities[pid], situation, seed_n)
	if text == "":
		return
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.text = KoreanWrap.wrap_text("\"%s\"" % text)
	lbl.add_theme_color_override("font_color", T.GOLD)
	Audio.bark(_nm(pid), situation)


## After a duel the player is in the room for, the result stays until they confirm (never auto-advances).
func ask_continue() -> void:
	if duel_phase == DuelPhase.WAITING or duel_phase == DuelPhase.DONE:
		return                                  # one confirmation prompt per duel
	duel_phase = DuelPhase.WAITING
	_clear(_action_box)
	var b := W.button(tr("결과 확인 (계속)"), "primary", _fs(18), Vector2(_fs(300), _fs(52)))
	InputPrompt.bind_button(b, tr("결과 확인 (계속)"), "confirm_btn")
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action_box.add_child(b)
	b.pressed.connect(func():
		if b.disabled:
			return
		b.disabled = true
		decided.emit(true), CONNECT_ONE_SHOT)
	W.arm_focus(b, 0.6)
	await decided
	duel_phase = DuelPhase.DONE
	_clear(_action_box)


func close() -> void:
	duel_phase = DuelPhase.NONE
	_duel_token += 1
	Audio.focus(false)
	if visible and not neg.is_empty():
		Audio.play("panel_close")
	neg = {}
	proposal = {}
	marks = {}
	_duel_ev = {}
	_speech_box.visible = false
	_die_a = null
	_die_b = null
	if visible:
		_present(false)          # the content stays on screen while it slides out; _finish_close() clears it
	else:
		_finish_close()


func _finish_close() -> void:
	if not neg.is_empty():
		return                   # a new event opened while the old one was sliding out
	visible = false
	_stage_mode = false
	_apply_style(false)
	_header.visible = true
	_rows.visible = true
	_split.visible = true
	slide = 0.0
	modulate.a = 1.0
	_clear(_header)
	_clear(_rows)
	_row_faces.clear()
	_proposal_active = false
	_clear(_duel_box)
	_clear(_action_box)
	_clear_split()
	_status.text = ""


## ---------------------------------------------------------------- human input

func ask_roll() -> void:
	_clear(_action_box)
	set_status(tr("내 차례예요. 버튼을 눌러 주사위를 굴리세요."))
	var b := W.button(tr("주사위 던지기"), "primary", _fs(20), Vector2(_fs(320), _fs(56)))
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action_box.add_child(b)

	var sub_lbl := W.label(_roll_hint_text(), _fs(12), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	_roll_hint_label = sub_lbl
	_action_box.add_child(sub_lbl)

	var holding := [false]
	var key_holding := [false]
	var key_armed := [false]
	var hold_time := [0.0]
	var rolled := [false]

	var do_roll := func():
		if rolled[0]:
			return
		rolled[0] = true
		b.disabled = true
		b.text = tr("주사위 굴리는 중…")
		Audio.play("confirm")
		decided.emit(true)

	var start_shake := func(from_key: bool = false):
		if rolled[0] or holding[0]:
			return
		holding[0] = true
		key_holding[0] = from_key
		hold_time[0] = 0.0
		b.text = tr("주사위 흔드는 중… (놓으면 굴리기)")

	var stop_shake := func():
		if holding[0]:
			holding[0] = false
			key_holding[0] = false
			do_roll.call()

	b.button_down.connect(func(): start_shake.call(false))
	b.button_up.connect(func(): stop_shake.call())
	b.pressed.connect(func():
		if not rolled[0]:
			do_roll.call())

	W.arm_focus(b, 0.5)

	# Keyboard / gamepad hold monitoring loop
	var tick_timer := 0.0
	while not rolled[0] and is_instance_valid(b) and is_visible_in_tree():
		await get_tree().process_frame
		if rolled[0] or not is_instance_valid(b):
			break
		var dt: float = get_process_delta_time()
		var key_or_pad_held := Input.is_action_pressed("ui_accept") or _any_pad_a() or Input.is_key_pressed(KEY_SPACE)
		if b.focus_mode == Control.FOCUS_ALL and not key_or_pad_held:
			key_armed[0] = true
		if key_armed[0] and key_or_pad_held and not holding[0] and not rolled[0]:
			start_shake.call(true)
		elif not key_or_pad_held and key_holding[0]:
			stop_shake.call()
			break

		if holding[0]:
			hold_time[0] += dt
			tick_timer += dt
			if tick_timer >= 0.12:
				tick_timer = 0.0
				Audio.play("tick")
			if _die_a != null and is_instance_valid(_die_a):
				_die_a.rotation = randf_range(-0.12, 0.12)
			if _die_b != null and is_instance_valid(_die_b):
				_die_b.rotation = randf_range(-0.12, 0.12)
			if Settings.screen_shake and not Settings.reduce_motion and int(hold_time[0] * 10.0) % 2 == 0:
				b.position += Vector2(randf_range(-1.5, 1.5), randf_range(-1.5, 1.5))
			if hold_time[0] >= 1.8:
				stop_shake.call()
				break

	if _die_a != null and is_instance_valid(_die_a):
		_die_a.rotation = 0.0
	if _die_b != null and is_instance_valid(_die_b):
		_die_b.rotation = 0.0
	_clear(_action_box)

	if not rolled[0]:
		await decided
	_clear(_action_box)


func ask_response(view: Dictionary) -> String:
	var n: Dictionary = view["negotiation"]
	var me: String = view["you"]
	var offer: int = n["proposal"][me]
	var prop_id: String = n["proposerId"]
	var pot: int = int(n["proposal"][me]) + int(n["proposal"][prop_id])
	var chance := _duel_prob(me, int(n["symbols"][me]), prop_id, int(n["symbols"][prop_id]), true, view.get("relics", null), pot, view)
	var ev_duel := int(round(chance * float(pot) / float(Eng.MONEY_STEP))) * Eng.MONEY_STEP
	var duel_better := ev_duel > offer
	_clear(_action_box)
	set_stage(1)
	var prop_tell := Characters.tell_for(_nm(prop_id), personalities.get(prop_id, "")) if personalities.has(prop_id) else ""
	var st_line := T.t("%s 님의 제안 · 내 몫 %s. 수락하거나 결투로 승부할 수 있어요.") % [_nm(prop_id), T.money(offer)]
	if prop_tell != "":
		st_line += "\n%s %s: %s" % [_nm(prop_id), tr("성향"), prop_tell]
	set_status(st_line)

	# Visual 0.2s glanceable Duel Win Odds gauge above the two decision cards
	if Settings.beginner_hints:
		var ob := OddsBar.new()
		ob.u = u
		ob.my_prob = chance
		ob.my_label = _nm(me)
		ob.opp_label = _nm(prop_id)
		ob.custom_minimum_size = Vector2(0, _fs(28))
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_action_box.add_child(ob)

	# Boss counter-play callout when responding to the Boss on their telegraphed venue
	var resp_boss: Dictionary = view.get("boss", state_boss) if (view.get("boss", null) is Dictionary) else state_boss
	var cur_bar_id: String = str(n.get("barId", neg.get("barId", "")))
	if str(resp_boss.get("id", "")) == prop_id and cur_bar_id != "" and cur_bar_id == str(resp_boss.get("targetBarId", "")):
		var bb_amt := int(resp_boss.get("bounty", 20000))
		var bc_box := PanelContainer.new()
		bc_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bc_box.add_theme_stylebox_override("panel", W.sb(Color(T.BURGUNDY, 0.93), T.RAID_RED.lightened(0.24), 1, 8, Vector4(12, 4, 12, 4)))
		var bc_row := HBoxContainer.new()
		bc_row.add_theme_constant_override("separation", 6)
		var b_ic := T.system_icon("status_boss")
		if b_ic != null:
			bc_row.add_child(W.icon_rect(b_ic, Vector2(_fs(15), _fs(15)), T.GOLD_LIGHT))
		bc_row.add_child(W.label(KoreanWrap.wrap_text(tr("보스 표적 · 결투 승리 시 현상금 +%s + 다음 라운드 반칙 차단") % T.money(bb_amt)), _fs(12), T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
		bc_box.add_child(bc_row)
		_action_box.add_child(bc_box)

	# two big choice cards: each IS the button. A neutral note marks the one with the higher expected value (a fact from the odds, not advice).
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", _fs(16))
	_action_box.add_child(hb)
	var mk := func(kind: String, title: String, big: String, line1: String, line2: String, better: bool, col: Color) -> Button:
		var bt := Button.new()
		bt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND      # v36: the glove
		bt.custom_minimum_size = Vector2(_fs(256), _fs(134))
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.focus_mode = Control.FOCUS_ALL
		bt.text = ""
		var bg := T.EMERALD_DEEP if kind == "ACCEPT" else T.WALNUT
		var normal := W.sb(bg, Color(col, 0.96) if better else Color(col, 0.50), 4 if better else 2, 14, Vector4(12, 10, 12, 10))
		normal.shadow_color = Color(0, 0, 0, 0.45)
		normal.shadow_size = 8
		var hov := W.sb(bg.lightened(0.12), col, 4, 14, Vector4(12, 10, 12, 10))
		hov.shadow_color = Color(col, 0.25)
		hov.shadow_size = 12
		bt.add_theme_stylebox_override("normal", normal)
		bt.add_theme_stylebox_override("hover", hov)
		bt.add_theme_stylebox_override("pressed", W.sb(bg.lightened(0.06), col, 4, 14, Vector4(12, 10, 12, 10)))
		bt.add_theme_stylebox_override("focus", W.sb(Color(0, 0, 0, 0), T.TEXT, 3, 14, Vector4(12, 10, 12, 10)))
		bt.set_meta("kind", kind)
		bt.set_meta("col", col)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 2)
		var l0 := W.label(title, _fs(18), col.lightened(0.12), "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
		bt.set_meta("title_label", l0)
		var l1 := W.label(big, _fs(32), T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
		l1.add_theme_constant_override("outline_size", 4)
		l1.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		var l2 := W.label(line1, _fs(14), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		var l3 := W.label(T.t(line2), _fs(13), col.lightened(0.15) if better else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		for l in [l0, l1, l2, l3]:
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			# a long line (a translation, "◀ better on average") wraps inside the card instead of running out of it
			l.autowrap_mode = TextServer.AUTOWRAP_WORD
			l.custom_minimum_size = Vector2(maxf(40.0, bt.custom_minimum_size.x - 26.0), 0)
			v.add_child(l)
		bt.add_child(v)
		# the card is as tall as its lines need (a wrapped line on a small screen or in English never runs out of it)
		(func():
			if is_instance_valid(bt) and is_instance_valid(v):
				bt.custom_minimum_size.y = maxf(bt.custom_minimum_size.y, v.get_combined_minimum_size().y + 18.0)).call_deferred()
		return bt
	var acc: Button
	var duel: Button
	if Settings.beginner_hints:
		acc = mk.call("ACCEPT", tr("수락"), T.money(offer), tr("지금 바로 받는 확실한 금액"), tr("위험 없음"), offer > ev_duel, T.OK)
		duel = mk.call("DUEL", tr("결투"), T.t("승률 %d%%") % int(round(chance * 100.0)), T.t("이기면 %s · 지면 $0") % T.money(pot), T.t("기대값 약 %s") % T.money(ev_duel), duel_better, T.DANGER)
	else:
		acc = mk.call("ACCEPT", tr("수락"), T.money(offer), tr("지금 바로 받는 확실한 금액"), tr("위험 없음"), false, T.OK)
		duel = mk.call("DUEL", tr("결투"), T.money(pot), T.t("이기면 %s · 지면 $0") % T.money(pot), tr("위험 부담"), false, T.DANGER)
	if offer <= 0:                     # (a tiny pot can still leave nothing for me): say so instead of "sure money, no risk"
		acc.queue_free()
		acc = mk.call("ACCEPT", tr("수락"), T.money(0), tr("받는 돈이 없어요"), tr("결투에서 져도 똑같이 $0"), false, T.WARM_GRAY)
	acc.text = "ACCEPT"
	duel.text = "DUEL"
	acc.add_theme_color_override("font_color", Color(0, 0, 0, 0))             # the card's own labels carry the text; these keep the button text searchable
	acc.add_theme_color_override("font_hover_color", Color(0, 0, 0, 0))
	acc.add_theme_color_override("font_pressed_color", Color(0, 0, 0, 0))
	acc.add_theme_color_override("font_focus_color", Color(0, 0, 0, 0))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		duel.add_theme_color_override(c, Color(0, 0, 0, 0))
	hb.add_child(acc)
	hb.add_child(duel)
	# which card is better on average is said in words here (the cards only mark it with their frame): a long marker
	# inside the card ran out of it on a small screen
	var better_note := ""
	if Settings.beginner_hints:
		better_note = T.t("평균적으로는 결투가 더 유리") if duel_better else (T.t("평균적으로는 수락이 더 유리") if offer > ev_duel else "")
	var note := W.label(((better_note + "  ·  ") if better_note != "" else "") + T.t("결투는 도박이에요. 동점이면 결투를 건 사람이 이겨요."), _fs(13), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_action_box.add_child(note)
	# keyboard / gamepad: left-right moves between the two cards (wraps), accept / Enter chooses the focused one
	acc.focus_neighbor_right = duel.get_path()
	acc.focus_neighbor_left = duel.get_path()
	duel.focus_neighbor_left = acc.get_path()
	duel.focus_neighbor_right = acc.get_path()
	# DECIDING -> LOCKED: the first choice wins; the cards freeze, show what was chosen, and nothing else is accepted
	var locked := [false]
	var choose := func(kind: String) -> void:
		if locked[0]:
			return
		locked[0] = true
		var chosen: Button = acc if kind == "ACCEPT" else duel
		var other: Button = duel if kind == "ACCEPT" else acc
		var col: Color = chosen.get_meta("col")
		chosen.disabled = true
		other.disabled = true
		chosen.add_theme_stylebox_override("disabled", W.sb(Color(col, 0.22), col, 4, 12, Vector4(10, 8, 10, 8)))
		other.add_theme_stylebox_override("disabled", W.sb(T.BG_PANEL_2, Color(T.BRASS, 0.25), 1, 12, Vector4(10, 8, 10, 8)))
		other.modulate = Color(1, 1, 1, 0.45)
		(chosen.get_meta("title_label") as Label).text = tr("수락 확정") if kind == "ACCEPT" else tr("결투 선언")
		Audio.play("confirm")
		set_status(T.t("%s — 잠시만요…") % T.t("수락했어요" if kind == "ACCEPT" else "결투를 선언했어요"))
		await _pause(0.35)                                       # the choice stays visible for a moment (no extra click needed)
		decided.emit(kind)
	acc.pressed.connect(func(): choose.call("ACCEPT"))
	duel.pressed.connect(func(): choose.call("DUEL"))
	W.arm_focus(acc if offer > 0 else duel, 0.5)               # the default focus is the safe card (accept); Enter only answers once the card has focus
	reset_size()
	var v = await decided
	_clear(_action_box)
	return str(v)


## Calculates preset opponent share with proposer advantage:
## - Round to nearest $5,000
## - If exactly in the middle ($2,500 remainder), floor to lower $5,000 (proposer keeps the extra $2,500)
## - If 25% < $5,000, minimum is $5,000 (if prize allows)
static func calc_preset_opponent_share(prize: int, pct: float, n_others: int = 1) -> int:
	if prize <= 0 or n_others <= 0:
		return 0
	var raw := (float(prize) * pct) / float(n_others)
	var raw_i := int(round(raw))
	var share := 0
	var rem := raw_i % Eng.MONEY_STEP
	if rem == 2500:
		# Exact midpoint: proposer gets more -> opponent's share floored to lower $5,000
		share = raw_i - 2500
	else:
		share = int(round(raw / float(Eng.MONEY_STEP))) * Eng.MONEY_STEP
	# Minimum $5,000 rule: if 25% is under $5,000 (or if share < $5,000), minimum is $5,000
	if share < Eng.MONEY_STEP and prize >= Eng.MONEY_STEP * (n_others + 1):
		share = Eng.MONEY_STEP
	# Clamp so total others share leaves at least min share or remaining for proposer
	var max_share := maxi(0, (prize - Eng.MONEY_STEP) / n_others) if prize >= Eng.MONEY_STEP * (n_others + 1) else (prize / n_others)
	share = clampi(share, 0, max_share)
	return share


func ask_proposal(view: Dictionary) -> Dictionary:
	var n: Dictionary = view["negotiation"]
	var me: String = view["you"]
	var prize: int = n["prize"]
	var others := []
	for id in n["claimantIds"]:
		if id != me:
			others.append(id)
	var suggestion: Dictionary = AI.make_proposal(view, {"rngState": 4242})
	var alloc := {}
	for o in others:
		alloc[o] = int(suggestion[o])
	_clear(_action_box)
	set_stage(0)
	set_status(tr("내가 먼저 제안해요. 상대가 결투를 걸지 않을 만큼 주되, 내 몫은 최대한 지키세요."))

	var s_seed := int(n.get("prize", 0)) * 73 + int(n.get("barId", "").hash()) + int(n.get("seq", 0)) * 19

	var my_plaque := PanelContainer.new()
	my_plaque.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	my_plaque.add_theme_stylebox_override("panel", W.sb(Color(T.BG_PANEL_2, 0.91), Color(T.GOLD, 0.78), 2, 12, Vector4(22, 5, 22, 5)))
	var my_label := W.label("", _fs(24), T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
	my_label.add_theme_constant_override("outline_size", 4)
	my_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	my_plaque.add_child(my_label)
	var warn := W.label("", _fs(13), T.DANGER, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	var amount_labels := {}
	var reaction_labels := {}
	var reaction_meters := {}
	var hints := {}
	var sliders := {}
	var step_small := Eng.MONEY_STEP
	var step_big := Eng.MONEY_STEP * 4
	var syncing := [false]

	var refresh := func() -> void:
		var total := 0
		for o in others:
			total += int(alloc[o])
		var mine := prize - total
		var my_pct := int(round(float(mine) * 100.0 / float(maxi(1, prize))))
		my_label.text = (T.t("내 몫  %s") % T.money(mine)) + "  (%d%%)" % my_pct
		var preview := {}
		preview[me] = mine
		for o in others:
			var a: int = int(alloc[o])
			amount_labels[o].text = T.money(a)
			preview[o] = a
			var contested_prize: int = prize
			for other_id in others:
				if other_id != o:
					contested_prize -= int(alloc.get(other_id, 0))
			contested_prize = maxi(Eng.MONEY_STEP, contested_prize)
			var p_o := _duel_prob(o, int(n["symbols"][o]), me, int(n["symbols"][me]), true, view.get("relics", null), contested_prize, view)
			var base_ev := p_o * float(contested_prize)
			# v13: one model for the AI and this screen (ai/nego_model.gd): the rival's duel value, its temperament as the
			# table shows it, how often it has dueled here, and the standings -> a likely reaction, not a promise
			var pers: String = str(personalities.get(o, ""))
			var tm = view.get("tableMemory", {})
			var dr := 0.0
			var samples := 0
			if tm is Dictionary and tm.has(o):
				samples = int(tm[o].get("duelCalls", 0)) + int(tm[o].get("accepts", 0))
				dr = float(tm[o].get("duelCallRate", 0.0))
			var dv := p_o * (float(contested_prize) + AI.duel_bonus_cash(view, o, me, prize))
			var m_est := NegoModel.estimate_m(pers, dr, samples, AI.standing_shift_for(view, o, contested_prize))
			var chance := NegoModel.accept_chance(a, dv, m_est, float(NegoModel.SIGMA["NORMAL"]))
			var tier := NegoModel.tier(chance)

			var rx_line := ""
			var rx_col: Color = T.TEXT_DIM
			var face_rot := 0.0
			var face_mod := Color.WHITE
			var face_emo := "NEUTRAL"
			var face_scale := Vector2.ONE

			if tier == 0:
				rx_col = T.DANGER
				face_rot = -4.0
				face_mod = Color(1.04, 0.76, 0.76)
				face_emo = "ANGRY"
				face_scale = Vector2(1.04, 1.04)
				rx_line = Characters.line_for(_nm(o), personalities.get(o, "CONSERVATIVE"), "offer_low", s_seed + int(n["symbols"][o]))          # in the rival's own voice
			elif tier <= 2:
				rx_col = T.GOLD if tier == 1 else Color("d8c27a")
				face_rot = 0.0
				face_mod = Color.WHITE
				face_emo = "NERVOUS"
				rx_line = Characters.line_for(_nm(o), personalities.get(o, "CONSERVATIVE"), "offer_mid", s_seed + int(n["symbols"][o]))          # in the rival's own voice
			else:
				rx_col = T.OK
				face_rot = 2.0
				face_mod = Color(1.06, 1.06, 1.0)
				face_emo = "CONFIDENT"
				face_scale = Vector2(1.06, 1.06)
				rx_line = Characters.line_for(_nm(o), personalities.get(o, "CONSERVATIVE"), "offer_good", s_seed + int(n["symbols"][o]))          # in the rival's own voice

			if _row_faces.has(o) and is_instance_valid(_row_faces[o]):
				_row_faces[o].rotation_degrees = face_rot
				_row_faces[o].modulate = face_mod
				_row_faces[o].scale = face_scale
				if "emotion" in _row_faces[o]:
					_row_faces[o].emotion = face_emo

			if reaction_labels.has(o) and is_instance_valid(reaction_labels[o]):
				reaction_labels[o].text = KoreanWrap.wrap_text("\"%s\"" % rx_line)
				reaction_labels[o].add_theme_color_override("font_color", rx_col)
			if reaction_meters.has(o) and is_instance_valid(reaction_meters[o]):
				var mt_bar: ProgressBar = reaction_meters[o]
				mt_bar.value = clampf(chance * 100.0, 4.0, 100.0)
				mt_bar.add_theme_stylebox_override("fill", W.sb(rx_col, Color(0, 0, 0, 0), 0, 4, Vector4.ZERO))

			if Settings.beginner_hints:
				var ev_disp := int(round(dv / float(Eng.MONEY_STEP))) * Eng.MONEY_STEP
				hints[o].text = KoreanWrap.wrap_text(T.t("%s · 상대의 결투 기대값 약 %s (승률 %d%%) · 예상일 뿐, 성향과 상황에 따라 달라져요") % [tr(NegoModel.tier_text(chance)), T.money(ev_disp), int(round(p_o * 100.0))])
				hints[o].add_theme_color_override("font_color", T.OK if tier == 3 else (T.DANGER if tier == 0 else T.GOLD))
			else:
				hints[o].text = tr(NegoModel.tier_text(chance))
				hints[o].add_theme_color_override("font_color", T.OK if tier == 3 else (T.DANGER if tier == 0 else T.GOLD))
			syncing[0] = true
			sliders[o].value = a
			syncing[0] = false
		_draw_split(preview)

	var set_amt := func(o: String, v: int) -> void:
		var total := 0
		for x in others:
			total += int(alloc[x])
		var nv: int = maxi(0, v)
		if total - int(alloc[o]) + nv > prize:
			nv = prize - (total - int(alloc[o]))
		alloc[o] = nv
		refresh.call()

	for o in others:
		var o_card := PanelContainer.new()
		var o_col := _pcolor(o)
		var o_sb := W.sb(Color(T.BG_PANEL, 0.91), Color(T.BRASS, 0.34), 1, 12, Vector4(12, 8, 12, 8))
		o_sb.border_width_left = 4
		o_sb.border_color = o_col
		o_card.add_theme_stylebox_override("panel", o_sb)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		o_card.add_child(box)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", _fs(6))
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		var o_sym := int(n["symbols"][o])
		var id_row := HBoxContainer.new()
		id_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		id_row.add_theme_constant_override("separation", 6)
		var o_die_tex := T.die_icon(o_sym)
		if o_die_tex != null:
			id_row.add_child(W.icon_rect(o_die_tex, Vector2(_fs(20), _fs(20)), Color.WHITE))
		var nm := W.label(_nm(o), _fs(16), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
		id_row.add_child(nm)
		var p_short: String = Characters.info(personalities.get(o, "")).get("short", "") if personalities.has(o) else ""
		if p_short != "":
			var p_badge := UIBadge.make_status(p_short, "", T.WALNUT, Color(o_col, 0.72), o_col.lightened(0.18), maxf(0.85, u * 0.9))
			id_row.add_child(p_badge)
		hb.add_child(id_row)
		var specs := [["−20K", -step_big], ["−5K", -step_small], [null, 0], ["+5K", step_small], ["+20K", step_big]]
		var step_btns: Array = []
		for sp in specs:
			if sp[0] == null:
				var al := W.label("", _fs(20), T.GOLD, "money", HORIZONTAL_ALIGNMENT_CENTER, 800)
				al.custom_minimum_size = Vector2(_fs(104), 0)
				amount_labels[o] = al
				hb.add_child(al)
			else:
				var bt := W.button(sp[0], "secondary", _fs(13), Vector2(_fs(54), 44.0))
				var delta: int = sp[1]
				bt.pressed.connect(func():
					Audio.play("tick")
					set_amt.call(o, int(alloc[o]) + delta))
				hb.add_child(bt)
				step_btns.append(bt)
		box.add_child(hb)
		_link_row.call_deferred(step_btns)
		if personalities.has(o):
			var o_tell := Characters.tell_for(_nm(o), personalities[o])
			if o_tell != "":
				var tl_o := W.label("%s: %s" % [tr("성향"), o_tell], _fs(12), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
				tl_o.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				tl_o.tooltip_text = o_tell
				box.add_child(tl_o)
		var sl := HSlider.new()
		sl.min_value = 0
		sl.max_value = prize
		sl.step = Eng.MONEY_STEP
		sl.custom_minimum_size = Vector2(0, _fs(26))
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sl_track := StyleBoxFlat.new()
		sl_track.bg_color = T.BG_DEEP
		sl_track.border_color = Color(T.BRASS, 0.55)
		sl_track.set_border_width_all(1)
		sl_track.set_corner_radius_all(5)
		sl_track.content_margin_top = 4
		sl_track.content_margin_bottom = 4
		var sl_fill := StyleBoxFlat.new()
		sl_fill.bg_color = o_col
		sl_fill.set_corner_radius_all(5)
		var sl_fill_hi := StyleBoxFlat.new()
		sl_fill_hi.bg_color = o_col.lightened(0.22)
		sl_fill_hi.set_corner_radius_all(5)
		sl.add_theme_stylebox_override("slider", sl_track)
		sl.add_theme_stylebox_override("grabber_area", sl_fill)
		sl.add_theme_stylebox_override("grabber_area_highlight", sl_fill_hi)
		sl.value_changed.connect(func(v: float):
			if not syncing[0]:
				Audio.play("tick")
				set_amt.call(o, int(v)))
		sliders[o] = sl
		box.add_child(sl)
		# Live acceptance thermometer bar (red -> amber -> green as offer rises)
		var meter := ProgressBar.new()
		meter.min_value = 0.0
		meter.max_value = 100.0
		meter.value = 50.0
		meter.show_percentage = false
		meter.custom_minimum_size = Vector2(0, 6.0)
		meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meter.add_theme_stylebox_override("background", W.sb(T.BG_DEEP, Color(T.FRAME_MUTED, 0.5), 1, 4, Vector4.ZERO))
		reaction_meters[o] = meter
		box.add_child(meter)
		var rx_lbl := W.label("", _fs(13), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		rx_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		reaction_labels[o] = rx_lbl
		box.add_child(rx_lbl)
		hints[o] = W.label("", _fs(12), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
		hints[o].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hints[o])
		_action_box.add_child(o_card)
	_action_box.add_child(my_plaque)
	_action_box.add_child(warn)

	var presets := HBoxContainer.new()
	presets.alignment = BoxContainer.ALIGNMENT_CENTER
	presets.add_theme_constant_override("separation", _fs(8))
	_action_box.add_child(presets)

	var hard_btn := W.button(tr("강경한 요구 (25%)"), "secondary", _fs(14), Vector2(_fs(144), _fs(44)))
	var half_btn := W.button(tr("절반씩 (50%)"), "secondary", _fs(14), Vector2(_fs(120), _fs(44)))
	var gen_btn := W.button(tr("관대한 양보 (75%)"), "secondary", _fs(14), Vector2(_fs(144), _fs(44)))
	var sugg_btn: Button = null

	if Settings.beginner_hints:
		sugg_btn = W.button(tr("추천"), "secondary", _fs(14), Vector2(_fs(90), _fs(44)))
		presets.add_child(sugg_btn)
	presets.add_child(hard_btn)
	presets.add_child(half_btn)
	presets.add_child(gen_btn)

	var ok_btn := W.button(tr("제안 전달"), "primary", _fs(20), Vector2(_fs(300), _fs(52)))
	ok_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action_box.add_child(ok_btn)

	var pad_hint := W.label(_proposal_hint_text(), _fs(12), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	_proposal_hint_label = pad_hint
	_action_box.add_child(pad_hint)

	var apply := func(vals: Dictionary) -> void:
		for o in others:
			alloc[o] = int(vals[o])
		refresh.call()

	if sugg_btn != null:
		sugg_btn.pressed.connect(func(): apply.call(suggestion))
	hard_btn.pressed.connect(func():
		var share := calc_preset_opponent_share(prize, 0.25, others.size())
		var d := {}
		for o in others:
			d[o] = share
		apply.call(d))
	half_btn.pressed.connect(func():
		var share := calc_preset_opponent_share(prize, 0.50, others.size())
		var d := {}
		for o in others:
			d[o] = share
		apply.call(d))
	gen_btn.pressed.connect(func():
		var share := calc_preset_opponent_share(prize, 0.75, others.size())
		var d := {}
		for o in others:
			d[o] = share
		apply.call(d))

	var preset_btns: Array = []
	if Settings.beginner_hints:
		preset_btns.append(sugg_btn)
	preset_btns.append_array([hard_btn, half_btn, gen_btn])
	_link_row.call_deferred(preset_btns)
	_proposal_presets = preset_btns
	_proposal_preset_idx = 0
	_proposal_apply_preset = func(idx: int):
		if idx >= 0 and idx < _proposal_presets.size():
			var b: Button = _proposal_presets[idx]
			b.grab_focus()
			b.emit_signal("pressed")
	_proposal_adjust = func(delta: int):
		if not others.is_empty():
			var target_o: String = others[0]
			for cand_o in others:
				if sliders.has(cand_o) and is_instance_valid(sliders[cand_o]) and sliders[cand_o].has_focus():
					target_o = cand_o
					break
			Audio.play("tick")
			set_amt.call(target_o, int(alloc[target_o]) + delta)
	_proposal_warn = func():
		Audio.play("disabled")
		warn.text = tr("취소할 수 없어요. 제안을 보내야 다음으로 넘어가요.")
	_proposal_active = true

	ok_btn.pressed.connect(func():
		if ok_btn.disabled:
			return
		ok_btn.disabled = true
		_proposal_active = false
		Audio.play("confirm")
		var out := {}
		var total := 0
		for o in others:
			out[o] = int(alloc[o])
			total += int(alloc[o])
		out[me] = prize - total
		decided.emit(out), CONNECT_ONE_SHOT)
	refresh.call()
	W.arm_focus(ok_btn, 0.5)
	reset_size()
	var res = await decided
	_proposal_active = false
	_clear(_action_box)
	_clear_split()
	return res


## Visual dual-sided win-probability gauge for 0.2s Accept-vs-Duel comparison.
class OddsBar extends Control:
	const T = preload("res://ui/tokens.gd")
	var my_prob := 0.5
	var my_label := ""
	var opp_label := ""
	var u := 1.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if r.size.x < 20.0 or r.size.y < 10.0:
			return
		var bg := StyleBoxFlat.new()
		bg.bg_color = T.BG_DEEP
		bg.border_color = T.FRAME_MUTED
		bg.set_border_width_all(1)
		bg.set_corner_radius_all(6)
		bg.draw(get_canvas_item(), r)

		var p_me := clampf(my_prob, 0.05, 0.95)
		var inner := r.grow(-2.0)
		var split_x := inner.position.x + inner.size.x * p_me
		var left_r := Rect2(inner.position.x, inner.position.y, maxf(2.0, split_x - inner.position.x - 1.0), inner.size.y)
		var right_r := Rect2(split_x + 1.0, inner.position.y, maxf(2.0, inner.end.x - split_x - 1.0), inner.size.y)

		var lsb := StyleBoxFlat.new()
		lsb.bg_color = T.EMERALD if p_me >= 0.5 else Color("5c481c")
		lsb.set_corner_radius_all(4)
		lsb.draw(get_canvas_item(), left_r)

		var rsb := StyleBoxFlat.new()
		rsb.bg_color = T.BURGUNDY
		rsb.set_corner_radius_all(4)
		rsb.draw(get_canvas_item(), right_r)

		# 50% center tick
		var mid_x := inner.position.x + inner.size.x * 0.5
		draw_line(Vector2(mid_x, inner.position.y), Vector2(mid_x, inner.end.y), Color(1, 1, 1, 0.32), 1.5)

		var f := T.font("ui", 800)
		var fs := maxi(12, int(round(T.fs(12.0 * u, 1.35))))
		var my_pct := int(round(my_prob * 100.0))
		var opp_pct := 100 - my_pct
		var ltxt := "%s %d%%" % [my_label, my_pct]
		var rtxt := "%d%% %s" % [opp_pct, opp_label]
		T.note_text(self, fs, ltxt)
		T.note_text(self, fs, rtxt)
		draw_string(f, Vector2(inner.position.x + 8.0, inner.position.y + inner.size.y * 0.5 + fs * 0.35), ltxt, HORIZONTAL_ALIGNMENT_LEFT, inner.size.x * 0.5 - 12.0, fs, T.GOLD)
		draw_string(f, Vector2(mid_x + 4.0, inner.position.y + inner.size.y * 0.5 + fs * 0.35), rtxt, HORIZONTAL_ALIGNMENT_RIGHT, inner.size.x * 0.5 - 12.0, fs, Color("ffb4ac"))


## Segmented bar: who gets how much of the prize.
class SplitBar extends Control:
	const T = preload("res://ui/tokens.gd")
	var segments: Array = []
	var u := 1.0

	func _draw() -> void:
		var total := 0
		for s in segments:
			total += int(s["amount"])
		if total <= 0:
			return
		# Recessed obsidian bar trough
		var trough := StyleBoxFlat.new()
		trough.bg_color = T.BG_DEEP
		trough.border_color = Color(T.BRASS, 0.45)
		trough.set_border_width_all(1)
		trough.set_corner_radius_all(8)
		trough.draw(get_canvas_item(), Rect2(0, 0, size.x, size.y))
		var x := 2.0
		var inner_w := maxf(4.0, size.x - 4.0)
		var inner_h := maxf(4.0, size.y - 4.0)
		var f := T.font("ui", 800)
		for i in range(segments.size()):
			var s: Dictionary = segments[i]
			var w := inner_w * float(s["amount"]) / float(total)
			if w <= 0.5:
				continue
			var r := Rect2(x, 2.0, maxf(2.0, w - 2.0), inner_h)
			var c_base: Color = Color(s["color"])
			var sb := StyleBoxFlat.new()
			sb.bg_color = c_base.darkened(0.26)
			sb.border_color = c_base.lightened(0.15)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(6)
			sb.draw(get_canvas_item(), r)
			# Subtle top lacquer sheen
			draw_rect(Rect2(r.position.x + 2.0, r.position.y + 2.0, maxf(0.0, r.size.x - 4.0), r.size.y * 0.36), Color(1.0, 1.0, 1.0, 0.11))
			var txt := "%s %s" % [s["label"], T.money(int(s["amount"]))]
			var fs := int(minf(T.fs(13.0 * u, 1.5), r.size.y * 0.58))
			if f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 8:
				txt = T.money(int(s["amount"]))
			if f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= r.size.x - 6:
				T.note_text(self, fs, txt)
				draw_string(f, Vector2(r.position.x + 1.0, r.position.y + r.size.y * 0.68 + 1.0), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(0, 0, 0, 0.85))
				draw_string(f, Vector2(r.position.x, r.position.y + r.size.y * 0.68), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, T.TEXT)
			x += w


## Raised Art Deco circular VS medallion between the two duelists.
class VsMedallion extends Control:
	const T = preload("res://ui/tokens.gd")
	var u := 1.0

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.46
		if r < 8.0:
			return
		# Soft outer crimson/gold halo
		draw_circle(c, r + 4.0 * u, Color(T.DANGER, 0.16))
		# Obsidian brass coin base
		draw_circle(c, r, Color(T.INK, 0.95))
		draw_arc(c, r, 0.0, TAU, 36, T.GOLD, maxf(2.0, 2.6 * u), true)
		draw_arc(c, r - 4.5 * u, 0.0, TAU, 36, Color(T.GOLD, 0.42), maxf(1.0, 1.2 * u), true)
		# Top & bottom Art Deco diamond studs
		for dy in [-r, r]:
			var p := c + Vector2(0, dy)
			var ds := 3.5 * u
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -ds), p + Vector2(ds, 0), p + Vector2(0, ds), p + Vector2(-ds, 0)]), T.GOLD)
		var f := T.font("stamp")
		var fs := int(round(r * 0.84))
		T.note_text(self, fs, "VS")
		draw_string(f, Vector2(0, c.y + fs * 0.36) + Vector2(1.5, 1.5), "VS", HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(0, 0, 0, 0.88))
		draw_string(f, Vector2(0, c.y + fs * 0.36), "VS", HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, T.DANGER)


## The button a controller should land on in this panel (the answer cards, the roll / result button, the offer button):
## the first visible, enabled, focusable button of the action area. Null while the cards are still arming (W.arm_focus).
func default_focus_target() -> Button:
	if _action_box == null or not is_instance_valid(_action_box) or not is_visible_in_tree():
		return null
	for n in _action_box.find_children("*", "Button", true, false):
		var b := n as Button
		if b.is_visible_in_tree() and not b.disabled and b.focus_mode != Control.FOCUS_NONE:
			return b
	return null

extends Control
## The tutorial (Phase 24): Sal, an informant who knows every bar on the strip, walks the player through three real rounds
## on a fixed table (ui/tutorial_plan.gd). Each idea is taught at the moment it happens, by doing it:
##   talk  - Sal says one or two lines; the table is dimmed except the thing he talks about; tap / A / Enter = next
##   do    - the player must do the thing; only the lit area takes input (keyboard / pad work as usual)
## Sits on top of the game screen as its last child (mouse picking follows tree order). It never touches the rules:
## the game asks it to wait at a few points (after_event / before_prompt) and it lights the right control.
## Pause (Esc / Start) works as in a normal game: the overlay steps aside while the pause panel is up.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")
const Portrait = preload("res://ui/portrait.gd")
const IMM = preload("res://platform/input_mode_manager.gd")
const Plan = preload("res://ui/tutorial_plan.gd")
const Rec = preload("res://ui/records.gd")

signal _advance
signal finished(choice: String)        # "play" | "menu"

const GUIDE := "Sal"
const STEPS := {0: "입문 · 환영", 1: "1/3 · 독점 (나 혼자 들어가기)", 2: "2/3 · 협상과 주사위 결투", 3: "3/3 · 딜러와 경찰 단속", 4: "마무리 · 실전 준비 완료"}

var game: Control
var mode := ""                    # "" | "talk" | "do"
var hole := Rect2()               # lit area (this control's coordinates); size 0 = no hole
var _hole_to := Rect2()
var _target_fn: Callable = Callable()
var _until_fn: Callable = Callable()
var _hint_fn: Callable = Callable()
var _busy := false
var _t := 0.0
var _typing := false
var _type_tw: Tween
var _armed_at := 0                # input frame guard: a held / repeated press never skips a line
var done := {}                    # beats already shown (watchers fire once)
var prompt_open := {}             # pending type -> true while that prompt waits for the player
var _halted := false
var _step_round := 0
var _beat_id := 0                 # every beat gets a number: a beat that ends late never clears a newer one

var guide: PanelContainer
var _face: Control
var _name: Label
var _step: Label
var _text: Label
var _hint: Label
var _skip_btn: Button
var _foot: HBoxContainer
var _choice_row: HBoxContainer
var _block_table_accept := false
var _last_guide_rect := Rect2()
var _last_guide_key := ""
var _track: LessonTrack           # three lesson badges at the top: they stamp "수료" as each round ends
var _scene: EntranceCard          # the opening title card / the closing certificate


func _init(p_game: Control) -> void:
	game = p_game
	name = "Tutorial"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 58                  # above the board, the negotiation (45), the modal boards (46) and toasts (50)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	guide = PanelContainer.new()
	guide.mouse_filter = Control.MOUSE_FILTER_PASS        # a tap on the box itself also means "next"
	guide.add_theme_stylebox_override("panel", W.deco(Color(T.BG_PANEL, 0.96), T.GOLD, Vector4(20, 14, 22, 14), _u()))
	add_child(guide)
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_PASS
	hb.add_theme_constant_override("separation", int(16 * _u()))
	guide.add_child(hb)
	_face = Portrait.new()
	_face.character = GUIDE
	_face.personality = "OPPORTUNIST"
	_face.custom_minimum_size = Vector2(92, 92) * _u()
	_face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_face)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_PASS
	vb.add_theme_constant_override("separation", int(6 * _u()))
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(vb)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_PASS
	top.add_theme_constant_override("separation", int(10 * _u()))
	_name = W.label(tr("정보원 Sal"), int(15 * _u()), T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name)
	_step = W.label("", int(13 * _u()), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700)
	top.add_child(_step)
	vb.add_child(top)
	_text = W.label("", int(20 * _u()), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(440, 0) * _u()
	vb.add_child(_text)
	_foot = HBoxContainer.new()
	_foot.mouse_filter = Control.MOUSE_FILTER_PASS
	_foot.add_theme_constant_override("separation", int(12 * _u()))
	_hint = W.label("", int(15 * _u()), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_foot.add_child(_hint)
	_skip_btn = W.button("튜토리얼 건너뛰기", "ghost", int(13 * _u()), Vector2(0, 32) * _u())
	_skip_btn.focus_mode = Control.FOCUS_NONE          # never steals a controller press meant for the table
	_skip_btn.set_meta("no_auto_focus", true)
	_skip_btn.pressed.connect(_on_skip)
	_foot.add_child(_skip_btn)
	vb.add_child(_foot)
	_choice_row = HBoxContainer.new()
	_choice_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_choice_row.alignment = BoxContainer.ALIGNMENT_END
	_choice_row.add_theme_constant_override("separation", int(12 * _u()))
	_choice_row.visible = false
	vb.add_child(_choice_row)
	guide.visible = false
	# the three lessons ride in the guide's header (never over the venues Sal is talking about)
	_track = LessonTrack.new()
	_track.name = "LessonTrack"
	_track.u = _u()
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_track.custom_minimum_size = Vector2(3.0 * 92.0 + 2.0 * 6.0, 24.0) * _u()
	_track.visible = false
	top.add_child(_track)
	top.move_child(_track, 1)
	for i in range(int(game.get("tutorial_from")) - 1):
		_track.stamp(i, true)
		_track.visible = true


func _u() -> float:
	return float(game.get("u")) if game != null and game.get("u") != null else 1.0


## ------------------------------------------------------------------ drawing / input

func _process(delta: float) -> void:
	_t += delta
	if game == null or not is_instance_valid(game):
		return
	# the pause panel (or anything paused) wins: step aside until it is closed
	var hidden: bool = get_tree().paused
	visible = not hidden
	if hidden:
		return
	if get_index() != get_parent().get_child_count() - 1:
		get_parent().move_child(self, -1)            # stay the last child: mouse picking follows tree order
	if mode != "" and _target_fn.is_valid():
		var r = _target_fn.call()
		_hole_to = r if r is Rect2 else Rect2()
	if mode != "":
		hole = Rect2(hole.position.lerp(_hole_to.position, minf(1.0, delta * 14.0)), hole.size.lerp(_hole_to.size, minf(1.0, delta * 14.0))) if hole.has_area() and _hole_to.has_area() else _hole_to
		if _hint_fn.is_valid():
			var h: String = str(_hint_fn.call())
			if h != _hint.text:
				_hint.text = h
		_place_guide()
		queue_redraw()
	if not _busy and not _halted:
		_watch()


func _draw() -> void:
	if mode == "":
		return
	var vp := size
	var a := 0.5 if mode == "do" else 0.66
	var dim := Color(0.01, 0.015, 0.012, a)
	if not hole.has_area():
		draw_rect(Rect2(Vector2.ZERO, vp), dim)
		return
	var h := hole.grow(8.0 * _u())
	draw_rect(Rect2(0, 0, vp.x, h.position.y), dim)
	draw_rect(Rect2(0, h.end.y, vp.x, vp.y - h.end.y), dim)
	draw_rect(Rect2(0, h.position.y, h.position.x, h.size.y), dim)
	draw_rect(Rect2(h.end.x, h.position.y, vp.x - h.end.x, h.size.y), dim)
	# a gold ring that breathes, so the eye finds the lit thing at once
	var pulse := 0.5 + 0.5 * sin(_t * 4.0) if not Settings.reduce_motion else 1.0
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color(T.GOLD, 0.55 + 0.4 * pulse)
	ring.set_border_width_all(maxi(2, int(3.0 * _u())))
	ring.set_corner_radius_all(int(12.0 * _u()))
	ring.anti_aliasing = true
	ring.draw(get_canvas_item(), h.grow(2.0 + 3.0 * pulse))
	if mode == "do":
		# an arrow from the guide's side, bobbing towards the lit area
		var bob := (sin(_t * 5.0) * 6.0 * _u()) if not Settings.reduce_motion else 0.0
		var g := guide.get_rect()
		var above := g.get_center().y < h.get_center().y
		var tip := Vector2(h.get_center().x, h.position.y - 10.0 * _u() + bob) if above else Vector2(h.get_center().x, h.end.y + 10.0 * _u() - bob)
		var d := 1.0 if above else -1.0
		var s := 14.0 * _u()
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-s, -s * 1.2 * d), tip + Vector2(s, -s * 1.2 * d)]), T.GOLD)


func _has_point(p: Vector2) -> bool:
	if mode == "" or not visible:
		return false
	if mode == "do" and hole.has_area() and hole.grow(8.0 * _u()).has_point(p):
		return false               # the lit area belongs to the game: clicks go through
	return true


func _gui_input(event: InputEvent) -> void:
	var press: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or (event is InputEventScreenTouch and event.pressed)
	if not press:
		return
	accept_event()
	if mode == "talk":
		_try_advance()
	elif mode == "do":
		_nudge()


func _input(event: InputEvent) -> void:
	if get_tree().paused or not visible:
		return
	if InputMap.has_action("pause") and event.is_action_pressed("pause"):
		return                     # the game opens its pause panel
	if event.is_action_pressed("ui_cancel"):
		return
	if InputMap.has_action("toggle_mute") and event.is_action_pressed("toggle_mute"):
		return
	var adv: bool = event.is_action_pressed("ui_accept") \
		or (event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER])
	if mode == "choice":
		var fo := get_viewport().gui_get_focus_owner()
		var choice_focused: bool = fo != null and _choice_row != null and _choice_row.is_ancestor_of(fo)
		if not choice_focused:
			if adv and not (event is InputEventKey and event.echo):
				get_viewport().set_input_as_handled()
				finished.emit("play")
				return
			for nav in ["ui_left", "ui_right", "ui_up", "ui_down"]:
				if event.is_action_pressed(nav):
					for c in _choice_row.get_children():
						if c is Button and c.visible:
							c.grab_focus()
					get_viewport().set_input_as_handled()
					return
		return
	if mode == "do" and _block_table_accept and adv and not (event is InputEventKey and event.echo):
		if game != null and is_instance_valid(game) and game.modal_layer.has_node("BarInfo"):
			game.modal_layer.get_node("BarInfo").queue_free()
			game.modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			Audio.play("panel_close")
		else:
			_nudge()
		get_viewport().set_input_as_handled()
		return
	if mode != "talk":
		return
	if adv and not (event is InputEventKey and event.echo):
		_try_advance()
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()          # nothing reaches the table while Sal is talking


func _try_advance() -> void:
	if Engine.get_process_frames() < _armed_at:
		return
	if _typing:
		_finish_typing()
		return
	Audio.play("page")
	_advance.emit()


func _nudge() -> void:
	if Settings.reduce_motion:
		return
	var x0 := guide.position.x
	var tw := create_tween()
	for dx in [10.0, -8.0, 5.0, 0.0]:
		tw.tween_property(guide, "position:x", x0 + dx * _u(), 0.05)


## Where the guide box goes: the felt band between the venues and the hand, unless the lit area is there; then the top
## or the bottom edge, whichever keeps clear of it.
var place := "auto"               # "auto" | "top" | "side" | "bottom": where this beat would rather have Sal
var _avoid_fn: Callable = Callable()   # a second area to keep clear (the panel the lit button belongs to)


## Where the guide box goes: never on the lit area, and as little as possible on the panel it belongs to.
## Candidates: the felt band between venues and hand, right under / over the lit area, the bottom and top edges, and a
## narrower box beside it. The one covering the least wins (the lit area counts a thousand times more).
func _place_guide() -> void:
	var vp := size
	var u := _u()
	var full_w := minf(660.0 * u, vp.x - 24.0)
	var avoid: Array = []
	if hole.has_area():
		avoid.append([hole.grow(14.0 * u), 1000.0])
	if _avoid_fn.is_valid():
		var ar = _avoid_fn.call()
		if ar is Rect2:
			avoid.append([ar.grow(6.0 * u), 1.0])
	var cands: Array = []      # [x, y, w]
	var gh := _guide_h(full_w)
	var cx := (vp.x - full_w) / 2.0
	var mid := [cx, vp.y * 0.47 - gh / 2.0, full_w]
	var bottom := [cx, vp.y - gh - 12.0, full_w]
	var top := [cx, 12.0, full_w]
	var sides: Array = []
	if hole.has_area():
		var h := hole.grow(18.0 * u)
		var ref := h
		if avoid.size() > 1:
			ref = h.merge(avoid[1][0])
		for side in ["right", "left"]:
			var free: float = (vp.x - ref.end.x - 24.0) if side == "right" else (ref.position.x - 24.0)
			var w := minf(full_w, free)
			if w >= 300.0 * u:
				var sh := _guide_h(w)
				var sx: float = (ref.end.x + 12.0) if side == "right" else (ref.position.x - w - 12.0)
				sides.append([sx, clampf(h.get_center().y - sh / 2.0, 12.0, vp.y - sh - 12.0), w])
		cands.append([cx, h.end.y + 4.0, full_w])
		cands.append([cx, h.position.y - gh - 4.0, full_w])
	match place:
		"top":
			cands = [top] + cands + [mid, bottom] + sides
		"bottom":
			cands = [bottom] + cands + [mid, top] + sides
		"side":
			cands = sides + [mid] + cands + [bottom, top]
		_:
			cands = [mid] + cands + [bottom, top] + sides
	var best = null
	var best_score := INF
	for c in cands:
		var w: float = c[2]
		var r := Rect2(Vector2(clampf(c[0], 12.0, vp.x - w - 12.0), clampf(c[1], 8.0, maxf(8.0, vp.y - _guide_h(w) - 8.0))), Vector2(w, _guide_h(w)))
		var score := 0.0
		for a in avoid:
			var inter: Rect2 = r.intersection(a[0])
			if inter.has_area():
				score += inter.get_area() * float(a[1])
		if score < best_score - 0.5:
			best_score = score
			best = r
	if best == null:
		best = Rect2(Vector2(cx, mid[1]), Vector2(full_w, gh))
	var key := "%s|%d|%s|%s" % [mode, _step_round, _text.text, _choice_row.visible]
	if key == _last_guide_key and best.position.distance_to(_last_guide_rect.position) < 0.5 and best.size.distance_to(_last_guide_rect.size) < 0.5:
		return
	_last_guide_key = key
	_last_guide_rect = best
	_set_guide_width(best.size.x)
	guide.size = Vector2(best.size.x, guide.get_combined_minimum_size().y)
	guide.position = best.position


func _set_guide_width(w: float) -> void:
	var narrow := w < 520.0 * _u()
	# a narrow box (beside a panel) drops the long labels so its minimum width really is `w`
	_skip_btn.text = "건너뛰기" if narrow else "튜토리얼 건너뛰기"
	_step.text = str(STEPS.get(_step_round, "")).get_slice(" ·", 0) if narrow else str(STEPS.get(_step_round, ""))
	_name.text = "Sal" if narrow else tr("정보원 Sal")
	if _track != null:
		# a narrow box has no room for the three lesson tags: they come back when the box is wide again
		_track.custom_minimum_size = Vector2.ZERO if narrow else Vector2(3.0 * 92.0 + 2.0 * 6.0, 24.0) * _u()
		_track.modulate.a = 0.0 if narrow else 1.0
		_step.visible = narrow or not _track.visible
	var tw := maxf(160.0, w - (92.0 + 16.0 + 46.0) * _u())
	if not is_equal_approx(_text.custom_minimum_size.x, tw):
		_text.custom_minimum_size = Vector2(tw, 0)
		_hint.custom_minimum_size = Vector2(maxf(60.0, tw - 160.0 * _u()), 0)
	guide.custom_minimum_size = Vector2(w, 0)


## height of the box at a width (lines of Sal's text at that width + the fixed rows)
func _guide_h(w: float) -> float:
	var tw := maxf(160.0, w - (92.0 + 16.0 + 46.0) * _u())
	var f: Font = _text.get_theme_font("font")
	var fs: int = _text.get_theme_font_size("font_size")
	var lines := 1
	if f != null:
		var tsz: Vector2 = f.get_multiline_string_size(_text.text, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
		lines = maxi(1, int(round(tsz.y / maxf(1.0, f.get_height(fs)))))
	var text_h: float = lines * (f.get_height(fs) if f != null else 26.0)
	var foot := 34.0 * _u() if _foot.visible else 0.0
	var choice := 56.0 * _u() if _choice_row.visible else 0.0
	return maxf(92.0 * _u(), 22.0 * _u() + text_h + foot + choice) + 30.0 * _u()


## ------------------------------------------------------------------ beats

func _show(text: String, step_round: int) -> void:
	var first := not guide.visible
	guide.visible = true
	_step_round = step_round
	_step.text = STEPS.get(step_round, "")
	_text.text = KoreanWrap.wrap_text(T.t(text))
	_choice_row.visible = false
	_foot.visible = true
	if Settings.reduce_motion:
		_text.visible_ratio = 1.0
		_typing = false
	else:
		_text.visible_ratio = 0.0
		_typing = true
		if _type_tw != null and _type_tw.is_valid():
			_type_tw.kill()
		_type_tw = create_tween()
		_type_tw.tween_property(_text, "visible_ratio", 1.0, maxf(0.25, text.length() / 48.0))
		_type_tw.tween_callback(func(): _typing = false)
		if first:
			guide.modulate.a = 0.0
			create_tween().tween_property(guide, "modulate:a", 1.0, 0.18)
	_armed_at = Engine.get_process_frames() + 8
	_place_guide()


func _finish_typing() -> void:
	if _type_tw != null and _type_tw.is_valid():
		_type_tw.kill()
	_text.visible_ratio = 1.0
	_typing = false


func _continue_hint() -> String:
	var mode_name := ""
	var imm: Node = get_node_or_null("/root/InputModeManager")
	if imm != null:
		mode_name = imm.mode_name()
	if mode_name == "GAMEPAD":
		return "▶  " + T.t("%s 계속") % InputPrompt.glyph_for("accept", get_tree())
	if mode_name == "TOUCH":
		return "▶  화면을 눌러 계속"
	return "▶  클릭 · Enter · Space로 계속"


## Sal says something; `target` = a Callable returning the Rect2 to light (or null for the whole table dimmed).
func talk(text: String, target: Callable = Callable(), step_round: int = -1, where: String = "auto", avoid: Callable = Callable()) -> void:
	place = where
	_avoid_fn = avoid
	_beat_id += 1
	_busy = true
	mode = "talk"
	_target_fn = target
	_hint_fn = Callable()
	_until_fn = Callable()
	var r0 = target.call() if target.is_valid() else null
	_hole_to = r0 if r0 is Rect2 else Rect2()
	hole = _hole_to
	_show(text, step_round if step_round >= 0 else _round())
	_hint.text = _continue_hint()
	_hint.add_theme_color_override("font_color", T.TEXT_DIM)
	await _advance
	_busy = false


## The player must do something: only `target` takes input until `until` is true.
func do(text: String, target: Callable, until: Callable, hint: Callable, step_round: int = -1, where: String = "auto", avoid: Callable = Callable()) -> int:
	place = where
	_avoid_fn = avoid
	_beat_id += 1
	var my := _beat_id
	_busy = true
	mode = "do"
	_target_fn = target
	_until_fn = until
	_hint_fn = hint
	var r = target.call()
	_hole_to = r if r is Rect2 else Rect2()
	hole = _hole_to
	_show(text, step_round if step_round >= 0 else _round())
	_hint.add_theme_color_override("font_color", T.GOLD)
	_hint.text = str(hint.call()) if hint.is_valid() else ""
	while is_inside_tree() and not until.call():
		await get_tree().process_frame
	if my == _beat_id:
		_busy = false
	return my


## clear only if no newer beat has started since `id`
func clear_beat(id: int) -> void:
	if id == _beat_id:
		clear()


func clear() -> void:
	mode = ""
	hole = Rect2()
	_block_table_accept = false
	_last_guide_key = ""
	_target_fn = Callable()
	_hint_fn = Callable()
	guide.visible = false
	queue_redraw()


## ------------------------------------------------------------------ geometry helpers (rects in this control's space)

func _r(c) -> Variant:
	if c == null or not is_instance_valid(c) or not (c is Control) or not c.is_visible_in_tree():
		return null
	var gr: Rect2 = c.get_global_rect()
	return Rect2(gr.position - global_position, gr.size)


func _union(list: Array) -> Variant:
	var out = null
	for c in list:
		var r = _r(c)
		if r == null:
			continue
		out = r if out == null else out.merge(r)
	return out


func _bar(id: String) -> Variant:
	return _r(game.bar_views.get(id))


func _all_bars() -> Variant:
	return _union(game.bar_views.values())


func _hand_view(cid: String) -> Control:
	for v in game.hand_views:
		if is_instance_valid(v) and str(v.card.get("id", "")) == cid:
			return v
	return null


func _nego_btn(needle: String) -> Button:
	if game.nego == null or not game.nego.visible:
		return null
	for b in game.nego._action_box.find_children("*", "Button", true, false):
		var up: String = str(b.text).to_upper()
		var match_roll: bool = needle == "ROLL" and ("ROLL" in up or "주사위" in b.text)
		var match_offer: bool = needle == "MAKE OFFER" and ("MAKE OFFER" in up or "제안 전달" in b.text or "SEND OFFER" in up)
		var match_verdict: bool = needle == "결과 확인" and ("결과 확인" in b.text or "CHECK RESULT" in up)
		if (needle in b.text or match_roll or match_offer or match_verdict) and b.is_visible_in_tree() and not b.disabled:
			return b
	return null


func _modal_btn(needle: String) -> Button:
	for b in game.modal_layer.find_children("*", "Button", true, false):
		var up: String = str(b.text).to_upper()
		var match_next: bool = needle == "NEXT ROUND" and ("NEXT ROUND" in up or "다음 라운드" in b.text)
		var match_final: bool = needle == "FINAL RESULT" and ("FINAL RESULT" in up or "최종 결과" in b.text)
		if (needle in b.text or match_next or match_final) and b.is_visible_in_tree():
			return b
	return null


func _p(action: String) -> String:
	return IMM.prompt_for(get_tree(), action)


func _pad() -> bool:
	var imm: Node = get_node_or_null("/root/InputModeManager")
	return imm != null and imm.mode_name() == "GAMEPAD"


## ------------------------------------------------------------------ the script

## the game waits for this after every event it shows
func after_event(ev: Dictionary) -> void:
	var r := int(ev.get("round", 0))
	var t := str(ev["type"])
	var nego_r := func(): return _r(game.nego)
	if t == "ROUND_STARTED" and r == 1 and not done.has("intro"):
		done["intro"] = true
		await _entrance()
		_track.visible = true
		await talk("어이, 신입. 난 Sal. 이 거리 술집 여섯 곳 사정은 내가 다 알지.", Callable(), 0)
		await talk("규칙은 하나. 판이 끝날 때 돈을 제일 많이 쥔 놈이 이긴다.", Callable(), 0)
		await talk("세 판만 같이 돌자. 내 이름 옆 세 칸이 오늘 배울 거야. 해 보면 금방 감 와.", Callable(), 0)
		clear()
	elif t == "MONEY_PLACED" and bool(ev.get("extra", false)) and r == 1 and not done.has("money"):
		done["money"] = true
		var x := str(ev["barId"])
		await talk("라운드마다 술집마다 머니카드가 한 장씩 깔려. 아래 숫자가 거기 쌓인 돈이야.", _all_bars)
		await talk(T.t("딜러는 한 장을 더 원하는 곳에 얹어. 금색 표시가 그 돈이지. 이번엔 %s.") % T.bar_name(x), func(): return _bar(x))
		clear()
	elif t == "MONEY_AWARDED" and str(ev["playerId"]) == Plan.ME and r == 1 and not done.has("r1won"):
		done["r1won"] = true
		Audio.play("tutorial_bell")
		var x1 := str(ev["barId"])
		await talk(T.t("봤지? %s엔 너 혼자였어. 그래서 %s 통째로 네 몫이야.") % [T.bar_name(x1), T.money(int(ev["amount"]))], func(): return _r(game.chips.get(Plan.ME)))
		if game.get("combo_meter") != null and is_instance_valid(game.combo_meter):
			await talk("돈을 받을 때마다 여기 콤보가 한 칸씩 쌓여. 라운드를 넘어 이어지고, 돈을 못 번 라운드면 끊기지.", func(): return _r(game.combo_meter) if game.combo_meter.visible else _r(game.chips.get(Plan.ME)))
		clear()
	elif t == "NEGOTIATION_STARTED" and r == 2 and not done.has("nego"):
		done["nego"] = true
		await talk("한 술집에 도박꾼이 둘 이상이면 협상이야. 눈이 높은 네가 먼저 제안해.", nego_r, -1, "side")
		await talk("상대가 받으면 그대로 나누고, 거절하면 결투. 결투는 이긴 쪽이 전부 가져가.", nego_r, -1, "side")
		clear()
	elif t == "DUEL_CALLED" and r == 2 and not done.has("duelcall"):
		done["duelcall"] = true
		Audio.play("gavel")
		await talk("Vito가 거절했어. 결투야. 카드 눈 + 주사위, 높은 쪽이 판돈을 다 먹어.", nego_r, -1, "side")
		clear()
	elif t == "MONEY_AWARDED" and str(ev["playerId"]) == Plan.ME and r == 3 and not done.has("raid"):
		done["raid"] = true
		Audio.play("police_whistle")
		Audio.play("tutorial_bell")
		var z := str(ev["barId"])
		await talk(T.t("단속 성공. Mack은 쫓겨났고, %s 돈은 경찰을 낸 네가 다 가져갔어.") % T.bar_name(z), func(): return _bar(z))
		await talk("경찰은 남이 키운 판을 뺏는 칼이야. 도박꾼 없는 곳에 내면 헛걸음이고.", func(): return _bar(z))
		clear()


## the game waits for this before it sets up a prompt for the player
func before_prompt(pending: Dictionary) -> void:
	var r := int(game.state.get("round", 0))
	var t := str(pending["type"])
	if t == "SELECT_CARD" and r == 1 and not done.has("hand"):
		done["hand"] = true
		await talk("네 손패야. 카드에 적힌 술집에만 낼 수 있어. 다들 동시에 한 장씩 엎어서 낸다.", func(): return _union(game.hand_views))
		clear()
	elif t == "SELECT_CARD" and r == 2 and not done.has("r2"):
		done["r2"] = true
		var tgt := Plan.human_target(game.state)
		var yb := str(tgt.get("barId", ""))
		await talk(T.t("이번엔 %s. 그런데 Vito도 거길 노린다는 소문이야.") % T.bar_name(yb), func(): return _bar(yb))
		clear()
	elif t == "PLACE_EXTRA_MONEY" and r == 3 and not done.has("dealer"):
		done["dealer"] = true
		await talk("이번엔 네가 딜러야. 추가 머니카드 한 장을 원하는 술집에 얹을 수 있어.", Callable())
		clear()
	elif t == "SELECT_CARD" and r == 3 and not done.has("r3"):
		done["r3"] = true
		var tg3 := Plan.human_target(game.state)
		var zb := str(tg3.get("barId", ""))
		await talk(T.t("%s를 봐. Mack이 도박꾼을 깔았어. 이번엔 파란 카드, 경찰을 써 보자.") % T.bar_name(zb), func(): return _bar(zb))
		clear()


## the prompt is on screen (cards are live, the bars are clickable...): light what the player must do
func prompt_ready(pending: Dictionary) -> void:
	var t := str(pending["type"])
	prompt_open[t] = true
	var r := int(game.state.get("round", 0))
	if t == "SELECT_CARD":
		var tgt := Plan.human_target(game.state)
		var cid := str(tgt.get("id", ""))
		_lock_others(cid)
		if r == 1:
			_r1_select(cid, str(tgt.get("barId", "")))
		elif r == 2:
			_play_card_beat(cid, T.t("네 카드 눈은 %d. 눈이 높은 쪽이 먼저 나눌 몫을 제안해. 이 카드를 내.") % int(tgt.get("dieSymbol", 0)))
		elif r == 3:
			_play_card_beat(cid, "경찰 카드를 내면 그 술집 도박꾼은 쫓겨나. 돈은 경찰끼리 나눠, 혼자면 전부.")
	elif t == "PLACE_EXTRA_MONEY":
		_extra_beat()
	elif t == "MAKE_PROPOSAL":
		_offer_beat()


func prompt_done(pending: Dictionary) -> void:
	prompt_open.erase(str(pending["type"]))
	_block_table_accept = false
	for v in game.hand_views:
		if is_instance_valid(v):
			v.locked = false
			v.lock_text = "LOCKED"


func _lock_others(cid: String) -> void:
	for v in game.hand_views:
		if is_instance_valid(v):
			var other := str(v.card.get("id", "")) != cid
			v.lock_text = ""
			v.locked = other
	# focus lands on the one card that can be played
	game._clear_focus()
	game._move_focus(1)


func _r1_select(cid: String, x: String) -> void:
	_block_table_accept = true
	await do(T.t("%s를 눌러 봐. 이 술집 카드가 얼마나 남았는지 보여 주지.") % T.bar_name(x), func(): return _bar(x),
		func(): return game.modal_layer.has_node("BarInfo") or not prompt_open.has("SELECT_CARD"),
		func(): return ("▶  " + InputPrompt.glyph_for("venue_info", get_tree())) if _pad() else "▶  술집을 누르세요")
	await do("나온 카드, 네 손, 아직 안 나온 카드. 남은 눈이 낮을수록 네 카드가 유리해.",
		func(): return _r(game.modal_layer.get_node_or_null("BarInfo")),
		func(): return not game.modal_layer.has_node("BarInfo") or not prompt_open.has("SELECT_CARD"),
		func(): return "▶  " + T.t("%s 닫기") % InputPrompt.glyph_for("cancel", get_tree()) if _pad() else "▶  %s" % T.t("닫기"), -1, "side")
	_block_table_accept = false
	if not prompt_open.has("SELECT_CARD"):
		return
	await _play_card_beat(cid, T.t("이 도박꾼 카드를 %s에 내. 혼자 들어가면 그 돈은 전부 네 거야.") % T.bar_name(x))


func _play_card_beat(cid: String, text: String) -> void:
	var card_rect := func():
		var v := _hand_view(cid)
		if game.selected_view != null and game.selected_view == v:
			return _union([v, game.confirm_btn])
		return _r(v)
	var hint := func():
		var v := _hand_view(cid)
		if game.selected_view != null and game.selected_view == v:
			return "▶  " + (T.t("%s 내기") % InputPrompt.glyph_for("accept", get_tree()) if _pad() else T.t("PLAY 버튼으로 내기"))
		return "▶  " + (T.t("%s 카드 고르기") % InputPrompt.glyph_for("accept", get_tree()) if _pad() else T.t("빛나는 카드를 고르세요"))
	var k := await do(text, card_rect, func(): return not prompt_open.has("SELECT_CARD"), hint)
	clear_beat(k)


func _extra_beat() -> void:
	var k := await do("노릴 곳에 얹으면 네 몫이 커지지. 아무 데나 골라 봐. 금액이 미리 보여.", _all_bars,
		func(): return not prompt_open.has("PLACE_EXTRA_MONEY"),
		func(): return "▶  " + (T.t("십자키로 고르고 %s") % InputPrompt.glyph_for("accept", get_tree()) if _pad() else T.t("술집을 고르세요")))
	clear_beat(k)


func _offer_beat() -> void:
	var k := await do("몫을 정해서 제안해. 너무 짜면 거절당하고, 너무 후하면 손해지.", func(): return _r(game.nego),
		func(): return not prompt_open.has("MAKE_PROPOSAL"),
		func(): return "▶  " + (T.t("십자키로 고르고 %s") % InputPrompt.glyph_for("accept", get_tree()) if _pad() else T.t("MAKE OFFER를 누르세요")), -1, "side")
	clear_beat(k)


## the round the board is showing (the engine is already ahead while the board replays)
func _round() -> int:
	return int(game.disp.get("round", 0))


## buttons inside a running replay (no engine prompt): the dice, the duel verdict, the round board
func _watch() -> void:
	var r := _round()
	var nego_r := func(): return _r(game.nego)
	var roll := _nego_btn("ROLL")
	if roll != null and not done.has("roll%d" % r):
		done["roll%d" % r] = true
		Audio.play("dice_cup")
		_run_btn_beat(roll, "굴려! 주사위 1~6이 카드 눈에 더해져.", "ROLL", "top", nego_r)
		return
	var verdict := _nego_btn("결과 확인")
	if verdict != null and not done.has("verdict%d" % r):
		done["verdict%d" % r] = true
		Audio.play("tutorial_bell")
		_run_btn_beat(verdict, "네가 이겼어. 그래도 결투는 도박이야. 상대가 거절 못 할 제안을 하는 게 진짜 실력이지.", "결과 확인", "top", nego_r)
		return
	var nxt := _modal_btn("NEXT ROUND")
	if nxt == null:
		nxt = _modal_btn("FINAL RESULT")
	if nxt != null and not done.has("board%d" % r):
		done["board%d" % r] = true
		if r >= 1 and r <= Plan.ROUNDS:
			preload("res://ui/learning.gd").finish_lesson(r)      # v42: remembered at once; leaving now resumes at the next round
			_track.stamp(r - 1)          # the lesson of this round is done: badge stamps "수료" with a bell
		var lines := {1: "라운드가 끝나면 장부가 정리돼. 누가 어디서 얼마 벌었는지 여기서 봐.", 2: "결투로 판돈을 통째로 챙겼군. 다음 라운드.", 3: "마지막 장부야. 넘기면 마무리하자."}
		_run_btn_beat(nxt, str(lines.get(r, "다음 라운드로.")), "NEXT ROUND")


func _run_btn_beat(btn: Button, text: String, label: String, where: String = "auto", avoid: Callable = Callable()) -> void:
	var bid := btn.get_instance_id()          # never capture the node itself: it is freed when pressed
	var alive := func() -> Button:
		var o = instance_from_id(bid)
		return o if o != null and is_instance_valid(o) and o.is_inside_tree() and not o.is_queued_for_deletion() and o.is_visible_in_tree() and not o.disabled else null
	if not avoid.is_valid():
		# keep clear of the panel the button sits in (the round board), not of a full-screen dim behind it
		var pid := 0
		var n: Node = btn.get_parent()
		while n != null and n != game:
			if n is PanelContainer:
				pid = n.get_instance_id()
				break
			n = n.get_parent()
		if pid != 0:
			avoid = func():
				var o = instance_from_id(pid)
				return _r(o) if o != null and is_instance_valid(o) else null
	var k := await do(text, func(): return _r(alive.call()), func(): return alive.call() == null,
		func(): return "▶  %s" % (InputPrompt.glyph_for("accept", get_tree()) if _pad() else T.t(label)), -1, where, avoid)
	clear_beat(k)


## ------------------------------------------------------------------ end / skip

func should_halt(ev: Dictionary) -> bool:
	return _halted or (str(ev["type"]) == "ROUND_STARTED" and int(ev.get("round", 0)) > Plan.ROUNDS)


func finale() -> void:
	_halted = true
	var first := not Settings.tutorial_done
	Settings.tutorial_done = true
	Settings.save_settings()
	for i in range(Plan.ROUNDS):
		_track.stamp(i, true)
	Audio.play("tutorial_bell")
	await talk("이게 전부야. 혼자 먹고, 나누고, 싸우고, 단속하고.", Callable(), 4)
	# the reward: a graduation certificate, an achievement and a little XP (once per profile)
	var granted := Rec.grant_graduation() if first or not Rec.load_records().get("achievements", {}).has("graduate") else false
	await _certificate(granted)
	await talk("진짜 판은 머니카드가 바닥날 때까지 계속돼. 다음 목표는 첫 우승이야. 행운을 빌지, 신입.", Callable(), 4)
	_offer_choice()


func _offer_choice() -> void:
	mode = "choice"
	_busy = true
	_block_table_accept = false
	_target_fn = Callable()
	_avoid_fn = Callable()
	_hole_to = Rect2()
	hole = Rect2()
	_foot.visible = false
	for c in _choice_row.get_children():
		c.queue_free()
	var play := W.button("진짜 게임 시작 · 첫 우승 노리기", "primary", int(19 * _u()), Vector2(240, 50) * _u())
	var menu := W.button("메뉴로", "secondary", int(17 * _u()), Vector2(130, 50) * _u())
	_choice_row.add_child(menu)
	_choice_row.add_child(play)
	_choice_row.visible = true
	menu.focus_neighbor_right = menu.get_path_to(play)
	play.focus_neighbor_left = play.get_path_to(menu)
	play.pressed.connect(func(): finished.emit("play"))
	menu.pressed.connect(func(): finished.emit("menu"))
	_last_guide_key = ""
	_place_guide()
	play.grab_focus.call_deferred()


func _on_skip() -> void:
	if _halted:
		return
	_halted = true
	Settings.tutorial_done = true
	Settings.save_settings()
	finished.emit("play")


## ------------------------------------------------------------------ v10: entrance, lessons, certificate

## The door of the card room: a title card fades up over the darkened table (about 2.4 s; a tap / A / Enter skips it).
func _entrance() -> void:
	_scene = EntranceCard.new()
	_scene.u = _u()
	_scene.kind = "entrance"
	_scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_scene)
	Audio.play("tutorial_bell")
	await _scene.play(2.4 if not Settings.reduce_motion else 1.4)
	_scene.queue_free()
	_scene = null


## The diploma: three stamped lessons, the achievement and the XP it gave.
func _certificate(granted: bool) -> void:
	_scene = EntranceCard.new()
	_scene.u = _u()
	_scene.kind = "certificate"
	_scene.granted = granted
	_scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_scene)
	Audio.play("achieve")
	await _scene.play(3.2 if not Settings.reduce_motion else 2.0)
	_scene.queue_free()
	_scene = null


## the three lessons of the tutorial as badges; each stamps "수료" (done) when its round's ledger opens
class LessonTrack extends Control:
	const T = preload("res://ui/tokens.gd")
	const Audio = preload("res://ui/audio.gd")
	const Settings = preload("res://ui/settings.gd")
	const LESSONS := ["혼자 먹기", "협상과 결투", "경찰 단속"]
	var u := 1.0
	var done := [false, false, false]
	var pop := [0.0, 0.0, 0.0]

	func stamp(i: int, quiet := false) -> void:
		if i < 0 or i >= done.size() or done[i]:
			return
		done[i] = true
		if not quiet:
			Audio.play_pitched("stamp", 1.1, 0.0)
			Audio.play("tutorial_bell")
		pop[i] = 1.0
		if not Settings.reduce_motion:
			var tw := create_tween()
			tw.tween_method(func(v): pop[i] = v; queue_redraw(), 1.0, 0.0, 0.45)
		else:
			pop[i] = 0.0
		queue_redraw()

	func _draw() -> void:
		var bw := 92.0 * u
		var gap := 6.0 * u
		var f := T.font("ui", 800)
		for i in range(3):
			var r := Rect2(float(i) * (bw + gap), 0, bw, size.y)
			var on: bool = done[i]
			draw_rect(r, T.WALNUT if not on else T.WALNUT_HI)
			draw_rect(r, T.GOLD if on else Color(T.BRASS, 0.5), false, 2.0 if on else 1.0)
			var txt := "%d  %s" % [i + 1, T.t(LESSONS[i])]
			var px := int(round(12.0 * u))
			draw_string(f, Vector2(r.position.x, r.position.y + r.size.y * 0.5 + px * 0.36), txt, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px, T.TEXT if on else T.WARM_GRAY)
			if on:
				var k: float = 1.0 + 0.8 * float(pop[i])
				draw_set_transform(r.end - Vector2(14, 6) * u, deg_to_rad(-12.0), Vector2(k, k))
				var sp := int(round(9.0 * u))
				var st := T.t("수료")
				var sw := f.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, sp).x + 8.0 * u
				var sr := Rect2(-sw * 0.5, -sp * 0.75, sw, sp * 1.5)
				draw_rect(sr, Color(0.75, 0.15, 0.12, 0.9))
				draw_string(f, Vector2(sr.position.x, sr.position.y + sr.size.y * 0.5 + sp * 0.36), st, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, sp, Color.WHITE)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A full-screen card: "entrance" = the title card at the door; "certificate" = the graduation diploma.
class EntranceCard extends Control:
	const T = preload("res://ui/tokens.gd")
	const Settings = preload("res://ui/settings.gd")
	signal _done
	var u := 1.0
	var kind := "entrance"
	var granted := false
	var k := 0.0
	var _skip := false

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func play(secs: float) -> void:
		var tw := create_tween()
		tw.tween_method(func(v): k = v; queue_redraw(), 0.0, 1.0, minf(0.6, secs * 0.3))
		tw.tween_interval(secs)
		tw.tween_callback(func(): _done.emit())
		await _done

	func _gui_input(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed) or (e is InputEventScreenTouch and e.pressed):
			accept_event()
			_finish()

	func _input(e: InputEvent) -> void:
		if e.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
			_finish()

	func _finish() -> void:
		if _skip or k < 0.5:
			return
		_skip = true
		_done.emit()

	func _serif(text: String, w: int) -> Font:
		for ch in text:
			var c := ch.unicode_at(0)
			if c >= 0xAC00 and c <= 0xD7A3:
				return T.font("serif", w)
		return T.font("poster", w)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(0, 0, w, h), Color(0.02, 0.015, 0.01, 0.88 * k))
		var cy := h * 0.5
		var al := k
		if kind == "entrance":
			var small := T.t("시카고, 1927 · 지하 카드룸")
			var big := T.t("지하에 오신 걸 환영합니다")
			var sub := T.t("입문 3라운드  ·  혼자 먹기 → 협상과 결투 → 경찰 단속")
			draw_string(_serif(small, 600), Vector2(0, cy - 70.0 * u), small, HORIZONTAL_ALIGNMENT_CENTER, w, int(18 * u), Color(T.GOLD, al))
			var half := minf(w * 0.32, 260.0 * u)
			draw_line(Vector2(w * 0.5 - half, cy - 54.0 * u), Vector2(w * 0.5 + half, cy - 54.0 * u), Color(T.GOLD, 0.7 * al), 1.0, true)
			draw_string(_serif(big, 800), Vector2(0, cy + 6.0 * u), big, HORIZONTAL_ALIGNMENT_CENTER, w, int(46 * u), Color(0.94, 0.89, 0.8, al))
			draw_line(Vector2(w * 0.5 - half, cy + 26.0 * u), Vector2(w * 0.5 + half, cy + 26.0 * u), Color(T.GOLD, 0.7 * al), 1.0, true)
			draw_string(T.font("ui", 700), Vector2(0, cy + 62.0 * u), sub, HORIZONTAL_ALIGNMENT_CENTER, w, int(17 * u), Color(0.82, 0.75, 0.6, al))
		else:
			var cw := minf(w * 0.7, 560.0 * u)
			var ch := minf(h * 0.62, 330.0 * u)
			var r := Rect2(w * 0.5 - cw * 0.5, cy - ch * 0.5 - 30.0 * u, cw, ch)
			var sc := 0.9 + 0.1 * ease(k, 0.4)
			draw_set_transform(r.get_center(), deg_to_rad(-1.5), Vector2(sc, sc))
			var rr := Rect2(-r.size * 0.5, r.size)
			draw_rect(rr, Color(0.93, 0.88, 0.76, al))
			draw_rect(rr.grow(-8.0 * u), Color(0.55, 0.42, 0.2, al), false, 2.0)
			draw_rect(rr.grow(-14.0 * u), Color(0.55, 0.42, 0.2, 0.6 * al), false, 1.0)
			var ink := Color(0.18, 0.12, 0.07, al)
			var t1 := T.t("수료증")
			draw_string(_serif(t1, 800), Vector2(rr.position.x, rr.position.y + 64.0 * u), t1, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, int(34 * u), ink)
			var t2 := T.t("위 신입은 Sal과 함께 지하 카드룸 입문 3라운드를 마쳤음을 증명함")
			draw_string(T.font("ui", 600), Vector2(rr.position.x + 24.0 * u, rr.position.y + 100.0 * u), t2, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x - 48.0 * u, int(15 * u), ink)
			var lessons := [T.t("혼자 먹기"), T.t("협상과 결투"), T.t("경찰 단속")]
			for i in range(3):
				var ly := rr.position.y + 140.0 * u + float(i) * 30.0 * u
				draw_string(T.font("ui", 800), Vector2(rr.position.x + rr.size.x * 0.28, ly), "✓  " + lessons[i], HORIZONTAL_ALIGNMENT_LEFT, -1, int(18 * u), Color(0.2, 0.45, 0.22, al))
			var rew := (T.t("업적 해금: 지하 입문  ·  +50 XP")) if granted else T.t("복습 완료")
			draw_string(T.font("ui", 800), Vector2(rr.position.x, rr.end.y - 28.0 * u), rew, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x, int(16 * u), Color(0.55, 0.32, 0.05, al))
			# the stamp
			var sk := clampf((k - 0.5) * 2.0, 0.0, 1.0)
			if sk > 0.0:
				draw_set_transform(r.get_center() + Vector2(cw * 0.3, ch * 0.12), deg_to_rad(-14.0), Vector2.ONE * (1.0 + 0.6 * (1.0 - sk)))
				var st := T.t("수료")
				var sp := int(26 * u)
				var sf := _serif(st, 800)
				var sw := sf.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, sp).x + 26.0 * u
				var sr := Rect2(-sw * 0.5, -sp * 0.8, sw, sp * 1.6)
				draw_rect(sr, Color(0.72, 0.12, 0.1, 0.85 * sk), false, 4.0)
				draw_string(sf, Vector2(sr.position.x, sr.position.y + sr.size.y * 0.5 + sp * 0.36), st, HORIZONTAL_ALIGNMENT_CENTER, sr.size.x, sp, Color(0.72, 0.12, 0.1, 0.9 * sk))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

extends Control
## Hot-streak combo meter (v5): every good result that lands in MY pocket chains into one combo that survives rounds,
## duels, negotiations and the black market; it only ends when the streak really breaks:
##   a round with no income for me, my gambler thrown out by a raid, or a duel I lose.
## Chain: venue payouts, deals ("거래 성사"), duel wins ("결투 승리"), raid rewards ("단속 성공"), my relic procs.
## The roguelike feel comes from presentation only, so the economy stays exactly as the engine computes it:
##   COMBO x3 · 뜨겁다!     (tier word and colour climb: gold -> orange -> red -> violet)
##   +$62,000 this round     (counts up; at round end it is set to the engine's own figure for the round, so it is
##                           always the same number the round result board shows)
##   [Dirty Cop +$5,000]     (what just added to it)
##   five heat pips          (fill with the combo)
## Each step punches harder and rings a higher note; reaching a new tier adds a shockwave and a sting.
## Cross-round: rounds in a row with income build a "hot streak" flame next to the title.
## No idle cost: it only animates while something changes. Reduced motion: values update with no punch or sparks.

const T = preload("res://ui/tokens.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")

const TIERS := [
	# v34: the heat climbs through the room's own metals — brass gold, amber, copper, crimson — and tops out at
	# white-hot champagne (the neon violet is gone)
	{"at": 1, "ko": "", "col": T.GOLD},
	{"at": 2, "ko": "좋아!", "col": Color("f2b64a")},
	{"at": 3, "ko": "뜨겁다!", "col": Color("e88a3a")},
	{"at": 4, "ko": "불붙었다!", "col": Color("e0503f")},
	{"at": 6, "ko": "잭팟 러시!", "col": Color("fff0cc")},
]

## v44: in a Syndicate Run the meter shows 기세 (engine/relic_manager.gd momentum) instead of the combo: `combo` then IS the level
## (0..5, set only by the engine's MOMENTUM events), the pips are its five steps and the word beside it is what cashing in pays.
## The round's take under it works as before. Classic games and older saves keep the combo.
var momentum := false
var pay := 0
var stack: Control = null           # v45: the momentum as chips standing on the plate (ui/fx/chip_stack.gd); landscape only
var _step := 0                      # chips landed this round (the rising note only)

var u := 1.0
var combo := 0
var best := 0
var total := 0                      # THIS round's take for me (reset each round, reconciled with the engine at round end)
var shown_total := 0.0
var last_label := ""
var streak := 0                     # rounds in a row with income (shown from 2)
var _round_had_income := false
var _punch := 1.0
var _ring := 0.0
var _sparks: Array = []             # [pos, vel, life, col]
var _alpha := 0.0
var _hide_at := 0.0
var _tw: Tween
var broken := 0.0                   # 1 -> 0 while the "streak broken" beat plays
var _broken_from := 0
var _broken_reason := ""
var milestone := ""                 # "3라운드 연속 수익!" for one round after the milestone
var game_best := 0                  # best combo this game (kept for the result screen and the records)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	visible = false
	set_process(false)


func tier_index(c: int = -1) -> int:
	var n := combo if c < 0 else c
	if momentum:
		return clampi(n - 1, 0, TIERS.size() - 1)
	var idx := 0
	for i in range(TIERS.size()):
		if n >= int(TIERS[i]["at"]):
			idx = i
	return idx


func tier_color() -> Color:
	return TIERS[tier_index()]["col"]


func tier_word() -> String:
	if momentum:
		return T.money(pay) if pay > 0 else T.t("%d부터 챙김") % 2
	var w: String = TIERS[tier_index()]["ko"]
	return T.t(w) if w != "" else ""


func title() -> String:
	return T.t("기세 %d") % combo if momentum else "COMBO ×%d" % combo


## v44: the engine moved my momentum. why: NEW / HOT_HAND (+1), SAME / TRUCK (held), FAIL (-2), "" = just show the state.
func set_momentum(level: int, new_pay: int, note := "", why := "", quiet := true) -> void:
	var was := combo
	combo = clampi(level, 0, 5)
	best = maxi(best, combo)
	game_best = maxi(game_best, combo)
	pay = new_pay
	if note != "":
		last_label = note
	_place_stack()
	if stack != null:
		stack.set_level(combo, not quiet)
	if combo <= 0 and total <= 0 and was <= 0:
		visible = false
		return
	visible = true
	_hide_at = 0.0
	broken = 0.0
	if _tw != null and _tw.is_valid():
		_tw.kill()
	modulate.a = 1.0
	shown_total = float(total)
	if not quiet:
		if combo > was:
			if stack == null or not stack.visible:                        # the falling chip has its own sound when it lands
				Audio.play_combo("chip_clink", combo * 2)
		elif combo < was:
			Audio.play_pitched("denied", 0.85, 0.0)
		if combo != was and not Settings.reduce_motion:
			_punch = 1.06                     # the chip is the event; the plate only gives a little under it
	set_process(true)
	queue_redraw()


## The stack stands on the plate's right shoulder, over the empty rail. A short slot (portrait) has no room: the pips say it.
func _place_stack() -> void:
	if not momentum or size.y < 70.0 * u:
		if stack != null:
			stack.visible = false
		return
	if stack == null:
		stack = preload("res://ui/fx/chip_stack.gd").new()
		stack.name = "MomentumStack"
		add_child(stack)
	stack.visible = true
	stack.u = u
	stack.size = Vector2(66.0, 92.0) * u
	var top := 0.0 if (total > 0 or shown_total >= 1.0) else size.y - 46.0 * u          # the quiet plate is half as high
	stack.position = Vector2(size.x - 74.0 * u, top - stack.size.y + 3.0 * u)


## One more hit for me this round. amount may be 0 (a relic that bends a rule instead of paying).
## Book money into this round's take at once (no show): the money is mine the moment the engine says so, even while
## the chips are still flying to the meter. add(..., credit = false) then plays the step when they land.
func credit(amount: int) -> void:
	total += maxi(0, amount)
	if amount > 0:
		_round_had_income = true


func add(amount: int, label: String, quiet := false, do_credit := true) -> void:
	var prev_tier := tier_index()
	_step += 1
	if not momentum:
		combo += 1
		best = maxi(best, combo)
		game_best = maxi(game_best, combo)
	if do_credit:
		credit(amount)
	last_label = label
	visible = true
	_hide_at = 0.0
	broken = 0.0
	var motion := not Settings.reduce_motion and not quiet
	if not quiet:
		var note := _step if momentum else combo
		Audio.play_combo("chip_clink", note - 1)
		if note >= 2:
			Audio.play_combo("relic_chime", mini(note + 2, 12))
	var tier_up := tier_index() > prev_tier and combo >= 2
	if tier_up and not quiet:
		Audio.play_pitched("cash_big" if tier_index() >= 3 else "achieve", 1.0 + 0.05 * float(tier_index()), 0.5)
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = create_tween().set_parallel(true)
	_tw.tween_property(self, "modulate:a", 1.0, 0.12)
	var dur := Settings.dur(0.55) if motion else 0.0
	if dur > 0.0:
		_tw.tween_property(self, "shown_total", float(total), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		shown_total = float(total)
	if motion:
		_punch = 1.0 + minf(0.35, 0.08 * float(combo))
		if tier_up:
			_ring = 1.0
		_burst(6 + mini(combo * 2, 14))
	set_process(true)
	queue_redraw()


## The step that just landed turned out to be a relic's bonus: show it under the relic's name (no new step).
func relabel(label: String) -> void:
	last_label = label
	queue_redraw()


## Round over. `gained` is the engine's own figure for my round (the round board shows the same number): the meter
## lands on it exactly. Income keeps the streak alive (and counts a round; 3 / 5 / 7 rounds ring a milestone),
## a dry round breaks it.
func end_round(gained: int = -1) -> void:
	if momentum:
		if gained >= 0:
			total = gained
			shown_total = float(gained)
			queue_redraw()
		_round_had_income = false
		return
	if gained >= 0:
		if gained > 0:
			_round_had_income = true
		if gained != total or combo > 0:
			total = gained
			if combo > 0:
				last_label = T.t("라운드 정산") + "  +" + T.money(gained)
				if _tw != null and _tw.is_valid():
					_tw.kill()
				_tw = create_tween()
				var d := Settings.dur(0.4) if not Settings.reduce_motion else 0.0
				if d > 0.0:
					_tw.tween_property(self, "shown_total", float(total), d)
				else:
					shown_total = float(total)
				set_process(true)
				queue_redraw()
			else:
				shown_total = float(total)
	if _round_had_income:
		streak += 1
		if combo > 0 and streak in [3, 5, 7, 10]:
			milestone = T.t("%d라운드 연속 수익!") % streak
			Audio.play_pitched("achieve", 1.0 + 0.04 * float(streak), 0.0)
			_ring = 1.0
			if not Settings.reduce_motion:
				_punch = 1.25
				_burst(18)
			set_process(true)
	elif combo > 0:
		break_combo(T.t("수익 없는 라운드"))
		streak = 0
	_round_had_income = false


## New round: the combo and the streak carry on; only this round's take starts again from $0.
func reset_round() -> void:
	_round_had_income = false
	total = 0
	_step = 0
	shown_total = 0.0
	milestone = ""
	if momentum:
		last_label = ""
		visible = combo > 0
		queue_redraw()
		return
	if combo > 0:
		last_label = T.t("새 라운드 · 콤보 유지 중")
	queue_redraw()


## For the rules page: the "broken" plate, still (no sound, no fade).
func show_broken_static(from: int, reason: String) -> void:
	_broken_from = from
	_broken_reason = reason
	combo = 0
	broken = 0.6
	visible = true
	modulate.a = 1.0
	queue_redraw()


## The streak ends: a clear, short "broken" beat (crack, grey, falling note), then the meter slides away.
func break_combo(reason: String, quiet := false) -> void:
	if combo <= 0 or momentum:
		return
	_broken_from = combo
	_broken_reason = reason
	var was_big := combo >= 2
	combo = 0
	streak = 0
	milestone = ""
	if not was_big or quiet:
		modulate.a = 0.0
		visible = false
		broken = 0.0
		set_process(false)
		return
	Audio.play_pitched("denied", 0.85, 0.0)
	visible = true
	if _tw != null and _tw.is_valid():
		_tw.kill()
	broken = 1.0
	_hide_at = 0.0
	_tw = create_tween()
	_tw.tween_property(self, "broken", 0.05, Settings.dur(1.2) if not Settings.reduce_motion else 1.0)
	_tw.tween_property(self, "modulate:a", 0.0, 0.3)
	_tw.tween_callback(func():
		visible = false
		broken = 0.0)
	if not Settings.reduce_motion:
		_punch = 1.12
	set_process(true)
	queue_redraw()


func _burst(n: int) -> void:
	var c := Vector2(size.x * 0.24, size.y * 0.28)
	for i in range(n):
		var ang := randf_range(-PI * 0.95, -PI * 0.05)
		var spd := randf_range(90.0, 230.0) * u
		_sparks.append([c + Vector2(randf_range(-20.0, 20.0) * u, 0), Vector2(cos(ang), sin(ang)) * spd, randf_range(0.45, 0.8), tier_color().lightened(randf_range(0.0, 0.5))])


func _process(delta: float) -> void:
	var busy := false
	if _punch > 1.0:
		_punch = maxf(1.0, _punch - delta * 1.6)
		busy = true
	if _ring > 0.0:
		_ring = maxf(0.0, _ring - delta * 1.8)
		busy = true
	for s in _sparks:
		s[0] += s[1] * delta
		s[1] += Vector2(0, 420.0 * u) * delta
		s[2] -= delta
	_sparks = _sparks.filter(func(s): return s[2] > 0.0)
	if not _sparks.is_empty():
		busy = true
	if _hide_at > 0.0:
		_hide_at -= delta
		busy = true
		if _hide_at <= 0.0:
			var tw := create_tween()
			tw.tween_property(self, "modulate:a", 0.0, 0.35)
			tw.tween_callback(func(): visible = false)
	if _tw != null and _tw.is_valid() and _tw.is_running():
		busy = true
	queue_redraw()
	if not busy:
		set_process(false)


func _draw() -> void:
	if momentum:
		_place_stack()
	if broken > 0.0:
		_draw_broken()
		return
	if combo <= 0 and not (momentum and total > 0):
		return
	# v22: before anything is earned this round the meter only says "the combo is alive" - no "+$0", no
	# "새 라운드 · 콤보 유지 중" line. A plate half the height, sitting on the player's own chip below it.
	# A slot too short for the full meter (the phone header) gets the same slim plate, with the take beside the title.
	var quiet := total <= 0 and shown_total < 1.0 and milestone == "" and _punch <= 1.0
	if quiet or size.y < 70.0 * u:
		_draw_slim(quiet)
		return
	var w := size.x
	var h := size.y
	var col := tier_color()
	var k := maxf(1.0, _punch)
	draw_set_transform(Vector2(w * 0.5, h * 0.5), deg_to_rad(-2.0 * (k - 1.0) * 10.0), Vector2(k, k))
	var r := Rect2(-w * 0.5, -h * 0.5, w, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(T.INK, 0.95)
	sb.border_color = col
	sb.set_border_width_all(maxi(2, int(2.5 * u)))
	sb.set_corner_radius_all(int(10.0 * u))
	sb.shadow_color = Color(col, 0.35 if combo >= 3 else 0.0)
	sb.shadow_size = int((6.0 + 3.0 * float(tier_index())) * u)
	sb.draw(get_canvas_item(), r)
	var x0 := r.position.x + 12.0 * u
	# title: COMBO xN + tier word (+ streak flame)
	var tf := T.font("title", 800)
	var tp := int(round(22.0 * u))
	var head := title()
	draw_string(tf, Vector2(x0, r.position.y + 10.0 * u + tp * 0.82), head, HORIZONTAL_ALIGNMENT_LEFT, -1, tp, col)
	var tx := x0 + tf.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, tp).x + 8.0 * u
	var word := tier_word()
	var wf := T.font("ui", 800)
	var wp := int(round(13.0 * u))
	if word != "" and (combo >= 2 or (momentum and combo == 1)):
		draw_string(wf, Vector2(tx, r.position.y + 10.0 * u + tp * 0.78), word, HORIZONTAL_ALIGNMENT_LEFT, r.end.x - tx - 8.0 * u, wp, T.IVORY)
	# running total for the round
	var mf := T.font("money", 800)
	var mp := int(round(24.0 * u))
	var money_txt := "+" + T.money(int(round(shown_total / 1000.0)) * 1000)
	var my := r.position.y + 10.0 * u + tp + 6.0 * u + mp * 0.85
	draw_string(mf, Vector2(x0, my), money_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, mp, T.IVORY)
	# the money row is THIS round's take (the same figure the round result board shows)
	var cap := T.t("이번 라운드")
	var cp2 := int(round(11.0 * u))
	var cap_w := wf.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cp2).x
	var mw := mf.get_string_size(money_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, mp).x
	if x0 + mw + 10.0 * u + cap_w <= r.end.x - 10.0 * u:        # only when it fits beside the figure (never overlaps it)
		draw_string(wf, Vector2(r.end.x - 10.0 * u - cap_w, my - 2.0 * u), cap, HORIZONTAL_ALIGNMENT_LEFT, -1, cp2, Color("a89878"))
	# what just landed
	var line := milestone if milestone != "" else last_label
	if line != "":
		var lp := int(round(13.0 * u))
		draw_string(wf, Vector2(x0, r.end.y - 22.0 * u), line, HORIZONTAL_ALIGNMENT_LEFT, w - 24.0 * u, lp, col.lightened(0.3) if milestone != "" else T.TEXT_DIM)
	# heat pips
	var pips := 5
	var pw := (w - 24.0 * u - 4.0 * u * float(pips - 1)) / float(pips)
	for i in range(pips):
		var pr := Rect2(x0 + float(i) * (pw + 4.0 * u), r.end.y - 11.0 * u, pw, 5.0 * u)
		var lit := i < mini(combo, pips)
		draw_rect(pr, Color(col, 0.95) if lit else Color(1, 1, 1, 0.12))
	# hot streak flame (rounds in a row with income)
	if streak >= 2:
		var sp := int(round(13.0 * u))
		var stxt := T.t("%d라운드 유지") % streak
		var sw := wf.get_string_size(stxt, HORIZONTAL_ALIGNMENT_LEFT, -1, sp).x + 14.0 * u
		var srect := Rect2(r.end.x - sw - 8.0 * u, r.position.y - 11.0 * u, sw, sp + 8.0 * u)
		draw_rect(srect, Color("a3361b"))
		draw_rect(srect, T.GOLD, false, 1.0)
		draw_string(wf, Vector2(srect.position.x, srect.position.y + sp + 1.0 * u), stxt, HORIZONTAL_ALIGNMENT_CENTER, srect.size.x, sp, Color.WHITE)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# tier-up shockwave
	if _ring > 0.0:
		var rr := lerpf(w * 0.3, w * 0.95, 1.0 - _ring)
		draw_arc(Vector2(w * 0.5, h * 0.5), rr, 0.0, TAU, 40, Color(col, _ring * 0.9), maxf(2.0, 5.0 * u * _ring), true)
	for s in _sparks:
		draw_circle(s[0], maxf(1.5, 3.0 * u * clampf(s[2] / 0.6, 0.0, 1.0)), Color(s[3], clampf(s[2] * 1.8, 0.0, 1.0)))


func _draw_slim(quiet: bool) -> void:
	var w := size.x
	var hs := minf(size.y, 46.0 * u)
	var r := Rect2(0, size.y - hs, w, hs)
	var col := tier_color()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(T.INK, 0.90)
	sb.border_color = Color(col, 0.75 if quiet else 1.0)
	sb.set_border_width_all(maxi(1, int(2.0 * u)))
	sb.set_corner_radius_all(int(9.0 * u))
	sb.draw(get_canvas_item(), r)
	var x0 := r.position.x + 12.0 * u
	var tf := T.font("title", 800)
	var tp := int(round(17.0 * u))
	var head := title()
	var ty := r.position.y + 8.0 * u + tp * 0.82
	draw_string(tf, Vector2(x0, ty), head, HORIZONTAL_ALIGNMENT_LEFT, -1, tp, col)
	var tx := x0 + tf.get_string_size(head, HORIZONTAL_ALIGNMENT_LEFT, -1, tp).x + 8.0 * u
	var wf := T.font("ui", 800)
	var wp := int(round(12.0 * u))
	var right_txt := (T.t("%d라운드 유지") % streak) if streak >= 2 else (tier_word() if combo >= 2 else "")
	if not quiet:
		var mf := T.font("money", 800)
		var mp := int(round(17.0 * u))
		var money_txt := "+" + T.money(int(round(shown_total / 1000.0)) * 1000)
		draw_string(mf, Vector2(tx, ty), money_txt, HORIZONTAL_ALIGNMENT_LEFT, r.end.x - tx - 8.0 * u, mp, T.IVORY)
	elif right_txt != "":
		var rw := wf.get_string_size(right_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, wp).x
		while wp > int(T.MIN_SCREEN_PX) and tx + rw > r.end.x - 8.0 * u:
			wp -= 1
			rw = wf.get_string_size(right_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, wp).x
		if tx + rw <= r.end.x - 8.0 * u:
			draw_string(wf, Vector2(r.end.x - 8.0 * u - rw, ty - 1.0 * u), right_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, wp, T.GOLD if streak >= 2 else T.IVORY)
	var pips := 5
	var pw := (w - 24.0 * u - 4.0 * u * float(pips - 1)) / float(pips)
	for i in range(pips):
		var pr := Rect2(x0 + float(i) * (pw + 4.0 * u), r.end.y - 10.0 * u, pw, 4.0 * u)
		draw_rect(pr, Color(col, 0.95) if i < mini(combo, pips) else Color(1, 1, 1, 0.12))


## "COMBO xN 끊김": grey plate, the number struck through, the reason in one short line.
func _draw_broken() -> void:
	var w := size.x
	var h := size.y
	var k := maxf(1.0, _punch)
	var jitter := Vector2(sin(broken * 60.0) * 3.0 * u * maxf(0.0, broken - 0.7) / 0.3, 0) if not Settings.reduce_motion else Vector2.ZERO
	draw_set_transform(Vector2(w * 0.5, h * 0.5) + jitter, deg_to_rad(3.0), Vector2(k, k))
	var r := Rect2(-w * 0.5, -h * 0.5, w, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(T.INK, 0.95)
	sb.border_color = T.WARM_GRAY
	sb.set_border_width_all(maxi(2, int(2.0 * u)))
	sb.set_corner_radius_all(int(10.0 * u))
	sb.draw(get_canvas_item(), r)
	var tf := T.font("title", 800)
	var tp := int(round(22.0 * u))
	var title := "COMBO ×%d" % _broken_from
	var x0 := r.position.x + 12.0 * u
	var y0 := r.position.y + 10.0 * u + tp * 0.82
	draw_string(tf, Vector2(x0, y0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tp, T.WARM_GRAY)
	var tw := tf.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, tp).x
	draw_line(Vector2(x0 - 2.0 * u, y0 - tp * 0.3), Vector2(x0 + tw + 2.0 * u, y0 - tp * 0.3), T.DANGER, maxf(2.0, 3.0 * u))
	var bf := T.font("ui", 800)
	var bp := int(round(20.0 * u))
	draw_string(bf, Vector2(x0, y0 + bp + 8.0 * u), T.t("콤보 끊김"), HORIZONTAL_ALIGNMENT_LEFT, -1, bp, Color("ff7a70"))
	if _broken_reason != "":
		draw_string(bf, Vector2(x0, r.end.y - 14.0 * u), _broken_reason, HORIZONTAL_ALIGNMENT_LEFT, w - 24.0 * u, int(round(13.0 * u)), Color("b9b2a8"))
	# a crack across the plate
	var pts := PackedVector2Array([Vector2(r.end.x - 70.0 * u, r.position.y), Vector2(r.end.x - 58.0 * u, r.position.y + h * 0.3), Vector2(r.end.x - 74.0 * u, r.position.y + h * 0.55), Vector2(r.end.x - 60.0 * u, r.end.y)])
	draw_polyline(pts, Color(0.85, 0.8, 0.75, 0.55), maxf(1.0, 1.6 * u))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

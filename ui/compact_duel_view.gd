extends PanelContainer
## Compact Duel View: Art Deco Speakeasy mini-stage for AI-vs-AI duels.
## Sits cleanly over/beneath the venue without dimming the screen or blocking clicks.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")

var _duel_ev := {}
var _names := {}
var _u: float = 1.0
var _bar_col: Color = T.GOLD

var _head_lbl: Label
var _prize_lbl: Label

var _a_card: PanelContainer
var _a_name_lbl: Label
var _a_calc_lbl: Label

var _b_card: PanelContainer
var _b_name_lbl: Label
var _b_calc_lbl: Label

var _status_pill: PanelContainer
var _status_lbl: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 30.0 or h < 30.0:
		return
	# Luxury casino-felt gradient backdrop inside the mini duel table
	var top := Color("123222")
	var bot := Color("07150e")
	draw_polygon(
		PackedVector2Array([Vector2(3, 3), Vector2(w - 3, 3), Vector2(w - 3, h - 3), Vector2(3, h - 3)]),
		PackedColorArray([top, top, bot, bot])
	)
	# Venue jewel-tone accent strip across top edge + subtle inset brass hairline
	draw_rect(Rect2(5, 3, w - 10, maxf(3.0, 3.5 * _u)), _bar_col)
	draw_rect(Rect2(7, 7, w - 14, h - 14), Color(T.GOLD, 0.22), false, 1.0)
	# Crisp Art Deco corner chevrons
	var L := 11.0 * _u
	var m := 5.0 * _u
	for c in [[Vector2(m, m), Vector2(1, 1)], [Vector2(w - m, m), Vector2(-1, 1)], [Vector2(m, h - m), Vector2(1, -1)], [Vector2(w - m, h - m), Vector2(-1, -1)]]:
		var o: Vector2 = c[0]
		var d: Vector2 = c[1]
		draw_line(o, o + Vector2(L * d.x, 0), T.GOLD, 1.6, true)
		draw_line(o, o + Vector2(0, L * d.y), T.GOLD, 1.6, true)


func setup(duel_ev: Dictionary, names: Dictionary, u: float) -> void:
	_duel_ev = duel_ev
	_names = names
	_u = u
	var bar_id: String = str(duel_ev.get("barId", ""))
	_bar_col = T.bar_color(bar_id)

	custom_minimum_size = Vector2(280.0 * u, 124.0 * u)
	var sb := W.sb(Color("0a1e15f5"), T.GOLD, 2, 12, Vector4(12, 10, 12, 10))
	sb.shadow_color = Color(0, 0, 0, 0.72)
	sb.shadow_size = 14
	add_theme_stylebox_override("panel", sb)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", int(5 * u))
	add_child(vb)

	# 1. Header: Venue icon + Bar Name + 결투 + Gold Pot Pill
	var hb_top := HBoxContainer.new()
	hb_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb_top.add_theme_constant_override("separation", int(6 * u))
	vb.add_child(hb_top)

	var v_icon: Texture2D = T.venue_icon(bar_id)
	var icon_tex: Texture2D = v_icon if v_icon != null else T.system_icon("challenger")
	if icon_tex != null:
		var ic := W.icon_rect(icon_tex, Vector2(15.0 * u, 15.0 * u), _bar_col.lightened(0.32))
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb_top.add_child(ic)

	var bar_name: String = T.bar_name(bar_id)
	_head_lbl = W.label("%s · %s" % [bar_name, tr("결투")], int(round(13.0 * u)), Color("fff5dc"), "title", HORIZONTAL_ALIGNMENT_LEFT, 800)
	_head_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb_top.add_child(_head_lbl)

	var prize: int = int(duel_ev.get("prize", 0))
	var prize_pill := PanelContainer.new()
	prize_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prize_pill.add_theme_stylebox_override("panel", W.sb(Color("161007e6"), Color(T.GOLD, 0.7), 1, 8, Vector4(8, 1, 8, 1)))
	_prize_lbl = W.label(T.money(prize), int(round(13.0 * u)), T.GOLD, "money", HORIZONTAL_ALIGNMENT_RIGHT, 800)
	_prize_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prize_pill.add_child(_prize_lbl)
	hb_top.add_child(prize_pill)

	# 2. Fighter Mini-Cards VS Row
	var hb_vs := HBoxContainer.new()
	hb_vs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb_vs.add_theme_constant_override("separation", int(6 * u))
	vb.add_child(hb_vs)

	var p_a: String = str(duel_ev.get("playerA", ""))
	var p_b: String = str(duel_ev.get("playerB", ""))
	var sym_a: int = int(duel_ev.get("symbolA", 0))
	var sym_b: int = int(duel_ev.get("symbolB", 0))
	var ch_id: String = str(duel_ev.get("challengerId", ""))

	var mk_fighter := func(pid: String, sym: int) -> Dictionary:
		var is_ch := pid == ch_id and ch_id != ""
		var accent := Color("ff7262") if is_ch else Color("6eb8ff")
		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var csb := W.sb(Color("1a0e10c8") if is_ch else Color("0c1620c8"), Color(accent, 0.52), 1, 8, Vector4(6, 4, 6, 4))
		csb.border_width_top = 2
		card.add_theme_stylebox_override("panel", csb)
		var fv := VBoxContainer.new()
		fv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fv.add_theme_constant_override("separation", int(1 * u))
		var nm_l := W.label(str(_names.get(pid, pid)), int(round(12.5 * u)), Color("fff5dc"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
		nm_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var calc_l := W.label("%d + ?" % sym, int(round(12.5 * u)), Color("d4c7ae"), "money", HORIZONTAL_ALIGNMENT_CENTER, 700)
		calc_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fv.add_child(nm_l)
		fv.add_child(calc_l)
		card.add_child(fv)
		return {"card": card, "name": nm_l, "calc": calc_l}

	var fa: Dictionary = mk_fighter.call(p_a, sym_a)
	_a_card = fa["card"]
	_a_name_lbl = fa["name"]
	_a_calc_lbl = fa["calc"]
	hb_vs.add_child(_a_card)

	# Raised VS pill
	var vs_pill := PanelContainer.new()
	vs_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vs_pill.add_theme_stylebox_override("panel", W.sb(Color("180c0cf0"), Color(T.GOLD, 0.72), 1, 10, Vector4(5, 2, 5, 2)))
	var vs_lbl := W.label("VS", int(round(11.0 * u)), Color("ff6252"), "stamp", HORIZONTAL_ALIGNMENT_CENTER, 800)
	vs_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vs_pill.add_child(vs_lbl)
	hb_vs.add_child(vs_pill)

	var fb: Dictionary = mk_fighter.call(p_b, sym_b)
	_b_card = fb["card"]
	_b_name_lbl = fb["name"]
	_b_calc_lbl = fb["calc"]
	hb_vs.add_child(_b_card)

	# 3. Recessed Status Strip
	_status_pill = PanelContainer.new()
	_status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_pill.add_theme_stylebox_override("panel", W.sb(Color("08120dd8"), Color(T.BRASS, 0.35), 1, 8, Vector4(8, 2, 8, 2)))
	_status_lbl = W.label(tr("주사위 굴리는 중…"), int(round(11.5 * u)), Color("d8ccb4"), "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_lbl.pivot_offset = Vector2(110.0 * u, 8.0 * u)
	_status_pill.add_child(_status_lbl)
	vb.add_child(_status_pill)

	# Pop-in animation
	modulate.a = 0.0
	scale = Vector2(0.92, 0.92)
	pivot_offset = custom_minimum_size * 0.5
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "modulate:a", 1.0, 0.14)
	tw.tween_property(self, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	queue_redraw()


func position_over_bar(bv: Control, u: float, screen_size: Vector2) -> void:
	if not is_instance_valid(bv):
		return
	var r: Rect2 = bv.get_global_rect()
	var w := custom_minimum_size.x
	var h := custom_minimum_size.y
	var tx := r.position.x + (r.size.x - w) * 0.5
	# Park neatly in the open felt band just below the target bar when room permits, otherwise centered over the bar
	var below_y := r.end.y + 10.0 * u
	var ty := below_y if (below_y + h < screen_size.y - 210.0 * u) else (r.position.y + maxf(8.0 * u, (r.size.y - h) * 0.32))
	tx = clampf(tx, 10.0 * u, maxf(10.0 * u, screen_size.x - w - 10.0 * u))
	ty = clampf(ty, 10.0 * u, maxf(10.0 * u, screen_size.y - h - 10.0 * u))
	position = Vector2(tx, ty)


func set_rolls(roll_ev: Dictionary) -> void:
	var roll_a: int = int(roll_ev.get("rollA", 0))
	var roll_b: int = int(roll_ev.get("rollB", 0))
	var sym_a: int = int(_duel_ev.get("symbolA", 0))
	var sym_b: int = int(_duel_ev.get("symbolB", 0))
	var tot_a: int = int(roll_ev.get("scoreA", sym_a + roll_a))
	var tot_b: int = int(roll_ev.get("scoreB", sym_b + roll_b))

	_a_calc_lbl.text = "%d + %d = %d" % [sym_a, roll_a, tot_a]
	_b_calc_lbl.text = "%d + %d = %d" % [sym_b, roll_b, tot_b]
	_a_calc_lbl.add_theme_color_override("font_color", Color("fff6e2"))
	_b_calc_lbl.add_theme_color_override("font_color", Color("fff6e2"))
	_status_lbl.text = tr("점수 계산 중…")


func resolve(finish_ev: Dictionary) -> void:
	var sym_a: int = int(_duel_ev.get("symbolA", 0))
	var sym_b: int = int(_duel_ev.get("symbolB", 0))
	var roll_a: int = int(finish_ev.get("rollA", 0))
	var roll_b: int = int(finish_ev.get("rollB", 0))
	if roll_a > 0 and finish_ev.has("scoreA"):
		var sa: int = int(finish_ev["scoreA"])
		var ba: int = sa - (sym_a + roll_a)
		_a_calc_lbl.text = ("%d + %d (+%d) = %d" % [sym_a, roll_a, ba, sa]) if ba > 0 else ("%d + %d = %d" % [sym_a, roll_a, sa])
	if roll_b > 0 and finish_ev.has("scoreB"):
		var sb: int = int(finish_ev["scoreB"])
		var bb: int = sb - (sym_b + roll_b)
		_b_calc_lbl.text = ("%d + %d (+%d) = %d" % [sym_b, roll_b, bb, sb]) if bb > 0 else ("%d + %d = %d" % [sym_b, roll_b, sb])
	var winner_id: String = str(finish_ev.get("winnerId", ""))
	var is_a_win := winner_id == str(_duel_ev.get("playerA", ""))
	var tie := bool(finish_ev.get("tie", false))
	var win_name: String = str(_names.get(winner_id, winner_id))

	var win_sb := W.sb(Color("2b2009ee"), T.GOLD, 2, 8, Vector4(6, 4, 6, 4))
	var lose_sb := W.sb(Color("0a0d0cc8"), Color(T.BRASS, 0.22), 1, 8, Vector4(6, 4, 6, 4))
	if is_a_win:
		_a_card.add_theme_stylebox_override("panel", win_sb)
		_b_card.add_theme_stylebox_override("panel", lose_sb)
		_a_name_lbl.add_theme_color_override("font_color", T.GOLD)
		_a_calc_lbl.add_theme_color_override("font_color", T.GOLD)
		_b_name_lbl.add_theme_color_override("font_color", T.TEXT_DIM)
		_b_calc_lbl.add_theme_color_override("font_color", T.TEXT_DIM)
	else:
		_b_card.add_theme_stylebox_override("panel", win_sb)
		_a_card.add_theme_stylebox_override("panel", lose_sb)
		_b_name_lbl.add_theme_color_override("font_color", T.GOLD)
		_b_calc_lbl.add_theme_color_override("font_color", T.GOLD)
		_a_name_lbl.add_theme_color_override("font_color", T.TEXT_DIM)
		_a_calc_lbl.add_theme_color_override("font_color", T.TEXT_DIM)

	if tie:
		_status_lbl.text = tr("★ %s 승리! (동점 도전자)") % win_name
	else:
		_status_lbl.text = tr("★ %s 승리!") % win_name
	_status_lbl.add_theme_color_override("font_color", T.OK)
	_status_pill.add_theme_stylebox_override("panel", W.sb(Color(T.OK, 0.16), Color(T.OK, 0.72), 1, 8, Vector4(8, 2, 8, 2)))

	var tw := create_tween()
	tw.tween_property(_status_lbl, "scale", Vector2(1.08, 1.08), 0.12).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(_status_lbl, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD)


func fade_out_and_free() -> void:
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.tween_callback(queue_free)

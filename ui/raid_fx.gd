extends Control
## RAZZIA (Phase 26): the raid as a short noir shot, drawn in one layer over the table.
##   1  the street goes dark; the raided venue stays in the light
##   2  two police searchlights sweep in from the street corners - one red, one blue - and settle on the venue
##      (soft light that swells once per colour: never a strobe, docs/05 photosensitivity rule)
##   3  the police card slams down on the venue, the table jolts
##   4  a rubber stamp "RAZZIA" hits the middle of the screen, with what this raid means in one line underneath
## Every value below is driven by the caller's tweens (game_screen._fx_razzia), so SKIP / reduced motion / speed settings
## and the timing contract stay in one place. Presentation only.

const T = preload("res://ui/tokens.gd")

var target := Rect2()          # the raided venue (this control's coordinates); empty = centre of the screen
var caption := ""              # e.g. "도박꾼 2명 퇴장  ·  판돈 $45,000 → 경찰 1명"
var venue := ""                # venue name for the stamp's top line
var bust_count := 1            # number of gamblers busted (2+ = DOUBLE BUST, 3+ = MEGA RAID)
var pot_amount := 0            # seized pot shown prominently on the raid bulletin
var mood := "neutral"          # "win" (player is police) | "lose" (player got busted) | "neutral"
var u := 1.0

var dark := 0.0: set = _s_dark            # 0..1 the street goes dark
var beams := 0.0: set = _s_beams          # 0..1 searchlights sweep in and settle
var red := 0.0: set = _s_red              # 0..1 the red light swells (once)
var blue := 0.0: set = _s_blue            # 0..1 the blue light swells (once)
var card := 0.0: set = _s_card            # 0..1 the police card falls onto the venue
var stamp := 0.0: set = _s_stamp          # 0..1 the stamp lands
var ink := 0.0: set = _s_ink              # 0..1 caption types in

var _card_tex: Texture2D = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_tex = T.art("razzia")


func set_bar(bar_id: String) -> void:
	var t := T.art("razzia", bar_id)
	if t != null:
		_card_tex = t
	queue_redraw()


func _s_dark(v: float) -> void:
	dark = v
	queue_redraw()


func _s_beams(v: float) -> void:
	beams = v
	queue_redraw()


func _s_red(v: float) -> void:
	red = v
	queue_redraw()


func _s_blue(v: float) -> void:
	blue = v
	queue_redraw()


func _s_card(v: float) -> void:
	card = v
	queue_redraw()


func _s_stamp(v: float) -> void:
	stamp = v
	queue_redraw()


func _s_ink(v: float) -> void:
	ink = v
	queue_redraw()


func _focus() -> Rect2:
	if target.has_area():
		return target
	return Rect2(size / 2.0 - Vector2(80, 110) * u, Vector2(160, 220) * u)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var f := _focus()
	# 1 the street goes dark, the venue keeps a pool of light (soft edge: a few widening frames)
	var a := 0.62 * dark
	if a > 0.001:
		var hole := f.grow(14.0 * u)
		draw_rect(Rect2(0, 0, w, hole.position.y), Color(0, 0, 0, a))
		draw_rect(Rect2(0, hole.end.y, w, h - hole.end.y), Color(0, 0, 0, a))
		draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), Color(0, 0, 0, a))
		draw_rect(Rect2(hole.end.x, hole.position.y, w - hole.end.x, hole.size.y), Color(0, 0, 0, a))
		for i in range(6):
			draw_rect(hole.grow(-2.0 * i * u), Color(0, 0, 0, a * 0.12 * (6 - i) / 6.0), false, 3.0 * u)
	# 2 searchlights: a cone from each lower corner; the aim sweeps across the table and settles on the venue
	if beams > 0.001:
		var settle := clampf(beams, 0.0, 1.0)
		var aim := f.get_center() + Vector2(0, -f.size.y * 0.1)
		for side in [-1.0, 1.0]:
			# the lamps sit low at the two street corners (the squad cars), so the beams cross the table on the diagonal
			var src := Vector2(w * (0.5 + 0.58 * side), h * 1.06)
			var sweep_from := Vector2(w * (0.5 - 0.3 * side), h * 0.12)
			var hit := sweep_from.lerp(aim, ease(settle, 0.4))
			var dir := (hit - src).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			var reach := src.distance_to(hit) + f.size.y * 0.55
			var spread := maxf(f.size.x, 140.0 * u) * 0.62
			var tip := src + dir * reach
			var col: Color = Color(1.0, 0.22, 0.16) if side < 0 else Color(0.28, 0.48, 1.0)
			var level: float = red if side < 0 else blue
			var alpha := (0.16 + 0.30 * level) * minf(1.0, beams * 2.0)
			# the cone: narrow at the lamp, wide where it lands; brighter near the lamp
			draw_polygon(PackedVector2Array([src - nrm * 10.0 * u, src + nrm * 10.0 * u, tip + nrm * spread, tip - nrm * spread]),
				PackedColorArray([Color(col, alpha * 1.6), Color(col, alpha * 1.6), Color(col, alpha * 0.35), Color(col, alpha * 0.35)]))
			# a hot core down the middle of the beam
			draw_polygon(PackedVector2Array([src - nrm * 3.0 * u, src + nrm * 3.0 * u, tip + nrm * spread * 0.35, tip - nrm * spread * 0.35]),
				PackedColorArray([Color(col.lightened(0.4), alpha), Color(col.lightened(0.4), alpha), Color(col, alpha * 0.2), Color(col, alpha * 0.2)]))
			# the lit spot where the beam lands
			for i in range(5):
				draw_circle(hit, spread * (0.25 + 0.14 * i), Color(col, alpha * 0.22))
	# 3 the hero Police Warrant card slamming onto the venue + expanding impact shockwave & starburst
	if card > 0.001 and _card_tex != null:
		var ec := ease(card, 0.35)
		var k := 1.0 + 0.72 * (1.0 - ec)
		var cs := Vector2(f.size.x * 0.66, f.size.x * 0.66 * 1.38)
		cs = cs.min(Vector2(f.size.y * 0.72 / 1.38, f.size.y * 0.72))
		var c := f.get_center() + Vector2(0, f.size.y * 0.03)
		# Expanding shockwave ring + soft impact halo + crisp noir starburst rays right on impact
		if card > 0.55:
			var imp := clampf((card - 0.55) / 0.45, 0.0, 1.0)
			var ring_r := lerpf(cs.x * 0.35, maxf(f.size.x, f.size.y) * 0.85, imp)
			var ring_a := (1.0 - imp) * 0.78
			var ring_col: Color = T.GOLD if mood == "win" else Color("ff5c4d")
			draw_circle(c, ring_r * 0.78, Color(ring_col, (1.0 - imp) * 0.16))
			draw_arc(c, ring_r, 0.0, TAU, 36, Color(ring_col, ring_a), maxf(1.5, 4.0 * u * (1.0 - imp * 0.6)), true)
			for ri in range(12):
				var ang := float(ri) * (TAU / 12.0) + 0.14
				var r0 := ring_r * 0.62
				var r1 := ring_r * (1.08 + 0.14 * float(ri % 2))
				draw_line(c + Vector2(cos(ang), sin(ang)) * r0, c + Vector2(cos(ang), sin(ang)) * r1, Color(T.GOLD, ring_a * 0.75), maxf(1.2, 2.2 * u))
		draw_set_transform(c, deg_to_rad(-8.0 + 6.0 * (1.0 - card)), Vector2(k, k))
		var r := Rect2(-cs / 2.0, cs)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("0d1016")
		sb.border_color = T.GOLD if mood == "win" else Color("cad6e8")
		sb.set_border_width_all(maxi(2, int(3.0 * u)))
		sb.set_corner_radius_all(int(9.0 * u))
		sb.shadow_color = Color(0, 0, 0, 0.75 * card)
		sb.shadow_size = int(16.0 * u)
		sb.draw(get_canvas_item(), r)
		T.draw_cover(self, _card_tex, r.grow(-4.0 * u), 0.30, Color(1, 1, 1, minf(1.0, card * 1.6)))
		# Sleek burgundy-crimson top Warrant ribbon + bottom gold plate
		var rib := Rect2(r.position.x + 4.0 * u, r.position.y + 6.0 * u, r.size.x - 8.0 * u, 20.0 * u)
		draw_rect(rib, Color("7d181cee"))
		draw_line(Vector2(rib.position.x, rib.end.y), Vector2(rib.end.x, rib.end.y), Color(T.GOLD, 0.9), maxf(1.0, 1.4 * u))
		var lf := T.font("title", 800)
		var lp := int(clampf(cs.x * 0.13, 10.0, 18.0))
		draw_string(lf, Vector2(rib.position.x, rib.position.y + rib.size.y * 0.74), "POLICE RAID", HORIZONTAL_ALIGNMENT_CENTER, rib.size.x, lp, Color("fff4d4"))
		# Glossy diagonal sheen across the hero warrant card
		draw_colored_polygon(PackedVector2Array([
			Vector2(r.position.x + r.size.x * 0.16, r.position.y + 4.0 * u),
			Vector2(r.position.x + r.size.x * 0.36, r.position.y + 4.0 * u),
			Vector2(r.position.x + r.size.x * 0.14, r.end.y - 4.0 * u),
			Vector2(r.position.x + r.size.x * 0.04, r.end.y - 4.0 * u),
		]), Color(1.0, 0.96, 0.88, 0.14 * card))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 4 vintage diagonal Noir Police Cordon Tape + heavy rubber stamp + crime bulletin
	if stamp > 0.001:
		var al := minf(1.0, stamp * 2.2)
		var tape_w := w * 1.15 * ease(clampf(stamp * 1.25, 0.0, 1.0), 0.35)
		var tape_h := 26.0 * u
		var tape_accent: Color = T.GOLD if mood == "win" else Color("f0c869")
		draw_set_transform(Vector2(w * 0.5, h * 0.5), deg_to_rad(-8.0), Vector2.ONE)
		var tape_rect := Rect2(-tape_w * 0.5, -tape_h * 0.5, tape_w, tape_h)
		draw_rect(tape_rect, Color(0.08, 0.06, 0.05, 0.92 * al))
		draw_line(Vector2(tape_rect.position.x, tape_rect.position.y), Vector2(tape_rect.end.x, tape_rect.position.y), Color(tape_accent, 0.85 * al), maxf(1.5, 2.0 * u))
		draw_line(Vector2(tape_rect.position.x, tape_rect.end.y), Vector2(tape_rect.end.x, tape_rect.end.y), Color(tape_accent, 0.85 * al), maxf(1.5, 2.0 * u))
		# Diagonal hazard chevrons along the cordon tape
		var ch_step := 34.0 * u
		var ch_x := tape_rect.position.x
		while ch_x < tape_rect.end.x - 16.0 * u:
			draw_colored_polygon(PackedVector2Array([
				Vector2(ch_x, tape_rect.position.y + 2.0 * u),
				Vector2(ch_x + 12.0 * u, tape_rect.position.y + 2.0 * u),
				Vector2(ch_x + 4.0 * u, tape_rect.end.y - 2.0 * u),
				Vector2(ch_x - 8.0 * u, tape_rect.end.y - 2.0 * u),
			]), Color(tape_accent, 0.22 * al))
			ch_x += ch_step
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		var sf := T.font("stamp")
		var px := int(round(104.0 * u))
		var word := "RAZZIA"
		var tw := sf.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var box := Vector2(tw + 76.0 * u, px * 1.15 + 56.0 * u)
		var k2 := 1.0 + 1.3 * (1.0 - ease(stamp, 0.3))
		var ink_col := Color(0.95, 0.78, 0.34, 0.96 * al) if mood == "win" else Color(0.92, 0.22, 0.18, 0.95 * al)
		draw_set_transform(Vector2(w / 2.0, h * 0.5), deg_to_rad(-8.0), Vector2(k2, k2))
		var outer := Rect2(-box / 2.0, box)
		# Deep rich crime-stamp backdrop so the stamp dominates cleanly
		var stamp_sb := StyleBoxFlat.new()
		stamp_sb.bg_color = Color(0.06, 0.04, 0.04, 0.88 * al)
		stamp_sb.border_color = ink_col
		stamp_sb.set_border_width_all(maxi(3, int(6.0 * u)))
		stamp_sb.set_corner_radius_all(int(8.0 * u))
		stamp_sb.shadow_color = Color(0, 0, 0, 0.72 * al)
		stamp_sb.shadow_size = int(18.0 * u)
		stamp_sb.draw(get_canvas_item(), outer)
		draw_rect(outer.grow(-11.0 * u), Color(ink_col, 0.75 * al), false, maxf(1.5, 2.2 * u))
		if venue != "":
			var vf := T.font("title", 800)
			var vp := int(round(22.0 * u))
			var head_txt := venue.to_upper()
			if bust_count >= 3:
				head_txt += "  ·  MEGA RAID!"
			elif bust_count == 2:
				head_txt += "  ·  DOUBLE BUST!"
			draw_string(vf, Vector2(outer.position.x, outer.position.y + 13.0 * u + vp), head_txt, HORIZONTAL_ALIGNMENT_CENTER, outer.size.x, vp, Color(T.GOLD, 0.98 * al) if (bust_count >= 2 or mood == "win") else Color("ff9e92", 0.96 * al))
		T.note_text(self, px, word)
		draw_string(sf, Vector2(-tw / 2.0 + 2.0 * u, outer.end.y - 20.0 * u), word, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.65 * al))
		draw_string(sf, Vector2(-tw / 2.0, outer.end.y - 22.0 * u), word, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink_col)
		# worn ink texture specks + outer corner ink splatter (deterministic seed: never flickers)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7151
		for i in range(65):
			var p := Vector2(rng.randf_range(outer.position.x, outer.end.x), rng.randf_range(outer.position.y, outer.end.y))
			draw_circle(p, rng.randf_range(0.8, 2.2) * u, Color(0.06, 0.04, 0.04, 0.42 * al))
		for i in range(18):
			var ang := rng.randf_range(0.0, TAU)
			var dist := rng.randf_range(1.02, 1.16)
			var sp := Vector2(cos(ang) * outer.size.x * 0.5 * dist, sin(ang) * outer.size.y * 0.5 * dist)
			draw_circle(sp, rng.randf_range(1.4, 3.6) * u, Color(ink_col, 0.55 * al))
		if pot_amount > 0:
			var pot_txt := T.money(pot_amount)
			var pf := T.font("money", 800)
			var pp := int(round(19.0 * u))
			var pw := pf.get_string_size(pot_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, pp).x + 28.0 * u
			var ph := float(pp) + 12.0 * u
			var pill := Rect2(-pw * 0.5, outer.end.y - ph * 0.52, pw, ph)
			var psb := StyleBoxFlat.new()
			psb.bg_color = Color(0.08, 0.06, 0.04, 0.96 * al)
			psb.border_color = Color(T.GOLD, 0.95 * al)
			psb.set_border_width_all(2)
			psb.set_corner_radius_all(int(ph * 0.45))
			psb.draw(get_canvas_item(), pill)
			draw_string(pf, Vector2(pill.position.x, pill.position.y + ph * 0.74), pot_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, pp, Color(T.GOLD, al))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if ink > 0.001 and caption != "":
		var cf := T.font("ui", 800)
		var cp := int(round(T.fs(21.0 * u)))
		var shown := caption.substr(0, int(ceil(caption.length() * clampf(ink, 0.0, 1.0))))
		var cy := h * 0.5 + 128.0 * u
		var cw := cf.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, cp).x
		var plate := Rect2(Vector2((w - cw) / 2.0 - 26.0 * u, cy - cp - 10.0 * u), Vector2(cw + 52.0 * u, cp + 26.0 * u))
		var sb2 := StyleBoxFlat.new()
		sb2.bg_color = Color(0.05, 0.04, 0.03, 0.94)
		sb2.border_color = T.GOLD if mood == "win" else Color(0.92, 0.24, 0.20, 0.92)
		sb2.set_border_width_all(2)
		sb2.set_corner_radius_all(int(10.0 * u))
		sb2.shadow_color = Color(0, 0, 0, 0.72)
		sb2.shadow_size = int(12.0 * u)
		sb2.draw(get_canvas_item(), plate)
		T.note_text(self, cp, caption)
		draw_string(cf, Vector2((w - cw) / 2.0, cy + 2.0 * u), shown, HORIZONTAL_ALIGNMENT_LEFT, -1, cp, Color("fff8e8"))

extends Control
## RAZZIA (Phase 26): the raid as a short noir shot, drawn in one layer over the table.
##   1  the street goes dark; the raided venue stays in the light
##   2  two police searchlights sweep in from the street corners - one red, one blue - and settle on the venue
##      (soft light that swells once per colour: never a strobe, docs/05 photosensitivity rule)
##   3  the police card slams down on the venue, the table jolts
##   4  a rubber stamp ("단속!" / "RAID!") hits the middle of the screen, with what this raid means in one line underneath
## v3 punch-up: the siren lights rotate (slow swell, never a strobe), the police card flies up from the bottom at hero size,
## and its landing gets a one-shot white flash, a shockwave, door splinters, the busted names and the pot counting up.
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
var sweep := 0.0: set = _s_sweep          # 0..1 the siren lamps rotate (about one turn over the shot)
var flash := 0.0: set = _s_flash          # 0..1 one white flash on impact (a single fade, never repeated)
var impact := 0.0: set = _s_impact        # 0..1 splinters fly and the shockwave grows after the card lands
var tally := 0.0: set = _s_tally          # 0..1 seized pot counts up under the stamp
var busted_names: Array = []              # names of the busted gamblers, shown under the stamp

var _card_tex: Texture2D = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card_tex = T.art("razzia")


var _bar_col := Color(0, 0, 0, 0)


func set_bar(bar_id: String) -> void:
	_bar_col = T.bar_color(bar_id) if bar_id != "" else Color(0, 0, 0, 0)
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


func _s_sweep(v: float) -> void:
	sweep = v
	queue_redraw()


func _s_flash(v: float) -> void:
	flash = v
	queue_redraw()


func _s_impact(v: float) -> void:
	impact = v
	queue_redraw()


func _s_tally(v: float) -> void:
	tally = v
	queue_redraw()


## Stamp centre: below the hero card when the card sits high (top-row venues), never off the bottom of the screen.
func _stamp_center() -> Vector2:
	var y := size.y * 0.5
	if card > 0.0 and _card_tex != null:
		y = maxf(y, _hero_rect(_focus()).end.y + 10.0 * u + _stamp_half_h())
	y = minf(y, size.y - _stamp_half_h() - 150.0 * u)
	return Vector2(size.x * 0.5, y)


func _stamp_half_h() -> float:
	var sf := T.font("stamp")
	var asc := sf.get_ascent(int(round(108.0 * u)))
	var pad := 26.0 * u
	var head_h := (float(int(round(20.0 * u))) + 6.0 * u) if venue != "" else 0.0
	return (pad * 0.8 + head_h + asc * 0.92 + pad * 0.9) * 0.5


## Where the hero police card ends up: the venue's centre, at a size that reads from across the room.
func _hero_rect(f: Rect2) -> Rect2:
	var cw := clampf(maxf(f.size.x * 1.35, 230.0 * u), 120.0, size.x * 0.28)
	var cs := Vector2(cw, cw * 1.38)
	if cs.y > size.y * 0.5:
		cs = Vector2(size.y * 0.5 / 1.38, size.y * 0.5)
	var c := f.get_center() + Vector2(0, f.size.y * 0.04)
	c.y = clampf(c.y, cs.y * 0.5 + 8.0, size.y - cs.y * 0.5 - 8.0)
	c.x = clampf(c.x, cs.x * 0.5 + 24.0 * u, size.x - cs.x * 0.5 - 24.0 * u)     # the card tilts: keep its corners on screen
	return Rect2(c - cs / 2.0, cs)


func _focus() -> Rect2:
	if target.has_area():
		return target
	return Rect2(size / 2.0 - Vector2(80, 110) * u, Vector2(160, 220) * u)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var f := _focus()
	# 1 the street goes dark, the venue keeps a pool of light (soft edge: a few widening frames)
	var a := 0.74 * dark
	if a > 0.001:
		var hole := f.grow(14.0 * u)
		draw_rect(Rect2(0, 0, w, hole.position.y), Color(0, 0, 0, a))
		draw_rect(Rect2(0, hole.end.y, w, h - hole.end.y), Color(0, 0, 0, a))
		draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), Color(0, 0, 0, a))
		draw_rect(Rect2(hole.end.x, hole.position.y, w - hole.end.x, hole.size.y), Color(0, 0, 0, a))
		for i in range(6):
			draw_rect(hole.grow(-2.0 * i * u), Color(0, 0, 0, a * 0.12 * (6 - i) / 6.0), false, 3.0 * u)
	# 2 siren lamps: one red bar on the left, one blue on the right, each rotating slowly like a squad-car light.
	# The light is a soft cone whose brightness swells with red / blue (driven by the caller, never a strobe).
	if beams > 0.001:
		var aim := f.get_center()
		for side in [-1.0, 1.0]:
			var src: Vector2 = Vector2(w * (0.5 + 0.56 * side), -h * 0.06)
			var base_ang: float = (aim - src).angle()
			var ang: float = base_ang + side * sin((sweep + (0.25 if side > 0 else 0.0)) * TAU) * 0.55 * (1.0 - 0.6 * beams)
			var dir: Vector2 = Vector2(cos(ang), sin(ang))
			var nrm := Vector2(-dir.y, dir.x)
			var reach := maxf(w, h) * 1.25
			var spread := maxf(f.size.x, 150.0 * u) * 1.1
			var tip := src + dir * reach
			var col: Color = Color(1.0, 0.2, 0.14) if side < 0 else Color(0.25, 0.46, 1.0)
			var level: float = red if side < 0 else blue
			var alpha := (0.12 + 0.30 * level) * minf(1.0, beams * 2.0)
			draw_polygon(PackedVector2Array([src - nrm * 14.0 * u, src + nrm * 14.0 * u, tip + nrm * spread, tip - nrm * spread]),
				PackedColorArray([Color(col, alpha * 1.7), Color(col, alpha * 1.7), Color(col, 0.0), Color(col, 0.0)]))
			draw_polygon(PackedVector2Array([src - nrm * 4.0 * u, src + nrm * 4.0 * u, tip + nrm * spread * 0.3, tip - nrm * spread * 0.3]),
				PackedColorArray([Color(col.lightened(0.45), alpha * 1.2), Color(col.lightened(0.45), alpha * 1.2), Color(col, 0.0), Color(col, 0.0)]))
			# the lamp itself glowing at the top edge
			for i in range(4):
				draw_circle(src + Vector2(0, h * 0.06), (38.0 - 8.0 * i) * u, Color(col.lightened(0.2 * i), alpha * (0.35 + 0.15 * i)))
		# the raided venue catches the light: a warm rim that pulses with whichever lamp is brighter
		var rim_col := Color(1.0, 0.3, 0.2).lerp(Color(0.35, 0.55, 1.0), clampf(blue - red + 0.5, 0.0, 1.0))
		draw_rect(f.grow(6.0 * u), Color(rim_col, 0.55 * beams * maxf(red, blue)), false, maxf(2.0, 4.0 * u))
	# 3 the hero police card: flies up from below the table, spinning a little, and slams onto the venue at hero size
	if card > 0.001 and _card_tex != null:
		var hero := _hero_rect(f)
		var land := hero.get_center()
		var start := Vector2(w * 0.5, h + hero.size.y)
		var ec := ease(card, 1.7)                       # accelerates into the table: the hit comes at full speed
		var c := start.lerp(land, ec)
		var k := 1.0 + 0.55 * (1.0 - ec)
		if impact > 0.0:
			k = 1.0 - 0.06 * sin(clampf(impact * 3.0, 0.0, 1.0) * PI)   # a squash on landing
		var rot := deg_to_rad(lerpf(-24.0, -6.0, ec))
		var cs := hero.size
		# shockwave + crack rays from the landing point
		if impact > 0.001:
			var ring_col: Color = T.GOLD if mood == "win" else Color("ff5c4d")
			for ring in range(2):
				var ip := clampf(impact * 1.3 - ring * 0.25, 0.0, 1.0)
				if ip <= 0.0:
					continue
				var rr := lerpf(cs.x * 0.45, maxf(w, h) * 0.45, ease(ip, 0.35))
				draw_arc(land, rr, 0.0, TAU, 48, Color(ring_col, (1.0 - ip) * 0.8), maxf(2.0, 7.0 * u * (1.0 - ip)), true)
			for ri in range(14):
				var ang := float(ri) * (TAU / 14.0) + 0.21
				var r0 := cs.x * 0.55
				var r1 := cs.x * (0.95 + 0.5 * float(ri % 3) / 2.0) * (0.6 + 0.6 * ease(impact, 0.3))
				draw_line(land + Vector2(cos(ang), sin(ang)) * r0, land + Vector2(cos(ang), sin(ang)) * r1, Color(T.GOLD, (1.0 - impact) * 0.9), maxf(1.5, 3.0 * u))
			# door splinters: wooden shards thrown out and falling (deterministic: the same every time)
			var srng := RandomNumberGenerator.new()
			srng.seed = 9113
			for si in range(22):
				var ang2 := srng.randf_range(-PI, 0.15)       # mostly upwards and sideways
				var spd := srng.randf_range(160.0, 420.0) * u
				var tt := impact * 0.9
				var pos := land + Vector2(cos(ang2), sin(ang2)) * spd * tt + Vector2(0, 520.0 * u * tt * tt)
				var sz := srng.randf_range(6.0, 14.0) * u
				var spin := srng.randf_range(-9.0, 9.0) * tt
				var wood := Color("c98a4b").lerp(Color("f2c27d"), srng.randf())
				var d1 := Vector2(cos(spin), sin(spin)) * sz
				var d2 := Vector2(-sin(spin), cos(spin)) * sz * 0.35
				draw_colored_polygon(PackedVector2Array([pos - d1 - d2, pos + d1 - d2, pos + d1 + d2, pos - d1 + d2]), Color(wood, 1.0 - impact))
		draw_set_transform(c, rot, Vector2(k, k))
		var r := Rect2(-cs / 2.0, cs)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("0d1016")
		sb.border_color = T.GOLD if mood == "win" else Color("e04848")
		sb.set_border_width_all(maxi(3, int(5.0 * u)))
		sb.set_corner_radius_all(int(10.0 * u))
		sb.shadow_color = Color(0, 0, 0, 0.8)
		sb.shadow_size = int(26.0 * u)
		sb.shadow_offset = Vector2(0, 14.0 * u * (1.0 - ec) + 4.0 * u)
		sb.draw(get_canvas_item(), r)
		T.draw_cover(self, _card_tex, r.grow(-5.0 * u), 0.30)
		if _bar_col.a > 0.0:           # the raided venue's colour rises from the bottom of the illustration
			var ar := r.grow(-5.0 * u)
			var top := ar.position.y + ar.size.y * 0.4
			draw_polygon(PackedVector2Array([Vector2(ar.position.x, top), Vector2(ar.end.x, top), ar.end, Vector2(ar.position.x, ar.end.y)]),
				PackedColorArray([Color(_bar_col, 0.0), Color(_bar_col, 0.0), Color(_bar_col, 0.45), Color(_bar_col, 0.45)]))
		var rib := Rect2(r.position.x + 5.0 * u, r.end.y - 34.0 * u, r.size.x - 10.0 * u, 29.0 * u)
		draw_rect(rib, Color("7d181cf0"))
		draw_line(Vector2(rib.position.x, rib.position.y), Vector2(rib.end.x, rib.position.y), Color(T.GOLD, 0.95), maxf(1.0, 1.6 * u))
		var lf := T.font("title", 800)
		var lp := int(clampf(cs.x * 0.11, 12.0, 24.0))
		draw_string(lf, Vector2(rib.position.x, rib.position.y + rib.size.y * 0.72), T.t("경찰 단속"), HORIZONTAL_ALIGNMENT_CENTER, rib.size.x, lp, Color("fff4d4"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(r.position.x + r.size.x * (0.1 + 0.5 * ec), r.position.y + 5.0 * u),
			Vector2(r.position.x + r.size.x * (0.26 + 0.5 * ec), r.position.y + 5.0 * u),
			Vector2(r.position.x + r.size.x * (0.06 + 0.5 * ec), r.end.y - 5.0 * u),
			Vector2(r.position.x + r.size.x * (-0.1 + 0.5 * ec), r.end.y - 5.0 * u),
		]), Color(1.0, 0.96, 0.88, 0.16))
		if stamp > 0.0:          # once the stamp lands the card steps back, so the eye goes to the verdict
			draw_rect(r, Color(0, 0, 0, 0.38 * clampf(stamp, 0.0, 1.0)))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 4 the rubber stamp. v4 layout (one tight block, read top to bottom in a single glance):
	#      [ VENUE NAME ]           small gold caps, sits right on top of the word
	#      [   단속!    ]           the word, as big as the box allows
	#      ( $160,000 )             the seized pot, counting up, riding the bottom border
	#   a red "일망타진!" tab clipped to the stamp's corner when 2+ gamblers go down (its own shape: never crammed into the header)
	#   busted names in one plate under the stamp, the caption under that. No cordon tape: it competed with the stamp for nothing.
	var sc := _stamp_center()
	if stamp > 0.001:
		var al := minf(1.0, stamp * 2.2)
		var sf := T.font("stamp")
		var px := int(round(108.0 * u))
		var word := T.t("단속!")
		var tw := sf.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var asc := sf.get_ascent(px)
		var vf := T.font("title", 800)
		var vp := int(round(20.0 * u))
		var head_txt := venue.to_upper()
		var hw := vf.get_string_size(head_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, vp).x if venue != "" else 0.0
		var pad := 26.0 * u
		var head_h := (float(vp) + 6.0 * u) if venue != "" else 0.0
		var box := Vector2(maxf(tw, hw) + pad * 2.0, pad * 0.8 + head_h + asc * 0.92 + pad * 0.9)
		var k2 := 1.0 + 1.3 * (1.0 - ease(stamp, 0.3))
		var ink_col := Color(0.95, 0.78, 0.34, 0.96 * al) if mood == "win" else Color(0.92, 0.22, 0.18, 0.95 * al)
		draw_set_transform(sc, deg_to_rad(-6.0), Vector2(k2, k2))
		var outer := Rect2(-box / 2.0, box)
		var stamp_sb := StyleBoxFlat.new()
		stamp_sb.bg_color = Color(0.06, 0.04, 0.04, 0.9 * al)
		stamp_sb.border_color = ink_col
		stamp_sb.set_border_width_all(maxi(3, int(6.0 * u)))
		stamp_sb.set_corner_radius_all(int(8.0 * u))
		stamp_sb.shadow_color = Color(0, 0, 0, 0.72 * al)
		stamp_sb.shadow_size = int(18.0 * u)
		stamp_sb.draw(get_canvas_item(), outer)
		draw_rect(outer.grow(-10.0 * u), Color(ink_col, 0.7 * al), false, maxf(1.5, 2.0 * u))
		var y := outer.position.y + pad * 0.8
		if venue != "":
			var head_col: Color = Color(T.GOLD, 0.98 * al) if mood == "win" or bust_count >= 2 else Color("ffb1a6", 0.96 * al)
			draw_string(vf, Vector2(outer.position.x, y + vp * 0.8), head_txt, HORIZONTAL_ALIGNMENT_CENTER, outer.size.x, vp, head_col)
			# two short rules either side of the venue name tie it to the word below
			var rl := minf(26.0 * u, (outer.size.x - hw) * 0.5 - 18.0 * u)
			if rl > 6.0 * u:
				var ry := y + vp * 0.45
				draw_line(Vector2(-hw * 0.5 - 8.0 * u - rl, ry), Vector2(-hw * 0.5 - 8.0 * u, ry), Color(head_col, 0.7 * al), maxf(1.0, 1.5 * u))
				draw_line(Vector2(hw * 0.5 + 8.0 * u, ry), Vector2(hw * 0.5 + 8.0 * u + rl, ry), Color(head_col, 0.7 * al), maxf(1.0, 1.5 * u))
			y += head_h
		var base_y := y + asc * 0.86
		T.note_text(self, px, word)
		draw_string(sf, Vector2(-tw / 2.0 + 3.0 * u, base_y + 3.0 * u), word, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.6 * al))
		draw_string(sf, Vector2(-tw / 2.0, base_y), word, HORIZONTAL_ALIGNMENT_LEFT, -1, px, ink_col)
		# worn ink: specks inside, a few splatters outside (fixed seed: never flickers)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7151
		for i in range(55):
			var p := Vector2(rng.randf_range(outer.position.x, outer.end.x), rng.randf_range(outer.position.y, outer.end.y))
			draw_circle(p, rng.randf_range(0.8, 2.0) * u, Color(0.06, 0.04, 0.04, 0.38 * al))
		for i in range(14):
			var ang := rng.randf_range(0.0, TAU)
			var dist := rng.randf_range(1.03, 1.14)
			draw_circle(Vector2(cos(ang) * outer.size.x * 0.5 * dist, sin(ang) * outer.size.y * 0.5 * dist), rng.randf_range(1.4, 3.4) * u, Color(ink_col, 0.5 * al))
		# the multi-bust tab: its own red label on the stamp's top-right corner, tilted the other way
		if bust_count >= 2:
			var tag_txt := T.t("일망타진!") if bust_count >= 3 else T.t("2명 검거!")
			var tf := T.font("ui", 800)
			var tp := int(round(17.0 * u))
			var tsz := Vector2(tf.get_string_size(tag_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tp).x + 22.0 * u, tp + 14.0 * u)
			var tk := ease(clampf(stamp * 1.6 - 0.6, 0.0, 1.0), 0.4)
			if tk > 0.0:
				draw_set_transform(sc + Vector2(outer.end.x - 18.0 * u, outer.position.y - 4.0 * u).rotated(deg_to_rad(-6.0)) * k2, deg_to_rad(8.0), Vector2(tk, tk) * (1.0 + 0.25 * (1.0 - tk)))
				var tr2 := Rect2(-tsz * 0.5, tsz)
				var tsb := StyleBoxFlat.new()
				tsb.bg_color = Color("c0161f") if mood != "win" else Color("b8861c")
				tsb.border_color = Color("fff1d6")
				tsb.set_border_width_all(2)
				tsb.set_corner_radius_all(int(5.0 * u))
				tsb.shadow_color = Color(0, 0, 0, 0.6)
				tsb.shadow_size = int(8.0 * u)
				tsb.draw(get_canvas_item(), tr2)
				draw_string(tf, Vector2(tr2.position.x, tr2.position.y + tsz.y * 0.5 + tp * 0.36), tag_txt, HORIZONTAL_ALIGNMENT_CENTER, tsz.x, tp, Color.WHITE)
				draw_set_transform(sc, deg_to_rad(-6.0), Vector2(k2, k2))
		if pot_amount > 0:
			var pot_txt := T.money(int(round(float(pot_amount) * ease(clampf(tally, 0.0, 1.0), 0.5) / 1000.0)) * 1000)
			var pf := T.font("money", 800)
			var pp := int(round(22.0 * u))
			var pw := pf.get_string_size(T.money(pot_amount), HORIZONTAL_ALIGNMENT_LEFT, -1, pp).x + 32.0 * u
			var ph := float(pp) + 14.0 * u
			var pill := Rect2(-pw * 0.5, outer.end.y - ph * 0.5, pw, ph)
			var psb := StyleBoxFlat.new()
			psb.bg_color = Color(0.08, 0.06, 0.04, 0.97 * al)
			psb.border_color = Color(T.GOLD, 0.95 * al)
			psb.set_border_width_all(2)
			psb.set_corner_radius_all(int(ph * 0.45))
			psb.draw(get_canvas_item(), pill)
			draw_string(pf, Vector2(pill.position.x, pill.position.y + ph * 0.5 + pp * 0.36), pot_txt, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, pp, Color(T.GOLD, al))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# who got thrown out: one straight plate under the stamp (not rotated: names must be easy to read)
		if not busted_names.is_empty() and stamp > 0.6:
			var nf := T.font("ui", 800)
			var np := int(round(18.0 * u))
			var names_txt: String = T.t("검거") + "   " + "  ·  ".join(busted_names)
			var nw := nf.get_string_size(names_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, np).x + 34.0 * u
			var nrect := Rect2(sc.x - nw * 0.5, sc.y + box.y * 0.5 + 34.0 * u, nw, np + 14.0 * u)
			var nal := clampf((stamp - 0.6) / 0.4, 0.0, 1.0)
			draw_rect(nrect, Color(0.05, 0.03, 0.03, 0.92 * nal))
			draw_rect(Rect2(nrect.position, Vector2(4.0 * u, nrect.size.y)), Color(ink_col, nal))
			draw_string(nf, Vector2(nrect.position.x, nrect.position.y + nrect.size.y * 0.5 + np * 0.36), names_txt, HORIZONTAL_ALIGNMENT_CENTER, nrect.size.x, np, Color("ffe7dc", nal))
	if ink > 0.001 and caption != "":
		var cf := T.font("ui", 800)
		var cp := int(round(T.fs(21.0 * u)))
		var shown := caption.substr(0, int(ceil(caption.length() * clampf(ink, 0.0, 1.0))))
		var cy := sc.y + _stamp_half_h() + (96.0 if not busted_names.is_empty() else 58.0) * u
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
	# one white flash on impact (single fade, so it is safe for photosensitive players)
	if flash > 0.001:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.97, 0.9, 0.55 * flash))

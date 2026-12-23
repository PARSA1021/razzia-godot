extends "res://ui/board/board_scenes.gd"
## Board fx: money cards (regular and the dealer's extra card), cards flying to the table, the RAZZIA shot.
## Part of the board, split by topic (Phase 27). The final class is ui/game_screen.gd; each file extends the
## previous one, so every part sees the shared state and helpers below it. Presentation only: the engine decides.


func _ev_money_placed(ev: Dictionary) -> void:
	var id: String = ev["barId"]
	var amount := int(ev["value"])
	if not (str(ev.get("cardId", "")).begins_with("HEADLINE_") or str(ev.get("cardId", "")).begins_with("BOSS_")):
		disp["deck"] = maxi(0, int(disp["deck"]) - 1)          # v45: headline cash and the boss's stash are not money cards (the deck read "-8")
	if str(ev.get("cardId", "")).begins_with("HEADLINE_TAX_"):
		set("_headline_tax", amount)
	var before := int(disp["bar_money"][id])
	if not ev["extra"]:
		# the regular cards: one per venue, face down from the deck. Each venue shows how much it just got.
		Audio.play("coin")
		if _dealt_note_round != int(disp["round"]):
			_dealt_note_round = int(disp["round"])
			_now("머니카드 분배 — 술집마다 1장씩")
		disp["bar_cards"][id] = int(disp["bar_cards"][id]) + 1
		_set_bar_money(id, before + amount, 0.35)
		bar_views[id].pulse(Settings.dur(0.55))
		_fly_money_card(id)
		if not skip:
			_float_text("+" + T.money(amount), bar_views[id].global_center() - Vector2(0, 20.0 * u), T.IVORY, 0.72)
		await _wait(0.10)          # stagger between money cards
		return
	# The dealer's extra card: who holds it, how much it is, and which venue it goes to — shown as a real card that
	# travels from the dealer to the venue, then stays there as a gold tag for the rest of the round.
	var dealer: String = str(disp["croupier"])
	var after := before + amount
	last_extra = {"barId": id, "before": before, "amount": amount, "after": after, "by": dealer}
	var who := tr("나") if dealer == human_id else _nm(dealer)
	_now_live(func(): return tr("%s(딜러)의 추가 머니카드 %s → %s") % [tr("나") if dealer == human_id else _nm(dealer), T.money(amount), T.bar_name(id)])
	await _extra_card_flight(id, amount, dealer)
	if not _alive:
		return
	Audio.play("coin")
	disp["bar_cards"][id] = int(disp["bar_cards"][id]) + 1
	_set_bar_money(id, after, 0.45)
	bar_views[id].set_extra(amount, "나" if dealer == human_id else _nm(dealer))   # the tag translates "나" itself (live language switch)
	bar_views[id].pulse(Settings.dur(0.8))
	if not skip:
		_float_text("+" + T.money(amount), bar_views[id].global_center(), T.GOLD)
	_now_live(func(): return tr("%s(딜러) → %s에 추가 +%s  ·  %s → %s") % [tr("나") if dealer == human_id else _nm(dealer), T.bar_name(id), T.money(amount), T.money(before), T.money(after)])
	if dealer != human_id:
		_coach("extra_ai", "딜러의 추가 머니카드", "라운드마다 딜러가 머니카드 한 장을 원하는 술집에 더 얹어요. 금색 표시가 이번 라운드에 얹힌 곳이에요.")
	await _wait(0.9)


## The extra card itself: pops up at the dealer (or is already in the human dealer's hand), then flies onto the venue's tag.
func _extra_card_flight(id: String, amount: int, dealer: String) -> void:
	var held := _extra_held
	_extra_held = null
	if skip or Settings.reduce_motion or not is_inside_tree() or not bar_views.has(id):
		if held != null and is_instance_valid(held):
			held.queue_free()
		return
	var csz := Vector2(92.0, 122.0) * u
	var cv: Control = held
	var tw: Tween
	if cv == null or not is_instance_valid(cv):
		cv = MoneyCard.new()
		cv.amount = amount
		cv.caption = "추가 머니카드"
		fx_layer.add_child(cv)
		cv.size = csz
		cv.position = _extra_card_spot(dealer, csz) - fx_layer.global_position
		cv.pivot_offset = csz / 2.0
		cv.scale = Vector2(0.55, 0.55)
		cv.modulate.a = 0.0
		Audio.play("take")
		tw = create_tween()
		tw.set_parallel(true)
		tw.tween_property(cv, "scale", Vector2.ONE, Settings.dur(0.28) + 0.001).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(cv, "modulate:a", 1.0, Settings.dur(0.18) + 0.001)
		tw.tween_property(cv, "glow", 1.0, Settings.dur(0.3) + 0.001)
		tw.chain().tween_interval(Settings.dur(0.55))
		await _run_tween(tw)
	var bv: BarView = bar_views[id]
	var tag: Rect2 = bv.extra_tag_rect()
	var xf := bv.get_global_transform_with_canvas()
	var target: Vector2 = xf * tag.get_center() - fx_layer.global_position
	var to_scale := clampf((tag.size.x * xf.get_scale().x) / maxf(1.0, cv.size.x), 0.35, 1.0)
	cv.pivot_offset = cv.size / 2.0
	bv.highlight = true
	bv.z_index = 2
	tw = create_tween()
	tw.set_parallel(true)
	tw.tween_property(cv, "position", target - cv.size / 2.0, Settings.dur(0.55) + 0.001).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(cv, "scale", Vector2(to_scale, to_scale), Settings.dur(0.55) + 0.001).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(cv, "rotation", 0.0, Settings.dur(0.4) + 0.001)
	tw.chain().tween_property(cv, "modulate:a", 0.0, Settings.dur(0.14) + 0.001)
	await _run_tween(tw)
	bv.highlight = false
	bv.z_index = 0
	if is_instance_valid(cv):
		cv.queue_free()


## Where the extra card appears: beside the dealer's chip (inside the screen).
func _extra_card_spot(dealer: String, csz: Vector2) -> Vector2:
	var vp := get_viewport_rect().size
	var p := vp / 2.0 - csz / 2.0
	if chips.has(dealer) and is_instance_valid(chips[dealer]) and chips[dealer].is_visible_in_tree():
		var r: Rect2 = chips[dealer].get_global_rect()
		p = Vector2(r.end.x + 14.0 * u, r.get_center().y - csz.y / 2.0)
		if p.x + csz.x > vp.x - 8.0:
			p.x = r.position.x - csz.x - 14.0 * u
	p.x = clampf(p.x, 8.0, maxf(8.0, vp.x - csz.x - 8.0))
	p.y = clampf(p.y, 8.0, maxf(8.0, vp.y - csz.y - 8.0))
	return p


func _show_held_extra(amount: int) -> void:
	_drop_held_extra()
	var cv := MoneyCard.new()
	cv.amount = amount
	cv.caption = "내 추가"
	fx_layer.add_child(cv)
	var csz := Vector2(92.0, 122.0) * u
	cv.size = csz
	var gp := _extra_card_spot(human_id, csz)
	if confirm_btn != null and confirm_btn.is_visible_in_tree():
		var br := confirm_btn.get_global_rect()
		gp = Vector2(br.get_center().x - csz.x / 2.0, br.position.y - csz.y - 14.0 * u)
		var vp := get_viewport_rect().size
		gp.x = clampf(gp.x, 8.0, vp.x - csz.x - 8.0)
		gp.y = clampf(gp.y, 8.0, vp.y - csz.y - 8.0)
	cv.position = gp - fx_layer.global_position
	cv.pivot_offset = csz / 2.0
	cv.glow = 1.0
	_extra_held = cv
	if not Settings.reduce_motion:
		cv.scale = Vector2(0.6, 0.6)
		var tw := create_tween()
		tw.tween_property(cv, "scale", Vector2.ONE, Settings.dur(0.25) + 0.001).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _drop_held_extra() -> void:
	if _extra_held != null and is_instance_valid(_extra_held):
		_extra_held.queue_free()
	_extra_held = null


## Where money cards leave the deck: the pile (landscape) or the deck stat (portrait), in this node's local coordinates.
func _deck_anchor() -> Vector2:
	var c: Control = pile if pile.visible else stat_deck
	return c.position + c.size / 2.0


## A face-down money card flies from the deck to the venue it is placed on (matches the MONEY_PLACED event).
func _fly_money_card(id: String) -> void:
	if skip or Settings.reduce_motion or not is_inside_tree() or not bar_views.has(id):
		return
	var cv := CardView.new()
	cv.card = {}
	cv.face_up = false
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(cv)
	var sz := Vector2(44.0, 60.0) * u
	cv.size = sz
	var from := _deck_anchor() - sz / 2.0
	var to: Vector2 = bar_views[id].global_center() - fx_layer.global_position - sz / 2.0
	cv.position = from
	cv.rotation = -0.25
	var dur := Settings.dur(0.32) + 0.001
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(cv, "position", to, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(cv, "rotation", 0.0, dur)
	tw.tween_property(cv, "modulate:a", 0.0, Settings.dur(0.12) + 0.001).set_delay(dur * 0.85)
	_money_flying += 1
	tw.chain().tween_callback(func():
		_money_flying -= 1
		cv.queue_free())


func _add_strip_back(pid: String, _animate: bool) -> void:
	var cv := CardView.new()
	cv.card = {}
	cv.face_up = false
	cv.caption = "" if compact else _nm(pid)
	cv.table_style = true                 # v38: turns over as a table card (see CardView._draw_table_face)
	# Keep face-down backs hidden while thinking (left rail ✓ already shows who is ready); revealed cleanly at flip time
	# v25: portrait has no rail and no ✓, so there the face-down card IS the "this player is in" signal: shown at once
	cv.visible = not landscape
	_add_below_overlays(cv)
	strip_views[pid] = cv
	cv.size = _strip_metrics["card"]
	cv.position = strip_slot_pos(pid)


func _make_strip_card_late(pid: String) -> Control:
	_add_strip_back(pid, false)
	return strip_views[pid]


func _ev_razzia(ev: Dictionary) -> void:
	var id: String = ev["barId"]
	_clear_alarm(id)                      # v34: the warning gives way to the raid itself
	bar_views[id].highlight = true
	bar_views[id].z_index = 41            # the raided venue stays lit above the wash
	_set_felt("razzia")
	_now_live(func(): return tr("단속 · %s — 도박꾼은 쫓겨나요") % T.bar_name(id))
	_coach("razzia", "단속", "경찰 카드가 나오면 그 술집 도박꾼은 모두 쫓겨나고, 경찰 카드를 낸 사람들이 돈을 나눠 가져요. 도박꾼이 없으면 단속은 허탕이고 돈은 술집에 남아요.")
	await _fx_razzia(ev)
	for pid in ev["shutOut"]:
		if _is_me(pid):
			Audio.play("denied")
			if combo_meter != null and is_instance_valid(combo_meter):
				combo_meter.break_combo(tr("단속에 걸림"), skip)
		var tc = table_cards.get(pid)
		if tc != null and is_instance_valid(tc["mini"]):
			tc["mini"].out_mark = true
			tc["mini"].dimmed = true
			if not skip and not Settings.reduce_motion:
				# the gambler is thrown out: the card jolts and is left askew
				var m: Control = tc["mini"]
				m.pivot_offset = m.size / 2.0
				var jt := create_tween()
				jt.tween_property(m, "rotation", deg_to_rad(-9.0), 0.06)
				jt.tween_property(m, "rotation", deg_to_rad(6.0), 0.07)
				jt.tween_property(m, "rotation", deg_to_rad(-4.0), 0.08)
	await _wait(0.7)
	if _coach_panel != null:
		await _wait(2.2)                 # the raid tip is not a prompt: it reads, then goes
		_coach_hide()
	# a big raid between me and an AI gets a line from the AI involved
	var pot := int(ev.get("money", 0))
	if pot >= 40000 and _mid_scene_ok():
		var me_police: bool = human_id in ev["razzias"]
		var me_out: bool = human_id in ev["shutOut"]
		var actor := {}
		for pl in _ai_players():
			if me_police and str(pl["id"]) in ev["shutOut"] and actor.is_empty():
				actor = pl
			elif me_out and str(pl["id"]) in ev["razzias"] and actor.is_empty():
				actor = pl
		if not actor.is_empty():
			await _mid_scene("raid", {"actor": actor, "me_raided_them": me_police, "ctx": {"bar": T.bar_name(id), "pot": T.money(pot)}})


## RAZZIA shot (Phase 26, v3 punch-up, ui/raid_fx.gd): dark street, rotating red + blue siren lamps, the police card flying
## up and slamming onto the venue (boom, one flash, splinters, the table jolts), the rubber stamp, the busted names with a
## handcuff click each, and the pot counting up. Timing contract unchanged:
## NORMAL ~2.25 s, one red and one blue swell that never strobe (their length is fixed at every speed), SKIP ends it at once,
## nothing (layer, tween, shake offset) is left behind.
func _fx_razzia(ev: Dictionary = {}) -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(layer)
	var d := Settings.dur(1.0)           # 0 under reduced motion, else the speed factor (FAST 0.5, NORMAL 1, SLOW 1.6)
	if d <= 0.0 or skip:
		layer.queue_free()
		return
	layer.z_index = 22              # 30 + 22 = 52: cleanly above the raided venue (41) AND all its stacked mini cards (41..49)
	var fx := RaidFX.new()
	fx.u = u
	var bid := str(ev.get("barId", ""))
	if bid != "":
		fx.set_bar(bid)
	if bar_views.has(bid):
		var gr: Rect2 = bar_views[bid].get_global_rect()
		fx.target = Rect2(gr.position - layer.global_position, Vector2(gr.size.x, bar_views[bid].venue_h if bar_views[bid].mode == "card" else gr.size.y))
		fx.venue = T.bar_name(bid)
	if not ev.is_empty():
		fx.caption = _raid_caption(ev)
		var outs_arr: Array = ev.get("shutOut", [])
		var cops_arr: Array = ev.get("razzias", [])
		fx.bust_count = outs_arr.size()
		fx.pot_amount = int(ev.get("money", 0))
		fx.mood = "win" if (human_id in cops_arr) else ("lose" if (human_id in outs_arr) else "neutral")
		for oid in outs_arr:
			fx.busted_names.append(_nm(str(oid)))
	layer.add_child(fx)
	var siren_end := 0.18 + 0.12 * 4.0
	Audio.siren_start()
	# v27: no whistle here any more. Playtest: the siren is right, the harsh "지지직" on top of it was too loud. That was
	# police_whistle.wav (a broadband noise burst, no tone, the loudest raid sound). The siren alone says "police".
	# v3 timeline (NORMAL): street goes dark -> siren lamps rotate in -> the police card flies up from below the table and
	# SLAMS onto the venue (door-bust boom, one white flash, shockwave, splinters, heavy jolt) -> short beat -> stamp + gavel
	# -> one handcuff click per busted gambler -> the pot counts up into the cops' hands.
	var land_at := maxf(Settings.dur(0.40), 0.40) + Settings.dur(0.26)
	var stamp_at := maxf(land_at + Settings.dur(0.14), siren_end)
	var hold_len := maxf(Settings.dur(2.0), stamp_at + Settings.dur(0.22) + 0.5)
	var tws: Array = []
	var tw := create_tween().set_parallel(true)
	tws.append(tw)
	tw.tween_property(fx, "dark", 1.0, Settings.dur(0.18))
	tw.tween_property(fx, "beams", 1.0, siren_end).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(fx, "sweep", 1.0, hold_len)
	# one red swell, then one blue swell (fixed length at every speed: never a flicker)
	tw.tween_property(fx, "red", 1.0, 0.12).set_delay(0.18)
	tw.tween_property(fx, "red", 0.25, 0.12).set_delay(0.30)
	tw.tween_property(fx, "blue", 1.0, 0.12).set_delay(0.42)
	tw.tween_property(fx, "blue", 0.25, 0.12).set_delay(0.54)
	tw.tween_property(fx, "card", 1.0, Settings.dur(0.26)).set_delay(land_at - Settings.dur(0.26))
	tw.tween_callback(func():
		Audio.play("door_bust")
		Audio.play_pitched("card_slam", 0.8)).set_delay(land_at)
	tw.tween_property(fx, "flash", 1.0, 0.03).set_delay(land_at)
	tw.tween_property(fx, "flash", 0.0, 0.22).set_delay(land_at + 0.03).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(fx, "impact", 1.0, Settings.dur(0.75)).set_delay(land_at)
	tw.tween_property(fx, "stamp", 1.0, Settings.dur(0.22)).set_delay(stamp_at)
	tw.tween_property(fx, "ink", 1.0, Settings.dur(0.45)).set_delay(stamp_at + Settings.dur(0.18))
	tw.tween_property(fx, "tally", 1.0, Settings.dur(0.6)).set_delay(stamp_at + Settings.dur(0.2))
	tw.tween_callback(func():
		Audio.play("stamp")
		Audio.play("gavel")).set_delay(stamp_at)
	if fx.pot_amount > 0:
		tw.tween_callback(func(): Audio.play("seize")).set_delay(stamp_at + Settings.dur(0.2))
	for ci in range(mini(fx.busted_names.size(), 4)):
		var pitch := 1.0 + 0.07 * float(ci)
		tw.tween_callback(func(): Audio.play_pitched("cuffs", pitch)).set_delay(stamp_at + Settings.dur(0.3) + Settings.dur(0.17) * float(ci))
	# the table jolts: hard when the card lands, a smaller knock when the stamp hits
	var base_pos := position
	if not Settings.reduce_motion and Settings.screen_shake:
		var shake := create_tween()
		tws.append(shake)
		shake.tween_interval(land_at)
		for off in [Vector2(0, 13), Vector2(-10, -7), Vector2(7, 5), Vector2(-4, -2), Vector2(2, 1), Vector2.ZERO]:
			shake.tween_property(self, "position", base_pos + off * u, 0.04)
		shake.tween_interval(maxf(0.0, stamp_at + Settings.dur(0.12) - land_at - 0.24))
		for off in [Vector2(0, 6), Vector2(-4, -3), Vector2(2, 1), Vector2.ZERO]:
			shake.tween_property(self, "position", base_pos + off * u, 0.05)
	var hold := get_tree().create_timer(hold_len)
	while hold.time_left > 0.0 and not skip and _alive:           # SKIP never has to wait for it
		await get_tree().process_frame
	var cut := skip
	Audio.siren_stop(0.05 if cut else 0.3)
	for t in tws:
		if t.is_valid():
			t.kill()
	position = base_pos
	if not _alive or not is_instance_valid(layer):
		Audio.siren_stop(0.0)
		return
	if not cut:
		var tw3 := create_tween()
		tw3.tween_property(layer, "modulate:a", 0.0, Settings.dur(0.25))
		while tw3.is_valid() and tw3.is_running() and not skip and _alive:
			await get_tree().process_frame
		if tw3.is_valid():
			tw3.kill()
	if is_instance_valid(layer):
		layer.queue_free()           # also covers SKIP during the fade: no light, card or stamp is left behind


## What this raid means, in one line (public: the cards are face up now)
func _raid_caption(ev: Dictionary) -> String:
	var outs: Array = ev.get("shutOut", [])
	var cops: Array = ev.get("razzias", [])
	var line := tr("도박꾼 %d명 퇴장  ·  판돈 %s → 경찰 %d명") % [outs.size(), T.money(int(ev.get("money", 0))), cops.size()]
	if human_id in outs:
		line = tr("[단속] 내 도박꾼이 쫓겨났어요!") + "  ·  " + line
	elif human_id in cops:
		line = tr("내 단속 성공") + "  ·  " + line          # the stamp tab already shouts the multi-bust
	return line


## Dedicated celebratory stamp + golden starburst when a player successfully counters a Boss Telegraph target.
func _fx_boss_counter(winner_id: String, bar_id: String, boss_name: String, bounty: int) -> void:
	if skip or Settings.reduce_motion or fx_layer == null or not is_instance_valid(fx_layer) or not is_inside_tree():
		return
	var stamp_node := BossCounterStamp.new()
	stamp_node.u = u
	stamp_node.headline = tr("보스 저지!")
	stamp_node.subline = tr("%s 제압  ·  +%s  ·  반칙 차단") % [boss_name, T.money(bounty)]
	stamp_node.player_won = _is_me(winner_id)
	stamp_node.z_index = 24
	fx_layer.add_child(stamp_node)

	var d := Settings.dur(1.0)
	if d <= 0.01:
		stamp_node.queue_free()
		return
	var tw := create_tween()
	tw.tween_property(stamp_node, "progress", 1.0, 0.24 * d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.95 * d)
	tw.tween_property(stamp_node, "modulate:a", 0.0, 0.26 * d)
	tw.tween_callback(func():
		if is_instance_valid(stamp_node):
			stamp_node.queue_free())

	if Settings.screen_shake and _is_me(winner_id):
		var base_pos := position
		var sh := create_tween()
		for off in [Vector2(0, 6), Vector2(-4, -3), Vector2(3, 2), Vector2.ZERO]:
			sh.tween_property(self, "position", base_pos + off * u, 0.045)

	# Explosive golden coin fountain from the Boss Target bar into the counter-player's chip
	var from_pos := fx_layer.global_position + size * 0.5
	if bar_id != "" and bar_views.has(bar_id) and is_instance_valid(bar_views[bar_id]):
		from_pos = bar_views[bar_id].global_center()
	var to_pos := from_pos + Vector2(0, -80.0 * u)
	if chips.has(winner_id) and is_instance_valid(chips[winner_id]) and chips[winner_id].is_visible_in_tree():
		var dst_ch: Control = chips[winner_id]
		to_pos = dst_ch.get_global_transform_with_canvas() * (dst_ch.size * 0.5)
	if has_method("_spawn_chip_cascade"):
		call("_spawn_chip_cascade", from_pos, to_pos, 11)


## v45: the slips of paper on the felt (ui/fx/felt_tickets.gd) that say what set off what. They use the empty centre of the table;
## while the negotiation frame is up they keep to the free lane on its left.
const FeltTickets = preload("res://ui/fx/felt_tickets.gd")
const CashCount = preload("res://ui/fx/cash_count.gd")
var _tickets: Control = null


func _felt_band(h: float = 0.0) -> Rect2:
	var r: Rect2 = _table_rect if _table_rect.size.x >= 200.0 else Rect2(12.0 * u, _grid_bottom + 8.0 * u, size.x - 24.0 * u, 84.0 * u)
	if nego != null and is_instance_valid(nego) and nego.visible and landscape:
		var right: float = nego.get_global_rect().position.x - global_position.x - 10.0 * u
		if right > r.position.x and right < r.end.x:
			var left := _land_x0
			r = Rect2(left, r.position.y, maxf(180.0 * u, right - left), r.size.y)
	if landscape and pile != null and pile.visible and r.end.x > pile.position.x - 8.0 * u and r.position.x < pile.position.x:
		r.size.x = pile.position.x - 8.0 * u - r.position.x              # never over the deck
	return r if h <= 0.0 else Rect2(r.position.x, r.position.y + (r.size.y - h) * 0.5, r.size.x, h)


func _my_seat() -> Vector2:
	if me_chip != null and is_instance_valid(me_chip) and me_chip.is_visible_in_tree():
		return me_chip.get_global_rect().get_center()
	return global_position + Vector2(size.x * 0.5, size.y - 40.0 * u)


func _lay_slip(icon: Texture2D, title: String, value: String, gesture: String, from: Vector2 = Vector2.INF) -> void:
	if skip or fx_layer == null or not is_instance_valid(fx_layer) or not is_inside_tree():
		return
	if _tickets == null or not is_instance_valid(_tickets):
		_tickets = FeltTickets.new()
		_tickets.u = u
		_tickets.z_index = 26
		fx_layer.add_child(_tickets)
	_place_slips(true)
	_tickets.add_slip(icon, title, value, gesture, from, Settings.reduce_motion)


func _place_slips(on: bool) -> void:
	if _tickets == null or not is_instance_valid(_tickets):
		return
	_tickets.visible = on
	var band := _felt_band()
	_tickets.position = band.position + global_position - fx_layer.global_position
	_tickets.size = band.size
	_tickets.rearrange()


func _sweep_slips(hold: float = 0.0) -> void:
	if _tickets != null and is_instance_valid(_tickets):
		_tickets.sweep(_my_seat(), skip or Settings.reduce_motion, 0.0 if skip else hold)
	_tickets = null


## A take of BIG_TAKE or more that no panel has already counted out: bundles on the felt. Returns how long to let it be read.
const BIG_TAKE := 45000

func _fx_big_take(amount: int, bar_id: String, rank_before: int, counted: bool, seq: int) -> float:
	if skip or amount < BIG_TAKE or fx_layer == null or not is_inside_tree() or (nego != null and nego.visible):
		return 0.0
	_sweep_slips()
	var earlier := 0
	for e in shown_state().get("events", []):
		if e["type"] == "MONEY_AWARDED" and _is_me(e["playerId"]) and str(e.get("barId", "")) != "" and int(e.get("seq", 0)) < int(seq):
			earlier = maxi(earlier, int(e["amount"]))
	var best := earlier > 0 and amount > earlier
	var now_rank := _my_shown_rank()
	var note := ""
	if rank_before > now_rank and now_rank > 0:
		note = tr("%d위 → %d위") % [rank_before, now_rank]
	elif best:
		note = tr("오늘 밤 가장 큰 수입")
	var c := CashCount.new()
	c.u = u
	c.z_index = 27
	var band := _felt_band()
	fx_layer.add_child(c)
	c.position = band.position + global_position - fx_layer.global_position
	c.size = band.size
	var from: Vector2 = bar_views[bar_id].global_pot() if bar_views.has(bar_id) else _my_seat()
	c.play(amount, note, from, _my_seat(), counted, Settings.reduce_motion)
	return CashCount.length(amount, counted)


## My place by the money on the table right now (what the player can see, not the engine's next step).
func _my_shown_rank() -> int:
	if human_id == "" or not disp["money"].has(human_id):
		return 0
	var r := 1
	for pid in disp["money"]:
		if pid != human_id and int(disp["money"][pid]) > int(disp["money"][human_id]):
			r += 1
	return r


class BossCounterStamp extends Control:
	const T = preload("res://ui/tokens.gd")
	var u := 1.0
	var headline := "보스 저지!"
	var subline := ""
	var player_won := true
	var progress := 0.0:
		set(v):
			progress = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _draw() -> void:
		if progress <= 0.001:
			return
		var w := size.x
		var h := size.y
		var c := Vector2(w * 0.5, h * 0.44)
		var p := clampf(progress, 0.0, 1.0)
		var al := minf(1.0, p * 2.2)
		var accent: Color = T.GOLD if player_won else T.DANGER

		# Expanding golden shockwave ring & 14 Art Deco starburst rays
		var ring_r := lerpf(40.0 * u, 210.0 * u, p)
		var ring_a := (1.0 - p * 0.72) * 0.75
		draw_arc(c, ring_r, 0.0, TAU, 40, Color(accent, ring_a), maxf(2.0, 4.0 * u * (1.0 - p * 0.5)), true)
		for ri in range(14):
			var ang := float(ri) * (TAU / 14.0) + 0.08
			var r0 := ring_r * 0.65
			var r1 := ring_r * (1.08 + 0.16 * float(ri % 2))
			draw_line(c + Vector2(cos(ang), sin(ang)) * r0, c + Vector2(cos(ang), sin(ang)) * r1, Color(accent, ring_a * 0.7), maxf(1.5, 2.4 * u))

		# Angled crimson-and-gold rubber seal
		var k := lerpf(1.85, 1.0, p)
		draw_set_transform(c, deg_to_rad(-5.5), Vector2(k, k))
		var hf := T.font("display", 800)
		var hp := int(round(46.0 * u))
		var sf := T.font("ui", 700)
		var sp := int(round(16.0 * u))
		var hw := hf.get_string_size(headline, HORIZONTAL_ALIGNMENT_LEFT, -1, hp).x
		var sw := sf.get_string_size(subline, HORIZONTAL_ALIGNMENT_LEFT, -1, sp).x
		var bw := maxf(hw, sw) + 64.0 * u
		var bh := float(hp + sp) + 46.0 * u
		var outer := Rect2(-bw * 0.5, -bh * 0.5, bw, bh)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.10, 0.05, 0.04, 0.94 * al)
		sb.border_color = Color(accent, al)
		sb.set_border_width_all(maxi(3, int(4.0 * u)))
		sb.set_corner_radius_all(int(10.0 * u))
		sb.shadow_color = Color(0, 0, 0, 0.75 * al)
		sb.shadow_size = int(18.0 * u)
		sb.draw(get_canvas_item(), outer)
		draw_rect(outer.grow(-7.0 * u), Color(accent, 0.55 * al), false, maxf(1.2, 1.8 * u))
		draw_string(hf, Vector2(outer.position.x, outer.position.y + 18.0 * u + float(hp) * 0.84), headline, HORIZONTAL_ALIGNMENT_CENTER, outer.size.x, hp, Color(accent, al))
		draw_string(sf, Vector2(outer.position.x, outer.end.y - 16.0 * u), subline, HORIZONTAL_ALIGNMENT_CENTER, outer.size.x, sp, Color("fff4d8", al))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## v34 raid warning (docs/IN_GAME_VISUAL_V32.md §8): the moment the cards land, every venue that got a police card
## lights up red-and-blue until its raid is settled, the music tightens, and if my gambler sits there I am told.
## Presentation only — the raid itself is decided by the engine and plays later in venue order (_ev_razzia).
var _alarmed := {}


func _raise_alarms(played: Array) -> void:
	var raided := {}
	var mine_at := {}
	for pc in played:
		if str(pc.get("type", "")) == "RAZZIA":
			raided[str(pc["barId"])] = true
		elif _is_me(str(pc.get("playerId", ""))):
			mine_at[str(pc["barId"])] = true
	if raided.is_empty():
		return
	for bid in raided:
		if bar_views.has(bid) and is_instance_valid(bar_views[bid]):
			bar_views[bid].alarm = true
			_alarmed[bid] = true
	if skip:
		return
	Audio.tension(true)
	var threatened := ""
	for bid in raided:
		if mine_at.has(bid):
			threatened = bid
	if threatened != "":
		_now_live(func(): return tr("경찰 출동 — 내 도박꾼이 있는 %s!") % T.bar_name(threatened))
		Audio.play_pitched("denied", 0.8, -8.0)
	else:
		_now_live(func(): return tr("경찰 출동 — %d곳") % raided.size())


func _clear_alarm(bid: String) -> void:
	if _alarmed.has(bid):
		_alarmed.erase(bid)
		if bar_views.has(bid) and is_instance_valid(bar_views[bid]):
			bar_views[bid].alarm = false
		if _alarmed.is_empty():
			Audio.tension(false)


func _clear_all_alarms() -> void:
	for bid in _alarmed.keys():
		_clear_alarm(bid)


## v34: a card meeting the felt — a soft ring of disturbed nap spreads and fades where it lands (0.35 s, no input
## blocking). Stronger for the first card of a reveal and for my own card. Off when skipping / reduced motion.
func _felt_ring(at_global: Vector2, strength: float = 1.0) -> void:
	if skip or Settings.reduce_motion or Settings.quality_effective == "BATTERY" or fx_layer == null or not is_instance_valid(fx_layer) or not is_inside_tree():
		return
	var ring := FeltRing.new()
	ring.u = u
	ring.k = strength
	ring.position = at_global - fx_layer.global_position
	fx_layer.add_child(ring)
	var tw := ring.create_tween()
	tw.tween_property(ring, "t", 1.0, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(ring.queue_free)


class FeltRing extends Node2D:
	var u := 1.0
	var k := 1.0
	var t := 0.0:
		set(v):
			t = v
			queue_redraw()

	func _draw() -> void:
		var r := (18.0 + 46.0 * t) * u * (0.7 + 0.3 * k)
		var a := (1.0 - t) * 0.45 * k
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.42))
		draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(0.93, 0.88, 0.75, a), 2.5 * u, true)
		draw_arc(Vector2.ZERO, r * 0.82, 0, TAU, 40, Color(0, 0, 0, a * 0.6), 4.0 * u, true)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

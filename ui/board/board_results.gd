extends "res://ui/board/board_replay.gd"
## Board results:
## - Screen (2) 라운드 정산 (ModalFrame LARGE): balance hero + rank delta, source-icon income table,
##   player standings with in-row relic badges, "테이블 보기" hold peek (LT/Tab), single Primary CTA.
## - Screen (5) 최종 결과 (ModalFrame MEDIUM): single compute_final_assets() valuation (cash + relic = total),
##   tied ranks ("공동 3위"), particle-free gap text, single XP + progress bar, aligned footer buttons.

const Sum = preload("res://ui/game_summary.gd")
const Portrait = preload("res://ui/portrait.gd")


## Accurate 1-line summary separated by income source (venue/duel/raid vs relic) so relic bonuses are
## NEVER misattributed to a venue duel.
func _my_round_note(ev: Dictionary) -> String:
	if human_id == "":
		return ""
	var gained := int(ev["gained"].get(human_id, 0))
	var venue_gain := 0
	var venue_bar := ""
	for a in _round_awards.get(human_id, []):
		var b := str(a.get("bar", ""))
		if b != "" and not bool(a.get("relic", false)):        # relic bonus cash is named separately (no double count)
			venue_gain += int(a["amount"])
			venue_bar = b
	var relic_list: Array = _round_relic_awards.get(human_id, [])
	var relic_gain := 0
	var relic_names: Array = []
	for ra in relic_list:
		relic_gain += int(ra.get("amount", 0))
		var rn := str(ra.get("name", ""))
		if rn != "" and not (rn in relic_names):
			relic_names.append(rn)

	var mine := {}
	for pc in _round_plays:
		if str(pc["playerId"]) == human_id:
			mine = pc
	var bar: String = venue_bar if venue_bar != "" else str(mine.get("barId", ""))
	var bn: String = T.bar_name(bar) if bar != "" else ""
	var zockers := 0
	var razzias := 0
	for pc in _round_plays:
		if str(pc["barId"]) != bar:
			continue
		if str(pc["type"]) == "ZOCKER":
			zockers += 1
		else:
			razzias += 1
	var reason: String = str(_round_reason.get(bar, ""))

	var parts: Array = []
	if venue_gain > 0 and bn != "":
		if reason == "합의 분배" and zockers + razzias >= 2:
			parts.append(tr("%s 합의 분배 (%d명과 나눔) +%s") % [bn, zockers + razzias - 1, T.money(venue_gain)])
		elif reason == "단독 도박꾼":
			parts.append(tr("%s 단독 차지 +%s") % [bn, T.money(venue_gain)])
		elif reason == "단속 보상":
			parts.append(tr("%s 단속 보상 +%s") % [bn, T.money(venue_gain)])
		elif reason == "단속 허탕":
			parts.append(tr("%s 단속 허탕 · 수고비 +%s") % [bn, T.money(venue_gain)])
		elif reason == "결투 결과":
			parts.append(tr("%s 결투 승리 +%s") % [bn, T.money(venue_gain)])
		elif reason == "합의 분배":
			parts.append(tr("%s 합의 분배 +%s") % [bn, T.money(venue_gain)])
		else:
			parts.append("%s +%s" % [bn, T.money(venue_gain)])
	elif relic_gain <= 0 and bn != "":
		if str(mine.get("type", "")) == "ZOCKER" and razzias > 0:
			parts.append(tr("%s에서 단속으로 쫓겨남 (경찰 %d장)") % [bn, razzias])
		elif reason == "결투 결과":
			# Say who took the pot: knowing why you lost is what makes "one more game" feel fair
			var w := _bar_taker(bar)
			if w["pid"] != "":
				parts.append(tr("%s 결투 패배 · %s %s 차지") % [bn, T.display_name(names, w["pid"]), T.money(int(w["amount"]))])
			else:
				parts.append(tr("%s 결투에서 패배") % bn)
		elif reason == "합의 분배":
			parts.append(tr("%s 합의에서 내 몫 없음") % bn)
		elif reason == "":
			parts.append(tr("%s 판돈 이월") % bn)
		else:
			parts.append(tr("%s에서 수입 없음") % bn)

	if relic_gain > 0:
		var r_lbl := ", ".join(relic_names) if not relic_names.is_empty() else tr("유물 보너스")
		parts.append(tr("%s 보너스 +%s") % [r_lbl, T.money(relic_gain)])

	if parts.is_empty() and gained > 0:
		parts.append(tr("이번 라운드 +%s") % T.money(gained))
	return "  ·  ".join(parts)


## v40: a round without money used to say what happened but never why, so losing taught nothing. One sentence from public
## facts only: what went on at my venue, then (only when I really held a card for it) the venue nobody went to.
func _look_back(ev: Dictionary) -> String:
	var mine := {}
	for pc in _round_plays:
		if str(pc["playerId"]) == human_id:
			mine = pc
	if mine.is_empty():
		return ""
	var bar := str(mine.get("barId", ""))
	var here := {"ZOCKER": 0, "RAZZIA": 0}
	var crowd := {}
	for pc in _round_plays:
		var b := str(pc["barId"])
		if b == bar:
			here[str(pc["type"])] = int(here.get(str(pc["type"]), 0)) + 1
		elif str(pc["type"]) == "ZOCKER":
			crowd[b] = int(crowd.get(b, 0)) + 1
	var raid_card := str(mine.get("type", "")) == "RAZZIA"
	var why := ""
	if raid_card and int(here["ZOCKER"]) == 0:
		var busiest := ""
		for b in crowd:
			if busiest == "" or int(crowd[b]) > int(crowd[busiest]):
				busiest = b
		why = (tr("도박꾼은 %s에 있었어요 (%d명)") % [T.bar_name(busiest), int(crowd[busiest])]) if busiest != "" else tr("이번엔 도박꾼이 거의 없었어요")
	elif int(ev.get("gained", {}).get(human_id, 0)) > 0:
		return ""
	elif not raid_card and int(here["RAZZIA"]) > 0:
		why = tr("판돈이 가장 큰 술집엔 경찰도 자주 와요") if bar == _round_top_bar else tr("이번엔 운이 나빴어요. 경찰이 잘 안 오는 자리였어요")
	elif not _my_duel.is_empty() and not bool(_my_duel["won"]):
		var pct := int(round(float(_my_duel["chance"]) * 100.0))
		why = (tr("승률 %d%% 결투였어요. 선택은 옳았고 주사위가 졌어요") % pct) if pct >= 55 else (tr("승률 %d%% 결투였어요. 제안을 받는 쪽이 나았을 수 있어요") % pct)
	elif int(here["ZOCKER"]) + int(here["RAZZIA"]) >= 3:
		why = tr("한 술집에 %d명이 몰렸어요") % (int(here["ZOCKER"]) + int(here["RAZZIA"]))
	var best := ""
	var best_m := 0
	for hv in hand_views:
		if not is_instance_valid(hv) or str(hv.card.get("type", "")) != "ZOCKER":
			continue
		var b := str(hv.card.get("barId", ""))
		var taken := false
		for pc in _round_plays:
			taken = taken or str(pc["barId"]) == b
		var m := int(disp.get("bar_money", {}).get(b, 0))
		if not taken and m > best_m:
			best_m = m
			best = b
	if best != "":
		var alt := tr("빈 술집: %s %s (내 손에 카드가 있었어요)") % [T.bar_name(best), T.money(best_m)]
		why = alt if why == "" else why + "  ·  " + alt
	return why


## Who took the most money at `bar` this round (another player): {"pid", "amount"}.
func _bar_taker(bar: String) -> Dictionary:
	var best := {"pid": "", "amount": 0}
	for pid in _round_awards:
		if str(pid) == human_id:
			continue
		var sum := 0
		for a in _round_awards[pid]:
			if str(a.get("bar", "")) == bar and not bool(a.get("relic", false)):
				sum += int(a.get("amount", 0))
		if sum > int(best["amount"]):
			best = {"pid": str(pid), "amount": sum}
	return best


func _ev_round_ended(ev: Dictionary) -> void:
	_clear_all_alarms()
	Audio.play("round_end")
	_between_rounds = true
	if combo_meter != null and is_instance_valid(combo_meter):
		combo_meter.end_round(int(ev.get("gained", {}).get(human_id, 0)))
	_clear_highlights()
	_set_felt("")
	dim.visible = false
	for pid in ev["money"]:
		_set_player_money(pid, int(ev["money"][pid]), 0.0)
	_show_rank_shifts()
	var prev_leader := _leader_id
	if Settings.nonstop_tempo and not bool(ev.get("finalRound", false)) and tutorial == null and not bot.is_valid():
		var note := _my_round_note(ev)
		if note != "":
			_toast("%s · %s" % [T.round_label(int(ev.get("round", disp.get("round", 1)))), note], 2.5)
		await _wait(0.65)
	else:
		await _show_round_result(ev)
	if RelicManager.is_relic_mode(state) and not bool(ev.get("finalRound", false)) and not bot.is_valid():
		await _open_black_market(ev)
	var best := ""
	var best_m := -1
	var tie := false
	for pid in ev["money"]:
		var m := int(ev["money"][pid])
		if m > best_m:
			best_m = m
			best = str(pid)
			tie = false
		elif m == best_m:
			tie = true
	_leader_id = "" if tie else best
	if _alive and _leader_id == human_id and prev_leader != human_id and prev_leader != "" and int(ev.get("round", 0)) >= 3 \
			and not bool(disp.get("final", false)) and _mid_scene_ok():
		for pl in _ai_players():
			if str(pl["id"]) == prev_leader:
				await _mid_scene("lead", {"actor": pl})


func _player_rank_in(money_map: Dictionary, pid: String) -> int:
	var mine := int(money_map.get(pid, 0))
	var higher := 0
	for k in money_map:
		if int(money_map[k]) > mine:
			higher += 1
	return higher + 1


func _make_avatar(pid: String, sz: int) -> Control:
	var pers := ""
	for p in state.get("players", []):
		if str(p["id"]) == pid:
			pers = str(p.get("personality", "")) if p.get("personality", null) != null else ""
			break
	if _is_me(pid) or pers == "":
		return W.monogram_badge(_nm(pid), sz)
	var face := Portrait.new()
	face.personality = pers
	face.character = _nm(pid)
	face.custom_minimum_size = Vector2(sz, sz)
	return face


## Screen (2) 라운드 정산 — ModalFrame (LARGE)
func _show_round_result(ev: Dictionary) -> void:
	var raw_rank: Array = []
	var prev_money := {}
	for p in state["players"]:
		var pid: String = str(p["id"])
		var m_now := int(ev["money"].get(pid, 0))
		var g_now := int(ev["gained"].get(pid, 0))
		prev_money[pid] = m_now - g_now
		raw_rank.append({"playerId": pid, "money": m_now})
	raw_rank.sort_custom(func(a, b): return int(a["money"]) > int(b["money"]))
	var ranked := Sum.compute_rankings(raw_rank)

	# Consistency audit
	var sums := {}
	for pid in _round_awards:
		for a in _round_awards[pid]:
			sums[pid] = int(sums.get(pid, 0)) + int(a["amount"])
	for r in ranked:
		var pid: String = str(r["playerId"])
		if int(sums.get(pid, 0)) != int(ev["gained"].get(pid, 0)):
			settle_mismatch += 1
			printerr("SETTLEMENT MISMATCH ", pid, " ", sums.get(pid, 0), " vs ", ev["gained"].get(pid, 0))

	var sc := u * Settings.ui_scale
	var frame := ModalFrame.create(ModalFrame.SizePreset.LARGE, false, false)
	modal_layer.add_child(frame)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	var last_round := bool(ev.get("finalRound", false))
	frame.configure(tr("라운드 %d 정산") % int(ev["round"]), "", u)
	frame.body_box.add_theme_constant_override("separation", int(round(10.0 * sc)))

	# v41: three questions, in the order a player asks them: how did I do -> what happened at each venue -> where do I stand
	var hero_counter: Label = null
	var my_before := 0
	var my_after := 0
	if human_id != "":
		my_after = int(ev["money"].get(human_id, 0))
		my_before = my_after - int(ev["gained"].get(human_id, 0))
		var r_now := _player_rank_in(ev["money"], human_id)
		# before round 1 everyone shares first place at $0: no arrows, nobody "fell"
		var hero := _round_hero(ev, my_after, _player_rank_in(prev_money, human_id) if int(ev["round"]) > 1 else r_now, r_now, sc)
		hero_counter = hero.get_meta("counter")
		frame.body_box.add_child(hero)

	var cols: BoxContainer = HBoxContainer.new() if landscape else VBoxContainer.new()
	cols.add_theme_constant_override("separation", int(round(16.0 * sc)))
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.body_box.add_child(cols)

	var left_vb := VBoxContainer.new()
	left_vb.name = "VenueResults"
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.size_flags_stretch_ratio = 6.0
	left_vb.add_theme_constant_override("separation", int(round(4.0 * sc)))
	cols.add_child(left_vb)
	left_vb.add_child(W.label(tr("술집마다 무슨 일이 있었나"), int(round(maxf(13.0, 15.0 * sc))), T.GOLD, "display", HORIZONTAL_ALIGNMENT_LEFT, 800))
	for id in bar_order:
		left_vb.add_child(_venue_row(id, sc))
	var relic_row := _relic_row(ranked, sc)
	if relic_row != null:
		left_vb.add_child(relic_row)

	var right_vb := VBoxContainer.new()
	right_vb.name = "Standings"
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_stretch_ratio = 5.0
	right_vb.add_theme_constant_override("separation", int(round((4.0 if ranked.size() <= 6 else 2.0) * sc)))
	cols.add_child(right_vb)
	right_vb.add_child(W.label(tr("지금 순위"), int(round(maxf(13.0, 15.0 * sc))), T.GOLD, "display", HORIZONTAL_ALIGNMENT_LEFT, 800))
	var top_money := 1
	for r in ranked:
		top_money = maxi(top_money, int(r["money"]))
	for r in ranked:
		var pid := str(r["playerId"])
		right_vb.add_child(_standing_row(r, int(ev["gained"].get(pid, 0)), _player_rank_in(prev_money, pid) if int(ev["round"]) > 1 else int(r["rank"]), top_money, sc))

	# --- Footer: Secondary "테이블 보기 [Tab]" (input prompt INSIDE button) + Single Primary CTA (right) ---
	var peek_btn := W.button(tr("테이블 보기"), "secondary", int(round(maxf(13.0, 14.0 * sc))), Vector2(160.0 * sc, 46.0))
	InputPrompt.bind_button(peek_btn, tr("테이블 보기"), "peek")
	peek_btn.button_down.connect(func(): frame.set_peek_hidden(true))
	peek_btn.button_up.connect(func(): frame.set_peek_hidden(false))
	frame.footer_left.add_child(peek_btn)
	_peek_frame = frame

	var is_relic: bool = RelicManager.is_relic_mode(state) and not bool(ev.get("finalRound", false))
	var btn_txt := tr("최종 결과 →") if last_round else (tr("암시장 방문 →") if is_relic else tr("다음 라운드로 →"))
	var btn := W.button(btn_txt, "primary", int(round(maxf(16.0, 17.0 * sc))), Vector2(210.0 * sc, 48.0))
	frame.footer_right.add_child(btn)
	frame.refresh_layout()

	# Balance count-up animation (skipped under reduce_motion / skip)
	if hero_counter != null and my_after > my_before and not skip and not Settings.reduce_motion and not bot.is_valid():
		var tw := create_tween()
		tw.tween_method(func(v: float):
			if is_instance_valid(hero_counter):
				hero_counter.text = "+" + T.money(int(round(v))),
			0.0, float(my_after - my_before), Settings.dur(0.45)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	result_board_shown.emit()
	Audio.reading(true)
	if bot.is_valid():
		btn.grab_focus()
		for _i in range(4):
			await get_tree().process_frame
	else:
		W.arm_focus(btn, 0.45)
		await btn.pressed
	Audio.reading(false)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peek_frame = null
	frame.queue_free()


## My round in one band: what I did, how much it brought (the biggest thing on the sheet), my place, and the look-back line.
func _round_hero(ev: Dictionary, my_after: int, r_before: int, r_after: int, sc: float) -> Control:
	var gain := int(ev["gained"].get(human_id, 0))
	var p := PanelContainer.new()
	p.name = "RoundHero"
	var sb := W.sb(T.WALNUT_HI, Color(T.GOLD if gain > 0 else T.BRASS, 0.8 if gain > 0 else 0.45), 2 if gain > 0 else 1, 8, Vector4(18, 10, 18, 10) * sc)
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(round(6.0 * sc)))
	p.add_child(v)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(round(20.0 * sc)))
	v.add_child(hb)
	var amt := W.label(("+" + T.money(gain)) if gain > 0 else "$0", int(round(maxf(26.0, 38.0 * sc))), T.GOLD if gain > 0 else T.WARM_GRAY, "money", HORIZONTAL_ALIGNMENT_LEFT, 800)
	amt.custom_minimum_size = Vector2(170.0 * sc, 0)
	hb.add_child(amt)
	p.set_meta("counter", amt)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mid.add_theme_constant_override("separation", int(round(2.0 * sc)))
	hb.add_child(mid)
	var note := _my_round_note(ev)
	if gain > 0:                       # the sum already stands beside it, large
		note = note.trim_suffix(" +" + T.money(gain)).trim_suffix(" ·")
	var what := W.label(note, int(round(maxf(14.0, 17.0 * sc))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(what)
	var sub := HBoxContainer.new()
	sub.add_theme_constant_override("separation", int(round(12.0 * sc)))
	sub.add_child(W.label(tr("내 돈 %s") % T.money(my_after), int(round(maxf(13.0, 14.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))
	if combo_meter != null and is_instance_valid(combo_meter) and int(combo_meter.combo) >= 1:
		var cb := W.label(combo_meter.title(), int(round(maxf(13.0, 14.0 * sc))), combo_meter.tier_color(), "title", HORIZONTAL_ALIGNMENT_LEFT, 800)
		if not combo_meter.momentum:
			cb.tooltip_text = tr("%d라운드 유지") % int(combo_meter.streak)
		sub.add_child(cb)
	mid.add_child(sub)
	# my place: a brass plaque, with the way it moved in a word and an arrow
	var plaque := PanelContainer.new()
	plaque.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	plaque.add_theme_stylebox_override("panel", W.sb(T.WALNUT_DEEP, Color(T.BRASS, 0.8), 1, 4, Vector4(16, 4, 16, 6) * sc))
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 0)
	plaque.add_child(pv)
	pv.add_child(W.label(tr("%d위") % r_after, int(round(maxf(18.0, 24.0 * sc))), T.GOLD if r_after == 1 else T.TEXT, "display", HORIZONTAL_ALIGNMENT_CENTER, 800))
	var move := tr("첫 라운드") if int(ev.get("round", 0)) <= 1 else tr("그대로")
	var mcol := T.TEXT_DIM
	if r_after < r_before:
		move = tr("▲ %d계단") % (r_before - r_after)
		mcol = T.OK
	elif r_after > r_before:
		move = tr("▼ %d계단") % (r_after - r_before)
		mcol = T.DANGER
	pv.add_child(W.label(move, int(round(maxf(12.0, 12.0 * sc))), mcol, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
	hb.add_child(plaque)
	var back := _look_back(ev)
	if back != "":
		v.add_child(W.rule(sc, 1))
		var lb_row := HBoxContainer.new()
		lb_row.add_theme_constant_override("separation", int(round(10.0 * sc)))
		var tag := PanelContainer.new()
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tag.add_theme_stylebox_override("panel", W.sb(T.GOLD, T.GOLD, 0, 4, Vector4(7, 1, 7, 1) * sc))
		tag.add_child(W.label(tr("돌아보기"), int(round(maxf(12.0, 12.0 * sc))), T.INK, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
		lb_row.add_child(tag)
		var lb := W.label(back, int(round(maxf(13.0, 14.0 * sc))), T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		lb.name = "LookBack"
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb_row.add_child(lb)
		v.add_child(lb_row)
	return p


## One venue, one line, in the order they lie on the table: its name in its colour, how it ended, everyone who went there
## (who got money in full colour with the sum, who did not dimmed). An empty venue says what is still lying there.
func _venue_row(id: String, sc: float) -> Control:
	var here: Array = []
	var mine := false
	for pc in _round_plays:
		if str(pc["barId"]) == id:
			here.append(pc)
			mine = mine or _is_me(str(pc["playerId"]))
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 38.0 * sc)
	var col: Color = T.bar_color(id)
	var sb := W.sb(Color(T.WALNUT_HI, 0.9) if mine else Color(T.WALNUT_DEEP, 0.65), Color(T.GOLD, 0.75) if mine else Color(T.BRASS, 0.16), 1, 5, Vector4(10, 3, 10, 3) * sc)
	sb.border_width_left = int(maxf(3.0, 4.0 * sc))
	if not mine:
		sb.border_color = Color(col, 0.55)
		sb.border_width_top = 0
		sb.border_width_right = 0
		sb.border_width_bottom = 0
	row.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(round(8.0 * sc)))
	row.add_child(hb)
	var ico := T.venue_icon(id)
	if ico != null:
		hb.add_child(W.icon_rect(ico, Vector2(16.0 * sc, 16.0 * sc), col.lightened(0.25)))
	var nm := AutoFitLabel.new()
	nm.custom_minimum_size = Vector2(124.0 * sc, 0)
	nm.preferred_px = int(round(maxf(12.0, 13.0 * sc)))
	nm.min_px = 11
	nm.font_weight = 800
	nm.add_theme_color_override("font_color", col.lightened(0.35) if not here.is_empty() else T.TEXT_DIM)
	nm.set_fit_text(T.bar_name(id))
	hb.add_child(nm)
	var left := int(disp.get("bar_money", {}).get(id, 0))
	var verdict: Array = {"단독 도박꾼": ["단독 차지", T.GOLD], "단속 보상": ["단속 성공", T.POLICE_BLUE.lightened(0.35)], "합의 분배": ["합의", T.OK],
		"결투 결과": ["결투", T.WINE_LIGHT], "단속 허탕": ["단속 허탕", T.WARM_GRAY]}.get(str(_round_reason.get(id, "")), ["빈 술집" if here.is_empty() else "그대로", T.WARM_GRAY])
	var chip := PanelContainer.new()
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.custom_minimum_size = Vector2(74.0 * sc, 0)
	var ccol: Color = verdict[1]
	chip.add_theme_stylebox_override("panel", W.sb(Color(ccol, 0.13), Color(ccol, 0.7), 1, 4, Vector4(6, 1, 6, 1) * sc))
	chip.add_child(W.label(tr(str(verdict[0])), int(round(maxf(12.0, 12.0 * sc))), ccol, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800))
	hb.add_child(chip)
	var who := HFlowContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_theme_constant_override("h_separation", int(round(10.0 * sc)))
	who.add_theme_constant_override("v_separation", 1)
	hb.add_child(who)
	if here.is_empty():
		who.add_child(W.label((tr("%s 남아 있어요") % T.money(left)) if left > 0 else tr("돈 없음"), int(round(maxf(12.0, 13.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600))
		return row
	var got := {}
	for pc in here:
		var pid := str(pc["playerId"])
		var sum := 0
		for a in _round_awards.get(pid, []):
			if str(a.get("bar", "")) == id and not bool(a.get("relic", false)):
				sum += int(a["amount"])
		got[pid] = sum
	here.sort_custom(func(a, b): return int(got[str(a["playerId"])]) > int(got[str(b["playerId"])]))
	for pc in here:
		who.add_child(_who_got(str(pc["playerId"]), int(got[str(pc["playerId"])]), sc))
	return row


func _who_got(pid: String, amount: int, sc: float, note: String = "") -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(round(4.0 * sc)))
	hb.add_child(_make_avatar(pid, int(round(22.0 * sc))))
	var col := PlayerColor.for_player(pid, state["players"], human_id)
	hb.add_child(W.label(_nm(pid), int(round(maxf(12.0, 13.0 * sc))), col if amount > 0 else T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800 if amount > 0 else 600))
	if amount > 0:
		hb.add_child(W.label("+" + T.money(amount), int(round(maxf(13.0, 15.0 * sc))), T.GOLD if _is_me(pid) else T.TEXT, "money", HORIZONTAL_ALIGNMENT_LEFT, 800))
	else:
		hb.modulate = Color(1, 1, 1, 0.55)
	if note != "":
		hb.tooltip_text = note
	return hb


## cash the relics brought this round, one line for everybody (null = none)
func _relic_row(ranked: Array, sc: float) -> Control:
	var who := HFlowContainer.new()
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.add_theme_constant_override("h_separation", int(round(10.0 * sc)))
	var any := false
	for r in ranked:
		var pid := str(r["playerId"])
		var sum := 0
		var nms: Array = []
		for ra in _round_relic_awards.get(pid, []):
			sum += int(ra.get("amount", 0))
			nms.append(str(ra.get("name", tr("유물 보너스"))))
		if sum > 0:
			any = true
			who.add_child(_who_got(pid, sum, sc, ", ".join(nms)))
	if not any:
		who.queue_free()
		return null
	var row := PanelContainer.new()
	row.name = "RelicRow"
	var sb := W.sb(Color(T.WALNUT_DEEP, 0.65), Color(T.GOLD, 0.55), 0, 5, Vector4(10, 3, 10, 3) * sc)
	sb.border_width_left = int(maxf(3.0, 4.0 * sc))
	row.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(round(8.0 * sc)))
	row.add_child(hb)
	hb.add_child(W.icon_rect(T.system_icon("src_relic"), Vector2(16.0 * sc, 16.0 * sc), T.GOLD))
	hb.add_child(W.label(tr("유물 보너스"), int(round(maxf(12.0, 13.0 * sc))), T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
	hb.add_child(who)
	return row


## A place at the table: rank and how it moved, face, name, this round, total; the bar behind is the share of the leader's money.
func _standing_row(r: Dictionary, gained: int, was: int, top_money: int, sc: float) -> Control:
	var pid := str(r["playerId"])
	var me := _is_me(pid)
	var rank := int(r["rank"])
	var ink := PlayerColor.for_player(pid, state["players"], human_id)
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(0, (38.0 if state["players"].size() <= 6 else 32.0) * sc)
	row.add_theme_stylebox_override("panel", W.sb(Color(T.WALNUT_HI, 0.9) if me else Color(T.WALNUT_DEEP, 0.65), Color(T.GOLD, 0.75) if me else Color(0, 0, 0, 0), 1 if me else 0, 5, Vector4(8, 3, 10, 3) * sc))
	var share := clampf(float(int(r["money"])) / float(top_money), 0.0, 1.0)
	row.draw.connect(func():
		var h := maxf(3.0, 3.0 * sc)
		row.draw_rect(Rect2(2.0, row.size.y - h - 1.0, (row.size.x - 4.0) * share, h), Color(ink, 0.75)))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", int(round(8.0 * sc)))
	row.add_child(hb)
	var rk := W.label((tr("공동 %d위") if bool(r["tied"]) else tr("%d위")) % rank, int(round(maxf(12.0, 14.0 * sc))), T.GOLD if rank == 1 else T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	rk.custom_minimum_size = Vector2(54.0 * sc, 0)
	hb.add_child(rk)
	var mv := W.label("▲" if rank < was else ("▼" if rank > was else ""), int(round(maxf(11.0, 12.0 * sc))), T.OK if rank < was else T.DANGER, "ui", HORIZONTAL_ALIGNMENT_CENTER, 800)
	mv.custom_minimum_size = Vector2(14.0 * sc, 0)
	hb.add_child(mv)
	hb.add_child(_make_avatar(pid, int(round(26.0 * sc))))
	var nm := AutoFitLabel.new()
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.preferred_px = int(round(maxf(13.0, 15.0 * sc)))
	nm.min_px = 12
	nm.font_weight = 800
	nm.add_theme_color_override("font_color", ink)
	nm.set_fit_text(_nm(pid) + _me_tag(pid))
	hb.add_child(nm)
	var g := W.label(("+" + T.money(gained)) if gained > 0 else "—", int(round(maxf(12.0, 13.0 * sc))), T.OK if gained > 0 else T.WARM_GRAY, "money", HORIZONTAL_ALIGNMENT_RIGHT, 700)
	hb.add_child(g)
	var ml := MoneyLabel.new()
	ml.custom_minimum_size = Vector2(98.0 * sc, 0)
	ml.preferred_px = int(round(maxf(15.0, 17.0 * sc)))
	ml.min_px = 12
	ml.set_money_value(int(r["money"]), MoneyLabel.Role.ACCENT if me else MoneyLabel.Role.BALANCE, false, false)
	hb.add_child(ml)
	return row


func _open_black_market(_ev: Dictionary) -> void:
	if not _alive:
		return
	var BlackMarketPanel = preload("res://ui/board/black_market_panel.gd")
	var shop = BlackMarketPanel.new()
	var m_before: int = RelicManager.get_player_money(state, human_id) if human_id != "" else 0
	modal_layer.add_child(shop)
	shop.setup(state, human_id, u, landscape)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	Audio.play("menu")
	await shop.closed
	modal_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shop.queue_free()
	if human_id != "":
		# v45: only what I did in the market. The live purse already holds next round's opening income (Golden Scale, Swiss
		# account, a headline tax), and those events are still to come: copying it here showed that money twice.
		_set_player_money(human_id, int(disp["money"].get(human_id, 0)) + RelicManager.get_player_money(state, human_id) - m_before, 0.0)
		_shown_take_mine()
		var v_now := Eng.get_public_view(state, human_id)
		if v_now.has("hand") and v_now["hand"] is Array:
			_set_hand(v_now["hand"], false)
	_sync_momentum()
	_update_hud()
	_update_relic_tray()


## Screen (5) 최종 결과 — ModalFrame (MEDIUM)
func _ev_game_ended(ev: Dictionary) -> void:
	Audio.cue("menu")
	_coach_hide()
	# Sync HUD money with the SINGLE final-asset calculator so Result Modal == HUD == Chart == Summary!
	var unified_ranking: Array = []
	for p in state["players"]:
		var pid: String = str(p["id"])
		var assets := RelicManager.compute_final_assets(state, pid)
		var tot := int(assets["total"])
		_set_player_money(pid, tot, 0.0)
		unified_ranking.append({"playerId": pid, "money": tot})
	unified_ranking.sort_custom(func(a, b): return int(a["money"]) > int(b["money"]))
	var ranked := Sum.compute_rankings(unified_ranking)

	var winners: Array = ev["winnerIds"]
	var i_won := human_id in winners
	var shared_win := winners.size() > 1 and i_won
	Audio.play("win" if i_won else "game_end")
	await _play_scene("end", {"winnerIds": winners})

	new_achievements = []
	var meta_res: Dictionary = {}
	if autosave_enabled:
		meta_res = Records.record_game(state, human_id, combo_meter.game_best if (combo_meter != null and is_instance_valid(combo_meter) and not combo_meter.momentum) else 0)
		new_achievements = meta_res.get("new", [])
		# v16: one anonymous, device-only line for the play log (ui/playlog.gd)
		preload("res://ui/playlog.gd").record(state, human_id, int((Time.get_ticks_msec() - _session_ms) / 1000), _resumed_session)
	_set_felt("end")
	_now("")

	var sc := u * Settings.ui_scale
	var frame := ModalFrame.create(ModalFrame.SizePreset.MEDIUM, false, false)
	modal_layer.add_child(frame)
	modal_layer.mouse_filter = Control.MOUSE_FILTER_STOP

	# Compute human rank + particle-free gap sentence first so Header displays clear Win / Loss / Rank title
	var my_rank := 1
	var gap_text := ""
	if human_id != "" and ranked.size() >= 2:
		var my_entry: Dictionary = ranked[0]
		for r in ranked:
			if str(r["playerId"]) == human_id:
				my_entry = r
				break
		my_rank = int(my_entry["rank"])
		if my_rank == 1:
			if shared_win:
				gap_text = tr("가진 돈이 같아 공동 1위예요!")
			else:
				var r2: Dictionary = ranked[1]
				var diff := int(my_entry["money"]) - int(r2["money"])
				gap_text = tr("2위 %s보다 %s 앞서 승리!") % [_nm(r2["playerId"]), T.money(diff)]
		else:
			var r1: Dictionary = ranked[0]
			var diff := int(r1["money"]) - int(my_entry["money"])
			gap_text = tr("1위 %s보다 %s 뒤처짐") % [_nm(r1["playerId"]), T.money(diff)]

	var title_txt := tr("공동 1위!") if shared_win else (tr("승리!") if i_won else (tr("%d위 · 아쉬운 패배") % my_rank))
	var sub_txt := tr("%d라운드 · 최종 정산") % int(state["round"])
	if gap_text != "":
		sub_txt += "  ·  " + gap_text
	# the game's best combo, and a record line when it beats every earlier game (classic and relic runs alike)
	var g_best: int = combo_meter.game_best if (combo_meter != null and is_instance_valid(combo_meter)) else 0
	if g_best >= 2:
		sub_txt += "  ·  " + ((tr("최고 기세 %d") if combo_meter.momentum else tr("최고 콤보 ×%d")) % g_best)
		if bool(meta_res.get("combo_record", false)):
			sub_txt += " " + tr("신기록!")
			Audio.play_pitched("achieve", 1.12, 0.0)
	frame.configure(title_txt, sub_txt, u)

	if i_won:
		var news := PanelContainer.new()
		news.add_theme_stylebox_override("panel", W.sb(Color("221b0e"), T.GOLD, 1, 6, Vector4(14, 10, 14, 10)))
		var nv := VBoxContainer.new()
		nv.add_theme_constant_override("separation", 4)
		news.add_child(nv)
		var front_hl := W.label(KoreanWrap.wrap_text(tr("%s, 시카고 밤거리를 장악하다") % _nm(human_id)), int(round(maxf(17.0, 19.0 * sc))), T.GOLD, "display", HORIZONTAL_ALIGNMENT_CENTER, 800)
		front_hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nv.add_child(front_hl)
		frame.body_box.add_child(news)
	else:
		# Calm, readable loss panel with next-game tip
		var loss_box := PanelContainer.new()
		loss_box.add_theme_stylebox_override("panel", W.sb(Color("15171c"), Color("4a5568"), 1, 6, Vector4(14, 10, 14, 10)))
		var lv := VBoxContainer.new()
		lv.add_theme_constant_override("separation", 4)
		loss_box.add_child(lv)
		var tip := W.label(KoreanWrap.wrap_text(tr("팁: 판돈이 큰 술집에 경찰 단속을 노리거나, 초반에 연줄 유물로 이자를 키워 보세요.")), int(round(maxf(13.0, 13.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lv.add_child(tip)
		frame.body_box.add_child(loss_box)

	# My Final Asset Breakdown: Cash + Relic Valuation (cream balance color, NEVER green!) = Final Total
	if human_id != "":
		var my_assets := RelicManager.compute_final_assets(state, human_id)
		var asset_box := PanelContainer.new()
		asset_box.add_theme_stylebox_override("panel", W.sb(Color("161411"), T.FRAME_MUTED, 1, 6, Vector4(14, 8, 14, 8)))
		var arow := HBoxContainer.new()
		arow.alignment = BoxContainer.ALIGNMENT_CENTER
		arow.add_theme_constant_override("separation", 12)
		asset_box.add_child(arow)
		arow.add_child(W.label(tr("현금 %s") % T.money(int(my_assets["cash"])), int(round(maxf(13.0, 14.0 * sc))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600))
		if int(my_assets["relic_value"]) > 0 or RelicManager.is_relic_mode(state):
			arow.add_child(W.label("+", int(round(maxf(13.0, 14.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
			arow.add_child(W.label(tr("유물 평가액 %s") % T.money(int(my_assets["relic_value"])), int(round(maxf(13.0, 14.0 * sc))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
		arow.add_child(W.label("=", int(round(maxf(14.0, 15.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700))
		var tot_ml := MoneyLabel.new()
		tot_ml.preferred_px = int(round(maxf(18.0, 20.0 * sc)))
		tot_ml.min_px = 14
		tot_ml.set_money_value(int(my_assets["total"]), MoneyLabel.Role.ACCENT, false, false)
		arow.add_child(tot_ml)
		frame.body_box.add_child(asset_box)

	# Ranking Table: [순위 | 아바타 | 플레이어 | 최종 자산] with tied rank labels ("공동 3위")
	var tbl := VBoxContainer.new()
	tbl.add_theme_constant_override("separation", 5)
	frame.body_box.add_child(tbl)
	for r in ranked:
		var pid := str(r["playerId"])
		var is_first := int(r["rank"]) == 1
		var is_me := _is_me(pid)
		var row_box := PanelContainer.new()
		row_box.add_theme_stylebox_override("panel", W.sb(Color("231d12") if is_me else Color("151311"), Color(T.GOLD, 0.55) if is_me else Color(0, 0, 0, 0), 1 if is_me else 0, 4, Vector4(10, 5, 10, 5)))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		row_box.add_child(hb)

		var rk_txt := (tr("공동 %d위") if bool(r["tied"]) else tr("%d위")) % int(r["rank"])
		var rl := W.label(rk_txt, int(round(maxf(13.0, 15.0 * sc))), T.GOLD if is_first else T.TEXT_DIM, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
		rl.custom_minimum_size = Vector2(64.0 * sc, 0)
		hb.add_child(rl)

		hb.add_child(_make_avatar(pid, int(round(30.0 * sc))))

		var nm := AutoFitLabel.new()
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.preferred_px = int(round(maxf(15.0, 17.0 * sc)))
		nm.min_px = 12
		nm.add_theme_color_override("font_color", PlayerColor.for_player(pid, state["players"], human_id))
		nm.set_fit_text(_nm(pid) + _me_tag(pid))
		hb.add_child(nm)

		var ml := MoneyLabel.new()
		ml.custom_minimum_size = Vector2(120.0 * sc, 0)
		ml.preferred_px = int(round(maxf(16.0, 19.0 * sc)))
		ml.min_px = 13
		ml.set_money_value(int(r["money"]), MoneyLabel.Role.ACCENT if is_first else MoneyLabel.Role.BALANCE, false, false)
		hb.add_child(ml)
		tbl.add_child(row_box)

	# XP & Rank Progress (rendered ONCE as a non-button info strip + ProgressBar!)
	if not meta_res.is_empty() and bool(meta_res.get("recorded", false)):
		var r_now := Records.load_records()
		var cur_xp := int(r_now.get("xp", 0))
		var rk_now := Records.rank_info(cur_xp)
		var xp_row := VBoxContainer.new()
		xp_row.add_theme_constant_override("separation", 4)
		var m_parts: Array = ["+%d XP" % int(meta_res.get("xp_gain", 0)), str(rk_now["title_en" if Settings.language == "en" else "title_ko"])]
		if bool(meta_res.get("rank_up", false)):
			m_parts.append(tr("계급 승급!"))
		if int(meta_res.get("ascension_unlocked", -1)) > 0:
			m_parts.append(tr("열기 Lv.%d 해금!") % int(meta_res["ascension_unlocked"]))
		if bool(meta_res.get("daily_pb", false)):
			m_parts.append(tr("오늘의 시드 신기록!"))
		var xp_lbl := W.label("  ·  ".join(m_parts), int(round(maxf(13.0, 14.0 * sc))), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
		xp_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		xp_row.add_child(xp_lbl)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 10.0)
		bar.show_percentage = false
		var nxt_xp := int(rk_now.get("next_xp", cur_xp + 100))
		var cur_floor := int(rk_now.get("min_xp", 0))
		bar.min_value = float(cur_floor)
		bar.max_value = float(maxi(cur_floor + 1, nxt_xp))
		bar.value = float(clampi(cur_xp, cur_floor, maxi(cur_floor + 1, nxt_xp)))
		xp_row.add_child(bar)
		frame.body_box.add_child(xp_row)

	if not new_achievements.is_empty():
		var ach := VBoxContainer.new()
		ach.add_theme_constant_override("separation", 2)
		ach.add_child(W.label(tr("새 업적 달성!"), int(round(maxf(15.0, 16.0 * sc))), T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800))
		for id in new_achievements:
			var ach_lbl := W.label(KoreanWrap.wrap_text("%s — %s" % [tr(Records.ACHIEVEMENTS[id][0]), tr(Records.ACHIEVEMENTS[id][1])]), int(round(maxf(13.0, 14.0 * sc))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
			ach_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ach.add_child(ach_lbl)
		frame.body_box.add_child(ach)
		get_tree().create_timer(1.0, true, false, true).timeout.connect(func(): Audio.play("achieve"))

	# v30: the result card — a picture of this game to post (ui/share_card.gd); one press saves it as a PNG
	if human_id != "":
		var share_row := VBoxContainer.new()
		share_row.add_theme_constant_override("separation", 4)
		var share_btn := W.button(tr("결과 카드 저장"), "secondary", int(round(maxf(14.0, 15.0 * sc))), Vector2(220.0 * sc, 44.0))
		share_btn.name = "ShareButton"
		share_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var share_note := W.label("", int(round(maxf(12.0, 13.0 * sc))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
		share_note.name = "ShareNote"
		share_note.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		share_note.visible = false
		share_row.add_child(share_btn)
		share_row.add_child(share_note)
		frame.body_box.add_child(share_row)
		var g_combo := g_best
		share_btn.pressed.connect(func():
			share_btn.disabled = true
			var ShareCard = load("res://ui/share_card.gd")
			var img: Image = await ShareCard.render(get_tree(), ShareCard.data_from(state, human_id, names, g_combo))
			var path: String = ShareCard.save(img)
			if not is_instance_valid(share_btn):
				return
			share_btn.disabled = false
			share_note.visible = true
			if path == "":
				share_note.text = tr("저장하지 못했어요")
				return
			last_share_path = path
			share_note.text = tr("저장했어요: %s") % path
			Audio.play("achieve")
			var on_deck := OS.get_environment("SteamDeck") == "1" or OS.get_environment("STEAMDECK") == "1"
			# v35: no file manager on a Steam Deck (Gaming Mode would leave the game) — the path line is enough there
			if not on_deck and DisplayServer.get_name() != "headless" and not OS.has_feature("web") and OS.get_environment("ZOCARI_NO_OPEN") != "1":
				OS.shell_open(path.get_base_dir()))

	# Footer: single aligned row — Secondary "게임 요약" · Secondary "메인 메뉴" · Primary "한 판 더" (first focus)
	var sum_btn := W.button(tr("게임 요약"), "secondary", int(round(maxf(15.0, 16.0 * sc))), Vector2(130.0 * sc, 48.0))
	sum_btn.name = "SummaryButton"
	var menu_btn := W.button(tr("메인 메뉴"), "secondary", int(round(maxf(15.0, 16.0 * sc))), Vector2(130.0 * sc, 48.0))
	menu_btn.name = "MenuButton"
	var again_btn := W.button(tr("한 판 더"), "primary", int(round(maxf(16.0, 17.0 * sc))), Vector2(160.0 * sc, 48.0))
	again_btn.name = "RematchButton"

	frame.footer_left.add_child(sum_btn)
	frame.footer_left.add_child(menu_btn)
	frame.footer_right.add_child(again_btn)
	frame.refresh_layout()

	# Wire gamepad horizontal focus across all 3 footer buttons (Result -> Summary -> Rematch in <= 3 presses!)
	sum_btn.focus_neighbor_right = sum_btn.get_path_to(menu_btn)
	menu_btn.focus_neighbor_left = menu_btn.get_path_to(sum_btn)
	menu_btn.focus_neighbor_right = menu_btn.get_path_to(again_btn)
	again_btn.focus_neighbor_left = again_btn.get_path_to(menu_btn)

	sum_btn.pressed.connect(func():
		var ss := SummaryScreen.new()
		ss.setup(state, human_id)
		ss.rematch_requested.connect(func(): new_game_requested.emit())
		# Closing the summary (B / Esc / X) must hand focus back, or a gamepad player is left with nothing selected
		ss.tree_exited.connect(func():
			if is_instance_valid(sum_btn) and sum_btn.is_visible_in_tree():
				sum_btn.grab_focus.call_deferred())
		add_child(ss))
	again_btn.pressed.connect(func(): new_game_requested.emit())
	menu_btn.pressed.connect(func(): exit_requested.emit())

	Audio.play("panel_open")
	SaveStore.clear()
	again_btn.disabled = true
	W.arm_focus(again_btn, 0.45)
	get_tree().create_timer(0.45, true, false, true).timeout.connect(func():
		if is_instance_valid(again_btn):
			again_btn.disabled = false
			if again_btn.is_visible_in_tree():
				again_btn.grab_focus())


## Once per round, at the round's end: who climbed and who slipped (vs. the places when the round began).
func _show_rank_shifts() -> void:
	var now := _table_ranks()
	var before: Dictionary = _rank_at_round_start
	_rank_at_round_start = now
	if now.is_empty() or before.is_empty():
		return
	var pop := 0.0 if skip else Settings.dur(0.22)
	for pid in now:
		if not before.has(pid) or not chips.has(pid) or not is_instance_valid(chips[pid]):
			continue
		var d := int(before[pid]) - int(now[pid])        # a smaller place number is a climb
		if d == 0:
			continue
		chips[pid].show_shift(d, pop)
		if _is_me(pid):
			_pop(chips[pid])
			if d > 0 and not skip:
				Audio.play_pitched("coin", 1.3)

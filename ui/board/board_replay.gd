extends "res://ui/board/board_fx.gd"
## Board replay: one engine event at a time, as animation (rounds, cards, venues, negotiations, duels, payouts).
## Part of the board, split by topic (Phase 27). The final class is ui/game_screen.gd; each file extends the
## previous one, so every part sees the shared state and helpers below it. Presentation only: the engine decides.

## Centralized pacing and animation timing constants (Task 2)
const TIMINGS := {
	"EMPTY_BAR": 0.08,             # 빈 술집: 0.05~0.1초 어두워지는 효과 후 바로 다음으로
	"SOLO_RESOLVE": 0.10,          # 혼자 들어간 술집 판정 연출
	"SOLO_AWARD": 0.10,            # 혼자 들어간 술집 돈 획득 연출 (합계 <= 0.2초)
	"RAZZIA_NO_ZOCKER": 1.10,      # 허탕 단속 (기존 유지)
	"RAZZIA_SOLE": 0.50,           # 단속 보상 (기존 유지)
	"CONTESTED_RESOLVE": 0.40,     # 충돌/협상/결투 정리 (기존 유지)
	"NEGO_START": 1.30,            # 협상 시작 (기존 유지)
	"PROPOSAL_MADE": 0.90,         # 제안 (기존 유지)
	"PROPOSAL_ACCEPTED": 0.55,     # 수락 (기존 유지)
	"DUEL_CALLED": 0.55,           # 결투 선언 (기존 유지)
	"DICE_ROLLED": 0.40,           # 주사위 굴림 (기존 유지)
	"DUEL_RESOLVE_AI": 1.30,       # AI 결투 결과 (기존 유지)
	"AWARD_NORMAL": 0.40,          # 일반 돈 지급 연출 (기존 유지)
	"AWARD_NEGO": 0.60,            # 협상 타결 돈 지급 연출 (기존 유지)
}

var _compact_duel: Control = null
var _compact_duel_ev := {}
var _chain: Array = []            # v44: what set off what this round, for me (see _chain_relic)
const JACKPOT_AT := 100000      # a payout this big to me gets the jackpot treatment
var _combo_tag := ""
## A relic's bonus cash arrives as MONEY_AWARDED + RELIC_TRIGGERED (same player, same amount, next seq): it is shown ONCE,
## under the relic's name. _last_award remembers the MONEY_AWARDED half.
var _last_award := {}
var _last_feed := {}             # the combo step in flight (see _feed_combo)
var _between_rounds := false     # after ROUND_ENDED, before ROUND_STARTED (round-start relic income: dividends, interest)


## ===================================================================== event replay

func _play_event(ev: Dictionary) -> void:
	match ev["type"]:
		"GAME_STARTED":
			_update_hud()
		"ROUND_STARTED":
			await _ev_round_started(ev)
		"HAND_FILLED":
			_ev_hand_filled(ev)
		"MONEY_PLACED":
			await _ev_money_placed(ev)
		"FINAL_ROUND_ANNOUNCED":
			Audio.play("final_round")
			Audio.intensity(1)                 # the last round keeps a quiet tension bed under the music
			disp["final"] = true
			_set_felt("")
			_update_hud()
			_now("FINAL ROUND — 머니카드가 이번 라운드로 바닥나요. 마지막 라운드예요")
			await _wait(0.7)
			await _play_scene("final")
		"DECK_RECYCLED":
			Audio.play("shuffle")
			_toast("카드 덱을 다시 섞었어요", 1.6)
		"CARD_SELECTED":
			await _ev_card_selected(ev)
		"CARDS_REVEALED":
			await _ev_cards_revealed(ev)
		"RAZZIA_ACTIVATED":
			await _ev_razzia(ev)
		"BAR_RESOLVED":
			await _ev_bar_resolved(ev)
		"NEGOTIATION_STARTED":
			await _ev_negotiation_started(ev)
		"PROPOSAL_MADE":
			Audio.play("offer")
			nego.set_proposal(ev)
			nego.say(ev["proposerId"], "propose", int(ev.get("seq", 0)))
			var ai_only_prop: bool = not (human_id in nego.neg.get("claimantIds", [])) and Settings.ai_duel_mode == "COMPACT" and tutorial == null
			await _wait(0.42 * _crowd_pace() if ai_only_prop else TIMINGS.PROPOSAL_MADE)
		"PROPOSAL_ACCEPTED":
			Audio.play("accept")
			nego.set_mark(ev["playerId"], "ACCEPT")
			nego.say(ev["playerId"], "accept", int(ev.get("seq", 0)))
			var ai_only_acc: bool = not (human_id in nego.neg.get("claimantIds", [])) and Settings.ai_duel_mode == "COMPACT" and tutorial == null
			await _wait(0.32 * _crowd_pace() if ai_only_acc else TIMINGS.PROPOSAL_ACCEPTED)
		"DUEL_CALLED":
			Audio.play("duel")
			nego.set_mark(ev["playerId"], "DUEL")
			nego.say(ev["playerId"], "duel", int(ev.get("seq", 0)))
			var ai_only_duel: bool = not (human_id in nego.neg.get("claimantIds", [])) and Settings.ai_duel_mode == "COMPACT" and tutorial == null
			if human_id in nego.neg.get("claimantIds", []):
				_coach("duel", "결투", "카드 눈 + 주사위(1~6). 높은 쪽이 남은 돈을 전부 가져가요. 동점이면 결투를 건 사람이 이겨요.", true)
			await _wait(0.32 * _crowd_pace() if ai_only_duel else TIMINGS.DUEL_CALLED)
		"DUEL_STARTED":
			await _ev_duel_started(ev)
		"DICE_ROLLED":
			if _compact_duel != null and is_instance_valid(_compact_duel):
				Audio.play("dice")
				_compact_duel.set_rolls(ev)
				await _wait(0.35)
			else:
				Audio.play("dice")
				await nego.set_rolls(ev)
				await _wait(TIMINGS.DICE_ROLLED)
		"DUEL_RESOLVED":
			var me_in := _is_me(ev["playerA"]) or _is_me(ev["playerB"])
			if me_in:
				_note_my_duel(ev)
				Audio.play("duel_win" if _is_me(ev["winnerId"]) else "duel_lose")
				if combo_meter != null and is_instance_valid(combo_meter):
					if _is_me(ev["winnerId"]):
						_combo_tag = tr("결투 승리")        # the payout that follows is labelled as the duel win
					else:
						combo_meter.break_combo(tr("결투 패배"), skip)
			elif not skip:
				Audio.play("ching")

			# Record detailed duel outcome in _round_reason for settlement screen
			var bar_id: String = str(ev.get("barId", ""))
			if bar_id != "":
				var win_id: String = ev["winnerId"]
				var s_a := int(ev.get("scoreA", 0))
				var s_b := int(ev.get("scoreB", 0))
				var win_s := maxi(s_a, s_b)
				var lose_s := mini(s_a, s_b)
				var tie_str := (" · " + tr("동점 도전자")) if bool(ev.get("tie", false)) else ""
				_round_reason[bar_id] = tr("결투: %s 승 (%d vs %d%s)") % [_nm(win_id), win_s, lose_s, tie_str]
				_duel_winner[bar_id] = win_id

			if _compact_duel != null and is_instance_valid(_compact_duel):
				_compact_duel.resolve(ev)
				var pot: int = int(_compact_duel_ev.get("prize", 0))
				if pot > 0 and bar_views.has(bar_id):
					var bv: BarView = bar_views[bar_id]
					var win_id: String = ev["winnerId"]
					var start_pos := bv.global_pot()
					var target_pos := start_pos + Vector2(0, -60.0 * u)
					if chips.has(win_id) and is_instance_valid(chips[win_id]):
						var ch: Control = chips[win_id]
						# v22: land just OUTSIDE the chip (right of it in the rail, above it in portrait). Landing on its centre
						# put the "+$40,000" over the winner's own balance, so neither could be read.
						var off := Vector2(ch.size.x + 84.0 * u, ch.size.y * 0.5) if landscape else Vector2(ch.size.x * 0.5, -22.0 * u)
						target_pos = ch.get_global_transform_with_canvas() * off
					_float_pot_to_winner(pot, start_pos, target_pos)
				await _wait(0.55)
				if is_instance_valid(_compact_duel):
					_compact_duel.fade_out_and_free()
				_compact_duel = null
				_compact_duel_ev = {}
			else:
				nego.finish_duel(ev)
				var loser_id: String = ev["playerB"] if ev["winnerId"] == ev["playerA"] else ev["playerA"]
				nego.say(ev["winnerId"], "win", int(ev.get("seq", 0)))
				if _is_me(ev["winnerId"]):
					nego.say(loser_id, "lose", int(ev.get("seq", 0)))
				if me_in and (not skip or tutorial != null) and not bot.is_valid():
					Trace.log("duel", "result shown, waiting for the player's confirmation")
					await nego.ask_continue()
					# a big pot decided against the human gets a short reaction (at most twice a game, never two rounds in a row)
					var pot := int(nego.neg.get("prize", 0)) if not nego.neg.is_empty() else 0
					if pot >= 50000 and _scene_big_duels < 2 and _mid_scene_ok():
						var opp_id: String = ev["playerB"] if _is_me(ev["playerA"]) else ev["playerA"]
						for pl in _ai_players():
							if pl["id"] == opp_id:
								_scene_big_duels += 1
								await _mid_scene("duel", {"actor": pl, "ai_won": ev["winnerId"] == opp_id, "ctx": {"bar": T.bar_name(str(ev["barId"])), "pot": T.money(pot)}})
				else:
					await _wait(TIMINGS.DUEL_RESOLVE_AI)
		"MONEY_AWARDED":
			await _ev_money_awarded(ev)
		"ROUND_ENDED":
			await _ev_round_ended(ev)
		"GAME_ENDED":
			await _ev_game_ended(ev)
		"ACT_STARTED":
			if ev.has("round"):
				disp["round"] = int(ev["round"])
			_update_hud()
			var act_n: int = int(ev.get("act", 1))
			Audio.set_act(act_n)
			var act_title: String = str(ev.get("title_en" if Settings.language == "en" else "title_ko", ""))
			var act_desc: String = str(ev.get("desc_en" if Settings.language == "en" else "desc_ko", ""))
			var b_nm: String = str(ev.get("bossName", ""))
			if act_n >= 2 and not bot.is_valid() and not skip and is_inside_tree():
				var HeadlineBanner = preload("res://ui/headline_banner.gd")
				var hb_act = HeadlineBanner.new()
				add_child(hb_act)
				hb_act.play_headline(int(ev.get("round", disp.get("round", 1))), act_title, ("%s · %s" % [act_desc, b_nm]) if b_nm != "" else act_desc, u, "")
				await hb_act.finished
			elif act_n >= 2:
				_toast("%s · %s" % [act_title, act_desc], 2.4)
		"BOSS_TELEGRAPH":
			var bt_bar: String = str(ev.get("barId", ""))
			var bt_boss: String = str(ev.get("bossName", ""))
			var bt_bounty: int = int(ev.get("bounty", 20000))
			for id in bar_order:
				bar_views[id].set_boss_target("", 0)
			if bt_bar != "" and bar_views.has(bt_bar):
				bar_views[bt_bar].set_boss_target(bt_boss, bt_bounty)
				if not Settings.reduce_motion:
					bar_views[bt_bar].pulse(0.55)
			_toast(tr("[보스 예고] %s 님이 반드시 %s에 와요 · 결투나 단속으로 꺾으면 +%s, 다음 라운드 반칙 차단") % [bt_boss, T.bar_name(bt_bar), T.money(bt_bounty)], 3.4)
		"BOSS_COUNTERED":
			var cw_id: String = str(ev.get("winnerId", ""))
			var cb_bar: String = str(ev.get("barId", ""))
			var cb_name: String = str(ev.get("bossName", ""))
			var cb_bounty: int = int(ev.get("bounty", 20000))
			if cb_bar != "" and bar_views.has(cb_bar):
				bar_views[cb_bar].set_boss_target("", 0)
			Audio.play_boss_counter(_is_me(cw_id))
			_fx_boss_counter(cw_id, cb_bar, cb_name, cb_bounty)
			_toast(tr("[보스 저지!] %s, %s 제압 · +%s (다음 라운드 반칙 차단)") % [_nm(cw_id), cb_name, T.money(cb_bounty)], 3.2)
		"BOSS_TRICK":
			Audio.play("gavel")
			var b_pid: String = str(ev.get("bossId", ""))
			var v_pid: String = str(ev.get("victimId", ""))
			var b_bar: String = str(ev.get("barId", ""))
			var b_amt: int = int(ev.get("amount", 0))
			var b_bonus: int = int(ev.get("bonus", 0))
			var bt_title: String = str(ev.get("title_en" if Settings.language == "en" else "title_ko", ""))
			var bt_name: String = _nm(b_pid) if b_pid != "" else str(ev.get("bossName", ""))
			var trick: String = str(ev.get("trick", ""))
			# where the money went, exactly as the engine moved it (the table must never show a different figure):
			#   SHAKEDOWN: the richest rival pays; barId = the venue the boss hid it in (already shown by MONEY_PLACED), or
			#              "" when the boss kept it.
			#   HEIST:     barId = the venue robbed; when the boss kept it, a MONEY_AWARDED just before already took it off
			#              that venue, otherwise it was hidden in another venue (MONEY_PLACED) and is taken off here.
			var kept_by_award: bool = not _last_award.is_empty() and str(_last_award.get("pid", "")) == b_pid \
				and int(_last_award.get("amount", -1)) == b_amt and int(_last_award.get("seq", -9)) == int(ev.get("seq", -1)) - 1
			if trick == "SHAKEDOWN" and b_amt > 0:
				if v_pid != "" and disp["money"].has(v_pid):
					_set_player_money(v_pid, maxi(0, int(disp["money"][v_pid]) - b_amt), 0.3)
				if b_bar == "" and b_pid != "" and disp["money"].has(b_pid):
					_set_player_money(b_pid, int(disp["money"][b_pid]) + b_amt, 0.3)
			elif trick == "HEIST" and b_amt > 0 and not kept_by_award:
				if b_bar != "" and disp["bar_money"].has(b_bar):
					_set_bar_money(b_bar, maxi(0, int(disp["bar_money"][b_bar]) - b_amt), 0.3)
			_last_award = {}
			_update_hud()
			var b_msg := "[BOSS %s · %s]" % [bt_name, bt_title]
			if trick == "SHAKEDOWN" and v_pid != "" and b_amt > 0:
				b_msg += "  " + (tr("%s에게서 %s 갈취") % [_nm(v_pid), T.money(b_amt)])
				b_msg += " → " + (tr("%s에 숨김") % T.bar_name(b_bar) if b_bar != "" else tr("보스 금고"))
			elif trick == "HEIST" and b_bar != "" and b_amt > 0:
				b_msg += "  " + (tr("%s 판돈 %s 털어감") % [T.bar_name(b_bar), T.money(b_amt)])
			elif b_bonus > 0:
				b_msg += "  " + (tr("이번 라운드 보스 결투 점수 +%d") % b_bonus)
			_toast(b_msg, 3.0)
		"HEADLINE_ANNOUNCED":
			if ev.has("round"):
				disp["round"] = int(ev["round"])
				_update_hud()
			var hl_id: String = str(ev.get("headlineId", ""))
			var hl_title: String = str(ev.get("title_en" if Settings.language == "en" else "title_ko", ""))
			var hl_desc: String = str(ev.get("desc_en" if Settings.language == "en" else "desc_ko", ""))
			if nego != null and is_instance_valid(nego):
				nego.state_headline_id = hl_id
			_set_felt("")
			var taxed_pid: String = str(ev.get("taxedPlayerId", ""))
			if taxed_pid != "" and disp["money"].has(taxed_pid):
				_set_player_money(taxed_pid, maxi(0, int(disp["money"][taxed_pid]) - 10000), 0.3)
			_update_relic_tray()
			if not bot.is_valid() and not skip and is_inside_tree():
				var HeadlineBanner = preload("res://ui/headline_banner.gd")
				var hb = HeadlineBanner.new()
				add_child(hb)
				hb.play_headline(int(disp.get("round", ev.get("round", 2))), hl_title, hl_desc, u, hl_id)
				await hb.finished
				# Animate hand dice flip highlight when BLACKOUT_REVERSE closes
				if hl_id == "BLACKOUT_REVERSE" and not hand_views.is_empty():
					for hv in hand_views:
						if is_instance_valid(hv):
							if Settings.reduce_motion:
								hv.queue_redraw()
							else:
								var ft := create_tween()
								ft.tween_property(hv, "scale", Vector2(1.08, 1.08), 0.12)
								ft.tween_property(hv, "scale", Vector2.ONE, 0.14)
			else:
				_toast("%s · %s" % [hl_title, hl_desc], 2.4)
		"VENDETTA_SET":
			_update_hud()
			var vic_id: String = str(ev.get("victimId", ""))
			var tgt_id: String = str(ev.get("targetId", ""))
			if _is_me(vic_id) or _is_me(tgt_id):
				_toast(tr("[원한] %s 님이 %s 에게 당했어요 · 2라운드 안에 결투나 단속으로 되갚으면 +$10,000") % [_nm(vic_id), _nm(tgt_id)], 2.4)
		"RELIC_PURCHASED":
			var b_pid: String = str(ev.get("playerId", ""))
			var b_price: int = int(ev.get("price", 0))
			if b_pid != "" and not _is_me(b_pid):
				if disp["money"].has(b_pid):
					_set_player_money(b_pid, maxi(0, int(disp["money"][b_pid]) - b_price), 0.25)
				_update_hud()
				var rdef: Dictionary = RelicManager.get_definition(str(ev.get("relicId", "")))
				var rtitle: String = str(rdef.get("name" if Settings.language == "en" else "name_ko", str(ev.get("relicId", ""))))
				_toast(tr("[암시장] %s · [%s] 입수!") % [_nm(b_pid), rtitle], 2.2)
		"MOMENTUM_CHANGED":
			await _ev_momentum(ev)
		"MOMENTUM_BANKED":
			var mb_pid := str(ev.get("playerId", ""))
			if not bool(ev.get("final", false)) and not _is_me(mb_pid):
				if disp["money"].has(mb_pid):
					_set_player_money(mb_pid, int(disp["money"][mb_pid]) + int(ev["amount"]), 0.25)
				_update_hud()
				_toast(tr("%s · 기세 %d 정산 +%s") % [_nm(mb_pid), int(ev["from"]), T.money(int(ev["amount"]))], 1.8)
			elif _is_me(mb_pid) and combo_meter != null and is_instance_valid(combo_meter):
				combo_meter.set_momentum(0, 0)
		"RELIC_TRIGGERED":
			_chain_relic(ev)
			var rid: String = str(ev.get("relicId", ""))
			var r_pid: String = str(ev.get("playerId", ""))
			var r_amt: int = int(ev.get("amount", 0))
			var r_det: String = str(ev.get("detail", ""))
			if r_det == "DOUBLE_DOWN_LOSS" and r_amt < 0:
				# the lost bet leaves the table without a MONEY_AWARDED: take it off the display here
				if disp["money"].has(r_pid):
					_set_player_money(r_pid, maxi(0, int(disp["money"][r_pid]) + r_amt), 0.3)
				_update_hud()
				if _is_me(r_pid):
					_toast(tr("더블 다운 · 결투 패배 %s") % ("-" + T.money(-r_amt)), 2.2)
			elif r_det == "INTEREST_SKIPPED" and _is_me(r_pid):
				_toast(tr("스위스 비밀계좌 · 암시장에서 돈을 써서 이번 이자는 없어요"), 2.0)
			elif r_det == "DUEL_CAP" and _is_me(r_pid):
				_toast(tr("유물 결투 보너스는 최대 +3이에요"), 1.8)
			_update_relic_tray()
			_pop(relic_tray)
			# bonus cash already arrived as the MONEY_AWARDED just before: this event only names it
			var paired: bool = r_amt > 0 and not _last_award.is_empty() and str(_last_award.get("pid", "")) == r_pid \
				and int(_last_award.get("amount", -1)) == r_amt and int(_last_award.get("seq", -9)) == int(ev.get("seq", -1)) - 1
			var r_name: String = _relic_source_name(rid, r_pid)
			# duel score / die changes: the duel panel names them next to the numbers
			if r_det in ["SCORE_BOOST", "HIGH_STAKES_BOOST", "BOSS_RIGGED"] and nego != null and is_instance_valid(nego):
				nego.add_duel_note(r_pid, "bonus", r_amt, null, tr("보스 조작") if rid == "boss_rigged" else r_name)
			elif r_det == "DIE_UPGRADED" and nego != null and is_instance_valid(nego):
				nego.add_duel_note(r_pid, "die", r_amt, RelicManager.LOADED_DICE_FLOOR, r_name)
			var paired_cash := paired
			if paired:
				var entry: Dictionary = _last_award.get("entry", {})
				entry["relic"] = true                     # the round board lists it once, as this relic's row
				if _is_me(r_pid) and combo_meter != null and is_instance_valid(combo_meter) and not _between_rounds:
					# the combo step for this cash is already on its way (or landed): give it the relic's name
					var nl := "%s  +%s" % [r_name, T.money(r_amt)]
					if _last_feed.get("pending", false):
						_last_feed["label"] = nl
					combo_meter.relabel(nl)
				_last_award = {}
			else:
				# not cash (a score point, a die face, a stack): it rings, it never counts as a combo step
				Audio.play_combo("relic_chime", 0)
			if rid != "":
				_round_triggered_relics[rid] = true
			# only real cash goes on the round board (paired with its MONEY_AWARDED): stack counts, die faces and score
			# points also travel in "amount" and must never read as "+$1"
			if r_pid != "" and r_amt > 0 and paired_cash and r_det != "ASSET_LIQUIDATION":
				if not _round_relic_awards.has(r_pid):
					_round_relic_awards[r_pid] = []
				var r_disp := _relic_source_name(rid, r_pid)
				_round_relic_awards[r_pid].append({"relic_id": rid, "name": r_disp, "amount": r_amt})
			if r_amt >= 5000 and not _is_me(r_pid):
				Audio.play_combo("chip_clink", 0)
			if _is_me(r_pid) and r_amt >= 1000 and not paired and chips.has(r_pid) and is_instance_valid(chips[r_pid]):
				var mc: Control = chips[r_pid]
				var moff := Vector2(mc.size.x + 56.0 * u, mc.size.y * 0.25) if landscape else Vector2(mc.size.x * 0.5, -14.0 * u)
				_float_text("+" + T.money(r_amt), mc.get_global_transform_with_canvas() * moff, T.GOLD, 0.96)
				_pop(mc)
			# Note: ASSET_LIQUIDATION already emits MONEY_AWARDED — do NOT double-add to disp["money"]!
			if r_det == "ASSET_LIQUIDATION" and _is_me(r_pid) and r_amt > 0:
				_toast(tr("유물 자산 정산 +%s") % T.money(r_amt), 2.5, r_amt)
			elif r_det == "BOSS_TAKEDOWN" and _is_me(r_pid) and r_amt > 0:
				_toast(tr("보스 처단 현상금 +%s") % T.money(r_amt), 2.5, r_amt)
			elif r_det == "SET_DUEL_2" and _is_me(r_pid) and r_amt > 0:
				_toast(tr("결투 2세트 공명 +%s") % T.money(r_amt), 2.2, r_amt)
			elif r_det == "SET_SYNERGY_2" and _is_me(r_pid) and r_amt > 0:
				_toast(tr("시너지 2세트 배당 +%s") % T.money(r_amt), 2.2, r_amt)
			elif r_det == "VENDETTA_BOUNTY" and _is_me(r_pid) and r_amt > 0:
				_toast(tr("원한 현상금 +%s") % T.money(r_amt), 2.4, r_amt)
			elif rid == "bribed_judge":
				_toast(tr("매수한 판사 · 결투 동점 승리"), 2.2)
			elif rid == "dirty_cop":
				_toast(tr("부패한 경관 · 뇌물 +%s") % T.money(r_amt), 2.2, r_amt)
			elif rid == "headline" and _is_me(r_pid) and r_amt > 0:
				_toast(tr("시카고 호외 보너스 +%s") % T.money(r_amt), 2.2, r_amt)
			elif _is_me(r_pid):
				var r_title: String = RelicManager.display_name(rid)
				if r_amt >= 1000:
					# income paid before the round starts is not part of any round's result board: say so
					_toast(("%s +%s" % [r_title, T.money(r_amt)]) + (tr(" · 라운드 시작 보너스") if _between_rounds else ""), 2.2, r_amt)
				elif rid == "loaded_dice":
					_toast("%s · %d → %d" % [r_title, r_amt, RelicManager.LOADED_DICE_FLOOR], 1.8)
				elif rid == "lucky_coin":
					_toast("%s · +1" % r_title, 1.8)
				elif rid == "blood_pact" and r_det == "STACK_GAINED":
					_toast("%s · +%d" % [r_title, r_amt], 2.0)
				elif rid == "high_roller":
					_toast("%s · +2" % r_title, 2.0)
		_:
			pass


## v40: at a party table (6-8 seats) the rivals settle about one negotiation a round among themselves: show it at half length.
func _crowd_pace() -> float:
	return 0.5 if int(state.get("playerCount", 4)) >= 6 else 1.0


func _ev_round_started(ev: Dictionary) -> void:
	_chain.clear()
	_duel_winner.clear()
	# v28: rounds in the game, from the deck before this round's deal
	var deck_now := int(disp["deck"])
	_total_rounds = _rounds_total_from(int(ev.get("round", int(disp["round"]) + 1)), deck_now - mini(deck_now, int(state.get("perRound", 7))))
	_barks_this_round = 0
	_seats_open = true
	_rematch_bark()            # once per game (the first round this board plays)
	queue_redraw()
	for pid in chips:
		if is_instance_valid(chips[pid]):
			chips[pid].clear_shift(0.0 if skip else Settings.dur(0.2))
	if _rank_at_round_start.is_empty():
		_rank_at_round_start = _table_ranks()
	for bid in bar_views:
		if is_instance_valid(bar_views[bid]):
			bar_views[bid].clear_stamp()
	_between_rounds = false
	_last_award = {}
	if combo_meter != null and is_instance_valid(combo_meter):
		combo_meter.reset_round()
	disp["round"] = ev["round"]
	disp["croupier"] = ev["croupierId"]
	for pid in disp["ready"]:
		disp["ready"][pid] = false
	for id in bar_views:
		bar_views[id].clear_minis()
		bar_views[id].set_extra(0, "")
		bar_views[id].set_boss_target("", 0)
	_drop_held_extra()
	if _compact_duel != null and is_instance_valid(_compact_duel):
		_compact_duel.queue_free()
		_compact_duel = null
	_compact_duel_ev.clear()
	_round_awards.clear()
	_round_relic_awards.clear()
	_round_triggered_relics.clear()
	_round_reason.clear()
	_round_plays.clear()
	_my_duel = {}
	table_cards.clear()
	for pid in strip_views:
		if is_instance_valid(strip_views[pid]):
			strip_views[pid].queue_free()
	strip_views.clear()
	my_selected_id = ""
	_clear_highlights()
	_set_felt("")
	_update_hud()
	_now_live(func(): return tr("라운드 %d — %s 딜러") % [int(ev["round"]), _nm(ev["croupierId"])])
	if int(ev["round"]) == 1:
		await _play_scene("intro")
	if Eng.house_rules(state) and tutorial == null and int(ev["round"]) == _total_rounds - Eng.finale_rounds(_total_rounds * int(state.get("perRound", 7)), int(state.get("perRound", 7))) + 1:
		Audio.play("cash_big")
		_toast(tr("막판이에요 · 지금부터 큰돈이 깔려요"), 3.0)
	await _wait(0.25)           # banner beat (was 0.5 s; Phase 8B-4). The hand fan and the money cards follow at once.


func _ev_hand_filled(_ev: Dictionary) -> void:
	if not skip:
		Audio.play("deal" if int(_ev.get("drawn", {}).get(human_id, 0)) >= 3 else "take")
	_set_hand(Eng.get_public_view(state, human_id)["hand"], not skip)


func _ev_card_selected(ev: Dictionary) -> void:
	var pid: String = ev["playerId"]
	Audio.play("take")
	disp["ready"][pid] = true
	queue_redraw()
	var hv: Control = _hand_view_by_id(my_selected_id) if _is_me(pid) else null
	if hv == null:
		_add_strip_back(pid, not skip)
	else:
		# my own card: leaves the hand (the fan closes up), flies to my slot on the table and turns face-down there
		hand_views.erase(hv)
		if hv == selected_view:
			selected_view = null
		hv.selected = false
		hv.interactive = false
		hv.hovering = false
		hv.z_index = 25
		var old = hv.get_meta("tw") if hv.has_meta("tw") else null
		if old != null and old.is_valid():
			old.kill()
		hv.caption = "" if compact else _nm(pid)
		hv.table_style = true
		_layout_hand()
		strip_views[pid] = hv
		var slot := strip_slot_pos(pid)
		var card_sz: Vector2 = _strip_metrics["card"]
		if skip or Settings.reduce_motion:
			hv.position = slot
			hv.size = card_sz
			hv.rotation = 0.0
			hv.card = {}
			hv.face_up = false
		else:
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(hv, "position", slot, Settings.dur(0.34) + 0.001).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(hv, "size", card_sz, Settings.dur(0.34) + 0.001).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(hv, "rotation", 0.0, Settings.dur(0.34) + 0.001)
			await tw.finished
			if not _alive or not is_instance_valid(hv):
				return
			var tw2 := create_tween()
			tw2.tween_property(hv, "scale:x", 0.0, Settings.dur(0.07) + 0.001)
			await tw2.finished
			hv.card = {}
			hv.face_up = false
			var tw3 := create_tween()
			tw3.tween_property(hv, "scale:x", 1.0, Settings.dur(0.07) + 0.001)
			tw3.tween_callback(func():
				Audio.play_pitched("card_slam", 1.0)        # v3: a weightier slap on the felt
				if is_instance_valid(hv):
					_felt_ring(hv.get_global_rect().get_center(), 1.0))
			tw3.tween_property(hv, "scale", Vector2(1.12, 0.92), Settings.dur(0.06) + 0.001)    # tactile squash-and-stretch landing snap
			tw3.tween_property(hv, "scale", Vector2.ONE, Settings.dur(0.11) + 0.001).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			await tw3.finished
	if _is_me(pid):
		_now("카드를 냈어요 — 다른 사람을 기다리는 중")
	_update_hud()
	await _wait(0.12)


func _ev_cards_revealed(ev: Dictionary) -> void:
	_seats_open = false
	queue_redraw()
	_round_plays = ev["cards"].duplicate()
	_round_top_bar = ""
	for b in disp["bar_money"]:
		if int(disp["bar_money"][b]) > int(disp["bar_money"].get(_round_top_bar, 0)):
			_round_top_bar = str(b)
	_now(tr("모두 제출 완료"))          # (was English-only text on a Korean screen)
	await _wait(0.5)
	var played: Array = ev["cards"]
	# 1) flip everything together
	var flips: Array = []
	for pc in played:
		var sv = strip_views.get(pc["playerId"])
		if sv == null:
			sv = _make_strip_card_late(pc["playerId"])
		flips.append([sv, pc])
	for f in flips:
		f[0].visible = true
		f[0].pivot_offset = f[0].size / 2.0          # v38: turns over on its own centre (was its left edge)
		f[0].scale.x = 0.0
	Audio.play("flip")
	for f in flips:
		f[0].card = _card_dict(f[1])
		f[0].face_up = true
	var tw2 := _tween()
	tw2.set_parallel(true)
	var fi := 0
	for f in flips:
		var cvf: Control = f[0]
		var dl := Settings.dur(0.05) * fi              # left to right, a dealer's rhythm
		tw2.tween_property(cvf, "scale:x", 1.0, Settings.dur(0.18) + 0.001).set_delay(dl)
		if not Settings.reduce_motion and "glint" in cvf:
			# a small lift as it lands and the lamp light crossing it
			tw2.tween_property(cvf, "scale:y", 1.06, Settings.dur(0.09) + 0.001).set_delay(dl)
			tw2.tween_property(cvf, "scale:y", 1.0, Settings.dur(0.14) + 0.001).set_delay(dl + Settings.dur(0.09)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw2.tween_property(cvf, "glint", 1.0, Settings.dur(0.45) + 0.001).from(0.0).set_delay(dl + Settings.dur(0.14))
		fi += 1
	await tw2.finished
	for f in flips:
		if "glint" in f[0]:
			f[0].glint = -1.0
	await _wait(0.5)
	# the human's own card leaves the hand
	var mine := _hand_view_by_id(my_selected_id)
	if mine != null:
		hand_views.erase(mine)
		mine.queue_free()
		_layout_hand()
	# 2) every card flies to its bar
	var flights: Array = []
	var idx := 0
	var last_tw: Tween = null
	var per_bar := {}
	for f in flips:
		var bid: String = f[1]["barId"]
		per_bar[bid] = int(per_bar.get(bid, 0)) + 1
	for bid in per_bar:
		bar_views[bid].expected = bar_views[bid].minis.size() + int(per_bar[bid])
	var slot_of := {}
	for f in flips:
		var sv: Control = f[0]
		var pc: Dictionary = f[1]
		var bar: BarView = bar_views[pc["barId"]]
		var slot: int = bar.minis.size() + int(slot_of.get(pc["barId"], 0))
		slot_of[pc["barId"]] = int(slot_of.get(pc["barId"], 0)) + 1
		var target: Rect2 = bar.slot_global_rect(slot, bar.expected)
		var fly := CardView.new()
		fly.card = _card_dict(pc)
		fly.face_up = true
		fly.art_mini = true
		fx_layer.add_child(fly)
		fly.size = sv.size
		fly.global_position = sv.global_position
		sv.visible = false
		var t3 := _tween()
		t3.set_parallel(true)
		t3.tween_property(fly, "global_position", target.position, Settings.dur(0.42) + 0.001).set_delay(Settings.dur(0.08) * idx).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t3.tween_property(fly, "size", target.size, Settings.dur(0.42) + 0.001).set_delay(Settings.dur(0.08) * idx)
		flights.append([fly, pc, bar])
		last_tw = t3
		idx += 1
	if last_tw != null:
		await last_tw.finished
	Audio.play("take")
	var snap_i := 0
	for fl in flights:
		var pc2: Dictionary = fl[1]
		var mini: Control = fl[2].add_mini(_card_dict(pc2), _nm(pc2["playerId"]))
		table_cards[pc2["playerId"]] = {"card": _card_dict(pc2), "bar": pc2["barId"], "mini": mini}
		fl[0].queue_free()
		fl[2].pulse(Settings.dur(0.5))    # the venue reacts when a card lands on it (follows the speed setting; none with reduced motion)
		if is_instance_valid(mini) and mini.is_inside_tree():
			_felt_ring(mini.get_global_rect().get_center(), 1.0 if snap_i == 0 else 0.55)
		if not skip:
			Audio.play_pitched("card_snap", pow(1.045, float(mini(snap_i, 7))))
			if snap_i == 0:
				Audio.play_pitched("card_slam", 1.12)       # the first card to land gets the weight, the rest ripple up in pitch
		snap_i += 1
	for pid in strip_views:
		if is_instance_valid(strip_views[pid]):
			strip_views[pid].queue_free()
	strip_views.clear()
	_now("카드 공개")
	_raise_alarms(played)
	await _wait(0.5)





## v23: the venue that just settled says HOW, on itself (BarView.stamp). Winner names use "나" for me.
var _duel_winner := {}


## v24: rivals react ON the table, in their own voice, at the moments the board decides (the negotiation panel already
## voices the negotiations I sit in). One voice at a time, at most BARK_PER_ROUND a round, never while skipping.
const BarkBubble = preload("res://ui/board/bark_bubble.gd")
const Rec = preload("res://ui/records.gd")
const BARK_PER_ROUND := 3
var _bark_node: Control = null
var _barks_this_round := 0
var _nego_claimants: Array = []


func _pers(pid: String) -> String:
	for p in state.get("players", []):
		if str(p["id"]) == pid:
			return str(p.get("personality", "")) if p.get("personality", null) != null else ""
	return ""


func _bark(pid: String, situation: String, seed_n: int, bar_id: String = "") -> void:
	if skip or pid == "" or _is_me(pid) or tutorial != null or _barks_this_round >= BARK_PER_ROUND:
		return
	var chip: Control = chips.get(pid)
	var on_rail := chip != null and is_instance_valid(chip) and chip.is_visible_in_tree()
	var bv: BarView = bar_views.get(bar_id) if bar_views.has(bar_id) else null
	if bv != null and not is_instance_valid(bv):
		bv = null
	var line := Characters.line_for(_nm(pid), _pers(pid), situation, seed_n)
	if line == "":
		return
	_barks_this_round += 1
	if _bark_node != null and is_instance_valid(_bark_node):
		_bark_node.queue_free()
	var b := BarkBubble.new()
	b.speaker = _nm(pid)
	b.text = line
	b.accent = T.RAID_RED if situation.begins_with("lose") else T.GOLD
	b.life = maxf(1.4, Settings.dur(2.6))
	b.tail = "left" if on_rail else ("up" if bv != null else "none")
	b.z_index = 60
	add_child(b)
	# portrait draws the whole board at ~0.6x (content scale): the line needs a bigger floor to stay readable there
	b.setup(u, minf(maxf(300.0 * u, 420.0 if not landscape else 0.0), size.x * 0.86), 13 if landscape else 22)
	var pos: Vector2
	if on_rail:
		# beside the speaker's own chip: who is talking is never in doubt
		var cr := Rect2(chip.global_position - global_position, chip.size)
		pos = Vector2(cr.end.x + 14.0 * u, cr.position.y + cr.size.y * 0.5 - b.size.y * 0.5)
	elif bv == null:
		# no rail and no venue (portrait, a line about the game itself): under the top bar, centred
		var top := (opp_btn.position.y + opp_btn.size.y) if (opp_btn != null and opp_btn.visible) else 120.0 * u
		pos = Vector2(size.x * 0.5 - b.size.x * 0.5, top + 10.0 * u)
	else:
		# no rail (portrait): under the stamp the venue just got, pointing up at it
		var vr := Rect2(bv.global_position - global_position, bv.size)
		var area_h: float = bv.venue_h if (bv.mode == "card" and bv.venue_h > 20.0 and bv.venue_h <= bv.size.y) else bv.size.y
		var stamp_h := clampf(clampf(vr.size.x * 0.92, 96.0, 260.0) * 0.40, 44.0, 92.0) * 0.86
		pos = Vector2(vr.position.x + vr.size.x * 0.5 - b.size.x * 0.5, vr.position.y + area_h * 0.46 + stamp_h * 0.5 + 14.0 * u)
	pos.x = clampf(pos.x, 6.0 * u, size.x - b.size.x - 6.0 * u)
	pos.y = clampf(pos.y, 6.0 * u, size.y - b.size.y - 6.0 * u)
	b.position = pos
	_bark_node = b


## v26: a rematch. Once per game, at its first round: the rival with the most lopsided history against me says so
## (records.rivals; at least 2 games together and a real lead one way). Names come from the seats, not the ids.
var _rematch_said := false


func _rematch_bark() -> void:
	if _rematch_said or tutorial != null:
		return
	_rematch_said = true
	var rv: Dictionary = Rec.load_records().get("rivals", {})
	var best_pid := ""
	var best_d := 0
	for p in state.get("players", []):
		if str(p["id"]) == human_id or bool(p.get("isHuman", false)):
			continue
		var e: Dictionary = rv.get(str(p.get("name", "")), {})
		if int(e.get("games", 0)) < 2:
			continue
		var d := int(e.get("beat", 0)) - int(e.get("lost", 0))
		if absi(d) >= 2 and absi(d) > absi(best_d):
			best_d = d
			best_pid = str(p["id"])
	if best_pid != "":
		_bark(best_pid, "rematch_ahead" if best_d > 0 else "rematch_behind", int(state.get("config", {}).get("seed", 0)))


func _bark_bar(ev: Dictionary) -> void:
	var seed_n := int(ev.get("seq", 0))
	var bid := str(ev.get("barId", ""))
	var big := int(ev.get("money", 0)) >= 60000
	match str(ev.get("kind", "")):
		"SINGLE_ZOCKER", "RAZZIA_SOLE_CLAIMANT":
			_bark(str(ev["winnerId"]), "win_big" if big else "win", seed_n, bid)
		"RAZZIA_NO_ZOCKER":
			var rs: Array = ev.get("razzias", [])
			if rs.size() == 1:
				_bark(str(rs[0]), "lose", seed_n, bid)
		"ZOCKER", "RAZZIA":
			if human_id in _nego_claimants:
				return                                   # the panel already spoke for this one
			if str(ev.get("outcome", "")) == "DEAL":
				_bark(str(ev.get("proposerId", "")), "accept", seed_n, bid)
			else:
				var w: String = str(_duel_winner.get(bid, ""))
				_bark(w, "win_big" if big else "win", seed_n, bid)


func _stamp_bar(ev: Dictionary) -> void:
	var id: String = str(ev.get("barId", ""))
	if not bar_views.has(id) or not is_instance_valid(bar_views[id]):
		return
	var bv: BarView = bar_views[id]
	var money := T.money(int(ev.get("money", 0)))
	var d := 0.0 if skip else Settings.dur(0.32)
	match str(ev.get("kind", "")):
		"SINGLE_ZOCKER":
			bv.stamp(tr("단독 차지"), "%s · %s" % [_nm(str(ev["winnerId"])), money], T.GOLD, d)
		"RAZZIA_SOLE_CLAIMANT":
			bv.stamp(tr("단속 성공"), "%s · %s" % [_nm(str(ev["winnerId"])), money], Color("6fa8ff"), d)
		"RAZZIA_NO_ZOCKER":
			bv.stamp(tr("단속 허탕"), (tr("%s 수고비") % T.money(Eng.HOUSE_RAID_FEE)) if Eng.house_rules(state) else tr("판돈 %s 유지") % money, T.WARM_GRAY, d)
		"ZOCKER", "RAZZIA":
			if str(ev.get("outcome", "")) == "DEAL":
				bv.stamp(tr("합의"), money, T.OK, d)
			else:
				var w: String = str(_duel_winner.get(id, ""))
				bv.stamp(tr("결투 승리"), (_nm(w) if w != "" else money), T.DANGER, d)


func _ev_bar_resolved(ev: Dictionary) -> void:
	var id: String = ev["barId"]
	var kind: String = ev["kind"]
	_clear_alarm(id)
	_stamp_bar(ev)
	_bark_bar(ev)
	match kind:
		"SINGLE_ZOCKER":
			_round_reason[id] = "단독 도박꾼"          # a key: compared in board_results, translated where shown
		"RAZZIA_SOLE_CLAIMANT":
			_round_reason[id] = "단속 보상"
		"ZOCKER", "RAZZIA":
			_round_reason[id] = "합의 분배" if str(ev.get("outcome", "")) == "DEAL" else "결투 결과"
			if str(ev.get("outcome", "")) == "DEAL" and nego.visible and human_id in nego.neg.get("claimantIds", []):
				await nego.play_deal_stamp()
	match kind:
		"EMPTY":
			# 빈 술집(카드 0장): 카메라 이동 없이 0.05~0.1초 살짝 어두워지는 효과만, 바로 다음으로
			if bar_views.has(id) and is_instance_valid(bar_views[id]):
				var bv: Control = bar_views[id]
				var orig_col: Color = bv.modulate
				bv.modulate = Color(0.65, 0.65, 0.65, 0.85)
				await _wait(TIMINGS.EMPTY_BAR)
				if is_instance_valid(bv):
					bv.modulate = orig_col
			return
		"RAZZIA_NO_ZOCKER":
			_round_reason[id] = "단속 허탕"
			bar_views[id].highlight = true
			var cops: Array = ev.get("razzias", [])
			if human_id in cops:
				Audio.play("denied")
				_now_live(func(): return tr("[단속 허탕] %s에 도박꾼이 없어 단속 실패 · 판돈 %s 유지") % [T.bar_name(id), T.money(int(ev.get("money", 0)))])
			elif not cops.is_empty():
				_now_live(func(): return tr("[단속 허탕] %s에 도박꾼이 없어 %s의 단속 실패 · 판돈 %s 유지") % [T.bar_name(id), _nm(cops[0]), T.money(int(ev.get("money", 0)))])
			else:
				_now_live(func(): return tr("도박꾼이 없어 돈이 그대로 남아요"))
			await _wait(TIMINGS.RAZZIA_NO_ZOCKER)
			bar_views[id].highlight = false
		"SINGLE_ZOCKER":
			# 혼자 들어간 술집(충돌 없음): 0.2초 이내로 짧게, 돈 획득 연출만
			bar_views[id].highlight = true
			_now_live(func(): return tr("%s · 단독 도박꾼 — %s, %s 획득") % [T.bar_name(id), _nm(ev["winnerId"]), T.money(int(ev["money"]))])
			await _wait(TIMINGS.SOLO_RESOLVE)
		"RAZZIA_SOLE_CLAIMANT":
			bar_views[id].highlight = true
			_now_live(func(): return tr("단속 · %s — %s, 단속 보상 %s 획득") % [T.bar_name(id), _nm(ev["winnerId"]), T.money(int(ev["money"]))])
			await _wait(TIMINGS.RAZZIA_SOLE)
			_set_felt("")
		_:
			nego.close()
			bar_views[id].z_index = 0
			_set_felt("")
			dim.visible = false
			_now_live(func(): return "%s · %s" % [T.bar_name(id), tr(str(_round_reason.get(id, "정리 완료")))])
			await _wait(TIMINGS.CONTESTED_RESOLVE)
			bar_views[id].highlight = false


func _ev_negotiation_started(ev: Dictionary) -> void:
	_nego_claimants = ev.get("claimantIds", []).duplicate()
	if human_id in ev.get("claimantIds", []):
		_coach("nego", "협상", "눈이 가장 높은 사람이 돈을 나눠 제안해요. 나머지는 수락하거나 결투를 걸 수 있어요. 결투했을 때의 기대값보다 후하게 주면 잘 받아들여져요.", true)
	bar_views[ev["barId"]].highlight = true
	_set_felt("nego")
	# the venue being negotiated stays lit above the dim, and the panel parks on the side away from it (landscape)
	var tid: String = ev["barId"]
	bar_views[tid].z_index = 41
	var ti := bar_order.find(tid)
	nego.anchored = landscape and not compact          # v23: PC / Deck / UMPC: one fixed place (phones keep the old docking)
	nego.side = "" if not landscape else ("right" if (nego.anchored or ti < bar_order.size() / 2) else "left")
	nego.venue_order = bar_order.duplicate()
	nego.side_x0 = _land_x0
	nego.side_x1 = _land_x1
	if not skip and Settings.dur(0.25) > 0.0:
		await _wait(0.25)              # the venue is lit first; the panel follows (never both at once)
	nego.state_relics = state.get("relics", {}) if (state.get("relics", null) is Dictionary) else {}
	nego.state_blood_pact = state.get("bloodPactStacks", {}) if (state.get("bloodPactStacks", null) is Dictionary) else {}
	nego.state_boss = state.get("boss", {}) if (state.get("boss", null) is Dictionary) else {}
	nego.open(ev)
	nego._queue_fit()
	# bottom dock (portrait, or landscape with room): the table stays lit; side dock: dim the rest of the table
	dim.color = Color(0, 0, 0, 0.55)
	dim.visible = not nego._bottom
	_now_live(func(): return tr("협상 · %s %s") % [T.bar_name(tid), T.money(int(ev["prize"]))])
	var ai_only_nego: bool = not (human_id in ev.get("claimantIds", [])) and Settings.ai_duel_mode == "COMPACT" and tutorial == null
	await _wait(0.48 * _crowd_pace() if ai_only_nego else TIMINGS.NEGO_START)


func _ev_duel_started(ev: Dictionary) -> void:
	var me_in := _is_me(ev["playerA"]) or _is_me(ev["playerB"])
	if not me_in and Settings.ai_duel_mode == "COMPACT":
		var bar_id: String = str(ev.get("barId", ""))
		var resolved_prize: int = int(ev.get("prize", 0))
		if resolved_prize <= 0 and nego != null and is_instance_valid(nego):
			var pa: String = str(ev.get("playerA", ""))
			var pb: String = str(ev.get("playerB", ""))
			if nego.proposal.has(pa) and nego.proposal.has(pb):
				resolved_prize = int(nego.proposal[pa]) + int(nego.proposal[pb])
			elif not nego.neg.is_empty():
				resolved_prize = int(nego.neg.get("prize", 0))
		if resolved_prize <= 0 and bar_id != "" and disp.get("bar_money", {}).has(bar_id):
			resolved_prize = int(disp["bar_money"][bar_id])
		if nego != null and is_instance_valid(nego) and nego.visible:
			nego.close()
		if dim != null and is_instance_valid(dim):
			dim.visible = false
		_compact_duel_ev = ev.duplicate()
		if resolved_prize > 0:
			_compact_duel_ev["prize"] = resolved_prize
		var CompactDuel = preload("res://ui/compact_duel_view.gd")
		var cd = CompactDuel.new()
		_compact_duel = cd
		modal_layer.add_child(cd)
		cd.setup(_compact_duel_ev, names, u)
		if bar_views.has(bar_id):
			cd.position_over_bar(bar_views[bar_id], u, size)
		if not skip:
			Audio.play("drumroll")
		await _wait(0.3)
		return

	nego.state_relics = state.get("relics", {}) if (state.get("relics", null) is Dictionary) else {}
	var active_hl = state.get("activeHeadline", null)
	nego.state_headline_id = str(active_hl.get("id", "")) if (active_hl is Dictionary) else ""
	nego.state_blood_pact = state.get("bloodPactStacks", {}) if (state.get("bloodPactStacks", null) is Dictionary) else {}
	nego.state_boss = state.get("boss", {}) if (state.get("boss", null) is Dictionary) else {}
	nego.begin_duel(ev)
	dim.color = Color(0.01, 0.03, 0.02, 0.78)          # the duel stage: the table steps back
	dim.visible = true
	if not skip:
		Audio.play("drumroll")
	if me_in and (not skip or tutorial != null):
		if bot.is_valid():
			await get_tree().process_frame
		else:
			await nego.ask_roll()
	else:
		await _wait(0.7)


func _ev_money_awarded(ev: Dictionary) -> void:
	var pid: String = ev["playerId"]
	var id: String = str(ev.get("barId", ""))
	var amount: int = int(ev["amount"])
	var has_bar: bool = id != "" and bar_views.has(id)
	var bv: BarView = bar_views[id] if has_bar else null
	if not _round_awards.has(pid):
		_round_awards[pid] = []
	var aw_entry := {"bar": id, "amount": amount}
	_round_awards[pid].append(aw_entry)
	_last_award = {"pid": pid, "amount": amount, "seq": int(ev.get("seq", -1)), "entry": aw_entry}
	if amount > 0:
		# four tiers for MY money (small stays quick and light, only the jackpot takes the stage); the others' a quiet clink
		if not _is_me(pid):
			Audio.play("coin")
		elif amount < 15000:
			Audio.play_pitched("coin", 1.12)
		elif amount < 45000:
			Audio.play("ching")
		else:
			Audio.play("cash_big")
		if _is_me(pid) and amount >= JACKPOT_AT and not skip:
			_fx_jackpot(amount)
		if _is_me(pid) and combo_meter != null and is_instance_valid(combo_meter) and not _between_rounds:
			var src: String = T.bar_name(id) if has_bar else ""
			if _combo_tag != "":
				src = _combo_tag
			elif nego.visible and not nego.neg.is_empty():
				src = tr("거래 성사")
			elif has_bar and str(_round_reason.get(id, "")) == "단속 보상":
				src = tr("단속 성공")
			elif has_bar and str(_round_reason.get(id, "")) == "단독 도박꾼":
				src = tr("단독 차지") + " · " + T.bar_name(id)
			elif has_bar and str(_round_reason.get(id, "")) == "단속 허탕":
				src = tr("수고비")
			_combo_tag = ""
			if combo_meter.momentum:
				_coach("momentum", "기세", "직전과 다른 방식으로 성공할 때마다 기세가 +1 올라요. 실패하면 -2. 암시장에서 돈으로 챙기거나 더 키울 수 있어요.")
			else:
				_coach("combo", "콤보", "돈을 벌 때마다 콤보가 +1 쌓여요. 돈을 못 번 라운드, 결투 패배, 내 도박꾼이 단속에 걸리면 끊겨요. 숫자는 이번 라운드 수익이에요.")
			# my money flies from the venue INTO the combo meter (one motion: payout -> combo step), then the HUD below it
			_feed_combo(bv.global_center() if (bv != null and is_instance_valid(bv)) else Vector2.INF, amount, ("%s  +%s" % [src, T.money(amount)]) if src != "" else "+" + T.money(amount))
	if bv != null and is_instance_valid(bv):
		# v25: from the pot plate, a short rise: it stays under the outcome stamp instead of crossing it
		_float_text("+" + T.money(amount), bv.global_pot() - Vector2(0, 18.0 * u), T.OK if _is_me(pid) else T.GOLD, 1.0, 22.0)
		var cascade_min := 40000     # (my own payouts fly into the combo meter instead: _feed_combo)
		if not _is_me(pid) and amount >= cascade_min and chips.has(pid) and is_instance_valid(chips[pid]) and chips[pid].is_visible_in_tree():
			var dst_ch: Control = chips[pid]
			var dst_pos := dst_ch.get_global_transform_with_canvas() * (dst_ch.size * 0.5)
			_spawn_chip_cascade(bv.global_pot(), dst_pos, clampi(amount / 12000, 3 if amount < 40000 else 4, 12 if amount >= JACKPOT_AT else 9))
	if chips.has(pid) and is_instance_valid(chips[pid]) and chips[pid].is_visible_in_tree():
		var ch: Control = chips[pid]
		# Float outside the right edge of the chip so it NEVER covers adjacent rivals' portraits or balances
		# (the label is 160u wide and centred on this point: +88u keeps its left edge clear of the chip)
		var float_off := Vector2(ch.size.x + 88.0 * u, ch.size.y * 0.35) if landscape else Vector2(ch.size.x * 0.5, -8.0 * u)
		if not (_is_me(pid) and amount > 0 and _combo_feeds_visible()):       # mine is shown by the meter right above
			_float_text("+" + T.money(amount), ch.get_global_transform_with_canvas() * float_off, T.OK if _is_me(pid) else T.GOLD, 0.88)
	var negotiated: bool = nego.visible and not nego.neg.is_empty()
	if negotiated:
		nego.set_stage(3)
		nego.add_deal_share(pid, amount)
		if nego.has_deal_slip():
			nego.set_status("")               # the slip says who got what
		if not nego.has_deal_slip():
			nego.set_status(tr("%s 님 몫: %s") % [_nm(pid) + ("" if str(names.get(pid, "")) == "나" or not _is_me(pid) else tr(" (나)")), T.money(amount)])      # result inside the panel
	elif has_bar and not _round_reason.has(id):
		_now_live(func(): return "%s  +%s  ←  %s" % [_nm(pid) + _me_tag(pid), T.money(amount), T.bar_name(id)])
	var is_solo := not negotiated and (not has_bar or str(_round_reason.get(id, "")) == "단독 도박꾼")
	var bar_dur := 0.15 if is_solo else 0.45
	var pl_dur := 0.18 if is_solo else 0.50
	if has_bar and disp.get("bar_money", {}).has(id):
		_set_bar_money(id, maxi(0, int(disp["bar_money"][id]) - amount), bar_dur)
	_set_player_money(pid, int(disp["money"][pid]) + amount, pl_dur)
	_pop(chips.get(pid))
	if bv != null:
		_pop(bv)
	var wait_dur: float = TIMINGS.AWARD_NEGO if negotiated else (TIMINGS.SOLO_AWARD if is_solo else TIMINGS.AWARD_NORMAL)
	await _wait(wait_dur)


const CasinoChip = preload("res://ui/fx/casino_chip.gd")


## Golden casino chip cascade arcing from a venue to the winner's chip on big pots ($40k+). Purely visual juice.
func _spawn_chip_cascade(from_global: Vector2, to_global: Vector2, count: int) -> void:
	if skip or Settings.reduce_motion or fx_layer == null or not is_instance_valid(fx_layer) or not is_inside_tree():
		return
	var p0 := from_global - fx_layer.global_position
	var p2 := to_global - fx_layer.global_position
	for i in range(count):
		# v34: real clay chips, mixed denominations (a big pot brings the walnut-and-gold ones), turning in the air
		var chip := CasinoChip.new()
		var d := 22.0 * u
		chip.size = Vector2(d, d)
		var big_pot := count >= 8
		chip.face = ([3, 2, 3, 1] if big_pot else [0, 1, 0, 2])[i % 4]
		var spins := randf_range(2.5, 4.5) * PI
		var spin0 := randf_range(0.0, PI)
		var jitter := Vector2(randf_range(-24.0, 24.0) * u, randf_range(-16.0, 16.0) * u)
		var start := p0 + jitter - chip.size * 0.5
		var end := p2 - chip.size * 0.5
		var mid := (start + end) * 0.5 + Vector2(randf_range(-36.0, 36.0) * u, -randf_range(42.0, 88.0) * u)
		chip.position = start
		chip.modulate.a = 0.0
		fx_layer.add_child(chip)
		var delay := float(i) * 0.042
		var dur := Settings.dur(0.42)
		if dur <= 0.01:
			chip.queue_free()
			continue
		var tw := create_tween()
		tw.tween_interval(delay)
		tw.tween_callback(func():
			if is_instance_valid(chip):
				chip.modulate.a = 1.0
				Audio.play_combo("chip_clink", i))
		tw.tween_method(func(t: float):
			if is_instance_valid(chip):
				var q := 1.0 - t
				chip.position = q * q * start + 2.0 * q * t * mid + t * t * end
				chip.spin = spin0 + spins * t * (1.0 - 0.35 * t)
				chip.glint = clampf(1.0 - absf(t - 0.5) * 3.0, 0.0, 1.0)
				chip.queue_redraw()
		, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(chip.queue_free)


## JACKPOT (my payout >= $100k): a gold rim glows round the table once and the word lands by my money. One beat, ~1.1 s,
## never blocks input (the replay keeps going underneath). Reduced motion: the word only, no glow.
func _fx_jackpot(amount: int) -> void:
	if fx_layer == null or not is_instance_valid(fx_layer) or not is_inside_tree():
		return
	Audio.play_pitched("achieve", 1.06, 0.5)
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fx_layer.add_child(layer)
	var glow := JackpotGlow.new()
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.u = u
	layer.add_child(glow)
	var lbl := W.label(tr("잭팟!") + "  +" + T.money(amount), int(round(34.0 * u)), T.GOLD, "title", HORIZONTAL_ALIGNMENT_CENTER, 800)
	lbl.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.0, 0.95))
	lbl.add_theme_constant_override("outline_size", int(round(6.0 * u)))
	layer.add_child(lbl)
	lbl.size = lbl.get_combined_minimum_size()
	var anchor := Vector2(size.x * 0.5, size.y * 0.42)
	if me_chip != null and is_instance_valid(me_chip) and landscape:
		var mr: Rect2 = me_chip.get_global_rect()
		anchor = Vector2(mr.position.x + mr.size.x * 0.5 + 220.0 * u, mr.position.y - 150.0 * u) - fx_layer.global_position
	lbl.position = anchor - lbl.size * 0.5
	lbl.pivot_offset = lbl.size * 0.5
	var tw := create_tween().set_parallel(true)
	if not Settings.reduce_motion:
		lbl.scale = Vector2(1.8, 1.8)
		lbl.modulate.a = 0.0
		tw.tween_property(lbl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(lbl, "modulate:a", 1.0, 0.1)
		glow.k = 1.0
		tw.tween_property(glow, "k", 0.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		glow.visible = false
	tw.chain().tween_interval(0.7)
	tw.chain().tween_property(lbl, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(layer.queue_free)


class JackpotGlow extends Control:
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
		var w := size.x
		var h := size.y
		for i in range(6):
			var d := float(i) * 9.0 * u
			draw_rect(Rect2(d, d, w - 2.0 * d, h - 2.0 * d), Color(T.GOLD, 0.30 * k * (1.0 - float(i) / 6.0)), false, 10.0 * u)


## The meter is on screen next to my money (landscape) and the chips can fly to it.
func _combo_feeds_visible() -> bool:
	return combo_meter != null and is_instance_valid(combo_meter) and landscape and not skip and not Settings.reduce_motion and is_inside_tree()


## One continuous motion for anything that lands in my pocket: chips leave the source (a venue, the relic tray), fly
## into the combo meter, and the combo steps up as they arrive (rising chip notes on the way). The money itself is
## booked at once, so the meter, the HUD and the round board always agree; only the show waits for the chips.
func _feed_combo(from_global: Vector2, amount: int, label: String) -> void:
	if combo_meter == null or not is_instance_valid(combo_meter):
		return
	if not _combo_feeds_visible() or from_global == Vector2.INF:
		combo_meter.add(amount, label, skip)
		return
	combo_meter.credit(amount)
	var dst := combo_meter.get_global_rect().get_center()
	var n := 2 if amount <= 0 else clampi(amount / 10000, 3, 12 if amount >= JACKPOT_AT else 8)
	_spawn_chip_cascade(from_global, dst, n)
	var cm: Control = combo_meter
	var feed := {"label": label, "pending": true}       # a relic may rename it before it lands
	_last_feed = feed
	get_tree().create_timer(Settings.dur(0.42) + 0.03).timeout.connect(func():
		feed["pending"] = false
		if is_instance_valid(cm):
			cm.add(amount, str(feed["label"]), false, false))


## The name a player should see for a bonus source: the relic's name, the headline, the vendetta / boss bounty, or a
## rival's signature passive ("Vito · 대부의 위엄"), never a bare player name or a generic "유물".
func _relic_source_name(rid: String, pid: String) -> String:
	if RelicManager.get_definition(rid).size() > 0:
		return RelicManager.display_name(rid)
	match rid:
		"headline":
			return tr("시카고 호외")
		"vendetta":
			return tr("원한 현상금")
		"boss_bounty":
			return tr("보스 현상금")
		"boss":
			return tr("보스 판돈")
		"momentum":
			return tr("기세 정산")
		"comeback", "contraband":
			return RelicManager.display_name(rid)
	return tr("유물")


## ===================================================================== v44: momentum and the chain ribbon

func _ev_momentum(ev: Dictionary) -> void:
	var pid := str(ev.get("playerId", ""))
	if not _is_me(pid):
		return                       # rivals: five pips on their chip (_update_hud), never a stop
	var why := str(ev.get("why", ""))
	var lv := int(ev.get("level", 0))
	var was := int(ev.get("from", 0))
	var kind := tr(str(MOMENTUM_KIND.get(str(ev.get("kind", "")), "")))
	var note := ""
	match why:
		"NEW", "HOT_HAND":
			note = tr("%s · 기세 +1") % kind if lv > was else tr("%s · 기세는 이미 최고") % kind
		"SAME":
			note = tr("%s 또 한 번 · 기세 그대로") % kind
		"TRUCK":
			note = tr("%s · 트럭이 기세를 지켰어요") % kind
		"FAIL":
			note = (tr("%s · 기세 %d") % [kind, lv - was]) if was > 0 else ""
	if combo_meter != null and is_instance_valid(combo_meter):
		combo_meter.set_momentum(lv, RelicManager.momentum_pay(state, human_id, lv), note, why, skip)
	if not _chain.is_empty() and lv > 0:
		_chain.append(tr("기세 %d") % lv)
	if _chain.size() >= 3:                 # cause -> relic -> relic or momentum: worth reading as one sentence
		_fx_chain(_chain)
	_chain.clear()
	if was != lv and not skip:
		await _wait(0.35)


## My relics that answer the same event, in the order the engine fired them: "단속 성공 → 부패 서장 +$15,000 → 기세 3".
const CHAIN_CAUSE := {"RAID_SEIZURE_BONUS": "단속 성공", "SOLO_VENUE_BONUS": "독차지", "DEAL_KICKBACK": "합의", "DOUBLE_DOWN_JACKPOT": "결투 승리",
	"BRIBE_COLLECTED": "단속 허탕", "TRUCK_GETAWAY": "단속에 걸림", "LEADER_BOUNTY": "1위를 꺾음", "VENDETTA_BOUNTY": "복수 성공", "STACK_GAINED": "결투 승리",
	"TIE_SETTLEMENT": "결투 동점"}

func _chain_relic(ev: Dictionary) -> void:
	var det := str(ev.get("detail", ""))
	if not _is_me(str(ev.get("playerId", ""))) or _between_rounds or not CHAIN_CAUSE.has(det):
		return
	if _chain.is_empty():
		_chain.append(tr(str(CHAIN_CAUSE[det])))
	var rid := str(ev.get("relicId", ""))
	var amt := int(ev.get("amount", 0))
	_chain.append("%s +%d" % [_relic_source_name(rid, human_id), amt] if det == "STACK_GAINED" else "%s +%s" % [_relic_source_name(rid, human_id), T.money(amt)])
	if _chain.size() >= 3:
		_fx_chain(_chain)

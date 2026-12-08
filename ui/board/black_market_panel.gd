extends Control
## BlackMarketPanel (Phase 3 & Relic Mode Redesign):
## 1920s Chicago Speakeasy Black Market Shop.
## Appears between rounds in Relic Mode after round settlement.
## Features dynamic catalog, rarities, reroll, bankroll preview, and noir flavor.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")
const Settings = preload("res://ui/settings.gd")
const RelicManager = preload("res://engine/relic_manager.gd")

signal closed
signal relic_bought(relic_id: String, price: int)
signal contraband_used(service_id: String, price: int)

var state: Dictionary = {}
var human_id: String = "P1"
var u: float = 1.0
var landscape: bool = true

var _money_label: Label = null
var _reroll_btn: Button = null
var _offerings_box: BoxContainer = null
var _contraband_box: BoxContainer = null
var _service_note: Label = null
var _owned_box: HBoxContainer = null
var _card_containers: Array = []
var _buy_btns: Array = []
var _close_btn: Button = null
var _closed_once: bool = false


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_close_pressed()


func setup(p_state: Dictionary, p_human_id: String, p_scale: float = 1.0, p_landscape: bool = true) -> void:
	state = p_state
	human_id = p_human_id
	u = p_scale
	landscape = p_landscape
	_build_ui()


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var avail_w: float = size.x if size.x > 100.0 else (get_viewport_rect().size.x if is_inside_tree() else 1280.0)
	var panel_w: float = minf(avail_w - 30.0 * u, (1080.0 if landscape else 560.0) * u)
	var panel := PanelContainer.new()
	var p_sb := W.deco(Color("0c0a08f8"), T.GOLD, Vector4(24, 18, 24, 18), u)
	panel.add_theme_stylebox_override("panel", p_sb)
	panel.custom_minimum_size = Vector2(panel_w, 0)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", int(10 * u))
	panel.add_child(vb)

	# --- Header ---
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", int(10 * u))
	vb.add_child(top_bar)

	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", int(2 * u))
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(title_box)

	var title_lbl := W.label(tr("부두 암시장"), int(26 * u), T.GOLD, "title", HORIZONTAL_ALIGNMENT_LEFT, 800)
	title_box.add_child(title_lbl)

	var quote_lbl := W.label(
		tr("암거래상: '오늘 밤 부두에서 갓 들여온 물건들이오. 현금만 받소.'"),
		int(13 * u), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500
	)
	quote_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	title_box.add_child(quote_lbl)

	# Bankroll & Reroll Area
	var right_box := HBoxContainer.new()
	right_box.add_theme_constant_override("separation", int(8 * u))
	top_bar.add_child(right_box)

	_reroll_btn = W.button(
		tr("물품 새로고침 ($5,000)"), "secondary", int(13 * u), Vector2(170.0 * u, 40.0 * u)
	)
	_reroll_btn.pressed.connect(_on_reroll_pressed)
	right_box.add_child(_reroll_btn)

	var bankroll_box := PanelContainer.new()
	bankroll_box.add_theme_stylebox_override("panel", W.sb(Color("1f160ef0"), T.BRASS, 1, int(8 * u), Vector4(14, 8, 14, 8)))
	right_box.add_child(bankroll_box)

	var cur_money: int = RelicManager.get_player_money(state, human_id)
	_money_label = W.label(tr("보유 자금  %s") % T.money(cur_money), int(17 * u), T.GOLD, "money", HORIZONTAL_ALIGNMENT_RIGHT, 800)
	bankroll_box.add_child(_money_label)

	vb.add_child(W.rule(u, 1))

	# --- Offerings Grid ---
	if landscape:
		_offerings_box = HBoxContainer.new()
	else:
		_offerings_box = VBoxContainer.new()
	_offerings_box.add_theme_constant_override("separation", int(10 * u))
	vb.add_child(_offerings_box)

	_rebuild_cards()

	# --- Contraband Hand-Mod / Forgery Services ---
	var cb_hdr := HBoxContainer.new()
	cb_hdr.add_theme_constant_override("separation", int(8 * u))
	vb.add_child(cb_hdr)
	cb_hdr.add_child(W.label(tr("밀수 공작 · 손패 개조"), int(14 * u), Color("ff9f6b"), "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
	_service_note = W.label("", int(12 * u), T.OK, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700)
	_service_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb_hdr.add_child(_service_note)

	if landscape:
		_contraband_box = HBoxContainer.new()
	else:
		_contraband_box = VBoxContainer.new()
	_contraband_box.add_theme_constant_override("separation", int(8 * u))
	vb.add_child(_contraband_box)
	_rebuild_contraband()

	_owned_box = HBoxContainer.new()
	_owned_box.add_theme_constant_override("separation", int(8 * u))
	vb.add_child(_owned_box)
	_rebuild_owned_strip()

	vb.add_child(W.rule(u, 1))

	# --- Footer ---
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", int(16 * u))
	vb.add_child(footer)

	var hint_lbl := W.label(
		tr("※ 보유 유물 가치는 게임 종료 시 100% 자산으로 자동 정산됩니다."),
		int(13 * u), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500
	)
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(hint_lbl)

	_close_btn = W.button(tr("다음 라운드로 ▸"), "primary", int(17 * u), Vector2(230.0 * u, 46.0 * u))
	_close_btn.pressed.connect(_on_close_pressed)
	footer.add_child(_close_btn)

	_update_reroll_button()
	_wire_focus_neighbors()
	W.arm_focus(_close_btn, 0.4)

	(func():
		if is_instance_valid(panel) and is_inside_tree():
			var avail_h: float = (size.y if size.y > 100.0 else get_viewport_rect().size.y) - 24.0 * u
			var kf: float = minf(1.0, avail_h / maxf(1.0, panel.size.y))
			panel.pivot_offset = panel.size / 2.0
			panel.scale = Vector2(kf, kf)).call_deferred()


func _rebuild_cards() -> void:
	for c in _offerings_box.get_children():
		c.queue_free()
	_card_containers.clear()
	_buy_btns.clear()

	var offerings: Array = RelicManager.get_shop_offerings(state, human_id)
	for item in offerings:
		var card_view := _build_relic_card(item)
		card_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_offerings_box.add_child(card_view)
		_card_containers.append({"id": item["id"], "view": card_view, "data": item})


func _wire_focus_neighbors() -> void:
	var active_buys: Array = []
	for b in _buy_btns:
		if b != null and is_instance_valid(b) and not b.disabled:
			active_buys.append(b)
	for i in range(active_buys.size()):
		var cur: Button = active_buys[i]
		var prev: Button = active_buys[(i - 1 + active_buys.size()) % active_buys.size()]
		var nxt: Button = active_buys[(i + 1) % active_buys.size()]
		if landscape:
			cur.focus_neighbor_left = cur.get_path_to(prev)
			cur.focus_neighbor_right = cur.get_path_to(nxt)
			if _reroll_btn != null and is_instance_valid(_reroll_btn) and not _reroll_btn.disabled:
				cur.focus_neighbor_top = cur.get_path_to(_reroll_btn)
			if _close_btn != null and is_instance_valid(_close_btn):
				cur.focus_neighbor_bottom = cur.get_path_to(_close_btn)
		else:
			cur.focus_neighbor_top = cur.get_path_to(prev)
			cur.focus_neighbor_bottom = cur.get_path_to(nxt)
	if _close_btn != null and is_instance_valid(_close_btn):
		if not active_buys.is_empty():
			_close_btn.focus_neighbor_top = _close_btn.get_path_to(active_buys[0])
		elif _reroll_btn != null and is_instance_valid(_reroll_btn) and not _reroll_btn.disabled:
			_close_btn.focus_neighbor_top = _close_btn.get_path_to(_reroll_btn)
	if _reroll_btn != null and is_instance_valid(_reroll_btn) and not _reroll_btn.disabled:
		if not active_buys.is_empty():
			_reroll_btn.focus_neighbor_bottom = _reroll_btn.get_path_to(active_buys[0])
		elif _close_btn != null and is_instance_valid(_close_btn):
			_reroll_btn.focus_neighbor_bottom = _reroll_btn.get_path_to(_close_btn)


func _build_relic_card(item: Dictionary) -> Control:
	var p := PanelContainer.new()
	var is_owned: bool = bool(item.get("owned", false))
	var can_afford: bool = bool(item.get("canAfford", false))
	var rarity: String = str(item.get("rarity", "COMMON"))
	var price: int = int(item.get("price", 0))
	var cur_m: int = RelicManager.get_player_money(state, human_id)

	var border_col: Color = T.BRASS
	if is_owned:
		border_col = Color("385038") # subtle emerald/gold for owned
	elif rarity == "RARE":
		border_col = T.GOLD
	elif rarity == "UNCOMMON":
		border_col = Color("6888aa") # steel blue
	else:
		border_col = T.BRASS

	var bw: int = 2 if (is_owned or rarity == "RARE") else 1
	var card_bg := Color("16130df8") if rarity == "RARE" else (Color("10141af8") if rarity == "UNCOMMON" else Color("13100cf8"))
	var csb := W.sb(card_bg, border_col, bw, int(10 * u), Vector4(14, 10, 14, 10))
	csb.border_width_top = 4
	csb.shadow_color = Color(0, 0, 0, 0.45)
	csb.shadow_size = 8
	p.add_theme_stylebox_override("panel", csb)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", int(7 * u))
	p.add_child(cv)

	# Top Badges: Rarity & Type
	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", int(6 * u))
	cv.add_child(badge_row)

	var r_name: String = "[일반]" if rarity == "COMMON" else ("[고급]" if rarity == "UNCOMMON" else "[희귀]")
	var r_col: Color = T.GOLD if rarity == "RARE" else (Color("7cc4ff") if rarity == "UNCOMMON" else Color("e0c080"))
	var r_lbl := W.label(r_name, int(13 * u), r_col, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
	badge_row.add_child(r_lbl)

	var type_str: String = str(item.get("type", ""))
	var type_name: String = "[정보]" if type_str == "INFO" else ("[결투]" if type_str == "DUEL" else ("[시너지]" if type_str == "SYNERGY" else "[경제]"))
	var type_lbl := W.label(type_name, int(13 * u), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	badge_row.add_child(type_lbl)

	# Icon + Name
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", int(8 * u))
	cv.add_child(head)

	var icon_tex: Texture2D = T.relic_icon(str(item.get("id", "")))
	var icon_img := W.icon_rect(icon_tex, Vector2(30.0 * u, 30.0 * u), T.GOLD)
	head.add_child(icon_img)

	var name_txt: String = tr(str(item.get("name" if Settings.language == "en" else "name_ko", item.get("name", ""))))
	var name_lbl := W.label(name_txt, int(17 * u), T.GOLD if (is_owned or rarity == "RARE") else Color("fff8e8"), "title", HORIZONTAL_ALIGNMENT_LEFT, 800)
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	head.add_child(name_lbl)

	# Description (bright, crisp 14px ivory text for effortless reading)
	var desc_txt: String = tr(str(item.get("desc_en" if Settings.language == "en" else "desc", "")))
	var desc_lbl := W.label(desc_txt, int(14 * u), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc_lbl.custom_minimum_size = Vector2(0, 56.0 * u)
	cv.add_child(desc_lbl)

	cv.add_child(W.rule(u, 1))

	# Price and Balance Calculation
	var price_row := HBoxContainer.new()
	price_row.add_theme_constant_override("separation", int(6 * u))
	cv.add_child(price_row)

	var price_lbl := W.label(T.money(price), int(18 * u), T.GOLD if can_afford else T.TEXT_DIM, "money", HORIZONTAL_ALIGNMENT_LEFT, 800)
	price_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	price_row.add_child(price_lbl)

	if not is_owned:
		if can_afford:
			var remain: int = cur_m - price
			var remain_lbl := W.label(tr("잔액 %s") % T.money(remain), int(11 * u), T.TEXT_DIM, "money", HORIZONTAL_ALIGNMENT_RIGHT, 500)
			price_row.add_child(remain_lbl)
		else:
			var deficit: int = price - cur_m
			var deficit_lbl := W.label(tr("부족 %s") % T.money(deficit), int(11 * u), T.DANGER, "money", HORIZONTAL_ALIGNMENT_RIGHT, 600)
			price_row.add_child(deficit_lbl)

	# Action Button
	var btn: Button
	if is_owned:
		btn = W.button(tr("보유 중"), "secondary", int(13 * u), Vector2(0, 36.0 * u))
		btn.disabled = true
	elif can_afford:
		btn = W.button(tr("구매"), "primary", int(14 * u), Vector2(0, 36.0 * u))
		btn.pressed.connect(func(): _on_buy_pressed(item["id"]))
	else:
		btn = W.button(tr("자금 부족"), "secondary", int(12 * u), Vector2(0, 36.0 * u))
		btn.disabled = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buy_btns.append(btn)
	cv.add_child(btn)

	return p


func _on_buy_pressed(relic_id: String) -> void:
	var res: Dictionary = RelicManager.buy_relic(state, human_id, relic_id)
	if not res.get("ok", false):
		return

	Audio.play("relic_chime")
	Audio.play("chip_clink")
	relic_bought.emit(relic_id, int(res.get("price", 0)))
	_refresh_views()


func _on_reroll_pressed() -> void:
	var res: Dictionary = RelicManager.reroll_shop(state, human_id)
	if not res.get("ok", false):
		return

	Audio.play("shuffle")
	_refresh_views()


func _update_reroll_button() -> void:
	if _reroll_btn != null and is_instance_valid(_reroll_btn):
		var can_reroll: bool = RelicManager.can_afford_reroll(state, human_id)
		_reroll_btn.disabled = not can_reroll


func _refresh_views() -> void:
	var vp := get_viewport()
	var had_card_focus := false
	if vp != null:
		var fo := vp.gui_get_focus_owner()
		if fo != null and fo in _buy_btns:
			had_card_focus = true

	var cur_money: int = RelicManager.get_player_money(state, human_id)
	if _money_label != null and is_instance_valid(_money_label):
		_money_label.text = tr("보유 자금  %s") % T.money(cur_money)

	_update_reroll_button()
	_rebuild_cards()
	_rebuild_contraband()
	_rebuild_owned_strip()
	_wire_focus_neighbors()

	# 컨트롤러 포커스 복구: 구매 버튼이 재생성되거나 새로고침 버튼이 비활성화되었을 때 포커스가 사라지지 않도록 보장
	if vp != null:
		var cur_fo := vp.gui_get_focus_owner()
		var need_focus := had_card_focus or cur_fo == null or not is_instance_valid(cur_fo) or cur_fo.is_queued_for_deletion() or (cur_fo is BaseButton and (cur_fo as BaseButton).disabled)
		if need_focus:
			var target: Button = null
			for b in _buy_btns:
				if b != null and is_instance_valid(b) and not b.disabled:
					target = b
					break
			if target == null and _close_btn != null and is_instance_valid(_close_btn):
				target = _close_btn
			if target != null:
				target.grab_focus.call_deferred()


func _rebuild_contraband() -> void:
	if _contraband_box == null or not is_instance_valid(_contraband_box):
		return
	for c in _contraband_box.get_children():
		c.queue_free()
	var services: Array = RelicManager.get_contraband_offerings(state, human_id)
	for srv in services:
		var sid: String = str(srv.get("id", ""))
		var price: int = int(srv.get("price", 0))
		var can_use: bool = bool(srv.get("canUse", false))
		var used: bool = bool(srv.get("used", false))
		var prev_txt: String = str(srv.get("preview", ""))
		var title_txt: String = str(srv.get("name_en" if Settings.language == "en" else "name_ko", sid))
		var desc_txt: String = str(srv.get("desc_en" if Settings.language == "en" else "desc_ko", ""))

		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var accent := Color("d96b43") if sid == "forge_raid" else (Color("e0a94f") if sid == "forge_pip" else Color("5ba8d6"))
		var csb := W.sb(Color("17110df2") if not used else Color("0d0b0ae0"), Color(accent, 0.72) if can_use else Color(T.BRASS, 0.30), 1, int(8 * u), Vector4(10, 7, 10, 7))
		csb.border_width_left = 4
		csb.border_color = accent if not used else Color(T.BRASS, 0.3)
		card.add_theme_stylebox_override("panel", csb)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", int(8 * u))
		card.add_child(row)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", int(2 * u))
		var top_line := title_txt + (("  ·  " + prev_txt) if (prev_txt != "" and not used) else "")
		info.add_child(W.label(top_line, int(13 * u), Color("fff4dc") if not used else T.TEXT_DIM, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
		var dl := W.label(desc_txt, int(11 * u), Color("bfb39c"), "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD
		info.add_child(dl)
		row.add_child(info)

		var b_lbl: String = tr("완료") if used else (T.money(price) if can_use else T.money(price))
		var btn := W.button(b_lbl, "active" if can_use else "secondary", int(12 * u), Vector2(86.0 * u, 34.0 * u))
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.disabled = not can_use
		if can_use:
			btn.pressed.connect(func(): _on_contraband_pressed(sid))
			_buy_btns.append(btn)
		row.add_child(btn)
		_contraband_box.add_child(card)


func _on_contraband_pressed(service_id: String) -> void:
	var res: Dictionary = RelicManager.use_contraband(state, human_id, service_id)
	if not res.get("ok", false):
		return
	Audio.play_pitched("relic_chime", 1.19)
	Audio.play("card_snap")
	if _service_note != null and is_instance_valid(_service_note):
		_service_note.text = "✓ " + str(res.get("note", ""))
	contraband_used.emit(service_id, int(res.get("price", 0)))
	_refresh_views()


func _rebuild_owned_strip() -> void:
	if _owned_box == null or not is_instance_valid(_owned_box):
		return
	for c in _owned_box.get_children():
		c.queue_free()
	var owned: Array = RelicManager.get_player_relics(state, human_id)
	_owned_box.visible = not owned.is_empty()
	if owned.is_empty():
		return
	var lbl := W.label(tr("보유 유물 (매각 70%):"), int(12 * u), T.GOLD_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_owned_box.add_child(lbl)
	for item in owned:
		var rid: String = str(item.get("id", ""))
		var nm: String = tr(str(item.get("name" if Settings.language == "en" else "name_ko", rid)))
		var refund: int = RelicManager.sell_price(rid)
		var sb_btn := W.button("%s  ·  %s +%s" % [nm, tr("매각"), T.money(refund)], "secondary", int(11 * u), Vector2(0, 30.0 * u))
		sb_btn.pressed.connect(func(): _on_sell_pressed(rid))
		_owned_box.add_child(sb_btn)


func _on_sell_pressed(relic_id: String) -> void:
	var res: Dictionary = RelicManager.sell_relic(state, human_id, relic_id)
	if not res.get("ok", false):
		return
	Audio.play("coin")
	_refresh_views()


func _on_close_pressed() -> void:
	if _closed_once:
		return
	_closed_once = true
	if _close_btn != null and is_instance_valid(_close_btn):
		_close_btn.disabled = true
	Audio.play("coin")
	closed.emit()

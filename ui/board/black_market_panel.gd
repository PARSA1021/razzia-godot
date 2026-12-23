extends Control
## BlackMarketPanel — Screen (3) 부두 암시장
## Built on ModalFrame (LARGE): strictly bounded inside viewport at every resolution (1280x800..2560x1080) & UI scale (100%~130%).
## - Header: Title + Merchant flavor quote + non-button Cash Info Label (icon + MoneyLabel).
## - Section 1 (Relics): Responsive GridContainer (4 -> 3 -> 2 cols) + Reroll Secondary button alongside.
##   Every card has Grade Badge + Category Badge, MoneyLabel price, "구매 후 $X", Secondary/Disabled button with deficit reason.
##   Descriptions use AUTOWRAP_WORD_SMART with dynamic height (ZERO clipped text).
## - Section 2 (Hand Forgery / Contraband): Shows targeted hand card with localized venue name & die pips (e.g. "SNITCH GARDEN ⚀ → ⚂").
## - Section 3 (Owned Relics): Collapsible HFlowContainer with Danger Sell buttons + 2-step confirmation ("정말 매각?").
## - Footer: Info note + "건너뛰기" shortcut prompt + single Primary "다음 라운드로 ▸" CTA.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")
const Settings = preload("res://ui/settings.gd")
const RelicManager = preload("res://engine/relic_manager.gd")

signal closed
signal relic_bought(relic_id: String, price: int)
signal contraband_used(service_id: String, price: int)

## the dock fence speaks 하오체, terse; a different line each visit (by round) so the shop never greets you the same way twice in a row
const VENDOR_LINES := ["오늘 밤 부두에서 갓 들여온 물건들이오. 현금만 받소.", "물건은 좋소. 출처는 묻지 마시오.",
	"경찰 눈을 피해 들여온 거요. 오래 기다려 주진 않소.", "구경은 공짜요. 가져가려면 현금이오.", "단골이 되면 좋은 물건이 먼저 가오."]
var state: Dictionary = {}
var human_id: String = "P1"
var u: float = 1.0
var landscape: bool = true

var _frame: ModalFrame = null
var _money_label: MoneyLabel = null
var _reroll_btn: Button = null
var _offerings_grid: GridContainer = null
var _card_containers: Array = []
var _contraband_grid: GridContainer = null
var _service_note: Label = null
var _owned_toggle_btn: Button = null
var _owned_icons: HBoxContainer
var _owned_flow: HFlowContainer = null
var _owned_confirm_lbl: Label = null
var _pending_sell_id: String = ""
var _mom_box: PanelContainer = null
var _mom_btn: Button = null
var _mom_cashed := 0
var _owned_expanded: bool = true
var _buy_btns: Array = []
var _close_btn: Button = null
var _closed_once: bool = false


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_S):
		get_viewport().set_input_as_handled()
		_on_close_pressed()


var _first_visit := -1


func setup(p_state: Dictionary, p_human_id: String, p_scale: float = 1.0, p_landscape: bool = true) -> void:
	state = p_state
	human_id = p_human_id
	u = p_scale * Settings.ui_scale
	landscape = p_landscape
	_build_ui()


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 62

	_frame = ModalFrame.create(ModalFrame.SizePreset.LARGE, true, true)
	_frame.stack_owner = self
	_frame.close_requested.connect(_on_close_pressed)
	add_child(_frame)
	var hdr_right: HBoxContainer = _frame.header_right if _frame.header_right != null else (_frame.get_node("ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Header/RightSlot") as HBoxContainer)
	var body_box: VBoxContainer = _frame.body_box if _frame.body_box != null else (_frame.get_node("ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Body/Content") as VBoxContainer)
	var ftr_left: HBoxContainer = _frame.footer_left if _frame.footer_left != null else (_frame.get_node("ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Footer/LeftActions") as HBoxContainer)
	var ftr_right: HBoxContainer = _frame.footer_right if _frame.footer_right != null else (_frame.get_node("ModalLayer/Overlay/SafeArea/Center/Frame/Layout/Footer/RightActions") as HBoxContainer)
	_frame.configure(
		tr("부두 암시장"),
		tr("암거래상: '%s'") % tr(VENDOR_LINES[int(state.get("round", 0)) % VENDOR_LINES.size()]),
		u / maxf(0.5, Settings.ui_scale)
	)

	# Header right slot: Information-only Bankroll Label (NO button border!)
	var bank_row := HBoxContainer.new()
	bank_row.add_theme_constant_override("separation", 6)
	bank_row.add_child(W.icon_rect(T.system_icon("cat_economy"), Vector2(18.0 * u, 18.0 * u), T.GOLD))
	var bank_cap := W.label(tr("보유 자금"), int(round(maxf(12.0, 13.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 600)
	bank_row.add_child(bank_cap)
	_money_label = MoneyLabel.new()
	_money_label.preferred_px = int(round(maxf(18.0, 20.0 * u)))
	_money_label.min_px = 14
	_money_label.custom_minimum_size = Vector2(105.0 * u, 0)
	_money_label.set_money_value(RelicManager.get_player_money(state, human_id), MoneyLabel.Role.ACCENT, false, false)
	bank_row.add_child(_money_label)
	hdr_right.add_child(bank_row)

	# first visit only: what this place is, in one line (never shown again on this profile)
	if _first_visit < 0:
		_first_visit = 1 if Settings.first_time("black_market") else 0
	if _first_visit == 1:
		var tip := PanelContainer.new()
		tip.name = "FirstVisitTip"
		tip.add_theme_stylebox_override("panel", W.sb(T.WALNUT_HI, T.GOLD, 1, 8, Vector4(12, 6, 12, 6)))
		var tl := W.label(tr("처음 오셨군요: 유물은 사두면 알아서 발동하는 규칙 비틀기예요. 최대 %d칸, 팔면 값의 절반을 돌려받고, 다시 뽑기로 진열을 바꿀 수 있어요.") % RelicManager.max_slots(state), int(round(maxf(13.0, 14.0 * u))), T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.add_child(tl)
		body_box.add_child(tip)

	if RelicManager.momentum_on(state):          # v44: the first thing to settle here: cash the streak in, or carry it on
		_mom_box = PanelContainer.new()
		_mom_box.name = "MomentumBox"
		body_box.add_child(_mom_box)

	# --- Section 1: Relics header + Secondary Reroll button ---
	var rel_hdr := HBoxContainer.new()
	rel_hdr.add_theme_constant_override("separation", 10)
	var rel_title := W.label(tr("암시장 유물"), int(round(maxf(15.0, 16.0 * u))), T.TEXT, "title", HORIZONTAL_ALIGNMENT_LEFT, 800)
	rel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rel_hdr.add_child(rel_title)
	_owned_icons = HBoxContainer.new()                # v40: my relics at the top, no scrolling to remember what I have
	_owned_icons.name = "OwnedIcons"
	_owned_icons.add_theme_constant_override("separation", 8)
	_owned_icons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rel_hdr.add_child(_owned_icons)

	_reroll_btn = W.button(tr("새로고침 %s") % T.money(RelicManager.REROLL_PRICE), "secondary", int(round(maxf(13.0, 13.0 * u))), Vector2(150.0 * u, 44.0))
	_reroll_btn.pressed.connect(_on_reroll_pressed)
	rel_hdr.add_child(_reroll_btn)
	body_box.add_child(rel_hdr)

	_offerings_grid = GridContainer.new()
	_offerings_grid.add_theme_constant_override("h_separation", int(round(10.0 * u)))
	_offerings_grid.add_theme_constant_override("v_separation", int(round(10.0 * u)))
	_offerings_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.add_child(_offerings_grid)

	# --- Section 2: Hand Forgery / Contraband ---
	var cb_hdr := HBoxContainer.new()
	cb_hdr.add_theme_constant_override("separation", 8)
	cb_hdr.add_child(W.label(tr("손패 개조"), int(round(maxf(14.0, 15.0 * u))), T.TEXT, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
	_service_note = W.label("", int(round(maxf(12.0, 12.0 * u))), T.OK, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700)
	_service_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cb_hdr.add_child(_service_note)
	body_box.add_child(cb_hdr)

	_contraband_grid = GridContainer.new()
	_contraband_grid.add_theme_constant_override("h_separation", int(round(10.0 * u)))
	_contraband_grid.add_theme_constant_override("v_separation", int(round(8.0 * u)))
	_contraband_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.add_child(_contraband_grid)

	# --- Section 3: Collapsible Owned Relics (with Danger Sell + 2-step confirmation) ---
	var owned_hdr := HBoxContainer.new()
	owned_hdr.add_theme_constant_override("separation", 8)
	_owned_toggle_btn = W.button(tr("보유 유물"), "ghost", int(round(maxf(13.0, 14.0 * u))), Vector2(0, 44.0))
	_owned_toggle_btn.pressed.connect(func():
		_owned_expanded = not _owned_expanded
		_rebuild_owned_strip())
	owned_hdr.add_child(_owned_toggle_btn)
	_owned_confirm_lbl = W.label("", int(round(maxf(12.0, 13.0 * u))), T.DANGER, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	_owned_confirm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_owned_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	owned_hdr.add_child(_owned_confirm_lbl)
	body_box.add_child(owned_hdr)

	_owned_flow = HFlowContainer.new()
	_owned_flow.add_theme_constant_override("h_separation", 8)
	_owned_flow.add_theme_constant_override("v_separation", 8)
	_owned_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_box.add_child(_owned_flow)

	# --- Footer: Info note (left) + Secondary Skip button & single Primary CTA button (right) ---
	var hint_lbl := W.label(
		KoreanWrap.wrap_text(tr("가진 유물은 게임이 끝나면 값의 50%로 정산돼요. 한도: 결투 보너스 합계 +3, 이자·배당·추격금 합계 라운드당 $5,000.") if RelicManager.momentum_on(state) else tr("가진 유물은 게임이 끝나면 값의 50%가 자산으로 정산돼요. 유물 결투 보너스는 합쳐서 최대 +3이에요.")),
		int(round(maxf(12.0, 13.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500
	)
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ftr_left.add_child(hint_lbl)

	var skip_shop_btn := W.button(tr("건너뛰기"), "secondary", int(round(maxf(13.0, 14.0 * u))), Vector2(130.0 * u, 46.0))
	InputPrompt.bind_button(skip_shop_btn, tr("건너뛰기"), "skip")
	skip_shop_btn.pressed.connect(_on_close_pressed)
	ftr_right.add_child(skip_shop_btn)

	_close_btn = W.button(tr("다음 라운드로 →"), "primary", int(round(maxf(15.0, 16.0 * u))), Vector2(190.0 * u, 46.0))
	_close_btn.pressed.connect(_on_close_pressed)
	ftr_right.add_child(_close_btn)

	resized.connect(_on_resized)
	_rebuild_all_sections()
	W.arm_focus(_close_btn, 0.3)


func _calc_card_cols() -> int:
	var vp_w := size.x if size.x > 100.0 else (get_viewport_rect().size.x if is_inside_tree() else 1280.0)
	var modal_w := minf(vp_w * 0.80, 1100.0)
	var min_card_w := 230.0 * Settings.ui_scale
	if modal_w >= min_card_w * 4.0:
		return 4
	if modal_w >= min_card_w * 3.0:
		return 3
	return 2 if modal_w >= min_card_w * 1.9 else 1


func _on_resized() -> void:
	if _offerings_grid != null and is_instance_valid(_offerings_grid):
		_offerings_grid.columns = _calc_card_cols()
	if _contraband_grid != null and is_instance_valid(_contraband_grid):
		_contraband_grid.columns = mini(3, _calc_card_cols())


func _rebuild_all_sections() -> void:
	_on_resized()
	_rebuild_cards()
	_rebuild_momentum()
	_rebuild_contraband()
	_rebuild_owned_strip()
	_update_reroll_button()
	_wire_focus_neighbors()
	if _frame != null and is_instance_valid(_frame):
		_frame.refresh_layout()


func _rebuild_cards() -> void:
	for c in _offerings_grid.get_children():
		c.queue_free()
	_buy_btns.clear()
	_card_containers.clear()

	var offerings: Array = RelicManager.get_shop_offerings(state, human_id)
	for item in offerings:
		var card_view := _build_relic_card(item)
		_offerings_grid.add_child(card_view)
		_card_containers.append(card_view)


func _build_relic_card(item: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var is_owned: bool = bool(item.get("owned", false))
	var can_afford: bool = bool(item.get("canAfford", false))
	var rarity: String = str(item.get("rarity", "COMMON"))
	var price: int = int(item.get("price", 0))
	var base_price: int = int(item.get("basePrice", price))
	var disc_pct: int = int(item.get("discountPct", 0))
	var disc_reason: String = str(item.get("discountReason", ""))
	var syn_with: Array = item.get("synergyWith", []) if (item.get("synergyWith", null) is Array) else []
	var completes_set: bool = bool(item.get("completesSet", false))
	var is_syn: bool = (not is_owned) and (not syn_with.is_empty() or completes_set)
	var cur_m: int = RelicManager.get_player_money(state, human_id)

	# v5 rarity treatment: each grade has its own lacquer, a thick top band in its colour and (RARE) a warm glow,
	# so value reads before any word does. Cards you cannot buy right now sink back (never colour alone: the button says why).
	var rar_col: Color = {"COMMON": T.GOLD_DIM, "UNCOMMON": Color("7fc8c0"), "RARE": T.GOLD, "LEGENDARY": Color("f28b50")}.get(rarity, T.GOLD_DIM)
	var rar_bg: Color = {"COMMON": T.BG_PANEL, "UNCOMMON": T.BG_PANEL, "RARE": T.BG_PANEL_2, "LEGENDARY": T.WALNUT}.get(rarity, T.BG_PANEL)
	var highlight := rarity == "RARE" or rarity == "LEGENDARY" or is_syn or disc_reason == "UNDERDOG"
	var border_col: Color = T.GOLD if (highlight and can_afford) else Color(rar_col, 0.55)
	var csb := W.sb(rar_bg, border_col, 2 if highlight else 1, 8, Vector4(12, 10, 12, 10))
	csb.border_width_top = int(round(maxf(4.0, 5.0 * u)))
	csb.border_color = border_col
	if (rarity == "RARE" or rarity == "LEGENDARY") and not is_owned:
		csb.shadow_color = Color(T.GOLD, 0.22)
		csb.shadow_size = int(round(10.0 * u))
	p.add_theme_stylebox_override("panel", csb)
	if not is_owned and not can_afford and not bool(item.get("slotsFull", false)):
		p.modulate = Color(0.72, 0.72, 0.72, 1.0)
	# hover / focus: the card lifts toward you a little (no movement with reduced motion)
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.mouse_entered.connect(func(): _lift_card(p, true))
	p.mouse_exited.connect(func(): _lift_card(p, false))

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", int(round(7.0 * u)))
	p.add_child(cv)

	# Badges row (Grade Badge + Category Badge + optional Synergy/Discount Badge)
	var badge_row := HFlowContainer.new()
	badge_row.add_theme_constant_override("h_separation", 6)
	badge_row.add_theme_constant_override("v_separation", 4)
	badge_row.add_child(UIBadge.make_rarity(rarity, u * 0.9))
	badge_row.add_child(UIBadge.make_category(str(item.get("type", "ECONOMY")), u * 0.9))
	if not is_owned and disc_pct > 0:
		# the badge names the reason (who gets it and why), not just the percent
		var dtxt := (tr("추격자 특가 -%d%%") % disc_pct) if disc_reason == "UNDERDOG" else ((tr("경제 2세트 할인 -%d%%") % disc_pct) if disc_reason == "SET_ECONOMY" else (tr("할인 -%d%%") % disc_pct))
		badge_row.add_child(UIBadge.make_status(dtxt, "", T.WALNUT_HI, Color("ff9e66"), Color("ffd4a8"), u * 0.86))
	elif completes_set:
		badge_row.add_child(UIBadge.make_status(tr("2세트 완성!"), "cat_synergy", T.WALNUT_HI, T.GOLD, T.GOLD, u * 0.86))
	elif is_syn:
		badge_row.add_child(UIBadge.make_status(tr("내 유물과 연결"), "cat_synergy", Color("1e1428"), Color("b88cff"), T.GOLD_LIGHT, u * 0.86))
	cv.add_child(badge_row)

	# Icon + Name
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	var rid := str(item.get("id", ""))
	head.add_child(W.icon_rect(T.relic_icon(rid), Vector2(28.0 * u, 28.0 * u), T.GOLD))
	var name_lbl := AutoFitLabel.new()
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.preferred_px = int(round(maxf(15.0, 16.0 * u)))
	name_lbl.min_px = 12
	name_lbl.font_kind = "display"
	name_lbl.font_weight = 800
	name_lbl.add_theme_color_override("font_color", T.TEXT)
	name_lbl.set_fit_text(RelicManager.display_name(rid))
	head.add_child(name_lbl)
	cv.add_child(head)

	# Synergy partner hint line (shows WHICH owned relic this combos with)
	if is_syn:
		# v44: the partner AND what the two do together (RelicManager.RELIC_LINKS); no real link, no badge
		var syn_line := ""
		if not syn_with.is_empty():
			var mate := str(syn_with[0])
			syn_line = "%s: %s" % [RelicManager.display_name(mate), str(RelicManager.link_between(state, rid, mate).get("en" if Settings.language == "en" else "ko", ""))]
			if syn_with.size() > 1:
				syn_line += tr(" (외 %d)") % (syn_with.size() - 1)
		if syn_line != "":
			var sl := W.label(KoreanWrap.wrap_text(syn_line), int(round(maxf(12.0, 12.0 * u))), T.GOLD_LIGHT if not completes_set else T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cv.add_child(sl)

	# Description (KoreanWrap + WORD_SMART, dynamic height — NEVER clipped or broken mid-word!)
	var desc_txt: String = tr(str(item.get("desc_en" if Settings.language == "en" else "desc", "")))
	var desc_lbl := W.label(KoreanWrap.wrap_text(desc_txt), int(round(maxf(14.0, 14.0 * u))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(desc_lbl)

	cv.add_child(W.rule(u, 1))

	# Price (large MoneyLabel) + discount comparison + "구매 후 $X" (>= 12px)
	var price_col := VBoxContainer.new()
	price_col.add_theme_constant_override("separation", 2)
	var price_row := HBoxContainer.new()
	price_row.add_theme_constant_override("separation", 6)
	var price_ml := MoneyLabel.new()
	price_ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	price_ml.preferred_px = int(round(maxf(18.0, 19.0 * u)))
	price_ml.min_px = 14
	price_ml.custom_minimum_size = Vector2(maxf(84.0, 92.0 * u), 0)      # room for "$15,000": without it some prices fell back to "$9K"
	price_ml.set_money_value(price, MoneyLabel.Role.ACCENT if can_afford else MoneyLabel.Role.MUTED, false, false)
	price_row.add_child(price_ml)
	if not is_owned and disc_pct > 0 and base_price > price:
		var orig_lbl := W.label(tr("정가 %s") % T.money(base_price), int(round(maxf(12.0, 12.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		orig_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		price_row.add_child(orig_lbl)
	price_col.add_child(price_row)
	if not is_owned and can_afford:
		var remain := cur_m - price
		var rem_lbl := W.label(tr("구매 후 %s") % T.money(remain), int(round(maxf(12.0, 12.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		price_col.add_child(rem_lbl)
	cv.add_child(price_col)

	# Action button: Secondary for Buy, Disabled + deficit reason when unaffordable (1 Primary stays in footer)
	var btn: Button
	if is_owned:
		btn = W.button(tr("보유 중"), "secondary", int(round(maxf(13.0, 13.0 * u))), Vector2(0, 44.0))
		btn.disabled = true
	elif can_afford:
		btn = W.button(tr("구매"), "secondary", int(round(maxf(14.0, 14.0 * u))), Vector2(0, 44.0))
		btn.pressed.connect(func(): _on_buy_pressed(rid, price))
	elif bool(item.get("slotsFull", false)):
		# All relic slots taken: offer a trade (sell one, buy this) instead of a dead "not enough cash" button
		btn = W.button(tr("교체하기"), "secondary", int(round(maxf(13.0, 13.0 * u))), Vector2(0, 44.0))
		btn.tooltip_text = RelicManager.reason_text("SLOTS_FULL", "", RelicManager.max_slots(state))
		btn.pressed.connect(func(): _open_swap(rid))
	else:
		var deficit := price - cur_m
		btn = W.button(tr("자금 부족 −%s") % T.money(deficit), "secondary", int(round(maxf(12.0, 12.0 * u))), Vector2(0, 44.0))
		btn.disabled = true
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buy_btns.append(btn)
	cv.add_child(btn)
	return p


## 기세: what I hold, what it pays now, what one more step would pay and what a failed round would leave.
func _rebuild_momentum() -> void:
	if _mom_box == null or not is_instance_valid(_mom_box):
		return
	for c in _mom_box.get_children():
		_mom_box.remove_child(c)
		c.queue_free()
	_mom_btn = null
	var lv := RelicManager.momentum_level(state, human_id)
	var pay := RelicManager.momentum_pay(state, human_id)
	_mom_box.add_theme_stylebox_override("panel", W.sb(T.WALNUT_HI if pay > 0 else T.BG_PANEL, T.GOLD if pay > 0 else T.FRAME_MUTED, 2 if pay > 0 else 1, 8, Vector4(14, 8, 14, 8)))
	var row: BoxContainer = HBoxContainer.new() if landscape else VBoxContainer.new()
	row.add_theme_constant_override("separation", int(round(16.0 * u)) if landscape else 6)
	_mom_box.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	left.add_child(W.label(tr("기세 %d") % lv, int(round(maxf(18.0, 20.0 * u))), T.GOLD if lv > 0 else T.TEXT_DIM, "title", HORIZONTAL_ALIGNMENT_LEFT, 800))
	left.add_child(W.label("%d / %d" % [lv, RelicManager.MOMENTUM_MAX], int(round(maxf(13.0, 13.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))
	var chips := ChipStack.new()
	chips.name = "MomentumChips"
	chips.u = u
	chips.custom_minimum_size = Vector2(62.0, 84.0) * u
	chips.size = chips.custom_minimum_size
	chips.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chips.set_level(lv, false)
	row.add_child(chips)
	row.add_child(left)
	var lines: Array = []
	if _mom_cashed > 0:
		lines.append(tr("%s 챙겼어요. 다음 성공부터 새로 쌓여요.") % T.money(_mom_cashed))
	elif lv <= 0:
		lines.append(tr("직전과 다른 방식으로 성공하면 +1, 실패하면 -2. 2부터 돈으로 챙길 수 있어요."))
	else:
		var last := RelicManager.momentum_last(state, human_id)
		var kinds := {"SOLO": "독차지", "DEAL": "합의", "DUEL": "결투 승리", "RAID": "단속 성공"}
		var others: Array = []
		for k in kinds:
			if k != last or RelicManager.has_relic(state, human_id, "hot_hand"):
				others.append(tr(kinds[k]))
		if lv < RelicManager.MOMENTUM_MAX:
			lines.append(tr("%s 중 하나를 해내면 기세 %d · %s") % [" · ".join(others), lv + 1, T.money(RelicManager.momentum_pay(state, human_id, lv + 1))])
		else:
			lines.append(tr("최고예요. 더 들고 있어도 커지지 않아요."))
		var drop := maxi(0, lv - RelicManager.MOMENTUM_FAIL)
		lines.append(tr("실패하면 기세 %d (%s) · 그냥 나가면 그대로 이어져요") % [drop, T.money(RelicManager.momentum_pay(state, human_id, drop))])
	var txt := W.label(KoreanWrap.wrap_text("\n".join(lines)), int(round(maxf(13.0, 14.0 * u))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	txt.name = "MomentumText"
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(txt)
	if pay > 0:
		_mom_btn = W.button(tr("챙기기 +%s") % T.money(pay), "secondary", int(round(maxf(14.0, 15.0 * u))), Vector2(170.0 * u, 46.0))
		_mom_btn.name = "MomentumBank"
		_mom_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_mom_btn.pressed.connect(_on_bank_pressed)
		row.add_child(_mom_btn)


const ChipStack = preload("res://ui/fx/chip_stack.gd")
var _push: Control = null


## v45 prototype: the chips I pushed go to the cash window one by one, from the top, and the purse steps by what each of them was
## worth (the engine has already paid the whole amount; this only shows it). Any other money move here ends it at once.
func _push_chips(from: Array, sizes: Vector2, steps: Array, before: int, after: int) -> void:
	_end_push()
	if Settings.reduce_motion or from.is_empty() or _money_label == null or not is_instance_valid(_money_label) or not is_inside_tree():
		_money_fx(before)
		return
	_push = Control.new()
	_push.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_push.top_level = true
	_push.z_index = 60
	_money_label.add_child(_push)                    # same canvas layer as the figure they run to
	var to := _money_label.get_global_rect().get_center()
	var n := from.size()
	var done := [0]
	var sum := [before]
	_money_label.set_money_value(before, MoneyLabel.Role.ACCENT, false, false)
	for i in range(n - 1, -1, -1):
		var c := Chip.new()
		c.size = sizes
		c.col = ChipStack.CHIP[i % 5]
		c.position = from[i] - sizes * 0.5
		_push.add_child(c)
		_push.move_child(c, 0)
		var k := n - 1 - i
		var tw := c.create_tween()
		tw.tween_interval(Settings.dur(0.09) * float(k) + 0.001)
		tw.tween_property(c, "position", to - sizes * 0.5, Settings.dur(0.3) + 0.001).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.tween_callback(func():
			c.visible = false
			done[0] += 1
			sum[0] += int(steps[i])
			Audio.play_combo("chip_clink", done[0] * 2)
			if done[0] >= n:
				_end_push()
				Audio.play("cash_big" if n >= 4 else "ching")
			elif is_instance_valid(_money_label):
				_money_label.set_money_value(int(sum[0]), MoneyLabel.Role.ACCENT, false, false))


func _end_push() -> void:
	if _push != null and is_instance_valid(_push):
		_push.queue_free()
		if _money_label != null and is_instance_valid(_money_label):
			_money_label.set_money_value(RelicManager.get_player_money(state, human_id), MoneyLabel.Role.ACCENT, false, false)
	_push = null


class Chip extends Control:
	const Stack = preload("res://ui/fx/chip_stack.gd")
	var col := Color.WHITE

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Stack.draw_chip(self, size * 0.5, size, col, 0.0, 1.0)


## The page stays where it was while its sections are rebuilt (the focus moving across half-laid-out buttons scrolled it to the end).
func _hold_scroll(at: int) -> void:
	for i in 4:
		if _frame == null or not is_instance_valid(_frame) or not is_inside_tree():
			return
		_frame.body_scroll.scroll_vertical = at
		await get_tree().process_frame


func _on_bank_pressed() -> void:
	var at: int = _frame.body_scroll.scroll_vertical if _frame != null else 0
	var chips = _mom_box.find_child("MomentumChips", true, false)
	var from: Array = []
	var steps: Array = []
	var csz := Vector2.ZERO
	if chips != null:
		csz = chips.chip_size()
		for i in range(chips.level):
			from.append(chips.global_position + chips.chip_pos(i))
			steps.append(RelicManager.momentum_pay(state, human_id, i + 1) - (RelicManager.momentum_pay(state, human_id, i) if i > 0 else 0))
	var m0: int = RelicManager.get_player_money(state, human_id)
	var res: Dictionary = RelicManager.bank_momentum(state, human_id)
	if not res.get("ok", false):
		return
	_mom_cashed = int(res["amount"])
	_refresh_views()
	if _close_btn != null and is_instance_valid(_close_btn):
		(func():
			if is_instance_valid(_close_btn):
				_close_btn.grab_focus()).call_deferred()          # stay at the top of the page: the shelf is the next thing to read
	_push_chips(from, csz, steps, m0, m0 + int(res["amount"]))
	_hold_scroll(at)


func _rebuild_contraband() -> void:
	for c in _contraband_grid.get_children():
		c.queue_free()
	var services: Array = RelicManager.get_contraband_offerings(state, human_id)
	var cur_m: int = RelicManager.get_player_money(state, human_id)
	for srv in services:
		var sid: String = str(srv.get("id", ""))
		var price: int = int(srv.get("price", 0))
		var can_use: bool = bool(srv.get("canUse", false))
		var used: bool = bool(srv.get("used", false))
		var bar_nm: String = str(srv.get("barName", ""))
		var old_d: int = int(srv.get("oldDie", 0))
		var new_d: int = int(srv.get("newDie", 0))
		var title_txt: String = str(srv.get("name_en" if Settings.language == "en" else "name_ko", sid))
		var desc_txt: String = str(srv.get("desc_en" if Settings.language == "en" else "desc_ko", ""))

		# Uniform neutral border (no arbitrary meaningless color differences)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", W.sb(T.BG_PANEL, T.FRAME_MUTED, 1, 6, Vector4(10, 8, 10, 8)))

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 5)
		card.add_child(vb)

		var top_lbl := AutoFitLabel.new()
		top_lbl.preferred_px = int(round(maxf(14.0, 14.0 * u)))
		top_lbl.min_px = 12
		top_lbl.add_theme_color_override("font_color", T.TEXT if not used else T.TEXT_DIM)
		top_lbl.set_fit_text(title_txt)
		vb.add_child(top_lbl)

		# Clear target card + before/after die face preview using 24px SVG textures in RichTextLabel (ZERO broken □!)
		var dpx := int(round(maxf(16.0, 18.0 * u)))
		var bbcode_str := ""
		if not used and bar_nm != "" and old_d > 0:
			var d1_img := T.die_bbcode(old_d, dpx)
			var d2_img := T.die_bbcode(new_d, dpx)
			if sid == "forge_raid":
				bbcode_str = "%s %s → %s %s" % [bar_nm, d1_img, tr("단속"), d2_img]
			else:
				bbcode_str = "%s %s → %s" % [bar_nm, d1_img, d2_img]
		elif not used:
			bbcode_str = KoreanWrap.wrap_text(str(srv.get("preview", "")))
		if bbcode_str != "":
			var pv_rtl := RichTextLabel.new()
			pv_rtl.bbcode_enabled = true
			pv_rtl.fit_content = true
			pv_rtl.scroll_active = false
			pv_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pv_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pv_rtl.add_theme_font_override("normal_font", T.font("ui", 700))
			pv_rtl.add_theme_font_size_override("normal_font_size", int(round(maxf(13.0, 13.0 * u))))
			pv_rtl.add_theme_color_override("default_color", T.GOLD)
			pv_rtl.text = bbcode_str
			vb.add_child(pv_rtl)

		var dl := W.label(KoreanWrap.wrap_text(desc_txt), int(round(maxf(12.0, 12.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(dl)

		var used_other: bool = bool(srv.get("usedOther", false))
		var b_lbl := tr("완료") if used else (T.money(price) if can_use else (tr("이번 라운드 공작 완료") if used_other else (tr("자금 부족 −%s") % T.money(maxi(0, price - cur_m)) if cur_m < price else tr("대상 없음"))))
		var btn := W.button(b_lbl, "secondary", int(round(maxf(12.0, 13.0 * u))), Vector2(0, 44.0))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.disabled = not can_use
		if can_use:
			btn.pressed.connect(func(): _on_contraband_pressed(sid))
			_buy_btns.append(btn)
		vb.add_child(btn)
		_contraband_grid.add_child(card)


func _rebuild_owned_strip() -> void:
	for c in _owned_flow.get_children():
		c.queue_free()
	var owned: Array = RelicManager.get_player_relics(state, human_id)
	var has_owned := not owned.is_empty()
	for c in _owned_icons.get_children():
		c.queue_free()
	_owned_icons.add_child(W.label(tr("내 유물 %d / %d") % [owned.size(), RelicManager.max_slots(state)], int(round(maxf(13.0, 13.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 700))
	for r in owned:
		var ic := W.icon_rect(T.relic_icon(str(r.get("id", ""))), Vector2(24.0 * u, 24.0 * u), T.GOLD)
		ic.mouse_filter = Control.MOUSE_FILTER_STOP
		ic.tooltip_text = "%s — %s" % [RelicManager.display_name(str(r.get("id", ""))), tr(str(r.get("desc_en" if Settings.language == "en" else "desc", "")))]
		_owned_icons.add_child(ic)
	_owned_toggle_btn.visible = has_owned
	_owned_flow.visible = has_owned and _owned_expanded
	_owned_confirm_lbl.visible = has_owned
	if not has_owned:
		_pending_sell_id = ""
		_owned_confirm_lbl.text = ""
		return
	_owned_toggle_btn.text = (tr("보유 유물 (%d) ▼") if _owned_expanded else tr("보유 유물 (%d) ▶")) % owned.size()
	if _pending_sell_id != "":
		var sv := RelicManager.sell_price(_pending_sell_id)
		_owned_confirm_lbl.text = KoreanWrap.wrap_text(tr("'%s' · %s에 팔까요? 한 번 더 누르면 확정돼요.") % [RelicManager.display_name(_pending_sell_id), T.money(sv)])
	else:
		_owned_confirm_lbl.text = ""

	for r in owned:
		var rid := str(r.get("id", ""))
		var nm := RelicManager.display_name(rid)
		var sell_val := RelicManager.sell_price(rid)
		var is_confirm := (_pending_sell_id == rid)

		var item_box := PanelContainer.new()
		item_box.set_meta("relic_id", rid)
		item_box.add_theme_stylebox_override("panel", W.sb(T.WALNUT if is_confirm else T.BG_PANEL, T.RAID_RED if is_confirm else T.FRAME_MUTED, 1, 5, Vector4(8, 5, 8, 5)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(W.icon_rect(T.relic_icon(rid), Vector2(18.0 * u, 18.0 * u), T.GOLD))
		row.add_child(W.label(nm, int(round(maxf(12.0, 13.0 * u))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))

		var sell_txt := (tr("매각 확정 %s") if is_confirm else tr("매각 %s")) % T.money(sell_val)
		var sell_btn := W.button(sell_txt, "danger", int(round(maxf(12.0, 12.0 * u))), Vector2(0, 44.0))
		sell_btn.pressed.connect(func(): _on_sell_clicked(rid))
		row.add_child(sell_btn)
		item_box.add_child(row)
		_owned_flow.add_child(item_box)
	if _frame != null and is_instance_valid(_frame):
		_frame.refresh_layout()


## Money leaving / entering the wallet: the bankroll counts to the new figure, a -$X / +$X slip rises from it in red / green,
## and the register sounds. The engine already changed the money; this only shows it.
func _money_fx(before: int) -> void:
	_end_push()
	var after: int = RelicManager.get_player_money(state, human_id)
	var delta := after - before
	if delta == 0 or _money_label == null or not is_instance_valid(_money_label):
		return
	Audio.play("spend" if delta < 0 else "ching")
	if Settings.reduce_motion or not _money_label.is_inside_tree():
		return
	var ml := _money_label
	var tw := ml.create_tween()
	tw.tween_method(func(v: float):
		if is_instance_valid(ml):
			ml.set_money_value(int(round(v / 1000.0)) * 1000, MoneyLabel.Role.ACCENT, false, false), float(before), float(after), 0.35)
	tw.tween_callback(func():
		if is_instance_valid(ml):
			ml.set_money_value(after, MoneyLabel.Role.ACCENT, false, false))
	var slip := Label.new()
	slip.text = ("-" if delta < 0 else "+") + T.money(absi(delta))
	slip.add_theme_font_override("font", T.font("money", 800))
	slip.add_theme_font_size_override("font_size", int(round(maxf(18.0, 20.0 * u))))
	slip.add_theme_color_override("font_color", T.DANGER if delta < 0 else T.OK)
	slip.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	slip.add_theme_constant_override("outline_size", 4)
	slip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ml.add_child(slip)
	slip.position = Vector2(0, -6.0 * u)
	var st := slip.create_tween().set_parallel(true)
	st.tween_property(slip, "position:y", -34.0 * u, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	st.tween_property(slip, "modulate:a", 0.0, 0.7).set_delay(0.25)
	st.chain().tween_callback(slip.queue_free)


func _on_sell_clicked(rid: String) -> void:
	if _pending_sell_id != rid:
		_pending_sell_id = rid
		Audio.play("click")
		_rebuild_owned_strip()
		return
	_pending_sell_id = ""
	var m0: int = RelicManager.get_player_money(state, human_id)
	var res: Dictionary = RelicManager.sell_relic(state, human_id, rid)
	if res.get("ok", false):
		Audio.play("chip_clink")
		_refresh_views()
		_money_fx(m0)


## v27: a purchase is asked once first ("이 유물을 살까요?"), with price, money now and money after.
func _on_buy_pressed(relic_id: String, price: int = -1) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 11            # ModalFrame draws on layer 10
	add_child(layer)
	var dlg = preload("res://ui/board/buy_confirm_dialog.gd").new()
	layer.add_child(dlg)
	dlg.tree_exited.connect(layer.queue_free)
	var focus_back: Control = get_viewport().gui_get_focus_owner()
	dlg.confirmed.connect(func(): _do_buy(relic_id))
	dlg.cancelled.connect(func():
		Audio.play("click")
		if focus_back != null and is_instance_valid(focus_back) and focus_back.is_visible_in_tree():
			focus_back.grab_focus())
	var m_now: int = RelicManager.get_player_money(state, human_id)
	dlg.open(relic_id, price if price >= 0 else 0, m_now)


func _do_buy(relic_id: String) -> void:
	var m0: int = RelicManager.get_player_money(state, human_id)
	var res: Dictionary = RelicManager.buy_relic(state, human_id, relic_id)
	if not res.get("ok", false):
		return
	_pending_sell_id = ""
	Audio.play("relic_chime")
	relic_bought.emit(relic_id, int(res.get("price", 0)))
	_refresh_views()
	_money_fx(m0)
	_celebrate_owned(relic_id)


func _open_swap(relic_id: String) -> void:
	# ModalFrame draws on its own CanvasLayer (layer 10): the dialog needs a layer above it to be seen
	var layer := CanvasLayer.new()
	layer.layer = 11
	add_child(layer)
	var dlg = preload("res://ui/relic_swap_dialog.gd").new()
	layer.add_child(dlg)
	dlg.tree_exited.connect(layer.queue_free)
	dlg.swapped.connect(func(res: Dictionary):
		_pending_sell_id = ""
		Audio.play("relic_chime")
		relic_bought.emit(relic_id, int(res.get("price", 0)))
		_refresh_views()
		_celebrate_owned(relic_id))
	dlg.open(state, human_id, relic_id)


func _on_reroll_pressed() -> void:
	var m0: int = RelicManager.get_player_money(state, human_id)
	var res: Dictionary = RelicManager.reroll_shop(state, human_id)
	if not res.get("ok", false):
		return
	_pending_sell_id = ""
	Audio.play("shuffle")
	_refresh_views()
	_money_fx(m0)


func _on_contraband_pressed(service_id: String) -> void:
	var m0: int = RelicManager.get_player_money(state, human_id)
	var res: Dictionary = RelicManager.use_contraband(state, human_id, service_id)
	if not res.get("ok", false):
		return
	Audio.play_pitched("relic_chime", 1.19)
	Audio.play("card_snap")
	if _service_note != null and is_instance_valid(_service_note):
		_service_note.text = "✓ " + str(res.get("note", ""))
	contraband_used.emit(service_id, int(res.get("price", 0)))
	_refresh_views()
	_money_fx(m0)


func _update_reroll_button() -> void:
	if _reroll_btn != null and is_instance_valid(_reroll_btn):
		var cur_m := RelicManager.get_player_money(state, human_id)
		var can_reroll := RelicManager.can_afford_reroll(state, human_id)
		_reroll_btn.disabled = not can_reroll
		if can_reroll:
			_reroll_btn.text = tr("새로고침 %s") % T.money(RelicManager.REROLL_PRICE)
		else:
			_reroll_btn.text = tr("자금 부족 −%s") % T.money(maxi(0, RelicManager.REROLL_PRICE - cur_m))


func _refresh_views() -> void:
	var cur_money: int = RelicManager.get_player_money(state, human_id)
	if _money_label != null and is_instance_valid(_money_label):
		_money_label.set_money_value(cur_money, MoneyLabel.Role.ACCENT, false, false)
	_rebuild_all_sections()
	if _close_btn != null and is_instance_valid(_close_btn):
		var target: Button = _close_btn
		for b in _buy_btns:
			if b != null and is_instance_valid(b) and not b.disabled:
				target = b
				break
		target.grab_focus.call_deferred()


func _wire_focus_neighbors() -> void:
	var active_buys: Array = []
	for b in _buy_btns:
		if b != null and is_instance_valid(b) and not b.disabled:
			active_buys.append(b)
	for i in range(active_buys.size()):
		var cur: Button = active_buys[i]
		var prev: Button = active_buys[(i - 1 + active_buys.size()) % active_buys.size()]
		var nxt: Button = active_buys[(i + 1) % active_buys.size()]
		cur.focus_neighbor_left = cur.get_path_to(prev)
		cur.focus_neighbor_right = cur.get_path_to(nxt)
		if _reroll_btn != null and is_instance_valid(_reroll_btn) and not _reroll_btn.disabled:
			cur.focus_neighbor_top = cur.get_path_to(_reroll_btn)
		elif _mom_btn != null and is_instance_valid(_mom_btn):
			cur.focus_neighbor_top = cur.get_path_to(_mom_btn)
		if _close_btn != null and is_instance_valid(_close_btn):
			cur.focus_neighbor_bottom = cur.get_path_to(_close_btn)
	if _mom_btn != null and is_instance_valid(_mom_btn):          # the pad reaches the cash-in button from the shelf and the footer
		var below: Button = _reroll_btn if (_reroll_btn != null and is_instance_valid(_reroll_btn) and not _reroll_btn.disabled) else (active_buys[0] if not active_buys.is_empty() else _close_btn)
		_mom_btn.focus_neighbor_bottom = _mom_btn.get_path_to(below)
		below.focus_neighbor_top = below.get_path_to(_mom_btn)
	if _close_btn != null and is_instance_valid(_close_btn) and not active_buys.is_empty():
		_close_btn.focus_neighbor_top = _close_btn.get_path_to(active_buys[0])


func _on_close_pressed() -> void:
	if _closed_once:
		return
	_closed_once = true
	Audio.play("click")
	closed.emit()


## A new relic lands in "보유 유물": its slot flashes gold and pops once, so the eye follows the purchase home.
func _celebrate_owned(relic_id: String) -> void:
	if _owned_flow == null or not is_instance_valid(_owned_flow):
		return
	if not _owned_expanded:
		return
	(func():
		for c in _owned_flow.get_children():
			if c is Control and not c.is_queued_for_deletion() and str(c.get_meta("relic_id", "")) == relic_id:
				var box: Control = c
				box.add_theme_stylebox_override("panel", W.sb(T.WALNUT_HI, T.GOLD, 2, 5, Vector4(8, 5, 8, 5)))
				if Settings.reduce_motion:
					return
				box.pivot_offset = box.size * 0.5
				box.scale = Vector2(1.18, 1.18)
				var tw := box.create_tween()
				tw.tween_property(box, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				return).call_deferred()


func _lift_card(p: Control, on: bool) -> void:
	if not is_instance_valid(p) or Settings.reduce_motion:
		return
	if on:
		Audio.play("hover")
	p.pivot_offset = p.size * 0.5
	var tw := p.create_tween()
	tw.tween_property(p, "scale", Vector2(1.025, 1.025) if on else Vector2.ONE, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

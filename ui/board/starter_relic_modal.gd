extends Control
## StarterRelicModal — Screen (1) 초기 연줄 지원
## Built on ModalFrame (MEDIUM): full-screen uniform scrim, 1 Primary confirm button in footer,
## category Badges (zero bracket tags), 1-line examples, glossary tooltips, and 2-step selection confirmation.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")
const Settings = preload("res://ui/settings.gd")
const RelicManager = preload("res://engine/relic_manager.gd")

signal relic_selected(relic_id: String)

const STARTER_EXAMPLES := {
	"informant": "예시: 매 라운드 라이벌 1명이 노리는 술집을 사전에 확인",
	"bribed_judge": "예시: 주사위 4 vs 4 동점 → 내가 승리",
	"swiss_account": "예시: 현금 $50,000 보유 시 라운드 종료마다 +$5,000 이자",
}

const GLOSSARY_TIPS := {
	"informant": "라이벌: 함께 테이블에 앉은 AI 경쟁자 · 상대 행선지를 알면 단속/독점 판단이 쉬워집니다.",
	"bribed_judge": "결투: 협상이 결렬되면 주사위 눈 + 굴림 합계로 승부 · 동점 시 원래 도전자 승리를 뒤집습니다.",
	"swiss_account": "이자 수익: 라운드 정산 시 현재 보유 현금의 10%가 보너스로 추가 지급됩니다.",
}

var state: Dictionary = {}
var human_id: String = "P1"
var u: float = 1.0
var landscape: bool = true

var _frame: ModalFrame = null
var _starters: Array = []
var _selected_id: String = ""
var _card_panels: Dictionary = {}
var _card_btns: Array = []
var _confirm_lbl: Label = null
var _confirm_btn: Button = null


func setup(p_state: Dictionary, p_human_id: String, p_scale: float = 1.0, p_landscape: bool = true) -> void:
	state = p_state
	human_id = p_human_id
	u = p_scale * Settings.ui_scale
	landscape = p_landscape
	_build_ui()


func _build_ui() -> void:
	for c in get_children():
		c.queue_free()
	_card_panels.clear()
	_card_btns.clear()

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 62

	_frame = ModalFrame.create(ModalFrame.SizePreset.MEDIUM, false, false)
	_frame.stack_owner = self
	add_child(_frame)
	_frame.configure(tr("초기 연줄 지원"), tr("시작 연줄 1종을 무료로 맺습니다"), u / maxf(0.5, Settings.ui_scale))

	_starters = RelicManager.get_starter_choices()
	if not _starters.is_empty():
		_selected_id = str(_starters[0].get("id", ""))

	var grid := GridContainer.new()
	grid.columns = 3 if landscape else 1
	grid.add_theme_constant_override("h_separation", int(round(12.0 * u)))
	grid.add_theme_constant_override("v_separation", int(round(12.0 * u)))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame.body_box.add_child(grid)

	for item in _starters:
		var card := _build_starter_card(item)
		grid.add_child(card)

	# Glossary hint bar with adaptive InputPrompt
	var tip_row := HBoxContainer.new()
	tip_row.add_theme_constant_override("separation", 8)
	tip_row.add_child(InputPrompt.make("info", "", 12))
	var tip_lbl := W.label(KoreanWrap.wrap_text(tr("카드 위에 마우스를 올리거나 선택하면 용어(결투·라이벌) 설명을 볼 수 있습니다.")), int(round(maxf(12.0, 12.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	tip_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_row.add_child(tip_lbl)
	_frame.body_box.add_child(tip_row)

	# Footer: confirmation prompt (left) + single Primary CTA button (right)
	_confirm_lbl = W.label("", int(round(maxf(13.0, 14.0 * u))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	_confirm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_frame.footer_left.add_child(_confirm_lbl)

	_confirm_btn = W.button(tr("이 연줄로 시작"), "primary", int(round(maxf(15.0, 16.0 * u))), Vector2(180.0 * u, 46.0))
	_confirm_btn.name = "SelectButton"
	_confirm_btn.pressed.connect(_on_confirm_selected)
	_frame.footer_right.add_child(_confirm_btn)

	_wire_focus()
	_refresh_selection()
	_frame.refresh_layout()
	W.arm_focus(_confirm_btn, 0.25)


func _build_starter_card(item: Dictionary) -> Control:
	var rid := str(item.get("id", ""))
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.tooltip_text = tr(str(GLOSSARY_TIPS.get(rid, "")))
	_card_panels[rid] = p

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", int(round(8.0 * u)))
	p.add_child(cv)

	# 1. Category Badge (zero bracket tags)
	var badge_row := HBoxContainer.new()
	badge_row.alignment = BoxContainer.ALIGNMENT_CENTER
	badge_row.add_child(UIBadge.make_category(str(item.get("type", "ECONOMY")), u * 0.95))
	cv.add_child(badge_row)

	# 2. Monochrome Icon
	var icon_img := W.icon_rect(T.relic_icon(rid), Vector2(38.0 * u, 38.0 * u), T.GOLD)
	icon_img.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cv.add_child(icon_img)

	# 3. Display Name (single source)
	var name_lbl := AutoFitLabel.new()
	name_lbl.preferred_px = int(round(maxf(16.0, 18.0 * u)))
	name_lbl.min_px = 13
	name_lbl.font_kind = "display"
	name_lbl.font_weight = 800
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_color_override("font_color", T.TEXT)
	name_lbl.set_fit_text(RelicManager.display_name(rid))
	cv.add_child(name_lbl)

	# 4. Left-aligned effect description (WORD_SMART + KoreanWrap — never clips or splits mid-word!)
	var desc_txt := tr(str(item.get("desc_en" if Settings.language == "en" else "desc", "")))
	var desc_lbl := W.label(KoreanWrap.wrap_text(desc_txt), int(round(maxf(14.0, 14.0 * u))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 500)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cv.add_child(desc_lbl)

	# 5. Concrete 1-line example
	var ex_txt := tr(str(STARTER_EXAMPLES.get(rid, "")))
	if ex_txt != "":
		var ex_box := PanelContainer.new()
		ex_box.add_theme_stylebox_override("panel", W.sb(Color("191714"), T.FRAME_DARK, 1, 4, Vector4(8, 5, 8, 5)))
		var ex_lbl := W.label(KoreanWrap.wrap_text(ex_txt), int(round(maxf(12.0, 12.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		ex_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ex_box.add_child(ex_lbl)
		cv.add_child(ex_box)

	# 6. Secondary choose button (1 Primary stays in footer)
	var btn := W.button(tr("선택"), "secondary", int(round(maxf(14.0, 14.0 * u))), Vector2(0, 44.0))
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(func(): _pick_card(rid))
	btn.focus_entered.connect(func(): _pick_card(rid))
	_card_btns.append(btn)
	cv.add_child(btn)
	return p


func _pick_card(rid: String) -> void:
	if _selected_id != rid:
		Audio.play("hover")
	_selected_id = rid
	_refresh_selection()


func _refresh_selection() -> void:
	for rid in _card_panels:
		var p: PanelContainer = _card_panels[rid]
		var is_sel: bool = (rid == _selected_id)
		var sb := W.sb(Color("1a1610") if is_sel else Color("141311"), T.GOLD if is_sel else T.FRAME_MUTED, 2 if is_sel else 1, 6, Vector4(14, 12, 14, 12))
		p.add_theme_stylebox_override("panel", sb)
	if _confirm_lbl != null and _selected_id != "":
		var nm := RelicManager.display_name(_selected_id)
		_confirm_lbl.text = KoreanWrap.wrap_text(tr("'%s' 연줄로 시작할까요?") % nm)
	if _confirm_btn != null:
		_confirm_btn.disabled = _selected_id == ""


func _wire_focus() -> void:
	for i in range(_card_btns.size()):
		var cur: Button = _card_btns[i]
		var prev: Button = _card_btns[(i - 1 + _card_btns.size()) % _card_btns.size()]
		var nxt: Button = _card_btns[(i + 1) % _card_btns.size()]
		if landscape:
			cur.focus_neighbor_left = cur.get_path_to(prev)
			cur.focus_neighbor_right = cur.get_path_to(nxt)
			cur.focus_neighbor_bottom = cur.get_path_to(_confirm_btn)
		else:
			cur.focus_neighbor_top = cur.get_path_to(prev)
			cur.focus_neighbor_bottom = cur.get_path_to(nxt)
	if _confirm_btn != null and not _card_btns.is_empty():
		_confirm_btn.focus_neighbor_top = _confirm_btn.get_path_to(_card_btns[0])


func _on_confirm_selected() -> void:
	if _selected_id == "":
		return
	Audio.play("relic_chime")
	relic_selected.emit(_selected_id)

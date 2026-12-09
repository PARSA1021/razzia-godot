extends PanelContainer
class_name HighlightCard
## Structured highlight card for Game Summary (Highlights tab):
## Displays monochrome 24px icon, bold headline figure, round badge, and subject player avatar/color.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Portrait = preload("res://ui/portrait.gd")


static func make(icon_key: String, title_txt: String, big_val: String, detail_txt: String, accent: Color = T.GOLD, avatar_info: Dictionary = {}, u: float = 1.0) -> HighlightCard:
	var c := HighlightCard.new()
	c.setup(icon_key, title_txt, big_val, detail_txt, accent, avatar_info, u)
	return c


func setup(icon_key: String, title_txt: String, big_val: String, detail_txt: String, accent: Color, avatar_info: Dictionary, u: float) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var is_neutral := accent.is_equal_approx(T.FRAME_MUTED)
	var val_col := T.TEXT if is_neutral else accent
	var sb := W.sb(Color("171513"), accent, 1, 6, Vector4(14, 10, 14, 10))
	sb.border_width_left = 3
	add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", int(round(6.0 * u)))
	add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", int(round(8.0 * u)))
	vb.add_child(hdr)

	var tex := T.system_icon(icon_key)
	if tex != null:
		hdr.add_child(W.icon_rect(tex, Vector2(18.0 * u, 18.0 * u), T.TEXT_DIM if is_neutral else accent))

	var tl := W.label(title_txt, int(round(maxf(12.0, 13.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(tl)

	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", int(round(10.0 * u)))
	vb.add_child(mid)

	if not avatar_info.is_empty():
		var is_me := bool(avatar_info.get("is_me", false))
		var pers := str(avatar_info.get("personality", ""))
		var p_nm := str(avatar_info.get("name", ""))
		if is_me or pers == "":
			mid.add_child(W.monogram_badge(p_nm, int(round(34.0 * u))))
		else:
			var face := Portrait.new()
			face.personality = pers
			face.character = p_nm
			face.custom_minimum_size = Vector2(34.0 * u, 34.0 * u)
			mid.add_child(face)

	var val_col_vb := VBoxContainer.new()
	val_col_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_col_vb.add_theme_constant_override("separation", 2)
	mid.add_child(val_col_vb)

	var vl := AutoFitLabel.new()
	vl.font_kind = "money"
	vl.font_weight = 800
	vl.preferred_px = int(round(maxf(18.0, 21.0 * u)))
	vl.min_px = 13
	vl.add_theme_color_override("font_color", val_col)
	vl.set_fit_text(big_val)
	val_col_vb.add_child(vl)

	if detail_txt != "":
		var dl := W.label(KoreanWrap.wrap_text(detail_txt), int(round(maxf(12.0, 13.0 * u))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		val_col_vb.add_child(dl)


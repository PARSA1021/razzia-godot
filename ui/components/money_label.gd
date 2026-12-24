extends AutoFitLabel
class_name MoneyLabel
## Single unified currency label across all screens:
## - Full format ("$184,750") by default; compact ("$51K", "$0", "$1.23M") when compact=true or auto-abbreviated on overflow.
## - Consistent semantic color: GAIN = green, LOSS = red, BALANCE = cream, ACCENT = gold.
## - Uses single serif/lining font ("money") with tabular/lining figures.

enum Role { BALANCE, GAIN, LOSS, ACCENT, MUTED }

@export var amount: int = 0:
	set(v):
		amount = v
		_refresh_money()
@export var role: Role = Role.BALANCE:
	set(v):
		role = v
		_refresh_money()
@export var signed: bool = false:
	set(v):
		signed = v
		_refresh_money()
@export var compact_mode: bool = false:
	set(v):
		compact_mode = v
		_refresh_money()


func _init() -> void:
	font_kind = "money"
	font_weight = 800
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _ready() -> void:
	super._ready()
	_refresh_money()


func set_money_value(val: int, p_role: Role = Role.BALANCE, p_signed: bool = false, p_compact: bool = false) -> void:
	amount = val
	role = p_role
	signed = p_signed
	compact_mode = p_compact
	_refresh_money()


func _refresh_money() -> void:
	var full_str := T.money_signed(amount, false) if signed else T.money(amount)
	var disp_str := (T.money_signed(amount, true) if signed else T.money_compact(amount)) if compact_mode else full_str
	var col := T.TEXT
	match role:
		Role.GAIN:
			col = T.OK if amount > 0 else T.TEXT_DIM
		Role.LOSS:
			col = T.DANGER if amount != 0 else T.TEXT_DIM
		Role.ACCENT:
			col = T.GOLD
		Role.MUTED:
			col = T.TEXT_DIM
	add_theme_color_override("font_color", col)
	if not is_inside_tree():
		_full_text = disp_str
		text = disp_str
		return
	# Auto-compact to $1.23M / $51K if full string won't fit even at min_px
	if not compact_mode and size.x > 8.0:
		var f: Font = get_theme_font("font")
		if f != null and f.get_string_size(full_str, HORIZONTAL_ALIGNMENT_LEFT, -1, min_px).x > size.x - 2.0:
			disp_str = T.money_signed(amount, true) if signed else T.money_compact(amount)
			set_fit_text(disp_str, full_str)
			return
	set_fit_text(disp_str, full_str if disp_str != full_str else "")


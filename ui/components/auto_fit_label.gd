extends Label
class_name AutoFitLabel
## Responsive Label implementing Phase 1-B overflow policy:
## 1) Shrinks font size from `preferred_px` down to `min_px` (>= 12px at 1280x800) to fit available width.
## 2) If it still exceeds width at `min_px`, falls back to OVERRUN_TRIM_ELLIPSIS and sets tooltip_text
##    to the full text ONLY when truncated (never silent clip_text).

const T = preload("res://ui/tokens.gd")

@export var preferred_px: int = 16:
	set(v):
		preferred_px = maxi(9, v)
		_refit()
@export var min_px: int = 12:
	set(v):
		min_px = maxi(9, v)
		_refit()
@export var font_kind: String = "ui"
@export var font_weight: int = 700
@export var allow_ellipsis: bool = true

var _full_text := ""
var _base_tooltip := ""
var _fitting := false


func _ready() -> void:
	add_theme_font_override("font", T.font(font_kind, font_weight))
	resized.connect(_refit)
	_full_text = text
	_refit()


func set_fit_text(s: String, custom_tooltip: String = "") -> void:
	_full_text = s
	_base_tooltip = custom_tooltip
	text = s
	_refit()


func _refit() -> void:
	if _fitting or not is_inside_tree():
		return
	_fitting = true
	var f: Font = get_theme_font("font")
	if f == null:
		f = T.font(font_kind, font_weight)
	var avail_w := size.x
	var s := _full_text if _full_text != "" else text
	if avail_w <= 4.0 or s == "":
		add_theme_font_size_override("font_size", preferred_px)
		_fitting = false
		return
	var px := preferred_px
	while px > min_px and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > avail_w - 2.0:
		px -= 1
	add_theme_font_size_override("font_size", px)
	var still_over := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > avail_w - 1.0
	if still_over and allow_ellipsis:
		text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		clip_text = true
		tooltip_text = (_base_tooltip if _base_tooltip != "" else s)
	else:
		text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		clip_text = false
		tooltip_text = _base_tooltip
	_fitting = false


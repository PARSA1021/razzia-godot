extends PanelContainer
class_name InputPrompt
## Device-adaptive input prompt badge: automatically switches between Keyboard/Mouse,
## Xbox/Steam Deck gamepad, and PlayStation gamepad based on InputModeManager's last device.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const IMM = preload("res://platform/input_mode_manager.gd")

@export var action_key: String = "close"   # "close" | "confirm" | "confirm_btn" | "tabs" | "info" | "peek" | "skip"
@export var label_suffix: String = ""
@export var font_px: int = 12

var _lbl: Label = null


static func make(p_action: String, p_suffix: String = "", p_px: int = 12) -> InputPrompt:
	var ip := InputPrompt.new()
	ip.action_key = p_action
	ip.label_suffix = p_suffix
	ip.font_px = maxi(int(T.MIN_SCREEN_PX), p_px)
	return ip


static func is_playstation() -> bool:
	for j in Input.get_connected_joypads():
		var nm := Input.get_joy_name(j).to_lower()
		if "playstation" in nm or "dualshock" in nm or "dualsense" in nm or "ps4" in nm or "ps5" in nm:
			return true
	return false


static func glyph_for(p_action: String, tree: SceneTree = null) -> String:
	var imm: Node = tree.root.get_node_or_null("InputModeManager") if (tree != null and tree.root != null) else null
	var pad := imm != null and int(imm.get("mode")) == IMM.Mode.GAMEPAD
	var ps := pad and is_playstation()
	match p_action:
		"close":
			if pad:
				return "(○)" if ps else "(B)"
			return "[Esc]"
		"confirm":
			if pad:
				return "(✕)" if ps else "(A)"
			return "[Space] / " + T.t("클릭")
		"confirm_btn":
			if pad:
				return "(✕)" if ps else "(A)"
			return "[Space]"
		"tabs":
			if pad:
				return "(L1 / R1)" if ps else "(LB / RB)"
			return "[Q / E]"
		"info":
			if pad:
				return "(△)" if ps else "(Y)"
			return "[I]"
		"peek":
			if pad:
				return "(L2)" if ps else "(LT)"
			return "[Tab]"
		"skip":
			if pad:
				return "(□)" if ps else "(X)"
			return "[S]"
	return "[Space]"


## Binds a Button's text to "<base_text> <device_glyph>" and keeps it updated on input-device switches.
static func bind_button(btn: Button, base_text: String, p_action: String) -> void:
	var apply := func():
		if is_instance_valid(btn):
			var tree := btn.get_tree() if btn.is_inside_tree() else null
			btn.text = "%s %s" % [base_text, glyph_for(p_action, tree)]
	apply.call()
	var hook := func():
		if not is_instance_valid(btn) or not btn.is_inside_tree():
			return
		apply.call()
		var imm: Node = btn.get_tree().root.get_node_or_null("InputModeManager")
		if imm != null and imm.has_signal("input_mode_changed"):
			imm.input_mode_changed.connect(func(_m: int, _d: int): apply.call())
	if btn.is_inside_tree():
		hook.call()
	else:
		btn.tree_entered.connect(hook, CONNECT_ONE_SHOT)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", W.sb(Color("191714e6"), T.FRAME_MUTED, 1, 4, Vector4(7, 2, 7, 2)))
	_lbl = W.label("", font_px, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 700)
	_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lbl)
	var imm: Node = get_tree().root.get_node_or_null("InputModeManager") if is_inside_tree() else null
	if imm != null and imm.has_signal("input_mode_changed"):
		imm.input_mode_changed.connect(_on_mode_changed)
	_refresh()


func _on_mode_changed(_m: int, _dev: int) -> void:
	_refresh()


func _refresh() -> void:
	if _lbl == null:
		return
	var g := glyph_for(action_key, get_tree() if is_inside_tree() else null)
	_lbl.text = (g + " " + label_suffix) if label_suffix != "" else g

extends VBoxContainer
## v42: Settings > 조작. Every action with its key and its pad button; press a button to give the action another one.
## A button that is taken is swapped (platform/input_bindings.gd), so nothing can end up doubled or missing.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")
const Bindings = preload("res://platform/input_bindings.gd")
const IMM = preload("res://platform/input_mode_manager.gd")
const WAIT_SECS := 6.0

var u := 1.0
var columns := 1
var _btns := {}                  # "id/key" | "id/pad" -> Button
var _note: Label
var _reset: Button
var _catcher: Catcher = null


static func make(p_u: float, p_columns := 1) -> Control:
	var p = load("res://ui/controls_panel.gd").new()
	p.u = p_u
	p.columns = p_columns
	p._build()
	return p


func _build() -> void:
	name = "ControlsPanel"
	add_theme_constant_override("separation", int(8 * u))
	var grid := GridContainer.new()          # two columns in the wide settings window, one in the pause panel and on a phone
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", int(26 * u))
	grid.add_theme_constant_override("v_separation", int(6 * u))
	add_child(grid)
	for r in Bindings.ROWS:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", int(8 * u))
		var l := W.label(T.t(r[2]), int(15 * u), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
		l.custom_minimum_size = Vector2(156.0 * u, 0)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		hb.add_child(l)
		for kind in ["key", "pad"]:
			var b := W.button("", "secondary", int(14 * u), Vector2((96.0 if kind == "key" else 128.0) * u, 42.0 * u))
			b.name = "%s_%s" % [r[0], kind]
			var fixed: bool = int(r[3]) == 0 if kind == "key" else int(r[4]) < 0
			b.disabled = fixed
			if fixed:
				b.focus_mode = Control.FOCUS_NONE
			var id: String = r[0]
			b.pressed.connect(func(): _listen(id, kind))
			hb.add_child(b)
			_btns["%s/%s" % [id, kind]] = b
		grid.add_child(hb)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", int(12 * u))
	add_child(foot)
	_note = W.label("", int(14 * u), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.custom_minimum_size = Vector2(250.0 * u, 0)      # without a width an autowrapped line asks for one row per letter
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(_note)
	_reset = W.button(T.t("기본값으로"), "ghost", int(14 * u), Vector2(120.0 * u, 42.0 * u))
	_reset.name = "ResetControls"
	_reset.pressed.connect(func():
		Bindings.reset()
		Audio.play("click")
		_say("모두 기본 버튼으로 되돌렸어요")
		_refresh())
	foot.add_child(_reset)
	_say("바꿀 버튼을 누르세요. 왼쪽은 키보드, 오른쪽은 컨트롤러예요. 방향키 · 십자키 · Enter · Esc는 언제나 같아요.")
	_refresh()


func _ready() -> void:
	var imm: Node = get_node_or_null("/root/InputModeManager")
	if imm != null:
		imm.input_mode_changed.connect(func(_m, _d): _refresh())


func _say(text: String, warn := false) -> void:
	_note.text = KoreanWrap.wrap_text(T.t(text))
	_note.add_theme_color_override("font_color", T.WINE_LIGHT if warn else T.TEXT_DIM)


## the pad column is written for the pad last used (Xbox letters until one was)
func _refresh() -> void:
	var imm: Node = get_node_or_null("/root/InputModeManager") if is_inside_tree() else null
	var fam: String = imm.family_name() if imm != null else "XBOX"
	var ds: bool = imm != null and bool(imm.pad_is_dualsense)
	for r in Bindings.ROWS:
		(_btns["%s/key" % r[0]] as Button).text = IMM.glyph_text(IMM._part_for("KEYBOARD", r[0]))
		(_btns["%s/pad" % r[0]] as Button).text = IMM.glyph_text(IMM._part_for(fam, r[0], ds))
	_reset.disabled = Bindings.all_default()


func _listen(id: String, kind: String) -> void:
	if _catcher != null:
		return
	var b: Button = _btns["%s/%s" % [id, kind]]
	b.text = T.t("누르세요…")
	_say("새 키를 누르세요 (Esc로 취소)" if kind == "key" else "컨트롤러의 새 버튼을 누르세요 (잠시 기다리면 취소)")
	_catcher = Catcher.new()
	_catcher.kind = kind
	_catcher.left = WAIT_SECS
	add_child(_catcher)
	_catcher.got.connect(func(code: int):
		_catcher.queue_free()
		_catcher = null
		if code < 0:
			_say("바꾸지 않았어요")
		else:
			var res: Dictionary = Bindings.set_key(id, code) if kind == "key" else Bindings.set_pad(id, code)
			if res["error"] != "":
				_say(res["error"], true)
				Audio.play("click")
			elif res["swapped"] != "":
				_note.text = KoreanWrap.wrap_text(T.t("이미 쓰던 버튼이라 '%s'와 서로 바꿨어요") % T.t(Bindings.row(res["swapped"])[2]))
				Audio.play("card_snap")
			else:
				_say("바꿨어요. 화면의 버튼 안내도 함께 바뀌어요")
				Audio.play("card_snap")
			var imm: Node = get_node_or_null("/root/InputModeManager")
			if imm != null:
				imm.input_mode_changed.emit(imm.mode, imm.last_device)       # every hint on screen redraws
		_refresh()
		b.grab_focus())


## Takes the very next key / pad button before anything else on screen can react to it.
class Catcher extends Node:
	signal got(code: int)
	var kind := "key"
	var left := 6.0
	var _done := false

	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(delta: float) -> void:
		left -= delta
		if left <= 0.0:
			_emit(-1)

	func _emit(code: int) -> void:
		if not _done:
			_done = true
			got.emit(code)

	func _input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_emit(-1)                    # a click elsewhere = changed my mind; the click itself goes through
			return
		if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
			return
		get_viewport().set_input_as_handled()
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				_emit(-1)
			elif kind == "key":
				_emit(int(event.keycode))
		elif event is InputEventJoypadButton and event.pressed and kind == "pad":
			_emit(int(event.button_index))

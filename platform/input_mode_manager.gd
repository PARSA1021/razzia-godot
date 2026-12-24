extends Node
## InputModeManager (오토로드 "InputModeManager")
## 플레이어가 "마지막으로 실제로 사용한" 입력 장치를 추적하고, 컨트롤러만으로 게임 전체를 조작할 수 있게 받쳐 줍니다.
## - 게임패드가 "연결되어 있다"는 사실만으로 게임패드 모드라고 판단하지 않습니다. 실제 입력 이벤트로만 바꿉니다.
## - 키보드·마우스·터치·게임패드는 언제나 동시에 동작합니다. 어떤 장치도 막지 않습니다.
## - 이벤트를 소비하는 곳은 "포커스가 아무 데도 없을 때의 첫 방향키/확인" 하나뿐입니다(포커스 복구).

enum Mode { UNKNOWN, KEYBOARD_MOUSE, GAMEPAD, TOUCH }
## v19: which button labels the pad in use carries. Decided from the pad the player last pressed (not from "a pad is
## connected"), by USB vendor id first and the device name second. GENERIC never guesses letters: it names the button by
## its position ("아래 버튼"), which is right on every pad, Nintendo layouts included.
enum PadFamily { XBOX, PLAYSTATION, STEAM_DECK, GENERIC }

signal input_mode_changed(mode: int, device: int)
signal gamepad_connected(device: int, pad_name: String)
signal gamepad_disconnected(device: int)
signal active_pad_lost(device: int)      # v42: the pad being played with went away and no other is there (the game pauses)

const STICK_DEADZONE := 0.5        # 이 값을 넘는 스틱 입력만 "게임패드를 쓰는 중"으로 봅니다 (중앙 복귀·잡음 무시)
const TRIGGER_DEADZONE := 0.5
const SCROLL_DEADZONE := 0.25      # 오른쪽 스틱 스크롤
const SCROLL_SPEED := 900.0        # px/s (스틱 끝까지 밀었을 때)
const MOUSE_SWITCH_PX := 12.0      # 마우스가 이만큼 움직여야 키보드·마우스 모드로 돌아갑니다 (책상 위 미세 떨림 무시)

## v42: the actions and their buttons live in platform/input_bindings.gd
const Bindings = preload("res://platform/input_bindings.gd")
const PEEK_AXIS := JOY_AXIS_TRIGGER_LEFT

## USB vendor ids (fixed by the USB-IF; Godot reports them in Input.get_joy_info on Linux and Windows SDL-mapped pads)
const VENDOR_SONY := 0x054C
const VENDOR_MICROSOFT := 0x045E
const VENDOR_VALVE := 0x28DE
const VENDOR_NINTENDO := 0x057E
const PRODUCT_STEAM_DECK := 0x1205
const PRODUCTS_DUALSENSE := [0x0CE6, 0x0DF2]

var mode: int = Mode.UNKNOWN
var last_device: int = -1
var pad_family: int = PadFamily.XBOX     # the labels of the last pad pressed (meaningful in GAMEPAD mode)
var pad_is_dualsense := false            # PS5: the Back button is "만들기" (Create), on PS4 it is SHARE
var headless: bool = false
var _mouse_travel: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	headless = DisplayServer.get_name() == "headless"
	ensure_bindings()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


## ---------------------------------------------------------------- 입력 맵

## 실행 시점에 확인해서 빠진 것만 추가합니다(여러 번 불러도 안전).
## Godot 4.3 기본 맵은 ui_accept / ui_cancel 에 게임패드 버튼이 없습니다(실행해서 확인한 사실). 그대로 두면
## 컨트롤러로 메뉴에서 "확인"을 누를 방법이 없습니다.
static func ensure_bindings() -> void:
	Bindings.apply()                       # v42: the player's own buttons (or the defaults)
	_add_axis("peek", PEEK_AXIS)


static func _add_axis(action: String, axis: int) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadMotion and (e as InputEventJoypadMotion).axis == axis:
			return
	var jm := InputEventJoypadMotion.new()
	jm.axis = axis as JoyAxis
	jm.axis_value = 1.0
	jm.device = -1
	InputMap.action_add_event(action, jm)


## ---------------------------------------------------------------- 입력 모드

func _input(event: InputEvent) -> void:
	_note_nav(event)
	var next: int = mode
	if event is InputEventJoypadButton:
		if (event as InputEventJoypadButton).pressed:
			next = Mode.GAMEPAD
	elif event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		var dz: float = TRIGGER_DEADZONE if jm.axis == JOY_AXIS_TRIGGER_LEFT or jm.axis == JOY_AXIS_TRIGGER_RIGHT else STICK_DEADZONE
		if absf(jm.axis_value) >= dz:
			next = Mode.GAMEPAD
	elif event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed:
			next = Mode.TOUCH
	elif event is InputEventScreenDrag:
		next = Mode.TOUCH
	elif event is InputEventMouseButton:
		# 터치에서 흉내 낸 마우스 이벤트(device = -1)는 터치로 이미 처리했으므로 무시합니다.
		if event.device != InputEvent.DEVICE_ID_EMULATION and (event as InputEventMouseButton).pressed:
			next = Mode.KEYBOARD_MOUSE
	elif event is InputEventMouseMotion:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			# v19: screen pixels (screen_relative), not canvas units: `relative` is scaled by the stretch factor, so the
			# same hand movement counted 3x less on a 4K monitor than on a Steam Deck, and far more in a small window.
			var mmo := event as InputEventMouseMotion
			_mouse_travel += mmo.screen_relative.length() if mmo.screen_relative != Vector2.ZERO else mmo.relative.length()
			if _mouse_travel >= MOUSE_SWITCH_PX:
				next = Mode.KEYBOARD_MOUSE
	elif event is InputEventKey:
		if (event as InputEventKey).pressed:
			next = Mode.KEYBOARD_MOUSE
	if next != mode:
		_set_mode(next, event.device)
	elif next == Mode.GAMEPAD and event.device != last_device:
		_set_mode(next, event.device)          # another pad took over (e.g. a PS pad plugged into a Steam Deck)


func _set_mode(m: int, device: int) -> void:
	mode = m
	last_device = device
	if m == Mode.GAMEPAD:
		_detect_family(device)
	_mouse_travel = 0.0
	if not headless:
		# 게임패드로 조작할 때는 커서를 숨기고, 마우스를 다시 움직이면 보입니다.
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if m == Mode.GAMEPAD else Input.MOUSE_MODE_VISIBLE
	input_mode_changed.emit(m, device)


func mode_name() -> String:
	return ["UNKNOWN", "KEYBOARD_MOUSE", "GAMEPAD", "TOUCH"][mode]


func family_name() -> String:
	return ["XBOX", "PLAYSTATION", "STEAM_DECK", "GENERIC"][pad_family]


func _detect_family(device: int) -> void:
	var nm := Input.get_joy_name(device) if device >= 0 else ""
	var info: Dictionary = Input.get_joy_info(device) if device >= 0 else {}
	var sdm: Node = get_tree().root.get_node_or_null("SteamDeckManager") if is_inside_tree() else null
	var on_deck: bool = sdm != null and int(sdm.get("kind")) == 3       # SteamDeckManager.PlatformKind.STEAM_DECK_CONFIRMED
	pad_family = family_of(nm, info, on_deck)
	pad_is_dualsense = pad_family == PadFamily.PLAYSTATION and (_usb_id(info, "product_id") in PRODUCTS_DUALSENSE or "dualsense" in nm.to_lower())


static func _usb_id(info: Dictionary, key: String) -> int:
	var v = info.get(key, null)
	if v == null:
		return -1
	if v is int:
		return v
	var t := str(v).strip_edges().to_lower()
	if t.begins_with("0x"):
		return t.substr(2).hex_to_int()
	return int(t) if t.is_valid_int() else (t.hex_to_int() if t.is_valid_hex_number() else -1)


## Which labels a pad carries, from its USB ids and its name. Steam Input's virtual pad reports the Xbox 360 layout; on a
## confirmed Steam Deck it is the Deck's own buttons (A B X Y, L1 R1, View, Menu), elsewhere the real pad behind it is
## unknown without Steamworks, and the Xbox letters it reports are shown.
static func family_of(pad_name: String, info: Dictionary, on_deck: bool) -> int:
	var n := pad_name.to_lower()
	var vendor := _usb_id(info, "vendor_id")
	var product := _usb_id(info, "product_id")
	if vendor == VENDOR_SONY or "playstation" in n or "dualshock" in n or "dualsense" in n or "ps4" in n or "ps5" in n or n.begins_with("sony"):
		return PadFamily.PLAYSTATION
	if vendor == VENDOR_VALVE or "steam" in n:
		if product == PRODUCT_STEAM_DECK or "steam deck" in n or on_deck:
			return PadFamily.STEAM_DECK
		return PadFamily.XBOX
	if vendor == VENDOR_NINTENDO or "nintendo" in n or "switch" in n or "joy-con" in n:
		return PadFamily.GENERIC                 # A/B and X/Y sit swapped against the Xbox letters: name positions instead
	if vendor == VENDOR_MICROSOFT or "xbox" in n or "xinput" in n or "x-box" in n:
		return PadFamily.XBOX
	if on_deck:
		return PadFamily.STEAM_DECK              # the Deck's own controls under a name we do not know
	return PadFamily.GENERIC


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		gamepad_connected.emit(device, Input.get_joy_name(device))
	else:
		gamepad_disconnected.emit(device)
		# 쓰던 패드가 빠지면 키보드·마우스 안내로 돌아갑니다(커서도 다시 보이게).
		# v19: 다른 패드가 남아 있으면 그 패드의 버튼 이름으로 바꿉니다(예: Steam Deck에 꽂았던 PS 패드를 뺐을 때).
		if mode == Mode.GAMEPAD and device == last_device:
			var rest := Input.get_connected_joypads()
			rest.erase(device)
			if rest.is_empty():
				_set_mode(Mode.KEYBOARD_MOUSE, -1)
				active_pad_lost.emit(device)
			else:
				_set_mode(Mode.GAMEPAD, int(rest[0]))


## ---------------------------------------------------------------- 포커스 범위 (v19 → v20)

## A D-pad / arrow press that would move focus somewhere a pad player cannot use is corrected right away:
##  * out of the open modal or panel ("focus scope") to the screen behind it  -> focus stays where it was
##  * onto a disabled or hidden control                                       -> it keeps going the same way to the next
##                                                                               usable control, or stays where it was
## Only focus changes caused by navigation are touched; a mouse click or a screen's own grab_focus() is never undone.
## Scope: ModalStack's top modal, else the topmost visible node in the group "focus_scope" (pause panel, negotiation).
const NAV_SIDES := [["ui_up", SIDE_TOP], ["ui_down", SIDE_BOTTOM], ["ui_left", SIDE_LEFT], ["ui_right", SIDE_RIGHT], ["ui_focus_next", -1], ["ui_focus_prev", -1]]
var _nav_frame := -100
var _nav_side := -1
var _prev_focus: Control = null
var corrections := 0                     # how many moves the guard corrected (tests, diagnostics)


func _note_nav(event: InputEvent) -> void:
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return
	for pair in NAV_SIDES:
		if event.is_action_pressed(pair[0], true):
			_nav_frame = Engine.get_process_frames()
			_nav_side = int(pair[1])
			return


static func _usable(c: Control) -> bool:
	return c != null and is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE \
		and not (c is BaseButton and (c as BaseButton).disabled)


func focus_scope() -> Control:
	var ms: Node = get_tree().root.get_node_or_null("ModalStack") if is_inside_tree() else null
	if ms != null and ms.has_method("top"):
		var t = ms.call("top")
		if t != null and is_instance_valid(t) and (t as Control).is_visible_in_tree():
			return t
	var best: Control = null
	var best_z := -100000
	for n in get_tree().get_nodes_in_group("focus_scope"):
		var c := n as Control
		if c == null or not c.is_visible_in_tree():
			continue
		var z := effective_z(c)
		if best == null or z > best_z or (z == best_z and c.is_greater_than(best)):
			best = c
			best_z = z
	return best


func _on_focus_changed(c: Control) -> void:
	if Engine.get_process_frames() - _nav_frame > 1 or c == null:
		_prev_focus = c
		return
	var scope := focus_scope()
	var outside := scope != null and not (scope == c or scope.is_ancestor_of(c))
	if not outside and _usable(c):
		_prev_focus = c
		return
	var fix: Control = null
	if not outside and _nav_side >= 0:
		# a disabled / hidden control inside the scope: keep going the same way
		var n: Control = c
		for i in range(12):
			n = n.find_valid_focus_neighbor(_nav_side) if n != null else null
			if n == null or n == c:
				break
			if _usable(n) and (scope == null or scope.is_ancestor_of(n)):
				fix = n
				break
	if fix == null and _usable(_prev_focus) and (scope == null or scope.is_ancestor_of(_prev_focus)):
		fix = _prev_focus
	if fix == null and scope != null:
		fix = find_focus_target(scope)
	if fix != null and fix != c:
		corrections += 1
		_nav_frame = -100                    # the correction itself is not a navigation step
		fix.grab_focus.call_deferred()


## ---------------------------------------------------------------- 포커스 복구

## 포커스가 아무 데도 없는 상태에서 방향키/확인이 왔고, 다른 누구도 그 입력을 쓰지 않았다면(_unhandled_input),
## 지금 맨 위에 떠 있는 화면에서 알맞은 버튼에 포커스를 줍니다. 첫 입력은 "포커스만" 하고 버튼을 누르지 않습니다.
## (카드 고르기처럼 게임이 직접 처리하는 입력은 이미 handled 이므로 여기까지 오지 않습니다.)
func _unhandled_input(event: InputEvent) -> void:
	if not _is_nav(event):
		return
	var vp := get_viewport()
	if vp == null or vp.gui_get_focus_owner() != null:
		return
	var target := find_focus_target(get_tree().root)
	if target != null:
		target.grab_focus()
		vp.set_input_as_handled()


func _is_nav(event: InputEvent) -> bool:
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		return false
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept", "ui_focus_next", "ui_focus_prev"]:
		if event.is_action_pressed(a):
			return true
	return false


## 맨 위(실효 z 가 가장 큰) 화면 안에서 고릅니다: "default_focus" 메타가 붙은 버튼 → 없으면 트리 순서상 첫 버튼.
## 숨김/비활성/포커스 불가/"no_auto_focus" 메타가 붙은 버튼(보드의 나가기·SKIP 등)은 제외합니다.
static func find_focus_target(root: Node) -> Control:
	var best: Control = null
	var best_z := -100000
	var best_default := false
	for n in root.find_children("*", "BaseButton", true, false):
		var b := n as BaseButton
		if b == null or not b.is_visible_in_tree() or b.disabled or b.focus_mode == Control.FOCUS_NONE or b.has_meta("no_auto_focus"):
			continue
		if b.get_tree() != null and b.get_tree().paused and not b.can_process():
			continue
		var z := effective_z(b)
		var is_default := b.has_meta("default_focus")
		if z > best_z or (z == best_z and is_default and not best_default):
			best = b
			best_z = z
			best_default = is_default
	return best


static func effective_z(ci: CanvasItem) -> int:
	var total := 0
	var n: Node = ci
	while n is CanvasItem:
		total += (n as CanvasItem).z_index
		if not (n as CanvasItem).z_as_relative:
			break
		n = n.get_parent()
	return total


## ---------------------------------------------------------------- 오른쪽 스틱 스크롤

## 도움말·기록·요약처럼 긴 화면은 오른쪽 스틱으로 스크롤합니다(방향키는 버튼 사이 이동에 씁니다).
var _scroll_rest := 0.0


func _process(delta: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	var v := 0.0
	for p in pads:
		var a := Input.get_joy_axis(p, JOY_AXIS_RIGHT_Y)
		if absf(a) > absf(v):
			v = a
	if absf(v) < SCROLL_DEADZONE:
		_scroll_rest = 0.0
		return
	var sc := _scroll_target()
	if sc != null:
		# v18: keep the fraction. int() of a per-frame step dropped up to a pixel every frame, so the same stick push
		# scrolled slower the higher the frame rate (about half speed at 144 Hz for a light push).
		_scroll_rest += v * SCROLL_SPEED * delta
		var step := int(_scroll_rest)
		_scroll_rest -= step
		sc.scroll_vertical += step


func _scroll_target() -> ScrollContainer:
	var fo := get_viewport().gui_get_focus_owner()
	var n: Node = fo
	while n != null:
		if n is ScrollContainer and (n as ScrollContainer).is_visible_in_tree():
			return n as ScrollContainer
		n = n.get_parent()
	var best: ScrollContainer = null
	var best_z := -100000
	for c in get_tree().root.find_children("*", "ScrollContainer", true, false):
		var s := c as ScrollContainer
		if s.is_visible_in_tree() and s.get_v_scroll_bar().max_value > s.size.y + 1.0:
			var z := effective_z(s)
			if z >= best_z:
				best = s
				best_z = z
	return best


## ---------------------------------------------------------------- 안내 문구 (v19: 한 곳에서)

## Every on-screen button hint comes from GLYPHS: the inline text (sentences, button captions) and the drawn icon
## (ui/components/input_prompt.gd) read the same table, so they can never disagree.
## A part is [shape, cap]: shape is "key" (keycap), "face" (round face button), "ps" (a PlayStation symbol drawn as lines:
## cross / circle / square / triangle), "shoulder", "trigger", "dpad", "stick", "menu", "view", "word" (plain text).
const ACTIONS := ["accept", "cancel", "pause", "mute", "venue_info", "skip_anim", "tabs", "peek", "nav", "scroll"]
const GLYPHS := {
	"KEYBOARD": {
		"accept": [["key", "Enter"]], "cancel": [["key", "Esc"]], "pause": [["key", "Esc"]], "mute": [["key", "M"]],
		"venue_info": [["key", "I"]], "skip_anim": [["key", "S"]], "tabs": [["key", "Q"], ["key", "E"]], "peek": [["key", "Tab"]],
		"nav": [["word", "방향키"]], "scroll": [["word", "마우스 휠"]],
	},
	"XBOX": {
		"accept": [["face", "A"]], "cancel": [["face", "B"]], "pause": [["menu", ""]], "mute": [["view", ""]],
		"venue_info": [["face", "Y"]], "skip_anim": [["face", "X"]], "tabs": [["shoulder", "LB"], ["shoulder", "RB"]],
		"peek": [["trigger", "LT"]], "nav": [["dpad", ""]], "scroll": [["stick", "R"]],
	},
	"PLAYSTATION": {
		"accept": [["ps", "cross"]], "cancel": [["ps", "circle"]], "pause": [["word", "OPTIONS"]], "mute": [["word", "SHARE"]],
		"venue_info": [["ps", "triangle"]], "skip_anim": [["ps", "square"]], "tabs": [["shoulder", "L1"], ["shoulder", "R1"]],
		"peek": [["trigger", "L2"]], "nav": [["dpad", ""]], "scroll": [["stick", "R"]],
	},
	"STEAM_DECK": {
		"accept": [["face", "A"]], "cancel": [["face", "B"]], "pause": [["menu", ""]], "mute": [["view", ""]],
		"venue_info": [["face", "Y"]], "skip_anim": [["face", "X"]], "tabs": [["shoulder", "L1"], ["shoulder", "R1"]],
		"peek": [["trigger", "L2"]], "nav": [["dpad", ""]], "scroll": [["stick", "R"]],
	},
	"GENERIC": {
		"accept": [["word", "아래 버튼"]], "cancel": [["word", "오른쪽 버튼"]], "pause": [["word", "시작 버튼"]], "mute": [["word", "선택 버튼"]],
		"venue_info": [["word", "위 버튼"]], "skip_anim": [["word", "왼쪽 버튼"]], "tabs": [["word", "왼쪽·오른쪽 어깨 버튼"]],
		"peek": [["word", "왼쪽 트리거"]], "nav": [["word", "방향 버튼"]], "scroll": [["word", "오른쪽 스틱"]],
	},
	"TOUCH": {
		"accept": [["word", "탭"]], "cancel": [["word", "⎋ 버튼"]], "pause": [["word", "⎋ 버튼"]], "mute": [["word", "⎋ 메뉴"]],
		"venue_info": [["word", "술집 누르기"]], "skip_anim": [["word", "화면 탭"]], "tabs": [["word", "탭 누르기"]],
		"peek": [["word", "누르고 있기"]], "nav": [["word", "-"]], "scroll": [["word", "끌어서 넘기기"]],
	},
}
## inline text for the drawn-only shapes
const PS_TEXT := {"cross": "×", "circle": "○", "square": "□", "triangle": "△"}
const SHAPE_TEXT := {"menu": "메뉴 버튼", "view": "보기 버튼", "dpad": "십자키", "stick": "오른쪽 스틱"}
## older names some screens still pass
const ALIASES := {"close": "cancel", "confirm": "accept", "confirm_btn": "accept", "info": "venue_info", "skip": "skip_anim"}


## "KEYBOARD" | "XBOX" | "PLAYSTATION" | "STEAM_DECK" | "GENERIC" | "TOUCH": the table the screen should read now
func glyph_set() -> String:
	match mode:
		Mode.GAMEPAD:
			return family_name()
		Mode.TOUCH:
			return "TOUCH"
	return "KEYBOARD"


func glyph(action: String) -> Array:
	return glyph_in(glyph_set(), action, pad_is_dualsense)


static func glyph_in(set_name: String, action: String, dualsense := false) -> Array:
	var a: String = ALIASES.get(action, action)
	var own := _own_glyph(set_name, a, dualsense)
	if not own.is_empty():
		return own
	var parts: Array = GLYPHS.get(set_name, GLYPHS["KEYBOARD"]).get(a, [["word", a]])
	if set_name == "PLAYSTATION" and a == "mute" and dualsense:
		return [["word", "만들기"]]
	return parts


## v42: the drawing for a button the player chose himself; [] = this action still has its default button.
static func _own_glyph(set_name: String, a: String, dualsense: bool) -> Array:
	if set_name == "TOUCH":
		return []
	var pad := set_name != "KEYBOARD"
	if a == "tabs":
		if Bindings.is_default("tab_prev", pad) and Bindings.is_default("tab_next", pad):
			return []
		return _part_for(set_name, "tab_prev", dualsense) + _part_for(set_name, "tab_next", dualsense)
	if Bindings.row(a).is_empty() or Bindings.is_default(a, pad):
		return []
	return _part_for(set_name, a, dualsense)


## the parts for the button now bound to `id` (also used by the 조작 settings, defaults included)
static func _part_for(set_name: String, id: String, dualsense := false) -> Array:
	Bindings.ensure_loaded()
	if set_name == "KEYBOARD":
		return [["key", OS.get_keycode_string(int(Bindings.keys[id]))]] if Bindings.keys.has(id) else GLYPHS["KEYBOARD"].get(id, [["word", "-"]])
	if not Bindings.pads.has(id):
		return GLYPHS[set_name].get(id, [["word", "-"]])
	var btn := int(Bindings.pads[id])
	match btn:
		JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:
			if set_name == "GENERIC":
				return [["word", "왼쪽 어깨 버튼" if btn == JOY_BUTTON_LEFT_SHOULDER else "오른쪽 어깨 버튼"]]
			return [GLYPHS[set_name]["tabs"][0 if btn == JOY_BUTTON_LEFT_SHOULDER else 1]]
		JOY_BUTTON_LEFT_STICK:
			return [["word", "L3"]]
		JOY_BUTTON_RIGHT_STICK:
			return [["word", "R3"]]
		JOY_BUTTON_PADDLE1, JOY_BUTTON_PADDLE2, JOY_BUTTON_PADDLE3, JOY_BUTTON_PADDLE4:
			return [["word", "P%d" % (btn - JOY_BUTTON_PADDLE1 + 1)]]
	if btn == JOY_BUTTON_BACK and set_name == "PLAYSTATION" and dualsense:
		return [["word", "만들기"]]
	for r in Bindings.ROWS:                       # the drawing the table has for this very button
		if int(r[4]) == btn:
			return GLYPHS[set_name][r[0]]
	return [["word", "?"]]


## v42: is the confirm button held on any device right now? (hold to shake the dice, hold to fast-forward)
static func accept_held() -> bool:
	return Input.is_action_pressed("ui_accept")


## v42: a controller player cannot type. Asks the system for its on-screen keyboard: the engine's own where the platform
## has one, Steam's on a handheld started from Steam. (Not verified on a real Steam Deck yet.)
static func open_text_keyboard(tree: SceneTree, field: LineEdit) -> bool:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_show(field.text, field.get_global_rect())
		return true
	var sdm: Node = tree.root.get_node_or_null("SteamDeckManager")
	if sdm != null and bool(sdm.get("launched_by_steam")) and sdm.call("is_handheld"):
		return OS.shell_open("steam://open/keyboard") == OK
	return false


## inline text for a glyph: "A", "×", "LB / RB", "Enter", "메뉴 버튼" (translated words)
static func glyph_text(parts: Array) -> String:
	var I18n = preload("res://ui/i18n.gd")
	var out: Array = []
	for p in parts:
		var shape: String = p[0]
		var cap: String = p[1]
		match shape:
			"ps":
				out.append(PS_TEXT.get(cap, cap))
			"word":
				out.append(I18n.t(cap))
			"menu", "view", "dpad", "stick":
				out.append(I18n.t(SHAPE_TEXT[shape]))
			_:
				out.append(cap)
	return " / ".join(out)


## 지금 쓰는 장치에 맞는 버튼 이름 (문장 속 안내용).
func prompt(action: String) -> String:
	return glyph_text(glyph(action))


## 오토로드가 없는 실행(일부 테스트)에서도 쓸 수 있는 정적 진입점.
static func prompt_for(tree: SceneTree, action: String) -> String:
	var m: Node = tree.root.get_node_or_null("InputModeManager") if tree != null else null
	if m != null:
		return m.prompt(action)
	return glyph_text(glyph_in("KEYBOARD", action))


## The parts for the current device (static, for components that may run without the autoload).
static func glyph_for_tree(tree: SceneTree, action: String) -> Array:
	var m: Node = tree.root.get_node_or_null("InputModeManager") if (tree != null and tree.root != null) else null
	if m != null:
		return m.glyph(action)
	return glyph_in("KEYBOARD", action)

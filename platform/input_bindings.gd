extends RefCounted
## v42: which physical key / pad button does what. The only file besides input_mode_manager.gd that knows buttons.
## Screens ask for actions (InputMap); the player may change the buttons in Settings > 조작.
##  * fixed: arrows, D-pad, sticks, Enter / Space / Esc (whatever is changed, the menus can always be worked), left trigger
##  * a button that is already taken is SWAPPED with the other action, so no action is ever doubled or left without one
##  * saved in user://input.cfg, apart from the settings and the saves; a missing or damaged file = the defaults

const Settings = preload("res://ui/settings.gd")

## [id, action, label, default key (0 = fixed on the keyboard), default pad button (-1 = fixed on the pad)]
const ROWS := [
	["accept", "ui_accept", "확인", 0, JOY_BUTTON_A],
	["cancel", "ui_cancel", "취소 · 닫기", 0, JOY_BUTTON_B],
	["pause", "pause", "일시정지", 0, JOY_BUTTON_START],
	["skip_anim", "skip_anim", "연출 건너뛰기", KEY_S, JOY_BUTTON_X],
	["venue_info", "venue_info", "술집 정보", KEY_I, JOY_BUTTON_Y],
	["tab_prev", "tab_prev", "이전 탭 · 금액 내리기", KEY_Q, JOY_BUTTON_LEFT_SHOULDER],
	["tab_next", "tab_next", "다음 탭 · 금액 올리기", KEY_E, JOY_BUTTON_RIGHT_SHOULDER],
	["mute", "toggle_mute", "음소거", KEY_M, JOY_BUTTON_BACK],
	["peek", "peek", "테이블 보기", KEY_TAB, -1],
]
## keys that must keep their meaning everywhere
const RESERVED_KEYS := [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_F9,
	KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]
const ALLOWED_PAD := [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START, JOY_BUTTON_BACK,
	JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK,
	JOY_BUTTON_PADDLE1, JOY_BUTTON_PADDLE2, JOY_BUTTON_PADDLE3, JOY_BUTTON_PADDLE4]

static var keys := {}          # id -> keycode
static var pads := {}          # id -> pad button
static var _loaded := false


static func path() -> String:
	return Settings.test_file("input.cfg")


static func row(id: String) -> Array:
	for r in ROWS:
		if r[0] == id:
			return r
	return []


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_defaults()
	var cf := ConfigFile.new()
	if cf.load(path()) != OK:
		return
	for r in ROWS:
		var id: String = r[0]
		if int(r[3]) != 0:
			keys[id] = int(cf.get_value("keys", id, r[3])) if cf.get_value("keys", id, r[3]) is int else int(r[3])
		if int(r[4]) >= 0:
			pads[id] = int(cf.get_value("pads", id, r[4])) if cf.get_value("pads", id, r[4]) is int else int(r[4])
	if not _valid():
		_defaults()                # edited by hand or half written: never start with a doubled or impossible button


static func _defaults() -> void:
	keys = {}
	pads = {}
	for r in ROWS:
		if int(r[3]) != 0:
			keys[r[0]] = int(r[3])
		if int(r[4]) >= 0:
			pads[r[0]] = int(r[4])


static func _valid() -> bool:
	var seen := {}
	for id in keys:
		if seen.has(keys[id]) or int(keys[id]) <= 0 or int(keys[id]) in RESERVED_KEYS:
			return false
		seen[keys[id]] = true
	seen = {}
	for id in pads:
		if seen.has(pads[id]) or not (int(pads[id]) in ALLOWED_PAD):
			return false
		seen[pads[id]] = true
	return true


static func is_default(id: String, pad: bool) -> bool:
	ensure_loaded()
	var r := row(id)
	if r.is_empty():
		return true
	return int(pads.get(id, r[4])) == int(r[4]) if pad else int(keys.get(id, r[3])) == int(r[3])


static func all_default() -> bool:
	for r in ROWS:
		if not is_default(r[0], true) or not is_default(r[0], false):
			return false
	return true


## Puts the bindings into the InputMap. Idempotent; events that are not ours (arrows, Enter, sticks) are left alone.
static func apply() -> void:
	ensure_loaded()
	for r in ROWS:
		var action: String = r[1]
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.5)
		if int(r[3]) != 0:
			for e in InputMap.action_get_events(action):
				if e is InputEventKey:
					InputMap.action_erase_event(action, e)
			var k := InputEventKey.new()
			k.keycode = int(keys[r[0]]) as Key
			InputMap.action_add_event(action, k)
		if int(r[4]) >= 0:
			for e in InputMap.action_get_events(action):
				if e is InputEventJoypadButton:
					InputMap.action_erase_event(action, e)
			var jb := InputEventJoypadButton.new()
			jb.button_index = int(pads[r[0]]) as JoyButton
			jb.device = -1                     # every pad
			InputMap.action_add_event(action, jb)


## "" = done, else the reason (a Korean i18n key). `swapped` in the result = the id that got my old button.
static func set_key(id: String, keycode: int) -> Dictionary:
	ensure_loaded()
	if not keys.has(id):
		return {"error": "이 행동의 키는 바꿀 수 없어요", "swapped": ""}
	if keycode <= 0 or keycode in RESERVED_KEYS:
		return {"error": "이 키는 메뉴 조작에 꼭 필요해서 쓸 수 없어요", "swapped": ""}
	return _assign(keys, id, keycode)


static func set_pad(id: String, button: int) -> Dictionary:
	ensure_loaded()
	if not pads.has(id):
		return {"error": "이 행동의 버튼은 바꿀 수 없어요", "swapped": ""}
	if not (button in ALLOWED_PAD):
		return {"error": "이 버튼은 이동에 쓰거나 게임이 받을 수 없는 버튼이에요", "swapped": ""}
	return _assign(pads, id, button)


static func _assign(table: Dictionary, id: String, code: int) -> Dictionary:
	var other := ""
	for k in table:
		if k != id and int(table[k]) == code:
			other = k
	if other != "":
		table[other] = table[id]
	table[id] = code
	apply()
	save()
	return {"error": "", "swapped": other}


static func reset() -> void:
	ensure_loaded()
	_defaults()
	apply()
	save()


static func save() -> void:
	var cf := ConfigFile.new()
	for id in keys:
		cf.set_value("keys", id, int(keys[id]))
	for id in pads:
		cf.set_value("pads", id, int(pads[id]))
	cf.save(path())

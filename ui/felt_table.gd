extends ColorRect
class_name FeltTable
## Drives ui/felt.gdshader: per-device quality (integrated with Settings / SteamDeckManager),
## smooth reduce-motion & zero-idle battery saver, seamless time loop, and simultaneous state tint tweens.

const Settings = preload("res://ui/settings.gd")
const SHADER_PATH := "res://ui/felt.gdshader"

enum Quality { LOW, MEDIUM, HIGH }

## LCM of the shader's 600 s and 900 s drift loops, so wrapping time never shows a jump.
const TIME_PERIOD := 1800.0

@export var auto_quality := true
@export var quality: Quality = Quality.HIGH:
	set(v):
		quality = v
		_apply()
		_sync_process()
@export_range(0.0, 2.0) var time_scale := 1.0
## Accessibility: freezes the drifting light smoothly (no snap) and stops _process once still.
@export var reduce_motion := false:
	set(v):
		reduce_motion = v
		_sync_process()
@export_range(0.5, 1.5) var brightness := 1.0:
	set(v):
		brightness = v
		_apply()
@export_range(0.5, 1.5) var contrast := 1.0:
	set(v):
		contrast = v
		_apply()

var _t := 0.0
var _motion := 1.0
var _motion_paused := false
var _tint_tween: Tween


func _init() -> void:
	color = Color.WHITE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_ensure_material()
	if auto_quality:
		apply_preset(Settings.quality_effective)
	else:
		_apply()
	# Start already frozen (0 idle frames) when booting in reduce-motion or battery-saver presets.
	if _should_freeze():
		_motion = 0.0
	_sync_process()


func _process(delta: float) -> void:
	var target := 0.0 if _should_freeze() else 1.0
	_motion = move_toward(_motion, target, delta * 2.0)
	if _motion <= 0.0:
		set_process(false)
		return
	_t = fmod(_t + delta * time_scale * _motion, TIME_PERIOD)
	var mat := _mat()
	if mat != null:
		mat.set_shader_parameter("script_time", _t)


## Sync with SteamDeckManager / Settings presets ("HIGH", "BALANCED", "DECK_40", "BATTERY").
func apply_preset(preset: String) -> void:
	reduce_motion = Settings.reduce_motion
	match preset:
		"BATTERY":
			quality = Quality.LOW
			_motion_paused = true
		"DECK_40":
			quality = Quality.MEDIUM
			_motion_paused = true
		"BALANCED":
			quality = Quality.MEDIUM
			_motion_paused = false
		"HIGH":
			quality = Quality.HIGH
			_motion_paused = false
		_:
			quality = detect_quality()
			_motion_paused = false
	_apply()
	_sync_process()


## Standalone fallback detector when no SteamDeckManager preset is present.
static func detect_quality() -> Quality:
	if OS.get_environment("SteamDeck") == "1" or OS.get_environment("STEAMDECK") == "1":
		return Quality.MEDIUM
	if OS.has_feature("mobile") or OS.has_feature("web"):
		return Quality.MEDIUM
	var rs = Engine.get_singleton("RenderingServer")
	if rs != null and rs.has_method("get_current_rendering_method") and str(rs.call("get_current_rendering_method")) == "gl_compatibility":
		return Quality.MEDIUM
	return Quality.HIGH


## Tween the table mood. Colour and amount move together, so switching states never pops.
## Pure fade-in / fade-out avoids dipping through black when entering or leaving a neutral table.
func set_state(target_color: Color, amount: float, duration := 0.45) -> void:
	var mat := _ensure_material()
	if mat == null:
		return
	var c = mat.get_shader_parameter("tint")
	var a = mat.get_shader_parameter("tint_amount")
	var from_c: Color = c if c is Color else Color.BLACK
	var from_a: float = float(a) if (a is float or a is int) else 0.0
	if from_a <= 0.001:
		from_c = target_color
	var to_c: Color = from_c if amount <= 0.001 else target_color
	if _tint_tween != null:
		_tint_tween.kill()
		_tint_tween = null
	if duration <= 0.0 or not is_inside_tree():
		mat.set_shader_parameter("tint", to_c)
		mat.set_shader_parameter("tint_amount", amount)
		return
	_tint_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tint_tween.tween_method(func(k: float) -> void:
		mat.set_shader_parameter("tint", from_c.lerp(to_c, k))
		mat.set_shader_parameter("tint_amount", lerpf(from_a, amount, k)),
		0.0, 1.0, duration)


func _should_freeze() -> bool:
	return reduce_motion or _motion_paused or quality == Quality.LOW


func _sync_process() -> void:
	if not is_node_ready():
		return
	set_process(not (_should_freeze() and _motion <= 0.0))


func _apply() -> void:
	if not is_node_ready():
		return
	var mat := _ensure_material()
	if mat == null:
		return
	mat.set_shader_parameter("quality", int(quality))
	mat.set_shader_parameter("brightness", brightness)
	mat.set_shader_parameter("contrast", contrast)


func _ensure_material() -> ShaderMaterial:
	var mat := _mat()
	if mat == null:
		mat = ShaderMaterial.new()
		mat.shader = load(SHADER_PATH)
		material = mat
	elif mat.shader == null:
		mat.shader = load(SHADER_PATH)
	return mat


func _mat() -> ShaderMaterial:
	return material as ShaderMaterial


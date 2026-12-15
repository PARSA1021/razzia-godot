extends RefCounted
## v36: the game's own mouse cursors (assets/ui/cursor/, made by tools/design/make_cursors.py): an ivory Art Deco
## arrow, a white show-glove over anything pressable, a brass I-beam in text fields, a brass hourglass while busy.
## Size follows the screen (32 px at 1080p and below, 48 at 1440p, 64 at 4K or on a 2x display).
## Settings.custom_cursor = false gives the system cursor back (for players who rely on its size or colour).

const Settings = preload("res://ui/settings.gd")

const HOTSPOT := {                          # where the click lands, as a share of the image
	"arrow": Vector2(0.055, 0.04),
	"pointer": Vector2(0.41, 0.03),
	"text": Vector2(0.5, 0.5),
	"busy": Vector2(0.5, 0.5),
}
const SHAPES := {
	"arrow": [Input.CURSOR_ARROW],
	"pointer": [Input.CURSOR_POINTING_HAND],
	"text": [Input.CURSOR_IBEAM],
	"busy": [Input.CURSOR_BUSY, Input.CURSOR_WAIT],
}


static func pick_size() -> int:
	if DisplayServer.get_name() == "headless":
		return 32
	var scr := DisplayServer.window_get_current_screen()
	var scale := DisplayServer.screen_get_scale(scr)
	var h := DisplayServer.screen_get_size(scr).y
	if scale >= 1.75 or h >= 2000:
		return 64
	if scale >= 1.25 or h >= 1400:
		return 48
	return 32


## Puts the game's cursors on (or the system's back). Safe to call again (settings change, screen change).
static func apply() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("mobile"):
		return
	var on: bool = Settings.custom_cursor
	var px := pick_size()
	for name in SHAPES:
		var tex: Texture2D = null
		var hs := Vector2.ZERO
		if on:
			var path := "res://assets/ui/cursor/%s_%d.png" % [name, px]
			if ResourceLoader.exists(path):
				tex = load(path)
				hs = (HOTSPOT[name] as Vector2) * float(px)
		for shape in SHAPES[name]:
			Input.set_custom_mouse_cursor(tex, shape, hs)

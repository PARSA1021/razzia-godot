extends SceneTree
## v32: a contact sheet of the casino die — the six faces at rest, waiting ("?"), the winner's rim, the loser, and a
## throw sampled over time (each cell one moment of the same throw). Needs a display.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/dice_shots.gd -- out=/tmp/dice.png

const Die = preload("res://ui/dice/casino_die.gd")
const Settings = preload("res://ui/settings.gd")


class Felt extends Control:
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("0f2a1f"))
		for i in 12:
			draw_rect(Rect2(0, size.y * (0.5 + 0.04 * i), size.x, size.y), Color(0, 0, 0, 0.03))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "/tmp/dice.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	Settings.sfx_on = false
	root.size = Vector2i(1600, 900)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var felt := Felt.new()
	felt.size = Vector2(1600, 900)
	root.add_child(felt)
	var cell := 190.0
	for f in range(1, 7):
		var d = Die.new()
		d.position = Vector2(40 + (f - 1) * 250, 30)
		d.size = Vector2(cell, cell)
		felt.add_child(d)
		d.land(f)
	var specs := [["idle", 40], ["glow", 290], ["dim", 540]]
	for sp in specs:
		var d = Die.new()
		d.position = Vector2(float(sp[1]), 250)
		d.size = Vector2(cell, cell)
		felt.add_child(d)
		match str(sp[0]):
			"idle": d.idle = true
			"glow":
				d.land(6)
				d.glow = true
			"dim":
				d.land(2)
				d.dim = true
	# a throw (the same plan) sampled at 8 moments
	var ts := [0.03, 0.12, 0.24, 0.36, 0.5, 0.66, 0.85, 1.0]
	for i in ts.size():
		var d = Die.new()
		d.position = Vector2(40 + i * 190, 560)
		d.size = Vector2(150, 150)
		felt.add_child(d)
		d.set_meta("t", ts[i])
	await process_frame
	var i2 := 0
	for c in felt.get_children():
		if c.has_meta("t"):
			c.tumble(4, 1.2, 1.0)
			c._pose(float(c.get_meta("t")) * 1.2)
			c._t = -2.0                 # hold this pose
			c.set_process(false)
			c.queue_redraw()
			i2 += 1
	for k in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("DICE ", out)
	quit()

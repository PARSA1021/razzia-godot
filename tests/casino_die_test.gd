extends SceneTree
## v32: the casino die (ui/dice/casino_die.gd) always ends on the face the engine decided — whatever the frame rate,
## whether the throw is watched, skipped half-way or skipped at once — and rest orientations are right for all faces.
##   godot --headless --path . --script res://tests/casino_die_test.gd

const Die = preload("res://ui/dice/casino_die.gd")
const Settings = preload("res://ui/settings.gd")

var checks := 0
var fails: Array = []


func _ok(n: String, c: bool, x: String = "") -> void:
	checks += 1
	if not c:
		fails.append(n)
		print("  FAIL ", n, " ", x)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Settings.sfx_on = false
	Settings.reduce_motion = false
	for face in range(1, 7):
		for yaw in [0.0, 0.2, -0.22, 1.3]:
			_ok("rest %d yaw %.2f" % [face, yaw], Die.top_face(Die.rest_basis(face, yaw)) == face)
	var host := Control.new()
	root.add_child(host)
	for face in range(1, 7):
		for fps in [24.0, 30.0, 60.0, 144.0, 13.0]:
			for dir in [1.0, -1.0]:
				var d = Die.new()
				d.size = Vector2(120, 120)
				host.add_child(d)
				d.idle = true
				_ok("idle shows no face", d.value == 0)
				d.tumble(face, 1.2, dir)
				var hits := [0]
				d.impact.connect(func(_n, _s): hits[0] += 1)
				var steps := 0
				var faces_seen := {}
				while d._t >= 0.0 and steps < 2000:
					d._process(1.0 / fps)
					faces_seen[d.value] = true
					steps += 1
				_ok("face %d @%dfps dir %d: ends on it" % [face, int(fps), int(dir)], d.value == face and Die.top_face(d.basis) == face, "value=%d top=%d" % [d.value, Die.top_face(d.basis)])
				_ok("face %d @%dfps: four strikes" % [face, int(fps)], hits[0] == 4, str(hits[0]))
				_ok("face %d @%dfps: it tumbles (shows other faces)" % [face, int(fps)], faces_seen.size() >= 3, str(faces_seen.keys()))
				_ok("face %d @%dfps: at rest on the felt" % [face, int(fps)], is_equal_approx(d.pos.z, 0.0) and d.pos.length() < 0.001)
				d.queue_free()
		# skipped half-way, skipped at once
		var d2 = Die.new()
		host.add_child(d2)
		d2.tumble(face, 1.2, 1.0)
		for i in 20:
			d2._process(1.0 / 60.0)
		d2.land(face)
		_ok("face %d: skip half-way lands on it" % face, d2.value == face and Die.top_face(d2.basis) == face)
		d2.land(face)
		_ok("face %d: land twice is harmless" % face, d2.value == face)
		var d3 = Die.new()
		host.add_child(d3)
		d3.land(face)
		_ok("face %d: land at once" % face, d3.value == face and Die.top_face(d3.basis) == face)
	Settings.reduce_motion = true
	var d4 = Die.new()
	host.add_child(d4)
	d4.tumble(5, 1.2, 1.0)
	_ok("reduced motion: lands at once", d4.value == 5 and d4._t < 0.0)
	print("CASINO DIE TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	quit(0 if fails.is_empty() else 1)

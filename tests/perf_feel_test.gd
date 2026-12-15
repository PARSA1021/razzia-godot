extends SceneTree
## v35 (Phase 6): the v32–v34 effects cost nothing when nothing is happening, and stand still in the low-power presets.
##   godot --headless --path . --script res://tests/perf_feel_test.gd
## (A die or a venue that kept _process on would redraw every frame for the whole game: on a Steam Deck in BATTERY mode,
## which only redraws when something changes, that is the difference between idle and a busy GPU.)

const Die = preload("res://ui/dice/casino_die.gd")
const BarView = preload("res://ui/bar_view.gd")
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


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	Settings.sfx_on = false
	Settings.reduce_motion = false
	var host := Control.new()
	root.add_child(host)
	for preset in ["HIGH", "BALANCED", "DECK_40", "BATTERY"]:
		Settings.quality_effective = preset
		var low: bool = preset in ["DECK_40", "BATTERY"]
		# a fresh die, a landed die, a waiting die
		var d = Die.new()
		host.add_child(d)
		await _frames(2)
		_ok("%s: a new die is still" % preset, not d.is_processing())
		d.land(4)
		await _frames(2)
		_ok("%s: a landed die is still" % preset, not d.is_processing())
		d.idle = true
		await _frames(2)
		_ok("%s: a waiting die %s" % [preset, "rests" if low else "turns"], d.is_processing() == (not low))
		d.tumble(5, 0.5, 1.0)
		_ok("%s: a thrown die animates" % preset, d.is_processing())
		var t0 := Time.get_ticks_msec()
		while d._t >= 0.0 and Time.get_ticks_msec() - t0 < 5000:
			await process_frame
		await _frames(2)
		_ok("%s: and is still again after landing" % preset, not d.is_processing() and d.value == 5)
		d.glow = true
		var t1 := Time.get_ticks_msec()
		while d.is_processing() and Time.get_ticks_msec() - t1 < 5000:
			await process_frame
		_ok("%s: the winner's glow settles" % preset, not d.is_processing())
		d.queue_free()
		# venues
		var bv = BarView.new()
		bv.size = Vector2(160, 260)
		host.add_child(bv)
		bv.setup("COLIBRI")
		await _frames(2)
		_ok("%s: a venue is still" % preset, not bv.is_processing())
		bv.alarm = true
		await _frames(2)
		_ok("%s: the alarm %s" % [preset, "stands still" if low else "runs"], bv.is_processing() == (not low))
		bv.alarm = false
		var t2 := Time.get_ticks_msec()
		while bv.is_processing() and Time.get_ticks_msec() - t2 < 5000:
			await process_frame
		_ok("%s: and stops" % preset, not bv.is_processing())
		bv.queue_free()
	# the cost of one throw's poses (CPU side, both dice of a duel): tiny
	var dd = Die.new()
	host.add_child(dd)
	dd.tumble(3, 1.2, 1.0)
	var u0 := Time.get_ticks_usec()
	for i in 1000:
		dd._pose(float(i % 36) / 30.0)
	var per_us := float(Time.get_ticks_usec() - u0) / 1000.0
	print("  die pose: %.1f us" % per_us)
	_ok("die pose under 200 us", per_us < 200.0, "%.1f" % per_us)
	print("PERF FEEL TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	quit(0 if fails.is_empty() else 1)

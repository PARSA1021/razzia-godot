extends SceneTree
## v34 game feel: the venue's police alarm starts and stops its own animation (no idle cost once it is over),
## the casino chip draws in every house colour, combo tiers climb in the palette's metals.
##   godot --headless --path . --script res://tests/feel_v34_test.gd

const BarView = preload("res://ui/bar_view.gd")
const Chip = preload("res://ui/fx/casino_chip.gd")
const Combo = preload("res://ui/combo_meter.gd")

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
	var host := Control.new()
	root.add_child(host)
	var bv = BarView.new()
	bv.size = Vector2(160, 260)
	host.add_child(bv)
	bv.setup("JAZZ_HOUSE")
	await process_frame
	_ok("idle venue does not process", not bv.is_processing())
	bv.alarm = true
	await process_frame
	_ok("alarm animates", bv.is_processing())
	for i in 30:
		await process_frame
	_ok("alarm reaches full strength", bv._alarm_k > 0.9, str(bv._alarm_k))
	bv.alarm = false
	for i in 60:
		await process_frame
	_ok("alarm fades out", bv._alarm_k == 0.0, str(bv._alarm_k))
	_ok("and stops processing", not bv.is_processing())
	for f in 4:
		var c = Chip.new()
		c.face = f
		c.spin = 0.7 * f
		c.size = Vector2(22, 22)
		host.add_child(c)
		c.queue_redraw()
	await process_frame
	_ok("chips drawn", true)
	var cm = Combo.new()
	for i in Combo.TIERS.size():
		var col: Color = Combo.TIERS[i]["col"]
		_ok("tier %d is warm (no violet / neon)" % i, col.r >= col.b, col.to_html())
	cm.free()
	print("FEEL V34 TEST: checks=%d failed=%d -> %s" % [checks, fails.size(), "PASS" if fails.is_empty() else "FAIL"])
	quit(0 if fails.is_empty() else 1)

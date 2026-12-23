extends SceneTree
## v44 captures: the market with something to cash in, the meter on the board, the chain ribbon.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/momentum_shots.gd -- w=1280 h=720 lang=ko sc=D out=/tmp/mom
const Settings = preload("res://ui/settings.gd")
var a := {"w": "1280", "h": "720", "lang": "ko", "sc": "D", "out": "/tmp/mom"}


func _initialize() -> void:
	_run.call_deferred()


func _f(n: int) -> void:
	for i in n:
		await process_frame


func _snap(tag: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s_%s.png" % [a["out"], tag])


func _run() -> void:
	for x in OS.get_cmdline_user_args():
		a[x.get_slice("=", 0)] = x.get_slice("=", 1)
	var w := int(a["w"])
	var h := int(a["h"])
	root.size = Vector2i(w, h)
	root.content_scale_size = Vector2i(720, 1280) if h > w else Vector2i(1280, 720)
	var pt = load("res://playtest/Playtest.tscn").instantiate()
	root.add_child(pt)
	Settings.language = a["lang"]
	Settings.sfx_on = false
	Settings.music_on = false
	preload("res://ui/i18n.gd").apply(a["lang"])
	await _f(10)
	await _snap("menu")
	for sc in pt.SCENARIOS:
		if sc["id"] == a["sc"]:
			pt.start(sc)
	await _f(60)
	await _snap("market")
	var g = pt._game
	var bank: Button = root.find_child("MomentumBank", true, false)
	if bank != null and a.get("bank", "0") == "1":
		bank.pressed.emit()
		await _f(30)
		await _snap("banked")
	for c in g.modal_layer.get_children():
		if c.has_signal("closed"):
			c.closed.emit()
	await _f(40)
	await _snap("board")
	g._chain = []
	g._chain_relic({"playerId": "P1", "relicId": "corrupt_chief", "detail": "RAID_SEIZURE_BONUS", "amount": 15000})
	g._chain_relic({"playerId": "P1", "relicId": "vendetta_contract", "detail": "LEADER_BOUNTY", "amount": 20000})
	g._ev_momentum({"playerId": "P1", "from": 3, "level": 4, "kind": "RAID", "why": "NEW"})
	await _f(20)
	await _snap("chain")
	quit()

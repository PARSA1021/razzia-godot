extends SceneTree
## v19: renders every button hint for every device family on one sheet (visual check of ui/components/input_prompt.gd).
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/prompt_sheet.gd -- out=/tmp/prompts.png [lang=en]
const IMM = preload("res://platform/input_mode_manager.gd")
const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "/tmp/prompts.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		if a == "lang=en":
			preload("res://ui/settings.gd").language = "en"
	root.size = Vector2i(1500, 420)
	root.content_scale_size = Vector2i(1500, 420)
	var bg := ColorRect.new()
	bg.color = Color("0e0c0a")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var grid := GridContainer.new()
	grid.columns = IMM.ACTIONS.size() + 1
	grid.position = Vector2(16, 16)
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 14)
	root.add_child(grid)
	grid.add_child(W.label("", 12))
	for a in IMM.ACTIONS:
		grid.add_child(W.label(a, 12, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))
	var imm: Node = root.get_node("InputModeManager")
	var rows := []
	for fam in ["KEYBOARD", "XBOX", "PLAYSTATION", "STEAM_DECK", "GENERIC", "TOUCH"]:
		grid.add_child(W.label(fam, 12, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700))
		var row := []
		for a in IMM.ACTIONS:
			var p := InputPrompt.make(a, "", 14)
			grid.add_child(p)
			row.append(p)
		rows.append([fam, row])
	await process_frame
	for r in rows:
		for p in r[1]:
			p._glyph.set_parts(IMM.glyph_in(r[0], p.action_key))     # each row fixed to its family
	for i in 4:
		await process_frame
	root.get_texture().get_image().save_png(out)
	print("PROMPT SHEET -> ", out)
	quit()

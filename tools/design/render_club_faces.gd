extends SceneTree
## v38: renders real game card faces (CardView, the in-game look) to PNGs for tools/design/club_cards.py, which lays
## them onto the cards on the table in the painted menu scene.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/design/render_club_faces.gd
const CardView = preload("res://ui/card_view.gd")
const OUT := "res://tools/design/src/club_faces/"
const CARDS := [
	{"id": "f_jazz", "type": "ZOCKER", "barId": "JAZZ_HOUSE", "dieSymbol": 4},
	{"id": "f_cotton", "type": "ZOCKER", "barId": "COTTON_CLUB", "dieSymbol": 6},
	{"id": "f_colibri", "type": "ZOCKER", "barId": "COLIBRI", "dieSymbol": 2},
	{"id": "f_havana", "type": "ZOCKER", "barId": "HAVANA_BAR", "dieSymbol": 5},
	{"id": "f_raid", "type": "RAZZIA", "barId": "LINCOLNS", "dieSymbol": 3},
]
const CW := 260
const CH := 364


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var vp := SubViewport.new()
	vp.size = Vector2i(CW, CH)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	for cd in CARDS:
		var cv := CardView.new()
		cv.card = cd
		cv.face_up = true
		cv.position = Vector2.ZERO
		cv.size = Vector2(CW, CH)
		vp.add_child(cv)
		for i in 6:
			await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var p := OUT + str(cd["id"]) + ".png"
		img.save_png(ProjectSettings.globalize_path(p))
		print("FACE ", p, " ", img.get_size())
		cv.queue_free()
		await process_frame
	quit()

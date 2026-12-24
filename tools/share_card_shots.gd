extends SceneTree
## v30: pictures of the result card for a look (needs a display):
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script res://tools/share_card_shots.gd -- out=/tmp/share

const ShareCard = preload("res://ui/share_card.gd")
const Tst = preload("res://tests/share_card_test.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "/tmp/share"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	if str(OS.get_cmdline_user_args()).contains("en"):
		TranslationServer.set_locale("en")
	for spec in [[5, false, 11], [8, true, 4], [3, false, 2]]:
		var s: Dictionary = Tst.play(int(spec[0]), bool(spec[1]), int(spec[2]))
		var img: Image = await ShareCard.render(self, ShareCard.data_from(s, "P1", Tst.names_of(s), 4))
		var p := "%s/card_%dp_%s.png" % [out, spec[0], "relic" if spec[1] else "classic"]
		img.save_png(p)
		print("CARD ", p, " ", img.get_size())
	quit()

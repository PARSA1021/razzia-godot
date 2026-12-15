extends Control
## v30: the result card — one picture of a finished game to post (1200x675, the 16:9 size that X, Discord and
## Steam activity show whole). Made from the game's own art: the poster of the venue that paid the player most,
## the rivals' portraits, the title mark. Saved by the "결과 카드 저장" button on the final result
## (ui/board/board_results.gd) into Pictures/Zocari (or user://shares when there is no Pictures folder).
##
##   var img: Image = await ShareCard.render(get_tree(), ShareCard.data_from(state, human_id, names, combo))
##   var path := ShareCard.save(img)

const T = preload("res://ui/tokens.gd")
const Sum = preload("res://ui/summary_stats.gd")
const RelicManager = preload("res://engine/relic_manager.gd")

const W := 1200
const H := 675

var d: Dictionary = {}
var _tex := {}


## Everything the card shows, taken from a finished game (plain values, so a test can build one by hand).
static func data_from(state: Dictionary, human_id: String, names: Dictionary, best_combo: int = 0) -> Dictionary:
	var players: Array = state.get("players", [])
	var unified: Array = []
	for p in players:
		var pid := str(p["id"])
		unified.append({"playerId": pid, "money": int(RelicManager.compute_final_assets(state, pid)["total"])})
	unified.sort_custom(func(a, b): return int(a["money"]) > int(b["money"]))
	var ranked := Sum.compute_rankings(unified)
	var rows: Array = []
	var my_rank := 0
	var winners := 0
	for r in ranked:
		var pid := str(r["playerId"])
		var nm := T.display_name(names, pid)
		rows.append({"name": nm, "money": int(r["money"]), "rank": int(r["rank"]), "tied": bool(r["tied"]),
			"me": pid == human_id, "face": "" if pid == human_id else nm})
		if pid == human_id:
			my_rank = int(r["rank"])
		if int(r["rank"]) == 1:
			winners += 1
	var summ := Sum.compute(state.get("events", []), players)
	var mine: Dictionary = summ["players"].get(human_id, Sum._blank())
	var hl: Array = []
	if int(mine["best_award"]) > 0:
		hl.append([T.t("가장 큰 한 방"), "%s · %s" % [T.money(int(mine["best_award"])), T.bar_name(str(mine["best_bar"]))]])
	if int(mine["duels"]) > 0:
		hl.append([T.t("결투"), T.t("결투 %d승 %d패") % [int(mine["duel_wins"]), int(mine["duels"]) - int(mine["duel_wins"])]])
	if int(mine["raid_cards_used"]) > 0:
		hl.append([T.t("단속"), T.t("단속 카드 사용 %d회") % int(mine["raid_cards_used"])])
	if int(mine["solo_wins"]) > 0:
		hl.append([T.t("독점"), T.t("혼자 차지한 술집 %d곳") % int(mine["solo_wins"])])
	if best_combo >= 2:
		hl.append([T.t("콤보"), T.t("최고 콤보 ×%d") % best_combo])
	if int(mine["deals"]) > 0:
		hl.append([T.t("협상"), T.t("협상 성사 %d회") % int(mine["deals"])])
	var relic := RelicManager.is_relic_mode(state)
	var cfg: Dictionary = state.get("config", {})
	var mode := T.t("유물 모드") if relic else T.t("클래식")
	if relic and int(cfg.get("ascension", 0)) > 0:
		mode += " · " + T.t("열기 Lv.%d") % int(cfg.get("ascension", 0))
	var won := my_rank == 1
	var title := T.t("공동 1위!") if (won and winners > 1) else (T.t("승리!") if won else T.t("%d위") % my_rank)
	return {
		"title": title, "won": won, "rank": my_rank,
		"line": T.t("%d인 · %s · %d라운드") % [players.size(), mode, int(state.get("round", 0))],
		"date": Time.get_date_string_from_system().replace("-", "."),
		"rows": rows.slice(0, 8), "highlights": hl.slice(0, 4),
		"bar": str(mine["best_bar"]) if str(mine["best_bar"]) != "" else "COTTON_CLUB",
		"total": int(rows[maxi(0, my_rank - 1)]["money"]) if not rows.is_empty() else 0,
	}


## Draws the card off-screen and returns it. Needs a frame or two of the running tree.
static func render(tree: SceneTree, data: Dictionary) -> Image:
	var vp := SubViewport.new()
	vp.size = Vector2i(W, H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_2d = Viewport.MSAA_4X
	vp.gui_disable_input = true
	var card = load("res://ui/share_card.gd").new()
	card.d = data
	card.size = Vector2(W, H)
	vp.add_child(card)
	tree.root.add_child(vp)
	for i in 4:
		await tree.process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


## Where saved cards go: the player's Pictures folder when the system has one, else the game's own folder.
static func folder() -> String:
	var pics := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if pics != "" and DirAccess.dir_exists_absolute(pics) and not OS.has_feature("web"):
		return pics.path_join("Zocari")
	return ProjectSettings.globalize_path("user://shares")


static func save(img: Image, dir: String = "") -> String:
	if dir == "":
		dir = folder()
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	var path := dir.path_join("zocari_%s.png" % stamp)
	return path if img.save_png(path) == OK else ""


func _ready() -> void:
	_tex["bar"] = T._load_tex_file("res://assets/art/bars/%s.jpg" % str(d.get("bar", "COTTON_CLUB")))
	_tex["back"] = T._load_tex_file("res://assets/art/cards/card_back.jpg")
	for r in d.get("rows", []):
		var f := str(r.get("face", ""))
		if f != "" and ResourceLoader.exists("res://assets/characters_full/%s.png" % f):
			_tex["face_" + f] = T._load_tex_file("res://assets/characters_full/%s.png" % f)
	queue_redraw()


func _spaced(f: Font, txt: String, px: int, track: float, x: float, base: float, col: Color) -> float:
	for ch in txt:
		draw_string(f, Vector2(x, base), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + track
	return x


func _fit(f: Font, s: String, want: int, min_px: int, width: float) -> int:
	var px := want
	while px > min_px and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	return px


func _draw() -> void:
	var gold: Color = T.GOLD
	var cream := Color("f3e8cf")
	var dim := Color("b9ad96")
	draw_rect(Rect2(0, 0, W, H), Color("0b0907"))
	# the venue that paid the most, on the left half, fading into the dark
	var bt: Texture2D = _tex.get("bar")
	if bt != null:
		T.draw_cover(self, bt, Rect2(0, 0, 620, H), 0.4, Color(0.75, 0.68, 0.6))
	var c0 := Color(0.04, 0.03, 0.02, 0.35)
	var c1 := Color(0.04, 0.03, 0.02, 1.0)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(620, 0), Vector2(620, H), Vector2(0, H)]), PackedColorArray([c0, c1, c1, c0]))
	draw_polygon(PackedVector2Array([Vector2(0, H * 0.55), Vector2(620, H * 0.55), Vector2(620, H), Vector2(0, H)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.8), Color(0, 0, 0, 0.8)]))
	draw_rect(Rect2(8, 8, W - 16, H - 16), Color(gold, 0.7), false, 2.0)
	draw_rect(Rect2(16, 16, W - 32, H - 32), Color(gold, 0.25), false, 1.0)

	var poster := T.font("poster", 800)
	var ui := T.font("ui", 700)
	var ui_l := T.font("ui", 500)
	# title mark
	var x := 56.0
	_spaced(poster, "ZOCARI", 46, 7.0, x + 2, 94 + 3, Color(0, 0, 0, 0.8))
	var end_x := _spaced(poster, "ZOCARI", 46, 7.0, x, 94, cream)
	draw_line(Vector2(x, 110), Vector2(end_x, 110), Color(gold, 0.85), 2.0, true)
	_spaced(T.font("poster", 600), "TAKE  IT  OR  LEAVE  IT", 14, 3.0, x, 134, gold)
	# the result
	var title := str(d.get("title", ""))
	var tpx := _fit(T.font("display", 800), title, 96, 48, 500)
	draw_string(T.font("display", 800), Vector2(x + 3, 290 + 4), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tpx, Color(0, 0, 0, 0.8))
	draw_string(T.font("display", 800), Vector2(x, 290), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tpx, gold if bool(d.get("won", false)) else cream)
	draw_string(ui, Vector2(x, 340), T.money(int(d.get("total", 0))), HORIZONTAL_ALIGNMENT_LEFT, -1, 40, cream)
	draw_string(ui_l, Vector2(x, 378), str(d.get("line", "")), HORIZONTAL_ALIGNMENT_LEFT, 500, 20, dim)
	# highlights: up to four small plates
	var hl: Array = d.get("highlights", [])
	var hy := 418.0
	for i in hl.size():
		var r := Rect2(x + (i % 2) * 254.0, hy + (i / 2) * 84.0, 240, 72)
		draw_rect(r, Color(0.08, 0.065, 0.045, 0.88))
		draw_rect(r, Color(gold, 0.45), false, 1.0)
		draw_string(ui, r.position + Vector2(14, 26), str(hl[i][0]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, 15, gold)
		var v := str(hl[i][1])
		draw_string(ui, r.position + Vector2(14, 56), v, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 28, _fit(ui, v, 21, 13, r.size.x - 28), cream)
	draw_string(ui_l, Vector2(x, H - 40), str(d.get("date", "")) + "  ·  Chicago, 1927", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(dim, 0.8))

	# standings on the right
	var rows: Array = d.get("rows", [])
	var rx := 660.0
	var rw := W - rx - 56.0
	draw_string(ui, Vector2(rx, 92), T.t("최종 순위"), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, gold)
	var row_h := minf(66.0, 500.0 / maxf(1.0, rows.size()))
	var y := 116.0
	for r in rows:
		var me := bool(r.get("me", false))
		var rr := Rect2(rx, y, rw, row_h - 8)
		draw_rect(rr, Color("2a2214") if me else Color(0.09, 0.08, 0.065, 0.9))
		if me:
			draw_rect(rr, Color(gold, 0.8), false, 2.0)
		var cy := rr.position.y + rr.size.y * 0.5
		var rk := (T.t("공동 %d위") if bool(r.get("tied", false)) else T.t("%d위")) % int(r["rank"])
		draw_string(ui, Vector2(rx + 14, cy + 8), rk, HORIZONTAL_ALIGNMENT_LEFT, 70, _fit(ui, rk, 20, 13, 70), gold if int(r["rank"]) == 1 else dim)
		var rad := rr.size.y * 0.5 - 5.0
		var cc := Vector2(rx + 112, cy)
		var ft: Texture2D = _tex.get("face_" + str(r.get("face", "")))
		if ft != null:
			draw_texture_rect(ft, Rect2(cc - Vector2(rad, rad), Vector2(rad, rad) * 2.0), false)
		else:
			draw_circle(cc, rad, Color("3a2e1c"))
			var ini := str(r["name"]).substr(0, 1)
			var ipx := int(rad * 1.05)
			var isz := ui.get_string_size(ini, HORIZONTAL_ALIGNMENT_LEFT, -1, ipx)
			draw_string(ui, cc + Vector2(-isz.x * 0.5, ipx * 0.36), ini, HORIZONTAL_ALIGNMENT_LEFT, -1, ipx, cream)
		draw_arc(cc, rad, 0, TAU, 48, Color(gold, 0.9), 2.0, true)
		var nm := str(r["name"]) + (T.t(" (나)") if me and str(r["name"]) != T.t("나") else "")
		var mtxt := T.money(int(r["money"]))
		var mpx := _fit(ui, mtxt, 24, 14, 170)
		var mw := ui.get_string_size(mtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, mpx).x
		draw_string(ui, Vector2(rx + 112 + rad + 16, cy + 8), nm, HORIZONTAL_ALIGNMENT_LEFT, rw - 112 - rad - 16 - mw - 24, _fit(ui, nm, 22, 13, rw - 150 - rad - mw), cream if me else Color(cream, 0.9))
		draw_string(ui, Vector2(rx + rw - 14 - mw, cy + 9), mtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, mpx, gold if int(r["rank"]) == 1 else cream)
		y += row_h

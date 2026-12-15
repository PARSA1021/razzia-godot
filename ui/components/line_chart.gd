extends Control
class_name LineChart
## Interactive multi-player round-by-round wealth chart for Game Summary (Flow tab):
## - X-axis "라운드", Y-axis MoneyLabel compact rules ("$0", "$100K"...), Y-max strictly >= data max.
## - Distinct PlayerColor + marker shapes; human line thick gold.
## - Collision-resolved end labels pinned to final Y positions.
## - Event markers for Police Raid / Special Headline rounds.
## - Keyboard / Gamepad focus navigation: Left/Right moves round cursor, Up/Down cycles highlighted player.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")

var series: Dictionary = {}            # {pid: [int...]}
var players: Array = []
var names: Dictionary = {}             # {pid: String}
var human_id: String = ""
var round_meta: Array = []             # [{round, razzia:bool, headline:String, gained:{pid:int}}]
var highlight_pid: String = ""
var selected_round_idx: int = -1       # -1 = none
var _hovered_round: int = -1


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_PASS


func set_highlight(pid: String) -> void:
	if highlight_pid != pid:
		highlight_pid = pid
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var n_pts := _point_count()
	if n_pts <= 0:
		return
	if event is InputEventMouseMotion:
		var gx := _plot_rect()
		if gx.has_point(event.position):
			var frac := clampf((event.position.x - gx.position.x) / maxf(1.0, gx.size.x), 0.0, 1.0)
			var idx := int(round(frac * float(maxi(1, n_pts - 1))))
			if idx != _hovered_round:
				_hovered_round = idx
				selected_round_idx = idx
				queue_redraw()
		elif _hovered_round != -1:
			_hovered_round = -1
			queue_redraw()
	elif event.is_action_pressed("ui_left"):
		selected_round_idx = clampi((selected_round_idx if selected_round_idx >= 0 else n_pts - 1) - 1, 0, n_pts - 1)
		queue_redraw()
		accept_event()
	elif event.is_action_pressed("ui_right"):
		selected_round_idx = clampi((selected_round_idx if selected_round_idx >= 0 else 0) + 1, 0, n_pts - 1)
		queue_redraw()
		accept_event()
	elif event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down"):
		var pids: Array = series.keys()
		if not pids.is_empty():
			var cur := pids.find(highlight_pid)
			var step := -1 if event.is_action_pressed("ui_up") else 1
			highlight_pid = str(pids[posmod(cur + step, pids.size())])
			queue_redraw()
			accept_event()


func _point_count() -> int:
	var n := 0
	for pid in series:
		n = maxi(n, (series[pid] as Array).size())
	return n


func _plot_rect() -> Rect2:
	var left := 72.0
	var right := 124.0
	var top := 22.0
	var bottom := 34.0
	return Rect2(left, top, maxf(20.0, size.x - left - right), maxf(20.0, size.y - top - bottom))


func _draw() -> void:
	var font := T.font("ui", 700)
	var mfont := T.font("money", 700)
	var pr := _plot_rect()
	var n_pts := _point_count()
	if n_pts == 0 or pr.size.x <= 20.0:
		return

	# Compute true maximum across all series so top value ALWAYS fits inside the chart
	var vmax := 10000
	for pid in series:
		for v in series[pid]:
			vmax = maxi(vmax, int(v))
	var step := 50000
	if vmax <= 100000:
		step = 25000
	while int(ceil(float(vmax) / float(step))) > 5:
		step *= 2
	var ymax := int(ceil(float(vmax) / float(step))) * step
	if ymax < vmax:
		ymax += step

	# Subtle chart container background
	W.sb(T.WALNUT_DEEP, T.GOLD if has_focus() else T.FRAME_MUTED, 2 if has_focus() else 1, 6, Vector4.ZERO).draw(get_canvas_item(), Rect2(Vector2.ZERO, size))

	# Y-axis horizontal grid + compact uppercase MoneyLabel formatting ("$0", "$100K", ...)
	var yv := 0
	while yv <= ymax:
		var y := pr.end.y - pr.size.y * float(yv) / float(ymax)
		draw_line(Vector2(pr.position.x, y), Vector2(pr.end.x, y), Color(1, 1, 1, 0.08), 1.0)
		var ytxt := T.money_compact(yv)
		draw_string(mfont, Vector2(6.0, y + 4.5), ytxt, HORIZONTAL_ALIGNMENT_RIGHT, pr.position.x - 14.0, 12, T.TEXT_DIM)
		yv += step

	# X-axis round numbers + event markers (Police Raid / Special Headline)
	for i in range(n_pts):
		var x := pr.position.x + (pr.size.x * float(i) / float(maxi(1, n_pts - 1)))
		if i == selected_round_idx:
			draw_line(Vector2(x, pr.position.y), Vector2(x, pr.end.y), Color(T.GOLD, 0.35), 2.0)
		var rnum := i + 1
		if i < round_meta.size():
			rnum = int(round_meta[i].get("round", i + 1))
			if bool(round_meta[i].get("razzia", false)):
				draw_circle(Vector2(x, pr.position.y - 8.0), 4.0, T.RAID_RED)
		draw_string(font, Vector2(x - 12.0, pr.end.y + 16.0), "%d" % rnum, HORIZONTAL_ALIGNMENT_CENTER, 24.0, 12, T.GOLD if i == selected_round_idx else T.TEXT_DIM)
	draw_string(font, Vector2(pr.position.x, size.y - 4.0), T.t("라운드"), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x, 12, T.TEXT_DIM)

	# Plot lines: human drawn last on top; highlighted line stays vivid while others soften
	var order: Array = series.keys()
	order.sort_custom(func(a, b): return (a == human_id) < (b == human_id))
	var ends: Array = []
	for pid in order:
		var arr: Array = series[pid]
		var pts := PackedVector2Array()
		for i in range(arr.size()):
			var x := pr.position.x + (pr.size.x * float(i) / float(maxi(1, n_pts - 1)))
			var y := pr.end.y - pr.size.y * float(arr[i]) / float(ymax)
			pts.append(Vector2(x, y))
		var base_col := PlayerColor.for_player(str(pid), players, human_id)
		var is_emph := (highlight_pid == "" or highlight_pid == str(pid))
		var col := base_col if is_emph else Color(base_col, 0.28)
		var lw := (4.0 if str(pid) == human_id else 2.2) * (1.2 if highlight_pid == str(pid) else 1.0)
		if pts.size() >= 2:
			draw_polyline(pts, col, lw, true)
		var shape := PlayerColor.marker_for(str(pid), players, human_id)
		for i in range(pts.size()):
			var mr := (4.5 if str(pid) == human_id else 3.4) * (1.35 if i == selected_round_idx else 1.0)
			PlayerColor.draw_marker(self, pts[i], mr, shape, col)
		if not pts.is_empty():
			ends.append({"y": pts[pts.size() - 1].y, "pid": str(pid), "val": int(arr[arr.size() - 1]), "col": base_col})

	# Collision-resolved end labels pinned near final Y position
	ends.sort_custom(func(a, b): return float(a["y"]) < float(b["y"]))
	var min_gap := 16.0
	# v15: two passes so equal finishes never stack: push down, then (if that ran off the bottom) push back up from it
	var ys: Array = []
	var last_y := pr.position.y - min_gap
	for e in ends:
		last_y = maxf(float(e["y"]), last_y + min_gap)
		ys.append(last_y)
	var floor_y := pr.end.y - 2.0
	for i in range(ys.size() - 1, -1, -1):
		floor_y = minf(float(ys[i]), floor_y)
		ys[i] = floor_y
		floor_y -= min_gap
	for i in range(ends.size()):
		var e: Dictionary = ends[i]
		var ly := maxf(float(ys[i]), pr.position.y + 6.0)
		var nm := str(names.get(e["pid"], e["pid"]))
		var lbl_col: Color = e["col"] if (highlight_pid == "" or highlight_pid == e["pid"]) else Color(e["col"], 0.40)
		draw_string(font, Vector2(pr.end.x + 8.0, ly + 4.5), T.ellipsize(font, nm, 13, size.x - pr.end.x - 14.0), HORIZONTAL_ALIGNMENT_LEFT, size.x - pr.end.x - 12.0, 13, lbl_col)

	# Interactive tooltip for selected round cursor (includes Raid / Headline event name!)
	if selected_round_idx >= 0 and selected_round_idx < n_pts:
		var focus_pid := highlight_pid if (highlight_pid != "" and series.has(highlight_pid)) else (human_id if series.has(human_id) else str(order[0]))
		var arr2: Array = series.get(focus_pid, [])
		if selected_round_idx < arr2.size():
			var val := int(arr2[selected_round_idx])
			var rnum2 := selected_round_idx + 1
			var gained_v := 0
			var ev_tags: Array = []
			if selected_round_idx < round_meta.size():
				var rm: Dictionary = round_meta[selected_round_idx]
				rnum2 = int(rm.get("round", rnum2))
				gained_v = int(rm.get("gained", {}).get(focus_pid, 0))
				if bool(rm.get("razzia", false)):
					ev_tags.append(T.t("경찰 단속"))
				var hl_s := str(rm.get("headline", "")).strip_edges()
				if hl_s != "":
					ev_tags.append(hl_s)
			var tip := "%s · %s · %s (%s)" % [
				T.round_label(rnum2),
				str(names.get(focus_pid, focus_pid)),
				T.money(val),
				T.money_signed(gained_v) if gained_v != 0 else T.t("변동 없음"),
			]
			if not ev_tags.is_empty():
				tip += " · " + ", ".join(ev_tags)
			var max_tw := maxf(120.0, pr.size.x)
			var shown_tip := T.ellipsize(font, tip, 12, max_tw - 18.0)
			var tw := minf(max_tw, font.get_string_size(shown_tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 18.0)
			var tx := clampf(pr.position.x + pr.size.x * float(selected_round_idx) / float(maxi(1, n_pts - 1)) - tw * 0.5, pr.position.x, pr.end.x - tw)
			var tr_r := Rect2(tx, 3.0, tw, 20.0)
			W.sb(Color(T.BG_PANEL, 0.96), T.GOLD, 1, 4, Vector4.ZERO).draw(get_canvas_item(), tr_r)
			draw_string(font, Vector2(tr_r.position.x + 8.0, tr_r.position.y + 14.5), shown_tip, HORIZONTAL_ALIGNMENT_LEFT, tw - 14.0, 12, T.TEXT)


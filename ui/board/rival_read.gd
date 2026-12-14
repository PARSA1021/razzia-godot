extends PanelContainer
## "Rival read" strip for the empty centre of the table while you choose a card.
## It only repeats what everyone at the table has seen (Engine._compute_table_memory over public events): no hidden hand,
## no AI intention. The point is to make reading rivals - the heart of the game - visible and learnable.

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Eng = preload("res://engine/engine.gd")

const MIN_SAMPLES := 2


## Up to two short public tags for one rival, from its table memory.
static func tags_for(m: Dictionary) -> Array:
	var out: Array = []
	if int(m.get("samples", 0)) < MIN_SAMPLES:
		return [T.t("아직 탐색 중")]
	var plays := int(m.get("totalPlays", 0))
	var resps := int(m.get("duelCalls", 0)) + int(m.get("accepts", 0))
	if plays >= 2 and float(m.get("raidRate", 0.0)) >= 0.34:
		out.append(T.t("단속 자주"))
	if plays >= 2 and float(m.get("topBarRate", 0.0)) >= 0.6:
		out.append(T.t("큰 판 노림"))
	if resps >= 2 and float(m.get("duelCallRate", 0.0)) >= 0.6:
		out.append(T.t("결투 좋아함"))
	elif resps >= 2 and float(m.get("duelCallRate", 0.0)) <= 0.25:
		out.append(T.t("합의 잘 받음"))
	if out.is_empty():
		# nothing stands out yet: show the raw public counts so the player still learns something
		out.append(T.t("단속 %d · 큰판 %d/%d") % [int(m.get("raidCount", 0)), int(m.get("topBarPlays", 0)), plays])
	return out.slice(0, 2)


func show_for(state: Dictionary, human_id: String, rect: Rect2, u: float) -> void:
	for c in get_children():
		c.queue_free()
	if rect.size.x < 200.0 or int(state.get("round", 1)) < 2:
		visible = false
		return
	var mem: Dictionary = Eng._compute_table_memory(state)
	add_theme_stylebox_override("panel", W.sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 8, Vector4(10, 6, 10, 6) * u))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", int(6 * u))
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	# v15: plus where each rival went last round (public: the cards were revealed) - a clue, not an answer
	var last := {}
	var evs: Array = state.get("events", [])
	for i in range(evs.size() - 1, -1, -1):
		if str(evs[i].get("type", "")) == "CARDS_REVEALED":
			for pc in evs[i].get("cards", []):
				last[str(pc.get("playerId", ""))] = pc
			break
	# v28: a tidy table, not a centred flow. Playtest: each line centred at its own width read as a staircase running down
	# the middle of the table. Now every rival gets a cell of the same width in a 2-column grid, left-aligned:
	# [where it went last round] Name — tendency.
	var fs := int(round(maxf(13.0, 13.0 * u)))
	var head := W.label(T.t("라이벌 성향 (공개 기록)"), int(round(maxf(12.0, 12.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	head.tooltip_text = T.t("라이벌 성향 · 최근 4라운드 공개 기록 · 아이콘 = 지난 판 행선지")
	head.mouse_filter = Control.MOUSE_FILTER_PASS
	col.add_child(head)
	var rivals: Array = []
	for p in state.get("players", []):
		if str(p["id"]) != human_id:
			rivals.append(p)
	# as many columns as the stage height needs: the grid never runs below the stage (7 rivals at 1280x720 made 4 rows)
	var row_h := (float(fs) + 14.0) * 1.0 + 5.0 * u
	var rows_fit := maxi(1, int(floor((rect.size.y - float(fs) - 22.0 * u) / row_h)))
	var cols := 1 if rivals.size() <= 2 else 2
	cols = clampi(maxi(cols, int(ceil(float(rivals.size()) / float(rows_fit)))), 1, 3)
	var grid := GridContainer.new()
	grid.columns = cols
	grid.add_theme_constant_override("h_separation", int(8 * u))
	grid.add_theme_constant_override("v_separation", int(5 * u))
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(grid)
	var cell_w := (rect.size.x - 20.0 * u - float(cols - 1) * 8.0 * u) / float(cols)
	for p in rivals:
		var pid := str(p["id"])
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_PASS
		chip.custom_minimum_size = Vector2(cell_w, 0)
		chip.add_theme_stylebox_override("panel", W.sb(Color(0.05, 0.04, 0.03, 0.78), Color(T.FRAME_MUTED, 0.8), 1, 6, Vector4(8, 4, 8, 4) * u))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", int(6 * u))
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ico_box := Control.new()
		ico_box.custom_minimum_size = Vector2(16, 16) * u
		ico_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(ico_box)
		if last.has(pid):
			var lc: Dictionary = last[pid]
			var bid := str(lc.get("barId", ""))
			var ico: Texture2D = T.police_icon() if str(lc.get("type", "")) == "RAZZIA" else T.venue_icon(bid)
			if ico != null:
				var ir := W.icon_rect(ico, Vector2(16, 16) * u, T.bar_color(bid).lightened(0.3))
				ir.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ico_box.add_child(ir)
				chip.tooltip_text = T.t("지난 판") + ": " + ((("%s · %s" % [T.t("단속"), T.bar_name(bid)]) if str(lc.get("type", "")) == "RAZZIA" else T.bar_name(bid)))
		var nm := W.label(str(p["name"]), fs, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_LEFT, 800)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(nm)
		var tg := W.label(" / ".join(tags_for(mem.get(pid, {}))), fs, T.TEXT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 600)
		tg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tg.clip_text = true
		tg.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		tg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if chip.tooltip_text == "":
			chip.tooltip_text = str(p["name"]) + " · " + tg.text
		hb.add_child(tg)
		chip.add_child(hb)
		grid.add_child(chip)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = rect.position
	size = Vector2(rect.size.x, 0)
	custom_minimum_size = Vector2(rect.size.x, 0)
	visible = true
	await get_tree().process_frame
	if is_instance_valid(self):
		position.y = rect.position.y + maxf(0.0, (rect.size.y - get_combined_minimum_size().y) * 0.5)

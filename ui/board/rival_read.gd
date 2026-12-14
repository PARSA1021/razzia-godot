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
		out.append(T.t("단속 %d · 큰 판 %d / %d판") % [int(m.get("raidCount", 0)), int(m.get("topBarPlays", 0)), plays])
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
	var head := W.label(T.t("라이벌 성향 · 최근 4라운드 공개 기록 · 아이콘 = 지난 판 행선지"), int(round(maxf(12.0, 12.0 * u))), T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600)
	col.add_child(head)
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", int(8 * u))
	row.add_theme_constant_override("v_separation", int(6 * u))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	for p in state.get("players", []):
		var pid := str(p["id"])
		if pid == human_id:
			continue
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_theme_stylebox_override("panel", W.sb(Color(0.05, 0.04, 0.03, 0.78), Color(T.FRAME_MUTED, 0.8), 1, 6, Vector4(10, 5, 10, 5) * u))
		var txt := "%s  ·  %s" % [str(p["name"]), " / ".join(tags_for(mem.get(pid, {})))]
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", int(6 * u))
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(W.label(txt, int(round(maxf(13.0, 13.0 * u))), T.TEXT, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600))
		if last.has(pid):
			var lc: Dictionary = last[pid]
			var bid := str(lc.get("barId", ""))
			var ico: Texture2D = T.police_icon() if str(lc.get("type", "")) == "RAZZIA" else T.venue_icon(bid)
			if ico != null:
				var ir := W.icon_rect(ico, Vector2(16, 16) * u, T.bar_color(bid).lightened(0.3))
				ir.tooltip_text = ("%s · %s" % [T.t("단속"), T.bar_name(bid)]) if str(lc.get("type", "")) == "RAZZIA" else T.bar_name(bid)
				hb.add_child(ir)
		chip.add_child(hb)
		row.add_child(chip)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = rect.position
	size = Vector2(rect.size.x, 0)
	custom_minimum_size = Vector2(rect.size.x, 0)
	visible = true
	await get_tree().process_frame
	if is_instance_valid(self):
		position.y = rect.position.y + maxf(0.0, (rect.size.y - get_combined_minimum_size().y) * 0.5)

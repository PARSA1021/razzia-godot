extends Control
## v42: "Sal의 수첩" - the one place to learn the game (it replaced the separate Tutorial and How to Play menu items).
##   top left   Sal's live lesson: three rounds at a real table, resumed from the round after the last finished one
##   left       eight chapters, each stamped only when it was really done (ui/learning.gd)
##   right      the chapter: one line to remember + an exercise to try (ui/learn/exercise.gd); the full rules are one press away
## Opens over the menu and, during a game, over the pause panel (`in_game`: no live lesson there, a game is running).

const T = preload("res://ui/tokens.gd")
const W = preload("res://ui/widgets.gd")
const Audio = preload("res://ui/audio.gd")
const Settings = preload("res://ui/settings.gd")
const Learning = preload("res://ui/learning.gd")
const Exercise = preload("res://ui/learn/exercise.gd")
const HelpScreen = preload("res://ui/help_screen.gd")

signal closed
signal lesson_requested(from_round: int)
signal play_requested

var in_game := false
var start_chapter := ""                 # "" = the first one not learned yet
var chapter := ""
var exercise: Exercise = null

var _frame: ModalFrame
var _fit = null
var _right: VBoxContainer
var _tabs := {}                         # chapter id -> Button
var _marks := {}                        # chapter id -> Label
var _count: Label
var _again: Button
var _rules: Button
var _next: Button
var _prev_focus: Control = null
var _portrait := false
var _settled := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Learning.load_state()
	_prev_focus = get_viewport().gui_get_focus_owner()
	var vp := get_viewport_rect().size
	_portrait = vp.y > vp.x
	_frame = ModalFrame.create(ModalFrame.SizePreset.LARGE, true, true)
	_frame.stack_owner = self
	add_child(_frame)
	_frame.close_requested.connect(close)
	_frame.tab_step.connect(_step)
	_frame.configure(T.t("Sal의 수첩"), T.t("읽지 말고 해 봐. 해 본 장에만 도장이 찍혀."))
	_count = W.label("", 16, T.GOLD, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 800)
	_frame.header_right.add_child(_count)

	_fit = W.FitBox.new()                  # like the rules guide: scaled as one piece on small screens, never scrolled
	_fit.min_scale = 0.62
	_fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_frame.body_box.add_child(_fit)
	var body: BoxContainer = VBoxContainer.new() if _portrait else HBoxContainer.new()
	body.add_theme_constant_override("separation", 14 if _portrait else 22)
	_fit.add_child(body)
	body.add_child(_build_index())
	_right = VBoxContainer.new()
	_right.add_theme_constant_override("separation", 10)
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_right)

	_rules = W.button(T.t("규칙 자세히"), "secondary", 16, Vector2(150, 46))
	_rules.name = "RulesButton"
	_rules.pressed.connect(_open_rules)
	_frame.footer_left.add_child(_rules)
	_again = W.button(T.t("다시 해 보기"), "secondary", 16, Vector2(150, 46))
	_again.name = "AgainButton"
	_again.pressed.connect(func(): _open(chapter, true))
	_frame.footer_left.add_child(_again)
	_next = W.button("", "primary", 17, Vector2(190, 46))
	_next.name = "NextButton"
	_next.pressed.connect(_on_next)
	_frame.footer_right.add_child(_next)

	var first := start_chapter if start_chapter in Learning.ids() else Learning.next_chapter()
	_open(first if first != "" else Learning.ids()[0], true)


## ------------------------------------------------------------------ the index (left; on top in portrait)

func _build_index() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	if not _portrait:
		v.custom_minimum_size = Vector2(292, 0)
	if not in_game:
		var done := Learning.lesson >= Learning.LESSONS
		var txt := T.t("Sal과 실전 세 판")
		var sub := T.t("진짜 테이블에서 5분 · 직접 해 보며 배워요")
		if done:
			sub = T.t("마쳤어요 · 언제든 다시 앉을 수 있어요")
		elif Learning.lesson > 0:
			sub = T.t("%d번째 판부터 이어서") % Learning.resume_round()
		var b := W.button(txt, "secondary" if done else "primary", 18, Vector2(0, 48))
		b.name = "LessonButton"
		b.pressed.connect(func(): lesson_requested.emit(Learning.resume_round()))
		v.add_child(b)
		v.add_child(W.label(sub, 13, T.TEXT_DIM, "ui", HORIZONTAL_ALIGNMENT_CENTER, 600))
	var grid := GridContainer.new()
	grid.columns = 2 if _portrait else 1
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 5)
	v.add_child(grid)
	for i in range(Learning.CHAPTERS.size()):
		var c: Array = Learning.CHAPTERS[i]
		var id: String = c[0]
		var b := W.button("%d   %s" % [i + 1, T.t(c[1])], "secondary", 16, Vector2(0, 44))
		b.name = "Chapter_" + id
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			Audio.play("page")
			_open(id, true))
		var mark := W.label("", 13, T.OK, "ui", HORIZONTAL_ALIGNMENT_RIGHT, 800)
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		mark.offset_right = -12.0
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(mark)
		grid.add_child(b)
		_tabs[id] = b
		_marks[id] = mark
	return v


func _refresh_marks() -> void:
	for id in _marks:
		var m: Label = _marks[id]
		if Learning.played.has(id):
			m.text = "✓ " + T.t("실전")
			m.add_theme_color_override("font_color", T.GOLD)
		elif Learning.practiced.has(id):
			m.text = "✓ " + T.t("연습")
			m.add_theme_color_override("font_color", T.OK)
		else:
			m.text = ""
		var b: Button = _tabs[id]
		W.set_kind(b, "active" if id == chapter else "secondary", 16)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_count.text = T.t("배운 것 %d / %d") % [Learning.count(), Learning.total()]


## ------------------------------------------------------------------ one chapter

func _open(id: String, focus_exercise := false) -> void:
	chapter = id
	for c in _right.get_children():
		_right.remove_child(c)
		c.queue_free()
	var info: Array = Learning.CHAPTERS[Learning.ids().find(id)]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(W.label(T.t(info[1]), 24, T.GOLD, "display", HORIZONTAL_ALIGNMENT_LEFT, 800))
	var key := W.label(KoreanWrap.wrap_text(T.t(info[2])), 15, T.GOLD_LIGHT, "ui", HORIZONTAL_ALIGNMENT_LEFT, 700)
	key.name = "KeyLine"
	key.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(key)
	_right.add_child(head)
	exercise = Exercise.new()
	_right.add_child(exercise)
	exercise.setup(id)
	exercise.solved.connect(_on_solved)
	_refresh_marks()
	_refresh_next()
	if focus_exercise and not exercise.picks.is_empty():
		exercise.picks[0].grab_focus.call_deferred()
	_refit()


func _refit() -> void:
	# the frame needs a few layout passes before it knows its own height (see help_screen.gd)
	for i in (3 if _settled else 4):
		await get_tree().process_frame
		if not is_inside_tree():
			return
		_frame.refresh_layout()
		var room := _frame.max_body_h_now - 4.0
		if room > 40.0:
			_fit.set_max(Vector2(-1.0, room))
	_settled = true
	_frame.refresh_layout()


func _on_solved(id: String) -> void:
	Learning.mark_practiced(id)
	_refresh_marks()
	_refresh_next()
	_next.grab_focus()


func _refresh_next() -> void:
	var nxt := Learning.next_chapter()
	if nxt == "":
		_next.text = T.t("닫기") if in_game else T.t("진짜 게임 시작")
		_frame.subtitle_label.text = KoreanWrap.wrap_text(T.t("이제 이 클럽의 게임을 알겠지? 진짜 승부를 시작할 시간이야."))
	else:
		_next.text = T.t("다음 장  ▶")


func _on_next() -> void:
	if Learning.next_chapter() == "":
		if in_game:
			close()
		else:
			play_requested.emit()
		return
	# the next chapter still to learn, in order from here
	var ids := Learning.ids()
	var at := ids.find(chapter)
	for k in range(1, ids.size() + 1):
		var id: String = ids[(at + k) % ids.size()]
		if not Learning.learned(id) or k == ids.size():
			Audio.play("page")
			_open(id, true)
			return


func _step(delta: int) -> void:
	var ids := Learning.ids()
	Audio.play("page")
	_open(ids[posmod(ids.find(chapter) + delta, ids.size())], true)


func _open_rules() -> void:
	var h := HelpScreen.new()
	h.start_page = int(Learning.CHAPTERS[Learning.ids().find(chapter)][3][0])
	get_parent().add_child(h)            # a sibling: the modal stack hides everything under its top window


func close() -> void:
	Audio.play("click")
	closed.emit()
	if _prev_focus != null and is_instance_valid(_prev_focus) and _prev_focus.is_inside_tree() and _prev_focus.is_visible_in_tree():
		_prev_focus.grab_focus.call_deferred()
	queue_free()


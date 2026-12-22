extends Control
## v22: the left end of the centre stage while you choose a card: what the card in your hand would do, before you play it.
##   nothing chosen -> "카드를 고르세요", how many seats have played, what the ★ means
##   a gambler      -> the venue (its colour, icon and name), its money now, ★ if it is the biggest, the rule in one line
##   a police card  -> the same venue in police red, and what the raid does
## Public information only (the venue's money, the rule); the rival read sits to its right.
## Drawn, not built from labels: it changes on every hover / D-pad step and must cost nothing.

const T = preload("res://ui/tokens.gd")

var u := 1.0
var bar_id := ""
var kind := ""            # "ZOCKER" | "RAZZIA" | ""
var pot := 0
var top := false
var die := 0
var ready_n := 0
var seats := 0
var guests := -1.0        # police card: chance that a gambler comes to this venue (-1 = not shown)


const GUESTS_LOW := 0.22
const GUESTS_HIGH := 0.45


static func guest_word(p: float) -> String:
	return "높음" if p >= GUESTS_HIGH else ("낮음" if p >= GUESTS_LOW else "희박")      # came in 59 % / 24 % / 2 % of cases (tests/house_rules_test.gd)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_card(p_bar: String, p_kind: String, p_pot: int, p_top: bool, p_die: int, p_guests: float = -1.0) -> void:
	if p_bar == bar_id and p_kind == kind and p_pot == pot and p_top == top and p_die == die and is_equal_approx(p_guests, guests):
		return
	bar_id = p_bar
	kind = p_kind
	pot = p_pot
	top = p_top
	die = p_die
	guests = p_guests
	queue_redraw()


func show_seats(p_ready: int, p_seats: int) -> void:
	if p_ready != ready_n or p_seats != seats:
		ready_n = p_ready
		seats = p_seats
		queue_redraw()


func _line(f: Font, pos: Vector2, txt: String, px: int, w: float, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var t := T.ellipsize(f, txt, px, w)
	T.note_text(self, px, t)
	draw_string(f, pos, t, align, w, px, col)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	if r.size.x < 60.0 or r.size.y < 40.0:
		return
	var raid := kind == "RAZZIA"
	var col: Color = (T.RAID_RED if raid else T.bar_color(bar_id)) if bar_id != "" else T.FRAME_MUTED
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(T.WALNUT_DEEP, 0.91)
	sb.border_color = Color(col, 0.9 if bar_id != "" else 0.5)
	sb.set_border_width_all(maxi(1, int(1.5 * u)))
	sb.border_width_left = maxi(3, int(6.0 * u))              # the venue's colour as a spine, like the poster headers
	sb.set_corner_radius_all(int(8.0 * u))
	sb.anti_aliasing = true
	sb.draw(get_canvas_item(), r)
	var pad := 12.0 * u
	var x0 := r.position.x + pad + 4.0 * u
	var w := r.size.x - pad * 2.0 - 4.0 * u
	var ui := T.font("ui", 800)
	var ui6 := T.font("ui", 600)
	var small := int(round(maxf(T.MIN_SCREEN_PX, 12.0 * u)))
	if bar_id == "":
		var tp := int(round(maxf(T.MIN_SCREEN_PX, 18.0 * u)))
		var y := r.position.y + r.size.y * 0.5 - tp * 0.35
		_line(T.font("title", 800), Vector2(x0, y), T.t("카드를 고르세요"), tp, w, T.TEXT)
		if seats > 0:
			_line(ui6, Vector2(x0, y + small + 8.0 * u), T.t("제출 %d / %d · ★ = 가장 큰 판돈") % [ready_n, seats], small, w, T.TEXT_DIM)
		return
	# 1) what playing it means
	var head := T.t("경찰 단속") if raid else T.t("이 카드를 내면")
	var y1 := r.position.y + pad + small * 0.8
	_line(ui, Vector2(x0, y1), head, small, w, T.RAID_RED.lightened(0.3) if raid else T.TEXT_DIM)
	# 2) the venue: icon + name in its colour
	var np := int(round(maxf(T.MIN_SCREEN_PX, 16.0 * u)))
	var y2 := y1 + np + 4.0 * u
	var nx := x0
	var ico := T.venue_icon(bar_id)
	if ico != null:
		var isz := np * 1.05
		draw_texture_rect(ico, Rect2(nx, y2 - isz * 0.85, isz, isz), false, col.lightened(0.25))
		nx += isz + 6.0 * u
	_line(T.font("title", 800), Vector2(nx, y2), T.bar_name(bar_id), np, x0 + w - nx, col.lightened(0.35))
	# 3) its money now (+ ★ when it is the biggest pot on the table)
	var mp := int(round(maxf(T.MIN_SCREEN_PX, 24.0 * u)))
	var y3 := y2 + mp + 2.0 * u
	var mf := T.font("money", 800)
	var mtxt := T.money(pot)
	draw_string(mf, Vector2(x0, y3), mtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, mp, T.GOLD)
	var after := x0 + mf.get_string_size(mtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, mp).x + 8.0 * u
	var tag := (T.t("★ 최고 판돈") if top else T.t("현재 판돈"))
	if after + 40.0 * u < x0 + w:
		_line(ui, Vector2(after, y3 - 3.0 * u), tag, small, x0 + w - after, T.GOLD if top else T.TEXT_DIM)
	# 4) the rule, one line
	var rule := T.t("도박꾼을 쫓아내고 판돈 차지 · 없으면 그대로") if raid else T.t("혼자면 전부 · 여럿이면 협상")
	var rule_col := T.TEXT_DIM
	if raid and guests >= 0.0:               # v40: a raid on an empty house was the most common wasted round: say how likely guests are
		rule = T.t("도박꾼이 올 가능성: %s") % T.t(guest_word(guests))
		rule_col = T.OK if guests >= GUESTS_HIGH else (T.GOLD if guests >= GUESTS_LOW else T.DANGER)
	var y4 := minf(r.end.y - pad * 0.7, y3 + small + 10.0 * u)
	if y4 > y3 + small * 0.8:
		_line(ui6, Vector2(x0, y4), rule, small, w, rule_col)

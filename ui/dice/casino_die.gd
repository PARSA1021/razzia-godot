extends Control
## v32: the casino die — a real cube drawn in 2.5D (no 3D scene, no physics engine): aged-ivory body with a chamfered
## edge, ink pips (the single pip in wine with a brass ring), light from the upper left, a contact shadow on the felt.
## Same API as the old flat DieView (value / idle / glow / dim / tumble / land), so every caller keeps working.
##
## The throw is directed, not simulated (docs/IN_GAME_VISUAL_V32.md §5): it comes in from the thrower's side, strikes
## the felt three times (each bounce lower and shorter), rolls along its travel and slows by friction, rocks once and
## stops. The pose is a pure function of elapsed time and of the FINAL face the engine already decided, so:
##   - the face that ends up on top is always `final` (the rotation that remains is unwound to zero at the end),
##   - the frame rate cannot change the result or the path (time-based, no integration),
##   - skipping (land) shows the same face at once. Randomness here is looks only, from a seed — never the result.

signal impact(n: int, strength: float)       # the die strikes the felt (1, 2, 3; then 4 = the final stop)
signal settled(face: int)                     # resting on `face`

const T = preload("res://ui/tokens.gd")
const Settings = preload("res://ui/settings.gd")
const Audio = preload("res://ui/audio.gd")

const IVORY := Color("eee2c4")
const IVORY_EDGE := Color("c7b086")
const INK := Color("1c1510")
const WINE := Color("8e2a35")
const TILT := 0.32                         # camera tilt from straight down (rad): a top face and a sliver of the front

# local face normals → value (opposite faces sum to 7), with tangents u × v = n for the pip layout
const FACES := [
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0), 1],
	[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0), 6],
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), 2],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0), 5],
	[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0), 3],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), 4],
]
const PIPS := {
	1: [Vector2(0, 0)],
	2: [Vector2(-0.5, -0.5), Vector2(0.5, 0.5)],
	3: [Vector2(-0.5, -0.5), Vector2(0, 0), Vector2(0.5, 0.5)],
	4: [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)],
	5: [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0, 0), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)],
	6: [Vector2(-0.5, -0.55), Vector2(0.5, -0.55), Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(-0.5, 0.55), Vector2(0.5, 0.55)],
}

var value := 0: set = _set_value          # the face on top right now (0 = none shown: waiting for the roll)
var glow := false: set = _set_glow         # the winner's die: a brass-gold rim
var idle := false: set = _set_idle         # waiting for the roll: blank faces, a "?" on top, turning slowly
var dim := false: set = _set_dim           # the loser's die
var hop := 0.0                             # kept for callers that read it: height above the felt (die sizes)
var drift := 0.0

var basis := Basis()                       # current orientation (world: X right, Y away from the viewer, Z up)
var pos := Vector3.ZERO                    # current position on / above the felt, in die sizes
var squash := 0.0                          # 0..1 flattening at a strike

var _final := 0
var _t := -1.0                             # time into the throw; < 0 = not throwing
var _dur := 1.0
var _plan := {}
var _hits := 0
var _idle_t := 0.0
var _pulse := 0.0
var _light := Vector3(-0.45, -0.55, 1.0).normalized()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(func(): pivot_offset = size / 2.0)
	set_process(false)


func _ready() -> void:
	_update_process()          # v35: Godot switches _process on at ready; a resting die must not redraw every frame


func _set_value(v: int) -> void:
	value = v
	if v > 0 and _t < 0.0 and top_face(basis) != v:
		basis = rest_basis(v, 0.0)
	queue_redraw()


func _set_glow(v: bool) -> void:
	glow = v
	_pulse = 1.0 if v else 0.0
	_update_process()
	queue_redraw()


func _set_idle(v: bool) -> void:
	idle = v
	if v:
		value = 0
		basis = rest_basis(1, 0.0)
	_update_process()
	queue_redraw()


func _set_dim(v: bool) -> void:
	dim = v
	modulate = Color(0.58, 0.56, 0.54, 1.0) if v else Color.WHITE


## v35: low-power presets redraw only when something changes; the waiting die then rests still (the throw itself
## always plays: it is the moment the player is watching).
static func _calm() -> bool:
	return Settings.reduce_motion or Settings.quality_effective in ["BATTERY", "DECK_40"]


func _update_process() -> void:
	set_process(_t >= 0.0 or (idle and not _calm()) or (_pulse > 0.0 and not _calm()))


## ------------------------------------------------------------------ orientation helpers (pure, testable)

## The orientation that rests `face` on top, turned `yaw` radians about the vertical.
static func rest_basis(face: int, yaw: float) -> Basis:
	var n := Vector3(0, 0, 1)
	for f in FACES:
		if int(f[3]) == face:
			n = f[0]
	var up := Vector3(0, 0, 1)
	var b := Basis()
	if n.is_equal_approx(up):
		b = Basis()
	elif n.is_equal_approx(-up):
		b = Basis(Vector3(1, 0, 0), PI)
	else:
		b = Basis(n.cross(up).normalized(), PI / 2.0)
	return Basis(up, yaw) * b


## Which face points up for an orientation.
static func top_face(b: Basis) -> int:
	var best := -2.0
	var face := 1
	for f in FACES:
		var z: float = (b * (f[0] as Vector3)).z
		if z > best:
			best = z
			face = int(f[3])
	return face


## ------------------------------------------------------------------ the throw

## Thrown onto the felt and settles on `final` over `secs` (presentation only: the engine decided `final`).
## `spin_dir` = which side it comes from (+1 from the left, -1 from the right).
func tumble(final: int, secs: float, spin_dir: float = 1.0) -> void:
	final = clampi(final, 1, 6)
	if secs <= 0.0 or not is_inside_tree() or Settings.reduce_motion:
		land(final)
		return
	idle = false
	_final = final
	_dur = secs
	_t = 0.0
	_hits = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([final, spin_dir, get_instance_id()])          # looks only
	var dir := Vector3(spin_dir, rng.randf_range(-0.35, -0.1), 0).normalized()   # travelling right/left, a little toward us
	_plan = {
		"dir": dir,
		"travel": rng.randf_range(1.0, 1.25),
		"roll_axis": Vector3(0, 0, 1).cross(dir).normalized(),      # rolling along the travel
		"roll": float(rng.randi_range(6, 8)) * PI / 2.0,             # whole quarter turns: it lands flat on a strike
		"tip_axis": dir,
		"tip": float(rng.randi_range(2, 4)) * PI / 2.0 * (1.0 if rng.randf() < 0.5 else -1.0),
		"yaw0": rng.randf_range(-1.2, 1.2),
		"yaw_rest": rng.randf_range(-0.22, 0.22),
		"heights": [1.05, 0.4, 0.13],
		"spans": [0.30, 0.18, 0.11],                                 # shares of the throw: three arcs
	}
	_update_process()
	_pose(0.0)
	await settled


## Lands on `final` at once (skip / reduced motion / fast-forward). Same face as a full throw.
func land(final: int) -> void:
	final = clampi(final, 1, 6) if final > 0 else 0
	var was_throwing := _t >= 0.0
	_t = -1.0
	idle = false
	pos = Vector3.ZERO
	hop = 0.0
	drift = 0.0
	squash = 0.0
	if final > 0:
		var yaw: float = float(_plan.get("yaw_rest", 0.0)) if _final == final else 0.0
		basis = rest_basis(final, yaw)
	value = final
	_update_process()
	queue_redraw()
	if was_throwing:
		settled.emit(final)


func stop_motion() -> void:
	_t = -1.0
	_update_process()


func _process(delta: float) -> void:
	if _t >= 0.0:
		_t += delta
		if _t >= _dur:
			_t = -1.0
			var f := _final
			_pose(_dur)
			_update_process()
			value = f
			settled.emit(f)
		else:
			_pose(_t)
	elif idle:
		_idle_t += delta
		basis = rest_basis(1, sin(_idle_t * 0.9) * 0.35)
		pos.z = 0.05 + 0.05 * sin(_idle_t * 2.1)
	if _pulse > 0.0 and glow:
		_pulse = maxf(0.0, _pulse - delta * 0.8)
		if _pulse <= 0.0:
			_update_process()
	queue_redraw()


static func _ease_out(x: float, k: float = 2.4) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, k)


## The pose at `t` seconds into a throw of `_dur` seconds (pure function of t and the plan).
func _pose(t: float) -> void:
	var p := clampf(t / _dur, 0.0, 1.0)
	var spans: Array = _plan["spans"]
	var heights: Array = _plan["heights"]
	var air := 0.0
	for s in spans:
		air += float(s)
	# height: three arcs, each strike lower
	var h := 0.0
	var acc := 0.0
	var arc := -1
	for i in spans.size():
		var sp := float(spans[i])
		if p < acc + sp:
			var f := (p - acc) / sp
			h = 4.0 * float(heights[i]) * f * (1.0 - f)
			arc = i
			break
		acc += sp
	var strikes := 0
	acc = 0.0
	for i in spans.size():
		acc += float(spans[i])
		if p >= acc:
			strikes += 1
	while _hits < strikes:
		_hits += 1
		var strength: float = [1.0, 0.55, 0.3][_hits - 1]
		squash = strength
		impact.emit(_hits, strength)
		_strike_sound(_hits, strength)
	var settle_at := 0.86
	if p >= settle_at and _hits == spans.size():
		_hits += 1
		impact.emit(_hits, 0.2)
		_strike_sound(_hits, 0.2)
	squash = maxf(0.0, squash - 0.12)
	# travel: fast in, friction to a stop
	var e_pos := _ease_out(p / settle_at, 2.2)
	var dir: Vector3 = _plan["dir"]
	var travel := float(_plan["travel"]) * (1.0 - e_pos)
	pos = Vector3(-dir.x * travel, -dir.y * travel, h)
	hop = h
	drift = pos.x
	# rotation left to unwind: rolling along the travel (all the way to the stop), a tumble in the air, a yaw
	var e_roll := _ease_out(p / settle_at, 1.8)
	var e_air := _ease_out(p / air, 1.6)
	var roll := float(_plan["roll"]) * (1.0 - e_roll)
	var tip := float(_plan["tip"]) * (1.0 - e_air)
	var yaw := float(_plan["yaw0"]) * (1.0 - e_roll)
	# the last rock: a damped tilt back and forth about the rolling axis, gone at the end
	var rock := 0.0
	if p > settle_at:
		var s := (p - settle_at) / (1.0 - settle_at)
		rock = 0.16 * sin(s * TAU * 1.5) * pow(1.0 - s, 2.0)
	var up := Vector3(0, 0, 1)
	var b := Basis(up, yaw) * Basis(_plan["roll_axis"], roll + rock) * Basis(_plan["tip_axis"], tip) * rest_basis(_final, float(_plan["yaw_rest"]))
	basis = b.orthonormalized()
	var top := top_face(basis)
	if top != value:
		value = top


func _strike_sound(n: int, strength: float) -> void:
	if not is_inside_tree():
		return
	if n == 1:
		Audio.play_pitched("dice_hit", 0.92, 1.5)
	elif n <= 3:
		Audio.play_pitched("dice_hit", 1.0 + 0.07 * float(n), -3.0 * float(n))
	else:
		Audio.play_pitched("dice_hit", 0.8, -6.0)


## ------------------------------------------------------------------ drawing

func _project(w: Vector3, c: Vector2, s: float) -> Vector2:
	# camera tilted toward the viewer: up on the table rises on screen, depth into the table foreshortens
	var sx := w.x
	var sy := w.y * cos(TILT) + w.z * sin(TILT)
	return c + Vector2(sx, -sy) * s


func _depth(n: Vector3) -> float:
	return n.z * cos(TILT) - n.y * sin(TILT)


func _rounded_square(inset: float, radius: float, steps: int = 4) -> PackedVector2Array:
	# a rounded square in face units ([-1, 1]), clockwise
	var out := PackedVector2Array()
	var r := radius
	var e := inset - r
	var corners := [Vector2(e, e), Vector2(-e, e), Vector2(-e, -e), Vector2(e, -e)]
	for ci in 4:
		var a0 := float(ci) * PI / 2.0
		for k in steps + 1:
			var a := a0 + float(k) / float(steps) * PI / 2.0
			out.append(corners[ci] + Vector2(cos(a), sin(a)) * r)
	return out


func _face_pt(n: Vector3, u: Vector3, v: Vector3, q: Vector2) -> Vector3:
	return (n + u * q.x + v * q.y) * 0.5


func _draw() -> void:
	var s := minf(size.x, size.y) * 0.7                        # cube edge in pixels
	var c := size / 2.0 + Vector2(0, s * 0.02)          # v35: clear of the score plate under it (4K check)
	var table := c + Vector2(pos.x, -pos.y * cos(TILT)) * s
	var body := table + Vector2(0, -pos.z * s * 0.95)            # height reads clearly on screen
	# contact shadow on the felt: smaller and fainter the higher the die is
	var lift := clampf(pos.z, 0.0, 1.2)
	var sh_k := 1.0 - lift * 0.45
	draw_set_transform(table + Vector2(s * 0.12, s * 0.34), 0.0, Vector2(1.0, 0.36))
	for i in 3:
		draw_circle(Vector2.ZERO, s * (0.78 - 0.14 * float(i)) * sh_k, Color(0, 0, 0, (0.12 + 0.06 * float(i)) * sh_k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# squash on a strike (screen space, about the bottom)
	var sq := squash * 0.16
	var xf := Transform2D(0.0, Vector2(1.0 + sq, 1.0 - sq), 0.0, body + Vector2(0, s * 0.5 * sq))
	var origin := Vector2(0, -s * 0.5 * sq)
	# silhouette: every face outline at full size, hull filled with the edge colour = the chamfer
	var hull_pts := PackedVector2Array()
	var vis: Array = []
	var outline := _rounded_square(1.0, 0.34, 3)
	for f in FACES:
		var n: Vector3 = basis * (f[0] as Vector3)
		var u: Vector3 = basis * (f[1] as Vector3)
		var v: Vector3 = basis * (f[2] as Vector3)
		for q in outline:
			hull_pts.append(_project(_face_pt(n, u, v, q), origin, s))
		var d := _depth(n)
		if d > 0.02:
			vis.append([n, u, v, int(f[3]), d])
	var hull := Geometry2D.convex_hull(hull_pts)
	draw_set_transform_matrix(xf)
	if glow:
		var gk := 0.5 + 0.5 * _pulse
		for i in 3:
			_draw_poly_outline(hull, Color(T.GOLD, (0.22 - 0.06 * float(i)) * gk), s * (0.05 + 0.05 * float(i)))
	var edge_shade := 0.78 + 0.18 * clampf((basis * Vector3(0, 0, 1)).z, 0.0, 1.0)
	draw_colored_polygon(hull, IVORY_EDGE * Color(edge_shade, edge_shade, edge_shade, 1.0))
	draw_polyline(_close(hull), Color(0.12, 0.08, 0.04, 0.55), maxf(1.0, s * 0.012), true)
	if glow:
		draw_polyline(_close(hull), T.GOLD, maxf(2.0, s * 0.03), true)
	# faces, chamfer inset, lit by the room light
	var face_shape := _rounded_square(0.9, 0.3, 4)
	for fv in vis:
		var n: Vector3 = fv[0]
		var u: Vector3 = fv[1]
		var v: Vector3 = fv[2]
		var lam := clampf(n.dot(_light), 0.0, 1.0)
		var k := 0.62 + 0.42 * lam
		var col := Color(IVORY.r * k, IVORY.g * k * 0.995, IVORY.b * k * 0.97, 1.0)
		var poly := PackedVector2Array()
		for q in face_shape:
			poly.append(_project(_face_pt(n, u, v, q), origin, s))
		draw_colored_polygon(poly, col)
		# a soft sheen toward the light on faces that face it
		if lam > 0.55:
			var sheen := PackedVector2Array()
			for q in _rounded_square(0.5, 0.3, 3):
				sheen.append(_project(_face_pt(n, u, v, q * 0.9 + Vector2(-0.18, 0.2)), origin, s))
			draw_colored_polygon(sheen, Color(1, 1, 1, 0.10 * (lam - 0.55) / 0.45))
		var face_val: int = fv[3]
		if idle:
			continue
		for pp in PIPS[face_val]:
			var big := face_val == 1
			var r := 0.27 if big else 0.165
			var ring := PackedVector2Array()
			var dot := PackedVector2Array()
			for k2 in 14:
				var a := float(k2) / 14.0 * TAU
				var o := Vector2(cos(a), sin(a))
				dot.append(_project(_face_pt(n, u, v, pp + o * r), origin, s))
				ring.append(_project(_face_pt(n, u, v, pp + o * r * 1.28), origin, s))
			if big:
				draw_colored_polygon(ring, T.BRASS * Color(k, k, k, 1.0))
				draw_colored_polygon(dot, WINE * Color(0.9 + 0.2 * lam, 0.9 + 0.2 * lam, 0.9 + 0.2 * lam, 1.0))
			else:
				draw_colored_polygon(dot, INK)
			# (v35: the faint lit rim per pip is gone — two draw calls a pip for a 10 % highlight nobody saw; Phase 6)
	if idle:
		var top_n := basis * Vector3(0, 0, 1)
		var tc := _project(top_n * 0.5, origin, s)
		var f := T.font("title", 800)
		var fs := int(s * 0.55)
		var qw := f.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(f, tc + Vector2(-qw / 2.0, fs * 0.33), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, T.BRASS)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _close(p: PackedVector2Array) -> PackedVector2Array:
	var o := p.duplicate()
	if o.size() > 0:
		o.append(o[0])
	return o


func _draw_poly_outline(p: PackedVector2Array, col: Color, w: float) -> void:
	draw_polyline(_close(p), col, w, true)

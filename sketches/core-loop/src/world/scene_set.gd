extends Node3D

# A small place that people left: a model that stands beside the ride, sways in the wind and comes apart when a ball
# goes through it. Nothing here is solid and nothing here writes the ball's velocity, so it can stop nobody.
#
# What the model's nodes are called says how they behave:
#   whole            everything that stands, as one mesh, drawn until the first touch
#   post_* roof_*    a roof comes down when two of the posts under it are gone
#   chain_04 rail_*  a chain end tied to a rail; when it goes, what hangs on the same chain comes down
#   cloth_04 hook_04 hang from their own origin and sway
#   pole_20          carries the cloth of the same number down with it
#   boot_*           falls when the plank under it goes
#   crib_* board_* thing_*   walls of heavy timber and stone, a board on a wall, loose gear on the ground
#   bit_wall_3_5     one piece of wall_3, which is drawn as one mesh until it is hit
# Where a flying piece is follows from the time since it was struck, so it lands in the same spot at any frame rate.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const PieceSurfaces := preload("res://src/world/piece_surfaces.gd")

# In the props file, not in the layout: nothing here shapes the ground, so moving one makes no baked map stale.
const FILE_DIR := "res://src/world/park/props/"
const MODEL := "res://assets/models/%s.glb"
const SEEN_M := 320.0
const NEAR_M := 90.0
const BALL_R := 1.0
const STEP_M := 0.4
const POSTS_TO_FALL := 2
const PLANK_M := 2.0
# The share of the ball's push that reaches what a struck plank carries.
const KNOCK := 0.2
const ROOF_WAIT_S := 0.3
const LET_GO_WAIT_S := 0.12
const SLIDE_S := 0.45
const SOUND_GAP_S := 0.09
const WAKE_M := 5.0
const WIND := Vector3(0.8, 0.0, 0.6)
# How far the wind moves it (radians), how much of the ball's speed it takes, how fast it is thrown up, how many times
# it turns over, how flat it lies in the end, and what it sounds like. "reach" is how far beyond the ball itself it is
# taken: the rush of a ball rolling under the clothes pulls them off their hooks.
const KINDS := {
	"cloth": {"sway": 0.045, "share": 0.85, "up": 5.0, "turns": 0.5, "flat": 0.4, "sound": "", "dust": "", "reach": 1.3},
	"hook": {"sway": 0.11, "share": 0.55, "up": 3.0, "turns": 1.0, "flat": 1.0, "sound": "chain_crash", "dust": ""},
	"chain": {"sway": 0.0, "share": 0.30, "up": 1.0, "turns": 0.0, "flat": 1.0, "sound": "chain_crash", "dust": ""},
	"boot": {"sway": 0.0, "share": 0.70, "up": 7.0, "turns": 2.0, "flat": 1.0, "sound": "", "dust": ""},
	"wall": {"sway": 0.0, "share": 0.55, "up": 4.0, "turns": 1.0, "flat": 1.0, "sound": "destructible_timber", "dust": "timber"},
	"bench": {"sway": 0.0, "share": 0.55, "up": 4.0, "turns": 0.5, "flat": 1.0, "sound": "destructible_timber", "dust": "timber"},
	"crib": {"sway": 0.0, "share": 0.35, "up": 2.5, "turns": 0.5, "flat": 1.0, "sound": "destructible_timber", "dust": "timber"},
	"board": {"sway": 0.0, "share": 0.60, "up": 4.0, "turns": 0.5, "flat": 1.0, "sound": "destructible_timber", "dust": "timber"},
	"thing": {"sway": 0.0, "share": 0.60, "up": 4.0, "turns": 1.0, "flat": 1.0, "sound": "destructible_timber", "dust": ""},
	"pole": {"sway": 0.0, "share": 0.40, "up": 2.0, "turns": 0.0, "flat": 1.0, "sound": "destructible_timber", "dust": ""},
	"rail": {"sway": 0.0, "share": 0.50, "up": 3.0, "turns": 0.5, "flat": 1.0, "sound": "destructible_timber", "dust": "timber"},
	"post": {"sway": 0.0, "share": 0.35, "up": 1.5, "turns": 0.0, "flat": 1.0, "sound": "destructible_timber", "dust": "timber"},
	"roof": {"sway": 0.0, "share": 0.0, "up": 0.0, "turns": 0.0, "flat": 1.0, "sound": "prop_crew_collapse", "dust": "iron"},
	"footing": {"fixed": true},
}


class Piece extends RefCounted:
	var name := ""
	var kind := ""
	var number := ""
	var view: Node3D
	var home := Transform3D.IDENTITY
	var box := AABB()
	var bits: Array[Piece] = []
	var loose := false
	var wait := 0.0
	var t := 0.0
	var air_s := 0.0
	var from := Transform3D.IDENTITY
	var throw := Vector3.ZERO
	var middle := Vector3.ZERO
	var rest := Basis.IDENTITY
	var rest_y := 0.0
	var spin := Vector3.UP
	var lean := Vector2.ZERO
	var lean_speed := Vector2.ZERO

	func resting() -> bool:
		return loose and t >= air_s + SLIDE_S


var broken := false

var _player
var _dust := Callable()
var _sfx := Callable()
var _ground := Callable()
var _gravity := 20.0
var _whole: Node3D
var _pieces: Array[Piece] = []
var _hanging: Array[Piece] = []
var _flying: Array[Piece] = []
var _bounds := AABB()
var _last := Vector3.INF
var _clock := 0.0
var _quiet := 0.0


static func rows_of(map_id: String) -> Array:
	var path := FILE_DIR + map_id + ".json"
	if not FileAccess.file_exists(path):
		return []
	return JSON.parse_string(FileAccess.get_file_as_string(path)).get("set_rows", [])


# Where scattered scenery has to stay away, because a boulder in front would hide what a place has to show.
static func clear_ground(map_id: String) -> Array:
	return rows_of(map_id).filter(func(row: Dictionary) -> bool: return row.has("clear_m")).map(func(row: Dictionary) -> Dictionary:
		return {"at": Vector2(row["at"][0], row["at"][1]), "radius": float(row["clear_m"])})


# hands: player, ground(x, z) -> y, gravity, and in a drawn game dust(at, half, kind, dir, speed) and sfx(id, at, db, pitch).
func setup(row: Dictionary, hands: Dictionary) -> void:
	name = "SceneSet_" + String(row["id"])
	top_level = true
	_player = hands.get("player")
	_ground = hands["ground"]
	_gravity = float(hands["gravity"])
	_dust = hands.get("dust", Callable())
	_sfx = hands.get("sfx", Callable())
	var at := Vector3(row["at"][0], 0.0, row["at"][1])
	at.y = _height(at) + float(row.get("raise", 0.0))
	transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(row["yaw_deg"]))), at)
	var model: Node3D = load(MODEL % String(row["model"])).instantiate()
	PieceSurfaces.dress(model)
	add_child(model)
	_read(model)


func _read(model: Node3D) -> void:
	var by_name := {}
	var views := model.find_children("*", "MeshInstance3D", true, false)
	for view: MeshInstance3D in views:
		view.visibility_range_end = SEEN_M
		if view.name == "whole":
			_whole = view
			_bounds = view.get_aabb().grow(BALL_R)
			continue
		var words := String(view.name).split("_")
		var part := words[0] == "bit"
		var p := Piece.new()
		p.name = view.name
		p.kind = words[1] if part else words[0]
		p.number = words[1] if words.size() > 1 and not part else ""
		p.view = view
		p.home = view.transform
		p.box = p.home * view.get_aabb()
		p.middle = view.get_aabb().get_center()
		by_name[p.name] = p
		LoosePaint.prepare(view, self)
		view.visible = false
		if part:
			continue
		_pieces.append(p)
		if p.kind == "cloth" or p.kind == "hook":
			_hanging.append(p)
			view.visible = true
	for id: String in by_name:
		if id.begins_with("bit_"):
			by_name["%s_%s" % [id.split("_")[1], id.split("_")[2]]].bits.append(by_name[id])


func _physics_process(delta: float) -> void:
	if _player == null or _player.is_frozen() or _player.in_set_piece():
		_last = Vector3.INF
		return
	step_ball(_player.ball_position(), _player.state.velocity, delta)


# One tick of the ball: what it reached on its way here goes.
func step_ball(ball: Vector3, velocity: Vector3, delta: float) -> void:
	_quiet = maxf(_quiet - delta, 0.0)
	var here := to_local(ball)
	var before := here if not _last.is_finite() else _last
	_last = here
	if not _bounds.grow(WAKE_M).has_point(here):
		return
	var way := global_basis.inverse() * velocity
	_wake(here, way, delta)
	# A ball set down somewhere else has not rolled through what lies between.
	if before.distance_to(here) > maxf(velocity.length() * delta * 3.0, 2.0):
		before = here
	var steps := maxi(ceili(before.distance_to(here) / STEP_M), 1)
	for k in steps:
		_strike(before.lerp(here, float(k + 1) / steps), way)


func _strike(at: Vector3, way: Vector3) -> void:
	if way.length() < 1.0:
		return
	for p: Piece in _pieces.duplicate():
		if KINDS[p.kind].has("fixed") or not _reached(p, at):
			continue
		if not broken:
			_break()
		if p.loose:
			_throw(p, way, at)
		elif p.bits.is_empty():
			_let_go(p, way, at)
		else:
			_split(p)
			for bit in p.bits:
				if _reached(bit, at):
					_let_go(bit, way, at)


func _reached(p: Piece, at: Vector3) -> bool:
	if p.loose:
		return p.resting() and p.kind != "roof" and (p.view.transform * p.middle).distance_to(at) < BALL_R + 0.2
	return at.distance_to(at.clamp(p.box.position, p.box.end)) < BALL_R + float(KINDS[p.kind].get("reach", 0.0))


func fallen() -> Array[String]:
	var names: Array[String] = []
	for p in _pieces:
		if p.loose:
			names.append(p.name)
	return names


# From one mesh to its parts, in the frame it is touched.
func _break() -> void:
	broken = true
	_whole.visible = false
	for p in _pieces:
		p.view.visible = true


func _split(p: Piece) -> void:
	p.view.visible = false
	_pieces.erase(p)
	for bit in p.bits:
		bit.view.visible = true
		_pieces.append(bit)


func _let_go(p: Piece, way: Vector3, at: Vector3) -> void:
	_throw(p, way, at)
	var there := global_transform * at
	var dust: String = KINDS[p.kind]["dust"]
	if dust != "" and _dust.is_valid() and _quiet <= 0.0:
		_dust.call(there, Vector3(0.6, 0.6, 0.6), dust, (global_basis * way).normalized(), way.length())
	_sound(p, there)
	if p.kind in ["chain", "pole"]:
		for q in _hanging:
			if q.number == p.number and not q.loose:
				_drop(q, LET_GO_WAIT_S)
	elif p.kind == "bench" and p.box.size.x > PLANK_M:
		for q in _pieces:
			if q.kind == "boot" and not q.loose and p.box.grow(0.1).has_point(Vector3(q.home.origin.x, p.box.get_center().y, p.box.get_center().z)):
				_throw(q, way * KNOCK, at)
	elif p.kind == "post":
		for roof in _pieces:
			if roof.kind == "roof" and not roof.loose and _under(roof).filter(func(q: Piece) -> bool: return q.loose).size() >= POSTS_TO_FALL:
				_bring_down(roof)


func _under(roof: Piece) -> Array[Piece]:
	return _pieces.filter(func(q: Piece) -> bool: return q.kind == "post" and _in_bay(q, roof))


func _in_bay(q: Piece, roof: Piece) -> bool:
	var x := q.box.get_center().x if q.kind == "post" else q.home.origin.x
	return x > roof.box.position.x - 0.1 and x < roof.box.end.x + 0.1


# With the roof go the clothes and chains on it, and the posts that hold up no other.
func _bring_down(roof: Piece) -> void:
	_drop(roof, ROOF_WAIT_S)
	for q in _pieces:
		if q.loose or not _in_bay(q, roof):
			continue
		if q.kind in ["cloth", "hook", "chain"]:
			_drop(q, ROOF_WAIT_S)
		elif q.kind == "post" and not _pieces.any(func(r: Piece) -> bool: return r.kind == "roof" and not r.loose and _in_bay(q, r)):
			_drop(q, ROOF_WAIT_S)


func _drop(p: Piece, wait: float) -> void:
	_throw(p, Vector3.ZERO, p.box.get_center())
	p.wait = wait


func _throw(p: Piece, way: Vector3, at: Vector3) -> void:
	var how: Dictionary = KINDS[p.kind]
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(p.name)
	var speed := way.length()
	var middle := p.view.transform * p.middle
	# Aside from the ball's line, not from where the tick caught it on that line.
	var line := (way * Vector3(1, 0, 1)).normalized()
	var aside := (middle - at) * Vector3(1, 0, 1)
	aside -= line * aside.dot(line)
	p.from = p.view.transform
	p.throw = Vector3(way.x, 0.0, way.z) * float(how["share"]) * dice.randf_range(0.7, 1.2)
	p.throw += aside.limit_length(1.0) * minf(speed, 20.0) * 0.18
	p.throw += Vector3(dice.randf_range(-0.6, 0.6), 0.0, dice.randf_range(-0.6, 0.6))
	p.throw.y = float(how["up"]) * clampf(speed / 20.0, 0.0, 1.4) * dice.randf_range(0.6, 1.2)
	p.t = 0.0
	p.wait = 0.0
	p.spin = Vector3(p.throw.z, 0.0, -p.throw.x).normalized() if absf(p.throw.x) + absf(p.throw.z) > 0.01 else Vector3.RIGHT
	p.spin *= roundf(float(how["turns"]) * clampf(speed / 14.0, 0.0, 2.0)) * TAU
	_lay(p, dice)
	p.air_s = _air_time(p, middle)
	if not p.loose:
		p.loose = true
		LoosePaint.wear(p.view)
		_hanging.erase(p)
	if p not in _flying:
		_flying.append(p)


# It comes to lie on its broad side, the way round it nearly was.
func _lay(p: Piece, dice: RandomNumberGenerator) -> void:
	var size: Vector3 = (p.view as MeshInstance3D).get_aabb().size
	var thin := size.min_axis_index()
	var now := p.from.basis.orthonormalized()
	var up := now[thin]
	var side := 1.0 if up.y >= 0.0 else -1.0
	var turn := Quaternion.IDENTITY
	if up.y * side < 0.9999:
		turn = Quaternion(up * side, Vector3.UP)
	var flat := float(KINDS[p.kind]["flat"])
	var squash := Vector3.ONE
	squash[thin] = flat
	p.rest = Basis(Vector3.UP, dice.randf_range(-0.5, 0.5) if p.kind != "roof" else 0.06) * Basis(turn) * now * Basis.from_scale(squash)
	p.rest_y = size[thin] * 0.5 * flat


func _air_time(p: Piece, middle: Vector3) -> float:
	var t := 0.5
	for _k in 3:
		var fall := middle.y - _floor_at(middle + p.throw * t, p.rest_y)
		t = (p.throw.y + sqrt(maxf(p.throw.y * p.throw.y + 2.0 * _gravity * fall, 0.0))) / _gravity
	return maxf(t, 0.05)


func _floor_at(local: Vector3, above: float) -> float:
	return _height(global_transform * local) - global_position.y + above


func _height(at: Vector3) -> float:
	return float(_ground.call(at.x, at.z))


func _process(delta: float) -> void:
	_clock += delta
	_fly(delta)
	var eye := get_viewport().get_camera_3d()
	if eye != null and eye.global_position.distance_to(global_position) < NEAR_M:
		_sway(delta)


func _fly(delta: float) -> void:
	for p: Piece in _flying.duplicate():
		if p.wait > 0.0:
			p.wait -= delta
			continue
		var was := p.t
		p.t += delta
		p.view.transform = pose(p)
		if was < p.air_s and p.t >= p.air_s and p.kind in ["roof", "post"]:
			_landed(p)
		if p.resting():
			_flying.erase(p)


func _landed(p: Piece) -> void:
	var there := global_transform * (p.view.transform * p.middle)
	if _dust.is_valid():
		_dust.call(there, p.box.size * Vector3(0.4, 0.1, 0.4), KINDS[p.kind]["dust"], Vector3.FORWARD, 8.0)
	_sound(p, there)


# Thrown, down, and a short slide. The turning ends where it lies flat.
func pose(p: Piece) -> Transform3D:
	var start := p.from * p.middle
	var level := p.throw * Vector3(1, 0, 1)
	var air := minf(p.t, p.air_s)
	var at := start + p.throw * air + Vector3.DOWN * 0.5 * _gravity * air * air
	if p.t > p.air_s:
		var u := clampf((p.t - p.air_s) / SLIDE_S, 0.0, 1.0)
		at = start + level * (p.air_s + SLIDE_S * 0.5 * (u - u * u * 0.5))
		at.y = _floor_at(at, p.rest_y) + sin(PI * u) * minf(level.length() * 0.03, 0.3)
	var done := smoothstep(0.0, 1.0, clampf(p.t / p.air_s, 0.0, 1.0))
	var was := p.from.basis.orthonormalized()
	var turned := Basis(was.get_rotation_quaternion().slerp(p.rest.orthonormalized().get_rotation_quaternion(), done))
	if p.spin != Vector3.ZERO:
		turned = Basis(p.spin.normalized(), p.spin.length() * done) * turned
	turned *= Basis.from_scale(p.from.basis.get_scale().lerp(p.rest.get_scale(), done))
	return Transform3D(turned, at - turned * p.middle)


# The air a ball drags along pulls at what hangs above it.
func _wake(ball: Vector3, way: Vector3, delta: float) -> void:
	for p in _hanging:
		var low := p.box.get_center()
		var near := 1.0 - Vector2(low.x - ball.x, low.z - ball.z).length() / WAKE_M
		if near > 0.0:
			p.lean_speed += Vector2(way.x, way.z) * near * delta * (0.9 if p.kind == "hook" else 0.5)


func _sway(delta: float) -> void:
	var calm := MotionPrefs.reduced_motion
	var wind := global_basis.inverse() * WIND
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 120.0)
		left -= dt
		for p in _hanging:
			var pull := -9.81 / maxf(p.box.size.y, 0.5) * p.lean - p.lean_speed * 0.9
			p.lean_speed += pull * dt
			p.lean = (p.lean + p.lean_speed * dt).limit_length(0.9)
	for p in _hanging:
		var gust := 0.0
		if not calm:
			var beat := _clock * sqrt(9.81 / maxf(p.box.size.y, 0.5)) * 0.8 + p.home.origin.x * 0.55
			gust = float(KINDS[p.kind]["sway"]) * (0.45 + 0.4 * sin(_clock * 0.37 + p.home.origin.x * 0.2)) * (0.35 + sin(beat) + 0.3 * sin(beat * 1.71 + p.home.origin.x))
		var lean := p.lean + Vector2(wind.x, wind.z) * gust
		p.view.transform = Transform3D(Basis(Vector3.FORWARD, -lean.x) * Basis(Vector3.RIGHT, -lean.y) * p.home.basis, p.home.origin)


func _sound(p: Piece, at: Vector3) -> void:
	var id: String = KINDS[p.kind]["sound"]
	if id == "" or not _sfx.is_valid() or _quiet > 0.0:
		return
	_quiet = SOUND_GAP_S
	_sfx.call(id, at, -4.0, 1.0)

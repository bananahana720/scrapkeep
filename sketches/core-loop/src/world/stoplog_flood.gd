extends RefCounted

# The rules of the water behind a timber wall: a level pond until the wall goes, then one flood down a line of ground.
# It holds no node, so a test can step it with made-up balls and a made-up ground.
#
# The water pushes the ball along the line only, and only up to the speed it is given. It never lifts, slows or aims it.

const Route := preload("res://src/world/route.gd")

enum { HELD, RUNNING, GONE }

const POND_DRAIN_S := 2.5
const FLAT_MPS := 14.0
const SLOPE_MPS := 40.0
const SPEED_EASE := 1.4
const BODY_M := 80.0
const CREST_M := 1.1
const BODY_DEEP_M := 0.7
const RISE_M := 4.0
const FADE_M := 30.0
const PUSH := 7.0
const PUSH_GAIN := 2.0
const RIDE_M := 1.6
const SWEEP_DEEP_M := 0.3
const CREST_CARRY_M := 18.0
const CARRY := 0.8
const SECTION_M := 3.0
const COLUMNS := 12

var phase := HELD
var front := 0.0
var speed := FLAT_MPS
var pond: Rect2
var pond_level := 0.0
var pond_deep := 0.0
var run: Route
# Floor height under every vertex of the sheet, section by section, and the level each section fills from.
var floors := PackedFloat32Array()
var bases := PackedFloat32Array()

var _halves := PackedFloat32Array()
var _ground := Callable()
var _wall_m := 0.0
var _drained := 0.0


# line: [x, z, half width] points from inside the pond to where the water dies. wall_m: how far along it the wall stands.
func _init(line: Array, wall_m: float, basin: Rect2, level: float, deep: float, ground: Callable) -> void:
	var flat := PackedVector2Array()
	for p in line:
		flat.append(Vector2(p[0], p[1]))
		_halves.append(float(p[2]))
	run = Route.new(flat)
	pond = basin
	pond_level = level
	pond_deep = deep
	_ground = ground
	_wall_m = wall_m
	front = wall_m
	_survey()


func _survey() -> void:
	for i in sections():
		var d := section_m(i)
		var across := PackedFloat32Array()
		for k in COLUMNS + 1:
			var p := spot(d, k * 2.0 / COLUMNS - 1.0)
			across.append(_ground.call(p.x, p.y))
		floors.append_array(across)
		across.sort()
		bases.append(across[COLUMNS / 2])


func sections() -> int:
	return ceili(run.total / SECTION_M) + 1


func section_m(i: int) -> float:
	return minf(i * SECTION_M, run.total)


func half_at(d: float) -> float:
	for i in range(1, run.lengths.size()):
		if d <= run.lengths[i]:
			return lerpf(_halves[i - 1], _halves[i], inverse_lerp(run.lengths[i - 1], run.lengths[i], maxf(d, 0.0)))
	return _halves[_halves.size() - 1]


# u runs -1 to 1 across the water, positive to the right of the flow.
func spot(d: float, u: float) -> Vector2:
	return run.at(d) + _side(d) * u * half_at(d)


# The way across, eased over a corner of the line so the sheet does not tear there.
func _side(d: float) -> Vector2:
	var along := (run.tangent(d - 8.0) + run.tangent(d + 8.0)).normalized()
	return Vector2(-along.y, along.x)


# [metres along, -1 to 1 across].
func locate(point: Vector3) -> Vector2:
	var flat := Vector2(point.x, point.z)
	var d := run.project(flat).x
	return Vector2(d, (flat - run.at(d)).dot(_side(d)) / half_at(d))


func release() -> void:
	if phase == HELD:
		phase = RUNNING


func step(delta: float) -> void:
	if phase != RUNNING:
		return
	_drained += delta
	var target := FLAT_MPS + SLOPE_MPS * maxf(0.0, _fall(front))
	speed += (target - speed) * (1.0 - exp(-SPEED_EASE * delta))
	front += speed * delta
	if front - BODY_M > run.total:
		phase = GONE


# How steeply the ground falls along the line here, 0.4 for a slope of 40 %.
func _fall(d: float) -> float:
	var i := clampi(floori(d / SECTION_M), 0, bases.size() - 2)
	return (bases[i] - bases[i + 1]) / maxf(section_m(i + 1) - section_m(i), 0.1)


# Metres the pond has sunk, over its whole depth by POND_DRAIN_S.
func pond_drop() -> float:
	return (pond_deep + 0.2) * clampf(_drained / POND_DRAIN_S, 0.0, 1.0)


# How deep the flood stands this far behind its front. stoplog_water.gdshader draws the same curve.
static func depth_behind(back: float) -> float:
	if back <= 0.0 or back >= BODY_M:
		return 0.0
	var crest := CREST_M * smoothstep(0.0, RISE_M, back)
	return lerpf(crest, BODY_DEEP_M, smoothstep(RISE_M, 24.0, back)) * smoothstep(BODY_M, BODY_M - 40.0, back)


func depth_at(at: Vector2) -> float:
	if phase != RUNNING or absf(at.y) >= 1.0 or at.x <= 0.0 or at.x >= run.total:
		return 0.0
	return depth_behind(front - at.x) * smoothstep(run.total, run.total - FADE_M, at.x) * (1.0 - pow(at.y, 4.0))


# The height of the water here, or -INF on dry ground.
func surface(point: Vector3) -> float:
	var ground: float = _ground.call(point.x, point.z)
	var top := -INF
	if phase != GONE and pond.has_point(Vector2(point.x, point.z)):
		top = pond_level - pond_drop()
	var at := locate(point)
	var deep := depth_at(at)
	if deep > 0.0:
		top = maxf(top, minf(_base(at.x), ground) + deep)
	return top if top > ground else -INF


func _base(d: float) -> float:
	var i := clampi(floori(d / SECTION_M), 0, bases.size() - 2)
	return lerpf(bases[i], bases[i + 1], clampf((d - section_m(i)) / SECTION_M, 0.0, 1.0))


func push(ball: Vector3, velocity: Vector3, up_to: float) -> Vector3:
	if phase != RUNNING:
		return Vector3.ZERO
	var at := locate(ball)
	if depth_at(at) <= 0.0 or ball.y - surface(ball) > RIDE_M:
		return Vector3.ZERO
	var along := run.tangent(at.x)
	var going := Vector2(velocity.x, velocity.z)
	if going.length() >= up_to or going.dot(along) < -0.5:
		return Vector3.ZERO
	var accel := clampf((up_to - going.length()) * PUSH_GAIN, 0.0, PUSH)
	return Vector3(along.x, 0.0, along.y) * accel


# Whether the flood is strong enough here to take a light machine off its feet.
func sweeps(feet: Vector3) -> bool:
	return depth_at(locate(feet)) >= SWEEP_DEEP_M and feet.y - surface(feet) < RIDE_M


# Which way loose things drift here, in metres a second. The crest carries them, and the body behind it lets go.
func drift(point: Vector3) -> Vector3:
	var at := locate(point)
	if front - at.x > CREST_CARRY_M or depth_at(at) <= 0.0:
		return Vector3.ZERO
	var along := run.tangent(at.x)
	return Vector3(along.x, 0.0, along.y) * speed * CARRY

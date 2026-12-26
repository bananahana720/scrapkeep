extends Node3D

# What a landed mountain does to the ground round it, so that a pilot who looks elsewhere knows of it too: dust shoots out
# at its foot and stands there for seconds, a closed front of it rolls out over the bowl and comes to rest, and the blow
# runs on under the ground: small stones jump where it passes the ball. It is a picture only: it has no body, it takes no health, and wherever the ball is, it lies thin between the
# ball and the way out.

const Dust := preload("res://assets/shaders/break_dust.gdshader")

const RAYS := 96
const ROWS := 2
# Along so many lines the ground is measured.
const LINES := 48
# So far that it still passes a ball that rolls away from it.
const REACH_M := 320.0
const FROM_M := 9.0
# It starts fast and rolls out.
const SLOWS_S := 2.2
# The blow itself is seen first: only then the dust is thick.
const RISES_S := Vector2(0.2, 0.55)
const FOOT_RISES_S := Vector2(0.35, 0.8)
# So long the dust runs with the blow. Then it slows down, comes to rest here and is gone.
const RUNS_S := 0.5
const END_M := 110.0
const FADES_S := Vector2(0.6, 1.7)
const LIFE_S := 9.0
# Each cloud of the front is so many times as wide as the next one is away, so that it has no gaps, and never narrower.
const OVERLAP := 1.7
const NARROWEST_M := 11.0
# High near the foot. Farther out it is so low that a pilot looks over it.
const HIGH_M := Vector2(14.0, 5.0)
const LOW_FROM_M := 110.0
# From here on a cloud is so many times as high as it is wide: a flat one looks like a stripe from above.
const ROUND := 0.7
const ROUND_FROM_M := Vector2(72.0, 88.0)
const THICK := 0.62
# The dust at the foot: how many clouds, how far they shoot out and up, how wide they swell, and how long they stand.
const FOOT_CLOUDS := 54
const FOOT_OUT_M := Vector2(9.0, 31.0)
const FOOT_UP_M := Vector2(2.0, 24.0)
const FOOT_WIDE_M := Vector2(9.0, 21.0)
const FOOT_STANDS_S := Vector2(4.2, 8.4)
# The dry grass of the bowl in the grey of the rock.
const GRASS := Color(0.6, 0.56, 0.44)
# So far beside the sight from the ball to the way out it is thin, and from there on so far until it is whole.
const SIGHT_M := 3.0
const SIGHT_SOFT_M := 12.0
const BEHIND_BALL_M := 16.0
const STEP_M := 12.0
# It does not run down over an edge: steeper than this it ends.
const STEEPEST := 1.3
const FADES_M := 14.0
# Round the way out, half as wide as this, there is only a haze.
const CLEAR_RAD := 0.35
const HAZE := 0.16
const STONES := 44
const STONES_FROM := Vector2(6.0, 40.0)
const STONE_SIZE := Vector2(0.35, 0.9)
const JUMP_MPS := Vector2(4.0, 9.0)
const FALL_MPS2 := 20.0
const LIES_S := 0.5

var _middle := Vector3.ZERO
var _gate := Vector2.ZERO
var _out := 0.0
var _sight_from := Vector2.ZERO
var _color := Color.WHITE
var _ground
var _pilot
var _age := -1.0
var _heights := PackedFloat64Array()
var _ends := PackedFloat32Array()
var _puffs: MultiMesh
var _chips: MultiMesh
var _stones: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


# Lays it out before it is needed: `middle` is where the mountain goes in, `way_out` what has to stay in sight.
func lay(middle: Vector3, way_out: Vector3, ground, color: Color, chip: Mesh) -> void:
	name = "LandingWave"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_middle = middle
	_gate = Vector2(way_out.x, way_out.z)
	_out = atan2(way_out.z - middle.z, way_out.x - middle.x)
	_ground = ground
	_color = color
	_rng.seed = 5
	_survey()
	var card := QuadMesh.new()
	var look := ShaderMaterial.new()
	look.shader = Dust
	look.set_shader_parameter("many", true)
	look.set_shader_parameter("clear_ball", true)
	card.material = look
	_puffs = _many(card, RAYS * ROWS + FOOT_CLOUDS, true)
	_chips = _many(chip, STONES, false)
	visible = false
	set_process(false)


func roll(pilot) -> void:
	_pilot = pilot
	_age = 0.0
	global_transform = Transform3D.IDENTITY
	visible = true
	_look_from_ball()
	_draw_all()
	set_process(true)


# How far from its middle the blow is.
func radius() -> float:
	return radius_at(_age)


static func radius_at(age: float) -> float:
	return 0.0 if age < 0.0 else FROM_M + (REACH_M - FROM_M) * (1.0 - exp(-age / SLOWS_S))


# How far out the front of dust is.
static func front_at(age: float) -> float:
	if age <= RUNS_S:
		return radius_at(age)
	var left := END_M - radius_at(RUNS_S)
	var speed := (REACH_M - radius_at(RUNS_S)) / SLOWS_S
	return END_M - left * exp(-(age - RUNS_S) * speed / left)


# How many stones are off the ground.
func jumping() -> int:
	return _stones.filter(func(s: Dictionary) -> bool: return s.age >= 0.0 and s.age < s.air).size()


# How many clouds there are. The first ones are the front, the last ones stand at the foot.
func count() -> int:
	return RAYS * ROWS + FOOT_CLOUDS


# One cloud: where its middle is, how wide and high it is, how thick, and how high the ground lies there.
func puff(i: int) -> Dictionary:
	var one := _rolling(i) if i < RAYS * ROWS else _standing(i - RAYS * ROWS)
	one.thick *= _lets_see(Vector2(one.at.x, one.at.z), one.size.x)
	return one


func _rolling(i: int) -> Dictionary:
	var ray := i % RAYS
	var row := i / RAYS
	var odd := _odd(i)
	var angle := TAU * (ray + 0.5 * row + 0.2 * (odd - 0.5)) / RAYS
	var front := front_at(_age)
	var wide := maxf(NARROWEST_M, TAU * front / RAYS * OVERLAP) * lerpf(0.9, 1.15, odd)
	var away := maxf(0.0, front - wide * (0.4 * row + 0.12 * odd))
	var line := ray * LINES / RAYS
	var ground := _height_on(line, away)
	var thick := THICK * smoothstep(RISES_S.x, RISES_S.y, _age) * (1.0 - smoothstep(FADES_S.x, FADES_S.y, _age))
	thick *= 1.0 - smoothstep(_ends[line] - FADES_M, _ends[line], away)
	thick *= lerpf(HAZE, 1.0, smoothstep(CLEAR_RAD, CLEAR_RAD * 1.8, absf(angle_difference(angle, _out))))
	var high := lerpf(HIGH_M.x, HIGH_M.y, smoothstep(FROM_M, LOW_FROM_M, away)) * lerpf(0.8, 1.0, odd)
	high = lerpf(high, wide * ROUND, smoothstep(ROUND_FROM_M.x, ROUND_FROM_M.y, away))
	var at := Vector3(_middle.x + cos(angle) * away, ground + high * 0.3, _middle.z + sin(angle) * away)
	return {"at": at, "size": Vector2(wide, high), "thick": thick, "ground": ground}


# Out and up at once, then it swells, sinks a little and thins out.
func _standing(i: int) -> Dictionary:
	var odd := _odd(i + 500)
	var up := _odd(i + 900)
	var angle := TAU * (i + 0.6 * odd) / FOOT_CLOUDS * 5.0
	var burst := 1.0 - exp(-_age / 0.45)
	# The higher it goes the less far it goes out, like a crown.
	var away := lerpf(FOOT_OUT_M.x, FOOT_OUT_M.y, odd * (1.0 - 0.35 * up)) * burst + 0.5 * _age
	var high := lerpf(FOOT_UP_M.x, FOOT_UP_M.y, up * up) * (1.0 - exp(-_age / 0.7)) * (1.0 - 0.035 * _age)
	var wide := lerpf(FOOT_WIDE_M.x, FOOT_WIDE_M.y, burst * smoothstep(-1.0, 5.0, _age)) * lerpf(0.8, 1.1, odd)
	var thick := THICK * smoothstep(FOOT_RISES_S.x, FOOT_RISES_S.y, _age) * (1.0 - smoothstep(FOOT_STANDS_S.x, FOOT_STANDS_S.y, _age))
	var line := posmod(roundi(angle / TAU * LINES), LINES)
	var ground := _height_on(line, away)
	return {"at": Vector3(_middle.x + cos(angle) * away, ground + wide * 0.25 + high, _middle.z + sin(angle) * away),
			"size": Vector2(wide, wide * 0.8), "thick": thick, "ground": ground}


# Between the ball and the way out there is only a haze, wherever the ball is.
func _lets_see(at: Vector2, wide: float) -> float:
	var near := Geometry2D.get_closest_point_to_segment(at, _sight_from, _gate)
	var off := at.distance_to(near) - wide * 0.5
	return lerpf(HAZE, 1.0, smoothstep(SIGHT_M, SIGHT_M + SIGHT_SOFT_M, off))


static func _odd(i: int) -> float:
	return fposmod(sin(i * 12.9898) * 43758.5453, 1.0)


func _look_from_ball() -> void:
	var ball: Vector3 = _pilot.shown_position()
	var from := Vector2(ball.x, ball.z)
	# The lens is behind the ball.
	_sight_from = from + (from - _gate).normalized() * BEHIND_BALL_M


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFE_S:
		queue_free()
		return
	var ball: Vector3 = _pilot.shown_position()
	if _stones.is_empty() and radius() >= Vector2(ball.x - _middle.x, ball.z - _middle.z).length() - STONES_FROM.y:
		_seat_stones(ball + _pilot.state.velocity.slide(Vector3.UP) * 0.4)
	for stone in _stones:
		if stone.age >= 0.0:
			stone.age += delta
		elif radius() >= stone.off:
			stone.age = 0.0
	_look_from_ball()
	_draw_all()


func _draw_all() -> void:
	for i in _puffs.instance_count:
		var one := puff(i)
		_puffs.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(one.size.x, one.size.y, 1.0)), one.at))
		var odd := _odd(i)
		_puffs.set_instance_color(i, _color.lightened(0.18).lerp(GRASS, 0.4 * odd))
		_puffs.set_instance_custom_data(i, Color(_age * 0.12, odd, one.thick, 0.0))
	for i in _chips.instance_count:
		var pose := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), _middle)
		if i < _stones.size() and _stones[i].age >= 0.0:
			var stone := _stones[i]
			var air := minf(stone.age, stone.air)
			var size: float = stone.size * (1.0 - smoothstep(stone.air, stone.air + LIES_S, stone.age))
			pose.basis = Basis(stone.axis, stone.spin * air).scaled(Vector3.ONE * maxf(size, 0.001))
			pose.origin = stone.at + stone.way * air + Vector3.UP * (stone.up * air - 0.5 * FALL_MPS2 * air * air)
		_chips.set_instance_transform(i, pose)


func _seat_stones(round_at: Vector3) -> void:
	var seats := PackedVector2Array()
	for i in STONES:
		var off := Vector2.from_angle(_rng.randf() * TAU) * lerpf(STONES_FROM.x, STONES_FROM.y, sqrt(_rng.randf()))
		seats.append(Vector2(round_at.x, round_at.z) + off)
	var heights: PackedFloat64Array = _ground.heights(seats)
	for i in heights.size():
		var seat := seats[i] - Vector2(_middle.x, _middle.z)
		# None where the ring does not come.
		if seat.length() > _ends[posmod(roundi(seat.angle() / TAU * LINES), LINES)]:
			continue
		var up := _rng.randf_range(JUMP_MPS.x, JUMP_MPS.y)
		var way := seat.normalized() * _rng.randf_range(0.5, 3.0)
		_stones.append({
			"at": Vector3(seats[i].x, heights[i], seats[i].y), "off": seat.length(), "age": -1.0, "up": up,
			"air": 2.0 * up / FALL_MPS2, "way": Vector3(way.x, 0.0, way.y), "size": _rng.randf_range(STONE_SIZE.x, STONE_SIZE.y),
			"axis": Vector3(_rng.randf() - 0.5, _rng.randf() - 0.5, 1.0).normalized(), "spin": _rng.randf_range(-9.0, 9.0),
		})


# The ground along every ray, and how far the ring runs there.
func _survey() -> void:
	var steps := ceili(REACH_M / STEP_M) + 1
	var points := PackedVector2Array()
	for line in LINES:
		var way := Vector2.from_angle(TAU * line / LINES)
		for k in steps:
			points.append(Vector2(_middle.x, _middle.z) + way * STEP_M * k)
	_heights = _ground.heights(points)
	if _heights.size() != points.size():
		_heights.resize(points.size())
		_heights.fill(_middle.y)
	for line in LINES:
		var end := REACH_M + FADES_M
		for k in range(1, steps):
			var rise := _heights[line * steps + k] - _heights[line * steps + k - 1]
			if not absf(rise) < STEEPEST * STEP_M:
				end = STEP_M * (k - 1)
				break
		_ends.append(end)


func _height_on(line: int, away: float) -> float:
	var steps := _heights.size() / LINES
	var at := clampf(minf(away, _ends[line]) / STEP_M, 0.0, steps - 1.001)
	var k := int(at)
	return lerpf(_heights[line * steps + k], _heights[line * steps + k + 1], at - k)


func _many(mesh: Mesh, count: int, tinted: bool) -> MultiMesh:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = tinted
	many.use_custom_data = tinted
	many.mesh = mesh
	many.instance_count = count
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(_middle - Vector3.ONE * (REACH_M + 40.0), Vector3.ONE * (REACH_M + 40.0) * 2.0)
	add_child(view)
	return many

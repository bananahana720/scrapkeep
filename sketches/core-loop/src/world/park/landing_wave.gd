extends Node3D

# What a landed mountain does to the ground round it, so that a pilot who looks elsewhere knows of it too: a low ring of
# dust rolls outward past the ball, and small stones jump where it passes. It is a picture only: it has no body, it takes
# no health, and it lies thin over the way out.

const RAYS := 96
const ROWS := 2
# Along so many lines the ground is measured.
const LINES := 48
# So far that it still passes a ball that rolls away from it.
const REACH_M := 320.0
const FROM_M := 9.0
# It starts fast and rolls out.
const SLOWS_S := 2.2
const LIFE_S := 5.0
const WIDE_M := Vector2(7.0, 17.0)
# Low, so that a pilot looks over it.
const FLAT := 0.42
const THICK := 0.5
const STEP_M := 12.0
# It does not run down over an edge: steeper than this it ends.
const STEEPEST := 1.3
const FADES_M := 14.0
# Round the way out, half as wide as this, there is only a haze.
const CLEAR_RAD := 0.35
const HAZE := 0.2
const STONES := 44
const STONES_FROM := Vector2(6.0, 40.0)
const STONE_SIZE := Vector2(0.35, 0.9)
const JUMP_MPS := Vector2(4.0, 9.0)
const FALL_MPS2 := 20.0
const LIES_S := 0.5

var _middle := Vector3.ZERO
var _out := 0.0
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
func lay(middle: Vector3, way_out: Vector3, ground, color: Color, dust: Material, chip: Mesh) -> void:
	name = "LandingWave"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_middle = middle
	_out = atan2(way_out.z - middle.z, way_out.x - middle.x)
	_ground = ground
	_color = color
	_rng.seed = 5
	_survey()
	var card := QuadMesh.new()
	card.material = dust
	_puffs = _many(card, RAYS * ROWS, true)
	_chips = _many(chip, STONES, false)
	visible = false
	set_process(false)


func roll(pilot) -> void:
	_pilot = pilot
	_age = 0.0
	global_transform = Transform3D.IDENTITY
	visible = true
	_draw_all()
	set_process(true)


# How far from its middle the ring is.
func radius() -> float:
	return radius_at(_age)


static func radius_at(age: float) -> float:
	return 0.0 if age < 0.0 else FROM_M + (REACH_M - FROM_M) * (1.0 - exp(-age / SLOWS_S))


# How many stones are off the ground.
func jumping() -> int:
	return _stones.filter(func(s: Dictionary) -> bool: return s.age >= 0.0 and s.age < s.air).size()


# One puff of the ring: where its middle is, how wide and high it is, how thick, and how high the ground lies there.
func puff(i: int) -> Dictionary:
	var ray := i % RAYS
	var row := i / RAYS
	var odd := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
	var angle := TAU * (ray + 0.5 * row + 0.3 * (odd - 0.5)) / RAYS
	var away := radius() * (1.0 - 0.09 * row - 0.05 * odd)
	var share := clampf(_age / LIFE_S, 0.0, 1.0)
	var wide := lerpf(WIDE_M.x, WIDE_M.y, sqrt(share)) * lerpf(0.75, 1.15, odd)
	var line := ray * LINES / RAYS
	var ground := _height_on(line, away)
	var thick := THICK * smoothstep(0.0, 0.04, share) * (1.0 - smoothstep(0.35, 1.0, share))
	thick *= 1.0 - smoothstep(_ends[line] - FADES_M, _ends[line], away)
	thick *= lerpf(HAZE, 1.0, smoothstep(CLEAR_RAD, CLEAR_RAD * 1.8, absf(angle_difference(angle, _out))))
	var size := Vector2(wide, wide * FLAT)
	var at := Vector3(_middle.x + cos(angle) * away, ground + size.y * 0.35, _middle.z + sin(angle) * away)
	return {"at": at, "size": size, "thick": thick, "ground": ground}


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
	_draw_all()


func _draw_all() -> void:
	for i in _puffs.instance_count:
		var one := puff(i)
		_puffs.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(one.size.x, one.size.y, 1.0)), one.at))
		_puffs.set_instance_color(i, Color(_color, one.thick))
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
	many.mesh = mesh
	many.instance_count = count
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(_middle - Vector3.ONE * (REACH_M + 40.0), Vector3.ONE * (REACH_M + 40.0) * 2.0)
	add_child(view)
	return many

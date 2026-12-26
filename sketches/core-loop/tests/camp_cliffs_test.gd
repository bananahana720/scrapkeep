extends SceneTree

# Rule: Camp's canyon walls are one piece with the ground, for the eye and for the ball.
#   - nobody sees through the top edge: what looks level at it from Camp's side meets rock or sand, never the sky behind it;
#   - a ball let down on the top edge or rolled against it lies on what is drawn, and so it does nearly everywhere on the walls.
#     (The solid has a point every metre, so at the lip of a block and in a crack the two may be further apart.)
#   - where the finer solid ends and the wider one begins, the ball meets no step and no gap.
const T := preload("res://tests/support/t.gd")
const Drawn := preload("res://tests/support/camp_drawn.gd")
const Bake := preload("res://tools/camp_cliff_bake.gd")
const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CampGround := preload("res://src/world/camp_ground.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const Surface := preload("res://src/presentation/world_surface.gd")

const APART_M := 0.4
# Of a hundred balls, so many may lie further off: on the edge, and on the walls.
const EDGE_MISSES := 1.0
const WALL_MISSES := 5.0
# As far out as a ball gets that comes over the rim, and north of here is the way out.
const OUT_M := 240.0
const NORTH_M := -110.0
const BALLS := 2400
# How far apart the ground may stand on the two sides of a line where two solids meet.
const STEP_M := 0.1
const BESIDE_M := 0.01
# How far below the edge one looks at it, and from how far.
const LOOKS_AT := [0.4, 0.8, 1.2, 1.8, 2.5]
const LOOKS_FROM_M := 14.0

var _t := T.new("camp_cliffs_test")
var _land: Node3D
var _drawn: Drawn
var _ground: CliffShape.Ground


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_land = CampGround.new()
	root.add_child(_land)
	for piece: Callable in _land.pieces(Vector3.ZERO, WorldLook.CAMP.last_sun, Surface.new()):
		piece.call()
	await physics_frame
	await physics_frame
	_drawn = Drawn.new(_land)
	_ground = Bake.read_ground()
	var edge := PackedInt32Array()
	var wall := PackedInt32Array()
	for k in _ground.hem.size():
		var x := k % CliffShape.SIDE * CliffShape.STEP - CliffShape.HALF
		var z := k / CliffShape.SIDE * CliffShape.STEP - CliffShape.HALF
		if maxf(absf(x), absf(z)) > OUT_M or z < NORTH_M or _ground.hem[k] == 0 or _ground.heights[k] < _ground.foot[k] + 3.0:
			continue
		if _ground.hem[k] == CliffShape.ON_WALL:
			wall.append(k)
		elif _ground.hem[k] == CliffShape.ON_WALL - 1 and Bake.is_top(_ground, k):
			edge.append(k)
	_t.check("the walls and their top edge are found: %d and %d places" % [wall.size(), edge.size()], edge.size() > 500 and wall.size() > 3000)
	_look_at(edge)
	_lie_on("the top edge", edge, EDGE_MISSES)
	_lie_on("the walls", wall, WALL_MISSES)
	_meet()
	_land.queue_free()
	await process_frame
	quit(_t.verdict())


func _look_at(edge: PackedInt32Array) -> void:
	var through := []
	var looks := 0
	var space := root.world_3d.direct_space_state
	for k in edge:
		var at := _place(k)
		var out := Vector3(_ground.gx[k], 0.0, _ground.gz[k])
		if out.length() < 0.3:
			continue
		out = out.normalized()
		for below: float in LOOKS_AT:
			var eye := at - out * LOOKS_FROM_M + Vector3.DOWN * below
			# Over a dip in the edge there is sky to see.
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + out * LOOKS_FROM_M * 2.0)).is_empty():
				continue
			looks += 1
			if _drawn.first(eye, out) > LOOKS_FROM_M * 2.0:
				through.append([(eye + out * LOOKS_FROM_M).snapped(Vector3.ONE * 0.1), below])
	_t.check("nobody sees through the top edge: %d of %d looks go through, such as at %s" % [through.size(), looks, through.slice(0, 4)], looks > 1000 and through.is_empty())


func _lie_on(what: String, places: PackedInt32Array, misses: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var space := root.world_3d.direct_space_state
	var ask := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = Drawn.RADIUS
	ask.shape = ball
	ask.margin = 0.02
	var apart := []
	for turn in BALLS:
		var k := places[rng.randi_range(0, places.size() - 1)]
		var at := _place(k) + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0))
		var out := Vector3(_ground.gx[k], 0.0, _ground.gz[k])
		if turn % 2 == 0 or out.length() < 0.3:
			ask.transform.origin = at + Vector3.UP * 25.0
			ask.motion = Vector3.DOWN * 40.0
		else:
			ask.transform.origin = at - out.normalized() * 12.0 + Vector3.UP * 0.5
			ask.motion = out.normalized() * 20.0
			if not space.intersect_shape(ask, 1).is_empty():
				continue
		var part := space.cast_motion(ask)
		if part[1] >= 1.0:
			continue
		ask.transform.origin += ask.motion * part[1]
		var rest := space.get_rest_info(ask)
		if rest.is_empty():
			continue
		var normal: Vector3 = (ask.transform.origin - rest.point).normalized()
		apart.append([_drawn.nearest(rest.point + normal * Drawn.RADIUS, normal), rest.point])
	apart.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var far := apart.filter(func(row: Array) -> bool: return row[0] > APART_M).size()
	_t.check("on %s a ball lies on what is drawn: %d of %d are more than %.1f m off it, at most %.2f m at %s" % [what, far, apart.size(), APART_M, apart[0][0], (apart[0][1] as Vector3).round()],
		apart.size() > BALLS / 3 and far * 100.0 <= apart.size() * misses)


func _meet() -> void:
	var space := root.world_3d.direct_space_state
	var steps := []
	var gaps := []
	var off := 0.0
	var ask := func(at: Vector2) -> float:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, 300.0, at.y), Vector3(at.x, -100.0, at.y)))
		if hit.is_empty():
			gaps.append(at)
			return NAN
		return hit.position.y
	for turn in 4:
		for line: float in [CampGround.SOLID_M, CampGround.SOLID_M + CampGround.RIM_STEP]:
			for k in int(line * 4.0):
				var along := k * 0.5 - line + 0.27
				var here: float = ask.call(Vector2(line - BESIDE_M, along).rotated(turn * PI * 0.5))
				var beyond: float = ask.call(Vector2(line + BESIDE_M, along).rotated(turn * PI * 0.5))
				if absf(beyond - here) > STEP_M:
					steps.append([snappedf(absf(beyond - here), 0.01), Vector2(line, along).rotated(turn * PI * 0.5).snapped(Vector2.ONE * 0.1)])
				var middle := Vector2(line - 1.0, along).rotated(turn * PI * 0.5)
				off = maxf(off, absf(ask.call(middle) - _land.height(middle.x, middle.y)))
	steps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	_t.check("the two solids meet without a step: %d places, such as %s" % [steps.size(), steps.slice(0, 3)], steps.is_empty())
	_t.check("and without a gap: %d places, such as %s" % [gaps.size(), gaps.slice(0, 3)], gaps.is_empty())
	_t.check("the height that is asked for is the solid's there, at most %.2f m off" % off, off <= Drawn.RADIUS * 0.5)


func _place(k: int) -> Vector3:
	return Vector3(k % CliffShape.SIDE * CliffShape.STEP - CliffShape.HALF, _ground.heights[k], k / CliffShape.SIDE * CliffShape.STEP - CliffShape.HALF)

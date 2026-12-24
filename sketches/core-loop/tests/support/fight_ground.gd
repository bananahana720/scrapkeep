extends RefCounted
# The solid ground of a fight as a ball meets it, asked of the physics world that stands right now.
#
# scan() lays a grid over the ground and notes every spot where a ball can lie, on every storey. suspects() reads that
# list for spots a ball may not leave: a low ceiling, two bodies close together, a floor no hop leads out of.
# can_leave() then rolls loose balls of the player's size and grip and says from which places they get away.

const Tuning := preload("res://src/movement/tuning.gd")

const R := Tuning.RADIUS
# World and enemy bodies, as the player's own ball meets them (rigid_ball.gd).
const MASK := 1 | 4
# A trimesh floor is never quite smooth, so the asked ball is a little smaller than the real one.
const SLACK := 0.05
const STEP := 0.75
# What a plain hop climbs between two neighbouring spots.
const HOP := 3.1
# A height a ball rolls over between two neighbouring spots. Beyond it the two lie on either side of an edge, and a ball
# beside an edge is a radius away from it: more than one column.
const ROLLS := 0.4
const LEDGE := 2
const STEEPEST := 0.5
const STOREYS := 6
const PUSH := Tuning.STICK_ACCEL
const PUSH_TOP := 14.0
const GRAVITY := 26.0
const JUMP := 13.0
const WAYS := 8
# No hollow body of a park is higher inside than this.
const HOLLOW_M := 12.0
# A place is left when the ball gets this far from it and lies in the open there: under a long roof it can roll as far
# and still be shut in. Beyond FAR no roof counts any more.
const AWAY := 10.0
const FAR := 40.0
# The open is wider than the gap at the edge of a plate: the sky has to stand over the ball and three of four points this
# far beside it.
const OPEN_M := 3.0
# A ball that falls past the floor travels too. It is away only with something to stand on this close under it.
const STANDS_M := 4.0

var tree: SceneTree
var space: PhysicsDirectSpaceState3D
var centre := Vector3.ZERO
var radius := 0.0
var spots: Array[Vector3] = []
# How many columns of the last scan hold no spot, by what lies on top there.
var bare := {}
# Where the ground has a height of its own: says of a place whether it lies under that ground.
var sunk := Callable()
var _cells := {}
var _query := PhysicsShapeQueryParameters3D.new()
var _ball := SphereShape3D.new()
var _ray := PhysicsRayQueryParameters3D.new()


func _init(tree_ref: SceneTree, centre_ref: Vector3, radius_ref: float) -> void:
	tree = tree_ref
	centre = centre_ref
	radius = radius_ref
	space = tree.root.get_world_3d().direct_space_state
	_query.shape = _ball
	_query.collision_mask = MASK
	_ray.collision_mask = MASK


func ignore(bodies: Array[RID]) -> void:
	_query.exclude = bodies
	_ray.exclude = bodies


func fits(at: Vector3, r := R - SLACK) -> bool:
	_ball.radius = r
	_query.transform = Transform3D(Basis.IDENTITY, at)
	return space.intersect_shape(_query, 1).is_empty()


# Whether a ball there touches nothing and is not shut in a hollow body either, whose walls it need not touch: the
# first face over it is then one seen from behind.
func has_room(at: Vector3, r := R - SLACK) -> bool:
	if not fits(at, r):
		return false
	_ray.from = at
	_ray.to = at + Vector3.UP * HOLLOW_M
	_ray.hit_back_faces = true
	var any := space.intersect_ray(_ray)
	_ray.hit_back_faces = false
	var front := space.intersect_ray(_ray)
	_ray.hit_back_faces = true
	return any.is_empty() or not front.is_empty() and front["position"].y <= any["position"].y + 0.01


func got_away(gone: float, enough: float, now_at: Vector3) -> bool:
	if gone < enough or sunk.is_valid() and sunk.call(now_at) or not under(now_at, STANDS_M).is_finite():
		return false
	return not in_solid(now_at) and (gone >= FAR or in_the_open(now_at))


# Whether a ball there sticks in something solid. A ray from in there meets nothing, so no look upward tells it.
func in_solid(at: Vector3) -> bool:
	return not fits(at, R * 0.5)


func in_the_open(at: Vector3) -> bool:
	if covered(at):
		return false
	var beside := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	return beside.filter(func(way): return not covered(at + way * OPEN_M)).size() >= 3


# Whether nothing solid, not even a thin skin, lies between two places.
func sees(a: Vector3, b: Vector3) -> bool:
	_ray.from = a
	_ray.to = b
	return a.is_equal_approx(b) or space.intersect_ray(_ray).is_empty()


# Whether something solid hangs over a ball there.
func covered(at: Vector3) -> bool:
	return over(at) != null


# The body that hangs over a ball there, or null.
func over(at: Vector3) -> Object:
	return roof(at).get("collider")


# What the ray straight up from a ball there meets, or nothing.
func roof(at: Vector3) -> Dictionary:
	_ray.from = at
	_ray.to = at + Vector3.UP * HOLLOW_M
	return space.intersect_ray(_ray)


func names_at(at: Vector3, r := R + 0.15) -> Array:
	_ball.radius = r
	_query.transform = Transform3D(Basis.IDENTITY, at)
	return space.intersect_shape(_query, 4).map(func(hit): return String(hit["collider"].name))


# The bodies a ball there would stand in, each with the node it hangs on, for many have no name of their own.
func bodies_at(at: Vector3, r := R - SLACK) -> String:
	_ball.radius = r
	_query.transform = Transform3D(Basis.IDENTITY, at)
	var names := {}
	for hit in space.intersect_shape(_query, 8):
		var body: Node = hit["collider"]
		names["%s/%s" % [body.get_parent().name, body.name]] = true
	var out := names.keys()
	out.sort()
	return ", ".join(out)


# Where the ground is under a point, or INF when there is none within `depth`.
func under(at: Vector3, depth := 40.0) -> Vector3:
	_ray.from = at
	_ray.to = at + Vector3.DOWN * depth
	var hit := space.intersect_ray(_ray)
	return hit["position"] if not hit.is_empty() else Vector3.INF


func scan(from_y: float, to_y: float) -> void:
	spots.clear()
	bare.clear()
	_cells.clear()
	var n := ceili(radius / STEP)
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			if Vector2(ix, iz).length() * STEP > radius:
				continue
			_column(Vector2i(ix, iz), from_y, to_y)


func columns() -> int:
	var empty := 0
	for top in bare:
		empty += bare[top]
	return empty + _cells.size()


func _column(cell: Vector2i, from_y: float, to_y: float) -> void:
	var x := centre.x + cell.x * STEP
	var z := centre.z + cell.y * STEP
	var y := from_y
	var here := []
	var top := "nothing"
	for storey in STOREYS:
		_ray.from = Vector3(x, y, z)
		_ray.to = Vector3(x, to_y, z)
		var hit := space.intersect_ray(_ray)
		if hit.is_empty():
			break
		if storey == 0:
			top = String(hit["collider"].name)
		var floor_at: Vector3 = hit["position"]
		var up: float = (hit["normal"] as Vector3).y
		y = floor_at.y - 0.05
		if up < STEEPEST:
			continue
		for lift in [0.0, 0.12, 0.25]:
			var at := Vector3(x, floor_at.y + R / up + lift, z)
			if fits(at):
				if here.is_empty() or absf(spots[here[-1]].y - at.y) > 0.3:
					here.append(spots.size())
					spots.append(at)
				break
	if here.is_empty():
		bare[top] = bare.get(top, 0) + 1
	else:
		_cells[cell] = here


# {"at", "why", "in", "rim"} for each spot worth a real roll, neighbours of one kind within `apart` metres taken together.
# "shut" is ground no roll or hop leads into or out of. Of a "hole" the rim is the nearest open spot above it.
func suspects(start: Vector3, apart := 3.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var home := nearest(start)
	var reached := _walk(home, false)
	var leads_back := _walk(home, true)
	for i in spots.size():
		var why := ""
		if not leads_back.has(i):
			why = "hole" if reached.has(i) else "shut"
		if why.is_empty() and reached.has(i):
			if not fits(spots[i] + Vector3.UP * 0.35):
				why = "low"
			elif _pinched(spots[i] + Vector3.UP * 0.2):
				why = "narrow"
		if why.is_empty():
			continue
		var known := false
		for row in out:
			if row["why"] == why and row["at"].distance_to(spots[i]) < apart:
				row["in"] += 1
				known = true
				break
		if not known:
			out.append({"at": spots[i], "why": why, "in": 1, "rim": Vector3.INF})
	for row in out:
		if row["why"] == "hole":
			row["rim"] = _rim(row["at"], leads_back)
	return out


func _rim(at: Vector3, open: Dictionary) -> Vector3:
	var best := Vector3.INF
	var least := INF
	for i: int in open:
		var off := spots[i] - at
		var away := Vector2(off.x, off.z).length()
		if off.y > 0.5 and away < least:
			least = away
			best = spots[i]
	return best


func _pinched(at: Vector3) -> bool:
	for k in 4:
		var aside := Vector3.RIGHT.rotated(Vector3.UP, k * PI / 4.0) * 0.3
		if not fits(at + aside, R) and not fits(at - aside, R):
			return true
	return false


func nearest(at: Vector3) -> int:
	var best := -1
	var far := INF
	for i in spots.size():
		var d := spots[i].distance_squared_to(at)
		if d < far:
			far = d
			best = i
	return best


# Every spot a ball gets to from `from`, or with `back` every spot from which it gets there.
func _walk(from: int, back: bool) -> Dictionary:
	var seen := {}
	if from < 0:
		return seen
	var cell_of := {}
	for cell in _cells:
		for i in _cells[cell]:
			cell_of[i] = cell
	seen[from] = true
	var open := [from]
	while not open.is_empty():
		var a: int = open.pop_back()
		for dx in range(-LEDGE, LEDGE + 1):
			for dz in range(-LEDGE, LEDGE + 1):
				if dx == 0 and dz == 0:
					continue
				var beside := maxi(absi(dx), absi(dz)) == 1
				for b in _cells.get(cell_of[a] + Vector2i(dx, dz), []):
					if seen.has(b) or not (beside or absf(spots[a].y - spots[b].y) > ROLLS):
						continue
					if not (_passes(b, a) if back else _passes(a, b)):
						continue
					seen[b] = true
					open.append(b)
	return seen


func _passes(a: int, b: int) -> bool:
	var pa := spots[a]
	var pb := spots[b]
	if pb.y - pa.y > HOP:
		return false
	var y := maxf(pa.y, pb.y) + 0.05
	if absf(pa.y - pb.y) < ROLLS:
		return true
	return fits(Vector3(pa.x, y, pa.z), R - 0.1) and fits(Vector3(pb.x, y, pb.z), R - 0.1)


# Loose balls at every place, one for each of eight ways. Each falls onto its ground, is then pushed as hard as the stick
# pushes, and hops once a second. Gives for each place {"ways": how many got away, "best": the farthest, "rest": where one ended}.
# `goal` answers for a ball's position whether that ball is free, where the row knows better than the rule here.
func can_leave(places: Array, seconds := 3.0, goal := Callable()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for from in range(0, places.size(), 80):
		out.append_array(await _leave(places.slice(from, from + 80), seconds, goal))
	return out


func _leave(places: Array, seconds: float, goal: Callable) -> Array[Dictionary]:
	var balls: Array[RigidBody3D] = []
	for at: Vector3 in places:
		for k in WAYS:
			balls.append(loose_ball(at))
	var rate := Engine.physics_ticks_per_second
	for tick in rate:
		await tree.physics_frame
	var from := balls.map(func(ball): return ball.global_position)
	var best := PackedFloat32Array()
	best.resize(balls.size())
	var left := PackedByteArray()
	left.resize(balls.size())
	var trails := balls.map(func(_ball): return [])
	for tick in int(seconds * rate):
		for i in balls.size():
			var way := Vector3.RIGHT.rotated(Vector3.UP, (i % WAYS) * TAU / WAYS)
			var ball := balls[i]
			if ball.linear_velocity.dot(way) < PUSH_TOP:
				ball.apply_central_force(way * PUSH * ball.mass)
			if tick % rate == rate - 1:
				ball.apply_central_impulse(Vector3.UP * JUMP * ball.mass)
			var off: Vector3 = ball.global_position - from[i]
			var gone := Vector2(off.x, off.z).length()
			best[i] = maxf(best[i], gone)
			if left[i] == 0 and (goal.call(ball.global_position) if goal.is_valid() else got_away(gone, AWAY, ball.global_position)):
				left[i] = 1
			if tick % maxi(1, rate / 3) == 0 and not (sunk.is_valid() and sunk.call(ball.global_position)):
				trails[i].append(ball.global_position)
		await tree.physics_frame
	var out: Array[Dictionary] = []
	for p in places.size():
		var row := {"ways": 0, "best": 0.0, "rest": from[p * WAYS], "trail": []}
		for k in WAYS:
			var far := best[p * WAYS + k]
			row["ways"] += left[p * WAYS + k]
			row["trail"].append_array(trails[p * WAYS + k])
			row["best"] = maxf(row["best"], far)
		out.append(row)
	for ball in balls:
		ball.free()
	return out


func loose_ball(at: Vector3, velocity := Vector3.ZERO) -> RigidBody3D:
	var ball := RigidBody3D.new()
	ball.mass = 6.0
	ball.collision_layer = 0
	ball.collision_mask = MASK
	ball.continuous_cd = true
	ball.can_sleep = false
	ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	ball.angular_damp = 0.25
	ball.gravity_scale = GRAVITY / float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	var stuff := PhysicsMaterial.new()
	stuff.friction = 0.9
	stuff.bounce = 0.25
	ball.physics_material_override = stuff
	var shape := CollisionShape3D.new()
	shape.shape = SphereShape3D.new()
	shape.shape.radius = R
	ball.add_child(shape)
	tree.root.add_child(ball)
	ball.global_position = at
	ball.linear_velocity = velocity
	return ball

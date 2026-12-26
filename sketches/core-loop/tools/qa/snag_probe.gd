extends RefCounted


const Tuning := preload("res://src/movement/tuning.gd")

const WORLD_MASK := 1
const LARGE_M := 6.0
const RIDE_H := 1.5
const LANES := 3
const RUN_M := 10.0
const RIDE_RUNOUT_M := 5.0
const GRAZE_DEG := 15.0
const COVER_PAD := 0.6
const CELL := 16.0
const MAX_LANE_S := 14.0
# The project's rule: a fixed solid lies flush, which is an edge of at most this height, or leaves the ball this much of
# its speed. A ball that meets an edge leans on it the more upright the lower the edge is.
const FLUSH_M := 0.10
const KEEPS := 0.95
# Flush by height is not enough for a fast ball: an edge of 0.07 m throws one of 26 m/s up at 8 m/s. So a low edge also has
# a run-out, and a fast ball leaves it no faster upwards than this. A drawn ramp may throw it.
const FAST_MPS := 26.0
const THROW_MPS := 3.0
const THROW_TICKS := 4
# A slope at least this long under the ball is a ramp, a shorter one is an edge with its corner cut off.
const RAMP_M := 1.0
# Fast lanes over a piece with walls (a channel's rim may lie low at one place and high at the next) stand this far apart.
const CROSS_M := 8.0
const CROSS_MAX := 12
# How a lane is looked along for a low edge, and from what height on there is one.
const LOOK_M := 0.5
const LOOK_DOWN_M := 6.0
const LOW_FROM_M := 0.01

var loss := 1.0 - KEEPS
var window_s := 0.2
var max_angle_deg := 45.0
var min_before := 0.5
var contacts_seen := 0
var actors_seen := 0
var solids_met := 0

var _tree: SceneTree
var _game
var _source
var _meshes := {}
var multimesh_trusted := true


func _init(tree: SceneTree, game, source) -> void:
	_tree = tree
	_game = game
	_source = source


func pieces(root: Node, per_shape := false) -> Array:
	var player_rid: RID = _game.player.body().get_rid()
	var out := []
	var nodes := root.find_children("*", "CollisionObject3D", true, false)
	for n in nodes:
		var co: CollisionObject3D = n
		if co is Area3D or co.get_rid() == player_rid or (co.collision_layer & WORLD_MASK) == 0:
			continue
		if co.get_parent() != null and String(co.get_parent().name) == "Tiles":
			continue
		var yaw := co.global_transform.basis.get_euler().y if co.global_transform.basis.y.normalized().y > 0.99 else 0.0
		var unyaw := Basis(Vector3.UP, -yaw)
		var box := AABB()
		var any := false
		for owner_id in co.get_shape_owners():
			if co.is_shape_owner_disabled(owner_id):
				continue
			var xf: Transform3D = co.global_transform * co.shape_owner_get_transform(owner_id)
			for i in co.shape_owner_get_shape_count(owner_id):
				var shape: Shape3D = co.shape_owner_get_shape(owner_id, i)
				var m := shape.get_debug_mesh()
				if m == null:
					continue
				var b: AABB = Transform3D(unyaw, Vector3.ZERO) * xf * m.get_aabb()
				if per_shape:
					if not (shape is ConcavePolygonShape3D or shape is HeightMapShape3D) and maxf(b.size.x, b.size.z) >= LARGE_M and b.size.y >= 0.05:
						out.append({"path": "%s#%d" % [co.get_path(), owner_id], "aabb": b, "yaw": yaw, "id": co.get_instance_id()})
					continue
				box = b if not any else box.merge(b)
				any = true
		if per_shape or not any or maxf(box.size.x, box.size.z) < LARGE_M or box.size.y < 0.05:
			continue
		out.append({"path": String(co.get_path()), "aabb": box, "yaw": yaw, "id": co.get_instance_id()})
	out.sort_custom(func(a, b): return _key(a) < _key(b))
	return out


# mesh covers it. Under a headless display MultiMesh instance transforms read as the identity, so
func index_drawn(roots: Array) -> void:
	_meshes.clear()
	multimesh_trusted = DisplayServer.get_name() != "headless"
	for holder in roots:
		for g in holder.find_children("*", "GeometryInstance3D", true, false):
			if not g.is_visible_in_tree() or g.visibility_range_begin > 0.0:
				continue
			if g is MultiMeshInstance3D:
				if not multimesh_trusted:
					continue
				var mm: MultiMesh = g.multimesh
				if mm == null or mm.mesh == null:
					continue
				var local := mm.mesh.get_aabb()
				for i in mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count:
					_add_box(g.global_transform * mm.get_instance_transform(i) * local)
			else:
				_add_box(g.global_transform * g.get_aabb())


func _add_box(box: AABB) -> void:
	if box.size.length() > 4000.0:
		return
	for x in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for z in range(floori(box.position.z / CELL), floori(box.end.z / CELL) + 1):
			var key := Vector2i(x, z)
			if not _meshes.has(key):
				_meshes[key] = []
			_meshes[key].append(box)


func shown(p: Vector3) -> bool:
	var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	for box: AABB in _meshes.get(key, []):
		if box.grow(COVER_PAD).has_point(p):
			return true
	return false


static func _key(piece: Dictionary) -> String:
	var c := center(piece)
	return "%09.2f %09.2f %09.2f %09.2f %s" % [c.x + 5000.0, c.z + 5000.0, c.y + 5000.0, piece.aabb.size.x, piece.path]


static func center(piece: Dictionary) -> Vector3:
	return Basis(Vector3.UP, piece.yaw) * piece.aabb.get_center()


func lanes(piece: Dictionary) -> Array:
	var box: AABB = piece.aabb
	var wc := center(piece)
	var c := Vector2(wc.x, wc.z)
	var half := Vector2(box.size.x, box.size.z) * 0.5
	var out := []
	var yaw: float = piece.yaw
	var axes := [Vector2(cos(yaw), -sin(yaw)), Vector2(sin(yaw), cos(yaw))]
	if box.size.y <= RIDE_H:
		if _clearance(piece) >= 2.0 * Tuning.RADIUS:
			return out
		for a in axes:
			var perp := Vector2(-a.y, a.x)
			var along_x: bool = a == axes[0]
			var half_along: float = half.x if along_x else half.y
			var half_perp: float = half.y if along_x else half.x
			for sgn in [1.0, -1.0]:
				for k in LANES:
					var lateral := (float(k) - float(LANES - 1) * 0.5) * half_perp * 0.6
					var dir: Vector2 = a * sgn
					out.append({"kind": "ride", "from": c + perp * lateral - dir * (half_along + RUN_M),
						"dir": dir, "length_m": half_along * 2.0 + RUN_M + RIDE_RUNOUT_M})
	else:
		var s := sin(deg_to_rad(GRAZE_DEG))
		var co := cos(deg_to_rad(GRAZE_DEG))
		for a in axes:
			var perp := Vector2(-a.y, a.x)
			var along_x: bool = a == axes[0]
			var half_along: float = half.x if along_x else half.y
			var half_perp: float = half.y if along_x else half.x
			for face in [1.0, -1.0]:
				for sgn in [1.0, -1.0]:
					var into: Vector2 = -perp * face
					var dir: Vector2 = (a * sgn * co + into * s).normalized()
					var start: Vector2 = c + perp * face * (half_perp + Tuning.RADIUS + (RUN_M + 2.0) * tan(deg_to_rad(GRAZE_DEG))) \
						- a * sgn * (half_along + RUN_M)
					out.append({"kind": "graze", "from": start, "dir": dir, "length_m": half_along * 2.0 + RUN_M * 2.0})
	return out


# Low enough for a ball to ride over.
static func is_low(piece: Dictionary) -> bool:
	return (piece.aabb as AABB).size.y <= RIDE_H


# The fast lanes on which the ball meets the piece where it stands low over what is under it. How high the whole piece is
# says nothing: a tilted slab or a wall that ends in the ground is low where it begins.
func low_lanes(piece: Dictionary) -> Array:
	return fast_lanes(piece).filter(func(lane: Dictionary) -> bool: return is_low(piece) or _meets_low(piece, lane))


func _meets_low(piece: Dictionary, lane: Dictionary) -> bool:
	var top = _lane_top(piece, lane.from)
	if top == null:
		return false
	var level: float = top.y
	var skip: Array[RID] = [_game.player.body().get_rid()]
	var own := instance_from_id(int(piece.id)) as CollisionObject3D
	var others: Array[RID] = [skip[0], own.get_rid()]
	for i in ceili(float(lane.length_m) / LOOK_M):
		var at: Vector2 = lane.from + lane.dir * (i + 1) * LOOK_M
		var hit := _down(at, level + RIDE_H, skip)
		if hit.is_empty():
			continue
		level = hit.position.y
		if hit.collider != own:
			continue
		var below := _down(at, level + RIDE_H, others)
		if not below.is_empty() and level - float(below.position.y) > LOW_FROM_M and level - float(below.position.y) <= RIDE_H:
			return true
	return false


func _down(at: Vector2, from_y: float, skip: Array[RID]) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, from_y, at.y), Vector3(at.x, from_y - LOOK_DOWN_M, at.y), WORLD_MASK)
	q.exclude = skip
	return _game.player.body().get_world_3d().direct_space_state.intersect_ray(q)


# The lanes a fast ball takes over a piece: a low one's ride lanes, and straight across a tall one from every side.
func fast_lanes(piece: Dictionary) -> Array:
	var box: AABB = piece.aabb
	if is_low(piece):
		return lanes(piece)
	var out := []
	var yaw: float = piece.yaw
	var wc := center(piece)
	for along: bool in [true, false]:
		var a := Vector2(cos(yaw), -sin(yaw)) if along else Vector2(sin(yaw), cos(yaw))
		var perp := Vector2(-a.y, a.x)
		var half_a := (box.size.x if along else box.size.z) * 0.5
		var width := box.size.z if along else box.size.x
		var count := clampi(ceili(width / CROSS_M), 1, CROSS_MAX)
		for k in count:
			for sgn: float in [1.0, -1.0]:
				var dir := a * sgn
				out.append({"kind": "cross", "from": Vector2(wc.x, wc.z) + perp * width * ((k + 0.5) / count - 0.5) - dir * (half_a + RUN_M),
					"dir": dir, "length_m": half_a * 2.0 + RUN_M + RIDE_RUNOUT_M})
	return out


func roll(piece: Dictionary, lane: Dictionary) -> Dictionary:
	var started := contacts_seen
	var result := await _roll_from(piece, lane, 0.0)
	if not result.is_empty() or contacts_seen == started:
		return result
	# Jolt can land on either side of a lip between ticks. Sample the same contact
	# at quarter-tick offsets, ending at the original run-out each time.
	var stride: float = _game.player.tuning.f("cruise") / Engine.physics_ticks_per_second
	for phase in [0.5, 0.25, 0.75]:
		var row := await _roll_from(piece, lane, stride * phase)
		if row.has("piece"):
			row["phase"] = phase
			return row
	return {}


# One fast lane over a piece: the edge that throws the ball up, or nothing. A quarter-tick offset as in roll().
func roll_fast(piece: Dictionary, lane: Dictionary) -> Dictionary:
	var stride := FAST_MPS / Engine.physics_ticks_per_second
	for phase: float in [0.0, 0.5, 0.25, 0.75]:
		solids_met = 0
		var row := await _throw_from(piece, lane, stride * phase)
		if not row.is_empty() or solids_met == 0:
			return row
	return {}


func _throw_from(piece: Dictionary, lane: Dictionary, offset: float) -> Dictionary:
	var player = _game.player
	var dir2: Vector2 = lane.dir
	var dir := Vector3(dir2.x, 0.0, dir2.y)
	var from: Vector2 = lane.from - dir2 * offset
	var length_m := float(lane.length_m) + offset
	var top = _lane_top(piece, from)
	if top == null:
		return {"skipped": "no_floor"}
	_source.hold = {}
	player.reset_to(top + Vector3.UP * (Tuning.RADIUS + 0.05), dir * FAST_MPS)
	await _tree.physics_frame
	var rises := []
	var edges := []
	var last: Vector3 = player.ball_position()
	for i in ceili(length_m / FAST_MPS * 1.5 * Engine.physics_ticks_per_second):
		_game.camera.yaw = atan2(-dir.x, -dir.z)
		_source.hold = {"move": Vector2(0.0, 1.0)}
		player.grant_immunity(1.0)
		await _tree.physics_frame
		var ball: Vector3 = player.ball_position()
		if ball.distance_to(last) > 8.0 or (Vector2(ball.x, ball.z) - from).dot(dir2) >= length_m:
			break
		last = ball
		var rise: float = player.state.velocity.y
		edges.append(_edge_contact(ball, dir))
		rises.append(rise)
		if rises.size() > THROW_TICKS:
			rises.pop_front()
			edges.pop_front()
		var up: float = rise - maxf(float(rises[0]), 0.0)
		if up <= THROW_MPS:
			continue
		for edge: Dictionary in edges:
			if edge.is_empty():
				continue
			var row := edge.duplicate()
			row["piece"] = piece.path
			row["class"] = MOVING if bool(row["moving"]) else classify(String(piece.path), String(row["hit"]), bool(row["terrain"]))
			row["lane"] = lane.kind
			row["dir"] = [snappedf(dir.x, 0.01), snappedf(dir.z, 0.01)]
			row["up"] = snappedf(up, 0.1)
			row["edge_m"] = snappedf(edge_m(_normal_of(row)), 0.01)
			row["speed_before"] = FAST_MPS
			row["speed_after"] = snappedf(player.planar_velocity().length(), 0.1)
			return row
	return {}


# A low edge the ball meets on its way, of anything that stands on the ground. Not the ground itself, not an actor,
# not something taller than the ball, and not a ramp.
func _edge_contact(ball: Vector3, dir: Vector3) -> Dictionary:
	var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(_game.player.body().get_rid())
	if state == null:
		return {}
	for i in state.get_contact_count():
		var nrm: Vector3 = state.get_contact_local_normal(i)
		var p: Vector3 = state.get_contact_local_position(i)
		var other = state.get_contact_collider_object(i)
		if not other is Node or (other as Node).has_method("take_damage"):
			continue
		var path := String((other as Node).get_path())
		if "/Tiles/" in path:
			continue
		solids_met += 1
		if nrm.y < 0.05 or -nrm.dot(dir) < 0.03 or _is_ramp(p, nrm, dir):
			continue
		var tall := _taller_than_ball(ball, Vector3(-nrm.x, 0.0, -nrm.z).normalized(), other)
		if tall:
			continue
		return {"at": _v(p), "n": _v(nrm), "hit": path, "terrain": false, "moving": other is AnimatableBody3D, "visible": shown(p), "tall": false}
	return {}


# Whether the ground goes on rising past the spot the ball touched, at least half as steep as the ball was pushed.
func _is_ramp(at: Vector3, normal: Vector3, dir: Vector3) -> bool:
	var steep := atan2(-normal.dot(dir), normal.y)
	for m: float in [RAMP_M * 0.5, RAMP_M]:
		var spot := at + dir * m
		var space: PhysicsDirectSpaceState3D = _game.player.body().get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * Tuning.RADIUS * 2.0, spot + Vector3.DOWN * 4.0, WORLD_MASK)
		q.exclude = [_game.player.body().get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty() or atan2(-(hit.normal as Vector3).dot(dir), (hit.normal as Vector3).y) < steep * 0.5:
			return false
	return true


func _lane_top(piece: Dictionary, from: Vector2):
	var top = _top(Vector3(from.x, 0.0, from.y), (piece.aabb as AABB).end.y + 4.0)
	if top == null and _game.ctx.terrain != null:
		top = _top(Vector3(from.x, 0.0, from.y), _game.ctx.terrain.height(from.x, from.y) + 4.0)
	return top


func _roll_from(piece: Dictionary, lane: Dictionary, offset: float) -> Dictionary:
	var player = _game.player
	var from: Vector2 = lane.from - lane.dir * offset
	var length_m := float(lane.length_m) + offset
	var dir2: Vector2 = lane.dir
	var dir := Vector3(dir2.x, 0.0, dir2.y)
	var top = _lane_top(piece, from)
	if top == null:
		return {"skipped": "no_floor"}
	var cruise: float = player.tuning.f("cruise")
	_source.hold = {}
	player.reset_to(top + Vector3.UP * (Tuning.RADIUS + 0.3), dir * cruise)
	await _tree.physics_frame
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var n := maxi(1, roundi(window_s / dt))
	var speeds := []
	var heights := []
	var contacts := []
	var gravity: float = player.tuning.f("gravity")
	var snags := []
	# The hit being followed, and the ticks left to see how much it costs in the end.
	var open := {}
	var open_left := 0
	var limit := minf(length_m / cruise * 1.6 + 1.0, MAX_LANE_S)
	var t := 0.0
	var stalled := 0.0
	var last: Vector3 = player.ball_position()
	var cos_max := cos(deg_to_rad(max_angle_deg))
	while t < limit:
		_game.camera.yaw = atan2(-dir.x, -dir.z)
		_source.hold = {"move": Vector2(0.0, 1.0)}
		player.grant_immunity(1.0)
		await _tree.physics_frame
		t += dt
		var ball: Vector3 = player.ball_position()
		if ball.distance_to(last) > 8.0:
			# The game took the ball back, off the map or into deep water: the rest of the lane was never rolled.
			if snags.is_empty() and open.is_empty():
				return {"skipped": "taken_back"}
			break
		last = ball
		var hit := _facing_contact(ball, dir, cos_max)
		var speed: float = player.planar_velocity().length()
		speeds.append(speed)
		heights.append(ball.y)
		contacts.append(hit)
		if speeds.size() > n + 1:
			speeds.pop_front()
			heights.pop_front()
			contacts.pop_front()
		if speeds.size() <= n or t < 0.3:
			continue
		var before: float = speeds[0]
		var seen := {}
		for c in contacts:
			if not c.is_empty():
				seen = c
				break
		var kept := kept_speed(speed, player.state.velocity.y, ball.y - float(heights[0]), gravity, _touches())
		if open.is_empty():
			if before >= min_before * cruise and kept <= before * (1.0 - loss) and not seen.is_empty():
				open = seen.duplicate()
				open["piece"] = piece.path
				open["class"] = MOVING if bool(seen["moving"]) else classify(String(piece.path), String(seen["hit"]), bool(seen["terrain"]))
				open["lane"] = lane.kind
				open["dir"] = [snappedf(dir.x, 0.01), snappedf(dir.z, 0.01)]
				open["speed_before"] = snappedf(before, 0.1)
				open["speed_after"] = snappedf(kept, 0.1)
				open["t"] = snappedf(t, 0.01)
				open_left = n
		else:
			open["speed_after"] = minf(open["speed_after"], snappedf(kept, 0.1))
			open_left -= 1
			if open_left <= 0:
				snags.append(open)
				open = {}
				speeds.clear()
				heights.clear()
				contacts.clear()
				continue
		if (Vector2(ball.x, ball.z) - from).dot(dir2) >= length_m:
			break
		stalled = stalled + dt if speed < 0.1 * cruise else 0.0
		if stalled > 0.6:
			break
	if not open.is_empty():
		snags.append(open)
	return _worst_first(snags)


# The speed the ball still has over the ground. While it rolls, what goes into rising counts as kept: a slope takes it and
# gives it back. A ball knocked into the air has lost it. The speed of a fall never counts, or every landing would be a loss.
static func kept_speed(planar: float, rise: float, climbed: float, gravity: float, rolls: bool) -> float:
	if not rolls:
		return planar
	return sqrt(planar * planar + pow(maxf(rise, 0.0), 2.0) + 2.0 * gravity * maxf(climbed, 0.0))


# The height of the edge a ball leans on at this normal. A wall is as high as the ball's middle.
static func edge_m(normal: Vector3) -> float:
	return Tuning.RADIUS * (1.0 - normal.y)


func _touches() -> bool:
	var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(_game.player.body().get_rid())
	return state != null and state.get_contact_count() > 0


# The costliest hit of a lane, with the lane's other hits under "also".
static func _worst_first(snags: Array) -> Dictionary:
	if snags.is_empty():
		return {}
	var worst := 0
	for i in snags.size():
		if loss_of(snags[i]) > loss_of(snags[worst]):
			worst = i
	var row: Dictionary = snags.pop_at(worst)
	if not snags.is_empty():
		row["also"] = snags
	return row


func _facing_contact(ball: Vector3, dir: Vector3, cos_max: float) -> Dictionary:
	var body: RigidBody3D = _game.player.body()
	var state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body.get_rid())
	if state == null:
		return {}
	for i in state.get_contact_count():
		var nrm: Vector3 = state.get_contact_local_normal(i)
		var p: Vector3 = state.get_contact_local_position(i)
		var flat := Vector3(nrm.x, 0.0, nrm.z)
		if (p - ball).dot(dir) <= 0.0 or edge_m(nrm) <= FLUSH_M or absf(flat.normalized().dot(dir)) < cos_max:
			continue
		var other = state.get_contact_collider_object(i)
		if other is Object and (other as Object).has_method("take_damage"):
			actors_seen += 1
			continue
		var path := ""
		var terrain := false
		if other is Node:
			path = String((other as Node).get_path())
		if other is CollisionObject3D and (other as CollisionObject3D).get_shape_owners().size() > 1:
			var co := other as CollisionObject3D
			var owner_id := co.shape_find_owner(state.get_contact_collider_shape(i))
			path += "#%d" % owner_id
			var hit_shape := co.shape_owner_get_shape(owner_id, 0)
			terrain = hit_shape is ConcavePolygonShape3D or hit_shape is HeightMapShape3D
		contacts_seen += 1
		return {"at": _v(p), "n": _v(nrm), "hit": path, "terrain": terrain, "moving": other is AnimatableBody3D, "visible": shown(p), "tall": _taller_than_ball(ball, -flat.normalized(), other)}
	return {}


# Whether what was hit still stands in the way at the height of the ball's top. The rule is for what is lower than the ball.
# Looks towards the spot that was hit: along the lane it would pass a post that the ball only clips.
func _taller_than_ball(ball: Vector3, dir: Vector3, other) -> bool:
	var space: PhysicsDirectSpaceState3D = _game.player.body().get_world_3d().direct_space_state
	var high := ball + Vector3.UP * Tuning.RADIUS
	var q := PhysicsRayQueryParameters3D.create(high - dir * Tuning.RADIUS, high + dir * (Tuning.RADIUS + 1.0), WORLD_MASK)
	q.exclude = [_game.player.body().get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	return not hit.is_empty() and hit.collider == other


func _top(at: Vector3, from_y: float):
	var space: PhysicsDirectSpaceState3D = _game.player.body().get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x, from_y, at.z), Vector3(at.x, from_y - 400.0, at.z))
	q.exclude = [_game.player.body().get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	return null if hit.is_empty() else hit.position


func _clearance(piece: Dictionary) -> float:
	var box: AABB = piece.aabb
	var turn := Basis(Vector3.UP, piece.yaw)
	var highest := -INF
	for local in [box.get_center(), box.position, Vector3(box.end.x, 0.0, box.position.z), Vector3(box.position.x, 0.0, box.end.z), box.end]:
		var w: Vector3 = turn * local
		var below = _floor_under(Vector3(w.x, box.position.y + 0.05, w.z))
		if below != null:
			highest = maxf(highest, float(below.y))
	return INF if highest == -INF else box.position.y - highest


func _floor_under(at: Vector3):
	var space: PhysicsDirectSpaceState3D = _game.player.body().get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 400.0)
	q.exclude = [_game.player.body().get_rid()]
	q.hit_back_faces = false
	var hit: Dictionary = space.intersect_ray(q)
	return null if hit.is_empty() else hit.position


static func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


const HOLDERS := ["ParkRows", "Contraptions", "Activities", "Tiles"]
const MOVING := "moving"
const PLACE_M := 2.0
const CONTROL_STEP := 100.0
const CONTROL_LEN := 60.0
const CONTROL_PAD := 8.0
const CONTROL_MAX := 48
const CONTROL_SAMPLE_M := 2.0
const CONTROL_MAX_SLOPE_DEG := 30.0


static func classify(piece_path: String, hit_path: String, terrain := false) -> String:
	if hit_path == piece_path:
		return "piece"
	var pb := piece_path.get_slice("#", 0)
	var hb := hit_path.get_slice("#", 0)
	if hb == pb:
		if "#" not in piece_path:
			return "piece"
		return "ground" if terrain else "other"
	if terrain:
		return "ground"
	if hb.begins_with(pb + "/") or pb.begins_with(hb + "/"):
		return "piece"
	var pp := pb.rsplit("/", true, 1)
	var hp := hb.rsplit("/", true, 1)
	if pp.size() == 2 and hp.size() == 2 and pp[0] == hp[0] and pp[0].get_file() not in HOLDERS and pp[0].count("/") > 3:
		return "piece"
	if "/Tiles/" in hb or hb.ends_with("/Ground") or hb.ends_with("/SlagBowl/Bowl"):
		return "ground"
	return "other"


static func loss_of(row: Dictionary) -> float:
	var before := float(row.get("speed_before", 0.0))
	return snappedf(1.0 - float(row.get("speed_after", 0.0)) / before, 0.01) if before > 0.0 else 0.0


static func dedupe(snags: Array) -> Array:
	var groups := {}
	for s in snags:
		var key := "%s|%s" % [s.get("hit", ""), s.get("class", "")]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(s)
	var out := []
	var keys := groups.keys()
	keys.sort()
	for key in keys:
		var members: Array = groups[key]
		var parent := []
		for i in members.size():
			parent.append(i)
		for i in members.size():
			for j in range(i + 1, members.size()):
				if _at(members[i]).distance_to(_at(members[j])) <= PLACE_M:
					var a: int = _root(parent, i)
					var b: int = _root(parent, j)
					if a != b:
						parent[maxi(a, b)] = mini(a, b)
		var clusters := {}
		for i in members.size():
			var r: int = _root(parent, i)
			if not clusters.has(r):
				clusters[r] = []
			clusters[r].append(members[i])
		for r in clusters:
			var list: Array = clusters[r]
			var worst: Dictionary = list[0]
			var drawn := false
			var low := false
			var up := 0.0
			var from_pieces := {}
			for m in list:
				up = maxf(up, float(m.get("up", 0.0)))
				if loss_of(m) > loss_of(worst):
					worst = m
				drawn = drawn or bool(m.get("visible", false))
				low = low or not bool(m.get("tall", false))
				from_pieces[m.get("piece", "")] = true
			out.append({"at": worst.at, "hit": worst.hit, "class": worst["class"], "count": list.size(),
				"pieces": from_pieces.size(), "worst_loss": loss_of(worst), "speed_before": worst.speed_before,
				"speed_after": worst.speed_after, "drawn": drawn, "low": low, "up": up, "edge_m": worst.get("edge_m", 0.0)})
	out.sort_custom(func(a, b): return _place_key(a) < _place_key(b))
	return out


static func _place_key(p: Dictionary) -> String:
	return "%06.2f %s %09.2f %09.2f %09.2f" % [1.0 - float(p.worst_loss), p.hit, p.at[0] + 5000.0, p.at[1] + 5000.0, p.at[2] + 5000.0]


static func _at(s: Dictionary) -> Vector3:
	return Vector3(s.at[0], s.at[1], s.at[2])


static func _normal_of(row: Dictionary) -> Vector3:
	return Vector3(row.n[0], row.n[1], row.n[2])


static func _root(parent: Array, i: int) -> int:
	while parent[i] != i:
		i = parent[i]
	return i


func ground_bounds(root: Node) -> AABB:
	var box := AABB()
	var any := false
	for n in root.find_children("*", "CollisionObject3D", true, false):
		var co: CollisionObject3D = n
		if co.get_parent() == null or String(co.get_parent().name) != "Tiles":
			continue
		for owner_id in co.get_shape_owners():
			var xf: Transform3D = co.global_transform * co.shape_owner_get_transform(owner_id)
			for i in co.shape_owner_get_shape_count(owner_id):
				var m := co.shape_owner_get_shape(owner_id, i).get_debug_mesh()
				if m == null:
					continue
				var b: AABB = xf * m.get_aabb()
				if not b.is_finite():
					b = _solid_bounds(xf, m)
				if not b.has_surface():
					continue
				box = b if not any else box.merge(b)
				any = true
	return box


# A height map has no height where the ground has a hole, and one such point leaves the whole box without a height.
static func _solid_bounds(xf: Transform3D, mesh: Mesh) -> AABB:
	var box := AABB()
	var any := false
	for i in mesh.get_surface_count():
		var points: PackedVector3Array = mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for v in points:
			if not v.is_finite():
				continue
			box = AABB(xf * v, Vector3.ZERO) if not any else box.expand(xf * v)
			any = true
	return box


# A spire's middle may be far over the map while its foot stands on it, so its height counts from foot to top.
static func inside(piece: Dictionary, bounds: AABB) -> bool:
	var c := center(piece)
	return c.x >= bounds.position.x - CONTROL_PAD and c.x <= bounds.end.x + CONTROL_PAD \
		and c.z >= bounds.position.z - CONTROL_PAD and c.z <= bounds.end.z + CONTROL_PAD \
		and piece.aabb.end.y >= bounds.position.y - 40.0 and piece.aabb.position.y <= bounds.end.y + 120.0


func control_lanes(all: Array, bounds: AABB) -> Array:
	var out := []
	if bounds.size.x <= 0.0:
		return out
	var x := bounds.position.x + CONTROL_STEP * 0.5
	while x < bounds.end.x:
		var z := bounds.position.z + CONTROL_STEP * 0.5
		while z < bounds.end.z:
			for d: Vector2 in [Vector2(1, 0), Vector2(0, 1)]:
				var a := Vector2(x, z)
				var b: Vector2 = a + d * CONTROL_LEN
				if _in_play(a) and _in_play(b) and _clear(all, a, b) and _on_tiles(a) and _on_tiles(b) and _rideable_ground(a, d, CONTROL_LEN):
					out.append({"kind": "control", "from": a, "dir": d, "length_m": CONTROL_LEN})
			z += CONTROL_STEP
		x += CONTROL_STEP
	if out.size() > CONTROL_MAX:
		var keep := []
		for i in CONTROL_MAX:
			keep.append(out[i * out.size() / CONTROL_MAX])
		out = keep
	return out


# Where the game lets a ball roll. Beyond it the ball is taken back after a moment, and a lane there shows nothing.
func _in_play(p: Vector2) -> bool:
	var terrain = _game.ctx.terrain
	var map = terrain.map() if terrain != null and terrain.has_method("map") else null
	return map == null or not "play_rect" in map or (map.play_rect as Rect2).has_point(p)


func _rideable_ground(a: Vector2, d: Vector2, length_m: float) -> bool:
	var terrain = _game.ctx.terrain
	if terrain == null:
		return true
	return max_ground_slope_deg(Callable(terrain, "height"), a, d, length_m) <= CONTROL_MAX_SLOPE_DEG


static func max_ground_slope_deg(height_fn: Callable, a: Vector2, d: Vector2, length_m: float) -> float:
	var perp := Vector2(-d.y, d.x)
	var max_slope := 0.0
	for lat: float in [-CONTROL_SAMPLE_M, 0.0, CONTROL_SAMPLE_M]:
		var origin: Vector2 = a + perp * lat
		var prev_y := 0.0
		var s := 0.0
		while s <= length_m + 0.01:
			var pt: Vector2 = origin + d * s
			var y: float = float(height_fn.call(pt.x, pt.y))
			if s > 0.0:
				max_slope = maxf(max_slope, absf(y - prev_y) / CONTROL_SAMPLE_M)
			var y_left: float = float(height_fn.call(pt.x - perp.x * CONTROL_SAMPLE_M, pt.y - perp.y * CONTROL_SAMPLE_M))
			var y_right: float = float(height_fn.call(pt.x + perp.x * CONTROL_SAMPLE_M, pt.y + perp.y * CONTROL_SAMPLE_M))
			max_slope = maxf(max_slope, maxf(absf(y - y_left), absf(y - y_right)) / CONTROL_SAMPLE_M)
			prev_y = y
			s += CONTROL_SAMPLE_M
	return rad_to_deg(atan(max_slope))


func _clear(all: Array, a: Vector2, b: Vector2) -> bool:
	for p in all:
		var c := center(p)
		var r := Vector2(p.aabb.size.x, p.aabb.size.z).length() * 0.5 + CONTROL_PAD
		var seg := b - a
		var u := clampf((Vector2(c.x, c.z) - a).dot(seg) / seg.length_squared(), 0.0, 1.0)
		if (a + seg * u).distance_to(Vector2(c.x, c.z)) < r:
			return false
	return true


func _on_tiles(p: Vector2) -> bool:
	var space: PhysicsDirectSpaceState3D = _game.player.body().get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 600.0, p.y), Vector3(p.x, -400.0, p.y))
	q.exclude = [_game.player.body().get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	return not hit.is_empty() and hit.collider is Node and "/Tiles/" in String((hit.collider as Node).get_path())

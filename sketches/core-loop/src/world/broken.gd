extends Node3D
# What is left of a thing that a hit broke: its pieces, thrown or tipped over. Each piece's
# place is worked out from the time since the break alone, so 60, 90 and 120 Hz lay it down
# in the same spot, and it stays lying there. A wall stops a piece going sideways. Visual
# only: nothing here touches the ball.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const GRAVITY := 30.0
const TIP_SECONDS := 0.32
# A piece that falls this far under the break has gone over an edge.
const GONE_M := 25.0
# A thrown piece stops this far short of a wall.
const WALL_GAP_M := 0.6
const WORLD_MASK := 1
# How often a throw is looked at to find where it lands, and how far above the piece the floor
# has to rise for it to be a face the piece stops against and not ground it comes down on.
const LOOK_S := 1.0 / 45.0
const FACE_M := 0.5

static var _split := {}

var _moving: Array[Dictionary] = []
var _clock := 0.0


static func reset_for_tests() -> void:
	_split.clear()


# The separate solids a mesh is made of, each recentred on itself: {"mesh", "centre", "size"}.
# Worked out once per mesh; call it while the stage is built, not on the hit.
static func islands(mesh: Mesh) -> Array:
	if _split.has(mesh):
		return _split[mesh]
	var out := []
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(points.size()))
		var welded := {}
		var of := PackedInt32Array()
		of.resize(points.size())
		var parent := PackedInt32Array()
		for i in points.size():
			var key := Vector3i((points[i] * 1000.0).round())
			if not welded.has(key):
				welded[key] = parent.size()
				parent.append(parent.size())
			of[i] = welded[key]
		for t in range(0, index.size(), 3):
			var a := _root(parent, of[index[t]])
			for k in [1, 2]:
				parent[_root(parent, of[index[t + k]])] = a
		var groups := {}
		for t in range(0, index.size(), 3):
			var root := _root(parent, of[index[t]])
			if not groups.has(root):
				groups[root] = PackedInt32Array()
			for k in 3:
				groups[root].append(index[t + k])
		for root in groups:
			out.append(_part(arrays, groups[root], mesh.surface_get_material(surface)))
	_split[mesh] = out
	return out


static func _root(parent: PackedInt32Array, i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _part(arrays: Array, index: PackedInt32Array, material: Material) -> Dictionary:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bounds := AABB(points[index[0]], Vector3.ZERO)
	for i in index:
		bounds = bounds.expand(points[i])
	var centre := bounds.get_center()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Not every mesh made in code carries normals, colours or uvs.
	var normals = arrays[Mesh.ARRAY_NORMAL]
	var colours = arrays[Mesh.ARRAY_COLOR]
	var uvs = arrays[Mesh.ARRAY_TEX_UV]
	for i in index:
		if normals != null and not normals.is_empty():
			tool.set_normal(normals[i])
		if colours != null and not colours.is_empty():
			tool.set_color(colours[i])
		if uvs != null and not uvs.is_empty():
			tool.set_uv(uvs[i])
		tool.add_vertex(points[i] - centre)
	if normals == null or normals.is_empty():
		tool.generate_normals()
	tool.index()
	var mesh := tool.commit()
	mesh.surface_set_material(0, material)
	return {"mesh": mesh, "centre": centre, "size": bounds.size}


# Throw `piece`, a child of this node, with `velocity`, turning `turns` times about `axis`,
# until it lies flat on the floor under it. `floor_y` answers the floor's height, in this
# node's frame, under a point in this node's frame.
func fling(piece: Node3D, size: Vector3, velocity: Vector3, axis: Vector3, turns: int, floor_y: Callable) -> void:
	var from := piece.transform
	var thin := size.min_axis_index()
	var rest := Basis(Quaternion((from.basis * _unit(thin)).normalized(), Vector3.UP)) * from.basis
	var thick := size[thin] * 0.5
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var first := _fall(velocity.y, from.origin.y - thick - float(floor_y.call(from.origin)))
	var halt := _wall_time(from.origin, flat, first)
	# The point the floor is looked up at is the point the piece lands on, so it cannot stop
	# short of higher ground and hang over the lower ground beside it.
	var time := 0.0
	var under := from.origin.y - thick
	var ground := 0.0
	var fallen := 0.0
	while true:
		time += LOOK_S
		ground = floor_y.call(from.origin + flat * minf(time, halt))
		if time < halt and ground > under + FACE_M:
			halt = time - LOOK_S
			ground = floor_y.call(from.origin + flat * halt)
		var height := velocity.y * time - GRAVITY * 0.5 * time * time
		under = from.origin.y - thick + height
		fallen = -height
		if (velocity.y <= GRAVITY * time and under <= ground) or fallen > GONE_M:
			break
	LoosePaint.wear(piece)
	_moving.append({"node": piece, "from": from, "rest": rest, "velocity": velocity, "halt": halt,
		"axis": axis.normalized(), "turns": turns, "time": time, "low": ground + thick,
		"gone": from.origin.y - ground > GONE_M})


# Tip `piece` over about `hinge`, a point at its foot, so that it falls toward `away`.
func tip(piece: Node3D, hinge: Vector3, away: Vector3, late := 0.0) -> void:
	var axis := Vector3.UP.cross(away).normalized()
	_moving.append({"node": piece, "from": piece.transform, "hinge": hinge, "axis": axis, "time": TIP_SECONDS, "late": late})


static func _unit(axis: int) -> Vector3:
	var out := Vector3.ZERO
	out[axis] = 1.0
	return out


# When a wall stops a piece thrown from `from` going sideways at `flat`, or INF.
func _wall_time(from: Vector3, flat: Vector3, time: float) -> float:
	var far := flat * time
	if not is_inside_tree() or far.length() < 0.1:
		return INF
	var to := from + far + far.normalized() * WALL_GAP_M
	var query := PhysicsRayQueryParameters3D.create(global_transform * from, global_transform * to, WORLD_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return INF
	return maxf(to_local(hit.position).distance_to(from) - WALL_GAP_M, 0.0) / flat.length()


static func _fall(rise: float, drop: float) -> float:
	return (rise + sqrt(maxf(rise * rise + 2.0 * GRAVITY * drop, 0.0))) / GRAVITY


# Returns true while anything still moves.
func step(delta: float) -> bool:
	if _moving.is_empty():
		return false
	_clock += delta
	var still: Array[Dictionary] = []
	for m in _moving:
		var t := clampf(_clock - float(m.get("late", 0.0)), 0.0, m["time"])
		_pose(m, t)
		if t < float(m["time"]):
			still.append(m)
		elif m.get("gone", false):
			m["node"].visible = false
	_moving = still
	return not _moving.is_empty()


# Put every piece where it will lie.
func settle() -> void:
	step(3600.0)


func _pose(m: Dictionary, t: float) -> void:
	var node: Node3D = m["node"]
	var from: Transform3D = m["from"]
	var share := 1.0 if float(m["time"]) <= 0.0 else t / float(m["time"])
	if m.has("hinge"):
		var turn := Basis(m["axis"], PI * 0.47 * share * share)
		node.transform = Transform3D(turn * from.basis, m["hinge"] + turn * (from.origin - m["hinge"]))
		return
	var velocity: Vector3 = m["velocity"]
	var side := minf(t, float(m["halt"]))
	var at := from.origin + Vector3(velocity.x * side, velocity.y * t - GRAVITY * 0.5 * t * t, velocity.z * side)
	if velocity.y <= GRAVITY * t:
		at.y = maxf(at.y, float(m["low"]))
	var basis := Basis(m["axis"], TAU * int(m["turns"]) * share) * from.basis.orthonormalized().slerp((m["rest"] as Basis).orthonormalized(), share)
	node.transform = Transform3D(basis.scaled_local(from.basis.get_scale()), at)

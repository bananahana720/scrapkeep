extends Node3D

# What jumps when the double beat lands: the loose things a park's rows name (hop_rows.gd) and the
# grit in its seams. The first blow throws them high, the second low, and each comes down exactly
# where it stood. Nothing here has a body: the ball bowls a tin over as it does any light prop.
const HopRows := preload("res://src/presentation/hop_rows.gd")
const PropKicks := preload("res://src/presentation/prop_kicks.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const TIN := preload("res://assets/models/world_one/ph_control_tin.glb")
const RACK := preload("res://assets/models/park/props/dam/hardhat_rack_c.glb")
const DUST_SHADER := preload("res://assets/shaders/break_dust.gdshader")

const REACH_M := 60.0
const MOST := 12
# How high the first and the second blow throw a thing. A row's `lift` scales both.
const HIGH_M := 0.55
const LOW_M := 0.22
const TURN_RAD := 0.7
const TIP_RAD := 0.4
# The tin at the size the park's own props are built, so it reads from a rolling ball.
const TIN_SCALE := 1.5
const RACK_SCALE := 1.35
# Where hats lie on the rack's top ledge, in the rack model's own metres.
const HAT_PLACES: Array[Vector3] = [Vector3(-1.55, 2.44, -0.4), Vector3(-0.55, 2.44, -0.3),
	Vector3(0.5, 2.44, -0.45), Vector3(1.5, 2.44, -0.35)]
# The hat rack's own canvas: the hat, its brim a shade down, its ridge in the dusk blue.
const HAT := Color("d9d2bc")
const BRIM := Color("b9b095")
const RIDGE := Color("6d7e70")
const VIEW_M := 160.0
# The grit is the wide thing, so it is seen from farther than a tin.
const DUST_REACH_M := 90.0
const WALL_REACH_M := 40.0
# Half the length of wall one seam row sheds from.
const WALL_SEAM_M := 5.0
const DUST_POOL := 96
const DUST_STEP_M := 1.4
const DUST_S := 1.7
const DUST_FALL_MPS2 := 4.5
const DUST_TINT := Color("dfd6c4")

signal prop_kicked(at: Vector3, mode: String, speed: float, tags: Array)

var ctx
var kicks := PropKicks.new()
var blows := 0
# The hoppable things, in the same order as the ids `kicks` gives them.
var loose: Array[Dictionary] = []
var _dust_lines: Array[PackedVector3Array] = []
var _puffs: Array[MeshInstance3D] = []
var _live: Array[Dictionary] = []
var _next_puff := 0
var _built := false


func setup(context_in) -> void:
	ctx = context_in
	name = "BeatHops"
	ctx.events.stage_entered.connect(func(_stage: int, _retry: bool): clear())
	ctx.events.stage_content_cleared.connect(func(_reason: String): clear())
	ctx.deep_beat.struck.connect(_on_struck)


func clear() -> void:
	for child in get_children():
		child.free()
	kicks.clear()
	loose.clear()
	_dust_lines.clear()
	_puffs.clear()
	_live.clear()
	_next_puff = 0
	_built = false
	blows = 0


func _process(delta: float) -> void:
	if ctx == null or ctx.player == null:
		return
	if not _built:
		if not ctx.flow.in_stage() or not ctx.terrain.is_ready(ctx.terrain.stage):
			return
		_build()
	_step_dust(delta)
	if loose.is_empty() or ctx.player.frozen():
		return
	var ball: Vector3 = ctx.player.shown_position()
	var floor_of := func(x: float, z: float) -> float: return _surface(Vector2(x, z), ball.y + 2.0)
	for kick: Dictionary in kicks.step(delta, ball, ctx.player.state.velocity, Tuning.RADIUS, floor_of):
		prop_kicked.emit(kick["at"], kick["mode"], kick["speed"], kick["tags"])


func _build() -> void:
	_built = true
	var map = ctx.terrain.map()
	if not "park" in map:
		return
	var park: Dictionary = map.park
	var rows := HopRows.of(String(park.get("map", "")))
	if rows.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("beat_hops:%d:%s" % [int(ctx.run.run_seed), park.get("map", "")])
	var tins: Array = []
	var hats: Array = []
	var racks: Array = []
	for row: Dictionary in rows:
		match String(row["kind"]):
			"tin":
				var at := _stand(row["at"], float(row.get("up", 4.0)))
				tins.append(_thing(at, rng.randf_range(-PI, PI), TIN_SCALE, 0.63, float(row.get("lift", 1.0))))
			"rack":
				var yaw := deg_to_rad(float(row.get("yaw_deg", 0.0)))
				var foot := _stand(row["at"], 4.0)
				racks.append(_thing(foot, yaw, RACK_SCALE, 2.5, 0.0))
				var rack := Transform3D(Basis(Vector3.UP, yaw), foot)
				for place in HAT_PLACES:
					hats.append(_thing(rack * place, rng.randf_range(-PI, PI), 1.0, 0.3, float(row.get("lift", 1.0))))
			"dust":
				_dust_lines.append(_line(park, row))
			"wall":
				var line := _wall(row["at"], float(row["side"]), float(row["height"]))
				if not line.is_empty():
					_dust_lines.append(line)
	_batch("Racks", _mesh(RACK), racks)
	var views := [_batch("Tins", _mesh(TIN), tins), _batch("Hats", _hat_mesh(), hats)]
	loose.assign(tins + hats)
	kicks.reduced_motion = MotionPrefs.reduced_motion
	kicks.index(loose, func(_thing: Dictionary) -> bool: return true, views.filter(func(view): return view != null))
	if not _dust_lines.is_empty():
		_make_puffs()


static func _thing(at: Vector3, yaw: float, scale: float, height: float, lift: float) -> Dictionary:
	return {"pos": at, "basis": Basis(Vector3.UP, yaw), "scale": scale, "height": height, "lift": lift, "tags": ["machine"]}


# The highest solid thing within `up` metres above the ground there, so a tin can sit on a ledge.
func _stand(at: Vector2, up: float) -> Vector3:
	var ground: Vector3 = ctx.terrain.ground_callable(ctx.terrain.stage).call(at.x, at.y, 0.0)
	return Vector3(at.x, _surface(at, ground.y + up), at.y)


func _surface(at: Vector2, top: float) -> float:
	var ground: float = (ctx.terrain.ground_callable(ctx.terrain.stage).call(at.x, at.y, 0.0) as Vector3).y
	var ray := PhysicsRayQueryParameters3D.create(Vector3(at.x, top, at.y), Vector3(at.x, ground - 1.0, at.y))
	for _pass in 4:
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			break
		if hit["collider"] is StaticBody3D:
			return maxf(ground, (hit["position"] as Vector3).y)
		ray.exclude = ray.exclude + [hit["rid"]]
	return ground


# A stretch of seam on the first wall met going `side` (+1 is +x) from `at`, `height` above the
# ground there. No wall within WALL_REACH_M, no seam.
func _wall(at: Vector2, side: float, height: float) -> PackedVector3Array:
	var from: Vector3 = ctx.terrain.ground_callable(ctx.terrain.stage).call(at.x, at.y, height)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.RIGHT * side * WALL_REACH_M)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return PackedVector3Array()
	var on: Vector3 = hit["position"] + Vector3.LEFT * side * 0.4
	return PackedVector3Array([on + Vector3.FORWARD * WALL_SEAM_M, on + Vector3.BACK * WALL_SEAM_M])


# A dust row's ends are in the metres of the park row it hangs `on`.
static func _line(park: Dictionary, row: Dictionary) -> PackedVector3Array:
	for host: Dictionary in park.get("park_rows", []):
		if host.get("id") == row["on"]:
			var at: Array = host["at"]
			var place := Transform3D(Basis(Vector3.UP, deg_to_rad(float(host.get("yaw_deg", 0.0)))),
				Vector3(float(at[0]), float(host["y"]), float(at[1])))
			return PackedVector3Array([place * (row["from"] as Vector3), place * (row["to"] as Vector3)])
	push_error("beat_hops: no park row %s for a dust line" % row["on"])
	return PackedVector3Array()


static func _mesh(model: PackedScene) -> Mesh:
	var scene: Node = model.instantiate()
	var found := scene.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	scene.free()
	return mesh


func _batch(label: String, mesh: Mesh, members: Array) -> MultiMeshInstance3D:
	if mesh == null or members.is_empty():
		return null
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = members.size()
	var bounds := AABB(members[0]["pos"], Vector3.ZERO)
	for i in members.size():
		var xf := PropKicks.place_of(members[i])
		multi.set_instance_transform(i, xf)
		bounds = bounds.merge(xf * mesh.get_aabb())
	multi.custom_aabb = bounds.grow(1.0)
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = multi
	view.visibility_range_end = VIEW_M + bounds.size.length() * 0.5
	view.set_meta("dress_members", members)
	ParkProps.style_view(view)
	add_child(view)
	return view


# The hard hat the rack model wears: a dome, a brim and the ridge over the top.
static func _hat_mesh() -> ArrayMesh:
	var dome := SphereMesh.new()
	dome.is_hemisphere = true
	dome.radius = 0.27
	dome.height = 0.22
	dome.radial_segments = 14
	dome.rings = 5
	var brim := CylinderMesh.new()
	brim.top_radius = 0.34
	brim.bottom_radius = 0.37
	brim.height = 0.05
	brim.radial_segments = 14
	brim.rings = 0
	var ridge := BoxMesh.new()
	ridge.size = Vector3(0.09, 0.06, 0.44)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var parts := [[dome, Vector3(0.0, 0.04, 0.0), HAT], [brim, Vector3(0.0, 0.03, 0.0), BRIM], [ridge, Vector3(0.0, 0.25, 0.0), RIDGE]]
	for part: Array in parts:
		var arrays: Array = (part[0] as PrimitiveMesh).get_mesh_arrays()
		var base := points.size()
		for point: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			points.append(point + (part[1] as Vector3))
			colours.append((part[2] as Color).srgb_to_linear())
		normals.append_array(arrays[Mesh.ARRAY_NORMAL])
		for index: int in arrays[Mesh.ARRAY_INDEX]:
			indices.append(base + index)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.roughness = 0.7
	mesh.surface_set_material(0, paint)
	return mesh


func _on_struck(blow: int, _beat: Dictionary) -> void:
	if not _built or ctx.player == null:
		return
	blows += 1
	var ball: Vector3 = ctx.player.shown_position()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("beat_hop_blow:%d:%d" % [int(ctx.run.run_seed), blows])
	var height := (HIGH_M if blow == 1 else LOW_M) * (0.5 if MotionPrefs.reduced_motion else 1.0)
	for id in nearest(ball, ctx.player.state.velocity):
		var tip := Vector3(rng.randf_range(-TURN_RAD, TURN_RAD), rng.randf_range(0.4, 1.0) * TIP_RAD, rng.randf_range(-PI, PI))
		kicks.hop(id, height * float(loose[id]["lift"]), tip)
	for line in _dust_lines:
		_shed(line, ball, blow, rng)


# The ids of the things one blow moves: at most MOST within REACH_M, the nearest ahead of the
# ball's travel first, as what is behind it is out of the picture.
func nearest(ball: Vector3, velocity := Vector3.ZERO) -> Array:
	var near: Array = []
	for id in mini(kicks.count(), loose.size()):
		var to := kicks.base_of(id).origin - ball
		var gap := to.length()
		if gap <= REACH_M:
			near.append([1 if Vector2(to.x, to.z).dot(Vector2(velocity.x, velocity.z)) < 0.0 else 0, gap, id])
	near.sort()
	return near.slice(0, MOST).map(func(found: Array) -> int: return found[2])


func dust_count() -> int:
	return _live.size()


func _make_puffs() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 2.6)
	var material := ShaderMaterial.new()
	material.shader = DUST_SHADER
	for i in DUST_POOL:
		var puff := MeshInstance3D.new()
		puff.name = "Grit%d" % i
		puff.mesh = quad
		puff.material_override = material
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		puff.visible = false
		add_child(puff)
		puff.set_instance_shader_parameter("seed", float(i) * 0.173)
		puff.set_instance_shader_parameter("cloud_tint", DUST_TINT)
		_puffs.append(puff)


# Grit comes out of a seam all along it and falls in threads, more on the first blow than the second.
func _shed(line: PackedVector3Array, ball: Vector3, blow: int, rng: RandomNumberGenerator) -> void:
	if line.size() < 2 or Geometry3D.get_closest_point_to_segment(ball, line[0], line[1]).distance_to(ball) > DUST_REACH_M:
		return
	var step := DUST_STEP_M * (1.0 if blow == 1 else 2.0) * (2.0 if MotionPrefs.reduced_motion else 1.0)
	var count := maxi(1, int(line[0].distance_to(line[1]) / step))
	for i in count:
		var at := line[0].lerp(line[1], (i + rng.randf()) / count)
		var puff := _puffs[_next_puff]
		_next_puff = (_next_puff + 1) % _puffs.size()
		_live = _live.filter(func(live: Dictionary) -> bool: return live["puff"] != puff)
		_live.append({"puff": puff, "t": -rng.randf_range(0.0, 0.12), "life": DUST_S * rng.randf_range(0.7, 1.15),
			"at": at, "wide": rng.randf_range(0.28, 0.6), "tall": rng.randf_range(1.0, 2.0)})


func _step_dust(delta: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var grit: Dictionary = _live[i]
		var puff: MeshInstance3D = grit["puff"]
		grit["t"] = float(grit["t"]) + delta
		var t: float = grit["t"]
		if t >= float(grit["life"]):
			puff.visible = false
			_live.remove_at(i)
			continue
		if t < 0.0:
			continue
		var share := t / float(grit["life"])
		var tall: float = float(grit["tall"]) * (0.5 + share)
		var at: Vector3 = grit["at"]
		puff.transform = Transform3D(Basis.from_scale(Vector3(float(grit["wide"]) * (1.0 + share), tall, float(grit["wide"]))),
			at + Vector3.DOWN * (0.5 * DUST_FALL_MPS2 * t * t + tall))
		puff.set_instance_shader_parameter("progress", share)
		puff.visible = true

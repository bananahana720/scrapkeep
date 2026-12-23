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
# The bigger things a "prop" row can name: the model, its size here and its height at that size.
const PROPS := {
	"drum": [preload("res://assets/models/world_one/yard_drum.glb"), 0.7, 1.62],
	"crate": [preload("res://assets/models/world_one/yard_crate.glb"), 0.65, 1.29],
	"cart": [preload("res://assets/models/park/props/dam/compressor_cart_a.glb"), 0.6, 1.61],
}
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
const DUST_POOL := 128
# Puffs made each frame until the pool is full, so no one frame pays for all of them.
const DUST_PER_FRAME := 16
# The grit a seam lets go: the wall's own sand, in thin streaks that run down its face and are soon
# gone. One streak every GRIT_STEP_M of seam on the whole, never evenly.
const GRIT_STEP_M := 1.3
const GRIT_S := 0.6
const GRIT_MPS := 2.5
const GRIT_FALL_MPS2 := 9.0
const GRIT_TINT := Color("b5946c")
const GRIT_ALPHA := 0.8
const DUST_TINT := Color("dfd6c4")
const DUST_ALPHA := 0.85
# The burst under a thing as it jumps, as shares of that thing's height, and its seconds.
const FOOT_WIDE := 0.6
const FOOT_TALL := 0.5
const FOOT_UP := 0.35
const FOOT_S := 0.9

signal prop_kicked(at: Vector3, mode: String, speed: float, tags: Array)

var ctx
var kicks := PropKicks.new()
var blows := 0
# The hoppable things, in the same order as the ids `kicks` gives them.
var loose: Array[Dictionary] = []
# Where grit comes out: a line of two ends and the way down the face under it.
var _seams: Array[Dictionary] = []
var _puffs: Array[MeshInstance3D] = []
var _live: Array[Dictionary] = []
var _next_puff := 0
var _puff_mesh: QuadMesh = null
var _puff_paint: ShaderMaterial = null
var _built := false
# What the rows asked for, placed and waiting to be drawn.
var _placed := {}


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
	_seams.clear()
	_puffs.clear()
	_live.clear()
	_next_puff = 0
	_built = false
	_placed = {}
	blows = 0


func _process(delta: float) -> void:
	if ctx == null or ctx.player == null:
		return
	if not _built:
		if not ctx.flow.in_stage() or not ctx.terrain.is_ready(ctx.terrain.stage):
			return
		# A frame each for placing, for every model read and for drawing, so none pays for two.
		if _placed.is_empty():
			_placed = _place()
		elif not _read_next(_placed):
			_draw(_placed)
		return
	if _puffs.size() < DUST_POOL and not (loose.is_empty() and _seams.is_empty()):
		_grow_pool()
	_step_dust(delta)
	if loose.is_empty() or ctx.player.frozen():
		return
	var ball: Vector3 = ctx.player.shown_position()
	var floor_of := func(x: float, z: float) -> float: return _surface(Vector2(x, z), ball.y + 2.0)
	for kick: Dictionary in kicks.step(delta, ball, ctx.player.state.velocity, Tuning.RADIUS, floor_of):
		prop_kicked.emit(kick["at"], kick["mode"], kick["speed"], kick["tags"])


# Where each thing and seam of this stage goes. Empty, with the module done, where no rows are.
func _place() -> Dictionary:
	var map = ctx.terrain.map()
	if not "park" in map:
		_built = true
		return {}
	var park: Dictionary = map.park
	var rows := HopRows.of(String(park.get("map", "")))
	if rows.is_empty():
		_built = true
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("beat_hops:%d:%s" % [int(ctx.run.run_seed), park.get("map", "")])
	var tins: Array = []
	var props := {}
	var hats: Array = []
	var racks: Array = []
	for row: Dictionary in rows:
		match String(row["kind"]):
			"tin":
				var at := _stand(row["at"], float(row.get("up", 4.0)))
				tins.append(_thing(at, rng.randf_range(-PI, PI), TIN_SCALE, 0.63, float(row.get("lift", 1.0))))
			"prop":
				var model := String(row["model"])
				var shape: Array = PROPS[model]
				props.get_or_add(model, []).append(_thing(_stand(row["at"], 4.0), rng.randf_range(-PI, PI), shape[1], shape[2], float(row.get("lift", 1.0))))
			"rack":
				var yaw := deg_to_rad(float(row.get("yaw_deg", 0.0)))
				var foot := _stand(row["at"], 4.0)
				racks.append(_thing(foot, yaw, RACK_SCALE, 2.5, 0.0))
				var rack := Transform3D(Basis(Vector3.UP, yaw), foot)
				for place in HAT_PLACES:
					hats.append(_thing(rack * place, rng.randf_range(-PI, PI), 1.0, 0.3, float(row.get("lift", 1.0))))
			"dust":
				_seams.append({"line": _line(park, row), "down": Vector3.DOWN})
			"wall":
				var seam := _wall(row["at"], float(row["side"]), float(row["height"]))
				if not seam.is_empty():
					_seams.append(seam)
	return {"tins": tins, "hats": hats, "racks": racks, "props": props}


# Reads one model that is still to be read. False once all are.
func _read_next(placed: Dictionary) -> bool:
	var meshes: Dictionary = placed.get_or_add("meshes", {})
	for wanted: String in ["rack", "tin", "hat"] + (placed["props"] as Dictionary).keys():
		if meshes.has(wanted):
			continue
		match wanted:
			"rack":
				meshes[wanted] = _mesh(RACK)
			"tin":
				meshes[wanted] = _mesh(TIN)
			"hat":
				meshes[wanted] = _hat_mesh((meshes["rack"] as Mesh).surface_get_material(0))
			_:
				meshes[wanted] = _mesh(PROPS[wanted][0])
		return true
	return false


func _draw(placed: Dictionary) -> void:
	_built = true
	var tins: Array = placed["tins"]
	var hats: Array = placed["hats"]
	var props: Dictionary = placed["props"]
	var meshes: Dictionary = placed["meshes"]
	_batch("Racks", meshes["rack"], placed["racks"])
	var views := [_batch("Tins", meshes["tin"], tins), _batch("Hats", meshes["hat"], hats)]
	loose.assign(tins + hats)
	for model: String in props:
		views.append(_batch(model.capitalize(), meshes[model], props[model]))
		loose.append_array(props[model])
	kicks.reduced_motion = MotionPrefs.reduced_motion
	kicks.index(loose, func(_thing: Dictionary) -> bool: return true, views.filter(func(view): return view != null))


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
# ground there, and the way down that face, which leans where the wall is sloped. No wall within
# WALL_REACH_M, no seam.
func _wall(at: Vector2, side: float, height: float) -> Dictionary:
	var high: Variant = _face(at, side, height)
	if high == null:
		return {}
	var low: Variant = _face(at, side, height * 0.5)
	var down := Vector3.DOWN
	# A thing standing before the wall would tip the way down level; only a real slope counts.
	if low != null and (low - high).normalized().y < -0.5:
		down = (low - high).normalized()
	var on: Vector3 = high + Vector3.LEFT * side * 0.3
	return {"line": PackedVector3Array([on + Vector3.FORWARD * WALL_SEAM_M, on + Vector3.BACK * WALL_SEAM_M]), "down": down}


func _face(at: Vector2, side: float, up: float) -> Variant:
	var from: Vector3 = ctx.terrain.ground_callable(ctx.terrain.stage).call(at.x, at.y, up)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.RIGHT * side * WALL_REACH_M)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return null if hit.is_empty() else hit["position"]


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


# The hard hat the rack model wears, a dome, a brim and the ridge over the top, in the rack's paint.
static func _hat_mesh(paint: Material) -> ArrayMesh:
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
	var moved := nearest(ball, ctx.player.state.velocity)
	for id in moved:
		var tip := Vector3(rng.randf_range(-TURN_RAD, TURN_RAD), rng.randf_range(0.4, 1.0) * TIP_RAD, rng.randf_range(-PI, PI))
		kicks.hop(id, height * float(loose[id]["lift"]), tip)
	for seam in _seams:
		_shed(seam, ball, blow, rng)
	# After the seams, so a full pool drops old grit and never these.
	for id in moved:
		var height_m := float(loose[id]["height"])
		_puff(kicks.base_of(id).origin + Vector3.UP * FOOT_UP * height_m, FOOT_WIDE * height_m, FOOT_TALL * height_m, 0.0, FOOT_S)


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


func _grow_pool() -> void:
	if _puff_mesh == null:
		_puff_mesh = QuadMesh.new()
		_puff_mesh.size = Vector2(2.6, 2.6)
		_puff_paint = ShaderMaterial.new()
		_puff_paint.shader = DUST_SHADER
	for i in range(_puffs.size(), mini(_puffs.size() + DUST_PER_FRAME, DUST_POOL)):
		var puff := MeshInstance3D.new()
		puff.name = "Grit%d" % i
		puff.mesh = _puff_mesh
		puff.material_override = _puff_paint
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		puff.visible = false
		add_child(puff)
		puff.set_instance_shader_parameter("seed", float(i) * 0.173)
		puff.set_instance_shader_parameter("cloud_tint", DUST_TINT)
		puff.set_instance_shader_parameter("alpha_scale", DUST_ALPHA)
		_puffs.append(puff)


# Grit comes out of a seam here and there along it, more on the first blow than the second.
func _shed(seam: Dictionary, ball: Vector3, blow: int, rng: RandomNumberGenerator) -> void:
	var line: PackedVector3Array = seam["line"]
	if line.size() < 2 or Geometry3D.get_closest_point_to_segment(ball, line[0], line[1]).distance_to(ball) > DUST_REACH_M:
		return
	var step := GRIT_STEP_M * (1.0 if blow == 1 else 2.0) * (2.0 if MotionPrefs.reduced_motion else 1.0)
	var down: Vector3 = seam["down"]
	for i in maxi(1, int(line[0].distance_to(line[1]) / step)):
		# Anywhere on the seam, so streaks bunch and leave gaps.
		var at := line[0].lerp(line[1], rng.randf())
		var wide := rng.randf_range(0.04, 0.14)
		var tall := rng.randf_range(0.35, 1.1)
		var late := rng.randf_range(0.0, 0.18)
		_puff(at, wide, tall, late, GRIT_S * rng.randf_range(0.7, 1.0), down, GRIT_TINT, GRIT_ALPHA)


# A puff in place, or, given the way `down` a face, a streak of grit that runs that way.
func _puff(at: Vector3, wide: float, tall: float, late: float, life: float, down := Vector3.ZERO, tint := DUST_TINT, alpha := DUST_ALPHA) -> void:
	var puff := _puffs[_next_puff]
	_next_puff = (_next_puff + 1) % _puffs.size()
	_live = _live.filter(func(live: Dictionary) -> bool: return live["puff"] != puff)
	puff.set_instance_shader_parameter("cloud_tint", tint)
	puff.set_instance_shader_parameter("alpha_scale", alpha)
	_live.append({"puff": puff, "t": -late, "life": life, "at": at, "wide": wide, "tall": tall, "down": down})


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
		# A streak hangs below where it came out and runs on down; a burst sits where it was made.
		var down: Vector3 = grit["down"]
		if down != Vector3.ZERO:
			at += down * (GRIT_MPS * t + 0.5 * GRIT_FALL_MPS2 * t * t) + Vector3.DOWN * tall
		puff.transform = Transform3D(Basis.from_scale(Vector3(float(grit["wide"]) * (1.0 + share), tall, float(grit["wide"]))), at)
		puff.set_instance_shader_parameter("progress", share)
		puff.visible = true

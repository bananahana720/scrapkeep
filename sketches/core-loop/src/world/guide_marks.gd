extends Node3D

# Wayfinding marks people made for launchers and zip cables. Nothing is drawn in the air:
# - flight(): paint around the mouth and where the launcher throws you
# - mouth_ring() / landing(): terrain-conformed old paint, rutted where wheels ran through
# - cable(): weathered steel hooded work lamps clipped along the cable + arrival bell bumper
# Pick per-world look from WORLD_LOOKS (zero map-name switches).

const LandingShader := preload("res://src/world/guide_landing.gdshader")
const LampShader := preload("res://src/world/guide_lamp.gdshader")
const BumperShader := preload("res://src/world/guide_bumper.gdshader")
const BumperThinShader := preload("res://src/world/guide_bumper_fade.gdshader")
const LampThinShader := preload("res://src/world/guide_lamp_fade.gdshader")
const LampFade := preload("res://src/world/lamp_fade.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const ShackleShader := preload("res://src/world/guide_shackle.gdshader")
const ShackleThinShader := preload("res://src/world/guide_shackle_fade.gdshader")
const MouthRingShader := preload("res://src/world/guide_mouth_ring.gdshader")

# Per-world existing PBR texture prefixes (no upward presentation-layer imports).
const WORLD_PBR := {
	1: {"prefix": "res://assets/textures/pbr/nb3_w1_sluice_iron", "tile": 3.4, "normal": 0.90, "rough": 0.72, "metal": 0.42},
	2: {"prefix": "res://assets/textures/pbr/nb3_w2_quarry_iron", "tile": 2.4, "normal": 0.92, "rough": 0.78, "metal": 0.44},
	3: {"prefix": "res://assets/textures/pbr/nb3_w3_aerial_deck", "tile": 3.2, "normal": 0.88, "rough": 0.68, "metal": 0.38},
}
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")

const FINISH_WORLD := {
	"sluice": 1,
	"bore": 2,
	"wind": 3,
}

# Paint and lamp colours of each world.
const WORLD_LOOKS := {
	1: {"chalk": Color("d9d0b6"), "scuff": Color("2a221c"), "lamp_bulb": Color("f2bc64"), "lamp_steel": Color("33322e")},
	2: {"chalk": Color("cfd2cd"), "scuff": Color("16191c"), "lamp_bulb": Color("f4a64a"), "lamp_steel": Color("26292b")},
	3: {
		"chalk": Color("efe4c4"),
		"scuff": Color("2a221c"),
		"lamp_bulb": Color("ffd27d"),
		"lamp_steel": Color("2d3439"),
		"plain_iron": Color("7a7a74"),
		"cache_iron": Color("68696a"),
	},
}

const LAMP_SPACING_M := 8.5
const LAMP_MAX_COUNT := 26
const LAMP_IDLE := 0.62
# An arrow stands upright over the hoop and points the way the cable runs. Whoever comes from the side sees all of it, whoever
# comes along the cable sees only its edge. In the hoop's radius: how long it is, and how high its middle is over the hoop's.
const VANE_LONG := 1.5
const VANE_UP := 1.72
const VANE_THICK := 0.03
# Its half outline, from the tip to the tail, on a length of 1. The pale face lies within the dark plate.
const VANE_PLATE: Array[Vector2] = [Vector2(0.5, 0.0), Vector2(0.1, 0.27), Vector2(0.1, 0.12), Vector2(-0.3, 0.12), Vector2(-0.42, 0.24), Vector2(-0.56, 0.24), Vector2(-0.44, 0.0)]
const VANE_FACE: Array[Vector2] = [Vector2(0.43, 0.0), Vector2(0.14, 0.195), Vector2(0.14, 0.08), Vector2(-0.32, 0.08), Vector2(-0.44, 0.2), Vector2(-0.49, 0.2), Vector2(-0.39, 0.0)]
# A ball that comes from the wrong side is called: how fast the lamps brighten, how long they stay so, and how much.
const CALL_S := 0.2
const CALLED_S := 2.5
const CALL_PEAK := 2.5
const VANE_LIT := 1.2
const LANDING_SEGS := 36
const LANDING_RINGS := 5
const LANDING_LIFT_M := 0.08
const MOUTH_RING_LIFT_M := 0.07
const PLATFORM_SNAP_M := 2.5
# A target this far over the terrain is a drop: the ball comes down on the ground under it.
const DROP_ONTO_M := 6.0
const RAISED_RAY_UP_M := 1.0
const RAISED_RAY_DOWN_M := 1.5
const RING_RAY_MARGIN_M := 1.5
const SURFACE_RAY_TRIES := 6
const VIEW_END_M := 220.0
const SHACKLE_R_M := 0.82

var ground: Callable = Callable()
var world_id := 1
var clock := 0.0

var _lamp_mats: Array[ShaderMaterial] = []
var _lamp_mesh: ArrayMesh
var _bumper_mesh: ArrayMesh
var _bumper_mat: ShaderMaterial
# Paint laid on a deck the terrain does not know of, checked against it once physics can answer.
var _raised: Array[Dictionary] = []


static func world_for_spec(spec: Dictionary, fallback_world := 1) -> int:
	var finish := String(spec.get("finish", ""))
	if FINISH_WORLD.has(finish):
		return int(FINISH_WORLD[finish])
	return clampi(fallback_world, 1, 3)


func setup(ground_ref: Callable, initial_world := 1) -> void:
	name = "GuideMarks"
	ground = ground_ref
	world_id = clampi(initial_world, 1, 3)
	_lamp_mats.clear()
	_raised.clear()
	clock = 0.0
	_lamp_mesh = _make_work_lamp_mesh()
	_bumper_mesh = _make_arrival_bumper_mesh()
	_bumper_mat = _make_bumper_material()


func _look(for_world: int) -> Dictionary:
	return WORLD_LOOKS.get(clampi(for_world, 1, 3), WORLD_LOOKS[1])


func flight(id: String, mouth: Vector3, ride, target: Vector3, radius: float, spec := {}) -> Node3D:
	var w_id := world_for_spec(spec, world_id)
	var holder := Node3D.new()
	holder.name = id + "_ArcGuide"
	var way: Vector3 = ride.velocity_at(float(ride.flight))
	var run := Vector2(way.x, way.z).normalized()
	var land_radius := maxf(3.2, radius * 1.1)
	holder.add_child(landing(id, target, land_radius, w_id, run))
	holder.add_child(_mouth_ring(id, mouth, maxf(radius * 1.12, 3.0), w_id, run))
	add_child(holder)
	return holder


func _mouth_ring(id: String, mouth: Vector3, radius: float, w_id: int, run := Vector2.DOWN) -> MeshInstance3D:
	var node := _painted(Vector2(mouth.x, mouth.z), radius, MOUTH_RING_LIFT_M, mouth.y, w_id, run, 0.6)
	node.name = id + "_MouthMark"
	return node


func landing(id: String, target: Vector3, radius := 3.8, for_world := -1, run := Vector2.DOWN) -> MeshInstance3D:
	var w_id := world_id if for_world < 0 else clampi(for_world, 1, 3)
	var node := _painted(Vector2(target.x, target.z), radius, LANDING_LIFT_M, target.y, w_id, run, 0.9)
	node.name = "LandingMark_" + id
	if _on_deck(target.x, target.z, target.y):
		_raised.append({"node": node, "at": target, "radius": radius, "lift_m": LANDING_LIFT_M})
	return node


func _on_deck(x: float, z: float, y: float) -> bool:
	var under := _sample_y(x, z, y)
	return y - under > DROP_ONTO_M or under - y > PLATFORM_SNAP_M


# Where no static deck answers, the launch ends in the air and there is nothing to paint.
# Where a deck answers, conform every ring point once onto the static surface under it (base = centre hit).
func _physics_process(_delta: float) -> void:
	if _raised.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for row in _raised:
		var node: MeshInstance3D = row["node"]
		var at: Vector3 = row["at"]
		if not is_instance_valid(node):
			continue
		var centre := _static_surface_y(space, at.x, at.z, at.y + RAISED_RAY_UP_M, at.y - RAISED_RAY_DOWN_M, at.y)
		node.visible = bool(centre["hit"])
		if node.visible:
			node.mesh = _conformed_raised_disc(space, Vector2(at.x, at.z), float(row["radius"]), float(row["lift_m"]), float(centre["y"]))
	_raised.clear()


static func _static_surface_y(space: PhysicsDirectSpaceState3D, x: float, z: float, from_y: float, to_y: float, fallback_y: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, to_y, z), 1)
	for _try in SURFACE_RAY_TRIES:
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			return {"hit": false, "y": fallback_y}
		var col: Variant = hit.get("collider")
		if col is RigidBody3D or col is AnimatableBody3D:
			ray.exclude = ray.exclude + [hit["rid"]]
			continue
		return {"hit": true, "y": float((hit["position"] as Vector3).y)}
	return {"hit": false, "y": fallback_y}


# Old paint on the ground; `run` is the way wheels cross it.
func _painted(centre: Vector2, radius: float, lift_m: float, fallback_y: float, w_id: int, run: Vector2,
		opacity: float) -> MeshInstance3D:
	var look := _look(w_id)
	var node := MeshInstance3D.new()
	node.mesh = _conformed_disc_mesh(centre, radius, lift_m, fallback_y)
	var mat := ShaderMaterial.new()
	mat.shader = LandingShader
	mat.set_shader_parameter("chalk_color", look["chalk"])
	mat.set_shader_parameter("scuff_color", look["scuff"])
	mat.set_shader_parameter("run_dir", run)
	mat.set_shader_parameter("opacity", opacity)
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(node, VIEW_END_M)
	return node


func cable(id: String, from: Vector3, to: Vector3, spec := {}) -> Node3D:
	var span := from.distance_to(to)
	if span < LAMP_SPACING_M:
		return null
	var w_id := world_for_spec(spec, world_id)
	var look := _look(w_id)
	var holder := Node3D.new()
	holder.name = id + "_CableRunway"
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.96 else Vector3.RIGHT
	var basis := Basis.looking_at(dir, up)
	var count := clampi(int(span / LAMP_SPACING_M), 2, LAMP_MAX_COUNT)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _lamp_mesh
	mm.instance_count = count - 1
	var places: Array[Transform3D] = []
	var shares: PackedFloat32Array = []
	for i in range(1, count):
		var u := float(i) / float(count)
		var pos := from.lerp(to, u)
		places.append(Transform3D(basis, pos))
		shares.append(u)
		mm.set_instance_transform(i - 1, places[-1])
		mm.set_instance_custom_data(i - 1, Color(u, 0.0, 0.0, 1.0))
	var mat := ShaderMaterial.new()
	mat.shader = LampShader
	mat.set_shader_parameter("steel_color", look["lamp_steel"])
	mat.set_shader_parameter("bulb_base", look["lamp_bulb"])
	mat.set_shader_parameter("run_phase", 0.0)
	mat.set_shader_parameter("pulse_amp", 0.55 if FlashGuard.on else 1.0)
	mat.set_shader_parameter("emit_peak", FlashGuard.info(2.6) if FlashGuard.on else 2.6)
	mat.set_shader_parameter("emit_idle", LAMP_IDLE)
	var thin := mat.duplicate() as ShaderMaterial
	thin.shader = LampThinShader
	mat.set_meta(HoopFade.TWIN, thin)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "CableWorkLamps"
	holder.set_meta("lamps", mat)
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(mmi, VIEW_END_M)
	LampFade.attach_lamps(mmi, places, shares)
	holder.add_child(mmi)
	# What hangs from above has no room over it.
	if spec.has("radius") and not spec.get("hung", false):
		var vane := _vane(from, to, float(spec["radius"]), look)
		holder.add_child(vane)
		holder.set_meta("vane", vane.mesh.surface_get_material(1))
		HoopFade.attach_beam(vane, VANE_LONG * 0.25 * float(spec["radius"]), Vector3.RIGHT * 0.01)
	_lamp_mats.append(mat)
	# Physical arrival bell bumper fitting where the flat ring used to float.
	var bumper := MeshInstance3D.new()
	bumper.name = "CableArrivalFitting"
	bumper.mesh = _bumper_mesh
	bumper.material_override = _bumper_mat
	bumper.position = to
	var b_up := Vector3.UP if absf(dir.y) < 0.96 else Vector3.RIGHT
	bumper.basis = Basis.looking_at(-dir, b_up)
	bumper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_part(bumper, VIEW_END_M)
	holder.add_child(bumper)
	add_child(holder)
	return holder


func _vane(from: Vector3, to: Vector3, radius: float, look: Dictionary) -> MeshInstance3D:
	var plate := StandardMaterial3D.new()
	plate.albedo_color = look["lamp_steel"]
	plate.roughness = 0.7
	var face := StandardMaterial3D.new()
	face.albedo_color = look["chalk"]
	face.roughness = 0.8
	face.emission_enabled = true
	face.emission = look["lamp_bulb"]
	face.emission_energy_multiplier = 0.0
	var long := VANE_LONG * radius
	var mesh := ArrayMesh.new()
	_add_sheet(mesh, VANE_PLATE, long, VANE_THICK * long, plate)
	_add_sheet(mesh, VANE_FACE, long, VANE_THICK * long * 1.5, face)
	var view := MeshInstance3D.new()
	view.name = "WayVane"
	view.mesh = mesh
	view.position = from + Vector3.UP * VANE_UP * radius
	# Its length lies along the model's x axis.
	view.basis = Basis.looking_at(Vector3(to.x - from.x, 0.0, to.z - from.z)) * Basis(Vector3.UP, PI * 0.5)
	_range_part(view, VIEW_END_M)
	return view


# A flat sheet stood on edge: both sides and the rim. `half` is the upper half of its outline.
static func _add_sheet(mesh: ArrayMesh, half: Array[Vector2], long: float, thick: float, paint: Material) -> void:
	var outline := PackedVector2Array()
	for p in half:
		var _more := outline.append(p * long)
	for i in range(half.size() - 2, 0, -1):
		var _more := outline.append(Vector2(half[i].x, -half[i].y) * long)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inside := Geometry2D.triangulate_polygon(outline)
	for side: float in [1.0, -1.0]:
		st.set_normal(Vector3.BACK * side)
		for i in range(0, inside.size(), 3):
			for k: int in [0, 2, 1] if (_turns_left(outline, inside, i) == (side > 0.0)) else [0, 1, 2]:
				var p := outline[inside[i + k]]
				st.add_vertex(Vector3(p.x, p.y, thick * 0.5 * side))
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		st.set_normal(Vector3(b.y - a.y, a.x - b.x, 0.0).normalized() * (1.0 if Geometry2D.is_polygon_clockwise(outline) == false else -1.0))
		var corners := [Vector3(a.x, a.y, thick * 0.5), Vector3(a.x, a.y, -thick * 0.5), Vector3(b.x, b.y, -thick * 0.5), Vector3(b.x, b.y, thick * 0.5)]
		var order := [0, 2, 1, 0, 3, 2]
		if Geometry2D.is_polygon_clockwise(outline):
			order.reverse()
		for k: int in order:
			st.add_vertex(corners[k])
	st.set_material(paint)
	var _done := st.commit(mesh)


static func _turns_left(outline: PackedVector2Array, inside: PackedInt32Array, i: int) -> bool:
	var a := outline[inside[i]]
	return (outline[inside[i + 1]] - a).cross(outline[inside[i + 2]] - a) > 0.0


# Brightens the running lamps and the arrow while a ball comes from the wrong side, and for a moment after.
func call_in(holder: Node3D, wrong: bool, delta: float) -> void:
	var left: float = CALLED_S if wrong else maxf(0.0, holder.get_meta("called_s", 0.0) - delta)
	var was: float = holder.get_meta("call", 0.0)
	var now := move_toward(was, float(left > 0.0), delta / CALL_S)
	holder.set_meta("called_s", left)
	if now == was:
		return
	holder.set_meta("call", now)
	var mat: ShaderMaterial = holder.get_meta("lamps")
	_set_both(mat, "called", now * (1.0 if FlashGuard.on else CALL_PEAK))
	if holder.has_meta("vane"):
		(holder.get_meta("vane") as StandardMaterial3D).emission_energy_multiplier = now * (0.5 if FlashGuard.on else VANE_LIT)


# The bell at the end of the cable whose marks `holder` has. Null without marks.
static func bell_of(holder: Node3D) -> MeshInstance3D:
	return holder.get_node_or_null(^"CableArrivalFitting") as MeshInstance3D if holder != null else null


# The lamps of a cable that stands still are out. Those of a running one chase each other to its far end.
func stand_still(holder: Node3D, still: bool) -> void:
	if holder == null:
		return
	var mat: ShaderMaterial = holder.get_meta("lamps")
	if still:
		_lamp_mats.erase(mat)
		_set_both(mat, "pulse_amp", 0.0)
	elif not _lamp_mats.has(mat):
		_lamp_mats.append(mat)
	_set_both(mat, "emit_idle", 0.0 if still else LAMP_IDLE)


# A paint and the twin it wears while it thins.
static func _set_both(mat: ShaderMaterial, field: StringName, value: float) -> void:
	mat.set_shader_parameter(field, value)
	(mat.get_meta(HoopFade.TWIN) as ShaderMaterial).set_shader_parameter(field, value)


# Only the cable lamps and their bell move.
func update(_ball_pos: Vector3, _camera: Camera3D, delta: float) -> void:
	var calm := MotionPrefs.reduced_motion
	if not calm and delta > 0.0:
		clock += delta
	var pulse_rate := 0.38 if not FlashGuard.on else 0.28
	var run_phase := fposmod(clock * pulse_rate, 1.0)
	for mat: ShaderMaterial in _lamp_mats + [_bumper_mat]:
		if is_instance_valid(mat):
			_set_both(mat, "run_phase", run_phase)
			_set_both(mat, "pulse_amp", 0.0 if calm else (0.55 if FlashGuard.on else 1.0))


static func mix_f(a: float, b: float, t: float) -> float:
	return a + (b - a) * t


func _sample_y(x: float, z: float, fallback_y: float) -> float:
	if ground.is_valid():
		return float((ground.call(x, z, 0.0) as Vector3).y)
	return fallback_y


func _conformed_disc_mesh(centre: Vector2, radius: float, lift_m: float, fallback_y: float) -> ArrayMesh:
	var rings: Array = []
	var seat_on_platform := _on_deck(centre.x, centre.y, fallback_y)
	for ri in range(LANDING_RINGS + 1):
		var frac := float(ri) / float(LANDING_RINGS)
		var rr := radius * frac
		var ring: PackedVector3Array = []
		ring.resize(LANDING_SEGS + 1)
		for si in range(LANDING_SEGS + 1):
			var a := TAU * float(si) / float(LANDING_SEGS)
			var wx := centre.x + cos(a) * rr
			var wz := centre.y + sin(a) * rr
			var wy := (fallback_y if seat_on_platform else _sample_y(wx, wz, fallback_y)) + lift_m
			ring[si] = Vector3(wx, wy, wz)
		rings.append(ring)
	return _disc_mesh_from_rings(rings)


func _conformed_raised_disc(space: PhysicsDirectSpaceState3D, centre: Vector2, radius: float, lift_m: float, centre_y: float) -> ArrayMesh:
	var rings: Array = []
	var from_y := centre_y + RING_RAY_MARGIN_M
	var to_y := centre_y - RING_RAY_MARGIN_M
	for ri in range(LANDING_RINGS + 1):
		var frac := float(ri) / float(LANDING_RINGS)
		var rr := radius * frac
		var ring: PackedVector3Array = []
		ring.resize(LANDING_SEGS + 1)
		if ri == 0:
			ring.fill(Vector3(centre.x, centre_y + lift_m, centre.y))
		else:
			var ys := PackedFloat32Array()
			ys.resize(LANDING_SEGS)
			var hits: Array[bool] = []
			hits.resize(LANDING_SEGS)
			var xs := PackedFloat32Array()
			xs.resize(LANDING_SEGS)
			var zs := PackedFloat32Array()
			zs.resize(LANDING_SEGS)
			for si in LANDING_SEGS:
				var a := TAU * float(si) / float(LANDING_SEGS)
				var wx := centre.x + cos(a) * rr
				var wz := centre.y + sin(a) * rr
				xs[si] = wx
				zs[si] = wz
				var hit := _static_surface_y(space, wx, wz, from_y, to_y, centre_y)
				hits[si] = bool(hit["hit"])
				ys[si] = float(hit["y"])
			_fill_ring_misses(ys, hits, centre_y)
			for si in LANDING_SEGS:
				ring[si] = Vector3(xs[si], ys[si] + lift_m, zs[si])
			ring[LANDING_SEGS] = Vector3(ring[0].x, ring[0].y, ring[0].z)
		rings.append(ring)
	return _disc_mesh_from_rings(rings)


# Across a missing arc, blend evenly by steps along the ring from the hit at one end to the other.
# Only one hit uses that height; zero hits fall back to centre_y.
static func _fill_ring_misses(ys: PackedFloat32Array, hits: Array[bool], centre_y: float) -> void:
	var n := ys.size()
	var hit_count := 0
	var only_y := centre_y
	for i in n:
		if hits[i]:
			hit_count += 1
			only_y = ys[i]
	if hit_count == n:
		return
	if hit_count == 0:
		for i in n:
			ys[i] = centre_y
		return
	if hit_count == 1:
		for i in n:
			ys[i] = only_y
		return
	for i in n:
		if hits[i]:
			continue
		var d_back := 1
		while not hits[(i - d_back + n) % n]:
			d_back += 1
		var d_fwd := 1
		while not hits[(i + d_fwd) % n]:
			d_fwd += 1
		var y_back := ys[(i - d_back + n) % n]
		var y_fwd := ys[(i + d_fwd) % n]
		ys[i] = lerpf(y_back, y_fwd, float(d_back) / float(d_back + d_fwd))


static func _disc_mesh_from_rings(rings: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in LANDING_RINGS:
		var r0: PackedVector3Array = rings[ri]
		var r1: PackedVector3Array = rings[ri + 1]
		var v0 := float(ri) / float(LANDING_RINGS)
		var v1 := float(ri + 1) / float(LANDING_RINGS)
		for si in LANDING_SEGS:
			var u0 := float(si) / float(LANDING_SEGS)
			var u1 := float(si + 1) / float(LANDING_SEGS)
			var p00 := r0[si]
			var p01 := r0[si + 1]
			var p10 := r1[si]
			var p11 := r1[si + 1]
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p01)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p00)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p11)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p10)
	return st.commit()


# Small hooded work lamp clipped to a zip cable (r=0 steel body, r=1 hanging lantern globe).
# Bulb hangs clearly beneath the flared shade so the runway chase reads from behind AND ahead.
static func _make_work_lamp_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel_col := Color(0.0, 0.0, 0.0, 1.0)
	var bulb_col := Color(1.0, 0.0, 0.0, 1.0)
	# Top cable saddle clamp.
	_add_box(st, Vector3(0.0, 0.14, 0.0), Vector3(0.30, 0.24, 0.44), steel_col)
	# Drop stem below the cable.
	_add_box(st, Vector3(0.0, -0.06, 0.0), Vector3(0.14, 0.22, 0.16), steel_col)
	# Flared protective steel shade hood sitting above the bulb.
	_add_cyl(st, Vector3(0.0, -0.19, 0.0), 0.34, 0.15, 0.14, 10, 0.0, steel_col)
	# Warm hanging glass lantern globe visible from 360 degrees (including from behind at takeoff).
	_add_cyl(st, Vector3(0.0, -0.37, 0.0), 0.14, 0.21, 0.24, 10, 0.0, bulb_col)
	_add_cyl(st, Vector3(0.0, -0.53, 0.0), 0.05, 0.14, 0.10, 8, 0.0, bulb_col)
	# Protective bottom guard cap rim.
	_add_cyl(st, Vector3(0.0, -0.59, 0.0), 0.07, 0.09, 0.04, 8, 0.0, steel_col)
	return st.commit()


# Arrival bell bumper / end-stop fitting replacing the flat floating ring.
static func _make_arrival_bumper_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Palette.CHARCOAL.lerp(Palette.STEEL, 0.25)
	var copper := Palette.COPPER
	var amber := Palette.AMBER
	var dark := Palette.CHARCOAL.darkened(0.32)
	_add_cyl(st, Vector3(0.0, 0.0, -0.22), 0.24, 0.32, 0.38, 10, PI * 0.5, dark)
	_add_cyl(st, Vector3(0.0, 0.0, 0.0), 0.58, 0.46, 0.24, 12, PI * 0.5, steel)
	_add_cyl(st, Vector3(0.0, 0.0, 0.16), 0.64, 0.60, 0.12, 12, PI * 0.5, copper)
	_add_cyl(st, Vector3(0.0, 0.0, 0.26), 0.34, 0.28, 0.10, 10, PI * 0.5, amber)
	return st.commit()


static func _make_bumper_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = BumperShader
	mat.set_shader_parameter("run_phase", 0.0)
	mat.set_shader_parameter("pulse_amp", 0.55 if FlashGuard.on else 1.0)
	var thin := mat.duplicate() as ShaderMaterial
	thin.shader = BumperThinShader
	mat.set_meta(HoopFade.TWIN, thin)
	return mat


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var corners := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z),
	]
	var faces := [
		[4, 5, 6, 7, Vector3.BACK], [1, 0, 3, 2, Vector3.FORWARD],
		[5, 1, 2, 6, Vector3.RIGHT], [0, 4, 7, 3, Vector3.LEFT],
		[7, 6, 2, 3, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN],
	]
	for f in faces:
		var n: Vector3 = f[4]
		for idx in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(corners[idx])


static func _add_cyl(st: SurfaceTool, center: Vector3, r0: float, r1: float, length: float, segs: int, rot_x: float, col: Color) -> void:
	var basis := Basis(Vector3.RIGHT, rot_x)
	var h := length * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := center + basis * Vector3(cos(a0) * r0, -h, sin(a0) * r0)
		var p01 := center + basis * Vector3(cos(a1) * r0, -h, sin(a1) * r0)
		var p10 := center + basis * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var p11 := center + basis * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var n := (p01 - p00).cross(p10 - p00).normalized()
		for v in [p00, p01, p11, p00, p11, p10]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(v)
	var c0 := center + basis * Vector3(0.0, -h, 0.0)
	var c1 := center + basis * Vector3(0.0, h, 0.0)
	var n0 := basis * Vector3.DOWN
	var n1 := basis * Vector3.UP
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + basis * Vector3(cos(a0) * r0, -h, sin(a0) * r0)
		var b1 := center + basis * Vector3(cos(a1) * r0, -h, sin(a1) * r0)
		var t0 := center + basis * Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var t1 := center + basis * Vector3(cos(a1) * r1, h, sin(a1) * r1)
		for v in [c0, b1, b0]:
			st.set_normal(n0)
			st.set_color(col)
			st.add_vertex(v)
		for v in [c1, t0, t1]:
			st.set_normal(n1)
			st.set_color(col)
			st.add_vertex(v)


static func make_world_pbr_material(for_world: int, tint: Color, metallic: float, roughness: float, tile_m := 0.0) -> StandardMaterial3D:
	var cfg: Dictionary = WORLD_PBR.get(clampi(for_world, 1, 3), WORLD_PBR[1])
	var prefix := String(cfg["prefix"])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.metallic = metallic
	mat.roughness = roughness
	mat.uv1_triplanar = true
	var t_m := float(cfg["tile"]) if tile_m <= 0.0 else tile_m
	mat.uv1_scale = Vector3.ONE / t_m
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var alb := load(prefix + "_albedo.png") as Texture2D if ResourceLoader.exists(prefix + "_albedo.png") else null
	if alb != null:
		mat.albedo_texture = alb
	var nrm := load(prefix + "_normal.png") as Texture2D if ResourceLoader.exists(prefix + "_normal.png") else null
	if nrm != null:
		mat.normal_enabled = true
		mat.normal_texture = nrm
		mat.normal_scale = float(cfg["normal"])
	var rgh := load(prefix + "_roughness.png") as Texture2D if ResourceLoader.exists(prefix + "_roughness.png") else null
	if rgh != null:
		mat.roughness_texture = rgh
	return mat


static func make_mouth_ring_material(for_world: int, radius := 3.5) -> ShaderMaterial:
	var cfg: Dictionary = WORLD_PBR.get(clampi(for_world, 1, 3), WORLD_PBR[1])
	var prefix := String(cfg["prefix"])
	var mat := ShaderMaterial.new()
	mat.shader = MouthRingShader
	mat.set_shader_parameter("paint_tint", Palette.AMBER)
	mat.set_shader_parameter("glow_color", Palette.AMBER.lightened(0.18))
	mat.set_shader_parameter("tile_metres", float(cfg["tile"]))
	mat.set_shader_parameter("metallic_val", float(cfg["metal"]))
	mat.set_shader_parameter("roughness_val", float(cfg["rough"]))
	mat.set_shader_parameter("normal_strength", float(cfg["normal"]))
	mat.set_shader_parameter("glow_energy", FlashGuard.info(1.65) if FlashGuard.on else 1.65)
	mat.set_shader_parameter("ring_radius", radius)
	var alb := load(prefix + "_albedo.png") as Texture2D if ResourceLoader.exists(prefix + "_albedo.png") else null
	if alb != null:
		mat.set_shader_parameter("albedo_tex", alb)
	var nrm := load(prefix + "_normal.png") as Texture2D if ResourceLoader.exists(prefix + "_normal.png") else null
	if nrm != null:
		mat.set_shader_parameter("normal_tex", nrm)
	var rgh := load(prefix + "_roughness.png") as Texture2D if ResourceLoader.exists(prefix + "_roughness.png") else null
	if rgh != null:
		mat.set_shader_parameter("rough_tex", rgh)
	return mat


static func _range_part(node: GeometryInstance3D, end_m: float) -> void:
	node.visibility_range_end = end_m
	node.visibility_range_end_margin = 20.0


# Single smooth forged steel shackle / eye with thin inlaid mint enamel line (COLOR.r=1 enamel, 0 steel).
# Shared by every hook point in contraptions.gd (launchers, cables, valves, cracked/sealed walls).
static func make_shackle_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = ShackleShader
	mat.set_shader_parameter("emit_dim", FlashGuard.info(0.72) if FlashGuard.on else 0.72)
	mat.set_shader_parameter("emit_bright", FlashGuard.info(2.65) if FlashGuard.on else 2.65)
	return mat


# For a shackle that stands still and thins as one piece (HoopFade).
static func make_thinning_shackle_material() -> ShaderMaterial:
	var mat := make_shackle_material()
	mat.set_shader_parameter("cuts", false)
	var thin := mat.duplicate() as ShaderMaterial
	thin.shader = ShackleThinShader
	mat.set_meta(HoopFade.TWIN, thin)
	return mat


static func shackle_mesh(major_r := SHACKLE_R_M, minor_r := 0.13, major_segs := 28, minor_segs := 14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steel := Color(0.0, 0.0, 0.0, 1.0)
	var enamel := Color(1.0, 0.0, 0.0, 1.0)
	# Smooth forged bow torus spanning 290 degrees across the top/sides, open slightly at bottom pin ears.
	var span_start := -PI * 0.31
	var span_end := PI * 1.31
	for i in major_segs:
		var t0 := float(i) / float(major_segs)
		var t1 := float(i + 1) / float(major_segs)
		var a0 := mix_f(span_start, span_end, t0)
		var a1 := mix_f(span_start, span_end, t1)
		var c0 := Vector3(cos(a0) * major_r, sin(a0) * major_r, 0.0)
		var c1 := Vector3(cos(a1) * major_r, sin(a1) * major_r, 0.0)
		var r0_dir := Vector3(cos(a0), sin(a0), 0.0)
		var r1_dir := Vector3(cos(a1), sin(a1), 0.0)
		for j in minor_segs:
			var b0 := TAU * float(j) / float(minor_segs)
			var b1 := TAU * float(j + 1) / float(minor_segs)
			var off00 := r0_dir * (cos(b0) * minor_r) + Vector3.BACK * (sin(b0) * minor_r)
			var off01 := r0_dir * (cos(b1) * minor_r) + Vector3.BACK * (sin(b1) * minor_r)
			var off10 := r1_dir * (cos(b0) * minor_r) + Vector3.BACK * (sin(b0) * minor_r)
			var off11 := r1_dir * (cos(b1) * minor_r) + Vector3.BACK * (sin(b1) * minor_r)
			# Thin inlaid mint enamel groove along outer crest (cos(b) > 0.72).
			var mid_b := (b0 + b1) * 0.5
			var is_enamel := cos(mid_b) > 0.70 or cos(mid_b) < -0.78
			var col := enamel if is_enamel else steel
			for quad_v in [
				[c0 + off00, off00.normalized()], [c1 + off10, off10.normalized()], [c1 + off11, off11.normalized()],
				[c0 + off00, off00.normalized()], [c1 + off11, off11.normalized()], [c0 + off01, off01.normalized()],
			]:
				st.set_normal(quad_v[1])
				st.set_color(col)
				st.add_vertex(quad_v[0])
	# Forged cross-pin closing the bottom of the shackle bow horizontally along X + ear bosses.
	var pin_y := sin(span_start) * major_r
	var pin_half_x := cos(span_start) * major_r
	_add_cyl_x(st, Vector3(0.0, pin_y, 0.0), minor_r * 0.88, pin_half_x * 2.55, 12, steel)
	for side in [-1.0, 1.0]:
		_add_cyl(st, Vector3(pin_half_x * side, pin_y, 0.0), minor_r * 1.38, minor_r * 1.38, minor_r * 2.3, 12, PI * 0.5, steel)
	return st.commit()


static func _add_cyl_x(st: SurfaceTool, center: Vector3, radius: float, length: float, segs: int, col: Color) -> void:
	var h := length * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p00 := center + Vector3(-h, cos(a0) * radius, sin(a0) * radius)
		var p01 := center + Vector3(-h, cos(a1) * radius, sin(a1) * radius)
		var p10 := center + Vector3(h, cos(a0) * radius, sin(a0) * radius)
		var p11 := center + Vector3(h, cos(a1) * radius, sin(a1) * radius)
		var n := (p01 - p00).cross(p10 - p00).normalized()
		for v in [p00, p01, p11, p00, p11, p10]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(v)
	var c0 := center + Vector3(-h, 0.0, 0.0)
	var c1 := center + Vector3(h, 0.0, 0.0)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var b0 := center + Vector3(-h, cos(a0) * radius, sin(a0) * radius)
		var b1 := center + Vector3(-h, cos(a1) * radius, sin(a1) * radius)
		var t0 := center + Vector3(h, cos(a0) * radius, sin(a0) * radius)
		var t1 := center + Vector3(h, cos(a1) * radius, sin(a1) * radius)
		for v in [c0, b1, b0]:
			st.set_normal(Vector3.LEFT)
			st.set_color(col)
			st.add_vertex(v)
		for v in [c1, t0, t1]:
			st.set_normal(Vector3.RIGHT)
			st.set_color(col)
			st.add_vertex(v)

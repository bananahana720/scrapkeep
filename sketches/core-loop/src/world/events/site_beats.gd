extends Node3D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const BREAK_DUST_SHADER := preload("res://assets/shaders/break_dust.gdshader")
const COUNT := 24
const ROCK_CLOUD_COUNT := 6
const SETTLE_S := 1.5
const WATER := ["flood_rising", "sluice_siren", "drain_gurgle"]
const STORM := ["lightning_charge", "lightning_mark"]
const ROCK := ["ground_slump", "cave_in_crumble", "crust_crack", "trestle_groan", "impact_incoming"]

static var _rock_mesh_fn: Callable = Callable()
static var _cloud_mat: ShaderMaterial = null

var _director
var _active := {}


static func set_rock_mesh_fn(fn: Callable) -> void:
	_rock_mesh_fn = fn


static func reset_for_tests() -> void:
	_rock_mesh_fn = Callable()
	_cloud_mat = null


func setup(director) -> void:
	_director = director
	director.site_changed.connect(_change)
	set_process(false)


func release() -> void:
	if _director != null:
		_director.site_changed.disconnect(_change)
		_director = null
	for id in _active.keys():
		_remove(id)


func _remove(id: String) -> void:
	if _active.has(id):
		var cue: Dictionary = _active[id]
		for mi in cue.get("clouds", []):
			if is_instance_valid(mi):
				(mi as MeshInstance3D).material_override = null
		cue.spray.free()
		_active.erase(id)
	set_process(not _active.is_empty())


func _change(action: String, state: Dictionary, at: Vector3) -> void:
	var id: String = state.row.id
	if action == "end":
		_remove(id)
	elif action == "land":
		_active[id].landed = true
	else:
		var form: String = state.row.telegraph.form
		var tint := Color("ffac51")
		if form in WATER:
			tint = Color("8beade")
		elif form in STORM:
			tint = Color("c3caff")
		elif form in ROCK:
			tint = Color("d69b66")
		var spray := _make_spray(tint, form)
		var clouds: Array = []
		if form in ROCK:
			clouds = _make_rock_clouds(spray, id)
		spray.position = at
		spray.rotation.y = TAU * float(posmod(hash([_director.rng.seed, id]), 360)) / 360.0
		add_child(spray)
		_active[id] = {"spray": spray, "state": state, "form": form, "landed": false,
			"start": _director.stage_time, "clouds": clouds}
		set_process(true)
	refresh()


static func _make_spray(tint: Color, form: String) -> MultiMeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.emission_enabled = true
	mat.emission = tint
	var mesh: ArrayMesh
	if form in ROCK:
		mat.vertex_color_use_as_albedo = true
		mat.albedo_color = tint.lerp(Color.WHITE, 0.55)
		mat.roughness = 0.92
		mesh = _rock_mesh()
	elif form in WATER:
		mat.roughness = 0.25
		mesh = _drop_mesh()
	elif form in STORM:
		mat.roughness = 0.2
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh = _streak_mesh()
	else:
		mesh = _default_mesh()
	mesh.surface_set_material(0, mat)
	var spray := MultiMeshInstance3D.new()
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.multimesh = MultiMesh.new()
	spray.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	spray.multimesh.mesh = mesh
	spray.multimesh.instance_count = COUNT
	return spray


static func _make_rock_clouds(parent: MultiMeshInstance3D, id: String) -> Array:
	if _cloud_mat == null:
		_cloud_mat = ShaderMaterial.new()
		_cloud_mat.shader = BREAK_DUST_SHADER
	var quad := _cloud_quad_mesh()
	var holder := Node3D.new()
	holder.name = "RockCloud"
	parent.add_child(holder)
	var puffs: Array = []
	var h := float(posmod(hash(id), 1000)) / 1000.0
	for i in ROCK_CLOUD_COUNT:
		var mi := MeshInstance3D.new()
		mi.name = "Cloud_%d" % i
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.mesh = quad
		mi.material_override = _cloud_mat
		mi.set_instance_shader_parameter("cloud_tint", Color(0.68, 0.60, 0.50))
		mi.set_instance_shader_parameter("seed", fposmod(h + i * 0.37, 1.0))
		mi.set_instance_shader_parameter("alpha_scale", 0.55)
		mi.set_instance_shader_parameter("progress", 0.0)
		holder.add_child(mi)
		puffs.append(mi)
	return puffs


static func _rock_mesh() -> ArrayMesh:
	if _rock_mesh_fn.is_valid():
		var m: Variant = _rock_mesh_fn.call("masonry")
		if m is ArrayMesh:
			return (m as ArrayMesh).duplicate() as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [
		Vector3(-0.20, -0.15, -0.16), Vector3(0.20, -0.15, -0.14),
		Vector3(0.18, -0.15, 0.17), Vector3(-0.19, -0.15, 0.15),
		Vector3(-0.10, 0.16, -0.08), Vector3(0.14, 0.12, -0.12),
		Vector3(0.10, 0.17, 0.10), Vector3(-0.16, 0.08, 0.06),
	]
	var tris := [
		[0, 2, 1], [0, 3, 2],
		[4, 5, 6], [4, 6, 7],
		[0, 1, 5], [0, 5, 4],
		[1, 2, 6], [1, 6, 5],
		[2, 3, 7], [2, 7, 6],
		[3, 0, 4], [3, 4, 7],
	]
	st.set_color(Color("9a8f7c"))
	for tri in tris:
		var a: Vector3 = pts[tri[0]]
		var b: Vector3 = pts[tri[1]]
		var c: Vector3 = pts[tri[2]]
		var n := (c - a).cross(b - a).normalized()
		st.set_normal(n)
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
	return st.commit()


static func _drop_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 6
	var apex := Vector3(0.0, 0.72, 0.0)
	var base_c := Vector3(0.0, -0.28, 0.0)
	var r := 0.22
	var mid_y := -0.10
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0) * r, mid_y, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, mid_y, sin(a1) * r)
		var n := (p1 - apex).cross(p0 - apex).normalized()
		st.set_normal(n)
		st.add_vertex(apex)
		st.add_vertex(p1)
		st.add_vertex(p0)
		var bn := (p0 - base_c).cross(p1 - base_c).normalized()
		st.set_normal(bn)
		st.add_vertex(base_c)
		st.add_vertex(p0)
		st.add_vertex(p1)
	return st.commit()


static func _streak_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, 1.0, 0.0)
	var bot := Vector3(0.0, -0.5, 0.0)
	var l := Vector3(-0.14, 0.05, 0.0)
	var r := Vector3(0.14, 0.05, 0.0)
	st.set_normal(Vector3.BACK)
	st.add_vertex(top); st.add_vertex(r); st.add_vertex(l)
	st.add_vertex(bot); st.add_vertex(l); st.add_vertex(r)
	return st.commit()


static func _default_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.0, 0.65, 0.0)
	var base := [
		Vector3(-0.16, -0.25, -0.16), Vector3(0.16, -0.25, -0.16),
		Vector3(0.16, -0.25, 0.16), Vector3(-0.16, -0.25, 0.16),
	]
	for i in 4:
		var p0: Vector3 = base[i]
		var p1: Vector3 = base[(i + 1) % 4]
		var n := (p1 - top).cross(p0 - top).normalized()
		st.set_normal(n)
		st.add_vertex(top); st.add_vertex(p1); st.add_vertex(p0)
	return st.commit()


static func _cloud_quad_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 1.4
	st.set_normal(Vector3.BACK)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(Vector3(-h, -h, 0.0))
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(Vector3(h, -h, 0.0))
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(Vector3(h, h, 0.0))
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(Vector3(-h, -h, 0.0))
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(Vector3(h, h, 0.0))
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(Vector3(-h, h, 0.0))
	return st.commit()


func _process(_delta: float) -> void:
	refresh()


func refresh() -> void:
	for id in _active.keys():
		var cue: Dictionary = _active[id]
		var state: Dictionary = cue.state
		var age := float(state.live_elapsed_s)
		if cue.landed and age >= SETTLE_S:
			_remove(id)
			continue
		var spray: MultiMeshInstance3D = cue.spray
		spray.visible = not state.holding
		if not spray.visible:
			continue
		var span := maxf(0.001, float(state.due_s) - float(cue.start))
		var progress := clampf((_director.stage_time - cue.start) / span, 0.0, 1.0)
		# Three swells tighten towards the actual musical downbeat.
		var beat := 0.5 - 0.5 * cos(TAU * (2.0 * progress + progress * progress))
		var power := 0.3 + progress * 0.25 + beat * 0.45
		if MotionPrefs.reduced_motion:
			power = 0.55
		if cue.landed:
			power = (0.8 if MotionPrefs.reduced_motion else 1.5) * (1.0 - age / SETTLE_S)
		var mat := spray.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
		var scale := 0.55 if cue.form in ROCK else 2.0
		mat.emission_energy_multiplier = FlashGuard.spike(0.3 * scale, power * scale)
		var clock := 0.0 if MotionPrefs.reduced_motion else float(_director.stage_time) - float(cue.start)
		_scatter(spray.multimesh, cue.form, clock, power)
		var clouds: Array = cue.get("clouds", [])
		if not clouds.is_empty():
			_step_clouds(clouds, clock, power, cue.landed, age)


static func _step_clouds(clouds: Array, clock: float, power: float, landed: bool, age: float) -> void:
	var n := clouds.size()
	for i in n:
		var mi := clouds[i] as MeshInstance3D
		if not is_instance_valid(mi):
			continue
		var t := clampf(age / SETTLE_S, 0.0, 1.0) if landed else fposmod(clock * 0.45 + float(i) / float(n), 1.0)
		var a := TAU * float(i) / float(n)
		var r := 2.4 + t * 5.2
		mi.position = Vector3(cos(a) * r, 0.9 + t * 1.4, sin(a) * r)
		var s := lerpf(0.85, 2.1, t) * clampf(power, 0.35, 1.35)
		mi.scale = Vector3.ONE * s
		mi.set_instance_shader_parameter("progress", t)
		mi.set_instance_shader_parameter("alpha_scale", 0.48 if MotionPrefs.reduced_motion else 0.62)


static func _scatter(batch: MultiMesh, form: String, clock: float, power: float) -> void:
	for i in COUNT:
		var a := TAU * i / COUNT
		var out := Vector3(cos(a), 0.0, sin(a))
		var t := fposmod(clock * 0.85 + i * 0.618, 1.0)
		var arc := 4.0 * t * (1.0 - t)
		var pos := out * (2.0 + t * 7.0)
		var size := Vector3(0.32, 1.45, 0.32)
		var tilt := 0.0
		if form in WATER:
			pos.y = arc * 8.0 * power
			size = Vector3(0.45, 1.55, 0.45)
			tilt = atan2(7.0, 32.0 * (1.0 - 2.0 * t) * power)
		elif form in ROCK:
			pos.y = arc * (3.0 + i % 5) * power
			size = Vector3(1.5, 1.2, 1.3)
			tilt = t * TAU
		elif form in STORM:
			pos = out * (1.0 - t) * 7.0 + Vector3.UP * t * 18.0 * power
			size = Vector3(0.55, 1.9, 0.55)
			tilt = -0.4
		else:
			pos = out * (4.0 + i % 3) + Vector3.UP * (1.0 - t) * 12.0 * power
		var basis := Basis(out.cross(Vector3.UP), -tilt).scaled_local(size * maxf(0.001, arc * power))
		batch.set_instance_transform(i, Transform3D(basis, pos + Vector3.UP * 0.6))

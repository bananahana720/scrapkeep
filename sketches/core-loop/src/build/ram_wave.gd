extends Node3D

# A pair's wave: a broken ring of low crests that runs out from a hit along the ground, stands for a
# moment at the edge of what it reaches, and sinks. Pale over a dark foot, so it holds against bright
# ground, red danger marks and shade alike. It touches nothing: whoever starts it deals the hits.

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const CRESTS := 28
const GAP := 0.2
const POOL := 4
const START_M := 0.9
const RUN_M_PER_S := 20.0
const STAND_S := 0.2
const RISE_SHARE := 0.2
const HEIGHT_M := 0.75
# A wave twice as wide stands nearly twice as high.
const HEIGHT_PER_M := 0.14
const FULL_M := 6.0
const DEPTH := 0.8
const FOOT := 0.34
const STILL_HEIGHT := 0.6
# How far the ground under a crest may lie from the height of the hit, for each metre outwards.
const SLOPE := 0.8
const STEP_M := 1.6

static var _mesh: ArrayMesh
static var _materials: Array[Material] = []

var _terrain
var _waves: Array[Dictionary] = []
var _next := 0


static func _reset() -> void:
	_mesh = null
	_materials.clear()


static func warm_views() -> Array[Node3D]:
	var view := _view()
	view.multimesh.visible_instance_count = 1
	view.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
	var out: Array[Node3D] = [view]
	return out


func setup(terrain) -> void:
	name = "RamWaves"
	_terrain = terrain
	for i in POOL:
		var view := _view()
		view.top_level = true
		view.visible = false
		add_child(view)
		_waves.append({"view": view, "age": 0.0, "at": Vector3.ZERO, "radius": 0.0, "on": false})
	set_process(false)


# `at` is the hit; the crests stop at `radius`.
func start(at: Vector3, radius: float) -> void:
	if _waves.is_empty():
		return
	var wave := _waves[_next]
	_next = (_next + 1) % _waves.size()
	wave.merge({"age": 0.0, "at": at, "radius": radius, "on": true}, true)
	_lay(wave)
	wave["view"].visible = true
	set_process(true)


# The radius each running wave has reached, oldest place in the pool first.
func reaches() -> Array:
	return _waves.filter(func(wave): return wave["on"]).map(func(wave): return _reach(wave))


func clear() -> void:
	for wave in _waves:
		wave["on"] = false
		wave["view"].visible = false
	set_process(false)


func _process(delta: float) -> void:
	var running := false
	for wave in _waves:
		if not wave["on"]:
			continue
		wave["age"] += delta
		if wave["age"] >= _run_s(wave) + STAND_S:
			wave["on"] = false
			wave["view"].visible = false
			continue
		running = true
		_lay(wave)
	set_process(running)


static func _run_s(wave: Dictionary) -> float:
	return float(wave["radius"]) / RUN_M_PER_S


static func _reach(wave: Dictionary) -> float:
	if MotionPrefs.reduced_motion:
		return wave["radius"]
	var run := clampf(float(wave["age"]) / _run_s(wave), 0.0, 1.0)
	return lerpf(minf(START_M, wave["radius"]), wave["radius"], 1.0 - (1.0 - run) * (1.0 - run))


static func _height(wave: Dictionary) -> float:
	var full := HEIGHT_M + maxf(0.0, float(wave["radius"]) - FULL_M) * HEIGHT_PER_M
	if MotionPrefs.reduced_motion:
		return full * STILL_HEIGHT
	var run_s := _run_s(wave)
	var up := smoothstep(0.0, run_s * RISE_SHARE, float(wave["age"]))
	var down := smoothstep(run_s, run_s + STAND_S, float(wave["age"]))
	return full * lerpf(0.35, 1.0, up) * (1.0 - down)


func _lay(wave: Dictionary) -> void:
	var at: Vector3 = wave["at"]
	var reach := _reach(wave)
	var height := maxf(_height(wave), 0.01)
	var width := TAU * reach / CRESTS * (1.0 - GAP)
	var crests: MultiMesh = wave["view"].multimesh
	var slack := STEP_M + reach * SLOPE
	for i in CRESTS:
		var turn := TAU * i / CRESTS
		var out := Vector3(sin(turn), 0.0, cos(turn))
		var spot := at + out * reach
		if _terrain != null:
			spot.y = clampf(_terrain.height(spot.x, spot.z), at.y - slack, at.y + slack)
		# Every other crest stands lower: a churned edge, not a hoop.
		var tall := height * (1.0 if i % 2 == 0 else 0.72)
		crests.set_instance_transform(i, Transform3D(Basis(Vector3(out.z, 0.0, -out.x) * width, Vector3.UP * tall, out * DEPTH), spot))


static func _view() -> MultiMeshInstance3D:
	if _mesh == null:
		_mesh = _crest()
		_materials = [Palette.solid(Palette.LEDGER_CREAM, 0.7), Palette.solid(Palette.CHARCOAL)]
		for i in _materials.size():
			_mesh.surface_set_material(i, _materials[i])
	var crests := MultiMesh.new()
	crests.transform_format = MultiMesh.TRANSFORM_3D
	crests.mesh = _mesh
	crests.instance_count = CRESTS
	var view := MultiMeshInstance3D.new()
	view.multimesh = crests
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# One crest, a unit wide, high and deep, leaning outwards (+z): the pale blade, then its dark foot.
static func _crest() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_prism(mesh, PackedVector2Array([Vector2(-0.32, FOOT), Vector2(0.3, 1.0), Vector2(0.44, 0.94), Vector2(0.26, FOOT)]), 0.5)
	_prism(mesh, PackedVector2Array([Vector2(-0.6, -0.3), Vector2(-0.36, FOOT), Vector2(0.32, FOOT), Vector2(0.5, -0.3)]), 0.56)
	return mesh


# A convex profile of (z, y) points drawn out along x.
static func _prism(mesh: ArrayMesh, profile: PackedVector2Array, half_width: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var middle := Vector2.ZERO
	for p in profile:
		middle += p / profile.size()
	var faces: Array = []
	for i in profile.size():
		var a := profile[i]
		var b := profile[(i + 1) % profile.size()]
		faces.append([Vector3(-half_width, a.y, a.x), Vector3(-half_width, b.y, b.x), Vector3(half_width, b.y, b.x), Vector3(half_width, a.y, a.x)])
	for side: float in [-half_width, half_width]:
		var cap: Array = []
		for p in profile:
			cap.append(Vector3(side, p.y, p.x))
		faces.append(cap)
	var inside := Vector3(0.0, middle.y, middle.x)
	for face: Array in faces:
		var normal: Vector3 = (face[2] - face[0]).cross(face[1] - face[0])
		if normal.dot(face[0] - inside) < 0.0:
			face.reverse()
		for i in range(1, face.size() - 1):
			for v: Vector3 in [face[0], face[i], face[i + 1]]:
				st.add_vertex(v)
	st.generate_normals()
	st.commit(mesh)

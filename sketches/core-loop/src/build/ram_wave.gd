extends Node3D

# A pair's wave: the ground swells up round a hit and the swell runs out in a closed ring, highest as it
# leaves and flat where it ends. It is broken earth with a thin pale lip over a dark front, so it holds
# against bright ground, red danger marks and shade alike. It touches nothing: whoever starts it deals the hits.

const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const PIECES := 64
# How much lower than the highest a piece may stand.
const RAGGED := 0.3
const POOL := 4
const START_M := 0.9
const RUN_M_PER_S := 17.0
const SINK_S := 0.12
const RISE_SHARE := 0.15
# Of the height it leaves with, what is left at its edge.
const EDGE_SHARE := 0.4
const HEIGHT_M := 0.65
const HEIGHT_PER_M := 0.09
const FULL_M := 6.0
const DEPTH := 1.7
const STILL_HEIGHT := 0.5
# How far the ground under the ring may lie from the height of the hit, for each metre outwards.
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


# `at` is the hit; the ring ends at `radius`.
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
		if wave["age"] >= _run_s(wave) + SINK_S:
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
	var run := float(wave["age"]) / _run_s(wave)
	var up := lerpf(0.4, 1.0, smoothstep(0.0, RISE_SHARE, run))
	var left := lerpf(1.0, EDGE_SHARE, clampf(run, 0.0, 1.0))
	return full * up * left * (1.0 - smoothstep(0.0, SINK_S, float(wave["age"]) - _run_s(wave)))


func _lay(wave: Dictionary) -> void:
	var at: Vector3 = wave["at"]
	var reach := _reach(wave)
	var height := maxf(_height(wave), 0.01)
	var pieces: MultiMesh = wave["view"].multimesh
	var slack := STEP_M + reach * SLOPE
	var from := _on_ground(at, reach, 0, slack)
	for i in PIECES:
		var to := _on_ground(at, reach, i + 1, slack)
		var out := Vector3.RIGHT.rotated(Vector3.UP, -TAU * (i + 0.5) / PIECES)
		pieces.set_instance_transform(i, Transform3D(Basis(from - to, Vector3.UP * height * _share(i), out * DEPTH), (from + to) * 0.5))
		from = to


static func _share(i: int) -> float:
	return 1.0 - RAGGED * fposmod(sin(i * 12.9898) * 43758.5453, 1.0)


func _on_ground(at: Vector3, reach: float, i: int, slack: float) -> Vector3:
	var spot := at + Vector3.RIGHT.rotated(Vector3.UP, -TAU * i / PIECES) * reach
	if _terrain != null:
		spot.y = clampf(_terrain.height(spot.x, spot.z), at.y - slack, at.y + slack)
	return spot


static func _view() -> MultiMeshInstance3D:
	if _mesh == null:
		_mesh = _swell()
		_materials = [Palette.solid(Palette.LEDGER_CREAM, 0.8), Palette.solid(Palette.SANDSTONE), Palette.solid(Palette.RUST.darkened(0.6))]
		for i in _materials.size():
			_mesh.surface_set_material(i, _materials[i])
	var pieces := MultiMesh.new()
	pieces.transform_format = MultiMesh.TRANSFORM_3D
	pieces.mesh = _mesh
	pieces.instance_count = PIECES
	var view := MultiMeshInstance3D.new()
	view.multimesh = pieces
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


# One piece, a unit wide, high and deep, leaning outwards (+z): the lip, the back behind it, the dark front.
static func _swell() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_prism(mesh, PackedVector2Array([Vector2(-0.06, 0.84), Vector2(0.12, 1.0), Vector2(0.28, 0.98), Vector2(0.35, 0.84), Vector2(0.16, 0.76)]))
	_prism(mesh, PackedVector2Array([Vector2(-1.0, -0.3), Vector2(-0.94, 0.0), Vector2(-0.5, 0.5), Vector2(-0.04, 0.88), Vector2(0.24, 0.84), Vector2(0.2, -0.3)]))
	_prism(mesh, PackedVector2Array([Vector2(0.18, -0.3), Vector2(0.2, 0.8), Vector2(0.32, 0.86), Vector2(0.52, 0.3), Vector2(0.66, -0.3)]))
	return mesh


# A convex profile of (z, y) points drawn out along x.
static func _prism(mesh: ArrayMesh, profile: PackedVector2Array) -> void:
	var half_width := 0.55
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

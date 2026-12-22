extends Node3D

# Grey shapes at true size for a live hall, until its models are in. Three colours carry the meaning, each with its own
# mark: what breaks is orange with a cross (the destructible rows' own tint), what moves is teal with arrows that travel
# the way it carries you, and the way out is yellow with a chevron.

const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const SHELL := Color("8b8f8e")
const STILL := Color("6d7170")
const MOVES := Color("35b8a6")
const WAY_OUT := Color("f2cf3a")
const STEAM := Color("eef2ee")
const WARN_STEAM := Color("ff5a3c")

# A part of the runner that comes between the lens and the ball thins out. It stays thin until it is a little further
# off than where it began, so a passing blade never flickers.
const COVER_M := 1.0
const UNCOVER_M := 1.8
const COVER_ALPHA := 0.12

const BELT := """shader_type spatial;
render_mode cull_disabled, diffuse_lambert;
uniform vec3 body : source_color;
uniform vec3 mark : source_color;
uniform float speed = 0.0;
uniform float run = 1.0;
void fragment() {
	// UV is metres along the wall and metres up it.
	float lean = abs(fract(UV.y / 3.0) - 0.5) * 3.0;
	float along = fract((UV.x - TIME * speed * run + lean) / 8.0);
	float arrow = speed > 0.0 ? step(along, 0.28) : 0.0;
	ALBEDO = mix(body, mark, arrow);
	EMISSION = ALBEDO * 0.35;
	ROUGHNESS = 0.85;
}"""

var _row := {}
var _jet
var _steam: MeshInstance3D
var _runner: Node3D
var _covers: Array[MeshInstance3D] = []
var _solid := {}
var _thin := {}
var _ball := Vector3.INF
var _belt_shader: Shader


func build(row: Dictionary, jet) -> void:
	_row = row
	_jet = jet
	for part: Dictionary in row.shell:
		_box(self, _vec(part.at), _vec(part.size), WAY_OUT if part.get("way_out", false) else SHELL)
	var turbine: Dictionary = row.turbine
	_runner = Node3D.new()
	add_child(_runner)
	_runner.position = Vector3(float(turbine.at[0]), 0.0, float(turbine.at[1]))
	_covers.append(_drum(float(turbine.shaft_m), float(turbine.shaft_height_m), float(turbine.floor_m), STILL))
	var across := float(turbine.across_m)
	var tall := float(turbine.height_m)
	var low := float(turbine.floor_m)
	_covers.append(_drum(across * 0.62, tall, low, STILL))
	for k in int(turbine.blades):
		var hub := Node3D.new()
		_runner.add_child(hub)
		hub.rotation.y = TAU * float(k) / float(turbine.blades)
		_covers.append(_box(hub, Vector3(across * 0.4, low + tall * 0.5, 0.0), Vector3(across * 0.2, tall, 0.5), MOVES))
	for part in _covers:
		_solid[part] = part.material_override
		_thin[part] = _thinned(part.material_override)
	_steam = _box(self, jet.box.get_center(), jet.box.size, STEAM)
	_steam.visible = false


# Draws moving or still surfaces ({faces, uvs, speed_mps}) and gives back their nodes.
func show_strips(strips: Array[Dictionary]) -> Array[Node3D]:
	var belts: Array[Node3D] = []
	if _belt_shader == null:
		_belt_shader = Shader.new()
		_belt_shader.code = BELT
	for strip: Dictionary in strips:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		var faces: PackedVector3Array = strip.faces
		var normals := PackedVector3Array()
		for i in range(0, faces.size(), 3):
			var n := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
			normals.append_array([n, n, n])
		arrays[Mesh.ARRAY_VERTEX] = faces
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = strip.uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var speed := float(strip.speed_mps)
		var mat := ShaderMaterial.new()
		mat.shader = _belt_shader
		mat.set_shader_parameter("body", STILL if speed <= 0.0 else MOVES.darkened(0.55 - speed * 0.012))
		mat.set_shader_parameter("mark", MOVES.lightened(0.35))
		mat.set_shader_parameter("speed", speed)
		mat.set_shader_parameter("run", 0.0 if MotionPrefs.reduced_motion else 1.0)
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.material_override = mat
		add_child(view)
		belts.append(view)
	return belts


func show_plate(plate: Node3D, size: Vector3) -> void:
	_box(plate, Vector3.ZERO, size, MOVES)


func follow(ball: Vector3) -> void:
	_ball = ball


# Thins every part of the runner that stands between the lens and the ball and gives back how many do.
func clear_sight(lens: Vector3, ball: Vector3) -> int:
	var thin := 0
	for part in _covers:
		var here := part.global_transform.affine_inverse()
		var margin := UNCOVER_M if part.material_override == _thin[part] else COVER_M
		var covering := part.mesh.get_aabb().grow(margin).intersects_segment(here * lens, here * ball) != null
		part.material_override = _thin[part] if covering else _solid[part]
		thin += int(covering)
	return thin


func _process(delta: float) -> void:
	if not MotionPrefs.reduced_motion:
		_runner.rotation.y -= float(_row.turbine.spin_rad_s) * delta
	var camera := get_viewport().get_camera_3d()
	if camera != null and _ball.is_finite():
		clear_sight(camera.global_position, _ball)
	var phase: String = _jet.phase()
	_steam.visible = phase != _jet.IDLE
	if not _steam.visible:
		return
	# The whistle fills a thin red line across the lane; the blast is the whole white box.
	var warn: bool = phase == _jet.WARN
	var filled: float = maxf(_jet.pressure(), 0.05)
	_steam.scale = Vector3(filled, 0.06, 0.25) if warn else Vector3.ONE
	var at: Vector3 = _jet.box.get_center()
	_steam.position = Vector3(at.x, at.y * (0.08 if warn else 1.0), at.z)
	var mat: StandardMaterial3D = _steam.material_override
	mat.albedo_color = WARN_STEAM if warn else Color(STEAM, 0.7)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED if warn else BaseMaterial3D.TRANSPARENCY_ALPHA


static func _thinned(mat: StandardMaterial3D) -> StandardMaterial3D:
	var thin: StandardMaterial3D = mat.duplicate()
	thin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	thin.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	thin.albedo_color.a = COVER_ALPHA
	return thin


func _drum(across: float, height: float, floor_m: float, tint: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = across * 0.5
	mesh.bottom_radius = across * 0.5
	mesh.height = height
	return _part(_runner, mesh, Vector3(0.0, floor_m + height * 0.5, 0.0), tint)


func _box(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _part(parent, mesh, at, tint)


func _part(parent: Node3D, mesh: Mesh, at: Vector3, tint: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.9
	# The hall has no lamps yet, so every part is lit a little from inside, the coloured ones more.
	mat.emission_enabled = true
	mat.emission = tint * (0.45 if tint == WAY_OUT or tint == MOVES else 0.2)
	view.material_override = mat
	parent.add_child(view)
	view.position = at
	return view


static func _vec(v: Array) -> Vector3:
	return Vector3(float(v[0]), float(v[1]), float(v[2]))

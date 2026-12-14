extends Node3D

const Harpoon := preload("res://src/movement/harpoon.gd")
const Augments := preload("res://src/movement/augments.gd")
const HarpoonPhysicsRig := preload("res://src/presentation/harpoon_physics_rig.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")

const HIDE_MARGIN := 3.0
const OPEN_TIME := 0.42
const BITE_TIME := 0.1
const JAW_STROKE := 1.16
const RIM_RADIUS := 2.68
const FIELD_SCALE := 0.41
const FIELD_OPEN_TIME := 0.16
const AIM_GRACE := 0.12

var _terrain
var _rows: Node
var _in_stage := false
var _faces: Array[Socket] = []
var _field: Socket
var _aim_left := 0.0
var _jaw: ArrayMesh
var _lens: ArrayMesh
var _glow: QuadMesh
var _lit: StandardMaterial3D
var _idle: StandardMaterial3D


class Socket extends Node3D:
	var mount: Node3D
	var offset: Transform3D
	var rest: Transform3D
	var jaws: Array[MeshInstance3D] = []
	var lens: MeshInstance3D
	var glow: MeshInstance3D
	var ready_to_catch := false
	var travel := 0.0

	func piece(label: String, shape: Mesh, finish: Material) -> MeshInstance3D:
		var part := MeshInstance3D.new()
		part.name = label
		part.mesh = shape
		part.material_override = finish
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
		return part

	func follow_mount() -> void:
		place(mount.global_transform * offset)

	func place(placement: Transform3D) -> void:
		if rest != placement:
			rest = placement
			pose()

	func pose() -> void:
		var spread := smoothstep(0.0, 1.0, travel)
		var twist := Basis(Vector3.BACK, deg_to_rad(-32.0) * (1.0 - spread))
		global_transform = rest * Transform3D(twist, Vector3.ZERO)
		for index in jaws.size():
			var hand := 1.0 if index == 0 else -1.0
			jaws[index].position = Vector3(hand * JAW_STROKE * spread, 0.0, 0.24 * spread)


func setup(terrain, events) -> void:
	name = "GrappleSockets"
	_terrain = terrain
	events.stage_entered.connect(_enter_stage)
	events.stage_content_cleared.connect(_clear)


func _clear(_reason: String) -> void:
	_in_stage = false
	if is_instance_valid(_rows):
		_rows.child_entered_tree.disconnect(_add_mount)
		_rows.child_exiting_tree.disconnect(_remove_mount)
	_rows = null
	for face in _faces:
		face.free()
	_faces.clear()
	_drop_field()


func _enter_stage(stage: int, _retry: bool) -> void:
	_clear("stage")
	_in_stage = true
	_rows = _terrain.park_rows(stage)
	if _rows == null:
		return
	_rows.child_entered_tree.connect(_add_mount)
	_rows.child_exiting_tree.connect(_remove_mount)
	for mount in _rows.get_children():
		_add_mount(mount)


func _add_mount(mount: Node) -> void:
	var eye: Dictionary = Harpoon.CABLE_EYES.get(mount.get_meta("park_recipe", ""), {})
	if eye.is_empty() or not mount is Node3D:
		return
	for side in [-1.0, 1.0]:
		var face := _make_face()
		var facing := Basis(Vector3.UP, PI if side < 0.0 else 0.0)
		face.mount = mount
		face.offset = Transform3D(facing, eye.centre + Vector3.BACK * side * eye.hub)
		face.follow_mount()
		_faces.append(face)


func _make_face() -> Socket:
	if _jaw == null:
		_build_hardware()
	var face := Socket.new()
	add_child(face)
	face.lens = face.piece("Lens", _lens, _idle)
	face.glow = face.piece("Glow", _glow, null)
	face.glow.position.z = 0.54
	face.glow.visible = false
	face.jaws = [face.piece("Starboard", _jaw, _idle), face.piece("Port", _jaw, _idle)]
	face.jaws[1].rotation.z = PI
	return face


func _remove_mount(mount: Node) -> void:
	for index in range(_faces.size() - 1, -1, -1):
		if _faces[index].mount == mount:
			_faces[index].free()
			_faces.remove_at(index)


func step(delta: float, state: Dictionary, reach: float, seated_tip: Vector3, fixed_eye: bool) -> void:
	if not _in_stage:
		return
	var ball: Vector3 = state.shown_position
	for face in _faces:
		face.follow_mount()
		var offset := ball - face.global_position
		var margin := HIDE_MARGIN if face.ready_to_catch else 0.0
		var near := offset.length_squared() <= (reach + margin) ** 2 and offset.dot(face.global_basis.z) >= -margin
		var caught := face.global_position.is_equal_approx(seated_tip)
		_step_jaws(face, delta, near or caught, caught, OPEN_TIME)
	_step_field(delta, state, reach, seated_tip, fixed_eye)


func _step_jaws(face: Socket, delta: float, active: bool, caught: bool, opening: float) -> void:
	if active != face.ready_to_catch:
		face.ready_to_catch = active
		face.glow.visible = active
		face.lens.material_override = _lit if active else _idle
		for jaw in face.jaws:
			jaw.material_override = face.lens.material_override
	var goal := 1.0 if active and not caught else 0.0
	if face.travel == goal:
		return
	var advance := delta / (BITE_TIME if caught else opening)
	face.travel = goal if HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion) else move_toward(face.travel, goal, advance)
	face.pose()


func _drop_field() -> void:
	if _field != null:
		_field.free()
		_field = null
	_aim_left = 0.0


func _step_field(delta: float, state: Dictionary, reach: float, seated_tip: Vector3, fixed_eye: bool) -> void:
	var aim: Dictionary = state.aim
	var hooked: bool = state.hooked
	var aim_state := int(aim.get("state", Augments.AIM_NONE))
	var world := aim_state in [Augments.AIM_REACH, Augments.AIM_ASSIST] or Augments.anchor_line(aim.get("body"))
	if hooked:
		world = not state.on_body or Augments.anchor_line(state.anchor_body)
	if fixed_eye or (hooked and not world) or (not hooked and aim.has("socket")):
		_drop_field()
		return
	var point: Vector3 = state.anchor if hooked else aim.get("point", Vector3.ZERO)
	var normal: Vector3 = state.anchor_normal if hooked else aim.get("normal", Vector3.ZERO)
	var ball: Vector3 = state.shown_position
	if hooked and world and normal.is_zero_approx():
		normal = point.direction_to(ball)
	var margin := HIDE_MARGIN if _field != null and _field.visible and point.distance_squared_to(_field.global_position) < 4.0 else 0.0
	if world and not normal.is_zero_approx() and (hooked or point.distance_squared_to(ball) <= (reach + margin) ** 2):
		if _field == null:
			_field = _make_face()
			_field.name = "FieldSocket"
		var facing := Basis.looking_at(-normal, Vector3.UP if absf(normal.y) < 0.99 else Vector3.FORWARD)
		_field.place(Transform3D(facing.scaled(Vector3.ONE * FIELD_SCALE), point))
		_field.visible = true
		_aim_left = AIM_GRACE
	elif _field == null or not _field.visible:
		return
	else:
		_aim_left -= delta
		if aim_state == Augments.AIM_BODY or ball.distance_squared_to(_field.global_position) > (reach + HIDE_MARGIN) ** 2:
			_aim_left = 0.0
	_step_jaws(_field, delta, _aim_left > 0.0, hooked and seated_tip != Vector3.INF, FIELD_OPEN_TIME)
	_field.visible = _aim_left > 0.0 or _field.travel > 0.0


static func lead_over_rim(points: Array[Vector3], normal: Vector3) -> void:
	var tip := points[-1]
	var span := points[0] - tip
	var across := span.slide(normal)
	var radius := RIM_RADIUS + 0.24
	if across.length_squared() <= radius * radius:
		return
	var fraction := radius / across.length()
	var rise := span.dot(normal) * fraction
	if rise >= 0.68:
		return
	var lip := across * fraction + normal * 0.68
	for index in range(1, points.size()):
		points[index] += lip * (float(index) / (points.size() - 1))
	points.append(tip + lip * 0.32 + normal * minf(0.32, 0.68 - rise))
	points.append(tip)


func _build_hardware() -> void:
	_lit = StandardMaterial3D.new()
	_lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_lit.vertex_color_use_as_albedo = true
	_lit.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lit.albedo_color = Color(1.14, 1.14, 1.14)
	_idle = _lit.duplicate()
	_idle.albedo_color = Color(0.51, 0.51, 0.51)
	_jaw = _build_jaw()
	_lens = _build_lens()
	_glow = _build_glow()


static func _build_jaw() -> ArrayMesh:
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ribs := [Vector3(0, 1.27, RIM_RADIUS), Vector3(12, 1.29, RIM_RADIUS), Vector3(18, 1.3, 2.44),
		Vector3(38, 1.36, 2.37), Vector3(54, 1.35, 2.18), Vector3(68, 1.2, 1.86), Vector3(79, 0.93, 1.35)]
	var profile := [Vector2(0.0, -0.37), Vector2(0.0, 0.14), Vector2(0.12, 0.31), Vector2(0.37, 0.31),
		Vector2(0.44, 0.38), Vector2(0.76, 0.38), Vector2(0.91, 0.25), Vector2(1.0, 0.1),
		Vector2(1.0, -0.13), Vector2(1.0, -0.32), Vector2(1.0, -0.58), Vector2(0.0, -0.37)]
	var ink := Palette.CHARCOAL.darkened(0.4)
	var colors := [Palette.VERDIGRIS, ink, Palette.ARC, ink, Palette.RUST, Palette.SODIUM,
		Palette.RUST, ink, Palette.ARC, ink, Palette.CHARCOAL]
	for hand: float in [-1.0, 1.0]:
		var rail := Vector3(0.38, hand * 0.31, -0.31)
		var reach := Vector3.RIGHT * 1.87
		var depth := Vector3.FORWARD * 0.47
		var width := Vector3.DOWN * hand * 0.31
		_quad(shell, rail, rail + reach, rail + reach + depth, rail + depth, Palette.BRASS)
		for edge in [Vector3.ZERO, depth]:
			var corner: Vector3 = rail + edge
			_quad(shell, corner, corner + reach, corner + reach + width, corner + width, Palette.VERDIGRIS)
		for index in range(1, ribs.size()):
			var last := _rib(ribs[index - 1], hand, profile)
			var next := _rib(ribs[index], hand, profile)
			for strip in colors.size():
				var color: Color = colors[strip]
				if index == 2 or index == 5:
					color = ink if strip == 4 else color.darkened(0.24)
				_quad(shell, last[strip], next[strip], next[strip + 1], last[strip + 1], color)
			if index == ribs.size() - 1:
				var centre := next[0].lerp(next[7], 0.5)
				for strip in colors.size():
					_triangle(shell, centre, next[strip], next[strip + 1], Palette.BRASS)
	return shell.commit()


static func _build_lens() -> ArrayMesh:
	var glass := SurfaceTool.new()
	glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := [Vector2(0.99, -0.13), Vector2(0.84, 0.04), Vector2(0.67, 0.05), Vector2(0.42, 0.19)]
	var facets := [Palette.CHARCOAL, Palette.BRASS, Palette.ARC]
	for index in 8:
		var last := _rib(Vector3(index * 45, 0, 1), 1.0, rim)
		var next := _rib(Vector3((index + 1) * 45, 0, 1), 1.0, rim)
		for strip in facets.size():
			_quad(glass, last[strip], next[strip], next[strip + 1], last[strip + 1], facets[strip])
		_triangle(glass, last[-1], next[-1], Vector3.BACK * 0.23, Palette.ICE)
	return glass.commit()


static func _build_glow() -> QuadMesh:
	var fade := Gradient.new()
	fade.set_color(0, Color(Palette.ARC, 1.0))
	fade.set_color(1, Color(Palette.ARC, 0.0))
	fade.add_point(0.5, Color(Palette.ARC, 0.23))
	var light := GradientTexture2D.new()
	light.gradient = fade
	light.fill = GradientTexture2D.FILL_RADIAL
	light.fill_from = Vector2(0.5, 0.5)
	light.fill_to = Vector2(0.5, 0.0)
	light.width = 64
	light.height = 64
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.albedo_texture = light
	material.albedo_color = Color(0.15, 1.0, 0.88, FlashGuard.info(0.7))
	var glow := QuadMesh.new()
	glow.size = Vector2(6.0, 6.0)
	glow.material = material
	return glow


static func _rib(section: Vector3, hand: float, profile: Array) -> PackedVector3Array:
	var axis := Vector3.RIGHT.rotated(Vector3.BACK, deg_to_rad(section.x * hand))
	var points := PackedVector3Array()
	for point: Vector2 in profile:
		points.append(axis * lerpf(section.y, section.z, point.x) + Vector3.BACK * point.y)
	return points


static func _quad(tool: SurfaceTool, first: Vector3, second: Vector3, third: Vector3, fourth: Vector3, color: Color) -> void:
	_triangle(tool, first, second, third, color)
	_triangle(tool, first, third, fourth, color)


static func _triangle(tool: SurfaceTool, first: Vector3, second: Vector3, third: Vector3, color: Color) -> void:
	tool.set_color(color.srgb_to_linear())
	tool.add_vertex(first)
	tool.add_vertex(second)
	tool.add_vertex(third)

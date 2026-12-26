extends Node3D

const Harpoon := preload("res://src/movement/harpoon.gd")
const Augments := preload("res://src/movement/augments.gd")
const HarpoonPhysicsRig := preload("res://src/presentation/harpoon_physics_rig.gd")
const GrappleMark := preload("res://src/presentation/grapple_mark.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const Flora := preload("res://src/world/flora.gd")

const HIDE_MARGIN := 3.0
const OPEN_TIME := 0.42
const BITE_TIME := 0.1
const JAW_STROKE := 1.16
const RIM_RADIUS := 2.68
const AIM_GRACE := 0.12
const SIGNAL_SHOW := 68.0
const SIGNAL_HIDE := 78.0
const SCAN_PERIOD := 0.15
# A socket built into the works is old iron with worn signal arms; only its lens is lit, with a small halo.
const WORKS_IRON := Color("7d6f62")
const WORKS_SIGNAL := Color("a87f34")
const GLOW_M := 6.0
const WORKS_GLOW_M := 1.7

var _terrain
var _rows: Node
var _in_stage := false
var _faces: Array[Socket] = []
var _field: GrappleMark
var _machine: GrappleMark
# Whether there is room for the ring of what the hook would take, whether it may show what is out of reach too, and
# whether it has something to show.
var _ring_room := true
var _ring_beyond := true
var _ring_wanted := false
var _aim_left := 0.0
var _jaw: ArrayMesh
var _lens: ArrayMesh
var _glow: QuadMesh
var _works_glow: QuadMesh
var _lit: StandardMaterial3D
var _idle: StandardMaterial3D
var _works_iron: StandardMaterial3D
var _works_signal: StandardMaterial3D
var _vane: ArrayMesh
# Mounts, and what stands for their posts (a batch, or plants), by instance id: a dropped stage is
# freed piece by piece, so one can go first.
var _pending: Array[int] = []
var _batches: Dictionary[int, AABB] = {}
var _crowns: Dictionary[Vector3, bool] = {}
var _signals: MultiMeshInstance3D
var _scan_left := 0.0
var _last_scan := Vector3.INF
var _clock := 0.0


class Socket extends Node3D:
	var mount: Node3D
	var offset: Transform3D
	var rest: Transform3D
	var jaws: Array[MeshInstance3D] = []
	var vanes: Array[MeshInstance3D] = []
	var lens: MeshInstance3D
	var glow: MeshInstance3D
	var built_in := false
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
	_pending.clear()
	_batches.clear()
	_crowns.clear()
	if _signals != null:
		_signals.free()
		_signals = null
	_scan_left = 0.0
	_clock = 0.0
	_drop_field()
	if _machine != null:
		_machine.free()
		_machine = null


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
	if not mount is Node3D:
		return
	var eye: Dictionary = Harpoon.CABLE_EYES.get(mount.get_meta("park_recipe", ""), {})
	if eye.is_empty():
		_pending.append(mount.get_instance_id())
		return
	for side in [-1.0, 1.0]:
		var face := _make_face()
		var facing := Basis(Vector3.UP, PI if side < 0.0 else 0.0)
		face.mount = mount
		face.built_in = true
		face.glow.mesh = _works_glow
		for jaw in face.jaws:
			jaw.material_override = _works_iron
		for hand: float in [1.0, -1.0]:
			var vane := face.piece("VaneRight" if hand > 0.0 else "VaneLeft", _vane, _works_signal)
			vane.visible = false
			face.vanes.append(vane)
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
	_pending.erase(mount.get_instance_id())
	if mount.has_meta("anchor_posts"):
		for view in mount.get_children():
			_batches.erase(view.get_instance_id())
		_scan_left = 0.0
	for index in range(_faces.size() - 1, -1, -1):
		if _faces[index].mount == mount:
			_faces[index].free()
			_faces.remove_at(index)


func step(delta: float, state: Dictionary, reach: float, seated_tip: Vector3, fixed_eye: bool) -> void:
	if not _in_stage:
		return
	var ball: Vector3 = state.shown_position
	_clock += delta
	_ring_wanted = false
	var still := HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion)
	_step_signals(delta, ball, still)
	for face in _faces:
		face.follow_mount()
		var offset := ball - face.global_position
		var margin := HIDE_MARGIN if face.ready_to_catch else 0.0
		var near := offset.length_squared() <= (reach + margin) ** 2 and offset.dot(face.global_basis.z) >= -margin
		var caught := face.global_position.is_equal_approx(seated_tip)
		_step_jaws(face, delta, near or caught, caught, OPEN_TIME)
		var showing := offset.length_squared() <= (SIGNAL_HIDE if face.vanes[0].visible else SIGNAL_SHOW) ** 2
		var sweep := 0.0 if still else 0.12 * sin(_clock * 2.6)
		for index in face.vanes.size():
			var vane := face.vanes[index]
			var hand := 1.0 if index == 0 else -1.0
			vane.visible = showing
			vane.position = face.jaws[index].position + Vector3(hand * 2.1, 0.0, -0.23)
			var angle := 1.48 * (1.0 - smoothstep(0.0, 1.0, face.travel)) if caught else sweep
			vane.basis = Basis(Vector3.BACK, angle).scaled(Vector3(hand, 1.0, 1.0))
	_step_field(delta, state, reach, seated_tip, fixed_eye)
	_step_machine(delta, state, still)


func _step_signals(delta: float, ball: Vector3, still: bool) -> void:
	if not _pending.is_empty():
		for id in _pending:
			var mount := instance_from_id(id) as Node3D
			if mount == null or not mount.has_meta("anchor_posts"):
				continue
			for child in mount.get_children():
				var view := child as MultiMeshInstance3D
				if view != null and (view.name == &"Posts" or view.name.begins_with("Posts_")):
					# With no screen the renderer keeps neither a batch's box nor its places: every post reads as the first.
					var box := view.get_aabb() if view.get_aabb().has_volume() else view.multimesh.mesh.get_aabb()
					_batches[view.get_instance_id()] = (view.global_transform * box).grow(SIGNAL_HIDE)
				elif child is Flora:
					var tops: PackedVector3Array = child.crowns()
					if tops.is_empty():
						continue
					var box := AABB(tops[0], Vector3.ZERO)
					for top in tops:
						box = box.expand(top)
					_batches[child.get_instance_id()] = box.grow(SIGNAL_HIDE)
		_pending.clear()
		_scan_left = 0.0
	_scan_left -= delta
	if _scan_left <= 0.0 or ball.distance_squared_to(_last_scan) > 100.0:
		_scan_left = SCAN_PERIOD
		_last_scan = ball
		_scan_crowns(ball)
	if _crowns.is_empty():
		return
	var index := 0
	for top in _crowns:
		var toward := ball - top
		var tilt := 0.0 if still else 0.11 * sin(_clock * 2.6 + top.x * 0.4)
		var pose := Basis(Vector3.UP, atan2(toward.x, toward.z)) * Basis(Vector3.BACK, tilt)
		_signals.multimesh.set_instance_transform(index, Transform3D(pose, top))
		index += 1


func _scan_crowns(ball: Vector3) -> void:
	var found: Dictionary[Vector3, bool] = {}
	for id: int in _batches.keys():
		var view := instance_from_id(id) as Node3D
		if view == null:
			_batches.erase(id)
			continue
		if not _batches[id].has_point(ball) or not view.is_visible_in_tree():
			continue
		for top in _tops(view):
			if ball.distance_squared_to(top) <= (SIGNAL_HIDE if _crowns.has(top) else SIGNAL_SHOW) ** 2:
				found[top] = true
	_crowns = found
	if _signals == null:
		if found.is_empty():
			return
		if _lit == null:
			_build_hardware()
		_signals = MultiMeshInstance3D.new()
		_signals.name = "PerchSignals"
		_signals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_signals.material_override = _lit
		_signals.multimesh = MultiMesh.new()
		_signals.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		_signals.multimesh.mesh = _build_signal(true)
		add_child(_signals)
		_signals.global_transform = Transform3D.IDENTITY
	var batch := _signals.multimesh
	if found.size() > batch.instance_count:
		batch.instance_count = maxi(16, found.size() * 2)
	batch.visible_instance_count = found.size()


# The top of each post a batch or a planting still stands for, in world space.
func _tops(view: Node3D) -> PackedVector3Array:
	if view is Flora:
		return view.crowns()
	var batch := view as MultiMeshInstance3D
	var posts := batch.multimesh
	var bounds := posts.mesh.get_aabb()
	var peak := bounds.get_center() + Vector3.UP * bounds.size.y * 0.5
	var placement := batch.global_transform
	var tops := PackedVector3Array()
	for index in posts.instance_count:
		tops.append(placement * (posts.get_instance_transform(index) * peak))
	return tops


func _step_jaws(face: Socket, delta: float, active: bool, caught: bool, opening: float) -> void:
	if active != face.ready_to_catch:
		face.ready_to_catch = active
		face.glow.visible = active
		face.lens.material_override = _lit if active else _idle
		if not face.built_in:
			for jaw in face.jaws:
				jaw.material_override = face.lens.material_override
	var goal := 1.0 if active and not caught else 0.0
	if face.travel == goal:
		return
	var advance := delta / (BITE_TIME if caught else opening)
	face.travel = goal if HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion) else move_toward(face.travel, goal, advance)
	face.pose()


# The ring that shows what the hook would take. `room` is whether there is room for it, `beyond` whether it may also
# show what a longer rope would take. One that holds always stays.
func ring_room(room: bool, beyond: bool) -> void:
	_ring_room = room
	_ring_beyond = beyond


func ring_wanted() -> bool:
	return _ring_wanted


func ring_up() -> bool:
	return not holding() and [_field, _machine].any(func(ring): return ring != null and ring.visible)


func _may_ring(far: bool) -> bool:
	_ring_wanted = _ring_wanted or not far or _ring_beyond
	return _ring_room and (not far or _ring_beyond)


# Whether the forged ring is closed on the anchor, so nothing else needs to say so.
func holding() -> bool:
	return _field != null and _field.holding() or _machine != null and _machine.holding()


# One ring on one machine: the one on the rope, else the one the hook would take, else the one it
# would take if the rope were longer. The hook chooses; the ring only shows its choice.
func _step_machine(delta: float, state: Dictionary, still: bool) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ball: Vector3 = state.shown_position
	var held: bool = state.hooked and state.on_body and is_instance_valid(state.anchor_body) and not Augments.anchor_line(state.anchor_body)
	var body: Node3D = state.anchor_body if held else null
	var far := false
	if body == null and not state.hooked:
		if int(state.aim.get("state", Augments.AIM_NONE)) == Augments.AIM_BODY and is_instance_valid(state.aim.get("body")):
			body = state.aim.body
		else:
			var out = state.aim.get("beyond", {}).get("body")
			far = is_instance_valid(out)
			body = out if far else null
	# Nothing hangs on a machine that is not drawn. The hook takes it all the same.
	if body != null and body.get("gone_at_lens") == true:
		body = null
	if body != null and not held and not _may_ring(far):
		body = null
	if body == null and (_machine == null or not _machine.visible):
		return
	if _machine == null:
		_machine = GrappleMark.new()
		_machine.name = "MachineRing"
		add_child(_machine)
		_machine.on_machine()
	if body != null:
		var at := body.get_global_transform_interpolated().origin
		_machine.far = far
		_machine.seat(at, at.direction_to(cam.global_position))
	_machine.step(delta, body != null, held, ball, still)


func _drop_field() -> void:
	if _field != null:
		_field.free()
		_field = null
	_aim_left = 0.0


func _step_field(delta: float, state: Dictionary, reach: float, seated_tip: Vector3, fixed_eye: bool) -> void:
	var aim: Dictionary = state.aim
	var hooked: bool = state.hooked
	var aim_state := int(aim.get("state", Augments.AIM_NONE))
	var world := Harpoon.marks_surface(aim)
	if hooked:
		world = not state.on_body or Augments.anchor_line(state.anchor_body)
	if fixed_eye or (hooked and not world) or (not hooked and aim.has("socket")):
		_drop_field()
		return
	var beyond: Dictionary = {} if hooked else aim.get("beyond", {})
	var far := not beyond.is_empty() and not beyond.has("body")
	if far:
		aim = beyond
		world = true
	var point: Vector3 = state.anchor if hooked else aim.get("point", Vector3.ZERO)
	var normal: Vector3 = state.anchor_normal if hooked else aim.get("normal", Vector3.ZERO)
	var ball: Vector3 = state.shown_position
	if hooked and world and normal.is_zero_approx():
		normal = point.direction_to(ball)
	var margin := HIDE_MARGIN if _field != null and _field.visible and point.distance_squared_to(_field.global_position) < 4.0 else 0.0
	if world and not normal.is_zero_approx() and (hooked or far or point.distance_squared_to(ball) <= (reach + margin) ** 2) \
			and (hooked or _may_ring(far)):
		if _field == null:
			_field = GrappleMark.new()
			_field.name = "FieldSocket"
			add_child(_field)
		_field.far = far
		_field.seat(point, normal)
		_aim_left = AIM_GRACE
	elif _field == null or not _field.visible:
		return
	else:
		_aim_left -= delta
		if aim_state == Augments.AIM_BODY or ball.distance_squared_to(_field.global_position) > (reach + HIDE_MARGIN) ** 2:
			_aim_left = 0.0
	var still := HarpoonPhysicsRig.is_reduced_motion(MotionPrefs.reduced_motion)
	_field.step(delta, _aim_left > 0.0, hooked and seated_tip != Vector3.INF, ball, still)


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
	_works_iron = _works_finish(WORKS_IRON)
	_works_signal = _works_finish(WORKS_SIGNAL)
	_jaw = _build_jaw()
	_vane = _build_signal(false)
	_lens = _build_lens()
	_glow = _build_glow()
	_works_glow = _glow.duplicate()
	_works_glow.size = Vector2.ONE * WORKS_GLOW_M


static func _works_finish(tone: Color) -> StandardMaterial3D:
	var finish := StandardMaterial3D.new()
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	finish.albedo_color = tone
	finish.roughness = 0.78
	finish.metallic = 0.2
	return finish


static func _build_signal(crown: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ink := Palette.CHARCOAL.darkened(0.45)
	var profile := [Vector3(0.0, -0.4, 0.43), Vector3(0.75, -0.39, 0.72), Vector3(1.78, 0.16, 1.44),
		Vector3(2.12, 0.43, 1.56), Vector3(2.43, 0.7, 1.56)]
	var bevel := [Vector2(0, -0.2), Vector2(0, 0.16), Vector2(0.15, 0.3), Vector2(0.36, 0.3),
		Vector2(0.44, 0.26), Vector2(0.78, 0.26), Vector2(0.88, 0.28), Vector2(1, 0.13), Vector2(1, -0.2), Vector2(0, -0.2)]
	var finish := [ink, Palette.RUST, Palette.BRASS, ink, Palette.SODIUM, ink, Palette.ARC, ink, Palette.VERDIGRIS]
	for hand: float in ([1.0, -1.0] if crown else [1.0]):
		var root := Vector3(hand * 0.72, 0.92, 0) if crown else Vector3.ZERO
		var last := PackedVector3Array()
		for index in profile.size():
			var rib: Vector3 = profile[index]
			var next := PackedVector3Array()
			for edge: Vector2 in bevel:
				next.append(root + Vector3(hand * rib.x, lerpf(rib.y, rib.z, edge.x), edge.y))
			for strip in finish.size():
				if index > 0:
					var color: Color = finish[strip]
					if index == 3:
						color = ink
					elif index == 4 and strip == 4:
						color = Palette.ICE
					_quad(tool, last[strip], last[strip + 1], next[strip + 1], next[strip], color)
				if index == 0 or index == profile.size() - 1:
					_triangle(tool, next[strip], next[strip + 1], next[0].lerp(next[7], 0.5), ink)
			last = next
	if crown:
		var hub := Vector3.UP * 1.04
		var rim := [Vector2(0.44, 0.12), Vector2(0.6, 0.39), Vector2(0.85, 0.39), Vector2(1.06, 0.17), Vector2(1.06, -0.31)]
		for index in 8:
			var last := _rib(Vector3(index * 45, 0, 1), 1.0, rim)
			var next := _rib(Vector3((index + 1) * 45, 0, 1), 1.0, rim)
			for strip in rim.size() - 1:
				_quad(tool, hub + last[strip], hub + next[strip], hub + next[strip + 1], hub + last[strip + 1], [Palette.ARC, Palette.BRASS, ink, Palette.RUST][strip])
		_quad(tool, Vector3(-0.42, -1.4, 0), Vector3(0.42, -1.4, 0), Vector3(0.62, 0.52, 0), Vector3(-0.62, 0.52, 0), ink)
	tool.generate_normals()
	return tool.commit()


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
		for edge: Vector3 in [Vector3.ZERO, depth]:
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
	shell.generate_normals()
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
	glow.size = Vector2.ONE * GLOW_M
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

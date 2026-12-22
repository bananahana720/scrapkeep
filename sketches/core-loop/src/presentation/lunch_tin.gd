extends Node3D

# The second lunch's tin in the ball: closed, being eaten (the lid opens and a ring closes
# on it) or gone. It sits where the ball's model has a part `lunch` or `Tin2`; a `Tin2` is
# the tin itself, anywhere else a grey box stands in.

const SecondLunch := preload("res://src/core/second_lunch.gd")
const Palette := preload("res://src/core/palette.gd")

# On the tray to the pilot's right, in the pod's own space: the bottom of the tin.
const SEAT := Vector3(0.36, -0.30, -0.06)
const SIZE := Vector3(0.18, 0.16, 0.22)
const LID_H := 0.04
const LID_OPEN := 1.9
const RING_R := 0.17
const RING_W := 0.04
const RING_STEPS := 40
# A tap on the same key is over before the ring shows.
const RING_FROM := 0.2

var _lunch
var _mount: Node3D
var _pod: Node3D
var _part: Node3D
var _box: Node3D
var _lid: Node3D
var _ring: MeshInstance3D
var _ring_mesh := ImmediateMesh.new()
var _drawn := -1.0


func setup(lunch, mount: Node3D) -> void:
	name = "LunchTin"
	_lunch = lunch
	_mount = mount
	# After whatever turns the pod this frame.
	process_priority = 100
	_build_box()
	_build_ring()
	mount.add_child(self)


func ring_showing() -> bool:
	return _ring.visible


func tin_showing() -> bool:
	return _part.visible if _is_tin(_part) else _box.visible


func lid_angle() -> float:
	return _lid.rotation.z


func _process(_delta: float) -> void:
	_seat()
	var state: int = _lunch.tin()
	var there := state != SecondLunch.Tin.GONE
	var own := _is_tin(_part)
	if own:
		_part.visible = there
	_box.visible = there and not own
	var done: float = _lunch.progress() if state == SecondLunch.Tin.EATING else 0.0
	_lid.rotation.z = -done * LID_OPEN
	_ring.visible = done >= RING_FROM
	if _ring.visible:
		_draw_ring(done)


func _seat() -> void:
	if _pod == null or not is_instance_valid(_pod) or _pod.is_queued_for_deletion():
		_pod = _mount.find_child("HeroPod", true, false) as Node3D
		_part = null
		if _pod != null:
			_part = _pod.find_child("Tin2", true, false) as Node3D
			if _part == null:
				_part = _pod.find_child("lunch", true, false) as Node3D
	if _part != null and is_instance_valid(_part):
		global_transform = _part.global_transform
	elif _pod != null:
		global_transform = _pod.global_transform * Transform3D(Basis.IDENTITY, SEAT)
	else:
		global_transform = _mount.global_transform * Transform3D(Basis.IDENTITY, SEAT)


static func _is_tin(part) -> bool:
	return part != null and is_instance_valid(part) and String(part.name) == "Tin2"


func _build_box() -> void:
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.56, 0.56, 0.58)
	grey.roughness = 0.75
	_box = Node3D.new()
	add_child(_box)
	var body_h := SIZE.y - LID_H
	_box.add_child(_slab(Vector3(SIZE.x, body_h, SIZE.z), Vector3(0.0, body_h * 0.5, 0.0), grey))
	# The hinge is on the far side from the pilot, so the lid opens away.
	_lid = Node3D.new()
	_lid.position = Vector3(SIZE.x * 0.5, body_h, 0.0)
	_box.add_child(_lid)
	var seam := grey.duplicate() as StandardMaterial3D
	seam.albedo_color = Color(0.7, 0.7, 0.72)
	_lid.add_child(_slab(Vector3(SIZE.x, LID_H, SIZE.z), Vector3(-SIZE.x * 0.5, LID_H * 0.5, 0.0), seam))


func _slab(size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = mat
	view.position = at
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return view


func _build_ring() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = 20
	_ring = MeshInstance3D.new()
	_ring.mesh = _ring_mesh
	_ring.material_override = mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring)


# A faint track and a bright arc closing clockwise from the top, facing the camera.
func _draw_ring(done: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var face := camera.global_basis if camera != null else Basis.IDENTITY
	_ring.global_transform = Transform3D(face, global_transform * Vector3(0.0, SIZE.y * 0.5, 0.0))
	if is_equal_approx(done, _drawn):
		return
	_drawn = done
	_ring_mesh.clear_surfaces()
	_arc(1.0, RING_W * 1.5, Color(0.05, 0.05, 0.06, 0.6))
	_arc(done, RING_W, Color(Palette.SAND, 1.0))


func _arc(share: float, width: float, colour: Color) -> void:
	var steps := maxi(2, ceili(RING_STEPS * share))
	_ring_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in steps + 1:
		var turn := TAU * share * float(i) / float(steps)
		var out := Vector3(sin(turn), cos(turn), 0.0)
		for r in [RING_R - width * 0.5, RING_R + width * 0.5]:
			_ring_mesh.surface_set_color(colour)
			_ring_mesh.surface_add_vertex(out * r)
	_ring_mesh.surface_end()

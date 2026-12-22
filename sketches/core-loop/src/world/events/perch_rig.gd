extends Node3D

const ARC_S := 2.0
const SPANS := 18
const BOLT := Color(1.45, 2.0, 2.4)
const ION := Color("75e6ff")
const CAGE := preload("res://assets/models/world_three/crown_perch_cage.glb")
const ARROW := preload("res://assets/models/world_three/crown_post_arrow.glb")
const LEFT := preload("res://assets/models/world_three/crown_spire_left.glb")
const RIGHT := preload("res://assets/models/world_three/crown_spire_right.glb")
const LEFT_BOLTS := preload("res://assets/models/world_three/crown_spire_left_detail1.glb")
const RIGHT_BOLTS := preload("res://assets/models/world_three/crown_spire_right_detail1.glb")

var _trail: Array[MeshInstance3D] = []
var _left := 0.0
var _lamps: Array[MeshInstance3D] = []
var _lit := paint(ION)
var _dark := paint(Color("334558"))


func setup(posts: Array[Vector3], top: Vector3) -> void:
	for foot in posts:
		var cage := _part(CAGE, self)
		cage.global_position = Vector3(foot.x, top.y - 6.0, foot.z)
		_lamps.append(cage.find_child("Lamp", true, false))
	light_post(0)
	var mesh := BoxMesh.new()
	var white := paint(BOLT)
	for i in SPANS:
		var link := MeshInstance3D.new()
		link.mesh = mesh
		link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		link.material_override = white if i % 3 else _lit
		add_child(link)
		link.visible = false
		_trail.append(link)


func jump(a: Vector3, b: Vector3, rise: float) -> void:
	_left = ARC_S
	var last := a
	var side := (b - a).normalized().cross(Vector3.UP)
	for i in SPANS:
		var t := float(i + 1) / SPANS
		var point := a.lerp(b, t) + Vector3.UP * rise * 4.0 * t * (1.0 - t)
		if i < SPANS - 1:
			point += side * (1.6 if i % 2 else -1.6) + Vector3.UP * sin(i * 4.0) * 2.3
		var segment := point - last
		var axis := Basis.looking_at(segment, Vector3.UP)
		var link := _trail[i]
		link.global_transform = Transform3D(axis.scaled_local(Vector3(0.65, 0.65, segment.length() + 0.4)), (point + last) * 0.5)
		link.show()
		last = point


func step(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.000001:
			for link in _trail:
				link.hide()


func light_post(post: int) -> void:
	for i in _lamps.size():
		_lamps[i].material_override = _lit if i == post else _dark


static func arrows(marker: Node3D, tint: Color) -> void:
	var bulbs := paint(tint)
	for i in 4:
		var arrow := _part(ARROW, marker)
		arrow.rotation.y = i * PI / 2.0
		arrow.position = arrow.basis.z * 10.0 + Vector3.UP * 6.0
		arrow.find_child("Bulbs", true, false).material_override = bulbs


static func dress(half: StaticBody3D, side: int) -> void:
	_part(LEFT if side < 0 else RIGHT, half)
	_part(LEFT_BOLTS if side < 0 else RIGHT_BOLTS, half)


# Keep the model's separate materials. Only the lamp lenses change colour.
static func _part(scene: PackedScene, parent: Node3D) -> Node3D:
	var piece := scene.instantiate() as Node3D
	parent.add_child(piece)
	for part: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var mat := part.get_active_material(i).duplicate() as BaseMaterial3D
			_fade(mat)
			part.set_surface_override_material(i, mat)
	return piece


static func paint(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fade(mat)
	return mat


# Discard pixels close to the chase camera without hiding distant markers.
static func _fade(mat: BaseMaterial3D) -> void:
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mat.distance_fade_min_distance = 5.0
	mat.distance_fade_max_distance = 10.0

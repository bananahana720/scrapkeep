extends Node3D

const Strand := preload("res://assets/shaders/island_strand.gdshader")
const PIECE := 24.0
const CORDS := ["a", "b", "c"]

var _paint := ShaderMaterial.new()
var _foot := Vector3.ZERO
var _head := Vector3.ZERO
var _count := 0
var _pieces: Array[MeshInstance3D] = []
var _lods: Array[Array] = []
var _detail := 0
var _cut := false


func build(foot: Vector3, head: Vector3, shapes: Dictionary) -> void:
	_foot = foot
	_head = head
	var length := foot.distance_to(head)
	_count = roundi(length / PIECE)
	var up := foot.direction_to(head)
	var across := up.cross(Vector3.FORWARD).normalized()
	transform = Transform3D(Basis(across, up, across.cross(up)), foot)
	_paint.shader = Strand
	_paint.set_shader_parameter("rope_length", length)
	_paint.set_shader_parameter("cut_m", PIECE)
	for i in CORDS.size():
		var key := "strand_" + String(CORDS[i])
		_lods.append([shapes[key], shapes[key + "_lod1"], shapes[key + "_lod2"]])
		for j in _count:
			var start: float = j * PIECE
			var span := length - start if j == _count - 1 else PIECE
			var piece := MeshInstance3D.new()
			piece.name = "Strand%d_%d" % [i + 1, j + 1]
			piece.mesh = _lods[i][_detail]
			piece.material_override = _paint
			piece.set_instance_shader_parameter("section", Vector4(start, span, 0.0, TAU * i / 3.0))
			# Include the frayed ends and their full arc in the culling bounds.
			piece.custom_aabb = AABB(Vector3(-44, start - 16, -44), Vector3(88, span + 32, 88))
			_pieces.append(piece)
			add_child(piece)


func detail(ball: Vector3) -> void:
	if _cut:
		return
	var distance := ball.distance_to(Geometry3D.get_closest_point_to_segment(ball, _foot, _head))
	var level := 0 if distance < (130.0 if _detail == 0 else 115.0) else 1
	if distance > (260.0 if _detail == 2 else 285.0):
		level = 2
	if _detail == level:
		return
	_detail = level
	for i in CORDS.size():
		for j in _count:
			_pieces[i * _count + j].mesh = _lods[i][_detail]


func bend(displacement: Vector3) -> void:
	_paint.set_shader_parameter("pluck", basis.inverse() * displacement)


func cut(height: float, torn: Mesh) -> void:
	_cut = true
	var along := inverse_lerp(_foot.y, _head.y, height) * _foot.distance_to(_head)
	var seam := clampi(roundi(along / PIECE), 1, _count - 1)
	_paint.set_shader_parameter("cut_m", seam * PIECE)
	for i in CORDS.size():
		var upper := _pieces[i * _count + seam]
		var section: Vector4 = upper.get_instance_shader_parameter("section")
		section.z = 1.0
		upper.set_instance_shader_parameter("section", section)
		upper.mesh = torn
		_pieces[i * _count + seam - 1].mesh = torn


func spread(amount: float) -> void:
	_paint.set_shader_parameter("open", amount)

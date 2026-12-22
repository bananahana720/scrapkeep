extends Node3D

const Strand := preload("res://assets/shaders/island_strand.gdshader")
const Palette := preload("res://src/core/palette.gd")
const PIECE := 24.0
const DIAMETER := 10.7
const COLORS := [Palette.CHARCOAL, Palette.SAND, Palette.AMBER]

var _materials: Array[ShaderMaterial] = []
var _foot := Vector3.ZERO
var _head := Vector3.ZERO
var _count := 0


func build(foot: Vector3, head: Vector3) -> void:
	_foot = foot
	_head = head
	var length := foot.distance_to(head)
	_count = roundi(length / PIECE)
	var up := foot.direction_to(head)
	var across := up.cross(Vector3.FORWARD).normalized()
	transform = Transform3D(Basis(across, up, across.cross(up)), foot)
	# The grey cylinder is centred. The artist's pieces already start at Y = 0.
	var grey := CylinderMesh.new()
	grey.height = PIECE
	grey.top_radius = DIAMETER * 0.5
	grey.bottom_radius = DIAMETER * 0.5
	grey.radial_segments = 12
	grey.rings = 19
	for i in COLORS.size():
		var material := ShaderMaterial.new()
		material.shader = Strand
		material.set_shader_parameter("dye", COLORS[i])
		material.set_shader_parameter("rope_length", length)
		material.set_shader_parameter("cut_m", PIECE)
		_materials.append(material)
		for j in _count:
			var start: float = j * PIECE
			var span := length - start if j == _count - 1 else PIECE
			var piece := MeshInstance3D.new()
			piece.name = "Strand%d_%d" % [i + 1, j + 1]
			piece.mesh = grey
			piece.material_override = material
			piece.set_instance_shader_parameter("section", Vector4(start, span, PIECE * 0.5, TAU * i / 3.0))
			# The vertex shader moves the complete piece, including both free tips.
			piece.custom_aabb = AABB(Vector3(-30, start - 13, -30), Vector3(60, span + 26, 60))
			add_child(piece)


func bend(displacement: Vector3) -> void:
	var local := basis.inverse() * displacement
	for material in _materials:
		material.set_shader_parameter("pluck", local)


func cut(height: float) -> void:
	var along := inverse_lerp(_foot.y, _head.y, height) * _foot.distance_to(_head)
	var seam := clampi(roundi(along / PIECE), 1, _count - 1)
	for material in _materials:
		material.set_shader_parameter("cut_m", seam * PIECE)


func spread(amount: float) -> void:
	for material in _materials:
		material.set_shader_parameter("open", amount)

extends Node3D

# The iron plate and the sixteen wedges ride the existing lift. While the
# lift is below the bank the boards rest on the bank itself.
const Paint := preload("res://src/core/craft_prop_meshes.gd")
const PLATES := [
	preload("res://assets/models/world_two/bc_knock_plate_whole.glb"),
	preload("res://assets/models/world_two/bc_knock_plate_dented.glb"),
	preload("res://assets/models/world_two/bc_knock_plate_torn.glb"),
]
const BOARDS := [
	[preload("res://assets/models/world_two/bc_floor_whole.glb"),
		preload("res://assets/models/world_two/bc_floor_whole_b.glb"),
		preload("res://assets/models/world_two/bc_floor_whole_c.glb")],
	[preload("res://assets/models/world_two/bc_floor_bulged.glb"),
		preload("res://assets/models/world_two/bc_floor_bulged_b.glb"),
		preload("res://assets/models/world_two/bc_floor_bulged_c.glb")],
]
const GALLERY := preload("res://assets/models/world_two/bc_gallery.glb")
const SLOPE := preload("res://src/combat/caisson_boards.gdshader")
const PATTERN := [0, 1, 2, 1, 0, 2, 0, 1, 2, 0, 2, 1, 0, 1, 0, 2]

var _plates: Array[MeshInstance3D] = []
var _boards: Array[Node3D] = []
var _current := 0


func build(centre: Vector3, terrain) -> void:
	global_position = centre
	var gallery := GALLERY.instantiate()
	add_child(gallery)
	gallery.position.y = -8.0
	Paint.apply_paint(gallery)
	for scene in PLATES:
		var plate := scene.instantiate() as Node3D
		add_child(plate)
		Paint.apply_paint(plate)
		_plates.append(plate.find_child("KnockPlate", true, false))
	var timber := _bank_material(centre, terrain)
	for pieces in BOARDS:
		var ring := Node3D.new()
		add_child(ring)
		_boards.append(ring)
		for i in PATTERN.size():
			var board := pieces[PATTERN[i]].instantiate() as Node3D
			ring.add_child(board)
			board.rotation.y = TAU * i / PATTERN.size()
			var wedge := board.find_child("FloorWedge", true, false) as MeshInstance3D
			wedge.extra_cull_margin = 21.0
			wedge.material_override = timber
	set_stage(4)


# One sample per terrain cell, shared by both stages and all orientations.
func _bank_material(centre: Vector3, terrain) -> ShaderMaterial:
	var image := Image.create(41, 41, false, Image.FORMAT_RF)
	for z in 41:
		for x in 41:
			var y: float = terrain.height(centre.x + 2 * x - 40, centre.z + 2 * z - 40)
			image.set_pixel(x, z, Color(y, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = SLOPE
	mat.set_shader_parameter("bank", ImageTexture.create_from_image(image))
	return mat


func set_stage(left: int) -> void:
	_current = 0 if left >= 4 else (1 if left > 1 else 2)
	for i in _plates.size():
		_plates[i].visible = i == _current
	_boards[0].visible = left > 2
	_boards[1].visible = left <= 2


func light(material: Material) -> void:
	_plates[_current].material_override = material

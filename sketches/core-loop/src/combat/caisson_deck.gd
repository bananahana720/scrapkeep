extends Node3D

# The lift rises through the bank. Bending its long beams to the rim
# would put the middle of each beam above the surface the ball rolls on.
const Palette := preload("res://src/core/palette.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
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
const TRIM_HEIGHT := 0.09
const PATTERN := [0, 1, 2, 1, 0, 2, 0, 1, 2, 0, 2, 1, 0, 1, 0, 2]

# The torn plate's lid stands 8 m high. Once the fight is won it falls shut, so the gates show.
const FOLD_S := 0.35
const FOLDED := 0.06

static var _faded := {}

var _plates: Array[MeshInstance3D] = []
var _boards: Array[Node3D] = []
var _current := 0


static func reset_for_tests() -> void:
	_faded.clear()


# A lens that passes through a piece sees through it. The models' own paint has no such fade.
static func fade_at_lens(root: Node3D) -> void:
	for view: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var base := view.get_active_material(i) as StandardMaterial3D
			if base == null:
				continue
			if not _faded.has(base):
				_faded[base] = base.duplicate()
				Palette.fade_scenery(_faded[base])
			view.set_surface_override_material(i, _faded[base])


# Scratches, rust and pits of old iron over the plate's own paint. The chalk on it keeps its own.
static func _wear(plate: Node3D) -> void:
	for view: MeshInstance3D in plate.find_children("*", "MeshInstance3D", true, false):
		for i in view.mesh.get_surface_count():
			var iron := view.get_active_material(i) as StandardMaterial3D
			if iron == null or iron.resource_name != "steel":
				continue
			iron.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
			iron.uv1_triplanar = true
			iron.uv1_scale = Vector3.ONE / 3.2
			iron.metallic = 0.25


# The gallery and the floor boards are made for a bowl of 40 m radius.
func build(centre: Vector3, radius: float) -> void:
	global_position = centre
	var wide := Vector3(radius / 40.0, 1.0, radius / 40.0)
	var gallery := GALLERY.instantiate()
	add_child(gallery)
	gallery.position.y = -8.0
	gallery.scale = wide
	Paint.apply_paint(gallery)
	for scene in PLATES:
		var plate := scene.instantiate() as Node3D
		add_child(plate)
		Paint.apply_paint(plate)
		fade_at_lens(plate)
		_wear(plate)
		# The rim and the torn lid can stand between the lens and the ball.
		HordeCover.register_hull(plate)
		_plates.append(plate.find_child("KnockPlate", true, false))
	for pieces in BOARDS:
		var ring := Node3D.new()
		ring.scale = wide
		add_child(ring)
		_boards.append(ring)
		for i in PATTERN.size():
			var board := pieces[PATTERN[i]].instantiate() as Node3D
			ring.add_child(board)
			board.rotation.y = TAU * i / PATTERN.size()
			var wedge := board.find_child("FloorWedge", true, false) as MeshInstance3D
			Paint.apply_paint(wedge)
			# Leave room for the raised nails even on the split boards.
			wedge.position.y = 0.025
			wedge.scale.y = (TRIM_HEIGHT - wedge.position.y) / wedge.mesh.get_aabb().end.y
	set_stage(4)


func set_stage(left: int) -> void:
	_current = 0 if left >= 4 else (1 if left > 1 else 2)
	for i in _plates.size():
		_plates[i].visible = i == _current
		_plates[i].scale.y = 1.0
	_boards[0].visible = left > 2
	_boards[1].visible = left <= 2


func light(material: Material) -> void:
	_plates[_current].material_override = material


func fold(since: float) -> void:
	_plates[_current].scale.y = lerpf(1.0, FOLDED, pow(clampf(since / FOLD_S, 0.0, 1.0), 2.0))

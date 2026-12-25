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
# Both are on the park's warm list. A wedge changes only their numbers, so the floor needs no shader of its own.
const WOOD := preload("res://assets/park/park_sinkhole/win_floor_wood.tres")
const IRON := preload("res://assets/park/park_sinkhole/win_floor_iron.tres")
# The boards come in cream with pale rings of beams. Tinted by slot, beam and board end up in the same dark wood.
const BOARD_TINTS := {
	"timber": Color(0.6, 0.72, 0.95),
	"timber_beam": Color(0.38, 0.37, 0.34),
	"timber_post": Color(0.38, 0.37, 0.34),
	"steel": Color(0.17, 0.165, 0.16),
	"rock": Color(0.12, 0.11, 0.1),
}
const TRIM_HEIGHT := 0.09
const PATTERN := [0, 1, 2, 1, 0, 2, 0, 1, 2, 0, 2, 1, 0, 1, 0, 2]

# The torn plate's lid stands 8 m high. Once the fight is won it falls shut, so the gates show.
const FOLD_S := 0.35
const FOLDED := 0.06

static var _faded := {}
static var _aged := {}

var _plates: Array[MeshInstance3D] = []
var _boards: Array[Node3D] = []
var _current := 0


static func reset_for_tests() -> void:
	_faded.clear()
	_aged.clear()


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


# Old dark planks over the boards. Each kind of wedge takes another piece of the wood, so the ring does not repeat.
static func _age(wedge: MeshInstance3D) -> void:
	for i in wedge.mesh.get_surface_count():
		var base := wedge.get_active_material(i) as StandardMaterial3D
		if base == null or not BOARD_TINTS.has(base.resource_name):
			continue
		if not _aged.has(base):
			var wooden := base.resource_name.begins_with("timber")
			var old := (WOOD if wooden else IRON).duplicate() as StandardMaterial3D
			old.albedo_color = BOARD_TINTS[base.resource_name]
			old.metallic = base.metallic
			old.roughness = base.roughness
			if wooden:
				old.uv1_offset = Vector3(0.37, 0.0, 0.61) * _aged.size()
			else:
				old.albedo_texture = Palette.look_texture("rusted-salvaged-plate-worn", true)
			_aged[base] = old
		wedge.set_surface_override_material(i, _aged[base])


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
			_age(wedge)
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

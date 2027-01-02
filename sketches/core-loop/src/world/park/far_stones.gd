extends "res://src/world/park/rubble.gd"

# The loose stones of a park, each large one with a second, coarser shape in the same mesh for farther off. The engine takes it
# once it strays from the full one by less than a pixel, for the stone and for its shadow.

# A stone of one metre and its coarser shape are nowhere farther apart than this, see rubble_shapes_test.gd. So one of 1 m changes
# over at some 30 m and one of 4 m at some 120 m, in a picture 1080 high.
const STRAYS_M := 0.046

# The coarser shape of a model. One that is not here is coarse already.
const COARSER: Dictionary[String, PackedScene] = {
	"w1_block_a_lod1": preload("res://assets/models/rubble/w1_block_a_lod2.glb"),
	"w1_block_b_lod1": preload("res://assets/models/rubble/w1_block_b_lod2.glb"),
	"w1_block_c_lod1": preload("res://assets/models/rubble/w1_block_c_lod2.glb"),
	"w1_block_d_lod1": preload("res://assets/models/rubble/w1_block_d_lod2.glb"),
	"w1_scree_a_lod1": preload("res://assets/models/rubble/w1_scree_a_lod2.glb"),
	"w1_scree_b_lod1": preload("res://assets/models/rubble/w1_scree_b_lod2.glb"),
	"w1_scree_c_lod1": preload("res://assets/models/rubble/w1_scree_c_lod2.glb"),
	"w1_stone_a_lod1": preload("res://assets/models/rubble/w1_stone_a_lod2.glb"),
	"w1_stone_b_lod1": preload("res://assets/models/rubble/w1_stone_b_lod2.glb"),
	"w1_stone_c_lod1": preload("res://assets/models/rubble/w1_stone_c_lod2.glb"),
	"w1_stone_d_lod1": preload("res://assets/models/rubble/w1_stone_d_lod2.glb"),
	"w2_block_a_lod1": preload("res://assets/models/rubble/w2_block_a_lod2.glb"),
	"w2_block_b_lod1": preload("res://assets/models/rubble/w2_block_b_lod2.glb"),
	"w2_block_c_lod1": preload("res://assets/models/rubble/w2_block_c_lod2.glb"),
	"w2_scree_a_lod1": preload("res://assets/models/rubble/w2_scree_a_lod2.glb"),
	"w2_scree_b_lod1": preload("res://assets/models/rubble/w2_scree_b_lod2.glb"),
	"w2_scree_c_lod1": preload("res://assets/models/rubble/w2_scree_c_lod2.glb"),
	"w3_slab_a_lod1": preload("res://assets/models/rubble/w3_slab_a_lod2.glb"),
	"w3_slab_b_lod1": preload("res://assets/models/rubble/w3_slab_b_lod2.glb"),
	"w3_slab_c_lod1": preload("res://assets/models/rubble/w3_slab_c_lod2.glb"),
	"w3_slab_d_lod1": preload("res://assets/models/rubble/w3_slab_d_lod2.glb"),
}

static var _both := {}


# The lots that still wait for their two shapes, by model, each with the places of its stones.
var _waiting_lots: Dictionary[String, Array] = {}


func start(map_id: String, threaded: bool, with_stands := false) -> void:
	super(map_id, threaded, with_stands)
	if threaded:
		var _error := get_tree().process_frame.connect(_shape_next)
		return
	while not _waiting_lots.is_empty():
		_shape_next()


func is_shaped() -> bool:
	return is_ready() and _waiting_lots.is_empty()


# One model in a frame, because building its shapes takes time. Until then its lots are drawn in full.
func _shape_next() -> void:
	if is_shaped():
		if get_tree().process_frame.is_connected(_shape_next):
			get_tree().process_frame.disconnect(_shape_next)
		return
	if _waiting_lots.is_empty():
		return
	var model: String = _waiting_lots.keys()[0]
	for lot: Array in _waiting_lots[model]:
		# A park that is left is freed lot by lot.
		if not is_instance_valid(lot[0]):
			continue
		var view: MultiMeshInstance3D = lot[0]
		var places: PackedFloat32Array = lot[1]
		# A new one, its shape first: another shape for stones that lie already makes the game wait for the graphics card.
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = _shapes(model)
		many.instance_count = floori(places.size() / 12.0)
		many.buffer = places
		view.multimesh = many
	var _gone := _waiting_lots.erase(model)


func _hang(chunk: Dictionary) -> void:
	var at := get_child_count()
	super(chunk)
	for set_id: Vector2i in chunk.sets:
		var view: MultiMeshInstance3D = get_child(at)
		at += 1
		if set_id.y == 1 or set_id.x == POST:
			continue
		var model: String = _name_of(_world, set_id.x)
		if not COARSER.has(model):
			continue
		if not _waiting_lots.has(model):
			_waiting_lots[model] = []
		_waiting_lots[model].append([view, chunk.sets[set_id]])
		# The engine reckons the pixel for stones of one metre, so a lot says how large its largest is. Read from the chunk: asking
		# the multimesh for its buffer makes the game wait for the graphics card.
		view.lod_bias = _largest(chunk.sets[set_id])


static func _largest(places: PackedFloat32Array) -> float:
	var most := 0.0
	for i in range(0, places.size(), 12):
		for axis in 3:
			most = maxf(most, Vector3(places[i + axis], places[i + 4 + axis], places[i + 8 + axis]).length())
	return most


# Both shapes in one mesh, one after the other, so a lot is still one thing to draw.
static func _shapes(model: String) -> Mesh:
	if not _both.has(model):
		var full: Mesh = _first_mesh(load(KIT % model) as PackedScene)
		var to_metre := Transform3D(Basis.from_scale(Vector3.ONE / full.get_aabb().get_longest_axis_size()), Vector3.ZERO)
		var kit := SurfaceTool.new()
		kit.append_from(full, 0, to_metre)
		var fine: PackedInt32Array = kit.commit_to_arrays()[Mesh.ARRAY_INDEX]
		kit.append_from(_first_mesh(COARSER[model]), 0, to_metre)
		var arrays := kit.commit_to_arrays()
		var all: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		arrays[Mesh.ARRAY_INDEX] = fine
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {STRAYS_M: all.slice(fine.size())})
		_both[model] = mesh
	return _both[model]


static func _first_mesh(pack: PackedScene) -> Mesh:
	var scene: Node = pack.instantiate()
	var view: MeshInstance3D = scene.find_children("*", "MeshInstance3D", true, false)[0]
	var mesh := view.mesh
	scene.free()
	return mesh


static func reset_for_tests() -> void:
	_both.clear()

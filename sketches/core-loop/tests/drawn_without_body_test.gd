extends SceneTree

# tools/qa/drawn_without_body.gd names a drawn floor a ball falls through and leaves alone what holds it, what is too
# small or too steep to land on, what lies in the ground and what stands far from every way.
# Evidence limit: made-up slabs in an empty room, no park.

const PictureLayers := preload("res://src/core/picture_layers.gd")
const Survey := preload("res://tools/qa/drawn_without_body.gd")
const T := preload("res://tests/support/t.gd")

const WIDE := Vector3(12, 1, 12)

var _t := T.new("drawn_without_body_test")
var _room := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(_room)
	_slab("bare", Vector3(0, 10, 0), WIDE)
	_solid(_slab("held", Vector3(20, 10, 0), WIDE), 0.0)
	_solid(_slab("held_low", Vector3(40, 10, 0), WIDE), -0.2)
	_solid(_slab("sunk", Vector3(60, 10, 0), WIDE), -1.0)
	_slab("small", Vector3(80, 10, 0), Vector3(3, 1, 3))
	_slab("steep", Vector3(100, 10, 0), WIDE).rotation.z = PI / 4.0
	_slab("buried", Vector3(120, -4, 0), WIDE)
	_slab("far_off", Vector3(400, 10, 0), WIDE)
	_slab("hidden", Vector3(140, 10, 0), WIDE).visible = false
	PictureLayers.put(_slab("on_no_layer", Vector3(180, 10, 0), WIDE), 0)
	var row := MultiMeshInstance3D.new()
	row.name = "row"
	row.multimesh = MultiMesh.new()
	row.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	row.multimesh.mesh = _box(WIDE)
	row.multimesh.instance_count = 1
	row.set_meta("instance_buffer", PackedFloat32Array([1, 0, 0, 160, 0, 1, 0, 10, 0, 0, 1, 0]))
	_room.add_child(row)
	for i in 3:
		await physics_frame
	var ways := Survey.Ways.new()
	for x in range(-1, 7):
		for z in range(-1, 2):
			ways.squares[Vector2i(x, z)] = Vector2.ZERO
	var skip: Array[Node] = []
	var found := Survey.survey(_room, ways, skip, func(_x: float, _z: float) -> float: return 0.0)
	var by := {}
	for place in found["places"]:
		by[place["what"]] = place
	var names := by.keys()
	names.sort()
	_t.eq("only floors that hold no ball are named", names, ["bare", "row", "sunk"])
	_t.near("with the size they are drawn in", by.get("bare", {}).get("area_m2", 0.0), 144.0, 0.1)
	_t.eq("a body too low is told by its gap", by.get("sunk", {}).get("gap_m"), "1.0")
	_t.eq("and none at all is told too", by.get("bare", {}).get("gap_m"), "over 20")
	quit(_t.verdict())


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _slab(label: String, at: Vector3, size: Vector3) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = _box(size)
	view.position = at
	_room.add_child(view)
	return view


func _solid(view: MeshInstance3D, lower: float) -> void:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = WIDE
	holder.shape = shape
	body.add_child(holder)
	body.position = view.position + Vector3.UP * lower
	_room.add_child(body)

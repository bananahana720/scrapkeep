extends RefCounted

# The parts that are objects of their own: the same thing on the rack, on the ball and on the poster.
# Drawn by tools/blender/parts_made. True size in metres, origin on the seat, +Y away from the ball, the front toward +Z.

const BALL := "res://assets/models/made_parts/part_%s.glb"
const RACK := "res://assets/models/made_parts/part_%s_rack.glb"
const BODY := "Body"
# Turns, drops or slides about its own origin.
const MOVING := "Move"
# Start hidden: what a second and a third copy add to the outline, and the spark of a part that has one.
const GROWTH := ["Grow1", "Grow2"]
const SPARK := "Spark"
# The hand-built balls leave a material that carries this mark as it is.
const FITTED := "craft_fitted"
const ALBEDO := preload("res://assets/textures/made_parts/made_parts_albedo.png")
const NORMAL := preload("res://assets/textures/made_parts/made_parts_normal.png")
const ORM := preload("res://assets/textures/made_parts/made_parts_orm.png")
const MADE := [
	"hot_rivets", "loose_trigger", "long_barrel", "load_dividend", "slag_rounds", "double_feed", "focus_lens",
	"horizon_optic", "sunforged_core", "gatling_heart", "rime_rounds", "galvanic_rounds", "cross_split", "spiral_wave",
	"chain_arc", "grip_tread", "vent_baffle", "spring_shims", "runner_overclock", "pylon_capacitor", "live_line",
	"winch_pawl", "magnet_spool", "drop_weight", "arc_coil", "rivet_plating", "ram_plow", "spare_cell",
]

static var _meshes := {}
static var _material: ORMMaterial3D


static func reset_for_tests() -> void:
	_meshes.clear()
	_material = null


static func has(id: String) -> bool:
	return id in MADE


# One material for every part. The atlas is grey detail over the vertex colour, so the metals differ in shine and grain.
# The see-through window of a rolling shell has no picture: it copies the vertex colour and the two plain values here.
static func material() -> ORMMaterial3D:
	if _material == null:
		_material = ORMMaterial3D.new()
		_material.resource_name = "made_part"
		_material.vertex_color_use_as_albedo = true
		_material.albedo_texture = ALBEDO
		_material.normal_enabled = true
		_material.normal_texture = NORMAL
		_material.orm_texture = ORM
		_material.metallic = 0.35
		_material.roughness = 0.55
		_material.set_meta(FITTED, true)
	return _material


# The rack hangs the first piece alone.
static func mesh(id: String, on_rack: bool) -> ArrayMesh:
	return _pieces(id, on_rack)[0].mesh


# Every piece in its place. Whoever counts the copies shows the growth.
static func on_ball(id: String) -> Array[MeshInstance3D]:
	var views: Array[MeshInstance3D] = []
	for piece: Dictionary in _pieces(id, false):
		var view := MeshInstance3D.new()
		view.name = piece.name
		view.mesh = piece.mesh
		view.transform = piece.place
		view.visible = piece.name != SPARK and piece.name not in GROWTH
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		views.append(view)
	return views


static func _pieces(id: String, on_rack: bool) -> Array:
	var path := (RACK if on_rack else BALL) % id
	if not _meshes.has(path):
		var pieces := []
		var scene := (load(path) as PackedScene).instantiate()
		for view: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			view.mesh.surface_set_material(0, material())
			pieces.append({"name": String(view.name), "mesh": view.mesh, "place": view.transform})
		pieces.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return one.name < other.name)
		scene.free()
		_meshes[path] = pieces
	return _meshes[path]

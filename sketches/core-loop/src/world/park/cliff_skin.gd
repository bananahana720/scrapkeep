extends Node3D

# Draws a park's steep rock from tools/park_cliff_bake.gd in place of the smooth
# height map. The terrain leaves out what these tiles cover, see mask().

const ROCK := "res://assets/park/cliff_rock.gdshader"
const SIDE := 801
const DRAW_M := 1500.0

var _path := ""
static var _paint: ShaderMaterial


static func has_bake(map_id: String) -> bool:
	return FileAccess.file_exists("res://assets/park/%s/cliffs.json" % map_id)


# How far each point of the height map lies on a wall, as a picture for the terrain shader.
static func mask(map_id: String) -> Texture2D:
	var file := FileAccess.open_compressed("res://assets/park/%s/cliff_mask.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	return ImageTexture.create_from_image(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, file.get_buffer(SIDE * SIDE)))


func start(map_id: String, threaded: bool) -> void:
	name = "Cliffs"
	_path = "res://assets/park/%s/cliffs.res" % map_id
	if not threaded or ResourceLoader.load_threaded_request(_path) != OK:
		_hang(load(_path))
	set_process(not _path.is_empty())


func is_ready() -> bool:
	return _path.is_empty()


func _process(_delta: float) -> void:
	if ResourceLoader.load_threaded_get_status(_path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_hang(ResourceLoader.load_threaded_get(_path))


func _exit_tree() -> void:
	if not _path.is_empty():
		ResourceLoader.load_threaded_get(_path)
		_path = ""


func _hang(pack: Resource) -> void:
	_path = ""
	set_process(false)
	if pack == null:
		push_warning("cliff_skin: no drawn rock")
		return
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load(ROCK)
	var meshes: Array = pack.get_meta(&"tiles")
	var places: PackedVector3Array = pack.get_meta(&"places")
	for i in meshes.size():
		var tile := MeshInstance3D.new()
		tile.mesh = meshes[i]
		tile.position = places[i]
		tile.material_override = _paint
		tile.visibility_range_end = DRAW_M
		add_child(tile)


static func reset_for_tests() -> void:
	_paint = null

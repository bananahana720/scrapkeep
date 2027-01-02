extends Node3D

# Draws a park's steep rock from tools/park_cliff_bake.gd in place of the smooth
# height map. The terrain leaves out what these tiles cover, see mask().

# All of it hangs, where that was not so from the start.
signal hung

# From the first of these metres on, a park's walls go over to a few broad flows (calm_rock.gdshaderinc).
const CALM_FROM_M := {"park_kilns": Vector2(30, 130)}
const Flora := preload("res://src/world/flora.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const ROCK := "res://assets/park/cliff_rock.gdshader"
# A park in the sky has another rock, see crag_shape.gd.
const PAINTS := {"granite": "res://assets/park/crag_rock.gdshader"}
const SIDE := 801
const DRAW_M := 1500.0

const FRAME_USEC := 1500

var _path := ""
var _pack: Resource
var _next := 0
# What grows on the rock, once all of the rock hangs.
var _plants: Flora
# Ready and `hung` come together: a finish() between the two would leave whoever waits for `hung` waiting for good.
var _whole := true
var _paint := ShaderMaterial.new()


static func has_bake(map_id: String) -> bool:
	return FileAccess.file_exists("res://assets/park/%s/cliffs.json" % map_id)


# How far each point of the height map lies on a wall, as a picture for the terrain shader.
static func mask(map_id: String) -> Texture2D:
	var bytes := mask_bytes(map_id)
	if bytes.is_empty():
		return null
	var image := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, bytes)
	# The small copies tell the terrain shader whether a wall is near.
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


static func mask_bytes(map_id: String) -> PackedByteArray:
	var file := FileAccess.open_compressed("res://assets/park/%s/cliff_mask.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	return file.get_buffer(SIDE * SIDE) if is_instance_valid(file) else PackedByteArray()


# The points of the height map that lie under a drawn lining.
static func lined(map_id: String) -> PackedInt32Array:
	var path := "res://assets/park/%s/lining_cover.bin" % map_id
	return FileAccess.get_file_as_bytes(path).to_int32_array() if FileAccess.file_exists(path) else PackedInt32Array()


# White where a drawn lining covers the ground, from lining_cover.bin of tools/blender/park/flume_works.py. The drawn floor
# halves its cells another way than the solid one, so on a steep bank it would come through the stone.
static func linings(map_id: String) -> Texture2D:
	var points := lined(map_id)
	if points.is_empty():
		return null
	var cover := PackedByteArray()
	cover.resize(SIDE * SIDE)
	for at in points:
		cover[at] = 255
	return ImageTexture.create_from_image(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, cover))


func start(map_id: String, threaded: bool) -> void:
	name = "Cliffs"
	# A park behind the menu or a pause goes on loading.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_paint.shader = load(PAINTS.get(ParkDefs.ROCK_OF.get(map_id, ""), ROCK))
	_paint.set_shader_parameter("calm_from_m", CALM_FROM_M.get(map_id, Vector2.ZERO))
	_path = "res://assets/park/%s/cliffs.res" % map_id
	if threaded and ResourceLoader.exists(_path):
		BackgroundLoads.request(_path)
		_whole = false
	else:
		_pack = load(_path)
		_path = ""
		_hang(-1)
	set_process(not is_ready())


# The heights tell the rock what a lens inside it would see from behind.
func set_solid(heights: Texture2D) -> void:
	_paint.set_shader_parameter("solid", heights)


func is_ready() -> bool:
	return _whole


# Hangs all that is left at once. A park that is shown now cannot wait for more frames.
func finish() -> void:
	var late := not _whole
	if not _path.is_empty():
		_pack = BackgroundLoads.take(_path)
		_path = ""
	if _pack != null:
		_hang(-1)
	if is_instance_valid(_plants):
		_plants.finish()
	set_process(false)
	_whole = true
	if late:
		hung.emit()


func _process(_delta: float) -> void:
	if not _path.is_empty():
		if BackgroundLoads.status(_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_pack = BackgroundLoads.take(_path)
		_path = ""
	# The plants grow by themselves, each picture a few.
	if not is_instance_valid(_plants):
		_hang(Time.get_ticks_usec() + FRAME_USEC)
	if _pack == null and (not is_instance_valid(_plants) or _plants.is_done()):
		_whole = true
		set_process(false)
		hung.emit()


func _exit_tree() -> void:
	if not _path.is_empty():
		BackgroundLoads.drop(_path)
		_path = ""


# Hangs tiles in the world until the time is up, all of them for -1.
func _hang(until: int) -> void:
	if _pack == null:
		push_warning("cliff_skin: no drawn rock")
		return
	var meshes: Array = _pack.get_meta(&"tiles")
	var places: PackedVector3Array = _pack.get_meta(&"places")
	while _next < meshes.size():
		var tile := MeshInstance3D.new()
		tile.mesh = meshes[_next]
		tile.position = places[_next]
		tile.material_override = _paint
		tile.visibility_range_end = DRAW_M
		add_child(tile)
		_next += 1
		if until >= 0 and Time.get_ticks_usec() > until:
			return
	if _pack.has_meta(&"plants"):
		_plants = Flora.perch(self, _pack.get_meta(&"plants"), until >= 0)
	_pack = null

extends Node

# An export carries its shaders translated. One it lacks is translated on the player's machine: the
# job stands at the end of the driver's queue, and the frame that needs it stands still until then.
# The engine writes each of those to a file. This says when each file came and finds the text
# behind it, so that tools/ship_shaders.gd can add it to the materials the export reads. Only an
# export can tell.
# The engine lists no shaders. An id is a place and a running number, and a new shader takes the
# next free place. So each frame asks which places come next: one that is gone by the next frame
# holds a new shader, and only its number is left to try.

const FirstDraws := preload("res://src/presentation/first_draws.gd")
const OUT := "user://unshipped"
const FOLDER := "user://shader_cache"
# More new shaders than this in one frame, and the last of them are missed.
const PLACES := 256
# How far back the first look goes, once. A shader and all that comes with it use up about 130 numbers.
const FIRST_LOOK := 100000
# A loader thread's shader has a number at once and its text a frame later.
const TRIES := 3

var _texts := {}
var _living := {}
# place -> [the number it is newer than, looks left]
var _open := {}
var _ahead := {}
var _since := 0
var _files := {}
var _spent_us := 0
var _overruns := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_look_ahead()
	_since = maxi(0, _since - FIRST_LOOK)
	for place: int in _ahead.keys().max():
		if not _ahead.has(place):
			_open[place] = [_since, 1]
	print("SHADERS_FIRST_LOOK places=%d numbers=%d" % [_open.size(), _since + FIRST_LOOK])
	RenderingServer.frame_post_draw.connect(_read)


# Given back in reverse, the same places come next for whoever asks.
func _look_ahead() -> void:
	var made: Array[RID] = []
	for i in PLACES:
		made.append(RenderingServer.shader_create())
	made.reverse()
	_ahead = {}
	for rid in made:
		_ahead[rid.get_id() & 0xFFFFFFFF] = true
		RenderingServer.free_rid(rid)
	_since = (made[-1].get_id() >> 32) - 1


func _read() -> void:
	var from := Time.get_ticks_usec()
	for file in files():
		if not _files.has(file):
			_files[file] = true
			print("SHADER_WRITTEN %s ms=%d" % [_name(file), Time.get_ticks_msec()])
	var before := _ahead
	var since := _since
	_look_ahead()
	var taken := before.keys().filter(func(place: int): return not _ahead.has(place))
	_overruns += int(taken.size() == PLACES)
	var loud := Engine.print_error_messages
	Engine.print_error_messages = false
	for id: int in _living.keys():
		var text := RenderingServer.shader_get_code(rid_from_int64(id))
		if text == "":
			_living.erase(id)
			taken.append(id & 0xFFFFFFFF)
		elif text != _living[id]:
			_keep(id, text)
	for place: int in taken:
		_open[place] = [_open[place][0] if _open.has(place) else since, TRIES]
	for place: int in _open.keys():
		_open[place][1] -= 1
		if _find(place, _open[place][0]) or _open[place][1] == 0:
			_open.erase(place)
	Engine.print_error_messages = loud
	_spent_us += Time.get_ticks_usec() - from


func _find(place: int, since: int) -> bool:
	for number in range(_since, since, -1):
		var id := number << 32 | place
		var text := RenderingServer.shader_get_code(rid_from_int64(id))
		if text != "":
			_keep(id, text)
			return true
	return false


func _keep(id: int, text: String) -> void:
	_living[id] = text
	_texts[text] = true


func texts() -> Array:
	return _texts.keys()


static func _name(file: String) -> String:
	return file.get_file().get_slice(".", 0)


static func files() -> Array[String]:
	var found: Array[String] = []
	var folders: Array[String] = [FOLDER]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for name in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(name))
		for name in DirAccess.get_files_at(folder):
			found.append(folder.path_join(name))
	return found


# With its file gone, the engine has to write it again for the right text and for no other.
func tell() -> void:
	_read()
	RenderingServer.frame_post_draw.disconnect(_read)
	print("SHADERS_READ texts=%d overruns=%d spent_ms=%d" % [_texts.size(), _overruns, _spent_us / 1000])
	for file in files():
		DirAccess.remove_absolute(file)
	DirAccess.make_dir_recursive_absolute(OUT)
	var draws := FirstDraws.new()
	add_child(draws)
	await _match(texts(), draws)
	draws.finish()
	var unknown := _files.keys().map(_name).filter(func(name: String): return not FileAccess.file_exists(_told(name)))
	print("SHADERS_UNSHIPPED told=%d unknown=%s" % [_files.size() - unknown.size(), unknown])


static func _told(name: String) -> String:
	return OUT.path_join(name + ".gdshader")


# Most texts are shipped, so many are worn at once and only a group that makes a file is split.
func _match(group: Array, draws: FirstDraws) -> void:
	var views := group.map(_wear).filter(func(view: Node): return view != null)
	for view: Node in views:
		add_child(view)
	draws.mark()
	while not draws.settled():
		await get_tree().process_frame
	for view: Node in views:
		view.queue_free()
	await get_tree().process_frame
	var made := files()
	for file in made:
		DirAccess.remove_absolute(file)
	if made.is_empty():
		return
	if group.size() > 1:
		var half := group.size() / 2
		await _match(group.slice(0, half), draws)
		await _match(group.slice(half), draws)
		return
	for file in made:
		FileAccess.open(_told(_name(file)), FileAccess.WRITE).store_string(group[0])
		print("SHADER_UNSHIPPED %s: %s" % [_name(file), group[0].left(200).c_escape()])


static func _wear(text: String) -> Node:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = text
	match mat.shader.get_mode():
		Shader.MODE_SPATIAL:
			var body := MeshInstance3D.new()
			body.mesh = QuadMesh.new()
			body.material_override = mat
			return body
		Shader.MODE_CANVAS_ITEM:
			var layer := CanvasLayer.new()
			layer.layer = 128
			var patch := ColorRect.new()
			patch.size = Vector2(8, 8)
			patch.material = mat
			layer.add_child(patch)
			return layer
	return null

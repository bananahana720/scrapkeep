extends Node3D

# Draws a park's steep rock from tools/park_cliff_bake.gd in place of the smooth
# height map. The terrain leaves out what these tiles cover, see mask().

const Flora := preload("res://src/world/flora.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const ROCK := "res://assets/park/cliff_rock.gdshader"
# A park in the sky has another rock, see crag_shape.gd.
const PAINTS := {"granite": "res://assets/park/crag_rock.gdshader"}
const SIDE := 801
const HALF := 800.0
const MASK_CUTOFF := 220
const QUERY_CELL_M := 20.0
const DRAW_M := 1500.0

const FRAME_USEC := 1500

var _path := ""
var _pack: Resource
var _next := 0
var _paint := ShaderMaterial.new()


static func has_bake(map_id: String) -> bool:
	return FileAccess.file_exists("res://assets/park/%s/cliffs.json" % map_id)


# How far each point of the height map lies on a wall, as a picture for the terrain shader.
static func mask(map_id: String) -> Texture2D:
	var file := FileAccess.open_compressed("res://assets/park/%s/cliff_mask.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return null
	var image := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, file.get_buffer(SIDE * SIDE))
	# The small copies tell the terrain shader whether a wall is near.
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# Wraps a park's ground callable so plants placed where cliff_mask discards Terrain3D
# seat onto the drawn CliffSkin rock surface instead of floating above carved mesa lips.
static func drawn_ground(map_id: String, base_ground: Callable, stands: Array) -> Callable:
	if stands.is_empty() or not has_bake(map_id):
		return base_ground
	var mask_file := FileAccess.open_compressed("res://assets/park/%s/cliff_mask.bin" % map_id, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if mask_file == null:
		return base_ground
	var mask_buf := mask_file.get_buffer(SIDE * SIDE)
	mask_file.close()
	var need_cells := {}
	for stand: Array in stands:
		var sx := float(stand[1])
		var sz := float(stand[2])
		var cx := int(floorf(sx / QUERY_CELL_M))
		var cz := int(floorf(sz / QUERY_CELL_M))
		if _mask_at(mask_buf, sx, sz) > MASK_CUTOFF:
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					need_cells[Vector2i(cx + dx, cz + dz)] = true
	if need_cells.is_empty():
		return base_ground
	var pack := load("res://assets/park/%s/cliffs.res" % map_id) as Resource
	if pack == null or not pack.has_meta(&"tiles"):
		return base_ground
	var tri_grid := _index_cliff_tiles(pack.get_meta(&"tiles"), pack.get_meta(&"places"), need_cells)
	if tri_grid.is_empty():
		return base_ground
	return func(x: float, z: float, lift: float) -> Vector3:
		var base_at: Vector3 = base_ground.call(x, z, 0.0)
		if _mask_at(mask_buf, x, z) <= MASK_CUTOFF:
			return Vector3(x, base_at.y + lift, z)
		var cliff_y := _cliff_height_at(tri_grid, x, z, base_at.y)
		var y := cliff_y if cliff_y > -INF else base_at.y
		return Vector3(x, y + lift, z)


static func _mask_at(mask_buf: PackedByteArray, x: float, z: float) -> int:
	var mx := clampi(roundi((x + HALF) * 0.5), 0, SIDE - 1)
	var mz := clampi(roundi((z + HALF) * 0.5), 0, SIDE - 1)
	return mask_buf[mz * SIDE + mx]


static func _index_cliff_tiles(meshes: Array, places: PackedVector3Array, need_cells: Dictionary) -> Dictionary:
	var tri_grid := {}
	for i in meshes.size():
		var mesh := meshes[i] as ArrayMesh
		if mesh == null:
			continue
		var off := places[i]
		var box := mesh.get_aabb()
		box.position += off
		var bx0 := int(floorf(box.position.x / QUERY_CELL_M))
		var bx1 := int(floorf(box.end.x / QUERY_CELL_M))
		var bz0 := int(floorf(box.position.z / QUERY_CELL_M))
		var bz1 := int(floorf(box.end.z / QUERY_CELL_M))
		var overlaps := false
		for cx in range(bx0, bx1 + 1):
			for cz in range(bz0, bz1 + 1):
				if need_cells.has(Vector2i(cx, cz)):
					overlaps = true
					break
			if overlaps:
				break
		if not overlaps:
			continue
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var ntris := idx.size() / 3 if idx.size() > 0 else pts.size() / 3
			for t in ntris:
				var i0 := idx[t * 3] if idx.size() > 0 else t * 3
				var i1 := idx[t * 3 + 1] if idx.size() > 0 else t * 3 + 1
				var i2 := idx[t * 3 + 2] if idx.size() > 0 else t * 3 + 2
				var a := pts[i0] + off
				var b := pts[i1] + off
				var c := pts[i2] + off
				var cx0 := int(floorf(minf(a.x, minf(b.x, c.x)) / QUERY_CELL_M))
				var cx1 := int(floorf(maxf(a.x, maxf(b.x, c.x)) / QUERY_CELL_M))
				var cz0 := int(floorf(minf(a.z, minf(b.z, c.z)) / QUERY_CELL_M))
				var cz1 := int(floorf(maxf(a.z, maxf(b.z, c.z)) / QUERY_CELL_M))
				for cx in range(cx0, cx1 + 1):
					for cz in range(cz0, cz1 + 1):
						var key := Vector2i(cx, cz)
						if not need_cells.has(key):
							continue
						if not tri_grid.has(key):
							tri_grid[key] = []
						tri_grid[key].append([a, b, c])
	return tri_grid


static func _cliff_height_at(tri_grid: Dictionary, x: float, z: float, ref_y: float) -> float:
	var key := Vector2i(int(floorf(x / QUERY_CELL_M)), int(floorf(z / QUERY_CELL_M)))
	if not tri_grid.has(key):
		return -INF
	var best := -INF
	for tri: Array in tri_grid[key]:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var denom := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(denom) < 0.0001:
			continue
		var w0 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / denom
		var w1 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / denom
		var w2 := 1.0 - w0 - w1
		if w0 >= -0.001 and w1 >= -0.001 and w2 >= -0.001:
			var py := w0 * a.y + w1 * b.y + w2 * c.y
			if py <= ref_y + 2.0 and py > best:
				best = py
	return best


func start(map_id: String, threaded: bool) -> void:
	name = "Cliffs"
	# A park behind the menu or a pause goes on loading.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_paint.shader = load(PAINTS.get(ParkDefs.ROCK_OF.get(map_id, ""), ROCK))
	_path = "res://assets/park/%s/cliffs.res" % map_id
	if threaded and ResourceLoader.exists(_path):
		BackgroundLoads.request(_path)
	else:
		_pack = load(_path)
		_path = ""
		_hang(-1)
	set_process(not is_ready())


# The heights tell the rock what a lens inside it would see from behind.
func set_solid(heights: PackedFloat32Array) -> void:
	if heights.size() == SIDE * SIDE:
		_paint.set_shader_parameter("solid", ImageTexture.create_from_image(
			Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_RF, heights.to_byte_array())))


func is_ready() -> bool:
	return _path.is_empty() and _pack == null


# Hangs all that is left at once. A park that is shown now cannot wait for more frames.
func finish() -> void:
	if not _path.is_empty():
		_pack = BackgroundLoads.take(_path)
		_path = ""
	if _pack != null:
		_hang(-1)
	set_process(false)


func _process(_delta: float) -> void:
	if not _path.is_empty():
		if BackgroundLoads.status(_path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_pack = BackgroundLoads.take(_path)
		_path = ""
	_hang(Time.get_ticks_usec() + FRAME_USEC)
	set_process(not is_ready())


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
		Flora.perch(self, _pack.get_meta(&"plants"))
	_pack = null

extends RefCounted

const ParkDefs := preload("res://src/core/park_defs.gd")
const RockBeds := preload("res://src/core/rock_beds.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const LayeredTextures := preload("res://src/core/layered_textures.gd")
const BED_PIXELS_PER_METRE := 20

# Dry granite seen without the scans, on the title.
const GRANITE_PLAIN := "res://assets/textures/surfaces/granite_plain%s.webp"
const POST_FOOT_M := 5.0
const DEPOSIT_SIDE := 801
# So far from a ball's track the road has no ruts, and from there on it has them all again.
const RUTS_GONE_M := 8.0
const RUTS_BACK_M := 16.0
const WORKS_SIDE := 1024
const WORKS_LAYERS := 2
const WORKS_HEADER := 8
const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const STACK := "res://assets/textures/surfaces/%s_%s.webp"

static var _active: RefCounted
static var _model_materials := {}

var _row: Dictionary
var _asked := {}
var _scans: Dictionary[String, TextureLayered] = {}
var _ah: TextureLayered
var _nr: TextureLayered
var _bedding: ImageTexture
# What _bedding is made of, to send it once more.
var _strip: Image
var _deposits: Texture2D
var _lava: Texture2D
var _works: TextureLayered
var _works_rect := Vector4.ZERO
var _tops: Texture2D
var _cover: Texture2D
var _burnt := Vector4.ZERO


# Call once on an instantiated glTF, before batching it. Override the
# instance, never the imported mesh shared with other scenes.
static func dress(root: Node) -> void:
	if root is GeometryInstance3D and root.material_override != null:
		var whole := model_rock(root.material_override)
		if whole != null:
			root.material_override = whole
	elif root is MeshInstance3D and root.mesh != null:
		for i in root.mesh.get_surface_count():
			var rock := model_rock(root.get_active_material(i))
			if rock != null:
				root.set_surface_override_material(i, rock)
	elif root is MultiMeshInstance3D and root.multimesh != null:
		var mesh: Mesh = root.multimesh.mesh
		if mesh != null and mesh.get_surface_count() == 1:
			var batch := model_rock(mesh.surface_get_material(0))
			if batch != null:
				root.material_override = batch
	for child in root.get_children():
		dress(child)


static func dress_secret(root: Node) -> void:
	dress(root)
	load("res://src/presentation/camp_surfaces.gd").dress_secret_slots(root)


static func model_rock(source: Material) -> ShaderMaterial:
	return rock(source.resource_name) if source != null else null


# The one shared stone by the name of its surface, or null for a name that is no stone.
static func rock(slot: String) -> ShaderMaterial:
	if slot not in ["world_rock", "world_rock_loose"]:
		return null
	if not _model_materials.has(slot):
		var material := ShaderMaterial.new()
		material.shader = load("res://assets/shaders/world_rock.gdshader")
		material.set_shader_parameter("loose", slot == "world_rock_loose")
		material.set_shader_parameter("lens_fade", Vector2(-1.0, 0.0))
		material.resource_name = slot
		_model_materials[slot] = material
	return _model_materials[slot]


# Granite for a place where no park's scans are loaded. One tile of the scan from three sides, in metres of the model.
static func plain_granite(source: BaseMaterial3D) -> BaseMaterial3D:
	var material := source.duplicate() as BaseMaterial3D
	# On rock the vertex colours are a mask for its shader.
	material.vertex_color_use_as_albedo = false
	material.albedo_color = Color(0.62, 0.60, 0.57)
	material.albedo_texture = load(GRANITE_PLAIN % "")
	material.normal_enabled = true
	material.normal_texture = load(GRANITE_PLAIN % "_n")
	material.normal_scale = 1.6
	material.uv1_triplanar = true
	material.uv1_triplanar_sharpness = 6.0
	material.uv1_scale = Vector3.ONE / 20.0
	material.roughness = 0.92
	return material


# The rock of the world the player is in, for a model that carries plain paint where others have a mask.
# It follows the model through a tilt.
static func unpainted_rock() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load("res://assets/shaders/world_rock.gdshader")
	material.set_shader_parameter("loose", true)
	material.set_shader_parameter("lens_fade", Vector2(-1.0, 0.0))
	material.set_shader_parameter("painted", false)
	return material


# The rock of a standing post. In a granite world its painted varnish gives way to a dark foot.
static func post_rock(source: Material) -> ShaderMaterial:
	var rock := model_rock(source)
	if rock == null:
		return null
	var slot := rock.resource_name + "_post"
	if not _model_materials.has(slot):
		var post := rock.duplicate() as ShaderMaterial
		post.resource_name = slot
		post.set_shader_parameter("foot_m", POST_FOOT_M)
		_model_materials[slot] = post
	return _model_materials[slot]


static func is_granite(id: String) -> bool:
	return ParkDefs.SURFACES.get(id, {}).has("tops")


# Single-draw granite + north-side moss + mast + iron eye + cream hook band for Islands anchor cairns.
static func cairn_granite() -> ShaderMaterial:
	var slot := "anchor_cairn_granite"
	if not _model_materials.has(slot):
		var material := ShaderMaterial.new()
		material.resource_name = slot
		material.shader = load("res://assets/shaders/anchor_cairn.gdshader")
		_model_materials[slot] = material
	return _model_materials[slot]


static func rock_material(id: String) -> ShaderMaterial:
	var row: Dictionary = ParkDefs.SURFACES.get(id, {})
	if not row.has("rock_shader"):
		return null
	var rock := ShaderMaterial.new()
	rock.shader = load(row.rock_shader)
	return rock


# What load_park reads, for whoever reads it in beforehand.
static func files(id: String) -> Array[String]:
	if not ParkDefs.SURFACES.has(id):
		return []
	return [STACK % [ParkDefs.SURFACES[id].stack, "ah"], STACK % [ParkDefs.SURFACES[id].stack, "nr"]]  # gone-name-ok


# On the main thread, before load_park runs on a pool thread. A file that a pool thread loads for itself can be read
# twice (Godot 4.7.2): the thread may later pick up the job the engine queued for it. The second copy is freed at once,
# and of a texture with layers the graphics driver can still be waiting for some. That crashes the first load.
func ask(id: String) -> void:
	for path in files(id):
		if ResourceLoader.has_cached(path):
			_scans[path] = BackgroundLoads.scan(path)
		else:
			BackgroundLoads.claim(_asked, path)


func has_arrived() -> bool:
	return not _asked.keys().any(func(path: String) -> bool: return BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS)


# Whatever is still on its way is waited for. One that failed gets a second try here, because load_park may run on a
# pool thread, where no scan is read.
func receive() -> void:
	for path: String in _asked.keys():
		var arrived := BackgroundLoads.take_claimed(_asked, path) as TextureLayered
		_scans[path] = arrived if is_instance_valid(arrived) else BackgroundLoads.scan(path)


# `tracks` are lines of [x, z] that a ball left.
func load_park(id: String, rows: Array, tracks: Array = []) -> void:
	_row = ParkDefs.SURFACES.get(id, {})
	if _row.is_empty() or not ResourceLoader.exists(STACK % [_row.stack, "ah"]):  # gone-name-ok
		return
	for path in files(id):
		if not _scans.has(path):
			_scans[path] = BackgroundLoads.scan(path)
	_ah = _scans[files(id)[0]]
	_nr = _scans[files(id)[1]]
	_strip = _bed_strip()
	_bedding = ImageTexture.create_from_image(_strip)
	_deposits = _read_deposits(id) if _row.get("deposits", true) else null
	if _row.has("column_m"):
		_lava = _lava_field(rows)
	_read_works("res://assets/park/%s/works.bin" % id)
	if _row.has("tops"):
		_tops = load(_row.tops)
	for row: Dictionary in rows:
		if String(row["id"]) == String(_row.get("burnt", "")):
			_burnt = Vector4(row.at[0], row.at[1], float(row["size"][0]) * 0.5, 0.0)
	_cover = cover_map(rows, _row, tracks) if _row.has("tops") or not tracks.is_empty() else _bare()


static func _bare() -> Texture2D:
	return ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGB8))


# What lies on the rock, on the grid of the deposits: paving red, the ground beside a ball's track green, canvas blue.
# Canvas wraps its own edge, so it reaches one sample further out than the deck.
static func cover_map(rows: Array, spec: Dictionary, tracks: Array) -> Texture2D:
	var map := Image.create(DEPOSIT_SIDE, DEPOSIT_SIDE, false, Image.FORMAT_RGB8)
	for kind: Array in [["paved", Color.RED, 0.0], ["canvas", Color.BLUE, 4.0]]:
		var ids: Array = spec.get(kind[0], [])
		for row: Dictionary in rows:
			if not ids.has(row["id"]):
				continue
			var frame := ParkStamps.frame(row)
			frame.length = float(frame.length) + 2.0 * float(kind[2])
			frame.width = float(frame.width) + 2.0 * float(kind[2])
			var box := PackedFloat64Array(ParkStamps.bounds(frame))
			var half := DEPOSIT_SIDE >> 1
			for z in range(maxi(0, ceili(box[1] * 0.5) + half), mini(DEPOSIT_SIDE, floori(box[3] * 0.5) + half + 1)):
				for x in range(maxi(0, ceili(box[0] * 0.5) + half), mini(DEPOSIT_SIDE, floori(box[2] * 0.5) + half + 1)):
					if ParkStamps.inside(frame, (x - half) * 2.0, (z - half) * 2.0):
						map.set_pixel(x, z, kind[1])
	for track: Array in tracks:
		for i in range(1, track.size()):
			_clear_beside(map, Vector2(track[i - 1][0], track[i - 1][1]), Vector2(track[i][0], track[i][1]))
	return ImageTexture.create_from_image(map)


static func _clear_beside(map: Image, from: Vector2, to: Vector2) -> void:
	var half := Vector2.ONE * (DEPOSIT_SIDE >> 1)
	var reach := Vector2.ONE * RUTS_BACK_M
	var lo := ((from.min(to) - reach) * 0.5 + half).ceil().max(Vector2.ZERO)
	var hi := ((from.max(to) + reach) * 0.5 + half).floor().min(Vector2.ONE * (DEPOSIT_SIDE - 1))
	for z in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var at := (Vector2(x, z) - half) * 2.0
			var here := map.get_pixel(x, z)
			here.g = maxf(here.g, 1.0 - smoothstep(RUTS_GONE_M, RUTS_BACK_M, at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to))))
			map.set_pixel(x, z, here)


# Store proximity to the flow on the same two-metre grid as deposits.
# One continuous seam crosses the joints of the stamped half-pipes.
static func _lava_field(rows: Array) -> Texture2D:
	const RADIUS := 8.0
	const END_OVERLAP_M := 7.0
	var map := Image.create(DEPOSIT_SIDE, DEPOSIT_SIDE, false, Image.FORMAT_R8)
	for row: Dictionary in rows:
		if String(row.get("recipe", "")) != "lava_channel" or String(row.get("stamp", "")) != "wash":
			continue
		var centre := Vector2(row.at[0], row.at[1]) * 0.5 + Vector2.ONE * (DEPOSIT_SIDE >> 1)
		var angle := deg_to_rad(float(row.yaw_deg))
		# Stop at the midpoint of the overlap so the seam turns at the joint.
		var span := Vector2(sin(angle), cos(angle)) * ((float(row["size"][0]) * 0.5 - END_OVERLAP_M) * 0.5)
		var extent := span.abs() + Vector2.ONE * (RADIUS * 0.5)
		var lo := (centre - extent).floor().max(Vector2.ZERO)
		var hi := (centre + extent).ceil().min(Vector2.ONE * (DEPOSIT_SIDE - 1))
		for z in range(int(lo.y), int(hi.y) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				var p := Vector2(x, z)
				var bed := Geometry2D.get_closest_point_to_segment(p, centre - span, centre + span)
				var heat := 1.0 - 2.0 * bed.distance_to(p) / RADIUS
				if heat > map.get_pixel(x, z).r:
					map.set_pixel(x, z, Color(heat, 0.0, 0.0))
	return ImageTexture.create_from_image(map)


static func _read_deposits(id: String) -> Texture2D:
	var path := "res://assets/park/%s/deposits.bin" % id
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if not is_instance_valid(file) or file.get_length() != DEPOSIT_SIDE * DEPOSIT_SIDE * 4:
		push_error("Missing or invalid park surface map %s" % path)
		return null
	var pixels := file.get_buffer(file.get_length())
	var image := Image.create_from_data(DEPOSIT_SIDE, DEPOSIT_SIDE, false, Image.FORMAT_RGBA8, pixels)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# Ruts, spill, brine and bench lips, see tools/park_works.gd.
# A park that was never dug has no such map.
func _read_works(path: String) -> void:
	_works = works_map(path)
	if is_instance_valid(_works):
		_works_rect = _works.get_meta("rect")


# Its place in the park is its "rect". Null when there is none.
static func works_map(path: String) -> TextureLayered:
	if not FileAccess.file_exists(path):
		return null
	var kept_as := "works:" + FileAccess.get_sha256(path)
	var kept := LayeredTextures.again(kept_as)
	if is_instance_valid(kept):
		return kept
	var bytes := WORKS_SIDE * WORKS_SIDE * 4
	var file := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if not is_instance_valid(file) or file.get_length() != WORKS_HEADER + bytes * WORKS_LAYERS:
		push_error("Invalid park works map %s" % path)
		return null
	var rect := Vector4(file.get_float(), file.get_float(), WORKS_SIDE, WORKS_SIDE)
	var layers: Array[Image] = []
	for i in WORKS_LAYERS:
		var image := Image.create_from_data(WORKS_SIDE, WORKS_SIDE, false, Image.FORMAT_RGBA8, file.get_buffer(bytes))
		image.generate_mipmaps()
		layers.append(image)
	var works := Texture2DArray.new()
	works.create_from_images(layers)
	works.set_meta("rect", rect)
	LayeredTextures.keep(kept_as, works)
	return works


# Five centimetres per texel keeps thin dark joints visible up close.
# Row one records bed identity and distance below the last hard lip.
# Walk down twice to carry over ledges from the previous period.
static func _bed_strip() -> Image:
	var width := roundi(RockBeds.PERIOD * BED_PIXELS_PER_METRE)
	var strip := Image.create(width, 2, false, Image.FORMAT_RGBA8)
	for bed: Dictionary in RockBeds.ROWS:
		var x := roundi(float(bed.height) * BED_PIXELS_PER_METRE)
		var span := roundi(float(bed.thickness) * BED_PIXELS_PER_METRE)
		var rock := Color(bed.color, bed.hardness)
		strip.fill_rect(Rect2i(x, 0, span, 1), rock)
		strip.fill_rect(Rect2i(x, 0, 2, 1), rock.darkened(0.42))
	var below := width
	for i in range(2 * width - 1, -1, -1):
		var x := posmod(i, width)
		var here := strip.get_pixel(x, 0).a
		var above := strip.get_pixel(posmod(x + 1, width), 0).a
		below += 1
		if above >= 0.60 and here < 0.60:
			below = 0
		if i < width:
			var distance := minf(1.0, float(below) / (15.0 * BED_PIXELS_PER_METRE))
			strip.set_pixel(x, 1, Color(here, distance, 0.0))
	return strip


# The next park can finish loading while the player is still in this one.
func activate() -> void:
	if _active == self:
		return
	if _ah == null or _nr == null:
		reset()
		return
	_active = self
	LayeredTextures.watch()
	RenderingServer.global_shader_parameter_set(&"world_ah", _ah)
	RenderingServer.global_shader_parameter_set(&"world_nr", _nr)
	RenderingServer.global_shader_parameter_set(&"world_deposits", _deposits)
	RenderingServer.global_shader_parameter_set(&"world_lava", _lava)
	RenderingServer.global_shader_parameter_set(&"world_works", _works)
	RenderingServer.global_shader_parameter_set(&"world_works_rect", _works_rect if _works != null else Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_tops", _tops)
	RenderingServer.global_shader_parameter_set(&"world_cover", _cover)
	RenderingServer.global_shader_parameter_set(&"world_burnt", _burnt)
	RenderingServer.global_shader_parameter_set(&"world_bedding", _bedding)
	RenderingServer.global_shader_parameter_set(&"world_dip", RockBeds.DIP)
	RenderingServer.global_shader_parameter_set(&"world_floor_layers", _row.floor)
	RenderingServer.global_shader_parameter_set(&"world_column_m", _row.get("column_m", 0.0))
	RenderingServer.global_shader_parameter_set(&"world_excavation", _row.get("excavation", Vector3.ZERO))
	RenderingServer.global_shader_parameter_set(&"world_beds", _row.beds)
	RenderingServer.global_shader_parameter_set(&"world_granite", 1.0 if _tops != null else 0.0)


# Main thread, once the big uploads of a park are through. Godot 4.7.2 waits a second for an earlier upload and then
# writes over it, sent or not. Every rock takes its colour from this strip of a few kilobytes, so without it the cliffs
# stay black for the whole run.
func send_again() -> void:
	if is_instance_valid(_bedding):
		_bedding.update(_strip)


# Whether this row's scans are the ones on the card.
func is_active() -> bool:
	return _active == self


# Whose scans are on the card, null for nobody's.
static func active() -> RefCounted:
	return _active


func release() -> void:
	BackgroundLoads.drop_claims(_asked)
	if _active == self:
		reset()


static func reset() -> void:
	_model_materials.clear()
	if _active == null:
		return
	RenderingServer.global_shader_parameter_set(&"world_column_m", 0.0)
	RenderingServer.global_shader_parameter_set(&"world_excavation", Vector3.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_beds", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_granite", 0.0)
	RenderingServer.global_shader_parameter_set(&"world_floor_layers", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_deposits", null)
	RenderingServer.global_shader_parameter_set(&"world_lava", null)
	RenderingServer.global_shader_parameter_set(&"world_works", null)
	RenderingServer.global_shader_parameter_set(&"world_works_rect", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_tops", null)
	RenderingServer.global_shader_parameter_set(&"world_cover", null)
	RenderingServer.global_shader_parameter_set(&"world_burnt", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_bedding", null)
	RenderingServer.global_shader_parameter_set(&"world_dip", Vector2.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_ah", null)
	RenderingServer.global_shader_parameter_set(&"world_nr", null)
	_active = null

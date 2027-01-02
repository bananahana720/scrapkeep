extends Node3D

# Real ground from a park's edge to the horizon: a collar that meets the park's own rim and
# two wider rings the parks of one world share. tools/far_land.py makes the shapes and maps.
# Every ring is cut into slices and only those in view are drawn. One bundle a park (tools/far_bundle.py)
# loads and unpacks on a worker thread with the park. No collision, no shadows.

const BackgroundLoads := preload("res://src/core/background_loads.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const RockBeds := preload("res://src/core/rock_beds.gd")
const LayeredTextures := preload("res://src/core/layered_textures.gd")
const StepList := preload("res://src/core/step_list.gd")

const NAME := "FarLand"
const DIR := "res://assets/far/"
const LAND := "res://assets/shaders/far_land.gdshader"
# The scans and where in their width the sun stands (tools/far_sky.py prints it).
const SKIES := {"dawn": 0.6068, "morning": 0.5972, "noon": 0.5951, "afternoon": 0.6003, "golden": 0.6383, "dusk": 0.6012, "evening": 0.6}
# The last light over Camp, after its own sun has left the ground.
const LATE := {"rotation": Vector3(-4.0, 110.0, 0.0), "colour": Color("ff8f4e"), "energy": 1.9}
# land: the world's shared rings, turned by quarter turns and set at a height to suit the park. A park in the clouds has
# no collar: its rock ends in the cloud, then pillars stand in it out to the ring's tables. air and haze: how thick
# and of what tint its haze is. haze_most: the brightest it gets before the sun.
# home: where the middle of the place lies. sun: a sun of its own, where the place itself is already in shade.
# Without land a park is closed all round, and only its openings show sky.
# peak: where a peak stands straight ahead (looking to +z), and the first look, which keeps its sky clear of it.
# beds: the rock is the country of src/core/rock_beds.gd. lake: height of the drowned valley's water on that land. sea: height of the cloud sea.
const ROWS := {
	"park_dam": {"land": "plateau", "sky": "dawn", "beds": true, "lake": 124.0},
	"park_flume": {"land": "plateau", "sky": "morning", "turn": 1, "y": -92.0, "beds": true, "lake": 124.0},
	"park_pit": {"land": "mine", "sky": "noon", "mined": true},
	"park_sinkhole": {"sky": "afternoon"},
	"park_islands": {"land": "high", "sky": "golden", "sea": -32.0, "y": 290.0, "air": 0.00018, "haze": Color(1.05, 1.0, 0.94), "haze_most": 0.9, "signs": true, "peak": {"ahead_from": Vector3(0, 52, 512), "clear_from": Vector3(0, 102, -704)}},
	"park_crown": {"land": "high", "sky": "dusk", "turn": 1, "sea": -32.0, "y": 290.0, "air": 0.00022, "haze": Color(1.08, 1.02, 0.97), "towers": true},
	"hole": {"land": "plateau", "sky": "golden", "y": -162.0, "beds": true, "lake": 124.0},
	"camp": {"land": "plateau", "sky": "evening", "y": -150.0, "beds": true, "home": Vector3(3000.0, 0.0, 3000.0), "sun": LATE},
}
# What the far shaders call the sky values of a look (time_sky.gdshader).
const OWN_SKY := {"own_sky": "own_sky", "own_top": "top_tint", "own_horizon": "horizon_tint", "own_recolor": "recolor",
	"own_highlight": "highlight", "own_energy": "energy"}
# Each ring's half width, its first layer of shape (slopes, open sky, shore), its sun layer in the park's own file
# and its marks: washes and tracks, or in mining country spoil at 0 and lava at 1.
const LEVELS := {"Collar": [1400.0, 2, 6, 7], "Near": [3072.0, 0, 1, 4], "Wide": [12288.0, 0, 0, 4]}
# Up to how many metres a pillar of size 1 shows each of its meshes. The last goes on to the horizon.
const PILLAR_NUMBERS := 7
const PILLAR_LEVELS := [620.0, 1300.0, INF]
# How long a picture may take over the pieces of a land that stands up by itself: little while the ball is still in the
# park before, more once this land is the one to look at.
const EARLY_USEC := 2000
const HERE_USEC := 8000

var _bundle := ""
# A map's land brought in ahead of its standing: the file by the background loader, the pictures
# unpacked on a worker, so that finish() only has the nodes left to make. Main thread only.
class Ahead:
	var claims := {}
	var files := {}
	var maps := {}
	var task := -1


static var _ahead: Dictionary[String, Ahead] = {}
# Maps whose pictures a finish() had to unpack on the main thread, for tests.
static var unpacked_in_place := 0
static var _sun_found: DirectionalLight3D
static var _searched_at := -1

var _files := {}
var _maps := {}
var _unpacking := -1
# What is left to stand up, and whether somebody else goes through it.
var _steps: StepList
var _led := false
var _stands := false
# The ball is still in the park before.
var _early := false
var _row: Dictionary
var _map := ""
var _paints: Array[ShaderMaterial] = []
var _slices: Array[MeshInstance3D] = []
var _environment: Environment
var _seen := []
var _guests: Array[MeshInstance3D] = []
# The cloud as it looks to a lens under its top.
var _inside: MeshInstance3D
# The clock towers, which only an arena behind the park shows, and what their lights do.
var _towers: MeshInstance3D
var _lights: Tween
# Each pillar: its stone, its trees, how large it stands, the meshes of both at each level, and the level it shows.
var _pillars := []


# `guests` are views of the place's own that stand out there, drawn in this land's light and air.
static func stand(stage_root: Node3D, map: String, environment: Environment, guests: Array[MeshInstance3D] = []) -> void:
	var there := stage_root.get_node_or_null(NAME) if stage_root != null else null
	if not ROWS.has(map) or stage_root == null or there != null:
		for view in guests:
			view.free()
		if there != null:
			there.arrive(environment)
		return
	var land: Node3D = new()
	land.name = NAME
	stage_root.add_child(land)
	land._guests = guests
	land.start(map, environment)


# The land of a park the ball is not in yet: it loads, unpacks and stands up behind what goes on here.
static func stand_ahead(stage_root: Node3D, map: String) -> void:
	if not ROWS.has(map) or stage_root == null or stage_root.get_node_or_null(NAME) != null:
		return
	var land: Node3D = new()
	land.name = NAME
	stage_root.add_child(land)
	land._early = true
	land.start(map, null)


# The ball is here now, and so are this park's sun and air.
func arrive(environment: Environment) -> void:
	if not _early:
		return
	_early = false
	_environment = environment
	_seen.clear()
	follow_light()
	_enter_tree()


# An arena that hides its stage takes the stage's land along, and with it come the clock towers. An arena without a
# stage behind it gets land of its own.
static func lend(stage_root: Node3D, arena: Node3D, map: String, environment: Environment) -> Node3D:
	var land := stage_root.get_node_or_null(NAME) as Node3D if stage_root != null else null
	if land == null:
		stand(arena, map, environment)
		land = arena.get_node_or_null(NAME)
		if land != null:
			land.top_level = true
	else:
		land.finish()
		land.reparent(arena)
	if land != null:
		# The stage may already have sunk out of sight. The land stays where it belongs.
		land.global_transform = Transform3D.IDENTITY
		land.show_towers(true)
	return land


# The arena's own land goes with the arena, and so does land whose stage is gone or has new land by now.
func give_back(stage_root: Node3D) -> void:
	show_towers(false)
	if top_level or stage_root == null or stage_root.has_node(NAME):
		queue_free()
	else:
		# The whole game may be on its way out, and then the land has no place in the world to keep.
		reparent(stage_root, false)
		transform = Transform3D.IDENTITY


func show_towers(shown: bool) -> void:
	_row.towers_shown = shown
	if _lights != null:
		_lights.kill()
	if _towers != null:
		_towers.visible = shown
		_towers.material_override.set_shader_parameter("lights", 1.0)


# The one switch for whoever wins out there: every light goes down one notch and stays there.
func lights_down() -> void:
	const NOTCH := 0.22
	const SECONDS := 3.5
	if _towers == null:
		return
	if _lights != null:
		_lights.kill()
	_lights = create_tween()
	_lights.tween_property(_towers.material_override, "shader_parameter/lights", NOTCH, SECONDS).set_trans(Tween.TRANS_SINE)


func start(map: String, environment: Environment) -> void:
	LayeredTextures.watch()
	_map = map
	_row = ROWS[map].duplicate()
	_environment = environment
	var path := DIR + map + ".tres"
	var ahead: Ahead = _ahead.get(map)
	if ahead != null and ahead.task >= 0:
		_files = ahead.files
		_maps = ahead.maps
		_unpacking = ahead.task
		_bundle = path
		_ahead.erase(map)
	elif ResourceLoader.exists(path):
		BackgroundLoads.request(path)
		_bundle = path
		# Still on its way: this land has asked for itself now, so the earlier claim goes without a wait.
		if ahead != null:
			BackgroundLoads.drop_claims(ahead.claims)
			_ahead.erase(map)


# One step of bringing a map's land in ahead; true once its pictures are unpacked. Call it again until then.
static func bring_ahead(map: String) -> bool:
	var path := DIR + map + ".tres"
	var ahead: Ahead = _ahead.get(map)
	if ahead == null:
		if not ResourceLoader.exists(path):
			return true
		ahead = Ahead.new()
		_ahead[map] = ahead
		BackgroundLoads.claim(ahead.claims, path)
		return false
	if ahead.task >= 0:
		return WorkerThreadPool.is_task_completed(ahead.task)
	if BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	var bundle := BackgroundLoads.take_claimed(ahead.claims, path)
	ahead.files = bundle.get_meta("files") if bundle != null else {}
	ahead.task = WorkerThreadPool.add_task(_unpack_ahead.bind(ahead.files, ahead.maps, BackgroundLoads.lanes() > 0), false, "far land maps")
	return false


# A shader is read when it is first asked for its id, and one of these takes up to 20 ms. So that happens here,
# where loads may run on a worker at all.
static func _unpack_ahead(kept: Dictionary, into: Dictionary, shaders: bool) -> void:
	unpack(kept, into)
	if not shaders:
		return
	for part in kept.values():
		if part is Shader:
			part.get_rid()


# Gives back what was brought in and not stood. False while a load or an unpack is still under way:
# ending either would hold the main thread, so ask again in a later frame.
static func give_up_ahead() -> bool:
	for map: String in _ahead.keys():
		var ahead: Ahead = _ahead[map]
		var path := DIR + map + ".tres"
		if ahead.task >= 0:
			if not WorkerThreadPool.is_task_completed(ahead.task):
				continue
			WorkerThreadPool.wait_for_task_completion(ahead.task)
		elif BackgroundLoads.status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		BackgroundLoads.drop_claims(ahead.claims)
		_ahead.erase(map)
	return _ahead.is_empty()


static func brought_ahead() -> Array[String]:
	return _ahead.keys()


# The same, waiting for what is under way: for leaving the game.
static func release_ahead() -> void:
	for ahead: Ahead in _ahead.values():
		if ahead.task >= 0:
			WorkerThreadPool.wait_for_task_completion(ahead.task)
		BackgroundLoads.drop_claims(ahead.claims)
	_ahead.clear()


static func reset_for_tests() -> void:
	release_ahead()
	_ahead.clear()
	unpacked_in_place = 0
	_sun_found = null
	_searched_at = -1


# What a map's far land is loaded from, for whoever means to have it in hand early.
static func files(map: String) -> Array[String]:
	return [DIR + map + ".tres"]


func is_ready() -> bool:
	return _stands


func is_coming() -> bool:
	return not _bundle.is_empty() or (_steps != null and not _steps.is_done())


# Whether there is still something to load or unpack before it stands.
func is_pending() -> bool:
	return not is_ready() and is_coming()


func _process(_delta: float) -> void:
	prepare_frame()


func prepare_frame() -> void:
	if not is_ready():
		if _led or not is_coming():
			return
		if _steps != null:
			_stand_a_little()
			return
		if _unpacking < 0:
			if BackgroundLoads.status(_bundle) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return
			_take()
			_unpacking = WorkerThreadPool.add_task(_unpack_ahead.bind(_files, _maps, BackgroundLoads.lanes() > 0), false, "far land maps")
		if WorkerThreadPool.is_task_completed(_unpacking):
			_steps = StepList.new([_open] as Array[Callable])
		return
	follow_light()


func _stand_a_little() -> void:
	if _early and BuildBudget.priority_active():
		return
	while not _steps.is_done() and BuildBudget.has_room(EARLY_USEC if _early else HERE_USEC):
		var from := Time.get_ticks_usec()
		_steps.step()
		BuildBudget.record(Time.get_ticks_usec() - from)


# Taken here: the unpacking runs on a worker, and loads belong to the main thread.
func _take() -> void:
	var bundle := BackgroundLoads.take(_bundle)
	_files = bundle.get_meta("files") if bundle != null else {}


# Pictures become grey tiles on the card, one byte a pixel. The horizon's four quarters become one.
static func unpack(files: Dictionary, into: Dictionary) -> void:
	for key: String in files:
		if key == "stand":
			into.sea_banks = _banks(files.stand)
			into.sea_sheet = _sea_sheet()
		if key == "pillar_solids":
			into[key] = files[key].map(_solid)
		if not key.ends_with("_maps"):
			continue
		if key == "sky_maps":
			into[key] = _round(files[key])
			continue
		var kept_as := LayeredTextures.content_name(key, files[key])
		var kept := LayeredTextures.again(kept_as)
		if is_instance_valid(kept):
			into[key] = kept
			continue
		var tiles: Array[Image] = []
		for picture: Image in files[key]:
			var across := 2 if key in ["own_maps", "sea_maps"] else 1
			var side := floori(float(picture.get_width()) / across)
			for i in across * across:
				var tile := picture.get_region(Rect2i(posmod(i, across) * side, floori(float(i) / across) * side, side, side))
				tile.convert(Image.FORMAT_L8)
				tile.generate_mipmaps()
				tiles.append(tile)
		var stack := Texture2DArray.new()
		stack.create_from_images(tiles)
		LayeredTextures.keep(kept_as, stack)
		into[key] = stack


# A picture of 16 by 16 layers of height becomes a block of distances to the stone.
static func _solid(picture: Image) -> ImageTexture3D:
	const ACROSS := 16
	var side := picture.get_width() >> 4
	var layers: Array[Image] = []
	for i in ACROSS * ACROSS:
		var layer := picture.get_region(Rect2i((i & 15) * side, (i >> 4) * side, side, side))
		layer.convert(Image.FORMAT_L8)
		layers.append(layer)
	var block := ImageTexture3D.new()
	block.create(Image.FORMAT_L8, side, side, layers.size(), false, layers)
	return block


# Where cloud piles up: a soft mound round every pillar's foot, pushed against the wind. As wide as SEA_BANKS_M.
static func _banks(stand: PackedFloat32Array) -> ImageTexture:
	const WIDE_M := 5200.0
	const SIDE := 512
	const WIND := Vector2(0.92, 0.39)
	const ROOM := 95.0
	var high := PackedByteArray()
	high.resize(SIDE * SIDE)
	for at in range(0, stand.size(), PILLAR_NUMBERS):
		var size := stand[at + 5]
		var middle := Vector2(stand[at + 1], stand[at + 3]) - WIND * 38.0 * size
		var reach := ROOM * size
		var from := (middle - Vector2.ONE * reach) / WIDE_M * SIDE + Vector2.ONE * SIDE * 0.5
		var to := (middle + Vector2.ONE * reach) / WIDE_M * SIDE + Vector2.ONE * SIDE * 0.5
		for j in range(maxi(0, int(from.y)), mini(SIDE, int(to.y) + 1)):
			for i in range(maxi(0, int(from.x)), mini(SIDE, int(to.x) + 1)):
				var off := Vector2((i + 0.5) / SIDE - 0.5, (j + 0.5) / SIDE - 0.5) * WIDE_M - middle
				var mound := int(255.0 * smoothstep(1.0, 0.15, off.length() / reach))
				high[j * SIDE + i] = maxi(high[j * SIDE + i], mound)
	return ImageTexture.create_from_image(Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_L8, high))


static func _round(quarters: Array) -> ImageTexture:
	var size: Vector2i = quarters[0].get_size()
	var whole := Image.create_empty(size.x * quarters.size(), size.y, false, Image.FORMAT_L8)
	for i in quarters.size():
		var quarter: Image = quarters[i].duplicate()
		quarter.convert(Image.FORMAT_L8)
		whole.blit_rect(quarter, Rect2i(Vector2i.ZERO, size), Vector2i(i * size.x, 0))
	return ImageTexture.create_from_image(whole)


func finish() -> void:
	if is_ready() or not is_coming():
		return
	if _steps == null:
		_steps = StepList.new([_open] as Array[Callable])
	_steps.finish()


# finish() in pieces, for whoever has frames to spread it over. From here on the land does none of them by itself.
func standing() -> Array[Callable]:
	if is_ready() or not is_coming():
		return []
	_led = true
	if _steps == null:
		_steps = StepList.new([_open] as Array[Callable])
	return [_next_piece]


func _next_piece() -> Array[Callable]:
	_steps.step()
	return [] if _steps.is_done() else [_next_piece]


func _open() -> Array[Callable]:
	if _unpacking < 0:
		_take()
		unpacked_in_place += 1
		unpack(_files, _maps)
	else:
		WorkerThreadPool.wait_for_task_completion(_unpacking)
		_unpacking = -1
	_bundle = ""
	var pieces: Array[Callable] = []
	for ring: String in LEVELS:
		pieces.append(_ring.bind(ring))
	pieces.append_array(StepList.each(_files.get("works", []), _stand_works))
	if _row.has("lake"):
		pieces.append(_fill_lake)
	if _files.has("towers"):
		pieces.append(_stand_towers)
	pieces.append_array(StepList.each(_files.get("signs", []), _stand_signs))
	if _row.has("sea"):
		pieces.append_array([_stand_pillars, _spread_sea] as Array[Callable])
	pieces.append_array([_seat_guests, _dome, _light_up] as Array[Callable])
	return pieces


func _stand_works(scene: PackedScene) -> void:
	var works := scene.instantiate()
	for view: MeshInstance3D in works.find_children("*", "MeshInstance3D", true, false):
		view.material_override = _iron()
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(works)


func _fill_lake() -> void:
	const MIDDLE := Vector2(700, 6560)
	var level := _placed() * Vector3(MIDDLE.x, _row.lake, MIDDLE.y)
	for paint in _paints:
		paint.set_shader_parameter("lake_level", level.y)
	var water := _sheet("Lake", _files.water_shader, Vector2(9000, 11500), Vector2i(11, 13), level)
	water.set_shader_parameter("sheet_at", MIDDLE)
	water.set_shader_parameter("clear", _maps.own_maps)
	water.set_shader_parameter("shape_near", _maps.near_maps)
	water.set_shader_parameter("shape_wide", _maps.wide_maps)


func _spread_sea() -> void:
	var cloud := _sheet("CloudSea", _files.cloud_shader, Vector2(25000, 25000), Vector2i.ZERO, Vector3.ZERO)
	# Made here and not on the worker: without a screen the engine loses meshes that two threads make at once.
	var sheet := ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _maps.sea_sheet)
	get_node("CloudSea").mesh = sheet
	_inside_cloud()
	cloud.render_priority = Material.RENDER_PRIORITY_MIN + 1
	for paint in _paints:
		paint.set_shader_parameter("sea_level", _row.sea)
		paint.set_shader_parameter("sea_shape", _maps.sea_maps)
		# High air is clean of dust. Its haze is pale and lies thickest just over the cloud.
		paint.set_shader_parameter("air_density", _row.air)
		paint.set_shader_parameter("air_colours", Vector3(0.86, 1.0, 1.22))
		paint.set_shader_parameter("air_tint", _row.haze)
		paint.set_shader_parameter("air_most", _row.get("haze_most", 65504.0))
		paint.set_shader_parameter("air_floor", _row.sea)
		paint.set_shader_parameter("sea_banks", _maps.sea_banks)
		paint.set_shader_parameter("air_dust", _row.air)
		paint.set_shader_parameter("air_dust_top", 60.0)


func _seat_guests() -> void:
	for view in _guests:
		_always_drawn(view)
		add_child(view)
		_paints.append(view.material_override)


func _light_up() -> void:
	_files = {}
	_maps = {}
	_stands = true
	# A land nobody sees yet takes the light in its first frame.
	if is_visible_in_tree():
		follow_light()
	_enter_tree()


# Also when the land moves to another parent.
func _enter_tree() -> void:
	if is_ready() and not _early and not RenderingServer.frame_pre_draw.is_connected(_show_slices):
		RenderingServer.frame_pre_draw.connect(_show_slices)


# A ring's slices share one paint.
func _ring(ring: String) -> Array[Callable]:
	var slices: Array = _files.get(ring.to_lower(), [])
	if slices.is_empty():
		return []
	var level: Array = LEVELS[ring]
	var paint := ShaderMaterial.new()
	paint.shader = _files.land_shader
	paint.set_shader_parameter("shape", _maps.get(ring.to_lower() + "_maps", _maps.own_maps))
	paint.set_shader_parameter("clear", _maps.own_maps)
	paint.set_shader_parameter("half_m", level[0])
	paint.set_shader_parameter("shape_layer", level[1])
	paint.set_shader_parameter("clear_layer", level[2])
	paint.set_shader_parameter("mark_layer", level[3])
	paint.set_shader_parameter("home", _row.get("home", Vector3.ZERO))
	paint.set_shader_parameter("mined", 1.0 if _row.get("mined", false) else 0.0)
	paint.set_shader_parameter("granite", 1.0 if _row.has("sea") else 0.0)
	if _row.has("sea"):
		paint.set_shader_parameter("bounce_colour", Color(0.62, 0.60, 0.55))
	if _row.get("beds", false):
		paint.set_shader_parameter("country_beds", bed_strip())
		paint.set_shader_parameter("country_dip", Vector3(RockBeds.DIP.x, RockBeds.DIP.y, RockBeds.PERIOD))
		paint.set_shader_parameter("country_share", 1.0)
	_paints.append(paint)
	return StepList.each(slices, _slice.bind(ring, paint))


func _slice(scene: PackedScene, ring: String, paint: ShaderMaterial) -> void:
	var model := scene.instantiate()
	if ring != "Collar":
		model.transform = _placed()
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		view.material_override = paint
		_always_drawn(view)
		_slices.append(view)
	add_child(model)


# Small cells near the park, wider ones farther out: 24 m to 420 m, as sea_cell in far_cloud.gdshaderinc has it.
static func _sea_sheet() -> Array:
	var line := PackedFloat32Array([0.0])
	while line[-1] < 12500.0:
		line.append(line[-1] + clampf(0.16 * (line[-1] - 900.0), 24.0, 420.0))
	var half := line.duplicate()
	half.reverse()
	line = PackedFloat32Array(Array(half.slice(0, -1)).map(func(v: float) -> float: return -v)) + line
	var n := line.size()
	var points := PackedVector3Array()
	var index := PackedInt32Array()
	for j in n:
		for i in n:
			points.append(Vector3(line[i], 0.0, line[j]))
			if i > 0 and j > 0:
				var here := j * n + i
				index.append_array([here - n - 1, here - n, here, here - n - 1, here, here - 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = index
	return arrays


# Rows of kind, x, foot, z, yaw, size and how much taller than wide (tools/far_stand.py).
func _stand_pillars() -> Array[Callable]:
	const AT_ONCE := 4
	var levels := []
	for scene: PackedScene in _files.pillars:
		var model := scene.instantiate()
		levels.append(["Pillar", "Trees"].map(func(part: String) -> Mesh: return (model.find_child(part, true, false) as MeshInstance3D).mesh))
		model.free()
	var paints := []
	for block: Texture3D in _maps.pillar_solids:
		paints.append([_files.pillar_shader, _files.pine_shader].map(func(shader: Shader) -> ShaderMaterial:
			var paint := ShaderMaterial.new()
			paint.shader = shader
			paint.set_shader_parameter("solid", block)
			_paints.append(paint)
			return paint))
	return StepList.each(range(0, _files.stand.size(), PILLAR_NUMBERS * AT_ONCE), _stand_some.bind(PILLAR_NUMBERS * AT_ONCE, levels, paints))


func _stand_some(first: int, numbers: int, levels: Array, paints: Array) -> void:
	var stand: PackedFloat32Array = _files.stand
	for at in range(first, mini(first + numbers, stand.size()), PILLAR_NUMBERS):
		var kind := int(stand[at])
		var size := stand[at + 5]
		var pose := Transform3D(Basis(Vector3.UP, deg_to_rad(stand[at + 4])) * Basis.from_scale(Vector3(size, size * stand[at + 6], size)),
			Vector3(stand[at + 1], stand[at + 2], stand[at + 3]))
		var meshes := levels.slice(kind * 3, kind * 3 + 3)
		var parts := []
		for i in 2:
			var view := MeshInstance3D.new()
			view.name = ["Pillar", "Trees"][i]
			view.mesh = meshes[2][i]
			view.material_override = paints[kind][i]
			view.transform = pose
			_always_drawn(view)
			_slices.append(view)
			add_child(view)
			parts.append(view)
		_pillars.append([parts[0], parts[1], size, meshes, 2])


# Over the whole picture, and only while the lens may be under the top of the cloud.
func _inside_cloud() -> void:
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * 2.0
	var paint := ShaderMaterial.new()
	paint.shader = _files.inside_shader
	paint.render_priority = Material.RENDER_PRIORITY_MAX
	_inside = MeshInstance3D.new()
	_inside.name = "CloudInside"
	_inside.mesh = sheet
	_inside.material_override = paint
	_inside.visible = false
	_always_drawn(_inside)
	add_child(_inside)
	_paints.append(paint)


func _stand_towers() -> void:
	var model: Node = _files.towers[0].instantiate()
	_towers = model.find_child("Towers", true, false)
	_towers.owner = null
	_towers.get_parent().remove_child(_towers)
	model.free()
	var paint := ShaderMaterial.new()
	paint.shader = _files.tower_shader
	_towers.material_override = paint
	_always_drawn(_towers)
	add_child(_towers)
	_paints.append(paint)
	show_towers(_row.get("towers_shown", false))


# What the run has set going, far behind the first lip: a mine's wheel that turns and a thread of falling water.
func _stand_signs(scene: PackedScene) -> void:
	var model := scene.instantiate()
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		view.owner = null
		view.get_parent().remove_child(view)
		var paint := ShaderMaterial.new()
		paint.shader = _files.fall_shader if view.name == "Fall" else _files.sign_shader
		view.material_override = paint
		if view.name != "Fall":
			view.transform = _files.signs_at[int(view.name == "Wheel")]
			paint.set_shader_parameter("turns", view.name == "Wheel")
		_always_drawn(view)
		_slices.append(view)
		add_child(view)
		_paints.append(paint)
	model.free()


# The nearer a pillar the finer its mesh. It turns coarse a little farther out than it turned fine.
func show_levels(eye: Vector3) -> void:
	for pillar: Array in _pillars:
		if not (is_instance_valid(pillar[0]) and is_instance_valid(pillar[1])):
			continue
		var view: MeshInstance3D = pillar[0]
		var far: float = Vector2(view.position.x - eye.x, view.position.z - eye.z).length() / pillar[2]
		var level: int = pillar[4]
		while level > 0 and far < PILLAR_LEVELS[level - 1]:
			level -= 1
		while level < PILLAR_LEVELS.size() - 1 and far > PILLAR_LEVELS[level] * 1.12:
			level += 1
		if level != pillar[4]:
			pillar[4] = level
			view.mesh = pillar[3][level][0]
			pillar[1].mesh = pillar[3][level][1]


# The engine would drop slices behind its short clip plane, so the sides of the view decide here.
func _show_slices() -> void:
	# Out of sight nothing has to be chosen. On the frame it comes back this runs before the picture is drawn.
	var camera := get_viewport().get_camera_3d() if is_visible_in_tree() else null
	if camera != null:
		show_levels(camera.global_position)
		show_inside(camera.global_position)
		show_slices(camera.get_frustum().slice(2))


func show_inside(eye: Vector3) -> void:
	const CALM_TOP_M := 24.0
	if is_instance_valid(_inside):
		_inside.visible = eye.y < _row.sea + CALM_TOP_M


func show_slices(sides: Array) -> void:
	for view in _slices:
		# A park the ball has left is freed piece by piece, over many frames.
		if not is_instance_valid(view):
			continue
		var box := view.global_transform * view.mesh.get_aabb()
		var seen := true
		for side: Plane in sides:
			if side.is_point_over(box.get_support(-side.normal)):
				seen = false
				break
		view.visible = seen


# A headframe and poles close behind the rim, in the engine's own light and fog.
static func _iron() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.36, 0.31, 0.27)
	paint.roughness = 0.9
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	return paint


# The table as a strip one period high.
static func bed_strip() -> ImageTexture:
	const PIXELS := 256
	var strip := Image.create_empty(1, PIXELS, false, Image.FORMAT_RGBAH)
	for i in PIXELS:
		var bed := RockBeds.at(Vector3(0.0, (i + 0.5) / PIXELS * RockBeds.PERIOD, 0.0))
		strip.set_pixel(0, i, Color(bed.color, bed.hardness))
	strip.generate_mipmaps()
	return ImageTexture.create_from_image(strip)


func _placed() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -0.5 * PI * _row.get("turn", 0)), Vector3(0, _row.get("y", 0.0), 0))


func _sheet(label: String, shader: Shader, size: Vector2, cuts: Vector2i, at: Vector3) -> ShaderMaterial:
	var sheet := PlaneMesh.new()
	sheet.size = size
	sheet.subdivide_width = cuts.x
	sheet.subdivide_depth = cuts.y
	var paint := ShaderMaterial.new()
	paint.shader = shader
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = sheet
	view.material_override = paint
	view.transform = Transform3D(_placed().basis, at)
	_always_drawn(view)
	add_child(view)
	_paints.append(paint)
	return paint


# These surround the lens and reach past its clip plane, so they are never culled.
func _always_drawn(view: MeshInstance3D) -> void:
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	view.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)


func _dome() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = _files.sky_shader
	paint.set_shader_parameter("sky_fine", _maps.sky_maps)
	paint.set_shader_parameter("earth", 0.0 if _row.has("sea") else 1.0)
	paint.render_priority = Material.RENDER_PRIORITY_MIN
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2.0
	var dome := MeshInstance3D.new()
	dome.name = "Sky"
	dome.mesh = box
	dome.material_override = paint
	_always_drawn(dome)
	add_child(dome)
	_paints.append(paint)
	for each in _paints:
		each.set_shader_parameter("sky_light", _files.light)
		each.set_shader_parameter("bank_strata", load("res://assets/textures/pbr/nb3_w2_basalt_strata_albedo.png"))


# Guests join the tree once the land is unpacked. A place left before that still holds them.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for view in _guests:
			if is_instance_valid(view) and view.get_parent() == null:
				view.free()


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_show_slices):
		RenderingServer.frame_pre_draw.disconnect(_show_slices)
	if _unpacking >= 0:
		WorkerThreadPool.wait_for_task_completion(_unpacking)
		_unpacking = -1
	elif not _bundle.is_empty():
		BackgroundLoads.drop(_bundle)
	_bundle = ""
	# Guests that still wait for the land's files are nobody's children yet.
	for view in _guests:
		if is_instance_valid(view) and view.get_parent() == null:
			view.free()
	_guests = []


# The far land takes the park's own sun, sky and fog, so weather and districts reach it too.
# The sky values of a look that brings its own sky, by the names the far shaders know. Any other look leaves the scan as it is.
func _own_sky() -> Dictionary:
	var paint := _environment.sky.sky_material as ShaderMaterial if _environment.sky != null else null
	if paint == null or not paint.get_shader_parameter("own_sky"):
		return {"own_sky": 0.0}
	var values := {}
	for key: String in OWN_SKY:
		values[key] = paint.get_shader_parameter(OWN_SKY[key])
	return values


# The search goes through the whole game, so lands that start in the same frame share one.
# The title's yard is a viewport of its own and keeps its lamp through the run, so only a light of the land's own view counts.
static func _find_sun(view: Viewport) -> DirectionalLight3D:
	if _searched_at != Engine.get_process_frames() or not is_instance_valid(_sun_found) or _sun_found.get_viewport() != view:
		_searched_at = Engine.get_process_frames()
		_sun_found = null
		for light: DirectionalLight3D in view.find_children("*", "DirectionalLight3D", true, false):
			if light.get_viewport() == view and _is_sun(light):
				_sun_found = light
	return _sun_found


# A park's sun carries the light the ground throws back. The closing pictures have a sun without one.
static func _is_sun(light: DirectionalLight3D) -> bool:
	return light.name == &"EndingSun" or light.get_node_or_null("GroundBounce") != null


func follow_light() -> void:
	if _environment == null or not _stands or not is_inside_tree():
		return
	var sun: DirectionalLight3D
	if _seen.is_empty():
		sun = _find_sun(get_viewport())
	else:
		var known = _seen[0].get_ref()
		if known != null and _is_sun(known):
			sun = known
	if sun == null:
		_seen.clear()
		return
	var own: Dictionary = _row.get("sun", {})
	var way := Basis.from_euler(own.rotation * (PI / 180.0)).z if own.has("rotation") else sun.global_basis.z
	var now := [weakref(sun), own.get("colour", sun.light_color), own.get("energy", sun.light_energy), way, _environment.fog_light_color,
		_environment.fog_density if _environment.fog_enabled else 0.0, _environment.ambient_light_color, _environment.ambient_light_energy, _own_sky()]
	if _seen.size() == now.size() and _seen.slice(1) == now.slice(1):
		return
	_seen = now
	var fill := sun.get_parent().get_node_or_null("SkyFill") as DirectionalLight3D
	var fog := _environment.fog_light_color.srgb_to_linear() * _environment.fog_light_energy
	var glare := (_seen[1] as Color).srgb_to_linear() * float(_seen[2]) * PI * _environment.fog_sun_scatter
	for paint in _paints:
		paint.set_shader_parameter("park_fog", _seen[5])
		paint.set_shader_parameter("park_fog_colour", Vector3(fog.r, fog.g, fog.b))
		paint.set_shader_parameter("park_fog_sun", Vector3(glare.r, glare.g, glare.b))
		paint.set_shader_parameter("park_sun_way", way)
		paint.set_shader_parameter("sun_colour", _seen[1])
		paint.set_shader_parameter("sun_energy", _seen[2])
		paint.set_shader_parameter("sun_way", way)
		if fill != null:
			paint.set_shader_parameter("fill_colour", fill.light_color)
			paint.set_shader_parameter("fill_energy", fill.light_energy if fill.visible else 0.0)
			paint.set_shader_parameter("fill_way", fill.global_basis.z)
		paint.set_shader_parameter("sky_turn", SKIES[_row.sky] + atan2(way.x, way.z) / TAU)
		for key: String in _seen[8]:
			paint.set_shader_parameter(key, _seen[8][key])
		paint.set_shader_parameter("sky_colour", _environment.ambient_light_color)

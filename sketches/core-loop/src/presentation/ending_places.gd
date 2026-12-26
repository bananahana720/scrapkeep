extends Node3D

# The real places the ending's pictures stand in: canyon or pit walls baked by tools/wall_bake.gd,
# the ground between them in the world's scans, and the land and sky past that. ending_stage.gd puts
# the people and the story's things in front.

const WorldSurface := preload("res://src/presentation/world_surface.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const CraterScenery := preload("res://src/presentation/crater_scenery.gd")
const Palette := preload("res://src/core/palette.gd")
const StepList := preload("res://src/core/step_list.gd")

const NAME := "Place"
const GROUND := "res://assets/shaders/ending_ground.gdshader"
const WALL := "res://assets/shaders/ending_wall.gdshader"
const TAILWATER := "res://assets/park/spillway_tailwater.tres"
const LAVA := "res://assets/park/lava_channel.gdshader"
const WALLS := "res://assets/ending/%s.res"
const SEED := 1122
# Half the side of the baked ground. Past it a plain runs on under the far land.
const HALF := 320.0
const PLAIN_HALF := 1300.0

# surface: the row of world_surface.gd that says which world's scans. walls: the baked rock, where
# there is any. rock: the cliff mesher's kind. tint: rock held back to this shade, where the cliffs' own
# paint would outshine the people. far: the far land's row. paved: the corners of a poured
# apron. water: the near and far z of a tailwater and its half width. lava: where a wash of it starts
# and how far along x it runs. A canyon's walls stand "mouth" metres either side of the near end and
# open by "flare" a metre until its far end closes at "shut"; a pit's benches ring it at those radii.
const ROWS := {
	"spillway": {"surface": "park_dam", "walls": "spillway", "rock": "sandstone", "far": "park_dam",
		"mouth": 34.0, "flare": 0.34, "shut": 245.0,
		"paved": Vector4(-19.0, -16.0, 19.0, 18.4), "water": Vector3(18.6, 170.0, 70.0)},
	"pit": {"surface": "park_pit", "walls": "pit", "rock": "sandstone", "far": "park_pit",
		"benches": [58.0, 82.0, 112.0],
		"tint": Color(0.86, 0.68, 0.58),
		"lava": [Vector3(-29.0, 0.0, 44.0), 58.0]},
	"highdraft": {"surface": "park_crown", "far": "park_crown"},
}

static var _noise: FastNoiseLite
# A place's scans brought in ahead of its picture: read by the background loader, their maps made on a worker.
static var _surfaces: Dictionary[String, WorldSurface] = {}
static var _tasks: Dictionary[String, int] = {}

var _surface: WorldSurface


# As CraterScenery's: what the pictures compile and load.
static func shaders() -> Array[String]:
	return [GROUND, WALL, CraterScenery.ROCK, LAVA, TAILWATER, FarLand.LAND]


static func files() -> Array[String]:
	var paths: Array[String] = []
	for row: Dictionary in ROWS.values():
		if row.has("walls"):
			paths.append(WALLS % row["walls"])
		paths.append_array(FarLand.files(row["far"]))
	return paths


static func reset_for_tests() -> void:
	release_ahead()
	_surfaces.clear()
	_tasks.clear()
	_noise = null


# One step of bringing a place's scans in ahead; true once they are ready. Call it again until then.
static func bring_ahead(place: String) -> bool:
	var ground: String = ROWS[place]["surface"]
	if not _surfaces.has(place):
		_surfaces[place] = WorldSurface.new()
		_surfaces[place].ask(ground)
		return false
	if _tasks.has(place):
		return WorkerThreadPool.is_task_completed(_tasks[place])
	if not _surfaces[place].has_arrived():
		return false
	_surfaces[place].receive()
	_tasks[place] = WorkerThreadPool.add_task(_make_maps.bind(_surfaces[place], ground), false, "ending place maps")
	return false


static func _make_maps(surface: WorldSurface, ground: String) -> void:
	surface.load_park(ground, [])


# Gives back what no picture took. False while something is still under way: ask again in a later frame.
static func give_up_ahead() -> bool:
	for place: String in _surfaces.keys():
		if WorkerThreadPool.is_task_completed(_tasks[place]) if _tasks.has(place) else _surfaces[place].has_arrived():
			_take_ahead(place).release()
	return _surfaces.is_empty()


# The same, waiting for what is under way.
static func release_ahead() -> void:
	for place: String in _surfaces.keys():
		_take_ahead(place).release()


static func _take_ahead(place: String) -> WorldSurface:
	var surface := _surfaces[place]
	if _tasks.has(place):
		WorkerThreadPool.wait_for_task_completion(_tasks[place])
		_tasks.erase(place)
	_surfaces.erase(place)
	return surface


static func _wave(x: float, z: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = SEED
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		_noise.frequency = 1.0
	return _noise.get_noise_2d(x, z)


# The ground of a place with walls. The picture looks along +z from a little behind the middle.
static func height(place: String, x: float, z: float) -> float:
	var ragged := 7.0 * _wave(x * 0.035, z * 0.035) + 3.0 * _wave(x * 0.11 + 9.0, z * 0.11)
	var tall := _wave(x * 0.018 + 31.0, z * 0.018)
	var row: Dictionary = ROWS[place]
	if row.has("mouth"):
		# A canyon opening toward the dam that closes its far end, and shut again well behind it.
		var out := maxf(absf(x) - (row["mouth"] + row["flare"] * clampf(z, 0.0, 190.0)), z - row["shut"]) + ragged
		var up := smoothstep(0.0, 4.0, out) * (24.0 + 14.0 * tall) + smoothstep(13.0, 17.0, out) * (22.0 + 16.0 * _wave(x * 0.03, z * 0.03 + 4.0))
		return up * (1.0 - smoothstep(95.0, 150.0, out))
	# A pit: benches stepping back round a floor.
	var reach := Vector2(x * 0.82, z - 26.0).length() + ragged
	var up := 0.0
	var benches: Array = row["benches"]
	for k in benches.size():
		var at: float = benches[k]
		up += smoothstep(at, at + 3.5, reach) * (11.0 + 3.0 * _wave(x * 0.025 + k * 7.0, z * 0.025))
	return up * (1.0 - smoothstep(190.0, 260.0, reach))


# The pieces that stand the place in the picture, for a StepList.
static func dress(picture: Node3D, place: String, environment: Environment) -> Array[Callable]:
	var scenery: Node3D = new()
	scenery.name = NAME
	picture.add_child(scenery)
	return scenery._build(place, environment)


func _build(place: String, environment: Environment) -> Array[Callable]:
	var row: Dictionary = ROWS[place]
	var pieces: Array[Callable] = [_take_scans.bind(place)]
	if row.has("walls"):
		pieces.append(_build_walls.bind(row))
	if row.has("water"):
		pieces.append(_build_water.bind(row["water"]))
	if row.has("lava"):
		pieces.append(_build_lava.bind(row["lava"][0], row["lava"][1]))
	pieces.append(_stand_far.bind(String(row["far"]), environment))
	return pieces


func _take_scans(place: String) -> void:
	if _tasks.has(place):
		_surface = _take_ahead(place)
	else:
		_surface = WorldSurface.new()
		_surface.load_park(ROWS[place]["surface"], [])
	visibility_changed.connect(_take_surface)
	_take_surface()


# A picture is shown whole or not at all: nothing may arrive after it.
func _stand_far(map: String, environment: Environment) -> Array[Callable]:
	FarLand.stand(self, map, environment)
	var far := get_node_or_null(FarLand.NAME)
	if far == null:
		return []
	return far.standing()


# One world's scans are on the card at a time, so whichever picture is up takes them.
func _take_surface() -> void:
	if is_visible_in_tree():
		_surface.activate()


func _exit_tree() -> void:
	if _surface != null:
		_surface.release()


func _build_walls(row: Dictionary) -> Array[Callable]:
	var pack: Resource = load(WALLS % row["walls"])
	if pack == null:
		return []
	var paint := ShaderMaterial.new()
	paint.shader = load(GROUND)
	paint.set_shader_parameter("paved", row.get("paved", Vector4.ZERO))
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = pack.get_meta(&"ground")
	ground.material_override = paint
	# Under the paved floor the picture lays.
	ground.position.y = -0.08
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	var plain := MeshInstance3D.new()
	plain.name = "Plain"
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * PLAIN_HALF * 2.0
	plain.mesh = sheet
	plain.material_override = paint
	plain.position.y = -1.2
	add_child(plain)
	var rock := ShaderMaterial.new()
	rock.shader = load(WALL if row.has("tint") else CraterScenery.ROCK)
	if row.has("tint"):
		rock.set_shader_parameter("tint", row["tint"])
	var meshes: Array = pack.get_meta(&"tiles")
	var places: PackedVector3Array = pack.get_meta(&"places")
	var pieces := StepList.each(range(meshes.size()), _stand_tile.bind(meshes, places, rock))
	var fallen: Dictionary = pack.get_meta(&"fallen")
	pieces.append_array(StepList.each(fallen.keys(), _strew.bind(fallen)))
	return pieces


func _stand_tile(i: int, meshes: Array, places: PackedVector3Array, rock: ShaderMaterial) -> void:
	var tile := MeshInstance3D.new()
	tile.name = "Rock%d" % i
	tile.mesh = meshes[i]
	tile.position = places[i]
	tile.material_override = rock
	# The walls are far enough that their shade would only fall across the people.
	tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tile)


func _strew(piece: String, fallen: Dictionary) -> void:
	var model := (load(CraterScenery.RUBBLE % piece) as PackedScene).instantiate()
	var views := model.find_children("*", "MeshInstance3D", true, false)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = (views[0] as MeshInstance3D).mesh
	model.free()
	var rows: Array = fallen[piece]
	multi.instance_count = rows.size()
	for i in rows.size():
		multi.set_instance_transform(i, rows[i])
	var batch := MultiMeshInstance3D.new()
	batch.name = "Rocks_" + piece
	batch.multimesh = multi
	add_child(batch)
	WorldSurface.dress(batch)


# The dam's tailwater, in the spillway park's own water: one sheet whose shore the shader draws.
func _build_water(span: Vector3) -> void:
	var middle := 60.0
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(span.z * 2.0, span.y - span.x)
	sheet.center_offset = Vector3(0.0, 0.0, (span.x + span.y) * 0.5 - middle)
	sheet.subdivide_width = 48
	sheet.subdivide_depth = 48
	var paint := (load(TAILWATER) as ShaderMaterial).duplicate() as ShaderMaterial
	paint.set_shader_parameter("half_span", Vector2(46.0, 130.0))
	paint.set_shader_parameter("bank_level_m", 1.3)
	paint.set_shader_parameter("under_span", false)
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = sheet
	water.material_override = paint
	# The shader lifts its sheet an eighth of a metre where the bed is this far under the bank.
	water.position = Vector3(0.0, -0.1, middle)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


# A wash of the Sinkhole's lava across the floor, from a point and running along +x.
func _build_lava(from: Vector3, length: float) -> void:
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(17.0, length)
	sheet.center_offset = Vector3(0.0, 0.0, length * 0.5)
	var paint := ShaderMaterial.new()
	paint.shader = load(LAVA)
	paint.set_shader_parameter("albedo_tex", load("res://assets/textures/pbr/nb3_w2_cinder_slag_albedo.png"))
	paint.set_shader_parameter("normal_tex", Palette.look_normal("w2_cinder_slag"))
	paint.set_shader_parameter("rough_tex", Palette.look_roughness("w2_cinder_slag"))
	var wash := MeshInstance3D.new()
	wash.name = "Lava"
	wash.mesh = sheet
	wash.material_override = paint
	wash.position = from + Vector3.UP * 0.02
	wash.rotation.y = PI * 0.5
	wash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wash)

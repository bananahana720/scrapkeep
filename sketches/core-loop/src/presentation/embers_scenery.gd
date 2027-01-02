extends Node3D

# What hangs in the air of the fourth world's parks and burns far off in them: motes over the fires, steam over the pools,
# moths round the lamps on their posts, and the small lights along the rim (a park's world_fx.json, "far_lights"). It is
# drawn only. The ground, the fires and the lamps themselves stand elsewhere.

const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const GreatRows := preload("res://src/world/great_rows.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Context := preload("res://src/core/context.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Terrain := preload("res://src/world/terrain.gd")
const FAR_LIGHTS := preload("res://assets/shaders/far_lights.gdshader")

const NAME := "EmbersScenery"
const WORLD := 4
const SET_OF_HEAT := {"fire": "kiln_fire", "pool": "kiln_pool"}
const LAMP := "post_lamp"
const LAMP_SET := "kiln_lamp"
const LAMP_HIGH_M := 3.2
const HEAT_HIGH_M := 1.0
# Two of the same kind closer than this share one, the first.
const APART_M := 34.0
const LIGHT_HIGH_M := 3.0
const EACH_FRAME := 3

var _waiting: Array[Dictionary] = []
var _far: ShaderMaterial


static func hook(ctx: Context, connect_stage_entered := true) -> void:
	var terrain: Terrain = ctx.terrain
	var joined := terrain.stage_built.connect(_on_stage_built.bind(weakref(terrain)))
	if connect_stage_entered:
		joined = maxi(joined, ctx.events.stage_entered.connect(on_stage_entered.bind(ctx)))
	if joined != OK:
		push_error("the fourth world's scenery does not hear of its stages")


static func on_stage_entered(stage: int, _retry: bool, ctx: Context) -> void:
	_give(ctx.terrain, stage)


static func _on_stage_built(stage: int, terrain_ref: WeakRef) -> void:
	var terrain: Terrain = terrain_ref.get_ref()
	if terrain != null:
		_give(terrain, stage)


# The scenery of this stage, once. A stage of another world, or one that does not stand yet, has none.
static func _give(terrain: Terrain, stage: int) -> void:
	if ParkDefs.world_of(stage) != WORLD or not terrain.is_ready(stage):
		return
	var root := terrain.geometry_root(stage)
	var map := terrain.map_for(stage) as ParkMap
	if map == null or root.has_node(NAME):
		return
	var scenery: Node3D = (load("res://src/presentation/embers_scenery.gd") as GDScript).new()
	scenery.name = NAME
	scenery.call("plan", map.park, terrain.ground_callable(stage))
	root.add_child(scenery)


# Everything in it, for the wait before the first frame. True when all of it stands.
static func prepare_park_frame(root: Node3D) -> bool:
	var scenery := root.get_node_or_null(NAME)
	if scenery != null:
		scenery.call("stand_some", EACH_FRAME)
		var built: bool = scenery.call("is_built")
		return built
	return true


func plan(park: Dictionary, ground: Callable) -> void:
	add_to_group(MotionPrefs.FOLLOWERS)
	_waiting = air_places(park, ground)
	_far_lights(Specs.for_park(String(park["map"])).get("far_lights", {}), ground)


# {"set", "at"} for each: over the fires and pools of the park, and at its post lamps.
static func air_places(park: Dictionary, ground: Callable) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var map_id := String(park["map"])
	for row: Dictionary in _heat(park):
		if SET_OF_HEAT.has(row["kind"]):
			_place(out, SET_OF_HEAT[row["kind"]], Vector2(row["at"][0], row["at"][1]), HEAT_HIGH_M, float(row.get("yaw_deg", 0.0)), ground)
	var props := ParkProps.load_json(ParkProps.file_path(map_id))
	for spot: Dictionary in props.get("spots", []):
		var turn := deg_to_rad(float(spot["yaw_deg"]))
		for prop: Dictionary in props["templates"][spot["template"]]["props"]:
			if prop["kind"] == LAMP:
				var off := Vector2(prop["at"][0], prop["at"][1]).rotated(-turn)
				_place(out, LAMP_SET, Vector2(spot["at"][0], spot["at"][1]) + off, LAMP_HIGH_M, 0.0, ground)
	return out


static func _heat(park: Dictionary) -> Array:
	var own: Array = park.get("heat_rows", [])
	var great: Array = GreatRows.of(String(park["map"])).get("heat", [])
	return own + great


static func _place(out: Array[Dictionary], set_id: String, at: Vector2, high_m: float, yaw_deg: float, ground: Callable) -> void:
	var foot: Vector3 = ground.call(at.x, at.y, 0.0)
	for other: Dictionary in out:
		var there: Vector3 = other["at"]
		if other["set"] == set_id and there.distance_to(foot) < APART_M:
			return
	out.append({"set": set_id, "at": foot + Vector3.UP * high_m, "yaw": deg_to_rad(yaw_deg)})


func _far_lights(row: Dictionary, ground: Callable) -> void:
	var at: Array = row.get("at", [])
	if at.is_empty():
		return
	var lights := MultiMesh.new()
	lights.transform_format = MultiMesh.TRANSFORM_3D
	lights.use_custom_data = true
	lights.mesh = QuadMesh.new()
	lights.instance_count = at.size()
	for i in at.size():
		var foot: Vector3 = ground.call(at[i][0], at[i][1], 0.0)
		lights.set_instance_transform(i, Transform3D(Basis.IDENTITY, foot + Vector3.UP * LIGHT_HIGH_M))
		lights.set_instance_custom_data(i, Color(fposmod(i * 0.618034, 1.0), 0.0, 0.0, 0.0))
	_far = ShaderMaterial.new()
	_far.shader = FAR_LIGHTS
	_far.set_shader_parameter("tint", Specs.colour(String(row["colour"])))
	comfort_changed()
	var view := MultiMeshInstance3D.new()
	view.name = "FarLights"
	view.multimesh = lights
	view.material_override = _far
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.extra_cull_margin = 20.0
	add_child(view)


func comfort_changed() -> void:
	if _far != null:
		_far.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)


func is_built() -> bool:
	return _waiting.is_empty()


func stand_some(count: int) -> void:
	for i in mini(count, _waiting.size()):
		var place: Dictionary = _waiting.pop_back()
		var air := Anchor.make(place["set"])
		air.transform = Transform3D(Basis(Vector3.UP, place["yaw"]), place["at"])
		add_child(air)


func _process(_delta: float) -> void:
	stand_some(EACH_FRAME)
	if is_built():
		set_process(false)

extends Node3D
## Data-driven static ReflectionProbe (UPDATE_ONCE, box_projection, AMBIENT_ENVIRONMENT) zone anchor manager
## for key architectural and canyon spaces. Toggles off cleanly on the low preset, registers in ROOM_GROUP so
## FirstDraws warms ReflectionProbe shader pipelines cleanly, and creates zero Light3D nodes.

const NODE := "GIProbes"
const PRESET_GROUP := &"graphics_preset_followers"
const PRESET_META := &"scrapkeep_air_preset"
## Matches PipeLook.ROOM_GROUP so Presentation.has_lit_room() and FirstDraws.mark(true) warm probe pipelines.
const ROOM_GROUP := &"room_light"
## Matches FirstDraws.ROOM_LAYER so reflection probes never capture hidden pipeline-warm meshes.
const FIRST_DRAWS_ROOM_LAYER := 20

const ZONE_ROWS := {
	"camp": [
		{"name": "CampYardProbe", "at": Vector3(-12.0, 10.0, -4.0), "ground_offset": 10.0,
			"size": Vector3(72.0, 26.0, 76.0), "intensity": 0.70, "blend_distance": 8.0},
	],
	"park_dam": [
		{"name": "DamApronProbe", "at": Vector3(0.0, 14.0, 380.0), "ground_offset": 14.0,
			"size": Vector3(140.0, 42.0, 140.0), "intensity": 0.68, "blend_distance": 10.0},
		{"name": "DamPumpYardProbe", "at": Vector3(260.0, 12.0, 420.0), "ground_offset": 12.0,
			"size": Vector3(110.0, 38.0, 120.0), "intensity": 0.68, "blend_distance": 8.0},
	],
	"park_flume": [
		{"name": "FlumeWeirProbe", "at": Vector3(-160.0, 14.0, -420.0), "ground_offset": 14.0,
			"size": Vector3(130.0, 42.0, 130.0), "intensity": 0.66, "blend_distance": 10.0},
		{"name": "FlumeHeadhouseProbe", "at": Vector3(-60.0, 14.0, 380.0), "ground_offset": 14.0,
			"size": Vector3(130.0, 42.0, 130.0), "intensity": 0.66, "blend_distance": 10.0},
	],
	"park_pit": [
		{"name": "PitFloorProbe", "at": Vector3(0.0, 16.0, -60.0), "ground_offset": 16.0,
			"size": Vector3(160.0, 48.0, 160.0), "intensity": 0.72, "blend_distance": 12.0},
		{"name": "PitCopperBenchProbe", "at": Vector3(-120.0, 18.0, -120.0), "ground_offset": 18.0,
			"size": Vector3(130.0, 44.0, 130.0), "intensity": 0.70, "blend_distance": 10.0},
	],
	"park_sinkhole": [
		{"name": "SinkholeCenoteProbe", "at": Vector3(-12.0, 18.0, 20.0), "ground_offset": 18.0,
			"size": Vector3(150.0, 52.0, 150.0), "intensity": 0.75, "blend_distance": 10.0, "interior": true},
		{"name": "SinkholeGalleryProbe", "at": Vector3(20.0, 16.0, 260.0), "ground_offset": 16.0,
			"size": Vector3(130.0, 46.0, 130.0), "intensity": 0.72, "blend_distance": 10.0, "interior": true},
	],
	"park_islands": [
		{"name": "IslandsMesasProbe", "at": Vector3(0.0, 16.0, -520.0), "ground_offset": 16.0,
			"size": Vector3(150.0, 44.0, 150.0), "intensity": 0.65, "blend_distance": 12.0},
		{"name": "IslandsNetDeckProbe", "at": Vector3(-20.0, 16.0, 420.0), "ground_offset": 16.0,
			"size": Vector3(150.0, 44.0, 150.0), "intensity": 0.65, "blend_distance": 12.0},
	],
	"park_crown": [
		{"name": "CrownBajadaProbe", "at": Vector3(0.0, 16.0, -520.0), "ground_offset": 16.0,
			"size": Vector3(150.0, 44.0, 150.0), "intensity": 0.66, "blend_distance": 12.0},
		{"name": "CrownSpireProbe", "at": Vector3(0.0, 16.0, 280.0), "ground_offset": 16.0,
			"size": Vector3(160.0, 48.0, 160.0), "intensity": 0.68, "blend_distance": 12.0},
	],
	"brindle": [
		{"name": "BrindleBowlProbe", "at": Vector3(0.0, 14.0, 0.0), "snap_ground": false,
			"size": Vector3(110.0, 36.0, 110.0), "intensity": 0.72, "blend_distance": 8.0},
	],
	"waking": [
		{"name": "WakingPitProbe", "at": Vector3(0.0, 12.0, 0.0), "snap_ground": false,
			"size": Vector3(92.0, 34.0, 92.0), "intensity": 0.74, "blend_distance": 8.0, "interior": true},
	],
	"mind": [
		{"name": "MindCrownProbe", "at": Vector3(0.0, 14.0, 0.0), "snap_ground": false,
			"size": Vector3(110.0, 38.0, 110.0), "intensity": 0.72, "blend_distance": 8.0},
	],
	"great": [
		{"name": "GreatArenaProbe", "at": Vector3(0.0, 14.0, 0.0), "snap_ground": false,
			"size": Vector3(120.0, 38.0, 120.0), "intensity": 0.72, "blend_distance": 8.0},
	],
}

static var _live_managers: Array[WeakRef] = []

var _probes: Array[ReflectionProbe] = []
var _air_enabled := true


static func reset_for_tests() -> void:
	_live_managers.clear()


static func live_probe_count() -> int:
	_live_managers = _live_managers.filter(func(ref: WeakRef) -> bool:
		var node = ref.get_ref()
		return is_instance_valid(node) and node.is_inside_tree())
	var count := 0
	for ref in _live_managers:
		var node = ref.get_ref()
		if is_instance_valid(node):
			count += (node as Node).get_child_count()
	return count


static func enter(host: Node3D, place_id: String, height_fn := Callable(), origin := Vector3.ZERO) -> Node3D:
	if not is_instance_valid(host):
		return null
	var existing := host.get_node_or_null(NODE)
	if existing != null:
		host.remove_child(existing)
		existing.queue_free()
	var rows: Array = ZONE_ROWS.get(place_id, [])
	if rows.is_empty():
		return null
	var manager := new()
	manager.name = NODE
	manager.position = origin
	host.add_child(manager)
	manager.configure(place_id, height_fn)
	return manager


func _ready() -> void:
	add_to_group(PRESET_GROUP)
	_live_managers.append(weakref(self))
	var tree := get_tree()
	if tree != null and tree.root != null:
		_air_enabled = bool(tree.root.get_meta(PRESET_META, true))


func _exit_tree() -> void:
	_live_managers = _live_managers.filter(func(ref: WeakRef) -> bool:
		var node = ref.get_ref()
		return is_instance_valid(node) and node != self)
	_probes.clear()


func configure(place_id: String, height_fn := Callable()) -> void:
	_clear_probes()
	var rows: Array = ZONE_ROWS.get(place_id, [])
	var world_mask := ~(1 << (FIRST_DRAWS_ROOM_LAYER - 1))
	for spec: Dictionary in rows:
		var at: Vector3 = spec["at"]
		if bool(spec.get("snap_ground", true)) and height_fn.is_valid():
			at = Vector3(at.x, float(height_fn.call(at.x, at.z)) + float(spec.get("ground_offset", at.y)), at.z)
		var size: Vector3 = spec["size"]
		var probe := ReflectionProbe.new()
		probe.name = String(spec["name"])
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		probe.interior = bool(spec.get("interior", false))
		probe.size = size
		probe.position = at
		probe.intensity = float(spec.get("intensity", 0.70))
		probe.blend_distance = float(spec.get("blend_distance", 8.0))
		probe.max_distance = float(spec.get("max_distance", size.length()))
		probe.cull_mask = world_mask
		probe.add_to_group(ROOM_GROUP)
		add_child(probe)
		_probes.append(probe)
	sync_preset(_air_enabled)


func probes() -> Array[ReflectionProbe]:
	return _probes


func sync_preset(air_enabled: bool) -> void:
	_air_enabled = air_enabled
	for probe in _probes:
		if is_instance_valid(probe):
			probe.visible = air_enabled


func _clear_probes() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_probes.clear()

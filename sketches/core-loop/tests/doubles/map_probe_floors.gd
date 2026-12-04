extends "res://src/world/stage_map.gd"

const GroundProfiles := preload("res://src/world/ground_profiles.gd")
const FLOOR_Y := 0.0
const RAISE := 8.0
const SQUARE_HALF := 10.0

var start_overlays: Array[String] = ["probe_floor"]
var swaps := {}


func _init() -> void:
	title = "Probe floors"
	spawn = Vector2(0.0, -60.0)
	beacon = Vector2(0.0, 60.0)
	vault = Vector2(40.0, 0.0)
	gate_slots = [{"at": Vector2(-40.0, 0.0), "facing": Vector3(0.0, 0.0, 1.0)}]


func sample(_x: float, _z: float) -> Array:
	return [FLOOR_Y, Palette.SAND]


func overlay_height(id: String, x: float, z: float, ground: float) -> float:
	if id == "probe_floor" and absf(x) <= SQUARE_HALF and absf(z) <= SQUARE_HALF:
		return ground + RAISE
	return -INF


func build_props(parent: Node3D, _ground: Callable) -> void:
	var deck := box(parent, Vector3(2.0 * SQUARE_HALF, RAISE, 2.0 * SQUARE_HALF), Vector3(0.0, FLOOR_Y + RAISE * 0.5, 0.0),
		PaletteMaterials.solid(Palette.SANDSTONE))
	deck.name = "ProbeFloor"
	deck.set_meta("home", deck.position)
	swaps = {"probe_floor": {"before": [deck], "after": []}}


func apply_swap(id: String, changed: bool) -> void:
	if not swaps.has(id):
		return
	for node in swaps[id]["after"]:
		var home: Vector3 = node.get_meta("home")
		node.position = GroundProfiles.parked(home, not changed)
		node.visible = changed
	for node in swaps[id]["before"]:
		var home: Vector3 = node.get_meta("home")
		node.position = GroundProfiles.parked(home, changed)
		node.visible = not changed


func refresh(live: Array) -> void:
	for id in swaps:
		apply_swap(id, not live.has(id))

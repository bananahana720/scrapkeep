extends RefCounted

# Layer indices in assets/textures/surfaces/surfaces.json.
# Beds hold height in metres, base rock, hard rock and varnish.
# Floor holds soil, packed road, gravel and mud. Slab is layer 3 throughout.
const SPILLWAY := Vector4(4, 5, 7, 6)
const HIGHDRAFT := Vector4(5, 7, 6, 4)
const PARKS := {
	"park_dam": {"stack": "world_one", "beds": Vector4(6, 0, 1, 2), "floor": SPILLWAY},
	"park_flume": {"stack": "world_one", "beds": Vector4(9, 0, 1, 2), "floor": SPILLWAY},
	"park_pit": {"stack": "world_two", "beds": Vector4(12, 0, 1, 2), "floor": Vector4(4, 4, 3, 7)},
	"park_sinkhole": {"stack": "world_two", "beds": Vector4(7, 6, 5, 1), "floor": Vector4(7, 4, 3, 5)},
	"park_islands": {"stack": "world_three", "beds": Vector4(14, 0, 1, 2), "floor": HIGHDRAFT},
	"park_crown": {"stack": "world_three", "beds": Vector4(10, 0, 1, 2), "floor": HIGHDRAFT},
}
const STACK := "res://assets/textures/surfaces/%s_%s.webp"

static var _active: RefCounted

var _row: Dictionary
var _ah: TextureLayered
var _nr: TextureLayered


func load_park(id: String) -> void:
	_row = PARKS.get(id, {})
	if _row.is_empty() or not ResourceLoader.exists(STACK % [_row.stack, "ah"]):
		return
	_ah = load(STACK % [_row.stack, "ah"])
	_nr = load(STACK % [_row.stack, "nr"])


# The next park can finish loading while the player is still in this one.
func activate() -> void:
	if _active == self:
		return
	if _ah == null or _nr == null:
		reset()
		return
	_active = self
	RenderingServer.global_shader_parameter_set(&"world_ah", _ah)
	RenderingServer.global_shader_parameter_set(&"world_nr", _nr)
	RenderingServer.global_shader_parameter_set(&"world_floor_layers", _row.floor)
	RenderingServer.global_shader_parameter_set(&"world_beds", _row.beds)


func release() -> void:
	if _active == self:
		reset()


static func reset() -> void:
	if _active == null:
		return
	RenderingServer.global_shader_parameter_set(&"world_beds", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_floor_layers", Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_ah", null)
	RenderingServer.global_shader_parameter_set(&"world_nr", null)
	_active = null

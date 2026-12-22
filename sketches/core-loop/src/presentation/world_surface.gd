extends RefCounted

const RockBeds := preload("res://src/core/rock_beds.gd")
const BED_PIXELS_PER_METRE := 20

# Layer indices in assets/textures/surfaces/surfaces.json.
# Beds hold period in metres, base rock, hard rock and varnish.
# Floor holds soil, packed road, gravel and mud. Slab is layer 3 throughout.
const CANYON := Vector4(RockBeds.PERIOD, 0, 1, 2)
const SPILLWAY := Vector4(4, 5, 7, 6)
const HIGHDRAFT := Vector4(5, 7, 6, 4)
const PARKS := {
	"park_dam": {"stack": "world_one", "beds": CANYON, "floor": SPILLWAY},
	"park_flume": {"stack": "world_one", "beds": CANYON, "floor": SPILLWAY},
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
var _bedding: Texture2D


func load_park(id: String) -> void:
	_row = PARKS.get(id, {})
	if _row.is_empty() or not ResourceLoader.exists(STACK % [_row.stack, "ah"]):
		return
	_ah = load(STACK % [_row.stack, "ah"])
	_nr = load(STACK % [_row.stack, "nr"])
	_bedding = _bed_texture()


# Five centimetres per texel keeps thin dark joints visible up close.
# Mips average the joints into the beds at greater distances.
static func _bed_texture() -> Texture2D:
	var width := roundi(RockBeds.PERIOD * BED_PIXELS_PER_METRE)
	var strip := Image.create(width, 1, false, Image.FORMAT_RGBA8)
	for bed: Dictionary in RockBeds.ROWS:
		var x := roundi(bed.height * BED_PIXELS_PER_METRE)
		var span := roundi(bed.thickness * BED_PIXELS_PER_METRE)
		var rock := Color(bed.color, bed.hardness)
		strip.fill_rect(Rect2i(x, 0, span, 1), rock)
		strip.fill_rect(Rect2i(x, 0, 2, 1), rock.darkened(0.42))
	strip.generate_mipmaps()
	return ImageTexture.create_from_image(strip)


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
	RenderingServer.global_shader_parameter_set(&"world_bedding", _bedding)
	RenderingServer.global_shader_parameter_set(&"world_dip", RockBeds.DIP)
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
	RenderingServer.global_shader_parameter_set(&"world_bedding", null)
	RenderingServer.global_shader_parameter_set(&"world_dip", Vector2.ZERO)
	RenderingServer.global_shader_parameter_set(&"world_ah", null)
	RenderingServer.global_shader_parameter_set(&"world_nr", null)
	_active = null

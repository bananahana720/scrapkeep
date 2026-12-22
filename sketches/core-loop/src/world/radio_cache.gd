extends Node3D

const SalvageSignal := preload("res://src/world/salvage_signal.gd")
const Palette := preload("res://src/core/palette.gd")
const RadioTakes := preload("res://src/core/radio_takes.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CrewSign := preload("res://src/world/crew_sign.gd")
const MODEL := "res://assets/models/world_one/radio_cache.glb"
const REQUIRED := ["RadioMast", "RadioLamp", "RadioPulse"]
const LAMP_AT := Vector3(0.0, 2.66, 0.05)


const SPOTS := "res://assets/radio/cache_spots.json"
const REACH := 3.5
const BLINK := 0.9
# A cache hung out of reach stands on its own aerial, down to whatever is under it.
const AERIAL_REACH_M := 200.0
# Over a park's net it goes on down into the cloud, below the cloud's lowest top.
const CLOUD_FOOT_Y := -70.0
const GROUP := "radio_cache"

var take_id := ""
var deck
var player: Node3D
# Land lower than this is out of sight under the cloud (stage_map.gd sky_below()).
var sky := -INF
var _lamp: MeshInstance3D
var _ring: MeshInstance3D
var _dish: Node3D
var _age := 0.0
var collected := false
var _stood := false


static func reset_for_tests() -> void:
	_parts.clear()


static func spots() -> Dictionary:
	var text := FileAccess.get_file_as_string(SPOTS)
	var parsed = JSON.parse_string(text) if text != "" else null
	return parsed.get("spots", {}) if parsed is Dictionary else {}


static func wanted(map_id: String, found: Callable, table: Dictionary = {}) -> Array:
	if table.is_empty():
		table = spots()
	var out: Array = []
	for t in RadioTakes.takes():
		var rule: Dictionary = t["found"]
		var id := String(t["id"])
		if rule.get("on") != "cache" or rule.get("park") != map_id or found.call(id) or not table.has(id):
			continue
		var at: Array = table[id]
		out.append([id, Vector3(float(at[0]), float(at[1]), float(at[2]))])
	return out


static func spawn_for(map_id: String, found: Callable, parent: Node, deck_ref, player_ref: Node3D, net := -INF) -> Array:
	var made: Array = []
	for pair in wanted(map_id, found):
		var cache = load("res://src/world/radio_cache.gd").new()
		cache.take_id = pair[0]
		cache.deck = deck_ref
		cache.player = player_ref
		cache.sky = net
		cache.name = "RadioCache_" + String(pair[0])
		parent.add_child(cache)
		cache.global_position = pair[1]
		made.append(cache)
	return made


func _ready() -> void:
	add_to_group(GROUP)
	if _parts.is_empty():
		_parts = _make_parts()
	if not _build_model():
		_build_plain()
	SalvageSignal.mount(self, Vector3.UP * 4.3, "radio", 0.72)


func _build_model() -> bool:
	if ModelKit.part(MODEL, REQUIRED, "RadioMast", self) == null:
		return false
	_lamp = ModelKit.part(MODEL, REQUIRED, "RadioLamp", self)
	_lamp.position = LAMP_AT
	_lamp.material_override = _parts.lamp
	_ring = ModelKit.part(MODEL, REQUIRED, "RadioPulse", self)
	_ring.position.y = 2.2
	_ring.material_override = _parts.ring
	return true


func _build_plain() -> void:
	var mast := MeshInstance3D.new()
	mast.mesh = _parts.pole
	mast.position.y = 1.2
	mast.material_override = _parts.copper
	add_child(mast)
	var dish := MeshInstance3D.new()
	dish.mesh = _parts.bowl
	dish.position = Vector3(0.0, 2.2, 0.0)
	dish.rotation_degrees = Vector3(-120.0, 0.0, 0.0)
	dish.material_override = _parts.brass
	add_child(dish)
	_dish = dish
	_lamp = MeshInstance3D.new()
	_lamp.mesh = _parts.bulb
	_lamp.position.y = 2.55
	_lamp.material_override = _parts.lamp
	add_child(_lamp)
	_ring = MeshInstance3D.new()
	_ring.mesh = _parts.torus
	_ring.position.y = 2.2
	_ring.material_override = _parts.ring
	add_child(_ring)


func visual_state() -> String:
	return "spent" if collected else "armed"


static var _parts := {}

static func _make_parts() -> Dictionary:
	return {
		"pole": PropMeshes.radio_mast(),
		"bowl": PropMeshes.radio_dish(),
		"bulb": PropMeshes.radio_lamp_housing(),
		"torus": PropMeshes.radio_pulse_ring(),
		"copper": _metal(Palette.COPPER),
		"brass": _metal(Palette.BRASS),
		"lamp": _glow(Palette.ARC),
		"ring": _ring_material(Color(Palette.ARC, 0.5)),
	}


static func _ring_material(color: Color) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform vec4 tint : source_color = vec4(1.0);
uniform float energy = 1.0;
instance uniform float fade_alpha = 1.0;
void fragment() {
	ALBEDO = tint.rgb * energy;
	ALPHA = clamp(tint.a * fade_alpha, 0.0, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("energy", FlashGuard.emit(2.5))
	return m


static func _metal(color: Color) -> StandardMaterial3D:
	return PropMeshes.weathered_material(color, 0.48, 0.65, 0.0, "radio_metal")


static func _glow(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = Color(color, 1.0)
	m.emission_energy_multiplier = FlashGuard.emit(2.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _process(delta: float) -> void:
	_age += delta
	var calm := MotionPrefs.reduced_motion
	var period := FlashGuard.period(BLINK)
	if _dish != null and not calm and not collected:
		_dish.rotation.y = sin(_age * 1.4) * 0.45
	if _lamp != null:
		if collected:
			_lamp.visible = false
		else:
			_lamp.visible = FlashGuard.blink(fmod(_age, BLINK) < BLINK * 0.5)
	if _ring != null:
		if collected:
			_ring.visible = false
		elif calm:
			_ring.scale = Vector3.ONE * 1.15
			_ring.set_instance_shader_parameter("fade_alpha", 0.55)
		else:
			var pulse := fmod(_age, period * 2.0) / (period * 2.0)
			_ring.scale = Vector3.ONE * lerpf(0.4, 2.2, pulse)
			_ring.set_instance_shader_parameter("fade_alpha", 1.0 - FlashGuard.alpha(pulse))


# How long the aerial of a cache at height `top` is, over land at `land`.
static func aerial_m(top: float, land: float, net: float) -> float:
	return top - (CLOUD_FOOT_Y if land < net else land)


func _stand() -> void:
	_stood = true
	var from := global_position + Vector3.UP * 0.2
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * AERIAL_REACH_M)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var drop := aerial_m(global_position.y, (hit.position as Vector3).y, sky) if not hit.is_empty() else 0.0
	if drop <= 0.1:
		return
	var aerial := CrewSign.post_piece(drop)
	aerial.name = "Aerial"
	# Thicker the longer it is, so the far end does not break up into a dotted line.
	aerial.scale = Vector3(1.0 + drop * 0.04, drop, 1.0 + drop * 0.04)
	aerial.position.y = -drop * 0.5
	add_child(aerial)


func _physics_process(_delta: float) -> void:
	if not _stood:
		_stand()
	if player == null or not is_instance_valid(player) or deck == null:
		return
	var ball: Vector3 = player.ball_position() if player.has_method("ball_position") else player.global_position
	if ball.distance_to(global_position + Vector3.UP) <= REACH:
		collect()


func collect() -> bool:
	var ok: bool = deck != null and deck.cache_found(take_id)
	if ok:
		collected = true
		queue_free()
	return ok

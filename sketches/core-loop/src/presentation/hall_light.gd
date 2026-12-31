extends Node3D

# Keeps the light of the sky out of a closed room while the lens is in it. What the room itself is made of does the
# same in its own shader (works_hall.gdshaderinc, hall_dim), so it stays right from outside too.
# No ReflectionProbe: the first one that is ever drawn makes the engine ask the driver for one more pipeline of every
# surface in the game, of the slowest kind, now and for all that comes later.

## What the walls of the hall throw back at each other, in place of the open sky.
const LIGHT := Color(0.40, 0.36, 0.31)
## How much of the sky a shiny thing still mirrors in there.
const MIRROR := 0.11
## So far in from its walls the light of the room is all there is.
const BLEND_M := 1.5

var room := AABB()
var _shown := 0.0
var _air: Environment


func _init(hall := AABB()) -> void:
	name = "HallLight"
	room = hall
	# After everything that moves the lens or changes the air.
	process_priority = 1000


func _process(_delta: float) -> void:
	var lens := get_viewport().get_camera_3d()
	var share := inside(lens.global_position) if lens != null else 0.0
	var air := get_world_3d().environment
	if share > 0.0 and air != null:
		if _air != null and _air != air:
			_give_back()
		_air = air
		_shown = share
		_light(air, share)
	elif _shown > 0.0:
		_give_back()


func _exit_tree() -> void:
	_give_back()


## Whether the air is changed now.
func holds() -> bool:
	return _air != null


## 0 outside, 1 from BLEND_M inside the walls on. The shader's hall_dim is the same sum.
func inside(at: Vector3) -> float:
	if not room.has_point(at):
		return 0.0
	var deep := (room.size * 0.5 - (at - room.get_center()).abs()) / BLEND_M
	return pow(minf(deep.x, 1.0) * minf(deep.y, 1.0) * minf(deep.z, 1.0), 2.0)


## Straight to the renderer: the environment keeps its own numbers, so whoever reads or changes them sees no difference.
func _light(air: Environment, share: float) -> void:
	var now := mixed(air, share)
	RenderingServer.environment_set_ambient_light(air.get_rid(), now.color, RenderingServer.ENV_AMBIENT_SOURCE_COLOR, now.energy,
		now.sky, air.reflected_light_source as RenderingServer.EnvironmentReflectionSource)


## The energy dims what is mirrored of the sky too, so the color carries the rest.
static func mixed(air: Environment, share: float) -> Dictionary:
	var energy := lerpf(air.ambient_light_energy, MIRROR, share)
	var own := air.ambient_light_color.srgb_to_linear() * air.ambient_light_energy
	return {"color": (own.lerp(LIGHT.srgb_to_linear(), share) / maxf(energy, 0.001)).linear_to_srgb(), "energy": energy,
		"sky": lerpf(air.ambient_light_sky_contribution, 0.0, share)}


func _give_back() -> void:
	_shown = 0.0
	if _air != null:
		RenderingServer.environment_set_ambient_light(_air.get_rid(), _air.ambient_light_color, _air.ambient_light_source as RenderingServer.EnvironmentAmbientSource,
			_air.ambient_light_energy, _air.ambient_light_sky_contribution, _air.reflected_light_source as RenderingServer.EnvironmentReflectionSource)
	_air = null

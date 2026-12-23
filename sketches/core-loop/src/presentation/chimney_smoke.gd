extends RefCounted
## The plume over a working chimney, one draw. It stands where it is, unlike SmokeColumn's, which hangs behind the world.

const PUFFS := preload("res://assets/shaders/chimney_smoke.gdshader")
const SmokeColumn := preload("res://src/presentation/smoke_column.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

const FRESH := Color(0.88, 0.86, 0.83)
const OLD := Color(1.0, 0.99, 0.97)
## The wind the smoke over the first world leans in.
const LEAN := Vector3(-0.62, 0.0, -0.13)
const SPREAD := 0.17
const PUFF_MPS := 5.0
## Puffs fill the mouth and hide its rim.
const MOUTH_FULL := 1.35


## Smoke from a round mouth of `radius` that climbs `high` metres.
static func over(parent: Node3D, mouth: Vector3, radius: float, high: float) -> void:
	var look := ShaderMaterial.new()
	look.shader = PUFFS
	var rise := Vector3.UP * high
	var wind := LEAN * high
	var spread := high * SPREAD
	for part: Array in [["erosion", FxLibrary.erosion_atlas()], ["fresh", FRESH], ["old", OLD], ["rise", rise], ["wind", wind],
			["mouth", radius * MOUTH_FULL], ["spread", spread], ["pace", PUFF_MPS / high]]:
		look.set_shader_parameter(part[0], part[1])
	var plume := MeshInstance3D.new()
	plume.name = "Smoke"
	plume.mesh = SmokeColumn.column_mesh()
	plume.material_override = look
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.custom_aabb = AABB(Vector3.ZERO, rise + wind).abs().grow(spread * 1.6)
	plume.position = mouth
	parent.add_child(plume)

extends Node3D

# Camp's yard without its crew, made by the same builders as Camp itself, for title_view_bake.gd to render.

const Layout := preload("res://src/world/camp_layout.gd")
const Ground := preload("res://src/world/camp_ground.gd")
const Yard := preload("res://src/world/camp_yard.gd")
const Lamps := preload("res://src/world/camp_lamps.gd")
const Horizon := preload("res://src/world/camp_horizon.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Palette := preload("res://src/core/palette.gd")

# Where the lens stands and what it looks at: x, metres over the ground there, z.
const LENS := Vector3(-2.4, 1.35, 6.9)
const LOOK := Vector3(-7.3, 1.9, -1.8)
const FOV := 40.0
# Where the crew's other balls were left for the night: three, for when the player sits in a fourth.
const PARKED := [Vector2(-3.9, -25.0), Vector2(-14.6, -14.0), Vector2(-0.6, -36.0)]

var land: Ground
var yard: Yard
var horizon: Horizon
var lamps := Lamps.new()
var environment := Environment.new()


func build() -> void:
	name = "TitleCamp"
	_light()
	land = Ground.new()
	add_child(land)
	yard = Yard.new()
	for piece in land.pieces(global_position, WorldLook.CAMP_TITLE.last_sun, WorldSurface.new()) + yard.pieces(self, land):
		piece.call()
	lamps.hang(yard.places)
	horizon = Horizon.new()
	FarLand.stand(land, Ground.ID, environment, horizon.views(global_position))
	horizon.light([])
	(land.get_node(FarLand.NAME) as FarLand).finish()
	# The rock and soil on the card belong to whichever land was shown last.
	land.surface.activate()


# A point given as metres over the ground at its x and z, in this node's own space.
func over_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, land.height(at.x, at.z) + at.y, at.z)


func parked(index: int) -> Vector3:
	return over_ground(Vector3(PARKED[index].x, 0.0, PARKED[index].y))


func _light() -> void:
	environment.background_mode = Environment.BG_SKY
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	add_child(sun)
	GraphicsPreset.bind(environment, sun, get_viewport())
	# A sky of its own: the game's shared one takes the hour of whichever world was entered last.
	var look := WorldLook.CAMP_TITLE
	var sky := Sky.new()
	sky.sky_material = Palette.time_sky_material(load(Palette.HDRI_SKY))
	var grade := WorldLook.grade(look)
	for key in grade:
		sky.sky_material.set(key, grade[key])
	var values := WorldLook.environment(look, GraphicsPreset.PRESETS[GraphicsPreset.current].air)
	values["sky"] = sky
	GraphicsPreset.set_lighting(self, environment, values, WorldLook.lights(look, sun), "camp", look, true)

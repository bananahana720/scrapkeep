extends Node3D

# The corner of Camp the title shows, rendered beforehand by tools/title_view_bake.gd so that the menu loads
# no part of Camp: a picture that knows how far off everything in it is. Fire, smoke and lamps are real.

const SHADER := preload("res://assets/ui/title/title_view.gdshader")
const WorldLook := preload("res://src/presentation/world_look.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const DIR := "res://assets/ui/title/"
const SHEETS := ["base", "lamp", "fire"]
const BALL_R := 1.0
const FLICKER := 0.16

var environment := Environment.new()
var lens: Transform3D
var fov := 40.0
var aspect := 1.0
# Half the width and height the picture covers at one metre. The title shows a little less.
var half_view := Vector2.ONE
var _scene: Node3D
var _picture := ShaderMaterial.new()
var _fire: Light3D
var _fire_energy := 0.0
var _clock := 0.0


func setup() -> void:
	name = "TitleView"
	_scene = (load(DIR + "title_view.tscn") as PackedScene).instantiate()
	add_child(_scene)
	var eye := _scene.get_node("Lens") as Camera3D
	lens = eye.transform
	var tall := tan(deg_to_rad(eye.fov) * 0.5)
	fov = rad_to_deg(2.0 * atan(tall / float(eye.get_meta("spare"))))
	eye.free()
	_fire = _scene.get_node("FireLamp")
	_fire_energy = _fire.light_energy
	_light()
	_picture.shader = SHADER
	for sheet: String in SHEETS:
		_picture.set_shader_parameter(sheet, load(DIR + sheet + ".webp"))
	var reach := load(DIR + "reach.png") as Texture2D
	_picture.set_shader_parameter("reach", reach)
	_picture.set_shader_parameter("near", load(DIR + "near.png"))
	_picture.set_shader_parameter("lens", lens)
	_picture.set_shader_parameter("to_lens", lens.affine_inverse())
	aspect = reach.get_size().aspect()
	half_view = Vector2(tall * aspect, tall)
	_picture.set_shader_parameter("half_view", half_view)
	_picture.set_shader_parameter("lamp_at", _scene.get_node("CradleLamp").position)
	_picture.set_shader_parameter("fire_at", _fire.position)
	var sheet_view := MeshInstance3D.new()
	sheet_view.name = "Picture"
	sheet_view.mesh = QuadMesh.new()
	sheet_view.material_override = _picture
	sheet_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sheet_view.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	add_child(sheet_view)


# Where the ball rests, its foot. It comes home along +Z.
func cradle() -> Transform3D:
	return (_scene.get_node("Cradle") as Node3D).transform


# The ball's foot `metres` before the cradle.
func way_home(metres: float) -> Vector3:
	var heights: PackedFloat32Array = _scene.get_node("Cradle").get_meta("way")
	var step := clampi(int(metres), 0, heights.size() - 2)
	var at := cradle() * Vector3(0.0, 0.0, metres)
	# The rails end 1.5 m out. From there it rolls on the ground.
	at.y = cradle().origin.y + lerpf(heights[step], heights[step + 1], metres - step) * smoothstep(1.0, 2.4, metres)
	return at


func parked(index: int) -> Vector3:
	return (_scene.get_node("Parked%d" % index) as Node3D).position


# The balls that throw their shadow into the picture, by their middles.
func shade(middles: Array[Vector3]) -> void:
	var rows: Array[Vector4] = []
	for i in 4:
		rows.append(Vector4(middles[i].x, middles[i].y, middles[i].z, BALL_R) if i < middles.size() else Vector4.ZERO)
	_picture.set_shader_parameter("balls", rows)


# Fire is never still, unless the player wants less motion.
func advance(delta: float, live: bool) -> void:
	_clock += delta
	var flare := sin(_clock * 11.3) * 0.45 + sin(_clock * 17.9 + 1.0) * 0.35 + sin(_clock * 5.1) * 0.2 if live else 0.0
	_fire.light_energy = FlashGuard.spike(_fire_energy, _fire_energy * (1.0 + FLICKER * flare))
	_picture.set_shader_parameter("fire_level", _fire.light_energy / _fire_energy)


func _light() -> void:
	environment.background_mode = Environment.BG_SKY
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	add_child(sun)
	GraphicsPreset.bind(environment, sun, get_viewport())
	# A sky of its own: the game's shared one takes the hour of whichever world was entered last.
	var look := WorldLook.CAMP_TITLE
	var sky := Sky.new()
	sky.sky_material = Palette.time_sky_material(load(Palette.HDRI_SKY))
	var grade := WorldLook.grade(look)
	for key in grade:
		sky.sky_material.set(key, grade[key])
	var values := WorldLook.environment(look, false)
	values["sky"] = sky
	GraphicsPreset.set_lighting(self, environment, values, WorldLook.lights(look, sun), "camp", look, true)

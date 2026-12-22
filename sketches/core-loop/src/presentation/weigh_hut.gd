extends Node3D

# The weighing hut in the Pit: hut, plate in the road, and the tall arm that swings out as far as the ball is heavy.
# Only to look at. Nothing here is solid, so nothing can slow, turn or stop the ball.

const Scales := preload("res://src/core/brindle_scales.gd")

const MODEL := "res://assets/models/weigh_hut.glb"
const ART := "res://assets/textures/props/weigh_hut_%s.webp"
const FONT := "res://assets/fonts/IBMPlexSans-SemiBold.ttf"
const ART_KINDS := ["c", "n", "m"]
const VIEW_END_M := 320.0
# The marks on the fan are cut for this swing: tools/blender/weigh_hut.py.
const REST_DEG := -48.0
const FULL_DEG := 62.0
const LEAP_M := 30.0
const CHALK := Color("e8e2d2")
const RUBBED := Color("8f918b")

var scales := Scales.new()
var _arm: Node3D
var _arm_rest: Basis
var _plate: Node3D
var _now: Label3D
var _last: Label3D
var _skin := Vector3(INF, INF, INF)


static func files() -> Array[String]:
	var out: Array[String] = [MODEL]
	for kind in ART_KINDS:
		out.append(ART % kind)
	return out


func build(scene: PackedScene, art: Dictionary) -> void:
	name = "WeighHut"
	var model := scene.instantiate() as Node3D
	add_child(model)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = art.c
	mat.normal_enabled = true
	mat.normal_texture = art.n
	mat.roughness_texture = art.m
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.metallic = 1.0
	mat.metallic_texture = art.m
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.ao_enabled = true
	mat.ao_texture = art.m
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		view.material_override = _flame(mat) if view.name == &"LampGlass" else mat
		view.visibility_range_end = VIEW_END_M
		view.set_meta("no_ink", true)
	_arm = model.find_child("Arm", true, false)
	_plate = model.find_child("PlateMiddle", true, false)
	_arm_rest = _arm.basis
	_now = _chalk(model.find_child("SlateNow", true, false), CHALK, 0.0021)
	_last = _chalk(model.find_child("SlateLast", true, false), RUBBED, 0.0014)
	_turn_arm()


# Where the weigher stands, and which way: his face is toward the road like the door.
func stand() -> Node3D:
	return find_child("Stand", true, false)


# Where the lantern burns, as high as the weigher's face.
func lamp() -> Node3D:
	return find_child("Lamp", true, false)


# What the slate says before the ball has been here in this run. 0 is an empty page.
func write(now: float, last: float) -> void:
	_now.text = "" if now <= 0.0 else "%.2f" % now
	_last.text = "" if last <= 0.0 else "%.2f" % last


# skin: the lowest point of the ball this frame. True on the frame it rolls onto the plate.
func step(dt: float, skin: Vector3) -> bool:
	var here := _plate.global_transform.affine_inverse() * skin
	# The plate is as wide as the road runs through it and as long as the ball rolls: its own X runs along the road.
	here = Vector3(here.z, here.y, here.x)
	# A ball that was set down somewhere else did not roll here.
	var rolled := _skin.distance_to(here) < LEAP_M
	var came := rolled and Scales.rolled_over(_skin, here) and not Scales.rolled_over(_skin, _skin)
	_skin = here
	scales.step(dt)
	_turn_arm()
	return came


# Throws the arm out for this weight. Returns his entry in the book.
func weigh(heft: float, last: float) -> Dictionary:
	scales.weigh(heft)
	write(heft, last)
	return Scales.entry(heft, last)


func _turn_arm() -> void:
	_arm.basis = _arm_rest * Basis(Vector3.RIGHT, deg_to_rad(lerpf(REST_DEG, FULL_DEG, scales.beam)))


# The same painted surface, giving off its own colour.
func _flame(paint: StandardMaterial3D) -> StandardMaterial3D:
	var mat := paint.duplicate() as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission_texture = paint.albedo_texture
	return mat


func _chalk(at: Node3D, colour: Color, pixel: float) -> Label3D:
	var label := Label3D.new()
	label.font = load(FONT)
	label.font_size = 96
	label.outline_size = 0
	label.pixel_size = pixel
	label.modulate = colour
	label.shaded = true
	label.visibility_range_end = 40.0
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.rotation.y = PI
	at.add_child(label)
	return label

extends Node3D

# Brindle himself: fur, coat, face, what he holds, and the move he is in. No body: a ball never touches him.

const Surface := preload("res://src/presentation/character_surface.gd")
const Gaze := preload("res://src/presentation/brindle_gaze.gd")
const COAT := preload("res://assets/shaders/character_coat.gdshader")
const GLASS := preload("res://assets/shaders/character_spectacles.gdshader")

const MODEL := "res://assets/models/brindle.glb"
const ART := "res://assets/textures/characters/brindle_%s.webp"
const ART_KINDS := ["fur_c", "fur_f", "gear_c", "gear_n", "gear_m"]
const LOOPS := ["desk_work", "desk_offer", "desk_bill_hold", "scale_work", "scale_watch", "scale_guard", "coal_walk", "coal_wave"]
const BLEND_S := 0.12
const SINGED := 1.0
const LOOK := {
	"eye": {"iris_pale": Color("8a5a2c"), "iris_deep": Color("2c1a0e"), "eye_white": Color("d8cbb4"), "iris_size": 0.80, "pupil_size": Vector2(0.34, 0.36)},
}
# What the face does in each move: [seconds into it, shape, strength]. The shapes ease from row to row.
const FACES := {
	"desk_work": [[0.0, "", 0.0], [1.30, "wince_squint", 0.5], [1.7, "", 0.0], [3.0, "blink", 1.0], [3.15, "", 0.0], [5.35, "blink", 1.0], [5.5, "", 0.0], [6.7, "blink", 0.7], [7.3, "", 0.0]],
	"desk_rise": [[0.0, "", 0.0], [0.15, "shout_open", 0.8], [0.6, "cheer_grin", 1.0]],
	"desk_offer": [[0.0, "cheer_grin", 1.0]],
	"desk_salute": [[0.0, "cheer_grin", 1.0], [0.3, "shout_open", 0.5], [0.6, "cheer_grin", 1.0]],
	"desk_after_free": [[0.0, "cheer_grin", 0.8], [0.9, "species_quirk", 0.8], [1.9, "", 0.0], [2.6, "blink", 1.0], [2.8, "", 0.0]],
	"desk_bill": [[0.0, "", 0.0], [0.15, "shout_open", 0.5], [0.4, "wince_squint", 0.6], [1.2, "species_quirk", 1.0]],
	"desk_bill_hold": [[0.0, "species_quirk", 1.0]],
	"desk_after_bill": [[0.0, "species_quirk", 1.0], [0.6, "wince_squint", 0.9], [1.0, "brace_grimace", 1.0], [2.0, "", 0.0]],
	"scale_work": [[0.0, "wince_squint", 0.5], [2.6, "cheer_grin", 0.6], [3.3, "", 0.0], [3.7, "blink", 1.0], [3.85, "", 0.0], [5.7, "wince_squint", 0.6], [6.1, "cheer_grin", 0.8], [7.3, "", 0.0], [7.6, "blink", 1.0], [7.75, "", 0.0], [8.4, "wince_squint", 0.5]],
	"scale_rise": [[0.0, "", 0.0], [0.15, "cheer_grin", 0.8]],
	"scale_watch": [[0.0, "cheer_grin", 0.8]],
	"scale_look": [[0.0, "", 0.0], [0.25, "shout_open", 0.4], [0.9, "species_quirk", 0.7], [1.5, "shout_open", 0.4]],
	"scale_write": [[0.0, "", 0.0], [0.4, "wince_squint", 0.5], [1.6, "cheer_grin", 0.8], [2.6, "", 0.0]],
	"scale_impressed": [[0.0, "shout_open", 1.0], [0.6, "blink", 1.0], [0.75, "shout_open", 1.0], [1.6, "cheer_grin", 0.7], [2.9, "", 0.0]],
	"scale_missed": [[0.0, "", 0.0], [0.6, "brace_grimace", 0.5], [1.2, "", 0.0]],
	"scale_shield": [[0.0, "shout_open", 0.7], [0.4, "brace_grimace", 0.8], [1.1, "wince_squint", 0.5]],
	"scale_guard": [[0.0, "wince_squint", 0.5], [1.75, "brace_grimace", 1.0], [2.2, "shout_open", 0.4], [2.7, "species_quirk", 0.7], [3.1, "wince_squint", 0.5]],
	"scale_ease": [[0.0, "", 0.0], [0.3, "blink", 1.0], [0.45, "", 0.0], [1.5, "cheer_grin", 0.6]],
	"coal_walk": [[0.0, "", 0.0], [1.4, "blink", 1.0], [1.55, "", 0.0], [2.6, "cheer_grin", 1.0], [4.2, "", 0.0]],
	"coal_down": [[0.0, "shout_open", 0.7], [0.45, "brace_grimace", 0.5], [0.9, "cheer_grin", 1.0]],
	"coal_wave": [[0.0, "cheer_grin", 1.0]],
	"coal_up": [[0.0, "cheer_grin", 0.7], [1.5, "brace_grimace", 0.5], [2.1, "", 0.0]],
}
const SHAPES := ["blink", "wince_squint", "cheer_grin", "brace_grimace", "shout_open", "species_quirk"]
const FACE_RATE := 16.0

var gaze: Gaze
var _player: AnimationPlayer
var _body: MeshInstance3D
var _rig: Skeleton3D
var _move := ""
var _coats: Array[ShaderMaterial] = []
var _things := {}


static func files() -> Array[String]:
	var out: Array[String] = [MODEL]
	for kind in ART_KINDS:
		out.append(ART % kind)
	return out


func build(scene: PackedScene, art: Dictionary) -> void:
	name = "Brindle"
	var model := scene.instantiate() as Node3D
	add_child(model)
	var mats := Surface.dress(model, art, LOOK)
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		view.set_meta("no_ink", true)
		_things[String(view.name)] = view
		for i in view.mesh.get_surface_count():
			var mat := view.get_surface_override_material(i) as ShaderMaterial
			if mat != null and mat.shader == Surface.LENS:
				mat.shader = GLASS
	_body = _things.get("Brindle")
	assert(not mats.is_empty() and _body != null)
	for i in _body.mesh.get_surface_count():
		var mat := _body.get_surface_override_material(i) as ShaderMaterial
		if mat.shader == Surface.GEAR:
			mat.shader = COAT
			_coats.append(mat)
	_player = model.find_children("*", "AnimationPlayer", true, false)[0]
	# The importer leaves out what stands at rest. Those bones go back to rest instead of keeping the last move.
	_player.deterministic = true
	for move in LOOPS:
		_player.get_animation(move).loop_mode = Animation.LOOP_LINEAR
	gaze = Gaze.new()
	_rig = model.find_children("*", "Skeleton3D", true, false)[0]
	_rig.add_child(gaze)


# His coat, and what he has for the player: tickets or a bill.
func wear(hooked: bool) -> void:
	for thing in ["TicketRoll", "Tickets"]:
		_things[thing].visible = hooked
	_things["Pen"].show()
	for thing in ["Bill", "BillRoll"]:
		_things[thing].visible = not hooked
	for mat in _coats:
		mat.set_shader_parameter("burnt", 0.0 if hooked else SINGED)


# Where he has nothing to sell: his coat and empty paws.
func empty_handed(hooked := true) -> void:
	wear(hooked)
	for thing in ["TicketRoll", "Tickets", "Slip", "Bill", "BillRoll", "Pen"]:
		_things[thing].hide()


# From now on the thing goes where the bone goes. It must stand where the bone stands at rest.
func hold(thing: Node3D, bone: String) -> void:
	var paw := BoneAttachment3D.new()
	_rig.add_child(paw)
	paw.bone_name = bone
	thing.reparent(paw, false)
	thing.transform = Transform3D(_rig.get_bone_global_rest(_rig.find_bone(bone)).basis.inverse(), Vector3.ZERO)


func lengths() -> Dictionary:
	var out := {}
	for move in _player.get_animation_list():
		out[String(move)] = _player.get_animation(move).length
	return out


func play(move: String) -> void:
	_player.play(move, BLEND_S if _move != "" else 0.0)
	_move = move


func _process(delta: float) -> void:
	if _move == "" or _body == null:
		return
	var at := _player.current_animation_position if _player.is_playing() else INF
	var shape := ""
	var strength := 0.0
	for face in FACES.get(_move, []):
		if at >= float(face[0]):
			shape = face[1]
			strength = face[2]
	var ease_in := 1.0 - exp(-FACE_RATE * delta)
	for own in SHAPES:
		var i := _body.find_blend_shape_by_name(own)
		_body.set_blend_shape_value(i, lerpf(_body.get_blend_shape_value(i), strength if own == shape else 0.0, ease_in))

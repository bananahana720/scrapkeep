extends SceneTree

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Glance := preload("res://src/presentation/pilot_glance.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const T := preload("res://tests/support/t.gd")

class Rider extends RefCounted:
	var state := BallState.new()

	func shown_position() -> Vector3:
		return Vector3(50, 7, -12)

	func drive_heading() -> Vector3:
		return Vector3.FORWARD


var _t := T.new("pilot_gestures_test")
var _skel: Skeleton3D
var _live: SkeletonModifier3D
var _anim: AnimationPlayer
var _face: Reactions
var _events := GameEvents.new()
var _rider := Rider.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hero := HeroAssets.previewing()
	root.add_child(hero)
	var smiles := {}
	for pilot in ClassDef.all():
		var pod := Node3D.new()
		root.add_child(pod)
		var seat: Dictionary = hero.fit_pilot_into(pod, pilot.id, pilot.color)
		var glance: Glance = Glance.seat(seat.pilot, pilot.id)
		_face = Reactions.driver_for(seat.pilot, pilot.id)
		_skel = glance.get_skeleton()
		_live = glance.liveliness()
		_live.bind_travel(_rider, _events, _face)
		_live.set_process(false)
		_anim = seat.animator
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_poses(pilot.id)
		for hz in [60, 90, 120]:
			_expressions(pilot.id, hz, smiles)
		pod.free()
	_t.eq("each pilot has a distinct victory expression", smiles.size(), ClassDef.all().size())
	_events.free()
	hero.free()
	quit(_t.verdict())


func _skin(bone: StringName) -> Transform3D:
	var i := _skel.find_bone(bone)
	return _skel.get_bone_global_pose(i) * _skel.get_bone_global_rest(i).affine_inverse()


# Sample the imported clip under the same modifier as the live cockpit.
func _pose(event: String, fraction: float, reduced := false) -> Dictionary:
	_live.set("reduced_motion_override", int(reduced))
	_anim.play(Reactions.ROWS[event].clip, 0.0)
	_anim.advance(0.0)
	_skel.reset_bone_poses()
	_anim.seek(_anim.current_animation_length * fraction, true)
	var authored := _skin(&"head")
	_live.step_now()
	var head := _skin(&"head")
	return {
		"head": head * Vector3(0.0, 0.27, -0.04),
		"gaze": head.basis * Vector3.FORWARD,
		"left": _skel.get_bone_global_pose(_skel.find_bone("hand.L")).origin,
		"right": _skel.get_bone_global_pose(_skel.find_bone("hand.R")).origin,
		"angle": head.basis.z.angle_to(authored.basis.z),
		"unchanged": head.is_equal_approx(authored),
	}


func _poses(id: String) -> void:
	var duck := _pose("near_miss", 0.14)
	var glance := _pose("near_miss", 0.55)
	_t.check(id + " ducks then looks back at the near miss",
		absf(duck.head.x) > 0.15 and glance.head.y > duck.head.y + 0.07 and glance.gaze.z > 0.35)
	var hit := _pose("player_hit", 0.20)
	var recover := _pose("player_hit", 0.60)
	_t.check(id + " interrupts the glance with a hit and catches the weight",
		hit.head.z > recover.head.z + 0.10 and absf(hit.head.x) > 0.12 and recover.gaze.z < -0.65)
	# The driving layer is already breathing during the return blend.
	_t.check(id + " settles within five degrees of the driving pose", _pose("player_hit", 0.99).angle < deg_to_rad(5.0))
	var across := _skel.global_basis.x.normalized() * 6.0
	_events.harpoon_bit.emit(null, _rider.shown_position() + across)
	var right := _pose("harpoon_bit", 0.35)
	var heave := _pose("harpoon_smashed", 0.34)
	_events.harpoon_bit.emit(null, _rider.shown_position() - across)
	var left := _pose("harpoon_bit", 0.35)
	_t.check(id + " braces against the actual cable side and pulls through",
		right.gaze.x > left.gaze.x + 0.60 and right.right.x - right.left.x > 0.38
		and heave.head.distance_to(right.head) > 0.12)
	var cheer := _pose("boss_defeated", 0.38)
	_t.check(id + " shares the win with both hands clear of the eyes",
		cheer.gaze.z > 0.55 and cheer.right.x > cheer.head.x + 0.16 and cheer.left.x < cheer.head.x - 0.16)
	_t.check(id + " respects reduced motion during a live clip", _pose("boss_defeated", 0.38, true).unchanged)


func _advance(hz: int, seconds: float) -> Dictionary:
	for i in roundi(seconds * hz):
		_face.step(1.0 / hz)
	return _face.current_weights()


func _expressions(id: String, hz: int, smiles: Dictionary) -> void:
	var label := "%s at %d Hz " % [id, hz]
	_face.reset()
	_face.trigger("phew")
	var flinch := _advance(hz, 0.10)
	var peek := _advance(hz, 0.30)
	_t.check(label + "blinks once and reopens for the glance", flinch.blink > 0.70 and peek.blink < 0.08)
	_face.trigger("wince")
	var wince := _advance(hz, 0.15)
	_t.check(label + "keeps the wince through a boost", wince.wince_squint > 0.75 and not _face.trigger("rush"))
	_face.trigger("big_cheer")
	var smile := _advance(hz, 0.56 * _anim.current_animation_length)
	_t.check(label + "holds a smile through the second pump", smile.cheer_grin > 0.60)
	if hz == 60:
		smiles[Vector3(smile.cheer_grin, smile.shout_open, smile.species_quirk).snapped(Vector3.ONE * 0.04)] = id
	_advance(hz, _anim.current_animation_length * 0.44)
	_t.eq(label + "relaxes after the celebration", _face.active_event(), "")

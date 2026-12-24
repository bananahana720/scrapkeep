extends SceneTree

# A pilot who is asked to look back over the shoulder does so for as long as that lasts, then turns forward a little
# quicker and keeps the eyes on the road for half a second. The big robot turns its whole body, the others only what is
# above the waist. With reduced motion nobody turns.

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Glance := preload("res://src/presentation/pilot_glance.gd")
const T := preload("res://tests/support/t.gd")

const EYE := Vector3(-3.0, 2.0, 6.0)
const HELD_S := 2.0
const ROAD_S := 0.5
# How far the hips turn, in degrees.
const HIPS := {"pylon_engineer": 0.0, "runner_gunner": 0.0, "remembered_cannon": 30.0}

var _t := T.new("pilot_look_back_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hero := HeroAssets.previewing()
	root.add_child(hero)
	for id in HIPS:
		for hz in [60, 90, 120]:
			_look(hero, id, hz)
		_reduced(hero, id)
	hero.free()
	quit(_t.verdict())


func _seat(hero: Node, id: String) -> Glance:
	var pod := Node3D.new()
	root.add_child(pod)
	var seat: Dictionary = hero.fit_pilot_into(pod, id, ClassDef.by_id(id).color)
	return Glance.seat(seat.pilot, id)


func _look(hero: Node, id: String, hz: int) -> void:
	var glance := _seat(hero, id)
	var delta := 1.0 / hz
	var name := "%s at %d Hz" % [id, hz]
	glance.hold_back(true)
	var back := _until(glance, delta, func(): return glance.turn >= 0.9)
	_for(glance, delta, HELD_S)
	_t.check("%s looks back for as long as it is asked to" % name, back < 1.0 and glance.turn > 0.95, "%.2f after %.2f s" % [glance.turn, back])
	var hips := _hips(glance)
	_t.check("%s turns the hips by %d degrees" % [name, HIPS[id]], absf(hips - HIPS[id]) < 2.0, "%.1f" % hips)
	glance.hold_back(false)
	var ahead := _until(glance, delta, func(): return glance.turn <= 0.1)
	_t.check("%s turns forward, and quicker" % name, ahead > 0.1 and ahead < back, "%.2f s, back took %.2f s" % [ahead, back])
	var most := 0.0
	for i in int(ROAD_S * hz):
		glance.observe(true, EYE, delta)
		most = maxf(most, glance.turn)
	_t.check("%s keeps the eyes on the road" % name, most <= 0.1 and _hips(glance) < 4.0, "%.2f, hips %.1f" % [most, _hips(glance)])


func _reduced(hero: Node, id: String) -> void:
	var glance := _seat(hero, id)
	glance.liveliness().set("reduced_motion_override", 1)
	glance.hold_back(true)
	_for(glance, 1.0 / 60.0, HELD_S)
	_t.check("%s stays as it is with reduced motion" % id, glance.turn == 0.0 and _hips(glance) < 0.1, "%.2f" % glance.turn)


# Seconds of a ball at rest until `done`, at most five.
func _until(glance: Glance, delta: float, done: Callable) -> float:
	var clock := 0.0
	while clock < 5.0 and not done.call():
		glance.observe(true, EYE, delta)
		clock += delta
	return clock


func _for(glance: Glance, delta: float, seconds: float) -> void:
	for i in int(seconds / delta):
		glance.observe(true, EYE, delta)


func _hips(glance: Glance) -> float:
	var skeleton := glance.get_skeleton()
	var bone := skeleton.find_bone("pelvis")
	skeleton.reset_bone_poses()
	var before := skeleton.get_bone_pose_rotation(bone)
	glance.step_now()
	return rad_to_deg(before.angle_to(skeleton.get_bone_pose_rotation(bone)))

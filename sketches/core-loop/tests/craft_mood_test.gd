extends SceneTree
# What a hand-built pilot shows from behind: ears and scarf by speed, hurt and rest, a lamp, and a head that looks at danger.

const CraftBall := preload("res://src/presentation/craft_ball.gd")
const Mood := preload("res://src/presentation/craft_mood.gd")
const Live := preload("res://src/presentation/pilot_liveliness.gd")
const Reactions := preload("res://src/presentation/pilot_reactions.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

const PILOT := "remembered_cannon"

var _t := T.new("craft_mood_test")
var _done := false


class Lookout extends Node:
	var enemy: Node3D
	var asked := 0

	func nearest_enemy(_at: Vector3, _reach: float) -> Node3D:
		asked += 1
		return enemy


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	for hz in [60, 90, 120]:
		_moods(hz)
	_leans()
	_struck()
	_danger()
	_calm()
	_others()
	quit(_t.verdict())
	return true


func _seated() -> Array:
	var pilot := CraftBall.seat_pilot(PILOT)
	root.add_child(pilot)
	return [pilot, pilot.find_children(Mood.NODE_NAME, "SkeletonModifier3D", true, false).front()]


func _leave(pilot: Node3D) -> void:
	# Freed in the frame it was built, it makes the headless renderer print errors about its materials.
	RenderingServer.force_draw(false)
	pilot.free()


func _face_of(pilot: Node3D) -> MeshInstance3D:
	return pilot.find_children("*", "MeshInstance3D", true, false).filter(func(view): return view.find_blend_shape_by_name(Mood.HURT) >= 0).front()


func _run(mood: Mood, seconds: float, speed: float, turn := 0.0, hz := 60) -> Dictionary:
	for i in roundi(seconds * hz):
		mood.step(1.0 / hz, speed, turn)
	return mood.shown()


func _moods(hz: int) -> void:
	var seated := _seated()
	var mood: Mood = seated[1]
	if not _t.check("%d Hz: the pilot has moods" % hz, mood != null):
		return
	var face := _face_of(seated[0])
	for shape in Mood.SHAPES:
		_t.check("the model has the shape %s" % shape, face.find_blend_shape_by_name(shape) >= 0)
	var rest := _run(mood, 1.0, 0.0, 0.0, hz)
	_t.check("%d Hz: at rest nothing streams" % hz, rest.shapes.get("ears_flat", 0.0) < 0.05 and rest.shapes.get("tails_fly", 0.0) < 0.05, str(rest))
	var tilted := {}
	for i in 14 * hz:
		mood.step(1.0 / hz, 0.0, 0.0)
		for ear in ["ear_tilt_l", "ear_tilt_r"]:
			if mood.shown().shapes.get(ear, 0.0) > 0.9:
				tilted[ear] = true
	_t.eq("%d Hz: at rest the ears tilt one after the other" % hz, tilted.size(), 2)
	var fast := _run(mood, 1.5, 20.0, 0.0, hz)
	_t.check("%d Hz: fast lays the ears flat" % hz, fast.shapes.ears_flat > 0.9, str(fast))
	_t.check("%d Hz: fast blows the scarf back" % hz, fast.shapes.tails_fly > 0.4, str(fast))
	var racing := _run(mood, 1.5, 28.0, 0.0, hz)
	_t.check("%d Hz: the full wind holds the scarf up" % hz, racing.shapes.tails_fly > 0.7, str(racing))
	var slow := _run(mood, 2.0, 5.0, 0.0, hz)
	_t.check("%d Hz: slow lets the scarf hang" % hz, slow.shapes.tails_fly < 0.02 and absf(slow.shapes.get("tails_swing", 0.0)) < 0.02, str(slow))
	var brisk := _run(mood, 2.0, 12.0, 0.0, hz)
	_t.check("%d Hz: at 12 m/s the wind only begins to lift it" % hz, brisk.shapes.tails_fly > 0.03 and brisk.shapes.tails_fly < 0.2, str(brisk))
	_run(mood, 1.5, 20.0, 0.0, hz)
	_t.check("%d Hz: fast makes the lamp brighter" % hz, fast.lamp > rest.lamp * 1.5, "%s %s" % [fast.lamp, rest.lamp])
	var left := _run(mood, 1.0, 20.0, 2.0, hz)
	var right := _run(mood, 1.0, 20.0, -2.0, hz)
	_t.check("%d Hz: the head goes into the turn" % hz, left.look > 0.4 and right.look < -0.4, "%.2f %.2f" % [left.look, right.look])
	_t.check("%d Hz: the scarf swings with the turn" % hz, left.shapes.tails_swing > 0.4 and right.shapes.tails_swing < -0.4, "%s %s" % [left, right])
	face.set_blend_shape_value(face.find_blend_shape_by_name(Mood.HURT), 1.0)
	var hurt := _run(mood, 0.5, 20.0, 0.0, hz)
	_t.check("%d Hz: hurt unfolds the ears at any speed" % hz, hurt.shapes.ears_flat < 0.05, str(hurt))
	_t.check("%d Hz: hurt dims the lamp" % hz, hurt.lamp < 0.2, str(hurt.lamp))
	_leave(seated[0])


# How far the upper body stands from upright: x to its left, y forward. A mean over whole breaths.
func _posture(mood: Mood, live: Live, skel: Skeleton3D, speed: float, turn: float) -> Vector2:
	var sum := Vector2.ZERO
	for i in 720:
		mood.step(1.0 / 60.0, speed, turn)
		live.step_motion(1.0 / 60.0, Vector3(0.0, 0.0, -speed), turn)
		if i < 120:
			continue
		skel.reset_bone_poses()
		live.step_now()
		var up := skel.get_bone_global_pose(skel.find_bone("neck")).origin - skel.get_bone_global_pose(skel.find_bone("spine_01")).origin
		sum += Vector2(atan2(-up.x, up.y), atan2(-up.z, up.y))
	return sum / 600.0


func _leans() -> void:
	var seated := _seated()
	var pilot: Node3D = seated[0]
	var live: Live = Live.attach(pilot, PILOT)
	live.reduced_motion_override = 0
	var skel := pilot.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var rest := _posture(seated[1], live, skel, 0.0, 0.0)
	var fast := _posture(seated[1], live, skel, 20.0, 0.0) - rest
	_t.check("fast leans the body forward by about 8 degrees", absf(rad_to_deg(fast.y) - 8.0) < 1.5, "%.1f degrees" % rad_to_deg(fast.y))
	for turn: float in [1.0, -1.0]:
		var lean := rad_to_deg((_posture(seated[1], live, skel, 20.0, turn) - rest).x) * turn
		_t.check("a turn of %.0f leans the body into it" % turn, lean > 6.0, "%.1f degrees" % lean)
	_leave(pilot)


func _struck() -> void:
	var pilot: Node3D = _seated()[0]
	var face = Reactions.driver_for(pilot, PILOT)
	face.trigger("player_hit")
	var held := 0.0
	for i in 120:
		face.step(1.0 / 120.0)
		if _face_of(pilot).get_blend_shape_value(_face_of(pilot).find_blend_shape_by_name(Mood.HURT)) > 0.5:
			held += 1.0 / 120.0
	_t.check("a hit keeps the ears down for 0.4 s", held >= 0.4, "%.2f s" % held)
	_leave(pilot)


func _danger() -> void:
	var seated := _seated()
	var mood: Mood = seated[1]
	var lookout := Lookout.new()
	var enemy := Node3D.new()
	root.add_child(lookout)
	root.add_child(enemy)
	mood.lookout = lookout
	lookout.enemy = enemy
	for row in [[Vector3(-6, 0, -6), 1.0], [Vector3(6, 0, -6), -1.0]]:
		enemy.global_position = row[0]
		for i in 60:
			mood._process(1.0 / 60.0)
		_t.check("the head looks at an enemy at %s" % row[0], mood.shown().look * row[1] > 0.4, "%.2f" % mood.shown().look)
	_t.check("it asks for the nearest enemy at most six times a second", lookout.asked <= 12, str(lookout.asked))
	enemy.global_position = Vector3(0.4, 0, 8)
	for i in 60:
		enemy.global_position.x = 0.4 if i % 2 == 0 else -0.4
		mood._process(1.0 / 60.0)
	_t.check("an enemy straight behind does not swing the head to and fro", mood.shown().look < -0.6, "%.2f" % mood.shown().look)
	lookout.enemy = null
	enemy.free()
	for i in 90:
		mood._process(1.0 / 60.0)
	_t.check("the head comes back when the enemy is gone", absf(mood.shown().look) < 0.05, "%.2f" % mood.shown().look)
	seated[0].position = Vector3(400, 0, 0)
	mood._process(1.0 / 60.0)
	_t.check("a ball set down elsewhere has not raced there", mood.shown().shapes.get("ears_flat", 0.0) < 0.05)
	lookout.free()
	_leave(seated[0])


func _calm() -> void:
	var was := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	var seated := _seated()
	var calm := _run(seated[1], 6.0, 0.0)
	_t.check("less motion: no ear tilts", calm.shapes.get("ear_tilt_l", 0.0) == 0.0 and calm.shapes.get("ear_tilt_r", 0.0) == 0.0)
	calm = _run(seated[1], 1.0, 20.0, 2.0)
	_t.check("less motion: the head stays and the scarf does not flutter", absf(calm.look) < 0.01 and calm.shapes.get("tails_swing", 0.0) == 0.0, str(calm))
	MotionPrefs.reduced_motion = was
	_leave(seated[0])


func _others() -> void:
	var sable := CraftBall.seat_pilot("pylon_engineer")
	_t.check("a pilot without the shapes gets no moods", sable.find_children(Mood.NODE_NAME, "", true, false).is_empty())
	_leave(sable)

extends SceneTree

# Rule (src/presentation/seated_pose.gd): a pilot sitting after work has their hands down where hands
# go, touches what they hold, and never moves in step with a neighbour. Alive, their head finds
# whoever is speaking at the same speed on any display; with reduced motion only the breath is left.

const Sit := preload("res://src/presentation/seated_pose.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const T := preload("res://tests/support/t.gd")

# A hand bone sits inside its paw, so this is about a paw's width.
const REACH := 0.2

var _t := T.new("seated_pose_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var moves := []
	for def in ClassDef.all():
		var id := String(def.id)
		_t.check("%s has a habit" % id, Sit.HABITS.has(id) and Sit.HABITS[id].size() == 2)
		moves.append_array(Sit.HABITS.get(id, []))
	for move in moves:
		_t.eq("only one pilot does %s" % move, moves.count(move), 1)
	for def in ClassDef.all():
		await _person(String(def.id))
	_nobody_in_step()
	await _comes_back()
	await _attention()
	quit(_t.verdict())


func _fit(id: String) -> Array:
	var pod := Node3D.new()
	root.add_child(pod)
	var painter := HeroAssets.new()
	var fitted: Dictionary = painter.fit_pilot_into(pod, id, Color.WHITE)
	painter.free()
	(fitted.animator as AnimationPlayer).stop()
	var skeleton := fitted.pilot.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skeleton.reset_bone_poses()
	await process_frame
	return [pod, skeleton, Sit.seat(fitted.pilot, id)]


func _posed(skeleton: Skeleton3D, sitter) -> void:
	skeleton.reset_bone_poses()
	sitter.step_now()


func _at(skeleton: Skeleton3D, bone: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


func _person(id: String) -> void:
	var fit: Array = await _fit(id)
	var skeleton: Skeleton3D = fit[1]
	var sitter = fit[2]
	for move in Sit.HABITS[id]:
		for bone in Sit.MOVES[move]:
			_t.check("%s: the skeleton has %s" % [id, bone], skeleton.find_bone(bone) >= 0)
	for second in [false, true]:
		sitter.clock = Sit.FIRST_MOVE + Sit.CHANGE + 0.5 if second else 0.0
		_posed(skeleton, sitter)
		var move := String(Sit.HABITS[id][int(second)])
		if not second:
			for side in ["L", "R"]:
				var hand := _at(skeleton, "hand." + side)
				_t.check("%s sits with the %s hand down, not up by the head" % [id, side],
					hand.y <= _at(skeleton, "neck").y + 0.02 and absf(hand.x) <= 0.3, str(hand))
		for thing: Node3D in skeleton.find_children("Held_*", "Node3D", false, false):
			if not thing.visible:
				continue
			var near := minf(thing.global_position.distance_to(_at(skeleton, "hand.L")),
				thing.global_position.distance_to(_at(skeleton, "hand.R")))
			_t.check("%s, %s: a hand is on what they hold" % [id, move], near <= REACH, "%.2f" % near)
	fit[0].queue_free()


# An ear goes again in every round, and what comes out of a hand grows there: nothing stands there from one picture to the next.
func _comes_back() -> void:
	var fit: Array = await _fit("tally")
	var pod: Node3D = fit[0]
	var skeleton: Skeleton3D = fit[1]
	var sitter: Sit = fit[2]
	var ear := skeleton.find_bone("ear.L")
	for turn in 2:
		sitter.clock = Sit.FLICK_AT + Sit.FLICK_S * 0.5 + Sit.CYCLE * turn
		_posed(skeleton, sitter)
		var bent := skeleton.get_bone_pose_rotation(ear).angle_to(skeleton.get_bone_rest(ear).basis.get_rotation_quaternion())
		_say("the ear flicks in round %d" % (turn + 1), bent > 0.3, "%.2f" % bent)
	var washer := skeleton.find_child("Held_washer", false, false) as Node3D
	var last := 0.0
	var most := 0.0
	var largest := 0.0
	for picture in 180:
		sitter.clock = Sit.FIRST_MOVE + picture / 60.0
		_posed(skeleton, sitter)
		var size := washer.scale.x if washer.visible else 0.0
		most = maxf(most, absf(size - last))
		largest = maxf(largest, size)
		last = size
	_say("the washer does not pop into the hand", largest > 0.99 and most < 0.1, "%.2f in one picture, %.2f whole" % [most, largest])
	pod.queue_free()


func _say(label: String, ok: bool, detail: String) -> void:
	var _passed := _t.check(label, ok, detail)


func _nobody_in_step() -> void:
	var starts: Array[float] = []
	for place in 5:
		var sitter = Sit.new()
		sitter.place = place
		while sitter.moving() <= 0.0 and sitter.clock < 60.0:
			sitter.clock += 0.05
		for other in starts:
			_t.check("person %d starts to move on their own" % place, absf(sitter.clock - other) >= 0.8,
				"%.1f and %.1f" % [sitter.clock, other])
		starts.append(sitter.clock)
		sitter.free()


func _yaw(skeleton: Skeleton3D) -> float:
	var at := skeleton.find_bone("head")
	var turned := skeleton.get_bone_global_pose(at).basis * skeleton.get_bone_global_rest(at).basis.inverse()
	var nose: Vector3 = skeleton.global_basis * (turned * (skeleton.global_basis.inverse() * Vector3.FORWARD))
	return rad_to_deg(atan2(-nose.x, -nose.z))


func _attention() -> void:
	var fit: Array = await _fit("tarn")
	var skeleton: Skeleton3D = fit[1]
	var sitter = fit[2]
	_posed(skeleton, sitter)
	var ahead := _yaw(skeleton)
	var heard: Array[float] = []
	for hz in [60, 90, 120]:
		sitter.clock = 0.0
		sitter.look_to(null)
		sitter.step(0.0, true)
		sitter.look_to(Vector3(2.0, 0.2, -1.0))
		for i in hz:
			sitter.step(1.0 / hz)
		_posed(skeleton, sitter)
		heard.append(_yaw(skeleton) - ahead)
	_t.check("the head turns to the right, to whoever is there", heard[0] < -20.0, str(heard))
	_t.check("and turns the same at 60, 90 and 120 Hz", absf(heard[0] - heard[1]) < 1.0 and absf(heard[0] - heard[2]) < 1.0, str(heard))

	# Reduced motion: the chest still rises, and nothing else moves.
	var tail := skeleton.find_bone("tail.01")
	var spine := skeleton.find_bone("spine_02")
	var chest: Array[Quaternion] = []
	for at_s in [Sit.FLICK_AT + Sit.FLICK_S * 0.5, Sit.FIRST_MOVE + Sit.CHANGE + 0.5]:
		sitter.clock = at_s
		sitter.step(0.0, true)
		_posed(skeleton, sitter)
		chest.append(skeleton.get_bone_pose_rotation(spine))
		_t.eq("reduced motion at %.1f s: no second move" % at_s, sitter.moving(), 0.0)
		_t.check("reduced motion at %.1f s: the head stays" % at_s, absf(_yaw(skeleton) - ahead) < 1.0, str(_yaw(skeleton)))
		_t.check("reduced motion at %.1f s: no flick" % at_s,
			skeleton.get_bone_pose_rotation(tail).is_equal_approx(skeleton.get_bone_rest(tail).basis.get_rotation_quaternion()))
	_t.check("reduced motion: the breath is left", not chest[0].is_equal_approx(chest[1]), str(chest))
	fit[0].queue_free()

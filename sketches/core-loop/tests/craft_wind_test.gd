extends SceneTree
# The wind on a hand-built pilot: still at 5 m/s, clear at 20, full at 28, and always against the way the ball travels.

const CraftBall := preload("res://src/presentation/craft_ball.gd")
const Wind := preload("res://src/presentation/craft_wind.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

const AHEAD := Vector3.FORWARD
const SETTLE_S := 2.0
# What is up on the screen for the camera behind the ball, which looks down at it.
const LOOKS_DOWN := deg_to_rad(17.0)

var _t := T.new("craft_wind_test")
var _done := false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	_t.check("still air at 5 m/s", Wind.strength(5.0) == 0.0)
	_t.check("it starts at about 10 m/s", Wind.strength(10.0) > 0.0 and Wind.strength(10.0) < 0.1, "%.2f" % Wind.strength(10.0))
	_t.check("it is clear at 20 m/s", Wind.strength(20.0) > 0.5, "%.2f" % Wind.strength(20.0))
	_t.check("it is full at 28 m/s", Wind.strength(28.0) == 1.0)
	for pilot: String in CraftBall.KITS:
		for hz in [60, 90, 120]:
			_blown(pilot, hz)
		_calm(pilot)
	_travels()
	quit(_t.verdict())
	return true


func _seated(pilot: String) -> Array:
	var model := CraftBall.seat_pilot(pilot)
	root.add_child(model)
	return [model, model.find_children(Wind.NODE_NAME, "SkeletonModifier3D", true, false).front()]


func _leave(model: Node3D) -> void:
	# Freed in the frame it was built, it makes the headless renderer print errors about its materials.
	RenderingServer.force_draw(false)
	model.free()


# The mean over whole waves: how the fur lies, and how far each loose thing is carried.
func _run(wind: Wind, travel: Vector3, hz: int) -> Dictionary:
	for i in roundi(SETTLE_S * hz):
		wind.step(1.0 / hz, travel)
	var skeleton := wind.get_skeleton()
	var drift := Vector3.ZERO
	var carried := {}
	var least := Vector3.INF
	var most := -Vector3.INF
	var count := 4 * hz
	for i in count:
		wind.step(1.0 / hz, travel)
		skeleton.reset_bone_poses()
		var before := _hanging(wind, skeleton)
		wind.stream()
		var now := _hanging(wind, skeleton)
		for bone: int in now:
			carried[bone] = carried.get(bone, Vector3.ZERO) + (now[bone] - before[bone]) / count
		var one: Vector3 = wind.shown().drift
		least = least.min(one)
		most = most.max(one)
		drift += one / count
	skeleton.reset_bone_poses()
	return {"drift": drift, "carried": carried, "waves": (most - least).length()}


func _hanging(wind: Wind, skeleton: Skeleton3D) -> Dictionary:
	var out := {}
	for bone: int in wind.loose():
		var rest := skeleton.get_bone_global_rest(bone)
		out[bone] = skeleton.get_bone_global_pose(bone) * (rest.affine_inverse() * (rest.origin + wind.loose()[bone][0]))
	return out


func _blown(pilot: String, hz: int) -> void:
	var seated := _seated(pilot)
	var wind: Wind = seated[1]
	var name := "%s at %d Hz" % [pilot, hz]
	if not _t.check("%s: there is wind" % name, wind != null):
		return
	var views: Array = seated[0].find_children("*", "MeshInstance3D", true, false)
	_t.check("%s: the fur stands in the space of the bones" % name, views.all(func(view): return view.global_basis.is_equal_approx(wind.get_skeleton().global_basis)))
	for bone: int in wind.loose():
		_t.check("%s: the loose bone is in the model" % name, bone >= 0)
	var slow := _run(wind, AHEAD * 5.0, hz)
	_t.check("%s: nothing stirs at 5 m/s" % name, slow.drift == Vector3.ZERO and slow.waves == 0.0 and slow.carried.values().all(func(way): return way.length() < 0.0001), str(slow))
	var clear := _run(wind, AHEAD * 20.0, hz)
	var full := _run(wind, AHEAD * 28.0, hz)
	_t.check("%s: at 20 m/s the fur streams back" % name, clear.drift.z > 0.4 and absf(clear.drift.x) < 0.05, str(clear.drift))
	_t.check("%s: at 28 m/s more so" % name, full.drift.z > clear.drift.z * 1.3, str(full.drift))
	_t.check("%s: it waves" % name, full.waves > 0.2, "%.2f" % full.waves)
	var back := _run(wind, -AHEAD * 28.0, hz)
	_t.check("%s: rolling backwards blows the other way" % name, back.drift.z < -0.6, str(back.drift))
	for bone: int in wind.loose():
		_t.check("%s: what hangs loose streams back" % name, full.carried[bone].z > 0.02 and full.carried[bone].z > clear.carried[bone].z, "%s, at 20 %s" % [full.carried[bone], clear.carried[bone]])
		var up := Vector3.UP.rotated(Vector3.RIGHT, -LOOKS_DOWN)
		_t.check("%s: the camera behind sees it rise, not droop" % name, full.carried[bone].dot(up) > 0.02, "%.3f m" % full.carried[bone].dot(up))
	_leave(seated[0])


func _calm(pilot: String) -> void:
	var was := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	var seated := _seated(pilot)
	var calm := _run(seated[1], AHEAD * 28.0, 60)
	_t.check("%s, less motion: the wind lies steady" % pilot, calm.drift.z > 0.6 and calm.waves < 0.01, str(calm))
	MotionPrefs.reduced_motion = was
	_leave(seated[0])


# The module reads the travel off the ball itself, turned as the pilot is turned.
func _travels() -> void:
	var seated := _seated("pylon_engineer")
	var model: Node3D = seated[0]
	var wind: Wind = seated[1]
	model.rotation.y = PI / 2.0
	for i in 120:
		model.position += model.basis * AHEAD * 28.0 / 60.0
		wind._process(1.0 / 60.0)
	var ahead: Vector3 = wind.shown().blow
	_t.check("the wind comes from where the pilot rolls to", ahead.z > 0.9 and absf(ahead.x) < 0.05, str(ahead))
	var fresh := _seated("pylon_engineer")
	fresh[1]._process(1.0 / 60.0)
	fresh[0].position = Vector3(400, 0, 0)
	fresh[1]._process(1.0 / 60.0)
	_t.check("a ball set down elsewhere has not raced there", fresh[1].shown().blow == Vector3.ZERO)
	_leave(fresh[0])
	_leave(model)

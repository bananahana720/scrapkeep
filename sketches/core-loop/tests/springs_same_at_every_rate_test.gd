extends SceneTree
# What swings on a machine or a prop swings the same at 60, 90 and 120 pictures a second, and in a crowd that ticks half as often.
# guards: src/presentation/prop_motion_rig.gd _step_part
# guards: src/presentation/machine_body.gd _travel
# guards: src/presentation/enemy_clips.gd _sample_procedural
# guards: src/ui/ending_sequence.gd _follow

const PropMotionRig := preload("res://src/presentation/prop_motion_rig.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EndingSequence := preload("res://src/ui/ending_sequence.gd")
const T := preload("res://tests/support/t.gd")

# How often a second each is looked at, whatever its own rate.
const LOOKS := 30
const SECONDS := 1.2


class Foe extends Node3D:
	var velocity := Vector3.ZERO
	@warning_ignore("unused_private_class_variable")
	var _atk := {}


var _t := T.new("springs_same_at_every_rate_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	EnemyMotion.motion_scale = 1.0
	_same("a knocked prop", _prop, [30, 90, 120], 0.002)
	_same("a machine that pulls away and stops dead", _machine, [90, 120], 0.012)
	_same("who follows the ball", _follower, [30, 90, 120], 0.01)
	_blend()
	_blow()
	quit(_t.verdict())


func _same(what: String, swing: Callable, rates: Array, most: float) -> void:
	var sixty: Array = swing.call(60)
	var size := 0.0
	for one: Vector3 in sixty:
		size = maxf(size, one.length())
	_say(what + " does swing", size > most * 4.0, "%.3f" % size)
	for hz: int in rates:
		var other: Array = swing.call(hz)
		var apart := 0.0
		for i in sixty.size():
			var a: Vector3 = sixty[i]
			var b: Vector3 = other[i]
			apart = maxf(apart, a.distance_to(b))
		_say("%s swings the same at %d as at 60 Hz" % [what, hz], apart <= most, "%.4f apart of %.3f" % [apart, size])


func _prop(hz: int) -> Array:
	var rig := PropMotionRig.new()
	var host := Node3D.new()
	var joint := Node3D.new()
	host.add_child(joint)
	root.add_child(host)
	var part: PropMotionRig.PartState = rig.add_part("arm", joint, {})
	rig.apply_impulse(Vector3.RIGHT, 1.0)
	var seen := []
	for tick in roundi(SECONDS * hz):
		rig.step(1.0 / hz)
		if (tick + 1) % roundi(float(hz) / LOOKS) == 0:
			seen.append(part.jolt_offset)
	host.free()
	return seen


# Half a second of pulling away at 12 metres a second each second, then it stands from one tick to the next.
func _machine(hz: int) -> Array:
	var body := MachineBody.new()
	var foe := Foe.new()
	root.add_child(foe)
	root.add_child(body)
	body.set_physics_process(false)
	body.enemy = foe
	var seen := []
	var speed := 0.0
	for tick in roundi(SECONDS * hz):
		body.call("_travel", 1.0 / hz)
		if (tick + 1) % roundi(float(hz) / LOOKS) == 0:
			var lean: Vector2 = body.get("_lean")
			seen.append(Vector3(lean.x, lean.y, 0.0))
		speed = speed + 12.0 / hz if tick < roundi(0.5 * hz) else 0.0
		foe.position.z -= speed / hz
	body.free()
	foe.free()
	return seen


# How far it is from its place beside a ball that runs off at 8 metres a second and stops.
func _follower(hz: int) -> Array:
	var scene := EndingSequence.new()
	scene.companion = Node3D.new()
	var seen := []
	for tick in roundi(SECONDS * hz):
		scene.elapsed = float(tick + 1) / hz
		var goal := Vector3.RIGHT * 8.0 * minf(maxf(scene.elapsed - 0.1, 0.0), 0.5)
		scene.call("_follow", goal)
		if (tick + 1) % roundi(float(hz) / LOOKS) == 0:
			seen.append(scene.companion.position - goal)
	scene.companion.free()
	scene.free()
	return seen


func _blend() -> void:
	for hz: int in [30, 60, 120]:
		var clips := EnemyClips.new()
		var foe := Foe.new()
		var joint := Node3D.new()
		root.add_child(foe)
		root.add_child(clips)
		clips.add_child(joint)
		clips.set_physics_process(false)
		clips.enemy = foe
		clips.set("_procedural", true)
		clips.set("_proc_joint", joint)
		clips.set("clip", "move")
		var ticks := 0
		while ticks == 0 or float(clips.get("_blend_left")) > 0.0001:
			clips.call("_physics_process", 1.0 / hz)
			ticks += 1
			if ticks > hz:
				break
		_say("one move blends into the next in the same time at %d ticks a second" % hz, absf(float(ticks) / hz - EnemyClips.BLEND) <= 1.01 / hz, "%.3f s" % (float(ticks) / hz))
		clips.free()
		foe.free()


# From the end of a wind-up to the first pictures of the blow: no jump, and nearly all there after two pictures.
func _blow() -> void:
	var clips := EnemyClips.new()
	var joint := Node3D.new()
	root.add_child(clips)
	clips.add_child(joint)
	clips.set("_procedural", true)
	clips.set("_proc_joint", joint)
	clips.set("clip", "windup")
	clips.set("_proc_pose", Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3.ZERO))
	clips.set("_step_s", 1.0 / 60)
	clips.call("_set_clip", "attack")
	var goal: Transform3D = clips.call("_eval_procedural", "attack", 0.0)
	var far := rad_to_deg(Quaternion(Basis(Vector3.RIGHT, 1.2)).angle_to(goal.basis.get_rotation_quaternion()))
	var left := []
	for picture in 3:
		clips.call("_sample_procedural", "attack", 0.0, 1.0)
		var drawn: Transform3D = clips.get("_proc_pose")
		left.append(rad_to_deg(drawn.basis.get_rotation_quaternion().angle_to(goal.basis.get_rotation_quaternion())) / far)
	_say("a blow does not jump from its wind-up", left[0] > 0.2 and left[0] < 0.6, "%.2f of the way left after one picture" % left[0])
	_say("a blow is there after two pictures, and whole after three", left[1] < 0.15 and left[2] < 0.01, "%.2f, %.2f" % [left[1], left[2]])
	clips.free()


func _say(label: String, ok: bool, detail: String) -> void:
	var _passed := _t.check(label, ok, detail)

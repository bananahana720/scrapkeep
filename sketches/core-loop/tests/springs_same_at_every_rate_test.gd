extends SceneTree
# What swings on a machine or a prop swings the same at 60, 90 and 120 pictures a second, and with
# the longer ticks of a crowd. That a crowd does tick so can't be seen without a window.
# guards: src/presentation/prop_motion_rig.gd _step_part
# guards: src/presentation/machine_body.gd travel
# guards: src/presentation/enemy_clips.gd _sample_procedural
# guards: src/ui/ending_sequence.gd follow

const PropMotionRig := preload("res://src/presentation/prop_motion_rig.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const EndingSequence := preload("res://src/ui/ending_sequence.gd")
const T := preload("res://tests/support/t.gd")

# How often a second each is looked at, whatever its own rate.
const LOOKS := 30
const SECONDS := 1.2


class Foe extends CharacterBody3D:
	@warning_ignore("unused_signal")
	signal attack_phase(facts: Dictionary)
	var kind := "chaser"
	var reaction_pivot: Node3D
	@warning_ignore("unused_private_class_variable")
	var _atk := {}


var _t := T.new("springs_same_at_every_rate_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	EnemyMotion.motion_scale = 1.0
	EnemyClips.headless = true
	_same("a knocked prop", _prop, [30, 90, 120], 0.002)
	_same("a machine that pulls away and stops dead", _machine, [90, 120], 0.012)
	_same("who follows the ball", _follower, [30, 90, 120], 0.01)
	_same("a machine that stops driving", _stops, [30, 120], 0.02)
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
	var foe := Foe.new()
	root.add_child(foe)
	var stage := Node3D.new()
	root.add_child(stage)
	var body: MachineBody = MachineBody.stand("chaser", stage, 0.0)
	body.set_physics_process(false)
	body.enemy = foe
	var seen := []
	var speed := 0.0
	for tick in roundi(SECONDS * hz):
		body.travel(1.0 / hz)
		if (tick + 1) % roundi(float(hz) / LOOKS) == 0:
			var lean: Vector2 = body.leaning()
			seen.append(Vector3(lean.x, lean.y, 0.0))
		speed = speed + 12.0 / hz if tick < roundi(0.5 * hz) else 0.0
		foe.position.z -= speed / hz
	stage.free()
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
		scene.follow(goal)
		if (tick + 1) % roundi(float(hz) / LOOKS) == 0:
			seen.append(scene.companion.position - goal)
	scene.companion.free()
	scene.free()
	return seen


# It drives, then it stands: how its body goes over from the one to the other.
func _stops(hz: int) -> Array:
	var foe := _foe()
	var driver := EnemyClips.seat(foe)
	driver.set_physics_process(false)
	var joint := foe.reaction_pivot.find_child("Clip_Procedural", false, false) as Node3D
	var seen := []
	foe.velocity = Vector3.FORWARD * 6.0
	for tick in roundi(SECONDS * hz):
		if tick == roundi(0.4 * hz):
			foe.velocity = Vector3.ZERO
		if tick < roundi(0.4 * hz):
			foe.position.z -= 6.0 / hz
		driver.call("_physics_process", 1.0 / hz)
		if (tick + 1) % roundi(float(hz) / LOOKS) == 0 and (tick + 1.0) / hz > 0.41:
			seen.append(joint.position * 4.0 + joint.basis.get_euler())
	foe.free()
	return seen


# From the end of a wind-up to the blow: no jump, and there after three pictures.
func _blow() -> void:
	var foe := _foe("bola_thrower")
	var driver := EnemyClips.seat(foe)
	driver.set_physics_process(false)
	var tick := 1.0 / Engine.physics_ticks_per_second
	foe._atk = {"phase": "windup", "progress": 1.0, "tele": null}
	driver.call("_physics_process", tick)
	var seen := [_joints(foe)]
	foe._atk = {}
	foe.attack_phase.emit({"phase": "strike"})
	for picture in 3:
		driver.call("_physics_process", tick)
		seen.append(_joints(foe))
	var first := _most_turned(seen[0], seen[1])
	var whole := _most_turned(seen[0], seen[3])
	_say("a blow turns far", whole > 20.0, "%.0f degrees" % whole)
	_say("a blow does not jump out of its wind-up", first > whole * 0.45 and first < whole * 0.8, "%.0f of %.0f degrees in the first picture" % [first, whole])
	foe.free()


func _foe(kind := "chaser") -> Foe:
	var foe := Foe.new()
	foe.kind = kind
	foe.reaction_pivot = Node3D.new()
	foe.add_child(foe.reaction_pivot)
	# Bare nodes stand for its parts. The chaser gets none, so its whole body moves as one.
	if kind != "chaser":
		var parts: Dictionary = EnemyClips.ROWS[kind].parts
		for specs: Array in parts.values():
			for spec: String in specs:
				_part(foe.reaction_pivot, spec)
	root.add_child(foe)
	return foe


func _part(pivot: Node3D, path: String) -> void:
	var at := pivot
	for piece in path.split("/"):
		if not at.has_node(piece):
			var node := Node3D.new()
			node.name = piece
			at.add_child(node)
		at = at.get_node(piece) as Node3D


func _joints(foe: Foe) -> Array[Quaternion]:
	var turns: Array[Quaternion] = []
	for joint: Node3D in foe.find_children("Clip_*", "Node3D", true, false):
		turns.append(joint.basis.get_rotation_quaternion())
	return turns


func _most_turned(a: Array[Quaternion], b: Array[Quaternion]) -> float:
	var most := 0.0
	for i in a.size():
		most = maxf(most, rad_to_deg(a[i].angle_to(b[i])))
	return most


func _say(label: String, ok: bool, detail: String) -> void:
	var _passed := _t.check(label, ok, detail)

# smoke: solo timeout=300s
extends SceneTree

# The Islands' Warden wears a solid of twenty shapes on the bones of his picture. With the ball near him it fits his
# picture in every step. With the ball far off it is at most a twentieth of a second old.
# PLANT --plant-far -> [60 Hz: near him the solid fits in every step], [90 Hz: near him the solid fits in every step], [120 Hz: near him the solid fits in every step]: he takes the ball for far away

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Warden := preload("res://src/combat/warden.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const STAGE := 5
const FINGER := "Finger0_1"


# Bends a finger before each step, as his picture does when he moves, and looks after it whether the solid went along.
class Hand extends Node:
	var bend: Callable
	var look: Callable

	func _init(first: Callable, last: Callable) -> void:
		bend = first
		look = last
		process_physics_priority = -1000 if first.is_valid() else 1000

	func _physics_process(_delta: float) -> void:
		(bend if bend.is_valid() else look).call()


var _t := T.new("warden_solid_far_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	while not _game.flow.in_stage() or not _game.ctx.terrain.is_ready(STAGE):
		await physics_frame
	var warden
	var skeleton: Skeleton3D
	for i in 900:
		await physics_frame
		warden = _game.flow.warden
		if not is_instance_valid(warden):
			continue
		var found: Array = warden.find_children("*", "Skeleton3D", true, false)
		if not found.is_empty() and warden.get_shape_owners().size() > 10:
			skeleton = found[0]
			break
	_t.check("he wears a solid of many shapes", skeleton != null, str(warden))
	if skeleton != null:
		var before := Engine.physics_ticks_per_second
		for hz: int in RATES:
			Engine.physics_ticks_per_second = hz
			await _watch(warden, skeleton, hz, false)
			await _watch(warden, skeleton, hz, true)
		Engine.physics_ticks_per_second = before
	_game.free()
	quit(_t.verdict())


func _watch(warden, skeleton: Skeleton3D, hz: int, far: bool) -> void:
	var bone := skeleton.find_bone(FINGER)
	var away: bool = far or T.plant_active("--plant-far")
	var at: Vector3 = warden.global_position + Vector3(0.0, 30.0, Warden.FAR_SOLID_M * 1.5 if away else 60.0)
	_game.player.reset_to(at, Vector3.ZERO)
	@warning_ignore("integer_division")
	for i in hz / 4:
		await physics_frame
	var seen := [0, 0, 0, 0]
	var first := Hand.new(func() -> void:
		seen[0] += 1
		skeleton.set_bone_pose_rotation(bone, Quaternion(Vector3.RIGHT, 0.4 * sin(seen[0]))), Callable())
	var last := Hand.new(Callable(), func() -> void:
		var sits := _fits(warden, skeleton, bone)
		seen[1] += int(sits)
		seen[2] = 0 if sits else seen[2] + 1
		seen[3] = maxi(seen[3], seen[2]))
	root.add_child(first)
	root.add_child(last)
	while seen[0] < hz:
		_game.player.reset_to(at, Vector3.ZERO)
		await physics_frame
	first.free()
	last.free()
	var fits: int = seen[1]
	var steps: int = seen[0]
	if far:
		_t.check("%d Hz: far off the solid rests in some steps" % hz, fits < steps, "fits in %d of %d" % [fits, steps])
		_t.check("%d Hz: but no longer than a twentieth of a second" % hz, (seen[3] + 1.0) / hz <= Warden.FAR_SOLID_S + 0.001, "%d steps" % seen[3])
	else:
		_t.check("%d Hz: near him the solid fits in every step" % hz, fits == steps, "%d of %d" % [fits, steps])


# One of his shapes sits on the finger: it is as far from the bone as in the row.
func _fits(warden, skeleton: Skeleton3D, bone: int) -> bool:
	var pose: Transform3D = warden.global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(bone)
	for shape: int in warden.get_shape_owners():
		var place: Transform3D = warden.shape_owner_get_transform(shape)
		if place.basis.is_equal_approx(pose.basis.orthonormalized()) and place.origin.distance_to(pose.origin) < 3.0:
			return true
	return false

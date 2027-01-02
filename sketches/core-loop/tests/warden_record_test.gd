extends SceneTree

# PLANT --plant-blind -> [dam steam: reads as announced]

# Three Wardens fight with a machine of their own, whose signs are no children of the game. The run recorder
# (tools/bot_fairness.gd) has to see them, or it calls every blow of theirs unannounced.

const T := preload("res://tests/support/t.gd")
const BotFairness := preload("res://tools/bot_fairness.gd")
const Dam := preload("res://src/combat/warden_dam.gd")
const Flume := preload("res://src/combat/warden_flume.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const DT := 1.0 / 60.0

var t := T.new("warden_record_test")


class Ground:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Stones:
	var marks: Array[Dictionary] = []

	func telegraphs(_w: Variant, ball: Vector3) -> Array[Dictionary]:
		return Islands.rows_of(marks, ball)


class Keeper:
	extends Node3D
	var kind := "warden"
	var home := Vector3.ZERO
	var terrain := Ground.new()
	var mount_driver: Variant = null

	func telegraph() -> Variant:
		return null

	func is_dead() -> bool:
		return false


class Water:
	var elapsed := 0.0


class Hand:
	var at := Vector3.ZERO
	var tuning := Tuning.new()

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


class Run:
	var stage := 1

	func alive() -> bool:
		return true


class Flow:
	func in_stage() -> bool:
		return true

	func state_name() -> String:
		return "stage"


class Game:
	extends Node
	var flow := Flow.new()
	var run := Run.new()
	var player := Hand.new()


# `step` runs the sign one tick on and says when the blow falls. What the recorder calls that blow.
func _told(machine: Variant, ball: Vector3, step: Callable) -> String:
	var game := Game.new()
	root.add_child(game)
	game.player.at = ball
	var keeper := Keeper.new()
	keeper.mount_driver = null if T.plant_active("--plant-blind") else machine
	keeper.add_to_group("enemy")
	root.add_child(keeper)
	var fair := BotFairness.new()
	fair.setup(game, Callable())
	for i in 600:
		fair.tick(DT)
		if step.call():
			fair.hit("warden", 10.0)
			break
	var out := ",".join(fair.take_told())
	keeper.free()
	game.free()
	return out


func _case(name: String, machine: Variant, inside: Vector3, outside: Vector3, step: Callable, again: Callable) -> void:
	again.call()
	var near := _told(machine, inside, step)
	var _in := t.check("%s: reads as announced" % name, near == "telegraphed", near)
	again.call()
	var far := _told(machine, outside, step)
	var _out := t.check("%s: a ball it does not lie on was not told" % name, far == "untelegraphed", far)


func _initialize() -> void:
	await process_frame
	var dam := Dam.new()
	var here := Vector3(3, 1, -60)
	_case("dam steam", dam, here, here + Vector3(20, 0, 0), func() -> bool:
		var _hit: bool = dam.vent.step(DT, here)
		return dam.vent.remaining <= 0.0,
		func() -> void: dam.vent.arm(here))
	var keeper := Keeper.new()
	dam.count.phase = 2
	var foot: Vector3 = dam.foot(keeper)
	_case("dam water", dam, foot + Vector3(0, 1, 5), foot + Vector3(30, 1, 5), func() -> bool:
		dam.count.advance(DT, 0.0)
		return dam.count.live(),
		func() -> void: dam.count.time = 0.0)
	dam.timber = true
	_case("dam timber", dam, foot + Vector3(5, 1.5, 0), foot + Vector3(12, 1.5, 0), func() -> bool:
		dam.count.advance(DT, 0.0)
		return dam.log_position(keeper).z <= foot.z + 2.0,
		func() -> void: dam.count.time = 0.0)
	# What is told lies where the timber really comes by.
	var strays := 0
	for i in 20:
		dam.count.time = 3.0 + Dam.TIMBER_TIME * i / 20.0
		strays += int(not Dam.in_timber_way(dam.log_position(keeper) - foot))
	var _lies := t.check("dam timber: its way is the one the timber takes", strays == 0, str(strays))
	keeper.free()

	var flume := Flume.new()
	_case("pump burst", flume, here, here + Vector3(20, 0, 0), func() -> bool:
		flume.pressure.warning -= DT
		return flume.pressure.warning <= 0.0,
		func() -> void:
		flume.pressure.strike = here
		flume.pressure.warning = Flume.Pressure.WARN)
	var water := Water.new()
	flume.pressure.warning = 0.0
	flume.pressure.surge = water
	_case("pump flood", flume, Vector3(10, 1, 10), Vector3(10, 9, 10), func() -> bool:
		water.elapsed += DT
		return water.elapsed > Flume.Pressure.RISE + 0.5,
		func() -> void: water.elapsed = 0.0)

	var stones := Stones.new()
	for kind: String in ["ballast", "rope"]:
		var mark: Node3D = Islands.ballast_mark(root, Ground.new(), here, Vector3.ZERO) if kind == "ballast" \
			else Islands.whip_mark(root, Ground.new(), 0, here, Vector3.ZERO)
		stones.marks = [{"mark": mark}]
		var left := [1.0]
		_case("islands %s" % kind, stones, here, here + Vector3(0, 60, 0), func() -> bool:
			left[0] -= DT
			return left[0] <= 0.0,
			func() -> void: left[0] = 1.0)
		mark.free()
	quit(t.verdict())

extends SceneTree

# Rule: while the next park is entered behind the spray of a crest, the spray stays shut although the ride has ended, and
# the entry happens exactly once: behind the spray where a picture is seen, on the spot where none is.

const T := preload("res://tests/support/t.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const CrestSpray := preload("res://src/world/park/crest_spray.gd")
const Flow := preload("res://src/core/flow.gd")

var t := T.new("spray_hold_test")


class Ride extends DamRide:
	func _init(shut: float) -> void:
		_covered = shut


class Root extends Node:
	var takes := false
	var held: Array[Callable] = []

	func cross_under_spray(enter: Callable) -> bool:
		if takes:
			held.append(enter)
		return takes


class Crossing extends Flow:
	var entered: Array[int] = []

	func run_ends_after(_stage: int) -> bool:
		return false

	func _settle_brindle_cobalt_pick() -> void:
		pass

	func leaves_on(ride: DamRide) -> void:
		_exit_ride = ride
		_advance_from(1, Vector3.ZERO)

	func enter_stage(index: int, _carried: Vector3, _retry: bool) -> void:
		entered.append(index)


class Ctx:
	var root: Node


func _initialize() -> void:
	_run.call_deferred()


func _spray(ride: DamRide) -> ColorRect:
	var spray := ColorRect.new()
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = "shader_type canvas_item; uniform float wash = 0.0;"
	paint.set_shader_parameter("wash", 1.0)
	spray.material = paint
	root.add_child(spray)
	ride._spray = spray
	return spray


func _second() -> void:
	for _i in Engine.physics_ticks_per_second:
		await physics_frame


func _run() -> void:
	var _ok := true
	var ride := Ride.new(1.0)
	var spray := _spray(ride)
	ride.hold_spray(true)
	ride.clear()
	await _second()
	_ok = t.near("held, it stays shut after the ride", ride.spray_drawn(), 1.0, 0.001)
	ride.hold_spray(false)
	await _second()
	_ok = t.check("let go, it opens and is gone", not is_instance_valid(spray))

	var plain := Ride.new(1.0)
	spray = _spray(plain)
	plain.clear()
	await _second()
	_ok = t.check("a ride nobody holds opens by itself", not is_instance_valid(spray))

	var water := CrestSpray.new()
	var before := water.moved()
	water.flow_on(3.0)
	_ok = t.check("after a stop of 3 s the water goes on by one picture", water.moved() > before and water.moved() - before <= 1.0 / 30.0 + 0.0001, "%.3f s" % (water.moved() - before))
	root.add_child(water)
	before = water.moved()
	for _i in 5:
		await process_frame
	_ok = t.check("it moves with every picture", water.moved() > before)
	water.free()
	await process_frame

	for row: Array in [[true, 1.0, 1, 0], [false, 1.0, 0, 1], [true, 0.5, 0, 1]]:
		var flow := Crossing.new()
		var host := Root.new()
		host.takes = row[0]
		flow.ctx = Ctx.new()
		flow.ctx.root = host
		flow.leaves_on(Ride.new(row[1]))
		var what := "a picture %s, spray %.1f" % ["is seen" if row[0] else "is not seen", row[1]]
		_ok = t.eq(what + ": behind the spray", host.held.size(), row[2])
		_ok = t.eq(what + ": on the spot", flow.entered.size(), row[3])
		for enter: Callable in host.held:
			enter.call()
		_ok = t.eq(what + ": into park 2, once", flow.entered, [2] as Array[int])
		flow.free()
		host.free()
	quit(t.verdict())

extends SceneTree
# guards: src/combat/camp_work.gd _play _join

# A machine that plays its act without a second hand, on bare ground and without the
# game around it: nothing else shows how fast a long body runs round its work.
const T := preload("res://tests/support/t.gd")
const CampWork := preload("res://src/combat/camp_work.gd")
const Acts := preload("res://src/combat/camp_acts.gd")
const Roster := preload("res://src/combat/roster.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const TOP_MPS := 22.0

var t := T.new("camp_work_alone_test")


class Ground extends Node:
	func height(_x: float, _z: float) -> float:
		return 0.0
	func drop_point(x: float, z: float, up := 0.0) -> Vector3:
		return Vector3(x, up, z)
	func normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP


class Motion extends RefCounted:
	var velocity := Vector3.ZERO
	var grounded := true


class Ball extends Node3D:
	var state := Motion.new()
	func shown_position() -> Vector3:
		return Vector3(0.0, 1.0, 60.0)
	func ball_position() -> Vector3:
		return shown_position()
	func planar_velocity() -> Vector3:
		return Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var ground := Ground.new()
	world.add_child(ground)
	var ball := Ball.new()
	world.add_child(ball)
	var events := GameEvents.new()
	root.add_child(events)
	for kind: String in ["drill_crew", "prop_crew"]:
		await _alone(kind, world, ground, ball, events)
	quit(t.verdict())


func _alone(kind: String, world: Node3D, ground: Ground, ball: Ball, events: Node) -> void:
	var script: GDScript = load(String(Roster.row(kind)["script"]))
	var body: Node3D = script.new()
	body.position = Vector3(0.0, 1.5, 0.0)
	world.add_child(body)
	var _ready: Variant = body.call("setup", ball, ground, world, func() -> bool: return true, 1.0, {"kind": kind})
	var scene: Node3D = CampWork.gather([body], world, ball, ground, events, Vector3.RIGHT)
	var step := 1.0 / Engine.physics_ticks_per_second
	var work: Dictionary = Roster.row(kind)["work"]
	var act: Dictionary = Acts.ACTS[work["act"]]
	# The first second carries it to its place.
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	var fastest := 0.0
	var last := body.global_position
	for i in ceili(float(act["loop"]) / step):
		await physics_frame
		fastest = maxf(fastest, body.global_position.distance_to(last) / step)
		last = body.global_position
	var _at_work: bool = t.check("%s alone is still at work" % kind, scene != null and bool(body.call("is_at_work")))
	var _calm: bool = t.check("%s alone: no act is faster than 22 m/s" % kind, fastest > 1.0 and fastest <= TOP_MPS, "%.1f m/s" % fastest)
	scene.queue_free()
	body.queue_free()

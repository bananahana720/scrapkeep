# smoke: solo fixed-fps=90 timeout=120s
# PLANT --plant-slow -> [26 m/s at 0 degrees, 90 Hz: the ball is never deep in the drawn wood]
extends SceneTree

# The broken rail behind a Hauler has no body, so its posts and bars have to be gone before the ball is where they are
# drawn. A ball rolls at a post and at a bar on a straight edge, straight on and aslant, at 60, 90 and 120 Hz.

const EdgeRail := preload("res://src/combat/edge_rail.gd")
const T := preload("res://tests/support/t.gd")

const BALL_M := 1.05
const DEEP_M := 0.4
const SPEEDS := [3.0, 7.0, 14.0, 26.0, 45.0]
const DEGREES := [0.0, 60.0]
# To the side of the gap's middle: a post, and the bars between two posts.
const AT_M := [7.5, 9.2]


class Edge:
	func height(_x: float, z: float) -> float:
		return 0.0 if z < 0.0 else -30.0


class Ball extends Node3D:
	func ball_position() -> Vector3:
		return global_position


class Events extends Node:
	signal world_fact(kind: String, at: Vector3)


class Keeper extends Node:
	func is_dead() -> bool:
		return false


var _silent := 0
var _heard: Array[String] = []
var _t := T.new("edge_rail_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for deg: float in DEGREES:
				var deepest := 0.0
				var flew := 0
				for off: float in AT_M:
					var got: Array = await _roll(speed, deg, off, hz)
					deepest = maxf(deepest, got[0])
					flew += int(got[1])
				_t.check("%d m/s at %d degrees, %d Hz: the ball is never deep in the drawn wood" % [speed, deg, hz], deepest <= DEEP_M and flew == AT_M.size(), "%.2f m, %d of %d hit" % [deepest, flew, AT_M.size()])
	_t.eq("every post that flies off cracks once, and none that stands", _silent, 0)
	quit(_t.verdict())


func _roll(speed: float, deg: float, off: float, hz: int) -> Array:
	_heard.clear()
	var home := Node3D.new()
	var events := Events.new()
	events.name = "GameEvents"
	events.world_fact.connect(func(kind: String, _at: Vector3) -> void: _heard.append(kind))
	home.add_child(events)
	root.add_child(home)
	var ball := Ball.new()
	var keeper := Keeper.new()
	home.add_child(ball)
	home.add_child(keeper)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(deg))
	var hit := Vector3(off, BALL_M, -EdgeRail.IN_M)
	ball.global_position = hit - way * maxf(6.0, speed * 0.2)
	var rail = EdgeRail.raise(home, Edge.new(), {"at": Vector3(0, 0, -0.5), "dir": Vector3.BACK}, keeper, ball)
	for i in hz:
		await physics_frame
	var deepest := 0.0
	for i in int(hz * 14.0 / speed):
		ball.global_position += way * speed / hz
		await physics_frame
		if _t.plant_active("--plant-slow"):
			for bay in rail.bays:
				bay.speed *= 0.5
		for part: MeshInstance3D in rail.find_children("*", "MeshInstance3D", true, false):
			if part.is_visible_in_tree():
				var half: Vector3 = part.mesh.size * 0.5
				var at: Vector3 = part.global_transform.affine_inverse() * ball.global_position
				deepest = maxf(deepest, BALL_M - at.distance_to(at.clamp(-half, half)))
	var gone: int = rail.bays.filter(func(bay): return bay.left >= 0.0).size()
	_silent += int(_heard.count(EdgeRail.BREAKS) != gone)
	var flew := gone > 0
	home.free()
	return [deepest, flew]

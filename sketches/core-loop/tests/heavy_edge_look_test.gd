# guards: src/combat/ballast_heavy.gd _read_rim
# guards: src/combat/island_edge.gd nearest_break look_for_breaks best_break
# smoke: fixed-fps=60
# PLANT --plant-whole-look -> [60 Hz: stranded, it looks in two directions a step at most]
# PLANT --plant-lost-best -> [a look in parts finds the edge a whole one finds]
extends SceneTree

# A heavy machine with no edge in reach looks for one again and again. It may not read all the ground round it in one
# step for that: that stops the picture.

const BallastHeavy := preload("res://src/combat/ballast_heavy.gd")
const IslandEdge := preload("res://src/combat/island_edge.gd")
const T := preload("res://tests/support/t.gd")

const WATCHED_S := 3.0
# Nearer reads are for its own feet.
const FAR_M := 10.0
const EVERY := 360.0 / IslandEdge.DIRECTIONS

var _t := T.new("heavy_edge_look_test")


# Flat to the west. To the east it has holes, and banks a heavy machine cannot walk over.
class Land extends RefCounted:
	var from: Node3D
	var looked := {}
	var farthest := 0.0

	func height(x: float, z: float) -> float:
		var way := Vector2(x - from.position.x, z - from.position.z) if from != null else Vector2.ZERO
		if way.length() > FAR_M:
			looked[posmod(roundi(rad_to_deg(way.angle()) / EVERY), IslandEdge.DIRECTIONS)] = true
			farthest = maxf(farthest, way.length())
		if x > 0.0 and sin(x * 0.05) * sin(z * 0.04) > 0.5:
			return -20.0
		return 8.0 * maxf(0.0, sin(z * 0.07)) if x > 0.0 else 0.0

	func drop_point(x: float, z: float, above: float) -> Vector3:
		return Vector3(x, height(x, z) + above, z)


class Ball extends Node3D:
	func ball_position() -> Vector3:
		return position


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz: int in [60, 90, 120]:
		await _stranded(hz)
	_in_parts()
	quit(_t.verdict())


func _stranded(hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	var yard := Node3D.new()
	root.add_child(yard)
	var ball := Ball.new()
	ball.position = Vector3(-300.0, 1.0, 60.0)
	yard.add_child(ball)
	var heavy := BallastHeavy.new()
	var land := Land.new()
	land.from = heavy
	heavy.kind = "ballast_heavy"
	heavy.position = Vector3(-300.0, 1.0, 0.0)
	yard.add_child(heavy)
	heavy.setup(ball, land, yard, func() -> bool: return true, 1.0)
	for i in 3:
		await physics_frame
	var _is_stranded := _t.check("%d Hz: with no edge in reach it is stranded" % hz, heavy.beached)
	var most := 0
	var all := {}
	land.farthest = 0.0
	for i in roundi(WATCHED_S * hz):
		land.looked.clear()
		if T.plant_active("--plant-whole-look"):
			heavy.beached = false
		await physics_frame
		most = maxi(most, land.looked.size())
		all.merge(land.looked)
	var _few := _t.check("%d Hz: stranded, it looks in two directions a step at most" % hz, most <= 2, "%d" % most)
	var _round := _t.check("%d Hz: and still looks all the way round" % hz, all.size() == IslandEdge.DIRECTIONS
		and land.farthest > BallastHeavy.SEEK - IslandEdge.STEP * 2.0, "%d directions, %.1f m" % [all.size(), land.farthest])
	yard.free()


func _in_parts() -> void:
	var land := Land.new()
	var edges := 0
	var none := 0
	var wrong := 0
	var farther := 0
	for x in range(-200, 200, 23):
		for z in range(-150, 150, 31):
			var at := Vector3(x, 0.0, z)
			var whole := IslandEdge.nearest_break(land, at, BallastHeavy.SEEK, BallastHeavy.RIM_DROP)
			var found := {}
			for first in range(0, IslandEdge.DIRECTIONS, 2):
				found = IslandEdge.look_for_breaks(land, at, BallastHeavy.SEEK, BallastHeavy.RIM_DROP, first, first + 2,
					{} if T.plant_active("--plant-lost-best") else found)
			edges += int(not whole.is_empty())
			none += int(whole.is_empty())
			wrong += int(IslandEdge.best_break(found) != whole or whole != found.get("level", whole))
			farther += int(found.has("level") and found.level != found.near)
	var _same := _t.check("a look in parts finds the edge a whole one finds", wrong == 0 and edges > 20 and none > 20 and farther > 5,
		"%d wrong of %d with an edge, %d of them past a nearer one up a bank, and %d without" % [wrong, edges, farther, none])

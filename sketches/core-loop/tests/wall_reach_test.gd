extends SceneTree

# A floor blow climbs a wall only so far, and the mark shows exactly what is hit (combat/reach.gd).
# PLANT --plant-mark-only-cap -> [ring on the floor, 3 m up the wall: the mark and the hit agree]
# PLANT --plant-light-on-cliffs -> [a cliff face, 1.5 m up: the light stays off]

const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Reach := preload("res://src/combat/reach.gd")
const Lit := preload("res://tests/support/lit.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const FOOT := 4.0
# Metres of rise per metre out past the foot of the wall: about 72 degrees.
const RISE := 3.0

# A level floor with a flat ledge 8 m up past x = FOOT, and a second floor at the first one's
# height beyond a 9 m pit that lies from z = 10 to z = 20.
class Shelf extends RefCounted:
	func height(x: float, z: float) -> float:
		if x > FOOT:
			return 8.0
		return -9.0 if z > 10.0 and z < 20.0 else 0.0


# A level floor with a face of about 83 degrees along x = FOOT.
class Cliff extends RefCounted:
	const RISE_M := 8.0

	func height(x: float, _z: float) -> float:
		return maxf(x - FOOT, 0.0) * RISE_M


var t := T.new("wall_reach_test")
var world: Node3D


# A level floor with a wall standing along x = FOOT, and a gentle hill behind, at -x.
class Canyon extends RefCounted:
	func height(x: float, _z: float) -> float:
		if x > FOOT:
			return (x - FOOT) * RISE
		return maxf(-x - 4.0, 0.0) * 0.55


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	world = Node3D.new()
	root.add_child(world)
	var canyon := Canyon.new()
	var floor_ring: Node3D = Telegraph.ring(world, canyon, Threat.Type.INSTANT, Vector3(1.0, 0.0, 0.0), 10.0)
	_up_the_wall("ring on the floor", floor_ring, canyon, 0.0, [true, true, false, false])
	_at_the_limit("ring on the floor", floor_ring, canyon, 0.0)

	var aimed: Node3D = Telegraph.ring(world, canyon, Threat.Type.INSTANT, _on_wall(canyon, 8.0, 0.0), 6.0)
	_up_the_wall("ring aimed at a ball on the wall", aimed, canyon, 0.0, [true, true, true, true])

	var side: Node3D = Telegraph.lane(world, canyon, Threat.Type.LANE, Vector3(1.0, 0.0, -20.0), Vector3.BACK, 40.0, 14.0)
	_up_the_wall("street along the foot of the wall", side, canyon, 0.0, [true, true, false, false])

	var into: Node3D = Telegraph.lane(world, canyon, Threat.Type.LANE, Vector3(-2.0, 0.0, 30.0), Vector3.RIGHT, 9.0, 4.0)
	_up_the_wall("street fired up the wall", into, canyon, 30.0, [true, true, false, false])

	var fan: Node3D = Telegraph.secondary_wedge(world, canyon, Threat.Type.INSTANT, Vector3(-2.0, 0.0, 120.0),
		Vector3.RIGHT, 11.0, 30.0, 0.9)
	_up_the_wall("wedge thrown at the wall", fan, canyon, 120.0, [true, true, false, false])

	var slag := Hazard.new()
	slag.ground = func(point: Vector3) -> float: return canyon.height(point.x, point.z)
	slag.commit_annulus("slag", Threat.Type.INSTANT, Vector3(1.0, 0.0, 0.0), Vector2(0.0, 10.0), 3.5, 1.0, 0.5)
	world.add_child(slag)
	_up_the_wall("boss pool on the floor", slag, canyon, 0.0, [true, true, false, false])
	_at_the_limit("boss pool on the floor", slag, canyon, 0.0)

	var bolt := Hazard.new()
	bolt.ground = slag.ground
	bolt.commit_annulus("bolt", Threat.Type.INSTANT, Vector3(1.0, 0.0, 0.0), Vector2(0.0, 10.0), 3.5, 1.0, 0.5)
	bolt.tall = true
	world.add_child(bolt)
	_up_the_wall("bolt from the sky", bolt, canyon, 0.0, [true, true, true, true])

	# A mark at the foot of a slope lies up it: a slope is floor, however high it goes.
	var at_foot: Node3D = Telegraph.ring(world, canyon, Threat.Type.INSTANT, Vector3(-3.0, 0.0, 60.0), 12.0)
	_up_the_slope("ring at the foot of a slope", at_foot, canyon, 60.0)
	var up_it: Node3D = Telegraph.lane(world, canyon, Threat.Type.LANE, Vector3(2.0, 0.0, 90.0), Vector3.LEFT, 18.0, 8.0)
	_up_the_slope("street up a slope", up_it, canyon, 90.0)

	_up_a_cliff()

	var shelf := Shelf.new()
	var under: Node3D = Telegraph.lane(world, shelf, Threat.Type.LANE, Vector3(1.0, 0.0, -5.0), Vector3.BACK, 40.0, 8.0)
	under.set_progress(0.5)
	for case: Array in [["on the ledge above the street", Vector3(4.8, 8.0, 2.0), false],
			["on the far side of the pit", Vector3(1.0, 0.0, 30.0), true]]:
		var at: Vector3 = case[1] + Vector3.UP * Tuning.RADIUS
		t.eq("a ball %s: the hit" % case[0], under.contains(at), case[2])
		t.eq("a ball %s: the mark" % case[0], _lit(under.light(), shelf, at), case[2])
	quit(t.verdict())


# No ball rides a face this upright (Reach.CLIFF_Y): the mark stops at its foot, though the blow reaches.
func _up_a_cliff() -> void:
	var cliff := Cliff.new()
	var mark: Node3D = Telegraph.ring(world, cliff, Threat.Type.INSTANT, Vector3(1.0, 0.0, 0.0), 10.0)
	mark.set_progress(0.5)
	if T.plant_active("--plant-light-on-cliffs"):
		GroundLight.shared_material().set_shader_parameter("cliff", 0.0)
	var foot := Vector3(FOOT - 0.5, Tuning.RADIUS, 0.0)
	var up := Vector3(FOOT + 1.5 / Cliff.RISE_M, 1.5 + Tuning.RADIUS, 0.0)
	t.check("a cliff face, at its foot: the light is there", _lit(mark.light(), cliff, foot))
	t.check("a cliff face, 1.5 m up: the light stays off", not _lit(mark.light(), cliff, up))


func _up_the_slope(name: String, mark: Node3D, canyon: Canyon, z: float) -> void:
	mark.set_progress(0.5)
	for up: float in [0.0, 1.5, 3.0, 5.0]:
		var x := -4.0 - up / 0.55
		var at := Vector3(x, canyon.height(x, z) + Tuning.RADIUS, z)
		var where := "%s, %s m up the slope: " % [name, up]
		t.check(where + "the hit", mark.contains(at))
		t.check(where + "the mark shows it", _lit(mark.light(), canyon, at))


# Mark and blow end at the one height, Reach.CLIMB_M.
func _at_the_limit(name: String, mark: Node3D, canyon: Canyon, z: float) -> void:
	for side: float in [-0.05, 0.05]:
		var at := _on_wall(canyon, Reach.CLIMB_M + side, z)
		var where := "%s, %s the limit of reach: " % [name, "just under" if side < 0.0 else "just over"]
		t.eq(where + "the hit", mark.contains(at), side < 0.0)
		t.eq(where + "the mark", _lit(mark.light(), canyon, at), side < 0.0)


# The ball's centre when it rolls on the wall `up` metres above the floor.
func _on_wall(canyon: Canyon, up: float, z: float) -> Vector3:
	var x := FOOT + up / RISE - 0.001
	return Vector3(x, canyon.height(x, z) + Tuning.RADIUS, z)


func _up_the_wall(name: String, mark: Node3D, canyon: Canyon, z: float, hit: Array) -> void:
	if mark.has_method("set_progress"):
		mark.set_progress(0.5)
	else:
		mark.step(0.1)
	if T.plant_active("--plant-mark-only-cap"):
		mark.tall = true
	var heights := [0.0, 1.5, 3.0, 8.0]
	for i in heights.size():
		var at := _on_wall(canyon, heights[i], z)
		var where := "%s, %s m up the wall: " % [name, heights[i]]
		t.eq(where + "the hit", mark.contains(at), hit[i])
		t.eq(where + "the mark and the hit agree", _lit(mark.light(), canyon, at), mark.contains(at))


# Whether the light takes the surface under the ball.
func _lit(light: GeometryInstance3D, ground: RefCounted, ball: Vector3) -> bool:
	return Lit.takes(light, func(at: Vector3) -> float: return ground.height(at.x, at.z), ball)

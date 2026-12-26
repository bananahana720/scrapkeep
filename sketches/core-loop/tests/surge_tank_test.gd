extends SceneTree

# The surge tank (surge_tank.gd) on a made-up slope, with no game.
# (a) it rests on its slope and on nothing the ball could run into;
# (b) a chock knocked out, water at its foot or a ball close behind it each let it go, once, with every chock;
# (c) it runs to the foot of the slope, no faster than a solid may, and bursts there;
# (d) the ball that catches it knocks it on and keeps its own speed;
# (e) the Dam's own tank never takes the camera of a ball that rolls by it into its inside.
# PLANT --plant-slow-tank -> [(e) 60 Hz: the camera is never inside the tank]: a tank that does not hurry for the ball

const T := preload("res://tests/support/t.gd")
const SurgeTank := preload("res://src/world/surge_tank.gd")
const Roller := preload("res://src/world/roller.gd")
const Destructibles := preload("res://src/world/destructibles.gd")

const ROW := {"id": "tank", "run": [[0, 0, 5], [0, 120, 10]]}
const SOLID_MPS := 60.0
const SLOPE := 0.3

# How far the camera hangs behind the ball and to either side of it, and the lanes past the tank in park_dam.json.
const CAMERA_BACK_M := 9.0
const CAMERA_SIDE_M := 3.0
const LANES := [124, 128, 131, 133, 134, 135, 136, 137]

var tick := 1.0 / Engine.physics_ticks_per_second
var t := T.new("surge_tank_test")


class FakeGround:
	var wet := false

	func height(_x: float, z: float) -> float:
		return -z * SLOPE

	func material_at(_point: Vector3) -> Dictionary:
		return {"material": "water" if wet else "rock"}


class FakeEvents:
	signal world_fact(kind: String, at: Vector3)


class FakeState:
	var velocity := Vector3.ZERO


class FakePlayer:
	var at := Vector3(60, 0, -60)
	var state := FakeState.new()

	func ball_position() -> Vector3:
		return at


class FakeCtx:
	var terrain := FakeGround.new()
	var events := FakeEvents.new()
	var player := FakePlayer.new()
	var destructibles


var facts := []


func _initialize() -> void:
	await process_frame
	_rest()
	for by: String in ["chock", "water", "ball"]:
		_let_go(by)
	_catch()
	_pass_by()
	quit(t.verdict())


func _stand(row := ROW) -> Array:
	facts.clear()
	var ctx := FakeCtx.new()
	ctx.events.world_fact.connect(func(kind: String, _at: Vector3) -> void: facts.append(kind))
	var pieces := Destructibles.new()
	root.add_child(pieces)
	pieces.build([], {"cruise": 14.0})
	ctx.destructibles = pieces
	var works := SurgeTank.new()
	root.add_child(works)
	works.setup(ctx, row, true)
	return [works, pieces, ctx]


func _go(works, seconds: float) -> void:
	for i in roundi(seconds / tick):
		works._physics_process(tick)
		works._process(tick)


func _drop(made: Array) -> void:
	made[0].free()
	made[1].free()


func _rest() -> void:
	var made := _stand()
	_go(made[0], 2.0)
	t.check("(a) it waits", made[0].tank.phase == Roller.RESTING and facts.is_empty())
	var gap := INF
	for i in 41:
		var z := -4.0 + i * 0.2
		gap = minf(gap, made[0].tank.at.distance_to(Vector3(0, -z * SLOPE, z)))
	t.check("(a) on the slope, neither sunk nor floating", gap > SurgeTank.RADIUS_M and gap < SurgeTank.RADIUS_M + 0.3, "%.2f" % gap)
	t.eq("(a) with no body", made[0].find_children("*", "CollisionObject3D", true, false).size(), 0)
	_drop(made)


func _let_go(by: String) -> void:
	var made := _stand()
	match by:
		"chock":
			made[1].hit_piece(made[0].chock_id(4), "ram", INF, Vector3.ZERO, Vector3.BACK, 14.0)
		"water":
			made[2].terrain.wet = true
		"ball":
			made[2].player.at = made[0].tank.at + Vector3(0, 0, -7)
	_go(made[0], tick * 2.0)
	t.check("(b) %s: it goes" % by, facts.has("surge_loose") and made[0].tank.phase == Roller.ROLLING)
	t.check("(b) %s: with every chock" % by, range(SurgeTank.CHOCKS).all(func(i): return made[1].state_of(made[0].chock_id(i)) != "intact"))
	made[2].terrain.wet = false
	made[2].player.at = Vector3(60, 0, -60)
	var fastest := 0.0
	for i in roundi(12.0 / tick):
		_go(made[0], tick)
		fastest = maxf(fastest, made[0].tank.velocity.length())
	t.eq("(c) %s: once down and once burst" % by, [facts.count("surge_loose"), facts.count("surge_burst")], [1, 1])
	t.check("(c) %s: at the foot, no faster than a solid may" % by, made[0].tank.at.z > 115.0 and fastest < SOLID_MPS, "z %.0f, %.0f m/s" % [made[0].tank.at.z, fastest])
	_drop(made)


func _catch() -> void:
	var made := _stand()
	made[1].hit_piece(made[0].chock_id(0), "ram", INF, Vector3.ZERO, Vector3.BACK, 14.0)
	_go(made[0], 0.5)
	var velocity := Vector3(0, 0, 30)
	made[2].player.state.velocity = velocity
	made[2].player.at = made[0].tank.at + Vector3(0, 0, -4)
	_go(made[0], tick * 2.0)
	t.check("(d) it goes on faster than the ball", made[0].tank.velocity.z > velocity.z, "%.0f" % made[0].tank.velocity.z)
	t.eq("(d) and the ball as before", made[2].player.state.velocity, velocity)
	_drop(made)


# Its own long axis is the model's longest side.
func _half_long(view: Node3D) -> float:
	var box := AABB()
	for part: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
		box = box.merge(part.transform * part.get_aabb())
	return box.get_longest_axis_size() * 0.5


func _pass_by() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_dam.json"))
	var row: Dictionary = park.tank_rows[0]
	for hz: int in [60, 90, 120]:
		tick = 1.0 / hz
		var inside := []
		var loose := 0
		var nearest := INF
		for x: float in LANES:
			for speed: float in [15.0, 22.0, 30.0]:
				var made := _stand(row)
				var tank: Roller = made[0].tank
				var half_long := _half_long(tank.view)
				made[2].player.state.velocity = Vector3.ZERO if T.plant_active("--plant-slow-tank") else Vector3(0, 0, speed)
				var worst := INF
				for i in roundi(110.0 / speed * hz):
					var z := 175.0 + i * speed * tick
					made[2].player.at = Vector3(x, made[2].terrain.height(x, z) + 1.0, z)
					_go(made[0], tick)
					if tank.phase != Roller.ROLLING and tank.phase != Roller.RESTING:
						continue
					for side: float in [-CAMERA_SIDE_M, 0.0, CAMERA_SIDE_M]:
						var off: Vector3 = Vector3(x + side, tank.at.y, z - CAMERA_BACK_M) - tank.at
						var out := absf(off.dot(tank.axle)) - half_long
						worst = minf(worst, maxf(out, absf(off.dot(tank.axle.cross(Vector3.UP))) - tank.radius))
				nearest = minf(nearest, worst)
				loose += int(facts.has("surge_loose"))
				if worst < 0.0:
					inside.append("x %d at %d m/s: %.1f m deep" % [x, speed, -worst])
				_drop(made)
		print("(e) %d Hz: nearest %.1f m outside" % [hz, nearest])
		t.eq("(e) %d Hz: the camera is never inside the tank" % hz, inside, [])
		t.check("(e) %d Hz: and balls close by still set it off" % hz, loose >= 12, "%d of %d" % [loose, LANES.size() * 3])
	tick = 1.0 / Engine.physics_ticks_per_second

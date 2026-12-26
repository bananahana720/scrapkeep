extends SceneTree

# A fast ball that rolls into or along the Dam's cliff while the player looks past it. A place for the lens before the rock
# is free, so the lens gets there in time: rock is not drawn from inside, and a lens carried through it makes the whole
# cliff go and come back within a few pictures. The ways are those of two players right after the Warden fell.
# In the looks named here a place is free all the way. In others there is none, and the lens goes through the rock as ever.
# On the way there the lens never goes faster than the ball itself, in any look: a metre made up in one picture is a jolt.
# PLANT --plant-told-slow -> [the lens stays before the cliff]
# PLANT --plant-looks-late -> [the lens stays before the cliff]
# PLANT --plant-at-once -> [the lens never jumps]
# PLANT --plant-lifted -> [way 2: the lens never jumps]
const T := preload("res://tests/support/t.gd")
const Walk := preload("res://tools/support/camera_walk.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Terrain := preload("res://src/world/terrain.gd")
const MAP := "park_dam"
const WARM_S := 0.25
# When the ball is where, then the looks as degrees from north with how high the player looks.
const WAYS := [
	{"path": [[0.0, Vector3(-38.6, 7.0, 554.0)], [0.35, Vector3(-38.9, 4.2, 565.5)], [0.475, Vector3(-39.3, 3.5, 569.4)], [0.61, Vector3(-38.1, 5.0, 571.5)]],
		"looks": [Vector2(345.0, -0.3), Vector2(330.0, -0.3), Vector2(315.0, -0.3), Vector2(330.0, 0.0), Vector2(0.0, 0.0)]},
	{"path": [[0.0, Vector3(-35.6, 6.2, 554.0)], [0.424, Vector3(-35.6, 6.2, 571.8)], [0.85, Vector3(-35.6, 6.2, 589.7)]],
		"looks": [Vector2(200.0, 0.0), Vector2(205.0, 0.0), Vector2(210.0, 0.0)]},
]
const RATES := [30, 60, 90, 120]
# Here the way out leads through rock or right across the picture, so only the pace is held to a limit.
const JOLTS := [Vector2(255.0, -0.3), Vector2(255.0, -0.15), Vector2(270.0, 0.0), Vector2(270.0, -0.3), Vector2(285.0, 0.0), Vector2(285.0, -0.3), Vector2(300.0, 0.0), Vector2(300.0, -0.3), Vector2(315.0, 0.0)]
# The ball goes at up to 42 m/s, and the lens' own pace beside it is part of the way.
const PACE_MOST := 45.0


class LateLens extends Walk.Chase:
	func _soon(_ball: Vector3, _stay: Vector3, _floor_at: Callable) -> Vector3:
		return Vector3.INF


class AtOnceLens extends Walk.Chase:
	func _hurry(_from: Vector3, to: Vector3, _pace: float, _way: LensWay, _floor_at: Callable) -> Vector3:
		return to


class LiftedLens extends Walk.Chase:
	func _lifted(ball: Vector3, floor_at: Callable) -> Vector3:
		return _over_ground(cam.global_position, ball, floor_at)


class Brush extends Walk:
	var told_slow := false
	var pictures := 0
	var inside := 0
	var pace := 0.0
	var fast := ""
	var where := ""

	func along(path: Array, look: Vector2, hz: int) -> void:
		var step := 1.0 / hz
		var physics := 1.0
		var shown := Vector3.INF
		rig.snap(Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(look.x)), look.y)
		for tick in int((WARM_S + float(path[-1][0])) * hz):
			var now := maxf(tick * step - WARM_S, 0.0)
			var part := 0
			while part < path.size() - 2 and float(path[part + 1][0]) <= now:
				part += 1
			var from: Array = path[part]
			var to: Array = path[part + 1]
			var lasts := float(to[0]) - float(from[0])
			_ball.at = (from[1] as Vector3).lerp(to[1], (now - float(from[0])) / lasts)
			_ball.at.y = maxf(_ball.at.y, float(floor_at.call(_ball.at.x, _ball.at.z)) + 1.0)
			_ball.state.velocity = Vector3.ZERO if told_slow else ((to[1] as Vector3) - from[1]) / lasts
			_ball.state.grounded = false
			physics += step * PHYSICS_HZ
			while physics >= 1.0:
				physics -= 1.0
				_tick_arm()
			rig._process(step)
			rig.frame_pod(_told, _on_cut, shown)
			var eye := rig.cam.global_position
			if tick * step > WARM_S:
				pictures += 1
				var went := shown.distance_to(eye - _ball.at) * hz
				if went > pace:
					pace = went
					fast = "ball %s, looks %s, %d Hz" % [_ball.at.snappedf(0.1), look, hz]
				if eye.y < float(floor_at.call(eye.x, eye.z)):
					inside += 1
					where = "ball %s, lens %s, looks %s, %d Hz" % [_ball.at.snappedf(0.1), eye.snappedf(0.1), look, hz]
			shown = eye - _ball.at


var t := T.new("camera_brush_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	ParkTerrain.draw_regions = false
	var row: Dictionary = ParkDefs.DEFS.filter(func(def: Dictionary) -> bool: return def.map == MAP)[0]
	var ground := ParkTerrain.new()
	root.add_child(ground)
	ground.start(MAP, Terrain.map_named(MAP, row.stage), false)
	await physics_frame
	await physics_frame
	var height := func(x: float, z: float) -> float: return Terrain.grid_height(ground.heights, x, z, ground.holes, ground.under)
	var lens: Script = LateLens if T.plant_active("--plant-looks-late") else AtOnceLens if T.plant_active("--plant-at-once") else LiftedLens if T.plant_active("--plant-lifted") else Walk.Chase
	for i in WAYS.size():
		var pictures := 0
		var inside := 0
		var most := 0.0
		var where := ""
		var fast := ""
		for look: Vector2 in WAYS[i].looks + JOLTS:
			for hz: int in RATES:
				var walk := Brush.new(world, height, lens)
				walk.told_slow = T.plant_active("--plant-told-slow")
				walk.along(WAYS[i].path, look, hz)
				if look in WAYS[i].looks:
					pictures += walk.pictures
					inside += walk.inside
					where = walk.where if walk.inside > 0 else where
				if walk.pace > most:
					most = walk.pace
					fast = walk.fast
				walk.rig.free()
		t.check("way %d: the lens stays before the cliff" % (i + 1), pictures > 0 and inside == 0, "%d of %d pictures inside, %s" % [inside, pictures, where])
		t.check("way %d: the lens never jumps" % (i + 1), most <= PACE_MOST, "%.0f m/s against the ball, %s" % [most, fast])
	ground.free()
	quit(t.verdict())

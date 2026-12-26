extends SceneTree

# A ball that crosses a rail bed of the park keeps its speed. Balls roll over each bed where it lies, straight across, at a
# slant and onto both ends, and are compared with the same balls on the same floor without the bed. A hill takes a little
# speed on the way up and gives it back on the way down; an edge takes it for good. No bed throws
# the ball up. --park=N looks at one park only.
# --plant-kerb lays a square bed of the same height on top.

const Game := preload("res://src/game.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

const RAILS := {2: ["wasteway_rails"], 4: ["bore_rails", "haulage_rails"]}
const RATES := [60, 90, 120]
const SPEEDS := {2: [10.0, 14.0, 20.0, 26.0, 30.0], 4: [10.0, 20.0, 30.0]}
# Degrees between the ball's way and the rail: 0 and 180 are the two ends.
const TURNS := [0, 25, 40, 60, 90, 120, 140, 155, 180, 205, 220, 240, 270, 300, 320, 335]
const BESIDE := [-3.0, 0.0, 3.0]
const KEPT := 0.95
const KEPT_ON_TOP := 0.9
const KERB := Vector3(4.0, 0.6, 16.0)
# In the second park banks rise 6 m beside the rail, and a ball that starts or ends on one gets its speed from there.
const RUN_UP_M := {2: 0.5, 4: 5.0}
# So a ball is watched only this far from the rail there, 2 m beyond the bed.
const LEVEL_M := {2: 5.0, 4: INF}
# Up to this speed a ball goes up over the bed at most so much faster than over the floor without it.
const UP_MOST := 3.0
const UP_TO := 26.0
const BED_M := 5.0

var _t := T.new("rail_bed_roll_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for park: int in RAILS:
		if _asked() in [0, park]:
			await _park(park)
	quit(_t.verdict())


func _asked() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--park="):
			return int(arg.get_slice("=", 1))
	return 0


func _park(park: int) -> void:
	_game.flow.enter_stage(park, Vector3.ZERO, false)
	for i in 60:
		await physics_frame
	var usual := Engine.physics_ticks_per_second
	var found := []
	for rail in _game.combat.get_node("RivetKit").map_rails():
		if not rail["id"] in RAILS[park]:
			continue
		found.append(rail["id"])
		var from: Vector3 = rail["from"]
		var to: Vector3 = rail["to"]
		var bed := _under((from + to) / 2.0)
		if not _t.check("%s has a bed" % rail["id"], bed != null and String(bed.get_path()).contains(rail["id"]), str(bed.get_path()) if bed != null else ""):
			continue
		for rate: int in RATES:
			Engine.physics_ticks_per_second = rate
			await _cross(rail, bed, rate, park)
		Engine.physics_ticks_per_second = usual
	found.sort()
	_t.eq("park %d has its beds" % park, found, RAILS[park])


func _cross(rail: Dictionary, bed: CollisionObject3D, rate: int, park: int) -> void:
	var kerb := _kerb(rail) if T.plant_active("--plant-kerb") else null
	var over := await _roll(rail, park)
	if kerb != null:
		kerb.free()
	var layer := bed.collision_layer
	bed.collision_layer = 0
	await physics_frame
	var bare := await _roll(rail, park)
	bed.collision_layer = layer
	await physics_frame
	var slow := []
	var counted := 0
	var after := INF
	var on_top := INF
	var up := 0.0
	for i in over.size():
		# Where the floor itself stops the ball there is nothing to compare.
		if bare[i].ticks == 0 or over[i].ticks == 0 or bare[i].slowest < bare[i].speed * 0.5:
			continue
		counted += 1
		var left: float = over[i].last / bare[i].last
		var least: float = over[i].slowest / bare[i].slowest
		after = minf(after, left)
		if over[i].speed <= UP_TO:
			up = maxf(up, over[i].up - bare[i].up)
		on_top = minf(on_top, least)
		if left < KEPT or least < KEPT_ON_TOP or (over[i].speed <= UP_TO and over[i].up - bare[i].up > UP_MOST):
			slow.append("%.0f m/s at %d deg, %+.0f m beside: %.0f%%, on top %.0f%%, up %.1f" % [over[i].speed, over[i].turn, over[i].beside, left * 100.0, least * 100.0, over[i].up])
	_t.check("%s at %d a second: a ball keeps its speed over the bed and stays low" % [rail["id"], rate], counted > over.size() / 2 and slow.is_empty(),
		"%d of %d balls count, the worst has %.1f%% behind it and %.1f%% on top, the highest goes up at %.1f m/s; %s" % [counted, over.size(), after * 100.0, on_top * 100.0, up, slow.slice(0, 8)])


func _kerb(rail: Dictionary) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var holder := CollisionShape3D.new()
	holder.shape = BoxShape3D.new()
	holder.shape.size = KERB
	body.add_child(holder)
	_game.add_child(body)
	body.look_at_from_position((rail["from"] + rail["to"]) / 2.0, rail["to"])
	return body


func _roll(rail: Dictionary, park: int) -> Array:
	var from: Vector3 = rail["from"]
	var to: Vector3 = rail["to"]
	var middle := (from + to) / 2.0
	var along := Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()
	var across := along.cross(Vector3.UP)
	var reach := from.distance_to(to) / 2.0
	var rides := []
	for speed: float in SPEEDS[park]:
		for turn: int in TURNS:
			for beside: float in BESIDE:
				var way := along.rotated(Vector3.UP, deg_to_rad(turn))
				var side := way.cross(Vector3.UP)
				# From off the bed to off the bed, whichever way it goes.
				var half := minf(reach / maxf(absf(way.dot(along)), 0.01), 5.0 / maxf(absf(side.dot(along)), 0.01)) + float(RUN_UP_M[park])
				var at := middle - way * half + side * beside
				var floor_at := _floor(at)
				# Beside the bed there can be no floor. The place in the list stays, so that both rolls compare the same balls.
				if not floor_at.is_finite():
					rides.append({"ticks": 0})
					continue
				var ride := _ball(floor_at + Vector3.UP * 1.02, way * speed)
				ride.merge({"speed": speed, "turn": turn, "beside": beside, "slowest": INF, "last": 0.0, "up": 0.0, "ticks": int(2.0 * half / speed * Engine.physics_ticks_per_second)})
				rides.append(ride)
	var longest: int = rides.map(func(r): return r.ticks).max()
	for tick in longest:
		await physics_frame
		for ride in rides:
			if tick < ride.ticks:
				var off := absf((ride.ball.shown_position() - middle).dot(across))
				if off > LEVEL_M[park]:
					continue
				ride.last = ride.ball.planar_velocity().length()
				ride.slowest = minf(ride.slowest, ride.last)
				if off <= BED_M:
					ride.up = maxf(ride.up, ride.ball.state.velocity.y)
	for ride in rides:
		if ride.has("ball"):
			ride.ball.queue_free()
			ride.events.queue_free()
	await physics_frame
	return rides


func _under(at: Vector3) -> CollisionObject3D:
	var hit := _look(at)
	return hit["collider"] if not hit.is_empty() else null


func _floor(at: Vector3) -> Vector3:
	var hit := _look(at)
	return hit["position"] if not hit.is_empty() else Vector3.INF


func _look(at: Vector3) -> Dictionary:
	return _game.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 6.0, 1))


func _ball(at: Vector3, speed: Vector3) -> Dictionary:
	var events := Events.new()
	_game.add_child(events)
	var ball := Player.new()
	_game.add_child(ball)
	ball.setup(Tuning.new(), events, at)
	ball.source = Intent.Scripted.new()
	ball.drive_basis = Basis(Vector3.UP, PI)
	ball.set_process(false)
	ball.reset_to(at, speed)
	ball.body().collision_layer = 0
	return {"ball": ball, "events": events}

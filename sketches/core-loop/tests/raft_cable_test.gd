# smoke: solo fixed-fps=90 timeout=300s
# PLANT --plant-low -> [the ball has room under the whole cable]
extends SceneTree

# The way back from the Kite Raft in the Crown, in the real game. The cable has room for the ball along its whole
# length, also for one that leans aside. A ball gets on at the raft at a slow, a common and a high pace, is carried to
# the end without losing speed, hangs right under the drawn rope, and rolls on over the Yard. At 60, 90 and 120 Hz.

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")

const CROWN := 6
const CABLE := "raft_line"
const PACES := [15.0, 25.0, 35.0]
const BALL_M := 1.05
# How far under the rope the middle of the ball rides, and how far to the side it may lean.
const HANGS_M := 1.3
const ASIDE_M := 3.5
const SPARE_M := 0.5
const STEP_M := 1.0
# At its lower end the ball gets on from the ground.
const GETS_ON_M := 8.0
# It is hung up where it goes through the hoop, and comes in under the rope on the way.
const BESIDE_M := 2.5
const AFTER_S := 3.0
const ROLLS_ON := 0.6

var _t := T.new("raft_cable_test")
var _c
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_c = Continued.new(self, "raft_cable_test")
	await _c.start(CROWN)
	_game = _c.game
	_game.ctx.calm = true
	_game.run.set_max_hp(1.0e6)
	var spec: Dictionary = _game.ctx.terrain.map().park.contraption_rows.filter(func(row): return row.id == CABLE)[0]
	var from := Vector3(spec.from[0], spec.from[1], spec.from[2])
	var to := Vector3(spec.to[0], spec.to[1], spec.to[2])
	_room(from, to)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for pace: float in PACES:
			await _ride(from, to, pace, "%d m/s, %d Hz" % [pace, hz])
	Engine.physics_ticks_per_second = 90
	_c.close()
	quit(_t.verdict())


func _room(from: Vector3, to: Vector3) -> void:
	var low := 4.0 if T.plant_active("--plant-low") else 0.0
	var probe := SphereShape3D.new()
	probe.radius = BALL_M
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.exclude = [_game.player.body().get_rid()]
	var side := (to - from).cross(Vector3.UP).normalized()
	var tight := []
	var length := from.distance_to(to)
	for i in range(int(GETS_ON_M / STEP_M), int(length / STEP_M) + 1):
		for off: float in [-ASIDE_M, 0.0, ASIDE_M]:
			var at := from.lerp(to, i * STEP_M / length) + side * off + Vector3.DOWN * (HANGS_M + SPARE_M + low)
			query.transform.origin = at
			if not _game.get_viewport().world_3d.direct_space_state.intersect_shape(query, 1).is_empty():
				tight.append("%d m, %.0f aside" % [i * STEP_M, off])
	_t.check("the ball has room under the whole cable", tight.is_empty(), "%d m long, tight at %s" % [length, "; ".join(tight)])


func _ride(from: Vector3, to: Vector3, pace: float, label: String) -> void:
	var way := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
	var at := from - way * 4.0
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, BALL_M), way * pace)
	_game.camera.snap(way)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if _game.world.ride != null:
			break
	var ride = _game.world.ride
	if not _t.check("%s: the ball gets on" % label, ride != null):
		return
	var slowest := INF
	var aside := 0.0
	await physics_frame
	await physics_frame
	while _game.world.ride == ride:
		slowest = minf(slowest, _game.player.body().linear_velocity.length())
		var ball: Vector3 = _game.player.ball_position()
		var rope := from + (to - from) * clampf((ball - from).dot(to - from) / from.distance_squared_to(to), 0.0, 1.0)
		aside = maxf(aside, Vector2(ball.x - rope.x, ball.z - rope.z).length())
		await physics_frame
	var ended: Vector3 = _game.player.ball_position()
	_t.check("%s: it is carried to the end" % label, ride.arrived() and Vector2(ended.x - to.x, ended.z - to.z).length() < 6.0, "to %s of %s" % [ended.round(), to.round()])
	_t.check("%s: at no loss of speed" % label, slowest > maxf(pace, ride.release_speed) * 0.98, "%.1f m/s at the least" % slowest)
	_t.check("%s: under the rope" % label, aside < BESIDE_M, "%.2f m beside it" % aside)
	for i in int(AFTER_S * Engine.physics_ticks_per_second):
		await physics_frame
	var ball: Vector3 = _game.player.ball_position()
	_t.check("%s: and rolls on over the Yard" % label, ball.y > _game.ctx.terrain.height(ball.x, ball.z) - 0.5 and _game.ctx.terrain.height(ball.x, ball.z) > 90.0
		and _game.player.body().linear_velocity.length() > ride.release_speed * ROLLS_ON, "%.0f m/s at %s" % [_game.player.body().linear_velocity.length(), ball.round()])

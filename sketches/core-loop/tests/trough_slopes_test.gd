# smoke: solo (it rolls the real ball at the flume's trough from both sides)
extends SceneTree

# Where the trough's floor lies low over the ground, a ball from the side once rolled under it and wedged. Boarded slopes
# close that space:
# (a) between the ground and the floor there is nowhere a room lower than a ball that a ball can roll into;
# (b) a ball pushed at the trough from both sides is never held: it does not stand for longer than HELD_S.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const HELD_S := 0.5
const SLOW_MPS := 1.5
const AWAY_M := 14.0
const RUN_S := 2.5
# Metres down the trough, which side, degrees off straight at it, and speed. Without the slopes most of these held a ball.
const RUNS := [[152, -1, -25.0, 26.0], [168, -1, 0.0, 26.0], [176, -1, 25.0, 14.0], [184, -1, 0.0, 14.0], [192, -1, -25.0, 26.0],
	[160, 1, 25.0, 14.0], [168, 1, 0.0, 26.0], [168, 1, -25.0, 26.0], [176, 1, 0.0, 26.0], [192, 1, 25.0, 26.0]]

var _game
var _course
var _t := preload("res://tests/support/t.gd").new("trough_slopes_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 4:
		await physics_frame
	_game.run.set_max_hp(99999.0)
	_course = _game.world.activities.site("surge_run").course
	while not _course.ready_to_ride():
		await physics_frame
	_rooms()
	var normal := Engine.physics_ticks_per_second
	for i in RUNS.size():
		Engine.physics_ticks_per_second = RATES[i % RATES.size()]
		await _push(RUNS[i])
	Engine.physics_ticks_per_second = normal
	_game.free()
	await physics_frame
	quit(_t.verdict())


# From just over the ground, level towards the trough: the slope, or the wall behind it, comes before the floor is overhead.
func _rooms() -> void:
	var trough = _course.trough
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var open := []
	for d in range(int(trough.mouth_m) + 6, int(trough.spans[0].x) - 12, 3):
		for way in [-1, 1]:
			var side: Vector3 = trough.line.side(d) * way
			var middle: Vector3 = trough.line.at(d)
			var out: float = trough.half_width(d) + 24.0
			var hit := false
			var last := Vector3.INF
			for step in ceili(out / 0.5):
				var p: Vector3 = middle + side * (out - step * 0.5)
				p.y = _game.ctx.terrain.height(p.x, p.z) + 0.3
				if last.is_finite():
					var ray := PhysicsRayQueryParameters3D.create(last, p)
					ray.hit_back_faces = true
					var found := space.intersect_ray(ray)
					if not found.is_empty() and String(found.collider.name).begins_with("Trough"):
						hit = true
						break
				if absf(middle.distance_to(Vector3(p.x, middle.y, p.z))) < trough.half_width(d) - 1.0:
					break
				last = p
			if not hit:
				open.append("%d m %s" % [d, "right" if way > 0 else "left"])
	_t.check("(a) the low part of the trough is closed on both sides", open.is_empty(), str(open))


func _push(plan: Array) -> void:
	var trough = _course.trough
	var d := float(plan[0])
	var side: Vector3 = trough.line.side(d) * float(plan[1])
	var from: Vector3 = trough.line.at(d) + side * (trough.half_width(d) + AWAY_M)
	from.y = _game.ctx.terrain.height(from.x, from.z) + 1.1
	var go := (-side).rotated(Vector3.UP, deg_to_rad(float(plan[2])))
	_game.player.reset_to(from, go * float(plan[3]))
	_game.camera.snap(go)
	var hz := Engine.physics_ticks_per_second
	var held := 0
	var most := 0
	var where := Vector3.ZERO
	for frame in int(RUN_S * hz):
		_game.camera.yaw = atan2(-go.x, -go.z)
		_game.player.source.hold = {"move": Vector2(0, 1)}
		await physics_frame
		held = held + 1 if _game.player.state.velocity.length() < SLOW_MPS else 0
		if held > most:
			most = held
			where = _game.player.shown_position()
	_t.check("(b) %d m down, side %d, %.0f degrees, %.0f m/s, %d Hz: nothing holds the ball" % (plan + [hz]), float(most) / hz <= HELD_S,
		"stood %.1f s at %s" % [float(most) / hz, where.round()])

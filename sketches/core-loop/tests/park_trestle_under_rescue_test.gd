extends SceneTree

# A ball in the hollow under the Flume's trough is on the floor, not fallen: flow._rescue_if_fallen must leave it there
# while the trough stands over it and while the spans come down round it. A ball dropped well under that floor is still
# rescued. While the ball lies down there its ride goes on: only spans behind it come down, and what lies ahead waits for
# the lift to throw it back up. Once it has left the canyon the flood takes the rest, all but the ones held for the Warden.
# This boots the real flume stage on the park table and lets the real spans fall.

const T := preload("res://tests/support/t.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const SPOT_M := 450.0
const ASIDE_M := 26.0
const RESCUE_DEPTH := 14.0
# The ball goes back once the picture is dark (fall_watch.gd).
const DARK_S := 0.3
# Long enough for the water to run past spans that lie ahead of the ball. The water below carries the ball slowly on.
const FALL_S := 16.0
const DOWN_BEHIND := 2
const PASSED_STANDING := 2
# On the rock this far beside the trough, where a ball has left the canyon.
const AWAY_M := 160.0
const AWAY_S := 12.0

var t := T.new("park_trestle_under_rescue_test")
var game
# How far behind the ball, along the trough, each span ended when it came down.
var _behind := {}
var _ride: TroughRide


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	# Quiet from here on. Set before the stage is entered it would also leave out the ride.
	game.ctx.calm = true
	var course = game.world.activities.site("surge_run").course
	_ride = course.model
	while not course.ready_to_ride():
		await physics_frame
	var line = course.trough.line
	await _rests(line.at(SPOT_M), 2.0, "under the standing trough")
	var site = game.world.activities.site("surge_run")
	for i in int(12.0 * Engine.physics_ticks_per_second):
		game.player.reset_to(line.at(course.trough.mouth_m + 8.0) + Vector3.UP * 1.1, Vector3.ZERO)
		await physics_frame
		if site.surge_live:
			break
	t.check("the ride starts at the mouth", site.surge_live)
	var fallen: PackedByteArray = course.model.fallen
	await _rests(line.at(SPOT_M) + line.side(SPOT_M) * ASIDE_M, FALL_S, "beside the spans as they fall")
	fallen = course.model.fallen
	var spans: Array[Vector2] = course.trough.spans
	t.check("while the ball lies in the hollow its ride goes on", site.surge_live)
	t.eq("the spans behind it are down and none over it or ahead of it", range(fallen.size()).filter(func(i: int) -> bool: return fallen[i] == 1), range(DOWN_BEHIND))
	var _clear := t.check("each of them ended clear behind the ball when it came down", _behind.size() == DOWN_BEHIND and _behind.values().min() >= course.model.SPAN_CLEAR_M, str(_behind))
	var passed := range(DOWN_BEHIND, spans.size()).filter(func(i: int) -> bool: return course.model.trough_front > spans[i].y + course.model.SPAN_LAG_M).size()
	var _ran := t.check("though the water has run past others that stand", passed >= PASSED_STANDING, "%d" % passed)
	var away: Vector3 = line.at(SPOT_M) + line.side(SPOT_M) * AWAY_M
	away.y = game.ctx.terrain.floor_height(away.x, away.z) + Tuning.RADIUS + 0.2
	var beside: float = absf(course.trough.ground_line.locate(away).y)
	t.check("that place lies out of the canyon", beside > course.model.GROUND_OUT_M, "%.0f m" % beside)
	for i in int(AWAY_S * Engine.physics_ticks_per_second):
		game.player.reset_to(away, Vector3.ZERO)
		await physics_frame
	fallen = course.model.fallen
	t.check("the ball left the canyon and its ride is lost, not won", not site.surge_live and course.model.finished() and course.model.progress() < 1.0, "%.2f" % course.model.progress())
	t.check("then the flood took every span but the held ones", course.model.standing() == 0 and course.model.held_standing() == course.trough.held_spans and course.trough.held_spans > 0, str(fallen))
	var spot: Vector3 = line.at(SPOT_M)
	var floor_y: float = game.ctx.terrain.floor_height(spot.x, spot.z)
	# The rescue still catches a real fall: a ball well under the floor is put back on the map.
	var under := Vector3(spot.x, floor_y - RESCUE_DEPTH - 6.0, spot.z)
	game.player.reset_to(under, Vector3.ZERO)
	game.player.body().global_position = under
	for i in int(DARK_S * Engine.physics_ticks_per_second):
		await physics_frame
	var after: Vector3 = game.player.ball_position()
	floor_y = game.ctx.terrain.floor_height(after.x, after.z)
	t.check("a ball under the floor is still rescued", after.y > floor_y, "ball %s, floor there %.1f" % [after, floor_y])
	quit(t.verdict())


func _rests(at: Vector3, seconds: float, where: String) -> void:
	var floor_y: float = game.ctx.terrain.floor_height(at.x, at.z)
	var rest := Vector3(at.x, floor_y + Tuning.RADIUS + 0.2, at.z)
	game.player.reset_to(rest, Vector3.ZERO)
	game.player.body().global_position = rest
	var highest := -INF
	var jump := 0.0
	var prev := rest
	for i in int(seconds * Engine.physics_ticks_per_second):
		await physics_frame
		var b: Vector3 = game.player.ball_position()
		_note_fallen(b)
		highest = maxf(highest, b.y)
		jump = maxf(jump, b.distance_to(prev))
		prev = b
	t.check("a ball %s stays on the floor" % where, highest < floor_y + 4.0, "highest %.1f, floor %.1f" % [highest, floor_y])
	t.check("a ball %s is never teleported" % where, jump < 2.0, "largest one-tick move %.1f m" % jump)


func _note_fallen(ball: Vector3) -> void:
	for i in _ride.fallen.size():
		if _ride.fallen[i] == 1 and not _behind.has(i):
			_behind[i] = snappedf(_ride.trough.line.locate(ball).x - _ride.trough.spans[i].y, 0.1)

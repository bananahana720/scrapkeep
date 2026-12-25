extends RefCounted

# The real ball, steered by the keys a player has: forward, aside, brake and boost. It keeps to a pace by boosting when
# it is slower and braking when it is much faster or has overshot a bend.

const Tuning := preload("res://src/movement/tuning.gd")
const Intent := preload("res://src/movement/intent.gd")

const BRAKE_OVER := 6.0
const REACHED_M := 14.0
# A point counts only for a ball on its own level: above or below it stands on another ledge.
const LEVEL_M := 6.0
const LOOK_S := 0.8
const LOOK_M := 10.0
const STANDS_MPS := 3.0
# In the air the brake is the slam, which ends the ball's pace: it brakes only once it has rolled for so long.
const SETTLED_S := 0.2

var game
# False for a player who only rolls.
var boosts := true
# What the last ride along a road came to.
var seconds := 0.0
var slowest := INF
var slowest_at := Vector3.ZERO
var stood_s := 0.0
var reached := 0
var _boost_in := 0.0
var _rolls := 0.0


func _init(game_ref) -> void:
	game = game_ref
	game.player.source = Intent.Scripted.new()


func at() -> Vector2:
	var ball: Vector3 = game.player.ball_position()
	return Vector2(ball.x, ball.z)


func velocity() -> Vector2:
	var v: Vector3 = game.player.state.velocity
	return Vector2(v.x, v.z)


func place(from: Vector2, toward: Vector2, pace: float) -> void:
	var way := (toward - from).normalized()
	var heading := Vector3(way.x, 0.0, way.y)
	game.player.reset_to(game.ctx.terrain.drop_point(from.x, from.y, Tuning.RADIUS + 0.2), heading * pace)
	game.camera.snap(heading)


func steer(aim: Vector2, pace: float) -> void:
	var player = game.player
	var speed := velocity()
	var way := (aim - at()).normalized()
	var wish := way
	if speed.length() > STANDS_MPS:
		wish = (way - (speed - way * speed.dot(way)) / speed.length() * 1.2).normalized()
	var yaw: float = game.camera.yaw
	var hold := {"move": Vector2(wish.dot(Vector2(cos(yaw), -sin(yaw))), wish.dot(Vector2(-sin(yaw), -cos(yaw))))}
	var along := speed.normalized().dot(way)
	_boost_in -= 1.0 / Engine.physics_ticks_per_second
	if boosts and speed.length() < pace and along > 0.8 and _boost_in <= 0.0 and player.state.grounded:
		player.source.press = {"boost_pressed": true}
		_boost_in = Tuning.BOOST_COOLDOWN + 0.05
	_rolls = _rolls + 1.0 / Engine.physics_ticks_per_second if player.state.grounded else 0.0
	if _rolls > SETTLED_S and (speed.length() > pace + BRAKE_OVER or (speed.length() > 12.0 and along < 0.3)):
		hold["brake_held"] = true
	player.source.hold = hold


# Rides from the first point to the last. True when it reached every one in order.
func ride(road: PackedVector2Array, pace: float, limit_s: float) -> bool:
	var tick := 1.0 / Engine.physics_ticks_per_second
	place(road[0], road[1], pace)
	seconds = 0.0
	slowest = INF
	stood_s = 0.0
	reached = 0
	var stands := 0.0
	while seconds < limit_s:
		var ball := at()
		var next := road[reached + 1]
		if ball.distance_to(next) < REACHED_M and absf(game.player.ball_position().y - game.ctx.terrain.height(next.x, next.y)) < LEVEL_M:
			reached += 1
			if reached == road.size() - 1:
				break
			continue
		var from := road[reached]
		var leg := (next - from).normalized()
		var ahead := clampf((ball - from).dot(leg) + maxf(LOOK_M, velocity().length() * LOOK_S), 0.0, from.distance_to(next))
		steer(from + leg * ahead, pace)
		await game.get_tree().physics_frame
		seconds += tick
		var speed := velocity().length()
		if speed < slowest:
			slowest = speed
			slowest_at = game.player.ball_position()
		stands = stands + tick if speed < STANDS_MPS else 0.0
		stood_s = maxf(stood_s, stands)
	game.player.source.hold = {}
	return reached == road.size() - 1

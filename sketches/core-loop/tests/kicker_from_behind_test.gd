# smoke: fixed-fps=90
extends SceneTree
# A jump ramp in the middle of a road is met from behind too, by whoever drives the road back. The ball then rolls up its
# far side and over, and keeps KEEPS of its speed there: no step throws it up and stops it. From the front it stays a jump.
# Both ways are ridden with the stick held forward, at 60, 90 and 120 Hz.
# Planted by hand: the two kicker_back rows taken out of park_sinkhole.json and the park baked -> [from behind the ball keeps its speed].

const Game := preload("res://src/game.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 4
const RATES := [60, 90, 120]
const SPEEDS := [16.0, 22.0]
const FROM_M := 24.0
const RIDE_M := 48.0
const KEEPS := 0.6
const JUMP_SPEED := 30.0
const JUMP_M := 8.0
const CLEAR_M := 0.3

var t := T.new("kicker_from_behind_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	for i in 30:
		await physics_frame
	var kickers: Array = game.ctx.terrain.map().kickers
	t.check("the park has jump ramps on its roads", kickers.size() >= 2, str(kickers.size()))
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for kicker: Dictionary in kickers:
			var way: Vector2 = kicker["dir"]
			for speed: float in SPEEDS:
				var back := await _ride(kicker["at"], -way, speed, hz)
				t.check("%s at %d Hz, %d m/s: from behind the ball keeps its speed" % [kicker["id"], hz, int(speed)],
					back.slowest >= speed * KEEPS, "%.1f m/s left" % back.slowest)
			var jump := await _ride(kicker["at"], way, JUMP_SPEED, hz)
			t.check("%s at %d Hz: from the front it stays a jump" % [kicker["id"], hz], jump.air >= JUMP_M, "%.0f m in the air" % jump.air)
	game.free()
	quit(t.verdict())


# A ball of its own over the ramp at `at`, along `way`: how slow it gets and how far it flies.
func _ride(at: Vector2, way: Vector2, speed: float, hz: int) -> Dictionary:
	var terrain = game.ctx.terrain
	var events := GameEvents.new()
	var ball := PlayerBall.new()
	game.world.add_child(events)
	game.world.add_child(ball)
	var start := at - way * FROM_M
	var from := Vector3(start.x, terrain.height(start.x, start.y) + Tuning.RADIUS + 0.03, start.y)
	var ahead := Vector3(way.x, 0.0, way.y)
	ball.setup(Tuning.new(), events, from)
	ball.source = Intent.Scripted.new()
	ball.set_process(false)
	ball.reset_to(from, ahead * speed)
	ball.drive_basis = Basis.looking_at(ahead)
	ball.source.hold = {"move": Vector2(0, 1)}
	var out := {"slowest": INF, "air": 0.0}
	for tick in ceili(RIDE_M / speed * hz):
		await physics_frame
		var p := ball.shown_position()
		var v: float = ball.state.velocity.length()
		out.slowest = minf(out.slowest, v)
		if p.y - Tuning.RADIUS - terrain.height(p.x, p.z) > CLEAR_M:
			out.air += v / hz
	ball.queue_free()
	events.queue_free()
	return out

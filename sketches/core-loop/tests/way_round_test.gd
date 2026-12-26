# smoke: solo fixed-fps=90 timeout=600s
extends SceneTree

# A ball that rolls where the goal lamp shows gets out of the pocket east of the Dam's spillway hall, from anywhere in it,
# at 60, 90 and 120 Hz, with the park's rogue about and without it. It is steered as a player steers, and only by the lamp.
# The lamp never points through the hall. Once the ball is out the lamp shows the goal itself, and at the edge of the pocket it does not jump to and fro.
#   --hz=N   one rate only
# PLANT --plant-no-round -> [90 Hz, from (170.0, 500.0): the lamp never leads through the hall]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const WayRound := preload("res://src/core/way_round.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 1
const RATES := [60, 90, 120]
const STARTS := [Vector2(170, 500), Vector2(190, 455), Vector2(152, 530), Vector2(149, 440), Vector2(163, 548)]
# The ball is out when it is past the hall's north end, on the Warden's side.
const HALL := Rect2(100, 420, 40, 134)
const OUT_X := 70.0
const OUT_S := 25.0
const HEALTH := 1.0e6

var _t := T.new("way_round_test")
var _game


func _initialize() -> void:
	Engine.max_physics_steps_per_frame = 4
	_rule()
	_run.call_deferred()


func _rule() -> void:
	var row := {"at": Vector2(5, 30), "from": Rect2(0, 0, 10, 20), "wall": Rect2(-10, 0, 8, 20), "past": Vector2(5, -10)}
	var goal := Vector2(-40, 10)
	var way := WayRound.new([row])
	_t.check("no place is behind a ball that needs no way round", not way.past().is_finite())
	_t.eq("behind the wall the open end is shown", way.step(Vector2(5, 10), goal), row.at)
	_t.eq("and the row says what lies behind the ball there", way.past(), row.past)
	_t.eq("a step over the edge changes nothing", way.step(Vector2(5, 20.0 + WayRound.HOLD_M * 0.5), goal), row.at)
	_t.check("well out of it the goal is shown", not way.step(Vector2(5, 21.0 + WayRound.HOLD_M), goal).is_finite())
	_t.check("and a step back towards the edge changes nothing", not way.step(Vector2(5, 20.5), goal).is_finite())
	_t.check("a goal on the ball's own side needs no way round", not way.step(Vector2(5, 10), Vector2(40, 10)).is_finite())
	_t.check("a park without such places has none", not WayRound.new().step(Vector2(5, 10), goal).is_finite())


func _asked_rates() -> Array:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			return [int(word.get_slice("=", 1))]
	return RATES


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
	while not (_game.ctx.terrain.rows_ready(STAGE) and _game.world.activities.is_built() and _game.flow.in_play()):
		await physics_frame
	ClearScreen.now(_game)
	if T.plant_active("--plant-no-round"):
		_game.flow.round_by([])
	_t.check("(premise) a Warden is the goal", _game.flow.sealed and is_instance_valid(_game.flow.warden))
	var usual := Engine.physics_ticks_per_second
	for hz in _asked_rates():
		Engine.physics_ticks_per_second = hz
		for i in STARTS.size():
			await _roll_out("%d Hz, from %s: " % [hz, STARTS[i]], STARTS[i], i % 2 == 0)
	Engine.physics_ticks_per_second = usual
	_game.queue_free()
	quit(_t.verdict())


func _roll_out(tag: String, from: Vector2, with_rogue: bool) -> void:
	var ball = _game.player
	_game.run.set_max_hp(HEALTH)
	_game.run.hp = HEALTH
	ball.reset_to(_game.ctx.terrain.drop_point(from.x, from.y, Tuning.RADIUS + 0.05))
	if with_rogue:
		_game.world.rogue_plan = {}
		_game.world.rogue = _game.ctx.spawner.spawn_enemy("rogue_skip", _game.ctx.terrain.drop_point(from.x + 12.0, from.y + 12.0, 3.0))
	await physics_frame
	await physics_frame
	var seconds := 0.0
	var no_goal := 0
	var shown := []
	var through := 0
	while seconds < OUT_S and ball.shown_position().x > OUT_X:
		var goals: Array = _game.hud.edge_markers.targets().filter(func(target): return target.kind == "warden_engaged")
		if goals.size() != 1:
			no_goal += 1
		else:
			var at: Vector3 = goals[0].at
			if shown.is_empty() or not shown.back().is_equal_approx(at):
				shown.append(at)
			through += int(_through_hall(ball.shown_position(), at))
			var way: Vector3 = (at - ball.shown_position()).slide(Vector3.UP).normalized()
			_game.camera.snap(way)
			ball.source.hold = {"move": Vector2(0.0, 1.0)}
		await physics_frame
		seconds += 1.0 / Engine.physics_ticks_per_second
	var here: Vector3 = ball.shown_position()
	_t.check(tag + "a ball that follows the lamp comes out", here.x <= OUT_X, "at %s after %.1f s, shown %s" % [here.round(), seconds, shown])
	_t.check(tag + "there is one goal the whole time", no_goal == 0, "%d ticks without" % no_goal)
	_t.check(tag + "the lamp never leads through the hall", through == 0, "%d ticks" % through)
	_t.check(tag + "the lamp goes from place to place once", shown.size() <= 4, str(shown))
	if is_instance_valid(_game.world.rogue):
		_game.world.rogue.queue_free()
	_game.world.rogue = null


func _through_hall(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	return Geometry2D.segment_intersects_segment(a, b, HALL.position, Vector2(HALL.position.x, HALL.end.y)) != null or Geometry2D.segment_intersects_segment(a, b, HALL.end, Vector2(HALL.end.x, HALL.position.y)) != null

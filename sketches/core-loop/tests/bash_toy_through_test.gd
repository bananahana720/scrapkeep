extends SceneTree

# A real ball at every open bash toy. The toy's own tests move it by hand and could not see that the ball stopped dead in
# the doorway. Here the ball rolls: it goes in at the front, comes out at the back and has lost no speed.

const Yard := preload("res://src/dev/yard.gd")
const Intent := preload("res://src/movement/intent.gd")
const BashToyDefs := preload("res://src/boss/bash_toy_defs.gd")
const ThroughLane := preload("res://src/boss/through_lane.gd")
const ToyBase := preload("res://src/boss/bash_toy_base.gd")
const T := preload("res://tests/support/t.gd")

# The flat yard and not a park, so that nothing but the toy meets the ball.
class YardGame:
	extends "res://src/game.gd"
	static func yard_row() -> String:
		return "bash_showcase"


const KEEPS := 0.95
const FAR_Z := 27.0

var _t := T.new("bash_toy_through_test")
var _game
var _yard
var _src := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_rule()
	_game = YardGame.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_yard = Yard.hook(_game, _game.yard_row(), 1)
	for i in ceili(Engine.physics_ticks_per_second * 2.5):
		if is_instance_valid(_yard.bash_toy):
			break
		await physics_frame
	_game.player.source = _src
	for id: String in BashToyDefs.all_ids():
		_yard.arrive_bash_toy(id)
		await physics_frame
		await _pass(id, 36.0, 0.0, 2)
		await _pass(id, 16.0, 0.0, 1)
		await _pass(id, 36.0, 2.4, 1)
		await _pass(id, 30.0, 3.7, 1)
		await _stays(id)
	quit(_t.verdict())


func _test_rule() -> void:
	var core := Vector3(0.0, 5.0, 3.0)
	var at := Vector3(0.0, 4.0, 6.0)
	_t.eq("fast down the middle takes two", ThroughLane.judge(at, Vector3(0, 0, -30), core)["plates"], 2)
	_t.eq("slow takes one", ThroughLane.judge(at, Vector3(0, 0, -20), core)["plates"], 1)
	_t.eq("fast beside the middle takes one", ThroughLane.judge(at + Vector3(2.4, 0, 0), Vector3(0, 0, -30), core)["plates"], 1)
	_t.eq("a push never passes the top", ThroughLane.push_for(Vector3(0, 0, -50)), Vector3.ZERO)
	_t.eq("wind round a toy never bends a rolling ball", ToyBase.hurried(Vector3(0, 0, -20), Vector3.RIGHT), Vector3(0, 0, -1))
	_t.check("a push goes the ball's own way", ThroughLane.push_for(Vector3(0, 0, -30)).is_equal_approx(Vector3(0, 0, -6)))


func _pass(id: String, speed: float, beside: float, plates: int) -> void:
	var toy = _yard.bash_toy
	toy.reset_state()
	toy.force_state("core_exposed")
	var took := [0]
	var note := func(_cycle: int, n: int, _push: Vector3) -> void: took[0] = n
	toy.jackpot_triggered.connect(note)
	for i in ceili(Engine.physics_ticks_per_second * 1.3):
		await physics_frame
	var from: Vector3 = toy.to_global(Vector3(beside, 0.0, FAR_Z))
	from.y = _game.ctx.terrain.drop_point(from.x, from.z, 0.0).y + 1.0
	var way: Vector3 = -toy.global_basis.z
	_game.player.reset_to(from, way)
	_game.player.add_velocity(way * speed)
	_game.camera.yaw = atan2(-way.x, -way.z)
	var at_door := 0.0
	var out := 0.0
	for i in Engine.physics_ticks_per_second * 6:
		_src.hold = {"move": Vector2(0.0, 1.0)}
		await physics_frame
		var here: Vector3 = toy.to_local(_game.player.ball_position())
		var pace: float = _game.player.planar_velocity().length()
		if at_door == 0.0 and here.z < 12.0:
			at_door = pace
		if here.z < -10.5:
			out = pace
			break
	toy.jackpot_triggered.disconnect(note)
	var name := "%s at %.0f m/s, %.1f m beside" % [id, speed, beside]
	_t.eq("%s takes" % name, took[0], plates)
	_t.check("%s comes out as fast as it went in" % name, at_door > 0.0 and out >= at_door * KEEPS, "%.1f in, %.1f out" % [at_door, out])


# A ball that stops inside is never shut in: the toy waits, and the ball can still roll out at the back.
func _stays(id: String) -> void:
	var toy: Node3D = _yard.bash_toy
	toy.reset_state()
	toy.force_state("core_exposed")
	for i in ceili(Engine.physics_ticks_per_second * 1.3):
		await physics_frame
	_src.hold = {}
	var way: Vector3 = -toy.global_basis.z
	for i in Engine.physics_ticks_per_second * 14:
		if toy.to_local(_game.player.ball_position()).z < -7.0 or i == 0:
			_game.player.reset_to(toy.to_global(Vector3(0.0, 4.4, -2.0)), way)
		await physics_frame
	var here: Vector3 = toy.to_local(_game.player.ball_position())
	_t.check("%s holds up the ball that stays inside" % id, here.y > 3.2, str(here))
	_src.hold = {"move": Vector2(0.0, 1.0)}
	for i in Engine.physics_ticks_per_second * 5:
		await physics_frame
	here = toy.to_local(_game.player.ball_position())
	_t.check("%s lets it out at the back" % id, here.z < -11.0, "%s %s" % [here, toy.state_name()])

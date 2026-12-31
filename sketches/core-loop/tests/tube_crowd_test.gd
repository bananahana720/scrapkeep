# smoke: fixed-fps=90
extends SceneTree
# guards: src/world/terrain.gd has_tubes
# guards: src/combat/ground.gd ground_below has_tubes

# A crowd that follows the ball into a closed water tube stays in it. Its middle rank is set on the floor by the
# ground's height, and before this guard that was the rock over the tube: they jumped out through the roof.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 4
const CROWD := 42

const RATES := [60, 90, 120]

var _t := T.new("tube_crowd_test")
var _game
var _ball := Vector3.ZERO
var _way: WaterTube.Course


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		_game.player.reset_to(_ball, Vector3.ZERO)
		await physics_frame


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var row: Dictionary = _game.ctx.terrain.map().park.contraption_rows.filter(
			func(r): return r.kind == WaterTube.KIND and float(r.roof) > 0.0 and not r.has("return_m"))[0]
	_way = WaterTube.Course.new(row)
	_ball = _way.frame(_way.total * 0.75).origin
	await _frames(30)
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _pass("%d Hz: " % hz)
	_game.free()
	quit(_t.verdict())


func _pass(rate: String) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var crew := []
	for i in CROWD:
		var spot: Transform3D = _way.frame(_way.total * lerpf(0.68, 0.2, float(i) / CROWD))
		var unit = _game.combat.spawn_enemy("chaser", spot * Vector3(2.0 * (i % 3 - 1), 0.0, 0.0))
		unit.hp = 1000000.0
		crew.append(unit)
	var middle := 0
	var out := {}
	for tick in 4 * Engine.physics_ticks_per_second:
		await _frames(1)
		for i in CROWD:
			if not is_instance_valid(crew[i]):
				continue
			middle += int(crew[i].lod_tier != 0)
			var at: Vector3 = crew[i].global_position
			if _way.locate(at).x < _way.total and not _way.contains(at, 1.0) and not out.has(i):
				out[i] = [tick, crew[i].lod_tier, at]
	_t.check(rate + "a part of the crowd is in the outer ranks", middle > 0, "%d unit ticks" % middle)
	_t.check(rate + "nobody leaves the tube through its wall", out.is_empty(), "%d of %d: %s" % [out.size(), CROWD, str(out).left(200)])

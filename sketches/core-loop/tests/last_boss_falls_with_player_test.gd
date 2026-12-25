extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const ColossalBoss := preload("res://src/boss/colossal_boss.gd")
const T := preload("res://tests/support/t.gd")

# A blow can end the run and the boss in one tick. Whichever falls first decides: the end of a lost run is the death
# page, and nothing of the boss's own end begins under it. A boss that falls first is beaten, and the ball cannot die.

var _t := T.new("last_boss_falls_with_player_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	for world in [2, 3]:
		await _both_fall(world, true)
		await _both_fall(world, false)
	quit(_t.verdict())


func _both_fall(world: int, player_first: bool) -> void:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.victory_lap = false
	Harness.boot(game)
	Harness.enter_world(game, world)
	var mod = Harness.module(game, world)
	for i in 30:
		await physics_frame
	var label := "world %d, %s first" % [world, "the player" if player_first else "the boss"]
	if not (mod is ColossalBoss) or not is_instance_valid(mod.warden):
		_t.check("%s: the fight stands" % label, false, str(mod))
		game.free()
		return
	var seen := Harness.counter(game)
	var boss = mod.warden
	var at: Vector3 = boss.global_position
	if player_first:
		game.events.player_died.emit()
		boss.died.emit(at, 0)
	else:
		boss.died.emit(at, 0)
		game.events.player_died.emit()
	var rests: bool = "rest" in mod and mod.rest.on()
	for i in 10:
		await physics_frame
	if player_first:
		_t.eq("%s: the run ends on the death page" % label, game.flow.state_name(), "dead")
		_t.eq("%s: the boss is not beaten" % label, seen.defeated, 0)
		_t.check("%s: its end does not begin" % label, not rests and not mod.active() and mod.state != mod.DEFEATED)
	else:
		_t.eq("%s: the win stands" % label, game.flow.state_name(), "victory")
		_t.eq("%s: the boss is beaten once" % label, seen.defeated, 1)
	game.free()
	await process_frame

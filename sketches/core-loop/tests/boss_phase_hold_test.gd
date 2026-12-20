extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("boss_phase_hold_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	var previous := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for world in [2, 3]:
			await _burst(world, hz)
	Engine.physics_ticks_per_second = previous
	quit(_t.verdict())


func _burst(world: int, hz: int) -> void:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, world)
	var boss = Harness.module(game, world)
	var phases := [1]
	var staggered := false
	for tick in hz * 5:
		if not Harness._alive(Harness.target(boss)):
			break
		Harness.hit(boss)
		await physics_frame
		if not boss.active():
			break
		staggered = staggered or boss.warden._posture_signature()[1]
		if phases.back() != boss.phase:
			phases.append(boss.phase)
		_t.check("phase follows the broken chunks", boss.phase == 5 - boss.warden.chunks_left()
				and not boss.music_state()["held"], str(phases))
	_t.check("world %d at %d Hz allows a burst through all four phases" % [world, hz],
			phases == [1, 2, 3, 4] and staggered and boss.routed() and boss.clock < 5.0, str(phases))
	game.free()
	await physics_frame

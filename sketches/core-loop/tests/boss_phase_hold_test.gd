extends SceneTree
# smoke: timeout=300s fixed-fps=120
# PLANT --plant-shut-floor -> [world 2 at 60 Hz the floors take no longer than their blows need]
# PLANT --plant-deaf-guard -> [world 3 at 60 Hz the Mind takes one blow at every opening of a burst]

# Nothing holds a phase shut against damage. The Waking falls floor by floor, and every
# floor breaks as soon as its open spots are hit. The Mind is
# a clock: a piece of it takes three blows, one to an opening, so a burst cannot skip a turn. What it must never do is
# open and swallow the blow. A ball heavy enough to be a monster build counts double and needs fewer openings.
#
# This test once asked for a stagger and a win within five seconds. Both were given up on purpose, together with the
# posture bar of these two bosses: 397fb4be1 made the Waking's floors take the blows, and e6ffea74c made the Mind open
# on the music's beat.
#
# Evidence limit: hits are TARGET calls, not ball contacts.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const T := preload("res://tests/support/t.gd")
const FIGHT_SECONDS := 150
# The Waking falls to a ball that never misses in about 23 seconds. A floor that turns its blows away for a while
# still falls in the end, so the whole burst has a limit too.
const FLOORS_SECONDS := 30.0

var _t := T.new("boss_phase_hold_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	var previous := Engine.physics_ticks_per_second
	var game = Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	game.flow.victory_lap = false
	var base_max_hp: float = game.run.max_hp
	var first_w2 := true
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _burst(game, 2, hz, base_max_hp, first_w2)
		first_w2 = false
	var first_w3 := true
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var light: int = await _clockwork(game, hz, false, base_max_hp, first_w3)
		first_w3 = false
		if hz == 90:
			var heavy: int = await _clockwork(game, hz, true, base_max_hp, false)
			_t.check("world 3 a monster build needs fewer openings", heavy < light, "%d openings, %d for a light ball" % [heavy, light])
	Engine.physics_ticks_per_second = previous
	game.free()
	await physics_frame
	quit(_t.verdict())


func _reset_between(game, base_max_hp: float) -> void:
	game.flow.victory_lap = false
	game.run.set_max_hp(base_max_hp)
	game.run.hp = game.run.max_hp
	game.ctx.deep_beat.drop()
	if game.ctx.spawner != null and "fleet" in game.ctx.spawner and game.ctx.spawner.fleet != null:
		game.ctx.spawner.fleet.habits.counts.clear()
	var sound = game.audio()
	if sound != null and sound.engine != null:
		sound.engine.cancel_track_changes()
		sound.engine.track = "level"
		sound.engine.section = ""
		sound.engine.mode = sound.engine.PLAY
		sound.engine.step_len = sound.engine.Harmony.STEP


func _burst(game, world: int, hz: int, base_max_hp: float, enter_stage: bool) -> void:
	_reset_between(game, base_max_hp)
	if enter_stage:
		Harness.enter_world(game, world)
	else:
		game.flow.enter_boss(Vector3.ZERO)
	var boss = Harness.module(game, world)
	var phases := [1]
	var late := []
	var shut := T.plant_active("--plant-shut-floor")
	var second_at := -1.0
	for tick in hz * FIGHT_SECONDS:
		if not Harness._alive(Harness.target(boss)):
			break
		if boss.phase == 2 and second_at < 0.0:
			second_at = boss.clock
		if not (shut and boss.phase == 2 and boss.clock - second_at < 15.0):
			Harness.blow(boss)
		await physics_frame
		if not boss.active():
			break
		if phases.back() != boss.phase:
			phases.append(boss.phase)
		# With the last chunk gone the fight is over: no phase follows, only its end.
		var due: int = mini(5 - boss.warden.chunks_left(), 4)
		if boss.phase != due or boss.music_state()["held"]:
			late.append([tick, boss.phase, boss.warden.chunks_left(), boss.music_state()["held"]])
	_t.check("world %d at %d Hz the phase follows the broken chunks" % [world, hz], late.is_empty(),
			"%d ticks behind, first %s" % [late.size(), late.slice(0, 3)])
	_t.check("world %d at %d Hz allows a burst through all four phases" % [world, hz],
			phases == [1, 2, 3, 4] and boss.routed(), "%s in %.1f s" % [phases, boss.clock])
	_t.check("world %d at %d Hz the floors take no longer than their blows need" % [world, hz], boss.clock <= FLOORS_SECONDS,
			"%.1f s of at most %.0f" % [boss.clock, FLOORS_SECONDS])
	boss.exit_arena()
	_reset_between(game, base_max_hp)
	await physics_frame


# Strikes the Mind on every tick by the way its gloves leave clear. Returns how often its guard opened.
func _clockwork(game, hz: int, monster: bool, base_max_hp: float, enter_stage: bool) -> int:
	_reset_between(game, base_max_hp)
	if enter_stage:
		Harness.enter_world(game, 3)
	else:
		game.flow.enter_boss(Vector3.ZERO)
	game.run.set_max_hp(100000.0)
	game.run.hp = game.run.max_hp
	var boss = Harness.module(game, 3)
	boss.warden.spec["monster_heft"] = -1.0 if monster else INF
	var struck := [0]
	var on_fact := func(id: String, _at): struck[0] += 1 if id == "mind_struck" else 0
	game.ctx.events.world_fact.connect(on_fact)
	var deaf := T.plant_active("--plant-deaf-guard")
	var openings := 0
	var was_open := false
	var phases := [1]
	var held := false
	for tick in hz * FIGHT_SECONDS:
		var open: bool = boss.guard_open()
		if open and not was_open:
			openings += 1
			if deaf and openings == 2:
				boss.guard.cover = "sides"
				Harness.target(boss).close_guard()
				open = false
		Harness.hit(boss)
		was_open = open and boss.guard_open()
		await physics_frame
		if not boss.active():
			break
		held = held or boss.music_state()["held"]
		if phases.back() != boss.phase:
			phases.append(boss.phase)
	var who := "a monster build" if monster else "a light ball"
	_t.check("world 3 at %d Hz a burst takes %s through all four phases" % [hz, who],
			phases == [1, 2, 3, 4] and boss.routed() and not held, "%s in %.1f s" % [phases, boss.clock])
	_t.check("world 3 at %d Hz the Mind takes one blow at every opening of a burst%s" % [hz, " by a monster build" if monster else ""],
			struck[0] == openings and openings > 0, "%d blows, %d openings" % [struck[0], openings])
	game.ctx.events.world_fact.disconnect(on_fact)
	boss.exit_arena()
	_reset_between(game, base_max_hp)
	await physics_frame
	return openings

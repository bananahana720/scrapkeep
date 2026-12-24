# smoke: solo timeout=120s fixed-fps=90
extends SceneTree

# A crane's load that the player lets go of flies into the furnace. The trick "brindle_crane_drop" is found when it
# arrives there, not while it is still in the air.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const CodexEntries := preload("res://src/boss/codex_entries.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_drop_trick_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _found() -> bool:
	return CodexEntries.CRANE_DROP in _game.ctx.codex.discovered_this_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.spawner = _game.combat
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	await physics_frame
	var boss = _game.boss
	var hz := Engine.physics_ticks_per_second
	boss.jump_to_phase(1)
	var cargo: Node3D = boss.works.loads[0]
	cargo.lift(boss.arena.point_at(boss.arena.angle_of(boss.ship.global_position), 30.0, 2.0), 20)
	for i in hz:
		boss.advance(1.0 / hz)
	_t.check("a hanging load finds nothing", not _found())
	_game.events.line_state_changed.emit("let_go", cargo, Vector3.ZERO, "")
	var hits: int = boss.works.hits
	var early := false
	for i in 4 * hz:
		boss.advance(1.0 / hz)
		if boss.works.hits > hits:
			break
		early = early or _found()
	_t.check("(premise) the load reaches the furnace", boss.works.hits > hits)
	_t.check("a load in the air finds nothing", not early)
	_t.check("a load in the furnace finds the trick", _found())
	_game.free()
	quit(_t.verdict())

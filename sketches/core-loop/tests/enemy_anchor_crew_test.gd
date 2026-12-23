extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const MAX_FRAMES := 600

var game
var t := T.new("enemy_anchor_crew_test")
var ball := Vector3.ZERO
var facts: Array = []
var started := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(3)
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	ball = game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05)
	game.player.reset_to(ball)
	game.events.hold_started.connect(func(_kind: String, _at: Vector3): started += 1)


func _spawn():
	var at := Vector3(ball.x + 9.0, 0.0, ball.z + 3.0)
	at.y = game.ctx.terrain.height(at.x, at.z) + 0.1
	var unit = game.combat.spawn_enemy("anchor_crew", at)
	unit._rest = 0.1
	unit.hp = 100000.0
	unit.attack_phase.connect(func(fact: Dictionary): facts.append(fact))
	return unit


func _run() -> void:
	await _boot()
	var unit = _spawn()
	t.check("ANCHOR-0 spawns by script", unit != null and unit.kind == "anchor_crew" and unit.row["mechanic"] == "deck_winch",
		"kind %s, mechanic %s" % [unit.kind, unit.row.get("mechanic")])

	# Warning: a lane toward the ball, no hold until it has run.
	var held_in_warn := false
	var warn_frames := 0
	for frame in MAX_FRAMES:
		game.player.reset_to(ball)
		game.player.set_velocity_now(Vector3.ZERO)
		await physics_frame
		if unit.phase == unit.Phase.WARN:
			warn_frames += 1
			held_in_warn = held_in_warn or unit.holds.held(unit)
		if unit.phase == unit.Phase.LIVE:
			break
	var first: Dictionary = facts[0] if not facts.is_empty() else {}
	var tele = unit.telegraph()
	t.check("ANCHOR-1 E23 windup lane", first.get("row") == "E23" and first.get("phase") == "windup" and first.get("committed") == true
		and tele != null and tele.shape == tele.Shape.LANE, "first fact %s/%s, lane %s" % [first.get("row"), first.get("phase"), tele != null])
	t.check("ANCHOR-2 no hold during warning", warn_frames > 0 and not held_in_warn, "%d warn frames, held in warn %s" % [warn_frames, held_in_warn])

	for frame in Engine.physics_ticks_per_second:
		if unit.jerked > 0:
			break
		await physics_frame
	var strike := false
	for fact in facts:
		strike = strike or fact["phase"] == "strike"
	t.check("ANCHOR-3 the strike jerks the standing ball and holds nothing", strike and unit.jerked == 1 and unit.towed == 0 and started == 0,
		"strike fact %s, jerked %d, towed %d, hold_started %d" % [strike, unit.jerked, unit.towed, started])
	game.free()
	quit(t.verdict())

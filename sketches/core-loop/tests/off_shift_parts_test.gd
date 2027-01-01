extends SceneTree
# guards: src/combat/off_shift.gd _measure_slack
# guards: src/combat/off_shift.gd _swing_slack
# A beaten heavy machine can lose a part while it is still falling. Its wreck lies down without it and raises no error.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_cast", "return_value_discarded")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")

var game: Game
var ball: Vector3
var t := T.new("off_shift_parts_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	# Headless seats no moving rig by itself.
	EnemyClips.headless = true
	EnemyMotion.headless_idle = true
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 23
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _frames(0.1)
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	await _frames(1.0)
	ball = game.player.shown_position()
	await _loses_a_part_as_it_falls()
	quit(t.verdict())


# What hung from it is taken away before it lies. It lies down all the same, and an error here would come every step.
func _loses_a_part_as_it_falls() -> void:
	var before := OffShift.standing(self)
	var enemy: Node3D = game.combat.spawn_enemy("prop_crew", game.ctx.terrain.drop_point(ball.x + 14.0, ball.z, 1.5))
	await _frames(0.3)
	enemy.take_damage(99999.0)
	var bodies: Array[Node] = []
	for i in 90:
		await physics_frame
		bodies.assign(OffShift.standing(self).filter(func(node: Node) -> bool: return not before.has(node)))
		if not bodies.is_empty():
			break
	t.eq("one lies down that will lose a part", bodies.size(), 1)
	if bodies.is_empty():
		return
	var parts := bodies[0].find_children("*", "MeshInstance3D", true, false)
	t.check("it has parts to lose", parts.size() > 1, "%d" % parts.size())
	(parts.front() as Node).free()
	await _frames(1.0)
	t.check("without the part it still lies there", is_instance_valid(bodies[0]))
	bodies[0].queue_free()

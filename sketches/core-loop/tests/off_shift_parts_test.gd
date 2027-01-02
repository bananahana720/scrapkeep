extends SceneTree
# guards: src/combat/off_shift.gd _measure_slack
# guards: src/combat/off_shift.gd _swing_slack
# guards: src/combat/off_shift.gd _find_rest _forget_what_came_off _measure_blot
# A beaten heavy machine can lose a part while it is still falling. Its wreck lies down without it and raises no error.
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "unsafe_cast", "return_value_discarded")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")

const HIGH_M := 8.0
const FLAT := 1.3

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
	await _loses_a_part_in_the_air()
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


# One that falls flat does so only where it lands. Long after the blow and without one of its parts it still lies flat, and
# what hangs from it and the ground under it are measured as it lies.
func _loses_a_part_in_the_air() -> void:
	OffShift.clear(self)
	await _frames(0.05)
	var enemy: Node3D = game.combat.spawn_enemy("anchor_crew", game.ctx.terrain.drop_point(ball.x + 14.0, ball.z, 1.5))
	await _frames(0.3)
	var rig := enemy.find_children("*", "Skeleton3D", true, false)
	var skin := rig[0].get_node_or_null("Machine") as MeshInstance3D if not rig.is_empty() else null
	t.check("one is here that will lose a part", skin != null)
	if skin == null:
		return
	# Drawn or not, the model is one skin. What it wears on top of that can go.
	var plate := MeshInstance3D.new()
	plate.mesh = BoxMesh.new()
	skin.get_parent().add_child(plate)
	enemy.global_position.y += HIGH_M
	enemy.take_damage(99999.0)
	for i in 90:
		await physics_frame
		if not OffShift.standing(self).is_empty():
			break
	var bodies := OffShift.standing(self)
	t.check("it is beaten up there and still wears it", bodies.size() == 1 and is_instance_valid(plate) and bodies[0].is_ancestor_of(plate))
	if bodies.is_empty():
		return
	var body: Node3D = bodies[0]
	await _frames(0.1)
	plate.free()
	await _frames(0.3)
	t.check("it is in the air for longer than a blow takes", body.rests_at() == 0.0)
	await _frames(3.0)
	t.check("it lies flat where it lands", body.rests_at() > FLAT, "%.0f degrees" % rad_to_deg(body.rests_at()))
	var wide := AABB()
	for view: MeshInstance3D in body.get_node("Tilt").find_children("Machine", "MeshInstance3D", true, false):
		for at in view.global_transform * OffShift.bent_points(view):
			wide = AABB(at, Vector3.ZERO) if wide == AABB() else wide.expand(at)
	var shade := body.get_node("GroundBlot") as Node3D
	# Its head swings out beyond that.
	var dark := shade.global_basis.x.length() / 1.12 / wide.size.x
	t.check("and darkens the ground as far as it reaches", dark > 0.75 and dark < 1.05, "%.2f of %.2f m" % [dark, wide.size.x])
	body.queue_free()

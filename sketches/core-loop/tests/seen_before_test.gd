# smoke: solo timeout=120s fixed-fps=360
extends SceneTree

# Nobody strikes before the player has had it in view for a moment. Each of a pack counts for itself: one that stands
# behind a wall stays quiet, and the one beside the wall does not wait for it.
# PLANT --plant-both-hidden -> [the one in the open may strike]
# PLANT --plant-no-wall -> [the one behind the wall stays quiet]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardMap := preload("res://src/dev/yard_map.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const AHEAD_M := 34.0
const APART_M := 14.0
const WALL := Vector3(12.0, 8.0, 1.5)
const LOOK_S := 1.2

var _t := T.new("seen_before_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = Game.YARD_TABLE
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_chaser")
	game.player.source = Intent.Scripted.new()
	while yard.pack.is_empty():
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var ground = game.ctx.terrain
	game.player.reset_to(ground.drop_point(YardMap.MIDDLE.x, YardMap.MIDDLE.y - 30.0, 1.0))
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	var ball: Vector3 = game.player.ball_position()
	var view := root.get_viewport().get_camera_3d()
	var ahead := -view.global_basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var aside := ahead.cross(Vector3.UP)
	if not T.plant_active("--plant-no-wall"):
		var at := ball + ahead * (AHEAD_M - 8.0)
		YardMap.box(game, WALL, Vector3(at.x, ground.drop_point(at.x, at.z, 0.0).y + WALL.y * 0.5, at.z), null, atan2(ahead.x, ahead.z))
		await physics_frame
	# In the calm of the yard everybody may strike at once.
	game.ctx.calm = false
	# The hidden one comes first, so it also looks first.
	var hidden := _put(game, ball + ahead * AHEAD_M)
	var open := _put(game, ball + ahead * AHEAD_M + aside * (3.0 if T.plant_active("--plant-both-hidden") else APART_M))
	for i in roundi(LOOK_S * Engine.physics_ticks_per_second):
		await physics_frame
	_t.check("the one in the open may strike", not AttackBudget.clocked_out(open), str(open.get_meta("arrival_state")))
	_t.check("the one behind the wall stays quiet", AttackBudget.clocked_out(hidden), str(hidden.get_meta("arrival_state")))
	quit(_t.verdict())


func _put(game, at: Vector3) -> Node3D:
	var enemy: Node3D = game.combat.spawn_enemy("chaser", game.ctx.terrain.drop_point(at.x, at.z, 1.8))
	enemy.set_meta(AttackBudget.PACK_META, 7)
	return enemy

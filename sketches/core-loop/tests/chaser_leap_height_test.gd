extends SceneTree
# guards: src/combat/chaser.gd _begin_vault

# A chaser's leap always takes the same time, so its speed grows with the way it has to go. At a ball in the air it
# leaps. At one far up a cliff it does not, for it would meet the ball faster than any solid may (SolidWatch.LIMIT_MPS).
# At 60, 90 and 120 Hz in the first park.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const T := preload("res://tests/support/t.gd")

# From the start of the first park: open, level ground, and the edge of a cliff with its foot to the south.
const OPEN := Vector3(60.0, 0.0, 40.0)
const CLIFF := Vector3(-20.0, 0.0, -40.0)
const AWAY := 15.0
const SECONDS := 4.0

var t := T.new("chaser_leap_height_test")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	var home: Vector3 = game.ctx.terrain.spawn_point(1)
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await physics_frame
		var open := home + OPEN
		var air := await _leap(game.ctx.terrain.drop_point(open.x, open.z, 14.0), game.ctx.terrain.drop_point(open.x + AWAY, open.z, 1.6))
		t.check("%d Hz it leaps at a ball in the air" % hz, air["leaps"] > 0 and air["fastest"] < SolidWatch.LIMIT_MPS,
			"%d leaps, at most %.0f m/s" % [air["leaps"], air["fastest"]])
		var top := home + CLIFF
		var cliff := await _leap(game.ctx.terrain.drop_point(top.x, top.z, 1.0), game.ctx.terrain.drop_point(top.x, top.z + AWAY, 1.6))
		t.check("%d Hz the ball lies far up the cliff" % hz, cliff["rise"] > 30.0, "%.0f m" % cliff["rise"])
		t.check("%d Hz the chaser below does not fly up to it" % hz, cliff["fastest"] < SolidWatch.LIMIT_MPS,
			"%d leaps, at most %.0f m/s" % [cliff["leaps"], cliff["fastest"]])
	Engine.physics_ticks_per_second = original
	game.free()
	quit(t.verdict())


# Puts the ball at `ball` and a chaser 15 m from it, and watches the chaser.
func _leap(ball: Vector3, chaser_at: Vector3) -> Dictionary:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	game.player.reset_to(ball)
	var chaser: Node3D = game.combat.spawn_enemy("chaser", chaser_at)
	chaser.hp = 1.0e7
	var out := {"leaps": 0, "fastest": 0.0, "rise": 0.0}
	var before := chaser.global_position
	var was := false
	for i in roundi(SECONDS * Engine.physics_ticks_per_second):
		await physics_frame
		# A ball that lands on it can end it.
		if not is_instance_valid(chaser) or chaser.is_dead():
			break
		out["fastest"] = maxf(out["fastest"], chaser.global_position.distance_to(before) * Engine.physics_ticks_per_second)
		out["rise"] = maxf(out["rise"], game.player.ball_position().y - chaser.global_position.y)
		before = chaser.global_position
		var leaping: bool = chaser.is_vaulting()
		out["leaps"] += int(leaping and not was)
		was = leaping
		# Far enough up to be judged, before it can touch the ball and end the run.
		if out["fastest"] > SolidWatch.LIMIT_MPS:
			break
	if is_instance_valid(chaser):
		chaser.free()
	return out

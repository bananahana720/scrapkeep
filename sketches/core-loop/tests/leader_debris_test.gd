extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Muster := preload("res://src/combat/pack_muster.gd")
const Leaving := preload("res://src/world/death_leavings.gd")
const WarningGap := preload("res://src/world/events/warning_gap.gd")

var game
var t := T.new("leader_debris_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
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
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	await _frames(0.1)
	var spawn: Vector3 = game.ctx.terrain.spawn_point(1)
	game.player.reset_to(game.ctx.terrain.drop_point(spawn.x, spawn.z, 1.05))
	await _frames(1.0)
	var ball: Vector3 = game.player.shown_position()
	var pos: Vector3 = game.ctx.terrain.drop_point(ball.x + 8.0, ball.z, 1.5)
	var crew = game.combat.muster(Muster.ranks(["prop_crew", "burrower", "lamp_swarm"])[0], pos)
	await _frames(0.025)
	crew.set_physics_process(false)
	ball = game.player.shown_position()
	crew.global_position += Vector3(ball.x, 0.0, ball.z) - Vector3(crew.roof_centre().x, 0.0, crew.roof_centre().z)
	t.check("the ball is grounded", game.player.state.grounded)
	var hp: float = game.run.hp
	var hit := []
	crew.take_damage(99999.0)
	var roof = crew.last_fall
	t.check("the leader releases its own roof", is_instance_valid(roof))
	if is_instance_valid(roof):
		t.check("the fallen roof has no player damage callback", not roof.on_ball.is_valid())
		roof.landed.connect(func(_crushed: Array, under: bool): hit.append(under))
		await _frames(0.1)
		t.check("the ball sees no hostile warning from the wreck", roof.committed() and not roof.hazard.is_hostile())
	await _frames(1.45)
	t.check("the ball can roll under a dead leader's roof unharmed", hit == [true] and game.run.hp == hp, "%s hp %s to %s" % [hit, hp, game.run.hp])
	crew = game.combat.muster(Muster.ranks(["prop_crew", "burrower"])[0], pos)
	var knocked = crew.knock_prop()
	crew.take_damage(99999.0)
	t.check("a lethal ram disarms the same roof", is_instance_valid(knocked) and knocked == crew.last_fall and not knocked.on_ball.is_valid())
	var leader := Node3D.new()
	game.add_child(leader)
	leader.global_position = pos
	var drops := []
	for kind in ["chaser", "lamp_swarm", "kite_drone"]:
		var drop := Leaving.leave(leader, kind, Vector3.RIGHT, 1.0, game.combat, game.ctx.terrain)
		drops.append(drop)
		t.check("%s has no solid road block" % kind, drop != null and not drop is CollisionObject3D and drop.find_children("*", "CollisionObject3D", true, false).is_empty())
	await _frames(3.3)
	t.check("the tank, roof and sky wreck expire", drops.all(func(d): return not is_instance_valid(d)))
	drops.clear()
	for i in 24:
		drops.append(Leaving.leave(leader, "kite_drone", Vector3.RIGHT, 1.0, game.combat, game.ctx.terrain))
	for i in 3 * Engine.physics_ticks_per_second:
		WarningGap.stamp(self, leader)
		await physics_frame
	var left := drops.filter(func(d): return is_instance_valid(d)).size()
	t.check("a busy warning channel cannot hold debris forever", left == 0, "%d waiting after 3 s" % left)
	drops.clear()
	for kind in ["chaser", "lamp_swarm", "kite_drone"]:
		drops.append(Leaving.leave(leader, kind, Vector3.RIGHT, 1.0, game.combat, game.ctx.terrain))
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(0.08)
	t.check("nothing follows the player to the next park", drops.all(func(d): return not is_instance_valid(d)), str(drops))
	game.free()
	await process_frame
	quit(t.verdict())

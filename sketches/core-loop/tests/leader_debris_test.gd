extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const Muster := preload("res://src/combat/pack_muster.gd")
const Leaving := preload("res://src/world/death_leavings.gd")
const WarningGap := preload("res://src/world/events/warning_gap.gd")
const Augments := preload("res://src/movement/augments.gd")
const ROLL_SPEED := 14.0
const ROLL_CLEAR_M := 17
const ROLL_LEVEL_M := 2.5

var game
var hits := []
var armed := false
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
	armed = game.run.has_method("big_hit")
	game.events.player_hit.connect(func(_amount, source):
		if str(source).begins_with("leader_"):
			hits.append(source))
	var hp: float = game.run.hp
	var hit := []
	crew.take_damage(99999.0)
	var roof = crew.last_fall
	t.check("the leader releases its own roof", is_instance_valid(roof))
	if is_instance_valid(roof):
		t.check("the fallen roof uses the marked hit", _marked(roof))
		roof.landed.connect(func(_crushed: Array, under: bool): hit.append(under))
		await _frames(0.1)
		t.check("the roof warns for a full second", roof.committed() and roof.hazard.is_hostile() == armed and roof.hazard.warn_seconds >= 1.0)
	await _frames(1.45)
	t.check("the fallen roof only hits through the shared rule", hit == [true] and _hit_once("roof", hp), "%s hp %s to %s" % [hit, hp, game.run.hp])
	for kind in ["lamp_swarm", "kite_drone", "chaser"]:
		await _check_roll(kind, ball)
	crew = game.combat.muster(Muster.ranks(["prop_crew", "burrower"])[0], pos)
	var knocked = crew.knock_prop()
	crew.take_damage(99999.0)
	t.check("a lethal ram marks the same roof once", is_instance_valid(knocked) and knocked == crew.last_fall and _marked(knocked))
	var leader := Node3D.new()
	game.add_child(leader)
	leader.global_position = pos
	var drops := []
	for kind in ["chaser", "lamp_swarm", "kite_drone"]:
		var drop := Leaving.leave(leader, kind, Vector3.RIGHT, 1.0, game.combat, game.ctx.terrain)
		drops.append(drop)
		t.check("%s has no solid road block" % kind, drop != null and not drop is CollisionObject3D and drop.find_children("*", "CollisionObject3D", true, false).is_empty())
	await _frames(4.4)
	t.check("the tank, roof and sky wreck expire", drops.all(func(d): return not is_instance_valid(d)))
	drops.clear()
	hits.clear()
	leader.global_position = ball - Vector3.RIGHT * Leaving.MISS_M
	game.player.reset_to(ball)
	for i in 24:
		drops.append(Leaving.leave(leader, "kite_drone", Vector3.RIGHT, 1.0, game.combat, game.ctx.terrain))
	for i in 3 * Engine.physics_ticks_per_second:
		WarningGap.stamp(self, leader)
		await physics_frame
	t.check("overlapping debris cannot hit without warning", hits.is_empty())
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


func _marked(fall) -> bool:
	return fall.on_ball.get_method() == &"big_hit" if armed else not fall.on_ball.is_valid()


func _hit_once(what: String, before: float) -> bool:
	return hits == ["leader_" + what] and game.run.hp < before if armed else hits.is_empty() and game.run.hp >= before


# The first of four ways with level ground and no wall for as long as the mark takes.
func _open_way(at: Vector3) -> Vector3:
	var space: PhysicsDirectSpaceState3D = game.get_world_3d().direct_space_state
	for way: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD, Vector3.LEFT]:
		var level := true
		for step in range(1, ROLL_CLEAR_M + 1):
			level = level and absf(game.ctx.terrain.drop_point(at.x + way.x * step, at.z + way.z * step, 1.0).y - at.y) < ROLL_LEVEL_M
		if level and space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + way * ROLL_CLEAR_M, Augments.WORLD_MASK)).is_empty():
			return way
	return Vector3.ZERO


func _check_roll(kind: String, ball: Vector3) -> void:
	var rig := Node3D.new()
	game.add_child(rig)
	for roll in [false, true]:
		game.player.reset_to(ball, Vector3.ZERO)
		hits.clear()
		await _frames(0.25)
		rig.global_position = ball - Vector3.RIGHT * Leaving.MISS_M
		var drop = Leaving.leave(rig, kind, Vector3.RIGHT, 1.0, game.combat, game.ctx.terrain)
		var mark = drop
		if kind == "chaser":
			for tick in 4 * Engine.physics_ticks_per_second:
				if drop.get_child_count() > 1:
					break
				await physics_frame
			mark = drop.get_child(-1)
		if not is_instance_valid(mark) or not mark.has_method("committed"):
			t.check("%s leaves a floor mark" % kind, false)
			continue
		var centre: Vector3 = mark.centre
		var at: Vector3 = game.ctx.terrain.drop_point(centre.x, centre.z, 1.0)
		# The tank bursts where a wall stopped it, so straight on is not always a way out.
		var way := _open_way(at) if roll else Vector3.ZERO
		if roll:
			t.check("%s leaves a way out" % kind, way != Vector3.ZERO)
		game.player.reset_to(at, way * ROLL_SPEED)
		var before: float = game.run.hp
		await _frames(0.1)
		t.check("%s marks the landing" % kind, mark.committed() and mark.hazard.is_hostile() == armed and mark.hazard.warn_seconds >= 1.0 and mark.global_position.is_zero_approx())
		await _frames(1.02)
		var travelled: float = at.distance_to(game.player.shown_position())
		var safe: bool = travelled > 10.0 and hits.is_empty() and game.run.hp >= before
		t.check("%s %s" % [kind, "roll" if roll else "stay"], safe if roll else _hit_once(Leaving.of(kind), before),
			"%s m hp %s to %s %s" % [travelled, before, game.run.hp, hits])
		await _frames(1.0)
	rig.queue_free()

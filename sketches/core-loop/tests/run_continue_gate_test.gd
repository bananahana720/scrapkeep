extends SceneTree

# smoke: fixed-fps=60 timeout=900s

const Continued := preload("res://tests/support/continued_run.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const T := preload("res://tests/support/t.gd")

# A run that is left in a Warden's fight comes back before that Warden's ground, in every park: at rest, facing it, in peace,
# with a clear way in. The Warden is whole and sleeps until the ball goes in.

const PEACE_S := 5.0
const WAY_IN_S := 25.0
const ROOM_M := 8.0

var _t := T.new("run_continue_gate_test")
var _c


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_gate_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	await _old_save()
	await _later()
	for stage in range(1, ParkDefs.PARKS.size() + 1):
		await _park(stage)
	_c.close()
	quit(_t.verdict())


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _at_gate() -> bool:
	var gate: Vector2 = _c.game.ctx.terrain.map().before_warden()
	var ball: Vector3 = _c.game.player.ball_position()
	return gate.is_finite() and gate.distance_to(Vector2(ball.x, ball.z)) < 3.0


func _enter(stage: int) -> void:
	_c.game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	await _c.built()


# The first blow starts the fight. Nothing asks for the file here: the fight does that itself.
func _begin_fight() -> void:
	var game = _c.game
	game.events.enemy_struck.emit(game.flow.warden, "ram", 10.0)
	game.flow.warden.hp *= 0.5
	for i in 2000:
		if not game.flow.keeping():
			break
		await process_frame


func _park(stage: int) -> void:
	await _enter(stage)
	var game = _c.game
	if not _t.check("%d: the park has a place before its Warden" % stage, game.ctx.terrain.map().before_warden().is_finite()):
		return
	game.run.add_cogs(100 + stage)
	game.run.add_scrap(7, Vector3.ZERO)
	await _begin_fight()
	_t.check("%d: the fight has begun" % stage, game.flow.engaged() and game.flow.warden_integrity() < 0.999)
	var before: Dictionary = _c.held()
	_t.check("%d: Continue after a hard close in the fight" % stage, await _c.again())
	game = _c.game
	_t.eq("%d: everything held is as it was" % stage, _c.difference(before, _c.held()), "")
	await _peace(stage)
	await _way_in(stage)


func _peace(stage: int) -> void:
	var game = _c.game
	var flow = game.flow
	var ball: Vector3 = game.player.ball_position()
	_t.check("%d: the ball is before the Warden's ground" % stage, _at_gate(), str(ball))
	var goal: Vector3 = flow.warden.global_position
	var look: Vector3 = -root.get_viewport().get_camera_3d().global_basis.z
	var off := rad_to_deg(Vector2(look.x, look.z).angle_to(Vector2(goal.x - ball.x, goal.z - ball.z)))
	_t.check("%d: and faces it" % stage, absf(off) < 12.0, "%.0f degrees off" % off)
	var hp: float = game.run.hp
	var nearest := INF
	var who := ""
	var woke := false
	for i in int(PEACE_S * Engine.physics_ticks_per_second):
		await physics_frame
		woke = woke or flow.engaged()
		for enemy: Node3D in get_nodes_in_group("enemy"):
			if enemy != flow.warden and enemy.is_visible_in_tree():
				var d := _flat(enemy.global_position, game.player.ball_position())
				if d < nearest:
					nearest = d
					who = "%s at %.1f s" % [enemy.name, float(i) / Engine.physics_ticks_per_second]
	_t.check("%d: the Warden is whole and asleep" % stage, not woke and flow.sealed and is_equal_approx(flow.warden_integrity(), 1.0))
	_t.check("%d: no machine comes near" % stage, nearest > 45.0, "%s, %.0f m" % [who, nearest])
	_t.check("%d: nothing hurts the ball" % stage, game.run.hp >= hp, "%s after %s" % [game.run.hp, hp])
	_t.check("%d: the ball lies still" % stage, _flat(game.player.ball_position(), ball) < ROOM_M, "%.1f m on" % _flat(game.player.ball_position(), ball))


# Straight on, as the picture shows it, leads into the fight.
func _way_in(stage: int) -> void:
	var game = _c.game
	var from: Vector3 = game.player.ball_position()
	game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	var ticks := int(WAY_IN_S * Engine.physics_ticks_per_second)
	var used := 0
	while used < ticks and not game.flow.engaged():
		await physics_frame
		used += 1
	game.player.source.hold = {}
	_t.check("%d: straight on the fight begins" % stage, game.flow.engaged(), "%.1f s, %s from %s" % [float(used) / Engine.physics_ticks_per_second, game.player.ball_position(), from])


# A file of an older game says nothing of a fight: the entrance, as ever.
func _old_save() -> void:
	await _enter(1)
	var entrance: Vector3 = _c.game.run.snapshot_value("entry_position")
	await _begin_fight()
	_c.change_progress(func(doc): doc.given.taken.erase("warden_met"))
	_t.check("Continue with a file that says nothing of the fight", await _c.again())
	_t.check("the ball is at the entrance", _flat(_c.game.player.ball_position(), entrance) < 3.0, str(_c.game.player.ball_position()))


func _later() -> void:
	await _enter(1)
	var game = _c.game
	var entrance: Vector3 = game.run.snapshot_value("entry_position")
	await _begin_fight()
	var forge: Vector3 = game.ctx.terrain.drop_point(entrance.x, entrance.z - 25.0)
	game.player.reset_to(forge)
	game.events.world_fact.emit("forge_sold", forge)
	game.flow.keep_now()
	_t.check("Continue after a forge that sold later", await _c.again_at_once())
	_t.check("the place is still before the Warden", _at_gate(), str(_c.game.player.ball_position()))
	game = _c.game
	game.flow.unseal()
	await _c.ticks(4)
	game.flow.keep_now()
	_t.check("Continue after the Warden", await _c.again())
	game = _c.game
	_t.check("the place is still there and the Warden is not", _at_gate() and not is_instance_valid(game.flow.warden), str(game.player.ball_position()))
	game.flow.retry_stage()
	await _c.ticks(2)
	_t.check("a new try starts at the entrance", _flat(game.player.ball_position(), entrance) < 6.0, str(game.player.ball_position()))
	game.flow.keep_now()
	_t.check("Continue after a new try", await _c.again())
	_t.check("starts there as well", _flat(_c.game.player.ball_position(), entrance) < 3.0, str(_c.game.player.ball_position()))

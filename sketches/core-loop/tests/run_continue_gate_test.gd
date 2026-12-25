extends SceneTree

# smoke: fixed-fps=60 timeout=900s

const Continued := preload("res://tests/support/continued_run.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const T := preload("res://tests/support/t.gd")

# A run that is left in a Warden's fight comes back before that Warden's ground, in every park: at rest, facing it, in peace,
# with a clear way in. The Warden is whole and sleeps until the ball goes in.

const PEACE_S := 5.0
const WAY_IN_S := 6.0
const ROOM_M := 1.0

var _t := T.new("run_continue_gate_test")
var _c
var _within_overtime := []
var _asked := 0


func _initialize() -> void:
	_c = Continued.new(self, "run_continue_gate_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(1)
	await _old_save()
	await _later()
	for stage in range(1, ParkDefs.PARKS.size() + 1):
		await _park(stage)
	_t.check("a park entered for the first time still names its job on the sign", _asked > 0, "%d parks" % _asked)
	# In overtime a Warden wakes at twice the distance. That is for the first meeting only, where the place lies within it.
	_t.check("the longer reach of overtime covers some of the places", not _within_overtime.is_empty())
	# A run only goes forward: a file of an earlier park that already holds a later one's draws is refused. So a new run.
	await _c.anew()
	ShiftVariants.force([ShiftVariants.OVERTIME])
	for stage in _within_overtime:
		await _park(stage, "%d in overtime" % stage)
	ShiftVariants.clear_force()
	_c.close()
	quit(_t.verdict())


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _at_gate() -> bool:
	var gate: Vector2 = LockRows.before_warden(_c.game.ctx.terrain.map().title)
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


func _park(stage: int, called := str(stage)) -> void:
	await _enter(stage)
	var game = _c.game
	if _sign_asks():
		_asked += 1
	if not _t.check("%s: the park has a place before its Warden" % called, LockRows.before_warden(game.ctx.terrain.map().title).is_finite()):
		return
	var from_warden: float = LockRows.before_warden(game.ctx.terrain.map().title).distance_to(Vector2(game.flow.warden.global_position.x, game.flow.warden.global_position.z))
	if from_warden <= game.flow.beacon.radius * ShiftVariants.OVERTIME_WAKE_SCALE and not stage in _within_overtime:
		_within_overtime.append(stage)
	game.run.add_cogs(100 + stage)
	game.run.add_scrap(7, Vector3.ZERO)
	await _begin_fight()
	_t.check("%s: the fight has begun" % called, game.flow.engaged() and game.flow.warden_integrity() < 0.999)
	var before: Dictionary = _c.held()
	_t.check("%s: Continue after a hard close in the fight" % called, await _c.again())
	game = _c.game
	_t.eq("%s: everything held is as it was" % called, _c.difference(before, _c.held()), "")
	await _peace(called)
	await _way_in(called)
	await _bought_after_the_win(called)


# A relic hangs beside the way out. Who bought it does not roll the whole way there again.
func _bought_after_the_win(called: String) -> void:
	var game = _c.game
	game.flow.unseal()
	await _c.ticks(4)
	var before := LockRows.before_warden(game.ctx.terrain.map().title)
	var card: Vector3 = game.build.gates.offers[0]["at"]
	await _c.roll_to(game.ctx.terrain.drop_point(card.x, card.z))
	var here: Vector3 = game.player.ball_position()
	_t.check("%s: the way out is far from the place before the Warden" % called, _flat(here, Vector3(before.x, 0.0, before.y)) > 50.0, "%.0f m" % _flat(here, Vector3(before.x, 0.0, before.y)))
	game.events.world_fact.emit("forge_sold", here)
	game.flow.keep_now()
	_t.check("%s: Continue after a purchase at the way out" % called, await _c.again_at_once())
	game = _c.game
	_t.check("%s: the ball is where it bought" % called, _flat(game.player.ball_position(), here) < 3.0, "%s, bought at %s" % [game.player.ball_position(), here])
	_t.check("%s: the win stands and the way out is open" % called, game.flow.state_name() == "gates" and not game.flow.sealed and not is_instance_valid(game.flow.warden), game.flow.state_name())


# A park says the job in a note of its own, some time after its name (first_words.gd). Here the note is asked for at once.
func _sign_asks() -> bool:
	var game = _c.game
	var memo := String(LockRows.job(game.ctx.terrain.map().title, ParkDefs.rotation_seed(game.run)).get("memo", ""))
	var sign = game.hud.launch_card
	var asks: bool = sign.line.contains(memo)
	game.hud.show_stage_note(game.run.stage)
	asks = asks or sign.line.contains(memo)
	sign.hide()
	return memo != "" and asks


func _peace(called: String) -> void:
	var game = _c.game
	var flow = game.flow
	var ball: Vector3 = game.player.ball_position()
	_t.check("%s: the ball is before the Warden's ground" % called, _at_gate(), str(ball))
	var goal: Vector3 = flow.warden.global_position
	var look: Vector3 = -root.get_viewport().get_camera_3d().global_basis.z
	var off := rad_to_deg(Vector2(look.x, look.z).angle_to(Vector2(goal.x - ball.x, goal.z - ball.z)))
	_t.check("%s: and faces it" % called, absf(off) < 12.0, "%.0f degrees off" % off)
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
	_t.eq("%s: the park's card promises no job that the fight ended" % called, flow.gate.job_words(), "")
	_t.check("%s: nor does the sign of arrival" % called, not _sign_asks(), game.hud.launch_card.line)
	_t.check("%s: the Warden is whole and asleep" % called, not woke and flow.sealed and is_equal_approx(flow.warden_integrity(), 1.0))
	_t.check("%s: no machine comes near" % called, nearest > 45.0, "%s, %.0f m" % [who, nearest])
	_t.check("%s: nothing hurts the ball" % called, game.run.hp >= hp, "%s after %s" % [game.run.hp, hp])
	_t.check("%s: the ball lies still" % called, _flat(game.player.ball_position(), ball) < ROOM_M, "%.1f m on" % _flat(game.player.ball_position(), ball))


# Straight on, as the picture shows it, leads into the fight.
func _way_in(called: String) -> void:
	var game = _c.game
	var from: Vector3 = game.player.ball_position()
	game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	var ticks := int(WAY_IN_S * Engine.physics_ticks_per_second)
	var used := 0
	while used < ticks and not game.flow.engaged():
		await physics_frame
		used += 1
	game.player.source.hold = {}
	_t.check("%s: straight on the fight begins" % called, game.flow.engaged(), "%.1f s, %s from %s" % [float(used) / Engine.physics_ticks_per_second, game.player.ball_position(), from])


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

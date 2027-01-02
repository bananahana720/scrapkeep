extends SceneTree
# guards: src/combat/enemy.gd _arrival_visible lod_slot_id _init_arrival_gate
# smoke: fixed-fps=60 timeout=600s

# A machine may strike only once the player has had it in view for a moment itself (combat/enemy.gd, "arrival_state").
#   alone   of a pack of two, one before the camera and one behind it, the first is let in and the second is not;
#           Nor may it strike in the step after a while without one: a chaser did, 4 m from the ball.
#   turned  the second is let in once it stands before the camera too.
#   heard   one that stays unseen near the ball calls out from its side after CALL_AFTER_S, with a wedge beside the ball on that
#           side, and is let in CALL_LEAD_S later, not before. Its mate beside it comes on the same call. One far off is silent.
#           The same for one far down the list of a crowd, which the game steps with less care.
#   beside  the same for one close beside the ball, just outside the picture. The camera's sight line is wider there.
#   drones  a rack of swarm drones marks and dives only once its lead was let in, seen or heard, and then it does.
#           With a lead that is never let in another drone asks for the pack.
# PLANT --plant-wide -> [90 Hz, beside: one unseen beside the ball calls out]: the picture is not asked
# PLANT --plant-drones -> [90 Hz: drones behind wait until they are let in]: the swarm's own way in does not ask
# PLANT --plant-first -> [90 Hz: drones with an unmet lead do attack then]: only the first drone is ever asked
# PLANT --plant-silent -> [90 Hz: one unseen beside the ball calls out], [90 Hz: its mate comes on the same call]: it waits unseen for ever, as before
# With the sight asked once for a whole pack, as it was, [the one behind is not let in by its mate] is red.

const Game := preload("res://src/game.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const PACK := 7
const AWAY_M := 30.0
const RATES := [60, 90, 120]
const NEAR_M := 20.0
const FAR_M := 60.0
const CALL := "machine_calls"
# As long as a machine far off can go without a step.
const RESTS := 30
const OPENING_S := 10
const CROWD_RANK := 20
const OTHERS := 10
const OTHERS_APART_M := 4.0
# The longest step the game takes with one of a crowd (_step_scheduled in enemy.gd).
const CROWD_STEP_S := 0.3
const PLANTS := {
	"--plant-silent": ["res://src/combat/enemy.gd", " or _heard(dt)", ""],
	"--plant-wide": ["res://src/combat/enemy.gd", " and picture.is_position_in_frustum(point)", ""],
	"--plant-first": ["res://src/combat/swarm.gd", "				_hand_over()\n", ""],
	"--plant-drones": ["res://src/combat/attack_budget.gd", "(clocked_out(unit) or _held(unit)) and not", "_held(unit) and not"],
}
# Beside the ball, a little behind it: inside the sight line's view, outside the picture's.
const BESIDE := deg_to_rad(105.0)
const BESIDE_M := 12.0
const RACK_M := 18.0
const RACK_S := 12.0
const WAIT_S := 2.0 * Enemy.ARRIVAL_LEAD_S

var t := T.new("arrival_seen_test")
var game


func _initialize() -> void:
	for plant: String in PLANTS:
		if T.plant_active(plant):
			var script: GDScript = load(PLANTS[plant][0])
			assert(script.source_code.contains(PLANTS[plant][1]), "the planted line is gone")
			script.source_code = script.source_code.replace(PLANTS[plant][1], PLANTS[plant][2])
			script.reload()
	_run.call_deferred()


func _run() -> void:
	await _start()
	var front := _machine(1.0)
	var behind := _machine(-1.0)
	await _wait()
	t.eq("the one in view is let in", front.get_meta("arrival_state"), "live")
	t.eq("the one behind is not let in by its mate", behind.get_meta("arrival_state"), "entering")
	behind.process_mode = Node.PROCESS_MODE_DISABLED
	for i in RESTS:
		await physics_frame
	t.check("nor may it strike when the game has not stepped it for a while", AttackBudget.clocked_out(behind))
	behind.process_mode = Node.PROCESS_MODE_INHERIT
	behind.global_position = _spot(1.0) + Vector3.UP
	# Asked as soon as it is let in. It drives at the ball, and from the step it touches it on it may not strike for a
	# second: the player has it in hand then (src/combat/machine_throw.gd).
	for i in ceili(WAIT_S * Engine.physics_ticks_per_second):
		await physics_frame
		if behind.get_meta("arrival_state") == "live":
			break
	t.eq("it is once it has been in view itself", behind.get_meta("arrival_state"), "live")
	t.check("and may strike then", not AttackBudget.clocked_out(behind))
	front.queue_free()
	behind.queue_free()
	var usual := Engine.physics_ticks_per_second
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _unseen(hz, "%d Hz" % hz, false)
	Engine.physics_ticks_per_second = usual
	game.free()
	# A new game: this one would go on to its next wave and clear the ground.
	await _start()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _unseen(hz, "%d Hz, in a crowd" % hz, true)
	for hz: int in RATES:
		@warning_ignore("unsafe_method_access")
		game.free()
		await _start()
		Engine.physics_ticks_per_second = hz
		await _beside(hz)
	@warning_ignore("unsafe_method_access")
	game.free()
	await _start()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _rack("%d Hz: drones behind" % hz, hz, -1.0)
		await _rack("%d Hz: drones ahead" % hz, hz, 1.0)
		await _rack("%d Hz: drones with an unmet lead" % hz, hz, 1.0, true)
	Engine.physics_ticks_per_second = usual
	game.free()
	quit(t.verdict())


func _start() -> void:
	seed(1)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 30:
		await physics_frame
	# The park sends nobody of its own, neither by its clock nor as a horde.
	game.world.director.paused = true


# The cases are about one machine's own warning. Crews of the park's jobs are about as well, and one that calls or marks
# the ring would be taken for it, so they do not step and never come to a call. They may still be moved from outside.
# Sent away, they would count as beaten and end the stage.
func _alone(own: Array) -> void:
	for enemy: CollisionObject3D in get_nodes_in_group("enemy"):
		if not enemy in own:
			# Its body stays in the world: a crowd is stepped by the game and may still ask the space about it.
			enemy.disable_mode = CollisionObject3D.DISABLE_MODE_KEEP_ACTIVE
			enemy.process_mode = Node.PROCESS_MODE_DISABLED


func _unseen(hz: int, label: String, crowd: bool) -> void:
	Enemy.reset_for_tests()
	var calls: Array[Vector3] = []
	var hear := func(kind: String, at: Vector3):
		if kind == CALL:
			calls.append(at)
	game.events.world_fact.connect(hear)
	var one := _machine(-1.0)
	var mate := _machine(-1.0)
	var far := _machine(-1.0)
	# Only with more than eight about does the game step them as a crowd.
	var others: Array = range(OTHERS if crowd else 0).map(func(_i): return _machine(-FAR_M / AWAY_M))
	var called_s := INF
	var let_in_s := INF
	var off_m := INF
	var side := Vector2.ZERO
	var clock := 0.0
	for i in OPENING_S * hz:
		if one.in_play():
			break
		_alone([one, mate, far] + others)
		await physics_frame
	while clock < Enemy.CALL_AFTER_S + Enemy.CALL_LEAD_S + 1.0:
		one.global_position = _spot(-NEAR_M / AWAY_M)
		mate.global_position = one.global_position + Vector3.RIGHT * 3.0
		far.global_position = _spot(-FAR_M / AWAY_M)
		if crowd:
			for i in others.size():
				others[i].global_position = far.global_position + Vector3.RIGHT * OTHERS_APART_M * (i + 1)
			for machine in [one, mate]:
				machine.set_lod_horde_context(CROWD_RANK, true)
				machine.set_lod_tier(Enemy.LodTier.MID)
		_alone([one, mate, far] + others)
		await physics_frame
		clock += 1.0 / hz
		if called_s == INF and not calls.is_empty():
			called_s = clock
			off_m = calls[0].distance_to(one.global_position)
			await process_frame
			await process_frame
			var wedges: Array = game.hud.stop_ring.wedges
			side = wedges[0]["dir"] if wedges.size() == 1 else Vector2.ZERO
		if let_in_s == INF and one.get_meta("arrival_state") == "live":
			let_in_s = clock
	t.near("%s: one unseen beside the ball calls out" % label, called_s, Enemy.CALL_AFTER_S, CROWD_STEP_S if crowd else 0.1)
	t.check("%s: from where it stands" % label, off_m < 5.0, "%.1f m off" % off_m)
	t.eq("%s: its mate comes on the same call" % label, [calls.size(), mate.get_meta("arrival_state")], [1, "live"])
	t.check("%s: a wedge shows its side, behind" % label, side.y > 0.7, str(side))
	t.near("%s: it may strike only after the call" % label, let_in_s - called_s, Enemy.CALL_LEAD_S, 0.15)
	t.eq("%s: one far off is neither heard nor let in" % label, far.get_meta("arrival_state"), "entering")
	game.events.world_fact.disconnect(hear)
	for machine in [one, mate, far] + others:
		machine.free()


func _beside(hz: int) -> void:
	Enemy.reset_for_tests()
	var calls: Array[Vector3] = []
	var hear := func(kind: String, at: Vector3) -> void:
		if kind == CALL:
			calls.append(at)
	@warning_ignore("unsafe_method_access")
	game.events.world_fact.connect(hear)
	var one := _machine(-1.0)
	var called_s := INF
	for i in ceili((Enemy.CALL_AFTER_S + 0.5) * hz):
		var ahead := (_spot(1.0) - _spot(0.0)).normalized()
		one.global_position = _spot(0.0) + ahead.rotated(Vector3.UP, BESIDE) * BESIDE_M
		_alone([one])
		await physics_frame
		if called_s == INF and not calls.is_empty():
			called_s = float(i + 1) / hz
	@warning_ignore("return_value_discarded")
	t.near("%d Hz, beside: one unseen beside the ball calls out" % hz, called_s, Enemy.CALL_AFTER_S, 0.1)
	@warning_ignore("unsafe_method_access")
	game.events.world_fact.disconnect(hear)
	one.free()


# The ball stands, so nothing scatters the rack.
func _rack(label: String, hz: int, side: float, unmet := false) -> void:
	Enemy.reset_for_tests()
	@warning_ignore("unsafe_method_access")
	var stand: Vector3 = game.player.shown_position()
	@warning_ignore("unsafe_method_access")
	var rack: Variant = game.combat.spawn_enemy("swarm_remnant", _spot(side * RACK_M / AWAY_M)).swarm
	@warning_ignore("unsafe_method_access")
	var first: Variant = rack.lead()
	var let_in_s := INF
	var marked_s := INF
	var clock := 0.0
	while clock < RACK_S and rack.dives == 0:
		await physics_frame
		@warning_ignore("unsafe_method_access")
		game.player.reset_to(stand)
		clock += 1.0 / hz
		if unmet:
			@warning_ignore("unsafe_method_access")
			first.set_meta("arrival_state", "entering")
		@warning_ignore("unsafe_method_access")
		if let_in_s == INF and rack.lead().get_meta("arrival_state") == "live":
			let_in_s = clock
		if marked_s == INF and rack.locks > 0:
			marked_s = clock
	@warning_ignore("return_value_discarded")
	t.check("%s wait until they are let in" % label, marked_s >= let_in_s, "marked at %.1f s, let in at %.1f s" % [marked_s, let_in_s])
	@warning_ignore("return_value_discarded")
	t.check("%s do attack then" % label, rack.dives > 0, "%d marks, %d dives in %.1f s" % [rack.locks, rack.dives, clock])
	@warning_ignore("unsafe_method_access")
	for drone: Variant in rack.alive():
		@warning_ignore("unsafe_method_access")
		drone.free()


func _spot(side: float) -> Vector3:
	var cam: Camera3D = game.camera.cam
	var ahead := Vector3(-cam.global_basis.z.x, 0.0, -cam.global_basis.z.z).normalized()
	return game.player.shown_position() + ahead * AWAY_M * side + Vector3.UP * 2.0


func _machine(side: float) -> Node3D:
	var enemy: Node3D = game.combat.spawn_enemy("chaser", _spot(side))
	enemy.set_meta("pack_seq", PACK)
	return enemy


func _wait() -> void:
	for i in ceili(WAIT_S * Engine.physics_ticks_per_second):
		await physics_frame

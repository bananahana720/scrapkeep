extends SceneTree
# smoke: fixed-fps=60

# A machine may strike only once the player has had it in view for a moment itself (combat/enemy.gd, "arrival_state").
#   alone   of a pack of two, one before the camera and one behind it, the first is let in and the second is not;
#           Nor may it strike in the step after a while without one: a chaser did, 4 m from the ball.
#   turned  the second is let in once it stands before the camera too.
#   heard   one that stays unseen near the ball calls out from its side after CALL_AFTER_S, with a wedge beside the ball on that
#           side, and is let in CALL_LEAD_S later, not before. Its mate beside it comes on the same call. One far off is silent.
#           The same for one far down the list of a crowd, which the game steps with less care.
#   around  of eight that stand unseen around the ball's back, each is let in on a call from its own side. There are few calls,
#           far enough apart to be heard one by one, and nobody waits much longer for it.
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
const AROUND := 8
const AROUND_DEG := [100.0, 260.0]
# Calls closer together were heard as one long sound.
const CALLS_APART_S := 1.2
const CALLS_MOST := 3
const LAST_LATER_S := 2.6
const WAIT_S := 2.0 * Enemy.ARRIVAL_LEAD_S

var t := T.new("arrival_seen_test")
var game


func _initialize() -> void:
	if T.plant_active("--plant-silent"):
		var enemy: GDScript = load("res://src/combat/enemy.gd")
		const HEARD := " or _heard(dt)"
		assert(enemy.source_code.contains(HEARD), "the planted line is gone from enemy.gd")
		enemy.source_code = enemy.source_code.replace(HEARD, "")
		enemy.reload()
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
	await _wait()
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
	game.free()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = usual
		await _start()
		Engine.physics_ticks_per_second = hz
		await _around(hz)
		game.free()
	Engine.physics_ticks_per_second = usual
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


func _around(hz: int) -> void:
	Enemy.reset_for_tests()
	var clock := [0.0]
	var calls := []
	var hear := func(kind: String, at: Vector3):
		if kind == CALL:
			var ball: Vector3 = game.player.shown_position()
			var ahead := _spot(1.0) - ball
			var from := at - ball
			calls.append([clock[0], rad_to_deg(Vector2(from.x, from.z).angle_to(Vector2(ahead.x, ahead.z)))])
	game.events.world_fact.connect(hear)
	var machines := range(AROUND).map(func(_i): return _machine(-1.0))
	var turns := range(AROUND).map(func(i): return lerpf(AROUND_DEG[0], AROUND_DEG[1], i / (AROUND - 1.0)))
	# The ball rolls on, and they stay around it, through the opening too.
	var place := func():
		var ball: Vector3 = game.player.shown_position()
		var ahead := _spot(NEAR_M / AWAY_M) - ball
		for i in AROUND:
			machines[i].global_position = ball + ahead.rotated(Vector3.UP, deg_to_rad(turns[i]))
	for i in OPENING_S * hz:
		place.call()
		if machines.all(func(machine): return machine.in_play()):
			break
		await physics_frame
	var let_in := {}
	while clock[0] < Enemy.CALL_AFTER_S + Enemy.CALL_LEAD_S + LAST_LATER_S + 1.0:
		place.call()
		await physics_frame
		clock[0] += 1.0 / hz
		for i in AROUND:
			if not let_in.has(i) and machines[i].get_meta("arrival_state") == "live":
				let_in[i] = clock[0]
	var label := "%d Hz, eight around the ball's back" % hz
	print("%s: calls %s, let in %s" % [label, calls, let_in])
	var gaps := range(1, calls.size()).map(func(i): return calls[i][0] - calls[i - 1][0])
	t.check("%s: few calls speak for all" % label, calls.size() >= 2 and calls.size() <= CALLS_MOST, "%d calls" % calls.size())
	t.check("%s: each is heard for itself" % label, gaps.all(func(gap): return gap >= CALLS_APART_S - 0.05), str(gaps))
	t.eq("%s: all are let in" % label, let_in.size(), AROUND)
	if let_in.size() == AROUND and not calls.is_empty():
		var unheard := []
		for i in AROUND:
			var spoke := calls.filter(func(one): return let_in[i] - one[0] >= Enemy.CALL_LEAD_S - 0.05 and absf(wrapf(turns[i] - one[1], -180.0, 180.0)) <= 60.0)
			if spoke.is_empty():
				unheard.append(i)
		t.eq("%s: each a second after a call from its side" % label, unheard, [])
		t.check("%s: the last soon after the first" % label, let_in.values().max() - let_in.values().min() <= LAST_LATER_S, "%.2f s" % (let_in.values().max() - let_in.values().min()))
	game.events.world_fact.disconnect(hear)
	for machine in machines:
		machine.free()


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

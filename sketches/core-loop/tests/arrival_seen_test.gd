extends SceneTree
# smoke: fixed-fps=60

# A machine may strike only once the player has had it in view for a moment itself (combat/enemy.gd, "arrival_state").
#   alone   of a pack of two, one before the camera and one behind it, the first is let in and the second is not;
#   turned  the second is let in once it stands before the camera too.
#   walled  one that only the sight line of the aim sees, past a wall that hides it in the picture, is not let in until the
#           wall is gone.
#   heard   one that stays unseen near the ball calls out from its side after CALL_AFTER_S, with a wedge beside the ball on that
#           side, and is let in CALL_LEAD_S later, not before. Its mate beside it comes on the same call. One far off is silent.
#           The same for one behind a crowd, which the game steps only every few ticks. Not between two steps either may it
#           strike before it is let in.
# PLANT --plant-silent -> [90 Hz: one unseen beside the ball calls out], [90 Hz: its mate comes on the same call]: it waits unseen for ever, as before
# PLANT --plant-aim -> [one behind a wall in the picture is not let in]: the sight line of the aim decides, as before
# PLANT --plant-lapse -> [90 Hz, in a crowd: it is barred until it is let in]: nothing bars it while it waits, as between two steps before
# With the sight asked once for a whole pack, as it was, [the one behind is not let in by its mate] is red.

const Game := preload("res://src/game.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const PACK := 7
const AWAY_M := 30.0
const RATES := [60, 90, 120]
const NEAR_M := 20.0
const FAR_M := 60.0
const CALL := "machine_calls"
const OPENING_S := 10
# More than the game steps on every tick, all of them nearer to the ball than the one that is measured.
const CROWD := 28
const CROWD_NEAR_M := 14.0
const CROWD_BEHIND_M := 30.0
# The longest step the game takes with one of a crowd (_step_scheduled in enemy.gd).
const CROWD_STEP_S := 0.3
# One of a crowd takes its place in the ranks first and is then stepped every few ticks: it calls later than one alone, from
# where its last step was, and its mate may call for itself.
const CROWD_LATE_S := 1.5
const CROWD_OFF_M := 10.0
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
	if T.plant_active("--plant-aim"):
		var enemy: GDScript = load("res://src/combat/enemy.gd")
		const EYE := "_arrival_visible(cam)\n"
		assert(enemy.source_code.contains(EYE), "the planted line is gone from enemy.gd")
		enemy.source_code = enemy.source_code.replace(EYE, "_arrival_visible(cam.sight if \"sight\" in cam else cam)\n")
		enemy.reload()
	if T.plant_active("--plant-lapse"):
		var budget: GDScript = load("res://src/combat/attack_budget.gd")
		const BAR := "return waits_unseen(unit) or clocked_out(unit)"
		assert(budget.source_code.contains(BAR), "the planted line is gone from attack_budget.gd")
		budget.source_code = budget.source_code.replace(BAR, "return clocked_out(unit)")
		budget.reload()
	_run.call_deferred()


func _run() -> void:
	await _start()
	var front := _machine(1.0)
	var behind := _machine(-1.0)
	await _wait()
	t.eq("the one in view is let in", front.get_meta("arrival_state"), "live")
	t.eq("the one behind is not let in by its mate", behind.get_meta("arrival_state"), "entering")
	behind.global_position = _spot(1.0) + Vector3.UP
	await _wait()
	t.eq("it is once it has been in view itself", behind.get_meta("arrival_state"), "live")
	front.queue_free()
	behind.queue_free()
	await _walled()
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


# The sight line of the aim stands beside the eye of the picture and looks past a wall right in front of that eye.
func _walled() -> void:
	var usual: Camera3D = game.camera.cam
	var eye := ChaseCamera.ChaseView.new()
	eye.add_child(eye.sight)
	eye.sight.position = Vector3.RIGHT * 3.0
	root.add_child(eye)
	eye.global_transform = usual.global_transform
	eye.make_current()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(4.0, 8.0, 0.2)
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_transform = eye.global_transform.translated_local(Vector3.FORWARD)
	var hidden := _machine(1.0)
	await _wait()
	t.eq("one behind a wall in the picture is not let in", hidden.get_meta("arrival_state"), "entering")
	wall.free()
	await _wait()
	t.eq("it is once the wall is gone", hidden.get_meta("arrival_state") if is_instance_valid(hidden) else "gone", "live")
	if is_instance_valid(hidden):
		hidden.queue_free()
	usual.make_current()
	eye.free()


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
	var called_s := INF
	var heard_s := INF
	var let_in_s := INF
	var off_m := INF
	var side := Vector2.ZERO
	var clock := 0.0
	for i in OPENING_S * hz:
		if one.in_play():
			break
		await physics_frame
	var crew := _crowd() if crowd else []
	var early := 0
	var allowed := false
	var ranked := false
	var late := CROWD_LATE_S if crowd else 0.1
	while clock < Enemy.CALL_AFTER_S + Enemy.CALL_LEAD_S + 1.0 + (2.0 * CROWD_LATE_S if crowd else 0.0):
		one.global_position = _spot(-(CROWD_BEHIND_M if crowd else NEAR_M) / AWAY_M)
		mate.global_position = one.global_position + Vector3.RIGHT * 3.0
		far.global_position = _spot(-FAR_M / AWAY_M)
		_place(crew)
		await physics_frame
		clock += 1.0 / hz
		ranked = ranked or one.lod_tier == Enemy.LodTier.MID
		var waits: bool = one.get_meta("arrival_state") == "entering"
		if AttackBudget.ask(one):
			early += int(waits)
			allowed = allowed or not waits
		AttackBudget.release(one)
		if called_s == INF and not calls.is_empty():
			called_s = clock
			off_m = calls[0].distance_to(one.global_position)
			await process_frame
			await process_frame
			var wedges: Array = game.hud.stop_ring.wedges
			side = wedges[0]["dir"] if wedges.size() == 1 else Vector2.ZERO
		if heard_s == INF and one.get_meta("arrival_heard", false):
			heard_s = clock
		if let_in_s == INF and one.get_meta("arrival_state") == "live":
			let_in_s = clock
	t.check("%s: one unseen beside the ball calls out" % label, called_s > Enemy.CALL_AFTER_S - 0.1 and called_s < Enemy.CALL_AFTER_S + late, "after %.2f s" % called_s)
	t.check("%s: from where it stands" % label, off_m < (CROWD_OFF_M if crowd else 5.0), "%.1f m off" % off_m)
	if crowd:
		t.check("%s: its mate comes on a call too" % label, calls.size() in [1, 2] and mate.get_meta("arrival_state") == "live", "%d calls, %s" % [calls.size(), mate.get_meta("arrival_state")])
	else:
		t.eq("%s: its mate comes on the same call" % label, [calls.size(), mate.get_meta("arrival_state")], [1, "live"])
	t.check("%s: a wedge shows its side, behind" % label, side.y > 0.7, str(side))
	var lead := let_in_s - heard_s
	t.check("%s: it may strike only after the call" % label, lead > Enemy.CALL_LEAD_S - 0.15 and lead < Enemy.CALL_LEAD_S + 0.15 + (2.0 * CROWD_STEP_S if crowd else 0.0), "%.2f s" % lead)
	t.eq("%s: it is barred until it is let in" % label, [early, allowed], [0, true])
	if crowd:
		t.check("%s: the game steps it as one of many" % label, ranked)
	t.eq("%s: one far off is neither heard nor let in" % label, far.get_meta("arrival_state"), "entering")
	game.events.world_fact.disconnect(hear)
	for machine in [one, mate, far] + crew:
		machine.free()


# In view, let in and off shift: it neither calls nor strikes.
func _crowd() -> Array:
	var crew := []
	for i in CROWD:
		var machine := _machine(CROWD_NEAR_M / AWAY_M)
		machine._arrival_ready = true
		machine.set_meta("arrival_state", "live")
		AttackBudget.clock_out(machine, 60.0)
		crew.append(machine)
	return crew


func _place(crew: Array) -> void:
	var right: Vector3 = game.camera.cam.global_basis.x
	for i in crew.size():
		var row := i / 7
		crew[i].global_position = _spot((CROWD_NEAR_M + row * 3.0) / AWAY_M) + right * (i % 7 - 3) * 2.5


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

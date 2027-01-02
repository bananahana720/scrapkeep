extends SceneTree
# smoke: solo timeout=120s fixed-fps=60
# In a crowd only the machines nearest to the ball take every step. Those just behind them are drawn whole, and they
# must still fight: a rack that waits at its distance calls its dive and flies it. And they stay on what is built: on a deck
# high above the ground none sinks through.
# PLANT --plant=behind -> [a rack behind eight others dives]: those behind the first eight are never asked

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")

const AHEAD := 8
const SideStep := preload("res://src/combat/side_step.gd")

const RUN_UP_M := 46.0
const RAM_MPS := 18.0
const DECK_M := 40.0
const ON_DECK := 10
const DECK_UP_M := 6.0
const LAP := 270
const WAIT_S := 14.0

var _t := T.new("crowd_edge_strikes_test")
var _game: Game


func _initialize() -> void:
	_run.call_deferred()


@warning_ignore_start("integer_division", "unsafe_method_access", "unsafe_property_access")
func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	var hands := Intent.Scripted.new()
	_game.player.source = hands
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.run.set_max_hp(99999.0)
	_game.world.director.paused = true
	for i in 30:
		await physics_frame
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	# At the gates nobody strikes until the ball has struck first. Without this the rack dived only if the ball ran into it.
	for i in int(_game.combat.GATES_FIRST_S * Engine.physics_ticks_per_second) + 1:
		await physics_frame
	var ball: Vector3 = _game.player.ball_position()
	for i in AHEAD:
		var stands: Enemy = _game.combat.spawn_enemy("chaser", ball + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / AHEAD) * 5.0)
		stands.process_mode = Node.PROCESS_MODE_DISABLED
	_game.combat.strike(get_first_node_in_group("enemy"), "ram", 1.0)
	var _quiet_over := _t.check("the first strike ends the quiet at the gates", not AttackBudget.at_peace())
	var rack := Swarm.new(_game.combat.fleet)
	var _made: Swarm = _game.combat.fleet.spawn_formation(rack, ball + _game.ctx.heading() * 18.0 + Vector3.UP * 3.0)
	var steps_in_full := 0
	var waited := 0
	for i in int(WAIT_S * Engine.physics_ticks_per_second):
		# It rolls in a circle: for a ball that stands the machines wait their turn, which says nothing about the crowd.
		var turn := TAU * float(i % LAP) / LAP
		hands.hold = {"move": Vector2(cos(turn), sin(turn)) * 0.35}
		await physics_frame
		if T.plant_active("--plant=behind"):
			for drone: Enemy in rack.alive():
				drone.stay_whole(false)
		if rack.dives > 0:
			break
		waited += 1
		var first: Enemy = rack.lead()
		steps_in_full += int(first != null and first.lod_tier == Enemy.LodTier.NEAR and rack.state == Swarm.State.FORMING)
	var _dived := _t.check("a rack behind eight others dives", rack.dives > 0, "%d dives after %d steps, the first drone in full for %d of them" % [rack.dives, waited, steps_in_full])
	for drone: Node in rack.alive():
		drone.queue_free()
	await _out_of_the_way()
	await _on_a_deck()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


# A ball rolls fast and straight at one chaser, with eight others always nearer to it. In each of its four ways it must lean.
func _out_of_the_way() -> void:
	_game.ctx.calm = true
	var heading: Vector3 = _game.ctx.heading()
	var start: Vector3 = _game.player.ball_position()
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	var leaned := []
	for pick in SideStep.WAYS.size():
		var others: Array[Enemy] = []
		for i in AHEAD:
			var other: Enemy = _game.combat.spawn_enemy("chaser", start + Vector3.UP * 9.0)
			other.process_mode = Node.PROCESS_MODE_DISABLED
			others.append(other)
		var there := start + heading * RUN_UP_M
		var chaser: Enemy = _game.combat.spawn_enemy("chaser", _game.ctx.terrain.drop_point(there.x, there.z, 1.0))
		for i in Engine.physics_ticks_per_second:
			_keep_near(others, start)
			_game.player.reset_to(start, Vector3.ZERO)
			await physics_frame
		# A pack rests for nine seconds after one jumped.
		SideStep.begin_stage(1, 1)
		chaser.aside.plan(pick)
		var at := start
		var gap := INF
		var hopped := false
		while gap > 4.0 and not hopped and at.distance_to(start) < RUN_UP_M * 1.5:
			var way := (chaser.global_position - at).slide(Vector3.UP).normalized()
			at += way * RAM_MPS / Engine.physics_ticks_per_second
			at.y = _game.ctx.terrain.height(at.x, at.z) + 1.0
			_game.player.reset_to(at, way * RAM_MPS)
			_keep_near(others, at)
			await physics_frame
			gap = chaser.global_position.distance_to(at)
			hopped = chaser.aside.phase != SideStep.Phase.NONE
		leaned.append(hopped)
		for other in others:
			other.queue_free()
		chaser.queue_free()
		await physics_frame
	_game.player.reset_to(start, Vector3.ZERO)
	_game.ctx.calm = false
	var _jumped := _t.eq("behind eight others it still jumps from a charging ball, each of its four ways", leaned, [true, true, true, true])


# They hang over the ball and touch nothing.
func _keep_near(others: Array[Enemy], ball: Vector3) -> void:
	for i in others.size():
		others[i].global_position = ball + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / AHEAD) * 2.0 + Vector3.UP * 7.0


func _on_a_deck() -> void:
	var ball: Vector3 = _game.player.ball_position()
	var mid: Vector3 = ball + _game.ctx.heading() * 34.0
	mid.y = maxf(ball.y, _game.ctx.terrain.height(mid.x, mid.z)) + DECK_UP_M
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(DECK_M, 1.0, DECK_M)
	plate.shape = box
	deck.add_child(plate)
	root.add_child(deck)
	deck.global_position = mid + Vector3.DOWN * 0.5
	var on_it: Array[Enemy] = []
	# Those that come in a calm are met at once and need no call.
	_game.ctx.calm = true
	# One that is set down beside something built there never stood on the deck: it takes the next place.
	for i in 36:
		if on_it.size() == ON_DECK:
			break
		var machine: Enemy = _game.combat.spawn_enemy(["chaser", "hooker", "ballast_heavy"][on_it.size() % 3], mid + Vector3((i % 6 - 2.5) * 4.0, 1.5, (i / 6 - 2.5) * 4.0))
		if machine.global_position.y > mid.y:
			on_it.append(machine)
		else:
			machine.free()
	var _begun := _t.eq("ten machines begin on the deck", on_it.size(), ON_DECK)
	_game.ctx.calm = false
	var under := {}
	var asked := 0
	for i in Engine.physics_ticks_per_second * 2:
		_game.player.reset_to(ball, Vector3.ZERO)
		await physics_frame
		for machine in on_it:
			if not is_instance_valid(machine) or machine.is_dead():
				continue
			var off: Vector3 = machine.global_position - mid
			if maxf(absf(off.x), absf(off.z)) < DECK_M * 0.5 - 2.0:
				asked += 1
				if off.y < 0.0:
					under[machine] = true
	var _stood := _t.check("nobody behind the first eight sinks through a deck", under.is_empty() and asked > 300, "%d of %d under it, %d looks" % [under.size(), ON_DECK, asked])
	deck.queue_free()
@warning_ignore_restore("integer_division", "unsafe_method_access", "unsafe_property_access")

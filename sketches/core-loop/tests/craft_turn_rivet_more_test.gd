extends SceneTree
# guards: src/combat/rivet_turns.gd _on_struck _shift_on _step_gears

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CraftTurns := preload("res://src/core/craft_turns.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

# Rivet's later turns, every side, on a flat floor in the real game at 60, 90 and 120 Hz.
# - "own rail": a straight sprint leaves a rail where the ball rolled, a bend leaves none, three stay, the ball rides it
#   without losing speed and the sprint does not run out on it;
# - "burning road": machines on the way of a sprint burn, those beside it do not, and it goes out;
# - "the train": a ride hits what stands beside the rail, once each, and ends in a wave;
# - "shift up": every machine rammed in a sprint makes it faster, and its end takes all of that back;
# - "runaway cart": where a ride ends a cart goes on, hits what stands in its way and nothing beside it;
# - "guns left and right": in a sprint both sides fire by themselves, never without one.
# Plant: --plant-no-turn plays every side without the turn.

const RIVET := "runner_gunner"
const START := Vector3(0.0, 401.5, 0.0)

var _t := T.new("craft_turn_rivet_more_test")
var _game
var _player
var _combat
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_player = _game.player
	_combat = _game.combat
	_player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	var def: Resource = ClassDef.by_id(RIVET)
	_game.run.class_def = def
	_player.fit_class(def)
	_player.tree.reset(RIVET)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(900.0, 1.0, 900.0)
	shape.shape = box
	deck.add_child(shape)
	root.add_child(deck)
	deck.global_position = Vector3(0.0, 400.0, 0.0)
	await _wait(0.4)
	_t.eq("Rivet is owed three turns in world 4", CraftTurns.due(RIVET, 4), 3)
	_t.eq("and a fourth at the last door", CraftTurns.due(RIVET, 4, CraftTurns.ROWS, true), 4)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _own_rail(hz)
		await _road(hz)
		await _train(hz)
		await _gears(hz)
		await _cart(hz)
		await _sides(hz)
	Engine.physics_ticks_per_second = rate
	_game.free()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


# The turns come in order, so the ones before the wanted one are taken too, on the side that does the least here.
func _take(turn: String, first := "turn_r_trigger") -> void:
	var turns := []
	for number in range(1, 5):
		var pair := CraftTurns.pair(RIVET, number)
		if pair.any(func(side): return side["id"] == turn):
			turns.append(turn)
			break
		turns.append({1: first, 2: "turn_r_rail", 3: "turn_r_gears"}[number])
	if T.plant_active("--plant-no-turn"):
		turns.pop_back()
	_player.tree.restore_turns(turns)
	_source.hold = {}
	await _wait(0.2)
	for enemy in get_nodes_in_group("enemy"):
		enemy.remove_from_group("enemy")
		enemy.queue_free()
	_kit().set_extra_rails([])
	_combat.rivet_turns.reset()
	_player.kit.sprinting = false
	_player.chain.reset()
	_player.abilities.refill()


func _kit():
	return _combat.get_node("RivetKit")


func _machine(at: Vector3, kind := "chaser") -> Node3D:
	var enemy: Node3D = _combat.spawn_enemy(kind, at)
	enemy.global_position = at
	enemy.live = func() -> bool: return false
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	return enemy


func _until_hit(hz: int) -> void:
	for i in roundi(1.2 * hz):
		await physics_frame
		if _player.kit.sprint_gear > 0:
			return


func _hurt(enemy: Node3D) -> float:
	return enemy.max_hp - enemy.hp


func _roll(from: Vector3, way: Vector3, speed: float) -> void:
	_player.reset_to(from)
	_game.camera.snap(way, 0.0)
	await physics_frame
	_player.set_velocity_now(way * speed)
	_player.state.velocity = way * speed


func _sprint() -> void:
	_player.abilities.refill()
	_source.hold = {"movement_held": true, "move": Vector2(0.0, 1.0)}
	_source.press = {"movement_pressed": true}
	await _wait(0.05)


func _stop() -> void:
	_source.hold = {}
	await _wait(0.1)


func _lay_test_rail() -> void:
	_kit().set_extra_rails([{"id": "test_rail", "kind": "rail", "from": START + Vector3(0.0, -1.0, -20.0), "to": START + Vector3(0.0, -1.0, -60.0),
		"floor": 18.0, "width": 2.5, "half": Vector2(0.4, 0.0)}])


func _own_rail(hz: int) -> void:
	await _take("turn_r_rail")
	await _roll(START, Vector3.FORWARD, 30.0)
	await _sprint()
	await _wait(1.0)
	_t.eq("no rail while the sprint is young at %d Hz" % hz, _combat.rivet_turns.rails().size(), 0)
	await _stop()
	var rails: Array = _combat.rivet_turns.rails()
	_t.eq("a straight sprint leaves a rail at %d Hz" % hz, rails.size(), 1)
	if rails.is_empty():
		return
	var rail: Dictionary = rails[0]
	_t.check("where the ball rolled at %d Hz" % hz, absf(rail["from"].x) < 0.5 and absf(rail["to"].x) < 0.5 and rail["from"].distance_to(rail["to"]) > 16.0
		and absf(rail["from"].y - (START.y - 1.0)) < 0.3, "%s" % rail)
	# Back over it, and past its end.
	var back: Vector3 = rail["to"] + Vector3(0.0, 1.0, -8.0)
	await _roll(back, Vector3.BACK, 30.0)
	await _sprint()
	var rode := 0
	var slowest := INF
	var least := INF
	var shift := 0.0
	for i in roundi(4.0 * hz):
		await physics_frame
		if _kit().ridden_rail() == rail["id"]:
			rode += 1
			slowest = minf(slowest, _player.planar_velocity().length())
			least = minf(least, _player.kit.sprint_left)
			shift = maxf(shift, absf(_player.ball_position().x - back.x))
		elif rode > 0:
			break
	_t.check("the ball rides it at %d Hz" % hz, float(rode) / hz > 0.4, "%.2f s" % (float(rode) / hz))
	_t.check("and loses nothing at %d Hz" % hz, slowest > 29.0, "%.1f" % slowest)
	_t.check("and the sprint holds on it at %d Hz" % hz, least > 0.2, "%.2f s" % least)
	_t.check("it is not pulled aside at %d Hz" % hz, shift < 0.6, "%.2f m" % shift)
	await _stop()
	# A bend leaves none.
	_combat.rivet_turns.reset()
	await _roll(START, Vector3.FORWARD, 26.0)
	await _sprint()
	for i in roundi(1.4 * hz):
		var way: Vector3 = _player.planar_velocity().rotated(Vector3.UP, 1.6 / hz)
		_player.set_velocity_now(way)
		await physics_frame
	await _stop()
	_t.eq("a bend leaves none at %d Hz" % hz, _combat.rivet_turns.rails().size(), 0)
	for lane in 5:
		await _roll(START + Vector3(20.0 * lane, 0.0, 0.0), Vector3.FORWARD, 30.0)
		await _sprint()
		await _wait(0.9)
		await _stop()
	_t.eq("three stay at %d Hz" % hz, _combat.rivet_turns.rails().size(), Weapons.OWN_RAILS)
	_t.eq("and the kit knows no others at %d Hz" % hz, _kit().map_rails().filter(func(r): return String(r["id"]).begins_with("own_rail")).size(), Weapons.OWN_RAILS)


func _road(hz: int) -> void:
	await _take("turn_r_road")
	var on := _machine(START + Vector3(2.4, -0.5, -20.0))
	var off := _machine(START + Vector3(12.0, -0.5, -20.0))
	await _roll(START, Vector3.FORWARD, 30.0)
	await _wait(1.0)
	_t.eq("without a sprint nothing burns at %d Hz" % hz, _hurt(on), 0.0)
	await _roll(START, Vector3.FORWARD, 30.0)
	await _sprint()
	await _wait(1.6)
	var early := _hurt(on)
	_t.check("a machine on the road burns at %d Hz" % hz, early > 0.0)
	await _wait(0.9)
	_t.check("again and again at %d Hz" % hz, _hurt(on) > early * 1.5, "%.0f then %.0f" % [early, _hurt(on)])
	_t.eq("not one beside it at %d Hz" % hz, _hurt(off), 0.0)
	await _stop()
	await _wait(Weapons.ROAD_S + 0.3)
	_t.eq("the road goes out at %d Hz" % hz, _combat.rivet_turns.road().size(), 0)


func _train(hz: int) -> void:
	await _take("turn_r_train")
	_lay_test_rail()
	var beside := _machine(START + Vector3(4.6, -0.5, -40.0))
	var far := _machine(START + Vector3(-14.0, -0.5, -40.0))
	var last := _machine(START + Vector3(6.5, -0.5, -64.0))
	await _roll(START, Vector3.FORWARD, 32.0)
	await _sprint()
	var slowest := INF
	var once := 0.0
	for i in roundi(3.0 * hz):
		await physics_frame
		if _kit().riding():
			slowest = minf(slowest, _player.planar_velocity().length())
			once = maxf(once, _hurt(beside))
		if _player.ball_position().z < START.z - 70.0:
			break
	_t.check("the train flattens what stands beside at %d Hz" % hz, once > 20.0, "%.0f" % once)
	_t.eq("nothing further off at %d Hz" % hz, _hurt(far), 0.0)
	_t.check("it takes no speed at %d Hz" % hz, slowest > 31.0 and slowest < INF, "%.1f" % slowest)
	_t.check("the end of the ride sends a wave at %d Hz" % hz, _hurt(last) > 15.0, "%.0f" % _hurt(last))
	await _stop()


func _gears(hz: int) -> void:
	for first: String in ["turn_r_trigger", "turn_r_through"]:
		await _take("turn_r_gears", first)
		for i in 6:
			_machine(START + Vector3(0.0, -0.5, -14.0 - 8.0 * i)).hp = 1.0
		await _roll(START, Vector3.FORWARD, 24.0)
		await _sprint()
		var gear := 0
		for i in roundi(1.8 * hz):
			await physics_frame
			gear = maxi(gear, _player.kit.sprint_gear)
		_t.eq("%s: six machines on the way, four gears at %d Hz" % [first, hz], gear, Augments.GEARS)
		await _stop()
	await _take("turn_r_gears")
	_machine(START + Vector3(0.0, -0.5, -14.0))
	await _roll(START, Vector3.FORWARD, 24.0)
	await _sprint()
	await _until_hit(hz)
	_t.eq("a machine that holds shifts up once at %d Hz" % hz, _player.kit.sprint_gear, 1)
	await _stop()
	await _take("turn_r_gears")
	var row := []
	for i in 6:
		row.append(_machine(START + Vector3(30.0 + 6.0 * i, -0.5, 0.0)))
	await _roll(START, Vector3.FORWARD, 30.0)
	await _sprint()
	for enemy in row:
		_player.ran_through.emit(enemy)
	_t.eq("no more than four gears at %d Hz" % hz, _player.kit.sprint_gear, Augments.GEARS)
	await physics_frame
	_t.check("the sprint is faster at %d Hz" % hz, _player.state.cruise_boost > Augments.SPRINT_CRUISE + 0.2, "%.2f" % _player.state.cruise_boost)
	_t.check("and longer at %d Hz" % hz, _player.kit.sprint_left > 3.0, "%.2f s" % _player.kit.sprint_left)
	await _stop()
	_t.check("its end takes them back at %d Hz" % hz, _player.kit.sprint_gear == 0 and _player.state.cruise_boost == 1.0)
	_player.ran_through.emit(row[0])
	_t.eq("without a sprint nothing shifts at %d Hz" % hz, _player.kit.sprint_gear, 0)


func _cart(hz: int) -> void:
	await _take("turn_r_cart")
	_lay_test_rail()
	var ahead := _machine(START + Vector3(1.5, -0.5, -90.0))
	var beside := _machine(START + Vector3(12.0, -0.5, -90.0))
	await _roll(START, Vector3.FORWARD, 32.0)
	await _sprint()
	var sent := false
	var leads := false
	for i in roundi(4.0 * hz):
		await physics_frame
		var cart: Vector3 = _combat.rivet_turns.cart_at()
		if cart.is_finite():
			sent = true
			leads = leads or cart.z < _player.ball_position().z - 3.0
			if _hurt(ahead) > 0.0:
				break
		elif sent:
			break
	_t.check("a cart races on at %d Hz" % hz, sent and leads)
	_t.check("and hits what stands in its way at %d Hz" % hz, _hurt(ahead) > 40.0, "%.0f" % _hurt(ahead))
	await _stop()
	await _wait(2.0)
	_t.eq("not what stands beside it at %d Hz" % hz, _hurt(beside), 0.0)
	_t.check("it is gone after its way at %d Hz" % hz, not _combat.rivet_turns.cart_at().is_finite())


func _sides(hz: int) -> void:
	await _take("turn_r_sides")
	var left := _machine(START + Vector3(-14.0, -0.5, -20.0))
	var right := _machine(START + Vector3(14.0, -0.5, -20.0))
	await _roll(START, Vector3.FORWARD, 14.0)
	await _wait(0.8)
	_t.eq("no sprint, no shot at %d Hz" % hz, _hurt(left) + _hurt(right), 0.0)
	await _roll(START, Vector3.FORWARD, 14.0)
	await _sprint()
	await _wait(1.0)
	_t.check("both sides fire in a sprint at %d Hz" % hz, _hurt(left) > 0.0 and _hurt(right) > 0.0, "%.0f and %.0f" % [_hurt(left), _hurt(right)])
	await _stop()

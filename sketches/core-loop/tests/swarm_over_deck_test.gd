extends SceneTree
# smoke: solo timeout=180s fixed-fps=90
# Drones hover over what is built, not only over the ground. A rack on a deck high above the ground stays over it also when
# eight others are nearer to the ball, where the crowd's step knows only the ground. While it rests after an attack it flies
# high over the deck, as it does over the ground. A thin ceiling over it is no floor: it comes down from it to attack.
# guards: src/combat/enemy.gd _over_deck
# guards: src/combat/swarm_remnant.gd needs_whole_step
# PLANT --plant-ground-only -> [no drone sinks through the deck at 60 Hz]
# PLANT --plant-ceiling -> [under a thin ceiling it comes down again at 60 Hz]
# PLANT --plant-low -> [it flies high over the deck at 60 Hz]

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Remnant := preload("res://src/combat/swarm_remnant.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const T := preload("res://tests/support/t.gd")

const AHEAD := 8
const DECK := Vector3(44.0, 1.0, 44.0)
const DECK_UP_M := 12.0
const WATCH_S := 3.0
const ANCHOR := "func soa_swarm_state() -> int:"
const GROUND_ONLY := "func _over_deck(_at: Vector3) -> float:\n\treturn -INF\n\n\n"
# Any floor or ceiling within a metre over it counts.
const NO_CEILING := "func _over_deck(at: Vector3) -> float:\n\treturn super(at + Vector3.UP)\n\n\n"
const CEILING := Vector3(60.0, 0.4, 60.0)
const CEILING_UP_M := 3.2

var _t := T.new("swarm_over_deck_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if T.plant_active("--plant-ground-only"):
		_plant(ANCHOR, GROUND_ONLY + ANCHOR)
	if T.plant_active("--plant-ceiling"):
		_plant(ANCHOR, NO_CEILING + ANCHOR)
	if T.plant_active("--plant-low"):
		_plant("lod_tier == LodTier.NEAR and pos.y - ground", "false and pos.y - ground")
	var game: Game = Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	game.world.director.paused = true
	var callers := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _on_a_deck(game, hz)
		await _under_a_ceiling(game, hz)
	Engine.physics_ticks_per_second = callers
	quit(_t.verdict())


func _plant(line: String, fault: String) -> void:
	var script: GDScript = Remnant
	var planted := script.source_code.replace(line, fault)
	_t.check("the fault is planted", planted != script.source_code)
	script.source_code = planted
	script.reload()


func _on_a_deck(game: Game, hz: int) -> void:
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame
	var ball: Vector3 = game.ctx.terrain.drop_point(-100.0, -90.0, 1.05)
	game.player.reset_to(ball)
	var mid := ball + Vector3(34.0, DECK_UP_M, 0.0)
	var deck := _slab(DECK, mid + Vector3.DOWN * DECK.y * 0.5)
	await physics_frame
	for i in AHEAD:
		var stands: Enemy = game.combat.spawn_enemy("chaser", ball + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / AHEAD) * 5.0)
		stands.process_mode = Node.PROCESS_MODE_DISABLED
	var rack := Swarm.new(game.combat.fleet)
	game.combat.fleet.spawn_formation(rack, mid + Vector3.UP * 1.5)
	var drones := rack.alive()
	var began := 0
	for drone: Remnant in drones:
		drone.hp = 99999.0
		began += int(drone.global_position.y > mid.y)
	_t.check("the whole rack begins over the deck at %d Hz" % hz, began == drones.size() and began > 1, "%d of %d" % [began, drones.size()])
	var looks := 0
	var lowest := INF
	var highest := -INF
	for i in int(WATCH_S * hz):
		game.player.reset_to(ball)
		# A rack whose attack broke off rests, and flies high while it does.
		rack.state = Swarm.State.LOCKED  # gone-name-ok
		rack.break_off()
		await physics_frame
		for drone: Remnant in drones:
			if not is_instance_valid(drone) or drone.is_dead():
				continue
			var off := drone.global_position - mid
			if maxf(absf(off.x), absf(off.z)) < DECK.x * 0.5 - 2.0:
				looks += 1
				lowest = minf(lowest, off.y)
				highest = maxf(highest, off.y)
	_t.check("the rack is watched over the deck at %d Hz" % hz, looks > hz * drones.size() / 2.0, "%d looks" % looks)
	_t.check("no drone sinks through the deck at %d Hz" % hz, lowest > 0.0, "lowest %.2f m" % lowest)
	_t.check("it flies high over the deck at %d Hz" % hz, highest > Remnant.HOVER_HIGH * 0.7, "highest %.2f m" % highest)
	deck.queue_free()
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame


func _slab(size: Vector3, at: Vector3) -> StaticBody3D:
	var slab := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	plate.shape = box
	slab.add_child(plate)
	root.add_child(slab)
	slab.global_position = at
	return slab


func _under_a_ceiling(game: Game, hz: int) -> void:
	var terrain: RefCounted = game.ctx.terrain
	var ball: Vector3 = terrain.drop_point(-100.0, -90.0, 1.05)
	game.player.reset_to(ball)
	var lead: Remnant = game.ctx.spawner.spawn_enemy("swarm_remnant", terrain.drop_point(ball.x + 16.0, ball.z, 0.5))
	var rack: Swarm = lead.swarm
	var ceiling := _slab(CEILING, Vector3(lead.global_position.x, terrain.height(lead.global_position.x, lead.global_position.z) + CEILING_UP_M + CEILING.y * 0.5, lead.global_position.z))
	var drones := rack.alive()
	for drone: Remnant in drones:
		drone.hp = 99999.0
	for i in hz * 2:
		game.player.reset_to(ball)
		rack.state = Swarm.State.LOCKED  # gone-name-ok
		rack.break_off()
		await physics_frame
	var rose := 0.0
	for drone: Remnant in drones:
		rose = maxf(rose, drone.global_position.y - terrain.height(drone.global_position.x, drone.global_position.z))
	_t.check("it rises to the ceiling while it rests at %d Hz" % hz, rose > CEILING_UP_M * 0.7, "%.2f m" % rose)
	for i in hz * 6:
		if rack.state != Swarm.State.FORMING:
			break
		game.player.reset_to(ball)
		await physics_frame
	var called := rack.state == Swarm.State.LOCKED  # gone-name-ok
	while rack.state == Swarm.State.LOCKED:  # gone-name-ok
		game.player.reset_to(ball)
		await physics_frame
	var highest := 0.0
	for drone: Remnant in drones:
		highest = maxf(highest, drone.global_position.y - terrain.height(drone.global_position.x, drone.global_position.z))
	_t.check("under a thin ceiling it comes down again at %d Hz" % hz, called and highest < 1.0, "highest %.2f m as the dive begins" % highest)
	ceiling.queue_free()
	for enemy: Node in get_nodes_in_group("enemy"):
		enemy.queue_free()
	await physics_frame

extends SceneTree
# smoke: solo timeout=180s fixed-fps=90
# Drones hover over what is built, not only over the ground. A rack on a deck high above the ground stays over it also when
# eight others are nearer to the ball, where the crowd's step knows only the ground. While it rests after an attack it flies
# high over the deck, as it does over the ground.
# guards: src/combat/swarm_remnant.gd _over_deck
# PLANT --plant-ground-only -> [no drone sinks through the deck at 60 Hz]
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

var _t := T.new("swarm_over_deck_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if T.plant_active("--plant-ground-only"):
		_plant("return hit[\"position\"].y if not hit.is_empty() else -INF", "return -INF")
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
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = DECK
	plate.shape = box
	deck.add_child(plate)
	root.add_child(deck)
	deck.global_position = mid + Vector3.DOWN * DECK.y * 0.5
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
		rack.state = Swarm.State.LOCKED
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

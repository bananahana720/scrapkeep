extends SceneTree
# Before the drones dive the whole rack stands up on its noses, the last row first and the lead last, with its carved faces
# to the ball, and drops as the dive begins.
# guards: src/combat/swarm_remnant.gd strike_pose
# guards: src/combat/swarm_remnant.gd look_along
# PLANT --plant-lies-flat -> [all six stand up at 60 Hz]
# PLANT --plant-all-at-once -> [the last row first, the lead last at 60 Hz]
# PLANT --plant-stays-up -> [they are down when the dive begins at 60 Hz]
# PLANT --plant-looks-away -> [their faces look at the ball at 60 Hz]

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access")

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const Remnant := preload("res://src/combat/swarm_remnant.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const T := preload("res://tests/support/t.gd")
const UP := 45.0

var _t := T.new("swarm_stands_up_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if T.plant_active("--plant-lies-flat"):
		_plant("var want := _nose_wanted(row)", "var want := 0.0 * row")
	if T.plant_active("--plant-all-at-once"):
		_plant("const ROW_LATE := 0.2", "const ROW_LATE := 0.0")
	if T.plant_active("--plant-looks-away"):
		_plant("> 0.01:", "> 9.0:")
	if T.plant_active("--plant-stays-up"):
		_plant("drop * drop)", "0.0 * drop)")
	var deepest := 0.0
	for degrees in range(-40, 76, 5):
		var pose := Remnant.nose_transform(degrees)
		for z: float in [Remnant.NOSE, -Remnant.TAIL]:
			deepest = minf(deepest, (pose * Vector3(0.0, -Remnant.HOVER, z)).y + Remnant.HOVER)
	_t.check("it turns on the ground, not through it", deepest > -0.001, "%.3f m" % deepest)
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
	var callers := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _attack(game, hz)
	Engine.physics_ticks_per_second = callers
	quit(_t.verdict())


func _plant(line: String, fault: String) -> void:
	var script: GDScript = Remnant
	var planted := script.source_code.replace(line, fault)
	_t.check("the fault is planted", planted != script.source_code)
	script.source_code = planted
	script.reload()


func _attack(game: Game, hz: int) -> void:
	# On level ground, or it rolls away from them.
	var ball: Vector3 = game.ctx.terrain.drop_point(-100.0, -90.0, 1.05)
	game.player.reset_to(ball)
	var lead: Remnant = game.ctx.spawner.spawn_enemy("swarm_remnant", game.ctx.terrain.drop_point(ball.x + 16.0, ball.z, 0.5))
	var rack: Swarm = lead.swarm
	var pack: Array = rack.alive()
	for drone: Remnant in pack:
		drone.hp = 99999.0
	for i in hz * 6:
		if rack.state != Swarm.State.FORMING:
			break
		await physics_frame
	var stood := []
	stood.resize(pack.size())
	stood.fill(-1.0)
	var facing := 1.0
	var warned := true
	while rack.state == Swarm.State.LOCKED:  # gone-name-ok
		for i in pack.size():
			var drone: Remnant = pack[i]
			warned = warned and drone.is_telegraphing()
			var top := _top_of(drone)
			if stood[i] < 0.0 and rad_to_deg(top.angle_to(Vector3.UP)) > UP:
				stood[i] = rack.t
				facing = minf(facing, Vector3(top.x, 0.0, top.z).normalized().dot(rack.facing))
		await physics_frame
	var said := "%s s" % [stood.map(func(at: float) -> String: return "%.2f" % at)]
	_t.check("all six stand up at %d Hz" % hz, not stood.has(-1.0), said)
	_t.check("the last row first, the lead last at %d Hz" % hz, stood[3] < stood[1] and stood[1] < stood[0] and stood[0] < Swarm.LOCK_WARN - 0.3, said)
	_t.check("their faces look at the ball at %d Hz" % hz, facing > 0.9, "%.2f" % facing)
	_t.check("every one counts as attacking, so none is drawn as a far copy, at %d Hz" % hz, warned)
	var steepest := 0.0
	for drone: Remnant in pack:
		steepest = maxf(steepest, rad_to_deg(_top_of(drone).angle_to(Vector3.UP)))
	_t.check("they are down when the dive begins at %d Hz" % hz, rack.state == Swarm.State.DIVING and steepest < 30.0, "%.0f degrees" % steepest)
	for drone: Remnant in pack:
		drone.queue_free()
	AttackBudget.reset_tree(self)
	await physics_frame


# Which way the carved face of its slab looks.
static func _top_of(drone: Remnant) -> Vector3:
	var slab := drone.find_child("Slab", true, false) as Node3D
	return slab.global_basis.y.normalized()

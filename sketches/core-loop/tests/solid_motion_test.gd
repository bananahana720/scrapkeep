extends SceneTree
# guards: src/movement/solid_watch.gd verify

const T := preload("res://tests/support/t.gd")
const Probe := preload("res://tests/support/solid_probe.gd")
const Roster := preload("res://src/combat/roster.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const Holds := preload("res://src/combat/holds.gd")
const Budget := preload("res://src/combat/attack_budget.gd")
const Game := preload("res://src/game.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Events := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# A machine that hides underground is only there to be touched now and then, so the passes go on until each one was met
# in all three ways.
const SHORTEST_S := 8
const LONGEST_S := 32

var t := T.new("solid_motion_test")
var game
var probes: Array[Probe] = []


class Ground:
	func height(_x, _z) -> float:
		return 100.0

	func drop_point(x, z, lift := 1.8) -> Vector3:
		return Vector3(x, height(x, z) + lift, z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if T.plant_active("--plant-turn") or T.plant_active("--plant-jump"):
		await _fault()
		return
	seed(713)
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	await physics_frame
	game.ctx.rng.seed = 713
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.combat.horde_lod_enabled = false
	game.set_meta(Budget.OFF_META, true)
	var floor_body := StaticBody3D.new()
	_box(floor_body, Vector3(8000, 1, 100))
	floor_body.position = Vector3(0, 99.5, 2000)
	root.add_child(floor_body)
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _roster(hz)
	Engine.physics_ticks_per_second = original
	floor_body.free()
	game.free()
	quit(t.verdict())


func _roster(hz: int) -> void:
	var kinds := Roster.ROWS.merged(Rogue.ROWS).merged(Fleet.SCRIPTS).keys()
	kinds.sort()
	var terrain := Ground.new()
	# A hand needs a habit to copy before it will aim a strike.
	game.combat.fleet.habits.add("ram", 4.0)
	for i in kinds.size():
		var kind: String = kinds[i]
		var at := Vector3(i * 75 - 1500, 101.2, 2000)
		var unit = game.combat.spawn_enemy(kind, at)
		if not t.check("spawn " + kind, unit != null and unit.kind == kind):
			continue
		unit.live = Callable()
		unit.terrain = terrain
		unit.global_position.y = maxf(unit.global_position.y, terrain.height(at.x, at.z) + unit.half_height)
		var probe := Probe.new()
		probe.setup(unit, kind)
		root.add_child(probe)
		probes.append(probe)
		unit.target = probe
		if "holds" in unit:
			var holds := Holds.new()
			holds.ctx = game.ctx
			holds.player = probe
			holds.process_mode = Node.PROCESS_MODE_DISABLED
			unit.add_child(holds)
			unit.holds = holds
		if unit.has_method("holds_partner") or unit.has_method("standing_crew"):
			game.combat.spawn_enemy("chaser", at + Vector3.FORWARD * 4.0)
		if unit.has_method("assign"):
			unit.assign("hatch", at + Vector3.LEFT * 10)
	t.check("found solid enemies", not probes.is_empty())
	await physics_frame
	await physics_frame
	for probe in probes:
		probe.machine.process_mode = Node.PROCESS_MODE_ALWAYS
	for tick in hz * LONGEST_S:
		if tick >= hz * SHORTEST_S and probes.all(func(probe): return probe.hits.min() > 0):
			break
		for probe in probes:
			probe.sample(tick, hz)
		await physics_frame
	var warnings := 0
	for probe in probes:
		if is_instance_valid(probe.machine) and "warned" in probe.machine:
			warnings += probe.machine.warned
			print("WARNINGS %d %s %d" % [hz, probe.label, probe.machine.warned])
		probe.report(t, hz)
		probe.free()
	t.check("attack warnings exercised", warnings > 0)
	probes.clear()
	for unit in get_nodes_in_group("enemy"):
		if is_instance_valid(unit):
			unit.free()
	await physics_frame


func _box(body: PhysicsBody3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)


func _fault() -> void:
	var block := AnimatableBody3D.new()
	block.name = "FaultyPress"
	block.sync_to_physics = false
	_box(block, Vector3(4, 3, 6))
	root.add_child(block)
	var player := Player.new()
	var events := Events.new()
	root.add_child(events)
	root.add_child(player)
	player.setup(Tuning.new(), events, Vector3(2.96, 0, 1.7))
	player.source = Intent.Scripted.new()
	for i in 4:
		await physics_frame
	if T.plant_active("--plant-turn"):
		block.rotation.y = PI / 2.0
	else:
		block.position.z += 3.0
	for i in 5:
		await physics_frame
	quit(0)

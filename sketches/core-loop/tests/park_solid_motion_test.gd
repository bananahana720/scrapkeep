extends SceneTree

const T := preload("res://tests/support/t.gd")
const Probe := preload("res://tests/support/solid_probe.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Map := preload("res://src/world/park/park_map.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")
const Devices := preload("res://src/world/contraptions.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const Game := preload("res://src/game.gd")
const Swarm := preload("res://src/combat/warden_swarm.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Warden := preload("res://src/combat/warden.gd")
# Wardens whose driver takes the hull away: the ball meets the gates, the pump and the mountain instead.
const BLOW := 20.0
const ON_ITS_LAND := "headframe"
const NO_HULL := ["dam_face", "flume", "under_island"]

var t := T.new("park_solid_motion_test")
var _fleet: Fleet
var _land: Terrain


class Ground:
	func height(_x, _z) -> float:
		return -250.0

	func point(x, z, lift) -> Vector3:
		return Vector3(x, height(x, z) + lift, z)

	func drop_point(x: float, z: float, clearance := 1.8) -> Vector3:
		return point(x, z, clearance)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(713)
	var maps := []
	for row in Parks.DEFS:
		var map := Map.new("res://src/world/park/%s.json" % row.map)
		t.check("load " + row.map, map.ok)
		maps.append(map)
	# The Wardens' drivers ask the running game for its ball, its flow and its events. It stands still meanwhile.
	var game: Game = Game.new()
	game.table = "park"
	game.test_mode = true
	root.add_child(game)
	await physics_frame
	game.ctx.rng.seed = 713
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	Harness.boot(game)
	await physics_frame
	game.process_mode = Node.PROCESS_MODE_DISABLED
	_fleet = game.ctx.spawner.fleet
	# The headframe builds its iron on the bowl round it, so the game stands in that park.
	_land = game.ctx.terrain
	for row: Dictionary in Parks.DEFS:
		_land.use(row.stage)
		var here: Map = _land.map()
		if here.warden_spec().mounting == ON_ITS_LAND:
			break
	var stands: Map = _land.map()
	var _in_park := t.check("the game stands in the headframe's park", stands.warden_spec().mounting == ON_ITS_LAND, "")
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _parks(maps, hz)
	Engine.physics_ticks_per_second = original
	quit(t.verdict())


static func _hull_is_off(warden: Warden, ball: Probe) -> bool:
	var shapes := warden.get_children().filter(func(child: Node) -> bool: return child is CollisionShape3D and not (child as CollisionShape3D).disabled)
	return shapes.is_empty() or ball.get_collision_exceptions().has(warden)


func _parks(maps: Array, hz: int) -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var ground := Ground.new()
	var probes: Array[Probe] = []
	var machines: Array[Devices] = []
	var wardens: Array[Warden] = []
	for i in maps.size():
		var map: Map = maps[i]
		var row: Dictionary = Parks.DEFS[i]
		var devices := Devices.new()
		arena.add_child(devices)
		devices.setup(map, ground.point, 14, 26)
		machines.append(devices)
		var warden := Warden.new()
		var spec := map.warden_spec()
		spec.merge({"stage": row.stage, "variant": row.warden_variant, "park_landmark": true, "reach": map.reach_m, "fleet": _fleet})
		var target := Probe.new()
		target.hold_like_the_ball()
		warden.position = Vector3(spec.anchor[0], spec.anchor[1], spec.anchor[2])
		arena.add_child(warden)
		var floor_of: RefCounted = ground
		if spec.mounting == ON_ITS_LAND:
			floor_of = _land
		warden.setup(target, floor_of, arena, Callable(), 1.0, spec)
		wardens.append(warden)
		target.setup(warden, row.map + "/" + warden.mounting)
		arena.add_child(target)
		probes.append(target)
		Recipes.place_landmark(map.park, arena, ground.point)
	await physics_frame
	await physics_frame
	for i in wardens.size():
		probes[i].locate()
		var untouched := _hull_is_off(wardens[i], probes[i])
		var _hull := t.check("%s %d Hz: the ball meets its hull, or its driver took that away" % [probes[i].label, hz], untouched == NO_HULL.has(wardens[i].mounting), str(untouched))
	for body in arena.find_children("*", "PhysicsBody3D", true, false):
		if not (body is AnimatableBody3D or Recipes.moves(body) or body.get_parent() == arena and body is StaticBody3D):
			continue
		if (body.collision_layer & 5) == 0 or body.get_shape_owners().is_empty():
			continue
		var probe := Probe.new()
		probe.setup(body, str(body.name))
		arena.add_child(probe)
		if String(body.name).begins_with("Skip"):
			probe.roll_over_face()
		probes.append(probe)
	t.check("found park moving solids and Wardens", probes.size() > wardens.size() and not wardens.is_empty())
	for tick in hz * 14:
		for w in wardens:
			var driver = w.mount_driver
			if tick == hz and driver.has_method("on_chunk_lost"):
				driver.on_chunk_lost(w, 3)
			# A blow every second keeps the skips tipping.
			var swarm: Swarm = driver if driver is Swarm else null
			if swarm != null and swarm.pit != null and tick % hz == 0:
				var _swing := swarm.pit.hoist.strike(0 if tick % (hz * 2) == 0 else 1, BLOW, 1.0)
			if driver.has_method("flying"):
				if driver.phase == "flight" and driver.perch_clock >= 1.45:
					driver.on_stagger(w, true)
				elif driver.phase == "down":
					driver.on_stagger(w, false)
		for d in machines:
			d.step(1.0 / hz, Vector3.ONE * -5000, Vector3.ZERO, null, false)
		for probe in probes:
			probe.sample(tick, hz)
		await physics_frame
	for i in probes.size():
		if i < wardens.size() and NO_HULL.has(wardens[i].mounting):
			var _free := t.check("%s %d Hz: nothing of a hull is met" % [probes[i].label, hz], probes[i].hits.max() == 0, str(probes[i].hits))
		else:
			probes[i].report(t, hz)
	arena.free()
	await physics_frame

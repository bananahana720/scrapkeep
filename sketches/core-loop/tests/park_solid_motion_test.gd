extends SceneTree

const T := preload("res://tests/support/t.gd")
const Probe := preload("res://tests/support/solid_probe.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Map := preload("res://src/world/park/park_map.gd")
const Recipes := preload("res://src/world/park/park_recipes.gd")
const Devices := preload("res://src/world/contraptions.gd")
const Warden := preload("res://src/combat/warden.gd")

var t := T.new("park_solid_motion_test")


class Ground:
	func height(_x, _z) -> float:
		return -250.0

	func point(x, z, lift) -> Vector3:
		return Vector3(x, height(x, z) + lift, z)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(713)
	var maps := []
	for row in Parks.DEFS:
		var map := Map.new("res://src/world/park/%s.json" % row.map)
		t.check("load " + row.map, map.ok)
		maps.append(map)
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _parks(maps, hz)
	Engine.physics_ticks_per_second = original
	quit(t.verdict())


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
		spec.merge({"stage": row.stage, "variant": row.warden_variant, "park_landmark": true, "reach": map.reach_m})
		var target := Probe.new()
		warden.position = Vector3(spec.anchor[0], spec.anchor[1], spec.anchor[2])
		arena.add_child(warden)
		warden.setup(target, ground, arena, Callable(), 1.0, spec)
		wardens.append(warden)
		target.setup(warden, row.map + "/" + warden.mounting)
		arena.add_child(target)
		probes.append(target)
		Recipes.place_landmark(map.park, arena, ground.point)
	await physics_frame
	await physics_frame
	for probe in probes:
		probe.locate()
	for body in arena.find_children("*", "PhysicsBody3D", true, false):
		if not (body is AnimatableBody3D or Recipes.moves(body) or body.get_parent() == arena and body is StaticBody3D):
			continue
		if (body.collision_layer & 5) == 0 or body.get_shape_owners().is_empty():
			continue
		var probe := Probe.new()
		probe.setup(body, str(body.name))
		arena.add_child(probe)
		probes.append(probe)
	t.check("found park moving solids and Wardens", probes.size() > wardens.size() and not wardens.is_empty())
	for tick in hz * 14:
		for w in wardens:
			var driver = w.mount_driver
			if tick == hz and driver.has_method("on_chunk_lost"):
				driver.on_chunk_lost(w, 3)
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
	for probe in probes:
		probe.report(t, hz)
	arena.free()
	await physics_frame

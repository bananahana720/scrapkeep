extends SceneTree

# smoke: fixed-fps=60
# What counts in the Islands' last fight and what does not: a drum answers a blow with a dead thud, a wheel shows how many
# ropes it still leads to, and the wheel to take is named as a place to go to.
# PLANT --plant-mute -> [a ball that runs into the drum has hit it]
# PLANT --plant-touchy -> [a ball that rolls by has not hit it]
# PLANT --plant-kept -> [each wheel has a hoop for each rope it leads to]
# PLANT --plant-open -> [only a wheel that runs shows its middle]
# PLANT --plant-shut -> [every part of the big wheels opens before the camera]
# PLANT --plant-bright -> [a wheel that takes nobody is dark]
# PLANT --plant-dumb -> [the rope that is to be cut lights up]
# PLANT --plant-aside -> [the hoops hang on the park's own rings]

const T := preload("res://tests/support/t.gd")
const Winch := preload("res://src/combat/island_winch.gd")
const Moorings := preload("res://src/combat/island_moorings.gd")
const Islands := preload("res://src/combat/warden_islands.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const Scenery := preload("res://src/presentation/highdraft_scenery.gd")
const Terrain := preload("res://src/world/terrain.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Player := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Events := preload("res://src/core/game_events.gd")

class Park:
	var DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]

class Floor:
	func height(_x: float, _z: float) -> float:
		return 0.0

var t := T.new("isle_reads_test")
var world: Node3D


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	physics_interpolation = false
	world = Node3D.new()
	root.add_child(world)
	var deck := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	plate.shape.size = Vector3(4000, 2, 4000)
	deck.add_child(plate)
	deck.position.y = -1.0
	world.add_child(deck)
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _drum(hz)
	Engine.physics_ticks_per_second = rate
	_calls()
	_wheels()
	_wheel_houses()
	quit(t.verdict())


# Real balls against the real solid. How often did one of them hit it?
func _drum(hz: int) -> void:
	var winch := Winch.new()
	winch.build(null)
	world.add_child(winch)
	winch.position = Vector3.UP * Winch.MIDDLE_M
	var events := Events.new()
	world.add_child(events)
	var ball := Player.new()
	world.add_child(ball)
	ball.source = Intent.Scripted.new()
	ball.setup(Tuning.new(), events, Vector3(60, 1, 0))
	for row: Array in [["runs into the drum", Vector3(0, 0, 30), Vector3.FORWARD * 20.0, true], ["comes from the side", Vector3(-32, 0, 1), Vector3.RIGHT * 14.0, true],
			["rolls by", Vector3(18.0, 0, 30), Vector3.FORWARD * 20.0, false], ["stands beside it", Vector3(0, 0, 16), Vector3.ZERO, false],
			["lands beside it", Vector3(17.0, 9, 0), Vector3.ZERO, false]]:
		ball.reset_to(row[1] + Vector3.UP * Tuning.RADIUS * 1.05, row[2])
		await physics_frame
		var before: Vector3 = ball.state.velocity
		var met := 0
		for tick in 2 * hz:
			await physics_frame
			var now: Vector3 = ball.state.velocity
			met += int(winch.was_hit(ball.shown_position(), before, now))
			before = now
		if T.plant_active("--plant-mute"):
			met = 0
		if T.plant_active("--plant-touchy"):
			met += 1
		t.check("a ball that %s has %s hit it (%d Hz)" % [row[0], "" if row[3] else "not", hz], (met > 0) == row[3], "%d times" % met)
	ball.free()
	events.free()
	winch.free()


# The big wheels by the park's cables, on the park's own ground: how high a deck lies decides where one stands. The two
# starting rings have covered wheels of their own, and smash_groups_test sees to those.
func _wheel_houses() -> void:
	var stood := Node3D.new()
	root.add_child(stood)
	var land = Terrain.new(Park.new())
	land.build(stood)
	var map = land.maps[0]
	for wheel: Dictionary in Islands.WHEELS:
		var foot := Vector2(wheel.mouth.x, wheel.mouth.z)
		t.check("a covered wheel of the park's own stands by the starting ring (%s)" % wheel.first, map.park["smash_rows"].any(func(row: Dictionary) -> bool:
			return row.has("wheel") and foot.distance_to(Vector2(row["wheel"][0], row["wheel"][1])) < 40.0))
	var wheels := Scenery.build_park(stood, map, null, land.ground_callable(1)).find_child("HdBullwheels", true, false)
	if t.check("big wheels stand by the other cables", wheels != null and wheels.get_child_count() > 0):
		var looked := 0
		var shut: Array[String] = []
		for view: MultiMeshInstance3D in wheels.get_children():
			for s in view.multimesh.mesh.get_surface_count():
				var look: Material = view.material_override if view.material_override != null else view.multimesh.mesh.surface_get_material(s)
				looked += 1
				if T.plant_active("--plant-shut") and s == 0:
					look = StandardMaterial3D.new()
				if not (look is ShaderMaterial and "chase_cut(" in look.shader.code):
					shut.append("%s %d" % [view.name, s])
		t.check("every part of the big wheels opens before the camera", looked >= 5 and shut.is_empty(), "%d looked at, shut: %s" % [looked, shut])
	stood.free()


func _middle_of(ropes: Node, mouth: Vector3) -> MeshInstance3D:
	for view: MeshInstance3D in ropes.find_children("RingMiddle*", "MeshInstance3D", true, false):
		if view.global_position.distance_to(mouth) < 0.01:
			return view
	return null


# Light runs up the one rope that is to be cut, from the first second, and never up another or up one that is gone.
func _calls() -> void:
	var ropes := Moorings.new()
	world.add_child(ropes)
	ropes.build(Floor.new(), Islands.FEET, Islands.TOPS)
	var lit := func(index: int) -> bool:
		var cords = ropes.get_node("Braid%d/Cords" % (index + 1))
		return cords.call_light().z > 0.5 and not T.plant_active("--plant-dumb")
	for called in [1, 2, -1]:
		ropes.call_rope(called)
		var seen := [false, false, false]
		for k in 10:
			ropes.advance(0.1)
			for i in 3:
				seen[i] = seen[i] or lit.call(i)
		t.eq("the rope that is to be cut lights up within a second, and no other (%d)" % called, seen, [called == 0, called == 1, called == 2])
	ropes.call_rope(1)
	ropes.part_braid(1, Islands.slice_at(1, 90.0), Vector3.RIGHT)
	for k in 10:
		ropes.advance(0.1)
	t.check("a rope that is gone calls nobody", ropes.get_node("Braid2/Cords").call_light() == Vector3.ZERO)
	ropes.free()


func _wheels() -> void:
	var machines := Contraptions.new()
	root.add_child(machines)
	machines.setup(ParkMap.new("res://src/world/park/park_islands.json"),
			func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, 46.0 + lift, z), 24.0, 26.0)
	var driver := Islands.new()
	var ropes := Moorings.new()
	world.add_child(ropes)
	ropes.build(Floor.new(), Islands.FEET, Islands.TOPS)
	ropes.hang_hoops(Islands.WHEELS)
	for wheel: Dictionary in Islands.WHEELS:
		var ring := machines.find_child(wheel.first + "_ShackleRing", true, false) as Node3D
		var mouth: Vector3 = wheel.mouth + (Vector3.RIGHT * 3.0 if T.plant_active("--plant-aside") else Vector3.ZERO)
		var turned := absf(ring.global_basis.z.normalized().dot(wheel.way.normalized()))
		t.check("the hoops hang on the park's own rings (%s)" % wheel.first, ring.global_position.distance_to(mouth) < 0.01 and turned > 0.999, "%.4f" % turned)
	for cut in [-1, 2, 1, 0]:
		if cut >= 0:
			driver.gone[cut] = true
			ropes.part_braid(cut, Islands.slice_at(cut, 90.0), Vector3.RIGHT)
		driver.run_cables(machines)
		for k in 20:
			ropes.advance(0.1)
		if driver.cuts() == Islands.FEET.size():
			break
		for wheel: Dictionary in Islands.WHEELS:
			var left: int = wheel.ropes.filter(func(i: int) -> bool: return not driver.gone[i]).size()
			var seen: int = wheel.ropes.filter(func(i: int) -> bool: return (ropes.get_node("Hoop%d" % (i + 1)) as Node3D).visible).size()
			if T.plant_active("--plant-kept"):
				seen = wheel.ropes.size()
			t.eq("each wheel has a hoop for each rope it leads to (%s, %s gone)" % [wheel.first, driver.gone], seen, left)
			var middle: MeshInstance3D = _middle_of(ropes, wheel.mouth)
			t.check("only a wheel that runs shows its middle (%s, %s gone)" % [wheel.first, driver.gone],
					middle.visible == (left > 0 or T.plant_active("--plant-open")))
			t.check("it faces the side a ball comes from (%s)" % wheel.first, middle.global_basis.z.dot(wheel.way) < 0.0)
			var ring := machines.find_child(wheel.first + "_ShackleRing", true, false) as Node3D
			var over: Material = (ring.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).material_overlay
			var laid: String = over.shader.resource_path.get_file() if over is ShaderMaterial else ""
			if T.plant_active("--plant-bright") and laid.begins_with("ring_dark"):
				laid = ""
			t.check("a wheel that takes nobody is dark, one that runs is lit (%s, %s gone)" % [wheel.first, driver.gone],
					laid == ("ring_beckon.gdshader" if left > 0 else "ring_dark.gdshader"), laid)
	machines.free()
	ropes.free()

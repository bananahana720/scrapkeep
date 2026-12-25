# smoke: fixed-fps=90 timeout=600s
extends "res://tests/island_moorings_test.gd"

# The eye of each rope sits on the rock, holding or cut, whichever way the mountain leans, at rest and while it rocks.
# All six orders the ropes can be cut in, each with real cuts and hits. And the drawn rope stays where the fight has it.
# PLANT --plant-fixed -> [every eye that holds stays on the rock] [every cut one too] [the rope ends in its eye]
# PLANT --plant-off-rock -> [the eyes sit on the real rock]
const ISLE := preload("res://assets/models/park/landmark_sky_island.glb")
const HZ := 90
const ALL_ORDERS := [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
const NEAR_M := 0.5
# The rope is 11 m thick from its middle. So far beside the line it is cut at may it be drawn, at the height of most cuts.
const CUT_AT_Y := 90.0
const BESIDE_M := 3.0


# Reads after everything else has moved in this frame.
class Watch extends Node:
	var island: Node3D
	var rest: Transform3D
	var driver
	var holding := 0.0
	var cut := 0.0
	var loose := 0.0
	var beside := 0.0
	var frames := 0

	func _init() -> void:
		process_priority = 1000

	func _process(_delta: float) -> void:
		var view = driver.view() if driver != null else null
		if not is_instance_valid(view) or not view.get_node("Braid1").visible:
			return
		frames += 1
		for i in 3:
			var place: Vector3 = island.global_transform * (rest.affine_inverse() * Islands.HOLDS[i])
			var off: float = view.eye_plate(i).distance_to(place)
			if driver.gone[i]:
				cut = maxf(cut, off)
				continue
			holding = maxf(holding, off)
			var paint: ShaderMaterial = view.get_node("Braid%d/Cords" % (i + 1)).material_override
			var head: Vector3 = paint.get_shader_parameter("head")
			var foot: Vector3 = paint.get_shader_parameter("foot")
			var pulled: Vector3 = paint.get_shader_parameter("carried")
			loose = maxf(loose, (head + pulled).distance_to(view.eye_foot(i)))
			beside = maxf(beside, pulled.length() * pow((CUT_AT_Y - foot.y) / (head.y - foot.y), 3.0))


func _run() -> void:
	t.suite = "isle_eyes_test"
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	Engine.physics_ticks_per_second = HZ
	_on_the_rock()
	for order: Array in ALL_ORDERS:
		await _order(order)
	Engine.physics_ticks_per_second = rate
	t.eq("nothing went wrong on the way", _log.errors, [] as Array[String])
	OS.remove_logger(_log)
	quit(t.verdict())


func _on_the_rock() -> void:
	var isle := ISLE.instantiate() as Node3D
	var rock := isle.find_child("landmark_sky_island", true, false) as MeshInstance3D
	var faces := rock.mesh.get_faces()
	for i in 3:
		var at: Vector3 = Islands.HOLDS[i] - Vector3(0, 200, 520)
		if T.plant_active("--plant-off-rock"):
			at *= 1.3
		var near := INF
		for k in range(0, faces.size(), 3):
			var flat := Plane(faces[k], faces[k + 1], faces[k + 2])
			# Only a face whose plane is this near can be as near itself.
			if absf(flat.distance_to(at)) > NEAR_M:
				continue
			var on := flat.project(at)
			if Geometry3D.ray_intersects_triangle(on + flat.normal, -flat.normal, faces[k], faces[k + 1], faces[k + 2]) != null:
				near = minf(near, on.distance_to(at))
			for e in 3:
				near = minf(near, Geometry3D.get_closest_point_to_segment(at, faces[k + e], faces[k + (e + 1) % 3]).distance_to(at))
		t.check("the eyes sit on the real rock (rope %d)" % (i + 1), near < NEAR_M, "%.2f m" % near)
	isle.free()


func _order(order: Array) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var island := Node3D.new()
	island.position = Vector3(0, 200, 520)
	world.add_child(island)
	var rig = IsleRig.attach(island, _tip_shape())
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(500, 2, 500)
	shape.shape = box
	deck.add_child(shape)
	world.add_child(deck)
	deck.position = Vector3(0, 45, 520)
	var events := Events.new()
	var player := Player.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(Tuning.new(), events, Vector3(0, 47, 450))
	player.kit.open_sky = true
	var hand := Warden.new()
	world.add_child(hand)
	hand.setup(player, Bowl.new(), world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	hand.fleet = Fleet.new()
	hand.fleet.ctx.flow = Flow.new()
	var game := Game.new()
	world.add_child(game)
	hand.fleet.ctx.root = game
	await physics_frame
	await physics_frame
	var watch := Watch.new()
	watch.island = island
	watch.rest = rig.rest
	watch.driver = hand.mount_driver
	world.add_child(watch)
	if T.plant_active("--plant-fixed"):
		hand.mount_driver.view().set_process(false)
	for n in 3:
		await _cut(order[n], n, player, hand, hand.mount_driver, rig, HZ)
		# Until it has rocked itself out, or nearly.
		if n < 2:
			for tick in HZ * 3:
				await physics_frame
	var what := " (order %s)" % str(order.map(func(i: int) -> int: return i + 1))
	t.check("every eye that holds stays on the rock" + what, watch.frames > 100 and watch.holding < NEAR_M, "%.2f m, %d frames" % [watch.holding, watch.frames])
	t.check("every cut one too" + what, watch.cut < NEAR_M, "%.2f m" % watch.cut)
	t.check("the rope ends in its eye" + what, watch.loose < NEAR_M, "%.2f m" % watch.loose)
	t.check("the drawn rope stays where it is cut" + what, watch.beside < BESIDE_M, "%.1f m beside" % watch.beside)
	hand.fleet.ctx.flow.free()
	hand.fleet.heard.free()
	world.free()

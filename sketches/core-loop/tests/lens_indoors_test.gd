extends SceneTree

# A building that hides the ball because the lens stands in it or behind it is not drawn. Anything else is.
# PLANT --plant-always-drawn -> [lens in a house, ball before it: the house is not drawn]
# PLANT --plant-no-wait -> [60 Hz: a lens along the wall does not make the house flicker]
# PLANT --plant-full-frame -> [lens in a derrick: the derrick stays]
# PLANT --plant-loose-picture -> [lens behind a crate, ball before it: the crate is not drawn]
# PLANT --plant-no-roof -> [a ball under the house's own roof keeps the house]
const T := preload("res://tests/support/t.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const Indoors := preload("res://src/presentation/lens_indoors.gd")
const RATES := [60, 90, 120]

var t := T.new("lens_indoors_test")
var world := Node3D.new()
var space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(world)
	# A house of 10 m with walls of 1 m, as a block with a room in it, and a sign without a shadow on its wall.
	var house := Node3D.new()
	world.add_child(house)
	var walls: Array = [[Vector3(10, 8, 1), Vector3(0, 4, 4.5)], [Vector3(10, 8, 1), Vector3(0, 4, -4.5)],
		[Vector3(1, 8, 8), Vector3(4.5, 4, 0)], [Vector3(1, 8, 8), Vector3(-4.5, 4, 0)]]
	if not T.plant_active("--plant-no-roof"):
		walls.append([Vector3(10, 1, 10), Vector3(0, 8.5, 0)])
	for wall: Array in walls:
		_solid(house, wall[0], wall[1])
	var sign := MeshInstance3D.new()
	sign.mesh = BoxMesh.new()
	sign.position = Vector3(0, 5, 5.2)
	sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	house.add_child(sign)
	# A derrick: four legs and a ring of beams.
	var derrick := Node3D.new()
	derrick.position = Vector3(100, 0, 0)
	world.add_child(derrick)
	for x: float in [-5.0, 5.0]:
		for z: float in [-5.0, 5.0]:
			_solid(derrick, Vector3(0.6, 14, 0.6), Vector3(x, 7, z))
		_solid(derrick, Vector3(0.6, 0.6, 10), Vector3(x, 12, 0))
	if T.plant_active("--plant-full-frame"):
		_solid(derrick, Vector3(10, 14, 10), Vector3(0, 7, 0))
	# A thin slab, and a block without a room.
	var slab := _solid(world, Vector3(14, 12, 3), Vector3(200, 6, 0))
	var block := _solid(world, Vector3(12, 12, 12), Vector3(300, 6, 0))
	# A crate as the parks have them: its picture hangs beside what is solid of it.
	var crate := MeshInstance3D.new()
	crate.mesh = BoxMesh.new()
	crate.mesh.size = Vector3(5, 3, 4)
	var crates := Destructibles.new()
	world.add_child(crates)
	crates.build([{"id": "crate", "tier": 2, "at": [400, 1.5, 0], "size": [5, 3, 4], "visual": crate}], null)
	crates.finish_build()
	var crate_body := crates.body_of("crate")
	var hung: Variant = crate_body.get_meta("picture", null)
	crate_body.remove_meta("picture")
	await physics_frame
	await physics_frame
	space = world.get_world_3d().direct_space_state

	var indoors := Indoors.new()
	var inside := Vector3(0, 1.5, 0.5)
	var before := Vector3(0, 1, 6.3)
	_look(indoors, inside, before)
	t.check("lens in a house, ball before it: the house is not drawn", indoors.building() == house and _drawn(house) == 0, "%d pieces drawn" % _drawn(house))
	t.check("its shadow stays, and what had none gets none", _shadows(house) == walls.size() and sign.layers == 0, str(_shadows(house)))
	t.check("it stays solid", _blocked(before, Vector3(0, 1, 0)))
	for tick in 12:
		_look(indoors, Vector3(0, 2, 13), before)
	t.check("the lens in the open again: the house is as it was", indoors.building() == null and _drawn(house) == walls.size() + 1 and sign.layers == 1
		and sign.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%d pieces drawn" % _drawn(house))
	_look(indoors, Vector3(0, 1.5, -3.5), Vector3(0, 1, 0.5))
	t.check("a ball in the house's room keeps the house", indoors.building() == null)
	_look(indoors, Vector3(0, 1.5, -8.0), Vector3(0, 1, 0.5))
	t.check("a ball under the house's own roof keeps the house", indoors.building() == null)
	_look(indoors, Vector3(100, 2, 0), Vector3(100, 1, 6.8))
	_look(indoors, Vector3(105.2, 2, -1), Vector3(105, 1, 6.8))
	t.check("lens in a derrick: the derrick stays", indoors.building() == null)
	_look(indoors, Vector3(200, 1.5, -3.8), Vector3(200, 1, 2.8))
	t.check("lens behind a slab, ball before it: the slab is not drawn", indoors.building() == slab)
	_look(indoors, Vector3(300, 1.5, 0.7), Vector3(300, 1, 7.3))
	t.check("lens in a solid block: the block is not drawn, the slab is again", indoors.building() == block and _drawn(slab) == 1)
	# The first look comes before its picture is there.
	_look(indoors, Vector3(400, 1.5, -3.5), Vector3(400, 1, 3.3))
	var early := indoors.building()
	if not T.plant_active("--plant-loose-picture"):
		crate_body.set_meta("picture", hung)
	_look(indoors, Vector3(400, 1.5, -3.5), Vector3(400, 1, 3.3))
	t.check("lens behind a crate, ball before it: the crate is not drawn", early != crate and indoors.building() == crate and crate.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	indoors.show_all()
	t.check("all is drawn again when the game leaves the park", indoors.building() == null and crate.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and _drawn(world) - _drawn(crates) == walls.size() + 1 + _drawn(derrick) + 2)

	# The lens glides along the inside of a wall and is in and out of it from picture to picture.
	for hz: int in RATES:
		var changes := 0
		var was: Node3D = null
		for tick in hz:
			indoors.update(space, inside if tick % 2 == 0 else Vector3(0, 2, 13), before, 1.0 if T.plant_active("--plant-no-wait") else 1.0 / hz)
			changes += int(indoors.building() != was)
			was = indoors.building()
		indoors.show_all()
		t.check("%d Hz: a lens along the wall does not make the house flicker" % hz, changes == 1, "%d changes" % changes)

	_look(indoors, inside, before)
	house.free()
	_look(indoors, inside, before)
	t.check("a house that is torn down meanwhile leaves nothing behind", indoors.building() == null)
	quit(t.verdict())


func _look(indoors: Indoors, eye: Vector3, ball: Vector3) -> void:
	if not T.plant_active("--plant-always-drawn"):
		indoors.update(space, eye, ball, 1.0 / RATES[0])
		if indoors.building() == null:
			for tick in 12:
				indoors.update(space, eye, ball, 1.0 / RATES[0])


func _solid(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var piece := CollisionShape3D.new()
	piece.shape = BoxShape3D.new()
	piece.shape.size = size
	body.add_child(piece)
	var view := MeshInstance3D.new()
	view.mesh = BoxMesh.new()
	view.mesh.size = size
	body.add_child(view)
	body.position = at
	parent.add_child(body)
	return body


func _drawn(node: Node3D) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).filter(func(view: MeshInstance3D) -> bool:
		return view.layers != 0 and view.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY).size()


func _shadows(node: Node3D) -> int:
	return node.find_children("*", "MeshInstance3D", true, false).filter(func(view: MeshInstance3D) -> bool:
		return view.layers != 0 and view.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).size()


func _blocked(from: Vector3, to: Vector3) -> bool:
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty()

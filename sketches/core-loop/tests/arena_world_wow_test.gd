extends SceneTree

const T := preload("res://tests/support/t.gd")
const Lighting := preload("res://tests/support/lighting_harness.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")

var t := T.new("arena_world_wow_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = await Lighting.boot(self)
	Harness.enter_world(game, 1)
	var ramps := game.find_child("RivetedRampChevrons", true, false) as MultiMeshInstance3D
	t.check("both ramp faces share a batch", ramps != null and ramps.multimesh.instance_count == 2 and ramps.multimesh.mesh is ArrayMesh)
	Harness.enter_world(game, 2)
	var waking = Harness.module(game, 2)
	var deck := waking.pad.get_node("PadDeckMesh") as MeshInstance3D
	var ceiling := false
	var faces := deck.mesh.get_faces()
	for i in range(0, faces.size(), 3):
		if Plane(faces[i], faces[i + 1], faces[i + 2]).normal.y < -0.99:
			ceiling = true
	t.check("the shaft is open from below", not ceiling and deck.mesh is ArrayMesh)
	var dress = waking.find_child("ArenaWakingDress", true, false)
	waking.jump_to_phase(4)
	await physics_frame
	await physics_frame
	t.eq("pit has its own lighting phase", dress.phase_visual_state().phase, 4)
	Harness.enter_world(game, 3)
	var mind = Harness.module(game, 3)
	var mesas := mind.pad.find_child("DistantMesas", true, false) as MultiMeshInstance3D
	t.check("stepped horizon surrounds summit", mesas != null and mesas.multimesh.instance_count == 7 and mesas.multimesh.mesh.get_aabb().size.y > 75.0)
	var islands: Array = mind.pad.find_children("WindIsland*", "MeshInstance3D", true, false)
	t.eq("three turbine pads", islands.size(), 3)
	for pad in islands:
		t.check("treads on " + pad.name, pad.find_children("*", "MeshInstance3D", true, false).any(func(v): return v.is_visible_in_tree() and v.mesh is ArrayMesh and v.mesh.get_aabb().size.y < 0.2))
	game.free()
	quit(t.verdict())

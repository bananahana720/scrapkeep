extends SceneTree

const T := preload("res://tests/support/t.gd")
const Lighting := preload("res://tests/support/lighting_harness.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Mind := preload("res://src/boss/mind.gd")
const MindRoom := preload("res://src/boss/mind_room.gd")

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
	var land = mind.pad.find_child("FarLand", true, false)
	if land != null:
		land.finish()  # without a park behind it the arena's own distance is still loading here
	t.check("the sea of cloud and its pillars go on behind the summit", land != null and land.is_visible_in_tree()
		and land.global_position.is_zero_approx() and land.find_child("CloudSea", true, false) != null)
	var towers := land.find_child("Towers", true, false) as MeshInstance3D if land != null else null
	t.check("dead clock towers stand out there with their lights on", towers != null and towers.visible
		and is_equal_approx(towers.material_override.get_shader_parameter("lights"), 1.0))
	await _heights(mind)
	game.free()
	quit(t.verdict())


# What gives the player height in the Mind's hall: its wall curves up all round, and four ramps rise in the phase whose
# gloves cover the sides, so that the way in is over the top.
func _heights(mind) -> void:
	var room = mind.room
	var hub: Vector3 = mind.pad.global_position
	var floor_up: float = room.surface(hub.x + 17.0, hub.z)
	var lowest := INF
	for k in 12:
		var at := hub + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 12.0) * (MindRoom.rim_r() - 0.1)
		lowest = minf(lowest, room.surface(at.x, at.z) - floor_up)
	t.check("the wall of the hall curves up all round", lowest > 5.0, "%.1f m" % lowest)
	var ramps: Array = room.find_children("Kicker*", "StaticBody3D", false, false)
	t.eq("four kick ramps", ramps.size(), 4)
	t.check("they lie under the floor at first", ramps.all(func(ramp): return not ramp.visible and ramp.collision_layer == 0))
	mind.jump_to_phase(2)
	mind.ctx.player.reset_to(mind.drop_point(hub.x, hub.z + 30.0, mind.ctx.player.tuning.RADIUS))
	for i in ceili((Mind.PLATE_SECONDS + MindRoom.KICK_SECONDS + 0.2) * Engine.physics_ticks_per_second):
		await physics_frame
	for ramp in ramps:
		var lip: Vector3 = ramp.to_global(Vector3(MindRoom.KICK_IN + 0.2, 0.0, 0.0))
		t.check(ramp.name + " stands, solid, a ball's height and more", ramp.is_visible_in_tree() and ramp.collision_layer == 1
			and room.surface(lip.x, lip.z) - floor_up > 2.0, "%.1f m" % (room.surface(lip.x, lip.z) - floor_up))
		t.check("arrows on " + ramp.name, ramp.find_children("*", "MeshInstance3D", true, false).size() == 2)

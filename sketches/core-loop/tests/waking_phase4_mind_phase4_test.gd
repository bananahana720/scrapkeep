extends SceneTree

const SimClock := preload("res://src/core/sim_clock.gd")
const Util := preload("res://tools/alpha_gate/probe_util.gd")
const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Guard := preload("res://src/core/flash_guard.gd")
const T := preload("res://tests/support/t.gd")

var checks := T.new("waking_phase4_mind_phase4_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SimClock.ticks = true
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	game.ctx.calm = true
	game.ctx.spawner = game.combat
	Harness.boot(game)
	var guard := Guard.on
	Harness.enter_world(game, 1)
	await physics_frame
	Guard.on = true
	game.boss.jump_to_phase(4)
	await physics_frame
	var sled = game.boss.scooter
	var plume = sled.get_node_or_null("FurnaceExhaust")
	var sockets = sled.get_node_or_null("BoosterSockets")
	_check_sled(sled)
	checks.check("exhaust meets its nozzle on the chase sled", plume != null and sockets != null
		and plume.mesh is ArrayMesh and sockets.mesh is ArrayMesh
		and plume.get_aabb().intersects(sockets.get_aabb())
		and is_equal_approx(plume.material_override.emission_energy_multiplier, Guard.emit(2.6)))
	game.boss.exit_arena()
	await physics_frame
	Harness.enter_world(game, 2)
	await physics_frame
	var waking = Harness.module(game, 2)
	for phase in [1, 4]:
		waking.jump_to_phase(phase)
		await physics_frame
		await physics_frame
		checks.check("floor %d: the sorter is the only body, the old drill is nowhere" % phase,
			game.find_child("WakingKit", true, false) == null and game.find_child("WakingBase", true, false) == null
			and waking.find_child("HelpArrow", true, false) != null)
		checks.check("floor %d: nothing of the stand-in enemy shows" % phase,
			waking.warden.find_children("*", "MeshInstance3D", true, false).all(func(view): return not view.is_visible_in_tree()))
	waking.exit_arena()
	await physics_frame
	Harness.enter_world(game, 3)
	await physics_frame
	var clockwork = game.find_child("MindDress", true, false)
	var mind = clockwork.get_parent()
	mind.set_physics_process(false)
	var outer = clockwork.find_child("EscapeWheel0", true, false)
	var inner = clockwork.find_child("EscapeWheel1", true, false)
	var start: float = outer.scale.x
	mind.phase = 4
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	checks.check("the fourth phase opens the astrolabe", outer.scale.x > start * 1.12)
	var left: float = outer.rotation.y
	var right: float = inner.rotation.y
	await physics_frame
	checks.check("the two wheels turn against each other",
		angle_difference(left, outer.rotation.y) * angle_difference(right, inner.rotation.y) < 0.0)
	mind.exit_arena()
	Guard.on = guard
	game.queue_free()
	await process_frame
	await process_frame
	SimClock.reset_for_tests()
	quit(checks.verdict())


func _check_sled(sled: Node3D) -> void:
	var loose := {}
	for part in sled.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree() and part.layers != 0 and part.mesh != null:
			checks.check("%s uses authored geometry" % part.name, part.mesh is ArrayMesh)
			loose[part.name] = Util.world_aabb_of_mesh(part)
	# The painted scooter he rides now. The old sled's own body stays hidden under it.
	checks.check("the scooter shows its body", loose.has("Body"), str(loose.keys()))
	if not loose.has("Body"):
		return
	var connected := [loose.Body]
	loose.erase("Body")
	while not connected.is_empty():
		var box: AABB = connected.pop_back()
		for part in loose.keys():
			if Util.aabb_min_gap(box, loose[part]) <= 0.28:
				connected.append(loose[part])
				loose.erase(part)
	checks.check("the rider and boosters stay attached to the sled", loose.is_empty(), str(loose.keys()))

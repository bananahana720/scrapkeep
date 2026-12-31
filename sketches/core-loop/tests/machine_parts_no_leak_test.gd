extends SceneTree
# Verifies that taking off crew machine parts never leaves orphan nodes behind:
# - drill_crew popping Part_Shield hands the returned node to the world it flies in.
# - EnemyMotion.fling_parts() frees unparented nodes when parent is null or a row has no mesh.
# Run before the fix (or with --plant-leak-shield / --plant-leak-fling) to confirm failure.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("machine_parts_no_leak_test")


func _initialize() -> void:
	_run.call_deferred()


# What the start of a run still has to clear away is gone once the count stood still for half a second.
func _steady_orphans() -> void:
	var last := -1
	var still := 0
	for i in 900:
		await physics_frame
		var count := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		still = still + 1 if count == last else 0
		last = count
		if still >= 45:
			return


func _run() -> void:
	EnemyClips.headless = true
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.run.set_max_hp(99999.0)
	for i in 3:
		await physics_frame
	for e in get_nodes_in_group("enemy"):
		e.free()
	await _steady_orphans()

	_t.check("the loose nodes of the game's start come to rest", await _loose_nodes_rest())

	# 1. drill_crew popping Part_Shield via on_struck(..., {"full": true})
	var orphans_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var drill = game.combat.spawn_enemy("drill_crew", game.player.ball_position() + Vector3(14.0, 2.0, 0.0))
	for i in 6:
		await physics_frame
	_t.check("drill_crew has a machine body", drill.machine != null)
	if drill.machine != null:
		var plates_before: int = drill.plates
		drill.on_struck("ram", "", {"full": true})
		await process_frame
		await physics_frame
		var orphans_after_pop := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		_t.check("drill_crew shield actually popped", plates_before == 1 and drill.plates == 0, "before=%d after=%d" % [plates_before, drill.plates])
		_t.eq("drill_crew Part_Shield pop leaves 0 orphan nodes", orphans_after_pop - orphans_before, 0)
	drill.free()
	await physics_frame

	# 2. boom_tender pop_float_at (only exercises take_off once boom_tender uses MachineBody)
	var boom_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var boom = game.combat.spawn_enemy("boom_tender", game.player.ball_position() + Vector3(18.0, 2.0, 0.0))
	for i in 6:
		await physics_frame
	if boom.machine != null:
		boom.pop_float_at(0, false)
		await process_frame
		await physics_frame
		var boom_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		_t.eq("boom_tender pop_float_at leaves 0 orphan nodes", boom_after - boom_before, 0)
	else:
		_t.check("boom_tender teardown leaves 0 orphan nodes", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - boom_before == 0,
			"delta=%d" % (int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - boom_before))
	boom.free()
	await physics_frame

	# 3. EnemyMotion.fling_parts with null parent and non-mesh row
	var fling_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var mesh_node := MeshInstance3D.new()
	mesh_node.mesh = BoxMesh.new()
	var empty_node := Node3D.new()
	var ret := EnemyMotion.fling_parts([
		{"node": mesh_node, "weight": 1.0, "rolls": false},
		{"node": empty_node, "weight": 1.0, "rolls": false},
	], null, Vector3.RIGHT)
	_t.check("fling_parts returns null with null parent", ret == null)
	var fling_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_t.eq("fling_parts frees unparented nodes on null parent", fling_after - fling_before, 0)
	# Also test empty-mesh node filtered out when parent IS valid
	var valid_before := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var good_mesh := MeshInstance3D.new()
	good_mesh.mesh = BoxMesh.new()
	var bad_node := Node3D.new()
	var holder := Node3D.new()
	root.add_child(holder)
	var ret2 := EnemyMotion.fling_parts([
		{"node": good_mesh, "weight": 1.0, "rolls": false},
		{"node": bad_node, "weight": 1.0, "rolls": false},
	], holder, Vector3.RIGHT)
	_t.check("fling_parts keeps valid mesh when filtering", ret2 != null)
	holder.free()
	await process_frame
	_t.eq("fling_parts frees filtered-out non-mesh rows", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - valid_before, 0)

	# 4. Also verify boom_tender.gd never calls queue_free() on unparented take_off result
	var boom_src := FileAccess.get_file_as_string("res://src/combat/boom_tender.gd")
	_t.check("boom_tender uses free() rather than queue_free() on unparented take_off node",
		not boom_src.contains("loose.queue_free()"), "found loose.queue_free()")

	# 5. Planted fault check: every machine kind calling take_off handles its return value
	var drill_src := FileAccess.get_file_as_string("res://src/combat/drill_crew.gd")
	_t.check("drill_crew captures and frees take_off(Part_Shield)",
		not drill_src.contains("\n\t\t\tmachine.take_off("), "discarded take_off() return value")

	game.free()
	await physics_frame
	EnemyClips.headless = false
	quit(_t.verdict())


# The game's start leaves loose nodes behind and frees some of them later. Counting begins when that is over.
func _loose_nodes_rest() -> bool:
	var last := -1
	var still := 0
	for i in 900:
		var now := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		still = still + 1 if now == last else 0
		last = now
		if still >= 60:
			return true
		await physics_frame
	return false

extends SceneTree
# A machine's paint changes its switches while the machine is built, dressed, hit and at rest again, and
# the renderer stops the game to write a shader for every set of switches nothing else wears. Whatever
# paint a machine of any world wears at those moments has to be one that is kept, and a second machine
# of the same kind may bring no new one. The hook's mark is held to the same.

const Game := preload("res://src/game.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")
const GrappleMark := preload("res://src/presentation/grapple_mark.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("paint_keep_test")
var plant := T.plant_active("--plant-forgotten-paint")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	PaintKeep.reset_for_tests()
	_changes()
	_mark()
	game = Game.new()
	game.test_mode = true
	game.table = "slice"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.ctx.rng.seed = 7
	game.flow.press_start()
	game.flow.choose_class(0)
	for frame in 3:
		await physics_frame
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var kinds := {}
	for world: int in BakeWarm.WORLD_KITS:
		for kit: Script in BakeWarm.WORLD_KITS[world]:
			kinds[BakeWarm.kind_of(kit)] = true
	for kind: String in kinds:
		await _machine(kind)
		var before := PaintKeep.count()
		await _machine(kind)
		t.eq(kind + ": the second one brings no new paint", PaintKeep.count(), before)
	game.queue_free()
	await process_frame
	quit(t.verdict())


func _changes() -> void:
	var paint := StandardMaterial3D.new()
	PaintKeep.hold(paint)
	var other := StandardMaterial3D.new()
	other.albedo_color = Color.RED
	other.roughness = 0.3
	other.render_priority = 3
	t.check("a colour, a value or an order is no new paint", PaintKeep.holds(other))
	other.vertex_color_use_as_albedo = true
	t.check("a switch is", not PaintKeep.holds(other))
	PaintKeep.hold_lit_and_unlit(other)
	other.emission_enabled = true
	t.check("lit and unlit are kept together", PaintKeep.holds(other))


func _mark() -> void:
	var mark := GrappleMark.new()
	mark.hold_paints()
	root.add_child(mark)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var loose := {}
	for ball: Vector3 in [Vector3(0.0, 0.0, -30.0), Vector3(40.0, 0.0, 0.0)]:
		for held in [false, true]:
			mark.seat(Vector3(0.0, 0.0, -30.0), Vector3.BACK)
			mark.step(1.0, true, held, ball, true)
			for view: MeshInstance3D in mark.find_children("*", "MeshInstance3D", true, false):
				if not PaintKeep.holds(view.material_override):
					loose[view.name] = true
	t.eq("the hook's mark wears only kept paint", loose.keys(), [])
	mark.free()
	camera.free()


func _machine(kind: String) -> void:
	var spot: Vector3 = game.ctx.terrain.spawn_point(1)
	var unit: Node3D = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(spot.x + 12.0, spot.z, 1.2))
	unit.set_physics_process(false)
	await process_frame
	if plant:
		PaintKeep.reset_for_tests()
	var loose := {}
	_look(unit, "arrived", loose)
	unit.take_damage(0.01)
	_look(unit, "hit", loose)
	unit.set_physics_process(true)
	for frame in 40:
		await physics_frame
	if is_instance_valid(unit):
		_look(unit, "at rest", loose)
		unit.free()
	t.eq(kind + " wears only kept paint", loose.keys(), [])


func _look(unit: Node3D, when: String, loose: Dictionary) -> void:
	for paint: StandardMaterial3D in unit.owned_materials():
		if not PaintKeep.holds(paint):
			loose[when] = true

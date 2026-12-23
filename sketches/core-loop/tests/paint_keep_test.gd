extends SceneTree
# A machine's paint changes its switches while the machine is built, dressed, hit and at rest again, and
# the renderer stops the game to write a shader for every set of switches nothing else wears. Whatever
# paint a machine of any world wears at those moments has to be one that is kept, and a second machine
# of the same kind may bring no new one. The hook's mark, a steam puff and a falling slab's burst are held
# to the same.

const Game := preload("res://src/game.gd")
const BakeWarm := preload("res://src/presentation/bake_warm.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")
const RubbleFall := preload("res://src/world/events/rubble_fall.gd")
const GrappleMark := preload("res://src/presentation/grapple_mark.gd")
const Contraptions := preload("res://src/world/contraptions.gd")
const T := preload("res://tests/support/t.gd")

const WARM_FRAMES := 6000

var t := T.new("paint_keep_test")
var plant := T.plant_active("--plant-forgotten-paint")
var game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	PaintKeep.reset_for_tests()
	_changes()
	_mark()
	var burst: Shader = await _slab_burst("first")
	t.check("a slab bursts on landing", burst != null)
	t.check("the next slab bursts with the same shader", await _slab_burst("second") == burst)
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
	_puffs()
	# The warm-up keeps paint too, and must not be taken for a machine's.
	var warmer: Node = game.get_node_or_null("BakeWarm")
	for frame in WARM_FRAMES:
		if warmer == null or warmer.is_warmed():
			break
		await process_frame
	t.check("the warm-up is over", warmer == null or warmer.is_warmed())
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
	var cut := StandardMaterial3D.new()
	cut.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	PaintKeep.hold(cut)
	cut.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	t.check("so is one that only some paints have", not PaintKeep.holds(cut))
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


func _slab_burst(id: String) -> Shader:
	var slab := RubbleFall.new()
	slab.configure(id, Vector3.ZERO, 4.0, 1.0, null, null, Callable())
	root.add_child(slab)
	var shader: Shader = null
	for frame in 600:
		await physics_frame
		if not is_instance_valid(slab):
			break
		var burst := slab.get_node_or_null("RubbleImpactBurst") as MeshInstance3D
		if burst != null:
			shader = burst.material_override.shader
	return shader


func _puffs() -> void:
	var works: Array = game.world.contraptions.values().filter(func(one) -> bool: return one != null)
	t.check("a park with steam stands", not works.is_empty())
	var ahead := Contraptions.steam_view()
	var drawn_ahead := ahead.material_override
	ahead.free()
	for one in works:
		var before: Array = one.find_children("*", "MeshInstance3D", false, false)
		one.steam(one.global_position)
		for view: MeshInstance3D in one.find_children("*", "MeshInstance3D", false, false):
			if view not in before:
				t.check("a steam puff wears the paint that was drawn ahead", view.material_override == drawn_ahead)


func _machine(kind: String) -> void:
	var spot: Vector3 = game.ctx.terrain.spawn_point(1)
	var unit: Node3D = game.combat.spawn_enemy(kind, game.ctx.terrain.drop_point(spot.x + 12.0, spot.z, 1.2))
	unit.set_physics_process(false)
	await process_frame
	if plant:
		PaintKeep.reset_for_tests()
	var loose := {}
	var worn := _worn(unit)
	_look(unit, "arrived", loose)
	unit.take_damage(0.01)
	_look(unit, "hit", loose)
	unit.set_physics_process(true)
	for frame in 40:
		await physics_frame
	if is_instance_valid(unit):
		_look(unit, "at rest", loose)
		unit.free()
	for frame in 3:
		await process_frame
	# What outlives the machine keeps its own shader. What went with it needs a kept one.
	for part: String in worn:
		if worn[part].any(func(paint: WeakRef) -> bool: return paint.get_ref() == null):
			loose[part] = true
	t.eq(kind + " wears only kept paint", loose.keys(), [])


# Every paint on the machine that is not kept, by the part that wears it.
func _worn(unit: Node3D) -> Dictionary:
	var out := {}
	for view: GeometryInstance3D in unit.find_children("*", "GeometryInstance3D", true, false):
		var paints: Array = [view.material_override, view.material_overlay]
		var mesh: Mesh = view.mesh if view is MeshInstance3D else (view.multimesh.mesh if view is MultiMeshInstance3D and view.multimesh != null else null)
		for surface in mesh.get_surface_count() if mesh != null else 0:
			paints.append(mesh.surface_get_material(surface))
			if view is MeshInstance3D:
				paints.append(view.get_surface_override_material(surface))
		for paint: Material in paints:
			if paint is StandardMaterial3D and not PaintKeep.holds(paint):
				out.get_or_add(String(view.name), []).append(weakref(paint))
	return out


func _look(unit: Node3D, when: String, loose: Dictionary) -> void:
	for paint: StandardMaterial3D in unit.owned_materials():
		if not PaintKeep.holds(paint):
			loose[when] = true

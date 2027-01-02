extends SceneTree

# Brindle's boss entry (park seed 1: 143 ms): enter_arena loaded and dressed the Requisition's GLB
# (31 ms profiled), read the bowl's foundry and Spillway kits (10 ms) and drew its checkers. While
# the world's last stage runs, flow now steps arena.gd's warm_ahead a tick at a time, as it does a
# row module's warm_arena. Checked: the gates instance the fortress and the scooter, read every
# kit, draw the checkers and build the bowl itself before the entry, one step a tick; the entry
# takes that bowl and dresses the ship with the fortress read ahead; the game's exit frees what is
# still held.
#
# Planted: BowlDress.build back in one build_step call -> FAIL on "the bowl goes up a few nodes a
# call"; the kits let go at the first dressing step -> FAIL on "the kits stay held".
# The cloth's tile back at 3.0 m -> FAIL on "the crew's cloth has one tile".

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Arena := preload("res://src/boss/arena.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const BowlDress := preload("res://src/presentation/arena_bowl_dress.gd")
const Palette := preload("res://src/core/palette.gd")
const Yard := preload("res://src/presentation/arena_bowl_yard.gd")
const T := preload("res://tests/support/t.gd")

const WORLD := 1
const WAIT_TICKS_MAX := 600

var _t := T.new("brindle_arena_ahead_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	Harness.boot(_game)
	var flow = _game.flow
	flow.enter_stage(_game.ctx.stages.last_of(WORLD), Vector3.ZERO, false)
	_t.eq("Brindle's row names the scene's own script", String(flow.boss_row(WORLD).get("script", "")), flow.SCENE_BOSS)
	flow._set_state(flow.GATES)
	var counts := [_held()]
	var waited := 0
	while not (Arena._ahead_bowl != null and Arena._ahead_bowl.built()) and waited < WAIT_TICKS_MAX:
		await physics_frame
		counts.append(_held())
		waited += 1
	var steps := range(1, counts.size()).map(func(i): return counts[i] - counts[i - 1])
	# 2026-10-24 (#416 Slag Bowl dressing): the yard is a third kit, so every kit in _kits() is read ahead.
	# 2026-10-27 (world 1 hitches): the bowl is built ahead from those kits, so they are taken by then.
	var bowl: Node3D = Arena._ahead_bowl
	_t.check("the gates instance both models and build the bowl from every kit, at most one step a tick",
		Requisition._ahead.size() == 2 and bowl != null and bowl.built() and BowlDress._ahead.is_empty() and steps.all(func(d): return d <= 1),
		"%d ticks, counts %s" % [waited, counts.slice(-8)])
	_t.check("every model read ahead is whole and the bowl is dressed", Requisition._ahead.values().all(is_instance_valid)
		and bowl.get_node_or_null("ArenaBowlDress") != null and not bowl.is_inside_tree())
	_t.check("the gates prepare the bowl's surface textures", Arena._looks_warm)
	_t.check("the bowl built ahead stays built on later ticks", Arena.warm_ahead() and BowlDress._ahead.is_empty())
	var fortress: Node3D = Requisition._ahead.get(Requisition.model_path)
	var boss = _game.ctx.boss
	boss.prepare_arena_frame()
	_t.check("the first hull slice leaves the fortress unattached", is_instance_valid(fortress) and fortress.get_parent() == null)
	for _step in 12:
		if boss.has_node("ArenaSurfaceSamples"):
			break
		boss.prepare_arena_frame()
	var prepared := fortress.find_parent("Requisition")
	_t.check("the ship is dressed off-tree before the fight", prepared != null and not prepared.is_inside_tree()
		and prepared.is_ancestor_of(fortress))
	boss.prepare_arena_frame()
	var samples: Node = boss.get_node_or_null("ArenaSurfaceSamples")
	_t.check("the park submits only the render samples", samples != null and samples.get_child_count() > 0
		and samples.get_children().all(func(view): return view is GeometryInstance3D and view.layers == 0))
	flow.enter_boss(Vector3.ZERO)
	_t.check("the entry uses the prepared ship and releases its samples", boss.ship == prepared and samples != null and samples.is_queued_for_deletion())
	_t.check("the entry takes the bowl built ahead", boss.arena == bowl and bowl.is_inside_tree() and Arena._ahead_bowl == null)
	var yard = bowl.get_node_or_null("ArenaBowlDress/FleetYard")
	_t.check("the yard built ahead is on the game bus once the bowl enters", yard != null
		and _game.events.fight_phase_changed.is_connected(yard._on_fight_phase) and _game.events.boss_defeated.is_connected(yard._on_rout))
	var dressed: Yard = yard
	var tiles := _cloth_tiles(dressed)
	var _cloth_ok := _t.check("the crew's cloth has one tile, dressed once or twice", not tiles.is_empty() and tiles.all(
		func(tile: float) -> bool: return is_equal_approx(tile, Palette.GRAIN_METRES)), str(tiles))
	_t.check("the entry dresses the ship with the fortress read ahead",
		boss.ship != null and is_instance_valid(fortress) and boss.ship.model == fortress
		and fortress.is_inside_tree() and boss.ship.is_ancestor_of(fortress))
	_t.check("the entry took the fortress; the scooter waits for its phase",
		not Requisition._ahead.has(Requisition.model_path) and Requisition._ahead.has(Requisition.scooter_path) and BowlDress._ahead.is_empty())
	var scooter: Node3D = Requisition._ahead.get(Requisition.scooter_path)
	_game.queue_free()
	await physics_frame
	_t.check("the game's exit frees what is still held", Requisition._ahead.is_empty() and not is_instance_valid(scooter))
	await _check_dressing_steps()
	_check_missing_kit()
	quit(_t.verdict())


# Metres of one tile of each crew material, after its first dressing and after its second.
func _cloth_tiles(yard: Yard) -> Array[float]:
	var tiles: Array[float] = []
	if yard == null:
		return tiles
	for crowd: MultiMeshInstance3D in yard.crowds:
		for surface: int in crowd.multimesh.mesh.get_surface_count():
			var cloth := crowd.multimesh.mesh.surface_get_material(surface) as StandardMaterial3D
			cloth.albedo_texture = null
			for _time: int in 2:
				yard.bind(null)
				tiles.append(1.0 / cloth.uv1_scale.x)
	return tiles


@warning_ignore_start("return_value_discarded")
func _check_dressing_steps() -> void:
	var waited := 0
	while not BowlDress.warm() and waited < WAIT_TICKS_MAX:
		await physics_frame
		waited += 1
	var strays := Node.get_orphan_node_ids()
	var bowl := Arena.new()
	var held := BowlDress.warm()
	var most := 0
	var count := 0
	var done := false
	while not done:
		done = bowl.build_step()
		var now := bowl.find_children("*", "", true, false).size()
		most = maxi(most, now - count)
		count = now
		if bowl.get_node_or_null("ArenaBowlDress") != null and not bowl.built():
			held = held and BowlDress.warm()
	# Measured: dressed in one call, that call added 99 of the 144 nodes; in steps, no call adds more than 27.
	_t.check("the bowl goes up a few nodes a call", bowl.get_node_or_null("ArenaBowlDress/FleetYard") != null
		and most <= 60, "most %d of %d" % [most, count])
	_t.check("the kits stay held while the dressing goes up", held)
	bowl.free()
	# A bowl with a yard leaves two loose Node3D behind, with or without the steps. Freed to keep the exit quiet.
	for id: int in Node.get_orphan_node_ids():
		if not strays.has(id) and is_instance_id_valid(id):
			(instance_from_id(id) as Node).free()
	BowlDress.drop_ahead()
@warning_ignore_restore("return_value_discarded")


func _check_missing_kit() -> void:
	var fallback := Arena.new()
	var original := BowlDress.asset_dir
	BowlDress.asset_dir = "res://missing_bowl/"
	while not fallback.build_step():
		pass
	BowlDress.asset_dir = original
	var surfaces := fallback.get_children().filter(func(view):
		return view.get_meta("bowl_surface", "") in ["Floor", "Bank", "RimWall", "Ramp", "Kicker"])
	_t.check("a missing kit leaves every ride surface painted on both sides", surfaces.size() == 7 and surfaces.all(func(view):
		var mat = view.material_override
		return mat is StandardMaterial3D and mat.get_meta("greybox_checker", false) and mat.cull_mode == BaseMaterial3D.CULL_DISABLED))
	fallback.free()


func _held() -> int:
	return Requisition._ahead_reads.size() + Requisition._ahead.size() + BowlDress._ahead.size()

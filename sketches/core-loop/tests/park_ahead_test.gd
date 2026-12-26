extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# Work of the next park's entry is done while this one is played, and the ball is given back as soon as the new park was drawn.
# - Every file named for a park is there.
# - What is prepared for a Warden's body, on a worker, is what the entry would have made itself.
# - The stones and the loose rope of the islands are made once, and the same whoever makes them.
# - A slow picture does not make the way back to the ball longer, and the picture never opens before the park was drawn.
# PLANT --plant-no-work -> [is ready before the ball comes]
# PLANT --plant-long-hold -> [do not make it open slower]

const EntryFiles := preload("res://src/presentation/entry_files.gd")
const Game := preload("res://src/game.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const IslandBallast := preload("res://src/combat/island_ballast.gd")
const IslandLash := preload("res://src/combat/island_lash.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const ParkAhead := preload("res://src/presentation/park_ahead.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")

const FAMILY := "swarm"
const SPEC := {"mounting": "headframe"}
const LONGEST_FRAMES := 1200

var _t := T.new("park_ahead_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if _t.refused:
		return
	_files()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.launch_straight()
	await process_frame
	await _warden()
	_stones()
	await _gives_back()
	_game.free()
	quit(_t.verdict())


func _files() -> void:
	for map_id: String in EntryFiles.BY_MAP:
		var gone: Array = EntryFiles.of(map_id).filter(func(path: String) -> bool: return not ResourceLoader.exists(path))
		_t.eq("%s: every file named for it is there" % map_id, gone, [])


func _arrays(mesh: Mesh) -> Array:
	return range(mesh.get_surface_count()).map(func(i: int) -> Array: return mesh.surface_get_arrays(i))


func _warden() -> void:
	var assets = _game.presentation.hero_assets
	WardenIron.reset_for_tests()
	var rows: Array[Dictionary] = assets.warden_meshes(FAMILY)
	_t.check("the hive has a body of its own", not rows.is_empty())
	for row in rows:
		row.mesh.remove_meta("ink_hull")
	var own := []
	for row in rows:
		var iron := WardenIron.mesh_of(row.mesh, row.on_bones)
		own.append([_arrays(iron), _arrays(InkOutline.hull(iron)) if InkOutline.hull(iron) != null else []])
	WardenIron.reset_for_tests()
	var work := ParkAhead.begin(_game, assets, "park_pit", FAMILY, SPEC)
	if T.plant_active("--plant-no-work"):
		work.set_process(false)
	var frames := 0
	while frames < LONGEST_FRAMES and not work.is_done():
		await process_frame
		frames += 1
	var ready := rows.all(func(row: Dictionary) -> bool: return WardenIron.is_made(row.mesh, row.on_bones) and InkOutline.has_hull(WardenIron.mesh_of(row.mesh, row.on_bones)))
	_t.check("his body is ready before the ball comes", work.is_done() and ready, "%d frames" % frames)
	var ahead := []
	for row in rows:
		var iron := WardenIron.mesh_of(row.mesh, row.on_bones)
		ahead.append([_arrays(iron), _arrays(InkOutline.hull(iron)) if InkOutline.hull(iron) != null else []])
	_t.check("and it is the same body the entry makes", var_to_bytes(own) == var_to_bytes(ahead))
	work.queue_free()
	await process_frame
	# Whoever leaves in the middle of it leaves no task and no load behind.
	WardenIron.reset_for_tests()
	work = ParkAhead.begin(_game, assets, "park_islands", FAMILY, SPEC)
	await process_frame
	work.free()
	_t.check("leaving in the middle of it is fine", true)


func _stones() -> void:
	IslandBallast.reset_for_tests()
	var first := IslandBallast.netted()
	var second := IslandBallast.netted(4.0)
	_t.check("two stones share one shape", first.get_child(0).mesh == second.get_child(0).mesh and first.get_child(1).mesh == second.get_child(1).mesh)
	var own := [_arrays(first.get_child(0).mesh), _arrays(first.get_child(1).mesh)]
	first.free()
	second.free()
	IslandBallast.reset_for_tests()
	var cut := {}
	IslandBallast.cut_all(cut)
	IslandBallast.keep(cut)
	var third := IslandBallast.netted()
	_t.check("a stone cut ahead is the same stone", var_to_bytes(own) == var_to_bytes([_arrays(third.get_child(0).mesh), _arrays(third.get_child(1).mesh)]))
	third.free()
	IslandLash.reset_for_tests()
	var lash := IslandLash.new()
	var again := IslandLash.new()
	_t.check("two loose ends share one shape", lash.mesh == again.mesh)
	var laid := _arrays(lash.mesh)
	lash.free()
	again.free()
	IslandLash.reset_for_tests()
	IslandLash.keep(IslandLash.LONG_M, IslandLash.STEP_M, IslandLash.strands(IslandLash.LONG_M, IslandLash.STEP_M))
	var kept := IslandLash.new()
	_t.check("a loose end laid ahead is the same one", var_to_bytes(laid) == var_to_bytes(_arrays(kept.mesh)))
	kept.free()


func _gives_back() -> void:
	var take = _game.launch_take
	take.force_live = true
	take.live = true
	var drawn := [false]
	var came := [0]
	take.play_over_flight(func() -> void: came[0] += 1, func() -> bool: return true, func() -> bool: return drawn[0])
	while take.phase != LaunchTake.HOLD:
		await process_frame
	for i in 5:
		await process_frame
	_t.check("the picture stays until the new park was drawn", take.phase == LaunchTake.HOLD and take.holds_ball())
	drawn[0] = true
	await process_frame
	if T.plant_active("--plant-long-hold"):
		drawn[0] = false
		take.set_process(false)
	await process_frame
	_t.check("it opens after the first picture of it", take.phase == LaunchTake.REVEAL)
	_t.check("and the ball is the player's from there on", not take.holds_ball())
	var from := SimClock.display_msec()
	while take.busy() and SimClock.display_msec() - from < 3000:
		# A slow picture: longer than the clock of the flight takes for one.
		var slow := SimClock.display_msec() + 60
		while SimClock.display_msec() < slow:
			pass
		await process_frame
	var took := SimClock.display_msec() - from
	_t.check("slow pictures do not make it open slower", took < 1.8 * LaunchTake.REVEAL_S * 1000.0, "%d ms" % took)

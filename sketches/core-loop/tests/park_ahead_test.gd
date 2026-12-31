extends SceneTree
# guards: src/presentation/far_land.gd _spread_sea bring_ahead _unpack_ahead
# smoke: fixed-fps=60 timeout=300s
# Work of the next park's entry is done while this one is played, and the ball is given back as soon as the new park was drawn.
# - Every file named for a park is there.
# - What is prepared for a Warden's body, on a worker, is what the entry would have made itself.
# - It reads his meshes only under a picture, dresses only who wears a body, and goes on after a lost fight.
# - The stones and the loose rope of the islands are made once, and the same whoever makes them.
# - A slow picture does not make the way back to the ball longer, and the picture never opens before the park was drawn.
# - Before a park of another world the next world's scenery is named too.
# PLANT --plant-unread-scenery -> [park_flume: the next world's scenery is read while it is played], [park_sinkhole: the next world's scenery is read while it is played]
# PLANT --plant-no-work -> [park_pit: his body is ready before the ball comes], [park_sinkhole: his body is ready before the ball comes]
# PLANT --plant-read-in-fight -> [park_pit: his meshes are not read back while the player sees the park]
# PLANT --plant-long-hold -> [slow pictures do not make it open slower]

const ParkAssets := preload("res://src/presentation/park_assets.gd")
const Game := preload("res://src/game.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const IslandBallast := preload("res://src/combat/island_ballast.gd")
const IslandLash := preload("res://src/combat/island_lash.gd")
const LaunchTake := preload("res://src/presentation/launch_take.gd")
const ParkAhead := preload("res://src/presentation/park_ahead.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const Worlds := preload("res://src/core/worlds.gd")
const T := preload("res://tests/support/t.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")

const FAMILY := "swarm"
const SPEC := {"mounting": "headframe"}
# The other coat: zinc, and the park whose Warden wears it.
const ZINC_SPEC := {"mounting": "sinkhole", "variant": WardenIron.ZINC}
const LONGEST_FRAMES := 1200
const NEAR := 0.002


class ScriptErrors extends Logger:
	var _lock := Mutex.new()
	var _seen: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			_lock.lock()
			_seen.append("%s:%d %s" % [file, line, rationale if rationale != "" else code])
			_lock.unlock()

	func seen() -> Array[String]:
		_lock.lock()
		var now := _seen.duplicate()
		_lock.unlock()
		return now


var _t := T.new("park_ahead_test")
var _errors := ScriptErrors.new()
var _game
var _covered := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if _t.refused:
		return
	OS.add_logger(_errors)
	_files()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.launch_straight()
	await process_frame
	await _warden("park_pit", SPEC, false)
	await _warden("park_sinkhole", ZINC_SPEC, true)
	_dresses_whom()
	await _without_body()
	await _goes_on()
	_stones()
	await _gives_back()
	_game.free()
	_t.eq("no script error on the way", _errors.seen(), [])
	OS.remove_logger(_errors)
	quit(_t.verdict())


func _files() -> void:
	for map_id: String in ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]:
		var named: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/park/%s/%s" % [map_id, ParkAssets.ENTRY]))
		_t.check("%s: files are named for it" % map_id, not named.is_empty())
		var gone: Array = named.filter(func(path: String) -> bool: return not ResourceLoader.exists(path))
		_t.eq("%s: every file named for it is there" % map_id, gone, [])
	# The next world's scenery is hooked as the last Warden before it wakes. Not named, its script is read in that picture.
	for stage in range(1, ParkDefs.COUNT):
		var next: String = Game.SCENERY_PATHS.get(Worlds.scenery_of(ParkDefs.world_of(stage + 1)), "")
		if next == "" or ParkDefs.world_of(stage) == ParkDefs.world_of(stage + 1):
			continue
		var map_id: String = ParkDefs.of(stage)["map"]
		var ahead: Array = [] if T.plant_active("--plant-unread-scenery") else ParkAssets.paths(map_id)
		@warning_ignore("return_value_discarded")
		_t.check("%s: the next world's scenery is read while it is played" % map_id, next in ahead, next)


# A hull made of what was read back from the card differs from this one in the last bits of its directions.
func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	match typeof(a):
		TYPE_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_FLOAT32_ARRAY:
			return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return _same(a[i], b[i]))
		TYPE_VECTOR3:
			return a.distance_to(b) < NEAR
		TYPE_VECTOR2:
			return a.distance_to(b) < NEAR
		TYPE_COLOR:
			return Vector4(a.r - b.r, a.g - b.g, a.b - b.b, a.a - b.a).length() < NEAR
		TYPE_FLOAT:
			return absf(a - b) < NEAR
	return a == b


func _arrays(mesh: Mesh) -> Array:
	return range(mesh.get_surface_count()).map(func(i: int) -> Array: return mesh.surface_get_arrays(i))


func _warden(park: String, spec: Dictionary, zinc: bool) -> void:
	_covered = false
	var assets = _game.presentation.hero_assets
	WardenIron.reset_for_tests()
	var rows: Array[Dictionary] = assets.warden_meshes(FAMILY)
	_t.check(park + ": the hive has a body of its own", not rows.is_empty())
	for row in rows:
		row.mesh.remove_meta("ink_hull")
	var own := []
	for row in rows:
		var iron := WardenIron.mesh_of(row.mesh, row.on_bones, zinc)
		own.append([_arrays(iron), _arrays(InkOutline.hull(iron)) if InkOutline.hull(iron) != null else []])
	WardenIron.reset_for_tests()
	var work := ParkAhead.begin(_game, assets, park, FAMILY, spec, func() -> bool: return _covered or T.plant_active("--plant-read-in-fight"))
	if T.plant_active("--plant-no-work"):
		work.set_process(false)
	var frames := 0
	while frames < LONGEST_FRAMES and not work.waits_for_cover() and not work.is_done():
		await process_frame
		frames += 1
	for i in 30:
		await process_frame
	_t.check(park + ": his meshes are not read back while the player sees the park", work.waits_for_cover() and not work.is_done(), "%d frames" % frames)
	_covered = true
	frames = 0
	while frames < LONGEST_FRAMES and not work.is_done():
		await process_frame
		frames += 1
	var ready := rows.all(func(row: Dictionary) -> bool: return WardenIron.is_made(row.mesh, row.on_bones, zinc) and InkOutline.has_hull(WardenIron.mesh_of(row.mesh, row.on_bones, zinc)))
	_t.check(park + ": his body is ready before the ball comes", work.is_done() and ready, "%d frames" % frames)
	var ahead := []
	for row in rows:
		var iron := WardenIron.mesh_of(row.mesh, row.on_bones, zinc)
		ahead.append([_arrays(iron), _arrays(InkOutline.hull(iron)) if InkOutline.hull(iron) != null else []])
	_t.check(park + ": and it is the same body the entry makes", _same(own, ahead))
	work.queue_free()
	await process_frame
	# Whoever leaves in the middle of it leaves no task and no load behind.
	WardenIron.reset_for_tests()
	work = ParkAhead.begin(_game, assets, "park_islands", FAMILY, SPEC, func() -> bool: return true)
	await process_frame
	work.free()
	_t.check("leaving in the middle of it is fine", true)


# Who is built of his works wears no body, and nothing is prepared for one.
func _dresses_whom() -> void:
	var stands_as := {}
	for stage in range(1, 7):
		_game.work_ahead(stage)
		var work: Node = _game.get_node("ParkAhead")
		stands_as[stage] = work.dresses_warden()
		work.free()
	_t.eq("a body is prepared for the Wardens who wear one", stands_as, {1: false, 2: false, 3: true, 4: true, 5: true, 6: true})


# With no body to prepare the work still reads its files, and is done without waiting for a picture.
func _without_body() -> void:
	_covered = false
	_game.work_ahead(1)
	var work: Node = _game.get_node("ParkAhead")
	var frames := 0
	while frames < LONGEST_FRAMES and not work.is_done():
		await process_frame
		frames += 1
	_t.check("the work ahead of a Warden without a body gets done", work.is_done(), "%d frames" % frames)
	work.free()


func _goes_on() -> void:
	_game.work_ahead(2)
	var work: Node = _game.get_node("ParkAhead")
	_game.flow.enter_stage(1, Vector3.ZERO, true)
	await process_frame
	await process_frame
	_t.check("after a lost fight the work goes on", is_instance_valid(work) and not work.is_queued_for_deletion())
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await process_frame
	await process_frame
	_t.check("and it ends when the ball comes to another park", not is_instance_valid(work))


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

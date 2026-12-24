extends SceneTree
# smoke: solo timeout=600s fixed-fps=90 (times separate vs joined ground tiles: park start and live carve_heights)
## Measures ONE mode (--mode=sep or --mode=join) on a fresh Game instance so no cached/joined state leaks across trials.
## Run sep,join,sep,join,sep,join in one job on the same machine and take medians.
## 1) Park build/attach longest single frame + total ms (+ join_tiles() cost in join mode) for all 6 parks.
## 2) Live carve_heights() across a 160 m tile seam with a ball rolling at 30 m/s nearby in Pit (stage 3) and Sinkhole (stage 4).
## Usage:
##   godot --headless --fixed-fps 90 --audio-driver Dummy --path sketches/core-loop \
##     -s res://tools/ground_join_cost_probe.gd -- --mode=sep|join [--trial=1]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const PARKS: Array[int] = [1, 2, 3, 4, 5, 6]
const BALL_R := Tuning.RADIUS
const SPEED_MPS := 30.0
const CARVE_RADIUS_M := 10.0
const CARVE_DEPTH_M := 1.5
const ROLL_DIST_M := 24.0
const CARVE_TICK := 12

var _mode := "sep"
var _trial := 1
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	Engine.physics_ticks_per_second = 90
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			_mode = arg.trim_prefix("--mode=")
		elif arg.begins_with("--trial="):
			_trial = int(arg.trim_prefix("--trial="))
	_run.call_deferred()


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	_game.run.run_seed_override = 1
	_game.ctx.calm = true
	_game.flow.force_warden = false
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(1)
	_game.run.set_max_hp(999999.0)


func _run() -> void:
	seed(1)
	var do_join := _mode == "join"
	await _boot()
	print("=== GROUND JOIN COST mode=%s trial=%d ===" % [_mode, _trial])
	for stage: int in PARKS:
		var map_id: String = String(ParkDefs.of(stage).get("map", "stage_%d" % stage))
		var r := await _time_park_start(stage, do_join)
		print("START mode=%s trial=%d park=%-13s max_frame_ms=%.2f total_ms=%.1f join_ms=%.2f shapes_body0=%d" % [
			_mode, _trial, map_id, r["max_frame_ms"], r["total_ms"], r["join_ms"], r["shapes_body0"]])

	for stage: int in [3, 4]:
		var map_id: String = String(ParkDefs.of(stage).get("map", "stage_%d" % stage))
		var rc := await _time_live_carve(stage)
		print("CARVE mode=%s trial=%d park=%-13s max_tick_ms=%.2f carve_ms=%.2f max_hop=%.4fm min_clear=%.4fm fall=%s seam=(%.0f,%.0f)" % [
			_mode, _trial, map_id, rc["max_tick_ms"], rc["carve_ms"], rc["max_hop_m"], rc["min_clear_m"],
			str(float(rc["min_clear_m"]) < -0.5), rc["seam"].x, rc["seam"].y])

	if _game != null:
		_game.free()
		await physics_frame
	quit(0)


func _time_park_start(stage: int, do_join: bool) -> Dictionary:
	var t_start := Time.get_ticks_usec()
	var prev := t_start
	var max_frame_usec := 0
	var join_usec := 0
	var shapes_body0 := 0
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = _game.ctx.terrain
	for _i in 2400:
		await process_frame
		var now := Time.get_ticks_usec()
		max_frame_usec = maxi(max_frame_usec, now - prev)
		prev = now
		if terrain.rows_ready(stage) and terrain.is_ready(stage):
			var pg = terrain.park_ground(stage)
			if pg != null and pg.tiles.size() == ParkTerrain.TILE_COUNT:
				if do_join:
					var tj0 := Time.get_ticks_usec()
					pg.join_tiles(Vector2.ZERO, ParkTerrain.HALF + 200.0)
					join_usec = Time.get_ticks_usec() - tj0
					await physics_frame
					var tj1 := Time.get_ticks_usec()
					max_frame_usec = maxi(max_frame_usec, tj1 - prev)
					prev = tj1
					await physics_frame
					var tj2 := Time.get_ticks_usec()
					max_frame_usec = maxi(max_frame_usec, tj2 - prev)
				var b0: StaticBody3D = pg.tiles[0]
				shapes_body0 = b0.get_child_count() if b0 != null else 0
				break
	var total_usec := Time.get_ticks_usec() - t_start
	return {
		"max_frame_ms": float(max_frame_usec) / 1000.0,
		"total_ms": float(total_usec) / 1000.0,
		"join_ms": float(join_usec) / 1000.0,
		"shapes_body0": shapes_body0,
	}


func _find_seam_spot(terrain, space: PhysicsDirectSpaceState3D) -> Vector2:
	for line_idx in range(1, ParkTerrain.TILES_PER_SIDE):
		var lx: float = -ParkTerrain.HALF + float(line_idx) * ParkTerrain.TILE_M
		for seg in ParkTerrain.TILES_PER_SIDE:
			var lz: float = -ParkTerrain.HALF + (float(seg) + 0.5) * ParkTerrain.TILE_M
			var ok := true
			for off_z: float in [0.0, 12.0]:
				var z: float = lz + off_z
				for dx: float in [-12.0, -6.0, 0.0, 6.0, 12.0]:
					var gy: float = terrain.height(lx + dx, z)
					if is_nan(gy):
						ok = false
						break
					var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(lx + dx, gy + 10.0, z), Vector3(lx + dx, gy - 4.0, z), 1))
					if h.is_empty():
						ok = false
						break
					var nm: String = String((h.collider as Node).name) if h.collider is Node else ""
					if not nm.begins_with("Tile") or absf(h.position.y - gy) > 0.3:
						ok = false
						break
				if not ok:
					break
			if ok:
				return Vector2(lx, lz)
	return Vector2.ZERO


func _time_live_carve(stage: int) -> Dictionary:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = _game.ctx.terrain
	for _i in 2400:
		await process_frame
		if terrain.rows_ready(stage) and terrain.is_ready(stage):
			var pg_w = terrain.park_ground(stage)
			if pg_w != null and pg_w.tiles.size() == ParkTerrain.TILE_COUNT:
				await physics_frame
				await physics_frame
				break
	var pg = terrain.park_ground(stage)
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var seam := _find_seam_spot(terrain, space)
	var start_pos := Vector3(seam.x - 12.0, terrain.height(seam.x - 12.0, seam.y + 12.0) + BALL_R + 0.02, seam.y + 12.0)
	var p = _game.player
	p.release_grapple()
	_source.hold = {}
	p.reset_to(start_pos, Vector3.RIGHT * SPEED_MPS)
	_game.camera.snap(Vector3.RIGHT)
	var max_tick_usec := 0
	var carve_usec := 0
	var max_hop := 0.0
	var min_clear := INF
	var total_ticks := roundi(90.0 * ROLL_DIST_M / SPEED_MPS)
	var prev := Time.get_ticks_usec()
	for tick in total_ticks:
		if tick == CARVE_TICK:
			var c_res: Dictionary = pg.carve_heights(seam, CARVE_RADIUS_M, CARVE_DEPTH_M)
			carve_usec = int(c_res.get("usec", 0))
		await physics_frame
		var now := Time.get_ticks_usec()
		max_tick_usec = maxi(max_tick_usec, now - prev)
		prev = now
		var pos: Vector3 = p.shown_position()
		var clear: float = pos.y - terrain.height(pos.x, pos.z) - BALL_R
		if tick >= 4:
			max_hop = maxf(max_hop, clear)
			min_clear = minf(min_clear, clear)
	return {
		"max_tick_ms": float(max_tick_usec) / 1000.0,
		"carve_ms": float(carve_usec) / 1000.0,
		"max_hop_m": max_hop,
		"min_clear_m": min_clear if min_clear < INF else 0.0,
		"seam": seam,
	}

extends SceneTree
# smoke: solo timeout=600s fixed-fps=60 (measures hops across open-ground 160 m tile lines in all 6 parks)
## Measures ball hops across every open-ground 160 m tile seam in all six parks.
## Usage:
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path sketches/core-loop \
##     -s res://tools/ground_lines_probe.gd -- --parks=1,2,3,4,5,6 --speeds=15,30,45 --hz=60
## Optional:
##   --limit-lines=N   test at most N open segments per park (0 = all)
##   --max-per-line=N  test at most N tile-pair segments per interior line (default 10 = all)
##   --out=PATH        write JSON summary (default: none)

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const BALL_R := Tuning.RADIUS
const HALF := ParkTerrain.HALF
const STEP := ParkTerrain.STEP
const TILE_M := ParkTerrain.TILE_M
const TILE_SIDE := ParkTerrain.TILE_SIDE
const TILES_PER_SIDE := ParkTerrain.TILES_PER_SIDE
const HOP_FLAG_M := 0.02
const AIR_GAP_M := 0.015
const MAX_SLOPE := 0.21
const MAX_CURVE_M := 0.15
const ROLL_PRE := -8.0
const ROLL_DIST := 16.0
const CTRL_START := 5.0
const WIN_START_OFFSET := 6.5
const WIN_END_OFFSET := 14.5
const SETTLE_TICKS := 4
const MAX_DRIVE_MS := 15000
const SEG_OFFSETS: Array[float] = [80.0, 50.0, 110.0, 30.0, 130.0]

var _parks: Array[int] = [1, 2, 3, 4, 5, 6]
var _speeds: Array[float] = [15.0, 30.0, 45.0]
var _hz := 60
var _limit_lines := 0
var _max_per_line := 10
var _join_all := false
var _out_path := ""
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_parse_args()
	Engine.physics_ticks_per_second = _hz
	_run.call_deferred()


func _parse_args() -> void:
	_hz = Engine.physics_ticks_per_second
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--parks="):
			_parks.clear()
			for tok: String in arg.trim_prefix("--parks=").split(",", false):
				_parks.append(int(tok))
		elif arg.begins_with("--speeds="):
			_speeds.clear()
			for tok: String in arg.trim_prefix("--speeds=").split(",", false):
				_speeds.append(float(tok))
		elif arg.begins_with("--hz="):
			_hz = maxi(30, int(arg.trim_prefix("--hz=")))
		elif arg.begins_with("--limit-lines="):
			_limit_lines = maxi(0, int(arg.trim_prefix("--limit-lines=")))
		elif arg.begins_with("--max-per-line="):
			_max_per_line = maxi(1, int(arg.trim_prefix("--max-per-line=")))
		elif arg == "--join-all":
			_join_all = true
		elif arg.begins_with("--out="):
			_out_path = arg.trim_prefix("--out=")


func _run() -> void:
	seed(1)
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

	var all_parks := {}
	for stage: int in _parks:
		var def: Dictionary = ParkDefs.of(stage)
		var map_id: String = String(def.get("map", "stage_%d" % stage))
		var res := await _measure_park(stage, map_id)
		all_parks[map_id] = res
	if not _out_path.is_empty():
		var f := FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify({"hz": _hz, "speeds": _speeds, "parks": all_parks}, "\t"))
			f.close()
			print("WROTE %s" % _out_path)
	if _game != null:
		_game.free()
		await physics_frame
	quit(0)


func _median(vals: Array[float]) -> float:
	if vals.is_empty():
		return 0.0
	var s := vals.duplicate()
	s.sort()
	return s[s.size() / 2]


func _max_val(vals: Array[float]) -> float:
	var best := 0.0
	for v: float in vals:
		best = maxf(best, v)
	return best


func _wait_park_ready(stage: int) -> bool:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	var terrain = _game.ctx.terrain
	for _i in 2400:
		await process_frame
		if terrain.rows_ready(stage) and terrain.is_ready(stage):
			var pg = terrain.park_ground(stage)
			if pg != null and pg.tiles.size() == ParkTerrain.TILE_COUNT and _tile_floor(pg, 0) != null:
				for _k in 8:
					await physics_frame
				return true
	return false


func _measure_park(stage: int, map_id: String) -> Dictionary:
	var ok := await _wait_park_ready(stage)
	if not ok:
		print("ERROR park=%s stage=%d did not finish loading" % [map_id, stage])
		return {"error": "load_timeout"}
	var terrain = _game.ctx.terrain
	var pg = terrain.park_ground(stage)
	var space: PhysicsDirectSpaceState3D = _game.get_world_3d().direct_space_state
	var spots: Array[Dictionary] = _find_open_spots(terrain, pg, space)
	if _limit_lines > 0 and spots.size() > _limit_lines:
		spots = spots.slice(0, _limit_lines)
	var join_usec := -1
	var touch_before_usec := -1
	var touch_after_usec := -1
	if _join_all:
		if not spots.is_empty():
			var p_first: Vector2 = spots[0]["pos"]
			var y_first: float = terrain.height(p_first.x, p_first.y)
			var tb0 := Time.get_ticks_usec()
			space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p_first.x, y_first + 12.0, p_first.y), Vector3(p_first.x, y_first - 4.0, p_first.y), 1))
			touch_before_usec = Time.get_ticks_usec() - tb0
		var tj0 := Time.get_ticks_usec()
		pg.join_tiles(Vector2.ZERO, ParkTerrain.HALF + 200.0)
		join_usec = Time.get_ticks_usec() - tj0
		await physics_frame
		await physics_frame
		if not spots.is_empty():
			var p_first2: Vector2 = spots[0]["pos"]
			var y_first2: float = terrain.height(p_first2.x, p_first2.y)
			var ta0 := Time.get_ticks_usec()
			space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p_first2.x, y_first2 + 12.0, p_first2.y), Vector3(p_first2.x, y_first2 - 4.0, p_first2.y), 1))
			touch_after_usec = Time.get_ticks_usec() - ta0
		var body0: StaticBody3D = pg.tiles[0]
		var shape_count: int = body0.get_child_count() if body0 != null else 0
		print("JOIN park=%s hz=%d join_usec=%d shapes_in_body0=%d first_touch_before_usec=%d first_touch_after_usec=%d delta_first_touch_usec=%d" % [
			map_id, _hz, join_usec, shape_count, touch_before_usec, touch_after_usec, touch_after_usec - touch_before_usec])
	print("=== GROUND LINES park=%s stage=%d hz=%d mode=%s open_spots=%d speeds=%s ===" % [
		map_id, stage, _hz, "joined" if _join_all else "separate", spots.size(), str(_speeds)])

	var rows: Array[Dictionary] = []
	var hop_lines := {}
	var hop_spots := 0
	var hop_crossings := 0
	var raw_hop_crossings := 0
	var worst_hop := 0.0
	for spot: Dictionary in spots:
		var spot_hopped := false
		for speed: float in _speeds:
			var line_r: Dictionary = await _roll(terrain, spot, speed, false)
			var ctrl_r: Dictionary = await _roll(terrain, spot, speed, true)
			var excess_hop: float = float(line_r["hop_m"]) - float(ctrl_r["hop_m"])
			var excess_loss: float = float(line_r["loss_pct"]) - float(ctrl_r["loss_pct"])
			var excess_loss_mps: float = float(line_r["loss_mps"]) - float(ctrl_r["loss_mps"])
			var hopped: bool = float(line_r["hop_m"]) > HOP_FLAG_M and excess_hop > HOP_FLAG_M * 0.5
			if float(line_r["hop_m"]) > HOP_FLAG_M:
				raw_hop_crossings += 1
			if hopped:
				hop_crossings += 1
				spot_hopped = true
				hop_lines["%s=%.0f" % [spot["axis"], spot["line_coord"]]] = true
			worst_hop = maxf(worst_hop, float(line_r["hop_m"]))
			var row := {
				"axis": spot["axis"],
				"line_coord": spot["line_coord"],
				"seg": spot["seg"],
				"x": spot["pos"].x,
				"z": spot["pos"].y,
				"speed": speed,
				"slope_deg": spot["slope_deg"],
				"edge_a_y": spot["edge_a_y"],
				"edge_b_y": spot["edge_b_y"],
				"edge_diff_m": spot["edge_diff_m"],
				"drawn_step_m": spot["drawn_step_m"],
				"drawn_source": spot["drawn_source"],
				"tile_a": spot["tile_a"],
				"tile_b": spot["tile_b"],
				"hop_m": line_r["hop_m"],
				"ctrl_hop_m": ctrl_r["hop_m"],
				"excess_hop_m": excess_hop,
				"air_s": line_r["air_s"],
				"ctrl_air_s": ctrl_r["air_s"],
				"air_max_s": line_r["air_max_s"],
				"loss_mps": line_r["loss_mps"],
				"ctrl_loss_mps": ctrl_r["loss_mps"],
				"excess_loss_mps": excess_loss_mps,
				"loss_pct": line_r["loss_pct"],
				"ctrl_loss_pct": ctrl_r["loss_pct"],
				"excess_loss_pct": excess_loss,
				"side_kick_mps": line_r["side_kick_mps"],
				"ctrl_side_mps": ctrl_r["side_kick_mps"],
				"max_dvy": line_r["max_dvy"],
				"ctrl_dvy": ctrl_r["max_dvy"],
				"hit_body": line_r["hit_body"],
				"hit_n": line_r["hit_n"],
				"hopped": hopped,
			}
			rows.append(row)
			print("SEAM park=%s hz=%d %s=%.0f seg=%d (%.0f,%.0f) v=%.0f hop=%.4f(ctrl %.4f) air=%.4f(ctrl %.4f) loss_mps=%.3f(ctrl %.3f ex %+.3f) loss=%.2f%%(ctrl %.2f%%) side=%.3f(ctrl %.3f) dvy=%.2f(ctrl %.2f) edge=(%.4f,%.4f diff=%.4f) drawn=%.4f %s %s" % [
				map_id, _hz, spot["axis"], spot["line_coord"], spot["seg"], spot["pos"].x, spot["pos"].y, speed,
				line_r["hop_m"], ctrl_r["hop_m"], line_r["air_s"], ctrl_r["air_s"],
				line_r["loss_mps"], ctrl_r["loss_mps"], excess_loss_mps,
				line_r["loss_pct"], ctrl_r["loss_pct"], line_r["side_kick_mps"], ctrl_r["side_kick_mps"],
				line_r["max_dvy"], ctrl_r["max_dvy"],
				spot["edge_a_y"], spot["edge_b_y"], spot["edge_diff_m"], spot["drawn_step_m"],
				line_r["hit_body"], "HOP" if hopped else "ok"])
		if spot_hopped:
			hop_spots += 1

	var flat_hops: Array[float] = []
	var flat_loss: Array[float] = []
	var flat_ctrl_loss: Array[float] = []
	var flat_ex_loss: Array[float] = []
	var flat_hop_cnt := 0
	var flat_loss_worst := -INF
	for r: Dictionary in rows:
		if float(r["ctrl_hop_m"]) <= 0.10:
			flat_hops.append(float(r["hop_m"]))
			flat_loss.append(float(r["loss_mps"]))
			flat_ctrl_loss.append(float(r["ctrl_loss_mps"]))
			flat_ex_loss.append(float(r["excess_loss_mps"]))
			flat_loss_worst = maxf(flat_loss_worst, float(r["loss_mps"]))
			if bool(r["hopped"]):
				flat_hop_cnt += 1
	var flat_hop_med := _median(flat_hops)
	var flat_hop_max := _max_val(flat_hops)
	var flat_loss_med := _median(flat_loss)
	var flat_ctrl_loss_med := _median(flat_ctrl_loss)
	var flat_ex_loss_med := _median(flat_ex_loss)
	if flat_loss_worst == -INF:
		flat_loss_worst = 0.0
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["hop_m"]) > float(b["hop_m"]))
	var top5: Array = rows.slice(0, mini(5, rows.size()))
	print("SUMMARY park=%s hz=%d mode=%s open_spots=%d crossings=%d hop_crossings=%d raw_gt2cm=%d hop_spots=%d hop_lines=%d/18 worst_hop=%.4fm | flat=%d/%d flat_hops=%d hop_med=%.4fm hop_max=%.4fm loss_mps_med=%.3f(ctrl %.3f ex %+.3f) loss_mps_worst=%.3f" % [
		map_id, _hz, "joined" if _join_all else "separate", spots.size(), rows.size(), hop_crossings, raw_hop_crossings, hop_spots, hop_lines.size(), worst_hop,
		flat_hops.size(), rows.size(), flat_hop_cnt, flat_hop_med, flat_hop_max, flat_loss_med, flat_ctrl_loss_med, flat_ex_loss_med, flat_loss_worst])
	for i in top5.size():
		var r: Dictionary = top5[i]
		print("  WORST %d: %s=%.0f (%.0f,%.0f) v=%.0f hop=%.4fm (ctrl %.4f) air=%.4fs loss_mps=%.3f(ctrl %.3f) side=%.3f dvy=%.2f edge_diff=%.4f drawn=%.4f hit=%s n=%s" % [
			i + 1, r["axis"], r["line_coord"], r["x"], r["z"], r["speed"],
			r["hop_m"], r["ctrl_hop_m"], r["air_s"], r["loss_mps"], r["ctrl_loss_mps"], r["side_kick_mps"],
			r["max_dvy"], r["edge_diff_m"], r["drawn_step_m"], r["hit_body"], r["hit_n"]])
	return {
		"stage": stage,
		"open_spots": spots.size(),
		"hop_spots": hop_spots,
		"hop_lines": hop_lines.size(),
		"hop_line_names": hop_lines.keys(),
		"worst_hop_m": worst_hop,
		"worst_5": top5,
		"rows": rows,
	}


func _find_open_spots(terrain, pg, space: PhysicsDirectSpaceState3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for axis: String in ["x", "z"]:
		var dir: Vector3 = Vector3.RIGHT if axis == "x" else Vector3.BACK
		for line_idx in range(1, TILES_PER_SIDE):
			var line_coord: float = -HALF + float(line_idx) * TILE_M
			var found_on_line := 0
			for seg in TILES_PER_SIDE:
				if found_on_line >= _max_per_line:
					break
				var seg_start: float = -HALF + float(seg) * TILE_M
				for off: float in SEG_OFFSETS:
					var along: float = seg_start + off
					var pos2 := Vector2(line_coord, along) if axis == "x" else Vector2(along, line_coord)
					var spot := _check_spot(terrain, pg, space, axis, line_idx, seg, line_coord, pos2, dir)
					if not spot.is_empty():
						out.append(spot)
						found_on_line += 1
						break
	return out


func _tile_floor(pg, idx: int) -> HeightMapShape3D:
	if idx < 0 or idx >= pg.tiles.size():
		return null
	var body: StaticBody3D = pg.tiles[idx]
	if body == null:
		return null
	for child: Node in body.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is HeightMapShape3D:
			return (child as CollisionShape3D).shape as HeightMapShape3D
	return null


func _check_spot(terrain, pg, space: PhysicsDirectSpaceState3D, axis: String, line_idx: int, seg: int, line_coord: float, pos2: Vector2, dir: Vector3) -> Dictionary:
	var tx_a: int = line_idx - 1 if axis == "x" else seg
	var ty_a: int = seg if axis == "x" else line_idx - 1
	var tx_b: int = line_idx if axis == "x" else seg
	var ty_b: int = seg if axis == "x" else line_idx
	var hm_a: HeightMapShape3D = _tile_floor(pg, ty_a * TILES_PER_SIDE + tx_a)
	var hm_b: HeightMapShape3D = _tile_floor(pg, ty_b * TILES_PER_SIDE + tx_b)
	if hm_a == null or hm_b == null:
		return {}
	var local_idx: int = clampi(roundi(((pos2.y if axis == "x" else pos2.x) - (-HALF + float(seg) * TILE_M)) / STEP), 0, TILE_SIDE - 1)
	var edge_a_y: float = hm_a.map_data[local_idx * TILE_SIDE + (TILE_SIDE - 1)] if axis == "x" else hm_a.map_data[(TILE_SIDE - 1) * TILE_SIDE + local_idx]
	var edge_b_y: float = hm_b.map_data[local_idx * TILE_SIDE] if axis == "x" else hm_b.map_data[local_idx]
	if is_nan(edge_a_y) or is_nan(edge_b_y):
		return {}
	# Check height smoothness and slope across both crossing [-8..+8] and control [+5..+21] stretches
	var p0 := Vector3(pos2.x, 0.0, pos2.y)
	var max_slope := 0.0
	for start_d: float in [ROLL_PRE, CTRL_START]:
		var h0: float = terrain.height(p0.x + dir.x * start_d, p0.z + dir.z * start_d)
		var h1: float = terrain.height(p0.x + dir.x * (start_d + ROLL_DIST), p0.z + dir.z * (start_d + ROLL_DIST))
		if is_nan(h0) or is_nan(h1):
			return {}
		for k in range(0, 9):
			var d: float = start_d + float(k) * 2.0
			var sx: float = p0.x + dir.x * d
			var sz: float = p0.z + dir.z * d
			var gy: float = terrain.height(sx, sz)
			if is_nan(gy):
				return {}
			var lin: float = lerpf(h0, h1, float(k) / 8.0)
			if absf(gy - lin) > MAX_CURVE_M:
				return {}
			if k > 0:
				var gy_prev: float = terrain.height(sx - dir.x * 2.0, sz - dir.z * 2.0)
				max_slope = maxf(max_slope, absf(gy - gy_prev) / 2.0)
			if terrain.has_method("water_surface") and terrain.water_surface(Vector3(sx, gy, sz)) > gy - 0.1:
				return {}
	if max_slope > MAX_SLOPE:
		return {}
	# Raycast down along both stretches: every sample must hit a Tile* body at matching height (no rocks/walls/roofs)
	for start_d: float in [ROLL_PRE, CTRL_START]:
		for k in range(0, 9):
			var d: float = start_d + float(k) * 2.0
			var sx: float = p0.x + dir.x * d
			var sz: float = p0.z + dir.z * d
			var gy: float = terrain.height(sx, sz)
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(sx, gy + 12.0, sz), Vector3(sx, gy - 4.0, sz), 1))
			if h.is_empty():
				return {}
			var cname: String = String((h.collider as Node).name) if h.collider is Node else ""
			if not cname.begins_with("Tile"):
				return {}
			if absf(h.position.y - gy) > 0.25:
				return {}
		# Forward ray at ball height across the full stretch
		var a := Vector3(p0.x + dir.x * start_d, terrain.height(p0.x + dir.x * start_d, p0.z + dir.z * start_d) + BALL_R + 0.1, p0.z + dir.z * start_d)
		var b := Vector3(p0.x + dir.x * (start_d + ROLL_DIST), terrain.height(p0.x + dir.x * (start_d + ROLL_DIST), p0.z + dir.z * (start_d + ROLL_DIST)) + BALL_R + 0.1, p0.z + dir.z * (start_d + ROLL_DIST))
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, 1)).is_empty():
			return {}
	# Drawn ground step across ±1.0 m of the seam (Terrain3D uses one seamless height grid per 1024 m region)
	var ha: float = _drawn_height_at(pg, pos2.x - dir.x * 1.0, pos2.y - dir.z * 1.0)
	var hb: float = _drawn_height_at(pg, pos2.x + dir.x * 1.0, pos2.y + dir.z * 1.0)
	var hlin: float = _drawn_height_at(pg, pos2.x, pos2.y)
	var drawn_step: float = absf(hlin - (ha + hb) * 0.5)
	var drawn_source := "height_grid_seamless"
	return {
		"axis": axis,
		"line_coord": line_coord,
		"seg": seg,
		"pos": pos2,
		"dir": dir,
		"slope_deg": rad_to_deg(atan(max_slope)),
		"edge_a_y": edge_a_y,
		"edge_b_y": edge_b_y,
		"edge_diff_m": edge_b_y - edge_a_y,
		"drawn_step_m": drawn_step,
		"drawn_source": drawn_source,
		"tile_a": "Tile%d_%d" % [tx_a, ty_a],
		"tile_b": "Tile%d_%d" % [tx_b, ty_b],
	}


func _drawn_height_at(pg, x: float, z: float) -> float:
	# Exact mirror of ParkTerrain._build_region_state() at integer metre coordinates.
	var inner := int(HALF)
	var ix := roundi(x)
	var iz := roundi(z)
	if absi(ix) > inner or absi(iz) > inner:
		return 0.0
	var gx := ix + inner
	var gz := iz + inner
	var i := gx >> 1
	var j := gz >> 1
	var odd_x := (gx & 1) == 1
	var odd_z := (gz & 1) == 1
	var a := j * ParkTerrain.SIDE + i
	var h: PackedFloat32Array = pg.heights
	if not odd_x:
		return h[a] if not odd_z else (h[a] + h[a + ParkTerrain.SIDE]) * 0.5
	return (h[a] + h[a + 1]) * 0.5 if not odd_z else (h[a + 1] + h[a + ParkTerrain.SIDE]) * 0.5


func _roll(terrain, spot: Dictionary, speed: float, is_ctrl: bool) -> Dictionary:
	var dir: Vector3 = spot["dir"]
	var lat := Vector3(-dir.z, 0.0, dir.x)
	var p0 := Vector3(spot["pos"].x, 0.0, spot["pos"].y)
	var d_start: float = CTRL_START if is_ctrl else ROLL_PRE
	var win_lo: float = d_start + WIN_START_OFFSET
	var win_hi: float = d_start + WIN_END_OFFSET
	var start_pos := Vector3(p0.x + dir.x * d_start, 0.0, p0.z + dir.z * d_start)
	start_pos.y = terrain.height(start_pos.x, start_pos.z) + BALL_R + 0.02
	var p = _game.player
	p.release_grapple()
	_source.hold = {}
	p.reset_to(start_pos, dir * speed)
	_game.camera.snap(dir)
	var total_ticks: int = maxi(SETTLE_TICKS + 8, roundi(float(_hz) * ROLL_DIST / speed) + 4)
	var prev_v: Vector3 = dir * speed
	var v_pre := -1.0
	var v_post := -1.0
	var hop_m := 0.0
	var air_ticks := 0
	var cur_air := 0
	var max_air := 0
	var side_kick := 0.0
	var max_dvy := 0.0
	var hit_body := ""
	var hit_n := ""
	var started_ms := Time.get_ticks_msec()
	var timed_out := false
	for tick in total_ticks:
		if Time.get_ticks_msec() - started_ms > MAX_DRIVE_MS:
			timed_out = true
			break
		await physics_frame
		var pos: Vector3 = p.shown_position()
		var v: Vector3 = p.state.velocity
		var d: float = (pos - p0).dot(dir)
		if tick >= SETTLE_TICKS and v_pre < 0.0 and d >= d_start + 5.5:
			v_pre = Vector2(v.x, v.z).length()
		if tick >= SETTLE_TICKS and d >= win_lo and d <= win_hi:
			var gy: float = terrain.height(pos.x, pos.z)
			var clear: float = pos.y - gy - BALL_R
			hop_m = maxf(hop_m, clear)
			side_kick = maxf(side_kick, absf(v.dot(lat)))
			var grounded := false
			var ds := PhysicsServer3D.body_get_direct_state(p.body().get_rid())
			var names: Array[String] = []
			var norm_s := ""
			if ds != null:
				for ci in ds.get_contact_count():
					var obj: Object = ds.get_contact_collider_object(ci)
					var nm: String = String((obj as Node).name) if obj is Node else "?"
					if nm.begins_with("Tile"):
						grounded = true
					names.append(nm)
					if norm_s.is_empty():
						var n: Vector3 = ds.get_contact_local_normal(ci)
						norm_s = "(%.2f,%.2f,%.2f)" % [n.x, n.y, n.z]
			if not grounded and clear > AIR_GAP_M:
				air_ticks += 1
				cur_air += 1
				max_air = maxi(max_air, cur_air)
			else:
				cur_air = 0
			var dvy := absf(v.y - prev_v.y)
			if dvy > max_dvy:
				max_dvy = dvy
				hit_body = ",".join(names) if not names.is_empty() else "air"
				hit_n = norm_s
		if tick >= SETTLE_TICKS and v_post < 0.0 and d >= win_hi:
			v_post = Vector2(v.x, v.z).length()
		prev_v = v
		if d >= d_start + ROLL_DIST:
			break
	if v_pre < 0.0:
		v_pre = speed
	if v_post < 0.0:
		v_post = Vector2(prev_v.x, prev_v.z).length()
	var loss_mps: float = v_pre - v_post
	var loss_pct: float = 100.0 * loss_mps / maxf(v_pre, 0.01)
	return {
		"hop_m": hop_m,
		"air_s": float(air_ticks) / float(_hz),
		"air_max_s": float(max_air) / float(_hz),
		"loss_mps": loss_mps,
		"loss_pct": loss_pct,
		"side_kick_mps": side_kick,
		"max_dvy": max_dvy,
		"hit_body": "timeout" if timed_out else hit_body,
		"hit_n": hit_n,
		"timed_out": timed_out,
	}

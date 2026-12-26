extends SceneTree

# Heightmap Rivet carve parity, live carve visibility, and rolling-ball momentum test.
# Works at 60, 90, and 120 Hz (--fixed-fps). Zero cross-module private reach-ins.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SectorCarver := preload("res://src/combat/sector_carver.gd")
const TerrainFaces := preload("res://src/combat/terrain_faces.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")

const CRATER_M := 14.0

var t := T.new("rivet_heightmap_carve_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = 2.75
	var surface := SectorCarver.collider_faces(sphere)
	var bounds := AABB()
	var on_sphere := true
	for face in surface:
		for vertex in face:
			on_sphere = on_sphere and is_equal_approx(vertex.length(), sphere.radius)
			bounds = bounds.expand(vertex)
	t.check("Rivet carves spherical obstacles at their physics radius", on_sphere and bounds.size.is_equal_approx(Vector3.ONE * sphere.radius * 2.0))
	var pole := CapsuleShape3D.new()
	pole.radius = 0.5
	pole.height = 36.0
	var round_box := AABB()
	for face in SectorCarver.collider_faces(pole):
		for vertex in face:
			round_box = round_box.expand(vertex)
	t.check("a rivet reads a round pole at its physics width and height", is_equal_approx(round_box.size.x, 1.0) and is_equal_approx(round_box.size.y, 36.0), str(round_box))
	_check_unit_parity()
	_check_rotated_and_multitile()
	_check_hole_collar_parity()
	await _check_park_live_carve_and_momentum()
	quit(t.verdict())


func _make_plate_data(cells: int, tilt_deg: float, noise: float, seed_value: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var side := cells + 1
	var data := PackedFloat32Array()
	data.resize(side * side)
	var slope := tan(deg_to_rad(tilt_deg))
	for j in side:
		for i in side:
			data[j * side + i] = slope * float(i) * 2.0 + rng.randf_range(-noise, noise)
	return data


func _concave_from_heights(w: int, d: int, data: PackedFloat32Array, xf: Transform3D) -> PackedVector3Array:
	var ox := -0.5 * float(w - 1)
	var oz := -0.5 * float(d - 1)
	var tris := PackedVector3Array()
	for j in d - 1:
		for i in w - 1:
			var ha := data[j * w + i]
			var hb := data[j * w + i + 1]
			var hc := data[(j + 1) * w + i]
			var hd := data[(j + 1) * w + i + 1]
			if is_nan(ha) or is_nan(hb) or is_nan(hc) or is_nan(hd):
				continue
			var va := xf * Vector3(ox + float(i), ha, oz + float(j))
			var vb := xf * Vector3(ox + float(i + 1), hb, oz + float(j))
			var vc := xf * Vector3(ox + float(i), hc, oz + float(j + 1))
			var vd := xf * Vector3(ox + float(i + 1), hd, oz + float(j + 1))
			tris.append_array(PackedVector3Array([va, vb, vc, vb, vd, vc]))
	return tris


func _filter_faces(tris: PackedVector3Array, query: AABB) -> Array:
	var out: Array = []
	for k in range(0, tris.size(), 3):
		var a := tris[k]
		var b := tris[k + 1]
		var c := tris[k + 2]
		var box := AABB(a, Vector3.ZERO).expand(b).expand(c)
		if query.intersects(box):
			out.append([a, b, c])
	return out


func _check_unit_parity() -> void:
	for cfg in [
		{"name": "level 3.4 deg plate", "tilt": 3.4, "noise": 0.001, "seed": 7301, "want_level": true},
		{"name": "slope 15 deg plate", "tilt": 15.0, "noise": 0.15, "seed": 7302, "want_level": false},
	]:
		var cells := 20
		var side := cells + 1
		var data := _make_plate_data(cells, float(cfg["tilt"]), float(cfg["noise"]), int(cfg["seed"]))
		var hm := HeightMapShape3D.new()
		hm.map_width = side
		hm.map_depth = side
		hm.map_data = data
		var xf := Transform3D(Basis.from_scale(Vector3(2.0, 1.0, 2.0)), Vector3(-150.0, 150.0, -690.0))
		var origin := Vector3(-150.0, 150.0 + data[(cells / 2) * side + (cells / 2)] + 1.0, -690.0)
		var sector := SectorCarver.sector_cells({
			"origin": origin, "dir": Vector3.FORWARD, "reach": 14.0,
			"half": acos(PlayerBall.SKID_CONE), "width": 0.0, "inner": Weapons.BREACH_INNER,
		})
		var bounds := AABB(origin, Vector3.ZERO)
		for cell in sector["cells"]:
			for face in cell["faces"]:
				for v in face:
					bounds = bounds.expand(v)
		var query := bounds.grow(1.0)
		var hm_faces := SectorCarver.heightmap_faces_in(hm, xf, query)
		var ref_faces := _filter_faces(_concave_from_heights(side, side, data, xf), query)
		t.eq("%s: heightmap face count matches trimesh" % cfg["name"], hm_faces.size(), ref_faces.size())
		t.check("%s: heightmap faces match trimesh byte for byte" % cfg["name"],
			var_to_bytes(hm_faces) == var_to_bytes(ref_faces), "%d vs %d" % [hm_faces.size(), ref_faces.size()])
		var normal := TerrainFaces.ground_normal(hm_faces, origin)
		var is_level := normal.y >= cos(deg_to_rad(5.0))
		t.eq("%s: level ground classification matches" % cfg["name"], is_level, bool(cfg["want_level"]))
		var s_hm: Array = []
		var s_raw: Array = []
		var s_ref: Array = []
		var c_hm := SectorCarver.new().carve(origin, sector["cells"], s_hm, sector["hull"], {"faces": hm_faces, "merged": hm_faces})
		var c_raw := SectorCarver.new().carve(origin, sector["cells"], s_raw, sector["hull"], {"faces": ref_faces, "merged": ref_faces})
		var c_ref := SectorCarver.new().carve(origin, sector["cells"], s_ref, sector["hull"], {"faces": ref_faces, "merged": TerrainFaces.merge(ref_faces)})
		t.check("%s: carved cells and shadows match uncached trimesh byte for byte" % cfg["name"],
			var_to_bytes([c_hm, s_hm]) == var_to_bytes([c_raw, s_raw]) and not c_hm.is_empty(),
			"%d vs %d cells" % [c_hm.size(), c_raw.size()])
		var shape_hm := {"kind": "rivet_volume", "origin": origin, "cells": c_hm, "shadows": s_hm}
		var shape_ref := {"kind": "rivet_volume", "origin": origin, "cells": c_ref, "shadows": s_ref}
		var boxes_hm := SectorCarver.cell_boxes(shape_hm)
		var boxes_ref := SectorCarver.cell_boxes(shape_ref)
		var held := 0
		var diff := 0
		for gx in range(-6, 7, 2):
			for gy in range(-2, 4, 2):
				for gz in range(-14, 3, 2):
					var p := origin + Vector3(gx, gy, gz)
					var a := SectorCarver.in_shape(shape_hm, p, 0.5, boxes_hm)
					var b := SectorCarver.in_shape(shape_ref, p, 0.5, boxes_ref)
					if a:
						held += 1
					if a != b:
						diff += 1
		t.check("%s: carved volume matches pre-merged trimesh at every probe point" % cfg["name"],
			held > 0 and diff == 0, "%d held, %d differ" % [held, diff])
		# High-altitude query 40 m above ground (like p3's slab) must early-out with 0 faces.
		var sky := AABB(origin + Vector3(-15.0, 38.0, -15.0), Vector3(30.0, 4.0, 30.0))
		t.eq("%s: sky query returns 0 heightmap faces" % cfg["name"], SectorCarver.heightmap_faces_in(hm, xf, sky).size(), 0)
	# collider_faces() direct fallback on HeightMapShape3D emits all local triangles without error.
	var tiny := HeightMapShape3D.new()
	tiny.map_width = 3
	tiny.map_depth = 3
	tiny.map_data = PackedFloat32Array([0, 0, 0, 0, 1, 0, 0, 0, 0])
	t.eq("collider_faces() on 3x3 HeightMapShape3D returns 8 triangles", SectorCarver.collider_faces(tiny).size(), 8)


func _check_rotated_and_multitile() -> void:
	# 1) Rotated + non-uniformly scaled heightmap matches transformed trimesh.
	var data := _make_plate_data(10, 8.0, 0.2, 8801)
	var hm := HeightMapShape3D.new()
	hm.map_width = 11
	hm.map_depth = 11
	hm.map_data = data
	var xf := Transform3D(Basis.from_euler(Vector3(0.0, 0.55, 0.0)).scaled(Vector3(2.0, 1.0, 2.0)), Vector3(12.0, 5.0, -8.0))
	var query := AABB(Vector3(6.0, 2.0, -14.0), Vector3(12.0, 14.0, 12.0))
	var hm_faces := SectorCarver.heightmap_faces_in(hm, xf, query)
	var ref_faces := _filter_faces(_concave_from_heights(11, 11, data, xf), query)
	t.check("rotated heightmap query matches trimesh", not hm_faces.is_empty() and var_to_bytes(hm_faces) == var_to_bytes(ref_faces),
		"%d vs %d" % [hm_faces.size(), ref_faces.size()])

	# 2) 2x2 grid of 9x9 tiles (step 2 m, 16 m each) straddling the 4-tile corner at (0, 0).
	var full_side := 17
	var full := _make_plate_data(16, 6.0, 0.1, 8802)
	var ref_xf := Transform3D(Basis.from_scale(Vector3(2.0, 1.0, 2.0)), Vector3.ZERO)
	var seam_query := AABB(Vector3(-6.0, -5.0, -6.0), Vector3(12.0, 20.0, 12.0))
	var ref_seam := _filter_faces(_concave_from_heights(full_side, full_side, full, ref_xf), seam_query)
	var tiled_seam: Array = []
	for ty in 2:
		for tx in 2:
			var sub := PackedFloat32Array()
			sub.resize(9 * 9)
			for lj in 9:
				for li in 9:
					sub[lj * 9 + li] = full[(ty * 8 + lj) * full_side + (tx * 8 + li)]
			var tile := HeightMapShape3D.new()
			tile.map_width = 9
			tile.map_depth = 9
			tile.map_data = sub
			var txf := Transform3D(Basis.from_scale(Vector3(2.0, 1.0, 2.0)), Vector3(-8.0 + 16.0 * tx, 0.0, -8.0 + 16.0 * ty))
			tiled_seam.append_array(SectorCarver.heightmap_faces_in(tile, txf, seam_query))
	t.eq("4-tile corner seam extracts exact face count with zero duplicates or gaps", tiled_seam.size(), ref_seam.size())
	var ref_merged := TerrainFaces.merge(ref_seam)
	var tiled_merged := TerrainFaces.merge(tiled_seam)
	t.eq("4-tile corner seam merges to same polygon count as single mesh", tiled_merged.size(), ref_merged.size())


func _check_hole_collar_parity() -> void:
	# 9x9 tile with a 1-cell hole at (4, 4) -> 4 NAN corners + collar for 8 surrounding border cells.
	var side := 9
	var data := PackedFloat32Array()
	data.resize(side * side)
	data.fill(10.0)
	var raw_data := data.duplicate()
	for dj in 2:
		for di in 2:
			data[(4 + dj) * side + (4 + di)] = NAN
	var hm := HeightMapShape3D.new()
	hm.map_width = side
	hm.map_depth = side
	hm.map_data = data
	var xf := Transform3D(Basis.from_scale(Vector3(2.0, 1.0, 2.0)), Vector3.ZERO)
	var query := AABB(Vector3(-10.0, 5.0, -10.0), Vector3(20.0, 10.0, 20.0))
	var hm_faces := SectorCarver.heightmap_faces_in(hm, xf, query)
	var has_nan := false
	for f in hm_faces:
		for v: Vector3 in f:
			if is_nan(v.x) or is_nan(v.y) or is_nan(v.z):
				has_nan = true
	t.check("hole-cut heightmap emits zero NAN vertices", not has_nan)
	# 64 cells total: 1 hole cell + 8 NAN-touched border cells skipped in heightmap = 55 cells * 2 tris = 110 tris.
	t.eq("hole-cut heightmap skips hole and NAN-touched border cells cleanly", hm_faces.size(), 55 * 2)
	# Adding the 8 border cells' collar triangles restores all 63 non-hole cells (126 tris), 0 duplicates.
	var collar := PackedVector3Array()
	var ox := -4.0
	var oz := -4.0
	for cj in range(3, 6):
		for ci in range(3, 6):
			if ci == 4 and cj == 4:
				continue
			var va := xf * Vector3(ox + ci, raw_data[cj * side + ci], oz + cj)
			var vb := xf * Vector3(ox + ci + 1, raw_data[cj * side + ci + 1], oz + cj)
			var vc := xf * Vector3(ox + ci, raw_data[(cj + 1) * side + ci], oz + cj + 1)
			var vd := xf * Vector3(ox + ci + 1, raw_data[(cj + 1) * side + ci + 1], oz + cj + 1)
			collar.append_array(PackedVector3Array([va, vb, vc, vb, vd, vc]))
	var combined := hm_faces.duplicate()
	for k in range(0, collar.size(), 3):
		combined.append([collar[k], collar[k + 1], collar[k + 2]])
	t.eq("heightmap + collar covers all 63 non-hole cells with zero overlap", combined.size(), 63 * 2)


func _check_park_live_carve_and_momentum() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	var source := Intent.Scripted.new()
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(1)
	var def: Resource = ClassDef.by_id("runner_gunner")
	game.run.class_def = def
	game.player.fit_class(def)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame

	var kit = game.combat.get_node("RivetKit")
	var terrain = game.ctx.terrain
	var ground = terrain.park_ground(1)
	t.check("park_dam loaded with 100 HeightMapShape3D tiles", ground != null and ground.tile_count() == ParkTerrain.TILE_COUNT
		and ground.tile_shapes(0)[0].shape is HeightMapShape3D)

	# Momentum preservation across Rivet Breach carve while PlayerBall rolls at 60, 90, and 120 Hz.
	# Use a clean park_dam runway around (-150, -350) rolling toward (+14, 0, +22) ~ 26 m/s. It must lie inside the park:
	# the game brings a ball that stays outside back to the road after a while, in one of the two rolls and not in the other.
	# Plants: --plant-slow takes 1 % of the speed with the carve, --plant-turn turns the ball 20 degrees with the crater.
	var prev_hz := Engine.physics_ticks_per_second
	var start_xz := Vector2(-150.0, -350.0)
	var start_pos := Vector3(start_xz.x, terrain.height(start_xz.x, start_xz.y) + Tuning.RADIUS + 0.08, start_xz.y)
	var launch_vel := Vector3(14.0, 0.0, 22.0)
	for metres: float in [0.0, 13.0, 26.0, 39.0]:
		var on_way := start_pos + launch_vel.normalized() * metres
		t.eq("the runway is inside the park, %d m on" % metres, terrain.astray(on_way), 0.0)
	# Settle initial stage-entry drop timers so 60 / 90 / 120 Hz control and carved rolls start identically.
	game.player.reset_to(start_pos, Vector3.ZERO)
	for _s in 60:
		await physics_frame
	# Warm the actual roll corridor. The entry pad has different nearby convex props.
	kit.warm_cycle()
	kit.terrain.finish()
	var builds_after_first: int = kit.terrain.builds
	kit.warm_cycle()
	t.eq("standing warm_cycle after initial warm triggers 0 builds", kit.terrain.builds - builds_after_first, 0)
	# Verify no HeightMapShape3D tile is in the TerrainFaces cache.
	var cached_hm := 0
	for k in ground.tile_count():
		var h: CollisionShape3D = ground.tile_shapes(k)[0]
		if not kit.terrain.cached(h.shape, h.global_transform).is_empty():
			cached_hm += 1
	t.eq("warm_cycle never caches HeightMapShape3D tiles in TerrainFaces", cached_hm, 0)

	var builds_before: int = kit.terrain.builds
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await process_frame
		await physics_frame
		await physics_frame
		var settle_ticks := maxi(8, roundi(0.25 * hz))
		var carve_tick := maxi(16, roundi(0.45 * hz))
		var total_ticks := maxi(36, roundi(0.95 * hz))

		# Control roll (no Breach carve).
		var ctrl_speeds := PackedFloat32Array()
		var ctrl_positions: Array[Vector3] = []
		game.player.reset_to(start_pos, launch_vel)
		for tick in total_ticks:
			await physics_frame
			ctrl_speeds.append(game.player.planar_velocity().length())
			ctrl_positions.append(game.player.shown_position())

		# Carved roll: identical start, fires Rivet Breach carve mid-roll on carve_tick.
		var carve_speeds := PackedFloat32Array()
		var carve_positions: Array[Vector3] = []
		var hits_before: int = kit.carve_stats["breach_hits"]
		var hz_builds_before: int = kit.terrain.builds
		game.player.reset_to(start_pos, launch_vel)
		for tick in total_ticks:
			if tick == carve_tick:
				kit.landing("foundry_cutter", game.player.shown_position(), 1.0, 1.0)
				if T.plant_active("--plant-slow"):
					game.player.set_velocity_now(game.player.state.velocity * 0.99)
			await physics_frame
			carve_speeds.append(game.player.planar_velocity().length())
			carve_positions.append(game.player.shown_position())
		var breach_hits_after: int = kit.carve_stats["breach_hits"]
		t.check("rolling Breach carve committed and hit on park_dam (%d Hz)" % hz, breach_hits_after > hits_before,
			"hits %d -> %d" % [hits_before, breach_hits_after])
		t.eq("rolling Breach carve triggered 0 TerrainFaces builds (%d Hz)" % hz, kit.terrain.builds - hz_builds_before, 0)
		var speed_before := carve_speeds[carve_tick - 1]
		var speed_on := carve_speeds[carve_tick]
		var speed_after := carve_speeds[mini(carve_tick + 5, total_ticks - 1)]
		var max_speed_diff := 0.0
		var max_pos_diff := 0.0
		for tick in range(settle_ticks, total_ticks):
			max_speed_diff = maxf(max_speed_diff, absf(carve_speeds[tick] - ctrl_speeds[tick]))
			max_pos_diff = maxf(max_pos_diff, carve_positions[tick].distance_to(ctrl_positions[tick]))
		print("MOMENTUM_BREACH hz=%d speed_before=%.3f speed_on=%.3f speed_after=%.3f ctrl_on=%.3f max_speed_diff=%.5f max_pos_diff=%.5f" % [
			hz, speed_before, speed_on, speed_after, ctrl_speeds[carve_tick], max_speed_diff, max_pos_diff])
		t.check("rolling ball is not stopped or hijacked by Breach carve (%d Hz)" % hz,
			speed_before > 18.0 and speed_on > 18.0 and speed_after > 18.0 and max_speed_diff < 0.05 and max_pos_diff < 0.05,
			"before=%.3f on=%.3f after=%.3f diff=%.5f" % [speed_before, speed_on, speed_after, max_speed_diff])

	# 3) Live ParkTerrain.carve_heights() ahead of rolling ball at 90 Hz: until the ball comes to the crater it rolls as if
	# there were none, AND heightmap_faces_in immediately sees the crater.
	Engine.physics_ticks_per_second = 90
	await process_frame
	await physics_frame
	var hf_carve_tick := roundi(0.45 * 90)
	var hf_total_ticks := roundi(1.6 * 90)
	var plain: Array[Vector3] = []
	var plain_ways: Array[Vector3] = []
	game.player.reset_to(start_pos, launch_vel)
	for tick in hf_total_ticks:
		await physics_frame
		plain.append(game.player.shown_position())
		plain_ways.append(game.player.planar_velocity())
	var crater_at := plain[hf_carve_tick + roundi(0.85 * 90)]
	var crater_xz := Vector2(crater_at.x, crater_at.z)
	var crater_box := AABB(Vector3(crater_xz.x - 4.0, -500.0, crater_xz.y - 4.0), Vector3(8.0, 1000.0, 8.0))
	var pre_min_y := _min_hm_y(kit, crater_box)
	game.player.reset_to(start_pos, launch_vel)
	var hf_speed_before := 0.0
	var hf_speed_after := 0.0
	var hf_min_y := INF
	var ctrl_min_y := INF
	var reached := false
	var compared := 0
	var off_way := 0.0
	var off_place := 0.0
	for tick in hf_total_ticks:
		ctrl_min_y = minf(ctrl_min_y, plain[tick].y)
		if tick == hf_carve_tick:
			hf_speed_before = game.player.planar_velocity().length()
			var res: Dictionary = ground.carve_heights(crater_xz, CRATER_M, 5.0)
			t.check("live carve_heights rebuilt heightmap shape(s)", int(res["shapes"]) >= 1, str(res))
			var way: Vector3 = game.player.state.velocity
			if T.plant_active("--plant-slow"):
				game.player.set_velocity_now(way * 0.99)
			if T.plant_active("--plant-turn"):
				game.player.set_velocity_now(way.rotated(Vector3.UP, deg_to_rad(20.0)))
		await physics_frame
		var at: Vector3 = game.player.shown_position()
		reached = reached or Vector2(at.x, at.z).distance_to(crater_xz) < CRATER_M + Tuning.RADIUS
		if tick >= hf_carve_tick and not reached:
			compared += 1
			off_way = maxf(off_way, game.player.planar_velocity().distance_to(plain_ways[tick]))
			off_place = maxf(off_place, at.distance_to(plain[tick]))
		if tick == hf_carve_tick:
			hf_speed_after = game.player.planar_velocity().length()
		hf_min_y = minf(hf_min_y, game.player.shown_position().y)
	var post_min_y := _min_hm_y(kit, crater_box)
	print("MOMENTUM_HEIGHTFIELD hz=90 speed_before=%.3f speed_after=%.3f pre_hm_y=%.3f post_hm_y=%.3f ball_min_y=%.3f ctrl_min_y=%.3f" % [
		hf_speed_before, hf_speed_after, pre_min_y, post_min_y, hf_min_y, ctrl_min_y])
	t.check("live carve_heights never stops or hijacks rolling ball (90 Hz)",
		hf_speed_before > 18.0 and hf_speed_after > 18.0 and absf(hf_speed_after - hf_speed_before) < 1.0,
		"before=%.3f after=%.3f" % [hf_speed_before, hf_speed_after])
	t.check("the ball rolls on for a while before it comes to the crater", compared >= 15 and reached, "%d ticks" % compared)
	t.check("until then it rolls as if there were no crater", off_way < 0.05 and off_place < 0.05,
		"velocity off by %.5f m/s, place by %.5f m" % [off_way, off_place])
	t.check("heightmap_faces_in immediately sees live carve_heights crater with 0 cache builds",
		pre_min_y - post_min_y > 3.5 and kit.terrain.builds == builds_before,
		"pre=%.3f post=%.3f builds_delta=%d" % [pre_min_y, post_min_y, kit.terrain.builds - builds_before])
	t.check("rolling ball drops into the newly carved crater",
		ctrl_min_y - hf_min_y > 1.5, "ctrl=%.3f carved=%.3f" % [ctrl_min_y, hf_min_y])

	Engine.physics_ticks_per_second = prev_hz
	kit.terrain.finish()
	game.free()


func _min_hm_y(kit, query: AABB) -> float:
	var lo := INF
	for item in kit.world_shapes_in(query, true):
		var shape: Shape3D = item[0]
		if shape is HeightMapShape3D:
			for face in SectorCarver.heightmap_faces_in(shape as HeightMapShape3D, item[1] as Transform3D, query):
				for v: Vector3 in face:
					lo = minf(lo, v.y)
	return lo

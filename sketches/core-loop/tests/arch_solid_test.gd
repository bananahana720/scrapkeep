extends SceneTree

# Checks that tailwater_window's drawn rock and its -col collision agree within 0.3 m
# in both directions in the band a ball can reach ([ground - 0.1, ground + 6.0]),
# rolls balls down the arch lane at 14, 30, and 45 m/s, and rolls balls INTO and ALONG
# the changed shelves on both abutments (east: (24,450), (24,456), (18,444); west:
# (-30,462), (-30,468), (-30,492)) at 14, 30, and 45 m/s, printing per ball:
# deepest penetration behind the drawn face, stuck yes/no (< 1 m/s for 2 s while
# steering out), and speed kept.
#
# Env:
#   ARCH_OLD_GLB=/abs/path/to/old_tailwater_window.glb  (planted fault when alone)
#   ARCH_BALLS_ONLY=1                                    (skip mesh check; with ARCH_OLD_GLB runs BEFORE rolls)

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const BAR_M := 0.3
const REACH_LO := -0.1
const REACH_HI := 6.0
const SPEEDS: Array[float] = [14.0, 30.0, 45.0]
const START_XZ := Vector2(-12.0, 442.0)
const GOAL_XZ := Vector2(0.0, 496.0)
const EXIT_Z := 490.0

# [label, hit_xz (on drawn face at ground+1.05), outward_xz]
const SHELF_SPOTS: Array = [
	["east_24_450", Vector2(24.8, 450.0), Vector2(1.0, 0.0)],
	["east_24_456", Vector2(24.0, 456.0), Vector2(1.0, 0.0)],
	["east_18_444", Vector2(18.0, 446.8), Vector2(0.0, -1.0)],
	["west_-30_462", Vector2(-29.8, 462.4), Vector2(-0.44, -0.90)],
	["west_-30_468", Vector2(-33.4, 468.0), Vector2(-1.0, 0.0)],
	["west_-30_492", Vector2(-30.0, 490.2), Vector2(0.0, 1.0)],
]

var _t := T.new("arch_solid_test")


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


static func _dist2_pt_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return ap.length_squared()
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return bp.length_squared()
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v := d1 / (d1 - d3)
		return (ap - ab * v).length_squared()
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return cp.length_squared()
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w := d2 / (d2 - d6)
		return (ap - ac * w).length_squared()
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w := (d4 - d3) / ((d4 - d3) + (d5 - d6))
		return (p - (b + (c - b) * w)).length_squared()
	var denom := 1.0 / (va + vb + vc)
	var vf := vb * denom
	var wf := vc * denom
	return (p - (a + ab * vf + ac * wf)).length_squared()


static func _make_grid(tris: Array, cell := 3.0) -> Dictionary:
	var grid := {}
	for ti in tris.size():
		var tri: Array = tris[ti]
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var x0 := int(floorf(minf(a.x, minf(b.x, c.x)) / cell))
		var x1 := int(floorf(maxf(a.x, maxf(b.x, c.x)) / cell))
		var y0 := int(floorf(minf(a.y, minf(b.y, c.y)) / cell))
		var y1 := int(floorf(maxf(a.y, maxf(b.y, c.y)) / cell))
		var z0 := int(floorf(minf(a.z, minf(b.z, c.z)) / cell))
		var z1 := int(floorf(maxf(a.z, maxf(b.z, c.z)) / cell))
		for gx in range(x0, x1 + 1):
			for gy in range(y0, y1 + 1):
				for gz in range(z0, z1 + 1):
					var key := Vector3i(gx, gy, gz)
					if not grid.has(key):
						grid[key] = []
					(grid[key] as Array).append(ti)
	return grid


static func _min_dist(p: Vector3, tris: Array, grid: Dictionary, cell := 3.0) -> float:
	var cx := int(floorf(p.x / cell))
	var cy := int(floorf(p.y / cell))
	var cz := int(floorf(p.z / cell))
	var best2 := INF
	for r in range(0, 4):
		var seen := {}
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				for dz in range(-r, r + 1):
					if maxi(absi(dx), maxi(absi(dy), absi(dz))) != r:
						continue
					var key := Vector3i(cx + dx, cy + dy, cz + dz)
					if not grid.has(key):
						continue
					for ti in grid[key]:
						if seen.has(ti):
							continue
						seen[ti] = true
						var tri: Array = tris[ti]
						var d2 := _dist2_pt_tri(p, tri[0], tri[1], tri[2])
						if d2 < best2:
							best2 = d2
		if r >= 1 and best2 <= pow(maxf(0.0, float(r - 1)) * cell, 2.0):
			return sqrt(best2)
	return sqrt(best2)


static func _ray_parity(orig: Vector3, dir: Vector3, tris: Array) -> int:
	var hits := 0
	for tri in tris:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var e1 := b - a
		var e2 := c - a
		var hvec := dir.cross(e2)
		var det := e1.dot(hvec)
		if absf(det) < 0.000001:
			continue
		var inv := 1.0 / det
		var svec := orig - a
		var u := inv * svec.dot(hvec)
		if u < 0.0 or u > 1.0:
			continue
		var q := svec.cross(e1)
		var v := inv * dir.dot(q)
		if v < 0.0 or u + v > 1.0:
			continue
		var tv := inv * e2.dot(q)
		if tv > 0.0001:
			hits += 1
	return hits


static func _inside_mesh(p: Vector3, tris: Array) -> bool:
	var odd := (_ray_parity(p, Vector3.RIGHT, tris) % 2)
	odd += (_ray_parity(p, Vector3.UP, tris) % 2)
	odd += (_ray_parity(p, Vector3.BACK, tris) % 2)
	return odd >= 2


static func _tris_from_mesh_node(node: Node, xf: Transform3D) -> Array:
	var out: Array = []
	var mi := node as MeshInstance3D
	if mi == null or mi.mesh == null:
		return out
	var faces: PackedVector3Array = mi.mesh.get_faces()
	for i in range(0, faces.size() - 2, 3):
		out.append([xf * faces[i], xf * faces[i + 1], xf * faces[i + 2]])
	return out


func _max_gap(src_tris: Array, dst_tris: Array, terrain) -> Dictionary:
	var grid := _make_grid(dst_tris)
	var worst := 0.0
	var over := 0
	var count := 0
	var worst_at := Vector3.ZERO
	for tri in src_tris:
		var a: Vector3 = tri[0]
		var b: Vector3 = tri[1]
		var c: Vector3 = tri[2]
		var m := (a + b + c) / 3.0
		var gm := float(terrain.height(m.x, m.z))
		if m.y < gm + REACH_LO or m.y > gm + REACH_HI:
			continue
		count += 1
		var d := _min_dist(m, dst_tris, grid)
		var pt_w := m
		for pt: Vector3 in [a, b, c]:
			var gp := float(terrain.height(pt.x, pt.z))
			if pt.y >= gp + REACH_LO and pt.y <= gp + REACH_HI:
				var dp := _min_dist(pt, dst_tris, grid)
				if dp > d:
					d = dp
					pt_w = pt
		if d > worst:
			worst = d
			worst_at = pt_w
		if d > BAR_M:
			over += 1
	return {"count": count, "over": over, "max": worst, "at": worst_at}


func _load_alt_scene(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		return null
	return doc.generate_scene(state) as Node3D


func _steer(stick, player, way: Vector3) -> void:
	var look: Basis = player.drive_basis
	stick.hold.move = Vector2(
		way.x * look.x.x + way.z * look.x.z,
		-(way.x * look.z.x + way.z * look.z.z)
	).limit_length()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await _frames(1)
	await _frames(5)
	game.ctx.calm = true
	var stick := Intent.Scripted.new()
	game.player.source = stick
	game.screen_key(KEY_1)
	game.flow.take_start_pick(0)
	game.bot_driven = false
	game.run.set_max_hp(99999.0)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(20)
	var props: Node = game.presentation.park_props
	for i in 1800:
		if props.is_built():
			break
		await _frames(1)
	await _frames(10)

	var arch: Node3D = game.ctx.terrain.park_rows(1).get_node_or_null("Park_tailwater_window") as Node3D
	if not _t.check("Park_tailwater_window exists", arch != null):
		quit(_t.verdict())
		return

	var balls_only := OS.get_environment("ARCH_BALLS_ONLY") == "1"
	var old_glb := OS.get_environment("ARCH_OLD_GLB")
	var xf := arch.global_transform
	var packed: PackedScene = load("res://assets/models/park/tailwater_window.glb") as PackedScene
	var cur_root: Node3D = packed.instantiate() as Node3D
	var cur_drawn_tris := _tris_from_mesh_node(cur_root.find_child("tailwater_window", true, false), xf)
	var cur_col_tris := _tris_from_mesh_node(cur_root.find_child("tailwater_window-col", true, false), xf)
	cur_root.free()

	if not balls_only:
		var drawn_tris := cur_drawn_tris
		var col_tris := cur_col_tris
		if old_glb != "":
			var alt_root := _load_alt_scene(old_glb)
			if not _t.check("planted old GLB loads", alt_root != null, old_glb):
				quit(_t.verdict())
				return
			drawn_tris = _tris_from_mesh_node(alt_root.find_child("tailwater_window", true, false), xf)
			col_tris = _tris_from_mesh_node(alt_root.find_child("tailwater_window-col", true, false), xf)
			alt_root.free()
		_t.check("tailwater_window has drawn and -col meshes", drawn_tris.size() > 0 and col_tris.size() > 0,
			"drawn=%d col=%d" % [drawn_tris.size(), col_tris.size()])
		var d2c := _max_gap(drawn_tris, col_tris, game.ctx.terrain)
		var c2d := _max_gap(col_tris, drawn_tris, game.ctx.terrain)
		_t.check("drawn and solid agree on the arch (drawn->col <= %.1f m)" % BAR_M, int(d2c["over"]) == 0,
			"reach=%d over=%d max=%.3f m at=%s" % [int(d2c["count"]), int(d2c["over"]), float(d2c["max"]), str(d2c["at"])])
		_t.check("drawn and solid agree on the arch (col->drawn <= %.1f m)" % BAR_M, int(c2d["over"]) == 0,
			"reach=%d over=%d max=%.3f m at=%s" % [int(c2d["count"]), int(c2d["over"]), float(c2d["max"]), str(c2d["at"])])

	if old_glb == "" or balls_only:
		var swap_root: Node3D = null
		var tag := "AFTER"
		if old_glb != "" and balls_only:
			tag = "BEFORE"
			swap_root = _load_alt_scene(old_glb)
			var old_col := swap_root.find_child("tailwater_window-col", true, false) as MeshInstance3D if swap_root != null else null
			var body := arch.find_child("Collider", true, false) as StaticBody3D
			if _t.check("old GLB -col swaps onto arch for BEFORE roll", old_col != null and old_col.mesh != null and body != null):
				for cs: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
					cs.shape = old_col.mesh.create_trimesh_shape()
			await _frames(4)

		# 1) Lane rolls through the arch at 14, 30, 45 m/s.
		var lane2 := (GOAL_XZ - START_XZ).normalized()
		var lane3 := Vector3(lane2.x, 0.0, lane2.y)
		for speed: float in SPEEDS:
			var sy := float(game.ctx.terrain.height(START_XZ.x, START_XZ.y)) + 1.05
			game.player.reset_to(Vector3(START_XZ.x, sy, START_XZ.y), lane3 * speed)
			var passed := false
			var max_above := -INF
			var min_speed := INF
			var end_pos := Vector3.ZERO
			for tick in 360:
				_steer(stick, game.player, lane3)
				await physics_frame
				var p: Vector3 = game.player.shown_position()
				var g := float(game.ctx.terrain.height(p.x, p.z))
				max_above = maxf(max_above, p.y - g)
				min_speed = minf(min_speed, game.player.state.velocity.length())
				end_pos = p
				if p.z >= EXIT_Z:
					passed = true
					break
			stick.hold.move = Vector2.ZERO
			_t.check("%s lane ball clears arch at %.0f m/s" % [tag, speed], passed,
				"end=%s min_v=%.1f max_above=%.2f" % [str(end_pos.snapped(Vector3.ONE * 0.1)), min_speed, max_above])
			_t.check("%s lane ball not thrown above 6 m at %.0f m/s" % [tag, speed], max_above <= 6.0,
				"max_above=%.2f m" % max_above)
			print("ARCH_ROLL %s v=%.0f passed=%s end=%s min_v=%.1f max_above=%.2f" % [
				tag, speed, passed, str(end_pos.snapped(Vector3.ONE * 0.1)), min_speed, max_above])

		# 2) Shelf rolls INTO and ALONG both abutments (6 spots x 2 dirs x 3 speeds = 36 rolls).
		var drawn_grid := _make_grid(cur_drawn_tris)
		for entry in SHELF_SPOTS:
			var spot_name: String = String(entry[0])
			var hit_xz: Vector2 = entry[1]
			var out2: Vector2 = (entry[2] as Vector2).normalized()
			var tang2 := Vector2(-out2.y, out2.x)
			var out3 := Vector3(out2.x, 0.0, out2.y)
			for mode: String in ["into", "along"]:
				var start2: Vector2 = hit_xz + out2 * 9.0 if mode == "into" else hit_xz + out2 * 1.4 - tang2 * 9.0
				var drive2: Vector2 = -out2 if mode == "into" else tang2
				var drive3 := Vector3(drive2.x, 0.0, drive2.y)
				for speed: float in SPEEDS:
					var sy := float(game.ctx.terrain.height(start2.x, start2.y)) + 1.05
					game.player.reset_to(Vector3(start2.x, sy, start2.y), drive3 * speed)
					var deepest := 0.0
					var slow_run := 0
					var max_slow_run := 0
					var end_v := 0.0
					for tick in 222: # 1.2 s approach + 2.5 s steer out
						_steer(stick, game.player, drive3 if tick < 72 else out3)
						await physics_frame
						var p: Vector3 = game.player.shown_position()
						var spd := float(game.player.state.velocity.length())
						end_v = spd
						if tick >= 72:
							if spd < 1.0:
								slow_run += 1
								if slow_run > max_slow_run:
									max_slow_run = slow_run
							else:
								slow_run = 0
						# Sample deepest penetration inside the closed drawn mesh.
						if p.distance_to(Vector3(hit_xz.x, p.y, hit_xz.y)) <= 16.0 and (tick % 3 == 0):
							var d_face := _min_dist(p, cur_drawn_tris, drawn_grid)
							if d_face <= 4.5 and _inside_mesh(p, cur_drawn_tris):
								deepest = maxf(deepest, d_face)
					stick.hold.move = Vector2.ZERO
					var stuck := max_slow_run >= 120
					var kept_pct := int(roundf(100.0 * end_v / maxf(speed, 0.1)))
					print("ARCH_SHELF %s spot=%s dir=%s v=%.0f deepest=%.2f stuck=%s kept=%d%% end_v=%.1f" % [
						tag, spot_name, mode, speed, deepest, "yes" if stuck else "no", kept_pct, end_v])
					if tag == "AFTER":
						_t.check("AFTER %s %s %.0f m/s stays outside drawn face (<= 0.3 m)" % [spot_name, mode, speed],
							deepest <= BAR_M, "deepest=%.2f m" % deepest)
						_t.check("AFTER %s %s %.0f m/s is not stuck" % [spot_name, mode, speed],
							not stuck, "max_slow_ticks=%d" % max_slow_run)
		if swap_root != null:
			swap_root.free()

	quit(_t.verdict())

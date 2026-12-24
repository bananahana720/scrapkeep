extends SceneTree

# F287: ground marks laid over steep walls (>74 deg, GroundMark.CLIFF_Y / Reach.CLIFF_Y = 0.28)
# end cleanly 0.2 m (Reach.FILL_M) above the wall foot with no vertical strips or teeth, refined to
# at most 0.25 m. Walls gentler than 74 deg (including 70 deg and 55 deg banks) stay fully painted
# with no holes; flat ground and Brindle's bank are triangle-for-triangle identical.

const T := preload("res://tests/support/t.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const GroundMark := preload("res://src/combat/ground_mark.gd")
const Ground := preload("res://src/combat/ground.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Parks := preload("res://src/core/park_defs.gd")
const Palette := preload("res://src/core/palette.gd")
const Reach := preload("res://src/combat/reach.gd")
const Arena := preload("res://src/boss/arena.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const LIFT := 0.035
const FOOT := 4.0

var _t := T.new("marks_at_walls_test")


class WallFloor extends RefCounted:
	var deg := 85.0
	var tan_a := 0.0

	func _init(angle_deg: float) -> void:
		deg = angle_deg
		tan_a = tan(deg_to_rad(angle_deg))

	func height(x: float, _z: float) -> float:
		return 0.0 if x <= FOOT else (x - FOOT) * tan_a


class DropFloor extends RefCounted:
	var top_y := 10.0
	var top_x := 4.0
	var tan_a := 0.0
	var bot_x := 0.0

	func _init(angle_deg: float, drop_m: float, start_x := 4.0) -> void:
		top_y = drop_m
		top_x = start_x
		tan_a = tan(deg_to_rad(angle_deg))
		bot_x = top_x + drop_m / tan_a

	func height(x: float, _z: float) -> float:
		if x <= top_x:
			return top_y
		if x >= bot_x:
			return 0.0
		return top_y - (x - top_x) * tan_a


class LowWallFloor extends RefCounted:
	var height_m := 0.8
	var top_x := 4.0
	var tan_a := 0.0
	var end_x := 0.0

	func _init(step_m: float, angle_deg: float, start_x := 4.0) -> void:
		height_m = step_m
		top_x = start_x
		tan_a = tan(deg_to_rad(angle_deg))
		end_x = top_x + step_m / tan_a

	func height(x: float, _z: float) -> float:
		if x <= top_x:
			return 0.0
		if x >= end_x:
			return height_m
		return (x - top_x) * tan_a


class FlatFloor extends RefCounted:
	func height(_x: float, _z: float) -> float:
		return 0.0


class BowlFloor extends RefCounted:
	func height(x: float, z: float) -> float:
		var r := Vector2(x, z).length()
		var t := clampf((r - Arena.FLOOR_R) / (Arena.BANK_R - Arena.FLOOR_R), 0.0, 1.0)
		return Arena.BANK_H * t * t


class Flow:
	var in_arena := false


class Ctx:
	var terrain
	var flow := Flow.new()
	var boss = null


func _initialize() -> void:
	_run.call_deferred()


func _point_in_tri_xz(p: Vector2, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var v0 := Vector2(c.x - a.x, c.z - a.z)
	var v1 := Vector2(b.x - a.x, b.z - a.z)
	var v2 := p - Vector2(a.x, a.z)
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d11 := v1.dot(v1)
	var denom := d00 * d11 - d01 * d01
	if absf(denom) <= 1e-10:
		return false
	var d20 := v2.dot(v0)
	var d21 := v2.dot(v1)
	var u := (d11 * d20 - d01 * d21) / denom
	var v := (d00 * d21 - d01 * d20) / denom
	return u >= -0.002 and v >= -0.002 and u + v <= 1.002


func _covered(tris: PackedVector3Array, p: Vector2) -> bool:
	for i in range(0, tris.size(), 3):
		if _point_in_tri_xz(p, tris[i], tris[i + 1], tris[i + 2]):
			return true
	return false


func _lane_mark(centre: Vector3, dir: Vector3, length: float, half_w: float) -> Dictionary:
	var desc := {"type": Threat.Type.LANE, "form": "lane", "centre": centre, "dir": dir,
		"back": 0.0, "length": length, "half_width": half_w, "reach": 2.0,
		"tone": Palette.HAZARD, "progress": 0.0, "live": false}
	for m: Dictionary in Threat.marks(desc, false):
		if m.layer == "fill":
			return m
	return {}


func _check_wall_85() -> void:
	var wall := WallFloor.new(85.0)
	var g := func(p: Vector3) -> float: return wall.height(p.x, p.z)
	var mark := _lane_mark(Vector3(-2.0, 0.0, 0.0), Vector3.RIGHT, 12.0, 3.0)
	var fitted: Array = GroundMark.new().fit([mark], g, Callable(), LIFT)
	var tris: PackedVector3Array = fitted[0].tris

	var max_wall_y := -INF
	var max_foot_edge := 0.0
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var ya := float(g.call(a))
		var yb := float(g.call(b))
		var yc := float(g.call(c))
		var tri_max := maxf(ya, maxf(yb, yc))
		if tri_max > max_wall_y:
			max_wall_y = tri_max
		if tri_max > 0.01:
			for e: Array in [[a, b], [b, c], [c, a]]:
				var p0: Vector3 = e[0]
				var p1: Vector3 = e[1]
				if float(g.call(p0)) > 0.01 and float(g.call(p1)) > 0.01:
					max_foot_edge = maxf(max_foot_edge, Vector2(p0.x - p1.x, p0.z - p1.z).length())

	var floor_holes := 0
	for ix in range(-15, 39):
		var x := float(ix) * 0.1
		if x < -1.8 or x > FOOT - 0.05:
			continue
		for iz in range(-28, 29, 4):
			var z := float(iz) * 0.1
			if not _covered(tris, Vector2(x, z)):
				floor_holes += 1

	_t.check("85 deg wall: no paint above 0.2 m foot (keeps foot painted)",
		not tris.is_empty() and max_wall_y >= 0.10 and max_wall_y <= Reach.FILL_M + 0.02,
		"tris=%d max_wall_y=%.4f m (limit %.2f m)" % [tris.size() / 3, max_wall_y, Reach.FILL_M])
	_t.check("85 deg wall: no holes on the floor side",
		floor_holes == 0, "holes=%d" % floor_holes)
	_t.check("85 deg wall: cut edge segments <= 0.25 m",
		max_foot_edge <= 0.255, "max_foot_edge=%.4f m" % max_foot_edge)


func _check_drop_85() -> void:
	# 85 deg drop of 10 m with flat floor above (x <= 4.0, y=10) and below (x >= 4.875, y=0).
	var drop := DropFloor.new(85.0, 10.0, FOOT)
	var g := func(p: Vector3) -> float: return drop.height(p.x, p.z)
	var mark := _lane_mark(Vector3(-2.0, 10.0, 0.0), Vector3.RIGHT, 12.0, 3.0)
	var fitted: Array = GroundMark.new().fit([mark], g, Callable(), LIFT)
	var tris: PackedVector3Array = fitted[0].tris

	var mid_band_hits := 0
	var max_cut_edge := 0.0
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var ya := float(g.call(a))
		var yb := float(g.call(b))
		var yc := float(g.call(c))
		for vy: float in [ya, yb, yc]:
			if vy > Reach.FILL_M + 0.02 and vy < drop.top_y - Reach.FILL_M - 0.02:
				mid_band_hits += 1
		var edge_on_face := false
		for vy: float in [ya, yb, yc]:
			if vy > 0.01 and vy < drop.top_y - 0.01:
				edge_on_face = true
		if edge_on_face:
			for e: Array in [[a, b], [b, c], [c, a]]:
				var p0: Vector3 = e[0]
				var p1: Vector3 = e[1]
				if (float(g.call(p0)) > 0.01 and float(g.call(p0)) < drop.top_y - 0.01) \
						and (float(g.call(p1)) > 0.01 and float(g.call(p1)) < drop.top_y - 0.01):
					max_cut_edge = maxf(max_cut_edge, Vector2(p0.x - p1.x, p0.z - p1.z).length())

	var upper_holes := 0
	for ix in range(-15, 39):
		var x := float(ix) * 0.1
		if x < -1.8 or x > drop.top_x - 0.05:
			continue
		for iz in range(-28, 29, 4):
			if not _covered(tris, Vector2(x, float(iz) * 0.1)):
				upper_holes += 1
	var lower_holes := 0
	for ix in range(50, 96):
		var x := float(ix) * 0.1
		if x < drop.bot_x + 0.05 or x > 9.6:
			continue
		for iz in range(-28, 29, 4):
			if not _covered(tris, Vector2(x, float(iz) * 0.1)):
				lower_holes += 1

	_t.check("85 deg drop: no paint on face beyond 0.2 m of either edge",
		not tris.is_empty() and mid_band_hits == 0,
		"tris=%d mid_band_verts=%d" % [tris.size() / 3, mid_band_hits])
	_t.check("85 deg drop: no holes in upper or lower floor",
		upper_holes == 0 and lower_holes == 0,
		"upper_holes=%d lower_holes=%d" % [upper_holes, lower_holes])
	_t.check("85 deg drop: cut edge segments <= 0.25 m",
		max_cut_edge <= 0.255, "max_cut_edge=%.4f m" % max_cut_edge)


func _check_low_ledge_and_low_wall() -> void:
	# Low ledge (0.18 m <= 0.2 m): stays painted whole with zero holes.
	var ledge := LowWallFloor.new(0.18, 85.0, 3.0)
	var lg := func(p: Vector3) -> float: return ledge.height(p.x, p.z)
	var lmark := _lane_mark(Vector3(-2.0, 0.0, 0.0), Vector3.RIGHT, 12.0, 3.0)
	var lfitted: Array = GroundMark.new().fit([lmark], lg, Callable(), LIFT)
	var ltris: PackedVector3Array = lfitted[0].tris
	var lholes := 0
	for ix in range(-15, 95, 3):
		var x := float(ix) * 0.1
		for iz in range(-26, 27, 6):
			if not _covered(ltris, Vector2(x, float(iz) * 0.1)):
				lholes += 1
	_t.check("low ledge (0.18 m <= 0.2 m): stays painted whole with zero holes",
		not ltris.is_empty() and lholes == 0, "tris=%d holes=%d" % [ltris.size() / 3, lholes])

	# Low wall (0.8 m < 1 m, 85 deg) with floor on both sides inside one 2 m cell.
	var low := LowWallFloor.new(0.8, 85.0, 3.0)
	var wg := func(p: Vector3) -> float: return low.height(p.x, p.z)
	var wmark := _lane_mark(Vector3(-2.0, 0.0, 0.0), Vector3.RIGHT, 12.0, 3.0)
	var wfitted: Array = GroundMark.new().fit([wmark], wg, Callable(), LIFT)
	var wtris: PackedVector3Array = wfitted[0].tris
	var mid_verts := 0
	for i in range(0, wtris.size(), 3):
		for v: Vector3 in [wtris[i], wtris[i + 1], wtris[i + 2]]:
			var vy := float(wg.call(v))
			if vy > Reach.FILL_M + 0.02 and vy < 0.8 - Reach.FILL_M - 0.02:
				mid_verts += 1
	var holes_lo := 0
	var holes_hi := 0
	for iz in range(-26, 27, 6):
		var z := float(iz) * 0.1
		for x: float in [0.0, 1.5, 2.85]:
			if not _covered(wtris, Vector2(x, z)):
				holes_lo += 1
		for x: float in [3.2, 5.0, 8.0]:
			if not _covered(wtris, Vector2(x, z)):
				holes_hi += 1
	_t.check("low 85 deg wall (0.8 m in one 2 m cell): both floors painted, middle band bare",
		not wtris.is_empty() and mid_verts == 0 and holes_lo == 0 and holes_hi == 0,
		"tris=%d mid_verts=%d holes_lo=%d holes_hi=%d" % [wtris.size() / 3, mid_verts, holes_lo, holes_hi])


func _check_wholly_on_cliff() -> void:
	var wall := WallFloor.new(85.0)
	var g := func(p: Vector3) -> float: return wall.height(p.x, p.z)
	var mark := _lane_mark(Vector3(10.0, 0.0, 0.0), Vector3.RIGHT, 10.0, 3.0)
	var fitted: Array = GroundMark.new().fit([mark], g, Callable(), LIFT)
	var tris: PackedVector3Array = fitted[0].tris
	_t.check("mark wholly on 85 deg cliff: draws nothing with no error",
		tris.is_empty(), "tris=%d" % (tris.size() / 3))


func _check_gentle_wall(angle_deg: float, label: String) -> void:
	var wall := WallFloor.new(angle_deg)
	var g := func(p: Vector3) -> float: return wall.height(p.x, p.z)
	var mark := _lane_mark(Vector3(-2.0, 0.0, 0.0), Vector3.RIGHT, 12.0, 3.0)
	var fitted: Array = GroundMark.new().fit([mark], g, Callable(), LIFT)
	var tris: PackedVector3Array = fitted[0].tris
	var holes := 0
	var total := 0
	for ix in range(-18, 99, 3):
		var x := float(ix) * 0.1
		for iz in range(-27, 28, 5):
			var z := float(iz) * 0.1
			total += 1
			if not _covered(tris, Vector2(x, z)):
				holes += 1
	_t.check("%s: fully painted with zero holes" % label,
		not tris.is_empty() and holes == 0,
		"tris=%d holes=%d/%d" % [tris.size() / 3, holes, total])


func _check_flat_identical() -> void:
	var flat := FlatFloor.new()
	var g := func(p: Vector3) -> float: return flat.height(p.x, p.z)
	var mark := _lane_mark(Vector3(0.0, 0.0, 0.0), Vector3.RIGHT, 12.0, 3.0)
	var fitted: Array = GroundMark.new().fit([mark], g, Callable(), LIFT)
	_t.check("flat ground: triangle-for-triangle identical",
		fitted[0].tris == mark.tris, "got=%d want=%d" % [fitted[0].tris.size(), mark.tris.size()])


func _check_brindle_bank() -> void:
	var bowl := BowlFloor.new()
	var g := func(p: Vector3) -> float: return bowl.height(p.x, p.z)
	var desc := {"type": Threat.Type.INSTANT, "form": "radial", "centre": Vector3.ZERO,
		"r_in": Arena.FLOOR_R - 2.0, "r_out": Arena.BANK_R - 3.0, "a0": 0.0, "a1": 1.2,
		"reach": 3.0, "tone": Palette.HAZARD, "progress": 0.0, "live": false}
	var mark := {}
	for m: Dictionary in Threat.marks(desc, false):
		if m.layer == "fill":
			mark = m
			break
	var fitted: Array = GroundMark.new().fit([mark], g, Callable(), LIFT)
	var tris: PackedVector3Array = fitted[0].tris
	var steepest_deg := 0.0
	for i in range(0, tris.size(), 3):
		var a := Vector3(tris[i].x, float(g.call(tris[i])), tris[i].z)
		var b := Vector3(tris[i + 1].x, float(g.call(tris[i + 1])), tris[i + 1].z)
		var c := Vector3(tris[i + 2].x, float(g.call(tris[i + 2])), tris[i + 2].z)
		var n := (b - a).cross(c - a)
		if n.length_squared() > 1e-10:
			var ny := absf(n.y) / n.length()
			var ang := rad_to_deg(acos(clampf(ny, 0.0, 1.0)))
			steepest_deg = maxf(steepest_deg, ang)
	var min_expected_ny := cos(deg_to_rad(74.0))
	_t.check("Brindle's bank: flatter than 74 deg everywhere (lava loses no triangle)",
		steepest_deg < 74.0 and cos(deg_to_rad(steepest_deg)) >= GroundMark.CLIFF_Y and tris.size() >= mark.tris.size(),
		"steepest=%.2f deg (limit 74 deg, min_ny=%.4f) tris=%d src=%d" % [steepest_deg, min_expected_ny, tris.size() / 3, mark.tris.size() / 3])


func _ground_ny(g: Callable, p: Vector3) -> float:
	var h := 0.25
	var gx := (float(g.call(p + Vector3(h, 0.0, 0.0))) - float(g.call(p - Vector3(h, 0.0, 0.0)))) / (2.0 * h)
	var gz := (float(g.call(p + Vector3(0.0, 0.0, h))) - float(g.call(p - Vector3(0.0, 0.0, h)))) / (2.0 * h)
	return 1.0 / sqrt(1.0 + gx * gx + gz * gz)


func _check_flume_drum() -> void:
	SimClock.ticks = true
	var holder := Node3D.new()
	root.add_child(holder)
	var terrain := Terrain.new(Parks)
	terrain.build(holder)
	var flume_stage := -1
	var drum := Vector2(230.0, 480.0)
	for row in Parks.DEFS:
		var m = terrain.map_for(row.stage)
		if m == null or not ("park" in m):
			continue
		for pr: Dictionary in m.park.get("park_rows", []):
			if String(pr.get("id", "")) == "head_house_drum":
				flume_stage = int(row.stage)
				var at_arr: Array = pr["at"]
				drum = Vector2(float(at_arr[0]), float(at_arr[1]))
				break
		if flume_stage >= 0:
			break
	if flume_stage < 0:
		_t.check("Pump Warden drum real map loaded", false, "head_house_drum not found")
		holder.free()
		SimClock.ticks = false
		return
	terrain.use(flume_stage)
	var ctx := Ctx.new()
	ctx.terrain = terrain
	var ground := Ground.new(ctx)
	var one := func(p: Vector3) -> float: return Telegraph.ground_under(ground, p)
	var many: Callable = ground.heights if ground.has_method("heights") else Callable()

	# Find the steepest rock-wall edge around the Pump Warden's head_house_drum.
	var best_at := Vector3(230.0, 0.0, 480.0)
	var best_dir := Vector3.RIGHT
	var best_ny := 1.0
	for k in 24:
		var ang := TAU * float(k) / 24.0
		var dir2 := Vector2(cos(ang), sin(ang))
		for r: float in [24.0, 28.0, 32.0, 36.0, 40.0, 44.0]:
			var pt := drum + dir2 * r
			var p3 := Vector3(pt.x, float(one.call(Vector3(pt.x, 0.0, pt.y))), pt.y)
			var ny := _ground_ny(one, p3)
			if ny < best_ny:
				best_ny = ny
				best_at = p3
				best_dir = Vector3(dir2.x, 0.0, dir2.y)

	var lane_start := best_at - best_dir * 8.0
	lane_start.y = float(one.call(lane_start))
	var lane := Telegraph.lane(holder, ground, Threat.Type.LANE, lane_start, best_dir, 16.0, 6.0)
	lane.set_progress(0.5)
	var fill_mark := _lane_mark(lane_start, best_dir, 16.0, 3.0)
	var fitted: Array = GroundMark.new().fit([fill_mark], one, many, LIFT)
	var tris: PackedVector3Array = fitted[0].tris

	var checked := 0
	var uncovered := 0
	var max_slope_deg := rad_to_deg(acos(clampf(best_ny, 0.0, 1.0)))
	var side := Vector3.UP.cross(best_dir).normalized()
	for s_i in range(0, 16):
		var along := float(s_i) + 0.5
		for l_i in range(-2, 3):
			var lat := float(l_i) * 1.1
			var p := lane_start + best_dir * along + side * lat
			p.y = float(one.call(p))
			var ny := _ground_ny(one, p)
			if ny >= GroundMark.CLIFF_Y and lane.contains(p):
				checked += 1
				if not _covered(tris, Vector2(p.x, p.z)):
					uncovered += 1

	_t.check("Flume Pump Warden drum: every hit spot up to 74 deg is painted",
		checked > 0 and uncovered == 0,
		"spot=%s steepest=%.1f deg checked=%d uncovered=%d tris=%d" % [
			str(best_at.snapped(Vector3(0.1, 0.1, 0.1))), max_slope_deg, checked, uncovered, tris.size() / 3])
	holder.free()
	SimClock.ticks = false


func _run() -> void:
	Threat.reset_for_tests()
	_check_wall_85()
	_check_drop_85()
	_check_low_ledge_and_low_wall()
	_check_wholly_on_cliff()
	_check_gentle_wall(70.0, "70 deg wall")
	_check_gentle_wall(55.0, "55 deg bank")
	_check_flat_identical()
	_check_brindle_bank()
	_check_flume_drum()
	Threat.reset_for_tests()
	quit(_t.verdict())

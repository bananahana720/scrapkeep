extends SceneTree

const WorkMachines := preload("res://src/presentation/work_machines.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const Terrain := preload("res://src/world/terrain.gd")

const LINE_CLEAR_M := 25.0
const TIP_CLEAR_M := 20.0
const ROW_CLEAR_M := 4.0
const HOME_CLEAR_M := 25.0
const TALL_M := 15.0
const TALL_CLEAR_M := 30.0
const RING_CLEAR_M := 40.0
const SIGHT_M := 160.0
const SIGHT_SHARE := 0.5
const NEAR_SEEN_M := {"derrick": 100.0, "sluice": 75.0, "conveyor": 75.0}
const PROP_BLOCK_M := 1.5
const EYE_M := 4.0
const MID_M := 12.0
const FOOT_SPREAD_M := 2.5

func _initialize() -> void:
	_main.call_deferred()

func _main() -> void:
	pass

func _lines(park: Dictionary) -> Array:
	var out := []
	var path := "res://assets/park/%s/lines.json" % park.get("map", "")
	var sites := {}
	for row in park.get("park_rows", []):
		sites[row.id] = row
	var read := ParkSchema.read_file(path)
	for pilot in read.data.get("pilots", {}).values():
		var points := []
		for point in pilot.get("waypoints", []):
			if point is Array:
				points.append(Vector2(float(point[0]), float(point[1])))
			elif point == "drop_in":
				points.append(Vector2(float(park.spawn.at[0]), float(park.spawn.at[1])))
			elif point == "landmark":
				points.append(Vector2(float(park.landmark.beacon[0]), float(park.landmark.beacon[1])))
			elif sites.has(point):
				points.append(Vector2(float(sites[point].at[0]), float(sites[point].at[1])))
			else:
				for activity in park.get("activity_rows", []):
					if activity.id == point:
						points.append(Vector2(float(activity.at[0]), float(activity.at[1])))
		out.append(points)
	return out


func _line_gap(at: Vector2, lines: Array) -> float:
	var best := INF
	for points in lines:
		for i in points.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(at, points[i], points[i + 1])
			best = minf(best, at.distance_to(q))
	return best


func _row_gap(at: Vector2, row: Dictionary) -> float:
	var yaw := deg_to_rad(float(row.yaw_deg))
	var d := at - Vector2(float(row.at[0]), float(row.at[1]))
	var local := Vector2(d.x * cos(yaw) - d.y * sin(yaw), d.x * sin(yaw) + d.y * cos(yaw))
	var half := Vector2(float(row.size[0]), float(row.size[2])) / 2.0
	return Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.y) - half.y, 0.0)).length()


var _scatter: Array = []


func _scatter_of(map_id: String, map, heights: PackedFloat32Array) -> Array:
	var ground := func(x: float, z: float, lift: float) -> Vector3: return Vector3(x, Terrain._grid_height(heights, x, z) + lift, z)
	var ready := ParkProps.prepare(map_id, map, ground, ParkProps.stage_of(map_id), false)
	var out := []
	for inst in ready.get("list", []):
		if float(inst.height) >= PROP_BLOCK_M:
			out.append({"pos": inst.pos, "radius": float(inst.radius), "height": float(inst.height)})
	return out


func _judge(row: Dictionary, park: Dictionary, lines: Array, heights: PackedFloat32Array) -> Dictionary:
	var foot := WorkMachines.footprint(row)
	var tips := WorkMachines.reach(row)
	var out := {"rows": [], "tall": []}
	var lo := INF
	var hi := -INF
	var foot_gap := INF
	for p in foot:
		foot_gap = minf(foot_gap, _line_gap(p, lines))
		var y := Terrain._grid_height(heights, p.x, p.y)
		lo = minf(lo, y)
		hi = maxf(hi, y)
	out.spread = hi - lo
	out.foot_gap = foot_gap
	if not tips.is_empty():
		var tip_gap := INF
		for p in tips:
			tip_gap = minf(tip_gap, _line_gap(p, lines))
		out.tip_gap = tip_gap
	var home_gap := INF
	for home in park.home_rows:
		for park_row in park.park_rows:
			if park_row.id == home.site:
				for p in foot:
					home_gap = minf(home_gap, _row_gap(p, park_row))
	out.home_gap = home_gap
	var beacon := Vector2(float(park.landmark.beacon[0]), float(park.landmark.beacon[1]))
	out.beacon_gap = row.at.distance_to(beacon)
	out.ring = float(park.landmark.reach_m) + RING_CLEAR_M
	var seen := _seen_from_lines(row, lines, heights)
	out.seen = seen.x
	out.samples = int(seen.y)
	out.near_seen = seen.z
	out.props_inside = []
	var hull := Geometry2D.convex_hull(foot + tips)
	for prop in _scatter:
		var p2 := Vector2(prop.pos.x, prop.pos.z)
		if Geometry2D.is_point_in_polygon(p2, hull):
			out.props_inside.append("%.0f,%.0f" % [p2.x, p2.y])
	var all := Array(foot) + Array(tips)
	for park_row in park.park_rows:
		if park_row.element == "ground" or maxf(float(park_row.size[0]), float(park_row.size[2])) > 300.0:
			continue
		var near := INF
		for p in all:
			near = minf(near, _row_gap(p, park_row))
		if near < ROW_CLEAR_M:
			out.rows.append(park_row.id)
		elif float(park_row.size[1]) >= TALL_M and near < TALL_CLEAR_M:
			out.tall.append(park_row.id)
	return out


func _seen_from_lines(row: Dictionary, lines: Array, heights: PackedFloat32Array) -> Vector3:
	var at: Vector2 = row.at
	var target := Vector3(at.x, Terrain._grid_height(heights, at.x, at.y) + MID_M, at.y)
	var props := _scatter.filter(func(prop): return Vector2(prop.pos.x, prop.pos.z).distance_to(at) < SIGHT_M + 10.0)
	var total := 0
	var clear := 0
	var nearest := INF
	for points in lines:
		for i in points.size() - 1:
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			var n := maxi(1, int(a.distance_to(b) / 4.0))
			for k in n:
				var q := a.lerp(b, float(k) / n)
				if q.distance_to(at) > SIGHT_M:
					continue
				total += 1
				var eye := Vector3(q.x, Terrain._grid_height(heights, q.x, q.y) + EYE_M, q.y)
				if _sight_clear(eye, target, heights, props):
					clear += 1
					nearest = minf(nearest, q.distance_to(at))
	return Vector3(float(clear) / maxi(total, 1), total, nearest)


func _sight_clear(eye: Vector3, target: Vector3, heights: PackedFloat32Array, props: Array) -> bool:
	var steps := int(eye.distance_to(target) / 2.0)
	for j in range(1, steps):
		var p := eye.lerp(target, float(j) / steps)
		if Terrain._grid_height(heights, p.x, p.z) > p.y:
			return false
	var e2 := Vector2(eye.x, eye.z)
	var t2 := Vector2(target.x, target.z)
	for prop in props:
		var c := Vector2(prop.pos.x, prop.pos.z)
		var q := Geometry2D.get_closest_point_to_segment(c, e2, t2)
		if q.distance_to(c) > prop.radius:
			continue
		var y := lerpf(eye.y, target.y, e2.distance_to(q) / maxf(e2.distance_to(t2), 0.001))
		if y < prop.pos.y + prop.height:
			return false
	return true


func _span(kind: String, channel: String) -> Vector2:
	var span := Vector2(INF, -INF)
	var start: Dictionary = WorkMachines.KINDS[kind].get("start", {})
	if start.has(channel):
		span = Vector2(start[channel], start[channel])
	for step in WorkMachines.KINDS[kind].steps:
		if step[1].has(channel):
			span = Vector2(minf(span.x, step[1][channel]), maxf(span.y, step[1][channel]))
	return span

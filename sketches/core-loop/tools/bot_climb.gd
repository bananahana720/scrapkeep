extends RefCounted

const CLIMB_STEP := 4.0
const CLIMB_PAD := 100.0
const CLIMB_SLOPE := 0.5
const CLIMB_SLOPE_RETRY := [0.6, 0.75]
const SLOPE_SLACK := 0.001
const KICKER_LAUNCH := 8.0
const CABLE_CLEAR := 2.0
const CLIMB_LEVEL := 1.5
var game
var route_lips: Array[Vector3] = []
var _ground: Callable


func _init(game_ref, ground_point: Callable) -> void:
	game = game_ref
	_ground = ground_point


func route(from: Vector3, to: Vector3, legacy: bool, slope := CLIMB_SLOPE) -> Array[Vector3]:
	var terrain = game.ctx.terrain
	var lo := Vector2(minf(from.x, to.x), minf(from.z, to.z)) - Vector2.ONE * CLIMB_PAD
	var hi := Vector2(maxf(from.x, to.x), maxf(from.z, to.z)) + Vector2.ONE * CLIMB_PAD
	var nx := int(ceilf((hi.x - lo.x) / CLIMB_STEP)) + 1
	var nz := int(ceilf((hi.y - lo.y) / CLIMB_STEP)) + 1
	var hx := 2 * nx - 1
	var graph := AStar2D.new()
	graph.reserve_space(nx * nz)
	var half := PackedFloat32Array()
	half.resize(hx * (2 * nz - 1))
	var kickers := _kickers_within(lo, hi)
	for j in 2 * nz - 1:
		for i in hx:
			var p := lo + Vector2(i, j) * CLIMB_STEP * 0.5
			half[j * hx + i] = maxf(terrain.height(p.x, p.y), _kicker_height(kickers, p))
	for j in nz:
		for i in nx:
			graph.add_point(j * nx + i, lo + Vector2(i, j) * CLIMB_STEP)
	for j in nz:
		for i in nx:
			var a := j * nx + i
			for step in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(-1, 1)]:
				var bi: int = i + step.x
				var bj: int = j + step.y
				if bi < 0 or bi >= nx or bj >= nz:
					continue
				var b := bj * nx + bi
				var ha: float = half[2 * j * hx + 2 * i]
				var hm: float = half[(2 * j + step.y) * hx + 2 * i + step.x]
				var hb: float = half[2 * bj * hx + 2 * bi]
				var run := Vector2(step).length() * CLIMB_STEP * 0.5
				var up := maxf(hm - ha, hb - hm) / run
				var down := maxf(ha - hm, hm - hb) / run
				var drop := absf(hb - ha) / CLIMB_STEP
				var high := a if ha > hb else b
				graph.set_point_weight_scale(high, maxf(graph.get_point_weight_scale(high), 1.0 + drop))
				if legacy:
					up = (hb - ha) / (run * 2.0)
					if absf(up) <= slope:
						graph.connect_points(a, b)
					elif up > 0.0:
						graph.connect_points(b, a, false)
					else:
						graph.connect_points(a, b, false)
				elif up <= slope + SLOPE_SLACK and down <= slope + SLOPE_SLACK:
					graph.connect_points(a, b)
				elif up <= slope + SLOPE_SLACK:
					graph.connect_points(a, b, false)
				elif down <= slope + SLOPE_SLACK:
					graph.connect_points(b, a, false)
	var lifted := {}
	var lips := {}
	for k in kickers:
		var lip: Vector3 = k["lip"]
		var land2: Vector2 = Vector2(lip.x, lip.z) + Vector2(k["dir"].x, k["dir"].z) * KICKER_LAUNCH
		var land_y: float = terrain.height(land2.x, land2.y)
		if land_y > lip.y + CLIMB_LEVEL:
			continue
		var lip_id := graph.get_available_point_id()
		graph.add_point(lip_id, Vector2(lip.x, lip.z))
		var land_id := graph.get_available_point_id()
		graph.add_point(land_id, land2)
		graph.connect_points(lip_id, land_id, false)
		lifted[lip_id] = lip.y
		lifted[land_id] = land_y
		lips[lip_id] = true
		for j in nz:
			for i in nx:
				var c := lo + Vector2(i, j) * CLIMB_STEP
				var hc: float = half[2 * j * hx + 2 * i]
				var to_lip := c.distance_to(Vector2(lip.x, lip.z))
				if to_lip <= CLIMB_STEP * 1.5 and lip.y - hc <= (slope + SLOPE_SLACK) * maxf(to_lip, 0.01) \
						and hc - lip.y <= slope * maxf(to_lip, 0.01):
					graph.connect_points(j * nx + i, lip_id, false)
				var to_land := c.distance_to(land2)
				if to_land <= CLIMB_STEP * 1.5 and absf(hc - land_y) <= slope * maxf(to_land, 0.01):
					graph.connect_points(land_id, j * nx + i)
	var start := graph.get_closest_point(Vector2(from.x, from.z))
	var goal := graph.get_closest_point(Vector2(to.x, to.z))
	for mouth in _cable_mouths():
		var reach: float = mouth["radius"] + CABLE_CLEAR
		var top: Vector3 = mouth["at"]
		for j in range(maxi(0, floori((top.z - reach - lo.y) / CLIMB_STEP)), mini(nz, ceili((top.z + reach - lo.y) / CLIMB_STEP) + 1)):
			for i in range(maxi(0, floori((top.x - reach - lo.x) / CLIMB_STEP)), mini(nx, ceili((top.x + reach - lo.x) / CLIMB_STEP) + 1)):
				var id := j * nx + i
				var c := lo + Vector2(i, j) * CLIMB_STEP
				if id != start and id != goal and Vector3(c.x, half[2 * j * hx + 2 * i] + 1.0, c.y).distance_to(top) <= reach:
					graph.set_point_disabled(id)
	var ids := graph.get_id_path(start, goal)
	var out: Array[Vector3] = []
	route_lips.clear()
	var ramp := []
	for id in ids:
		var at := graph.get_point_position(id)
		ramp.append(not lifted.has(id) and _kicker_height(kickers, at) > terrain.height(at.x, at.y) + CLIMB_LEVEL)
	for k in range(1, ids.size()):
		var id: int = ids[k]
		var at := graph.get_point_position(id)
		if lifted.has(id):
			out.append(Vector3(at.x, float(lifted[id]) + 1.0, at.y))
			if lips.has(id):
				route_lips.append(out.back())
		elif k % 2 == 1 or ramp[k] or (k + 1 < ids.size() and ramp[k + 1]):
			out.append(_ground.call(at.x, at.y))
	return out


func _cable_mouths() -> Array:
	var out := []
	var map = game.ctx.terrain.map()
	if map == null or not "contraptions" in map:
		return out
	for spec in map.contraptions:
		if spec["kind"] == "cable":
			out.append({"at": spec["from"], "radius": float(spec["radius"])})
	return out


func route_any(from: Vector3, to: Vector3, legacy: bool) -> Array[Vector3]:
	var out := route(from, to, legacy)
	for slope in CLIMB_SLOPE_RETRY:
		if not out.is_empty():
			break
		out = route(from, to, legacy, slope)
	return out


func _kickers_within(lo: Vector2, hi: Vector2) -> Array:
	var out := []
	var terrain = game.ctx.terrain
	var map = terrain.map()
	if map == null or not "park" in map or not terrain.has_method("geometry_root"):
		return out
	var root: Node3D = terrain.geometry_root(terrain.stage)
	if root == null:
		return out
	for row in map.park.get("park_rows", []):
		if row.get("element") != "kicker":
			continue
		var node := root.find_child("Park_" + String(row["id"]), true, false) as Node3D
		if node == null:
			continue
		var xf: Transform3D = node.global_transform
		var half_len := float(row["size"][0]) * 0.5
		var reach := Vector2(float(row["size"][0]), float(row["size"][2])).length() * 0.5
		var at := Vector2(xf.origin.x, xf.origin.z)
		if at.x + reach < lo.x or at.x - reach > hi.x or at.y + reach < lo.y or at.y - reach > hi.y:
			continue
		out.append({"xf": xf, "hw": float(row["size"][2]) * 0.5, "hl": half_len, "rise": float(row["size"][1]),
			"dir": xf.basis.z.normalized(), "lip": xf * Vector3(0.0, float(row["size"][1]), half_len)})
	return out


static func _kicker_height(kickers: Array, p: Vector2) -> float:
	var top := -INF
	for k in kickers:
		var xf: Transform3D = k["xf"]
		var local: Vector3 = xf.affine_inverse() * Vector3(p.x, xf.origin.y, p.y)
		if absf(local.x) <= float(k["hw"]) and absf(local.z) <= float(k["hl"]):
			top = maxf(top, xf.origin.y + float(k["rise"]) * (local.z + float(k["hl"])) / (2.0 * float(k["hl"])))
	return top

extends SceneTree
# guards: src/presentation/grapple_sockets.gd _step_signals

const ParkDefs := preload("res://src/core/park_defs.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Interactables := preload("res://src/world/interactables.gd")
const RiskSites := preload("res://src/world/park/risk_sites.gd")
const Secrets := preload("res://src/core/secrets.gd")

# Validates every ring_rows entry of the parks against the baked ground. Every park has one line spot, its selling rack;
# a long park has two. A park may also have one gift spot, where the first gift hangs.
#   - stands on ground (raycast hits static terrain with normal.y >= 0.5);
#   - 8 m wide corridor is free of props and rock for 30 m either side;
#   - faces along the route within 20 degrees, or, further than FAR_FROM_ROAD_M from it, toward the nearest way out;
#   - not within 40 m of a reward gate, a spawn, or the other spot;
#   - a line spot lies on the driving line, because its rack hangs on the shoulder within NEAR_ROAD_M of it. Only a spot
#     further than FAR_FROM_ROAD_M, on another way in, may leave it. That the line itself buys nothing is hook_rack_test's "past";
#   - not within 12 m of an activity, a contraption or the start of a cable, because both would answer the same roll.
#   - its whole rack stands 12 m clear of every cable: its start takes each ball near it, and its line is ridden through.
#   - its whole rack stands 12 m clear of every fixed find: the relic, the contract stand, the wards and the caches.
# Also plants bad rows and asserts the checker rejects them.

const LINES_PATH := "res://assets/park/%s/lines.json"
const CORRIDOR_HALF_W := 4.0
const CORRIDOR_REACH := 30.0
const CORRIDOR_H := 5.0
const CORRIDOR_CLEAR_Y := 1.6
const MAX_ROUTE_ANGLE_DEG := 20.0
const MIN_CLEAR_M := 40.0
const ROW_CLEAR_M := 12.0
# From the road point to the far post of the rack, on either shoulder.
const RACK_REACH_M := 24.0
const FIND_SEEDS := 24
const PROBE_SAMPLES := 12
const NEAR_ROAD_M := 20.0
const FAR_FROM_ROAD_M := 40.0

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	holder.name = "RingSpotCheck"
	root.add_child(holder)
	holder.add_child(Camera3D.new())
	_report("terrain has a current camera", root.get_camera_3d() != null, str(root.get_camera_3d()))
	var terrain := Terrain.new(ParkDefs)
	terrain.build(holder, false)
	await physics_frame

	for stage in range(1, ParkDefs.COUNT + 1):
		terrain.use(stage)
		var gnode = terrain.park_ground(stage)
		if gnode != null and gnode.has_method("is_ready") and not gnode.is_ready():
			gnode.finish()
		var rnode = terrain.park_rows(stage)
		if rnode != null and rnode.has_method("is_ready") and not rnode.is_ready():
			rnode.finish()
		for _f in 4:
			await physics_frame
		var park = terrain.map_for(stage)
		var mid := String(park.title)
		var siblings: Array = park.ring_spots
		var kinds := siblings.map(func(spot: Dictionary) -> String: return spot.kind)
		kinds.sort()
		_report("%s rings" % mid, kinds.count("line") in [1, 2] and kinds.count("gift") <= 1 and kinds.size() == kinds.count("line") + kinds.count("gift"), str(kinds))
		var exclude := _ground_rids(terrain, stage)
		var segs := _floor_segments(mid, park.park)
		var space := root.get_world_3d().direct_space_state

		for row in siblings:
			var errs := _check_row(row, park, terrain, space, exclude, segs, siblings)
			var tag := "%s/%s" % [mid, String(row["kind"])]
			var db := (row["at"] as Vector2).distance_to(park.beacon)
			var ds := (row["at"] as Vector2).distance_to(park.spawn)
			_report(tag, errs.is_empty(), "ok at %s facing %s (db=%.0fm ds=%.0fm)" % [row["at"], row["facing"], db, ds] if errs.is_empty() else "; ".join(errs))

		# Plant one bad row (wrong facing, overlaps spawn) to prove the checker fails.
		if mid == "park_dam":
			var bad_row := {
				"kind": "line",
				"at": park.spawn + Vector2(2.0, 2.0),
				"facing": Vector3.RIGHT,
			}
			var bad_errs := _check_row(bad_row, park, terrain, space, exclude, segs, siblings)
			_report("planted bad row rejected", not bad_errs.is_empty(), "caught %d error(s): %s" % [bad_errs.size(), "; ".join(bad_errs)])
			var site: Array = park.park["activity_rows"][0]["at"]
			var turned: Dictionary = siblings.filter(func(spot: Dictionary) -> bool: return spot.kind == "line")[0].duplicate()
			turned["facing"] = (turned["facing"] as Vector3).rotated(Vector3.UP, PI * 0.5)
			var turned_errs := _check_row(turned, park, terrain, space, exclude, segs, siblings)
			_report("planted rack turned away from the way out rejected", turned_errs.any(func(e: String): return e.begins_with("facing")), "; ".join(turned_errs))
			var sided: Dictionary = park.park.duplicate(true)
			var line_row: Dictionary = sided["ring_rows"].filter(func(spot: Dictionary) -> bool: return spot["kind"] == "line")[0]
			for side in [-1.0, 1, 0.5, "left"]:
				line_row["side"] = side
				var refused := ParkSchema.validate(sided).any(func(found: Dictionary) -> bool: return found["rule"] == "ring_side")
				_report("a rack on side %s" % side, refused == (side is String or side is float and side == 0.5), "refused" if refused else "accepted")
			# Planted 33.1 m east of and parallel to the floor segment (148, 398) -> (154, 458), clear of canal_lips, cables, and other rings.
			var beside := {"kind": "line", "at": Vector2(184.0, 425.0), "facing": Vector3(0.0995, 0.0, 0.995).normalized()}
			var beside_errs := _check_row(beside, park, terrain, space, exclude, segs, siblings)
			_report("planted rack beside the driving line rejected", beside_errs.any(func(e: String): return e.begins_with("lies")), "; ".join(beside_errs))
			var on_site := {"kind": "line", "at": Vector2(site[0], site[1]), "facing": Vector3.BACK}
			var site_errs := _check_row(on_site, park, terrain, space, exclude, segs, siblings)
			_report("planted ring on an activity rejected", site_errs.any(func(e: String): return e.begins_with("stands on")), "; ".join(site_errs))
			var stand := {"kind": "line", "at": Interactables.contract_spot_for(mid, park.play_rect) + Vector2(12.0, 0.0), "facing": Vector3.BACK}
			var stand_errs := _check_row(stand, park, terrain, space, exclude, segs, siblings)
			_report("planted rack behind the contract stand rejected", stand_errs.any(func(e: String): return e.begins_with("hangs behind")), "; ".join(stand_errs))
			var cable: Dictionary = park.park["contraption_rows"].filter(func(line: Dictionary) -> bool: return line["kind"] == "cable")[0]
			var cable_from := Vector2(cable["from"][0], cable["from"][-1])
			var cable_to := Vector2(cable["to"][0], cable["to"][-1])
			var along := (cable_to - cable_from).normalized()
			for spot: Array in [["halfway along", cable_from.lerp(cable_to, 0.5)], ["with its far post by the start of", cable_from + along.orthogonal() * (RACK_REACH_M + 5.0)]]:
				var under := {"kind": "line", "at": spot[1], "facing": Vector3(along.x, 0.0, along.y)}
				var under_errs := _check_row(under, park, terrain, space, exclude, segs, siblings)
				_report("planted rack %s a cable rejected" % spot[0], under_errs.any(func(e: String): return e.begins_with("hangs in")), "; ".join(under_errs))

	holder.queue_free()
	await process_frame
	print("ring_spots_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)


func _check_row(row: Dictionary, park, terrain, space: PhysicsDirectSpaceState3D, exclude: Array, segs: Array, siblings: Array) -> Array[String]:
	var errs: Array[String] = []
	var at2: Vector2 = row["at"]
	var f2 := Vector2(row["facing"].x, row["facing"].z).normalized()
	var kind := String(row["kind"])

	# 1. Stands on ground (terrain height + raycast normal).
	var h: float = float(terrain.height(at2.x, at2.y))
	var ray := PhysicsRayQueryParameters3D.create(
		Vector3(at2.x, h + 12.0, at2.y),
		Vector3(at2.x, h - 12.0, at2.y),
		1
	)
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		errs.append("no ground hit at (%.1f, %.1f) h=%.1f" % [at2.x, at2.y, h])
	elif (hit["normal"] as Vector3).y < 0.5:
		errs.append("steep surface normal.y=%.2f at (%.1f, %.1f)" % [(hit["normal"] as Vector3).y, at2.x, at2.y])

	# 2. 8 m wide corridor free of props/rock for 30 m either side.
	var blocked_hits: Array[String] = []
	var yaw := atan2(f2.x, f2.y)
	for s_idx in range(-PROBE_SAMPLES / 2, PROBE_SAMPLES / 2 + 1):
		var along := float(s_idx) * (CORRIDOR_REACH * 2.0 / float(PROBE_SAMPLES))
		var c2 := at2 + f2 * along
		var cy: float = float(terrain.height(c2.x, c2.y))
		var box := BoxShape3D.new()
		box.size = Vector3(CORRIDOR_HALF_W * 2.0, CORRIDOR_H, 3.0)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.collision_mask = 1
		q.exclude = exclude
		q.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(c2.x, cy + CORRIDOR_CLEAR_Y + CORRIDOR_H * 0.5, c2.y))
		var hits := space.intersect_shape(q, 2)
		if not hits.is_empty():
			var col = hits[0].get("collider")
			var cname := String(col.name) if col != null else "unknown"
			blocked_hits.append("%.0fm:%s" % [along, cname])
	if not blocked_hits.is_empty():
		errs.append("corridor blocked (%s)" % ", ".join(blocked_hits.slice(0, 4)))

	# 3. Faces along route within 20 degrees.
	if not segs.is_empty():
		var best_dist := INF
		var best_ang := 180.0
		for seg in segs:
			var a: Vector2 = seg[0]
			var b: Vector2 = seg[1]
			var closest := Geometry2D.get_closest_point_to_segment(at2, a, b)
			var d := at2.distance_to(closest)
			if d < best_dist:
				best_dist = d
				var sdir := (b - a).normalized()
				var dot := clampf(f2.dot(sdir), -1.0, 1.0)
				best_ang = rad_to_deg(acos(dot))
		if best_dist > FAR_FROM_ROAD_M and not park.gate_slots.is_empty():
			var outs: Array = park.gate_slots.map(func(slot: Dictionary) -> Vector2: return (slot["at"] as Vector2) - at2)
			outs.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.length() < b.length())
			best_ang = rad_to_deg(absf(f2.angle_to(outs[0])))
		if best_ang > MAX_ROUTE_ANGLE_DEG:
			errs.append("facing %.1f deg off route (max %.0f, dist %.1f m)" % [best_ang, MAX_ROUTE_ANGLE_DEG, best_dist])

		if kind == "line" and best_dist > NEAR_ROAD_M and best_dist <= FAR_FROM_ROAD_M:
			errs.append("lies %.1f m beside the driving line, wants at most %.0f: nobody rolls past its rack" % [best_dist, NEAR_ROAD_M])

	# 4. At least 40 m from spawn, reward gates, and other rings.
	var ds := at2.distance_to(park.spawn)
	if ds < MIN_CLEAR_M:
		errs.append("too close to spawn (%.1f m < %.0f m)" % [ds, MIN_CLEAR_M])
	for g in park.gate_slots:
		var dg := at2.distance_to(g["at"] as Vector2)
		if dg < MIN_CLEAR_M:
			errs.append("too close to gate (%.1f m < %.0f m)" % [dg, MIN_CLEAR_M])
	for other in siblings:
		if other == row:
			continue
		var dr := at2.distance_to(other["at"] as Vector2)
		if dr < MIN_CLEAR_M:
			errs.append("too close to other ring %s (%.1f m < %.0f m)" % [String(other["kind"]), dr, MIN_CLEAR_M])

	for list in ["activity_rows", "contraption_rows"]:
		for other in park.park[list]:
			var spot: Array = other.get("at", other.get("from", []))
			if spot.is_empty():
				continue
			var gap := at2.distance_to(Vector2(spot[0], spot[spot.size() - 1]))
			if gap < ROW_CLEAR_M:
				errs.append("stands on %s (%.1f m < %.0f m)" % [other["id"], gap, ROW_CLEAR_M])

	var across := Vector2(-f2.y, f2.x) * RACK_REACH_M
	for line in park.park["contraption_rows"]:
		if line["kind"] != "cable":
			continue
		var from := Vector2(line["from"][0], line["from"][-1])
		var to := Vector2(line["to"][0], line["to"][-1])
		var near := Geometry2D.get_closest_points_between_segments(at2 - across, at2 + across, from, to)
		if near[0].distance_to(near[1]) < ROW_CLEAR_M:
			errs.append("hangs in the way of the cable %s (%.1f m < %.0f m)" % [line["id"], near[0].distance_to(near[1]), ROW_CLEAR_M])

	for thing: Array in _fixed_things(park):
		var gap := (thing[1] as Vector2).distance_to(Geometry2D.get_closest_point_to_segment(thing[1], at2 - across, at2 + across))
		if gap < ROW_CLEAR_M:
			errs.append("hangs behind %s (%.1f m < %.0f m)" % [thing[0], gap, ROW_CLEAR_M])

	return errs


func _fixed_things(park) -> Array:
	var mid := String(park.park["map"])
	var out := [["the relic", Interactables.relic_spot_for(mid)], ["the contract stand", Interactables.contract_spot_for(mid, park.play_rect)]]
	for list: Array in [Interactables.PARK_PLACEMENTS.get(mid, []), RiskSites.risk_payloads(mid, park.park), Secrets.ward_sites(park.park)]:
		for thing: Dictionary in list:
			out.append([String(thing["id"]), thing["at"]])
	# A find has a few possible places, and the seed picks one.
	for seed_value in FIND_SEEDS:
		for thing: Dictionary in Secrets.find_sites(mid, seed_value) + Secrets.find_sites(mid, seed_value, Secrets.WORLD_FINDS):
			out.append([String(thing["find"]), thing["at"]])
	return out.filter(func(thing: Array) -> bool: return thing[1] != Vector2.INF)


func _ground_rids(terrain, stage: int) -> Array:
	var exclude: Array[RID] = []
	var root_node: Node3D = terrain.geometry_root(stage)
	if root_node == null:
		return exclude
	var g := root_node.get_node_or_null("Ground")
	if g == null:
		return exclude
	if g is CollisionObject3D:
		exclude.append(g.get_rid())
	for body in g.find_children("*", "CollisionObject3D", true, false):
		exclude.append(body.get_rid())
	return exclude


func _floor_segments(map_id: String, park_data: Dictionary) -> Array:
	var segs: Array = []
	var lp := LINES_PATH % map_id
	if not FileAccess.file_exists(lp):
		return segs
	var data: Dictionary = ParkSchema.read_file(lp)["data"]
	var raw_wps: Array = data.get("floor", {}).get("waypoints", [])
	var pts: Array[Vector2] = []
	for wp in raw_wps:
		var p: Vector2 = ParkMap.place_of(park_data, String(wp)) if wp is String else Vector2(float(wp[0]), float(wp[1]))
		if p != Vector2.INF:
			pts.append(p)
	for i in range(1, pts.size()):
		if pts[i].distance_to(pts[i - 1]) > 0.5:
			segs.append([pts[i - 1], pts[i]])
	return segs


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])

extends RefCounted

# Marks a small ball left in a park's ground, from the rows "trace_rows": "track", a smooth band with a thin wheel line
# on either side; "skid", the same band smeared where it braked; "stop", a deeper oval where it waited. They are
# projected onto whatever is drawn there, so they lie in the ground, take its light, and stop no ball.
# tools/trace_marks.py draws the tiles. The kinds that lie on cloth are in highdraft_cloth.gd.

const ParkDefs := preload("res://src/core/park_defs.gd")

const PICTURES := "res://assets/textures/traces/%s_%s_%s.png"
# The size of a tile in metres, and how far two neighbours lie over each other, as in tools/trace_marks.py.
const WIDE_M := 2.4
const LAP_M := 0.3
const TILE_M := 4.0
const SKID_TILE_M := 8.3
const RUNS := ["run_a", "run_b"]
const SKID := ["skid_a", "skid_b"]
# How far a track runs into a stop and out of it again.
const STOP_WAY_M := 24.0
# Reaches the drawn ground where it lies off the solid one, and leaves the glass of a ball rolling over it alone.
const DEEP_M := 1.0
const FADE_FROM_M := 150.0
const FADE_OVER_M := 50.0
const DUST := "dust"
const HARD := "hard"
# By what the baked surface says is there. A net takes no mark.
const GROUNDS := {"sand": DUST, "sandstone": DUST, "tailings": DUST, "concrete": HARD, "basalt": HARD}
# How much of a mark's own colour covers the ground's, and that colour, by world.
const COLOUR_SHARE := {DUST: 0.5, HARD: 0.8}
const COLOURS := {
	DUST: {1: Color(1.0, 0.62, 0.40), 2: Color(0.62, 0.44, 0.34), 3: Color(0.86, 0.80, 0.70)},
	HARD: {1: Color(0.95, 0.90, 0.82), 2: Color(0.72, 0.70, 0.70), 3: Color(0.86, 0.86, 0.86)},
}


static func hook(ctx) -> void:
	ctx.terrain.stage_built.connect(_on_stage_built.bind(weakref(ctx.terrain)))


static func _on_stage_built(stage: int, terrain_ref: WeakRef) -> void:
	var terrain = terrain_ref.get_ref()
	if terrain == null:
		return
	var map = terrain.map_for(stage)
	if "park" in map and map.park.has("trace_rows"):
		var surface: Callable = terrain.park_ground(stage).finish_at.bind("sand")
		build(terrain.geometry_root(stage), map.park["trace_rows"], terrain.ground_callable(stage), surface, ParkDefs.world_of(stage))


# `ground` gives the solid ground's point at x, z, `surface` names what a point lies on.
static func build(parent: Node3D, rows: Array, ground: Callable, surface: Callable, world: int) -> Node3D:
	var root := Node3D.new()
	root.name = "GroundTraces"
	parent.add_child(root)
	for row: Dictionary in rows:
		var tiles: Array[Dictionary] = []
		match String(row["kind"]):
			"track":
				tiles = _run(way(row["points"]))
			"skid":
				tiles = _skid(row)
			"stop":
				tiles = _stop(row)
		for tile in tiles:
			_lay(root, tile, ground, surface, world)
	return root


# A smooth line through the points of a row.
static func way(points: Array) -> Curve2D:
	var curve := Curve2D.new()
	for i in points.size():
		var at := _point(points[i])
		var before := _point(points[maxi(i - 1, 0)])
		var after := _point(points[mini(i + 1, points.size() - 1)])
		var bend := (after - before).normalized() * minf(at.distance_to(before), at.distance_to(after)) * 0.33
		curve.add_point(at, -bend, bend)
	return curve


static func _point(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))


# Tiles along a line. It comes out of nothing at one end and goes back into nothing at the other, unless it is `held`.
static func _run(curve: Curve2D, held_from := false, held_to := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var long := curve.get_baked_length()
	var count := maxi(2, roundi(long / TILE_M))
	for k in count:
		var from := curve.sample_baked(long * k / count)
		var to := curve.sample_baked(long * (k + 1) / count)
		if k == 0 and not held_from:
			out.append({"tile": "start", "from": from, "to": to})
		elif k == count - 1 and not held_to:
			out.append({"tile": "start", "from": to, "to": from})
		elif k % 4 < 2:
			out.append({"tile": RUNS[k % 2], "from": from, "to": to})
		else:
			# The same two the other way round look like two more.
			out.append({"tile": RUNS[k % 2], "from": to, "to": from})
	return out


static func _skid(row: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ahead := _ahead(row)
	for k in SKID.size():
		var to := _point(row["at"]) - ahead * SKID_TILE_M * (SKID.size() - 1 - k)
		out.append({"tile": SKID[k], "from": to - ahead * SKID_TILE_M, "to": to})
	return out


static func _stop(row: Dictionary) -> Array[Dictionary]:
	var at := _point(row["at"])
	var ahead := _ahead(row)
	var from := at - ahead * TILE_M * 0.5
	var to := at + ahead * TILE_M * 0.5
	var out := _run(_straight(from - ahead * STOP_WAY_M, from), false, true)
	out.append({"tile": "stop", "from": from, "to": to})
	out.append_array(_run(_straight(to, to + ahead * STOP_WAY_M), true, false))
	return out


static func _ahead(row: Dictionary) -> Vector2:
	var yaw := deg_to_rad(float(row["yaw_deg"]))
	return Vector2(sin(yaw), cos(yaw))


static func _straight(from: Vector2, to: Vector2) -> Curve2D:
	var curve := Curve2D.new()
	curve.add_point(from)
	curve.add_point(to)
	return curve


static func _lay(root: Node3D, tile: Dictionary, ground: Callable, surface: Callable, world: int) -> void:
	var from: Vector2 = tile["from"]
	var to: Vector2 = tile["to"]
	var middle := (from + to) * 0.5
	var centre: Vector3 = ground.call(middle.x, middle.y, 0.0)
	var kind: String = GROUNDS.get(surface.call(centre), "")
	if kind.is_empty():
		return
	var back: Vector3 = ground.call(from.x, from.y, 0.0)
	var front: Vector3 = ground.call(to.x, to.y, 0.0)
	var aside := (to - from).orthogonal().normalized() * WIDE_M * 0.25
	var along := (front - back).normalized()
	var across: Vector3 = ground.call(middle.x + aside.x, middle.y + aside.y, 0.0) - ground.call(middle.x - aside.x, middle.y - aside.y, 0.0)
	var up := along.cross(across).normalized()
	if up.y < 0.0:
		up = -up
	var mark := Decal.new()
	mark.texture_albedo = load(PICTURES % [kind, tile["tile"], "colour"])
	mark.texture_orm = load(PICTURES % [kind, tile["tile"], "surface"])
	if kind == DUST:
		mark.texture_normal = load(PICTURES % [kind, tile["tile"], "normal"])
	mark.modulate = COLOURS[kind][world]
	mark.albedo_mix = COLOUR_SHARE[kind]
	mark.size = Vector3(WIDE_M, DEEP_M, back.distance_to(front) + LAP_M)
	mark.upper_fade = 0.1
	mark.lower_fade = 0.1
	mark.distance_fade_enabled = true
	mark.distance_fade_begin = FADE_FROM_M
	mark.distance_fade_length = FADE_OVER_M
	# Halfway between the chord and the ground under it, so a hump or a dip stays inside the box.
	mark.transform = Transform3D(Basis(up.cross(along), up, along), (centre + (back + front) * 0.5) * 0.5)
	root.add_child(mark)

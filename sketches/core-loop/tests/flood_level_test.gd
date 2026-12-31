extends SceneTree
# guards: src/world/events/event_ground.gd water_surface _levels
# guards: src/world/events/natural.gd _deep_m

# Water lies level. Every flood that a park's events bring is laid over that park's baked ground, as deep as its row lets
# it rise. (a) across its flow it has one height, and a basin has one height altogether; (b) along its flow it only falls;
# (c) no piece of it is drawn where the ground stands higher; (d) what wets a ball ends where the drawn water ends;
# (e) it reaches some ground, so none of this passes on an empty sheet; (f) its deepest place is as deep as its row asks.

const Natural := preload("res://src/world/events/natural.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const T := preload("res://tests/support/t.gd")

const PARKS := "res://src/world/park"
const KINDS := ["flood_fill", "drain", "flash_flood"]
const LEVEL_M := 0.3
const STRIP_M := 4.0
const PROBE_M := 3.0
const EDGE_M := 0.1

var t := T.new("flood_level_test")


class Ground:
	extends RefCounted
	var heights: PackedFloat32Array
	var stage := 1
	func _init(id: String) -> void:
		var file := FileAccess.open_compressed(ParkTerrain.bake_dir(id) + "/ground.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
		heights = file.get_buffer(ParkTerrain.SIDE * ParkTerrain.SIDE * 4).to_float32_array()
	func map():
		return null
	func height(x: float, z: float) -> float:
		var at := (Vector2(x, z) + Vector2.ONE * ParkTerrain.HALF) / ParkTerrain.STEP
		var i := clampi(floori(at.x), 0, ParkTerrain.SIDE - 2)
		var j := clampi(floori(at.y), 0, ParkTerrain.SIDE - 2)
		var f := at - Vector2(i, j)
		var a := heights[j * ParkTerrain.SIDE + i]
		var b := heights[j * ParkTerrain.SIDE + i + 1]
		var c := heights[(j + 1) * ParkTerrain.SIDE + i]
		var d := heights[(j + 1) * ParkTerrain.SIDE + i + 1]
		return a + (b - a) * f.x + (c - a) * f.y if f.x + f.y <= 1.0 else d + (c - d) * (1.0 - f.x) + (b - d) * (1.0 - f.y)


class World:
	extends RefCounted
	var terrain


func _initialize() -> void:
	var seen := 0
	for file in DirAccess.get_files_at(PARKS):
		if not file.begins_with("park_") or not file.ends_with(".json"):
			continue
		var id := file.get_basename()
		if not ParkTerrain.has_bake(id):
			continue
		var park: Dictionary = ParkMap.new(PARKS.path_join(file)).park
		var rows: Array = park.event_rows.filter(func(row): return row.family == "natural" and KINDS.has(row.kind))
		if rows.is_empty():
			continue
		var world := World.new()
		world.terrain = Ground.new(id)
		var planned: Dictionary = Natural.plan(world, {"park_rows": park.park_rows, "event_rows": rows})
		for row: Dictionary in rows:
			_flood("%s %s" % [id, row.id], row, planned[row.id], world.terrain)
			seen += 1
	t.check("some park floods", seen > 0)
	quit(t.verdict())


func _flood(label: String, row: Dictionary, entry: Dictionary, ground: Ground) -> void:
	var deep := minf(ParkSchema.MAX_EVENT_WATER_M, float(row.effect.depth_m))
	var water := Natural.WaterView.new()
	water.site = entry.site
	water.geometry = entry.geometry
	if "ground" in water:
		water.ground = func(at: Vector2) -> float: return ground.height(at.x, at.y)
	water.setup(entry.water.finish())
	water.depth_m = deep
	var half: Vector2 = entry.geometry.half
	var centre := Vector2(entry.at.x, entry.at.z)
	var runs: bool = row.kind == "flash_flood"
	var low := {}
	var high := {}
	var dry := 0
	var deepest := 0.0
	var faces: PackedVector3Array = water.surface.vertices
	for k in range(0, faces.size(), 3):
		var wet := false
		for i in 3:
			var p := faces[k + i]
			var local := (Vector2(p.x, p.z) - centre).rotated(entry.geometry.yaw)
			var strip := roundi((local.x if half.x >= half.y else local.y) / STRIP_M) if runs else 0
			low[strip] = minf(low.get(strip, INF), p.y)
			high[strip] = maxf(high.get(strip, -INF), p.y)
			wet = wet or ground.height(p.x, p.z) < p.y + deep
			deepest = maxf(deepest, p.y + deep - ground.height(p.x, p.z))
		dry += 0 if wet else 1
	var strips := low.keys()
	strips.sort()
	var uneven := 0.0
	var climbs := 0.0
	var way := signf(low[strips[0]] - low[strips[-1]]) if strips.size() > 1 else 0.0
	for i in strips.size():
		# A strip is as long as it is steep, so what the flow itself falls inside it is not unevenness.
		var falls := absf(low[strips[mini(i + 1, strips.size() - 1)]] - low[strips[maxi(i - 1, 0)]]) * 0.5 if runs else 0.0
		uneven = maxf(uneven, high[strips[i]] - low[strips[i]] - falls)
		if i > 0:
			climbs = maxf(climbs, (low[strips[i]] - low[strips[i - 1]]) * way)
	t.check("(a) %s lies level across" % label, uneven <= LEVEL_M, "%.1f m of climb" % uneven)
	t.check("(b) %s never runs uphill" % label, climbs <= 0.01, "%.2f m" % climbs)
	t.eq("(c) %s is drawn nowhere under the ground" % label, dry, 0)
	var wets := 0
	var apart := 0
	for x in range(-int(half.x), int(half.x) + 1, int(PROBE_M)):
		for z in range(-int(half.y), int(half.y) + 1, int(PROBE_M)):
			# On the very edge of a turned basin the rounding of the turn decides which side a point is on.
			var local := Vector2(x, z).clamp(Vector2.ONE * EDGE_M - half, half - Vector2.ONE * EDGE_M)
			var at := local.rotated(-entry.geometry.yaw) + centre
			var level: float = water.surface.height(at) + deep
			var drawn := level > ground.height(at.x, at.y) + 0.01
			var wet: bool = water.in_basin(Vector3(at.x, 0.0, at.y))
			wets += int(wet)
			apart += int(drawn and not wet) + int(wet and level < ground.height(at.x, at.y) - 0.01)
	t.eq("(d) %s wets a ball only where it is drawn" % label, apart, 0)
	t.check("(e) %s covers some ground" % label, wets >= 10, str(wets))
	t.near("(f) %s is as deep as its row asks" % label, deepest, deep, 0.01)
	water.free()

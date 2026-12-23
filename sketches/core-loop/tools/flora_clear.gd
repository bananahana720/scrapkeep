extends SceneTree

# Keeps the parks' plants off what a ball rides and off the view ahead of a start.
#
#   godot --headless --path sketches/core-loop --script res://tools/flora_clear.gd
#
# rewrites assets/park/<map>/flora.json without the plants that stand where they may not.
# tests/flora_clearance_test.gd counts the same plants and wants none.

const Flora := preload("res://src/world/flora.gd")
const Rows := preload("res://src/world/flora_rows.gd")
const Trough := preload("res://src/world/trough.gd")
const FlumeChute := preload("res://src/world/flume_chute.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkProps := preload("res://src/presentation/park_props.gd")
const TreeRoom := preload("res://src/presentation/tree_room.gd")

const MAPS := ["park_dam", "park_flume"]
const LAYOUT := "res://src/world/park/%s.json"
const BESIDE_M := 5.0			# from a trough's wall to the nearest leaf
const HANGS_UNDER_M := 12.0		# a trough higher than this passes over the plants
const AHEAD_M := TreeRoom.AHEAD_M
const AHEAD_HALF_M := TreeRoom.AHEAD_HALF_M
# Rows of a park's layout that plants keep BESIDE_M away from.
const BUILDINGS := {"park_dam": ["powerhouse", "pipeline_bridge"]}


# The bands along every trough of a park where it hangs low: [Vector2 on the line, half width to keep clear].
static func bands(layout: Dictionary, ground: Callable) -> Array:
	var out := []
	var height := func(x: float, z: float) -> float: return (ground.call(x, z, 0.0) as Vector3).y
	for row: Dictionary in layout.get("trough_rows", []):
		var trough := Trough.from_row(row)
		trough.ground_line.lie_on(height, 0.0)
		for line in [trough.line, trough.ground_line]:
			for i in line.points.size():
				var p: Vector3 = line.points[i]
				if p.y - float(height.call(p.x, p.z)) >= HANGS_UNDER_M:
					continue
				var half := trough.radius
				if line == trough.line:
					var d: float = line.runs[i]
					half = maxf(half, trough.half_width(d))
					if d < trough.mouth_m:
						half = maxf(half, lerpf(trough.mouth_m * 0.5, trough.radius, d / trough.mouth_m))
				out.append([Vector2(p.x, p.z), half + BESIDE_M])
	for row: Dictionary in layout.get("chute_rows", []):
		var chute := FlumeChute.trough_of(row)
		for p: Vector3 in chute.line.points:
			if p.y - float(height.call(p.x, p.z)) < HANGS_UNDER_M:
				out.append([Vector2(p.x, p.z), chute.radius + BESIDE_M])
	return out


# How far a plant of this species reaches from its foot at size 1.
static func spread(species: String, known: Dictionary) -> float:
	if not known.has(species):
		var box := Flora.plant_mesh(species, 0).get_aabb()
		known[species] = maxf(maxf(-box.position.x, box.end.x), maxf(-box.position.z, box.end.z))
	return known[species]


# Which of `stands` (flora.json rows) stand where no plant may: their indices.
static func blocked(map: String, layout: Dictionary, troughs: Array, stands: Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	var known := {}
	var spawn := Vector2(layout.spawn.at[0], layout.spawn.at[1])
	var facing := ParkMap.facing(layout.spawn.heading_deg)
	var ahead := spawn + Vector2(facing.x, facing.z) * AHEAD_M
	var buildings: Array = layout.park_rows.filter(func(row: Dictionary) -> bool: return row.id in BUILDINGS.get(map, []))
	for i in stands.size():
		var species: String = stands[i][0]
		var at := Vector2(stands[i][1], stands[i][2])
		var reach := spread(species, known) * float(stands[i][4])
		var bad := at.distance_to(Geometry2D.get_closest_point_to_segment(at, spawn, ahead)) < AHEAD_HALF_M + reach
		# Low grass may grow under a trough and against a wall: the ball and the eye pass over it.
		if not bad and not Rows.SPECIES[species].get("low", false):
			bad = troughs.any(func(band: Array) -> bool: return at.distance_to(band[0]) < float(band[1]) + reach) \
					or buildings.any(func(row: Dictionary) -> bool: return ParkMap.footprint_contains(row, at, BESIDE_M + reach))
		if bad:
			out.append(i)
	return out


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for map: String in MAPS:
		var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LAYOUT % map))
		var path := Rows.STANDS_FILE % map
		var stands: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
		var drop := blocked(map, layout, bands(layout, ParkProps.world_for(map)["ground"]), stands)
		# The rows stay as they are written, one to a line.
		var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
		var kept := PackedStringArray()
		for i in stands.size():
			if not drop.has(i):
				kept.append(lines[i + 1].trim_suffix(","))
		FileAccess.open(path, FileAccess.WRITE).store_string("[\n%s\n]\n" % ",\n".join(kept))
		print("flora_clear %s: %d of %d plants taken out" % [map, drop.size(), stands.size()])
	quit()

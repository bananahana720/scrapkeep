extends RefCounted

# One texel per ground sample. The channels record metres to the haul line,
# metres to the nearest steep face, grade, and metres to runoff or still water.
# On the table tops over open sky no water runs. There the last channel records metres to the rim.
const Stamps := preload("res://src/world/park/park_stamps.gd")
const SIDE := 801
const COUNT := SIDE * SIDE
const STEP := 2.0
const HALF := 800.0
const RANGE := 24.0
const NEIGHBOURS := [-SIDE, SIDE, -1, 1, -SIDE - 1, -SIDE + 1, SIDE - 1, SIDE + 1]


static func bake(park: Dictionary, ground: PackedFloat32Array, graph, path: PackedInt32Array) -> PackedByteArray:
	var road := _haul_line(ground, graph, path)
	# The main route can bypass a worn side road.
	for lane: Dictionary in park.get("wear_rows", []):
		var points := PackedVector3Array()
		for point in lane.points:
			points.append(Vector3(point[0], 0.0, point[1]))
		_trace(road, points, PackedFloat32Array())
	var face := PackedFloat32Array()
	face.resize(COUNT)
	face.fill(RANGE)
	var wash := _runoff(ground)
	_basins(park, wash)
	if park.has("air"):
		for i in COUNT:
			wash[i] = 0.0 if ground[i] < float(park["air"]["net_y"]) else RANGE
	var bytes := PackedByteArray()
	bytes.resize(COUNT * 4)
	for z in range(1, SIDE - 1):
		for x in range(1, SIDE - 1):
			var i := x + z * SIDE
			var fall := Vector2(ground[i - 1] - ground[i + 1], ground[i - SIDE] - ground[i + SIDE])
			var grade := fall.length() / (2.0 * STEP)
			if grade > 0.68:
				face[i] = 0.0
			bytes[4 * i + 2] = roundi(255.0 * minf(1.0, grade))
	_spread(face)
	_spread(wash)
	for i in COUNT:
		bytes[4 * i] = roundi(255.0 * road[i] / RANGE)
		bytes[4 * i + 1] = roundi(255.0 * face[i] / RANGE)
		bytes[4 * i + 3] = roundi(255.0 * wash[i] / RANGE)
	return bytes


# Keep airborne shortcuts and the ground under bridges clear.
static func _haul_line(ground: PackedFloat32Array, graph, path: PackedInt32Array) -> PackedFloat32Array:
	var road := PackedFloat32Array()
	road.resize(COUNT)
	road.fill(RANGE)
	var points := PackedVector3Array()
	for node in path:
		points.append(graph.position(node))
	for i in range(1, points.size() - 1):
		if points[i].distance_to(points[i - 1]) < 15.0 and points[i].distance_to(points[i + 1]) < 15.0:
			points[i] = (graph.position(path[i - 1]) + points[i] * 2.0 + points[i + 1]) * 0.25
	_trace(road, points, ground)
	return road


static func _trace(road: PackedFloat32Array, points: PackedVector3Array, ground: PackedFloat32Array) -> void:
	for i in range(1, points.size()):
		var a := Vector2(points[i - 1].x, points[i - 1].z)
		var b := Vector2(points[i].x, points[i].z)
		var d := b - a
		if d.length_squared() < 0.001 or (not ground.is_empty() and d.length() > 18.0):
			continue
		var lo := ((a.min(b) + Vector2.ONE * (HALF - RANGE)) / STEP).ceil().max(Vector2.ZERO)
		var hi := ((a.max(b) + Vector2.ONE * (HALF + RANGE)) / STEP).floor().min(Vector2.ONE * (SIDE - 1))
		for z in range(int(lo.y), int(hi.y) + 1):
			for x in range(int(lo.x), int(hi.x) + 1):
				var j := x + z * SIDE
				var rel := Vector2(x, z) * STEP - Vector2.ONE * HALF - a
				var t := clampf(rel.dot(d) / d.length_squared(), 0.0, 1.0)
				var distance := (rel - d * t).length()
				if ground.is_empty() or absf(ground[j] - lerpf(points[i - 1].y, points[i].y, t)) < 1.6 + 0.4 * distance:
					road[j] = minf(road[j], distance)


# Drain each sample to its steepest lower neighbour. Count the contributing
# area upstream first, so a dry channel continues across a gentler slope.
static func _runoff(ground: PackedFloat32Array) -> PackedFloat32Array:
	# The riding surface can be a mathematically flat plane. Give just
	# the drainage calculation shallow rills, keeping collision intact.
	var bed := ground.duplicate()
	var rill := FastNoiseLite.new()
	rill.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rill.frequency = 0.17
	rill.fractal_octaves = 2
	for z in SIDE:
		for x in SIDE:
			bed[z * SIDE + x] += 0.34 * rill.get_noise_2d(x, z)
	var down := PackedInt32Array()
	down.resize(COUNT)
	down.fill(-1)
	var incoming := PackedByteArray()
	incoming.resize(COUNT)
	for z in range(1, SIDE - 1):
		for x in range(1, SIDE - 1):
			var i := x + z * SIDE
			var best := 0.0
			for k in NEIGHBOURS.size():
				var j := i + int(NEIGHBOURS[k])
				var slope := (bed[i] - bed[j]) * (1.0 if k < 4 else 0.707107)
				if slope > best:
					best = slope
					down[i] = j
			if down[i] >= 0:
				incoming[down[i]] += 1
	var area := PackedInt32Array()
	area.resize(COUNT)
	# Count rock shedding into a channel, not the area of the flat
	# plain it crosses. A metre of fall in four starts a gravel fan.
	for i in COUNT:
		if down[i] >= 0 and ground[i] - ground[down[i]] > 0.25 * STEP:
			area[i] = 1
	var wash := PackedFloat32Array()
	wash.resize(COUNT)
	wash.fill(RANGE)
	for i in COUNT:
		var j := i
		while incoming[j] == 0:
			incoming[j] = 255
			# Small tributaries carry gravel. Only a pond or a large,
			# slow catchment gets the zero distance used for mud.
			if area[j] >= 3:
				wash[j] = 4.8 - 3.0 * smoothstep(3.0, 24.0, area[j])
				if down[j] == -1 and area[j] >= 64:
					wash[j] = 0.0
			var next := down[j]
			if next < 0:
				break
			area[next] += area[j]
			incoming[next] -= 1
			j = next
	return wash


static func _basins(park: Dictionary, wash: PackedFloat32Array) -> void:
	var flooded := {}
	for event: Dictionary in park.get("event_rows", []):
		if event.get("effect", {}).get("material") == "water" and event.kind != "flash_flood":
			flooded[event.site] = true
	for row: Dictionary in park.park_rows:
		if not flooded.has(row.id) and row.recipe != "liner_weir_pond":
			continue
		var frame := Stamps.frame(row)
		var box := Stamps.bounds(frame)
		for z in range(maxi(0, ceili((box[1] + HALF) / STEP)), mini(SIDE, floori((box[3] + HALF) / STEP) + 1)):
			for x in range(maxi(0, ceili((box[0] + HALF) / STEP)), mini(SIDE, floori((box[2] + HALF) / STEP) + 1)):
				if Stamps.inside(frame, x * STEP - HALF, z * STEP - HALF):
					wash[x + z * SIDE] = 0.0


# A forward and backward chamfer pass give distance in metres.
static func _spread(values: PackedFloat32Array) -> void:
	for step in [1, -1]:
		var across := int(step)
		var north := across * SIDE
		for z in range(1, SIDE - 1):
			for x in range(1, SIDE - 1):
				var i := x + z * SIDE if across == 1 else COUNT - 1 - x - z * SIDE
				var straight := minf(values[i - across], values[i - north])
				var diagonal := minf(values[i - north - 1], values[i - north + 1])
				values[i] = minf(values[i], minf(straight + STEP, diagonal + STEP * sqrt(2.0)))

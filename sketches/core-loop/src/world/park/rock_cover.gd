extends OccluderInstance3D

# The park's ground once more, coarse and a little lower, for the engine alone: what stands behind it is not drawn.
# It is never above the solid ground, so it hides only what the rock hides too. Where rock opens before the ball,
# presentation.gd switches the hiding off.

const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const SIDE := 801
const STEP_M := 2.0
const HALF_M := 800.0
# Points of the height map to one of these, 8 m. Each takes the lowest ground of the squares it touches.
const COARSE := 4
# Drawn rock lies up to 0.4 m off the solid ground (docs/DESIGN.md).
const BELOW_M := 1.0
# Where the ground is open: lower than anything drawn.
const OPEN_Y := -700.0
# How finely the engine looks for what is hidden, in rays for each picture. It asks for them by thread, so with its own 512
# a machine with few threads lost far parts that still had a pixel, and hid half as much.
const RAYS := 16384


# Off the main thread: {"points", "corners"} for hang(). `sunk` are a park's sunk_rows, `net` is what lies above the open sky.
static func shape(heights: PackedFloat32Array, squares: PackedByteArray, sunk: Array, net: float) -> Dictionary:
	var ground := heights.duplicate()
	if net > -INF:
		for k in ground.size():
			if ground[k] < net:
				ground[k] = OPEN_Y
	for row: Dictionary in sunk:
		# In metres round the middle of the park, the last one included (ParkTerrain.sink_drawn).
		var rect := Rect2(float(row.rect[0]), float(row.rect[1]), float(row.rect[2]), float(row.rect[3]))
		var from := ((rect.position + Vector2.ONE * HALF_M) / STEP_M).floor().max(Vector2.ZERO)
		var to := ((rect.end + Vector2.ONE * HALF_M) / STEP_M).ceil().min(Vector2.ONE * (SIDE - 1))
		for z in range(int(from.y), int(to.y) + 1):
			for x in range(int(from.x), int(to.x) + 1):
				ground[z * SIDE + x] -= float(row.drop_m)
	var hole := squares.find(GroundSquares.HOLE)
	while hole >= 0:
		var row := floori(float(hole) / (SIDE - 1))
		var at := row * SIDE + hole - row * (SIDE - 1)
		for corner: int in [at, at + 1, at + SIDE, at + SIDE + 1]:
			ground[corner] = OPEN_Y
		hole = squares.find(GroundSquares.HOLE, hole + 1)
	var across := floori(float(SIDE - 1) / COARSE) + 1
	var rows := PackedFloat32Array()
	@warning_ignore("return_value_discarded")
	rows.resize(SIDE * across)
	for z in SIDE:
		for i in across:
			var low := INF
			for x in range(maxi(0, (i - 1) * COARSE), mini(SIDE - 1, (i + 1) * COARSE) + 1):
				low = minf(low, ground[z * SIDE + x])
			rows[z * across + i] = low
	var points := PackedVector3Array()
	@warning_ignore("return_value_discarded")
	points.resize(across * across)
	for j in across:
		for i in across:
			var low := INF
			for z in range(maxi(0, (j - 1) * COARSE), mini(SIDE - 1, (j + 1) * COARSE) + 1):
				low = minf(low, rows[z * across + i])
			points[j * across + i] = Vector3(i * COARSE * STEP_M - HALF_M, low - BELOW_M, j * COARSE * STEP_M - HALF_M)
	var corners := PackedInt32Array()
	for j in across - 1:
		for i in across - 1:
			var at := j * across + i
			if maxf(maxf(points[at].y, points[at + 1].y), maxf(points[at + across].y, points[at + across + 1].y)) <= OPEN_Y:
				continue
			corners.append_array([at, at + 1, at + across, at + 1, at + across + 1, at + across])
	return {"points": points, "corners": corners}


func hang(made: Dictionary) -> void:
	name = "RockCover"
	var cover := ArrayOccluder3D.new()
	cover.set_arrays(made.points, made.corners)
	occluder = cover
	RenderingServer.viewport_set_occlusion_rays_per_thread(ceili(float(RAYS) / OS.get_processor_count()))

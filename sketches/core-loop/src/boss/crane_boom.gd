extends MeshInstance3D

const Palette := preload("res://src/core/palette.gd")
const LENGTH := 8.0


func _init() -> void:
	visible = false
	var steel := Palette.solid(Color.WHITE)
	steel.vertex_color_use_as_albedo = true
	steel.metallic = 0.38
	steel.roughness = 0.6
	material_override = steel


# Each winch loads the opposite end of the same chassis. The other arm may already be sweeping.
static func torque(hazard) -> float:
	if not is_instance_valid(hazard) or hazard.is_done():
		return 0.0
	if not hazard.is_live():
		var wind: float = hazard.warn_fraction()
		return smoothstep(0.0, 0.5, wind) - 1.62 * smoothstep(0.77, 1.0, wind)
	var strike: float = hazard.live_fraction()
	return -0.62 - 0.20 * smoothstep(0.0, 0.06, strike) + 1.02 * smoothstep(0.06, 0.42, strike) \
		- 0.20 * smoothstep(0.42, 0.84, strike)


static func sweep_weight(hazard) -> float:
	if not is_instance_valid(hazard):
		return 0.0
	var elapsed: float = hazard.age - hazard.warn_seconds - hazard.live_seconds
	return smoothstep(0.0, 0.18, hazard.age) * (1.0 - smoothstep(0.0, 0.32, elapsed))


static func compression(hazard) -> float:
	if not is_instance_valid(hazard):
		return 0.0
	var t: float = hazard.age - hazard.warn_seconds - hazard.live_seconds
	# Take the weight just before the limit, dwell on the stops, then rebound once.
	return smoothstep(-0.12, 0.015, t) - 1.28 * smoothstep(0.11, 0.24, t) + 0.28 * smoothstep(0.24, 0.46, t)


static func touchdown(hazard) -> float:
	if not is_instance_valid(hazard) or hazard.is_done():
		return 0.0
	var t: float = hazard.age - hazard.warn_seconds
	# The load hits the stops on release and springs back once, before the long sweep.
	return smoothstep(-0.05, 0.006, t) - 1.82 * smoothstep(0.068, 0.17, t) \
		+ 0.94 * smoothstep(0.17, 0.32, t) - 0.12 * smoothstep(0.32, 0.43, t)


static func counterweight(port, starboard) -> float:
	if not is_instance_valid(starboard) or starboard.is_done():
		return 0.0
	var free := 1.0
	if is_instance_valid(port):
		if not port.is_done():
			return 0.0
		free = smoothstep(0.08, 0.32, port.age - port.warn_seconds - port.live_seconds)
	var drop: float = starboard.age - starboard.warn_seconds
	return free * smoothstep(0.32, 0.60, starboard.warn_fraction()) * (1.0 - smoothstep(-0.02, 0.30, drop))


# The sheave stays above the load. Only the hanging cable follows the drum down to the floor.
func deploy(mast: Vector3, head: Vector3, hazard, calm: bool, brace := Vector3.ZERO, buckle := 0.0) -> Vector3:
	var reach := buckle
	var carry := Vector3.ZERO
	if is_instance_valid(hazard):
		reach = smoothstep(0.0, 0.50, hazard.warn_fraction())
		if hazard.is_done():
			var t: float = hazard.age - hazard.warn_seconds - hazard.live_seconds
			reach *= 1.0 - smoothstep(0.13, 0.48, t)
			if not calm:
				var tangent := Vector3(-sin(hazard.a_to), 0.0, cos(hazard.a_to)) * signf(hazard.a_to - hazard.a_from)
				carry = tangent * 1.85 * smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.16, 0.36, t))
	# Between sweeps the jib must still support the stolen load.
	if not calm and (not is_instance_valid(hazard) or hazard.is_done()):
		reach = maxf(reach, smoothstep(8.0, 12.0, (head - mast).slide(Vector3.UP).length()))
	if reach <= 0.0 and brace == Vector3.ZERO:
		visible = false
		return mast
	var span := head - mast
	span.y = maxf(0.25, span.y + 1.0)
	if is_instance_valid(hazard) and not hazard.is_live() and not hazard.is_done():
		var charge: float = hazard.warn_fraction()
		span.y -= 3.1 * smoothstep(2.0, 4.4, mast.y - head.y) * (1.0 - smoothstep(0.48, 0.65, charge))
	span = span.limit_length(10.2 + 4.2 * smoothstep(-3.5, 0.0, head.y - mast.y)) * reach
	if not calm:
		# Take up the load after touchdown, then lower the tip into the end stop.
		if is_instance_valid(hazard) and hazard.is_live():
			var cut: float = hazard.live_fraction()
			span.y += 1.4 * smoothstep(0.14, 0.24, cut) * (1.0 - smoothstep(0.70, 0.96, cut))
		span += carry + brace - Vector3.UP * (0.65 * compression(hazard) + 1.48 * touchdown(hazard))
		# A broken jack folds the shoe down the cable as the brake catches the drum.
		span.y = lerpf(span.y, head.y + 1.16 - mast.y, buckle)
	span.y = maxf(span.y, head.y + 0.85 - mast.y)
	visible = span.length_squared() > 0.04
	if not visible:
		return mast
	var direction := span.normalized()
	var frame := Basis.looking_at(direction, Vector3.UP if absf(direction.y) < 0.999 else Vector3.RIGHT)
	global_transform = Transform3D(frame.scaled_local(Vector3(1.0, 1.0, span.length() / LENGTH)), mast)
	return mast + span


# A tapered lattice leaves daylight between the rails even in silhouette.
static func build(st: SurfaceTool) -> void:
	_rail(st, Vector3(0, 0.86, 0), Vector3(0, 0.49, -LENGTH), 0.76, 0.32, Palette.SAND)
	_rail(st, Vector3(0, -0.86, 0), Vector3(0, -0.49, -LENGTH), 0.86, 0.46, Palette.VERDIGRIS)
	for i in 6:
		var a := float(i) / 6.0
		var b := float(i + 1) / 6.0
		var side := 1.0 if i % 2 == 0 else -1.0
		var p := Vector3(0, side * lerpf(0.86, 0.49, a), -LENGTH * a)
		var q := Vector3(0, -side * lerpf(0.86, 0.49, b), -LENGTH * b)
		_rail(st, p, q, 0.46, 0.23, Palette.AMBER)
	# The sheave runs in a heavy iron shoe. Three brass ribs wrap the casing.
	_rail(st, Vector3(0, 0, 0.36), Vector3(0, 0, -1.18), 1.36, 2.04, Palette.CABLE)
	_rail(st, Vector3(0, 0, -0.89), Vector3(0, 0, -1.16), 1.48, 2.15, Palette.COPPER)
	_rail(st, Vector3(0, 0, -5.56), Vector3(0, 0, -8.33), 1.26, 1.53, Palette.CHARCOAL)
	_rail(st, Vector3(0, 0.72, -5.12), Vector3(0, 1.05, -8.13), 1.46, 0.54, Palette.VERDIGRIS)
	_rail(st, Vector3(0, 0.99, -5.17), Vector3(0, 1.32, -8.18), 1.48, 0.11, Palette.STEEL)
	for z in [-5.83, -6.35, -6.87]:
		_rail(st, Vector3(0, -0.74, z), Vector3(0, 0.72, z - 0.48), 1.32, 0.23, Palette.AMBER)
	_rail(st, Vector3(0, 0, -7.52), Vector3(0, 0, -8.38), 1.58, 1.94, Palette.COPPER)
	_rail(st, Vector3(0, 0, -7.76), Vector3(0, 0, -8.13), 1.78, 2.03, Palette.CABLE)


static func _rail(st: SurfaceTool, a: Vector3, b: Vector3, width: float, depth: float, tone: Color) -> void:
	var x := Vector3.RIGHT * width * 0.5
	var y := Vector3.RIGHT.cross(b - a).normalized() * depth * 0.5
	var points := [a - x - y, a + x - y, a + x + y, a - x + y, b - x - y, b + x - y, b + x + y, b - x + y]
	st.set_color(tone)
	for face in [[0, 1, 2, 3], [5, 4, 7, 6], [1, 5, 6, 2], [4, 0, 3, 7], [3, 2, 6, 7], [4, 5, 1, 0]]:
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_uv(Vector2(1 if k in [1, 2] else 0, 1 if k >= 2 else 0))
			st.add_vertex(points[face[k]])

extends Node3D

# A wall whose surface moves (park file `hall_rows`, `live_walls`): a straight lead, a quarter turn about `centre`, a
# straight runout at `runout_mps`, which carries off a ball that leans on it. The first `flare_run_m` of the lead open outward by `flare_m`, to gather a ball into
# the line. The ball is carried by friction against that surface and by nothing else, so it can leave, brake or change
# height at any moment. Physics sees one StaticBody3D per band and section with a constant surface velocity.
#
# Bands cover heights. A height is a pair, its value at the start of the lead and at the end of the turn (for the runout,
# at its own start and end), running straight between. A band's `speed_mps` is how fast its surface travels at the wall's
# radius and `grip` how hard it holds. Heights no band covers are still wall.

const PATH_STEP_M := 2.0
const TURN_STEP_DEG := 2.0
const ROW_M := 0.9
const FULL_TURN_DEG := 90.0
const THIN_M := 0.01
# Past the flare the curved foot grows out of the floor over this distance. A foot inside the flare throws the ball up.
# It sinks back over the last of the runout, so a ball that comes the other way meets no edge.
const FOOT_GROWS_M := 12.0
# Physics catches a fast ball on the open edge of the next section, which kicks it off the wall. So each section runs on
# behind the one after it, and the turn starts a little behind the lead's face.
const OVERLAP_M := 2.0
const TUCK_M := 0.08

const LANE_M := 12.0

const LEAD := "lead"
const TURN := "turn"
const RUNOUT := "runout"

var _centre := Vector3.ZERO
var _radius := 0.0
var _foot := 0.0
var _height := 0.0
var _lead_m := 0.0
var _flare_m := 0.0
var _flare_run_m := 1.0
var _runout_m := 0.0
var _live_m := 0.0
var _bands: Array = []
var _strips: Array[Dictionary] = []


# The ground a ball needs beside the straight lead and the straight runout of a wall, in park x and z.
static func lanes(row: Dictionary) -> Array[Rect2]:
	var x := float(row.centre[0])
	var z := float(row.centre[1])
	var face := float(row.radius)
	return [Rect2(x + face - LANE_M, z - float(row.lead_m), LANE_M + float(row.flare_m), float(row.lead_m)),
		Rect2(x - float(row.runout_m), z + face - LANE_M, float(row.runout_m), LANE_M)]


func build(row: Dictionary) -> void:
	_centre = Vector3(float(row.centre[0]), 0.0, float(row.centre[1]))
	_radius = float(row.radius)
	_foot = float(row.foot_m)
	_height = float(row.height_m)
	_lead_m = float(row.lead_m)
	_flare_m = float(row.flare_m)
	_flare_run_m = float(row.flare_run_m)
	_runout_m = float(row.runout_m)
	_live_m = _lead_m + _radius * deg_to_rad(FULL_TURN_DEG)
	_bands = row.bands
	var still := {"speed_mps": 0.0, "grip": float(row.still_grip)}
	for section in [LEAD, TURN]:
		var below := [0.0, 0.0]
		for band: Dictionary in _bands:
			_strip(section, below, band.bottom, still)
			_strip(section, band.bottom, band.top, band)
			below = band.top
		_strip(section, below, [_height, _height], still)
	_strip(RUNOUT, [0.0, 0.0], row.runout_height_m, {"speed_mps": float(row.runout_mps), "grip": float(row.runout_grip)})


# The strips as built, for whoever draws them: {section, faces, uvs, speed_mps, grip}. Faces are in the park's own
# coordinates and a uv is metres along the wall and metres up its face.
func strips() -> Array[Dictionary]:
	return _strips


# The heights the fastest band covers at `along` metres.
func fastest_span(along: float) -> Vector2:
	var best := {}
	for band: Dictionary in _bands:
		if best.is_empty() or float(band.speed_mps) > float(best.speed_mps):
			best = band
	if best.is_empty():
		return Vector2.ZERO
	var t := clampf(along / _live_m, 0.0, 1.0)
	return Vector2(lerpf(float(best.bottom[0]), float(best.bottom[1]), t), lerpf(float(best.top[0]), float(best.top[1]), t))


# How far along the wall a point stands (metres from the start of the lead) and how high, or an empty dictionary off it.
func locate(point: Vector3) -> Dictionary:
	var rel := point - _centre
	var along := 0.0
	var out := 0.0
	if rel.z <= 0.0:
		along = _lead_m + rel.z
		out = rel.x
	elif rel.x <= 0.0:
		along = _live_m - rel.x
		out = rel.z
	else:
		along = _lead_m + atan2(rel.z, rel.x) * _radius
		out = Vector2(rel.x, rel.z).length()
	if along < 0.0 or along > _live_m + _runout_m or out < _radius - _foot or out > _radius + _foot:
		return {}
	return {"along_m": along, "height_m": point.y, "live": along <= _live_m}


func _strip(section: String, low: Array, high: Array, surface: Dictionary) -> void:
	var uvs := _patch(section, low, high)
	var faces := PackedVector3Array()
	for uv in uvs:
		faces.append(_at(section, uv.x, uv.y))
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var mesh := ConcavePolygonShape3D.new()
	mesh.backface_collision = true
	# The body stands on the shaft, so its angular velocity turns the surface about the shaft.
	var local := PackedVector3Array()
	for p in faces:
		local.append(p - _centre)
	mesh.set_faces(local)
	shape.shape = mesh
	body.add_child(shape)
	var rough := PhysicsMaterial.new()
	rough.friction = float(surface.grip)
	# Takes the ball's own bounce away, so a fast arrival stays on the wall.
	rough.bounce = 1.0
	rough.absorbent = true
	body.physics_material_override = rough
	var speed := float(surface.speed_mps)
	if section == TURN:
		body.constant_angular_velocity = Vector3(0.0, -speed / _radius, 0.0)
	elif section == LEAD:
		body.constant_linear_velocity = Vector3(0.0, 0.0, speed)
	else:
		body.constant_linear_velocity = Vector3(-speed, 0.0, 0.0)
	add_child(body)
	body.position = _centre
	_strips.append({"section": section, "faces": faces, "uvs": uvs, "speed_mps": speed, "grip": float(surface.grip)})


# The triangles of one strip as (metres along, metres up the face).
func _patch(section: String, low: Array, high: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var from: float = {LEAD: 0.0, TURN: _lead_m, RUNOUT: _live_m - OVERLAP_M}[section]
	var to: float = {LEAD: _lead_m + OVERLAP_M, TURN: _live_m, RUNOUT: _live_m + _runout_m}[section]
	var steps := ceili(FULL_TURN_DEG / TURN_STEP_DEG) if section == TURN else ceili((to - from) / PATH_STEP_M)
	var tallest := 0.0
	for k in 2:
		tallest = maxf(tallest, _climb(float(high[k]), _foot) - _climb(float(low[k]), _foot))
	if tallest <= THIN_M:
		return out
	var rows := maxi(1, ceili(tallest / ROW_M))
	var line := []
	for i in steps + 1:
		var s := lerpf(from, to, float(i) / float(steps))
		var t := clampf((s - _live_m) / _runout_m if section == RUNOUT else s / _live_m, 0.0, 1.0)
		var a := _climb(lerpf(float(low[0]), float(low[1]), t), _foot_at(s))
		var b := _climb(lerpf(float(high[0]), float(high[1]), t), _foot_at(s))
		var column := PackedVector2Array()
		for k in rows + 1:
			column.append(Vector2(s, lerpf(a, b, float(k) / float(rows))))
		line.append(column)
	for i in steps:
		for k in rows:
			var a: Vector2 = line[i][k]
			var b: Vector2 = line[i + 1][k]
			var c: Vector2 = line[i + 1][k + 1]
			var d: Vector2 = line[i][k + 1]
			if absf((b - a).cross(c - a)) > 0.001:
				out.append_array([a, b, c])
			if absf((c - a).cross(d - a)) > 0.001:
				out.append_array([a, c, d])
	return out


func _foot_at(along: float) -> float:
	var end := _live_m + _runout_m
	return maxf(THIN_M, _foot * smoothstep(_flare_run_m, _flare_run_m + FOOT_GROWS_M, along) * smoothstep(end, end - FOOT_GROWS_M, along))


# Distance up the wall's face from the floor to a height, where the curved foot is `foot` metres.
static func _climb(height: float, foot: float) -> float:
	if height <= foot:
		return foot * acos(clampf(1.0 - height / foot, -1.0, 1.0))
	return foot * PI * 0.5 + height - foot


# The face at `along` metres down the wall and `climb` metres up it.
func _at(section: String, along: float, climb: float) -> Vector3:
	var foot := _foot_at(along)
	var turned := minf(climb / foot, PI * 0.5)
	var out := _radius - foot + foot * sin(turned)
	var y := foot * (1.0 - cos(turned)) + maxf(0.0, climb - foot * PI * 0.5)
	if section == LEAD:
		out += _flare_m * pow(1.0 - clampf(along / _flare_run_m, 0.0, 1.0), 2.0)
		return _centre + Vector3(out, y, along - _lead_m)
	if section == RUNOUT:
		return _centre + Vector3(_live_m - along, y, out)
	var angle := (along - _lead_m) / _radius
	if angle <= 0.0:
		out += TUCK_M
	return _centre + Vector3(cos(angle) * out, y, sin(angle) * out)

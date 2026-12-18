extends RefCounted

const KEEP := [0.0, 0.34, 0.34, 0.40]
const SAMPLES := 26
const START := 0.45

var _points: Array[Vector3] = []
var _times: Array[float] = []
var _clock := 0.0
var _speed := 0.0
var _surge := 0.0
var _side := Vector3.ZERO


func clear() -> void:
	_points.clear()
	_times.clear()
	_clock = 0.0
	_speed = 0.0
	_surge = 0.0
	_side = Vector3.ZERO


func width() -> float:
	return 0.78 + 0.38 * smoothstep(6.0, 21.0, _speed) + _surge * 0.50


func _reach(eye_distance: float, flare: float, wind: float) -> float:
	var coast := lerpf(1.08, 2.52, smoothstep(7.0, 21.0, _speed))
	var limit := eye_distance * lerpf(0.50, 0.64, smoothstep(3.0, 7.0, eye_distance))
	var draw := coast + _surge * 2.80 + flare * 0.65 + wind * 1.10
	return minf(limit, maxf(0.86, draw))


# The ink and glints sample one arc, with a short flare when speed changes.
func sample(delta: float, at: Vector3, speed: float, tier: int, eye_distance: float, flare := 0.0, wind := 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if delta <= 0.0:
		return out
	if not _points.is_empty() and at.distance_to(_points[0]) > maxf(3.0, 2.0 * delta * speed):
		clear()
	if not _points.is_empty():
		_surge = clampf(_surge + (speed - _speed) * 0.28, -1.0, 1.0) * exp(-4.0 * delta)
	_speed = speed
	_clock += delta
	_points.push_front(at)
	_times.push_front(_clock)
	var keep: float = KEEP[tier]
	while _points.size() > 2 and _clock - _times.back() > keep:
		_points.pop_back()
		_times.pop_back()
	if keep <= 0.0 or _points.size() < 3:
		_side = Vector3.ZERO
		return out
	var lengths := PackedFloat32Array([0.0])
	var total := 0.0
	var flight := wind * smoothstep(11.0, 20.0, speed)
	var limit := _reach(eye_distance, flare, flight)
	for i in range(1, _points.size()):
		total += _points[i].distance_to(_points[i - 1])
		lengths.append(total)
		if total >= limit:
			break
	var end := minf(total, limit)
	if end < START + 0.35:
		return out
	var seg := 0
	for i in SAMPLES:
		var d := lerpf(START, end, float(i) / float(SAMPLES - 1))
		while seg < lengths.size() - 2 and lengths[seg + 1] < d:
			seg += 1
		var f := (d - lengths[seg]) / maxf(lengths[seg + 1] - lengths[seg], 0.0001)
		out.append(_points[seg].lerp(_points[seg + 1], f))
	_bow(out, end - START, flight)
	return out


# The tips trail below a launch and curl upwards on a dive. On a turn,
# exaggerate the bend in the travelled line without moving either attachment.
# Bend the centre path once so both streamers keep exactly the same curve.
static func _bow(path: Array[Vector3], span: float, flight: float) -> void:
	var head := path[0]
	var chord := path[-1] - head
	var side := Vector3.UP.cross(chord).normalized()
	var dive := smoothstep(0.28, 0.72, chord.y / span)
	var lift := flight * smoothstep(0.5, 2.6, span) * lerpf(-0.48, 1.05, dive)
	var curve_cap := lerpf(0.28, 0.44, smoothstep(1.2, 4.2, span))
	for i in range(1, SAMPLES):
		var u := float(i) / float(SAMPLES - 1)
		var turn := (path[i] - head - chord * u).dot(side)
		path[i] += side * clampf(turn * 1.02, -curve_cap, curve_cap) + Vector3.UP * (lift * u * u)


# Project the path's transverse axis into the view plane once. At half the
# depth, half the world offset keeps the two edges the same distance apart.
func flanks(points: Array[Vector3], view: Transform3D, at: Vector3) -> Array[Vector3]:
	var back := view.basis.z
	var depth := maxf(0.1, back.dot(view.origin - at))
	var chord := points[0] - points[-1]
	var across := chord.cross(view.origin - points[0]).slide(back)
	var previous := view.basis.x if _side.is_zero_approx() else _side
	if across.length_squared() < 0.0001:
		across = previous.slide(back)
	if across.is_zero_approx():
		across = view.basis.x
	var candidate := across.normalized()
	if candidate.dot(previous) < 0.0:
		candidate = -candidate
	_side = candidate if _side.is_zero_approx() else previous.lerp(candidate, 0.28).normalized()
	var offsets: Array[Vector3] = []
	for point in points:
		offsets.append(_side * (back.dot(view.origin - point) / depth))
	return offsets

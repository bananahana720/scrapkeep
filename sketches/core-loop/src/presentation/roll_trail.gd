extends RefCounted

const KEEP := [0.0, 0.16, 0.26, 0.40]
const SAMPLES := 18
const START := 0.45

var _points: Array[Vector3] = []
var _times: Array[float] = []
var _clock := 0.0
var _speed := 0.0
var _surge := 0.0


func clear() -> void:
	_points.clear()
	_times.clear()
	_clock = 0.0
	_speed = 0.0
	_surge = 0.0


func width() -> float:
	return 0.85 + 0.36 * smoothstep(6.0, 21.0, _speed) + _surge * 0.44


func _reach(eye_distance: float, flare: float) -> float:
	var span := lerpf(1.18, 2.17, smoothstep(7.0, 22.0, _speed))
	return minf(eye_distance * 0.52, maxf(0.86, span + _surge * 1.3 + flare * 0.48))


# The ink and glints sample one arc, with a short flare when speed changes.
func sample(delta: float, at: Vector3, speed: float, tier: int, eye_distance: float, flare := 0.0) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if delta <= 0.0:
		return out
	if not _points.is_empty() and at.distance_to(_points[0]) > maxf(3.0, 2.0 * delta * speed):
		clear()
	if not _points.is_empty():
		_surge = clampf(_surge + (speed - _speed) * 0.24, -1.0, 1.0) * exp(-5.0 * delta)
	_speed = speed
	_clock += delta
	_points.push_front(at)
	_times.push_front(_clock)
	var keep: float = KEEP[tier]
	while _points.size() > 2 and _clock - _times.back() > keep:
		_points.pop_back()
		_times.pop_back()
	if keep <= 0.0 or _points.size() < 3:
		return out
	var lengths := PackedFloat32Array([0.0])
	var total := 0.0
	var limit := _reach(eye_distance, flare)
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
	return out

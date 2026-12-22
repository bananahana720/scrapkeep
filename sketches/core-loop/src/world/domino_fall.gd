extends RefCounted

# How a run of tall slabs goes over, built from one domino_rows entry and the ground under it.
# Everything is worked out once: where each slab stands, how far over it goes, and when. It touches no node.
#
# A slab's angle is measured from upright. Its origin is the front lower edge it tips over, its own -Z is the
# way it falls, and its back face (local z = THICK_M) is the road on top once it lies.

const HEIGHT_M := 50.0
const WIDTH_M := 12.0
const THICK_M := 4.0
# How hard the fall runs away from upright: higher starts slower and ends faster.
const CURVE := 3.0
const EMBED_M := 0.3
const SCAN_DEG := 0.25
const SCAN_END_DEG := 110.0
# A slab is clear of the ground over its first metres, which the pivot itself holds.
const FOOT_M := 6.0
const SAMPLE_M := 1.0


class Slab extends RefCounted:
	var pivot := Vector3.ZERO
	var yaw := 0.0
	# Where the fall ends up pointing. Not the same as yaw only for a slab that twists on its way down.
	var yaw_end := 0.0
	var sink := 0.0
	var embed := EMBED_M
	# It rests on the ground alone, whatever the next one does.
	var alone := false
	var hit := 0.0
	var rest := 0.0
	# Seconds from the start of this slab's fall to the next one being struck, at a gentle ram.
	var lead := 0.0
	var ramp := false


var slabs: Array[Slab] = []
var pace := 1.0

var _pace_row := Vector4(14.0, 24.0, 1.0, 0.88)


func _init(row: Dictionary, ground: Callable) -> void:
	var points: Array = row["slabs"]
	var sinks: Dictionary = row.get("sink_m", {})
	var alone: Array = row.get("alone", [])
	var turn: Dictionary = row.get("turn", {})
	var lead := float(row["first_s"])
	for i in points.size():
		var s := Slab.new()
		var at: Array = points[i]
		s.pivot = Vector3(float(at[0]), float(ground.call(float(at[0]), float(at[1]))), float(at[1]))
		var from: Array = points[i] if i + 1 < points.size() else points[i - 1]
		var to: Array = points[i + 1] if i + 1 < points.size() else points[i]
		s.yaw = heading_yaw(Vector2(float(to[0]) - float(from[0]), float(to[1]) - float(from[1])))
		s.yaw_end = s.yaw
		if int(turn.get("slab", 0)) == i + 1:
			var toward: Array = turn["toward"]
			s.yaw_end = heading_yaw(Vector2(float(toward[0]) - s.pivot.x, float(toward[1]) - s.pivot.z))
		s.sink = float(sinks.get(str(i + 1), 0.0))
		s.alone = alone.has(float(i + 1)) or alone.has(i + 1)
		s.embed = maxf(EMBED_M, s.sink) if s.alone else EMBED_M
		s.lead = lead
		s.ramp = i + 1 == points.size()
		lead *= float(row["quicken"])
		slabs.append(s)
	for i in slabs.size() - 1:
		slabs[i].hit = _contact(slabs[i], slabs[i + 1], 0.0)
	slabs[-1].hit = slabs[-2].hit
	for i in range(slabs.size() - 1, -1, -1):
		var s := slabs[i]
		if s.ramp:
			s.rest = deg_to_rad(90.0 - float(row["ramp_deg"]))
			continue
		s.rest = _grounded(s, ground)
		# A slab that twists, or meets one that has, does not come to lean on it.
		if not s.alone and s.yaw_end == s.yaw and slabs[i + 1].yaw_end == slabs[i + 1].yaw:
			s.rest = minf(s.rest, _lean_on(s, slabs[i + 1]))
		s.rest = maxf(s.rest, s.hit)
	var speeds: Array = row["ram_mps"]
	var paces: Array = row["pace"]
	_pace_row = Vector4(float(speeds[0]), float(speeds[1]), float(paces[0]), float(paces[1]))


# The yaw that turns a model's -Z to face this way on the ground.
static func heading_yaw(way: Vector2) -> float:
	return atan2(-way.x, -way.y)


# A harder ram starts a quicker run, so the race stays a race at any speed.
func set_ram(speed: float) -> void:
	pace = lerpf(_pace_row.z, _pace_row.w, clampf((speed - _pace_row.x) / (_pace_row.y - _pace_row.x), 0.0, 1.0))


func angle(i: int, t: float) -> float:
	var s := slabs[i]
	if t <= 0.0:
		return 0.0
	var u := t / (s.lead * pace)
	return minf(s.hit * (cosh(CURVE * u) - 1.0) / (cosh(CURVE) - 1.0), s.rest)


func hit_time(i: int) -> float:
	return slabs[i].lead * pace


func rest_time(i: int) -> float:
	var s := slabs[i]
	return s.lead * pace * acosh(1.0 + s.rest / s.hit * (cosh(CURVE) - 1.0)) / CURVE


# When every slab lies still, counted from the first one starting to move, with nothing in the way.
func length_s() -> float:
	var start := 0.0
	var last := 0.0
	for i in slabs.size():
		last = maxf(last, start + rest_time(i))
		start += hit_time(i)
	return last


# Where slab i is at this angle from upright.
func pose(i: int, angle_from_up: float) -> Transform3D:
	var s := slabs[i]
	var gone := smoothstep(s.hit, maxf(s.rest, s.hit + 0.01), angle_from_up)
	var basis := Basis(Vector3.UP, lerp_angle(s.yaw, s.yaw_end, gone)) * Basis(Vector3.RIGHT, -angle_from_up)
	return Transform3D(basis, s.pivot + Vector3.DOWN * s.sink * gone)


# Metres from a point to the slab's box at that pose: zero inside it.
static func distance(at: Vector3, pose_of: Transform3D) -> float:
	var p := pose_of.affine_inverse() * at
	var out := p - p.clamp(Vector3(-WIDTH_M * 0.5, 0.0, 0.0), Vector3(WIDTH_M * 0.5, HEIGHT_M, THICK_M))
	return out.length()


# The first angle at which this slab's face meets the next one, standing at `other_angle`.
func _contact(s: Slab, next: Slab, other_angle: float) -> float:
	var a := 0.0
	var other := Transform3D(Basis(Vector3.UP, next.yaw) * Basis(Vector3.RIGHT, -other_angle), next.pivot)
	while a < deg_to_rad(SCAN_END_DEG):
		if _meets(s, a, other):
			return a
		a += deg_to_rad(SCAN_DEG)
	return deg_to_rad(SCAN_END_DEG)


# The furthest this slab can tip before its face would pass into the next one where that one lies.
func _lean_on(s: Slab, next: Slab) -> float:
	var other := Transform3D(Basis(Vector3.UP, next.yaw) * Basis(Vector3.RIGHT, -next.rest), next.pivot + Vector3.DOWN * next.sink)
	var a := s.hit
	while a < deg_to_rad(SCAN_END_DEG):
		if _meets(s, a + deg_to_rad(SCAN_DEG), other):
			return a
		a += deg_to_rad(SCAN_DEG)
	return a


func _meets(s: Slab, a: float, other: Transform3D) -> bool:
	var face := Transform3D(Basis(Vector3.UP, s.yaw) * Basis(Vector3.RIGHT, -a), s.pivot)
	var d := FOOT_M
	while d <= HEIGHT_M:
		if distance(face * Vector3(0.0, d, 0.0), other) <= 0.05:
			return true
		d += SAMPLE_M
	return false


func _grounded(s: Slab, ground: Callable) -> float:
	var a := s.hit
	var foot := s.pivot.y - s.sink
	while a < deg_to_rad(SCAN_END_DEG):
		var next := a + deg_to_rad(SCAN_DEG)
		var basis := Basis(Vector3.UP, s.yaw_end) * Basis(Vector3.RIGHT, -next)
		var d := FOOT_M
		while d <= HEIGHT_M:
			var p := s.pivot + basis * Vector3(0.0, d, 0.0)
			if foot + p.y - s.pivot.y < float(ground.call(p.x, p.z)) - s.embed:
				return a
			d += SAMPLE_M
		a = next
	return a

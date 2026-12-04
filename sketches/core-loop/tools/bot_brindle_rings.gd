extends RefCounted

const Rules := preload("res://src/boss/boss_rules.gd")
const EDGE := 2.0
const PATH_STEP := 1.0
const GAP_TURN := 0.3
const BRAKE_LOOK := 0.4
var known: Array[Dictionary] = []
var _tick := -1
var _first := {}
var _cue: CuedRing = null
var _cue_known := {}


func cue_of(boss) -> CuedRing:
	var preview = boss.reprise_preview() if boss != null and boss.has_method("reprise_preview") else null
	if preview == null or not is_instance_valid(preview):
		_cue = null
		return null
	if _cue == null or _cue.preview != preview:
		_cue = CuedRing.new(preview, Rules.SLAG_REACH)
	return _cue


func read(boss, now: int, reaction_s: float, tps: int, band) -> void:
	if now == _tick:
		return
	_tick = now
	known.clear()
	var up := {}
	var bands := {}
	var cue := cue_of(boss)
	if cue != null:
		var id := cue.get_instance_id()
		up[id] = true
		bands[_key(cue.band())] = true
		if _seen_for(id, now, reaction_s, tps) and (band == null or band.reads(id)):
			_cue_known[_key(cue.band())] = true
			known.append({"band": cue.band(), "centre": cue.centre(), "state": "cued"})
	var hazards: Array = boss.active_hazards() if boss != null and boss.has_method("active_hazards") else []
	for h in hazards:
		if not is_instance_valid(h) or not String(h.attack_id).begins_with("slag_ring"):
			continue
		var id: int = h.get_instance_id()
		var b := Vector2(h.r_in, h.r_out)
		up[id] = true
		bands[_key(b)] = true
		var seen: bool = _seen_for(id, now, reaction_s, tps) and (band == null or band.reads(id))
		if seen or _cue_known.has(_key(b)):
			known.append({"band": b, "centre": h.centre, "state": "live" if h.is_live() else "warned"})
	for id in _first.keys():
		if not up.has(id):
			_first.erase(id)
	for k in _cue_known.keys():
		if not bands.has(k):
			_cue_known.erase(k)


func close_known() -> bool:
	for ring in known:
		if (ring["band"] as Vector2).y <= Rules.FURNACE_CLOSE_BAND.y + 0.5:
			return true
	return false


func safe_radius() -> float:
	var r := Rules.FURNACE_CLOSE_BAND.y + EDGE + 0.5
	for _pass in known.size() + 1:
		var moved := false
		for ring in known:
			var b: Vector2 = ring["band"]
			if r >= b.x - EDGE and r <= b.y + EDGE:
				r = b.y + EDGE + 0.5
				moved = true
		if not moved:
			break
	return r


func covers(point: Vector3) -> bool:
	for ring in known:
		var c: Vector3 = ring["centre"]
		var r := Vector2(point.x - c.x, point.z - c.z).length()
		var b: Vector2 = ring["band"]
		if r >= b.x - EDGE and r <= b.y + EDGE:
			return true
	return false


func crosses(from: Vector3, to: Vector3) -> bool:
	if known.is_empty():
		return false
	var length := Vector2(to.x - from.x, to.z - from.z).length()
	var steps := maxi(1, ceili(length / PATH_STEP))
	for i in range(1, steps + 1):
		if covers(from.lerp(to, float(i) / float(steps))):
			return true
	return false


func steer_within(ball: Vector3, steer: Vector3) -> Vector3:
	if known.is_empty() or not crosses(ball, steer):
		return steer
	var c: Vector3 = known[0]["centre"]
	var r_ball := Vector2(ball.x - c.x, ball.z - c.z).length()
	var lo := 0.0
	var hi := INF
	for ring in known:
		var b: Vector2 = ring["band"]
		if r_ball >= b.x and r_ball <= b.y:
			return steer
		if b.y < r_ball:
			lo = maxf(lo, b.y + EDGE)
		else:
			hi = minf(hi, b.x - EDGE)
	if hi - lo < 2.0 * EDGE:
		return steer
	var a_ball := atan2(ball.z - c.z, ball.x - c.x)
	var a_steer := atan2(steer.z - c.z, steer.x - c.x)
	var a := a_ball + clampf(wrapf(a_steer - a_ball, -PI, PI), -GAP_TURN, GAP_TURN)
	var r := clampf(Vector2(steer.x - c.x, steer.z - c.z).length(), lo + EDGE * 0.5, hi - EDGE * 0.5)
	return Vector3(c.x + cos(a) * r, steer.y, c.z + sin(a) * r)


func rolling_onto(ball: Vector3, velocity: Vector3) -> bool:
	if known.is_empty() or _on_ring(ball):
		return false
	return _on_ring(ball + Vector3(velocity.x, 0.0, velocity.z) * BRAKE_LOOK)


func _on_ring(point: Vector3) -> bool:
	for ring in known:
		var c: Vector3 = ring["centre"]
		var r := Vector2(point.x - c.x, point.z - c.z).length()
		var b: Vector2 = ring["band"]
		if r >= b.x and r <= b.y:
			return true
	return false


func covers_radius(r: float) -> bool:
	for ring in known:
		var b: Vector2 = ring["band"]
		if r >= b.x - EDGE and r <= b.y + EDGE:
			return true
	return false


func _seen_for(id: int, now: int, reaction_s: float, tps: int) -> bool:
	if not _first.has(id):
		_first[id] = now
	return float(now - int(_first[id])) / float(tps) >= reaction_s


static func _key(b: Vector2) -> String:
	return "%.1f:%.1f" % [b.x, b.y]


class CuedRing:
	extends RefCounted
	var preview: Node3D
	var reach: float

	func _init(of: Node3D, height: float) -> void:
		preview = of
		reach = height

	func band() -> Vector2:
		return Vector2(preview.r_in, preview.r_out)

	func centre() -> Vector3:
		return preview.centre

	func contains(point: Vector3) -> bool:
		if not is_instance_valid(preview):
			return false
		var above: float = point.y - preview.ground_at(point)
		if above > reach or above < -2.0:
			return false
		var r := Vector2(point.x - preview.centre.x, point.z - preview.centre.z).length()
		return r >= preview.r_in and r <= preview.r_out

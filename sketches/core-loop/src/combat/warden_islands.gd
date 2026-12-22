extends RefCounted

const Moorings := preload("res://src/combat/island_moorings.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# A horizontal slice through each braid meets the line of flight at sail height.
const FEET := [Vector3(-23, 46, 359), Vector3(158, 46, 562), Vector3(-144, 46, 603)]
const TOPS := [Vector3(-11, 140, 441), Vector3(79, 140, 541), Vector3(-72, 154, 562)]
const RIDES := [Vector3(-67, 79, 45), Vector3(80, 50, 650), Vector3(-140, 50, 492)]
const BRAID := 11.15
const EYE := 13.0
const RAM := 8.0
const FALL := 2.2
const RETURN_TIME := 4.0
const PLUCK_WARN := 0.9
const BEATS := [1.6, 1.1]
const RETURN_SPOTS := [Vector3.ZERO, Vector3(92, -15, -46), Vector3(-82, -15, 30)]
const IMPACT_TIME := 1.15
const TURN_TIME := 0.35

class Knots:
	extends "res://src/combat/boss_posture.gd"
	var mounted_warden: WeakRef

	func apply(result: Dictionary, frame: int) -> void:
		if result.get("knot", false) and chunks > 0:
			chunks -= 1
			shatter_frame = frame
			posture = 0.0

var island_tilt_deg := 0.0
var island_sink := 0.0
var tilt_away := Vector3.FORWARD
var cleared := 0
var open := false
var turns := 0
var plucks := 0
var _inside := false
var _view: Moorings
var _rig
var _fall := 0.0
var _last_eye := Vector3.ZERO
var _launch := Vector3.ZERO
var _swing := 0.0
var _drop := 0.0
var _wind := 0.0
var _waiting := 0.0
var _hazards: Array[Dictionary] = []
var _reload := 2.0
var _still := 0.0
var _beats_left := 0
var _next_string := 0
var _returning := false
var _arc_start := Vector3.ZERO
var _arc_time := 0.0
var _stamp_next := true
var _stamp := 0.0
var _on_foot := false
var _lift := false
var _can_launch := false
var _inbound := false
var _at_winch := false


func charge_allowed(_warden) -> bool:
	return false


func mount_offset(_warden, _clock: float) -> Vector3:
	var t := minf(1.0, _fall / FALL)
	# Leave in the direction of the hit, then fall beyond the gate with the loose chain.
	var over_edge := Vector3.BACK * (222.0 - _last_eye.z)
	var flight := _launch * (2.0 * t * (1.0 - t)) + over_edge * t * t
	return _last_eye + flight - Vector3.UP * (_drop + 93.0 * pow(t, 5.0))


func prepare_mount(w) -> void:
	var knots := Knots.new()
	w.replace_posture(knots)
	knots.chunks = FEET.size()
	w.target.body().add_collision_exception_with(w)
	_view = Moorings.new()
	w.add_child(_view)
	_view.build(w.terrain, FEET, TOPS)


func step(w, delta: float) -> void:
	if not is_instance_valid(_rig):
		_rig = w.get_tree().get_first_node_in_group("island_rig")
		if is_instance_valid(_rig):
			_rig.allow_passage(w.target.body())
	var p = w.target
	var at: Vector3 = p.shown_position()
	var v: Vector3 = p.state.velocity
	if _fall > 0.0:
		_fall += delta
		var t := minf(_fall / FALL, 1.0)
		w.rotation = Vector3(-TAU * t, 0.0, PI * t)
		_view.tumble(w.global_position, t)
		if _fall >= FALL:
			if is_instance_valid(_rig):
				_rig.settle(w.terrain, p)
			_pay(w)
		return
	var foot: Vector3 = FEET[cleared]
	if _returning:
		_arc_time = minf(_arc_time + delta, RETURN_TIME)
		var phase := _arc_time / RETURN_TIME
		_last_eye = _arc_start.lerp(RETURN_SPOTS[cleared], smoothstep(0.0, 1.0, phase))
		_last_eye.y += sin(PI * phase) * 48.0
	elif cleared == FEET.size() - 1:
		var toward: Vector3 = (slice_at(cleared, 84.0) - w.home).slide(Vector3.UP).normalized()
		_last_eye = _last_eye.move_toward(toward * 18.0 + Vector3.UP * 3.0, delta * 12.0)
	_at_winch = at.y < 58.0 and at.distance_to(foot) < (54.0 if _at_winch else 42.0)
	var near := at.distance_to(w.home) < 300.0
	# The outward arc of the wheel and the flight away after a hit
	# both pass above rope height. Only call the cut on the inbound leg.
	var approach := (slice_at(cleared, 84.0) - at).slide(Vector3.UP).normalized()
	var closing := v.dot(approach)
	if p.state.grounded or at.y < 61.0 or closing < 0.0:
		_inbound = false
	elif at.y > 76.0 and closing > 0.85 * v.length():
		_inbound = cleared > 0 or at.z > 166.0
	if near:
		_waiting += delta
		if _waiting >= 20.0:
			_sound(w, "ride_cable_clink", w.global_position if open else foot, 1.3)
			_waiting = 0.0
		_wind_step(p, at, v, delta)
	if (near and (cleared > 0 or open)) or _beats_left in [1, 2]:
		_attack(w, at, v, delta)
	_step_marks(w, at, delta)
	_swing = maxf(0.0, _swing - delta)
	_stamp = maxf(0.0, _stamp - delta)
	var down := open and not _returning and (_on_foot or _swing <= 0.0)
	var reach := 15.0 + _last_eye.y if down or (_stamp > 0.0 and not _returning) else 0.0
	_drop = move_toward(_drop, reach, 16.0 * delta)
	island_tilt_deg = move_toward(island_tilt_deg, 10.0 if open else 2.0 * cleared, delta * 7.0)
	island_sink = move_toward(island_sink, 4.0 * (cleared + int(open)), delta * 2.0)
	var turn := smoothstep(0.0, TURN_TIME, _stamp) * smoothstep(0.0, TURN_TIME, IMPACT_TIME + TURN_TIME - _stamp)
	var away := _returning and _arc_time < RETURN_TIME
	_view.pose(w.global_position, at, cleared, open and not away, turn, _rig)
	if away:
		return
	if open:
		if at.distance_to(w.global_position) <= EYE + Tuning.RADIUS and v.length() >= RAM:
			_strike(w, v.length())
		return
	var line := slice_at(cleared, at.y)
	var distance := at.distance_to(line)
	if distance > BRAID + Tuning.RADIUS + 3.0:
		_inside = false
	if _inside or distance > BRAID + Tuning.RADIUS or v.length() < RAM:
		return
	_inside = true
	_on_foot = p.state.grounded or at.y < foot.y + 6.0
	if _on_foot and turns == 0:
		for i in range(_hazards.size() - 1, -1, -1):
			if _hazards[i].kind == "pluck" and _hazards[i].index == cleared:
				_erase(i)
		turns += 1
		_view.loosen(cleared)
		_signal_hit(w, v.length())
		_sound(w, "clank", at, 0.8)
		return
	open = true
	_clear_marks()
	_beats_left = 3 if cleared + 1 < FEET.size() else 0
	_next_string = cleared + 1
	_reload = 1.1
	_view.part_braid(cleared, at.y)
	_swing = 4.5
	_waiting = 0.0
	tilt_away = (foot - w.home).slide(Vector3.UP).normalized()
	_signal_hit(w, v.length())
	_sound(w, "warn_tether", at, 0.85)
	# The broken drum unwinds sideways. Leave the roll from the teeth
	# to the eye clear, while an aerial cut still lashes straight across it.
	var lash := -tilt_away
	if _on_foot:
		lash = lash.rotated(Vector3.UP, PI / 3.0)
	var lane := Telegraph.lane(_view, w.terrain, Threat.Type.LANE, foot, lash, 165.0, 12.0, 4.5, 1.0)
	lane.name = "WhipLane"
	_mark(lane, "whip", 1.0)


static func slice_at(index: int, height: float) -> Vector3:
	var a: Vector3 = FEET[index]
	var b: Vector3 = TOPS[index]
	return a.lerp(b, clampf(inverse_lerp(a.y, b.y, height), 0.0, 1.0))


func _signal_hit(w, speed: float) -> void:
	if w.fleet != null:
		w.fleet.events().enemy_struck.emit(w, "ram", speed)


func _strike(w, speed: float) -> void:
	_signal_hit(w, speed)
	_sound(w, "smash_crack", w.global_position, 0.85)
	if cleared > 0 and not _returning:
		# No new chunk or heal here. This is the same eye on its backswing.
		_returning = true
		_arc_time = 0.0
		_arc_start = w.global_position - w.home
		_last_eye = _arc_start
		_drop = 0.0
		return
	_returning = false
	cleared += 1
	_inbound = false
	_at_winch = false
	open = false
	turns = 0
	_inside = false
	_waiting = 0.0
	if cleared == FEET.size():
		_fall = 0.001
		var heading: Vector3 = w.target.planar_velocity().normalized()
		_launch = heading * 92.0 + Vector3.BACK * 24.0
		_view.break_chain(w.global_position)
		_clear_marks()
		if is_instance_valid(_rig):
			_rig.detach_hand()
	else:
		_pay(w)


func _pay(w) -> void:
	var paid: float = w.hp - w.max_hp * (FEET.size() - cleared) / FEET.size()
	w.apply_posture_hit({"knot": true, "dealt": paid})
	w.take_damage(paid)


func _wind_step(p, at: Vector3, v: Vector3, delta: float) -> void:
	_wind += delta
	# Jump and keep the sail key down to ride the updraft. Flying in from
	# above never catches it, and letting go is an immediate opt-out.
	if p.state.grounded:
		_can_launch = at.y < 58.0
		_lift = false
	elif _can_launch:
		_lift = p.intent.jump_held and v.y > 4.0
		_can_launch = false
	if not p.intent.jump_held or at.y >= 82.0:
		_lift = false
	if _lift:
		var thrust := clampf((21.0 - v.y) * 6.0 + p.tuning.f("gravity"), 0.0, 45.0)
		p.add_external_accel(Vector3.UP * thrust)
	_view.updraft(at, _lift, _wind)
	if cleared > 0 and p.kit.gliding and at.y > 58.0:
		# Always normal to the flight, even if the pilot doubles back.
		p.add_external_accel(v.cross(Vector3.UP).normalized() * sin(_wind * 3.0) * 3.5)


func _attack(w, at: Vector3, v: Vector3, delta: float) -> void:
	_still = _still + delta if v.length() < 5.0 else 0.0
	_reload = maxf(0.0, _reload - delta)
	if _reload > 0.00001:
		return
	# Start on the way down. Once the hand starts playing, keep the beat
	# even if the pilot jumps or takes a cable out of the bowl.
	if _beats_left in [0, 3]:
		if at.y < FEET[cleared].y - 3.0 or v.y > 4.0 or (at.y > 58.0 and at.y + v.y * PLUCK_WARN > 52.0):
			return
	var first := cleared + int(open or turns > 0)
	if _beats_left > 0 and first < FEET.size():
		var index := maxi(_next_string, first)
		var foot: Vector3 = FEET[index]
		# Commit early enough for a fast crossing to beat the string.
		var lead := 0.50 if _beats_left == 1 else 0.72
		var line := (at - foot + v * lead).slide(Vector3.UP)
		var width := 13.0 if _beats_left == 1 else 14.0
		var lane := Telegraph.lane(_view, w.terrain, Threat.Type.LANE, foot, line, 365.0, width, 3.5, PLUCK_WARN)
		lane.name = "Pluck%d" % (index + 1)
		_mark(lane, "pluck", PLUCK_WARN, index)
		plucks += 1
		var cut := cleared + int(open)
		# The far drum can be beyond the audio pool's range. Let the string
		# ring beside the pilot, still in the direction of the plucked foot.
		var note := at.move_toward(lane.center, 24.0)
		_sound(w, "line_twang", note, 0.85 if cut == 1 else 1.28, "threat_lane")
		_next_string = index + 1 if index + 1 < FEET.size() else first
		_beats_left -= 1
		_reload = BEATS[cut - 1] if _beats_left > 0 else 8.5
		return
	# Leave a gap after the three notes before the hand uses its weight.
	_beats_left = 0
	# Crossing zero to reverse into the returning core is not a stop.
	if turns > 0 or cleared == 0 or _still < 0.65:
		return
	var stamp := _stamp_next and cleared == 2
	_reload = 8.5
	_stamp_next = not stamp
	if stamp:
		_stamp = IMPACT_TIME + TURN_TIME
	var point := at + v.slide(Vector3.UP) * IMPACT_TIME
	var ring := Telegraph.ring(_view, w.terrain, Threat.Type.INSTANT, point, 12.0 if stamp else 7.5, 4.0)
	_mark(ring, "stamp" if stamp else "ballast", IMPACT_TIME)
	_sound(w, "warn_tether", ring.center, 0.65 if stamp else 1.3)


func _mark(mark: Node3D, kind: String, seconds: float, string_index := -1) -> void:
	_hazards.append({"mark": mark, "kind": kind, "seconds": seconds, "age": 0.0,
			"index": cleared if string_index < 0 else string_index,
			"stone": _view.weight() if kind == "ballast" else null})


func _step_marks(w, at: Vector3, delta: float) -> void:
	for i in range(_hazards.size() - 1, -1, -1):
		var row := _hazards[i]
		var mark = row.mark
		row.age += delta
		var t := minf(1.0, row.age / row.seconds)
		mark.set_progress(t)
		if row.kind == "pluck":
			_view.pluck(row.index, mark.dir, t)
		elif row.kind == "whip":
			_view.fray(row.index, t, mark.center, mark.dir, mark.length)
		elif row.kind == "stamp" and is_instance_valid(_rig):
			_rig.stamp_shadow(mark.center, mark.radius, t)
		elif row.kind == "ballast":
			row.stone.global_position = mark.center + Vector3.UP * (2.5 + 55.0 * (1.0 - t * t))
		if t < 1.0:
			continue
		if not mark.contains(at) or w.deal_big_hit(Vector3.UP * 4.0):
			_sound(w, "line_twang" if row.kind == "whip" else "womp", mark.center, 0.85)
		_erase(i)


func _erase(i: int) -> void:
	var row := _hazards[i]
	if row.kind == "pluck":
		_view.pluck(row.index, Vector3.ZERO, 1.0)
	for node in [row.mark, row.stone]:
		if is_instance_valid(node):
			node.queue_free()
	_hazards.remove_at(i)


func _clear_marks() -> void:
	while not _hazards.is_empty():
		_erase(_hazards.size() - 1)


func _sound(w, sound: String, point: Vector3, pitch: float, kind := "slammed") -> void:
	if w.fleet != null and w.fleet.ctx != null:
		var root = w.fleet.ctx.root
		if root != null and root.presentation != null and root.presentation.audio != null:
			root.presentation.audio.play_at(kind, point, 0.0, pitch, "SFX", sound)


func chunk_count() -> int:
	return FEET.size()


func mooring_route() -> Dictionary:
	var i := mini(cleared, FEET.size() - 1)
	return {"done": cleared == FEET.size(), "cleared": cleared, "turns": turns, "open": open,
			"ride": RIDES[i], "foot": FEET[i], "returning": _returning}


func plate_reading(w) -> Dictionary:
	if cleared >= FEET.size():
		return {"rope_goal": "roll_gate"}
	if w.target == null:
		return {}
	var at: Vector3 = w.target.shown_position()
	if at.z < -140.0:
		return {}
	var goal := "ride_wheel" if cleared > 0 else "ride_tram"
	if open:
		goal = "turn_core" if _returning and _arc_time < RETURN_TIME else "smash_core"
	elif _inbound:
		goal = "cut_rope"
	elif turns > 0 or (cleared == 0 and at.z > 205.0) or _at_winch:
		goal = "ram_winch"
	return {"mount": "under_island", "rope_goal": goal}


func plate_targets(w) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var goal: String = plate_reading(w).get("rope_goal", "")
	if goal in ["smash_core", "turn_core"]:
		result.append({"at": w.global_position, "what": "core"})
	elif goal == "cut_rope":
		result.append({"at": slice_at(cleared, 85.0), "what": "rope"})
	elif goal == "ram_winch":
		result.append({"at": FEET[cleared], "what": "winch"})
	elif goal in ["ride_tram", "ride_wheel"]:
		result.append({"at": RIDES[cleared], "what": "lift"})
	return result

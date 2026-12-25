extends RefCounted

signal island_tilted(degrees: float, away: Vector3)
signal took_off(from_perch: int, to_perch: int)
signal landed(perch: int)
signal knocked_down(at: Vector3)
signal lightning_at(at: Vector3)
signal attack_cue(attack: String, seconds: float)
signal attack_landed(attack: String)

const FlashGuard := preload("res://src/core/flash_guard.gd")

const TILT_DEGREES := 10.0
const PIVOT_HEIGHT := 118.0
const SWING_OUT := 1.2
const SWING_BACK := 2.8
const LENS_DROP := 10.0
const ISLAND_SINK := 2.0
const FALTER_SECONDS := 0.5
const FLIGHT_SECONDS := 3.0
const ARC_RISE := 9.0
const KNOCK_SECONDS := 1.0
const FALL_ACCEL_FRACTION := 0.6
const CLIMB_SECONDS := 2.0
# A hand pulled down by a delivery lies this long before it climbs back.
const LIE_SECONDS := 0.7
# What a mark on the ground is called on the death card.
const ATTACK_IDS := {"lightning_mark": "W10"}
# A rammed hand jerks away from the ball this far, is out there at this share of the time and then sinks back.
const JERK_M := 1.2
const JERK_S := 0.45
const JERK_OUT := 0.15
# Its light catches twice more before it stays out: from and until, in seconds after the ram.
const CATCHES := [Vector2(0.08, 0.16), Vector2(0.24, 0.30)]
# A mark on neither the slow ball's way nor its ball keeps this much ground between them.
const WAY_ROOM_M := 2.5
# How far apart the places are that a mark tries when its own is taken, and how many lie round each circle.
const TRY_M := 2.0
const TRY_ROUND := 24
# The share of the climb that only goes up.
const CLIMB_UP_FIRST := 0.4
const BOWL_DROP := 30.0
const MARK_M := 9.0
const RIM_M := 126.0
const FOOT_M := 14.0
const GAP_M := 8.0
const MARK_S := 1.45
# The circle falls short of where the ball will be, so rolling on is hit and a boost gets out.
const LEAD_SHARE := 0.8
const LEAD_SHORT_M := 8.1
# The first hop comes soon, because it is what leaves the bolt.
const FIRST_HOP_S := 2.5
const PERCH_OFFSETS := [Vector3.ZERO, Vector3(39.0, 0.0, -67.5), Vector3(-39.0, 0.0, -67.5)]
const ROWS := {
	"pulse": {"charge": 2.0, "recovery": 0.0, "cooldown": 4.0},
	"tilt": {"charge": 2.0, "recovery": SWING_OUT + SWING_BACK, "cooldown": 0.0},
	"knock_down": {"charge": KNOCK_SECONDS, "recovery": 4.0 + CLIMB_SECONDS, "cooldown": 0.0},
}

var island_tilt_deg := 0.0
var tilt_away := Vector3.ZERO
var island_sink := 0.0
var lens_drop := 0.0
var phase := "perched"
var perch := 0
var perch_clock := 0.0
var perch_offsets: Array = PERCH_OFFSETS.duplicate()
var floor_offset := -BOWL_DROP

var _mounting := ""
var _ready := false
var _clock := 0.0
var _charging := false
var _swing_at := -1.0
var _falter := 0.0
var _falter_target := 0.0
var _base_hardpoints: Array = []
var _placed: Array = []
var _cycle := 8.0
var _phase_t := 0.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _target_perch := 0
var _offset := Vector3.ZERO
var _room := LENS_DROP
var _waiting := false
# The relay sets this while the ball carries the bolt or comes for it: the hand stays on its post.
var waits := false
# The relay's answer to where the ball is wanted: {"rings": places that call it, "way": the points of its way there}.
var asks := Callable()
# The marks still to come that leave the slow ball's way free. A climb back to the post fills them up.
var free_marks := 0
# What the park says about a slow ball: {"mps", "turn_s", "ram_s", "free_marks"}, or empty.
var _slow := {}
var lie_s := LIE_SECONDS
# A ram on the ground knocks the lightning out of the hand: back on its post it hops at once, and it lays no mark until
# the next bolt is home or burnt out.
var drained := false
var _drained_at := -INF
var _jerk := Vector3.ZERO
var _relay := false
var _departed := -1
var _hub := Vector3.ZERO
# With one piece left the hand flees to its last stand, behind the posts in perch_offsets. It never hops on from there.
var _posts := 0
# Where the next delivery pulls it down to, or INF: it falls straight down and only out of the air.
var _pull := Vector3.INF


func install(warden) -> void:
	# The park's beacon stands where the spire splits, right in the lane of the last bolts.
	if warden.spec.get("strike_relay", false):
		warden.set_meta("hides_beacon", true)


func mount_offset(warden, clock: float) -> Vector3:
	var delta := maxf(0.0, clock - _clock)
	_clock = clock
	if not _ready:
		_read(warden)
	match _mounting:
		"under_island":
			_offset = _island(warden, delta)
		"spires":
			_offset = _spires(warden, delta)
			return _offset + _jerk * _jerked()
		_:
			_offset = Vector3.ZERO
	return _offset


func start_relay(warden, center: Vector3, stand: Vector3) -> void:
	_hub = _flat(center)
	if not _ready:
		_read(warden)
	_posts = perch_offsets.size()
	perch_offsets.append(stand - warden.home)
	_waiting = false
	perch_clock = _cycle - FIRST_HOP_S


# Commit once. The rings never pursue a change of line after the tell.
func aim(hand) -> Vector3:
	var mark := _flat(hand.target.shown_position())
	if hand.chunks_left() < 4:
		var way: Vector3 = hand.target.planar_velocity() * MARK_S
		mark += way.limit_length(maxf(way.length() * LEAD_SHARE, way.length() - LEAD_SHORT_M))
	mark = _hub + (mark - _hub).limit_length(RIM_M)
	var post := _flat(hand.home + perch_offsets[perch])
	mark = _clear(mark, post, FOOT_M)
	if hand.chunks_left() <= 2:
		mark = _clear(mark, _hub, GAP_M)
	elif _departed >= 0:
		mark = _clear(mark, _flat(hand.home + perch_offsets[_departed]), FOOT_M)
	return _off_the_way(hand, mark)


# No mark covers a ring that calls the ball. The first ones after a climb leave the ball's whole way free as well, or a
# slow ball that does the right thing is the one that is hit. The nearest free place is taken.
func _off_the_way(hand, mark: Vector3) -> Vector3:
	if not asks.is_valid():
		return mark
	var wanted: Dictionary = asks.call()
	var circles: Array[Vector4] = [_circle(_flat(hand.home + perch_offsets[perch]), FOOT_M)]
	for ring: Vector3 in wanted["rings"]:
		circles.append(_circle(_flat(ring), FOOT_M))
	if hand.chunks_left() <= 2:
		circles.append(_circle(_hub, GAP_M))
	var way: Array[Vector3] = []
	if free_marks > 0:
		var ball := _flat(hand.target.shown_position())
		# It rolls on for a while before it has turned.
		way = [ball + hand.target.planar_velocity() * MARK_S, ball]
		for point: Vector3 in wanted["way"]:
			way.append(_flat(point))
	if _is_free(mark, circles, way):
		return mark
	for ring in range(1, ceili(2.0 * RIM_M / TRY_M)):
		for i in TRY_ROUND:
			var at := mark + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / TRY_ROUND) * ring * TRY_M
			if (at - _hub).length() <= RIM_M and _is_free(at, circles, way):
				return at
	return mark


static func _circle(at: Vector3, radius: float) -> Vector4:
	return Vector4(at.x, at.y, at.z, radius)


static func _is_free(mark: Vector3, circles: Array[Vector4], way: Array[Vector3]) -> bool:
	for circle in circles:
		if mark.distance_to(Vector3(circle.x, circle.y, circle.z)) <= circle.w + MARK_M:
			return false
	for i in way.size() - 1:
		if Geometry3D.get_closest_point_to_segment(mark, way[i], way[i + 1]).distance_to(mark) < MARK_M + WAY_ROOM_M:
			return false
	return true


static func _clear(at: Vector3, safe: Vector3, radius: float) -> Vector3:
	var d := at - safe
	if d.length() > radius + MARK_M:
		return at
	return safe + (d.normalized() if d.length_squared() > 0.001 else Vector3.RIGHT) * (radius + MARK_M + 0.5)


func crossing(hand) -> Vector3:
	if hand.chunks_left() > 2 or last_stand():
		return Vector3.INF
	# The gap and the post are 45 m apart. A second nine-metre disk
	# leaves two metres clear at both ends of the straight route.
	var at := _hub + (_flat(hand.home + perch_offsets[perch]) - _hub).normalized() * 19.5
	if asks.is_valid():
		var rings: Array = asks.call()["rings"]
		if free_marks > 0 or rings.any(func(ring): return _flat(ring).distance_to(at) <= FOOT_M + MARK_M):
			return Vector3.INF
	return at


# Named before the delivery: the place on the ground, in the world, where the hand comes down, and how many metres the
# ball has to roll to it. It lies there until a slow ball has turned, arrived and has time left to ram it.
func pull_down_to(warden, at: Vector3, road_m := 0.0) -> void:
	_pull = at - warden.home
	lie_s = LIE_SECONDS
	if road_m > 0.0 and not _slow.is_empty():
		lie_s = maxf(LIE_SECONDS, road_m / float(_slow["mps"]) + float(_slow["turn_s"]) + float(_slow["ram_s"]) - KNOCK_SECONDS)


# True while the hand a delivery pulled down lies on the ground.
func lies() -> bool:
	return _relay and (phase == "down" or phase == "climb" and _phase_t < 0.0)


# Whether a ram would count now: from the moment the hand lies down until it leaves the ground or a ram has counted.
func ram_counts() -> bool:
	return lies() and not drained and not last_stand()


# True for the one ram of a fall that counts. `way` points from the ball to the hand.
func ram(way := Vector3.ZERO) -> bool:
	if not ram_counts():
		return false
	drained = true
	_drained_at = _clock
	_jerk = _flat(way).normalized() * JERK_M
	return true


# While its lightning is knocked out the hand shows no light. With flashes reduced it goes dark at once.
func dark() -> bool:
	var age := _clock - _drained_at
	return drained and (FlashGuard.on or not CATCHES.any(func(lit: Vector2) -> bool: return age >= lit.x and age < lit.y))


func _jerked() -> float:
	var s := (_clock - _drained_at) / JERK_S
	if s >= 1.0:
		return 0.0
	return s / JERK_OUT if s < JERK_OUT else pow(1.0 - (s - JERK_OUT) / (1.0 - JERK_OUT), 2.0)


func recover() -> void:
	drained = false


# How much of its time on the ground is left, from 1 to 0, or -1 while it does not lie there.
func open_share() -> float:
	return clampf(-_phase_t / lie_s, 0.0, 1.0) if lies() and phase == "climb" else -1.0


func last_stand() -> bool:
	return _relay and _posts > 0 and perch == _posts


func strike_ground(hand, ring, cross_mark = null) -> void:
	lightning_at.emit(ring.center)
	var ball: Vector3 = hand.target.shown_position()
	if is_instance_valid(cross_mark):
		lightning_at.emit(cross_mark.center)
	if ring.contains(ball) or (is_instance_valid(cross_mark) and cross_mark.contains(ball)):
		hand.landed_attack = ATTACK_IDS["lightning_mark"]
		hand.deal_big_hit(Vector3.UP * 4.0)
		hand.landed_attack = ""


func charge_allowed(warden) -> bool:
	if _relay:
		return not _waiting and not drained and phase == "perched" and perch_clock + MARK_S + 0.05 < _cycle
	return _mounting != "spires" or phase == "perched"


func on_charge(_warden, seconds: float) -> void:
	_charging = true
	free_marks = maxi(0, free_marks - 1)
	attack_cue.emit("pulse", seconds)
	if _mounting == "under_island":
		attack_cue.emit("tilt", seconds)


func on_pulse(warden, _lifted: bool) -> void:
	_charging = false
	attack_landed.emit("pulse")
	if _mounting != "under_island":
		return
	var out: Vector3 = warden.flat_to_ball()
	out.y = 0.0
	tilt_away = -out.normalized() if out.length() > 0.1 else Vector3.BACK
	_swing_at = _clock
	island_tilted.emit(TILT_DEGREES, tilt_away)
	attack_landed.emit("tilt")


func on_shrug(warden) -> void:
	if _swing_at < 0.0:
		return
	var player = warden.target
	# The knuckle stops at the top. Carry its peak swing speed along the rider's exit.
	var speed := PIVOT_HEIGHT * deg_to_rad(TILT_DEGREES) * PI / (2.0 * SWING_OUT)
	var v: Vector3 = player.planar_velocity()
	if v.length() < speed:
		var heading := v.normalized() if v.length() > 0.1 else tilt_away
		player.add_velocity(heading * (speed - v.length()))


func on_stagger(warden, open: bool) -> void:
	_charging = false
	if _mounting == "under_island":
		_falter_target = 1.0 if open else 0.0
	elif _mounting == "spires":
		if open and (phase == "flight" or phase == "climb" or (_pull.is_finite() and phase == "perched")):
			var under := _pull if _pull.is_finite() else _offset
			_pull = Vector3.INF
			under.y = maxf(floor_offset, _ground_offset(warden, under))
			_begin("knocked", _offset, under)
			drained = false
			attack_cue.emit("knock_down", KNOCK_SECONDS)
		elif not open and (phase == "knocked" or phase == "down"):
			# Back to the post it was torn from, not to the one it came down by.
			_target_perch = _nearest_perch(_from)
			_begin("climb", _offset, perch_offsets[_target_perch])
			if _relay:
				_phase_t = -lie_s


func _read(warden) -> void:
	_ready = true
	_mounting = String(warden.mounting)
	_cycle = float(warden.ADAPT_CYCLE)
	var spec: Dictionary = warden.spec if warden.spec is Dictionary else {}
	_relay = spec.get("strike_relay", false)
	_waiting = _relay
	_slow = spec.get("slow_ball", {})
	var path = spec.get("path", [])
	var first = null
	if path is Array and path.size() >= 2:
		var points: Array = []
		for entry in path:
			var point = _point(entry)
			if point == null:
				points.clear()
				break
			points.append(point)
		if points.size() >= 2:
			first = points[0]
			perch_offsets = points.map(func(p): return p - points[0])
	var bowl = spec.get("bowl_floor")
	if bowl is int or bowl is float:
		floor_offset = float(bowl) - (first.y if first is Vector3 else float(warden.home.y))
	_room = maxf(0.0, -_ground_offset(warden, Vector3.ZERO))


func _ground_offset(warden, offset: Vector3) -> float:
	var at: Vector3 = warden.home + offset
	if warden.terrain == null or not warden.terrain.has_method("height"):
		return -INF
	return float(warden.terrain.height(at.x, at.z)) + float(warden.HALF_HEIGHT) - float(warden.home.y)


static func _point(entry):
	if entry is Vector3:
		return entry
	if entry is Array and entry.size() == 3:
		for n in entry:
			if not (n is int or n is float):
				return null
		return Vector3(float(entry[0]), float(entry[1]), float(entry[2]))
	return null


func _island(warden, delta: float) -> Vector3:
	island_tilt_deg = _tilt()
	var angle := deg_to_rad(island_tilt_deg)
	var swing := tilt_away * PIVOT_HEIGHT * sin(angle) + Vector3.UP * PIVOT_HEIGHT * (1.0 - cos(angle))
	_falter = move_toward(_falter, _falter_target, delta / FALTER_SECONDS)
	var eased := smoothstep(0.0, 1.0, _falter)
	lens_drop = minf(LENS_DROP, _room) * eased
	island_sink = minf(ISLAND_SINK, _room) * eased
	_knuckles(warden, lens_drop - island_sink)
	return swing + Vector3.DOWN * lens_drop


func _tilt() -> float:
	if _swing_at < 0.0:
		return 0.0
	var t := _clock - _swing_at
	if t < SWING_OUT:
		return TILT_DEGREES * sin(PI * 0.5 * t / SWING_OUT)
	if t < SWING_OUT + SWING_BACK:
		return TILT_DEGREES * 0.5 * (1.0 + cos(PI * (t - SWING_OUT) / SWING_BACK))
	_swing_at = -1.0
	return 0.0


func _knuckles(warden, lift: float) -> void:
	if warden.hardpoints != _placed:
		_base_hardpoints = warden.hardpoints.duplicate()
	if _base_hardpoints.is_empty():
		return
	var placed: Array = []
	for point in _base_hardpoints:
		placed.append((point as Vector3) + Vector3.UP * lift)
	warden.hardpoints = placed
	_placed = placed


func _spires(warden, delta: float) -> Vector3:
	if _waiting:
		return perch_offsets[perch]
	var staggered: bool = warden.staggered()
	if not staggered and ((phase == "perched" and not waits) or phase == "flight"):
		perch_clock += delta
	match phase:
		"perched":
			var last: bool = _posts > 0 and warden.chunks_left() == 1
			if perch_clock + 0.000001 >= (FIRST_HOP_S if last and not last_stand() else _cycle) and not _charging and not staggered:
				if last_stand():
					perch_clock = 0.0
					return perch_offsets[perch]
				# The broken hand doubles back for the second delivery.
				var reverse: bool = _relay and warden.chunks_left() == 3
				var to := _posts if last else posmod(perch + (-1 if reverse else 1), _posts if _posts > 0 else perch_offsets.size())
				_departed = perch
				took_off.emit(perch, to)
				_target_perch = to
				perch_clock = 0.0
				_begin("flight", perch_offsets[perch], perch_offsets[to])
			return perch_offsets[perch]
		"flight":
			_phase_t += delta
			var s := clampf(_phase_t / FLIGHT_SECONDS, 0.0, 1.0)
			if s >= 1.0:
				return _land()
			return _from.lerp(_to, smoothstep(0.0, 1.0, s)) + Vector3.UP * ARC_RISE * 4.0 * s * (1.0 - s)
		"knocked":
			_phase_t += delta
			var s := clampf(_phase_t / KNOCK_SECONDS, 0.0, 1.0)
			if s >= 1.0:
				phase = "down"
				knocked_down.emit(warden.home + _to)
				attack_landed.emit("knock_down")
				return _to
			# Accelerate for the first 60%, then fall at terminal speed.
			# Even the 39 m drop from the apex lands at 55.7 m/s.
			var ramp := minf(s, FALL_ACCEL_FRACTION)
			var distance := 0.5 * ramp * ramp / FALL_ACCEL_FRACTION + (s - ramp)
			return _by_way_of(1.0 - (1.0 - s) * (1.0 - s), distance / (1.0 - 0.5 * FALL_ACCEL_FRACTION))
		"down":
			return _to
		"climb":
			_phase_t += delta
			var s := clampf(_phase_t / CLIMB_SECONDS, 0.0, 1.0)
			if s >= 1.0:
				perch_clock = _cycle - FIRST_HOP_S if _relay and warden.chunks_left() > 1 else 0.0
				if drained:
					perch_clock = _cycle
				free_marks = int(_slow.get("free_marks", 0))
				return _land()
			return _by_way_of(smoothstep(CLIMB_UP_FIRST, 1.0, s), smoothstep(0.0, 1.0, s))
	return _offset


# He is off the ball's line before he is low, and high again before he crosses it on the way back.
func _by_way_of(across: float, height: float) -> Vector3:
	var at := _from.lerp(_to, across)
	at.y = lerpf(_from.y, _to.y, height)
	return at


func _begin(next: String, from: Vector3, to: Vector3) -> void:
	phase = next
	_phase_t = 0.0
	_from = from
	_to = to


func _land() -> Vector3:
	phase = "perched"
	perch = _target_perch
	landed.emit(perch)
	return perch_offsets[perch]


func _nearest_perch(offset: Vector3) -> int:
	var best := 0
	for i in _posts if _posts > 0 else perch_offsets.size():
		if _flat(offset - perch_offsets[i]).length() < _flat(offset - perch_offsets[best]).length():
			best = i
	return best


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func flying() -> bool:
	return phase != "perched"

extends RefCounted

# What a Warden's own data says about the crowd in its fight ("crowd" in the park's file):
#   "attackers": how many other machines strike at once, second blows and big machines counted. A ball that
#                has stood still for STILL_S faces more, but not while the Warden shows its opening.
#   "still_extra": how many more come to that standing ball, 0 for none. Without a word one does.
#   "lane": true keeps the way from the ball to the opening free while it shows or is about to.
#   "lane_on": [x, z, half], how far the way goes on past that point, up a ramp for example, and how far to each
#                side it is kept free there.
#   "lunge_s": while that way is kept free, the least time between two blows that carry the attacker's own body to the
#                ball, for it lies in the way until it is up and off. Blows from beside the way go on. Needs "attackers".
# Without "attackers" or "lane" nothing here has a say. Machines that want to strike stand in one line, the
# longest wait first, so that few turns still go round to everybody.

const LandingBook := preload("res://src/combat/landing_book.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const FreeGround := preload("res://src/combat/free_ground.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const Roster := preload("res://src/combat/roster.gd")

const LANE := "warden"
const LANE_ON := "warden_on"
const STILL_S := 2.0
# To each side of the way: room for a ball at 25 m/s that steers a little wrong.
const LANE_HALF_M := 5.0
# A blow on the ball itself does not close the way. One that comes down further along it does.
const AT_BALL_M := 3.0
# One that has not asked for this long holds nobody up, and after LEFT_S it has lost its place in the line.
const FRESH_S := 0.25
const LEFT_S := 10.0
# How long one that walks in may take while there is a turn to be had.
const COME_IN_S := 3.0

static var _few := 0
static var _still_extra := 1
static var _opening := false
static var _goal := Vector3.INF
# The stretch from the ball to the point and the one past it, each a strip.
static var _ways := {}
static var _line := {}
static var _lunge_s := 0.0
static var _last_lunge := -INF
static var _number := 0


static func _reset() -> void:
	_few = 0
	_still_extra = 1
	_opening = false
	_goal = Vector3.INF
	_ways = {}
	_line = {}
	_lunge_s = 0.0
	_last_lunge = -INF
	_number = 0


# Once a physics tick, after LandingBook.watch: the ball, the Warden that is awake or null, and its fight's "crowd".
static func watch(ball: Vector3, warden: Variant, crowd: Dictionary) -> void:
	var rule := crowd if warden != null else {}
	_few = int(rule.get("attackers", 0))
	_still_extra = int(rule.get("still_extra", 1))
	_lunge_s = float(rule.get("lunge_s", 0.0))
	WaitingPlaces.let_move_up(_few > 0)
	if _few <= 0:
		_line.clear()
	_see_opening(warden)
	var ways := _strips(ball, rule.get("lane_on", [])) if _goal.is_finite() and bool(rule.get("lane", false)) else {}
	for name: String in [LANE, LANE_ON]:
		if ways.has(name) or _ways.has(name):
			WaitingPlaces.keep_free(name, ways.get(name, {}))
	_ways = ways


# The way is kept free from where_clears() on, a Warden's word that it will open soon, or else while where_open(). It
# ends at where_lane(), for a Warden whose mark hangs further on than the point the ball rolls to, or else at where_now().
# While the ball is carried through the opening the Warden names no place any more: the last one still counts.
static func _see_opening(warden: Variant) -> void:
	_opening = _says(warden, "where_open") == true
	var clears: Variant = _says(warden, "where_clears")
	var goal: Variant = _says(warden, "where_lane")
	if goal == null:
		goal = _says(warden, "where_now")
	if not (_opening if clears == null else clears == true) or (goal is Vector3 and not goal.is_finite()):
		_goal = Vector3.INF
	elif goal != null:
		_goal = goal


static func _says(warden: Variant, what: String) -> Variant:
	return warden.call(what) if warden != null and warden.has_method(what) else null


static func _strips(ball: Vector3, lane_on: Array) -> Dictionary:
	var out := {LANE: {"points": [ball, _goal], "half": LANE_HALF_M}}
	if lane_on.size() < 3:
		return out
	var end := _goal + Vector3(float(lane_on[0]), 0.0, float(lane_on[1]))
	var on := Vector3(end.x - _goal.x, 0.0, end.z - _goal.z)
	out[LANE_ON] = {"points": [_goal, end], "half": float(lane_on[2])}
	# A ball that is past the point needs only what is left of the way.
	if on.dot(ball - _goal) > 0.0:
		out.erase(LANE)
		if on.dot(end - ball) > 0.0:
			out[LANE_ON].points = [ball, end]
		else:
			out.erase(LANE_ON)
	return out


static func opening() -> bool:
	return _opening


# Whether the fight has a limit of its own.
static func limited() -> bool:
	return _few > 0


# How near a machine's reach has to bring it before it need not walk in: `usual`, or in a fight with a limit of its
# own the nearest waiting place, so that nobody waits just outside its own reach.
static func waits_within(usual: float) -> float:
	return WaitingPlaces.NEAREST_M if limited() else usual


# How many small machines may strike at once out of the `usual` number.
static func cap(usual: int) -> int:
	if _few <= 0 or usual <= 0:
		return usual
	return mini(usual, _few + (_still_extra if not _opening and LandingBook.slow_for() >= STILL_S else 0))


# Whether a blow that starts now and lands `lead` seconds on would come down in the way to the opening.
static func closes_way(unit: Node3D, lead: float) -> bool:
	if _ways.is_empty():
		return false
	if _lunges_too_soon(unit):
		return true
	var target: Variant = unit.get("target")
	var lands := unit.global_position
	if target != null and target.has_method("planar_velocity") and target.has_method("ball_position"):
		lands = PackPressure.predict(target, lead)
	for name: String in _ways:
		var points: Array = _ways[name].points.duplicate()
		var first: Vector3 = points[1] - points[0]
		first.y = 0.0
		if name == _ways.keys()[0]:
			if first.length() <= AT_BALL_M:
				continue
			points[0] += first.normalized() * AT_BALL_M
		if FreeGround.crossed({"points": points, "half": _ways[name].half}, unit.global_position, lands):
			return true
	return false


# Whether this one would throw itself at the ball too soon after the last that did. One that has its blow booked
# goes on. It keeps its place in the line and holds up nobody.
static func _lunges_too_soon(unit: Node3D) -> bool:
	if _few <= 0 or not _lunges(unit) or LandingBook.now() - _last_lunge >= LandingBook.ticks(_lunge_s) \
			or not LandingBook.entry_of(unit).is_empty():
		return false
	if _line.has(unit.get_instance_id()):
		_line[unit.get_instance_id()].seen = LandingBook.now()
	return true


static func _lunges(unit: Node) -> bool:
	return String(Roster.row(String(unit.get("kind"))).get("chassis", "")) == "crawler"


# Asks for one of the `free` turns, as the last question before the blow starts: true takes the turn.
static func take_turn(unit: Node, free: int) -> bool:
	var mine := _place_in_line(unit)
	mine.asked = LandingBook.now()
	if free <= 0 or _ahead(mine, "asked") >= free:
		return false
	_line.erase(unit.get_instance_id())
	if _lunges(unit):
		_last_lunge = LandingBook.now()
	return true


# Whether one that has to be close to strike may walk in. One at a time does, also while another strikes, so
# that it is there when its turn comes. If it takes too long over a free turn it goes to the end of the line.
static func may_walk_in(unit: Node, free: int) -> bool:
	var now := LandingBook.now()
	var mine := _place_in_line(unit)
	if free > 0 and now - float(mine.walked) <= LandingBook.ticks(FRESH_S):
		mine.spent += now - float(mine.walked)
	mine.walked = now
	if mine.spent >= LandingBook.ticks(COME_IN_S):
		_number += 1
		mine.number = _number
		mine.spent = 0.0
	return _ahead(mine, "walked") == 0


static func _place_in_line(unit: Node) -> Dictionary:
	var now := LandingBook.now()
	for id in _line.keys():
		if now - float(_line[id].seen) > LandingBook.ticks(LEFT_S):
			_line.erase(id)
	var id := unit.get_instance_id()
	if not _line.has(id):
		_number += 1
		_line[id] = {"number": _number, "asked": -INF, "walked": -INF, "spent": 0.0, "seen": now}
	_line[id].seen = now
	return _line[id]


# How many who did the same a moment ago have waited longer.
static func _ahead(mine: Dictionary, what: String) -> int:
	var since := LandingBook.now() - LandingBook.ticks(FRESH_S)
	var count := 0
	for other: Dictionary in _line.values():
		count += int(other.number < mine.number and float(other[what]) >= since)
	return count

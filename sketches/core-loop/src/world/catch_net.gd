extends RefCounted

# The net under a park with open sky. It takes a falling ball, stops its fall, and throws it once, onto a landing place
# that was known before: at the lowest point it picks a place, solves the arc to it, and drives the ball to the speed that
# arc starts with. It only ever adds force. After that sail and hook are free, and so is steering while the ball still
# comes down on its deck: only a ball that would steer past it is led back. If the arc needed less speed than the ball
# brought, the rest is given back along its way in the first second on the deck.
# A ball that fell so far out that no arc reaches a deck is carried in along the net first.
# A place ahead of the ball always goes before one behind it. With nothing ahead the ball swings round and comes back in.
# For a ball with little speed of its own, a deck that comes before the one it last rolled on goes after all others. Last of
# all goes the landmark's deck, for every ball that last rolled on another one: a fall should not start the park's last
# fight. Only a ball that has rolled on the deck before it, and falls time after time without coming by itself to a deck it
# does not know, may go over (a fall after a long roll on that deck hardly counts, while other decks are left to find): whoever cannot cross a gap has the net carry the ball from deck to deck, and then to the
# fight. And one lucky catch: whoever leaps from the deck before it straight at the landmark's and falls short beyond the
# middle of the gap is thrown on to it. While that fight runs nothing is left to start, and a hard hit must not cost the
# player the fight:
# then the landmark's deck is a deck like any other, and every ball that last rolled on it comes back to it.

const LandingPlaces := preload("res://src/world/park/landing_places.gd")
const BallRules := preload("res://src/movement/ball_rules.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const CATCH := "net_catch"
const THROW := "net_throw"

const IDLE := ""
const FALLING := "falling"
const HANGING := "hanging"
const THROWING := "throwing"
const FLYING := "flying"
const PAYING := "paying"

const CATCH_DEPTH_M := 16.0
const CATCH_ACCEL := 90.0
# The throw takes longer the more it has to change.
const THROW_ACCEL := 300.0
const THROW_SHORT_S := 0.25
const THROW_LONG_S := 0.4
# How much stronger than the park's own number a throw may be, and the least and most it sends a ball along.
const THROW_MOST := 1.3
const ALONG_LEAST := 11.0
const ALONG_MOST := 75.0
const OVER_THE_DECK_M := 8.0
const ARC_POINTS := 24
const ARC_CLEAR_M := 3.0
# The first points of a throw may be close above a slope, and look this far round themselves for a cliff.
const START_POINTS := 3
const LOOK_ROUND_POINTS := 9
const SIDE_LEAST_M := 1.4
const SIDE_M := 3.0
# So much deck lies behind the place, the way the ball comes in.
const RUN_OUT_M := 32.0
# A step this high in that stretch stops the ball it has just set down. Such a place is only taken if there is no other.
const STEP_UP_M := 1.5
const STEP_EVERY_M := 2.0
# A ball that comes down slower than this along the deck, or against a slope, hardly rolls on.
const LANDS_ALONG := 26.0
# A ball that flew out over the gate comes back this slowly if it then rolls at the gate. Its speed comes back on the deck.
const LANDS_AT_GATE := 14.0
const AT_GATE_DOT := 0.5
# Slower than this is too slow: the net first rolls the ball away from that deck, so that the arc to it gets flatter.
const LANDS_SLOW := 15.0
const ROOM_FOR_ARC := 60.0
# The longest flight, less the time the ball already hung in the net.
const FLIGHT_MOST_S := 7.0
# So long after it left the ground the ball should be back on it, the throw itself included: after a deep fall the flight gets
# shorter, if it can.
const BACK_S := 9.6
# After so long in the air there is no time left to roll away from a deck for a flatter arc.
const ROOM_UNTIL_S := 3.2
const SLOPE_M := 4.0
const SOLVE_ROUNDS := 8
const SOLVE_GAIN := 1.25
const SOLVED_M := 0.5
const MISSES_M := 3.0
const LANDS_WITHIN_M := 12.0
const LEVEL_M := 2.0
const AHEAD_DOT := -0.1736
const OWN_WAY_SPEED := 6.0
# A ball that hit a cliff comes off it backwards, no faster than this. It goes by where the pilot faces.
const REBOUND_SPEED := 14.0
# While the net stops a fall, a cliff changes a ball's level speed this much from one tick to the next. No stick can, and a
# dash makes the ball faster.
const BUMP := 7.0
# A ball that hit something during the throw is this far off the speed it should have, and gets a new arc.
const STRUCK := 12.0
# One place is as good as another for 15 degrees of turn, 5 m/s of difference or 6 s of flight.
const TURN_COST := 1.0 / 0.26
const SPEED_COST := 1.0 / 5.0
const TIME_COST := 1.0 / 6.0
# A throw slower along than the park's own number lands with little speed. One that faces away from its road costs more.
const SLOW_COST := 0.6
const WRONG_WAY_COST := 8.0
const TRIES := 24
const TRIES_A_TICK := 4
const APART_M := 40.0
# How the net rolls a ball out from under a wall.
const ROLLS := 3
# With nothing in reach after those it goes on as often as this: a roll can end under the next wall, and to throw the ball
# straight up and catch it again takes longer than ten rolls.
const ROLLS_MOST := 5
# So many of them may lead away from the deck in the way. More take the ball out of reach of every deck.
const ROLLS_AWAY := 2
const ROLL_S := 0.6
const ROLL_SPEED := 50.0
const ROLL_ACCEL := 250.0
const SIDES := 12
const SIDE_LOOKS_M: Array[float] = [4.0, 12.0, 24.0, 40.0]
# Further than this no arc is tried, and further than SURE_M the air stops many of them short.
const REACH_M := ALONG_MOST * 6.0
const SURE_M := 380.0
# If no arc was found and the nearest place is further than this, it is the way that is too long and no wall that is in it.
const FAR_M := 300.0
# A ball further out than that is first carried in along the net, toward the nearest deck, until an arc can reach it.
const CARRY_S := 2.0
const CARRY_LEAST := 60.0
const CARRY_MOST := 220.0
const CARRY_ACCEL := 500.0
# It is slower at first, and the air holds it back.
const CARRY_RAMP := 1.15
# It is let go this far inside the reach of a throw, so that the arc has some choice of places and needs less speed.
const CARRY_SPARE_M := 60.0
# With a wall on every side the ball lies in a shaft. There the net brings it to rest beside one wall and throws it across,
# in a steep arc to a near place.
const SHAFT_ALONG := 13.0
const SHAFT_ROLL_S := 0.8
const SHAFT_PULL := 6.0
const SHAFT_WALL_M := 5.0
# A ball that steers past its deck is pushed no harder than this. The stick itself gives it a sixth of that in the air.
const LEAD_ACCEL := 40.0
const LEAD_S := 0.25
const LEAD_ROOM_M := 10.0
const LEAD_TICK_S := 0.25
const LEAD_TICKS := 40
const SAME_DECK_M := 12.0
# A ball this far from where it was a tick ago was set down there by something else, a rescue for one.
const MOVED_M := 8.0
const PAY_FALL := 8.0
const PAY_S := 1.0
const PAY_ACCEL := 90.0
const TOUCH_M := 1.6
# The ball asks which deck it rolls on each time it has gone this far.
const DECK_EVERY_M := 24.0
# With this many falls in a row and no new deck between them but those the net threw it onto, a ball may go over to the landmark's.
const FALLS_TO_GO_OVER := 3
# A ball that rolled so long on the deck before the landmark's since its last fall was not on its way to the gap: a slow one
# that goes straight for it falls after 5 s. So many of its falls do not count.
const ROAM_S := 8.0
const FALLS_SPARED := 2
# The net reaches further than the park, but not past the end of the map. There it holds a ball back while it hangs.
const RIM_ACCEL := 120.0
const RIM_SPARE_M := 5.0
const RIM_NEAR_M := 40.0
const RIM_BEYOND_M := 100.0

var state := IDLE
var facts: Array[String] = []
var _net_y := 0.0
var _up := 0.0
var _out := 0.0
var _gravity := 0.0
var _heights := Callable()
var _landings: LandingPlaces
var _places := PackedVector3Array()
var _onward := PackedVector2Array()
# Where the ball last rolled on a deck.
var _rolled := Vector3.INF
# How fast it went then, and where it fell into the net.
var _left_with := Vector2.ZERO
var _caught := Vector2.ZERO
# The decks it has rolled on, where it last asked, and how often it was caught since it came to a new one by itself.
var _known := {}
var _asked := Vector3.INF
var _falls := 0
# How long it has rolled on its own speed since it was last caught, and how many of its falls did not count.
var _free_s := 0.0
var _spared := 0
# Whether this fall is one of those.
var _roamed := false
var _fight_on := false
var _gate := Vector2.INF
var _inside := Rect2()
# Says whether a ball can fly from one point to the next, if whoever knows the heights knows that too.
var _open_way := Callable()
# Above this speed the air slows a ball.
var _fast := 0.0
var _stop_accel := 0.0
var _brought := Vector3.ZERO
var _way := Vector2.ZERO
# The level speed a tick ago while the net stops the fall, and the one the ball had before it hit a cliff there.
var _level := Vector2.ZERO
var _unbumped := Vector2.ZERO
var _want := 0.0
var _ranked := PackedInt32Array()
# How many of them lie ahead.
var _ahead := 0
var _hidden_ahead := false
# How many of the ranked places come before those on a deck the ball has already passed.
var _onward_left := 0
var _onward_near := false
# How many come before those on the landmark's deck, if that goes last of all.
var _spared_left := 0
var _others_near := false
# A place that can be reached, but where the ball would come down slowly.
var _second_best := Vector3.INF
var _second_lands := 0.0
# A place that only a flight beyond that time reaches: it goes after every other deck but the landmark's.
var _late := Vector3.INF
# The deck the ball rolls away from to make room, if it does.
var _too_close := Vector3.INF
# The nearest place on the landmark's deck, for a ball that leapt at it and may go there.
var _leapt_at := Vector3.INF
var _hung := 0.0
# How long the ball has been in the air on nothing of its own.
var _aloft := 0.0
var _in_shaft := false
var _rest := Vector3.ZERO
var _across := Vector3.ZERO
# Whether any place was near enough for an arc, blocked or not, and the way to the nearest one.
var _reaches := false
var _to_nearest := Vector2.ZERO
# From here to the nearest place that a fall may lead to.
var _to_deck := Vector2.INF
var _nearest_tried := INF
var _carried := false
var _thrown := false
var _rolls := 0
var _roll_left := 0.0
var _roll_way := Vector3.ZERO
var _goal := Vector3.ZERO
var _aim := Vector3.ZERO
var _seconds := 0.0
var _left := 0.0
var _expected := Vector3.ZERO
var _before := Vector3.ZERO
var _arc := PackedVector3Array()
var _pay_left := 0.0
var _last := Vector3.INF


# `heights` takes a PackedVector2Array of (x, z) and gives the ground height under each. `places` are the landing places,
# `inside` is where there is ground or sky at all, and `cruise` the speed the air's drag goes by.
func _init(air: Dictionary, gravity: float, heights: Callable, places: LandingPlaces, inside: Rect2, cruise: float) -> void:
	_net_y = float(air["net_y"])
	_up = float(air["throw_up"])
	_out = float(air["throw_out"])
	_gravity = gravity
	_heights = heights
	_landings = places
	_places = places.at
	_onward = places.onward
	_gate = places.gate
	_inside = inside.grow(-RIM_SPARE_M)
	var ground := heights.get_object()
	if ground != null and ground.has_method("open_way"):
		_open_way = Callable(ground, "open_way")
	_fast = cruise * SpeedTier.MULTIPLES[SpeedTier.FAST]
	_arc.resize(ARC_POINTS)


static func made_for(map, gravity: float, heights: Callable, cruise := 14.0) -> RefCounted:
	var air: Dictionary = map.air() if map != null and map.has_method("air") else {}
	if not air.has("net_y"):
		return null
	return load("res://src/world/catch_net.gd").new(air, gravity, heights, map.landing_places(), map.play_rect.grow(RIM_BEYOND_M).intersection(map.bounds()), cruise)


func reset() -> void:
	state = IDLE
	facts.clear()


# The push for this tick. `facts` holds what a listener should hear about it. `own_flight` says that a sail or a hook
# carries the ball, `fight_on` that the fight on the landmark's deck is running.
func step(delta: float, ball: Vector3, velocity: Vector3, facing: Vector3, own_flight := false, fight_on := false) -> Vector3:
	facts.clear()
	_fight_on = fight_on
	if delta <= 0.0:
		return Vector3.ZERO
	if state != IDLE and ball.distance_to(_last) > MOVED_M:
		state = IDLE
	_last = ball
	_aloft = 0.0 if own_flight else _aloft + delta
	if state not in [FALLING, HANGING, THROWING] and ball.y < _net_y and velocity.y <= 0.0 and _ground(ball) < _net_y:
		state = FALLING
		_brought = Vector3(velocity.x, 0.0, velocity.z)
		_level = Vector2(velocity.x, velocity.z)
		_unbumped = Vector2.ZERO
		_caught = Vector2(ball.x, ball.z)
		_stop_accel = maxf(CATCH_ACCEL, velocity.y * velocity.y / (2.0 * CATCH_DEPTH_M))
		facts.append(CATCH)
		_count_fall()
	if velocity.y > -PAY_FALL and ball.y > _net_y:
		var deck := _ground(ball)
		if deck > _net_y and ball.y < deck + TOUCH_M:
			_rolled = ball
			_left_with = Vector2(velocity.x, velocity.z)
			_aloft = 0.0
			_free_s += delta if _left_with.length() > OWN_WAY_SPEED else 0.0
			_know_deck(ball)
	match state:
		IDLE:
			# A fast ball can cross the end of the map before it is low enough to be caught.
			if not _inside.grow(-RIM_NEAR_M).has_point(Vector2(ball.x, ball.z)) and _ground(ball) < _net_y:
				return _held_in(ball, velocity)
		FALLING:
			var level := Vector2(velocity.x, velocity.z)
			if _unbumped == Vector2.ZERO and not own_flight and level.distance_to(_level) > BUMP and level.length() < _level.length():
				_unbumped = _level
			_level = level
			if velocity.y < -0.01:
				return Vector3.UP * (minf(_stop_accel, -velocity.y / delta) + _gravity) + _held_in(ball, velocity)
			state = HANGING
			_thrown = false
			_rolls = 0
			_roll_left = 0.0
			_hung = 0.0
			_in_shaft = false
			_too_close = Vector3.INF
			_carried = false
			_rank(ball, velocity, facing)
			return _hang(delta, ball, velocity, facing)
		HANGING:
			return _hang(delta, ball, velocity, facing)
		THROWING:
			if _left <= 0.0:
				state = FLYING
				return Vector3.ZERO
			velocity = _with_last_push(velocity)
			if _goal.is_finite() and velocity.distance_to(_expected) > STRUCK:
				state = HANGING
				_ranked.clear()
				return _hang(delta, ball, velocity, facing)
			return _drive(delta, ball, velocity)
		FLYING:
			if velocity.y < 0.0 or ball.y > _net_y:
				var ground := _ground(ball)
				if ground > _net_y and ball.y < ground + TOUCH_M:
					state = PAYING
					_pay_left = PAY_S
					return Vector3.ZERO
			if _goal.is_finite() and not own_flight:
				return _lead(ball, velocity)
		PAYING:
			return _pay(delta, ball, velocity)
	return Vector3.ZERO


# Straight from the speed it has to the speed the arc needs, aimed anew each tick at the same place and time.
func _drive(delta: float, ball: Vector3, velocity: Vector3) -> Vector3:
	_aim = _solve(ball, velocity, _aim, 1)
	var push := (_aim - velocity) / maxf(_left, delta)
	_left -= delta
	_before = velocity
	_expected = velocity + push * delta
	return push + Vector3.UP * _gravity


# A push shows in the ball's speed one tick late. This is the speed with the last push in it.
func _with_last_push(velocity: Vector3) -> Vector3:
	return velocity + _expected - _before if velocity.distance_to(_before) < velocity.distance_to(_expected) else velocity


# Nothing while the ball comes down on the deck it was thrown at, else the way back to it.
func _lead(ball: Vector3, velocity: Vector3) -> Vector3:
	var p := ball
	var v := velocity
	var seconds := 0.0
	for i in LEAD_TICKS:
		if v.y < 0.0 and p.y <= _goal.y:
			break
		var mid := v + _fall(v) * LEAD_TICK_S * 0.5
		p += mid * LEAD_TICK_S
		v += _fall(mid) * LEAD_TICK_S
		seconds += LEAD_TICK_S
	if seconds == 0.0:
		return Vector3.ZERO
	# Back from the end of the last step to the height of the deck.
	var over := clampf((p.y - _goal.y) / minf(v.y, -1.0), 0.0, LEAD_TICK_S)
	p -= v * over
	seconds -= over
	var off := Vector3(_goal.x - p.x, 0.0, _goal.z - p.z)
	var edge := p - off.normalized() * LEAD_ROOM_M
	var ground: Variant = _heights.call(PackedVector2Array([Vector2(p.x, p.z), Vector2(edge.x, edge.z)]))
	if absf(float(ground[0]) - _goal.y) <= SAME_DECK_M and absf(float(ground[1]) - _goal.y) <= SAME_DECK_M:
		return Vector3.ZERO
	return (off / maxf(seconds, LEAD_S) / LEAD_S).limit_length(LEAD_ACCEL)


func _pay(delta: float, ball: Vector3, velocity: Vector3) -> Vector3:
	_pay_left -= delta
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	var owed := _brought.length() - speed
	# The ball can touch the deck a tick before the impact takes its speed. Until then it is not clear what it is owed.
	if _pay_left > 0.0 and velocity.y < -PAY_FALL:
		return Vector3.ZERO
	if _pay_left <= 0.0 or owed <= 0.5 or speed < 1.0 or _ground(ball) < _net_y:
		state = IDLE
		return Vector3.ZERO
	return flat / speed * minf(owed / maxf(_pay_left, delta), PAY_ACCEL)


func _held_in(ball: Vector3, velocity: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for axis: int in [0, 2]:
		var flat := axis >> 1
		var speed: float = velocity[axis]
		var edge: float = _inside.end[flat] if speed > 0.0 else _inside.position[flat]
		var past := (edge - ball[axis]) * speed <= 0.0
		var room: float = 0.5 if past else maxf(absf(edge - ball[axis]), 0.5)
		var need := speed * speed / (2.0 * room)
		# Past the edge even a slow drift has to stop.
		if past and speed != 0.0:
			need = maxf(need, RIM_ACCEL)
		if need > RIM_ACCEL * 0.8:
			push[axis] = -signf(speed) * minf(need, RIM_ACCEL * 3.0)
	return push


func _know_deck(ball: Vector3) -> void:
	if ball.distance_to(_asked) < DECK_EVERY_M:
		return
	_asked = ball
	var deck := _landings.deck_at(ball)
	if not _known.has(deck):
		_known[deck] = true
		if state == IDLE or not _goal.is_finite() or _landings.deck_at(_goal) != deck:
			_falls = 0
			_spared = 0


# Whoever rolls about on the deck before the landmark's while there are decks left to find looks for one, and does not fail at
# the gap. Such a fall does not count and never leads to the landmark's, but only so often: nobody is held back for good.
func _count_fall() -> void:
	_roamed = _free_s >= ROAM_S and _spared < FALLS_SPARED and _landings.deck_at(_rolled) == _landings.deck_before and _decks_to_find()
	if _roamed:
		_spared += 1
	else:
		_falls += 1
	_free_s = 0.0


func _decks_to_find() -> bool:
	return range(_landings.step.size()).any(func(deck: int) -> bool: return deck != _landings.landmark_deck and not _known.has(deck))


# Whether the ball left the deck before the landmark's in a leap at it and fell beyond the middle of that gap.
func _leapt_over(from_deck: int) -> bool:
	if from_deck < 0 or from_deck != _landings.deck_before or from_deck == _landings.landmark_deck:
		return false
	var left := Vector2(_rolled.x, _rolled.z)
	var gap := Vector2.INF
	for i in _places.size():
		if _landings.deck[i] == _landings.landmark_deck:
			var to := Vector2(_places[i].x, _places[i].z) - left
			gap = to if to.length_squared() < gap.length_squared() else gap
	if not gap.is_finite():
		return false
	var toward := gap.normalized()
	return _left_with.dot(toward) >= maxf(LANDS_SLOW, _left_with.length() * AT_GATE_DOT) and (_caught - left).dot(toward) > gap.length() * 0.5


func _may_go_over() -> bool:
	return not _roamed and _falls >= FALLS_TO_GO_OVER and _known.has(_landings.deck_before)


func _ground(ball: Vector3) -> float:
	return float(_heights.call(PackedVector2Array([Vector2(ball.x, ball.z)]))[0])


# Ranks the landing places for a ball that hangs in the net here: those ahead first, then those behind,
# then for a slow ball, or one out of the fight, those on a deck it has already passed, and last those on the landmark's deck, each group by cost.
func _rank(ball: Vector3, velocity: Vector3, facing: Vector3) -> void:
	_way = Vector2(velocity.x, velocity.z) if _rolls == 0 else Vector2(_brought.x, _brought.z)
	if _rolls == 0 and not _carried and _way.dot(_unbumped) < 0.0:
		# A cliff threw it back. It goes on the way it came.
		_way = _unbumped
	var slow := _way.length() < OWN_WAY_SPEED or _brought.length() < REBOUND_SPEED
	if slow:
		_way = Vector2(facing.x, facing.z)
	if _in_shaft:
		_way = -Vector2(_across.x, _across.z)
	_way = _way.normalized()
	_want = SHAFT_ALONG if _in_shaft else clampf(_brought.length(), _out, ALONG_MOST)
	var here := Vector2(ball.x, ball.z)
	var from := ball.y + _up * THROW_LONG_S * 0.5
	var ahead := PackedFloat64Array()
	var behind := PackedFloat64Array()
	var passed := PackedFloat64Array()
	var last := PackedFloat64Array()
	var from_deck := _landings.deck_at(_rolled) if _rolled.is_finite() else -1
	var from_landmark := from_deck >= 0 and from_deck == _landings.landmark_deck
	var lucky := _leapt_over(from_deck)
	var spared := _landings.landmark_deck if from_deck >= 0 and not (from_landmark or _fight_on or lucky or _may_go_over()) else -1
	var keeps_order := slow or from_landmark and _fight_on
	var nearest := INF
	_to_deck = Vector2.INF
	_nearest_tried = INF
	_leapt_at = Vector3.INF
	_reaches = false
	for i in _places.size():
		var place := _places[i]
		var to := Vector2(place.x, place.z) - here
		var far := to.length()
		if far < nearest:
			nearest = far
			_to_nearest = to / maxf(far, 1.0)
		if lucky and _landings.deck[i] == _landings.landmark_deck and (not _leapt_at.is_finite() or far < here.distance_to(Vector2(_leapt_at.x, _leapt_at.z))):
			_leapt_at = place
		if _landings.deck[i] != spared and (not _to_deck.is_finite() or far < _to_deck.length()):
			_to_deck = to
		if far < ALONG_LEAST or far > REACH_M:
			continue
		var times := _times(place.y - from, far)
		if times.x > times.y:
			continue
		_nearest_tried = minf(_nearest_tried, far)
		var seconds := clampf(far / _want, times.x, times.y)
		var dot := _way.dot(to) / far
		var cost := acos(clampf(dot, -1.0, 1.0)) * TURN_COST + absf(far / seconds - _want) * SPEED_COST + seconds * TIME_COST
		cost += maxf(0.0, _out - far / seconds) * SLOW_COST
		# Sorted by cost, with the place's number behind the point.
		var key := floorf(cost * 1000.0) + (i + 0.5) / _places.size()
		if spared >= 0 and _landings.deck[i] == spared:
			last.append(key)
		elif lucky and _landings.deck[i] == _landings.landmark_deck:
			ahead.append(key)
		elif keeps_order and from_deck >= 0 and _landings.is_back(from_deck, _landings.deck[i]):
			passed.append(key)
		elif dot >= AHEAD_DOT and not lucky:
			ahead.append(key)
		else:
			var road := _onward[i] - Vector2(place.x, place.z)
			behind.append(key + floorf((1.0 - to.normalized().dot(road.normalized())) * 0.5 * WRONG_WAY_COST * 1000.0))
	ahead.sort()
	behind.sort()
	passed.sort()
	last.sort()
	_second_best = Vector3.INF
	_late = Vector3.INF
	_ranked = _spread(ahead)
	_ahead = _ranked.size()
	_hidden_ahead = _ahead > 0
	_ranked.append_array(_spread(behind))
	_onward_left = _ranked.size()
	_onward_near = _onward_left > 0
	_ranked.append_array(_spread(passed))
	_spared_left = _ranked.size()
	_others_near = _spared_left > 0
	_ranked.append_array(_spread(last))


# The best places of a group, no two close together: where one arc is blocked, its neighbour mostly is too.
func _spread(keys: PackedFloat64Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for key in keys:
		var place := int(fposmod(key, 1.0) * _places.size())
		var alone := true
		for other in out:
			alone = alone and _places[other].distance_squared_to(_places[place]) > APART_M * APART_M
		if alone:
			out.append(place)
			if out.size() == TRIES:
				break
	return out


# A few tries each tick. While it looks, the ball hangs in the net.
func _look(ball: Vector3, velocity: Vector3) -> bool:
	for k in mini(TRIES_A_TICK, _ranked.size()):
		# A slow way ahead still goes before any way back.
		if k == _ahead:
			if _makes_room():
				return false
			if _second_best.is_finite() and _try(ball, velocity, _second_best, 0.0):
				return true
			# A place lies ahead, but a cliff stands too close before it: first roll back from that cliff.
			if _hidden_ahead and _rolls == 0:
				_too_close = _leapt_at if _leapt_at.is_finite() else _too_close
				_ranked.clear()
				return false
		# Only decks it has already passed are left: first roll out from under this one, as often as there is a roll. With no
		# other deck near there is nothing to roll out for.
		if k == _onward_left and _onward_near and _onward_left < _spared_left and _rolls < ROLLS:
			_ranked.clear()
			return false
		# Only the landmark's deck is left. A slow way to another one goes before it, and so does one roll if another is
		# near enough for an arc. More would cost the time that the flight up to the landmark takes.
		if k == _spared_left:
			if _makes_room():
				return false
			if _second_best.is_finite() and _try(ball, velocity, _second_best, 0.0):
				return true
			if _late.is_finite() and _try(ball, velocity, _late, 0.0, true):
				return true
			if _others_near and _rolls == 0:
				_ranked.clear()
				return false
		var place := _places[_ranked[k]]
		var road := _onward[_ranked[k]] - Vector2(place.x, place.z)
		var at_gate := _onward[_ranked[k]] == _gate and road.normalized().dot(Vector2(place.x - ball.x, place.z - ball.z).normalized()) > AT_GATE_DOT
		if _try(ball, velocity, place, LANDS_AT_GATE if at_gate and k >= _ahead else LANDS_ALONG):
			return true
	_ranked = _ranked.slice(TRIES_A_TICK)
	_ahead -= TRIES_A_TICK
	_onward_left -= TRIES_A_TICK
	_spared_left -= TRIES_A_TICK
	if not _ranked.is_empty() or _makes_room():
		return false
	return _second_best.is_finite() and _try(ball, velocity, _second_best, 0.0) or _late.is_finite() and _try(ball, velocity, _late, 0.0, true)


# Only a slow arc was found. Once in each catch the ball stops looking and rolls away from that deck.
func _makes_room() -> bool:
	if not _second_best.is_finite() or _second_lands >= LANDS_SLOW or _in_shaft or _rolls >= ROLLS or _too_close.is_finite() or _aloft > ROOM_UNTIL_S:
		return false
	_too_close = _second_best
	_ranked.clear()
	return true


# Looks for a place. Where a wall stands in every way, the net first stops the ball and rolls it out from under the wall.
func _hang(delta: float, ball: Vector3, velocity: Vector3, facing: Vector3) -> Vector3:
	_hung += delta
	if _rolls == 0 and not _carried and _nearest_tried > SURE_M and _to_deck.is_finite():
		_carry()
	if _roll_left > 0.0:
		_roll_left -= delta
		if _in_shaft:
			_roll_way = Vector3(_rest.x - ball.x, 0.0, _rest.z - ball.z) * SHAFT_PULL
			_roll_way = _roll_way.limit_length(ROLL_SPEED)
		if _roll_left > 0.0:
			return Vector3.UP * _gravity + (_roll_way - velocity).limit_length((ROLL_ACCEL if _rolls > 0 else CARRY_ACCEL) * delta) / delta + _held_in(ball, velocity)
		if _rolls == 0:
			# The carry is no part of the time that the flight may take.
			_hung = 0.0
		_rank(ball, velocity, facing)
	if _look(ball, velocity):
		return _throw(delta, ball, velocity)
	if _ranked.is_empty() and _rolls == 0 and not _carried and _nearest_tried > FAR_M and _to_deck.is_finite():
		_carry()
	elif _ranked.is_empty():
		if _rolls == ROLLS_MOST:
			# Nothing can be reached from here: straight up, and the next catch looks again.
			_goal = Vector3.INF
			_aim = _roll_way.normalized() * ALONG_LEAST + Vector3.UP * _up
			_left = THROW_LONG_S
			return _throw(delta, ball, velocity)
		_rolls += 1
		if _rolls > ROLLS_AWAY:
			_too_close = Vector3.INF
		_roll_way = _open_side(ball)
		_roll_left = SHAFT_ROLL_S if _in_shaft else ROLL_S
	return Vector3.UP * (_gravity - velocity.y / delta) + _held_in(ball, velocity)


# No place is near enough for a sure arc.
func _carry() -> void:
	_carried = true
	var over := _to_deck.length() - REACH_M + CARRY_SPARE_M
	_roll_way = Vector3(_to_deck.x, 0.0, _to_deck.y).normalized() * clampf(over * CARRY_RAMP / CARRY_S, CARRY_LEAST, CARRY_MOST)
	_roll_left = CARRY_S


# The middle of the widest open side, as fast as there is room.
func _open_side(ball: Vector3) -> Vector3:
	var here := Vector2(ball.x, ball.z)
	var points := PackedVector2Array()
	for r in SIDES:
		for m: float in SIDE_LOOKS_M:
			points.append(here + Vector2.from_angle(TAU * r / SIDES) * m)
	var ground: Variant = _heights.call(points)
	var room := PackedFloat32Array()
	for r in SIDES:
		room.append(0.0)
		for k in SIDE_LOOKS_M.size():
			var i := r * SIDE_LOOKS_M.size() + k
			if float(ground[i]) > ball.y - Tuning.RADIUS or not _inside.has_point(points[i]):
				break
			room[r] = SIDE_LOOKS_M[k]
	var best := Vector2.ZERO
	var most := -INF
	var far := SIDE_LOOKS_M[0]
	_in_shaft = Array(room).max() < SIDE_LOOKS_M[-1]
	# Nearer to a deck if none is in reach, else on along its own way if that is open, else back.
	var against := _way
	if not _reaches:
		against = -_to_nearest * ROOM_FOR_ARC
	elif room[posmod(roundi(_way.angle() / TAU * SIDES), SIDES)] == SIDE_LOOKS_M[-1]:
		against = -_way
	if _too_close.is_finite():
		against = here.direction_to(Vector2(_too_close.x, _too_close.z)) * ROOM_FOR_ARC
	for r in SIDES:
		var way := Vector2.from_angle(TAU * r / SIDES)
		var open := room[r] * 4.0 - way.dot(against)
		for k in range(1, 4):
			open += room[(r + k) % SIDES] + room[r - k]
		if open > most and room[r] > SIDE_LOOKS_M[0]:
			most = open
			best = way
			far = room[r]
	best = -_way if best == Vector2.ZERO else best
	if _in_shaft:
		_across = Vector3(best.x, 0.0, best.y)
		_rest = ball + _across * maxf(_wall_ahead(here, best, ball.y) - SHAFT_WALL_M, 0.0)
	return Vector3(best.x, 0.0, best.y) * minf(ROLL_SPEED, far / ROLL_S)


func _wall_ahead(here: Vector2, way: Vector2, y: float) -> float:
	var points := PackedVector2Array()
	for m in int(SIDE_LOOKS_M[-1]):
		points.append(here + way * (m + 1))
	var ground: Variant = _heights.call(points)
	for m in points.size():
		if float(ground[m]) > y - Tuning.RADIUS:
			return m
	return SIDE_LOOKS_M[-1]


func _throw(delta: float, ball: Vector3, velocity: Vector3) -> Vector3:
	state = THROWING
	if not _thrown:
		facts.append(THROW)
	_thrown = true
	return _drive(delta, ball, velocity)


func _try(ball: Vector3, velocity: Vector3, place: Vector3, least: float, late := false) -> bool:
	var from := ball.y + _up * THROW_LONG_S * 0.5
	var far := Vector2(place.x - ball.x, place.z - ball.z).length()
	var times := _times(place.y - from, far)
	var wanted := clampf(far / _want, times.x, times.y)
	var tried := 0.0
	for seconds: float in [wanted, times.y, _longest(place.y - from, far)]:
		if seconds <= tried or is_equal_approx(seconds, tried):
			continue
		tried = seconds
		_goal = place + Vector3.UP * Tuning.RADIUS
		_seconds = seconds
		var first := (_goal - ball) / seconds
		first.y = (_goal.y - from) / seconds + _gravity * seconds * 0.5
		_left = clampf(first.distance_to(velocity) / THROW_ACCEL, THROW_SHORT_S, THROW_LONG_S)
		_aim = _solve(ball, velocity, first, SOLVE_ROUNDS)
		if _clear(ball, velocity):
			if seconds > times.y and not late:
				_late = place if not _late.is_finite() else _late
				continue
			if _lands_along() >= least and (least == 0.0 or not _step_ahead()):
				return true
			if not _second_best.is_finite():
				_second_best = place
				_second_lands = _lands_along()
	return false


# The shortest flight to a place this much higher and this far off, and the longest that still has the ball back in time.
func _times(rise: float, far: float) -> Vector2:
	var most := _up * THROW_MOST
	var least := sqrt(2.0 * _gravity * maxf(rise + OVER_THE_DECK_M, OVER_THE_DECK_M))
	if least > most:
		return Vector2(1.0, 0.0)
	var shortest := maxf(_flight(least, rise), far / ALONG_MOST)
	return Vector2(shortest, minf(_longest(rise, far), maxf(shortest, BACK_S - THROW_LONG_S - _aloft)))


func _longest(rise: float, far: float) -> float:
	return minf(minf(_flight(_up * THROW_MOST, rise), far / ALONG_LEAST), FLIGHT_MOST_S - _hung)


func _flight(up: float, rise: float) -> float:
	return (up + sqrt(maxf(0.0, up * up - 2.0 * _gravity * rise))) / _gravity


# The speed at the end of the throw that brings the ball to its goal, with the air's own drag in it.
func _solve(ball: Vector3, velocity: Vector3, guess: Vector3, rounds: int) -> Vector3:
	if not _goal.is_finite():
		return guess
	var aim := guess
	var tick := _seconds / ARC_POINTS
	for r in rounds:
		var p := ball + (velocity + aim) * 0.5 * maxf(_left, 0.0)
		var v := aim
		for i in ARC_POINTS:
			var mid := v + _fall(v) * tick * 0.5
			p += mid * tick
			v += _fall(mid) * tick
			_arc[i] = p
		if rounds > 1 and p.distance_to(_goal) < SOLVED_M:
			break
		aim += (_goal - p) / _seconds * SOLVE_GAIN
	return aim


func _fall(v: Vector3) -> Vector3:
	var speed := v.length()
	return Vector3.DOWN * _gravity - v * (BallRules.air_drag(speed, _fast) / maxf(speed, 0.001))


# How fast the ball goes on along the deck after it came down: a slope against it takes some of its speed.
func _lands_along() -> float:
	var last := (_arc[-1] - _arc[-2]) * ARC_POINTS / _seconds
	var along := Vector2(last.x, last.z)
	var goal := Vector2(_goal.x, _goal.z)
	var ground: Variant = _heights.call(PackedVector2Array([goal, goal + along.normalized() * SLOPE_M]))
	return along.length() + last.y * maxf(0.0, float(ground[1]) - float(ground[0])) / SLOPE_M


func _step_ahead() -> bool:
	var way := Vector2(_aim.x, _aim.z).normalized() * STEP_EVERY_M
	var points := PackedVector2Array()
	for i in int(RUN_OUT_M / STEP_EVERY_M) + 1:
		points.append(Vector2(_goal.x, _goal.z) + way * i)
	var ground: Variant = _heights.call(points)
	for i in points.size() - 1:
		if float(ground[i + 1]) - float(ground[i]) > STEP_UP_M:
			return true
	return false


# The arc ends at its place, the place is still there with deck behind it, and the whole way is free.
func _clear(ball: Vector3, velocity: Vector3) -> bool:
	if _arc[-1].distance_to(_goal) > MISSES_M:
		return false
	_reaches = true
	var ahead := Vector2(_aim.x, _aim.z).normalized()
	var side := ahead.orthogonal() * SIDE_M
	var goal := Vector2(_goal.x, _goal.z)
	var points := PackedVector2Array([goal, goal + ahead * RUN_OUT_M * 0.5, goal + ahead * RUN_OUT_M])
	var way := PackedVector3Array([ball + (velocity * 0.75 + _aim * 0.25) * _left * 0.5, ball + (velocity + _aim) * _left * 0.5])
	way.append_array(_arc)
	for p in way:
		points.append(Vector2(p.x, p.z))
	# Beside a cliff the first points also look round themselves, further the further the ball has come.
	var here := Vector2(ball.x, ball.z)
	for i in LOOK_ROUND_POINTS:
		var at := points[i + 3]
		var share := clampf(at.distance_to(here) * 0.1, SIDE_LEAST_M / SIDE_M, 1.0)
		points.append(at + ahead * SIDE_M * share)
		points.append(at + side * share)
		points.append(at - side * share)
	var ground: Variant = _heights.call(points)
	if absf(float(ground[0]) + Tuning.RADIUS - _goal.y) > LEVEL_M or float(ground[1]) < _net_y or float(ground[2]) < _net_y:
		return false
	for i in way.size():
		var room := ARC_CLEAR_M if i > START_POINTS else Tuning.RADIUS
		if float(ground[i + 3]) > way[i].y - room and points[i + 3].distance_to(goal) > LANDS_WITHIN_M:
			return false
	for i in LOOK_ROUND_POINTS * 3:
		if float(ground[i + 3 + way.size()]) > way[i / 3].y:
			return false
	return not _open_way.is_valid() or _open_way.call(way[0], way.slice(1))

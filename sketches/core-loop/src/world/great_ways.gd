extends "res://src/world/great_path.gd"
# The closed way with sidings: second lines that leave it at their points and come back to it further on. The clock runs on and
# on as before. Which line is taken is settled when the points are reached: a siding, if it is the one that is set and its time
# is not over by then. Until then every answer about what comes next is for the way it will go as things stand.
#
# It may also be kept on a loop: a line that ends where it leaves the round, so that it goes over it again and again, with a
# shorter one for a single turn. Loops come after the sidings and move nobody's marks either.
#
# A place has one mark for good, in metres: on the round from nought to lap_m(), on the sidings from there on, one after the
# other. So nobody's marks move when the points are set. A spot that the ball does not come by for now is INF seconds away.

const GreatPath := preload("res://src/world/great_path.gd")

# Where two lines lie this near to each other, whoever stands there stands on both.
const BOTH_M := 6.0
# How long it is still known where it has been.
const BEHIND_S := 16.0
# It is clear of a pair of points this far behind them.
const CLEAR_M := 90.0
# So long before it comes to a pair of points it is settled which way it takes, for whoever stands there was told by then.
const SETTLED_S := 3.5
# How far ahead anybody asks, in rounds.
const AHEAD_LAPS := 3.0


class Siding:
	extends RefCounted
	var id := ""
	var line: GreatPath
	# Marks: where it leaves the round, where it comes back, and its own first one.
	var from := 0.0
	var to := 0.0
	var mark := 0.0


# A stretch of one line that is rolled without a choice in it.
class Leg:
	extends RefCounted
	var line: GreatPath
	# -1 on the round.
	var siding := -1
	var from_m := 0.0
	var to_m := 0.0
	var starts_s := 0.0
	var ends_s := 0.0
	# When its own line comes to its first mark.
	var line_s := 0.0
	# Metres since the clock started, where it begins.
	var gone := 0.0


# In the order in which they leave the round.
var sidings: Array[Siding] = []
var _round := GreatPath.new()
var _legs: Array[Leg] = []
var _set := -1
var _until := -INF
# The loop it is kept on, -1 for none, and the one it takes instead for one turn if it sets out on it by then.
var _loop := -1
var _instead := -1
var _instead_by := -INF


func setup(rows: Array, there_and_back := false) -> void:
	super(rows, there_and_back)
	_round.setup(rows)


# Rows as for the round, from a spot on it to another one further on.
func add_siding(id: String, rows: Array) -> void:
	var one := Siding.new()
	one.id = id
	one.line = GreatPath.new()
	one.line.setup(rows)
	one.from = _round.beside(one.line.points[0])
	one.to = _round.beside(one.line.points[-1])
	sidings.append(one)
	sidings.sort_custom(func(a: Siding, b: Siding) -> bool: return a.from < b.from)
	var mark := lap_m()
	for siding in sidings:
		siding.mark = mark
		mark += siding.line.lap_m()
	_legs.clear()


# Sends it into that siding for as long as the clock is not past `until`, -1 for none. What it has begun it rolls to its end, and
# the points that it has all but come to do not move any more.
func set_points(which: int, until: float, clock: float) -> void:
	var _worked_out := _known(clock + SETTLED_S)
	_set = which
	_until = until
	_ask_again(clock)


# What it has not all but come to is open again.
func _ask_again(clock: float) -> void:
	while _legs[-1].starts_s > clock + SETTLED_S:
		var _dropped: Variant = _legs.pop_back()


# Rows of a closed line from a spot on the round back to it, also while it rolls. Says which it is.
func add_loop(id: String, rows: Array) -> int:
	var one := Siding.new()
	one.id = id
	one.line = GreatPath.new()
	one.line.setup(rows)
	one.from = _round.beside(one.line.points[0])
	one.to = one.from
	one.mark = sidings[-1].mark + sidings[-1].line.lap_m() if not sidings.is_empty() else lap_m()
	sidings.append(one)
	return sidings.size() - 1


# Keeps it on that loop from the next time it comes to it, -1 lets it back on its round.
func keep_on(loop: int, clock: float) -> void:
	var _worked_out := _known(clock + SETTLED_S)
	_loop = loop
	_instead = -1
	_ask_again(clock)


# Whether it is on a loop now.
func circling(clock: float) -> bool:
	var which := _legs[_at(clock)].siding
	return which >= 0 and sidings[which].to == sidings[which].from


# When its next turn on a loop starts, and whether that one goes over `short`.
func next_turn(clock: float, short: int) -> Dictionary:
	var i := _at(clock)
	while _legs[i].starts_s < clock + lap_s() * AHEAD_LAPS:
		i += 1
		if i == _legs.size():
			_go_on()
		var which := _legs[i].siding
		if which >= 0 and sidings[which].to == sidings[which].from:
			return {"in_s": _legs[i].starts_s - clock, "short": which == short}
	return {"in_s": INF, "short": false}


# The next turn goes over that other loop, once. False if it is on none, or has all but set out on its next turn.
func once_over(loop: int, clock: float) -> bool:
	if not circling(clock) or _loop < 0:
		return false
	var next := _legs[_at(clock)].ends_s
	if next <= clock + SETTLED_S:
		return false
	_instead = loop
	_instead_by = next
	_ask_again(clock)
	return true


# Whether the points of that siding lie for it. Those that it has all but come to, or is over, lie the way it goes.
func lies_for(which: int, clock: float) -> bool:
	for i in range(_at(clock), _known(clock + SETTLED_S)):
		var leg := _legs[i]
		if leg.siding == which and (leg.starts_s > clock or _metre(leg, clock) < CLEAR_M):
			return true
		if leg.siding < 0 and is_equal_approx(leg.from_m, sidings[which].from) and (leg.starts_s > clock or _metre(leg, clock) < leg.from_m + CLEAR_M):
			return false
	return _set == which and clock <= _until


# On which siding it is, -1 for the round, and how many metres along that line.
func on(clock: float) -> Array:
	var leg := _legs[_at(clock)]
	return [leg.siding, _metre(leg, clock)]


func where(clock: float) -> Dictionary:
	var leg := _legs[_at(clock)]
	var out := leg.line.at_time(leg.line_s + clampf(clock, leg.starts_s, leg.ends_s) - leg.starts_s)
	out.gone += leg.gone - leg.from_m
	return out


func along(gone: float) -> Dictionary:
	for siding in sidings:
		if gone > siding.mark and gone <= siding.mark + siding.line.lap_m():
			return siding.line.along(gone - siding.mark)
	return super(gone)


func wait_for(place: Vector3, clock: float) -> float:
	return wait_at(nearest(place), clock)


# Where a siding still lies beside the round, whoever stands there is passed on either.
func wait_at(gone: float, clock: float) -> float:
	var out := INF
	for mark in marks_near(along(gone).at):
		out = minf(out, wait_on_lap(mark, clock))
	return out


func wait_on_lap(gone: float, clock: float) -> float:
	var which := _siding_of(gone)
	var own := gone - (sidings[which].mark if which >= 0 else 0.0)
	var i := _at(clock)
	while _legs[i].starts_s < clock + lap_s() * AHEAD_LAPS:
		var leg := _legs[i]
		if leg.siding == which and own >= leg.from_m and own <= leg.to_m:
			var wait := _reaches(leg, own) - clock
			if wait >= 0.0:
				return wait
		i += 1
		if i == _legs.size():
			_go_on()
	return INF


func passes(gone: float, clock: float) -> float:
	var next := wait_on_lap(gone, clock)
	var which := _siding_of(gone)
	var own := gone - (sidings[which].mark if which >= 0 else 0.0)
	for i in range(_at(clock), -1, -1):
		var leg := _legs[i]
		if leg.siding == which and own >= leg.from_m and own <= leg.to_m:
			var last := _reaches(leg, own) - clock
			if last < 0.0:
				return last if -last < next else next
	return next


func takes(metres_more: float, clock: float) -> float:
	var i := _at(clock)
	var goal: float = where(clock).gone + metres_more
	while _legs[i].gone + _legs[i].to_m - _legs[i].from_m < goal:
		i += 1
		if i == _legs.size():
			_go_on()
	return _reaches(_legs[i], goal - _legs[i].gone + _legs[i].from_m) - clock


func nearest(place: Vector3) -> float:
	return marks_near(place)[0]


# The nearest one first. Another line has one here too if it passes just as near.
func marks_near(place: Vector3) -> PackedFloat64Array:
	var marks := PackedFloat64Array([_round.beside(place)])
	var off := _off(_round, marks[0], place)
	for siding in sidings:
		var own := siding.line.beside(place)
		var far := _off(siding.line, own, place)
		if far < off - BOTH_M:
			marks = PackedFloat64Array([siding.mark + own])
			off = far
		elif far < off:
			var _put := marks.insert(0, siding.mark + own)
			off = far
		elif far < off + BOTH_M:
			var _put := marks.append(siding.mark + own)
	return marks


static func _off(line: GreatPath, metre: float, place: Vector3) -> float:
	var at: Vector3 = line.along(metre).at
	return at.distance_to(place)


func _siding_of(mark: float) -> int:
	for i in sidings.size():
		if mark > sidings[i].mark and mark <= sidings[i].mark + sidings[i].line.lap_m():
			return i
	return -1


static func _reaches(leg: Leg, metre: float) -> float:
	return leg.starts_s + leg.line.time_at(metre) - leg.line_s


static func _metre(leg: Leg, clock: float) -> float:
	return leg.line.at_time(leg.line_s + clampf(clock, leg.starts_s, leg.ends_s) - leg.starts_s).gone


# The leg that is rolled at that time. Before the first one that is known it is the first.
func _at(clock: float) -> int:
	var count := _known(clock)
	for i in range(count - 1, 0, -1):
		if _legs[i].starts_s <= clock:
			return i
	return 0


# Works out the way at least as far as that time, and says how many legs there are.
func _known(clock: float) -> int:
	if _legs.is_empty():
		_legs.append(_leg(-1, 0.0, _stop_after(0.0), null))
	while _legs[-1].ends_s <= clock:
		_go_on()
	return _legs.size()


# Forgets what lies far behind. Only whoever rolls it says so, for a question about later must not lose what is now.
func forget(clock: float) -> void:
	while _legs.size() > 1 and _legs[0].ends_s < clock - BEHIND_S:
		var _dropped: Variant = _legs.pop_front()


func _go_on() -> void:
	var last := _legs[-1]
	var mark := sidings[last.siding].to if last.siding >= 0 else 0.0 if last.to_m >= lap_m() else last.to_m
	var which := -1
	if _set >= 0 and last.siding < 0 and is_equal_approx(sidings[_set].from, mark) and last.ends_s <= _until:
		which = _set
	elif _loop >= 0 and is_equal_approx(sidings[_loop].from, mark):
		which = _instead if _instead >= 0 and last.ends_s <= _instead_by else _loop
	if which >= 0:
		_legs.append(_leg(which, 0.0, sidings[which].line.lap_m(), last))
	else:
		_legs.append(_leg(-1, mark, _stop_after(mark), last))


# The next points on the round after that mark, or the end of the lap.
func _stop_after(mark: float) -> float:
	for siding in sidings:
		if siding.from > mark and not is_equal_approx(siding.from, mark):
			return siding.from
	return lap_m()


func _leg(which: int, from_m: float, to_m: float, last: Leg) -> Leg:
	var out := Leg.new()
	out.siding = which
	out.line = _round if which < 0 else sidings[which].line
	out.from_m = from_m
	out.to_m = to_m
	if last != null:
		out.starts_s = last.ends_s
		out.gone = last.gone + last.to_m - last.from_m
	out.line_s = out.line.time_at(from_m)
	out.ends_s = out.starts_s + out.line.time_at(to_m) - out.line_s
	return out

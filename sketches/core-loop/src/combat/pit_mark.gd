extends RefCounted

# The one place the fight points at, and how the eye is led from one to the next.
# Of the ramps it holds one at a time. A player who heads for that one, or is at it, keeps it until it has been struck
# or clearly given up. While nobody follows it, it changes only for a ramp that is much nearer or that the ball is
# steadily heading for. Every change is a short glide from the old place to the new one, never a jump.

# A ball this near the mark is at it, whichever way it rolls.
const NEAR := 25.0
const LET_GO := 85.0
const GONE_SECONDS := 2.0
# A ball heads for a ramp from this far out, when it goes at least this fast, this straight at it.
const TAKE := 110.0
const GOES := 5.0
const STRAIGHT := 0.8
# Someone who follows the mark has given it up once they have headed for another, by then nearer one, for this long.
const TURNED_SECONDS := 1.5
# While nobody follows it: so long at another one, or so long at this share of the way to the held one.
const AIMED_SECONDS := 0.5
const NEARER := 0.6
const NEARER_SECONDS := 1.5
# Struck, the ramp keeps the mark while its answer plays.
const ANSWER_SECONDS := 1.2
const GLIDE_SECONDS := 0.75

var held := -1
# Where the mark is drawn. INF until there is something to point at.
var at := Vector3.INF

var _followed := false
var _gone := 0.0
var _other := -1
var _aimed := 0.0
var _nearer := 0.0
var _answering := INF
var _goal := ""
var _offset := Vector3.ZERO
var _age := INF


# `outs` are the ways the ramps run out from the shaft. `open` says which ramps are worth striking now.
func step(delta: float, ball: Vector3, velocity: Vector3, marks: Array[Vector3], outs: Array[Vector3], open: Array[bool], way_round := Vector3.INF) -> void:
	if held < 0:
		_take(_headed(ball, velocity, marks, outs, open))
		if held < 0:
			_take(_nearest(ball, marks, open))
		return
	_answering -= delta
	if _answering <= 0.0:
		_answering = INF
		_followed = false
	var away := _flat(marks[held] - ball).length()
	var headed := _headed(ball, velocity, marks, outs, open)
	var leads := way_round.is_finite() and _flat(velocity).length() >= GOES and _flat(velocity).normalized().dot(_flat(way_round - ball).normalized()) >= STRAIGHT
	_followed = _followed or away <= NEAR or leads or _heads(ball, velocity, marks[held], outs[held])
	_gone = _gone + delta if away > LET_GO else 0.0
	if _gone >= GONE_SECONDS:
		_followed = false
	# A machine that sits down on a ramp takes the mark off it only while nobody is on the way there.
	if not _followed and not open[held]:
		_take(headed if headed >= 0 else _nearest(ball, marks, open))
		return
	var turned := headed >= 0 and headed != held
	_aimed = _aimed + delta if turned and headed == _other else 0.0
	_other = headed if turned else -1
	if _followed:
		if _aimed >= TURNED_SECONDS and away > NEAR and _flat(marks[headed] - ball).length() < away:
			_take(headed)
		return
	var near := _nearest(ball, marks, open)
	_nearer = _nearer + delta if near >= 0 and near != held and _flat(marks[near] - ball).length() < away * NEARER else 0.0
	if _aimed >= AIMED_SECONDS:
		_take(headed)
	elif _nearer >= NEARER_SECONDS:
		_take(near)


# The held ramp has had its blow.
func struck(i: int) -> void:
	if i == held:
		_answering = minf(_answering, ANSWER_SECONDS)


# This ramp is next, whatever was held before.
func start_at(i: int) -> void:
	_take(i)
	hide()


func drop() -> void:
	_take(-1)


# Points at `place`. `goal` names what is there: while the name stays, the mark stays with the place however it moves.
func point_at(goal: String, place: Vector3, delta: float) -> void:
	if goal != _goal:
		_offset = at - place if at.is_finite() and _goal != "" else Vector3.ZERO
		_goal = goal
		_age = 0.0
	else:
		_age += delta
	at = place + _offset * (1.0 - smoothstep(0.0, GLIDE_SECONDS, _age))


# From `from`, where a blow went wide, back to where it belongs.
func lead_from(from: Vector3) -> void:
	if at.is_finite():
		_offset = from - (at - _offset * (1.0 - smoothstep(0.0, GLIDE_SECONDS, _age)))
		_age = 0.0
		at = from


func hide() -> void:
	at = Vector3.INF
	_goal = ""


func _take(i: int) -> void:
	held = i
	_followed = false
	_gone = 0.0
	_other = -1
	_aimed = 0.0
	_nearer = 0.0
	_answering = INF


# The ramp the ball goes for: of those ahead of it the one most in line.
func _headed(ball: Vector3, velocity: Vector3, marks: Array[Vector3], outs: Array[Vector3], open: Array[bool]) -> int:
	var best := -1
	var straightest := 0.0
	for i in marks.size():
		var line := _flat(velocity).normalized().dot(_flat(marks[i] - ball).normalized())
		if open[i] and line > straightest and _heads(ball, velocity, marks[i], outs[i]):
			straightest = line
			best = i
	return best


static func _nearest(ball: Vector3, marks: Array[Vector3], open: Array[bool]) -> int:
	var best := -1
	var least := INF
	for i in marks.size():
		var way := _flat(marks[i] - ball).length()
		if open[i] and way < least:
			least = way
			best = i
	return best


static func _heads(ball: Vector3, velocity: Vector3, mark: Vector3, out: Vector3) -> bool:
	var way := _flat(mark - ball)
	var run := _flat(velocity)
	return way.length() <= TAKE and way.dot(out) < 0.0 and run.length() >= GOES and run.normalized().dot(way.normalized()) >= STRAIGHT


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

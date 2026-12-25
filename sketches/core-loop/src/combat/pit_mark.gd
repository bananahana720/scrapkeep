extends RefCounted

# Which skip the fight points at. A ball that heads for a skip gets that one and keeps it until it has struck it or has
# clearly gone, so the mark never jumps away from under a player who is following it.

const TAKE := 60.0
const LET_GO := 85.0
const GONE_SECONDS := 2.0
# A ball heads for a skip when it goes at least this fast, this straight at it.
const GOES := 5.0
const STRAIGHT := 0.8
# Struck, the skip keeps the mark while its answer plays.
const ANSWER_SECONDS := 1.2
# A ball this far out from the mark and this far to its side is on that skip's own ramp or on the skip.
const RAMP_LONG := 40.0
const RAMP_PAST := 16.0
const RAMP_WIDE := 24.0

var held := -1

var _gone := 0.0
var _answering := INF


# `outs` are the ways the ramps run out from the shaft. `open` says which skips are worth striking now.
func step(delta: float, ball: Vector3, velocity: Vector3, marks: Array[Vector3], outs: Array[Vector3], open: Array[bool]) -> void:
	if held >= 0:
		_answering -= delta
		_gone = _gone + delta if _flat(ball - marks[held]).length() > LET_GO else 0.0
		var stale := not open[held] and not _on_ramp(ball - marks[held], outs[held])
		if _answering > 0.0 and _gone < GONE_SECONDS and not stale:
			return
		drop()
	var nearest := TAKE
	for i in marks.size():
		var way := _flat(marks[i] - ball)
		if open[i] and way.length() <= nearest and way.dot(outs[i]) < 0.0 and _heads(velocity, way):
			nearest = way.length()
			held = i


# The held skip has had its blow.
func struck(i: int) -> void:
	if i == held:
		_answering = minf(_answering, ANSWER_SECONDS)


func drop() -> void:
	held = -1
	_gone = 0.0
	_answering = INF


static func _heads(velocity: Vector3, way: Vector3) -> bool:
	var run := _flat(velocity)
	return run.length() >= GOES and run.normalized().dot(way.normalized()) >= STRAIGHT


static func _on_ramp(from_mark: Vector3, out: Vector3) -> bool:
	var along := from_mark.dot(out)
	return along > -RAMP_PAST and along < RAMP_LONG and absf(from_mark.dot(out.cross(Vector3.UP))) <= RAMP_WIDE


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

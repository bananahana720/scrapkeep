extends RefCounted
# Which key stands beside the ball or on a thing, and for how long. A key belongs to a chance: the time its action can
# be done. It comes once for a chance, for SHOWN_S at most, and only one stands at a time.

const SHOWN_S := 3.0
# A chance has to stand this long for its key to come: a target that flickers at the edge of the reach shows none.
const APPEARS_S := 0.2
# Away for this long, a chance is a new one. In ridden parks half the gaps between two hook targets are under 0.7 s,
# and with 3 s the hook's key stands for about a tenth of the time.
const NEW_AFTER_S := 3.0
# Done this often in a run, a key waits until its chance has stood UNUSED_S.
const LEARNED := 3
const UNUSED_S := 6.0

var _chances := {}
var _uses := {}
var _up := ""


# `known`: the keys the player has learned in earlier runs.
func new_run(known := []) -> void:
	_chances.clear()
	_uses.clear()
	for key: String in known:
		_uses[key] = LEARNED
	_up = ""


func used(key: String) -> void:
	_uses[key] = int(_uses.get(key, 0)) + 1
	if _chances.has(key):
		_chances[key].over = true


func learned(key: String) -> bool:
	return int(_uses.get(key, 0)) >= LEARNED


# `open`: the keys that would do something now, the first in rank first. `danger`: the way out of a hit, which stays
# until that is over. `running`: the key held down now, which stays if it is up. `taken`: something else has the turn.
# `lesson`: the key of a new move is up, and only a key still to learn takes its place.
# Returns the key to show, or "".
func pick(open: Array[String], delta: float, danger := "", running := "", taken := false, lesson := false) -> String:
	for key: String in _chances.keys():
		if key not in open:
			_chances[key].away += delta
			_chances[key].steady = 0.0
			if _chances[key].away >= NEW_AFTER_S:
				_chances.erase(key)
	var turn := ""
	if danger in open:
		turn = danger
	elif running in open and running == _up and not taken:
		turn = running
	for key in open:
		if not _chances.has(key):
			_chances[key] = {"away": 0.0, "steady": 0.0, "stood": 0.0, "left": SHOWN_S, "over": false}
		var chance: Dictionary = _chances[key]
		chance.away = 0.0
		chance.steady += delta
		chance.stood += delta
		if key == turn or not _may_come(key, chance):
			continue
		if turn != "" or taken or (lesson and learned(key)):
			chance.over = true
		else:
			turn = key
	_up = turn
	return turn


# The key stood in the picture for so long.
func stood(key: String, delta: float) -> void:
	if _chances.has(key):
		_chances[key].left -= delta


func _may_come(key: String, chance: Dictionary) -> bool:
	return not chance.over and chance.left > 0.0001 and chance.steady >= APPEARS_S - 0.0001 \
		and (not learned(key) or chance.stood >= UNUSED_S - 0.0001)

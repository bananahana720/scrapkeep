extends RefCounted

# When a park may write something on the screen. Its row in world/lock_rows.gd (`quiet_start`) gives the times; a
# place without one is not ruled by this.
# Before the first smash nothing is written, and one voice speaks. After it comes the goal, then the foreman's note, and the
# park's name before them where no fight is on, each once the one before is gone. A named fight holds the goal back until `fight_goal_s` after the smash at
# most. Who smashes nothing gets the goal after `goal_s` all the same, and in such a fight `fight_goal_s` after that.
# Orders, which are the goal line and the note, start at least `order_gap_s` apart for the whole stay in the park.
# One thing goes before both: when the goal lamp moves on, the words go with it at once, as the old ones are wrong by then.
# The name is no part of a fight: it waits for the first pause in it, and only the note waits for the name.
# The card slot itself belongs to screen_busy.gd. This only says what is due.

const EPS := 0.0001

# Told at every step.
var fighting := false
var _row := {}
var _clock := 0.0
var _since_order := INF
var _smashed := false
# Since the smash, or without one since `goal_s`.
var _wanted_for := 0.0
var _name_left := false
var _goal_left := false
var _note_left := false
var _order := []
var _spoken := false
# What the goal lamp shows, "" for the Warden, and null before the first look. It has moved on until the line has followed.
var _lamp: Variant = null
var _lamp_moved := false


# A park tried again has had its first smash and its name.
func begin(row: Dictionary, again: bool) -> void:
	_row = row
	_clock = 0.0
	_since_order = INF
	_order = []
	_spoken = false
	_lamp = null
	_lamp_moved = false
	_smashed = again or row.is_empty()
	_wanted_for = 0.0
	_name_left = not _smashed
	_goal_left = not row.is_empty()
	_note_left = not _smashed


func step(delta: float) -> void:
	_clock += delta
	_since_order += delta
	if _smashed or _late():
		_wanted_for += delta


func ruled() -> bool:
	return not _row.is_empty()


func smash() -> void:
	_smashed = true


# Only what somebody says may come up.
func still() -> bool:
	return ruled() and not _smashed and not _late()


# Whether what the player did not ask for may come up: not in the first seconds, and not before a name that is due.
func view_over() -> bool:
	return not ruled() or not name_due() and _clock >= float(_row.get("view_s", 0.0)) - EPS


func voice_given() -> void:
	_spoken = true


# Whether somebody may begin to speak. After the first voice the next one waits for the smash, and for `voice_gap_s`
# from the arrival.
func voice_free() -> bool:
	return not ruled() or not _spoken or not still() and _clock >= float(_row.get("voice_gap_s", 0.0)) - EPS


func _late() -> bool:
	return _clock >= float(_row.get("goal_s", 0.0)) - EPS


# The park's name has not come yet.
func name_left() -> bool:
	return _name_left


func name_due() -> bool:
	return _name_left and _smashed and not fighting


func name_given() -> void:
	_name_left = false


# The first goal of this stay has not been read yet.
func goal_left() -> bool:
	return _goal_left


func goal_due() -> bool:
	return _goal_left and not name_due() and (_smashed or _late())


# The goal has waited long enough for a fight to end.
func goal_overdue() -> bool:
	return goal_due() and _wanted_for >= float(_row.get("fight_goal_s", INF)) - EPS


func goal_given() -> void:
	_goal_left = false


func note_due() -> bool:
	return _note_left and not _goal_left and not _name_left and _gap_over() and view_over()


func note_given() -> void:
	_note_left = false
	_since_order = 0.0


# Told at every look at the goal line, before it is asked for.
func lamp_shows(key: String) -> void:
	_lamp_moved = _lamp_moved or _lamp != null and key != _lamp
	_lamp = key


# The first goal is read to its end, whatever the ball rolls past meanwhile, as long as the lamp still shows it.
func keeps(words: String, live_step: int, reading: bool) -> bool:
	return reading and not _lamp_moved and _goal_left and words != "" and not _order.is_empty() and [words, live_step] != _order


# Whether the goal line may show this order now. An empty one asks for nothing, and what comes after it is new.
# `words` is what the line says, or, where a count in it goes on, one name for all it says about that job.
func order(words: String, live_step: int) -> bool:
	var asked := [words, live_step]
	if words == "":
		_order = []
		return true
	if asked == _order:
		_lamp_moved = false
		return true
	if not _gap_over() and not _lamp_moved:
		_order = []
		return false
	_order = asked
	_lamp_moved = false
	_since_order = 0.0
	return true


func _gap_over() -> bool:
	return _since_order >= float(_row.get("order_gap_s", 0.0)) - EPS

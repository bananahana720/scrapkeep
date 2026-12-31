extends RefCounted
# The numbers of how the ball handles, as they are meant to be. A handling test measures them again on every hand-in and
# goes red when one has moved. It does not say that a number is good: somebody has to say that the move was meant.

const T := preload("res://tests/support/t.gd")

const PATH := "res://tests/support/handling_numbers.json"
# Two machines agree this closely.
const SHARE := 0.01
const LEAST := 0.06

var t: T
var _suite: String
var _seen := {}


func _init(suite: String) -> void:
	_suite = suite
	t = T.new(suite)


func note(what: String, hz: int, value: float) -> void:
	if not _seen.has(what):
		_seen[what] = {}
	_seen[what][str(hz)] = snappedf(value, 0.01)


# --write puts what was measured into the table. Name every moved number in the pull request, with a word on why.
func compare() -> void:
	var all := _read()
	if "--write" in OS.get_cmdline_user_args():
		all[_suite] = _seen
		var out := FileAccess.open(PATH, FileAccess.WRITE)
		var _kept := out.store_string(JSON.stringify(all, "\t", true) + "\n")
		out.close()
	var meant: Dictionary = all.get(_suite, {})
	var _same := t.check("the table and this test measure the same things", _names(meant) == _names(_seen),
		"table %s, test %s" % [_names(meant), _names(_seen)] if _names(meant) != _names(_seen) else "%d numbers" % _seen.size())
	for what: String in _seen:
		var was: Dictionary = meant.get(what, {})
		var now: Dictionary = _seen[what]
		var moved := now.keys().any(func(hz: String) -> bool: return not was.has(hz) or _apart(float(was[hz]), float(now[hz])))
		var _holds := t.check(what, not moved, ("MOVED from %s to %s. Was it meant? Then run this test with --write and say why in the pull request"
			if moved else "%s, now %s") % [_line(was), _line(now)])


static func _apart(was: float, now: float) -> bool:
	return absf(now - was) > maxf(LEAST, absf(was) * SHARE)


static func _names(rows: Dictionary) -> Array:
	var names := rows.keys()
	names.sort()
	return names


static func _line(row: Dictionary) -> String:
	return " / ".join(["60", "90", "120"].map(func(hz: String) -> String: return "%.2f" % float(row.get(hz, NAN))))


func _read() -> Dictionary:
	if not FileAccess.file_exists(PATH):
		return {}
	var found: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return found if found is Dictionary else {}

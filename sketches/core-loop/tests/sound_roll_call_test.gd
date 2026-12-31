extends SceneTree

# What the sound roll call (tools/sound_roll_call.gd) counts as lost between two of its lists. Each call holds what
# sounded the first time and what sounded straight after it. The roll call itself takes most of a minute: not here.

const T := preload("res://tests/support/t.gd")
const RollCall := preload("res://tools/sound_roll_call.gd")

const BEFORE := {"a.hit": [["thud", "thud"], ["thud"]], "a.quiet": [[], []]}

var _t := T.new("sound_roll_call_test")


func _initialize() -> void:
	_lost("the same list", BEFORE, 0)
	_lost("only new sounds", {"a.hit": [["bell", "thud", "thud"], ["thud", "bell"]], "a.quiet": [["bell"], []], "a.new": [["bell"], []]}, 0)
	_lost("a sound gone at the first call", _hit(["bell"], ["thud"]), 1)
	_lost("a sound gone at the second call only", _hit(["thud", "thud"], []), 1)
	_lost("played twice before and once now", _hit(["thud"], ["thud"]), 1)
	_lost("a sound that is now refused", _hit(["thud", "thud"], ["thud (refused)"]), 1)
	_lost("a call that is no longer made", {"a.quiet": [[], []]}, 1)
	quit(_t.verdict())


func _hit(first: Array, second: Array) -> Dictionary:
	return {"a.hit": [first, second], "a.quiet": [[], []]}


func _lost(label: String, now: Dictionary, want: int) -> void:
	var _held := _t.eq(label, RollCall.missing(BEFORE, now), want)

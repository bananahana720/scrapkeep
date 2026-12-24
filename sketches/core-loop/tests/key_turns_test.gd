# smoke: timeout=60s (rule checks over a scripted view, no game)
extends SceneTree

# How long a key stands beside the ball or on a thing (key_turns.gd under key_glyphs.gd): 3 s for a chance and never
# longer, once for each chance, one at a time, and a player who knows the key sees it only when a chance stands unused.
# The way out of a hit stays, and so does the key held down while its ring fills.

const KeyGlyphs := preload("res://src/ui/key_glyphs.gd")
const KeyTurns := preload("res://src/ui/key_turns.gd")
const UiProfile := preload("res://src/ui/ui_profile.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const RIDE_S := 60.0

var _t := T.new("key_turns_test")
var _glyphs
var _game
var _profile
var _dt := 0.0


class StubFlow:
	func in_play() -> bool:
		return true


class StubWarning:
	var urgent := ""


class StubHud:
	var stop_warning := StubWarning.new()
	var sign_up := false

	func key_sign_up() -> bool:
		return sign_up


class StubGame:
	var events
	var flow := StubFlow.new()
	var hud := StubHud.new()


func _initialize() -> void:
	var dir := "user://key-turns-%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(dir)
	_game = StubGame.new()
	_game.events = GameEvents.new()
	_profile = UiProfile.new(dir)
	_glyphs = KeyGlyphs.new()
	_glyphs.setup(_game, _profile)
	for rate in RATES:
		_dt = 1.0 / rate
		_a_ride(rate)
		_gaps(rate)
		_a_player_who_knows(rate)
		_one_at_a_time(rate)
		_what_stays(rate)
	_glyphs.free()
	_game.events.free()
	for file in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	quit(_t.verdict())


func _fresh(uses := {}) -> void:
	_profile.glyph_uses = uses
	_game.hud.stop_warning.urgent = ""
	_game.hud.sign_up = false
	_glyphs.new_run()


func _view(ready: Array, line := "", winching := false) -> Dictionary:
	var flags := {}
	for verb in KeyGlyphs.PROMPT_VERBS:
		flags[verb] = verb in ready
	return {"ready": flags, "line": line, "charging": false, "mounted": false, "airborne": false, "winching": winching, "hump": Vector3.ONE,
		"points": {"harpoon": Vector3.ONE, "winch": Vector3.ONE, "boost": Vector3.ONE, "interact": Vector3.ONE, "jump": Vector3.ONE}}


# Steps the view for `seconds`. Returns how long each key stood, when it first came, and the most that stood at once.
func _run(seconds: float, view: Dictionary) -> Dictionary:
	var out := {"stood": {}, "came": {}, "most": 0}
	for i in roundi(seconds / _dt):
		_glyphs.step(_dt, view)
		var up: Array = _glyphs.shown_prompts()
		out.most = maxi(out.most, up.size())
		for verb: String in up:
			out.stood[verb] = out.stood.get(verb, 0.0) + _dt
			if not out.came.has(verb):
				out.came[verb] = i * _dt
	return out


func _stood(got: Dictionary, verb: String) -> float:
	return got.stood.get(verb, 0.0)


func _near(value: float, want: float) -> bool:
	return absf(value - want) <= _dt * 2.0 + 0.0001


func _a_ride(rate: int) -> void:
	_fresh()
	var ride := _run(RIDE_S, _view(["harpoon"]))
	_t.check("%dHz: with a target in reach for a whole ride the hook's key stands 3 s in all" % rate,
		_near(_stood(ride, "harpoon"), KeyTurns.SHOWN_S), "%.2f s" % _stood(ride, "harpoon"))
	_run(KeyTurns.NEW_AFTER_S + 0.1, _view([]))
	var second := _run(RIDE_S, _view(["harpoon"]))
	_t.check("%dHz: a new chance brings it for 3 s more" % rate,
		_near(_stood(second, "harpoon"), KeyTurns.SHOWN_S), "%.2f s" % _stood(second, "harpoon"))
	_fresh()
	_run(1.0, _view(["harpoon"]))
	_glyphs.record_use("harpoon")
	_t.check("%dHz: pressed, it goes at once and does not come back" % rate,
		_stood(_run(RIDE_S, _view(["harpoon"])), "harpoon") == 0.0)
	_fresh()
	_run(1.0, _view(["harpoon"]))
	_t.check("%dHz: with the chance gone it goes at once" % rate, _stood(_run(0.5, _view([])), "harpoon") == 0.0)


func _gaps(rate: int) -> void:
	_fresh()
	var flicker := 0.0
	for i in 40:
		flicker += _stood(_run(KeyTurns.APPEARS_S * 0.5, _view(["harpoon"])), "harpoon")
		_run(KeyTurns.APPEARS_S * 0.5, _view([]))
	_t.check("%dHz: a target that flickers at the edge of the reach shows no key" % rate, flicker == 0.0, "%.2f s" % flicker)
	_fresh()
	var short := 0.0
	for i in 12:
		short += _stood(_run(4.0, _view(["harpoon"])), "harpoon")
		_run(KeyTurns.NEW_AFTER_S - 0.5, _view([]))
	_t.check("%dHz: short gaps make no new chance" % rate, _near(short, KeyTurns.SHOWN_S), "%.2f s" % short)


func _a_player_who_knows(rate: int) -> void:
	for how in ["three times in this run", "in earlier runs"]:
		_fresh({"harpoon": KeyTurns.LEARNED} if how == "in earlier runs" else {})
		if how != "in earlier runs":
			for i in KeyTurns.LEARNED:
				_glyphs.record_use("harpoon")
		var before := _run(KeyTurns.UNUSED_S - 0.1, _view(["harpoon"]))
		_t.check("%dHz: used %s, the key waits 6 s" % [rate, how], _stood(before, "harpoon") == 0.0, "%.2f s" % _stood(before, "harpoon"))
		var after := _run(RIDE_S, _view(["harpoon"]))
		_t.check("%dHz: used %s, a chance left unused brings it once for 3 s" % [rate, how],
			_near(_stood(after, "harpoon"), KeyTurns.SHOWN_S) and after.came.get("harpoon", INF) < 0.2, str(after))
	_fresh({"harpoon": KeyTurns.LEARNED - 1})
	_t.check("%dHz: a player who does not know it yet sees it at once" % rate, _stood(_run(1.0, _view(["harpoon"])), "harpoon") > 0.5)


func _one_at_a_time(rate: int) -> void:
	_fresh()
	var all := _run(RIDE_S, _view(["harpoon", "interact", "boost"]))
	_t.check("%dHz: of three chances the target's key stands, and no other comes later for the same chance" % rate,
		all.most == 1 and all.stood.keys() == ["harpoon"], str(all))
	_fresh()
	_run(1.0, _view(["interact"]))
	var late := _run(RIDE_S, _view(["interact", "harpoon"]))
	_t.check("%dHz: a target takes the place of a button's key, which does not come back" % rate,
		late.most == 1 and _near(_stood(late, "harpoon"), KeyTurns.SHOWN_S) and _stood(late, "interact") <= KeyTurns.APPEARS_S + _dt, str(late))
	_fresh()
	_game.hud.sign_up = true
	_run(1.0, _view(["harpoon"]))
	_game.hud.sign_up = false
	_t.check("%dHz: a sign on a thing takes the turn" % rate, _stood(_run(RIDE_S, _view(["harpoon"])), "harpoon") == 0.0)


func _what_stays(rate: int) -> void:
	_fresh()
	_game.hud.stop_warning.urgent = "boost"
	var danger := _run(8.0, _view(["boost", "harpoon"]))
	_t.check("%dHz: the way out of a hit stays until it is over" % rate, _near(_stood(danger, "boost"), 8.0) and danger.most == 1, str(danger))
	_game.hud.stop_warning.urgent = ""
	_t.check("%dHz: then it goes" % rate, _stood(_run(1.0, _view([])), "boost") == 0.0)
	_fresh()
	_run(KeyTurns.SHOWN_S - 0.1 + KeyTurns.APPEARS_S, _view(["winch"], "world"))
	var hold := _run(KeyGlyphs.WINCH_HELD_S - 0.05, _view(["winch"], "world", true))
	_t.check("%dHz: the key held down stays while its ring fills" % rate, _stood(hold, "winch") >= KeyGlyphs.WINCH_HELD_S - 0.05 - _dt * 2.0, str(hold))

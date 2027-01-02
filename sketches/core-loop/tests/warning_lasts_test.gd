extends SceneTree

# Rule: an attack that has called out keeps its warning until it lands or its recording is over, and the one that lands
# first stands in front. Plays every order of a few attacks, up to a length, through the real audio director on a clock
# of its own. How to read and change it: .claude/skills/verify-warnings-last/SKILL.md.
# PLANT --plant-two-voices -> [two sides of mortars: every warning lasts]
# guards: src/presentation/audio.gd _play_spatial
# guards: src/presentation/warning_queue.gd order
const Audio := preload("res://src/presentation/audio.gd")
const Game := preload("res://src/game.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Presentation := preload("res://src/presentation/presentation.gd")
const T := preload("res://tests/support/t.gd")

const TICK_S := 0.1
# A blow this close counts as landed: the levels and the clock move in steps.
const LANDED_S := 0.05
const LOB_S := 1.3
const SHELL_S := 1.9
const MARK_S := 1.0
const RIGHT := Vector3(8.0, 0.0, 0.0)
const LEFT := Vector3(-8.0, 0.0, 0.0)
# `calls` are what may happen in each step, `steps` how many steps, `step_s` how long one is. Every order is played.
const SWEEPS := {
	"two sides of mortars": {"calls": ["lob", "lob_left", "wait"], "steps": 7, "step_s": 0.1},
	"shells in the air": {"calls": ["shell", "wait"], "steps": 9, "step_s": 0.2},
	"a mixed fight": {"calls": ["lob", "shell", "tick", "lane", "small_sounds"], "steps": 5, "step_s": 0.2},
	"every player busy": {"calls": ["lob", "shell", "crowd"], "steps": 5, "step_s": 0.2},
}
# How many of one warning are promised a voice at once. Written here and not read from the game, so that a lower limit
# in the game turns this red.
const VOICES := {"lob_draw": 3, "leave_spot": 6, "threat_tick": 6, "threat_hum": 6}
const SMALL_SOUNDS := ["hit_thwack", "kill_pop", "hurt", "clank", "drop_thud"]
# More small sounds than there are players, so a warning has to hold its own.
const CROWD := ["hit_thwack", "kill_pop", "hurt", "clank", "drop_thud", "land_thud", "scrap_tick", "cog_tick", "armor_deflect", "rail_rise",
	"boss_weak_hit", "blow_slid", "shell_spring", "timber_crack", "hit_tick", "shot_click", "cable_click", "kill_crack", "womp", "hop"]


class Mark extends Node3D:
	# audio.gd waits for it where a mark holds its sound.
	@warning_ignore("unused_signal")
	signal went_live
	var kind := ""
	var at := Vector3.ZERO
	var warn_seconds := 1.0
	var struck := false

	func _init(what: String, where: Vector3, seconds: float) -> void:
		kind = what
		at = where
		warn_seconds = seconds
		add_to_group("threat")

	func threat_kind() -> String:
		return kind

	func threat_at() -> Vector3:
		return at

	func seconds_until_hit(heard_s: float) -> float:
		return maxf(0.0, warn_seconds - heard_s)

	func warn_fraction() -> float:
		return 1.0 if struck else 0.0


# The real machine, told to slam at once.
class Hammer extends "res://src/combat/miniboss.gd":
	func slam(at: Vector3) -> void:
		_next_attack = 0
		_begin_attack(at - global_position)


var _t := T.new("warning_lasts_test")
var _game: Game
var _audio: Audio
var _ball := Vector3.ZERO
var _done := false
var _coming: Array[Dictionary] = []
# This order has asked for more voices of one sound than it is promised.
var _over := false
var _most_busy := 0
var _boss: Hammer


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _boss != null:
		_slam()
		_game.free()
		quit(_t.verdict())
		return true
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	var presentation: Presentation = _game.presentation
	_audio = presentation.audio
	_audio.bake_now()
	_audio.allow_spatial_without_live_output = true
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	var ball: PlayerBall = _game.player
	_ball = ball.shown_position()
	_audio.tend_fight_room("combat", 10.0)
	for title: String in SWEEPS:
		_sweep(title, SWEEPS[title])
	@warning_ignore("return_value_discarded")
	_t.check("the crowd keeps every player busy", _most_busy == _audio.spatial_pool_size(), "%d of %d" % [_most_busy, _audio.spatial_pool_size()])
	_drop_hammer()
	return false


# Short orders first, so the first fault found is the shortest there is.
func _sweep(title: String, row: Dictionary) -> void:
	var calls: Array = row["calls"]
	var steps := int(row["steps"])
	var faults := {"within": "", "over": ""}
	var counted := {"within": 0, "over": 0}
	for length in range(1, steps + 1):
		for number in int(pow(calls.size(), length)):
			var order: Array[String] = []
			var rest := number
			for i in length:
				order.append(calls[rest % calls.size()])
				rest /= calls.size()
			if order[0] in ["wait", "small_sounds", "crowd"] or order[-1] in ["wait", "small_sounds", "crowd"]:
				continue
			var fault := _play(order, float(row["step_s"]))
			var side := "over" if _over else "within"
			counted[side] += 1
			if fault != "" and faults[side] == "":
				faults[side] = "%s: %s" % [" ".join(order), fault]
	print("%s: %d orders within the voice limits, %d over" % [title, counted["within"], counted["over"]])
	@warning_ignore("return_value_discarded")
	_t.check("%s: every warning lasts" % title, faults["within"] == "" and counted["within"] > 0, faults["within"])
	if counted["over"] > 0:
		@warning_ignore("return_value_discarded")
		_t.known_failure("%s: and with more calls of one sound than it has voices" % title, faults["over"] == "", faults["over"])


# The first fault in this order, or "".
func _play(order: Array[String], step_s: float) -> String:
	_fresh()
	var fault := ""
	for what in order:
		fault = _call(what)
		if fault == "":
			fault = _pass(step_s)
		if fault != "":
			break
	while fault == "" and not _coming.is_empty():
		fault = _pass(TICK_S)
	for one in _coming:
		var mark: Mark = one["mark"]
		if mark != null:
			mark.free()
	_coming.clear()
	return fault


func _fresh() -> void:
	_audio.clock += 20.0
	_audio.clear_sound_gap()
	for slot in _audio.spatial_slots():
		_speaker(slot).stop()
		slot["playing"] = false
	_audio.lane_hums.clear()
	_audio.cue_log.clear()
	_audio.advance_warnings(0.0)
	_over = false


func _call(what: String) -> String:
	match what:
		"lob":
			return _named(RIGHT)
		"lob_left":
			return _named(LEFT)
		"shell":
			return _marked("threat_projectile", SHELL_S)
		"tick":
			return _marked("threat_instant", MARK_S)
		"lane":
			return _marked("threat_lane", MARK_S)
		"small_sounds":
			_small(SMALL_SOUNDS)
		"crowd":
			_small(CROWD)
	return ""


func _small(sounds: Array) -> void:
	for sound: String in sounds:
		@warning_ignore("return_value_discarded")
		_audio.play_at("hit", _ball + RIGHT, 0.0, 1.0, "SFX", sound)
	_most_busy = maxi(_most_busy, _audio.spatial_slots().filter(func(slot: Dictionary) -> bool: return _speaker(slot).playing).size())


# As presentation.gd calls a mortar that draws.
func _named(off: Vector3) -> String:
	_count("lob_draw")
	if T.plant_active("--plant-two-voices"):
		_keep_one()
	var one: Dictionary = _audio.attack_warning("lob_draw", _ball + off, LOB_S, null, 1.0, 0.0, true)
	return _heard("lob_draw", one.get("handle", {}), LOB_S, null, one)


# What a limit of two voices would do: a third call stops the oldest.
func _keep_one() -> void:
	var live := _live("lob_draw")
	live.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["seq"]) < int(b["seq"]))
	for slot: Dictionary in live.slice(0, maxi(0, live.size() - 1)):
		_speaker(slot).stop()


func _live(sound: String) -> Array[Dictionary]:
	return _audio.spatial_slots().filter(func(slot: Dictionary) -> bool: return slot["sound"] == sound and _speaker(slot).playing)


static func _speaker(slot: Dictionary) -> AudioStreamPlayer3D:
	return slot["player"]


func _marked(kind: String, seconds: float) -> String:
	var mark := Mark.new(kind, _ball + RIGHT, seconds)
	root.add_child(mark)
	var sound := String(Audio.EventKinds.THREAT_ROWS[kind]["sound"])
	_count(sound)
	# The tree's own signal has asked for a warning at the end of the frame, and this whole sweep is one frame.
	_audio.warn_threat_now(mark)
	var handle := {}
	for voice in _audio.warning_voices():
		for one: Dictionary in voice["attacks"]:
			if one["id"] == mark.get_instance_id():
				handle = voice["handle"]
	return _heard(sound, handle, seconds, mark, {})


func _count(sound: String) -> void:
	_over = _over or _live(sound).size() >= int(VOICES[sound])


func _heard(sound: String, handle: Dictionary, seconds: float, mark: Node, one: Dictionary) -> String:
	var speaker: AudioStreamPlayer3D = _player(handle)
	_coming.append({"sound": sound, "handle": handle, "lands": _audio.clock + seconds, "mark": mark, "one": one, "called": _audio.clock})
	if speaker == null:
		return "the %s called at once has no voice" % sound
	if not speaker.has_meta("seq") or int(speaker.get_meta("seq")) != int(handle["seq"]):
		speaker.set_meta("seq", handle["seq"])
		speaker.set_meta("ends", _audio.clock + minf(seconds, speaker.stream.get_length() / speaker.pitch_scale))
	_coming[-1]["ends"] = float(speaker.get_meta("ends"))
	return ""


func _pass(seconds: float) -> String:
	for i in roundi(seconds / TICK_S):
		_audio.clock += TICK_S
		for slot in _audio.spatial_slots():
			var speaker: AudioStreamPlayer3D = slot["player"]
			if speaker.playing and speaker.has_meta("seq") and int(speaker.get_meta("seq")) == int(slot["seq"]) and _audio.clock >= float(speaker.get_meta("ends")):
				speaker.stop()
		for one: Dictionary in _coming.filter(func(each: Dictionary) -> bool: return _audio.clock >= float(each["lands"]) - LANDED_S):
			_coming.erase(one)
			_land(one)
		_audio.advance_warnings(TICK_S)
		var fault := _fault()
		if fault != "":
			return fault
	return ""


func _land(one: Dictionary) -> void:
	var mark: Mark = one["mark"]
	if mark == null:
		_audio.end_attack_warning(one["one"])
		return
	mark.struck = true
	mark.went_live.emit()
	mark.free()


func _fault() -> String:
	var sounding := _coming.filter(func(one: Dictionary) -> bool: return _audio.clock < float(one["ends"]))
	for one: Dictionary in sounding:
		if _player(one["handle"]) == null:
			return "the %s that lands in %.1f s was cut off %.1f s after it called" % [one["sound"], float(one["lands"]) - _audio.clock, _audio.clock - float(one["called"])]
	sounding.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["lands"]) < float(b["lands"]))
	if sounding.is_empty():
		return ""
	var first: Dictionary = sounding[0]
	for voice in _audio.warning_voices():
		if voice["handle"] == first["handle"] and (voice["back"] or voice["silent"]):
			var rival := sounding.any(func(other: Dictionary) -> bool: return other["handle"] != first["handle"] \
				and float(other["lands"]) - float(first["lands"]) <= float(MixRows.WARNINGS["keeps_place_s"]) + TICK_S)
			if not rival:
				return "the %s that lands first, in %.1f s, stands behind the others" % [first["sound"], float(first["lands"]) - _audio.clock]
	return ""


# The real machine and the real presentation, which begins to listen to it at the end of this frame.
func _drop_hammer() -> void:
	_boss = Hammer.new()
	_game.add_child(_boss)
	_boss.setup(_game.player, _game.ctx.terrain, _game, func() -> bool: return true, 1.0)
	_boss.set_physics_process(false)
	_boss.global_position = _ball + Vector3(0.0, 0.0, 12.0)


# Its recording is as long as the crouch and the leap together.
func _slam() -> void:
	_fresh()
	_boss.slam(_ball)
	var step_s := 1.0 / Engine.physics_ticks_per_second
	var age := 0.0
	var quiet_at := -1.0
	var spoke := false
	while _boss.state in [Miniboss.State.SLAM_CROUCH, Miniboss.State.SLAM_LEAP] and age < 5.0:
		_boss._physics_process(step_s)
		age += step_s
		_audio.clock += step_s
		_audio.advance_warnings(step_s)
		var sounds: bool = _audio.spatial_slots().any(func(slot: Dictionary) -> bool: return _speaker(slot).playing and _speaker(slot).stream == Audio.SfxBank.stream("warn_hammer"))
		spoke = spoke or sounds
		if spoke and not sounds and quiet_at < 0.0:
			quiet_at = age
	@warning_ignore("return_value_discarded")
	_t.check("the Drop Hammer's slam calls out", spoke and age < 5.0, "it lands after %.2f s" % age)
	@warning_ignore("return_value_discarded")
	_t.known_failure("the Drop Hammer's warning lasts until it lands", quiet_at < 0.0 or age - quiet_at <= 0.1, "quiet after %.2f s, lands after %.2f s" % [quiet_at, age])


# The player a warning was given, while it is still that warning's and sounds.
func _player(handle: Dictionary) -> AudioStreamPlayer3D:
	if handle.is_empty():
		return null
	var slot: Dictionary = _audio.spatial_slots()[int(handle["slot"])]
	var speaker := _speaker(slot)
	return speaker if int(slot["seq"]) == int(handle["seq"]) and speaker.playing else null

# smoke: fixed-fps=120
# PLANT --plant=start -> [its end is the hit]
# PLANT --plant=cancel -> [broken off it falls away within 30 ms]
# PLANT --plant=grow -> [it is heard at the throw, steps back and grows until the hit]
# PLANT --plant=short -> [it is heard to its end]
# PLANT --plant=far -> [the whistle for a far mark that the ball will miss stands 12 dB back]
# PLANT --plant=rank -> [first to land is in front]
extends SceneTree

# Rule: what will land on a place counts down to it. Its warning starts as far into the recording as the hit is near, so
# the recording ends with the hit at any tick rate. It is heard at the throw, steps back, and from there it only grows.
# The first to land is in front, two more stand back, the rest wait silently and nobody starts anew. One that is broken
# off or batted back stops at once, and what flies back at its thrower says nothing. One that the ball will miss stands
# back with distance, one that it will be in never does, and the whistle rises when the answer turns.
const Audio := preload("res://src/presentation/audio.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const LandingTimes := preload("res://src/presentation/landing_times.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const Palette := preload("res://src/core/palette.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

const SOUND := "leave_spot"
const RATES := [60, 90, 120]
const FLIGHTS := [1.9, 0.75]

var _t := T.new("leave_spot_test")
var _game
var _audio
var _ball := Vector3.ZERO
var _plant := ""
var _shared := Callable()


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--plant="):
			_plant = arg.trim_prefix("--plant=")
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_audio = _game.presentation.audio
	_audio.bake_now()
	_audio.allow_spatial_without_live_output = true
	await _frames(3)
	_game.player.body().freeze = true
	_ball = _game.player.shown_position()
	# The growth is judged for a mark the ball will be in; _far_marks() gives the game its own answer back.
	_shared = _game.ctx.mark_meets
	_game.ctx.mark_meets = Callable()
	var ticks := Engine.physics_ticks_per_second
	for hz in RATES:
		Engine.physics_ticks_per_second = hz
		for flight in FLIGHTS:
			await _lands(hz, flight)
		await _batted(hz)
		await _broken(hz)
	Engine.physics_ticks_per_second = ticks
	await _several()
	await _far_marks()
	await _throwers()
	_growth()
	quit(_t.verdict())


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _clean() -> void:
	for group in ["enemy", "enemy_shot", "telegraph", "threat"]:
		for node in get_nodes_in_group(group):
			if is_instance_valid(node):
				node.free()
	# With fixed frames the game runs ahead of the sound: what has landed may still be playing.
	for voice in _voices():
		_audio.end_attack_warning({"handle": {"slot": _audio.spatial_slots().find(voice), "seq": voice["seq"], "sound": SOUND}})
	await _frames(12)
	_audio.clear_sound_gap()
	_audio.cue_log.clear()


func _shell(gap: Vector3, flight: float) -> Node3D:
	var shell := Projectile.new()
	_game.add_child(shell)
	shell.setup(_game.player, _game.ctx.terrain, _game, func() -> bool: return true, _ball + gap + Vector3.UP * 6.0, _ball + gap * 0.4, flight, null)
	return shell


func _voices() -> Array:
	return _audio.spatial_slots().filter(func(slot): return slot["playing"] and slot["sound"] == SOUND and slot["player"].playing)


func _starts() -> int:
	return _audio.cue_log.filter(func(cue): return cue[1] == SOUND and cue[2] == "now").size()


func _lands(hz: int, flight: float) -> void:
	await _clean()
	var name := "%d Hz, %.2f s" % [hz, flight]
	var shell := _shell(Vector3(20.0, 0.0, 0.0), flight)
	await _frames(2)
	var queued: Array = _audio.warning_voices().filter(func(voice): return voice["sound"] == SOUND)
	_t.eq("%s: one shell is one voice" % name, [_voices().size(), queued.size()], [1, 1])
	if queued.size() != 1 or _voices().is_empty():
		return
	var voice: Dictionary = queued[0]
	var length: float = SfxBank.stream(SOUND).get_length()
	var left: float = float(voice["lands"]) - float(voice["started"])
	var from: float = float(voice["skipped"]) + (0.3 if _plant == "start" else 0.0)
	_t.near("%s: its end is the hit" % name, from + left, length, 0.021)
	var early: float = voice["db"] - (8.0 if _plant == "grow" else 0.0)
	var landed := [-1.0]
	shell.exploded.connect(func(_at, _radius, _hit) -> void: landed[0] = _audio.clock)
	var attack: Dictionary = MixRows.COUNTDOWNS[SOUND]["attack"]
	var stepped_s: float = attack["hold_s"] + attack["back_s"] + 2.0 / hz
	var last: float = early
	var lowest := early
	var fell := false
	var off := 0.0
	var heard := 0.0
	var gone_early := false
	for i in int(3.0 * hz):
		if landed[0] >= 0.0:
			break
		fell = fell or (_audio.clock - float(voice["started"]) > stepped_s and float(voice["db"]) < last - 0.01)
		last = voice["db"]
		lowest = minf(lowest, last)
		if _plant == "short" and _audio.clock - float(voice["started"]) > left * 0.3:
			for slot in _voices():
				slot["player"].stop()
		if voice in _audio.warning_voices():
			off = maxf(off, absf(last - MixRows.countdown_db(SOUND, _audio.clock - float(voice["started"]), left)))
			for slot in _voices():
				heard = maxf(heard, slot["player"].get_playback_position())
		elif _audio.clock < float(voice["lands"]) - 3.0 / hz:
			gone_early = true
		await physics_frame
	_t.near("%s: it lands when the warning says" % name, landed[0], float(voice["lands"]), 2.5 / hz + 0.02)
	# The recording runs in real time, the game in fixed frames: on a slow machine it is over before the game's hit.
	_t.check("%s: it is heard to its end" % name, not gone_early or heard > length - 0.1, "last heard at %.2f s of %.2f s" % [heard, length])
	var full := MixRows.countdown_db(SOUND, left, left)
	_t.check("%s: it is heard at the throw, steps back and grows until the hit" % name, early > -2.0 and lowest < early - 1.0 and full > lowest + 2.5 and last > lowest + 2.0 and off < 1.5 and not fell,
		"%.1f dB at the throw, down to %.1f, up to %.1f when last read, %.1f at the hit, at most %.1f off its curve" % [early, lowest, last, full, off])


func _batted(hz: int) -> void:
	await _clean()
	var shell := _shell(Vector3(20.0, 0.0, 0.0), 1.9)
	await _frames(int(0.5 * hz))
	_t.eq("%d Hz: before the bat it sounds" % hz, _voices().size(), 1)
	shell.bat()
	await _frames(ceili(0.08 * hz) + 2)
	_t.eq("%d Hz: batted back it stops, and the way back says nothing" % hz, [_voices().size(), _starts()], [0, 1])


func _broken(hz: int) -> void:
	await _clean()
	var ring: Node3D = Telegraph.ring(_game, _game.ctx.terrain, Threat.Type.PROJECTILE, _ball + Vector3(6.0, 0.0, 0.0), 3.0)
	ring.warn_seconds = 1.5
	await _frames(int(0.4 * hz))
	var heard := _voices()
	_t.eq("%d Hz: the mark sounds" % hz, heard.size(), 1)
	if heard.is_empty():
		return
	var player: AudioStreamPlayer3D = heard[0]["player"]
	var before := player.volume_db
	if _plant != "cancel":
		ring.free()
	await _frames(ceili(0.03 * hz) + 2)
	var fell := before - player.volume_db
	_t.check("%d Hz: broken off it falls away within 30 ms" % hz, not player.playing or fell > 15.0, "%.1f dB" % fell)
	await _frames(ceili(0.05 * hz) + 2)
	_t.eq("%d Hz: broken off it is gone" % hz, _voices().size(), 0)
	if is_instance_valid(ring):
		ring.free()


func _several() -> void:
	await _clean()
	var rings := []
	# In the order they start; the third lands first, the fifth last, and no two together.
	for seconds in [1.9, 1.4, 0.9, 2.3, 2.8]:
		var ring: Node3D = Telegraph.ring(_game, _game.ctx.terrain, Threat.Type.PROJECTILE, _ball, 3.0)
		ring.warn_seconds = seconds
		rings.append(ring)
		await _frames(4)
	var by_time := func() -> Array:
		var voices: Array = _audio.warning_voices().filter(func(voice): return voice["sound"] == SOUND)
		voices.sort_custom(func(a, b): return a["lands"] < b["lands"])
		if _plant == "rank":
			voices.reverse()
		return voices.map(func(voice): return "silent" if voice["silent"] else ("back" if voice["back"] else "front"))
	_t.eq("of five the first to land is in front, two stand back, two are silent", by_time.call(), ["front", "back", "back", "silent", "silent"])
	var started := _starts()
	rings[2].free()
	await _frames(3)
	_t.eq("when the first is gone the others move up", by_time.call(), ["front", "back", "back", "silent"])
	_t.eq("and none of them starts again", _starts(), started)
	for ring in rings:
		if is_instance_valid(ring):
			ring.free()


# The answer is the picture's (near_miss.gd will_meet); here it is given by hand, so that only the sound is judged.
func _far_marks() -> void:
	var level := func(gap_m: float, meets: bool, turns: bool, reach := 3.0) -> float:
		await _clean()
		var answer := {"meets": meets or _plant == "far"}
		_game.ctx.mark_meets = func(_mark: Node, _within_s: float, _known_s: float) -> Dictionary:
			return {"left": 1.0} if answer["meets"] else {}
		var ring: Telegraph = Telegraph.ring(_game, _game.ctx.terrain, Threat.Type.PROJECTILE, _ball + Vector3(gap_m, 0.0, 0.0), reach)
		ring.warn_seconds = 1.9
		await _frames(60)
		answer["meets"] = answer["meets"] or turns
		await _frames(40)
		var voices := _whistles()
		var heard: float = voices[0]["db"] if voices.size() == 1 else NAN
		ring.free()
		return heard
	var near: float = await level.call(20.0, true, false)
	var far: float = await level.call(60.0, true, false)
	var missed: float = await level.call(60.0, false, false)
	# The ball hangs 16 m up in this test, so its edge comes near only with a wide mark.
	var beside: float = await level.call(7.0, false, false, 12.0)
	var turned: float = await level.call(60.0, false, true)
	_game.ctx.mark_meets = _shared
	var said := func(at: Vector3, reach: float) -> Array:
		await _clean()
		var ring: Telegraph = Telegraph.ring(_game, _game.ctx.terrain, Threat.Type.PROJECTILE, at, reach)
		ring.warn_seconds = 1.9
		await _frames(60)
		var meets := _whistles().map(func(voice: Dictionary) -> bool: return voice["meets"])
		ring.free()
		return meets
	var _ok1 := _t.eq("the game's own answer: yes around the ball", await said.call(_ball, 60.0), [true])
	var _ok2 := _t.eq("the game's own answer: no for a mark far off its way", await said.call(_ball + Vector3(80.0, 0.0, 0.0), 3.0), [false])
	var _ok3 := _t.near("the whistle for a far mark that the ball will be in is as loud as for a near one", far, near, 0.1)
	var _ok4 := _t.near("the whistle for a far mark that the ball will miss stands 12 dB back", missed - near, MixRows.COUNTDOWNS[SOUND]["past"]["db"], 0.1)
	var _ok5 := _t.near("one that lands right beside the ball stays whole", beside, near, 0.1)
	var _ok6 := _t.near("it rises when the ball turns into the mark", turned, near, 0.1)


func _whistles() -> Array[Dictionary]:
	var audio: Audio = _audio
	return audio.warning_voices().filter(func(voice: Dictionary) -> bool: return voice["sound"] == SOUND)


# Every thrower in the table knows its own time.
func _throwers() -> void:
	for kind in LandingTimes.LANDS:
		if kind.begins_with("rogue"):
			continue
		await _clean()
		var enemy = _game.combat.spawn_enemy(kind, _game.ctx.terrain.drop_point(_ball.x + 30.0, _ball.z, 1.5))
		var sum := 0.0
		for field in LandingTimes.LANDS[kind]:
			var value = enemy.get(field)
			_t.check("%s has %s" % [kind, field], value is float and value > 0.0, str(value))
			sum += float(value) if value is float else 0.0
		if kind in ["bola_thrower", "line_cutter", "dispatcher"]:
			_t.near("%s: the budget counts the same time" % kind, sum, enemy.attack_lead(Vector3(30.0, 0.0, 0.0)), 0.01)


func _growth() -> void:
	for seconds: float in [2.1, 1.9, 0.75, 0.4]:
		var steps := range(101).map(func(i): return MixRows.countdown_db(SOUND, i * seconds / 100.0, seconds))
		var low := steps.find(steps.min())
		_t.check("%.2f s: one step back after the throw, then it only grows, to its full level" % seconds,
			low * seconds / 100.0 <= 0.21 and range(low).all(func(i): return steps[i] >= steps[i + 1])
			and range(low, 100).all(func(i): return steps[i] < steps[i + 1]) and is_zero_approx(steps[100]), str(steps))

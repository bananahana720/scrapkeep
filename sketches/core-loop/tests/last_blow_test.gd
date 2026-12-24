extends SceneTree

# Rule: the blow of the ball that ends a Warden's fight has a body no other blow has, once in each fight and for every
# Warden. A hard blow before the end, a phase that breaks, another enemy's fall and a Warden ended by anything else do not.
const Game := preload("res://src/game.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const T := preload("res://tests/support/t.gd")

const HARD: float = MixRows.HARD_BLOW_FORCE
const WARDENS := [1, 2, 3, 4, 5, 6]


class Guard extends Node3D:
	var boss := RefCounted.new()
	var chunks := 4
	var kind := "runner"

	func fight() -> String:
		return "posture"

	func posture() -> float:
		return 0.0

	func chunks_left() -> int:
		return chunks

	func phase_chunks_left() -> int:
		return chunks

	func judge_hit(_kind: String, _punch: float, _smash: bool, _tier: int) -> Dictionary:
		return {}


var _t := T.new("last_blow_test")
var _game
var _audio
var _enemy: Guard


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.presentation == null:
		await physics_frame
	_audio = _game.presentation.audio
	_audio.set_process(false)
	_audio.sound_ready = true
	_enemy = Guard.new()
	root.add_child(_enemy)
	_before_the_end()
	_the_end()
	_ended_otherwise()
	_after_a_hurt()
	_breaks_the_guard()
	await _every_warden()
	_enemy.free()
	_game.free()
	quit(_t.verdict())


# A Warden's fight, long after whatever was heard before.
func _fight() -> void:
	_audio.clock += 10.0
	_audio.clear_sound_gap()
	_audio.reset_room_for_tests()
	_game.ctx.events.flow_changed.emit("stage")
	_game.ctx.events.pressure_changed.emit(0.5)
	_audio.warden_took_band()
	_audio.cue_log.clear()


func _hit(kind := "ram", force := HARD) -> void:
	_game.ctx.events.enemy_struck.emit(_enemy, kind, force)


func _count(sound: String) -> int:
	return _audio.cue_log.filter(func(c): return c[1] == sound and c[2] in ["now", "spatial"]).size()


func _last() -> int:
	return _count(MixRows.LAST_BLOW["sound"])


func _before_the_end() -> void:
	var events = _game.ctx.events
	_fight()
	_t.check("fixture: it is a fight", _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	_hit()
	_t.eq("fixture: a hard blow is heard", _count("ball_blow"), 1)
	_t.eq("a hard blow in mid-fight does not have it", _last(), 0)
	events.posture_changed.emit(_enemy, 0.0, false)
	_audio.clock += 1.0
	_audio.clear_sound_gap()
	_hit()
	_enemy.chunks -= 1
	events.posture_changed.emit(_enemy, 0.0, false)
	_t.check("fixture: a phase broke", _audio.cue_log.any(func(c): return c[1] == "shatter"))
	_t.eq("a phase that breaks does not have it", _last(), 0)
	_audio.clock += 1.0
	_hit()
	events.enemy_killed.emit("runner", Vector3.ZERO, 1)
	_t.eq("another enemy's fall does not have it", _last(), 0)


func _the_end() -> void:
	var events = _game.ctx.events
	for force: float in [HARD, HARD * 0.3]:
		_fight()
		_hit("ram", force)
		events.beacon_unsealed.emit(0)
		_t.eq("a last blow of %.0f has it" % force, _last(), 1)
		for body: String in MixRows.LAST_BLOW["instead_of"]:
			_audio.play("enemy_struck", 0.0, 0.5, "SFX", body)
			_t.eq("a last blow of %.0f: it takes the place of %s" % [force, body], _count(body), 0)
		events.beacon_unsealed.emit(0)
		_t.eq("a last blow of %.0f: once in a fight" % force, _last(), 1)
		_audio.clock += 1.0
		_audio.play("enemy_struck", 0.0, 0.5, "SFX", "chunk_low")
		_t.eq("a last blow of %.0f: later blows have their own body again" % force, _count("chunk_low"), 1)


func _ended_otherwise() -> void:
	var events = _game.ctx.events
	_fight()
	_hit("arc", 4.0)
	events.beacon_unsealed.emit(0)
	_t.eq("a Warden that a shot ends does not have it", _last(), 0)
	_fight()
	_hit()
	_audio.clock += 1.0
	events.beacon_unsealed.emit(0)
	_t.eq("nor one that ends a second after the ball's blow", _last(), 0)


# The headless audio driver starts no effect voices, so a real polyphonic player stands in.
func _voices() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = AudioStreamPolyphonic.new()
	_game.add_child(player)
	player.play()
	_audio.set_voices_for_tests(player.get_stream_playback())
	return player


func _after_a_hurt() -> void:
	var player := _voices()
	for row in [["a soft last blow", HARD * 0.9, 0.5], ["a last blow told once the fight is over", HARD, 0.0]]:
		_fight()
		_audio.play("player_hit", 0.0, 1.0, "SFX", "hurt")
		_audio.clock += 0.2
		_hit("ram", row[1])
		_game.ctx.events.pressure_changed.emit(row[2])
		_game.ctx.events.beacon_unsealed.emit(0)
		_audio.play("slammed", 0.0, 1.0, "SFX", "smash_crack")
		_t.eq("fixture: %s: a fight still on" % row[0], _audio.mix_state() in MixRows.FIGHT_STATES, row[2] > 0.0)
		_t.eq("%s is heard 0.2 s after a bad hurt" % row[0], _last(), 1)
		_t.eq("%s keeps its level, and another effect steps back" % row[0], _turned_down([MixRows.LAST_BLOW["sound"], "smash_crack"]), ["smash_crack"])
	_audio.reset_room_for_tests()
	_audio.set_voices_for_tests(null)
	player.free()


# A last blow that also breaks a piece of the guard, told before the end of the fight or up to two ticks after it.
func _breaks_the_guard() -> void:
	var events = _game.ctx.events
	var player := _voices()
	_fight()
	_audio.play("posture_changed", 6.0, 1.0, "SFX", "chunk_low")
	_t.check("fixture: a low hit is sounding", _sounding("chunk_low"))
	for hz: int in [60, 90, 120]:
		for ticks: int in [-1, 0, 1, 2]:
			var told := "%d Hz, guard told %s the end" % [hz, "before" if ticks < 0 else "%d ticks after" % ticks]
			_audio.stop("chunk_low")
			_enemy.chunks = 4
			_fight()
			events.posture_changed.emit(_enemy, 0.0, false)
			_audio.cue_log.clear()
			_enemy.chunks -= 1
			_hit()
			if ticks < 0:
				events.posture_changed.emit(_enemy, 0.0, false)
			events.beacon_unsealed.emit(0)
			if ticks >= 0:
				_audio.clock += float(ticks) / hz
				events.posture_changed.emit(_enemy, 0.0, false)
			_t.check("fixture: %s: the guard broke" % told, _audio.cue_log.any(func(c): return c[1] == "shatter"))
			_t.eq("%s: the last blow is heard" % told, _last(), 1)
			_t.check("%s: no second low hit sounds with it" % told, not _sounding("chunk_low"))
	_audio.reset_room_for_tests()
	_audio.set_voices_for_tests(null)
	player.free()


func _sounding(sound: String) -> bool:
	return _audio._voices.has(sound)


func _turned_down(sounds: Array) -> Array:
	return sounds.filter(func(sound): return _audio.cue_log.any(func(c): return c[2] == "duck" and c[1] == sound))


# The real way from a stage's Warden to the end of its fight.
func _every_warden() -> void:
	var flow = _game.flow
	for stage: int in WARDENS:
		flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 3:
			await physics_frame
		_t.check("fixture: stage %d has a Warden" % stage, is_instance_valid(flow.warden) and flow.sealed)
		_fight()
		_hit()
		flow.unseal()
		_t.eq("the Warden of stage %d: its last blow has it" % stage, _last(), 1)

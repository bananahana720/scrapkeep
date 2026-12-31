extends SceneTree
# guards: src/presentation/ace_sequencer.gd follow_guard drop_now
# guards: src/presentation/audio.gd by_hard_blow

const Game := preload("res://src/game.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const WardenMusic := preload("res://src/presentation/warden_music.gd")
const FlumePressure := preload("res://src/combat/flume_pressure.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# A hard blow of the ball that takes a phase off a Warden stands alone: the band is silent and its drop comes on the
# first beat 0.6 s or more after it (warden_music.gd PHASE_RETURN). A soft blow has its drop on the next beat. The blow
# that beats the Warden leaves the break where every other end has it, and its reward is on the first beat 0.8 s or more
# after it (MixRows.HARD_BLOW). The real Game, with a stand-in for the Warden and its blows told over the game's own events.

class Guard extends Node3D:
	var chunks := 4
	var kind := "warden"

	func fight() -> String:
		return "posture"

	func posture() -> float:
		return 0.0

	func judge_hit(_kind: String, _punch: float, _smash: bool, _tier: int) -> Dictionary:
		return {}

	func chunks_left() -> int:
		return chunks

	func phase_chunks_left() -> int:
		return chunks

	func glances() -> int:
		return 0


const REWARD_FROM_S := 0.8

var t := T.new("warden_hard_blow_test")
var _game
var _audio
var _band
var _guard: Guard
var _waits: Array[float] = []
var _told: Array[float] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.player.set_frozen(true)
	_audio = _game.presentation.audio
	_audio.bake_now()
	_audio.set_process(false)
	_audio.band_returns.connect(func(in_s: float): _told.append(in_s))
	_audio.advance_music(4096)
	_guard = Guard.new()
	root.add_child(_guard)
	_game.flow.warden = _guard
	_game.events.warden_engaged.emit(1)
	_audio.advance_music(_audio.engine.bar_len() * 4)
	_band = _audio.ace
	if t.check("the recorded band plays the fight", _audio.ace_playing() and _band.mode == "warden", _band.mode):
		for ninth in 9:
			_phase(ninth, true)
		# The first piece torn off the Flume's Warden buys the player REST, and then the valve warns.
		var nearest: float = _waits.map(func(wait): return absf(FlumePressure.REST - wait)).min()
		t.check("no drop starts within 0.3 s of the Flume's next warning", _waits.size() == 9 and nearest >= 0.3, "%.2f s apart, drops after %s" % [nearest, _waits])
		_phase(3, false)
		_again()
		_last()
	_game.flow.warden = null
	if is_instance_valid(_guard):
		_guard.free()
	_game.queue_free()
	await process_frame
	quit(t.verdict())


# A fresh Warden in its stagger, and the band at a place in its bar.
func _staggered(chunks: int, into: int) -> void:
	if is_instance_valid(_guard):
		_guard.free()
	_guard = Guard.new()
	_guard.chunks = chunks
	root.add_child(_guard)
	_game.flow.warden = _guard
	_audio.advance_music(_band.grid_bar * 6)
	_tell(100.0, true)
	_audio.advance_music(_band.grid_bar)
	_audio.advance_music(_band.next_bar() - _band.clock + into)
	_audio.clock += 1.0
	_audio.cue_log.clear()
	_told.clear()


func _tell(posture: float, staggered: bool) -> void:
	_game.events.posture_changed.emit(_guard, posture, staggered)


# The ball's blow takes one piece, and the stagger ends with it.
func _blow(force: float) -> void:
	_game.events.enemy_struck.emit(_guard, "ram", force)
	_guard.chunks -= 1
	_tell(0.0, false)


func _places(kind: String) -> Array:
	return _audio.cue_log.filter(func(cue): return cue[0] == kind).map(func(cue): return int(cue[3]))


# The level of all that plays. Only a band on native players keeps effective_gain; this one is rendered.
func _sounding() -> float:
	var sum := 0.0
	for v in _band.voices + _band.fading:
		sum += v.effective_gain if _band.native_mode else v.gain * _band.level * _band.duck_level * _band.pause_level
	return sum


func _phase(ninth: int, hard: bool) -> void:
	_staggered(4, _band.grid_bar * ninth / 9)
	var blow: int = _band.clock
	var origin: int = _band.origin
	t.check("fixture: the band plays until the blow", _sounding() > 0.5, "%.2f" % _sounding())
	_blow(MixRows.HARD_BLOW_FORCE + (0.0 if hard else -1.0))
	var places := _places("warden_form")
	if not t.eq("the blow lands one drop", places.size(), 1):
		return
	var wait: int = places[0] - blow
	t.check("and tells once when it is heard", _told.size() == 1 and absf(_told[0] - float(wait) / Harmony.RATE) < 0.001, "%s for %.3f s" % [_told, float(wait) / Harmony.RATE])
	if not hard:
		t.check("a soft blow has its drop on the next beat", wait > 0 and wait <= _band.grid_beat * 1.1, "%.2f s" % (float(wait) / Harmony.RATE))
		return
	var part: int = _band.grid_bar / int(WardenMusic.PHASE_RETURN["per_bar"])
	var least := int(float(WardenMusic.PHASE_RETURN["wait_s"]) * Harmony.RATE)
	_waits.append(snappedf(float(wait) / Harmony.RATE, 0.01))
	var name := "a hard blow %d ninths into the bar" % ninth
	t.check(name + ": the drop is on the first beat after the wait", wait >= least and wait < least + part and posmod(places[0] - origin, part) == 0,
		"%.2f s, off by %d" % [float(wait) / Harmony.RATE, posmod(places[0] - origin, part)])
	_audio.advance_music(Ace.GAP_RAMP * 2)
	var loudest := 0.0
	while _band.clock < places[0] - 1024:
		loudest = maxf(loudest, _sounding())
		_audio.advance_music(512)
	t.check(name + ": silence until then", loudest == 0.0 and _band.section != "drop", "%.3f %s" % [loudest, _band.section])
	_audio.advance_music(places[0] - _band.clock + 2048)
	t.check(name + ": the drop starts whole, on its own first beat", _band.section == "drop" and _sounding() > 0.5 and _band.origin == places[0], "%s %.2f" % [_band.section, _sounding()])


# More hard blows while the band is still silent.
func _again() -> void:
	_staggered(4, _band.grid_bar / 3)
	_blow(MixRows.HARD_BLOW_FORCE)
	_audio.advance_music(int(0.3 * Harmony.RATE))
	_audio.clock += 0.3
	var place: int = _places("warden_form")[0]
	_game.events.enemy_struck.emit(_guard, "ram", MixRows.HARD_BLOW_FORCE)
	_tell(20.0, false)
	t.eq("a blow that takes no phase leaves the drop where it is", [_told.size(), _band.pending.get("section", ""), _band.pending.get("at", -1)], [1, "drop", place])
	var blow: int = _band.clock
	_tell(100.0, true)
	_blow(MixRows.HARD_BLOW_FORCE)
	var places := _places("warden_form")
	t.check("a second phase tells a new, later time", _told.size() == 2 and places.size() == 2 and places[1] > place and absf(_told[1] - float(places[1] - blow) / Harmony.RATE) < 0.001, "%s %s" % [_told, places])
	t.eq("and only its drop is left", [_band.pending.get("section", ""), _band.pending.get("at", -1)], ["drop", places[1]])


# Half a beat before a bar: the break has that bar, sooner than the wait would let it, and a beat falls shortly before the
# reward's time, so a reward that waits too short is seen.
func _last() -> void:
	_staggered(1, _band.grid_bar - _band.grid_beat / 2)
	var early: float = _band.grid_beat * 1.5 / Harmony.RATE
	t.check("fixture: a beat falls 0.5 to %.1f s after the last blow" % REWARD_FROM_S, early > 0.5 and early < REWARD_FROM_S, "%.2f s" % early)
	var bar: int = _band.next_bar()
	var origin: int = _band.origin
	var least: int = _audio.engine.clock + ceili(REWARD_FROM_S * Harmony.RATE)
	_blow(MixRows.HARD_BLOW_FORCE * 2.0)
	t.eq("the blow that beats the Warden lands no drop", _places("warden_form"), [])
	t.eq("and tells of none", _told.size(), 0)
	_game.events.beacon_unsealed.emit(1)
	_audio.advance_music(1)
	t.eq("its break has the next bar, not the wait", [_band.pending.get("section", ""), _band.pending.get("at", -1)], ["break", bar])
	var reward := _places("beacon_unsealed")
	t.check("and its reward the first beat %.1f s or more after it" % REWARD_FROM_S, reward.size() == 1 and reward[0] >= least and reward[0] < least + _band.grid_beat
		and posmod(reward[0] - origin, _band.grid_beat) == 0, "%s, wait over at %d, a beat is %d" % [reward, least, _band.grid_beat])

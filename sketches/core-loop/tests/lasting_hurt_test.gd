extends SceneTree
# guards: src/presentation/audio.gd _on_player_hit _harm_goes_on _tell_harm
# guards: src/presentation/mix_rows.gd room_db

# Rule: harm that goes on is one thing going on. A field that hurts the ball in every physics tick is heard as an even
# row of dull knocks from its start to its end, equally often at every tick rate, and never as one sound per tick. Hits
# that are hits keep their own sounds, also from the same source and also in the middle of such a harm.
const Audio := preload("res://src/presentation/audio.gd")
const CinderHeat := preload("res://src/world/cinder_heat.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")

const HARM_S := 2.0
const HP_PER_S := 8.0
const FIELD := "pocket_veil"
# Two seconds of it: the hit it starts with, and at most this many sounds after that.
const MOST_AFTER := 6
const LONGEST_PAUSE_S := 0.4
# What one 5 HP hit on 100 scrap sounds like: event, sound, pitch, level.
const ONE_HIT := [["armor_hit", "armor_shed_small", 1.0905, -10.6], ["player_hit", "hurt_little", 1.0, -3.0]]


class FakeCtx:
	extends RefCounted
	var events: Node
	var run
	var build


var _t := T.new("lasting_hurt_test")
var _events
var _run
var _audio


func _process(_delta: float) -> bool:
	_rig()
	for armour in [true, false]:
		for rate in [60, 90, 120]:
			_lasts(armour, rate, rate)
		# A slow picture: three ticks fall into one frame, and the sound clock moves by frames.
		_lasts(armour, 90, 30)
	_single()
	_apart()
	_hit_inside()
	_two_sources()
	_in_steps()
	_costs_nothing()
	_again_after_a_pause()
	_new_run()
	_audio.free()
	_events.free()
	quit(_t.verdict())
	return true


func _rig() -> void:
	_events = GameEvents.new()
	_run = RunState.new(_events)
	var ctx := FakeCtx.new()
	ctx.events = _events
	ctx.run = _run
	_audio = Audio.new()
	_audio.setup(ctx)
	_audio.bake_now()


func _fresh(armour := true) -> void:
	_run.begin(load("res://src/core/class_def.gd").new())
	_run.armor_mode = armour
	_run.grant_start_mass(100.0)
	_events.run_started.emit("sable")
	_audio.clock += 20.0
	_audio.clear_sound_gap()
	_audio.cue_log.clear()


# What has started since the last look, each as [event, sound, pitch, level].
func _heard() -> Array:
	var out: Array = _audio.cue_log.filter(func(c): return c[2] == "now" and c[0] in ["armor_hit", "player_hit", "armor_deflect"]) \
		.map(func(c): return [c[0], c[1], snappedf(c[4], 0.0001), snappedf(c[5], 0.01)])
	_audio.cue_log.clear()
	return out


func _names(cues: Array) -> Array:
	return cues.map(func(c): return c[1])


# Every start with its time, over `seconds` of harm. The clock ends where the harm ends.
func _harm(seconds: float, rate: int, frames: int, sources := [FIELD]) -> Array:
	var starts := []
	var per_frame := int(rate / float(frames))
	for tick in roundi(seconds * rate):
		if tick > 0 and tick % per_frame == 0:
			_audio.clock += 1.0 / frames
		for source in sources:
			_run.damage(HP_PER_S / rate / ChallengeDials.blow_size(), source)
		for cue in _heard():
			starts.append([_audio.clock, cue])
	return starts


func _lasts(armour: bool, rate: int, frames: int) -> void:
	_fresh(armour)
	var began: float = _audio.clock
	var starts := _harm(HARM_S, rate, frames)
	var with := "%s, %d ticks, %d frames a second" % ["armour" if armour else "bare hull", rate, frames]
	var first: Array = starts.filter(func(s): return s[0] == began).map(func(s): return s[1][1])
	_t.eq("%s: it starts as a hit" % with, first, ["armor_shed_small", "hurt_little"] if armour else ["hurt_little"])
	var after := starts.slice(first.size())
	_t.check("%s: few sounds" % with, after.size() <= MOST_AFTER, "%d after the first" % after.size())
	_t.check("%s: all of them the same one" % with, after.all(func(s): return s[1] == after[0][1] and s[1][1] == "hurt_little"), str(after))
	var pause := 0.0
	var last := began
	for start in after + [[_audio.clock]]:
		pause = maxf(pause, start[0] - last)
		last = start[0]
	_t.check("%s: heard throughout" % with, pause <= LONGEST_PAUSE_S, "longest pause %.2f s" % pause)
	_t.check("%s: louder than one little hit" % with, not after.is_empty() and after.all(func(s): return s[1][3] >= ONE_HIT[1][3] + 3.0), str(after))
	_audio.clock += 1.0
	_t.eq("%s: silent when it is over" % with, _heard(), [])


func _single() -> void:
	_fresh()
	_run.damage(5.0 / ChallengeDials.blow_size(), "chaser")
	var heard := _heard()
	_t.eq("a single hit: its sounds", _names(heard), _names(ONE_HIT))
	for i in mini(heard.size(), ONE_HIT.size()):
		_t.near("a single hit: the pitch of %s" % ONE_HIT[i][1], heard[i][2], ONE_HIT[i][2], 0.001)
		_t.near("a single hit: the level of %s" % ONE_HIT[i][1], heard[i][3], ONE_HIT[i][3], 0.01)


func _apart() -> void:
	for amount: float in [5.0, 0.5]:
		_fresh()
		_run.damage(amount / ChallengeDials.blow_size(), "chaser")
		var one := _names(_heard())
		_audio.clock += 0.5
		_run.damage(amount / ChallengeDials.blow_size(), "chaser")
		_t.eq("%.1f HP twice, half a second apart: two hits" % amount, [one, _names(_heard())], [_names(ONE_HIT), _names(ONE_HIT)])


func _hit_inside() -> void:
	_fresh()
	_harm(1.0, 90, 90)
	_audio.clear_sound_gap()
	_run.damage(5.0 / ChallengeDials.blow_size(), "chaser")
	_t.eq("a hit in the middle of it is heard as a hit", _names(_heard()), _names(ONE_HIT))
	_audio.clear_sound_gap()
	_run.damage(5.0 / ChallengeDials.blow_size(), FIELD)
	_t.eq("so is a real blow by the same source", _names(_heard()), _names(ONE_HIT))
	_audio.clear_sound_gap()
	_run.hp = 0.01
	_run.damage(HP_PER_S / 90.0 / ChallengeDials.blow_size(), FIELD)
	_t.eq("and the tick that takes the last health", _names(_heard()), ["hurt"])


func _two_sources() -> void:
	_fresh()
	var starts := _harm(HARM_S, 90, 90, [FIELD, "cut_governor"])
	var knocks := starts.filter(func(s): return s[1][1] == "hurt_little").size()
	_t.check("two at once are one row of knocks", knocks <= MOST_AFTER + 1, "%d knocks" % knocks)


# The cinder floor hurts in steps, by its own rule: every step is heard, none quieter than the one before.
func _in_steps() -> void:
	for rate in [60, 90, 120]:
		_fresh()
		var heat := CinderHeat.new()
		var steps := []
		for tick in roundi((CinderHeat.GRACE_S + HARM_S + 0.1) * rate):
			_audio.clock += 1.0 / rate
			var harm: float = heat.step(1.0 / rate, true, _run.hp)["damage"]
			if harm > 0.0:
				_run.damage(harm / ChallengeDials.blow_size(), CinderHeat.SOURCE)
				steps.append(_heard())
		_t.check("%d ticks a second: the hot floor starts as a hit" % rate, steps.size() == 4 and _names(steps[0]) == _names(ONE_HIT), str(steps))
		_t.check("%d ticks a second: every step after it is the same clear knock" % rate,
			steps.slice(1).all(func(s): return s == [["player_hit", "hurt_little", 1.0, 0.0]]), str(steps.slice(1)))


func _costs_nothing() -> void:
	_fresh()
	_run.deflect_hook = func(_source: String) -> bool: return true
	_t.eq("a field that costs nothing is told once", _harm(HARM_S, 90, 90).map(func(s): return s[1][1]), ["armor_deflect"])
	_run.deflect_hook = Callable()


func _again_after_a_pause() -> void:
	_fresh()
	_harm(0.5, 90, 90)
	_audio.clock += 0.5
	_t.eq("back in the field it starts as a hit again", _harm(0.05, 90, 90).map(func(s): return s[1][1]), _names(ONE_HIT))


func _new_run() -> void:
	_fresh()
	_harm(0.5, 90, 90)
	_events.run_started.emit("sable")
	_audio.clear_sound_gap()
	_heard()
	_run.damage(HP_PER_S / 90.0 / ChallengeDials.blow_size(), FIELD)
	_t.eq("a new run knows nothing of the last one's harm", _names(_heard()), _names(ONE_HIT))

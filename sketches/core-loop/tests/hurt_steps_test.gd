extends SceneTree

# Rule: what a blow costs the ball is heard in three steps, nothing, a little and a lot, by what the hit took and not by
# what it would have been without armour. The steps differ in shape, not only in level, and all are dull. Little ones in
# a row get quieter, the first after a pause is full, and a lot is never quieter for them.
const Game := preload("res://src/game.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")

const STEPS := ["blow_slid", "hurt_little", "hurt"]
# People's values for a blow at full speed, as a share of an ordinary hit.
const GLANCING := [0.25, 0.4]

var _t := T.new("hurt_steps_test")
var _game
var _audio
var _run
var _done := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	_audio = _game.presentation.audio
	_audio.sound_ready = true
	_run = _game.ctx.run
	_steps()
	_armour()
	_in_a_row()
	_room()
	_music()
	_heard_as_written()
	_real_blows()
	_shapes()
	_game.free()
	quit(_t.verdict())
	return true


# The sounds and levels a blow makes. `extra` is what the event says beside the full hit. Health pays what no armour did.
func _blow(amount: float, extra: Dictionary, after_s := 20.0) -> Array:
	_audio.clock += after_s
	_audio.clear_sound_gap()
	_audio.cue_log.clear()
	_game.ctx.events.player_blow.emit({"amount": amount, "lost": amount, "hull": extra.get("lost", amount), "armoured": 0.0, "source": "test", "from": Vector3.INF, "side": Vector3.INF, "by": null,
		"attack": "", "marked": false, "shove": Vector3.ZERO, "frame": Engine.get_physics_frames()}.merged(extra, true))
	_game.ctx.events.player_hit.emit(amount, "test")
	return _audio.cue_log.filter(func(c): return c[2] == "now" and c[1] in STEPS + ["armor_deflect"])


func _names(cues: Array) -> Array:
	return cues.map(func(c): return c[1])


func _steps() -> void:
	_run.armor_mode = false
	for stage in [1, LandingBook.STAGES.size()]:
		_run.stage = stage
		var full: float = DamageRule.ordinary(LandingBook.hit_share(stage))
		_t.eq("stage %d: an ordinary hit costs a lot" % stage, _names(_blow(full, {})), ["hurt"])
		_t.eq("stage %d: so does a marked one" % stage, _names(_blow(DamageRule.marked(), {"marked": true})), ["hurt"])
		for share: float in GLANCING:
			_t.eq("stage %d: %.2f of it costs a little" % [stage, share], _names(_blow(full * share, {})), ["hurt_little"])
	_run.stage = 1
	_audio.clock += 20.0
	_audio.cue_log.clear()
	_game.ctx.events.blow_glanced.emit(Vector3.INF)
	_t.eq("a blow that slides off costs nothing and is a touch", _names(_audio.cue_log.filter(func(c): return c[2] == "now")), ["blow_slid"])


# `amount` is the hit before armour, `lost` what armour and health paid, `hull` health alone.
func _armour() -> void:
	var full: float = DamageRule.ordinary(LandingBook.hit_share(1))
	_t.eq("a big hit of which little arrived costs a little", _names(_blow(full, {"lost": full * 0.3})), ["hurt_little"])
	_t.eq("health counts, not what the armour paid", _names(_blow(full, {"hull": full * 0.3, "armoured": full * 0.7})), ["hurt_little"])
	_t.eq("an ordinary hit behind armour still costs a lot", _names(_blow(full, {"lost": full, "hull": full * DamageRule.ARMOUR_SHARE})), ["hurt"])
	_run.armor_mode = true
	_run.armor_hit.emit(50.0, 0, "test")
	_t.eq("a blow the armour takes whole is only its plates", _names(_blow(full, {"hull": 0.0, "armoured": full})), [])
	_run.metrics["hull_damage"] = float(_run.metrics.get("hull_damage", 0.0)) + full * 0.5
	_t.eq("the next one through it is heard", _names(_blow(full, {})), ["hurt"])
	_run.armor_mode = false


func _in_a_row() -> void:
	var full: float = DamageRule.ordinary(LandingBook.hit_share(1))
	var little := {"lost": full * 0.3}
	var first: float = _blow(full, little)[0][5]
	var levels := []
	for i in 4:
		levels.append(snappedf(float(_blow(full, little, 1.0)[0][5]) - first, 0.1))
	_t.eq("little ones in a row get quieter down to a floor", levels, [-3.0, -6.0, -9.0, -9.0])
	var before: float = _blow(full, {}, 20.0)[0][5]
	_blow(full, little, 1.0)
	_blow(full, little, 1.0)
	_t.near("a lot among them keeps its level", _blow(full, {}, 0.2)[0][5], before, 0.01)
	_t.near("the first little one after a pause is full", _blow(full, little, 3.5)[0][5], first, 0.01)


func _room() -> void:
	var full: float = DamageRule.ordinary(LandingBook.hit_share(1))
	_audio.reset_room_for_tests()
	_blow(full, {"lost": full * 0.3})
	_t.check("small sounds step back for a little one", _audio.room_offset_of("hit_tick") < 0.0 and _audio.room_offset_of("scrap_tick") < 0.0)
	_t.check("no warning and no blow of the ball does", ["threat_tick", "threat_hum", "ball_blow", "hurt"].all(func(id): return _audio.room_offset_of(id) == 0.0))
	_audio.reset_room_for_tests()
	_audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_tick")
	_blow(full, {"lost": full * 0.3}, 0.0)
	_t.check("and it never takes the room a warning has", _audio.room_offset_of("womp") < 0.0)
	_audio.reset_room_for_tests()
	_t.eq("all three belong to the hits", STEPS.map(func(id): return MixRows.lane_of(id, id in SfxBank.DANGER_SOUNDS)), ["hits", "hits", "hits"])


# What is heard of a hit that goes through the run itself, armour, death save and all.
func _hit(amount: float) -> Array:
	_audio.clock += 20.0
	_audio.clear_sound_gap()
	_audio.cue_log.clear()
	_run.damage(amount, "test")
	return _names(_audio.cue_log.filter(func(c): return c[2] == "now" and (c[1] in STEPS or c[1].begins_with("armor_shed"))))


func _real_blows() -> void:
	var full: float = DamageRule.ordinary(LandingBook.hit_share(1))
	var hooks := {}
	for hook in ["ward_hook", "deflect_hook", "brace_hook", "defend_hook", "ride_hook", "death_save_hook"]:
		hooks[hook] = _run.get(hook)
		_run.set(hook, Callable())
	_run.one_shot_guard = false
	_run.stage = 1
	_run.mitigation = 0.0
	# `share` is what the armour pays, as long as its mass lasts.
	var stand := func(armour: bool, hp: float, share := 0.0) -> void:
		_run.armor_mode = armour
		_run.armour_share = share
		_run.mass = 1000.0
		_run.hp = hp
		_run.death_save_spent = false
	stand.call(true, _run.max_hp, 1.0)
	var hp: float = _run.hp
	var heard := _hit(full)
	_t.check("a real hit the armour pays whole is only its plates", _run.hp == hp and heard.size() == 1 and heard[0].begins_with("armor_shed"), str(heard))
	for paid: Array in [[0.7, "hurt_little"], [0.4, "hurt"]]:
		stand.call(true, _run.max_hp, paid[0])
		heard = _hit(full)
		_t.check("one of which it pays %.1f sounds by the health that went" % paid[0], paid[1] in heard and is_equal_approx(_run.max_hp - _run.hp, full * (1.0 - paid[0])), "%s, %s went" % [heard, _run.max_hp - _run.hp])
	for armour in [false, true]:
		var with := "with armour" if armour else "without armour"
		stand.call(armour, _run.max_hp)
		_t.eq("%s: a small hit is a little" % with, _hit(full * 0.3), ["hurt_little"])
		stand.call(armour, full * 0.2)
		_run.death_save_hook = func() -> float: return 40.0
		_t.eq("%s: the last little health is a lot when a death save gives new ones" % with, _hit(full), ["hurt"])
		_t.eq("%s: it did catch the blow" % with, _run.hp, 40.0)
		_t.eq("%s: the small hit after it is a little" % with, _hit(full * 0.3), ["hurt_little"])
		_run.death_save_hook = Callable()
	for armour in [false, true]:
		stand.call(armour, full * 0.2)
		_t.eq("%s: the last little health is a lot" % ("with armour" if armour else "without armour"), _hit(full), ["hurt"])
	stand.call(false, _run.max_hp)
	for hook in hooks:
		_run.set(hook, hooks[hook])


# How far the music's lows are down after a blow, once its hole is open.
func _kick_after(blow: Callable) -> float:
	_audio.music_dsp.step_moments(10.0)
	blow.call()
	_audio.music_dsp.step_moments(MixRows.FIGHT_MIXES["room"]["hurt_kick"]["in_s"])
	return _audio.music_dsp.snapshot()["kick_db"]


# A sound with a place in the world is never louder than its player's `max_db`, whatever its row says.
func _heard_as_written() -> void:
	var player := AudioStreamPlayer3D.new()
	for id: String in STEPS:
		_t.check("%s is as loud as its row says" % id, SfxBank.trim_db(id) <= player.max_db, "%.1f dB, at most %.1f" % [SfxBank.trim_db(id), player.max_db])
	player.free()


func _music() -> void:
	var full: float = DamageRule.ordinary(LandingBook.hit_share(1))
	var own: Dictionary = MixRows.FIGHT_MIXES["room"]["kick"]
	var kick: Dictionary = MixRows.FIGHT_MIXES["room"]["hurt_kick"]
	var gap: float = kick["gap_s"]
	var dsp = _audio.music_dsp
	var hole := func() -> Array:
		var at: Dictionary = dsp.snapshot()
		return [at["kick_hz"], snappedf(at["kick_db"], 0.01)]
	_t.near("a lot opens the music", _kick_after(func(): _blow(full, {})), kick["db"], 0.01)
	_t.eq("up into the tune, where the hurt lies", hole.call(), [900.0, -4.5])
	_t.eq("not again within %.1f s" % gap, _kick_after(func(): _blow(full, {}, gap - 0.1)), 0.0)
	_t.near("and again after them, counted from the one that did", _kick_after(func(): _blow(full, {}, 0.2)), kick["db"], 0.01)
	dsp.step_moments(0.08)
	_t.near("it holds for the body of the blow", dsp.snapshot()["kick_db"], kick["db"], 0.01)
	dsp.step_moments(0.1)
	var closing: Array = hole.call()
	var cut: bool = dsp.kick(own)
	_t.check("a blow of the player's own does not cut it short", not cut and closing[1] < -3.0 and hole.call() == closing, "%s, %s" % [closing, hole.call()])
	dsp.step_moments(0.3)
	_t.near("the music is whole again before the next can come", dsp.snapshot()["kick_db"], 0.0, 0.01)
	dsp.step_moments(10.0)
	_audio.clock += 20.0
	_blow(full, {})
	var course := [dsp.snapshot()["kick_db"]]
	for step_s: float in [0.015, 0.015, 0.08, 0.2, 0.2]:
		dsp.step_moments(step_s)
		course.append(dsp.snapshot()["kick_db"])
	_t.eq("the music goes back softly and comes back slowly", course.map(func(db): return snappedf(db, 0.01)), [0.0, -2.25, -4.5, -4.5, -2.25, 0.0])
	_audio.clock += 20.0
	dsp.step_moments(10.0)
	_blow(full, {})
	dsp.step_moments(0.22)
	_t.check("a blow of the player's own %.2f s after it does not take over" % 0.22, not dsp.kick(own) and hole.call()[0] == 900.0, str(hole.call()))
	dsp.step_moments(0.04)
	_t.check("one %.2f s after it, when it is less than half as deep as its own, does" % 0.26, dsp.kick(own) and hole.call() == [300.0, -6.0], str(hole.call()))
	_t.check("and blows in a row get theirs", gap <= 0.6, str(gap))
	dsp.step_moments(10.0)
	_game.ctx.events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	_t.eq("a blow of the player's own stays under the tune", hole.call(), [300.0, -6.0])
	dsp.step_moments(0.05)
	_blow(full, {})
	dsp.step_moments(kick["in_s"])
	_t.eq("being hurt right after it still opens the wider one", hole.call(), [900.0, -4.5])
	_t.eq("a little never does", _kick_after(func(): _blow(full, {"lost": full * 0.3})), 0.0)
	_audio.clock += 20.0
	_t.eq("nor does one that slides off", _kick_after(func(): _game.ctx.events.blow_glanced.emit(Vector3.INF)), 0.0)


# Energy shares of a sound: below `hz`.
func _below(buf: PackedFloat32Array, hz: float) -> float:
	var step := TAU * hz / Harmony.RATE
	var keep := step / (step + 1.0)
	var low := [0.0, 0.0, 0.0]
	var under := 0.0
	var all := 0.0
	for x in buf:
		var v := x
		for i in 3:
			low[i] += keep * (v - low[i])
			v = low[i]
		under += v * v
		all += x * x
	return under / maxf(all, 1e-9)


# Seconds in which a sound is within 20 dB of its strongest 5 ms.
func _length(buf: PackedFloat32Array) -> float:
	var block := int(0.005 * Harmony.RATE)
	var loud := []
	for at in range(0, buf.size() - block + 1, block):
		var sum := 0.0
		for i in block:
			sum += buf[at + i] * buf[at + i]
		loud.append(sum)
	var top: float = loud.max()
	var over := range(loud.size()).filter(func(i): return loud[i] > top * 0.01)
	return (over[-1] - over[0] + 1) * 0.005


func _shapes() -> void:
	var bufs := STEPS.map(func(id): return SfxBank.samples(id))
	var lengths := bufs.map(_length)
	_t.check("each step is at least twice as long as the one before", lengths[1] >= 2.0 * lengths[0] and lengths[2] >= 2.0 * lengths[1], str(lengths))
	var lows := bufs.map(func(b): return _below(b, 150.0))
	_t.check("only a lot has weight, a little has none", lows[2] > 10.0 * lows[1] and lows[1] < 0.02, str(lows))
	var dull := bufs.map(func(b): return _below(b, 1800.0))
	_t.check("none is bright", dull.all(func(share): return share > 0.7), str(dull))
	_t.check("the check hears a bright one", _below(SfxBank.samples("armor_deflect"), 1800.0) < 0.5, str(_below(SfxBank.samples("armor_deflect"), 1800.0)))

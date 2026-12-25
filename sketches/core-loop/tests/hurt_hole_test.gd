# PLANT --plant=late -> [opens on every one of its buses with the blow]
# PLANT --plant=stuck -> [is whole again after its time]
# PLANT --plant=everywhere -> [leaves the warnings' lane alone]
# PLANT --plant=pumps -> [does not open it again]
# PLANT --plant=kept -> [ends it]
# PLANT --plant=jumps -> [without a jump]
extends SceneTree

# Rule: a bad hurt makes everything beside it dull and low for a moment. It opens with the blow, comes back by itself, never
# touches a warning, a hit of the ball or a stinger, and opens at most once per gap, also under harm that goes on. Nothing
# may leave it open: not the end of a run, not a pause, not another park. Each of them starts the way back at once, and
# none jumps there: a filter that jumps open clicks.
const Game := preload("res://src/game.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const HurtHole := preload("res://src/presentation/hurt_hole.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const T := preload("res://tests/support/t.gd")

const WHOLE_BUSES := ["SfxWarn", "SfxHits", "StingerMusic", "SFX", "UI", "Master"]


class Late extends HurtHole:
	func open(row: Dictionary) -> bool:
		var opened := super(row)
		_set_share(0.0)
		return opened


class Stuck extends HurtHole:
	func step(_delta: float) -> void:
		pass


class Everywhere extends HurtHole:
	func setup() -> void:
		super()
		_filters.append(_effect(AudioServer.get_bus_index("SfxWarn"), FILTER, func(): return AudioEffectLowPassFilter.new()))
		_levels.append(_effect(AudioServer.get_bus_index("SfxWarn"), LEVEL, func(): return AudioEffectAmplify.new()))


class Pumps extends HurtHole:
	func open(row: Dictionary) -> bool:
		_age = INF
		return super(row)


class Kept extends HurtHole:
	func close() -> void:
		pass


class Jumps extends HurtHole:
	func close() -> void:
		reset()


const FAULTS := {"late": Late, "stuck": Stuck, "everywhere": Everywhere, "pumps": Pumps, "kept": Kept, "jumps": Jumps}

var _t := T.new("hurt_hole_test")
var _game
var _audio
var _row: Dictionary = MixRows.FIGHT_MIXES["room"]["hurt_hole"]
var _full := 0.0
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
	for fault: String in FAULTS:
		if "--plant=" + fault in OS.get_cmdline_user_args():
			_audio.hurt_hole = FAULTS[fault].new()
			_audio.hurt_hole.setup()
	_opens()
	_comes_back()
	_in_a_row()
	_goes_on()
	_ends()
	_game.free()
	quit(_t.verdict())
	return true


func _blow(cost: float) -> void:
	_audio.clear_sound_gap()
	_game.ctx.events.player_blow.emit({"amount": _full, "lost": cost, "hull": cost, "armoured": 0.0, "source": "test", "from": Vector3.INF, "side": Vector3.INF, "by": null,
		"attack": "", "marked": false, "shove": Vector3.ZERO, "frame": Engine.get_physics_frames()})
	_game.ctx.events.player_hit.emit(_full, "test")


# A new hole, whatever the last case left.
func _fresh() -> void:
	_audio.hurt_hole.step(100.0)
	_game.ctx.run.armor_mode = false
	_full = DamageRule.ordinary(LandingBook.hit_share(int(_game.ctx.run.stage)))
	_audio.clock += 20.0


# How far it is open, 1 for wholly, or -1 when its buses do not agree.
func _share() -> float:
	var shares: Array = _audio.hurt_hole.snapshot().map(func(at): return snappedf(at[1] / float(_row["db"]), 0.001))
	var pitches: Array = _audio.hurt_hole.snapshot().map(func(at): return snappedf(log(at[0] / HurtHole.OPEN_HZ) / log(float(_row["hz"]) / HurtHole.OPEN_HZ), 0.001))
	return shares[0] if (shares + pitches).all(func(share): return is_equal_approx(share, shares[0])) else -1.0


# All that is set on the buses that must stay whole.
func _whole_buses() -> Array:
	var out := []
	for name: String in WHOLE_BUSES:
		var bus := AudioServer.get_bus_index(name)
		out.append([name, AudioServer.get_bus_volume_db(bus)])
		for i in AudioServer.get_bus_effect_count(bus):
			var effect := AudioServer.get_bus_effect(bus, i)
			out.append([effect.resource_name, AudioServer.is_bus_effect_enabled(bus, i), effect.get("cutoff_hz"), effect.get("gain"), effect.get("volume_db")])
	return out


func _opens() -> void:
	_fresh()
	var before := _whole_buses()
	_t.eq("at rest nothing is dull or low", _share(), 0.0)
	_blow(_full)
	_t.eq("a bad hurt opens on every one of its buses with the blow", [_audio.hurt_hole.snapshot().size() >= HurtHole.buses().size(), _share()], [true, 1.0])
	_t.check("it leaves the warnings' lane alone, and the ball's hits and the stingers", _whole_buses() == before and not str(before).contains(HurtHole.FILTER), str(_whole_buses()))
	_t.check("no lane that carries a warning is one of its buses", not HurtHole.buses().any(func(bus): return bus in WHOLE_BUSES))
	_fresh()
	_blow(_full * 0.3)
	_t.eq("being hurt a little opens none", _share(), 0.0)
	_game.ctx.events.blow_glanced.emit(Vector3.INF)
	_t.eq("nor does a blow that slides off", _share(), 0.0)


func _comes_back() -> void:
	var hold := float(_row["hold_s"])
	var back := float(_row["back_s"])
	for rate in [60, 90, 120]:
		_fresh()
		_blow(_full)
		var at := {}
		for i in rate:
			_audio.hurt_hole.step(1.0 / rate)
			at[i + 1] = _share()
		_t.eq("%d pictures a second: it holds" % rate, at[floori(hold * rate)], 1.0)
		_t.near("%d pictures a second: it is half back half way" % rate, at[roundi((hold + back * 0.5) * rate)], 0.5, 0.03)
		_t.eq("%d pictures a second: it is whole again after its time" % rate, at[ceili((hold + back) * rate) + 1], 0.0)


func _in_a_row() -> void:
	_fresh()
	_blow(_full)
	_audio.hurt_hole.step(0.5)
	var closing := _share()
	_blow(_full)
	_t.check("a second one inside the gap does not open it again", closing < 1.0 and _share() == closing, "%s, %s" % [closing, _share()])
	_audio.hurt_hole.step(float(_row["gap_s"]) - 0.5 + 0.001)
	_blow(_full)
	_t.eq("one after the gap does", _share(), 1.0)
	_t.check("the gap is at least 0.6 s and no shorter than the hole", float(_row["gap_s"]) >= maxf(0.6, float(_row["hold_s"]) + float(_row["back_s"])))


# Three seconds of harm in every physics tick: how often the hole opens.
func _openings(rate: int, cost: float) -> int:
	_fresh()
	var count := 0
	var last := 0.0
	for i in rate * 3:
		_audio.clock += 1.0 / rate
		_audio.hurt_hole.step(1.0 / rate)
		last = _share()
		if cost < 1.0:
			_game.ctx.events.player_blow.emit({"amount": cost, "lost": cost, "hull": cost, "armoured": 0.0, "source": "field", "from": Vector3.INF, "side": Vector3.INF, "by": null,
				"attack": "", "marked": false, "shove": Vector3.ZERO, "frame": i})
			_game.ctx.events.player_hit.emit(cost, "field")
		else:
			_blow(cost)
		count += int(_share() > last)
	return count


func _goes_on() -> void:
	var most := ceili(3.0 / float(_row["gap_s"]))
	for rate in [60, 90, 120]:
		_t.eq("%d ticks a second: a field that drains opens none" % rate, _openings(rate, 0.05), 0)
		var count := _openings(rate, _full)
		_t.check("%d ticks a second: bad hurts in every tick open it once per gap, and one does not open it again" % rate, count >= 2 and count <= most, "%d in 3 s, at most %d" % [count, most])


func _ends() -> void:
	var ways := {
		"a menu": func(): _game.ctx.events.flow_changed.emit("camp"),
		"a pause": func():
			paused = true
			_audio._process(0.0),
		# These two change the run, so they come last.
		"another park": func(): _game.ctx.events.stage_entered.emit(2, false),
		"the end of a run": func(): _game.ctx.events.run_ended.emit(false),
	}
	for way: String in ways:
		_fresh()
		_blow(_full)
		var last := _share()
		_t.eq("%s finds it open" % way, last, 1.0)
		ways[way].call()
		var back := float(_row["back_s"])
		var largest := absf(last - _share())
		var half := -1.0
		for i in ceili(back * 60.0) + 1:
			if paused:
				_audio._process(1.0 / 60.0)
			else:
				_audio.hurt_hole.step(1.0 / 60.0)
			largest = maxf(largest, absf(last - _share()))
			last = _share()
			if i + 1 == roundi(back * 30.0):
				half = last
		paused = false
		_t.check("%s ends it: half back after half the way, then whole" % way, absf(half - 0.5) < 0.05 and last == 0.0, "%s, %s" % [half, last])
		_t.check("%s ends it without a jump" % way, largest <= 1.5 / 60.0 / back, str(largest))
	_fresh()

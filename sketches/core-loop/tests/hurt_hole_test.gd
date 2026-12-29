# PLANT --plant=late -> [a bad hurt opens on every one of its buses with the blow]
# PLANT --plant=stuck -> [60 pictures a second: it is whole again after its time], [90 pictures a second: it is whole again after its time], [120 pictures a second: it is whole again after its time]
# PLANT --plant=everywhere -> [it leaves the warnings' lane alone, and the ball's hits and the stingers]
# PLANT --plant=pumps -> [a second one inside the gap does not open it again]
# PLANT --plant=kept -> [a pause ends it: half back after half the way, then whole], [a menu ends it: half back after half the way, then whole]
# PLANT --plant=jumps -> [a pause ends it without a jump], [a menu ends it without a jump]
# PLANT --plant=twice -> [a small effect loses what its room takes and no more]
# PLANT --plant=shots_twice -> [what a shot hits loses what the hole takes and no more, the ball's own hit what its room takes (the shot first)]
# PLANT --plant=sent_back -> [the creak of a line about to part comes out in the warnings' lane, whole right after a bad hurt], [the pump's rising flood comes out in the warnings' lane, whole right after a bad hurt]
# PLANT --plant=all_warn -> [round 1, the first call of the gate's count warns of nothing and stays among the small effects], [the same water once it carries the ball warns of nothing and stays among the small effects]
# PLANT --plant=dies_open -> [dying in the middle of it starts the way back at once, without a jump]
# PLANT --plant=song_cuts -> [another song in the middle of it (an event) neither cuts it short nor keeps it open], [another song in the middle of it (the Warden's fight) neither cuts it short nor keeps it open]
extends SceneTree

# Rule: a bad hurt makes everything beside it dull and low for a moment. It opens with the blow, comes back by itself, never
# touches a warning, a hit of the ball or a stinger, and opens at most once per gap, also under harm that goes on. Nothing
# may leave it open: not the end of a run, not a pause, not another park. Each of them starts the way back at once, and
# none jumps there: a filter that jumps open clicks. Another song in the middle of it changes nothing about it.
# Each effect is lowered once: the small ones by the hurt's room, a shot's by the hole.
# A sound that is harmless elsewhere and here tells of harm to come is a warning, so the hole and the room leave it whole.
const Game := preload("res://src/game.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const HurtHole := preload("res://src/presentation/hurt_hole.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Intent := preload("res://src/movement/intent.gd")
const Pump := preload("res://src/presentation/flume_pump.gd")
const Swing := preload("res://src/combat/flume_swing.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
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
		_depths.append("db")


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


# The small effects go down here too, on top of what their room takes.
class Twice extends HurtHole:
	func setup() -> void:
		super()
		_depths.fill("db")


# Another song sets the buses anew.
class SongCuts extends HurtHole:
	var audio
	var _songs := -1

	func step(delta: float) -> void:
		super(delta)
		var songs: int = audio.cue_log.filter(func(cue): return cue[0] in SONGS).size() if audio != null else -1
		if _songs >= 0 and songs > _songs:
			reset()
		_songs = songs


# A line about to part, as the pump's view sees it.
class Parting extends Swing:
	func parting() -> float:
		return 0.4


# The machines as they were: their warnings played as any other sound of theirs.
class SentBackPump extends Pump:
	func _warn(sound_id: String, at: Vector3, pitch: float, volume_db: float) -> void:
		_play(sound_id, at, pitch, volume_db)


class SentBackWinch extends Winch:
	func _warn(sound_id: String, at: Vector3, pitch: float, db: float) -> void:
		_play(sound_id, at, pitch, db)


# The machines when the sound's name decides and not its use.
class AllWarnPump extends Pump:
	func _play(sound_id: String, at: Vector3, pitch := 1.0, volume_db := 3.0) -> void:
		_warn(sound_id, at, pitch, volume_db)


class AllWarnWinch extends Winch:
	func _play(sound_id: String, at: Vector3, pitch := 1.0, db := 3.0) -> void:
		_warn(sound_id, at, pitch, db)


# What the log says when the band changes its song.
const SONGS := ["tune_moment", "warden_engaged"]
const FAULTS := {"twice": Twice, "dies_open": Kept, "song_cuts": SongCuts, "late": Late, "stuck": Stuck, "everywhere": Everywhere, "pumps": Pumps, "kept": Kept, "jumps": Jumps}

var _t := T.new("hurt_hole_test")
var _game
var _audio
var _row: Dictionary = MixRows.FIGHT_MIXES["room"]["hurt_hole"]
var _full := 0.0
var _done := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	_audio = _game.presentation.audio
	_audio.sound_ready = true
	for fault: String in FAULTS:
		if _planted(fault):
			_audio.hurt_hole = FAULTS[fault].new()
			if fault == "song_cuts":
				_audio.hurt_hole.audio = _audio
			_audio.hurt_hole.setup()
	_opens()
	_comes_back()
	_in_a_row()
	_goes_on()
	_each_once()
	_ends()
	_in_the_game.call_deferred()
	return false


func _planted(fault: String) -> bool:
	return "--plant=" + fault in OS.get_cmdline_user_args()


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
	var shares: Array = _lowered().map(func(db): return snappedf(db / float(_row["db"]), 0.001))
	var pitches: Array = _audio.hurt_hole.snapshot().map(func(at): return snappedf(log(at[0] / HurtHole.OPEN_HZ) / log(float(_row["hz"]) / HurtHole.OPEN_HZ), 0.001))
	return shares[0] if (shares + pitches).all(func(share): return is_equal_approx(share, shares[0])) else -1.0


# How far the hole lowers each bus that it lowers at all.
func _lowered() -> Array:
	return range(HurtHole.buses().size()).filter(func(i): return HurtHole.buses()[i] != MixRows.REST_BUS).map(func(i): return _audio.hurt_hole.snapshot()[i][1])


# What a bad hurt takes from this sound in all: its room and the hole.
func _taken(sound: String, bus: String) -> float:
	return _audio.room_offset_of(sound) + _audio.hurt_hole.snapshot()[HurtHole.buses().find(bus)][1]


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


func _each_once() -> void:
	_fresh()
	_blow(_full)
	_t.near("a small effect loses what its room takes and no more", _taken("scrap_tick", MixRows.REST_BUS), float(MixRows.MAKE_ROOM["hurt"]["db"]), 0.001)
	_audio.reset_room_for_tests()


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
		var rate := float(Engine.physics_ticks_per_second)
		var largest := absf(last - _share())
		var half := -1.0
		for i in ceili(back * rate) + 1:
			if paused:
				_audio._process(1.0 / rate)
			else:
				_audio.hurt_hole.step(1.0 / rate)
			largest = maxf(largest, absf(last - _share()))
			last = _share()
			if i + 1 == roundi(back * rate * 0.5):
				half = last
		paused = false
		_t.check("%s ends it: half back after half the way, then whole" % way, absf(half - 0.5) < 0.05 and last == 0.0, "%s, %s" % [half, last])
		_t.check("%s ends it without a jump" % way, largest <= 1.5 / rate / back, str(largest))
	_fresh()


# The rest needs the game itself: its machines, its songs and its death.
func _in_the_game() -> void:
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(1)
	await _frames(3)
	_audio.allow_spatial_without_live_output = true
	_same_sound_twice()
	_gate_count()
	await _another_song()
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(8)
	_pump_cues()
	await _death()
	_game.free()
	await process_frame
	quit(_t.verdict())


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


# The bus and the level of what `play` starts right after a bad hurt, and how far the hurt turns it down.
func _heard(sound: String, play: Callable) -> Dictionary:
	_fresh()
	_blow(_full)
	_silence()
	play.call()
	for slot in _audio.spatial_slots():
		if slot["playing"] and slot["sound"] == sound:
			return {"bus": String(slot["player"].bus), "down": snappedf(slot["player"].volume_db - slot["base_db"], 0.001)}
	return {}


# Armour gives way to a shot and to the ball with the same sound, and both still sound when the hurt comes. Each goes by who made it, not by who came last.
func _same_sound_twice() -> void:
	for shot_first: bool in [true, false]:
		_fresh()
		_audio.reset_room_for_tests()
		_silence()
		for shot: bool in [shot_first, not shot_first]:
			_audio.clear_sound_gap()
			_audio.play_at("enemy_struck", _game.player.shown_position(), 0.0, 1.0, "SFX", "armor_gives", -1, shot)
		var slots: Array = _audio.spatial_slots().filter(func(slot): return slot["playing"] and slot["sound"] == "armor_gives")
		if _planted("shots_twice"):
			for slot in slots:
				slot["lane"] = "hits" if shot_first else "shots"
		_blow(_full)
		var lost := {}
		for slot in slots:
			var at: int = HurtHole.buses().find(String(slot["player"].bus))
			lost[String(slot["player"].bus)] = snappedf(slot["player"].volume_db - slot["base_db"] + (_audio.hurt_hole.snapshot()[at][1] if at >= 0 else 0.0), 0.001)
		_t.eq("what a shot hits loses what the hole takes and no more, the ball's own hit what its room takes (%s first)" % ("the shot" if shot_first else "the ball"),
			lost, {MixRows.LANES["shots"]["bus"]: float(_row["db"]), MixRows.LANES["hits"]["bus"]: float(MixRows.MAKE_ROOM["hurt"]["db"])})
	_audio.reset_room_for_tests()


func _silence() -> void:
	for slot in _audio.spatial_slots():
		slot["player"].stop()
		slot["playing"] = false
		slot["sound"] = ""


func _warns(name: String, sound: String, play: Callable) -> void:
	_t.eq("%s comes out in the warnings' lane, whole right after a bad hurt" % name, _heard(sound, play), {"bus": MixRows.LANES["warn"]["bus"], "down": 0.0})


func _is_small(name: String, sound: String, play: Callable) -> void:
	_t.eq("%s warns of nothing and stays among the small effects" % name, _heard(sound, play).get("bus", "not played"), MixRows.REST_BUS)


# The gate counts to the wave that breaks from it. In the first round that wave hurts nobody.
func _gate_count() -> void:
	var w = _game.flow.warden
	var driver = w.mount_driver
	var view: Winch = SentBackWinch.new() if _planted("sent_back") else (AllWarnWinch.new() if _planted("all_warn") else Winch.new())
	w.add_child(view)
	view.build(w)
	driver.bind_winch(view)
	var count = driver.count
	for round_no: int in [1, 2, 3]:
		count.phase = round_no
		for beat: Array in [["first", 0.1, "quick_sync_horn"], ["second", 1.1, "sluice_gush_roar"], ["third", 2.1, "sluice_gush_roar"]]:
			count.time = -1.0
			view.pose(w, driver, 0.0)
			count.time = beat[1]
			var name := "round %d, the %s call of the gate's count" % [round_no, beat[0]]
			var play := func(): view.pose(w, driver, 0.0)
			if round_no == 1:
				_is_small(name, beat[2], play)
			else:
				_warns(name, beat[2], play)
	count.phase = 1
	count.time = 0.0


# The pump's line creaks before it throws the ball off, and its flood is heard before it is there.
func _pump_cues() -> void:
	var w = _game.flow.warden
	var driver = w.mount_driver
	var view: Pump = SentBackPump.new() if _planted("sent_back") else (AllWarnPump.new() if _planted("all_warn") else Pump.new())
	w.add_child(view)
	view.build(w)
	driver.bind_pump(view)
	_warns("the pump's rising flood", "sluice_gush_roar", func(): view.cue("rise", driver))
	_is_small("the same water once it carries the ball", "sluice_gush_roar", func(): view.cue("ride", driver))
	driver.swing = Parting.new()
	_warns("the creak of a line about to part", "guard_creak", func(): view.pose(w, driver))
	driver.swing = Swing.new()


# Follows it picture by picture: the largest step beyond what the time explains, and when it was whole.
func _follow(seconds: float) -> Dictionary:
	var last := _share()
	var beyond := 0.0
	var whole_s := INF
	var gone := 0.0
	var before := 0.0
	while gone < seconds:
		await process_frame
		var delta: float = root.get_process_delta_time() / maxf(Engine.time_scale, 0.05)
		gone += delta
		var share := _share()
		beyond = maxf(beyond, absf(share - last) - maxf(delta, before) / float(_row["back_s"]))
		before = delta
		last = share
		if share == 0.0 and is_inf(whole_s):
			whole_s = gone
	return {"beyond": beyond, "whole_s": whole_s, "last": last}


func _another_song() -> void:
	_audio.bake_now()
	for i in 300:
		if _audio.ace_playing():
			break
		await process_frame
	if not _t.check("the park's own song plays", _audio.ace_playing()):
		return
	var ways := {
		"an event": func(): _game.ctx.events.event_started.emit("flood"),
		"the Warden's fight": func(): _game.ctx.events.warden_engaged.emit(1),
	}
	for way: String in ways:
		_fresh()
		await _frames(2)
		_audio.reset_cue_log()
		_blow(_full)
		await _follow(0.12)
		var open := _share()
		ways[way].call()
		var seen := await _follow(1.5)
		var told: Array = _audio.cue_log.filter(func(cue): return cue[0] in SONGS).map(func(cue): return cue.slice(0, 3))
		_t.check("%s brings another song while it is open" % way, open == 1.0 and not told.is_empty(), "%s, %s" % [open, told])
		_t.check("another song in the middle of it (%s) neither cuts it short nor keeps it open" % way,
			seen["beyond"] <= 0.02 and seen["last"] == 0.0 and seen["whole_s"] >= float(_row["hold_s"]) + float(_row["back_s"]) - 0.12 - 0.1, str(seen))


func _death() -> void:
	var run = _game.ctx.run
	_fresh()
	run.hp = run.max_hp
	await _frames(2)
	run.damage(_full, "test")
	await _follow(0.12)
	_t.check("a real bad hurt opens it and the ball lives", _share() == 1.0 and run.hp > 0.0, "%s, %s" % [_share(), run.hp])
	run.damage(run.hp + 1.0, "test")
	_t.check("the next one takes the last health", run.hp <= 0.0, str(run.hp))
	var seen := await _follow(1.5)
	_t.check("dying in the middle of it starts the way back at once, without a jump", seen["beyond"] <= 0.02 and seen["last"] == 0.0 and seen["whole_s"] <= float(_row["back_s"]) + 0.1, str(seen))

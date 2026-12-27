extends SceneTree

# Rule: a small sound that comes dozens of times is never the same one twice in a row, and grows quieter or lets one stand
# for several (mix_rows.gd AGAIN). The first after a pause is whole, every shot is heard, and warnings, being hurt and the
# ball's own blows are never touched. On the open road the small effects step back while the ball's own weapon fires.
const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const SHOT_EVERY_S := 0.2
# What the listener's tester calls the same sound again, and how often in ten seconds it bears it.
const SAME_ST := 0.25
const SAME_DB := 1.0
const SAME_MOST := 12

var _t := T.new("again_test")
var _game
var _audio
var _done := false


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _process(_delta: float) -> bool:
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	_audio = _game.presentation.audio
	_audio.sound_ready = true
	_rows()
	_game.ctx.events.flow_changed.emit("stage")
	_t.eq("the open road", _audio.mix_state(), "roam")
	var runs := RATES.map(_gun)
	_t.check("the same at every frame rate", runs.all(func(run): return run == runs[0]), str(runs.map(func(run): return run.size())))
	_answers()
	_own_blows()
	_warnings()
	_lane()
	_game.ctx.events.pressure_changed.emit(0.5)
	_t.check("the pressure makes it a fight", _audio.mix_state() in MixRows.FIGHT_STATES, _audio.mix_state())
	_in_a_fight()
	_game.free()
	quit(_t.verdict())
	return true


func _rows() -> void:
	var names: Array = MixRows.AGAIN.keys()
	_t.eq("no warning and no hurt has a row", names.filter(_warns_or_hurts), [])
	_t.eq("no note of the key and no beat is bent", names.filter(_bent_note), [])
	_t.eq("a sound of the ball's blows gets quieter only when a shot made it", names.filter(_softens_a_blow), [])
	_t.eq("no sound of the ball's weapon is ever left out", ["weapon_zap", "cadence_sable_bolt", "shot_click"].filter(func(id): return MixRows.AGAIN[id].has("gap_s")), [])


func _warns_or_hurts(id: String) -> bool:
	return id in SfxBank.DANGER_SOUNDS or id.ends_with("_tell") or id in ["hurt", "hurt_little", "blow_slid", "blow_taken_1", "blow_taken_2"]


func _bent_note(id: String) -> bool:
	var fixed: bool = id in SfxBank.KEYED_SOUNDS or id in SfxBank.KEST_SOUNDS or id in ["onbeat_clap", "cadence_sable_full", "shell_spring"]
	return fixed and MixRows.AGAIN[id].has("sway_st")


func _softens_a_blow(id: String) -> bool:
	var row: Dictionary = MixRows.AGAIN[id]
	var softens: bool = row.has("step_db") or row.has("sway_db") or row.has("gap_s")
	return softens and MixRows.lane_of(id, false) == "hits" and not row.get("shots", false)


func _pause() -> void:
	_audio.clock += 20.0
	_audio.clear_sound_gap()
	_audio.reset_room_for_tests()
	_audio.cue_log.clear()


# `each` every `every_s` for `seconds`, one frame after another. -> the starts of `sound`: [second, pitch, level]
func _stream(hz: int, seconds: float, every_s: float, sound: String, each: Callable) -> Array:
	var out := []
	var asked := 0
	for i in roundi(seconds * hz):
		_audio.cue_log.clear()
		if float(i) / hz >= asked * every_s - 0.0001:
			asked += 1
			# Each start is alone, so its level is the row's work and not the crowd's.
			_audio.clear_crowd_for_tests()
			_audio.reset_room_for_tests()
			each.call()
		for cue in _audio.cue_log:
			if cue[1] == sound and cue[2] == "now":
				out.append([snappedf(asked * every_s, 0.01), cue[4], cue[5]])
		_audio.clock += 1.0 / hz
	return out


static func _same_as(other: Array, one: Array) -> bool:
	var soon: bool = other[0] >= one[0] and other[0] < one[0] + 10.0
	return soon and _alike(other, one)


static func _alike(a: Array, b: Array) -> bool:
	return absf(12.0 * log(a[1] / b[1]) / log(2.0)) <= SAME_ST and absf(a[2] - b[2]) <= SAME_DB


static func _unchanged(starts: Array) -> int:
	var most := 0
	for one in starts:
		most = maxi(most, starts.filter(_same_as.bind(one)).size())
	return most


func _gun(hz: int) -> Array:
	_audio.ctx.spawner.weapon_driver = WeaponDriver.new()
	_audio.ctx.spawner.weapon_driver.sync_pattern(Weapons.FORKED_LEAD, Weapons.base(Weapons.FORKED_LEAD))
	_pause()
	var shoot := func(): _game.ctx.events.shot_fired.emit("test", Vector3.ZERO, Vector3.FORWARD)
	var shots := _stream(hz, 10.0, SHOT_EVERY_S, "weapon_zap", shoot)
	var row: Dictionary = MixRows.AGAIN["weapon_zap"]
	_t.eq("at %d Hz every shot is heard" % hz, shots.size(), roundi(10.0 / SHOT_EVERY_S))
	_t.check("at %d Hz none is far below the first" % hz, shots.all(func(one): return one[2] >= shots[0][2] + row["least_db"] - row["sway_db"] - 0.01), str(shots.map(func(one): return snappedf(one[2] - shots[0][2], 0.1))))
	_t.check("at %d Hz they step back" % hz, shots.slice(4).all(func(one): return one[2] <= shots[0][2] + row["least_db"] + 0.01), str(shots.map(func(one): return snappedf(one[2] - shots[0][2], 0.1))))
	_t.check("at %d Hz no two neighbours are the same" % hz, not range(1, shots.size()).any(func(i): return _alike(shots[i], shots[i - 1])))
	_t.check("at %d Hz the same one comes at most %d times in ten seconds" % [hz, SAME_MOST], _unchanged(shots) <= SAME_MOST, str(_unchanged(shots)))
	_audio.clock += float(row["pause_s"]) + 0.1
	var again := _stream(hz, 0.1, SHOT_EVERY_S, "weapon_zap", shoot)
	_t.check("at %d Hz the first after a pause is whole" % hz, again.size() == 1 and absf(again[0][2] - shots[0][2]) < 0.01, str(again))
	return shots.map(func(one): return snappedf(one[2], 0.01))


static func _all_alike(starts: Array) -> bool:
	return starts.all(func(one): return is_equal_approx(one[1], starts[0][1]) and absf(one[2] - starts[0][2]) < 0.01)


func _hit(sound: String, shot: bool) -> Callable:
	return func(): _audio.play("enemy_struck", 0.0, 1.0, "SFX", sound, -1, shot)


# A plate that holds against a stream of shots says so three times, then once for several. The ball's blow is always told.
func _answers() -> void:
	var row: Dictionary = MixRows.AGAIN["armor_holds"]
	_pause()
	var by_shots := _stream(60, 6.0, 0.2, "armor_holds", _hit("armor_holds", true))
	_t.check("the first three shots on a plate are answered at once", by_shots.size() > 3 and by_shots[2][0] <= 0.61, str(by_shots))
	var gaps := range(3, by_shots.size()).map(func(i): return by_shots[i][0] - by_shots[i - 1][0])
	_t.check("at most half of thirty shots are told", by_shots.size() <= 15, str(by_shots.size()))
	_t.check("then one stands for several, and it never falls silent", gaps.all(func(gap): return gap >= row["gap_s"] - 0.01 and gap <= row["gap_s"] + 0.21), str(gaps))


func _own_blows() -> void:
	for sound in ["armor_holds", "hit_thwack", "shell_spring"]:
		_pause()
		var starts := _stream(60, 6.0, 0.4, sound, _hit(sound, false))
		_t.check("%s of the ball itself is whole every time" % sound, starts.size() == 15 and _all_alike(starts), str(starts))


func _warnings() -> void:
	for row in [["threat_instant", "threat_tick"], ["player_hit", "hurt"]]:
		_pause()
		var starts := _stream(60, 6.0, 0.4, row[1], func(): _audio.play(row[0], 0.0, 1.0, "SFX", row[1]))
		_t.check("%s is whole every time" % row[1], starts.size() == 15 and _all_alike(starts), str(starts))


func _lane() -> void:
	var row: Dictionary = MixRows.FIGHT_MIXES["room"]["rest"]
	var rest := AudioServer.get_bus_index(MixRows.REST_BUS)
	var level := func() -> float: return AudioServer.get_bus_volume_db(rest)
	var shelf := AudioServer.get_bus_effect(AudioServer.get_bus_index("SfxWarn"), 0) as AudioEffectLowShelfFilter
	_audio.tend_fight_room("roam", 10.0)
	_audio.clock += 20.0
	_audio.tend_fight_room("roam", 10.0)
	_t.near("on a quiet road small effects play as they are", level.call(), 0.0, 0.01)
	_game.ctx.events.shot_fired.emit("test", Vector3.ZERO, Vector3.FORWARD)
	_audio.tend_fight_room("roam", float(row["in_s"]))
	_t.near("they step back while the ball's weapon fires", level.call(), float(row["db"]), 0.01)
	_t.near("and the warnings keep all they have", shelf.gain, 1.0, 0.001)
	_audio.clock += float(row["gun_s"]) + 0.1
	_audio.tend_fight_room("roam", float(row["out_s"]))
	_t.near("they come forward when it stops", level.call(), 0.0, 0.01)
	_game.ctx.events.shot_fired.emit("test", Vector3.ZERO, Vector3.FORWARD)
	_audio.tend_fight_room("camp", 10.0)
	_t.near("in the camp a shot changes nothing", level.call(), 0.0, 0.01)
	_t.check("the music of a fight is louder than the road's", MixRows.state_db("combat", "Music") > MixRows.state_db("roam", "Music"))
	_audio.clock += 20.0


func _in_a_fight() -> void:
	_t.eq("in a fight the rows for the road rest", ["weapon_zap", "cadence_sable_bolt", "cadence_sable_full", "boost_whoosh", "hit_thwack"].filter(func(id): return not MixRows.again_row(id, true, true).is_empty()), [])
	for id: String in ["kill_crack", "timber_crack", "hit_tick", "near_air", "land_tap"]:
		_pause()
		var starts := _stream(60, 6.0, 0.4, id, func(): _audio.play("enemy_killed", 0.0, 1.0, "SFX", id))
		# A sound of the hits keeps its level, and the first pitch after the whole one lies near it.
		var from := 1 if MixRows.AGAIN[id].has("sway_db") else 2
		_t.check("in a fight %s is never the same twice in a row" % id, starts.size() == 15 and not range(from, starts.size()).any(func(i): return _alike(starts[i], starts[i - 1])), str(starts))
		_t.check("and %s keeps near its recording" % id, starts.all(func(one): return absf(12.0 * log(one[1]) / log(2.0)) <= 0.61), str(starts))
	_pause()
	var ready := _stream(60, 4.0, 0.5, "cadence_sable_full", func(): _audio.play_cadence("cadence_sable_full"))
	_t.check("what says that the shot is ready is whole every time", ready.size() == 8 and ready.all(func(one): return absf(one[2] - ready[0][2]) < 0.01), str(ready))

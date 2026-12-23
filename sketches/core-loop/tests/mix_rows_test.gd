extends SceneTree

# Rule: the mix is rows (mix_rows.gd) and the audio director reads them. The buses and the
# master chain exist with a ceiling under -1 dB, each game state resolves to its snapshot, the
# levels glide (down fast, up slow), a telegraph pulls the music and the ambience down and is
# never quieted by the crowd rule, stacked low-priority voices step down per doubling, and the
# hurt cue makes room: every other effect but a warning steps down while it sounds.
const Game := preload("res://src/game.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const BossBreath := preload("res://src/presentation/boss_breath.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Rows := preload("res://src/presentation/rows.gd")

var _game
var _done := false
var _failures := 0


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


func _physics_process(_delta: float) -> bool:
	if _wait_tear != -2:
		# The hold runs on the wall clock: step frames until the audio says the room is over.
		_wait_frames += 1
		if _game.presentation.audio._room_offset("threat_tear") == 0.0:
			_whoosh_return()
		elif _wait_frames > 1200:
			_check("the whoosh's hold ends", false, "still held after %d frames" % _wait_frames)
			_whoosh_return()
		return false
	if _done or _game.flow == null or _game.presentation == null:
		return false
	_done = true
	_rows()
	_buses()
	_states()
	_glide_and_focus()
	_boss_arc()
	_boss_breathes()
	_loud_stays_loud()
	_make_room()
	_whoosh_room()
	return false


func _rows() -> void:
	_check("every state names known buses", MixRows.STATES.values().all(func(row: Dictionary): return row.keys().all(func(bus): return MixRows.BUS_DB.has(bus))))
	_check("no state lifts a bus over its row", MixRows.STATES.values().all(func(row: Dictionary): return row.values().all(func(v): return float(v) <= 0.0)))
	_check("a fight is never quieter than roaming", MixRows.state_db("miniboss", "Music") >= MixRows.state_db("roam", "Music") and MixRows.state_db("boss_3", "Music") >= MixRows.state_db("boss_1", "Music"))
	_check("telegraphs are crowd-exempt", MixRows.crowd_db(64, 2) == 0.0 and MixRows.crowd_db(64, 3) == 0.0)
	var audio_script := load("res://src/presentation/audio.gd")
	_check("no danger sound is crowd-quieted", MixRows.CROWD_SOUNDS.all(func(sound): return not sound in audio_script.DANGER_SOUNDS))
	_check("ultimates are not crowd-quieted", not "ultimate_land" in MixRows.CROWD_SOUNDS)
	_check("free voices are untouched", MixRows.crowd_db(MixRows.CROWD_FREE, 0) == 0.0)
	_check("a doubling over free costs its step", is_equal_approx(MixRows.crowd_db(MixRows.CROWD_FREE * 2, 0), -MixRows.CROWD_DB_PER_DOUBLING))
	_check("the crowd floor holds", MixRows.crowd_db(10000, 1) == MixRows.CROWD_FLOOR_DB)
	_check("the master ceiling leaves true-peak headroom", MixRows.MASTER_CEILING_DB <= -1.0)
	_check("the hysteresis has a gap", MixRows.COMBAT_OFF < MixRows.COMBAT_ON)


func _buses() -> void:
	for bus in MixRows.BUS_DB:
		_check("bus %s exists" % bus, AudioServer.get_bus_index(bus) >= 0)
	var master := AudioServer.get_bus_index("Master")
	var count := AudioServer.get_bus_effect_count(master)
	var last = AudioServer.get_bus_effect(master, count - 1) if count > 0 else null
	_check("master ends on its ceiling", last is AudioEffectHardLimiter and is_equal_approx(last.ceiling_db, MixRows.MASTER_CEILING_DB), "effects %d" % count)
	_check("master compresses first", count >= 2 and AudioServer.get_bus_effect(master, 0) is AudioEffectCompressor)
	var sfx := AudioServer.get_bus_index("SFX")
	_check("effects bus glues then limits", AudioServer.get_bus_effect_count(sfx) == 2 and AudioServer.get_bus_effect(sfx, 0) is AudioEffectCompressor)


# What the engine's compressor does to a steady level: it counts the overshoot 2.08 times.
func _pressed(db: float, comp: Dictionary) -> float:
	return db - 2.08136898 * maxf(0.0, db - float(comp["threshold_db"])) * (1.0 - 1.0 / float(comp["ratio"]))


# The player's hard hit and every warning reach the music's level: the effects bus may soften, never turn a louder sound into a quieter one.
func _loud_stays_loud() -> void:
	var wrong := range(-24, 6).filter(func(db): return _pressed(db + 1.0, MixRows.SFX_COMP) <= _pressed(db, MixRows.SFX_COMP) + 0.25)
	_check("a louder effect comes out louder", wrong.is_empty(), str(wrong))
	var weak: Array = SfxBank.DANGER_SOUNDS.filter(func(id): return SfxBank.trim_db(id) - float(SfxBank.TRIM_DB.get(id, -8.0)) + float(MixRows.BUS_DB["SFX"]) < -6.0)
	_check("a quiet warning is as loud as on a bus at -6 dB", weak.is_empty(), str(weak))
	var audio = _game.presentation.audio
	audio.sound_ready = true
	var level := {}
	for strength: float in [0.8, 1.0]:
		audio.clear_sound_gap()
		audio.cue_log.clear()
		_game.ctx.events.slammed.emit(Vector3.ZERO, strength, 1.0)
		for id in ["core_slam", "womp", "smash_crack"]:
			var rows: Array = audio.cue_log.filter(func(c): return c[1] == id and c[2] == "now")
			_check("a slam of %.1f sounds as %s" % [strength, id], rows.size() == 1, str(rows))
			if rows.size() == 1:
				level[[strength, id]] = float(rows[0][5])
	var plain: float = SfxBank.trim_db("core_slam") + audio.PRIORITY_DB[Rows.priority("slammed")]
	_check("the hardest slam stands 4 dB above its row", absf(level.get([1.0, "core_slam"], 0.0) - plain - 4.0) < 0.01, "%s over %.1f" % [level, plain])
	for sounding: bool in [true, false]:
		_check("the armour's answer steps back for the slam, already sounding %s" % sounding, audio.room_offset_of("armor_gives", sounding) == -4.0 and audio.room_offset_of("armor_holds", sounding) == -4.0)
	_check("nothing else steps back for a slam", audio.room_offset_of("hit_thwack") == 0.0 and audio.room_offset_of("threat_hum") == 0.0)
	audio.reset_room_for_tests()
	_check("a harder slam is louder in each of its sounds", ["core_slam", "womp", "smash_crack"].all(func(id): return level.get([1.0, id], -99.0) > level.get([0.8, id], 99.0)), str(level))


func _states() -> void:
	var cases := [
		[["title", false, "level", 1, false, false], "menu"],
		[["title", true, "level", 1, false, false], "camp"],
		[["stage", false, "level", 1, false, false], "roam"],
		[["stage", false, "level", 1, false, true], "combat"],
		[["stage", false, "level", 1, true, true], "shop"],
		[["stage", false, "warden", 1, false, false], "miniboss"],
		[["stage", false, "miniboss", 1, true, false], "miniboss"],
		[["boss", false, "level", 2, false, false], "boss_2"],
		[["stage", false, "brindle", 3, false, false], "roam"],
		[["stage", false, "title", 1, false, true], "combat"],
		[["lap", false, "level", 1, false, false], "roam"],
		[["boss", false, "brindle", 9, false, false], "boss_4"],
		[["summary", false, "level", 1, false, false], "run_over"],
		[["dead", false, "brindle", 2, false, false], "run_over"],
	]
	for case in cases:
		var got: String = MixRows.resolve.callv(case[0])
		_check("state %s" % [case[0]], got == case[1], got)
	var audio = _game.presentation.audio
	audio._flow_state = "stage"
	audio._pressure = 0.5
	_check("pressure starts a fight", audio.mix_state() == "combat")
	audio._pressure = 0.3
	_check("a fight holds inside the hysteresis", audio.mix_state() == "combat")
	audio._pressure = 0.1
	_check("calm ends it", audio.mix_state() == "roam")


# What the Waking's four phases measured with every row at 0 dB, in LUFS; the Warden before it -22.7.
func _boss_arc() -> void:
	var track := [-20.5, -19.2, -17.3, -17.7]
	var heard := range(4).map(func(i): return track[i] + MixRows.state_db("boss_%d" % (i + 1), "Music", "waking"))
	_check("the Waking starts as loud as the Warden before it", heard[0] >= -22.75, str(heard))
	_check("each phase of the Waking is a step louder", range(3).all(func(i): return heard[i + 1] - heard[i] >= 1.45 and heard[i + 1] - heard[i] <= 2.05), str(heard))
	_check("no step lifts the music over its row", range(1, 5).all(func(i): return MixRows.state_db("boss_%d" % i, "Music", "waking") <= 0.0))
	_check("the other bosses keep their levels", ["brindle", "mind"].all(func(boss): return range(1, 5).all(func(i): return MixRows.state_db("boss_%d" % i, "Music", boss) == MixRows.state_db("boss_%d" % i, "Music"))))


func _boss_breathes() -> void:
	for step: Array in [["waking", 1, 0.0], ["waking", 2, 0.0], ["waking", 3, -5.0], ["waking", 4, -5.0], ["mind", 3, 0.0], ["brindle", 3, 0.0]]:
		var name := "%s phase %d" % [step[0], step[1]]
		var breath := BossBreath.new()
		_check(name + ": full before its core opens", breath.db("Music", 10.0) == 0.0)
		breath.opened(step[0], step[1], 10.0)
		_check(name + ": as its core opens", breath.db("Music", 10.1) == step[2] and breath.db("SFX", 10.1) == 0.0, "%.1f" % breath.db("Music", 10.1))
		_check(name + ": over within four bars", breath.db("Music", 17.5) == 0.0)
		breath.opened(step[0], step[1], 18.0)
		_check(name + ": no second breath at once", breath.db("Music", 18.1) == 0.0)
		breath.opened(step[0], step[1], 40.0)
		_check(name + ": again later", breath.db("Music", 40.1) == step[2])
		breath.warned()
		_check(name + ": a warning ends it", breath.db("Music", 40.2) == 0.0)


func _glide_and_focus() -> void:
	var audio = _game.presentation.audio
	audio._flow_state = "stage"
	audio._pressure = 0.0
	audio._focus_until = -1.0
	audio._tend_mix(10.0)
	var roam := MixRows.state_db("roam", "Music")
	_check("roam settles at its row", is_equal_approx(audio.mix_db["Music"], roam), str(audio.mix_db))
	audio._focus()
	audio._tend_mix(0.05)
	var down: float = audio.mix_db["Music"]
	var deep: float = roam + MixRows.FOCUS["Music"]
	_check("focus moves the music down fast", is_equal_approx(down, maxf(deep, roam - MixRows.GLIDE_DOWN_DB_S * 0.05)), str(down))
	audio._tend_mix(0.3)
	_check("focus reaches its depth", is_equal_approx(audio.mix_db["Music"], deep) and is_equal_approx(audio.mix_db["Ambient"], MixRows.FOCUS["Ambient"]), str(audio.mix_db))
	audio._focus_until = -1.0
	audio._tend_mix(0.1)
	_check("the way back up is slow", is_equal_approx(audio.mix_db["Music"], deep + MixRows.GLIDE_UP_DB_S * 0.1), str(audio.mix_db["Music"]))
	audio._flow_state = "summary"
	audio._tend_mix(10.0)
	var amb_bus := AudioServer.get_bus_index("Ambient")
	var want := db_to_linear(MixRows.BUS_DB["Ambient"] + MixRows.STATES["run_over"]["Ambient"]) * float(audio.volumes["SFX"])
	_check("the snapshot reaches the bus, ambience on the effects slider", absf(AudioServer.get_bus_volume_linear(amb_bus) - want) < 0.001, "%f vs %f" % [AudioServer.get_bus_volume_linear(amb_bus), want])
	_check("no state moves the stinger lane's bus", MixRows.STATES.values().all(func(row: Dictionary): return not row.has("SFX")))
	_check("a threat row is a telegraph", audio._is_telegraph(EventKinds.THREAT_ROWS.keys()[0], "x"))
	_check("a reward is not", not audio._is_telegraph("shop_bought", "shop_bell"))
	var amb := AudioServer.get_bus_index("Ambient")
	audio.muted = true
	audio._apply_volumes()
	_check("mute covers the ambience", AudioServer.is_bus_mute(amb))
	audio.muted = false
	audio._apply_volumes()


func _make_room() -> void:
	var audio = _game.presentation.audio
	var row: Dictionary = MixRows.MAKE_ROOM["hurt"]
	_check("hurt makes room", float(row["db"]) <= -6.0 and float(row["hold_s"]) >= 0.25, str(row))
	_check("hurt is a warning, so nothing it makes room for can be one", "hurt" in audio.DANGER_SOUNDS)
	audio.sound_ready = true
	audio._last_start.clear()
	audio.cue_log.clear()
	audio.play("player_hit")
	var rooms: Array = audio.cue_log.filter(func(c): return c[2] == "room")
	_check("a hit logs its room", rooms.size() == 1 and rooms[0][1] == "hurt" and is_equal_approx(float(rooms[0][4]), float(row["hold_s"])) and is_equal_approx(float(rooms[0][5]), float(row["db"])), str(audio.cue_log))
	_check("the vent's boom steps under the hit", is_equal_approx(audio._room_offset("reactor_erupt"), float(row["db"])))
	_check("a warning keeps its level", audio._room_offset("threat_hum") == 0.0 and audio._room_offset("boss_telegraph") == 0.0)
	_check("the hit keeps its own level", audio._room_offset("hurt") == 0.0)
	audio.clock += 10.0
	_check("the hold runs on the wall clock, not the audio clock slow motion scales", audio._room_offset("reactor_erupt") != 0.0)
	audio._room_until_ms = 0
	_check("the room ends after its hold", audio._room_offset("reactor_erupt") == 0.0)


const AceBounce := preload("res://tools/ace_bounce.gd")


func _tear() -> int:
	_game.presentation.audio._last_start.clear()
	_game.presentation.audio.play("threat_tear_test", 0.0, 1.0, "SFX", "threat_tear")
	var live: Array = _game.presentation.audio._voices.get("threat_tear", [])
	return -1 if live.is_empty() else int(live[-1])


# FX-28: the dodge's whoosh ducks the voices of the lane attack's tear already sounding, only
# those, only for its short hold, and a tear that starts during the hold keeps its level.
func _whoosh_room() -> void:
	var audio = _game.presentation.audio
	var has_row: bool = MixRows.MAKE_ROOM.has("near_whoosh")
	_check("near_whoosh has a room row", has_row)
	if not has_row:
		_finish()
		return
	var row: Dictionary = MixRows.MAKE_ROOM.get("near_whoosh", {})
	var db := float(row["db"])
	_check("the whoosh's duck is audible but short", db <= -6.0 and float(row["hold_s"]) <= 0.35, str(row))
	audio.sound_ready = true
	# The headless audio driver starts no effect voices, so give the audio a real polyphonic player.
	var player := AudioStreamPlayer.new()
	player.stream = AudioStreamPolyphonic.new()
	player.bus = "SFX"
	_game.add_child(player)
	player.play()
	audio._sfx = player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	_check("a real polyphonic playback backs the voices", audio._sfx != null)
	audio._room_until_ms = 0
	audio._roomed.clear()
	audio._voice_db.clear()
	audio.cue_log.clear()
	var old_tear := _tear()
	_check("a tear voice is live to duck", old_tear >= 0 and audio._voice_db.has(old_tear), str(audio._voices.get("threat_tear")))
	audio._last_start.clear()
	audio.play("near_miss")
	var rooms: Array = audio.cue_log.filter(func(c): return c[2] == "room")
	_check("a dodge logs its room", rooms.size() == 1 and rooms[0][1] == "near_whoosh" and is_equal_approx(float(rooms[0][5]), db), str(audio.cue_log))
	_check("the room log carries the only list for the mix simulator", rooms[0].size() > 6 and rooms[0][6] == ["threat_tear"], str(rooms))
	_check("the recorder passes the only list through", AceBounce._cue_rows(rooms, 0)[0].size() > 6 and AceBounce._cue_rows(rooms, 0)[0][6] == ["threat_tear"], str(AceBounce._cue_rows(rooms, 0)))
	_check("the recorder keeps a six-field row six", AceBounce._cue_rows([["k", "s", "now", 10, 1.0, -3.0]], 0)[0].size() == 6)
	_check("the tear already sounding is ducked by the row's amount", audio._roomed.has(old_tear) and is_equal_approx(audio._room_offset("threat_tear"), db), str(audio._roomed))
	_check("a tear that starts in the hold keeps its full level", audio._room_offset("threat_tear", false) == 0.0 and audio._room_offset("threat_tear") == db)
	var new_tear := _tear()
	_check("the new tear voice is not ducked", new_tear >= 0 and not audio._roomed.has(new_tear), str(audio._roomed))
	var ducks: Array = audio.cue_log.filter(func(c): return c[2] == "duck")
	_check("the log holds one duck row, for the tear already sounding", ducks.size() == 1 and ducks[0][1] == "threat_tear" and is_equal_approx(float(ducks[0][5]), db), str(ducks))
	_check("the recorder passes the duck row through", not ducks.is_empty() and AceBounce._cue_rows(ducks, 0)[0][3] == "duck" and AceBounce._cue_rows(ducks, 0)[0].size() == 6, str(AceBounce._cue_rows(ducks, 0)))
	_check("other warnings and rewards keep their level", audio._room_offset("threat_hum") == 0.0 and audio._room_offset("hurt") == 0.0 and audio._room_offset("crit_ping") == 0.0 and audio._room_offset("chain_step") == 0.0)
	_check("the whoosh keeps its own level", audio._room_offset("near_whoosh") == 0.0)
	# Whoosh, then a hit inside the hold: the ducked tear is back at its level at once.
	audio._last_start.clear()
	audio.play("player_hit")
	_check("a hit's room gives the ducked tear back", not audio._roomed.has(old_tear) and audio._room_for == "hurt", str(audio._roomed))
	var restores: Array = audio.cue_log.filter(func(c): return c[2] == "restore")
	_check("the hit logs the restore of the ducked tear", restores.size() == 1 and restores[0][1] == "threat_tear" and float(restores[0][5]) == 0.0, str(restores))
	audio._room_until_ms = 0
	audio._tend_room()
	_blasts(audio)
	_blow_taken(audio)
	# Whoosh then whoosh: a tear that started at full level between the two is ducked by the second,
	# and both are given back when the new hold ends, through the real _tend_room.
	for id in audio._voice_db.keys():
		audio._sfx.stop_stream(id)
	audio._voice_db.clear()
	audio._roomed.clear()
	audio._voices.clear()
	audio._last_start.clear()
	audio.cue_log.clear()
	var first := _tear()
	audio._last_start.clear()
	audio.play("near_miss")
	var between := _tear()
	_check("a tear started between the two whooshes is at full level", not audio._roomed.has(between) and audio._roomed.has(first), str(audio._roomed))
	audio._last_start.clear()
	audio.play("near_miss")
	var tear := between
	_check("the second whoosh ducks the tear that started between", audio._roomed.has(between) and audio._roomed.has(first), str(audio._roomed))
	var duck_ids: Array = audio.cue_log.filter(func(c): return c[2] == "duck")
	_check("the log holds a duck row for each tear, the first once", duck_ids.size() == 2, str(duck_ids))
	_wait_tear = tear
	_wait_player = player
	audio._tend_room()


# A bomb's blast turns through its takes, and what is left of it steps back for the reactor's single tick.
func _blasts(audio) -> void:
	audio.reset_room_for_tests()
	audio.cue_log.clear()
	for i in 6:
		_game.ctx.events.sticky_detonated.emit(Vector3.ZERO, false)
	var takes: Array = audio.cue_log.filter(func(c): return c[0] == "sticky_detonated" and c[2] == "now").map(func(c): return c[1])
	_check("a blast never sounds like the one before it", takes.size() == 6 and takes.slice(0, 3) == audio.BLASTS and takes.slice(3) == audio.BLASTS, str(takes))
	_check("every take of the blast is a file of its own", audio.BLASTS.all(func(id): return SfxBank.plays_own(id) and SfxBank.stream(id) != null)
		and audio.BLASTS.map(func(id): return SfxBank.FILE_SOUNDS[id]).all(func(path): return SfxBank.FILE_SOUNDS.values().count(path) == 1), str(audio.BLASTS))
	_check("a carpet of bombs keeps three blasts at most", audio.BLASTS.all(func(id): return MixRows.VOICE_LIMIT.get(id) == 1))
	audio.play("vent_charging")
	var room := float(MixRows.MAKE_ROOM["reactor_tick"]["db"])
	var ducked: Array = audio.cue_log.filter(func(c): return c[2] == "duck").map(func(c): return [c[1], float(c[5])])
	_check("the blast's tail steps back for the reactor's tick", audio.BLASTS.all(func(id): return [id, room] in ducked) and ducked.all(func(d): return d[0] in audio.BLASTS), str(ducked))
	_check("a blast that starts with the tick keeps its attack", audio.BLASTS.all(func(id): return audio.room_offset_of(id, false) == 0.0) and audio.room_offset_of("hurt") == 0.0)
	audio.reset_room_for_tests()


# A hard blow the ball takes is dull and close, and the hit's own crack does not turn it down.
func _blow_taken(audio) -> void:
	audio.reset_room_for_tests()
	audio.cue_log.clear()
	for i in 3:
		audio.clear_sound_gap()
		_game.ctx.events.player_blow.emit({"amount": 20.0, "lost": 20.0, "source": "test", "from": Vector3.INF, "side": Vector3.INF, "by": null,
			"attack": "", "marked": i < 2, "shove": Vector3.ZERO, "frame": Engine.get_physics_frames()})
	var takes: Array = audio.cue_log.filter(func(c): return c[0] == "player_blow" and c[2] == "now").map(func(c): return c[1])
	_check("a marked blow sounds, never twice the same, and another one does not", takes == audio.BLOWS_TAKEN, str(takes))
	audio.play("player_hit")
	_check("the hit turns an ordinary sound down but not its own blow", audio.room_offset_of("hit_thwack") < 0.0
		and audio.BLOWS_TAKEN.all(func(id): return audio.room_offset_of(id) == 0.0))
	audio.reset_room_for_tests()


var _wait_tear := -2
var _wait_frames := 0
var _wait_player: AudioStreamPlayer


# The way back after the hold: _tend_room, called after the real hold has run, gives the voice its level.
func _whoosh_return() -> void:
	var audio = _game.presentation.audio
	var tear := _wait_tear
	_wait_tear = -2
	audio._tend_room()
	_check("the tear returns after the hold, by _tend_room", not audio._roomed.has(tear) and audio._room_offset("threat_tear") == 0.0, str(audio._roomed))
	_check("nothing stays in _roomed after the hold (a 0.18 s tear has ended by then, so no restore row)", audio._roomed.is_empty(), str(audio._roomed))
	audio._sfx = null
	_wait_player.queue_free()
	_finish()


func _finish() -> void:
	_game.free()
	print("mix_rows_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	quit(0 if _failures == 0 else 1)

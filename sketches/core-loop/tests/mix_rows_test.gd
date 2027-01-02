extends SceneTree

# Rule: the mix is rows (mix_rows.gd) and the audio director reads them. The buses and the
# master chain exist with a ceiling under -1 dB, each game state resolves to its snapshot, the
# levels glide (down fast, up slow), a telegraph pulls the music and the ambience down and is
# never quieted by the crowd rule, a sound steps back for each more important one and per doubling of its own rank, and a
# telegraph makes room: every other effect but a warning steps down while it sounds.
const Game := preload("res://src/game.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const AudioDirector := preload("res://src/presentation/audio.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const BossBreath := preload("res://src/presentation/boss_breath.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Rows := preload("res://src/presentation/rows.gd")
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const JoltLayerAudio := preload("res://src/presentation/jolt_layer_audio.gd")
const RubbleFall := preload("res://src/world/events/rubble_fall.gd")
const WarningGap := preload("res://src/world/events/warning_gap.gd")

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
	_fight_mix()
	_whoosh_room()
	return false


func _rows() -> void:
	_check("every state names known buses", MixRows.STATES.values().all(func(row: Dictionary): return row.keys().all(func(bus): return MixRows.BUS_DB.has(bus))))
	_check("no state lifts a bus over its row", MixRows.STATES.values().all(func(row: Dictionary): return row.values().all(func(v): return float(v) <= 0.0)))
	_check("a fight is never quieter than roaming", MixRows.state_db("miniboss", "Music") >= MixRows.state_db("roam", "Music") and MixRows.state_db("boss_3", "Music") >= MixRows.state_db("boss_1", "Music"))
	var lift: float = MixRows.state_db("combat", "Music") - MixRows.state_db("roam", "Music")
	_check("a fight lifts the music, and the open road does not hide its tune", lift >= 0.5 and lift <= 2.0, "%.1f dB" % lift)
	_check("a warning never steps back", MixRows.crowd_db(MixRows.RANK_WARNING, 64, 64) == 0.0)
	_check("a small sound steps back for one that matters more, a blow only for a warning", MixRows.crowd_db(MixRows.RANK_SMALL, 1, 0) < 0.0 and MixRows.crowd_db(MixRows.RANK_BLOW, 1, 0) < 0.0
		and MixRows.rank_of("hit_thwack", false) > MixRows.rank_of("scrap_tick", false) and MixRows.rank_of("threat_tick", true) > MixRows.rank_of("hit_thwack", false))
	var audio_script := load("res://src/presentation/audio.gd")
	_check("no danger sound is crowd-quieted", MixRows.CROWD_SOUNDS.all(func(sound): return not sound in audio_script.DANGER_SOUNDS))
	_check("ultimates are not crowd-quieted", not "ultimate_land" in MixRows.CROWD_SOUNDS)
	for rank in [MixRows.RANK_SMALL, MixRows.RANK_BLOW]:
		var free: int = MixRows.CROWD_FREE[rank]
		_check("rank %d: free voices are untouched" % rank, MixRows.crowd_db(rank, 0, free) == 0.0)
		_check("rank %d: a doubling over free costs its step" % rank, is_equal_approx(MixRows.crowd_db(rank, 0, free * 2), -MixRows.CROWD_DB_PER_DOUBLING))
		_check("rank %d: the crowd floor holds" % rank, MixRows.crowd_db(rank, 0, 10000) == MixRows.CROWD_FLOOR_DB)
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
	for lane: String in MixRows.LANES:
		var row: Dictionary = MixRows.LANES[lane]
		var bus := AudioServer.get_bus_index(row["bus"])
		_check("lane %s passes on untouched outside a fight" % lane, bus > sfx and AudioServer.get_bus_send(bus) == StringName(row.get("send", "SFX"))
			and AudioServer.get_bus_volume_db(bus) == 0.0 and range(AudioServer.get_bus_effect_count(bus)).all(func(i):
				var shelf := AudioServer.get_bus_effect(bus, i) as AudioEffectLowShelfFilter
				return shelf != null and shelf.gain == 1.0))
	_check("the player's own hits pass with nothing on them", AudioServer.get_bus_effect_count(AudioServer.get_bus_index("SfxHits")) == 0)
	var audio = _game.presentation.audio
	_check("a warning, a blow and a chime each take their lane", audio.cue_lane("threat", "threat_hum") == "warn"
		and audio.cue_lane("enemy_struck", "hit_thwack") == "hits" and audio.cue_lane("destructible_shatter", "destructible_wood") == "hits"
		and audio.cue_lane("scrap_collected", "scrap_tick") == "rest")
	_check("every listed hit is a sound of the bank", MixRows.LANES["hits"]["sounds"].all(func(id): return SfxBank.TRIM_DB.has(id) or ResourceLoader.exists(SfxBank.BAKED_DIR + id + ".wav")),
		str(MixRows.LANES["hits"]["sounds"].filter(func(id): return not SfxBank.TRIM_DB.has(id) and not ResourceLoader.exists(SfxBank.BAKED_DIR + id + ".wav"))))
	_check("effects bus glues then limits", AudioServer.get_bus_effect_count(sfx) == 2 and AudioServer.get_bus_effect(sfx, 0) is AudioEffectCompressor)


# What the engine's compressor does to a steady level: it counts the overshoot 2.08 times.
func _pressed(db: float, comp: Dictionary) -> float:
	return db - 2.08136898 * maxf(0.0, db - float(comp["threshold_db"])) * (1.0 - 1.0 / float(comp["ratio"]))


# The player's hard hit and every warning reach the music's level: the effects bus may soften, never turn a louder sound into a quieter one.
func _loud_stays_loud() -> void:
	var wrong := range(-24, 6).filter(func(db): return _pressed(db + 1.0, MixRows.SFX_COMP) <= _pressed(db, MixRows.SFX_COMP) + 0.25)
	_check("a louder effect comes out louder", wrong.is_empty(), str(wrong))
	wrong = range(-24, 6).filter(func(db): return _pressed(db + 1.0, MixRows.MASTER_COMP) <= _pressed(db, MixRows.MASTER_COMP) + 0.25)
	_check("a louder moment comes out louder at the end of the chain", wrong.is_empty(), str(wrong))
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
	_check("the Waking keeps its four levels", range(4).all(func(i): return is_equal_approx(MixRows.state_db("boss_%d" % (i + 1), "Music", "waking"), [-2.2, -1.8, -2.0, 0.0][i])),
		str(range(1, 5).map(func(i): return MixRows.state_db("boss_%d" % i, "Music", "waking"))))
	_check("a boss begins above the open road and climbs from there", MixRows.state_db("roam", "Music") < MixRows.state_db("boss_1", "Music")
		and MixRows.state_db("boss_1", "Music") < MixRows.state_db("boss_2", "Music"))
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
	var row: Dictionary = MixRows.MAKE_ROOM["boss_telegraph"]
	_check("a telegraph makes room", float(row["db"]) <= -6.0 and float(row["hold_s"]) >= 0.25, str(row))
	audio.sound_ready = true
	audio._last_start.clear()
	audio.cue_log.clear()
	audio.play("boss_attack_telegraphed", 0.0, 1.0, "SFX", "boss_telegraph", 3)
	var rooms: Array = audio.cue_log.filter(func(c): return c[2] == "room")
	_check("it logs its room", rooms.size() == 1 and rooms[0][1] == "boss_telegraph" and is_equal_approx(float(rooms[0][4]), float(row["hold_s"])) and is_equal_approx(float(rooms[0][5]), float(row["db"])), str(audio.cue_log))
	_check("the vent's boom steps under it", is_equal_approx(audio._room_offset("reactor_erupt"), float(row["db"])))
	_check("a warning keeps its level", audio._room_offset("threat_hum") == 0.0 and audio._room_offset("hurt") == 0.0)
	_check("it keeps its own level", audio._room_offset("boss_telegraph") == 0.0)
	audio.clock += 10.0
	_check("the hold runs on the wall clock, not the audio clock slow motion scales", audio._room_offset("reactor_erupt") != 0.0)
	audio._room_until_ms = 0
	_check("the room ends after its hold", audio._room_offset("reactor_erupt") == 0.0)


# Rule: in the fight's mix only the player's own hard hit, and the few events that mark a moment, move the music.
# The hit opens a hole in its lows alone, for less than a fifth of a second. The row "old" is the mix before it.
func _fight_mix() -> void:
	var audio: AudioDirector = _game.presentation.audio
	var engine = audio.engine
	var kick: Dictionary = MixRows.FIGHT_MIXES["room"]["kick"]
	var none := func(): return engine.duck_targets() == [1.0, 1.0] and audio.music_dsp.snapshot()["kick_db"] == 0.0
	var fresh := func(mix: String):
		_game.ctx.tuning.set_option("fight_mix", mix)
		audio.tend_fight_mix()
		audio.reset_room_for_tests()
		engine.free_duck()
		engine.free_bass()
		audio.music_dsp.step_moments(10.0)
	fresh.call("room")
	_check("the ship's mix is the new one", _game.ctx.tuning.base("fight_mix") == 1.0)
	for sound: Array in [["boss_attack_telegraphed", "boss_telegraph"], ["near_miss", "near_whoosh"], ["player_hit", "hurt"], ["enemy_struck", "clank"]]:
		fresh.call("room")
		var started: bool = audio.play(sound[0], 0.0, 1.0, "SFX", sound[1], 3)
		_check("%s starts and leaves the music alone" % sound[1], started and none.call(), str(engine.duck_targets()))
	fresh.call("room")
	var _beat: int = audio.on_beat("threat_rose")
	_check("a fanfare that marks no moment leaves the music alone", none.call())
	_beat = audio.on_beat("boss_phase_changed")
	_check("a boss's new phase pulls it down", engine.duck_targets()[0] < 1.0)
	var pulls := func(kind: String, state: String) -> bool:
		fresh.call("room")
		audio.tend_fight_room(state, 0.0)
		var _told: int = audio.on_beat(kind)
		return not none.call()
	for kind in ["reward_offered", "milestone_won", "event_announced", "event_started", "heft_class_changed", "synergy_discovered"]:
		_check("%s pulls the music outside a fight alone" % kind, pulls.call(kind, "roam") and not ["combat", "miniboss", "boss_2"].any(func(state): return pulls.call(kind, state)))
	for kind in ["beacon_unsealed", "stage_cleared", "ultimate_peak", "boss_phase_changed", "boss_defeated"]:
		_check("%s is the fight's own and pulls in it" % kind, pulls.call(kind, "miniboss") and pulls.call(kind, "roam"))
	fresh.call("room")
	audio.tend_fight_room("miniboss", 0.0)
	var mode: int = engine.mode
	engine.mode = engine.PLAY
	_check("a set made whole in a fight chimes over the music as it is", audio.set_complete("frost") >= 0 and none.call())
	audio.tend_fight_room("roam", 10.0)
	_check("outside it the music makes room for the chime", audio.set_complete("frost") >= 0 and not none.call())
	engine.mode = mode
	fresh.call("room")
	_game.ctx.events.slammed.emit(Vector3.ZERO, float(kick["slam_from"]) - 0.05, 1.0)
	_check("a soft slam leaves the music alone", none.call())
	fresh.call("room")
	_game.ctx.events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	var open := func() -> float: return audio.music_dsp.snapshot()["kick_db"]
	_check("a hard slam opens the lows at once", absf(open.call() - float(kick["db"])) < 0.01 and engine.duck_targets()[0] == 1.0, str(open.call()))
	_check("a second blow in the same flurry does not hold them open", not audio.music_dsp.kick(kick))
	audio.music_dsp.step_moments(float(kick["hold_s"]) + float(kick["back_s"]) * 0.5)
	_check("they come back", absf(open.call() - float(kick["db"]) * 0.5) < 0.01, str(open.call()))
	audio.music_dsp.step_moments(float(kick["back_s"]) * 0.5 + 0.001)
	_check("and are whole after %.2f s" % (float(kick["hold_s"]) + float(kick["back_s"])), absf(open.call()) < 0.01 and float(kick["hold_s"]) + float(kick["back_s"]) <= 0.2, str(open.call()))
	_check("the hole lies under the tune", float(kick["hz"]) <= 300.0)
	var machine := Node3D.new()
	_game.add_child(machine)
	for blow: Array in [["ram", 39.0, false], ["ram", 53.0, true], ["rocket", 53.0, false]]:
		fresh.call("room")
		audio.music_dsp.step_moments(10.0)
		_game.ctx.events.enemy_struck.emit(machine, blow[0], blow[1])
		_check("a %s of %.0f opens the lows: %s" % blow, (open.call() < 0.0) == blow[2], str(open.call()))
	_room_for_a_hit(audio.music_dsp, machine, kick)
	machine.queue_free()
	var rest := AudioServer.get_bus_index(MixRows.REST_BUS)
	var master := AudioServer.get_bus_effect(AudioServer.get_bus_index("Master"), 0) as AudioEffectCompressor
	var on := func(): return range(AudioServer.get_bus_effect_count(rest)).all(func(i): return AudioServer.is_bus_effect_enabled(rest, i))
	var pressed := AudioServer.get_bus_effect(rest, 2) as AudioEffectCompressor
	var warn_row: Dictionary = MixRows.FIGHT_MIXES["room"]["warn"]
	var warn_shelf := AudioServer.get_bus_effect(AudioServer.get_bus_index("SfxWarn"), 0) as AudioEffectLowShelfFilter
	var lane := func() -> Array:
		var gains := range(2).map(func(i): return (AudioServer.get_bus_effect(rest, i) as AudioEffectFilter).gain)
		return [snappedf(AudioServer.get_bus_volume_db(rest), 0.01), snappedf(gains[0], 0.001), snappedf(gains[1], 0.001), snappedf(pressed.ratio, 0.001)]
	var row: Dictionary = MixRows.FIGHT_MIXES["room"]["rest"]
	for state in ["roam", "menu", "camp", "shop", "victory", "run_over"]:
		audio.tend_fight_room("miniboss", 10.0)
		audio.tend_fight_room(state, 10.0)
		_check("in %s small effects play as they are" % state, lane.call() == [0.0, 1.0, 1.0, 1.0] and is_equal_approx(warn_shelf.gain, 1.0), str(lane.call()))
	for state in ["combat", "miniboss", "boss_1", "boss_4"]:
		audio.tend_fight_room("roam", 10.0)
		audio.tend_fight_room(state, float(row["in_s"]) * 0.5)
		_check("%s thins them bit by bit" % state, is_equal_approx(lane.call()[0], float(row["db"]) * 0.5), str(lane.call()))
		audio.tend_fight_room(state, float(row["in_s"]) * 0.5)
		_check("and wholly after %.0f s" % float(row["in_s"]), is_equal_approx(lane.call()[0], float(row["db"])) and lane.call()[1] > 1.0 and is_equal_approx(lane.call()[3], float(row["warn_comp"]["ratio"])), str(lane.call()))
	var gap: Dictionary = MixRows.FIGHT_MIXES["room"]["music_gap"]
	audio.tend_fight_room("combat", 10.0)
	var gap_db: Array = audio.music_dsp.snapshot()["gap_db"]
	_check("a fight's music leaves warnings a gap, and is whole above it", is_equal_approx(gap_db[0], float(gap["db"])) and gap_db[0] < 0.0 and is_equal_approx(gap_db[1], -gap_db[0]), str(gap_db))
	for state: String in MixRows.OWN_TUNE:
		audio.tend_fight_room("combat", 10.0)
		audio.tend_fight_room(state, float(row["in_s"]))
		_check("%s keeps its own tune whole" % state, is_equal_approx(audio.music_dsp.snapshot()["gap_db"][0], float(gap["own_db"])) and float(gap["own_db"]) > float(gap["db"]), str(audio.music_dsp.snapshot()["gap_db"]))
		var _warned: bool = audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_tick")
		audio.music_dsp.step_moments(float(gap["open_s"]))
		_check("and %s gives a warning as much room as any fight" % state, is_equal_approx(audio.music_dsp.snapshot()["gap_db"][0], float(gap["warned_db"])), str(audio.music_dsp.snapshot()["gap_db"]))
		audio.music_dsp.reset()
		audio.tend_fight_room("roam", 10.0)
	for way: Array in [["combat", "in_s", "comes"], ["roam", "out_s", "goes"]]:
		audio.tend_fight_room("roam" if way[0] == "combat" else "combat", 10.0)
		var shares := []
		for i in 4:
			audio.tend_fight_room(way[0], float(row[way[1]]) / 4.0)
			shares.append(snappedf(audio.music_dsp.snapshot()["gap_db"][0] / float(gap["db"]), 0.01))
		_check("the gap %s bit by bit over %.0f s" % [way[2], row[way[1]]], shares == ([0.25, 0.5, 0.75, 1.0] if way[0] == "combat" else [0.75, 0.5, 0.25, 0.0]), str(shares))
	audio.tend_fight_room("combat", 10.0)
	_gap_for_a_warning(audio, gap)
	_check("a warning gives up lows alone, under its own place", is_equal_approx(linear_to_db(warn_shelf.gain) * 2.0, float(warn_row["db"])) and warn_row["db"] < 0.0 and warn_shelf.cutoff_hz <= 300.0)
	audio.tend_fight_room("roam", float(row["out_s"]) * 0.5)
	_check("they come forward slower than they step back", is_equal_approx(lane.call()[0], float(row["db"]) * 0.5) and row["out_s"] > row["in_s"], str(lane.call()))
	audio.tend_fight_room("miniboss", 10.0)
	_check("small effects step out of the tune, and further for a warning", on.call() and AudioServer.get_bus_send(rest) == StringName(MixRows.OTHERS_BUS)
		and AudioServer.get_bus_volume_db(rest) <= -6.0 and pressed.sidechain == &"SfxWarn")
	var above := linear_to_db((AudioServer.get_bus_effect(rest, 1) as AudioEffectFilter).gain) * 2.0
	_check("above the tune they are as loud in a fight as on the road", AudioServer.get_bus_volume_db(rest) + above >= 0.0, "%.1f dB and %+.1f dB above the tune" % [AudioServer.get_bus_volume_db(rest), above])
	_check("what is no warning and no blow plays there", MixRows.lane_bus(MixRows.lane_of("scrap_tick", false)) == MixRows.REST_BUS
		and MixRows.lane_bus(MixRows.lane_of("core_slam", false)) == "SfxHits" and MixRows.lane_bus(MixRows.lane_of("threat_tick", true)) == "SfxWarn")
	_check("being hurt has its weight with the hits, though it is protected like a warning", MixRows.lane_of("hurt", true) == "hits")
	_check("the hook's bite and its rope are the player's own", MixRows.lane_of("line_bite", false) == "hits" and MixRows.lane_of("line_hum", false) == "hits")
	_causes(audio, fresh)
	_beside_a_recorder(audio, fresh)
	_beside_the_director(audio, fresh)
	fresh.call("old")
	var _said: bool = audio.play("boss_attack_telegraphed", 0.0, 1.0, "SFX", "boss_telegraph", 3)
	_check("the old row ducks for every such sound", engine.duck_targets()[0] < 1.0 and is_equal_approx(engine.duck_targets()[1], 0.3))
	audio.music_dsp.step_moments(10.0)
	_game.ctx.events.slammed.emit(Vector3.ZERO, 1.0, 1.0)
	_check("the old row opens no hole", open.call() == 0.0)
	_check("the old row lets small effects through and presses the whole", not range(3).any(func(i): return AudioServer.is_bus_effect_enabled(rest, i))
		and AudioServer.get_bus_volume_db(rest) == 0.0 and master.threshold == -14.0 and master.ratio == 2.5)
	fresh.call("room")
	_check("and the new one is back", on.call() and is_equal_approx(master.ratio, MixRows.MASTER_COMP["ratio"]))


# Things of the world play their own warnings. One that can hit the ball is in the warnings' lane and keeps its loudness there.
# While a warning sounds the band leaves it more room, in its own range alone, and takes it back.
func _gap_for_a_warning(audio: AudioDirector, gap: Dictionary) -> void:
	var dsp: MusicDsp = audio.music_dsp
	var now := func() -> float: return snappedf(dsp.snapshot()["gap_db"][0], 0.01)
	dsp.step_moments(10.0)
	var _played: bool = audio.play("threat_instant", 0.0, 1.0, "SFX", "threat_tick")
	dsp.step_moments(float(gap["open_s"]) * 0.5)
	_check("a warning opens the gap further, and not in a step", now.call() < float(gap["db"]) and now.call() > float(gap["warned_db"]), str(now.call()))
	dsp.step_moments(float(gap["open_s"]) * 0.5)
	_check("all the way in %.2f s" % float(gap["open_s"]), now.call() == float(gap["warned_db"]) and float(gap["warned_db"]) < float(gap["db"]), str(now.call()))
	_check("and the music above it stays whole", is_equal_approx(dsp.snapshot()["gap_db"][1], -dsp.snapshot()["gap_db"][0]))
	dsp.step_moments(float(gap["hold_s"]))
	dsp.step_moments(float(gap["back_s"]))
	_check("then it is the gap of any fight again", now.call() == float(gap["db"]), str(now.call()))
	_played = audio.play("enemy_spawned", 0.0, 1.0, "SFX", "enemy_arrive")
	dsp.step_moments(float(gap["open_s"]))
	_check("a machine that only arrives opens it no further", now.call() == float(gap["db"]), str(now.call()))
	audio.allow_spatial_without_live_output = true
	_played = audio.play_at("threat_instant", Vector3(5.0, 0.0, 5.0), 0.0, 1.0, "SFX", "threat_whistle")
	dsp.step_moments(float(gap["open_s"]))
	audio.allow_spatial_without_live_output = false
	_check("one with a place in the park opens it too", now.call() == float(gap["warned_db"]), "%s %s" % [now.call(), _played])
	dsp.reset()
	_check("a new start closes it", now.call() == float(gap["db"]), str(now.call()))
	audio.tend_fight_room("roam", 10.0)
	_check("on the open road the music is whole", is_zero_approx(now.call()), str(now.call()))
	dsp.warn_gap()
	dsp.step_moments(float(gap["open_s"]))
	_check("an attack there is given the same room", now.call() == float(gap["warned_db"]), str(now.call()))
	dsp.step_moments(float(gap["hold_s"]))
	dsp.step_moments(float(gap["back_s"]))
	_check("and the music is whole again after it", is_zero_approx(now.call()), str(now.call()))
	audio.tend_fight_room("miniboss", 10.0)


func _beside_the_director(audio, fresh: Callable) -> void:
	fresh.call("room")
	var heard := func(sound: String, make: Callable) -> Array:
		var stage := Node3D.new()
		_game.add_child(stage)
		make.call(stage)
		var out: Array = stage.find_children("*" + sound, "AudioStreamPlayer3D", true, false).map(func(p): return [String(p.bus), snappedf(p.volume_db, 0.1)])
		stage.free()
		return out
	for sound: String in ["cave_in_rumble", "prop_crew_strain"]:
		var fall := func(stage: Node3D, hits_ball: bool) -> void:
			var it := RubbleFall.new()
			it.configure("mix_test", Vector3.ZERO, 3.0, 0.9, null, null, func(): pass)
			it.warn_sound = sound
			if not hits_ball:
				it.mark_leaving(Callable())
			stage.add_child(it)
			root.remove_meta(WarningGap.LAST_META)
			it.notification(Node.NOTIFICATION_PHYSICS_PROCESS)
		audio.tend_fight_room("roam", 10.0)
		var roam: Array = heard.call(sound, fall.bind(true))
		audio.tend_fight_room("miniboss", 10.0)
		var fight: Array = heard.call(sound, fall.bind(true))
		var harmless: Array = heard.call(sound, fall.bind(false))
		_check("%s warns the ball in the warnings' lane" % sound, roam.size() == 1 and roam[0][0] == "SfxWarn" and roam[0][1] == FoleyAudio.TRIM_DB[sound], str(roam))
		_check("%s gets back in a fight what the lane takes" % sound, fight.size() == 1 and fight[0][0] == "SfxWarn" and fight[0][1] - roam[0][1] >= 3.0 and fight[0][1] - roam[0][1] <= 6.0, str(fight))
		_check("%s that cannot hit the ball is no warning" % sound, harmless == [[MixRows.REST_BUS, FoleyAudio.TRIM_DB[sound]]], str(harmless))
	for part: Array in [["tell", "SfxWarn"], ["break", MixRows.REST_BUS]]:
		var got: Array = heard.call("Jolt_" + part[0], func(stage): JoltLayerAudio.one_shot(part[0], stage, Vector3.ZERO))
		_check("the jolt layer's %s plays on %s" % part, got.size() == 1 and got[0][0] == part[1], str(got))
	audio.tend_fight_room("roam", 10.0)


# A recorder's tap at the head of a bus moves the bus's own effects one place on; the mix still finds them.
func _beside_a_recorder(audio, fresh: Callable) -> void:
	var buses := ["Master", "SfxWarn", "SfxShots", MixRows.REST_BUS]
	var look := func() -> Array:
		var out := []
		for name: String in buses:
			var bus := AudioServer.get_bus_index(name)
			for i in AudioServer.get_bus_effect_count(bus):
				var effect := AudioServer.get_bus_effect(bus, i)
				if not AudioServer.is_bus_effect_enabled(bus, i):
					if effect is AudioEffectCapture:
						out.append([name, "the recorder is switched off"])
				elif effect is AudioEffectFilter:
					out.append([name, effect.cutoff_hz, effect.gain])
				elif effect is AudioEffectCompressor:
					out.append([name, effect.threshold, effect.ratio, effect.sidechain])
		return out
	var play := func() -> Array:
		var out := []
		for mix in ["old", "room"]:
			fresh.call(mix)
			for state in ["roam", "miniboss"]:
				audio.tend_fight_room(state, 10.0)
				out.append(look.call())
		audio.tend_fight_room("roam", 10.0)
		return out
	var plain: Array = play.call()
	for name: String in buses:
		AudioServer.add_bus_effect(AudioServer.get_bus_index(name), AudioEffectCapture.new(), 0)
	var taped: Array = play.call()
	for name: String in buses:
		AudioServer.remove_bus_effect(AudioServer.get_bus_index(name), 0)
	var apart := []
	for i in plain.size():
		if taped[i] != plain[i]:
			apart.append("%s: %s against %s" % [["old, roaming", "old, fighting", "room, roaming", "room, fighting"][i], taped[i], plain[i]])
	_check("a recorder at the head of the buses changes nothing in the mix", apart.is_empty() and plain[2] != plain[3], "\n".join(apart))


# The same sound, struck by the ball and by a shot, takes two lanes; what breaks or dies stays with the ball's hits.
# The harder the hit, the deeper the hole, and blow after blow leaves the music standing for most of the time. In a
# recorded band the tune and the bass step back, and of the drums only what lies over the kick.
func _room_for_a_hit(dsp: MusicDsp, machine: Node3D, kick: Dictionary) -> void:
	var events: GameEvents = _game.ctx.events
	var depth := func(kind: String, force: float) -> float:
		dsp.step_moments(10.0)
		_game.presentation.audio.clock += 10.0
		events.enemy_struck.emit(machine, kind, force)
		return snappedf(dsp.snapshot()["kick_db"], 0.01)
	var depths: Array = [MixRows.HARD_BLOW_FORCE, 90.0, kick["full_force"], 400.0].map(func(force: float) -> float: return depth.call("ram", force))
	_check("a harder ram makes more room, up to a limit", depths[0] == kick["least_db"] and depths[1] < depths[0] and depths[2] < depths[1] and depths[2] == kick["db"] and depths[3] == depths[2], str(depths))
	_check("a machine thrown hard makes room as a ram does", depth.call("pin", 90.0) == depths[1] and depth.call("pin", 30.0) == 0.0)
	dsp.step_moments(10.0)
	var opened := 0
	var low_s := 0.0
	for i in 400:
		if i % 10 == 0 and dsp.kick(kick, 0.3):
			opened += 1
		low_s += 0.01 if dsp.snapshot()["kick_db"] < -0.5 else 0.0
		dsp.step_moments(0.01)
	_check("hit after hit for 4 s opens it twice a second at most, and for less than half of the time", opened <= 8 and opened >= 7 and low_s < 2.0, "%d times, %.2f s" % [opened, low_s])
	dsp.step_moments(10.0)
	_check("a much harder hit right behind a light one still gets its room", dsp.kick(kick, 0.0) and not dsp.kick(kick, 0.2) and dsp.kick(kick, 1.0) and not dsp.kick(kick, 1.0))
	dsp.step_moments(10.0)
	var band := func() -> Array:
		var stems: Array = dsp.snapshot()["stems_db"]
		return stems.map(func(db: float) -> float: return snappedf(db, 0.01))
	var named: Dictionary = kick["stems"]
	_check("in a recorded band the bass and the tune step back", named.keys() == ["AceBass", "AceOther"] and dsp.kick(kick, 1.0, true) and band.call() == [kick["db"], kick["db"]] and dsp.snapshot()["kick_db"] == 0.0, str(band.call()))
	var drums := AudioServer.get_bus_index("AceDrums")
	var over := AudioServer.get_bus_effect(drums, 1) as AudioEffectHighShelfFilter
	_check("the drums give way over the kick alone, and by less", AudioServer.get_bus_effect_count(drums) == 2 and over != null and over.cutoff_hz >= 250.0
		and dsp.snapshot()["drums_db"] < -2.0 and dsp.snapshot()["drums_db"] > float(kick["db"]) * 0.6, str(dsp.snapshot()["drums_db"]))
	dsp.step_moments(float(kick["hold_s"]) + float(kick["back_s"]) + 0.001)
	_check("then the band is whole", band.call() == [0.0, 0.0] and absf(dsp.snapshot()["drums_db"]) < 0.01, str(band.call()))
	dsp.step_moments(10.0)
	var _sides: Array = [dsp.kick(kick, 0.0, true), dsp.kick(kick, 1.0, false)]
	_check("a hit in the other band closes the first one's", band.call() == [0.0, 0.0] and dsp.snapshot()["kick_db"] < -8.0, str(dsp.snapshot()))
	dsp.step_moments(10.0)


func _causes(audio, fresh: Callable) -> void:
	var enemy := Node3D.new()
	_game.add_child(enemy)
	var events = _game.ctx.events
	var lane_after := func(kind: String, sound: String, send: Callable) -> String:
		audio.clear_sound_gap()
		audio.cue_log.clear()
		send.call()
		var rows: Array = audio.cue_log.filter(func(c): return c[0] == kind and c[1] == sound and c[2] == "now")
		return audio.cue_lane(kind, sound) if rows.size() == 1 else "%d times" % rows.size()
	for mix: Array in [["room", "shots"], ["old", "hits"]]:
		fresh.call(mix[0])
		for cause: Array in [["ram", "hits"], ["rocket", mix[1]], ["slam", "hits"], ["arc", mix[1]], ["pin", "hits"], ["debris", "hits"]]:
			var got: String = lane_after.call("enemy_struck", "hit_thwack", func(): events.enemy_struck.emit(enemy, cause[0], 30.0))
			_check("%s: a %s sounds in the lane %s" % [mix[0], cause[0], cause[1]], got == cause[1], got)
			got = lane_after.call("strike_deflected", "clank", func(): events.strike_deflected.emit(enemy, cause[0], 1.0, 4.0))
			_check("%s: the ring of a %s off armour is a small sound" % [mix[0], cause[0]], got == "rest", got)
			enemy.set_meta("armour_read", "resisted")
			got = lane_after.call("enemy_struck", "armor_holds", func(): events.enemy_struck.emit(enemy, cause[0], 30.0))
			enemy.remove_meta("armour_read")
			_check("%s: armour that holds a %s sounds in the lane %s" % [mix[0], cause[0], cause[1]], got == cause[1], got)
			events.enemy_struck.emit(enemy, cause[0], 30.0)
			got = lane_after.call("boss_weak_point_hit", "boss_weak_hit", func(): events.boss_weak_point_hit.emit("magnet_1"))
			_check("%s: a %s on a weak point sounds in the lane %s" % [mix[0], cause[0], cause[1]], got == cause[1], got)
			got = lane_after.call("boss_weak_point_hit", "boss_weak_hit", func(): events.boss_weak_point_hit.emit("cockpit"))
			_check("%s: a %s that breaks the cockpit's armour stays a hit" % [mix[0], cause[0]], got == "hits", got)
		var pierced: String = lane_after.call("shot_pierce", "breach_crack", func(): audio.play("shot_pierce", 0.0, 1.0, "SFX", "breach_crack"))
		_check("%s: a shot that goes through sounds in the lane %s" % mix, pierced == mix[1], pierced)
		events.enemy_struck.emit(enemy, "rocket", 30.0)
		for payoff: Array in [["enemy_killed", "kill_pop"], ["posture_changed", "shatter"], ["destructible_shatter", "destructible_wood"], ["armor_cracked", "breach_crack"]]:
			audio.clear_sound_gap()
			audio.play(payoff[0], 0.0, 1.0, "SFX", payoff[1])
			_check("%s: %s after a shot stays a hit" % [mix[0], payoff[1]], audio.cue_lane(payoff[0], payoff[1]) == "hits", audio.cue_lane(payoff[0], payoff[1]))
	fresh.call("room")
	var shelf := AudioServer.get_bus_effect(AudioServer.get_bus_index("SfxShots"), 0) as AudioEffectLowShelfFilter
	var row: Dictionary = MixRows.FIGHT_MIXES["room"]["shots"]
	audio.tend_fight_room("roam", 10.0)
	_check("outside a fight a shot's hit is whole", is_equal_approx(shelf.gain, 1.0))
	audio.tend_fight_room("miniboss", 10.0)
	_check("in a fight it gives up its lows alone", is_equal_approx(linear_to_db(shelf.gain) * 2.0, float(row["db"])) and shelf.cutoff_hz <= 300.0
		and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SfxShots")) == 0.0)
	enemy.queue_free()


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
	# Whoosh, then a telegraph inside the hold: the ducked tear is back at its level at once.
	audio._last_start.clear()
	audio.play("boss_attack_telegraphed", 0.0, 1.0, "SFX", "boss_telegraph", 3)
	_check("a telegraph's room gives the ducked tear back", not audio._roomed.has(old_tear) and audio._room_for == "boss_telegraph", str(audio._roomed))
	var restores: Array = audio.cue_log.filter(func(c): return c[2] == "restore")
	_check("the telegraph logs the restore of the ducked tear", restores.size() == 1 and restores[0][1] == "threat_tear" and float(restores[0][5]) == 0.0, str(restores))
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


# A hard blow the ball takes is dull and close.
func _blow_taken(audio) -> void:
	audio.reset_room_for_tests()
	audio.cue_log.clear()
	for i in 3:
		audio.clear_sound_gap()
		_game.ctx.events.player_blow.emit({"amount": 20.0, "lost": 20.0, "hull": 20.0, "armoured": 0.0, "source": "test", "from": Vector3.INF, "side": Vector3.INF, "by": null,
			"attack": "", "marked": i < 2, "shove": Vector3.ZERO, "frame": Engine.get_physics_frames()})
	var takes: Array = audio.cue_log.filter(func(c): return c[0] == "player_blow" and c[2] == "now").map(func(c): return c[1])
	_check("a marked blow sounds, never twice the same, and another one does not", takes == audio.BLOWS_TAKEN, str(takes))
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

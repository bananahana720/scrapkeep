# smoke: timeout=90s
# guards: src/presentation/ace_sequencer.gd start_table raise_table drop_table end_table
# guards: src/presentation/audio.gd _on_table_phase _on_table_rises _table_leads _give_back_from_table
extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Audio := preload("res://src/presentation/audio.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const TableRules := preload("res://src/world/table_rules.gd")
const WardenMusic := preload("res://src/presentation/warden_music.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Rig := preload("res://tests/support/warden_audio_rig.gd")
const T := preload("res://tests/support/t.gd")

# The recorded band follows a park that plays as a pinball table: first the sequencer alone in every park, then the
# game's Audio, told by the table's own rules in the order park_table.gd tells it. The stub tone tree stands in where
# the recordings are not on disk, so this reads the voices' levels and never how it sounds.

const PARKS: Array[String] = ["spillway", "cable_reach", "dig_upper", "dig_deep", "highdraft", "highdraft_crown"]
const DAM := "spillway_dam"
const DAM_PACK := "landmark_spillway_dam"
const CRANE := "rogue_crane"
# A level this far under another one is quieter.
const SAME_DB := 0.1

var t := T.new("table_band_test")


# The park's table without a park: the real rules, and the signals in the order of park_table.gd.
class Table:
	var rules := TableRules.new(["a", "b", "c", "d", "e"])
	var events: GameEvents

	func _init(bus: GameEvents) -> void:
		events = bus

	func shoot(id: String, thrown := false) -> void:
		var before := rules.phase
		if rules.shoot(id, thrown):
			if rules.take_prize(id):
				events.table_piece_paid.emit()
			if thrown:
				events.table_throw_paid.emit(rules.thrown_pay())
			events.table_shot.emit(id, Vector3.ZERO, rules.mult)
			_tell(before)

	func mode() -> void:
		for id: String in ["a", "b", "c"]:
			shoot(id)

	func beat(machines: int) -> void:
		for i in machines:
			var before := rules.phase
			rules.wreck(1.0)
			_tell(before)
			if rules.phase == TableRules.MODE:
				events.table_rises.emit(rules.peak_share())

	func bank(id: String) -> float:
		var reached := rules.mult
		var pay := rules.bank(id)
		if pay > 0.0:
			events.table_chain_ended.emit(reached, pay)
		return pay

	# The time of the mode or the peak is over.
	func time_out() -> void:
		var before := rules.phase
		var reached := rules.mult
		var pay := rules.tick(TableRules.MODE_S)
		if reached > 0 and rules.mult == 0:
			events.table_chain_ended.emit(reached, pay)
		_tell(before)

	func _tell(before: String) -> void:
		if rules.phase != before:
			events.table_phase.emit(rules.phase)


func _eq(label: String, got: Variant, want: Variant) -> void:
	var _ok := t.eq(label, got, want)


func _near(label: String, got: float, want: float, tolerance: float) -> void:
	var _ok := t.near(label, got, want, tolerance)


func _check(label: String, ok: bool, detail := "") -> void:
	var _ok := t.check(label, ok, detail)


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(file: String) -> bool: return file.ends_with(".ogg")):
		var _dir := AceStub.install()
	_run.call_deferred()


func _run() -> void:
	WardenMusic.reset_for_tests()
	for park in PARKS:
		_paid_peak(park)
		_no_peak(park)
		_quick_peak(park)
		_unpaid_peak(park)
		_warden_takes(park)
		_rejoins(park)
		_on_the_seam(park)
		_mode_in_the_cadence(park)
		_broken_in_the_cadence(park)
		_a_guard_apart(park)
	await _landmark_waits()
	await _landmark_in_the_cadence()
	await _others_first()
	await _warden_then_rejoin()
	await _mode_in_an_ultimates_drop()
	await _no_gap_after_a_warden()
	await _the_parks_own_record()
	await _no_gap_after_the_parks_own_record()
	await _banked_peak()
	await _thrown_in_peak()
	await _piece_in_peak()
	await _one_long_loop()
	await _a_hit_in_the_band()
	quit(t.verdict())


# ---- The sequencer alone ----

func _band(park: String) -> Ace:
	var band := Ace.new("res://assets/music_ace/%s/manifest.json" % park)
	band.native_mode = true
	band.parameter_enabled = true
	band.parameters = {"threat": 0.0, "speed": 1.0, "chain": 0.0, "approach": 0.0, "armour": 1.0}
	band.start_level(0)
	_to(band, 2.3)
	return band


func _to(band: Ace, bars: float) -> void:
	band.step_native(int(bars * band.grid_bar))


# The game's own mixer does not write down what a voice comes to, so that is worked out here.
func _level(band: Ace, v: Ace.Voice) -> float:
	return v.effective_gain if band.native_mode else v.gain * v.swell * band.level * band.duck_level * band.pause_level


func _loud(band: Ace, stem: String, guest := false) -> float:
	var sum := 0.0
	for v: Ace.Voice in band.voices + band.fading:
		if v.stem == stem and v.guest.is_empty() != guest:
			sum += _level(band, v)
	return sum


# Everything that sounds, as the level of independent voices.
func _all(band: Ace) -> float:
	var sum := 0.0
	for v: Ace.Voice in band.voices + band.fading:
		sum += pow(_level(band, v), 2.0)
	return linear_to_db(sqrt(sum) + 1e-6)


# The frames at which sections came in, from a frame on.
func _came(band: Ace, from: int) -> Array[Array]:
	var out: Array[Array] = []
	for entry: Array in band.events_log:
		if entry[0] == "enter" and int(entry[1]) >= from:
			out.append([entry[2], int(entry[1]) - from])
	return out


func _names(came: Array[Array]) -> Array:
	return came.map(func(entry: Array) -> String: return entry[0])


# The quietest eighth of a bar over so many bars.
func _lowest(band: Ace, bars: int) -> float:
	var low := INF
	for i in bars * 8:
		_to(band, 0.125)
		low = minf(low, _all(band))
	return low


# Mode, five machines one by one, the peak, its second drop, and the cadence of a peak that paid.
func _paid_peak(park: String) -> void:
	var band := _band(park)
	var from := band.clock
	var bar_at := band.next_bar() - from
	band.start_table()
	_to(band, 1.0)
	_eq(park + ": a mode comes in on the next bar with the fight's entrance", _came(band, from), [["pivot", bar_at]])
	_to(band, 6.0)
	_eq(park + ": and is the fight's build from then on", [_names(_came(band, from)), band.table, band.mode], [["pivot", "build"], Ace.TABLE_BUILDS, "warden"])
	var tune: Array[float] = [_loud(band, "other")]
	var fight := _all(band)
	for machines in range(1, TableRules.PEAK_WRECKS):
		band.raise_table(float(machines) / TableRules.PEAK_WRECKS)
		_to(band, 5.5)
		tune.append(_loud(band, "other"))
		fight = maxf(fight, _all(band))
		var tight := machines * 2 >= TableRules.PEAK_WRECKS
		_check("%s: machine %d plays %s" % [park, machines, "with a second drummer" if tight else "one drummer"],
			band.section == ("telegraph" if tight else "build") and (_loud(band, "drums", true) > 0.5) == tight,
			"%s, second drummer %.2f" % [band.section, _loud(band, "drums", true)])
	var steps := range(1, tune.size()).map(func(i: int) -> bool: return tune[i] > tune[i - 1] + 0.01)
	_check(park + ": every machine brings the tune up", tune[0] > 0.1 and steps.all(func(up: bool) -> bool: return up), str(tune))
	from = band.clock
	var beat_at := band.next_beat(from + Ace.STOP_RAMP)
	_eq(park + ": the peak falls on the next beat", band.drop_table(), beat_at)
	band.step_native(beat_at - band.clock + band.grid_beat)
	_eq(park + ": as the drop", [_came(band, from), band.table], [[["drop", beat_at - from]], Ace.TABLE_DROPPED])
	var low := _lowest(band, 14)
	var bar := band.grid_bar
	_eq(park + ": four bars of it, eight of the whole band, and the drop again", _came(band, from).map(func(entry: Array) -> Array: return [entry[0], int(entry[1]) - beat_at + from]),
		[["drop", 0], ["build", bar * 4], ["drop", bar * 12]])
	_check(park + ": the peak is never quieter than the fight before it", low >= fight - SAME_DB, "fight %.1f dB, lowest of the peak %.1f dB" % [fight, low])
	from = band.clock
	bar_at = band.next_bar() - from
	band.end_table(true)
	_eq(park + ": a paid peak is still the table's until its cadence is over", band.table, Ace.TABLE_PAID)
	_to(band, 4.0)
	var length := band.section_frames("return")
	_eq(park + ": it ends on the cadence, then the park's music is back", _came(band, from), [["return", bar_at], ["calm", bar_at + length]])
	_eq(park + ": and the table has let go", [band.table, band.mode, band.misses], ["", "level", 0])


func _no_peak(park: String) -> void:
	for machines: int in [0, 4]:
		var band := _band(park)
		band.start_table()
		_to(band, 4.6)
		band.raise_table(float(machines) / TableRules.PEAK_WRECKS)
		_to(band, 2.0)
		var from := band.clock
		var bar_at := band.next_bar() - from
		band.end_table(machines > 0)
		_to(band, 1.5)
		_eq("%s: a mode that ends after %d machines goes back on the next bar" % [park, machines], [_came(band, from), band.table, band.mode], [[["calm", bar_at]], "", "level"])
		_to(band, 20.0)
		_eq("%s: and stays there" % park, [band.section, band.misses], ["calm", 0])


# A peak right after its mode, before the entrance has come in, while it plays, and while the build joins.
func _quick_peak(park: String) -> void:
	for wait: float in [0.1, 1.2, 2.0]:
		var band := _band(park)
		band.start_table()
		_to(band, wait)
		for machines in range(1, TableRules.PEAK_WRECKS):
			band.raise_table(float(machines) / TableRules.PEAK_WRECKS)
		var from := band.clock
		var at := band.drop_table()
		band.step_native(at - from + band.grid_beat)
		_to(band, 5.0)
		_eq("%s: a peak %.1f bars into the mode drops all the same" % [park, wait], [_names(_came(band, from)), at - from <= band.grid_beat + Ace.STOP_RAMP, band.misses], [["drop", "build"], true, 0])


func _unpaid_peak(park: String) -> void:
	var band := _band(park)
	band.start_table()
	_to(band, 3.0)
	var at := band.drop_table()
	band.step_native(at - band.clock + band.grid_bar * 5)
	band.end_table(false)
	var from := band.clock
	_to(band, 20.0)
	_eq(park + ": a peak without pay goes back without a cadence or another drop", [_names(_came(band, from)), band.table, band.misses], [["calm"], "", 0])


# A Warden takes the band in the mode, in the peak and in the cadence. The table can't move it from then on.
func _warden_takes(park: String) -> void:
	for when: String in [Ace.TABLE_BUILDS, Ace.TABLE_DROPPED, Ace.TABLE_PAID]:
		var band := _band(park)
		band.start_table()
		_to(band, 5.0)
		band.raise_table(0.67)
		_to(band, 2.0)
		if when != Ace.TABLE_BUILDS:
			band.step_native(band.drop_table() - band.clock + int(5.3 * band.grid_bar))
		if when == Ace.TABLE_PAID:
			band.end_table(true)
			_to(band, 1.2)
		var from := band.clock
		var bar_at := band.next_bar() - from
		band.commit_warden()
		band.raise_table(0.9)
		band.end_table(true)
		_to(band, 14.0)
		_eq("%s: a Warden takes the band from the table's %s" % [park, when], [_came(band, from), band.table, band.mode, band.warden_state, band.misses],
			[[["pivot", bar_at], ["build", bar_at + band.section_frames("pivot")]], "", "warden", "closed", 0])


# The band was away and comes back to a table that still runs.
func _rejoins(park: String) -> void:
	var band := _band(park)
	band.table_share = 4.0 / TableRules.PEAK_WRECKS
	band.start_level(band.clock, false, false, false, Ace.TABLE_BUILDS)
	_to(band, 7.0)
	_eq(park + ": back in a mode past its half, the second drummer plays", [band.table, band.section], [Ace.TABLE_BUILDS, "telegraph"])
	band.table_share = 1.0
	band.start_level(band.clock, false, false, false, Ace.TABLE_DROPPED)
	var from := band.clock
	_to(band, 15.0)
	_eq(park + ": back in a peak it drops after the whole band", [band.table, _names(_came(band, from)), band.misses], [Ace.TABLE_DROPPED, ["pivot", "build", "drop", "build"], 0])


# A machine beaten just before the build comes in, and in the milliseconds in which it joins, counts as one beaten in it.
func _on_the_seam(park: String) -> void:
	var levels: Array[float] = []
	for early: int in [-4000, 40000, 100]:
		var band := _band(park)
		band.start_table()
		_to(band, 0.9)
		band.step_native(band.next_bar(band.clock + band.grid_beat) - band.clock - early)
		band.raise_table(1.0 / TableRules.PEAK_WRECKS)
		_to(band, 6.0)
		levels.append(_loud(band, "other"))
	_near(park + ": a machine beaten in the entrance brings up the build's tune", levels[1], levels[0], 0.01)
	_near(park + ": and so does one beaten as the build joins", levels[2], levels[0], 0.01)


# Three new shots in the cadence of a peak that paid: the next mode starts from there.
func _mode_in_the_cadence(park: String) -> void:
	var band := _band(park)
	band.start_table()
	_to(band, 3.0)
	band.step_native(band.drop_table() - band.clock + band.grid_bar * 5)
	band.end_table(true)
	_to(band, 1.5)
	var from := band.clock
	band.start_table()
	_to(band, 20.0)
	_eq(park + ": a mode may start in the cadence of the last one", [_names(_came(band, from)), band.table, band.misses], [["pivot", "build"], Ace.TABLE_BUILDS, 0])


# A Warden who is not in the fight yet may take knocks in a mode: his guard moves nothing until he takes the band.
func _a_guard_apart(park: String) -> void:
	var band := _band(park)
	band.start_table()
	_to(band, 3.0)
	band.raise_table(0.8)
	@warning_ignore("return_value_discarded")
	band.follow_guard(0.0, false, false)
	var at := band.follow_guard(0.0, false, true)
	_to(band, 2.0)
	_eq(park + ": a guard apart from the table leaves its band alone", [at, band.section, band.table], [-1, "telegraph", Ace.TABLE_BUILDS])


# A Warden's gate that opens in the cadence, without a fight before it, still leads back to the park.
func _broken_in_the_cadence(park: String) -> void:
	var band := _band(park)
	band.start_table()
	_to(band, 3.0)
	band.step_native(band.drop_table() - band.clock + band.grid_bar * 5)
	band.end_table(true)
	_to(band, 1.5)
	band.warden_broken()
	_to(band, 40.0)
	_eq(park + ": a Warden's fall in the cadence ends in the park's music", [band.table, band.mode, band.section in Ace.SHELF_CLIPS, band.misses], ["", "level", true, 0])


# ---- The game's Audio ----

# The band plays from its recordings: a hard blow pushes its bass and its tune back, and not its drums.
func _a_hit_in_the_band() -> void:
	var game := _boot()
	var audio := game.audio
	var machine := Node3D.new()
	root.add_child(machine)
	audio.stand_in_device()
	audio.engine.band_muted = true
	game.events.enemy_struck.emit(machine, "ram", 200.0)
	var now := audio.music_dsp.snapshot()
	var stems: Array = now["stems_db"]
	_eq("a hard blow makes its room in the recorded band's stems", [audio.band_on_players(), stems.size(), stems.all(func(db: float) -> bool: return db < -3.0), now["kick_db"]], [true, 2, true, 0.0])
	machine.queue_free()
	await _close(game)


func _boot() -> Rig:
	var game := Rig.new()
	game.setup(root)
	_play(game.audio, 2.3)
	return game


func _close(game: Rig) -> void:
	game.queue_free()
	await process_frame


func _play(audio: Audio, bars: float) -> void:
	audio.advance_music(int(bars * audio.ace.grid_bar))


func _pack(audio: Audio) -> String:
	var pack: String = audio.music_state()["pack"]
	return pack.replace("-", "_")


func _now(audio: Audio) -> Array[String]:
	return [_pack(audio), audio.ace.table, audio.ace.section]


# A landmark reached in the mode waits until the paid peak has had its cadence. One that plays as the mode starts gives way.
func _landmark_waits() -> void:
	var game := _boot()
	var audio := game.audio
	var table := Table.new(game.events)
	table.shoot("a")
	table.shoot("b")
	_play(audio, 1.0)
	_eq("two shots leave the park's music", _now(audio), ["spillway", "", "calm"])
	table.shoot("c")
	_play(audio, 2.5)
	_eq("the third brings the fight's build", _now(audio), ["spillway", Ace.TABLE_BUILDS, "build"])
	audio.landmark_moment(DAM, 1.0)
	table.beat(2)
	_play(audio, 2.2)
	_eq("a landmark waits for the table", [_now(audio), audio.moment_live()], [["spillway", Ace.TABLE_BUILDS, "build"], true])
	var early := _loud(audio.ace, "other")
	table.beat(3)
	var fight := -INF
	for i in 12:
		_play(audio, 0.25)
		fight = maxf(fight, _all(audio.ace))
	_check("five machines bring the second drummer and more of the tune", audio.ace.section == "telegraph" and _loud(audio.ace, "other") > early + 0.05 and _loud(audio.ace, "drums", true) > 0.3,
		"%s, tune %.2f then %.2f, second drummer %.2f" % [audio.ace.section, early, _loud(audio.ace, "other"), _loud(audio.ace, "drums", true)])
	var from := audio.ace.clock
	table.beat(1)
	_play(audio, 0.55)
	_eq("the sixth machine is the peak", [_now(audio), _names(_came(audio.ace, from))], [["spillway", Ace.TABLE_DROPPED, "drop"], ["drop"]])
	var low := INF
	for i in 20:
		_play(audio, 0.25)
		low = minf(low, _all(audio.ace))
	_check("the peak is not quieter than the fight before it", low >= fight - SAME_DB, "fight %.1f dB, lowest of the peak %.1f dB" % [fight, low])
	_eq("the whole band follows the drop", _now(audio), ["spillway", Ace.TABLE_DROPPED, "build"])
	var band := audio.ace
	from = band.clock
	table.time_out()
	_play(audio, 1.3)
	_eq("the paid peak ends on the cadence", _now(audio), ["spillway", Ace.TABLE_PAID, "return"])
	_play(audio, 2.5)
	_eq("then the landmark has the band", [_pack(audio), audio.ace.table, _names(_came(band, from)), band.misses], [DAM_PACK, "", ["return"], 0])
	table.mode()
	_play(audio, 3.0)
	_eq("a mode takes the band from a landmark that plays", _now(audio), ["spillway", Ace.TABLE_BUILDS, "build"])
	audio.landmark_moment(DAM, 0.0)
	table.time_out()
	_play(audio, 1.5)
	_eq("a mode without a peak gives the park its music back", [_now(audio), audio.ace.misses], [["spillway", "", "calm"], 0])
	await _close(game)


# A landmark reached while the cadence of a paid peak plays waits for its end.
func _landmark_in_the_cadence() -> void:
	var game := _boot()
	var audio := game.audio
	var table := Table.new(game.events)
	table.mode()
	_play(audio, 1.5)
	table.beat(TableRules.PEAK_WRECKS)
	_play(audio, 1.5)
	table.time_out()
	_play(audio, 1.2)
	audio.landmark_moment(DAM, 1.0)
	_play(audio, 1.1)
	_eq("a landmark reached in the cadence lets it end", _now(audio), ["spillway", Ace.TABLE_PAID, "return"])
	_play(audio, 2.0)
	_eq("and has the band after it", _pack(audio), DAM_PACK)
	await _close(game)


# A champion, a mini-boss, the radio and an ultimate take the band in a mode, and the mode has it back after them.
func _others_first() -> void:
	var game := _boot()
	var audio := game.audio
	var table := Table.new(game.events)
	table.mode()
	_play(audio, 2.5)
	var champion := Node3D.new()
	champion.set_meta(&"elite_affix", "swift")
	root.add_child(champion)
	game.events.enemy_spawned.emit(champion, "chaser")
	_play(audio, 1.5)
	table.beat(1)
	_check("a champion takes the band from the mode", _pack(audio).contains("champion") and audio.ace.table == "", _pack(audio))
	champion.queue_free()
	await process_frame
	_play(audio, 2.5)
	_eq("the mode has it back from the champion", _now(audio).slice(0, 2), ["spillway", Ace.TABLE_BUILDS])
	var boss := Node3D.new()
	root.add_child(boss)
	game.events.enemy_spawned.emit(boss, CRANE)
	_play(audio, 1.5)
	table.beat(1)
	_play(audio, 0.5)
	_eq("a mini-boss takes the band from the mode", [_pack(audio), audio.ace.table], ["anthem_gate_crane", ""])
	boss.queue_free()
	await process_frame
	_play(audio, 2.5)
	_eq("the mode has it back from the mini-boss", _now(audio).slice(0, 2), ["spillway", Ace.TABLE_BUILDS])
	_check("the radio plays", audio.radio_play("roam-1-2", "roam-1-2", false))
	_play(audio, 1.5)
	table.beat(1)
	_eq("the radio keeps the band in a mode", [_pack(audio) == "spillway", audio.ace.table], [false, ""])
	audio.radio_release()
	_play(audio, 2.5)
	_eq("the mode has it back from the radio", _now(audio).slice(0, 2), ["spillway", Ace.TABLE_BUILDS])
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 1.0)
	_play(audio, 0.5)
	table.beat(3)
	_play(audio, 0.2)
	_check("a peak in an ultimate leaves the ultimate alone", not audio.ace_playing() and table.rules.phase == TableRules.PEAK, _pack(audio))
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_play(audio, 7.5)
	_eq("the peak has the band after it", [_now(audio).slice(0, 2), audio.ace.misses], [["spillway", Ace.TABLE_DROPPED], 0])
	await _close(game)


# A Warden takes the band in a mode, and the mode has it back when the fight's way home is over.
func _warden_then_rejoin() -> void:
	var game := _boot()
	var audio := game.audio
	var table := Table.new(game.events)
	table.mode()
	_play(audio, 2.5)
	game.events.warden_engaged.emit(1)
	_play(audio, 1.2)
	table.beat(4)
	_play(audio, 1.5)
	_eq("a Warden takes the band from the mode", [_now(audio), audio.ace.mode, audio.ace.warden_state], [["spillway", "", "build"], "warden", "closed"])
	game.events.beacon_unsealed.emit(1)
	_play(audio, 1.5)
	_eq("the mode leaves the Warden's fall alone", [audio.ace.table, audio.ace.mode], ["", "piece"])
	var bars := 0
	while audio.ace.table == "" and bars < 20:
		_play(audio, 1.0)
		bars += 1
	_play(audio, 7.0)
	_eq("the mode has the band back after the Warden", _now(audio), ["spillway", Ace.TABLE_BUILDS, "telegraph"])
	_check("with its tune", _loud(audio.ace, "other") > 0.3, "%.2f after %d bars" % [_loud(audio.ace, "other"), bars])
	_eq("no voice ran out", audio.ace.misses, 0)
	await _close(game)


# Three shots while an ultimate's drop plays: the drop is heard out, then the mode has the band.
func _mode_in_an_ultimates_drop() -> void:
	var game := _boot()
	var audio := game.audio
	var table := Table.new(game.events)
	game.events.ultimate_started.emit("test_ultimate", "", Vector3.ZERO, Vector3.ZERO, 1.0)
	_play(audio, 1.0)
	game.events.ultimate_landed.emit("test_ultimate", Vector3.ZERO, 1, 100.0)
	_play(audio, 0.5)
	table.mode()
	_play(audio, 1.2)
	_eq("a mode leaves an ultimate's drop alone", [audio.engine.in_drop(), audio.ace_playing()], [true, false])
	_play(audio, 6.5)
	_eq("and has the band after it", _now(audio).slice(0, 2), ["spillway", Ace.TABLE_BUILDS])
	await _close(game)


# The table has the band back from a Warden's way home without a silent bar.
func _no_gap_after_a_warden() -> void:
	for phase: String in [TableRules.MODE, TableRules.PEAK]:
		var game := _boot()
		var audio := game.audio
		var table := Table.new(game.events)
		table.mode()
		_play(audio, 2.5)
		game.events.warden_engaged.emit(1)
		_play(audio, 3.0)
		if phase == TableRules.PEAK:
			table.beat(TableRules.PEAK_WRECKS)
		game.events.beacon_unsealed.emit(1)
		_eq("%s: no silence while the band comes back from a Warden" % phase, [_silence(audio, 24.0), audio.ace.table], [0, phase])
		await _close(game)


# The radio plays the Warden's record of this same park in a mode: the mode, then the park, have the band back from it.
func _the_parks_own_record() -> void:
	var game := _boot()
	var audio := game.audio
	var table := Table.new(game.events)
	table.mode()
	_play(audio, 2.5)
	_check("the park's own Warden record plays", audio.radio_play("warden-1-1", "warden-1-1", false))
	_play(audio, 3.0)
	_eq("and the table has no lead in it", audio.ace.table, "")
	audio.radio_release()
	_play(audio, 2.5)
	_eq("the mode has it back from that record", _now(audio).slice(0, 2), ["spillway", Ace.TABLE_BUILDS])
	table.time_out()
	_play(audio, 8.0)
	_eq("and the park after the mode", [audio.ace.mode, audio.ace.table], ["level", ""])
	await _close(game)


# Switched off, that record sounds on until the park's tune is back.
func _no_gap_after_the_parks_own_record() -> void:
	var game := _boot()
	var audio := game.audio
	_play(audio, 2.5)
	_check("the park's own Warden record plays outside a mode", audio.radio_play("warden-1-1", "warden-1-1", false))
	_play(audio, 3.0)
	audio.radio_release()
	_eq("no silence after the park's own Warden record", [_silence(audio, 4.0), audio.ace.mode], [0, "level"])
	await _close(game)


# The pot is banked late in the peak and no machine is beaten after it: the chain ends with nothing, but the peak paid.
# One that is banked before the peak says nothing about it.
func _banked_peak() -> void:
	for late: bool in [true, false]:
		var game := _boot()
		var audio := game.audio
		var table := Table.new(game.events)
		table.mode()
		_play(audio, 2.5)
		table.beat(TableRules.PEAK_WRECKS - (0 if late else 1))
		_play(audio, 2.0)
		var paid := table.bank("a")
		if not late:
			table.beat(1)
			var _lost := table.rules.lose()
			_play(audio, 2.0)
		var from := audio.ace.clock
		table.time_out()
		_play(audio, 4.0)
		_eq("a pot banked %s the peak %s" % ["in" if late else "before", "brings its cadence" if late else "brings none"],
			[paid > 0.0, table.rules.phase, "return" in _names(_came(audio.ace, from))], [true, "", late])
		await _close(game)


# A machine thrown through a shot is all that the peak pays. One thrown before the peak says nothing about it.
func _thrown_in_peak() -> void:
	for late: bool in [true, false]:
		var game := _boot()
		var audio := game.audio
		var table := Table.new(game.events)
		table.mode()
		_play(audio, 2.5)
		if not late:
			table.shoot("d", true)
		table.beat(TableRules.PEAK_WRECKS)
		_play(audio, 2.0)
		if late:
			table.shoot("d", true)
		var _lost := table.rules.lose()
		_play(audio, 2.0)
		var from := audio.ace.clock
		table.time_out()
		_play(audio, 4.0)
		_eq("a throw through a shot %s the peak %s" % ["in" if late else "before", "brings its cadence" if late else "brings none"],
			[table.rules.phase, "return" in _names(_came(audio.ace, from))], ["", late])
		await _close(game)


# The ball fetches the piece, which is all that the peak pays. One that is left lying brings nothing.
func _piece_in_peak() -> void:
	for fetched: bool in [true, false]:
		var game := _boot()
		var audio := game.audio
		var table := Table.new(game.events)
		table.mode()
		_play(audio, 2.5)
		table.beat(TableRules.PEAK_WRECKS)
		table.rules.bring("e")
		_play(audio, 2.0)
		table.shoot("e" if fetched else "d")
		var _lost := table.rules.lose()
		_play(audio, 2.0)
		var from := audio.ace.clock
		table.time_out()
		_play(audio, 4.0)
		_eq("a piece %s" % ("fetched in the peak brings its cadence" if fetched else "nobody fetches brings none"),
			[table.rules.phase, "return" in _names(_came(audio.ace, from))], ["", fetched])
		await _close(game)


# A park whose tune is one long loop keeps it through a mode and a peak. Only the parks beyond the last stage have one.
func _one_long_loop() -> void:
	ParkDefs.reset(ParkDefs.PARKS, true)
	var game := _boot()
	var audio := game.audio
	game.flow.enter_stage(7, Vector3.ZERO, false)
	_play(audio, 4.0)
	var from := audio.ace.clock
	var table := Table.new(game.events)
	table.mode()
	var silent := _silence(audio, 3.0)
	table.beat(TableRules.PEAK_WRECKS)
	silent += _silence(audio, 3.0)
	table.time_out()
	silent += _silence(audio, 4.0)
	_eq("a park of one long loop plays on through the table's mode", [audio.ace.flat, silent, _came(audio.ace, from)], [true, 0, []])
	audio.begin_moment("jukebox", "bay_jukebox", "secret-after-hours")
	_play(audio, 3.0)
	var jukebox := _pack(audio)
	table = Table.new(game.events)
	table.mode()
	_play(audio, 3.0)
	table.time_out()
	_play(audio, 4.0)
	_eq("and so does a jukebox tune there", [jukebox, _pack(audio)], ["secret_after_hours", "secret_after_hours"])
	await _close(game)
	ParkDefs.reset()


# Steps of 1024 frames in which the band can't be heard.
func _silence(audio: Audio, bars: float) -> int:
	var silent := 0
	for i in int(bars * audio.ace.grid_bar / 1024.0):
		audio.advance_music(1024)
		silent += int(not audio.ace.is_heard())
	return silent

extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const WardenMusic := preload("res://src/presentation/warden_music.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# The rise and fall of a Warden's fight music (warden_music.gd), read from the sequencer's voices.
# The stub tone tree stands in where the recordings are not on disk.

const HARD := {"volume_db": 0.0, "lowpass_hz": null}

var t := T.new("warden_music_test")
var _real := true


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		_real = false
	_dam()
	_every_park()
	_bass_in_the_drop()
	_made_kicks()
	_back_in_fight()
	_fall()
	_bed_after_the_fall()
	_rise_after_the_fall()
	_way_home()
	_guests()
	_breath()
	WardenMusic.reset_for_tests()
	quit(t.verdict())


func _fight(park := "spillway") -> Ace:
	var band := Ace.new("res://assets/music_ace/%s/manifest.json" % park)
	band.native_mode = true
	band.start_level(0, true)
	return band


func _to(band: Ace, bars: float) -> void:
	band.step_native(int(bars * int(band.clips["build"]["bar"])))


func _loud(band: Ace, stem: String, guest := false) -> float:
	var sum := 0.0
	for v: Ace.Voice in band.voices + band.fading:
		if v.stem == stem and v.guest.is_empty() != guest:
			sum += v.effective_gain
	return sum


func _guest(more: Dictionary) -> Dictionary:
	var row := {"pack": "boss_brindle", "clip": "build", "stem": "drums"}
	row.merge(HARD)
	row.merge(more, true)
	return row


# Everything that sounds, as the level of independent voices.
func _all(band: Ace) -> float:
	var sum := 0.0
	for v: Ace.Voice in band.voices + band.fading:
		sum += v.effective_gain * v.effective_gain
	return linear_to_db(sqrt(sum) + 1e-6)


# The dam's fight from the entrance to the way home.
func _dam() -> void:
	WardenMusic.reset_for_tests()
	var band := _fight()
	_to(band, 0.5)
	t.check("the entrance has no tune and only a far drum", band.section == "pivot" and _loud(band, "other") == 0.0 and _loud(band, "drums") < 0.3 and _loud(band, "bass") > 0.9,
		"%s other %.2f drums %.2f bass %.2f" % [band.section, _loud(band, "other"), _loud(band, "drums"), _loud(band, "bass")])
	_to(band, 1.0)
	t.check("the tune waits while the drums come nearer", band.section == "build" and _loud(band, "other") == 0.0 and _loud(band, "drums") < 0.45, "%s %.2f %.2f" % [band.section, _loud(band, "other"), _loud(band, "drums")])
	_to(band, 4.5)
	var fight := _all(band)
	t.check("then the whole band plays, held back", _loud(band, "other") > 0.5 and _loud(band, "other") < 0.65 and is_equal_approx(_loud(band, "drums"), _loud(band, "bass")), "other %.2f" % _loud(band, "other"))
	band.set_warden_state("telegraph")
	_to(band, 1.0)
	var second := _loud(band, "drums", true)
	_to(band, 4.0)
	t.check("a second drummer climbs in as the guard gives", second > 0.1 and second < 0.6 and _loud(band, "drums", true) > 0.95, "%.2f then %.2f" % [second, _loud(band, "drums", true)])
	band.set_warden_state("open")
	_to(band, 2.0)
	t.check("the guard breaks: the park's tune alone", band.section == "open" and _loud(band, "drums") + _loud(band, "bass") + _loud(band, "other") + _loud(band, "drums", true) == 0.0 and _loud(band, "other", true) > 1.0,
		"%s tune %.2f" % [band.section, _loud(band, "other", true)])
	# The hit lands a tenth of a beat into one, so nearly a whole beat is left for the fill.
	band.step_native(band.next_beat() - band.clock + band.grid_beat / 10)
	var wait: int = band.follow_guard(0.0, false, true) - band.clock
	band.step_native(wait / 2)
	t.check("a drum fill leads into the drop", _loud(band, "drums", true) > 0.5, "%.2f" % _loud(band, "drums", true))
	band.step_native(wait - wait / 2 + 2)
	t.eq("the drop falls on its beat", band.section, "drop")
	t.eq("the first beat belongs to the deep hit", band.voices.filter(func(v): return not v.guest.is_empty() and v.effective_gain > 0.0 and v.stem == "drums").size(), 1)
	_to(band, 1.0)
	t.check("the drop stands at least 5 dB above the fight", _all(band) - fight >= 5.0, "%.1f dB" % (_all(band) - fight))
	_to(band, 4.0)
	t.check("the fight goes on held back, with its tune", band.section == "build" and is_equal_approx(_loud(band, "other"), _loud(band, "drums")) and absf(_all(band) - fight) < 0.1, "%s %.1f dB" % [band.section, _all(band) - fight])
	band.warden_broken()
	_to(band, 1.5)
	t.eq("the Warden falls into the breath", band.section, "break")
	while band.section != "home" and band.clock < 60 * Ace.RATE:
		band.step_native(1024)
	_to(band, 0.5)
	t.check("the way home opens on the park's tune", band.section == "home" and _loud(band, "other") > 0.9 and _loud(band, "drums") < 0.9 and _loud(band, "bass") > 0.4, "%s %.2f %.2f" % [band.section, _loud(band, "other"), _loud(band, "drums")])
	_to(band, 3.0)
	t.check("and its drums come after", is_equal_approx(_loud(band, "drums"), 1.0), "%.2f" % _loud(band, "drums"))
	t.eq("no voice ran out", band.misses, 0)


# An ultimate takes the music in the middle of a fight. The band comes back at the fight's level.
func _back_in_fight() -> void:
	WardenMusic.reset_for_tests()
	for park in ["spillway", "highdraft"]:
		var band := Ace.new("res://assets/music_ace/%s/manifest.json" % park)
		band.native_mode = true
		band.start_level(0, true, false, true)
		for part in ["pivot", "build"]:
			_to(band, 0.6)
			t.check("%s comes back into a running fight without an entrance: %s" % [park, part], band.section == part and _loud(band, "other") > 0.5 and _loud(band, "other") < 0.65 and _loud(band, "drums") > 0.5, "%s other %.2f drums %.2f" % [band.section, _loud(band, "other"), _loud(band, "drums")])
			_to(band, 0.6)
		band.start_level(band.clock, true)
		_to(band, 0.6)
		t.check(park + " has its entrance again in the next fight", _loud(band, "drums") < 0.3, "%.2f" % _loud(band, "drums"))


# As the game plays it: the Warden's fall takes the band's own tune away until the closing chord,
# and thin armour takes it away in the fight. The park's tune is all there is then, so it stays.
func _fall() -> void:
	WardenMusic.reset_for_tests()
	for park: String in WardenMusic.ROWS:
		for armour in [1.0, 0.1]:
			var band := _fight(park)
			var now := {"threat": 0.2, "chain": 0.0, "approach": 0.0, "armour": armour}
			band.commit_parameters(0, now, false, false, "beat")
			_to(band, 8.0)
			band.set_warden_state("open")
			_to(band, 2.0)
			var open := _loud(band, "other", true)
			band.commit_parameters(band.clock, now, true, false, "warden_broken")
			band.warden_broken()
			_to(band, 2.0)
			t.check("%s keeps its tune through the Warden's fall, armour %.1f" % [park, armour], band.section == "break" and open > 1.0 and _loud(band, "other", true) > 0.1, "%s open %.2f fall %.2f" % [band.section, open, _loud(band, "other", true)])


# The band's own drums lead out of the relief into the closing chord: none at first, near whole at the end, and on its bars.
func _rise_after_the_fall() -> void:
	WardenMusic.reset_for_tests()
	for park: String in WardenMusic.ROWS:
		var band := _fight(park)
		_to(band, 8.0)
		band.warden_broken()
		while band.section != "break" and band.clock < 60 * Ace.RATE:
			band.step_native(1024)
		var bar := int(band.clips["build"]["bar"])
		var dull := band.voices.filter(func(v: Ace.Voice) -> bool: return v.stem == "drums" and v.lp_hz > 0.0)
		var _clear := t.eq("%s's hit of the fall is not dulled" % park, dull.size(), 0)
		_to(band, 0.9)
		var first := _loud(band, "drums", true)
		_to(band, 2.9)
		var last := _loud(band, "drums", true)
		var drums: Array = band.voices.filter(func(v: Ace.Voice) -> bool: return v.stem == "drums" and v.guest.get("clip", "") == "build")
		var _ok := t.check("%s's drums lead out of the relief" % park, band.section == "break" and first < 0.25 and last > 0.6, "%s first %.2f last %.2f" % [band.section, first, last])
		var entry := int(band.clips["build"]["entry"])
		var near := int(Ace.RATE * 0.01)
		_ok = t.eq("%s's drums keep the band's beat" % park, drums.map(func(v: Ace.Voice) -> bool: return posmod(v.pos - entry - band.clock + band.origin + near, bar) <= 2 * near), [true])


# The rendered relief from the moment the hit has rung out on: first the soft bed alone, about 5 dB under the level the
# park is rolled at, then with the drums up to the closing chord, which
# itself stands some 5 dB over rolling. Never a hole, and no lower with a card open.
func _bed_after_the_fall() -> void:
	if not _real:
		t.skip("the bed after a fall", "the band's files are not here, and the stand-in tones have no level of their own")
		return
	for park: String in WardenMusic.ROWS:
		var band := Ace.new("res://assets/music_ace/%s/manifest.json" % park)
		var bar := int(band.clips["build"]["bar"])
		band.parameter_enabled = true
		band.parameters = {"threat": 0.0, "speed": 1.0, "chain": 0.0, "approach": 0.0, "armour": 1.0}
		band.start_level(0)
		band.render(bar * 4)
		var roll := _heard(band, bar * 8) + MixRows.state_db("roam", "Music")
		var beds := []
		for case in ["alone", "card", "call"]:
			band = Ace.new("res://assets/music_ace/%s/manifest.json" % park)
			band.start_level(0, true)
			band.render(bar * 6)
			band.warden_broken()
			while band.section != "break" and band.clock < bar * 9:
				band.render(bar / 16)
			band.render(bar)
			band.pause_gain = 0.45 if case == "card" else 1.0
			if case == "call":
				band.duck(0.6, 30.0)
			beds.append(range(11).map(func(_i): return _heard(band, bar / 4)))
			t.check(park + " still lies in the breath", band.section == "break")
		var mean := func(levels: Array) -> float: return levels.reduce(func(a, b): return a + b) / levels.size()
		var alone: float = mean.call(beds[0])
		var alone_bed: Array = beds[0]
		var soft: float = mean.call(alone_bed.slice(0, 3))
		var risen: float = mean.call(alone_bed.slice(8))
		t.check(park + " has a soft bed after the fall", soft <= roll - 1.0 and soft >= roll - 7.5,
			"rolling %.1f bed %.1f" % [roll, soft])
		var _rises := t.check(park + " climbs out of it", risen >= soft + 1.5 and risen <= roll + 4.0, "bed %.1f risen %.1f rolling %.1f, each quarter bar %s" % [soft, risen, roll, alone_bed.map(func(v: float) -> float: return snappedf(v, 0.1))])
		# -34 here is the -36 LUFS of the game, whose fader and hits lie on top.
		var low: float = beds.map(func(levels): return levels.min()).min()
		t.check(park + " keeps its bed under a card and a call, without a hole", low >= -34.0 and beds.slice(1).all(func(levels): return absf(mean.call(levels) - alone) < 0.5),
			"bed %.1f with a card %.1f with a call %.1f, lowest quarter bar %.1f" % [alone, mean.call(beds[1]), mean.call(beds[2]), low])


# The band never falls away as it turns from the return into the way home, with whole armour or thin.
func _way_home() -> void:
	if not _real:
		t.skip("the way home", "the band's files are not here, and the stand-in tones have no level of their own")
		return
	for park: String in WardenMusic.ROWS:
		for armour in [1.0, 0.2]:
			var band := Ace.new("res://assets/music_ace/%s/manifest.json" % park)
			var bar := int(band.clips["build"]["bar"])
			band.parameter_enabled = true
			band.parameters = {"threat": 0.0, "speed": 1.0, "chain": 0.0, "approach": 0.0, "armour": armour}
			band.start_level(0, true)
			band.render(bar * 6)
			band.warden_broken()
			var levels := {"return": [], "home": []}
			while band.section != "home" and band.clock < bar * 24:
				var into: Array = levels["return"] if band.section == "return" else []
				into.append(_heard(band, bar / 4))
			for part in 12:
				levels["home"].append(_heard(band, bar / 4))
			var back: float = levels["return"].reduce(func(a, b): return a + b, 0.0) / maxi(levels["return"].size(), 1)
			t.check("%s holds its level on the way home, armour %.1f" % [park, armour], band.section == "home" and levels["home"].min() >= back - 9.0,
				"return %.1f, home %s" % [back, levels["home"].map(func(v): return snappedf(v - back, 0.1))])


# Six parks, one shape: a quiet start, a fight with room above it, a breath with the park's tune
# and a drop above the fight. Only the dam brings a tune from another pack into its drop.
func _every_park() -> void:
	WardenMusic.reset_for_tests()
	for park: String in WardenMusic.ROWS:
		var band := _fight(park)
		_to(band, 0.5)
		var start := _all(band)
		_to(band, 7.0)
		var fight := _all(band)
		band.set_warden_state("open")
		_to(band, 2.0)
		var alone := _loud(band, "drums") + _loud(band, "bass") + _loud(band, "other") + _loud(band, "drums", true)
		var tune := _loud(band, "other", true)
		band.drop_now()
		_to(band, 0.7)
		var tunes: Array = band.voices.filter(func(v): return not v.guest.is_empty() and v.stem != "drums" and v.guest["pack"] != park)
		t.check(park + " starts quiet, breathes and drops", start > -40.0 and start < fight and alone == 0.0 and tune > 1.0 and band.section == "drop" and _all(band) - fight >= 4.0 and tunes.is_empty() == (park != "spillway") and band.misses == 0,
			"start %.1f fight %.1f band in the breath %.2f tune %.2f %s %.1f other tunes %d" % [start, fight, alone, tune, band.section, _all(band), tunes.size()])


# The rendered bass of World 1's drops, against the same fight's. A pack's own drop can be written without one.
func _bass_in_the_drop() -> void:
	WardenMusic.reset_for_tests()
	for park in ["spillway", "cable_reach"]:
		var band := Ace.new("res://assets/music_ace/%s/manifest.json" % park)
		var bar := int(band.clips["build"]["bar"])
		band.solo = ["bass"]
		band.start_level(0, true)
		band.render(bar * 6)
		var fight := _heard(band, bar * 2)
		band.set_warden_state("open")
		band.render(bar * 2)
		band.drop_now()
		while band.section != "drop" and band.clock < bar * 14:
			band.render(bar / 16)
		var drop := _heard(band, bar)
		t.check("%s has a bigger bass in its drop than in its fight" % park, band.section == "drop" and drop - fight >= 3.0, "%s fight %.1f drop %.1f" % [band.section, fight, drop])


# The kicks the game makes for World 3's drops: one on every beat of the band, low, and gone with the drop.
func _made_kicks() -> void:
	WardenMusic.reset_for_tests()
	for park: String in ["highdraft", "highdraft_crown"]:
		var band := Ace.new("res://assets/music_ace/%s/manifest.json" % park)
		band.start_level(0, true)
		var beat := int(band.clips["drop"]["beat"])
		var short := floori(beat / 20.0)
		var hit_len := floori(beat / 5.0)
		var tail_len := floori(beat / 2.5)
		_run_on(band, beat * 24)
		var _at := band.drop_now()
		while band.section != "drop" and band.clock < beat * 48:
			_run_on(band, 64)
		for v: Ace.Voice in band.voices + band.fading:
			if not v.guest.has("midi"):
				v.gain = 0.0
				v.target = 0.0
		_run_on(band, posmod(band.origin - band.clock, beat) + beat - short)
		var off := 0
		var turns := 0
		for i in 11:
			var before := _heard(band, short)
			var hit := _heard(band, hit_len)
			_run_on(band, short)
			var tail := band.render(tail_len)
			for k in range(1, tail.size()):
				turns += int((tail[k - 1].x < 0.0) != (tail[k].x < 0.0))
			_run_on(band, beat - short * 2 - hit_len - tail_len)
			off += int(before > -50.0 or hit < -25.0)
		var hz := turns / 2.0 / (11.0 * (tail_len) / Ace.RATE)
		var _low := t.check("%s's drop has a low kick on every beat" % park, band.section == "drop" and off == 0 and absf(hz - 49.0) < 2.0, "%s, %d of 11 off, tail at %.1f Hz" % [band.section, off, hz])
		while band.section == "drop" and band.clock < beat * 96:
			_run_on(band, beat)
		_run_on(band, beat)
		var _gone := t.eq(park + "'s kick goes with the drop", band.voices.filter(func(v: Ace.Voice) -> bool: return v.guest.has("midi")).size(), 0)


func _run_on(band: Ace, frames: int) -> void:
	var _sound := band.render(frames)


func _heard(band: Ace, frames: int) -> float:
	var sum := 0.0
	for part in 16:
		var slice: PackedVector2Array = band.render(frames / 16)
		for i in slice.size():
			sum += slice[i].length_squared()
	return 10.0 * log(sum / frames + 1e-9) / log(10.0)


func _guests() -> void:
	WardenMusic.stand_in = {"spillway": {"guests": {"telegraph": [_guest({"swell": [-20.0, 0.0, 0.0, 2.0]})]}}}
	var band := _fight()
	_to(band, 5)
	t.eq("no guest before its section", _loud(band, "drums", true), 0.0)
	var origin := band.origin
	band.set_warden_state("telegraph")
	_to(band, 0.5)
	var early := _loud(band, "drums", true)
	_to(band, 3)
	t.check("a guest climbs in with its section", early > 0.0 and early < 0.5 and is_equal_approx(_loud(band, "drums", true), 1.0), "early %.2f late %.2f" % [early, _loud(band, "drums", true)])
	var own: Ace.Voice = band.voices.filter(func(v): return v.stem == "drums" and v.guest.is_empty())[0]
	var guest: Ace.Voice = band.voices.filter(func(v): return not v.guest.is_empty())[0]
	var bar := int(band.clips["build"]["bar"])
	t.eq("on the same place of the bar as the band", posmod(guest.pos - own.pos, bar), 0)
	_to(band, 40)
	t.eq("a guest's loop never moves the band's bars", posmod(band.origin - origin, bar), 0)
	band.stop()
	_to(band, 0.1)
	t.eq("a guest stops with the band", _loud(band, "drums", true), 0.0)
	t.eq("and no voice ran out", band.misses, 0)
	WardenMusic.stand_in = {"spillway": {"guests": {"telegraph": [_guest({"pack": "no_such_pack"})]}}}
	band = _fight()
	band.set_warden_state("telegraph")
	_to(band, 4)
	t.check("a missing guest leaves the band whole", band.ready() and band.section == "telegraph" and band.voices.size() == 3, band.missing)


func _breath() -> void:
	var tune := _guest({"pack": "roam_spillway", "clip": "calm", "stem": "other"})
	WardenMusic.stand_in = {"spillway": {"ring": {"drums": 1.0, "bass": 1.0, "other": 1.0}, "guests": {"open": [tune], "break": [tune]}}}
	var band := _fight()
	_to(band, 9)
	band.set_warden_state("open")
	_to(band, 0.75)
	t.check("the band rings out under the breath", band.section == "open" and _loud(band, "drums") > 0.05 and _loud(band, "other", true) > 0.9, "%s drums %.2f" % [band.section, _loud(band, "drums")])
	_to(band, 1.0)
	t.eq("then only the park's tune is left", [_loud(band, "drums"), _loud(band, "bass"), _loud(band, "other")], [0.0, 0.0, 0.0])
	# Broken twice within ten seconds, the second time while the first still rings.
	band.drop_now()
	_to(band, 1.5)
	t.eq("a hit into the breath drops", band.section, "drop")
	band.set_warden_state("open")
	_to(band, 0.6)
	band.drop_now()
	_to(band, 0.05)
	t.check("the next hit ends what still rings", _loud(band, "bass") < 0.01, "%.3f" % _loud(band, "bass"))
	_to(band, 1.0)
	t.check("and the second drop is whole", band.section == "drop" and is_equal_approx(_loud(band, "bass"), 1.0), "%s %.2f" % [band.section, _loud(band, "bass")])
	band.set_warden_state("open")
	_to(band, 1.5)
	var place: int = band.voices[0].pos
	band.warden_broken()
	_to(band, 1.0)
	t.check("the tune goes on into the Warden's fall", band.section == "break" and absi(band.voices[0].pos - place - int(band.clips["build"]["bar"])) <= 1, "%s %d" % [band.section, band.voices[0].pos - place])
	band.stop()
	_to(band, 0.05)
	t.eq("a death stops everything", _loud(band, "other", true) + _loud(band, "drums") + _loud(band, "bass"), 0.0)

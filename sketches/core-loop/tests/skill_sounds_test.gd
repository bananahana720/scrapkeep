extends SceneTree

const AbilityState := preload("res://src/core/ability_state.gd")
const Audio := preload("res://src/presentation/audio.gd")
const BossRules := preload("res://src/boss/boss_rules.gd")
const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const SkillSounds := preload("res://src/presentation/skill_sounds.gd")
const Synth := preload("res://src/presentation/synth.gd")
const T := preload("res://tests/support/t.gd")

# No picture of a fight waits for a sound: what a pilot's skills play from notes is made on a worker when the run starts.
# Every ability of the game is fired for every pilot, so a new pilot or a new skill is asked too.
# A wait for a worker is capped in frames (sketch-lint L1); the runner's own timeout stops a hang first.
const WAIT_FRAMES := 600000
# Layers played together are rounded one by one and not as one sum: up to four steps of 16 bit, -78 dB.
const NEAR_DB := -78.0

var t := T.new("skill_sounds_test")
var _game
var _audio


func _initialize() -> void:
	_same_sounds()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	_audio = _game.audio()
	_audio.sound_ready = true
	for pilot in Harmony.CLASS_MOTIFS:
		await _pilot(pilot)
	await _change_and_restart()
	await _not_late()
	root.remove_child(_game)
	t.check("leaving the tree lets go of the workers", not _audio.skill_sounds.busy())
	_game.free()
	quit(t.verdict())


func _pilot(pilot: String) -> void:
	SkillSounds.reset_for_tests()
	Synth.clear_note_cache()
	var skills = _audio.skill_sounds
	skills.ahead = true
	_audio.engine.warm_stingers = true
	skills.left_out.clear()
	var before: int = Synth.made_on_game_thread
	skills.prepare(_audio.skill_jobs(pilot))
	_fire_all()
	t.eq("%s: skills fired as the run starts make nothing on the game thread" % pilot, Synth.made_on_game_thread - before, 0)
	await _idle()
	before = Synth.made_on_game_thread
	_fire_all()
	t.eq("%s: nor later" % pilot, Synth.made_on_game_thread - before, 0)
	await _idle()
	# What the first skills asked for is forgotten: only the list made at the start may answer the pilot's own.
	SkillSounds.reset_for_tests()
	skills.prepare(_audio.skill_jobs(pilot))
	await _idle()
	var own := _abilities_of(pilot)
	_fire_all(own)
	t.check("%s: then every sound of their own was ready" % pilot, not own.is_empty() and not skills.busy(), "%d abilities" % own.size())
	await _idle()
	# What the game did before: the sound is made when the skill asks for it.
	SkillSounds.reset_for_tests()
	Synth.clear_note_cache()
	skills.ahead = false
	before = Synth.made_on_game_thread
	_fire_all()
	t.check("control, %s: made at the hit, the count tells" % pilot, Synth.made_on_game_thread > before, "%d" % (Synth.made_on_game_thread - before))


# An ability shows whose it is by its icon.
func _abilities_of(pilot: String) -> Array:
	return AbilityState.ABILITIES.keys().filter(func(id): return String(AbilityState.ABILITIES[id]["icon"]).begins_with("ab_%s_" % pilot))


func _fire_all(abilities: Array = AbilityState.ABILITIES.keys()) -> void:
	var on: Vector3 = Vector3.ZERO
	for combo in range(1, 7):
		_game.ctx.player.chain.combo = combo
		for id in abilities:
			for target in ["body", "world"]:
				_open_gates()
				for hears in _hearers("line_skill_fired"):
					hears.call(id, null, on, target)
		_open_gates()
		_audio.cannon_line(combo)
	for id in abilities:
		_open_gates()
		for hears in _hearers("special_used"):
			hears.call(id, on)
		for hears in _hearers("ultimate_peak"):
			hears.call(id, on)
		_open_gates()
		for hears in _hearers("ultimate_landed"):
			hears.call(id, on, 3, 1.0)
	for family in BossRules.MIND_FAMILIES:
		for kind in Audio.CANNON_CUES:
			_open_gates()
			_audio.cannon_family(family, false, kind)
	for kind in Audio.CANNON_CUES:
		_open_gates()
		_audio.cannon_motif(kind)


# Only what the audio itself hears: the rest of the game is not in a fight here.
func _hearers(signal_name: String) -> Array:
	return _game.events.get_signal_connection_list(signal_name).map(func(row): return row["callable"]) \
		.filter(func(hears: Callable): return hears.get_object() == _audio)


func _open_gates() -> void:
	_audio.clock += 100.0


func _idle() -> void:
	for i in WAIT_FRAMES:
		if not _audio.skill_sounds.busy():
			return
		await process_frame
	t.check("the workers come to an end", false, "TIMED OUT")


func _change_and_restart() -> void:
	SkillSounds.reset_for_tests()
	var skills = _audio.skill_sounds
	skills.ahead = true
	skills.prepare(_audio.skill_jobs("tally"))
	skills.prepare(_audio.skill_jobs("tarn"))
	await _idle()
	var tally: Array = _audio.skill_jobs("tally").filter(func(job): return job[0] == "clip")
	var kept := tally.filter(func(job): return SkillSounds.has(job)).size()
	t.check("another pilot stops the work for the one before", kept < tally.size(), "%d of %d were made" % [kept, tally.size()])
	t.check("and has all of their own", _audio.skill_jobs("tarn").all(func(job): return SkillSounds.has(job)))
	skills.prepare(_audio.skill_jobs("tarn"))
	t.check("a restart makes nothing twice", not skills.busy())


# A sound that is not ready in time is left out, never played late.
func _not_late() -> void:
	SkillSounds.reset_for_tests()
	var skills = _audio.skill_sounds
	var played := []
	var dropped := []
	skills.grace_ms = -1
	skills.want([["chimes", [61], true]], func(stream): played.append(stream), func(): dropped.append(1))
	skills.tend()
	skills.grace_ms = SkillSounds.GRACE_MS
	await _idle()
	t.check("a sound that comes too late is left out and told", played.is_empty() and dropped.size() == 1, "%s, %s" % [played, dropped])
	skills.want([["chimes", [61], true]], func(stream): played.append(stream))
	t.eq("the next time it plays at once", played.size(), 1)


# Every sound against the recipe the game used at the hit.
func _same_sounds() -> void:
	SfxBank.load_events()
	var audio := Audio.new()
	var other := []
	var seen := 0
	for pilot in Harmony.CLASS_MOTIFS:
		for job in audio.skill_jobs(pilot):
			var was: Variant = _was(job)
			if was != null:
				seen += 1
				if (SkillSounds.make(job) as AudioStreamWAV).data != Synth.to_wav(was).data:
					other.append(job)
	t.check("the chimes, tallies and the claw are the samples they were", seen > 40 and other.is_empty(), "%d compared, other: %s" % [seen, other])
	var worst := -200.0
	var mixes := 0
	for combo in Audio.CHAIN_STEPS + 1:
		var jobs: Array = audio.punch_jobs(combo)
		var note: Dictionary = SkillSounds.make(jobs[0])
		var hit: Dictionary = SkillSounds.make(jobs[1])
		for key in [0, 3, 7]:
			var stretch := Harmony.ratio(key)
			for delay in [0.0, 0.0137, 0.09, 0.31]:
				var made := SkillSounds.punch(note, hit, delay, stretch)
				worst = maxf(worst, _apart_db(made, _old_punch(int(jobs[0][2]), hit["samples"], delay, stretch)))
				mixes += 1
	var last := int(Harmony.motif_notes("rivet").back())
	var note: Dictionary = SkillSounds.make(["note", "clav", last])
	var hat: Dictionary = SkillSounds.make(["hat"])
	for key in [0, 3, 7]:
		for seconds in [0.0, 0.08, 0.513, 1.4]:
			var made := SkillSounds.roll(note, hat, Audio.RIVET_LINE["roll_step"], seconds, Harmony.ratio(key))
			worst = maxf(worst, _apart_db(made, _old_roll(last, seconds, Harmony.ratio(key))))
			mixes += 1
	print("rivet: %d punches and rolls, furthest apart %.1f dB" % [mixes, worst])
	t.check("Rivet's punch and ride are the sound they were", worst < NEAR_DB, "%.1f dB" % worst)
	t.check("control: a note half a dB off is told", _apart_db(SkillSounds.roll(note, hat, 0.0625, 0.5, 1.0), _old_roll(last, 0.5, 1.0), 0.944) > NEAR_DB)
	audio.free()


func _was(job: Array) -> Variant:
	match String(job[0]):
		"chimes":
			var notes: Array = job[1]
			var buf := Synth.buffer(Synth.seconds(2.6) + Harmony.STEP * notes.size())
			for i in notes.size():
				Synth.add_into(buf, Synth.note("chime", int(notes[i])), 0 if job[2] else i * Harmony.STEP, 0.7 / sqrt(float(notes.size())))
			return buf
		"clip":
			return SfxBank.tally_recipe(job[1], job[2], job[3])
		"claw":
			var notes: Array = Harmony.motif_notes("tarn")
			var samples := Synth.buffer(Synth.seconds(0.9))
			Synth.add_into(samples, SfxBank.samples("clank"), 0, 0.5)
			for i in notes.size():
				var duration := Synth.seconds(0.45 if i == notes.size() - 1 else 0.1)
				Synth.add_into(samples, Synth.declick(Synth.note("reese", int(notes[i])).slice(0, duration)), Synth.seconds(0.1 * (i + 1)), 0.65)
			return Synth.normalize(samples)
	return null


func _old_punch(stab: int, snare: PackedFloat32Array, delay: float, stretch: float) -> PackedFloat32Array:
	var samples := Synth.buffer(Synth.seconds(0.9 * stretch))
	Synth.add_into(samples, Synth.declick(Synth.note("clav", stab).duplicate()), 0, 0.7)
	Synth.add_into(samples, snare, Synth.seconds(delay * stretch), 0.5)
	Synth.add_into(samples, snare, Synth.seconds((delay + 0.03) * stretch), 0.35)
	return Synth.normalize(samples)


func _old_roll(last: int, seconds: float, stretch: float) -> PackedFloat32Array:
	var samples := Synth.buffer(Synth.seconds((seconds + 0.5) * stretch))
	var tick := 0.0
	while tick < seconds * stretch:
		Synth.add_into(samples, Synth.hat(false), Synth.seconds(tick), 0.35)
		tick += 0.0625 * stretch
	Synth.add_into(samples, Synth.declick(Synth.note("clav", last).duplicate()), Synth.seconds(seconds * stretch), 0.8)
	return Synth.normalize(samples)


# The loudest difference between the streams of one voice added up and a sound, in dB of full scale.
func _apart_db(made: AudioStreamSynchronized, was: PackedFloat32Array, off := 1.0) -> float:
	var sum := Synth.buffer(was.size())
	for i in made.stream_count:
		var data := (made.get_sync_stream(i) as AudioStreamWAV).data
		var gain := db_to_linear(made.get_sync_stream_volume(i)) / 32767.0
		for n in mini(sum.size(), data.size() / 2):
			sum[n] += data.decode_s16(n * 2) * gain
	var top := 0.0
	for n in sum.size():
		top = maxf(top, absf(sum[n] - was[n] * off))
	return linear_to_db(maxf(top, 1e-9))

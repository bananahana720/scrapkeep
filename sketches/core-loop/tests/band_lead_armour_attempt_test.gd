extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")

# The recorded band drops its lead line when the armour falls under 30% of the most this attempt
# has held. Each attempt measures against its own armour: a new stage, a stage retry, an arena
# and an arena retry each start a fresh measure, so armour built and lost on an earlier attempt never strips
# the lead from a whole one now. Armour built and lost within the attempt still strips it.
# The Oggs are gitignored, so a cloud checkout plays the stub tone tree: this proves levels and
# timing, never how the lead sounds.

var t := T.new("band_lead_armour_attempt_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	await _new_stage()
	await _stage_retry()
	await _arena_retry()
	await _arena_after_stage_peak()
	quit(t.verdict())


# Stage 1 peaks at 600 and ends at 150, which strips its lead. Stage 2 starts whole at 150, and
# losing most of that 150 strips the lead.
func _new_stage() -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var phrase := _phrase(audio)
	game.run.mass = 600.0
	_pump(audio, phrase * 2)
	game.run.mass = 150.0
	_pump(audio, phrase * 2)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_settle(game)
	_whole_from_first_frame("a new stage entered at 150 after a 600 peak", game)
	_pump(audio, phrase * 2)
	_lead_plays("a new stage entered at 150 after a 600 peak", game)
	game.run.mass = 40.0
	_pump(audio, phrase * 2)
	_lead_stripped("a new stage that lost most of its 150", game)
	game.queue_free()
	await process_frame


# Stage 2 starts at 150, peaks at 600 and falls to 30. The retry puts the run back at 150:
# whole for this attempt.
func _stage_retry() -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var phrase := _phrase(audio)
	game.run.mass = 100.0
	_pump(audio, phrase * 2)
	game.run.mass = 150.0
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_settle(game)
	_pump(audio, phrase * 2)
	game.run.mass = 600.0
	_pump(audio, phrase * 2)
	game.run.mass = 30.0
	_pump(audio, phrase * 2)
	_lead_stripped("a stage attempt that lost most of its 600", game)
	game.flow.retry_stage()
	_settle(game)
	_whole_from_first_frame("a stage retried after a 600 peak", game)
	_pump(audio, phrase * 2)
	t.check("a stage retry puts the run back at its 150 entrance", game.run.stage == 2 and is_equal_approx(game.run.mass, 150.0), "stage %d, mass %.1f" % [game.run.stage, game.run.mass])
	_lead_plays("a stage retried after a 600 peak", game)
	game.queue_free()
	await process_frame


# The arena is entered at 150, the fight peaks at 600 and falls to 30. Retrying the arena puts
# the run back at 150: whole for this attempt.
func _arena_retry() -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var phrase := _phrase(audio)
	game.run.mass = 100.0
	_pump(audio, phrase * 2)
	game.run.mass = 150.0
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_settle(game)
	_pump(audio, phrase)
	game.flow.enter_boss(Vector3.ZERO)
	_settle(game)
	_pump(audio, phrase * 2)
	game.run.mass = 600.0
	_pump(audio, phrase * 2)
	game.run.mass = 30.0
	_pump(audio, phrase * 2)
	t.check("an arena attempt that lost most of its 600 reads low armour", _armour(audio) < 0.3, "committed armour %s" % _armour(audio))
	game.flow.retry_stage()
	_settle(game)
	_pump(audio, phrase * 2)
	t.check("an arena retry puts the run back at its 150 entrance", game.flow.in_arena and is_equal_approx(game.run.mass, 150.0), "in arena %s, mass %.1f" % [game.flow.in_arena, game.run.mass])
	t.check("an arena retried after a 600 peak reads whole armour", _armour(audio) >= 0.3, "committed armour %s" % _armour(audio))
	game.queue_free()
	await process_frame


func _boot() -> Game:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	_settle(game)
	t.check("the recorded band plays the level", Rows.pack_on_disk(audio.ace_manifest) and audio.ace_playing() and game.run.armor_mode)
	return game


func _settle(game: Game) -> void:
	game.player.set_frozen(true)
	game.presentation.audio.advance_music(0)


func _lead_plays(label: String, game: Game) -> void:
	var ace: Ace = game.presentation.audio.ace
	t.check("%s: the lead plays" % label, ace.parameter_gain("other") >= Ace.LEAD_FLOOR - 0.001 and _lead(ace) > 0.0,
		"mass %.1f, armour %s, lead gain %.2f, live lead target %.3f" % [game.run.mass, ace.parameters.get("armour"), ace.parameter_gain("other"), _lead(ace)])


func _lead_stripped(label: String, game: Game) -> void:
	var ace: Ace = game.presentation.audio.ace
	t.check("%s: the lead is stripped" % label, ace.parameter_gain("other") == 0.0 and _lead(ace) == 0.0,
		"mass %.1f, armour %s, lead gain %.2f, live lead target %.3f" % [game.run.mass, ace.parameters.get("armour"), ace.parameter_gain("other"), _lead(ace)])


# The band's first frame of a new attempt reads that attempt's own measure, before its first commit.
# A stage's band holds its lead at the floor or above; a fight's band raises it with the threat.
func _whole_from_first_frame(label: String, game: Game) -> void:
	var ace: Ace = game.presentation.audio.ace
	var floor_held: bool = ace.mode != "level" or ace.parameter_gain("other") >= Ace.LEAD_FLOOR - 0.001
	t.check("%s: the band's first frame reads whole armour" % label, float(ace.parameters.get("armour", 1.0)) >= 0.3 and floor_held,
		"mass %.1f, band mode %s, band armour %s, lead gain %.2f" % [game.run.mass, ace.mode, ace.parameters.get("armour"), ace.parameter_gain("other")])


func _armour(audio) -> float:
	return float(audio.engine.parameter_committed_values.get("armour", 1.0))


func _lead(ace: Ace) -> float:
	var level := 0.0
	for v in ace.voices:
		if v.stem == "other":
			level = maxf(level, v.target)
	return level


func _phrase(audio) -> int:
	return audio.engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS


func _pump(audio, frames: int) -> void:
	var until: int = audio.engine.clock + frames
	while audio.engine.clock < until:
		audio.advance_music(mini(4096, until - audio.engine.clock))


# Stage 2 peaks at 600 and falls to 150 before the Warden's arena. The arena starts its own
# measure at 150, so the lead is not stripped there, on the first attempt or on a retry.
func _arena_after_stage_peak() -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var phrase := _phrase(audio)
	game.run.mass = 100.0
	_pump(audio, phrase * 2)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	_settle(game)
	game.run.mass = 600.0
	_pump(audio, phrase * 2)
	game.run.mass = 150.0
	_pump(audio, phrase * 2)
	t.check("a stage that fell from 600 to 150 reads low armour", _armour(audio) < 0.3, "committed armour %s" % _armour(audio))
	game.flow.enter_boss(Vector3.ZERO)
	_settle(game)
	_whole_from_first_frame("an arena entered at 150 after a 600 stage peak", game)
	_pump(audio, phrase * 2)
	t.check("an arena entered at 150 after a 600 stage peak does not strip the lead", _armour(audio) >= 0.3, "committed armour %s" % _armour(audio))
	game.flow.retry_stage()
	_settle(game)
	_whole_from_first_frame("that arena retried at 150", game)
	_pump(audio, phrase * 2)
	t.check("that arena retried at 150 does not strip the lead", game.flow.in_arena and is_equal_approx(game.run.mass, 150.0) and _armour(audio) >= 0.3,
		"in arena %s, mass %.1f, committed armour %s" % [game.flow.in_arena, game.run.mass, _armour(audio)])
	game.queue_free()
	await process_frame

extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const T := preload("res://tests/support/t.gd")

# The recorded band's drums ride the ball's rolling speed. A paused game stops the ball where it
# was, while the music plays on under the pause menu. The drums hold through the pause at the
# level they had when it began, and follow the ball again once play resumes, sampling it on the
# same steps of the bar as before the pause.
#
# The ball is paused a moment after a collision slowed it, so its speed reads low for the whole
# pause. The ball's speed changes once a physics tick while the music runs on its own clock, so
# each case runs at 60, 90 and 120 Hz. The Oggs are gitignored, so a cloud checkout plays the
# stub tone tree: this proves levels and timing, never how the drums sound.

const ROLLING := 0.6
const BUMPED := 0.1
const BUMP_S := 0.1
# The pause runs a few steps past two phrase lines, so it is no whole number of sample intervals.
const PAUSE_EXTRA_STEPS := 3

var t := T.new("music_drums_pause_test")


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _pause(hz)
	quit(t.verdict())


func _pause(hz: int) -> void:
	var label := "%d Hz" % hz
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	if not t.check("%s: the recorded band plays the level" % label, Rows.pack_on_disk(audio.ace_manifest) and audio.ace_playing()):
		game.queue_free()
		await process_frame
		return
	var engine = audio.engine
	var ace: Ace = audio.ace
	var tick := int(Harmony.RATE / hz)
	var bar: int = engine.step_len * Harmony.STEPS_PER_BAR
	var phrase: int = bar * Harmony.PHRASE_BARS
	var full := _full_speed(game)
	var roll := func(fraction: float, frames: int) -> void:
		var until: int = engine.clock + frames
		while engine.clock < until:
			game.player.state.velocity = Vector3(full * fraction, 0.0, 0.0)
			audio.advance_music(mini(tick, until - engine.clock))
	roll.call(ROLLING, phrase * 2 + bar * 2)
	roll.call(BUMPED, roundi(Harmony.RATE * BUMP_S))
	t.check("%s: the ball reads slowed by the collision" % label, absf(game.player.speed_fraction() - BUMPED) < 0.01, "speed %.3f" % game.player.speed_fraction())
	var before := ace.parameter_gain("drums")
	t.check("%s: the drums play before the pause" % label, before >= 0.9, "drums %.2f" % before)
	game.toggle_pause()
	t.check("%s: the game is paused" % label, paused)
	var paused_from: int = engine.clock
	# The paused ball keeps the speed it had; the music plays on through two phrase lines.
	while engine.clock < paused_from + phrase * 2 + engine.step_len * PAUSE_EXTRA_STEPS:
		audio.advance_music(tick)
	var resumed_at: int = engine.clock
	var through := ace.parameter_gain("drums")
	game.toggle_pause()
	t.check("%s: the drums hold through the pause" % label, through == before, "drums %.2f before, %.2f under the pause" % [before, through])
	var after := ace.parameter_gain("drums")
	t.check("%s: the drums after the pause match the drums before it" % label, after == before and _drums(ace) >= 0.9,
		"drums %.2f before, %.2f after, live drum target %.3f" % [before, after, _drums(ace)])
	# Play resumes and the ball stops: the drums follow it again at the next phrase line.
	roll.call(0.0, phrase + bar)
	t.check("%s: after the pause the drums follow the ball again" % label, ace.parameter_gain("drums") == 0.0, "drums %.2f" % ace.parameter_gain("drums"))
	var last_before: Array = engine.parameter_sample_log.filter(func(e): return int(e.at) < paused_from)
	var first_after: Array = engine.parameter_sample_log.filter(func(e): return int(e.at) >= resumed_at)
	var steps_apart := -1.0
	if not last_before.is_empty() and not first_after.is_empty():
		steps_apart = float(int(first_after[0].at) - int(last_before[-1].at)) / engine.step_len
	t.check("%s: after the pause the ball is sampled on the same steps of the bar as before it" % label,
		steps_apart > 0.0 and is_equal_approx(steps_apart, roundf(steps_apart))
			and posmod(roundi(steps_apart), engine.PARAMETER_SAMPLE_STEPS) == 0,
		"last sample before the pause and first after it are %.2f steps apart" % steps_apart)
	game.queue_free()
	await process_frame


# The ball's speed as a fraction of the fastest tier, which speed_fraction() reads linearly.
func _full_speed(game: Game) -> float:
	var lo := 0.0
	var hi := 1000.0
	for i in 40:
		var mid := (lo + hi) * 0.5
		game.player.state.velocity = Vector3(mid, 0.0, 0.0)
		if game.player.speed_fraction() >= 1.0:
			hi = mid
		else:
			lo = mid
	return hi


func _drums(ace: Ace) -> float:
	var level := 0.0
	for v in ace.voices:
		if v.stem == "drums":
			level = maxf(level, v.target)
	return level

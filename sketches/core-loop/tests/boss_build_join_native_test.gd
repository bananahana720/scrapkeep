extends SceneTree

const Game := preload("res://src/game.gd")
const Ace := preload("res://src/presentation/ace_sequencer.gd")
const LeadIn := preload("res://tests/support/lead_in_packs.gd")
const T := preload("res://tests/support/t.gd")

# A boss arena entered for the first time in an attempt plays its pack's written build, asked on the
# band's next bar. Asked nearer the clock than the band's join, the build really starts later, once
# the join has run: the arena's stinger and its cue sound on that frame, the cue log names the loop
# a build on from it, and once the stage's band has faded out, the band's own players play the build.
#
# Through the live game's music path, the band on its own players, with a stand-in device stepped at
# 60, 90 and 120 Hz. The stub tone tree plays the stage, and the arena's opening pack is stood in by a
# chirp pack with a 2-bar build (tests/support/lead_in_packs.gd): this proves timing, never how it
# sounds.

const OPENING := "anthem-brindle"
const BUILD_BARS := 2
const ASK_BEFORE_BAR := 200

var t := T.new("boss_build_join_native_test")


func _initialize() -> void:
	LeadIn.install()
	LeadIn.stand_in(OPENING, BUILD_BARS)
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _arena_inside_the_join(hz)
	LeadIn.uninstall()
	quit(t.verdict())


func _arena_inside_the_join(hz: int) -> void:
	var label := "%d Hz, an arena entered %d frames before the band's bar" % [hz, ASK_BEFORE_BAR]
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var tick: int = 1000000 / hz
	_pump(audio, tick, 3.3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	game.player.set_frozen(true)
	_pump(audio, tick, 3.0)
	var bar: int = audio.ace.next_bar()
	while bar - engine.clock < ASK_BEFORE_BAR + 44100 * tick / 1000000:
		bar = audio.ace.next_bar(bar + 1)
	while bar - engine.clock > ASK_BEFORE_BAR + 44100 * tick / 1000000:
		audio.advance_device(tick)
	audio.advance_device(int((bar - ASK_BEFORE_BAR - engine.clock) * 1000000.0 / 44100.0))
	t.check("%s: the band leads on its own players, the ask inside its join" % label,
		audio.ace_playing() and engine.band_muted and audio.ace.next_bar() == bar and bar - engine.clock <= ASK_BEFORE_BAR + 1 and bar - engine.clock < Ace.STOP_RAMP,
		"band %s, synth muted %s, %d frames to the bar" % [audio.ace_playing(), engine.band_muted, bar - engine.clock])
	var mark: int = audio.cue_log_total
	game.flow.enter_boss(Vector3.ZERO)
	game.player.set_frozen(true)
	var starts: int = int(audio.ace.pending.get("at", -1))
	var cues: Array = audio.cues_since(mark)
	var entered := cues.filter(func(c): return c[0] == "boss_arena_entered" and c[2] == "bar")
	var looped := cues.filter(func(c): return c[0] == "boss_arena_entered" and c[2] == "loop")
	t.check("%s: the build starts once the band's join has run, after the bar it was asked on" % label,
		audio.ace.mode == "warden" and starts > bar, "band %s, starts at %d, asked at %d" % [audio.ace.mode, starts, bar])
	t.check("%s: the arena's stinger and cue sound on the frame the build really starts" % label,
		entered.size() == 1 and int(entered[0][3]) == starts, "starts at %d, cues %s" % [starts, str(cues)])
	t.check("%s: the cue log names the loop a build on from that frame" % label,
		looped.size() == 1 and int(looped[0][3]) == starts + BUILD_BARS * LeadIn.BAR,
		"starts at %d, cues %s" % [starts, str(looped)])
	while engine.clock <= starts or (not audio.ace.fading.is_empty() and engine.clock < starts + BUILD_BARS * LeadIn.BAR):
		audio.advance_device(tick)
	var players := int(audio.pump_telemetry()["band_players"])
	t.check("%s: the band's own players play the build" % label,
		audio.ace.section == "main" and engine.clock < starts + BUILD_BARS * LeadIn.BAR and audio.ace.fading.is_empty() and players == audio.ace.voices.size() and players > 0,
		"%.1f ms in, section %s, %d players for %d voices, %d fading" % [(engine.clock - starts) * 1000.0 / 44100.0, audio.ace.section, players, audio.ace.voices.size(), audio.ace.fading.size()])
	game.queue_free()
	await process_frame


func _boot() -> Game:
	var game := Game.new()
	game.test_mode = true
	root.add_child(game)
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(0)
	game.player.set_frozen(true)
	game.run.mass = 100.0
	var audio = game.presentation.audio
	audio.bake_now()
	audio.set_process(false)
	audio.advance_music(0)
	audio.stand_in_device()
	return game


func _pump(audio, tick: int, seconds: float) -> void:
	for i in roundi(seconds * 1000000.0 / tick):
		audio.advance_device(tick)

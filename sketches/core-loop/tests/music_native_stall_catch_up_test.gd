extends SceneTree

const Game := preload("res://src/game.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const Activities := preload("res://src/world/activities.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Bounce := preload("res://tools/ace_bounce.gd")
const AudioDirector := preload("res://src/presentation/audio.gd")
const T := preload("res://tests/support/t.gd")

# In the live game the recorded band plays on its own players, timed by the audio device, and a
# frame that stalls does not stop them. When the frame comes back the band's clock catches up with
# what the players played, so it counts the device's frames exactly, and a section that starts after
# the stall starts on the bar the players reached. A stall past the catch-up's reach puts the players
# back at the band's place. The landmark hum's ring takes only the newest frames of a catch-up: the
# rest were due while the frame stalled.
#
# A stand-in device steps the clock at 60, 90 and 120 Hz and stalls whole frames. The Oggs are
# gitignored, so a cloud checkout plays the stub tone tree: this proves timing, never sound.

const STALLS_USEC := [800000, 2000000]
const PAST_REACH_USEC := 6000000
const STEADY_SECONDS := 10.0
const MAX_OFF_BAR_MS := 5.0
const MAX_SEEK_OFF_MS := 50.0
# The most frames of hum one pump hands the ring, and the pad the ring keeps ahead of the device.
const RING_FRAMES := 4096
const RING_PAD := 512 + 2 * 735
# The silence a ring needs ahead of its sound: the block a device takes at once and a 60 Hz frame.
const RING_LEAD := 512 + 735
const LEAD_WAIT_SECONDS := 20.0

var t := T.new("music_native_stall_catch_up_test")
var _device_usec := 0


func _initialize() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/spillway")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
		print("ACE stems: stub tone tree (no Oggs in this checkout)")
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		await _stalls(hz)
		await _hum_after_a_stall(hz)
	quit(t.verdict())


func _stalls(hz: int) -> void:
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var ace = audio.ace
	audio.stand_in_device()
	_device_usec = 0
	var band0: int = ace.clock
	var tick := 1000000 / hz
	_pump(audio, tick, STEADY_SECONDS)
	_check_count("%d Hz, %.0f s of steady frames" % [hz, STEADY_SECONDS], audio, band0)
	for stall: int in STALLS_USEC:
		var label := "%d Hz, a %.1f s stall" % [hz, stall / 1000000.0]
		_stall(audio, tick, stall)
		_check_count(label, audio, band0)
	var label := "%d Hz, after both stalls" % hz
	var origin: int = ace.origin
	var bar: int = ace.grid_bar
	var behind: int = _device_frames() - (ace.clock - band0)
	game.events.warden_engaged.emit(1)
	var pivot: Dictionary = ace.pending
	if t.check("%s: the Warden's engage starts the band's pivot" % label, pivot.get("section", "") == "pivot",
			"pending %s, band mode %s, section %s" % [pivot, ace.mode, ace.section]):
		var into := posmod(int(pivot["at"]) + behind - origin, bar)
		var off_ms := minf(into, bar - into) * 1000.0 / Harmony.RATE
		t.check("%s: the fight's pivot starts on the bar the players reached" % label, off_ms <= MAX_OFF_BAR_MS,
			"%.1f ms off the players' bar (band %d frames behind the device)" % [off_ms, behind])
	_pump(audio, tick, 4.0)
	_check_count("%d Hz, into the fight" % hz, audio, band0)
	label = "%d Hz, a %.0f s stall past the catch-up's reach" % [hz, PAST_REACH_USEC / 1000000.0]
	_device_usec += PAST_REACH_USEC + tick
	# The players run on in real time: on a busy machine they would be ahead before they are read.
	AudioServer.lock()
	audio.advance_device(PAST_REACH_USEC, false)
	audio.advance_device(tick)
	var seek: Dictionary = audio.pump_telemetry()
	AudioServer.unlock()
	t.check("%s: the band's players are back at the band's place" % label,
		int(seek.get("band_players", 0)) > 0 and float(seek.get("band_players_off_ms", INF)) <= MAX_SEEK_OFF_MS,
		"%d players, the furthest %.1f ms from its voice" % [int(seek.get("band_players", 0)), float(seek.get("band_players_off_ms", INF))])
	t.check("%s: the band keeps the engine's clock" % label, ace.clock == engine.clock, "engine %d, band %d" % [engine.clock, ace.clock])
	game.queue_free()
	await process_frame


func _stall(audio, tick: int, stall: int) -> void:
	_device_usec += stall
	audio.advance_device(stall, false)
	_pump(audio, tick, 5.0 / 60.0)


func _check_count(label: String, audio, band0: int) -> void:
	var played: int = audio.ace.clock - band0
	t.check("%s: the band's clock counts the device's frames" % label, absi(played - _device_frames()) <= 1,
		"band %d frames since the door opened, device %d (%+d)" % [played, _device_frames(), played - _device_frames()])
	t.check("%s: the band keeps the engine's clock" % label, audio.ace.clock == audio.engine.clock,
		"engine %d, band %d" % [audio.engine.clock, audio.ace.clock])


# By a park's landmark, with its hum playing under the band, a stall's catch-up hands the hum's ring
# no more than one pump's newest frames.
func _hum_after_a_stall(hz: int) -> void:
	var label := "%d Hz, by the landmark" % hz
	var game := _boot()
	var audio = game.presentation.audio
	var engine = audio.engine
	var graph = Activities.shared_graph("res://assets/park/%s/graph.bin" % game.flow.stage_def().get("map", ""))
	if not t.check("%s: the stage is a park with a landmark" % label, graph != null):
		game.queue_free()
		await process_frame
		return
	game.player.reset_to(graph.position(graph.beacon_node))
	var phrase: int = engine.step_len * Harmony.STEPS_PER_BAR * Harmony.PHRASE_BARS
	var until: int = engine.clock + phrase * 2
	while engine.clock < until and not engine.landmark_live():
		audio.advance_music(mini(int(44100.0 / hz), until - engine.clock))
	audio.stand_in_device()
	_device_usec = 0
	var tick := 1000000 / hz
	_pump(audio, tick, 0.5)
	audio.advance_device(STALLS_USEC[0], false)
	audio.advance_device(tick)
	var queued := int(audio.pump_telemetry()["music_queued"])
	t.check("%s: after a %.1f s stall the hum's ring holds only the newest frames" % [label, STALLS_USEC[0] / 1000000.0],
		engine.landmark_live() and audio.ace_playing() and queued > 0 and queued <= RING_FRAMES + RING_PAD,
		"hum %s under the band %s, ring %d frames, want 1 to %d" % [engine.landmark_live(), audio.ace_playing(), queued, RING_FRAMES + RING_PAD])
	@warning_ignore("unsafe_method_access")
	var _hum := t.check("%s: a recording counts the ring's skips while the hum plays under the band" % label,
		audio.band_on_players() and engine.landmark_live() and Bounce.ring_plays(audio))
	_check_lead("%s: the hum" % label, audio, tick, "music_queued", engine.landmark_live)
	# Made when due, never left out for a bake on a worker that has not finished.
	engine.warm_stingers = false
	@warning_ignore("unsafe_method_access")
	_check_lead("%s: a stinger" % label, audio, tick, "stinger_queued", engine.stingers_live, engine.schedule_stinger.bind("synergy_fanfare"))
	game.queue_free()
	await process_frame


# Right after every pump that a sound plays in, its ring holds the frame just pumped and the lead ahead of it. The
# lowest level counts, until the sound has started in a ring run low. The lock keeps the engine's own mixer, on the wall
# clock, from taking a block out of the stand-in's rings.
func _check_lead(label: String, audio: AudioDirector, tick: int, ring: String, live: Callable, start := Callable()) -> void:
	var low := false
	var least := -1
	AudioServer.lock()
	for i in roundi(LEAD_WAIT_SECONDS * 1000000.0 / tick):
		_pump(audio, tick, tick / 1000000.0)
		var queued := int(audio.pump_telemetry()[ring])
		if live.call():
			least = queued if least < 0 else mini(least, queued)
			if low:
				break
		low = not live.call() and queued < RING_LEAD
		if low and start.is_valid():
			start.call()
			start = Callable()
	AudioServer.unlock()
	var want := RING_LEAD + int(tick * Harmony.RATE / 1000000.0)
	var _lead := t.check("%s has a device block and a frame ahead of it in its ring" % label,
		audio.band_on_players() and least >= want,
		"on players %s, ring down to %d frames, want at least %d" % [audio.band_on_players(), least, want])


func _boot() -> Game:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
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
	return game


func _device_frames() -> int:
	return int(_device_usec * Harmony.RATE / 1000000)


func _pump(audio, tick: int, seconds: float) -> void:
	for i in roundi(seconds * 1000000.0 / tick):
		_device_usec += tick
		audio.advance_device(tick)

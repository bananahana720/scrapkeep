extends Node

const SimClock := preload("res://src/core/sim_clock.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const SafeStore := preload("res://src/core/safe_store.gd")
const CoverProbe := preload("res://src/dev/cover_probe.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")
# Track name: the bus it is read from, and whether at its entry (before the bus's effects) or its
# end (after them). Every track is taken before its bus's own fader.
const TRACKS := {
	"master_out": ["Master", false], "master_in": ["Master", true],
	"music": ["Music", false], "tune": ["AceOther", false], "drums": ["AceDrums", false], "bass": ["AceBass", false], "stinger": ["StingerMusic", false],
	"sfx": ["SFX", false], "sfx_in": ["SFX", true], "warn": ["SfxWarn", false], "rest_in": ["SfxRest", true], "rest": ["SfxRest", false], "hits": ["SfxHits", false], "shots": ["SfxShots", false],
	"ui": ["UI", false], "ambient": ["Ambient", false],
}
const FADERS := ["Master", "Music", "SFX", "UI", "Ambient"]
# The longest wait between two pictures that loses no sound.
const HELD_SECONDS := 30.0
const PART_SECONDS := 20.0

var play_frames := 0
var _playing := false
var _movie := false
# Pictures of the film in a second, read from the first one: a film is not always made at 60.
var _rate := 0.0
var _speed := false
var _cover: CoverProbe
var _seen := 0
var _music := ""
var _bus_dir := ""
# By track: the tap, the sound not yet on disk, the parts written and all frames so far.
var _taps := {}
var _faders := {}
var _duck := -1.0
var _cues := 0
var _signals := 0
# Every voice that plays outside the cue log: its node, and what was last written about it.
var _voices := {}
var _numbers := {}
# Without a picture play is timed by the clock: a busy machine draws out the steps, never the sound.
var _play_usec := 0
var _play_ticks := 0
var _last_usec := 0
var _last_tick := 0


func _ready() -> void:
	_movie = OS.has_feature("movie")
	if _movie:
		_speed = "--film-speed" in OS.get_cmdline_user_args()
		if "--film-cover" in OS.get_cmdline_user_args():
			_cover = CoverProbe.new()
		SimClock.movie_input = true
		if "--film-blind" in OS.get_cmdline_user_args():
			get_tree().node_added.connect(_blind)
			for view in get_tree().root.find_children("*", "Viewport", true, false):
				_blind(view)
			get_tree().process_frame.connect(func(): _blind(get_tree().root))
	_bus_dir = AppShell.flag_value("--film-buses=", "", true)
	if AppShell.headless():
		# No picture is ever drawn there, and the Dummy driver would leave the band's players off.
		get_tree().process_frame.connect(_unmute)
		get_tree().process_frame.connect(_drawn)
	else:
		RenderingServer.frame_post_draw.connect(_drawn)


# Leaves the 3D out of every view, so a film made for its sound needs no graphics card. Only the server knows: the game asks
# the view itself whether its 3D is covered, and must not wait for it.
func _blind(node: Node) -> void:
	if node is Viewport:
		RenderingServer.viewport_set_disable_3d(node.get_viewport_rid(), true)


func _exit_tree() -> void:
	if _movie:
		SimClock.movie_input = false
	for track: String in _taps:
		_drain(track, 0.0)
		var lost: int = _taps[track].tap.get_discarded_frames()
		if lost > 0:
			push_error("film: %d frames of sound lost on track %s" % [lost, track])


func _drawn() -> void:
	var game := get_parent()
	if _movie and _rate == 0.0 and get_process_delta_time() > 0.0:
		_rate = picture_rate(get_process_delta_time(), Engine.time_scale)
		print("SCRAPKEEP_RATE %d" % _rate)
	_note_music(game)
	if _bus_dir != "":
		_record_buses()
	var active: bool = game.gameplay_ready() and game.flow.in_play() and not get_tree().paused \
			and not game.menu_held() and not game.player.frozen() and not game.launch_take.busy()
	if active != _playing:
		_playing = active
		print("SCRAPKEEP_FILM %.6f %s" % [_stamp(), "play" if active else "hold"])
	if AppShell.headless():
		_time_play(active)
	if active and (_movie or AppShell.headless()):
		if _speed:
			print("SCRAPKEEP_SPEED %d %.3f" % [Engine.get_process_frames(), game.player.planar_velocity().length()])
		if _cover != null:
			_seen += 1
			_cover.sample(game, _seen / _rate)
		if _movie:
			play_frames -= 1
		if play_frames <= 0 or (not _movie and _play_usec * 60.0 / 1e6 >= play_frames):
			if not _movie:
				print("SCRAPKEEP_PACE %.3f" % _pace())
			get_tree().quit()


func _unmute() -> void:
	var band = get_parent().audio()
	if band == null or band.engine == null:
		return
	if not band.sound_ready:
		band.live_output = true
		band.engine.warm_stingers = true
	get_tree().process_frame.disconnect(_unmute)


func _time_play(active: bool) -> void:
	var usec := Time.get_ticks_usec()
	var tick := Engine.get_physics_frames()
	if active and _last_usec > 0:
		_play_usec += usec - _last_usec
		_play_ticks += tick - _last_tick
	_last_usec = usec
	_last_tick = tick


# 1.0 is real time. Below about 0.95 the sound ran ahead of the play and the two do not belong together.
func _pace() -> float:
	return _play_ticks * 1e6 / (Engine.physics_ticks_per_second * maxf(_play_usec, 1.0))


# With the sound recorded, the log runs on the sound's own clock.
func _stamp() -> float:
	if _bus_dir != "" and not _movie:
		var master: Dictionary = _taps.get("master_out", {})
		return 0.0 if master.is_empty() else (master.frames + master.tap.get_frames_available()) / AudioServer.get_mix_rate()
	return film_time(Engine.get_process_frames(), _rate) if _movie else Time.get_unix_time_from_system()


# A film's step is one whole picture long, whatever the game's own speed does to it.
static func picture_rate(step: float, time_scale: float) -> float:
	return float(roundi(time_scale / step)) if step > 0.0 and time_scale > 0.0 else 60.0


# Seconds of film, and so of its sound, after this many pictures.
static func film_time(pictures: int, rate: float) -> float:
	return pictures / (rate if rate > 0.0 else 60.0)


# What the music does from this picture on, so a loudness curve can name its places.
func _note_music(game: Node) -> void:
	var band = game.audio()
	if band == null or band.engine == null:
		return
	var state: Dictionary = band.music_state()
	var now := "%s mix=%s pack=%s track=%s section=%s zone=%s" % [game.flow.state_name() if game.flow != null else "boot",
		band.mix_state(), state.pack, state.track, state.section, state.zone]
	if band.ace != null:
		now += " band=%s/%s pause=%.2f" % [band.ace.mode, band.ace.section, band.ace.pause_gain]
	if now != _music:
		_music = now
		print("SCRAPKEEP_MUSIC %.3f %s" % [_stamp(), now])


# Records the tracks of TRACKS, and logs each move of a bus fader, each of the player's hits
# (strength, flatness), each sound cue with its priority and lane, and the duck of the real tracks.
# A mix can then be tried again on the same play without the game.
func _record_buses() -> void:
	if AudioServer.get_bus_index("Music") < 0:
		return
	if _taps.is_empty():
		DirAccess.make_dir_recursive_absolute(_bus_dir)
		for track: String in TRACKS:
			var bus := AudioServer.get_bus_index(TRACKS[track][0])
			if bus < 0:
				continue
			var tap := AudioEffectCapture.new()
			tap.buffer_length = HELD_SECONDS
			var end := AudioServer.get_bus_effect_count(bus)
			if end > 0 and AudioServer.get_bus_effect(bus, end - 1).resource_name == MixRows.GLIDER:
				end -= 1
			AudioServer.add_bus_effect(bus, tap, 0 if TRACKS[track][1] else end)
			_taps[track] = {"tap": tap, "held": PackedByteArray(), "parts": 0, "frames": 0}
		print("SCRAPKEEP_RECORD %.3f %d" % [_stamp(), AudioServer.get_mix_rate()])
		get_parent().events.slammed.connect(func(_at: Vector3, strength: float, flatness: float):
			print("SCRAPKEEP_HIT %.3f %.2f %.2f" % [_stamp(), strength, flatness]))
		get_parent().events.enemy_struck.connect(func(_enemy: Node3D, kind: String, force: float):
			print("SCRAPKEEP_STRUCK %.3f %s %.2f speed %.1f" % [_stamp(), kind, force, get_parent().player.planar_velocity().length()]))
		get_parent().events.pack_arrived.connect(func(faction: String, at: Vector3, kinds: Array):
			var camera := get_viewport().get_camera_3d()
			print("SCRAPKEEP_PACK %.3f %s x%d at %s ball %.1f lens %.1f" % [_stamp(), faction, kinds.size(), at,
				at.distance_to(get_parent().player.shown_position()), at.distance_to(camera.global_position) if camera != null else -1.0]))
	for track: String in _taps:
		_drain(track, PART_SECONDS)
	var band = get_parent().audio()
	if band != null:
		for cue: Array in band.cues_since(_cues):
			print("SCRAPKEEP_CUE %.3f %d %s %s" % [_stamp(), band.cue_priority(cue[0], cue[1]), band.cue_lane(cue[0], cue[1]), cue])
		_cues = band.cue_log_total
		_note_signals(band.engine)
		if band.ace != null and not is_equal_approx(band.ace.duck_level, _duck):
			_duck = band.ace.duck_level
			print("SCRAPKEEP_DUCK %.3f %.4f" % [_stamp(), _duck])
	_note_voices()
	for bus: String in FADERS:
		var fader := MixRows.bus_level(bus)
		if not is_equal_approx(fader, _faders.get(bus, -1.0)):
			_faders[bus] = fader
			print("SCRAPKEEP_FADER %.3f %s %.5f" % [_stamp(), bus, fader])


# Every musical signal as it begins: its level, and how many seconds of it the engine had written by now.
func _note_signals(engine) -> void:
	if engine == null:
		return
	_signals = mini(_signals, engine.stinger_starts.size())
	for begun: Array in engine.stinger_starts.slice(_signals):
		print("SCRAPKEEP_SIGNAL %.3f %s %.1f written %.3f" % [_stamp(), begun[0], begun[2], (engine.clock - int(begun[1])) / float(Harmony.RATE)])
	_signals = engine.stinger_starts.size()


# Every player of the tree that sounds, with its recording, bus, level, pitch and way to the lens. A line when it starts,
# when it ends, and when its level has moved by 1 dB.
func _note_voices() -> void:
	var camera := get_viewport().get_camera_3d()
	var now := {}
	for type in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for voice in get_tree().root.find_children("*", type, true, false):
			if not voice.playing or voice.stream == null or voice.stream is AudioStreamPolyphonic or voice.stream is AudioStreamGenerator:
				continue
			var id := _number_of(voice)
			var far: float = voice.global_position.distance_to(camera.global_position) if voice is AudioStreamPlayer3D and camera != null else -1.0
			var stream := String(voice.stream.resource_path).get_file()
			if stream == "":
				stream = "made:%d" % _number_of(voice.stream)
			now[id] = [stream, voice.volume_db]
			var was: Array = _voices.get(id, [])
			if was.is_empty() or was[0] != stream or absf(was[1] - voice.volume_db) >= 1.0:
				print("SCRAPKEEP_VOICE %.3f %d %s %s %.1f pitch %.2f far %.1f at %.2f %s" % [_stamp(), id, stream, voice.bus, voice.volume_db, voice.pitch_scale, far, voice.get_playback_position(), voice.get_path()])
			else:
				now[id] = was
	for id in _voices:
		if not now.has(id):
			print("SCRAPKEEP_VOICE_END %.3f %d" % [_stamp(), id])
	_voices = now


# The players and recordings are numbered as they are first heard, so that two films of one run write the same lines.
func _number_of(heard: Object) -> int:
	return _numbers.get_or_add(heard.get_instance_id(), _numbers.size() + 1)


# Written in parts as it is played (music-000.f32: stereo, 32-bit floats, no head), so a run that is
# cut off keeps its sound. The tap goes on when the game adds an effect to the bus, which starts
# every other effect on it afresh.
func _drain(track: String, part_seconds: float) -> void:
	var row: Dictionary = _taps[track]
	var frames: int = row.tap.get_frames_available()
	if frames > 0:
		row.held.append_array(row.tap.get_buffer(frames).to_byte_array())
		row.frames += frames
	if row.held.is_empty() or row.held.size() < int(part_seconds * AudioServer.get_mix_rate()) * 8:
		return
	var path := _bus_dir.path_join("%s-%03d.f32" % [track, row.parts])
	if SafeStore.write_bytes_atomic(path, row.held) != OK:
		push_error("film: no sound written to " + path)
	row.parts += 1
	row.held = PackedByteArray()

extends Node

const SimClock := preload("res://src/core/sim_clock.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const CoverProbe := preload("res://src/dev/cover_probe.gd")
const RECORDED := ["Master", "Music"]
# The sum of all buses can pass full scale before the master chain; it is recorded this much lower.
const MASTER_ROOM_DB := 12.0

var play_frames := 0
var _playing := false
var _movie := false
var _speed := false
var _cover: CoverProbe
var _seen := 0
var _music := ""
var _bus_dir := ""
var _recorders := {}
var _fader := -1.0


func _ready() -> void:
	_movie = OS.has_feature("movie")
	if _movie:
		_speed = "--film-speed" in OS.get_cmdline_user_args()
		if "--film-cover" in OS.get_cmdline_user_args():
			_cover = CoverProbe.new()
		SimClock.movie_input = true
		_bus_dir = AppShell.flag_value("--film-buses=", "", true)
	RenderingServer.frame_post_draw.connect(_drawn)


func _exit_tree() -> void:
	if _movie:
		SimClock.movie_input = false
	for bus: String in _recorders:
		var recorder: AudioEffectRecord = _recorders[bus]
		recorder.set_recording_active(false)
		var wav := recorder.get_recording()
		if wav == null or wav.save_to_wav(_bus_dir.path_join(bus.to_lower() + ".wav")) != OK:
			push_error("film: no sound recorded from bus " + bus)


func _drawn() -> void:
	var game := get_parent()
	_note_music(game)
	if _bus_dir != "":
		_record_buses()
	var active: bool = game.gameplay_ready() and game.flow.in_play() and not get_tree().paused \
			and not game.menu_held() and not game.player.frozen() and not game.launch_take.busy()
	if active != _playing:
		_playing = active
		print("SCRAPKEEP_FILM %.6f %s" % [_stamp(), "play" if active else "hold"])
	if active and _movie:
		if _speed:
			print("SCRAPKEEP_SPEED %d %.3f" % [Engine.get_process_frames(), game.player.planar_velocity().length()])
		if _cover != null:
			_seen += 1
			_cover.sample(game, _seen / 60.0)
		play_frames -= 1
		if play_frames <= 0:
			get_tree().quit()


func _stamp() -> float:
	return Engine.get_process_frames() / 60.0 if _movie else Time.get_unix_time_from_system()


# What the music does from this picture on, so a loudness curve can name its places.
func _note_music(game: Node) -> void:
	var band = game.audio()
	if band == null or band.engine == null:
		return
	var state: Dictionary = band.music_state()
	var now := "%s mix=%s pack=%s track=%s section=%s zone=%s" % [game.flow.state_name() if game.flow != null else "boot",
		band.mix_state(), state.pack, state.track, state.section, state.zone]
	if now != _music:
		_music = now
		print("SCRAPKEEP_MUSIC %.3f %s" % [_stamp(), now])


# Records what enters the master chain, and the music before its own fader, with each move of
# that fader in the log. A mix can then be tried again on the same play without the game.
func _record_buses() -> void:
	if AudioServer.get_bus_index("Music") < 0:
		return
	if _recorders.is_empty():
		DirAccess.make_dir_recursive_absolute(_bus_dir)
		for bus in RECORDED:
			var recorder := AudioEffectRecord.new()
			recorder.format = AudioStreamWAV.FORMAT_16_BITS
			var index := AudioServer.get_bus_index(bus)
			AudioServer.add_bus_effect(index, recorder, 0 if bus == "Master" else -1)
			if bus == "Master":
				AudioServer.add_bus_effect(index, _amplify(-MASTER_ROOM_DB), 0)
				AudioServer.add_bus_effect(index, _amplify(MASTER_ROOM_DB), 2)
			recorder.set_recording_active(true)
			_recorders[bus] = recorder
	var fader := AudioServer.get_bus_volume_linear(AudioServer.get_bus_index("Music"))
	if not is_equal_approx(fader, _fader):
		_fader = fader
		print("SCRAPKEEP_FADER %d %.5f" % [Engine.get_process_frames(), fader])


static func _amplify(db: float) -> AudioEffectAmplify:
	var effect := AudioEffectAmplify.new()
	effect.volume_db = db
	return effect

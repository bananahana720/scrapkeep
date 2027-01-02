# PLANT --plant=band -> [a recording without music holds no band]
extends SceneTree

# Rule: a recording for a listener holds the real songs or no music. Where a song is missing it is refused before the game
# is made, and the built-in band never plays in its place. Without music the hits still sound.
const AceStub := preload("res://tools/support/ace_stub.gd")
const Audio := preload("res://src/presentation/audio.gd")
const Game := preload("res://src/game.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const MusicRows := preload("res://src/presentation/music_rows.gd")
const Recording := preload("res://src/presentation/recording.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("recording_songs_test")
var _game: Game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_refusal()
	await _silence()
	Recording.music_off = false
	_game.free()
	quit(_t.verdict())


func _refusal() -> void:
	var real := MusicRows.stem_dir
	MusicRows.stem_dir = "user://no_songs_here"
	var _ok1 := _t.eq("a missing song is named", Recording.missing_song(), "anthem_brindle/main.bass.ogg")
	var _ok2 := _t.check("with songs missing a recording with music is refused", not Recording.may_start(true))
	var _ok3 := _t.check("a recording without music may go on", Recording.may_start(false) and Recording.music_off)
	Recording.music_off = false
	Recording.film_starts()
	var _ok4 := _t.check("a film without the songs has no music", Recording.music_off)
	var _dir := AceStub.install()
	var _ok5 := _t.check("with every song there it may have music", Recording.may_start(true) and not Recording.music_off, Recording.missing_song())
	MusicRows.stem_dir = real


# Songs and band go out over the Music bus alone.
func _silence() -> void:
	Recording.music_off = false
	_game = Game.new()
	_game.test_mode = true
	_game.table = "slice"
	root.add_child(_game)
	while _game.flow == null or _game.presentation == null:
		await physics_frame
	var mute := {}
	for off: bool in [false, true]:
		Recording.music_off = off and not "--plant=band" in OS.get_cmdline_user_args()
		var audio: Audio = _game.presentation.audio
		audio.call("_apply_volumes")
		mute[off] = AudioServer.is_bus_mute(AudioServer.get_bus_index("Music"))
	var _ok1 := _t.eq("a recording without music holds no band", mute, {false: false, true: true})
	var _ok2 := _t.check("its hits still sound", not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")))
	var notes := AudioServer.get_bus_send(AudioServer.get_bus_index(MusicDsp.STINGER_BUS))
	var _ok3 := _t.check("and the tuned notes of hits do not go through the music", notes != &"Music", notes)

extends SceneTree

const Ace := preload("res://src/presentation/ace_sequencer.gd")
const AceStub := preload("res://tests/support/ace_stub.gd")
const Audio := preload("res://src/presentation/audio.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const Rows := preload("res://src/presentation/music_rows.gd")
const T := preload("res://tests/support/t.gd")

# Where the double beat lies in the music: on the band's next beat while the band is heard, and
# as soon as it is asked for while nobody hears one. A band that has played its boss off still
# counts its bars, and beats asked for evenly in that silence must come evenly.

const APART_S := 1.9

var t := T.new("deep_beat_music_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not Array(DirAccess.get_files_at("res://assets/music_ace/anthem_mind")).any(func(name): return name.ends_with(".ogg")):
		AceStub.install()
	for hz in [60, 90, 120]:
		var audio := _with_band()
		_play(audio, hz, 2.0)
		var beat: int = audio.grid_unit(1)
		var on := []
		for i in 5:
			var next: Dictionary = audio.next_beat(DeepBeat.LEAD_S)
			on.append(posmod(int(next["at"]) - audio.ace.origin, beat) in [0, 1, beat - 1] and next["in_s"] >= DeepBeat.LEAD_S)
			_play(audio, hz, 0.31)
		t.check("%d Hz: while the band is heard the beat lies on its beat" % hz, audio.music_heard() and not false in on, str(on))
		var stops: Array[float] = audio.band_plays_off()
		_play(audio, hz, stops.back() + 1.0)
		t.check("%d Hz: the band has played off and still counts" % hz, stops.size() == 4 and not audio.music_heard() and audio.ace_playing())
		_evenly(audio, hz, "after the band has played off")
		audio.free()
		audio = _with_band()
		_play(audio, hz, 1.0)
		audio.radio_silenced = true
		_evenly(audio, hz, "with the music turned off")
		audio.free()
	quit(t.verdict())


func _with_band() -> Audio:
	var audio := Audio.new()
	audio.engine = MusicEngine.new()
	audio.engine.mode = MusicEngine.PLAY
	audio.sound_ready = true
	audio.ace = Ace.new(Rows.resolve_manifest(Rows.take_manifest("anthem-mind")))
	audio.engine.grid = audio.ace
	audio.ace.native_mode = true
	audio.ace.start_boss(0)
	return audio


func _play(audio: Audio, hz: int, seconds: float) -> void:
	for i in roundi(seconds * hz):
		_tick(audio, hz)


func _tick(audio: Audio, hz: int) -> void:
	audio.ace.step_native(Harmony.RATE / hz)
	audio.engine.clock = audio.ace.clock


# Asked for three times, APART_S from one another, at places that fit no beat of the band.
func _evenly(audio: Audio, hz: int, when: String) -> void:
	var beat := DeepBeat.new()
	beat.next_beat = audio.next_beat
	var now := [0.0]
	var blows := []
	beat.struck.connect(func(blow: int, _row: Dictionary): blows.append([blow, now[0]]))
	var asked := 0
	while now[0] < 3.0 * APART_S:
		if asked < 3 and now[0] >= asked * APART_S - 0.0001:
			asked += 1
			beat.fall("hall")
		now[0] += 1.0 / hz
		_tick(audio, hz)
		beat.step(1.0 / hz)
	for blow in [1, 2]:
		var at := blows.filter(func(row): return row[0] == blow).map(func(row): return row[1])
		t.check("%d Hz, %s: blow %d comes evenly" % [hz, when, blow], at.size() == 3 and absf(at[1] - at[0] - APART_S) < 0.02
			and absf(at[2] - at[1] - APART_S) < 0.02, str(at))

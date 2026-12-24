extends SceneTree
# What a warning does to the music, measured on the sound: a steady chord plays on the music bus and is taken off its end.

const MusicDsp := preload("res://src/presentation/music_dsp.gd")
const T := preload("res://tests/support/t.gd")

# Every tone goes round a whole number of times in one piece, so a piece of an untouched chord is as loud as any other.
const PIECE_S := 0.01
const CHORD := {"bass": [100, 200], "tune": [500, 1100], "edge": [2300, 3700, 5300, 7900]}
const TONE := 0.03
const CHORD_S := 40.0
# The glides run this much slower than in the game: within two pieces they move the level less than 0.1 dB.
const SLOWER := {"before": 1.0, "comes": 0.1, "goes": 0.5}
const GLIDE_S := {"before": 0.0, "comes": MusicDsp.GLIDE_DOWN_S, "goes": MusicDsp.GLIDE_UP_S}
# So much is still heard of each part when its glide is over.
const RESTS_S := 0.4
const STEP_DB := 0.2
# What a warning does to each part of the chord, in dB. These are the figures of the six-band EQ that the shelves replaced.
# Worked out from the filters' curves the shelves come within 0.12 dB of them on this chord; the rest is margin.
const IN_WARNING := {"bass": 1.71, "tune": 0.38, "edge": -0.91, "whole": 0.21}
const WARNING_DB := 0.2

var _t := T.new("music_warning_step_test")
var _dsp := MusicDsp.new()
var _tap := AudioEffectCapture.new()
var _heard := {"before": PackedVector2Array(), "comes": PackedVector2Array(), "goes": PackedVector2Array()}
var _part := 0
var _glided := 0.0
var _rested := 0.0
var _rate := 0


func _initialize() -> void:
	_rate = int(AudioServer.get_mix_rate())
	if AudioServer.get_bus_index(MusicDsp.MUSIC_BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, MusicDsp.MUSIC_BUS)
	_dsp.setup()
	_tap.buffer_length = 4.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(MusicDsp.MUSIC_BUS), _tap)
	var player := AudioStreamPlayer.new()
	player.stream = _chord()
	player.bus = MusicDsp.MUSIC_BUS
	root.add_child(player)
	player.play.call_deferred()


# The glide moves only with the sound that was heard, a little each time. On a busy machine the sound stands still for
# a moment, and a glide on the frames' clock would go on under it and be heard as a step.
func _process(_delta: float) -> bool:
	var part: String = _heard.keys()[_part]
	var new := _tap.get_buffer(_tap.get_frames_available())
	if new.is_empty():
		return false
	_heard[part].append_array(new)
	var heard_s := float(new.size()) / _rate
	if _glided >= float(GLIDE_S[part]):
		_rested += heard_s
	var dt := minf(heard_s, 0.02) * float(SLOWER[part])
	_glided += dt
	_dsp.step(dt, {"focus": part == "comes"})
	if _rested < RESTS_S:
		return false
	_glided = 0.0
	_rested = 0.0
	_part += 1
	if _part < _heard.size():
		return false
	_judge()
	quit(_t.verdict())
	return true


# Long enough for the whole check and never looped: the player's loop point is itself a click of up to 0.9 dB in one piece.
func _chord() -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = _rate
	var piece := roundi(_rate * PIECE_S)
	var once := PackedByteArray()
	once.resize(piece * 2)
	for i in piece:
		var v := 0.0
		for tones: Array in CHORD.values():
			for hz: int in tones:
				v += TONE * sin(TAU * hz * i / _rate + hz)
		once.encode_s16(i * 2, roundi(v * 32767.0))
	var data := PackedByteArray()
	for again in ceili(CHORD_S / PIECE_S):
		data.append_array(once)
	wav.data = data
	return wav


# The level of each piece in dB, for one part of the chord.
func _levels(part: String, tones: Array) -> PackedFloat32Array:
	var piece := roundi(_rate * PIECE_S)
	var heard: PackedVector2Array = _heard[part]
	var out := PackedFloat32Array()
	var waves := tones.map(func(hz: int): return range(piece).map(func(i: int): return Vector2.from_angle(TAU * hz * i / _rate)))
	for from in range(0, heard.size() - piece + 1, piece):
		var power := 0.0
		for wave: Array in waves:
			var sum := Vector2.ZERO
			for i in piece:
				sum += wave[i] * heard[from + i].x
			power += (sum * 2.0 / piece).length_squared()
		out.append(10.0 * log(maxf(power, 1e-12) / (TONE * TONE * tones.size())) / log(10.0))
	return out


func _biggest_step(levels: PackedFloat32Array) -> float:
	var most := 0.0
	for i in levels.size() - 2:
		most = maxf(most, maxf(absf(levels[i + 1] - levels[i]), absf(levels[i + 2] - levels[i])))
	return most


func _judge() -> void:
	var all: Array = CHORD["bass"] + CHORD["tune"] + CHORD["edge"]
	var parts := CHORD.duplicate()
	parts["whole"] = all
	for name: String in parts:
		var before := _levels("before", parts[name])
		var comes := _levels("comes", parts[name])
		var goes := _levels("goes", parts[name])
		print("%s: at rest %.2f dB, in a warning %.2f, after it %.2f, biggest step when it comes %.2f, when it goes %.2f" % [name, before[-1], comes[-1], goes[-1], _biggest_step(comes), _biggest_step(goes)])
		_t.near("a warning turns the %s by its measure" % name, comes[-1], IN_WARNING[name], WARNING_DB)
		_t.near("without a warning the %s is left as it is" % name, before[-1], 0.0, 0.05)
		_t.near("and after one", goes[-1], 0.0, 0.05)
		_t.check("the %s does not step when a warning comes" % name, _biggest_step(comes) <= STEP_DB, "%.2f dB" % _biggest_step(comes))
		_t.check("nor when it goes", _biggest_step(goes) <= STEP_DB, "%.2f dB" % _biggest_step(goes))

extends SceneTree
# guards: src/presentation/sfx_bank.gd unpacked
# guards: src/presentation/foley_audio.gd looped_wav

# An exported game holds no .wav files, only the copies Godot packed at import. Those must loop over their whole length and
# give the samples of the recording. What only a real export shows is asked by scripts/export-pack-check.mjs.
const FoleyAudio := preload("res://src/presentation/foley_audio.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const T := preload("res://tests/support/t.gd")
const WorldSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")

const SOUNDS := ["hype_drop", "foreman_presence", "hurt", "threat_up"]
# How much of the sound may be packing noise. A sound that is missing or late by a few samples is far over it.
const NOISE := 0.01

var t := T.new("packed_sounds_test")


func _initialize() -> void:
	@warning_ignore_start("return_value_discarded")
	for id: String in FoleyAudio.LOOPS:
		_whole(id, FoleyAudio.stream(id))
	for key: String in WorldSound.Specs.SOUNDS:
		if WorldSound.row(key)["play"] == "loop":
			_whole(key, WorldSound.stream(key))
	for id: String in SOUNDS:
		var path: String = SfxBank.BAKED_DIR + id + ".wav"
		var packed: AudioStreamWAV = load(path)
		var real := FoleyAudio.wav(path, true)
		t.check("%s is packed" % id, packed.format == AudioStreamWAV.FORMAT_QOA)
		var got := SfxBank.unpacked(packed)
		t.eq("%s keeps its length" % id, got.size(), real.data.size() >> 1)
		t.check("%s sounds as recorded" % id, _noise(got, real.data) < NOISE, "%.4f" % _noise(got, real.data))
	quit(t.verdict())


func _whole(id: String, loop: AudioStreamWAV) -> void:
	t.near("%s loops over its whole length" % id, float(loop.loop_end) / loop.mix_rate, loop.get_length(), 0.001)


func _noise(got: PackedFloat32Array, real: PackedByteArray) -> float:
	var off := 0.0
	var all := 0.0
	for i in got.size() - 2:
		var want := real.decode_s16(i * 2) / 32767.0
		off += pow(got[i + 2] - want, 2.0)
		all += want * want
	return off / all

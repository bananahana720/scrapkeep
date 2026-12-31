extends SceneTree

# Offline SFX bank baker for Option A.
# Renders all deterministic procedural SFX from Audio._sound_ids() (and gridded
# stinger variants) using the exact SfxBank/Synth pipeline and writes standard
# 16-bit mono PCM RIFF WAV files into res://assets/audio/baked_sfx/.

const Audio := preload("res://src/presentation/audio.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const MusicEngine := preload("res://src/presentation/music_engine.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Synth := preload("res://src/presentation/synth.gd")

const OUT_DIR := "res://assets/audio/baked_sfx/"


func _initialize() -> void:
	var t0 := Time.get_ticks_usec()
	var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var written := 0
	var total_bytes := 0
	var seen := {}
	# --only=a,b renders just these from their recipes and leaves every other file alone.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			for id in arg.trim_prefix("--only=").split(","):
				var path := abs_dir.path_join(_safe_name(id) + ".wav")
				if FileAccess.file_exists(path):
					DirAccess.remove_absolute(path)
				var wav := Synth.to_wav(SfxBank.from_source(id))
				_write_wav(path, wav.data, wav.mix_rate, wav.stereo)
				print("BAKED %s %.3f s" % [id, wav.data.size() / 2.0 / wav.mix_rate])
				if SfxBank.STINGER_BEATS.has(id) and not SfxBank.file_backed(id):
					var slow := Synth.to_wav(SfxBank.from_source(id, Harmony.BOSS_STEP))
					var _bytes := _write_wav(abs_dir.path_join("%s__s%d_k0_t0.wav" % [_safe_name(id), Harmony.BOSS_STEP]), slow.data, slow.mix_rate, slow.stereo)
			quit(0)
			return
	for raw_id in Audio.sound_ids():
		var id := String(raw_id)
		if seen.has(id):
			continue
		seen[id] = true
		var buf := SfxBank.from_source(id)
		var wav := Synth.to_wav(buf)
		var path := abs_dir.path_join(_safe_name(id) + ".wav")
		total_bytes += _write_wav(path, wav.data, wav.mix_rate, wav.stereo)
		written += 1

	# Also bake gridded BOSS_STEP / PHASE3_STEP / shifted stinger variants so
	# stinger prewarm never needs procedural Synth generation at boot.
	var stinger_written := 0
	for id in SfxBank.STINGER_BEATS:
		if SfxBank.file_backed(id):
			continue
		var buf := SfxBank.from_source(id, Harmony.BOSS_STEP)
		var wav := Synth.to_wav(buf)
		var key := "%s__s%d_k0_t0" % [_safe_name(id), Harmony.BOSS_STEP]
		total_bytes += _write_wav(abs_dir.path_join(key + ".wav"), wav.data, wav.mix_rate, wav.stereo)
		stinger_written += 1

	for step in [Harmony.BOSS_STEP, MusicEngine.PHASE3_STEP]:
		var buf := SfxBank.from_source("build_riser", step)
		var wav := Synth.to_wav(buf)
		var key := "build_riser__s%d_k0_t0" % step
		if not FileAccess.file_exists(abs_dir.path_join(key + ".wav")):
			total_bytes += _write_wav(abs_dir.path_join(key + ".wav"), wav.data, wav.mix_rate, wav.stereo)
			stinger_written += 1

	for shift in [0, 1, 2, 3]:
		for theme in [0, 1, 2]:
			for step in [Harmony.STEP, Harmony.BOSS_STEP]:
				if step == Harmony.STEP and shift == 0 and theme == 0:
					continue
				var buf := SfxBank.from_source("synergy_fanfare", step, shift, theme)
				var wav := Synth.to_wav(buf)
				var key := "synergy_fanfare__s%d_k%d_t%d" % [step, shift, theme]
				total_bytes += _write_wav(abs_dir.path_join(key + ".wav"), wav.data, wav.mix_rate, wav.stereo)
				stinger_written += 1
		if shift == 0:
			continue
		for id in ["class_up", "class_down", "stinger_milestone", "threat_up", "boss_phase"]:
			if SfxBank.file_backed(id):
				continue
			for step in [Harmony.STEP, Harmony.BOSS_STEP]:
				var buf := SfxBank.from_source(id, step, shift)
				var wav := Synth.to_wav(buf)
				var key := "%s__s%d_k%d_t0" % [_safe_name(id), step, shift]
				total_bytes += _write_wav(abs_dir.path_join(key + ".wav"), wav.data, wav.mix_rate, wav.stereo)
				stinger_written += 1

	var elapsed_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("BAKE_SFX_BANK sfx=%d stingers=%d total_mb=%.2f ms=%.1f" % [written, stinger_written, total_bytes / 1048576.0, elapsed_ms])
	quit(0)


static func _safe_name(id: String) -> String:
	return id.replace(":", "__").replace("/", "__")


static func _write_wav(path: String, pcm16: PackedByteArray, rate: int, stereo: bool) -> int:
	var channels := 2 if stereo else 1
	var bits := 16
	var byte_rate := rate * channels * (bits / 8)
	var block_align := channels * (bits / 8)
	var data_size := pcm16.size()
	var header := PackedByteArray()
	header.resize(44)
	header[0] = 0x52; header[1] = 0x49; header[2] = 0x46; header[3] = 0x46 # RIFF
	header.encode_u32(4, 36 + data_size)
	header[8] = 0x57; header[9] = 0x41; header[10] = 0x56; header[11] = 0x45 # WAVE
	header[12] = 0x66; header[13] = 0x6D; header[14] = 0x74; header[15] = 0x20 # fmt
	header.encode_u32(16, 16)
	header.encode_u16(20, 1) # PCM
	header.encode_u16(22, channels)
	header.encode_u32(24, rate)
	header.encode_u32(28, byte_rate)
	header.encode_u16(32, block_align)
	header.encode_u16(34, bits)
	header[36] = 0x64; header[37] = 0x61; header[38] = 0x74; header[39] = 0x61 # data
	header.encode_u32(40, data_size)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(header)
	f.store_buffer(pcm16)
	f.close()
	return 44 + data_size

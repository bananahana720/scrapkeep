extends SceneTree

const Harmony := preload("res://src/presentation/harmony.gd")
const Synth := preload("res://src/presentation/synth.gd")
const Edges := preload("res://tests/sound_edges_test.gd")
const T := preload("res://tests/support/t.gd")

# Bit-exact float32/PCM16 parity (including voicing sample order), concurrent WorkerThreadPool
# determinism, bounded voice storage, and single-reset behavior for Synth chords.

const _REF_LUT_SIZE := 4096
const _REF_LUT_MASK := 4095
const _REF_LUT_QUARTER := 1024
const _REF_LUT_SCALE := float(_REF_LUT_SIZE) / TAU

var _t := T.new("synth_chord_tables_test")


func _initialize() -> void:
	var planted := T.plant_active("--plant-synth-parity")
	_check_pad_parity(planted)
	_check_stab_parity(planted)
	_check_concurrent_determinism()
	_check_bounded_voice_cache_and_reset()
	quit(_t.verdict())


func _check_pad_parity(planted: bool) -> void:
	var voicings: Array = [
		Harmony.PROGRESSION[0]["voicing"],
		[64, 60, 57, 53],
		Harmony.SLUICE[5]["voicing"],
		[55, 57, 62, 64, 58],
		[60, 60, 60, 60],
		[62],
		[],
	]
	var bad_f32: Array = []
	var bad_pcm: Array = []
	var bad_edges: Array = []
	for idx in voicings.size():
		var voicing: Array = voicings[idx]
		var got := Synth.pad_chord(voicing)
		if planted and idx == 0 and got.size() > 128:
			got = got.duplicate()
			got[128] += 0.0002
		var want := _ref_pad_chord(voicing)
		if got.to_byte_array() != want.to_byte_array():
			bad_f32.append(str(voicing))
		if Synth.to_wav(got).data != Synth.to_wav(want).data:
			bad_pcm.append(str(voicing))
		if not voicing.is_empty():
			var pk := Synth.peak(got)
			var faults := Edges.faults(got)
			if pk < 0.2 or pk > 0.95 or not faults.is_empty():
				bad_edges.append("%s(peak=%.3f,faults=%s)" % [str(voicing), pk, str(faults)])
	var fwd := Synth.pad_chord(voicings[0])
	var rev := Synth.pad_chord(voicings[1])
	_t.check("pad_chord matches reference float32 bytes across chord shapes", bad_f32.is_empty(), str(bad_f32))
	_t.check("pad_chord matches reference 16-bit PCM bytes across chord shapes", bad_pcm.is_empty(), str(bad_pcm))
	_t.check("pad_chord preserves voicing sample addition order", fwd.to_byte_array() != rev.to_byte_array())
	_t.check("pad_chord preserves peak bounds and clean edges", bad_edges.is_empty(), str(bad_edges))


func _check_stab_parity(planted: bool) -> void:
	var voicings: Array = [
		Harmony.PROGRESSION[0]["voicing"],
		[64, 60, 57, 53],
		Harmony.SLUICE[5]["voicing"],
		[55, 57, 62, 64, 58],
		[60, 60, 60, 60],
		[62],
		[],
		[-3, 12, 118, 138],
	]
	var bad_f32: Array = []
	var bad_pcm: Array = []
	var bad_edges: Array = []
	for bright in [true, false]:
		for idx in voicings.size():
			var voicing: Array = voicings[idx]
			var got := Synth.stab_chord(voicing, bright)
			if planted and bright and idx == 0 and got.size() > 128:
				got = got.duplicate()
				got[128] += 0.0002
			var want := _ref_stab_chord(voicing, bright)
			var tag := "%s:%s" % ["B" if bright else "D", str(voicing)]
			if got.to_byte_array() != want.to_byte_array():
				bad_f32.append(tag)
			if Synth.to_wav(got).data != Synth.to_wav(want).data:
				bad_pcm.append(tag)
			if not voicing.is_empty():
				var pk := Synth.peak(got)
				var faults := Edges.faults(got)
				if pk < 0.2 or pk > 0.95 or not faults.is_empty():
					bad_edges.append("%s(peak=%.3f,faults=%s)" % [tag, pk, str(faults)])
	var fwd := Synth.stab_chord(voicings[0], true)
	var rev := Synth.stab_chord(voicings[1], true)
	_t.check("stab_chord matches reference float32 bytes for bright and dark voicings", bad_f32.is_empty(), str(bad_f32))
	_t.check("stab_chord matches reference 16-bit PCM bytes for bright and dark voicings", bad_pcm.is_empty(), str(bad_pcm))
	_t.check("stab_chord preserves voicing sample addition order", fwd.to_byte_array() != rev.to_byte_array())
	_t.check("stab_chord preserves peak bounds and clean edges", bad_edges.is_empty(), str(bad_edges))


func _check_concurrent_determinism() -> void:
	Synth.reset_score_ctx()
	var voicings: Array = [
		[47, 50, 54, 59],
		[47, 50, 55, 61],
		[48, 52, 55, 59],
		[48, 52, 56, 61],
	]
	var jobs: Array = []
	for voicing in voicings:
		jobs.append(["pad", voicing])
		jobs.append(["stab_b", voicing])
		jobs.append(["stab_d", voicing])
	var results: Array = []
	results.resize(jobs.size())
	var lock := Mutex.new()
	var task := WorkerThreadPool.add_group_task(
		_render_job.bind(jobs, results, lock),
		jobs.size(),
		4,
		true,
		"synth chord parity",
	)
	WorkerThreadPool.wait_for_group_task_completion(task)
	var bad_repeat: Array = []
	for i in jobs.size():
		var job: Array = jobs[i]
		var kind: String = job[0]
		var voicing: Array = job[1]
		var first: PackedFloat32Array = results[i]
		var second: PackedFloat32Array = (
			Synth.pad_chord(voicing) if kind == "pad" else Synth.stab_chord(voicing, kind == "stab_b")
		)
		if first.to_byte_array() != second.to_byte_array() or Synth.to_wav(first).data != Synth.to_wav(second).data:
			bad_repeat.append("%s:%s" % [kind, str(voicing)])
	var sample_v: Array = voicings[0]
	var ref_ok := (
		(results[0] as PackedFloat32Array).to_byte_array() == _ref_pad_chord(sample_v).to_byte_array()
		and (results[1] as PackedFloat32Array).to_byte_array() == _ref_stab_chord(sample_v, true).to_byte_array()
		and (results[2] as PackedFloat32Array).to_byte_array() == _ref_stab_chord(sample_v, false).to_byte_array()
	)
	_t.check("concurrent WorkerThreadPool pad/stab bakes are deterministic", bad_repeat.is_empty(), str(bad_repeat))
	_t.check("concurrent WorkerThreadPool pad/stab outputs match reference math", ref_ok)


func _check_bounded_voice_cache_and_reset() -> void:
	Synth.reset_score_ctx()
	var cold := Synth.voice_cache_counts()
	_t.check(
		"reset_score_ctx clears chord tables and voice caches",
		int(cold["tables"]) == 0 and int(cold["pad_voices"]) == 0 and int(cold["stab_voices"]) == 0,
		str(cold),
	)
	var pad_extra: Array = []
	for i in Synth.PAD_VOICE_LIMIT + 4:
		pad_extra.append(84 + i)
	Synth.pad_chord(pad_extra)
	var stab_extra: Array = []
	for i in (Synth.STAB_VOICE_LIMIT >> 1) + 4:
		stab_extra.append(84 + i)
	Synth.stab_chord(stab_extra, true)
	Synth.stab_chord(stab_extra, false)
	var bounded := Synth.voice_cache_counts()
	_t.check("non-song pad voice cache stays bounded at PAD_VOICE_LIMIT", int(bounded["pad_voices"]) == Synth.PAD_VOICE_LIMIT, str(bounded))
	_t.check("non-song stab voice cache stays bounded at STAB_VOICE_LIMIT", int(bounded["stab_voices"]) == Synth.STAB_VOICE_LIMIT, str(bounded))
	_t.check("shared chord tables stay bounded at 4", int(bounded["tables"]) == 4, str(bounded))
	var uncached := [48, 49]
	var pad_re := Synth.pad_chord(uncached)
	var stab_re := Synth.stab_chord(uncached, true)
	_t.check("uncached pad voices rebake bit-exact", pad_re.to_byte_array() == _ref_pad_chord(uncached).to_byte_array())
	_t.check("uncached stab voices rebake bit-exact", stab_re.to_byte_array() == _ref_stab_chord(uncached, true).to_byte_array())
	Synth.reset_score_ctx()
	var cleared := Synth.voice_cache_counts()
	_t.check(
		"single reset clears chord tables and voice caches after non-song bakes",
		int(cleared["tables"]) == 0 and int(cleared["pad_voices"]) == 0 and int(cleared["stab_voices"]) == 0,
		str(cleared),
	)


static func _render_job(index: int, jobs: Array, results: Array, lock: Mutex) -> void:
	var job: Array = jobs[index]
	var kind: String = job[0]
	var voicing: Array = job[1]
	var buf: PackedFloat32Array
	if kind == "pad":
		buf = Synth.pad_chord(voicing)
	else:
		buf = Synth.stab_chord(voicing, kind == "stab_b")
	lock.lock()
	results[index] = buf
	lock.unlock()


static func _ref_pad_chord(voicing: Array) -> PackedFloat32Array:
	var lut := PackedFloat32Array()
	lut.resize(_REF_LUT_SIZE)
	for k in _REF_LUT_SIZE:
		lut[k] = sin(float(k) * TAU / float(_REF_LUT_SIZE))
	var swell := PackedFloat32Array()
	swell.resize(Synth.HOLD)
	for i in Synth.HOLD:
		var t := float(i) * Synth.INV_RATE
		swell[i] = minf(1.0, t * 2.8) * (0.93 + 0.07 * sin(TAU * 0.6 * t)) * 0.14
	var n := Synth.HOLD
	var buf := Synth.buffer(n)
	for midi_v in voicing:
		var midi := int(midi_v)
		var f := Harmony.hz(midi - 12)
		var inc1 := f * 0.9974 * Synth.INV_RATE * float(_REF_LUT_SIZE)
		var inc2 := f * 1.0026 * Synth.INV_RATE * float(_REF_LUT_SIZE)
		var p1 := float(midi % 7) * 0.41 * _REF_LUT_SCALE
		var p2 := float(midi % 5) * 0.67 * _REF_LUT_SCALE
		for i in n:
			p1 += inc1
			p2 += inc2
			var i1 := int(p1) & _REF_LUT_MASK
			var i2 := int(p2) & _REF_LUT_MASK
			var s1 := lut[i1]
			var c1 := lut[(i1 + _REF_LUT_QUARTER) & _REF_LUT_MASK]
			var v1 := s1 + 0.68 * s1 * c1 + 0.14 * s1 * (3.0 - 4.0 * s1 * s1)
			var s2 := lut[i2]
			var c2 := lut[(i2 + _REF_LUT_QUARTER) & _REF_LUT_MASK]
			var v2 := s2 + 0.68 * s2 * c2 + 0.14 * s2 * (3.0 - 4.0 * s2 * s2)
			buf[i] += (v1 + v2) * swell[i]
	var low := 0.0
	var a := 1.0 - exp(-TAU * 1500.0 * Synth.INV_RATE)
	for i in n:
		low += a * (buf[i] - low)
		buf[i] = low
	return Synth.declick(Synth.normalize(buf, 0.6), 64, 2000)


static func _ref_stab_chord(voicing: Array, bright: bool) -> PackedFloat32Array:
	var n := Synth.seconds(0.6)
	var buf := Synth.buffer(n)
	var top := 3400.0 if bright else 1050.0
	for midi_v in voicing:
		var midi := int(midi_v)
		var f := Harmony.hz(midi + 12)
		var p1 := float(midi % 5) * 0.19
		var p2 := float(midi % 7) * 0.31
		var psub := 0.0
		var low := 0.0
		var band := 0.0
		for i in n:
			var t := i * Synth.INV_RATE
			p1 = fposmod(p1 + f * 1.0042 * Synth.INV_RATE, 1.0)
			p2 = fposmod(p2 + f * 0.9958 * Synth.INV_RATE, 1.0)
			psub += TAU * f * 0.5 * Synth.INV_RATE
			var raw := ((2.0 * p1 - 1.0) + (2.0 * p2 - 1.0)) * 0.55
			var cutoff := 280.0 + top * exp(-t * 8.5)
			var g := 2.0 * sin(PI * cutoff * Synth.INV_RATE)
			low += g * band
			band += g * (raw - low - 0.45 * band)
			buf[i] += (low + sin(psub) * 0.2) * 0.24 * exp(-t * 3.8)
	for i in n:
		buf[i] = tanh(buf[i] * 1.15)
	return Synth.declick(Synth.normalize(buf, 0.6), 16, 800)

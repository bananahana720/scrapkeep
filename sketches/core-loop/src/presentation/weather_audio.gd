extends RefCounted

# Procedural seamless looping weather beds (Ambient bus) and subtle storm music layers (Music bus)
# for every sound and music_layer named in park weather_rows. Zero external downloads; pure DSP.

const RATE := 22050
const BED_S := 4.0
const LAYER_S := 4.0
const FADE_IN_S := 2.0
const FADE_OUT_S := 2.5
const CROSSFADE_S := 0.35

const BED_DB := {
	"canyon_dawn_bed": -16.0,
	"monsoon_far_thunder": -10.5,
	"bench_morning_bed": -16.0,
	"squall_hiss": -12.5,
	"heat_tick": -15.0,
	"dust_hiss": -12.0,
	"cave_drip": -13.0,
	"monsoon_rain": -11.0,
	"high_wind_bed": -13.5,
	"cloud_hush_bed": -14.0,
	"storm_bed": -11.0,
	"rain_bed": -12.0,
}

const LAYER_DB := {
	"monsoon_pad": -9.0,
	"squall_shaker": -10.5,
	"shimmer_pad": -11.5,
	"dust_grit": -10.5,
	"drip_keys": -10.0,
	"rain_toms": -8.5,
	"layer_cloud_pad": -10.5,
	"layer_rain_hats": -11.0,
}

static var _cache := {}


static func reset_for_tests() -> void:
	_cache.clear()


static func has_bed(id: String) -> bool:
	return BED_DB.has(id)


static func has_layer(id: String) -> bool:
	return LAYER_DB.has(id)


static func bed_db(id: String) -> float:
	return float(BED_DB.get(id, -12.0))


static func layer_db(id: String) -> float:
	return float(LAYER_DB.get(id, -12.0))


static func bed_stream(id: String) -> AudioStreamWAV:
	if id == "" or not BED_DB.has(id):
		return null
	var key := "bed:" + id
	if _cache.has(key):
		return _cache[key]
	var pcm := _render_bed(id)
	var wav := _to_loop_wav(pcm)
	_cache[key] = wav
	return wav


static func layer_stream(id: String) -> AudioStreamWAV:
	if id == "" or not LAYER_DB.has(id):
		return null
	var key := "layer:" + id
	if _cache.has(key):
		return _cache[key]
	var pcm := _render_layer(id)
	var wav := _to_loop_wav(pcm)
	_cache[key] = wav
	return wav


static func _to_loop_wav(pcm: PackedFloat32Array) -> AudioStreamWAV:
	var n := pcm.size()
	var fade := mini(int(CROSSFADE_S * RATE), n / 4)
	# Equal-power loop seam crossfade so looping beds never click.
	var looped := PackedFloat32Array()
	looped.resize(n - fade)
	for i in looped.size():
		if i < fade:
			var t := float(i) / float(fade)
			var a := sin(t * PI * 0.5)
			var b := cos(t * PI * 0.5)
			looped[i] = pcm[i] * a + pcm[n - fade + i] * b
		else:
			looped[i] = pcm[i]
	var peak := 0.001
	for s in looped:
		peak = maxf(peak, absf(s))
	var scale := 0.85 / peak
	var data := PackedByteArray()
	data.resize(looped.size() * 2)
	for i in looped.size():
		data.encode_s16(i * 2, clampi(roundi(looped[i] * scale * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = looped.size()
	wav.data = data
	return wav


static func _render_bed(id: String) -> PackedFloat32Array:
	var n := int((BED_S + CROSSFADE_S) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("weather_bed:" + id)
	var lp1 := 0.0
	var lp2 := 0.0
	match id:
		"canyon_dawn_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, 0.03 + 0.015 * sin(TAU * t / 4.0))
				lp2 = lerpf(lp2, lp1, 0.06)
				out[i] = lp2 * 1.6 + 0.08 * sin(TAU * 92.5 * t) * (0.6 + 0.4 * sin(TAU * t / 4.0))
		"monsoon_far_thunder":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var swell := 0.55 + 0.45 * sin(TAU * t / 4.0 - 0.8)
				lp1 = lerpf(lp1, raw, 0.08 * swell + 0.03)
				var thunder_env := exp(-maxf(0.0, fmod(t + 1.2, 4.0) - 0.15) * 1.4) * (1.0 if fmod(t + 1.2, 4.0) < 3.0 else 0.0)
				lp2 = lerpf(lp2, raw, 0.012)
				out[i] = lp1 * 0.7 + lp2 * (2.4 * thunder_env) + 0.25 * sin(TAU * 46.0 * t) * thunder_env
		"bench_morning_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, 0.055 + 0.02 * sin(TAU * t / 2.0))
				lp2 = lerpf(lp2, lp1, 0.08)
				out[i] = lp2 * 1.4 + 0.05 * sin(TAU * 138.6 * t) * (0.5 + 0.5 * sin(TAU * t / 4.0))
		"squall_hiss":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var gust := 0.5 + 0.5 * pow(0.5 + 0.5 * sin(TAU * t / 2.0), 1.8)
				lp1 = lerpf(lp1, raw, 0.14 * gust + 0.04)
				lp2 = lerpf(lp2, lp1, 0.18)
				out[i] = (lp1 * 0.45 + lp2 * 0.95) * (0.65 + 0.35 * gust)
		"heat_tick":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, 0.025)
				var tick := 0.0
				var phase := fmod(t * 2.5, 1.0)
				if phase < 0.015:
					tick = 0.28 * sin(TAU * 1840.0 * t) * exp(-phase * 260.0)
				out[i] = lp1 * 1.1 + 0.10 * sin(TAU * 110.0 * t) + tick
		"dust_hiss":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var swirl := 0.5 + 0.5 * sin(TAU * t / 2.0 + 0.6)
				lp1 = lerpf(lp1, raw, 0.18 + 0.16 * swirl)
				lp2 = lerpf(lp2, raw, 0.04)
				out[i] = (lp1 * 0.7 + lp2 * 0.8) * (0.65 + 0.35 * swirl)
		"cave_drip":
			var drip_times := [0.35, 1.18, 2.05, 2.82, 3.62]
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, 0.02)
				var s := lp1 * 0.9 + 0.07 * sin(TAU * 62.0 * t)
				for idx in drip_times.size():
					var dt := t - float(drip_times[idx])
					if dt >= 0.0 and dt < 0.35:
						var f := 760.0 + float(idx % 3) * 180.0 + dt * 620.0
						s += 0.42 * sin(TAU * f * dt) * exp(-dt * 20.0)
				out[i] = s
		"monsoon_rain":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, 0.19)
				lp2 = lerpf(lp2, raw, 0.025)
				var patter := 0.78 + 0.22 * sin(TAU * t / 1.33)
				out[i] = lp1 * 0.52 * patter + lp2 * 1.45
		"high_wind_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.5 + 0.5 * sin(TAU * t / 4.0)
				lp1 = lerpf(lp1, raw, 0.14 + 0.10 * sway)
				var rig := 0.11 * sway * sin(TAU * (520.0 + 95.0 * sin(TAU * t / 2.0)) * t)
				out[i] = lp1 * (0.85 + 0.25 * sway) + rig
		"cloud_hush_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, 0.045 + 0.015 * sin(TAU * t / 4.0))
				lp2 = lerpf(lp2, lp1, 0.07)
				out[i] = lp2 * 1.5 + 0.07 * sin(TAU * 164.8 * t) * (0.5 + 0.5 * sin(TAU * t / 4.0))
		"storm_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var gust := 0.5 + 0.5 * sin(TAU * t / 2.0)
				lp1 = lerpf(lp1, raw, 0.11 + 0.08 * gust)
				lp2 = lerpf(lp2, raw, 0.02)
				out[i] = lp1 * 0.55 * gust + lp2 * 1.9
		"rain_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, 0.22)
				lp2 = lerpf(lp2, lp1, 0.25)
				out[i] = (lp1 * 0.4 + lp2 * 0.85) * (0.82 + 0.18 * sin(TAU * t / 2.0))
		_:
			pass
	return out


static func _render_layer(id: String) -> PackedFloat32Array:
	var n := int((LAYER_S + CROSSFADE_S) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("weather_layer:" + id)
	var lp := 0.0
	match id:
		"monsoon_pad":
			for i in n:
				var t := float(i) / RATE
				var env := 0.55 + 0.45 * sin(TAU * t / 4.0 - 0.5)
				out[i] = (sin(TAU * 73.4 * t) * 0.45 + sin(TAU * 110.0 * t) * 0.32 + sin(TAU * 146.8 * t) * 0.18) * env
		"squall_shaker":
			for i in n:
				var t := float(i) / RATE
				var beat := fmod(t * 4.0, 1.0)
				var env := exp(-beat * 18.0) * (1.0 if int(t * 4.0) % 2 == 0 else 0.55)
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.55)
				out[i] = lp * env * 0.7
		"shimmer_pad":
			for i in n:
				var t := float(i) / RATE
				var env := 0.6 + 0.4 * sin(TAU * t / 4.0)
				out[i] = (sin(TAU * 220.0 * t) * 0.3 + sin(TAU * 329.6 * t) * 0.22 + sin(TAU * 440.0 * t) * 0.12) * env
		"dust_grit":
			for i in n:
				var t := float(i) / RATE
				var pulse := 0.5 + 0.5 * sin(TAU * t * 1.5)
				lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.12 + 0.08 * pulse)
				out[i] = lp * pulse + 0.18 * sin(TAU * 82.4 * t) * pulse
		"drip_keys":
			var notes := [293.7, 349.2, 440.0, 523.3, 392.0, 293.7]
			for i in n:
				var t := float(i) / RATE
				var s := 0.0
				for idx in notes.size():
					var dt := t - float(idx) * 0.65 - 0.1
					if dt >= 0.0 and dt < 1.0:
						s += 0.36 * sin(TAU * float(notes[idx]) * dt) * exp(-dt * 4.8)
				out[i] = s
		"rain_toms":
			var hits := [0.0, 0.75, 1.5, 2.0, 2.5, 3.25]
			var pitches := [96.0, 74.0, 110.0, 82.0, 70.0, 92.0]
			for i in n:
				var t := float(i) / RATE
				var s := 0.0
				for idx in hits.size():
					var dt := t - float(hits[idx])
					if dt >= 0.0 and dt < 0.5:
						var f := float(pitches[idx]) * (1.0 + 0.35 * exp(-dt * 28.0))
						s += 0.55 * sin(TAU * f * dt) * exp(-dt * 7.5)
				out[i] = s
		"layer_cloud_pad":
			for i in n:
				var t := float(i) / RATE
				var env := 0.55 + 0.45 * sin(TAU * t / 4.0)
				out[i] = (sin(TAU * 196.0 * t) * 0.32 + sin(TAU * 293.7 * t) * 0.25 + sin(TAU * 392.0 * t) * 0.16) * env
		"layer_rain_hats":
			for i in n:
				var t := float(i) / RATE
				var beat := fmod(t * 4.0, 1.0)
				var env := exp(-beat * 26.0) * (0.9 if int(t * 4.0) % 2 == 1 else 0.4)
				var raw := rng.randf_range(-1.0, 1.0)
				out[i] = (raw - lp) * env * 0.55
				lp = lerpf(lp, raw, 0.6)
		_:
			pass
	return out

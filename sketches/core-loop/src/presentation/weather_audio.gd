extends RefCounted

# Procedural seamless plain weather beds (Ambient bus, >= 24 s with zero countable events) plus
# directional irregular single events (3-4 variants each, never repeated back-to-back, driven by
# the run seed). Pure air/atmosphere only — never lays musical notes or beats over Andrew's music.
# Thread-safe baking via bake_bundle() so audio.gd renders off the main thread behind loading cover.

const RATE := 22050
const BED_S := 24.0
const CROSSFADE_S := 0.6
const FADE_IN_S := 2.0
const FADE_OUT_S := 2.5

const BED_DB := {
	"canyon_dawn_bed": -16.0,
	"monsoon_far_thunder": -11.5,
	"bench_morning_bed": -16.0,
	"squall_hiss": -12.5,
	"heat_tick": -15.5,
	"dust_hiss": -12.0,
	"cave_drip": -14.5,
	"monsoon_rain": -11.5,
	"high_wind_bed": -13.5,
	"cloud_hush_bed": -14.0,
	"storm_bed": -11.5,
	"rain_bed": -12.0,
}

# Irregular one-shot air events tied to beds: {kind, variants, min_s, max_s, db, min_m, max_m}.
const EVENT_SPECS := {
	"monsoon_far_thunder": {"kind": "thunder", "variants": 4, "min_s": 12.0, "max_s": 40.0, "db": -5.5, "min_m": 28.0, "max_m": 58.0},
	"cave_drip": {"kind": "drip", "variants": 4, "min_s": 2.2, "max_s": 7.5, "db": -9.0, "min_m": 10.0, "max_m": 26.0},
	"heat_tick": {"kind": "tick", "variants": 4, "min_s": 2.8, "max_s": 9.5, "db": -12.0, "min_m": 12.0, "max_m": 28.0},
	"squall_hiss": {"kind": "gust", "variants": 4, "min_s": 6.0, "max_s": 18.0, "db": -8.5, "min_m": 18.0, "max_m": 38.0},
	"dust_hiss": {"kind": "gust", "variants": 4, "min_s": 6.0, "max_s": 18.0, "db": -8.5, "min_m": 18.0, "max_m": 38.0},
	"storm_bed": {"kind": "thunder", "variants": 4, "min_s": 10.0, "max_s": 28.0, "db": -7.5, "min_m": 26.0, "max_m": 54.0},
	"monsoon_rain": {"kind": "rain_gust", "variants": 3, "min_s": 8.0, "max_s": 22.0, "db": -9.5, "min_m": 16.0, "max_m": 34.0},
	"rain_bed": {"kind": "rain_gust", "variants": 3, "min_s": 9.0, "max_s": 24.0, "db": -10.0, "min_m": 16.0, "max_m": 34.0},
}

static var _cache := {}


static func reset_for_tests() -> void:
	_cache.clear()


static func has_bed(id: String) -> bool:
	return BED_DB.has(id)


static func bed_db(id: String) -> float:
	return float(BED_DB.get(id, -14.0))


static func event_spec(id: String) -> Dictionary:
	return EVENT_SPECS.get(id, {})


static func is_cached(id: String) -> bool:
	return _cache.has(id)


static func cached_bed(id: String) -> AudioStreamWAV:
	var bundle: Dictionary = _cache.get(id, {})
	return bundle.get("bed", null) as AudioStreamWAV


static func cached_events(id: String) -> Array:
	var bundle: Dictionary = _cache.get(id, {})
	return bundle.get("events", []) as Array


static func store_baked(id: String, bundle: Dictionary) -> void:
	if not bundle.is_empty():
		_cache[id] = bundle


static func bed_stream(id: String) -> AudioStreamWAV:
	if id == "" or not BED_DB.has(id):
		return null
	if not _cache.has(id):
		_cache[id] = bake_bundle(id)
	return cached_bed(id)


static func event_streams(id: String) -> Array:
	if id == "" or not EVENT_SPECS.has(id):
		return []
	if not _cache.has(id):
		_cache[id] = bake_bundle(id)
	return cached_events(id)


# Pure CPU work — safe to run inside WorkerThreadPool off the main thread.
static func bake_bundle(id: String) -> Dictionary:
	if id == "" or not BED_DB.has(id):
		return {}
	var bed := _to_loop_wav(_render_plain_bed(id))
	var events: Array[AudioStreamWAV] = []
	var spec: Dictionary = EVENT_SPECS.get(id, {})
	if not spec.is_empty():
		var kind := String(spec["kind"])
		var count := int(spec["variants"])
		for v in count:
			events.append(_to_oneshot_wav(_render_event(kind, id, v)))
	return {"bed": bed, "events": events}


# Picks the next variant index in [0, count) without repeating last_idx back-to-back.
static func pick_variant(rng: RandomNumberGenerator, count: int, last_idx: int) -> int:
	if count <= 1:
		return 0
	var pick := rng.randi_range(0, count - 1)
	if pick == last_idx:
		pick = (pick + rng.randi_range(1, count - 1)) % count
	return pick


static func _to_loop_wav(pcm: PackedFloat32Array) -> AudioStreamWAV:
	var n := pcm.size()
	var fade := mini(int(CROSSFADE_S * RATE), n / 4)
	var looped := PackedFloat32Array()
	looped.resize(n - fade)
	for i in looped.size():
		if i < fade:
			var t := float(i) / float(fade)
			looped[i] = pcm[i] * sin(t * PI * 0.5) + pcm[n - fade + i] * cos(t * PI * 0.5)
		else:
			looped[i] = pcm[i]
	return _encode_pcm(looped, true)


static func _to_oneshot_wav(pcm: PackedFloat32Array) -> AudioStreamWAV:
	return _encode_pcm(pcm, false)


static func _encode_pcm(pcm: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var peak := 0.001
	for s in pcm:
		peak = maxf(peak, absf(s))
	var scale := 0.85 / peak
	var data := PackedByteArray()
	data.resize(pcm.size() * 2)
	for i in pcm.size():
		data.encode_s16(i * 2, clampi(roundi(pcm[i] * scale * 32767.0), -32768, 32767))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = pcm.size()
	return wav


static func _render_plain_bed(id: String) -> PackedFloat32Array:
	var n := int((BED_S + CROSSFADE_S) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("weather_plain_bed:" + id)
	var lp1 := 0.0
	var lp2 := 0.0
	# Incommensurate slow swells across 24 s so air breathes naturally with zero countable beat.
	match id:
		"canyon_dawn_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.72 + 0.16 * sin(TAU * t / 12.0) + 0.12 * sin(TAU * t / 8.0 + 1.3)
				lp1 = lerpf(lp1, raw, 0.032 * sway + 0.015)
				lp2 = lerpf(lp2, lp1, 0.07)
				out[i] = lp2 * 1.6 * sway
		"monsoon_far_thunder":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.76 + 0.14 * sin(TAU * t / 24.0 + 0.4) + 0.1 * sin(TAU * t / 6.0 + 2.1)
				lp1 = lerpf(lp1, raw, 0.075 * sway + 0.025)
				lp2 = lerpf(lp2, raw, 0.016)
				out[i] = (lp1 * 0.55 + lp2 * 1.35) * sway
		"bench_morning_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.74 + 0.15 * sin(TAU * t / 12.0 + 0.8) + 0.11 * sin(TAU * t / 4.8 + 1.7)
				lp1 = lerpf(lp1, raw, 0.048 * sway + 0.018)
				lp2 = lerpf(lp2, lp1, 0.08)
				out[i] = lp2 * 1.5 * sway
		"squall_hiss":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.7 + 0.18 * sin(TAU * t / 8.0 + 0.2) + 0.12 * sin(TAU * t / 4.8 + 2.5)
				lp1 = lerpf(lp1, raw, 0.13 * sway + 0.038)
				lp2 = lerpf(lp2, lp1, 0.18)
				out[i] = (lp1 * 0.42 + lp2 * 0.98) * sway
		"heat_tick":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.8 + 0.12 * sin(TAU * t / 12.0) + 0.08 * sin(TAU * t / 6.0 + 1.1)
				lp1 = lerpf(lp1, raw, 0.022)
				lp2 = lerpf(lp2, lp1, 0.06)
				out[i] = lp2 * 1.45 * sway
		"dust_hiss":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.72 + 0.16 * sin(TAU * t / 8.0 + 1.4) + 0.12 * sin(TAU * t / 6.0 + 0.3)
				lp1 = lerpf(lp1, raw, 0.14 * sway + 0.04)
				lp2 = lerpf(lp2, raw, 0.038)
				out[i] = (lp1 * 0.48 + lp2 * 0.82) * sway
		"cave_drip":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.82 + 0.11 * sin(TAU * t / 24.0 + 0.9) + 0.07 * sin(TAU * t / 8.0 + 2.0)
				lp1 = lerpf(lp1, raw, 0.018)
				lp2 = lerpf(lp2, lp1, 0.045)
				out[i] = lp2 * 1.55 * sway
		"monsoon_rain":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.82 + 0.1 * sin(TAU * t / 12.0 + 0.5) + 0.08 * sin(TAU * t / 6.0 + 2.7)
				lp1 = lerpf(lp1, raw, 0.17 * sway + 0.04)
				lp2 = lerpf(lp2, raw, 0.025)
				out[i] = (lp1 * 0.45 + lp2 * 1.35) * sway
		"high_wind_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.72 + 0.16 * sin(TAU * t / 12.0 + 1.8) + 0.12 * sin(TAU * t / 4.8 + 0.6)
				lp1 = lerpf(lp1, raw, 0.11 * sway + 0.03)
				lp2 = lerpf(lp2, lp1, 0.14)
				out[i] = (lp1 * 0.45 + lp2 * 0.95) * sway
		"cloud_hush_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.78 + 0.14 * sin(TAU * t / 24.0 + 2.2) + 0.08 * sin(TAU * t / 8.0 + 0.5)
				lp1 = lerpf(lp1, raw, 0.042 * sway + 0.015)
				lp2 = lerpf(lp2, lp1, 0.07)
				out[i] = lp2 * 1.6 * sway
		"storm_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.7 + 0.18 * sin(TAU * t / 12.0 + 0.3) + 0.12 * sin(TAU * t / 4.8 + 1.9)
				lp1 = lerpf(lp1, raw, 0.1 * sway + 0.03)
				lp2 = lerpf(lp2, raw, 0.018)
				out[i] = (lp1 * 0.48 + lp2 * 1.75) * sway
		"rain_bed":
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var sway := 0.84 + 0.09 * sin(TAU * t / 12.0 + 1.2) + 0.07 * sin(TAU * t / 6.0 + 0.4)
				lp1 = lerpf(lp1, raw, 0.2 * sway + 0.035)
				lp2 = lerpf(lp2, lp1, 0.24)
				out[i] = (lp1 * 0.36 + lp2 * 0.88) * sway
		_:
			pass
	return out


static func _render_event(kind: String, bed_id: String, variant: int) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("weather_evt:%s:%s:%d" % [bed_id, kind, variant])
	match kind:
		"thunder":
			var dur := 2.8 + float(variant) * 0.45
			var n := int(dur * RATE)
			var out := PackedFloat32Array()
			out.resize(n)
			var lp1 := 0.0
			var lp2 := 0.0
			var peak_at := rng.randf_range(0.18, 0.48)
			var crack_at := rng.randf_range(0.05, 0.22)
			var sub_hz := 38.0 + float(variant) * 4.5
			for i in n:
				var t := float(i) / RATE
				var raw := rng.randf_range(-1.0, 1.0)
				var attack := clampf(t / peak_at, 0.0, 1.0)
				var decay := exp(-maxf(0.0, t - peak_at) * (1.15 + float(variant) * 0.14))
				var rumble_mod := 0.65 + 0.35 * sin(TAU * t * (1.2 + float(variant) * 0.28))
				var crack := exp(-pow((t - crack_at) / 0.09, 2.0)) * (0.42 if variant % 2 == 0 else 0.26)
				lp1 = lerpf(lp1, raw, 0.016)
				lp2 = lerpf(lp2, raw, 0.095)
				out[i] = (lp1 * 2.5 * attack * decay * rumble_mod) + (lp2 * crack) + (0.2 * sin(TAU * sub_hz * t) * attack * decay)
			return out
		"drip":
			var dur := 0.36
			var n := int(dur * RATE)
			var out := PackedFloat32Array()
			out.resize(n)
			var base_f: float = [680.0, 820.0, 990.0, 1180.0][variant % 4]
			var sweep := 520.0 + float(variant) * 110.0
			var tail := 18.0 + float(variant) * 2.5
			for i in n:
				var t := float(i) / RATE
				var f := float(base_f) + t * sweep
				var env := clampf(t / 0.004, 0.0, 1.0) * exp(-t * tail)
				var echo := 0.0
				if t > 0.11:
					var dt := t - 0.11
					echo = 0.22 * sin(TAU * (float(base_f) + dt * sweep * 0.7) * dt) * exp(-dt * (tail + 4.0))
				out[i] = 0.7 * sin(TAU * f * t) * env + echo
			return out
		"tick":
			var dur := 0.18
			var n := int(dur * RATE)
			var out := PackedFloat32Array()
			out.resize(n)
			var f: float = [1320.0, 1680.0, 2050.0, 2420.0][variant % 4]
			var damp := 42.0 + float(variant) * 9.0
			for i in n:
				var t := float(i) / RATE
				var env := clampf(t / 0.002, 0.0, 1.0) * exp(-t * damp)
				out[i] = (0.55 * sin(TAU * float(f) * t) + 0.2 * sin(TAU * float(f) * 2.31 * t)) * env
			return out
		"gust":
			var dur := 2.4 + float(variant) * 0.55
			var n := int(dur * RATE)
			var out := PackedFloat32Array()
			out.resize(n)
			var lp1 := 0.0
			var lp2 := 0.0
			var peak_at := dur * rng.randf_range(0.32, 0.55)
			var cut := 0.09 + float(variant) * 0.025
			for i in n:
				var t := float(i) / RATE
				var env := sin(clampf(t / peak_at, 0.0, 1.0) * PI * 0.5) if t < peak_at else pow(maxf(0.0, 1.0 - (t - peak_at) / maxf(dur - peak_at, 0.1)), 1.7)
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, cut * (0.55 + 0.45 * env) + 0.025)
				lp2 = lerpf(lp2, lp1, 0.18)
				out[i] = (lp1 * 0.42 + lp2 * 0.95) * env
			return out
		"rain_gust":
			var dur := 2.1 + float(variant) * 0.5
			var n := int(dur * RATE)
			var out := PackedFloat32Array()
			out.resize(n)
			var lp1 := 0.0
			var lp2 := 0.0
			var peak_at := dur * rng.randf_range(0.35, 0.58)
			for i in n:
				var t := float(i) / RATE
				var env := sin(clampf(t / peak_at, 0.0, 1.0) * PI * 0.5) if t < peak_at else pow(maxf(0.0, 1.0 - (t - peak_at) / maxf(dur - peak_at, 0.1)), 1.5)
				var raw := rng.randf_range(-1.0, 1.0)
				lp1 = lerpf(lp1, raw, 0.18 + 0.08 * env)
				lp2 = lerpf(lp2, raw, 0.04)
				out[i] = (lp1 * 0.48 + lp2 * 0.85) * env
			return out
	return PackedFloat32Array()

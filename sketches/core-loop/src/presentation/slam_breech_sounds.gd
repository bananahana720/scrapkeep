extends RefCounted

# The sounds of the slam breech, struck from a few layers each. The rows are the whole recipe:
#   thump  a low body that falls from `hz` to `to`
#   ring   struck metal, `hz` and three partials that are no chord of it
#   bell   a clean note
#   crack  a burst of noise, brighter the higher `hz`
# `at` and `len` are seconds, `gain` is the share of full level.

const RATE := 44100
const TAIL_S := 0.02
const PARTIALS := [[1.0, 1.0], [2.76, 0.55], [5.4, 0.3], [8.93, 0.16]]
const BELL := [[1.0, 1.0], [2.0, 0.35], [3.01, 0.16]]

const ROWS := {
	"tap": [["crack", 0.0, 0.02, 5200, 0, 0.3], ["thump", 0.0, 0.07, 210, 120, 0.4], ["ring", 0.0, 0.03, 1900, 0, 0.22],
		["ring", 0.13, 0.05, 700, 0, 0.16]],
	"notch": [["crack", 0.0, 0.008, 6000, 0, 0.25], ["ring", 0.0, 0.05, 900, 0, 0.32]],
	"full": [["thump", 0.0, 0.12, 165, 95, 0.75], ["ring", 0.0, 0.07, 410, 0, 0.28], ["crack", 0.0, 0.01, 3000, 0, 0.25]],
	"shot": [["crack", 0.0, 0.1, 6500, 0, 0.95], ["thump", 0.0, 0.2, 130, 46, 0.85], ["ring", 0.045, 0.06, 620, 0, 0.22],
		["ring", 0.14, 0.11, 300, 0, 0.3], ["ring", 0.2, 0.07, 430, 0, 0.18]],
	"slammed_shot": [["crack", 0.0, 0.16, 5500, 0, 1.1], ["thump", 0.0, 0.34, 120, 36, 1.0], ["ring", 0.0, 0.12, 980, 0, 0.25],
		["ring", 0.16, 0.12, 290, 0, 0.32], ["ring", 0.23, 0.08, 410, 0, 0.2]],
	"slam": [["crack", 0.0, 0.04, 4000, 0, 0.8], ["thump", 0.0, 0.16, 150, 62, 0.95], ["ring", 0.0, 0.13, 236, 0, 0.42],
		["ring", 0.035, 0.05, 1350, 0, 0.22]],
	"note": [["bell", 0.0, 0.5, 587.33, 0, 0.34]],
	"tooth": [["crack", 0.0, 0.006, 5000, 0, 0.18], ["ring", 0.0, 0.03, 520, 0, 0.16]],
	"shut": [["thump", 0.0, 0.06, 200, 130, 0.35], ["ring", 0.0, 0.06, 360, 0, 0.26]],
	"clack": [["crack", 0.0, 0.012, 1800, 0, 0.5], ["thump", 0.0, 0.05, 520, 380, 0.5], ["thump", 0.085, 0.05, 390, 270, 0.4]],
	"unload": [["ring", 0.0, 0.04, 480, 0, 0.2], ["ring", 0.07, 0.05, 360, 0, 0.16]],
	"plate": [["ring", 0.0, 0.22, 2600, 0, 0.2], ["ring", 0.17, 0.12, 2720, 0, 0.12], ["ring", 0.27, 0.08, 2650, 0, 0.07]],
}

static var _made := {}


static func reset_for_tests() -> void:
	_made.clear()


static func stream(id: String) -> AudioStreamWAV:
	if not _made.has(id):
		_made[id] = _wav(pcm(id))
	return _made[id]


static func warm() -> void:
	for id: String in ROWS:
		stream(id)


static func pcm(id: String) -> PackedFloat32Array:
	var longest := 0.0
	for row: Array in ROWS[id]:
		longest = maxf(longest, float(row[1]) + float(row[2]) * 2.2)
	var out := PackedFloat32Array()
	out.resize(int((longest + TAIL_S) * RATE))
	var noise := RandomNumberGenerator.new()
	noise.seed = hash(id)
	for row: Array in ROWS[id]:
		_lay(out, row, noise)
	return out


static func _lay(out: PackedFloat32Array, row: Array, noise: RandomNumberGenerator) -> void:
	var from := int(float(row[1]) * RATE)
	var length := float(row[2])
	var hz := float(row[3])
	var gain := float(row[5])
	var many := mini(int(length * 2.2 * RATE), out.size() - from)
	match String(row[0]):
		"thump":
			var phase := 0.0
			for i in many:
				var t := float(i) / RATE
				phase += TAU * lerpf(float(row[4]), hz, exp(-t / (length * 0.25))) / RATE
				out[from + i] += tanh(sin(phase) * 1.6) * gain * _fall(t, length)
		"crack":
			var low := 0.0
			var keep := exp(-TAU * hz / RATE)
			var slow := 0.0
			for i in many:
				var t := float(i) / RATE
				low = lerpf(noise.randf_range(-1.0, 1.0), low, keep)
				slow = lerpf(low, slow, 0.96)
				out[from + i] += (low - slow) * gain * _fall(t, length)
		var kind:
			for partial: Array in (BELL if kind == "bell" else PARTIALS):
				var pitch := hz * float(partial[0])
				if pitch > RATE * 0.4:
					continue
				var turn := TAU * pitch / RATE
				# The high ones die first, as in a struck plate.
				var hold := length / (1.0 + 0.35 * (float(partial[0]) - 1.0))
				for i in many:
					out[from + i] += sin(turn * i) * gain * float(partial[1]) * _fall(float(i) / RATE, hold)


static func _fall(t: float, length: float) -> float:
	return minf(t / 0.0008, 1.0) * exp(-t * 3.2 / length)


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	var tail := int(TAIL_S * RATE)
	for i in samples.size():
		var end := minf(1.0, float(samples.size() - i) / tail)
		bytes.encode_s16(i * 2, int(tanh(samples[i]) * end * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav

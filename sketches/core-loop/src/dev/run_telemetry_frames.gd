extends RefCounted
# Frame times of one stage attempt: two fixed histograms, every frame and frames in a fight, and
# the worst fight frames. All of it is sized once, so adding a frame allocates nothing.

const BIN_MS := 0.1
const BINS := 2500
const MIN_FRAMES := 120
const SPIKES := 5
const SPIKE_MS := 16.7
const LOW_SHARE := 0.01

var _all := PackedInt32Array()
var _fight := PackedInt32Array()
var _n := 0
var _fight_n := 0
var _worst := 0.0
var _fight_worst := 0.0
var _spike_ms := PackedFloat32Array()
var _spike_s := PackedFloat32Array()
var _spike_alive := PackedInt32Array()


func _init() -> void:
	_all.resize(BINS)
	_fight.resize(BINS)
	_spike_ms.resize(SPIKES)
	_spike_s.resize(SPIKES)
	_spike_alive.resize(SPIKES)


func reset() -> void:
	_all.fill(0)
	_fight.fill(0)
	_spike_ms.fill(0.0)
	_n = 0
	_fight_n = 0
	_worst = 0.0
	_fight_worst = 0.0


func add(ms: float, fighting: bool, s: float, alive: int) -> void:
	# The last bin holds everything past the scale; the worst frame is kept exactly beside it.
	var bin := clampi(int(ms / BIN_MS), 0, BINS - 1)
	_all[bin] += 1
	_n += 1
	_worst = maxf(_worst, ms)
	if not fighting:
		return
	_fight[bin] += 1
	_fight_n += 1
	_fight_worst = maxf(_fight_worst, ms)
	if ms > SPIKE_MS:
		_note_spike(ms, s, alive)


func _note_spike(ms: float, s: float, alive: int) -> void:
	var least := 0
	for i in range(1, SPIKES):
		if _spike_ms[i] < _spike_ms[least]:
			least = i
	if ms > _spike_ms[least]:
		_spike_ms[least] = ms
		_spike_s[least] = s
		_spike_alive[least] = alive


func summary() -> Dictionary:
	return {"all": stats(_all, _n, _worst), "fight": stats(_fight, _fight_n, _fight_worst)}


func spikes() -> Array:
	var out := []
	for i in SPIKES:
		if _spike_ms[i] > 0.0:
			out.append({"s": snappedf(_spike_s[i], 0.01), "ms": snappedf(_spike_ms[i], 0.1), "alive": _spike_alive[i]})
	out.sort_custom(func(a, b): return a["ms"] > b["ms"])
	return out


# A frame counts as the middle of its bin, and never as more than the worst one.
static func stats(bins: PackedInt32Array, n: int, worst: float) -> Variant:
	if n < MIN_FRAMES:
		return null
	var slowest := maxi(1, ceili(n * LOW_SHARE))
	var low_sum := 0.0
	var seen := 0
	var p99 := -1.0
	var p50 := -1.0
	var p99_at := n - ceili(n * 0.99) + 1
	var p50_at := n - ceili(n * 0.5) + 1
	for i in range(bins.size() - 1, -1, -1):
		var count := bins[i]
		if count == 0:
			continue
		var ms := worst if i == bins.size() - 1 else minf(worst, (i + 0.5) * BIN_MS)
		if seen < slowest:
			low_sum += ms * mini(count, slowest - seen)
		seen += count
		if p99 < 0.0 and seen >= p99_at:
			p99 = ms
		if seen >= p50_at:
			p50 = ms
			break
	return {"n": n, "p50_ms": snappedf(p50, 0.01), "p99_ms": snappedf(p99, 0.01),
		"low1_fps": snappedf(1000.0 * slowest / low_sum, 0.1), "worst_ms": snappedf(worst, 0.01)}

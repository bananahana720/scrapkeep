extends RefCounted
# The sounds a pilot's own skills make from notes. They are made on a worker when the run starts, so a hit
# finds them ready: no picture waits for a sound. A job is an array, its first word naming the recipe.

const Harmony := preload("res://src/presentation/harmony.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Synth := preload("res://src/presentation/synth.gd")

# A hit's sound may start this much after the hit. Later than that it is left out once.
const GRACE_MS := 60
const BLOCK := 256
const HAT_GAIN := 0.35
const ROLL_END_GAIN := 0.8

static var _lock := Mutex.new()
static var _made := {}

# False makes a missing sound on the spot: a headless test waits for no worker.
var ahead := false
var grace_ms := GRACE_MS
var left_out: Array = []
var _tasks := {}
var _waiting: Array = []
var _pilot_task := -1
var _stop := [false]


static func reset_for_tests() -> void:
	_lock.lock()
	_made.clear()
	_lock.unlock()
	_lock = Mutex.new()


static func has(job: Array) -> bool:
	_lock.lock()
	var hit := _made.has(str(job))
	_lock.unlock()
	return hit


static func ready(job: Array) -> Variant:
	_lock.lock()
	var hit: Variant = _made.get(str(job))
	_lock.unlock()
	return hit


# Starts on a pilot's sounds and stops on those of the pilot before. What is made stays made.
func prepare(jobs: Array) -> void:
	if not ahead:
		return
	_end_pilot_task()
	var missing := jobs.filter(func(job: Array): return not has(job))
	if missing.is_empty():
		return
	_stop = [false]
	_begin()
	_pilot_task = WorkerThreadPool.add_task(_make_all.bind(missing, _stop), false, "skill sounds")


# Has a sound made that a cue will ask for later.
func ask(job: Array) -> void:
	if not ahead or _tasks.has(str(job)) or has(job):
		return
	_begin()
	_tasks[str(job)] = WorkerThreadPool.add_task(_make_all.bind([job], [false]), true, "skill sound")


# Hands what the jobs made to `play`, in their order: now, or within GRACE_MS, or not at all.
func want(jobs: Array, play: Callable, drop := Callable()) -> void:
	if not ahead:
		_make_all(jobs, [false])
	var hits := jobs.map(ready)
	if not null in hits:
		play.callv(hits)
		return
	for job in jobs:
		ask(job)
	_waiting.append({"jobs": jobs, "play": play, "drop": drop, "until": SimClock.msec() + grace_ms})


func tend() -> void:
	for key in _tasks.keys():
		if WorkerThreadPool.is_task_completed(_tasks[key]):
			_end(_tasks[key])
			_tasks.erase(key)
	if _pilot_task >= 0 and WorkerThreadPool.is_task_completed(_pilot_task):
		_end_pilot_task()
	if _waiting.is_empty():
		return
	var still: Array = []
	for wait in _waiting:
		var hits: Array = wait["jobs"].map(ready)
		if SimClock.msec() > int(wait["until"]):
			left_out.append(wait["jobs"])
			if wait["drop"].is_valid():
				wait["drop"].call()
		elif not null in hits:
			wait["play"].callv(hits)
		else:
			still.append(wait)
	_waiting = still


func busy() -> bool:
	return _pilot_task >= 0 or not _tasks.is_empty()


func settle() -> void:
	_waiting.clear()
	_end_pilot_task()
	for key in _tasks:
		_end(_tasks[key])
	_tasks.clear()


func _end_pilot_task() -> void:
	if _pilot_task >= 0:
		_stop[0] = true
		_end(_pilot_task)
		_pilot_task = -1


static func _begin() -> void:
	SfxBank.begin_worker_phase()
	Synth.begin_worker_phase()


static func _end(task: int) -> void:
	WorkerThreadPool.wait_for_task_completion(task)
	SfxBank.end_worker_phase()
	Synth.end_worker_phase()


static func _make_all(jobs: Array, stop: Array) -> void:
	for job in jobs:
		if stop[0]:
			return
		if has(job):
			continue
		var made: Variant = make(job)
		_lock.lock()
		_made[str(job)] = made
		_lock.unlock()


static func make(job: Array) -> Variant:
	match String(job[0]):
		"chimes": return Synth.to_wav(_chimes(job[1], job[2]))
		"clip": return Synth.to_wav(SfxBank.tally_recipe(job[1], job[2], job[3]))
		"claw": return Synth.to_wav(_claw(job[1], job[2], job[3]))
		"hit": return _part(_shifted_snare(job[1]))
		"note": return _part(Synth.declick(Synth.note(job[1], job[2]).duplicate()))
		"hat": return _part(Synth.hat(false))
	push_error("skill sounds: no recipe named %s" % job[0])
	return null


static func _chimes(notes: Array, chord: bool) -> PackedFloat32Array:
	var buf := Synth.buffer(Synth.seconds(2.6) + Harmony.STEP * notes.size())
	for i in notes.size():
		Synth.add_into(buf, Synth.note("chime", int(notes[i])), 0 if chord else i * Harmony.STEP, 0.7 / sqrt(float(notes.size())))
	return buf


static func _claw(ratchet: String, notes: Array, step: float) -> PackedFloat32Array:
	var samples := Synth.buffer(Synth.seconds(0.9))
	Synth.add_into(samples, SfxBank.samples(ratchet), 0, 0.5)
	for i in notes.size():
		var duration := Synth.seconds(0.45 if i == notes.size() - 1 else 0.1)
		Synth.add_into(samples, Synth.declick(Synth.note("reese", int(notes[i])).slice(0, duration)), Synth.seconds(step * (i + 1)), 0.65)
	return Synth.normalize(samples)


static func _shifted_snare(steps: int) -> PackedFloat32Array:
	var source := Synth.snare()
	var ratio := Harmony.ratio(steps)
	var samples := Synth.buffer(ceili(source.size() / ratio))
	for i in samples.size():
		var at := minf(i * ratio, source.size() - 1)
		var lo := floori(at)
		samples[i] = lerpf(source[lo], source[mini(lo + 1, source.size() - 1)], at - lo)
	return Synth.declick(samples)


# A piece of a sound whose length is only known at the hit: its samples, their bytes, and the loudest of each block.
static func _part(samples: PackedFloat32Array) -> Dictionary:
	var tops := PackedFloat32Array()
	for from in range(0, samples.size(), BLOCK):
		tops.append(Synth.peak(samples.slice(from, from + BLOCK)))
	return {"samples": samples, "data": Synth.to_wav(samples).data, "tops": tops}


# Rivet's punch: the note, and the hit twice once the pulse has crossed the gap.
static func punch(note: Dictionary, hit: Dictionary, delay: float, stretch: float) -> AudioStreamSynchronized:
	var layers := [[note, 0, 0.7], [hit, Synth.seconds(delay * stretch), 0.5], [hit, Synth.seconds((delay + 0.03) * stretch), 0.35]]
	var length := Synth.seconds(0.9 * stretch)
	return _laid(layers, length, _top(layers, length))


# Rivet's ride: hats as long as it lasts, then the note.
static func roll(note: Dictionary, hat: Dictionary, step: float, seconds: float, stretch: float) -> AudioStreamSynchronized:
	var layers: Array = []
	var end := Synth.seconds(seconds * stretch)
	var tick := 0.0
	while tick < seconds * stretch:
		layers.append([hat, Synth.seconds(tick), HAT_GAIN])
		tick += step * stretch
	layers.append([note, end, ROLL_END_GAIN])
	# Every hat before the note is as loud as the first.
	var told := layers.filter(func(layer: Array): return layer[1] == 0 or layer[1] + hat["samples"].size() > end)
	return _laid(layers, Synth.seconds((seconds + 0.5) * stretch), _top(told, Synth.seconds((seconds + 0.5) * stretch)))


# Layers as one voice, as loud as if they had been added up and brought to 0.9. Each lies in its own stream behind its own
# silence, so the whole sound is never added up here. Hats share two streams: every hat ends before the next but one begins.
static func _laid(layers: Array, length: int, top: float) -> AudioStreamSynchronized:
	var level := 0.9 / maxf(0.00001, top)
	var tracks: Array = []
	for layer in layers:
		var data: PackedByteArray = layer[0]["data"]
		var at: int = layer[1]
		if at >= length:
			continue
		var home: Array = []
		for track in tracks:
			if is_equal_approx(track[1], layer[2]) and track[0].size() <= at * 2:
				home = track
				break
		if home.is_empty():
			home = [PackedByteArray(), layer[2]]
			tracks.append(home)
		var bytes: PackedByteArray = home[0]
		bytes.resize(at * 2)
		bytes.append_array(data.slice(0, (length - at) * 2))
		home[0] = bytes
	tracks[0][0].resize(length * 2)
	var out := AudioStreamSynchronized.new()
	out.stream_count = tracks.size()
	for i in tracks.size():
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = Synth.RATE
		wav.data = tracks[i][0]
		out.set_sync_stream(i, wav)
		out.set_sync_stream_volume(i, linear_to_db(float(tracks[i][1]) * level))
	return out


# The loudest sample of the layers together. A block that sounds alone is as loud as it was made; of the others only
# those are added up that could be the loudest.
static func _top(layers: Array, length: int) -> float:
	var top := 0.0
	var shared: Array = []
	for layer in layers:
		var tops: PackedFloat32Array = layer[0]["tops"]
		for k in tops.size():
			var from: int = layer[1] + k * BLOCK
			var to := mini(from + BLOCK, length)
			if from >= to:
				break
			var bound := 0.0
			for other in layers:
				bound += _loudest(other, from, to)
			if bound <= tops[k] * layer[2] and from + BLOCK <= length:
				top = maxf(top, bound)
			else:
				shared.append([bound, from, to])
	shared.sort_custom(func(a, z): return a[0] > z[0])
	for block in shared:
		if block[0] <= top:
			break
		var sum := PackedFloat32Array()
		sum.resize(block[2] - block[1])
		for layer in layers:
			var samples: PackedFloat32Array = layer[0]["samples"]
			for n in range(maxi(block[1], layer[1]), mini(block[2], layer[1] + samples.size())):
				sum[n - block[1]] += samples[n - layer[1]] * layer[2]
		top = maxf(top, Synth.peak(sum))
	return top


# No sample of a layer between two places is louder than this.
static func _loudest(layer: Array, from: int, to: int) -> float:
	var tops: PackedFloat32Array = layer[0]["tops"]
	var most := 0.0
	for k in range(maxi(0, floori(float(from - layer[1]) / BLOCK)), mini(tops.size(), ceili(float(to - layer[1]) / BLOCK))):
		most = maxf(most, tops[k])
	return most * layer[2]

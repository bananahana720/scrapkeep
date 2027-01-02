extends RefCounted

# Heavy machines meet, made from nothing but struck metal: plates that ring at the uneven heights of a real plate and
# go quiet from the top down, a short weight under them, and the pieces that come loose.
# Four blows that a listener tells apart without the picture:
#   ram     a weight, a crunch of plates and a tear, all of it in a sixth of a second
#   hook    a clamp that shuts: two dry clacks, no weight
#   throw   a low clack that lets go, links of chain, and a heave of low air
#   smash   the thrown machine lands: the deepest weight, one bounce that clangs, then pieces that rattle to rest
# Every one has TAKES takes, so a row of hits is no machine gun. A take is the same each time it is made.
const Synth := preload("res://src/presentation/synth.gd")

const TAKES := 4
# The heights of a free plate over its lowest one.
const PLATE: Array[float] = [1.0, 1.42, 1.93, 2.41, 3.07, 3.56, 4.3, 5.1, 6.2, 7.7]
# A tone is over when it has faded this many times by e.
const FADES := 7.0
# From here up to 5 kHz the ear belongs to the warnings. The hook rings wholly below it: it has no weight to be known by.
const HOOK_TOP := 1500.0


static func ram(take: int, hard: bool) -> PackedFloat32Array:
	var dice := _dice(11 if hard else 23, take)
	var buf := Synth.buffer(Synth.seconds(0.34))
	_weight(buf, 0.0, 96.0, 50.0, 0.05 if hard else 0.032, 1.1 if hard else 0.65)
	_dust(buf, 0.0, 620.0, 0.024, 0.9, dice)
	_dust(buf, 0.0, 3200.0, 0.0035, 0.5, dice)
	# The plates give way one after the other, faster than an ear can count.
	var low := 205.0 if hard else 290.0
	var at := 0.0
	for i in 6:
		_plate(buf, at, low * dice.randf_range(0.94, 1.45), 0.042 if hard else 0.03, 0.75 * pow(0.82, i), dice)
		at += dice.randf_range(0.007, 0.019)
	for i in 4:
		_plate(buf, dice.randf_range(0.09, 0.2), dice.randf_range(640.0, 980.0), 0.016, 0.09, dice)
	buf = Synth.normalize(buf, 1.0)
	_crunch(buf, 0.06 if hard else 0.03, 2.0 if hard else 0.7, dice)
	return _done(buf, 2.8)


# Steel that tears: short bursts of rough noise, each weaker than the last. It is over before a warning could need the room.
static func _crunch(buf: PackedFloat32Array, length: float, gain: float, dice: RandomNumberGenerator) -> void:
	var at := 0.0
	while at < length:
		var left := 1.0 - at / length
		_dust(buf, at, dice.randf_range(1400.0, 2500.0), 0.005, gain * left * dice.randf_range(0.8, 1.0), dice, 0.6)
		at += dice.randf_range(0.004, 0.009)


static func hook(take: int) -> PackedFloat32Array:
	var dice := _dice(37, take)
	var buf := Synth.buffer(Synth.seconds(0.17))
	var high := dice.randf_range(0.96, 1.05)
	_plate(buf, 0.0, 590.0 * high, 0.013, 0.75, dice, HOOK_TOP)
	_dust(buf, 0.0, 1100.0, 0.003, 0.5, dice)
	var shut := dice.randf_range(0.036, 0.044)
	_plate(buf, shut, 790.0 * high, 0.024, 1.0, dice, HOOK_TOP)
	_plate(buf, shut, 460.0 * high, 0.024, 0.9, dice, HOOK_TOP)
	_dust(buf, shut, 1000.0, 0.004, 0.6, dice)
	return _done(buf, 1.7)


static func throw_off(take: int) -> PackedFloat32Array:
	var dice := _dice(53, take)
	var buf := Synth.buffer(Synth.seconds(0.21))
	# It is heavy, so it heaves: the low air swells behind the clack.
	_plate(buf, 0.0, 255.0 * dice.randf_range(0.95, 1.06), 0.026, 0.9, dice)
	_dust(buf, 0.0, 900.0, 0.006, 0.6, dice)
	var at := 0.016
	for i in 4:
		_plate(buf, at, dice.randf_range(560.0, 760.0), 0.007, 0.34 - 0.06 * i, dice)
		at += dice.randf_range(0.014, 0.03)
	_air(buf, 0.01, 0.2, 150.0, 330.0, 1.9, dice)
	_air(buf, 0.03, 0.17, 700.0, 1100.0, 0.7, dice)
	return _done(buf, 2.0)


static func smash(take: int) -> PackedFloat32Array:
	var dice := _dice(71, take)
	var buf := Synth.buffer(Synth.seconds(0.7))
	_weight(buf, 0.0, 82.0, 41.0, 0.085, 1.5)
	_dust(buf, 0.0, 480.0, 0.045, 1.0, dice)
	_dust(buf, 0.0, 3600.0, 0.006, 0.6, dice)
	_plate(buf, 0.0, 158.0 * dice.randf_range(0.94, 1.08), 0.1, 0.8, dice)
	_plate(buf, 0.012, 236.0 * dice.randf_range(0.94, 1.08), 0.085, 0.6, dice)
	for i in 7:
		_plate(buf, dice.randf_range(0.01, 0.085), dice.randf_range(330.0, 900.0), 0.034, 0.3, dice)
	# It bounces once, and that is the clang a ram never has. Then the pieces fall further and further apart.
	var again := dice.randf_range(0.115, 0.14)
	_dust(buf, again, 700.0, 0.014, 0.7, dice)
	_plate(buf, again, 262.0 * dice.randf_range(0.94, 1.08), 0.075, 0.75, dice)
	_plate(buf, again + 0.006, 415.0 * dice.randf_range(0.94, 1.08), 0.06, 0.55, dice)
	_rattle(buf, again + 0.07, dice)
	return _done(buf, 2.0)


static func _rattle(buf: PackedFloat32Array, from: float, dice: RandomNumberGenerator) -> void:
	var at := from
	var gap := 0.022
	for i in 9:
		_plate(buf, at, dice.randf_range(520.0, 1350.0), 0.018, 0.2 * pow(0.84, i), dice)
		at += gap * dice.randf_range(0.7, 1.3)
		gap *= 1.16


static func _dice(blow: int, take: int) -> RandomNumberGenerator:
	var dice := RandomNumberGenerator.new()
	dice.seed = blow * 1000 + take
	return dice


static func _done(buf: PackedFloat32Array, press: float) -> PackedFloat32Array:
	var top := Synth.peak(buf)
	for i in buf.size():
		buf[i] = tanh(buf[i] / top * press)
	return Synth.declick(Synth.normalize(buf, 0.9), 4, 500)


# A struck plate. Each height is one fading tone, and the higher it lies the sooner it is gone.
static func _plate(buf: PackedFloat32Array, at: float, low: float, fade: float, gain: float, dice: RandomNumberGenerator, top := INF) -> void:
	var start := Synth.seconds(at)
	for k in PLATE.size():
		var hz := low * PLATE[k] * dice.randf_range(0.985, 1.015)
		var loud := gain * dice.randf_range(0.6, 1.0) / (1.0 + 0.4 * k)
		if hz > top:
			continue
		var tau := fade * pow(low / hz, 0.45)
		var turn := TAU * hz * Synth.INV_RATE
		var keep := exp(-Synth.INV_RATE / tau)
		var last := 0.0
		var now := loud * keep * sin(turn)
		var pull := 2.0 * keep * cos(turn)
		var lose := keep * keep
		for i in range(start + 1, mini(buf.size(), start + int(tau * FADES / Synth.INV_RATE))):
			buf[i] += now
			var next := pull * now - lose * last
			last = now
			now = next


static func _weight(buf: PackedFloat32Array, at: float, from_hz: float, to_hz: float, fade: float, gain: float) -> void:
	var start := Synth.seconds(at)
	var phase := 0.0
	for i in range(start, mini(buf.size(), start + int(fade * FADES / Synth.INV_RATE))):
		var t := (i - start) * Synth.INV_RATE
		phase += TAU * (to_hz + (from_hz - to_hz) * exp(-t / 0.022)) * Synth.INV_RATE
		buf[i] += gain * sin(phase) * minf(1.0, t / 0.002) * exp(-t / fade)


# What is ground between the plates: noise around one height.
static func _dust(buf: PackedFloat32Array, at: float, hz: float, fade: float, gain: float, dice: RandomNumberGenerator, wide := 0.9) -> void:
	var start := Synth.seconds(at)
	var g := 2.0 * sin(PI * hz * Synth.INV_RATE)
	var low := 0.0
	var band := 0.0
	for i in range(start, mini(buf.size(), start + int(fade * FADES / Synth.INV_RATE))):
		low += g * band
		band += g * (dice.randf_range(-1.0, 1.0) - low - wide * band)
		buf[i] += gain * band * exp(-(i - start) * Synth.INV_RATE / fade)


# Air that a heavy body pushes aside: it swells fast and leaves slowly, rising as it goes. The band is wide, because a narrow
# one that glides is a vowel.
static func _air(buf: PackedFloat32Array, at: float, length: float, from_hz: float, to_hz: float, gain: float, dice: RandomNumberGenerator) -> void:
	var start := Synth.seconds(at)
	var n := Synth.seconds(length)
	var low := 0.0
	var band := 0.0
	for i in mini(n, buf.size() - start):
		var x := float(i) / n
		var g := 2.0 * sin(PI * from_hz * pow(to_hz / from_hz, x) * Synth.INV_RATE)
		low += g * band
		band += g * (dice.randf_range(-1.0, 1.0) - low - 1.6 * band)
		buf[start + i] += gain * band * smoothstep(0.0, 0.3, x) * (1.0 - smoothstep(0.35, 1.0, x))

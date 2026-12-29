# smoke: fixed-fps=15 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_company_rig.gd"

# A stay goes on costing: the next wave of its machines comes after the row's time (src/world/stay_place.gd).

const EVERY_S := 8.0


func _initialize() -> void:
	t = T.new("stay_waves_test")
	if t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	await _start("stay_waves_test")
	await _waves()
	g.free()
	quit(t.verdict())


# The next wave after the row's time, the same at every rate, and only for the machines that are gone.
func _waves() -> void:
	await _enter(5, false)
	var every: float = _of(1).every_s
	_of(1).every_s = EVERY_S
	var hz := _hz()
	var waits := []
	for rate in [60, 90, 120]:
		Engine.physics_ticks_per_second = rate
		var at := await _beside(5)
		var count := int(_of(1).count)
		_place().raise()
		await _hold(at, rate, COME_S, func(): return _came(1).size() >= count)
		await _hold(at, rate, 2.0 * EVERY_S, func(): return false)
		t.eq("a wave that still stands is not sent twice at %d Hz" % rate, _came(1).size(), count)
		at = await _beside(5)
		_place().raise()
		await _hold(at, rate, COME_S, func(): return _came(1).size() >= count)
		await _hold(at, rate, 1.0, func(): return false)
		for enemy in _came(1):
			enemy.queue_free()
		waits.append(await _hold(at, rate, 2.0 * EVERY_S, func(): return _on_the_way()))
	Engine.physics_ticks_per_second = hz
	_of(1).every_s = every
	t.check("the next wave comes after the row's time", waits.all(func(wait): return absf(wait - EVERY_S + 1.0) < 0.5), str(waits))
	t.check("the wait is the same at every rate", waits.max() - waits.min() <= 2.5 / 60.0, str(waits))

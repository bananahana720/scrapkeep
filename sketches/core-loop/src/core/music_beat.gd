extends RefCounted

# The beat of the music, for whatever plays along with it. The sound service answers `heard`; everybody else asks here.
# Without music, or with the dial at 0, there is no beat and nothing waits for one.

# A blow this much before or after a beat counts as on it.
const EARLY_S := 0.035
const LATE_S := 0.015
# A press counts as on the beat this much before or after it: a share of the beat, and never less than a hand can keep.
const ON_TIME_S := 0.06
const ON_TIME_SHARE := 0.15
# Seconds a machine may be silent before its wait counts as given up.
const LAPSE_S := 0.2

# () -> Vector2: seconds since the last beat, and seconds in a beat. ZERO while no music keeps time.
static var heard := Callable()
static var _waits := {}


static func _reset() -> void:
	heard = Callable()
	_waits.clear()


static func clear_waits() -> void:
	_waits.clear()


static func now() -> Vector2:
	if not heard.is_valid():
		return Vector2.ZERO
	var beat: Vector2 = heard.call()
	return beat if beat.y > 0.0 else Vector2.ZERO


static func leads_blows() -> bool:
	return ChallengeDials.f("beat.blows") > 0.0 and now() != Vector2.ZERO


# Seconds from the last place on the grid to the moment `ahead` seconds from now. `parts` is the places in a beat.
static func since(ahead: float, parts := 1) -> float:
	var beat := now()
	return fposmod(beat.x + ahead, beat.y / parts) if beat != Vector2.ZERO else 0.0


static func on_grid(ahead: float, parts := 1) -> bool:
	var beat := now()
	if beat == Vector2.ZERO:
		return true
	var late := since(ahead, parts)
	return late <= LATE_S or late >= beat.y / parts - EARLY_S


# `ahead`, or as much longer as it takes to come down on the grid. Never shorter.
static func stretched(ahead: float, parts := 1) -> float:
	if not leads_blows() or on_grid(ahead, parts):
		return ahead
	return ahead + now().y / parts - since(ahead, parts)


# Whether a machine whose blow falls `ahead` seconds after its start may start at `tick`. It waits for the beat, but no
# longer than one, so a ball that keeps changing the distance cannot hold it back. `full` says that beat has its blows.
static func may_start(id: int, ahead: float, tick: float, parts := 1, full := false) -> bool:
	if not leads_blows() or (on_grid(ahead, parts) and not full):
		var _done: bool = _waits.erase(id)
		return true
	var second := float(Engine.physics_ticks_per_second)
	var wait: Vector2 = _waits.get(id, Vector2(tick, tick))
	if tick - wait.y > LAPSE_S * second or tick < wait.y:
		wait.x = tick
	wait.y = tick
	_waits[id] = wait
	if tick - wait.x < now().y * second:
		return false
	var _gave_up: bool = _waits.erase(id)
	return true


# Whether a press now is on the beat, early or late. One window for the whole game.
static func on_time() -> bool:
	var beat := now()
	if beat == Vector2.ZERO:
		return false
	return absf(fposmod(beat.x + beat.y * 0.5, beat.y) - beat.y * 0.5) <= window()


static func window() -> float:
	return maxf(ON_TIME_S, now().y * ON_TIME_SHARE)


# `least` seconds, or as many more as it takes to end just after a beat.
static func past_a_beat(least: float) -> float:
	var beat := now()
	if beat == Vector2.ZERO:
		return least
	return least + fposmod(beat.y - since(least), beat.y) + window()

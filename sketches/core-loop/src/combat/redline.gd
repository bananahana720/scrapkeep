extends RefCounted

const SpeedTier := preload("res://src/movement/speed_tier.gd")

const MAX := 100.0
const FILL_BLAZING_PER_S := 12.0
const FILL_SKIM := 25.0
# Rolling warms the shell this far and no further. Only what the player does on top of it fills the rest.
const ROLL_FILL_CAP := 70.0
const DRAIN_PER_S := 20.0
# A near miss keeps the shell from cooling this long, however slow the ball gets, so that the next one can build on it.
const SKIM_HOLD_S := 8.0
const HOT_AT := 50.0
const WARM_AT := MAX * 0.25
const BLAST_RADIUS := 7.0
const BLAST_FORCE := 2.0
const COOK_OFF_S := 4.0
const COOK_OFF_FORCE := 0.5
# What a ride leaves on the fuse at the least, for a brake, a ram or a slam.
const WAY_OUT_S := 1.5
# A ride is over once nothing has carried the ball this long: at the edge of one the warning comes and goes
# less than three times a second.
const LET_GO_S := 0.35
const COOK_OFF_MIN_SPEED := 14.0
const COOK_OFF_SELF_HULL := 0.10
const COOK_OFF_SOURCE := "heat_cook_off"
const SKIM_MIN_TIER := SpeedTier.CRUISE
const SPEND_KINDS := ["ram", "stomp", "slam"]
const HOT_SPEND_MIN_MULT := 1.25
const HOT_SPEND_MAX_MULT := 1.50
const REDLINE_SPEND_MULT := 1.75
const SKIM_BOOST_REFUND_S := 0.35
const SKIM_COOL_BOOST_REFUND_S := 0.20
const SPEND_BOOST_REFUND_SHARE := 0.50

const OFF := "off"
const WATCH := "watch"
const ON := "on"

var blast_props := Callable()
var mode := OFF
var value := 0.0
var _keeps_s := 0.0
var waited := 0.0
# A full shell can be spent for as long as its fuse would burn, also while it cools.
var spend_left := 0.0
var _held_s := 0.0
var rolled_s := 0.0
var blazing_s := 0.0
var skims := 0
var detonations := 0
var cook_offs := 0

signal changed(value: float, band: int)
signal redlined
signal fuse_lit(burning: bool)
signal detonated(at: Vector3, force: float)
signal cooked_off(at: Vector3, force: float)
signal skimmed(at: Vector3)


func on() -> bool:
	return mode == ON


func set_mode(next: String) -> void:
	mode = next if next in [OFF, WATCH, ON] else OFF
	clear()


static func band_of(v: float) -> int:
	if v >= MAX:
		return 3
	if v >= HOT_AT:
		return 2
	if v >= WARM_AT:
		return 1
	return 0


func band() -> int:
	return band_of(value)


func warmth() -> float:
	if not on() or value < WARM_AT:
		return 0.0
	return value / MAX


func hot_share() -> float:
	return clampf((value - WARM_AT) / (HOT_AT - WARM_AT), 0.0, 1.0)


func hot() -> bool:
	return on() and value >= HOT_AT


func is_hot() -> bool:
	return hot()


func heat_ratio() -> float:
	if not on():
		return 0.0
	return clampf(value / MAX, 0.0, 1.0)


func spend_bonus_mult() -> float:
	if not is_hot():
		return 1.0
	if value >= MAX:
		return REDLINE_SPEND_MULT
	var t := clampf((value - HOT_AT) / (MAX - HOT_AT), 0.0, 1.0)
	return lerpf(HOT_SPEND_MIN_MULT, HOT_SPEND_MAX_MULT, t)


func can_skim(tier: int) -> bool:
	return mode != OFF and tier >= SKIM_MIN_TIER


func skim_boost_refund() -> float:
	if not on():
		return 0.0
	return SKIM_BOOST_REFUND_S if is_hot() else SKIM_COOL_BOOST_REFUND_S


func spend_boost_refund() -> float:
	return SPEND_BOOST_REFUND_SHARE if on() else 0.0


func has_hot_vent(tier: int) -> bool:
	return is_hot() and tier >= SpeedTier.FAST


func add_heat(amount: float) -> float:
	if not on() or amount <= 0.0:
		return value
	_set_value(value + amount)
	return value


# Water over the shell takes heat away, at any speed.
func quench(delta: float) -> void:
	if on():
		_keeps_s = 0.0
		spend_left = 0.0
		_set_value(value - (FILL_BLAZING_PER_S + DRAIN_PER_S) * delta)


func redline() -> bool:
	return on() and value >= MAX


# Something carries the ball in this tick, where it can neither slow down nor ram: the fuse stands still.
func hold_fuse() -> void:
	var burned := fuse_left() > 0.0
	_held_s = LET_GO_S
	if burned:
		fuse_lit.emit(false)


# Below zero while no fuse burns, so every warning that reads it stays quiet during a ride.
func fuse_left() -> float:
	if not redline() or _held_s > 0.0:
		return -1.0
	return maxf(COOK_OFF_S - waited, 0.0)


const KETTLE_S := 2.0
# The shell's beat quickens as the fuse runs out, and never passes three a second: faster flashing
# can bring on a seizure.
const KETTLE_HZ := Vector2(1.5, 3.0)


func kettle_live() -> bool:
	var left := fuse_left()
	return left > 0.0 and left <= KETTLE_S


func kettle_pulse() -> float:
	if not kettle_live():
		return 0.0
	var t := KETTLE_S - fuse_left()
	var phase := t * KETTLE_HZ.x + 0.5 * t * t / KETTLE_S * (KETTLE_HZ.y - KETTLE_HZ.x)
	return 0.5 + 0.5 * cos(TAU * phase)


func tick(delta: float, tier: int, at := Vector3.ZERO, force := 0.0) -> void:
	if mode == OFF:
		return
	if tier >= SpeedTier.CRUISE:
		rolled_s += delta
	if tier >= SpeedTier.BLAZING:
		blazing_s += delta
	if mode != ON:
		return
	_keeps_s = maxf(0.0, _keeps_s - delta)
	if _held_s <= 0.0:
		spend_left = maxf(0.0, spend_left - delta)
	else:
		_held_s = maxf(0.0, _held_s - delta)
		if _held_s == 0.0:
			waited = minf(waited, COOK_OFF_S - WAY_OUT_S)
			if redline():
				spend_left = maxf(spend_left, COOK_OFF_S - waited)
				fuse_lit.emit(true)
	if value >= MAX and tier >= SpeedTier.FAST:
		if _held_s > 0.0:
			return
		waited += delta
		if waited >= COOK_OFF_S:
			spend_left = 0.0
			_set_value(0.0)
			cook_offs += 1
			cooked_off.emit(at, maxf(force, COOK_OFF_MIN_SPEED) * COOK_OFF_FORCE)
		return
	if tier >= SpeedTier.BLAZING:
		if value < ROLL_FILL_CAP:
			_set_value(minf(value + FILL_BLAZING_PER_S * delta, ROLL_FILL_CAP))
	elif tier < SpeedTier.FAST and _keeps_s <= 0.0:
		_set_value(value - DRAIN_PER_S * delta)


func skim(tier: int, at := Vector3.ZERO) -> bool:
	if mode == OFF or tier < SKIM_MIN_TIER:
		return false
	skims += 1
	if mode != ON or value >= MAX:
		return false
	_keeps_s = SKIM_HOLD_S
	_set_value(value + FILL_SKIM)
	skimmed.emit(at)
	return true


func spend(kind: String, at: Vector3, force: float) -> float:
	if not (redline() or spend_left > 0.0) or not kind in SPEND_KINDS:
		return 0.0
	spend_left = 0.0
	_keeps_s = 0.0
	_set_value(0.0)
	detonations += 1
	var blast := force * BLAST_FORCE
	if blast_props.is_valid():
		blast_props.call(at, BLAST_RADIUS, "redline")
	detonated.emit(at, blast)
	return blast


func clear() -> void:
	waited = 0.0
	_held_s = 0.0
	_keeps_s = 0.0
	spend_left = 0.0
	if value != 0.0:
		_set_value(0.0)


func reset_counts() -> void:
	rolled_s = 0.0
	blazing_s = 0.0
	skims = 0
	detonations = 0
	cook_offs = 0


func summary() -> Dictionary:
	return {"mode": mode, "rolled_s": snappedf(rolled_s, 0.01), "blazing_s": snappedf(blazing_s, 0.01),
		"skims": skims, "detonations": detonations, "cook_offs": cook_offs}


func payoff_tier() -> String:
	match band():
		3:
			return "REDLINE"
		2:
			return "HOT"
		1:
			return "WARM"
		_:
			return "COOL"


func risk_reward_snapshot() -> Dictionary:
	return {
		"band": band(),
		"tier": payoff_tier(),
		"heat_ratio": heat_ratio(),
		"spend_mult": spend_bonus_mult(),
		"fuse_left": fuse_left(),
		"kettle_live": kettle_live(),
		"boost_refund_s": skim_boost_refund(),
	}


func _set_value(next: float) -> void:
	var before := band()
	var was := value
	value = clampf(next, 0.0, MAX)
	if value < MAX:
		waited = 0.0
	if value == was:
		return
	changed.emit(value, band())
	if band() == 3 and before != 3:
		_keeps_s = 0.0
		spend_left = COOK_OFF_S
		redlined.emit()

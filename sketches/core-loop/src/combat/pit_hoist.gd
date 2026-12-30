extends RefCounted

# The Pit's winding engine: one drum, a cage on one rope and the ore skips on the other.
# A blow on a skip throws the cage up, and the struck skip pays out exactly as the cage rises.
# Pure arithmetic: no nodes, so it answers the same at any tick rate.

enum Phase { SKIP, SWARM, PROP, FALLING, DOWN }

const LEVEL := 8.6
const SKIP_DROP := 4.0
const SAG := 14.0
const DRUM_MASS := 2.0
const THROW := 0.9
const FULL_INTO := 12.0
const GUARDED_SHARE := 0.15
const CATCH_SHARE := 0.92
# A slam that counts lifts the cage at least this far once the swarm is on, so the skip drops where you can see it.
const SLAM_RISE := 3.6
# With the cage as the first step the way down goes by shares: one good slam is one share, and what it has won stays won.
# The piece the ramp is learned on has one, the next this many.
const SHARES := 2
# So much of a share may be missing at the top of a throw.
const SHARE_SLACK := 0.08
const ONE_BLOW := 0.25
const HANG := 1.0
const SINK := 3.0
const OPEN_SECONDS := 4.5
const OPEN_PER_SPARE := 0.12
const OPEN_MAX := 6.0
# The first piece waits for a player who has yet to learn where to look.
const FIRST_OPEN := 9.0
# The window's own clock waits for the ball to be moving again, this long after the blow at the most.
const HOLD_MOST := 3.0
# Lifted only to show what is under it, the cage stays level this long.
const SHOW_SECONDS := 2.5
const SKIP_RETURN := 5.0
const SKIP_TRAVEL := 15.0
const IDLE_SECONDS := 20.0
# While the first piece stands, a touch that does not bring the cage level stirs it by this much and no more: its floor
# must never hang so high that the shaft under it looks open.
const STIR := 0.8
const HUNG := 26.0
# With the cage as the first step he hangs this much higher, and what drives the machine brings him and it down.
const LIFT := 12.0
# Shown there, it comes down only this much of the way.
const SHOW_SHARE := 0.45
const CARRY := 30.0
const FALL := 26.0
# However hard it is driven, he comes down and goes up no faster than this, so that a ball can see him and get away.
const DOWN_MOST := 20.0
const UP_MOST := 30.0
const THERE := 0.05
const DEEP := -10.0
const PROP_BREAK := 9.0
const PROP_CHIPS := 3
# With every timber that goes the hanging cage comes down a step, this far and this fast.
const SETTLE := 3.0
const SETTLE_SPEED := 12.0
# With the cage hauled in from outside the last blow throws him clear of the shaft. So long he is on his way at the most.
const THROWN := 1.0
# There he lies for the ball to break him. Left alone he breaks by himself after this long.
const LIES := 3.0
# A ball that meets him on his way down breaks him too, from this share of the way on.
const MEETS_FROM := 0.5

const STRUCK := "struck"
const ARRIVED := "arrived"
const SANK := "sank"
const NUDGED := "nudged"
const SNAPPED := "snapped"
const HANGS := "hangs"
const KEPT := "kept"
const CHIPPED := "chipped"
const PROP_OUT := "prop_out"
const THROUGH := "through"
const BOTTOM := "bottom"
const RAISED := "raised"

# What a pass at a skip was worth: the cage comes level or a slam drove it, it only stirred, or nothing moved.
const COUNTED := "counted"
const WEAK := "weak"
const NOTHING := "nothing"

var phase := Phase.SKIP
var height := 0.0
var speed := 0.0
var open_left := 0.0
var hold_left := 0.0
var chips := 0
var idle := 0.0
var drops: Array[float] = []
# The cage and its Warden hang high in the tower and a blow on a skip lets them down, instead of throwing them up.
var from_above := false:
	set(on):
		from_above = on
		_at = _aim()
# Something is under him: he comes down no further until it is gone.
var blocked := false
var _thrown := 0.0
# How long his way takes. The faster the ball that follows him, the shorter it is.
var throw_seconds := THROWN
# The piece the player learns the ramp on, when it is not the first: one slam is enough and the window is long.
var teaches := false
# The player holds his brake: where he takes two slams he slips the first share down by himself.
var slips := false

var _hang := 0.0
# What is left of the stay of a cage that went up only to be seen. 0 when a ball drives it.
var _showing := 0.0
var _show_to := LEVEL
var _carry := 0.0
var _kept := 0
# The share that the blow of this moment is worth, and whether it was a slam.
var _blow_share := 0
var _slammed := false
# Where he really is. The sums below say where he is bound for.
var _at := 0.0
# A piece went a moment ago: he and the skip go back no faster than they sink, while the shares already start from none.
var _winds_back := false
var _since_blow := INF
var last_skip := 0
var _events: Array = []


func _init(skips := 2) -> void:
	drops.resize(skips)
	drops.fill(0.0)


# How hard a ball meeting a skip drives it. `into` is its speed square to the plate, `down_rail` along the skip's travel.
static func punch_of(into: float, down_rail: float) -> float:
	return maxf(0.0, down_rail) * clampf(into / FULL_INTO, 0.0, 1.0)


static func throw_of(punch: float, heft: float) -> float:
	return punch * THROW * share_of(heft)


static func share_of(heft: float) -> float:
	return heft / (heft + DRUM_MASS)


# One step of a thrown load against the drop: its height and speed after `delta`, the same at any tick rate.
static func climb(from_height: float, from_speed: float, delta: float) -> Vector2:
	var rise := minf(delta, from_speed / SAG)
	return Vector2(from_height + from_speed * rise - 0.5 * SAG * rise * rise, maxf(0.0, from_speed - SAG * delta))


# `at_least` is the speed the cage leaves with after a blow that counts, however softly it landed.
func strike(skip: int, punch: float, heft: float, guarded := false, at_least := 0.0) -> float:
	if phase > Phase.SWARM or is_open():
		return 0.0
	# A mere touch must not turn a cage that is only being shown into an opening. A slam does.
	if showing() and at_least <= 0.0:
		return 0.0
	var same := _since_blow <= ONE_BLOW
	if not same:
		_blow_share = mini(shares(), shares_done() + 1)
		_slammed = false
	var before := maxf(speed, 0.0)
	var thrown := throw_of(punch, heft) * (GUARDED_SHARE if guarded else 1.0)
	if not guarded:
		thrown = maxf(thrown, at_least - before)
	if learning() and at_least <= 0.0 and _top(before + thrown) < LEVEL * CATCH_SHARE:
		thrown = maxf(0.0, minf(thrown, sqrt(2.0 * SAG * maxf(0.0, STIR - height)) - before))
	# The ball's own knock after its slam is part of that slam and wins no second share.
	if from_above and same and _slammed:
		thrown = minf(thrown, maxf(0.0, _speed_to(_blow_share * _share_high()) - before))
	_slammed = _slammed or at_least > 0.0
	last_skip = skip
	speed = before + thrown
	_showing = 0.0
	_hang = 0.0
	idle = 0.0
	_since_blow = 0.0
	var answer := COUNTED if reach() >= 1.0 or at_least > 0.0 else WEAK
	_events.append({"kind": STRUCK, "skip": skip, "thrown": thrown, "guarded": guarded, "reach": reach(),
		"answer": NOTHING if guarded and answer == WEAK else answer})
	return thrown


# The slam that a ball's own contact with the skip began a moment ago.
func raise(at_least: float) -> void:
	if phase > Phase.SWARM:
		return
	_slammed = true
	speed = maxf(speed, _speed_to(_blow_share * _share_high()) if from_above else at_least)
	_events.append({"kind": RAISED, "skip": last_skip, "reach": reach(), "answer": COUNTED})


# How much of the way up the cage will go as it moves now, 1.0 for level.
func reach() -> float:
	var top := _top(speed)
	return 1.0 if top >= LEVEL * CATCH_SHARE else maxf(0.0, top / LEVEL)


func _top(leaving: float) -> float:
	return height + leaving * leaving / (2.0 * SAG)


# How many shares the piece that stands now takes, and how many of them are won, the one on its way too.
func shares() -> int:
	return SHARES if from_above and not learning() else 1


func shares_done() -> int:
	if phase > Phase.SWARM or showing():
		return 0
	return shares() if is_open() else clampi(floori(_top(speed) / _share_high() + SHARE_SLACK), _kept, shares())


func _share_high() -> float:
	return LEVEL / shares()


func _speed_to(up: float) -> float:
	return sqrt(2.0 * SAG * maxf(0.0, up - height)) + 0.01


# The cage is on its way to level and will open there.
func coming() -> bool:
	return phase <= Phase.SWARM and speed > 0.0 and reach() >= 1.0 and not showing()


# Whether the piece that stands now is the one a player learns the ramp on.
func learning() -> bool:
	return phase == Phase.SKIP or teaches


# How high the cage's floor hangs over the deck. Its Warden hangs under it.
func ride() -> float:
	return _at


func _aim() -> float:
	if from_above and phase <= Phase.SWARM:
		return LEVEL + LIFT * (1.0 - minf(1.0, height / LEVEL))
	return height + _carry


# Drives the cage level, holds it there for a moment and lets it go back. Nothing opens. From above it comes only part of the way.
func demonstrate(skip: int) -> void:
	last_skip = skip
	_hang = 0.0
	idle = 0.0
	_show_to = LEVEL * SHOW_SHARE if from_above else LEVEL
	speed = sqrt(2.0 * SAG * maxf(0.0, _show_to - height)) + 0.01
	_showing = SHOW_SECONDS


# From the start of such a lift until the cage is down again or a ball strikes a skip.
func showing() -> bool:
	return _showing > 0.0


func at_rest() -> bool:
	return learning() and height <= 0.0 and speed <= 0.0 and not is_open()


# What a slam on a free skip is worth at least: one brings the first piece level, and every later one shows.
func slam_speed() -> float:
	if from_above:
		return _speed_to(mini(shares(), shares_done() + 1) * _share_high())
	var rise := LEVEL - height if learning() else minf(SLAM_RISE, LEVEL - height)
	return sqrt(2.0 * SAG * maxf(0.0, rise)) + 0.01


func is_open() -> bool:
	return open_left > 0.0


# The ball is away: the open window's clock runs from now.
func release() -> void:
	hold_left = 0.0


func hanging() -> bool:
	return phase == Phase.PROP and speed == 0.0


func settled() -> bool:
	return phase == Phase.DOWN


# The Warden lost a piece. The machine changes with it: 3 and 2 left bring the swarm, 1 left snaps the rope.
func lose_chunk(left: int) -> void:
	# On his last way down nothing takes him back up.
	if phase >= Phase.FALLING:
		return
	idle = 0.0
	open_left = 0.0
	hold_left = 0.0
	_hang = 0.0
	teaches = from_above and left == 3
	_kept = 0
	if left <= 0:
		_let_go()
	elif left == 1:
		_carry = ride() - height
		phase = Phase.PROP
		speed = sqrt(2.0 * SAG * (HUNG - height))
		_events.append({"kind": SNAPPED})
	else:
		phase = Phase.SWARM
		speed = 0.0
		if from_above:
			# The next piece takes its own shares. What the last one has let down counts for none of them.
			height = 0.0
			_winds_back = true


func reset_for_tests(up := 0.0, new_phase: int = Phase.SKIP) -> void:
	phase = new_phase
	height = up
	speed = 0.0
	open_left = 0.0
	idle = 0.0
	_hang = 0.0
	_showing = 0.0
	_carry = 0.0
	_winds_back = false
	_at = _aim()


# True when this blow took the prop out.
func hit_prop(ball_speed: float, heft: float) -> bool:
	if not hanging():
		return false
	idle = 0.0
	# Let down from above, each blow takes the one timber it met, however hard it is: the marks on the sign say how many.
	chips += PROP_CHIPS if not from_above and ball_speed * share_of(heft) >= PROP_BREAK else 1
	if chips < PROP_CHIPS:
		_events.append({"kind": CHIPPED, "left": PROP_CHIPS - chips})
		return false
	_let_go()
	return true


func drain() -> Array:
	var out := _events
	_events = []
	return out


func step(delta: float) -> void:
	_carry = move_toward(_carry, 0.0, CARRY * delta)
	_since_blow += delta
	match phase:
		Phase.SKIP, Phase.SWARM:
			var before := height
			_step_cage(delta)
			# The catch can close the final gap over several ticks. Keep the rope taut.
			if is_open():
				height = move_toward(before, LEVEL, SKIP_TRAVEL * LEVEL / SKIP_DROP * delta)
			_step_idle(delta)
		Phase.PROP:
			_step_snap(delta)
			_step_idle(delta)
		Phase.FALLING:
			_step_fall(delta)
	_at = clampf(_aim(), _at if blocked else _at - DOWN_MOST * delta, _at + (SINK * LIFT / LEVEL if _winds_back else UP_MOST) * delta)
	_winds_back = _winds_back and phase == Phase.SWARM and _at < _aim()
	_step_skips(delta)


func _step_cage(delta: float) -> void:
	if is_open():
		if hold_left > 0.0:
			hold_left = maxf(0.0, hold_left - delta)
			return
		open_left = maxf(0.0, open_left - delta)
		if not is_open():
			# One that was not struck in time takes one more share, not all of them.
			_kept = shares() - 1 if from_above else 0
			_hang = HANG if from_above else 0.0
			_events.append({"kind": SANK})
		return
	if showing():
		_step_show(delta)
		return
	if speed > 0.0:
		if height < LEVEL:
			_climb(delta)
		if height >= LEVEL or (speed <= 0.0 and height >= LEVEL * CATCH_SHARE):
			# Caught just short of level it is drawn up the rest, no faster than the skip's rope runs.
			height = LEVEL if height >= LEVEL else move_toward(height, LEVEL, SKIP_TRAVEL * LEVEL / SKIP_DROP * delta)
			speed = maxf(speed, THERE)
			if absf(_at - LEVEL) <= THERE:
				_arrive()
		elif speed <= 0.0:
			_hang = HANG
			if from_above and shares_done() > _kept:
				_kept = shares_done()
				_events.append({"kind": KEPT, "share": _kept})
		return
	if _may_slip():
		speed = _speed_to(_share_high())
		return
	if _hang > 0.0:
		_hang = maxf(0.0, _hang - delta)
		return
	height = maxf(minf(height, _kept * _share_high()), height - SINK * delta)


# Once he hangs still at the top, so that it is seen.
func _may_slip() -> bool:
	return slips and from_above and shares() > 1 and _kept == 0 and height <= 0.0 and absf(_aim() - _at) <= THERE


# The stay counts from level on. Its last moment is kept until the cage is down, so that all of it is one showing.
func _step_show(delta: float) -> void:
	if speed > 0.0:
		_climb(delta)
		if height >= _show_to:
			height = _show_to
			speed = 0.0
		return
	if _showing > delta:
		_showing -= delta
		return
	height = maxf(0.0, height - SINK * delta)
	if height <= 0.0:
		_showing = 0.0


func _arrive() -> void:
	open_left = FIRST_OPEN if learning() else minf(OPEN_MAX, OPEN_SECONDS + speed * OPEN_PER_SPARE)
	height = LEVEL
	speed = 0.0
	idle = 0.0
	hold_left = maxf(0.0, HOLD_MOST - _since_blow)
	_events.append({"kind": ARRIVED, "open": open_left})


func _step_snap(delta: float) -> void:
	if speed <= 0.0:
		height = move_toward(height, HUNG - chips * SETTLE, SETTLE_SPEED * delta)
		return
	_climb(delta)
	if speed <= 0.0:
		height = HUNG
		_events.append({"kind": HANGS})


func _climb(delta: float) -> void:
	var next := climb(height, speed, delta)
	height = next.x
	speed = next.y


# From where he is, whatever the drum says.
func _let_go() -> void:
	height = _at
	_carry = 0.0
	phase = Phase.FALLING
	# He comes down with the blow itself, not after it.
	speed = -DOWN_MOST
	_events.append({"kind": PROP_OUT})


# How much of his last way he has behind him, 0 to 1, where he is thrown. Else 0.
func thrown_share() -> float:
	return clampf(_thrown / throw_seconds, 0.0, 1.0)


# The ball has met him where he was thrown.
func touch() -> void:
	if phase != Phase.FALLING or not from_above or thrown_share() < MEETS_FROM:
		return
	# He goes no further: where they met it is over.
	_settle()


func _step_fall(delta: float) -> void:
	if from_above:
		speed = 0.0
		var lay := thrown_share() >= 1.0
		_thrown += delta
		if not lay and thrown_share() >= 1.0:
			_events.append({"kind": THROUGH})
		if _thrown >= throw_seconds + LIES:
			_settle()
		return
	# With the ball in his way his way ends: he is beaten over it.
	if blocked:
		_settle()
		return
	var before := height
	var next := maxf(speed - FALL * delta, -DOWN_MOST)
	height += (speed + next) * 0.5 * delta
	speed = next
	if before > LEVEL and height <= LEVEL:
		_events.append({"kind": THROUGH})
	if height <= DEEP:
		height = DEEP
		_settle()


func _settle() -> void:
	speed = 0.0
	phase = Phase.DOWN
	_events.append({"kind": BOTTOM})


func _step_idle(delta: float) -> void:
	if is_open() or speed > 0.0:
		return
	idle += delta
	if idle < IDLE_SECONDS:
		return
	idle = 0.0
	_events.append({"kind": NUDGED})


func _step_skips(delta: float) -> void:
	for i in drops.size():
		if phase >= Phase.PROP:
			drops[i] = minf(SKIP_DROP, drops[i] + SKIP_RETURN * 2.0 * delta)
		elif i == last_skip:
			# Take up slack over time when switching to the other skip.
			var pays_out := height / LEVEL * SKIP_DROP
			drops[i] = move_toward(drops[i], pays_out, (SINK * SKIP_DROP / LEVEL if _winds_back and pays_out < drops[i] else SKIP_TRAVEL) * delta)
		else:
			drops[i] = maxf(0.0, drops[i] - SKIP_RETURN * delta)

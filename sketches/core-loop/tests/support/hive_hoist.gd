extends "res://src/combat/warden_swarm.gd"

# A swarm Warden on a plain hoist: 4 s low, 2 s up 30 m, 4 s high, 2 s down, and a stagger drops it in 0.9 s.
# No park fields this. It is a moving target for tests of the bot's latch arm, the swarm band and held clocks.

const DWELL := 4.0
const MOVE := 2.0
const CYCLE := 2.0 * (DWELL + MOVE)
const RISE := 30.0
const BRAKE_DROP := 0.9
const FLOOR_REACH := 5.0

var clock := 0.0
var height := 0.0
var dropping := false
var _drop_from := 0.0
var _drop_time := 0.0


func mount_offset(warden, mount_clock: float) -> Vector3:
	var dt := maxf(0.0, mount_clock - _last_mount)
	_last_mount = mount_clock
	# A stagger that ends on the way down does not end the fall: from here to the floor is no single step.
	if warden.staggered() or (dropping and height > 0.0):
		if not dropping:
			dropping = true
			_drop_from = height
			_drop_time = 0.0
		_drop_time += dt
		height = maxf(0.0, _drop_from * (1.0 - _drop_time / BRAKE_DROP))
		clock = 0.0
		return Vector3.UP * height
	if dropping:
		dropping = false
		clock = 0.0
	var next := clock + dt
	if warden.state_name() == "charging":
		for dwell_end in [DWELL, 2.0 * DWELL + MOVE]:
			if clock <= dwell_end and next > dwell_end:
				next = dwell_end
	clock = fmod(next, CYCLE)
	height = height_at(clock)
	return Vector3.UP * height


static func height_at(t: float) -> float:
	if t < DWELL:
		return 0.0
	if t < DWELL + MOVE:
		return RISE * (t - DWELL) / MOVE
	if t < 2.0 * DWELL + MOVE:
		return RISE
	return RISE * maxf(0.0, 1.0 - (t - 2.0 * DWELL - MOVE) / MOVE)


func charge_allowed(warden) -> bool:
	if dropping:
		return false
	var tick := 1.0 / Engine.physics_ticks_per_second
	for dwell_end in [DWELL, 2.0 * DWELL + MOVE]:
		var late: float = warden.pulse_telegraph(warden.stage) - (dwell_end - clock)
		if late >= -0.5 * tick and late <= 2.5 * tick:
			return true
	return false


# The bar holds while the hive hangs out of a rolling ball's reach with no line on it.
func step(warden, delta: float) -> void:
	super.step(warden, delta)
	var near: bool = is_instance_valid(warden.target) and warden.flat_to_ball().length() <= warden.reach
	warden.posture_model().drain_rate_scale = 0.0 if height > FLOOR_REACH and near and warden.lined_hardpoint() < 0 else 1.0

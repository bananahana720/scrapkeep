# smoke: fixed-fps=60 timeout=300s (a row on flat ground at three clocks; waits are counted in physics ticks)
extends SceneTree

# An open reward gate gives its part to a ball whose player means it: one that presses the way it goes, or a ball with the
# hand off that has headed for this gate for a moment. A ball that brakes in the arch, that is steered out of it sideways or
# that was thrown there a moment ago rolls through, no gate lights up for it, and the part stays: the same press
# doesn't get it on the way back, a new one does, and so does another run at it from the front.
# A launch that has the ball means no gate, and neither does how the ball rolls on from it, until the player presses anew.
# Other hands: --seed=<n>.
# The sweep is the other half: whoever wants the part, at any speed, angle and place in the arch, still gets it, with a hand that lets go early or corrects late.
# PLANT --plant-every-ball -> [60 Hz: braking through the arch takes nothing], [90 Hz: braking through the arch takes nothing], [120 Hz: braking through the arch takes nothing]
# PLANT --plant-slow-hand -> [60 Hz: everyone who wants the part gets it], [90 Hz: everyone who wants the part gets it], [120 Hz: everyone who wants the part gets it]: only a press at the very moment counts
# PLANT --plant-no-launch -> [60 Hz: a launch throws the ball through, the part stays], [90 Hz: a launch throws the ball through, the part stays], [120 Hz: a launch throws the ball through, the part stays]

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const APART := 16.0
const ON := Vector3.FORWARD
const BACK := Vector3.BACK
const OUT := Vector3.RIGHT
const NONE := Vector3.ZERO
const HANDS := 300
const DASH := "dash"
const LAUNCH := "launch"
enum { OPEN, SHUT, GONE }
# About what the stick gives a rolling ball, in m/s2.
const PUSH := 22.0

var _t := T.new("gate_meant_test")
var _holder: Node3D
var _stick := NONE
var _got := 0
var _launched := false
var _lit := false


class Slots:
	var gate_slots: Array = [-APART, 0.0, APART].map(func(x: float) -> Dictionary: return {"at": Vector2(x, 0.0), "facing": ON})


class Ground:
	var slots: Variant = Slots.new()

	func map() -> Variant:
		return slots

	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, _lift: float) -> Vector3:
		return Vector3(x, 0.0, z)


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	MotionPrefs.reduced_motion = true
	_holder = Node3D.new()
	root.add_child(_holder)
	var eye := Camera3D.new()
	_holder.add_child(eye)
	eye.make_current()
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		await _turned_down(rate)
		await _wanted(rate)
		await _hands(rate)
	Engine.physics_ticks_per_second = RATES[0]
	_holder.queue_free()
	quit(_t.verdict())


# Each leg: seconds, velocity, stick, and what it is besides: DASH begins with one, LAUNCH carries the ball.
func _turned_down(rate: int) -> void:
	var on := ON * 14.0
	var back := BACK * 8.0
	await _takes("%d Hz: pressing on gets the part" % rate, 14.0, [[2.0, on, ON]], 1)
	await _takes("%d Hz: the hand off, aimed from afar, gets the part" % rate, 14.0, [[2.0, on, NONE]], 1)
	await _takes("%d Hz: braking through the arch takes nothing" % rate, 14.0, [[0.6, on, ON], [0.8, on, BACK]], 0)
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: no gate stays lit for a ball that brakes" % rate, not _lit)
	await _takes("%d Hz: the same brake held until the ball rolls back takes nothing" % rate, 14.0, [[0.6, on, ON], [0.8, on, BACK], [1.5, back, BACK]], 0)
	await _takes("%d Hz: let go and pressed back anew, the way back gets the part" % rate, 14.0, [[0.6, on, ON], [0.8, on, BACK], [0.3, NONE, NONE], [1.5, back, BACK]], 1)
	await _takes("%d Hz: braked through, back round and pressed on, the gate gives its part" % rate, 14.0,
		[[0.6, on, ON], [0.8, on, BACK], [1.5, back, BACK], [1.5, on, ON]], 1)
	await _takes("%d Hz: a stick turned back only as the ball goes through still gets the part" % rate, 6.1, [[0.3, ON * 20.0, ON], [0.3, ON * 20.0, BACK]], 1)
	# Round the end of the row instead of back through the arch.
	var round_it := [[0.6, on, ON], [0.8, on, BACK], [1.5, Vector3(22.0, 0.0, 0.0), OUT], [2.0, BACK * 15.0, BACK], [1.5, Vector3(-22.0, 0.0, 0.0), -OUT]]
	await _takes("%d Hz: braked through, round the row and aimed with the hand off, the gate gives its part" % rate, 14.0, round_it + [[2.5, on, NONE]], 1)
	await _takes("%d Hz: a jump on the way does not end the aiming" % rate, 6.0, [[0.3, Vector3(0.0, 14.0, -4.0), NONE], [0.3, Vector3(0.0, -12.0, -20.0), NONE]], 1)
	await _takes("%d Hz: a dash just before the arch counts as a press" % rate, 3.0, [[0.5, Vector3(-3.0, 0.0, 0.0), NONE], [0.4, ON * 30.0, NONE, DASH]], 1)
	# A launch sets the ball down 9 m before the arch, and it rolls on through.
	var fly := [1.0, ON * 20.0, NONE, LAUNCH]
	var held := [1.0, ON * 20.0, ON, LAUNCH]
	await _takes("%d Hz: a launch throws the ball through, the part stays" % rate, 9.0, [fly], 0)
	await _takes("%d Hz: nor with the stick held through the launch" % rate, 9.0, [held], 0)
	await _takes("%d Hz: nor when the ball rolls on after it with the hand off" % rate, 29.0, [fly, [0.9, ON * 25.0, NONE]], 0)
	await _takes("%d Hz: nor when it rolls on with the same press still held" % rate, 29.0, [held, [0.9, ON * 25.0, ON]], 0)
	await _takes("%d Hz: nor when the player only taps the brake after it" % rate, 29.0, [fly, [0.1, ON * 12.0, BACK], [1.0, ON * 12.0, NONE]], 0)
	var on_slowly := [1.5, ON * 5.0, NONE]
	await _takes("%d Hz: a gate still shut remembers a ball that rolls through" % rate, 9.0, [[1.0, ON * 20.0, NONE], on_slowly], 1, SHUT)
	await _takes("%d Hz: but not one that a launch throws through" % rate, 9.0, [fly, on_slowly], 0, SHUT)
	await _takes("%d Hz: nor with the stick held through it" % rate, 9.0, [held, [1.5, ON * 5.0, ON]], 0, SHUT)
	await _takes("%d Hz: gates that rise as the launch ends know of it" % rate, 44.0, [fly, [2.0, ON * 14.0, NONE]], 0, GONE)
	await _takes("%d Hz: and still give to a press begun since" % rate, 44.0, [fly, [2.0, ON * 14.0, ON]], 1, GONE)
	await _takes("%d Hz: a press begun after the launch gets the part" % rate, 29.0, [fly, [0.9, ON * 25.0, ON]], 1)
	await _takes("%d Hz: so does a second key pressed to the one held through it" % rate, 29.0, [held, [0.1, ON * 25.0, ON], [0.8, ON * 25.0, ON.rotated(Vector3.UP, PI / 4.0)]], 1)
	await _takes("%d Hz: a held stick that only wobbles is no new press" % rate, 29.0, [held, [0.9, ON * 25.0, ON.rotated(Vector3.UP, deg_to_rad(25.0))]], 0)
	await _takes("%d Hz: so does a dash after it" % rate, 29.0, [fly, [0.9, ON * 25.0, NONE, DASH]], 1)
	await _takes("%d Hz: and the same press, once the launch is long over" % rate, 50.0, [held, [3.0, ON * 12.0, ON]], 1)
	await _takes("%d Hz: and a ball aimed with the hand off, once the launch is long over" % rate, 50.0, [fly, [3.0, ON * 12.0, NONE]], 1)
	await _takes("%d Hz: steered out of the arch sideways takes nothing" % rate, 14.0, [[0.7, on, NONE], [0.8, Vector3(5.0, 0.0, -14.0), OUT]], 0)
	# Along the row, then thrown through: it headed for no gate until then.
	await _takes("%d Hz: thrown through a moment ago, hand off, takes nothing" % rate, 3.0, [[0.5, Vector3(-3.0, 0.0, 0.0), NONE], [0.4, ON * 30.0, NONE]], 0)
	await _takes("%d Hz: thrown there and pressing on gets the part" % rate, 3.0, [[0.5, Vector3(-3.0, 0.0, 0.0), NONE], [0.4, ON * 30.0, ON]], 1)


# Everybody here wants the middle gate. The stick follows the ball's way, is let go for a while before the arch, or corrects
# towards the middle, as hands do.
func _wanted(rate: int) -> void:
	var asked := 0
	var refused := PackedStringArray()
	for speed: float in [6.0, 14.0, 24.0, 40.0, 60.0]:
		for degrees: float in [-55.0, -30.0, 0.0, 30.0]:
			for aside: float in [-4.5, 0.0, 4.5]:
				for hand: String in ["on", "off", "let_go", "corrects"]:
					asked += 1
					var way := ON.rotated(Vector3.UP, deg_to_rad(degrees))
					var from := Vector3(aside, 1.0, 0.0) - way * maxf(speed * 1.2, 8.0)
					var stick: Vector3 = {"on": way, "off": NONE, "let_go": way, "corrects": Vector3(-signf(aside), 0.0, -0.2).normalized()}[hand]
					var legs := [[from.length() / speed * 0.7, way * speed, stick], [from.length() / speed, way * speed, NONE if hand == "let_go" else stick]]
					await _roll(from, legs)
					if _got != 1:
						@warning_ignore("return_value_discarded")
						refused.append("%.0f m/s %+.0f deg %+.1f m %s" % [speed, degrees, aside, hand])
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: everyone who wants the part gets it" % rate, refused.is_empty(), "%d of %d refused: %s" % [refused.size(), asked, "; ".join(refused.slice(0, 6))])


# The same with hands at the keys: a ball somewhere before the row, rolling any way, steered to the middle gate with eight
# directions and a late hand that lets go once the ball is on its way there. Speeds and pushes are the ball's own.
func _hands(rate: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--seed="):
			rng.seed = int(word.trim_prefix("--seed="))
	var through := 0
	var refused := PackedStringArray()
	for n in HANDS:
		var at := Vector3(rng.randf_range(-22.0, 22.0), 1.0, rng.randf_range(12.0, 45.0))
		var velocity := ON.rotated(Vector3.UP, rng.randf_range(-1.2, 1.2)) * rng.randf_range(4.0, 45.0)
		var look := rng.randf_range(-0.6, 0.6)
		var late := rng.randf_range(0.05, 0.35)
		var lets_go := rng.randf_range(0.1, 0.5)
		var crossed: float = await _steered(at, velocity, look, late, lets_go)
		# Whoever misses the arch did not go through it.
		if absf(crossed) > RewardGates.REACH:
			continue
		through += 1
		if _got != 1:
			@warning_ignore("return_value_discarded")
			refused.append("no. %d at %+.1f m" % [n, crossed])
	@warning_ignore("return_value_discarded")
	_t.check("%d Hz: hands that steer to the gate get its part" % rate, through * 4 >= HANDS and refused.is_empty(),
		"%d of %d refused: %s" % [refused.size(), through, "; ".join(refused.slice(0, 6))])


# How far beside the middle of the wanted gate the ball crossed the row, INF for never.
func _steered(from: Vector3, start: Vector3, look: float, late: float, lets_go: float) -> float:
	var hz := float(Engine.physics_ticks_per_second)
	var gates := await _row(from)
	var at := from
	var velocity := start
	var clock := 0.0
	var next := late
	var crossed := INF
	for i in roundi(5.0 * hz):
		await physics_frame
		clock += 1.0 / hz
		if clock >= next:
			next += late
			var wish := (Vector3(0.0, 1.0, -2.0) - at).normalized() * maxf(velocity.length(), 12.0) - velocity
			var eighth := PI / 4.0
			var angle := snappedf(ON.signed_angle_to(wish.normalized(), Vector3.UP) - look, eighth) + look
			_stick = NONE if wish.length() < lets_go * velocity.length() else ON.rotated(Vector3.UP, angle)
		velocity += _stick * PUSH / hz
		var before := at
		at += velocity / hz
		if before.z > 0.0 and at.z <= 0.0:
			crossed = lerpf(before.x, at.x, before.z / (before.z - at.z))
		gates.step(at, ON)
		if at.z <= 0.0 or not gates.is_open():
			break
	_done_with(gates)
	return crossed


func _takes(what: String, before: float, legs: Array, want: int, gates_are := OPEN) -> void:
	await _roll(Vector3(0.0, 1.0, before), legs, gates_are)
	@warning_ignore("return_value_discarded")
	_t.check(what, _got == want, "%d of %d parts" % [_got, want])


func _roll(from: Vector3, legs: Array, gates_are := OPEN) -> void:
	var hz := float(Engine.physics_ticks_per_second)
	var gates := await _row(from, gates_are)
	var at := from
	for leg: Array in legs:
		if gates_are == GONE and leg == legs[1]:
			_rise(gates, at)
		_stick = leg[2]
		_launched = leg.size() > 3 and leg[3] == LAUNCH
		if leg.size() > 3 and leg[3] == DASH:
			gates.ball_dashed()
		if T.plant_active("--plant-slow-hand") and leg == legs[-1]:
			_stick = -_stick
		for i in roundi(float(leg[0]) * hz):
			if not gates.is_open() and not (gates_are == GONE and leg == legs[0]):
				break
			await physics_frame
			@warning_ignore("unsafe_cast")
			at += (leg[1] as Vector3) / hz
			gates.step(at, ON)
	_lit = gates.is_open() and gates.lit() >= 0
	_done_with(gates)


func _rise(gates: RewardGates, ball: Vector3) -> void:
	@warning_ignore("return_value_discarded")
	gates.open(["impact_driver", "rivet_plating", "pylon_capacitor"], ball, ON)


# Three gates with the ball put down at `from`: they stand open, are still shut, or rise only after the first leg.
func _row(from: Vector3, gates_are := OPEN) -> RewardGates:
	var hz := float(Engine.physics_ticks_per_second)
	var gates := RewardGates.new()
	_holder.add_child(gates)
	gates.setup(Ground.new())
	if not T.plant_active("--plant-every-ball"):
		gates.steers = func() -> Vector3: return _stick
	if not T.plant_active("--plant-no-launch"):
		gates.launched = func() -> bool: return _launched
	_got = 0
	_lit = false
	_stick = NONE
	_launched = false
	@warning_ignore("return_value_discarded")
	gates.chosen.connect(func(_id: String) -> void: _got += 1)
	if gates_are != GONE:
		_rise(gates, from)
	if gates_are != OPEN:
		gates.step(from, ON)
		return gates
	# Far off until they are up: that wait is no aiming.
	var far := Vector3(60.0, 1.0, 60.0)
	gates.step(far, ON)
	for i in ceili(RewardGates.READY_S * hz) + 2:
		await physics_frame
	gates.step(far, ON)
	gates.ball_put_down()
	gates.step(from, ON)
	return gates


func _done_with(gates: RewardGates) -> void:
	gates.close()
	gates.queue_free()
	_stick = NONE

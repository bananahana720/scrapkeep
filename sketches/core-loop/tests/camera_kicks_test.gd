extends SceneTree

# Kicks of the picture: one hard blow moves the lens as ever, ten quick shots together move it no farther than that
# blow, and a hard blow in the middle of them is felt whole.
# PLANT --plant-piles-up -> [ten quick shots move the lens no farther than one hard blow (snap)]
# PLANT --plant-last-is-cut -> [a hard blow among quick shots is felt whole (snap)]

const T := preload("res://tests/support/t.gd")
const Chase := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const State := preload("res://src/movement/ball_state.gd")
const BLOW := 0.76
const SHOT := 0.45
const SHOTS := 10
const GAP_S := 0.05
# With a spring the hard blow alone swings a little past its own length.
const FAR := {"snap": 0.7601, "overdrive": 0.7601, "comic": 0.8}

var t := T.new("camera_kicks_test")


class Ball:
	var at := Vector3.UP
	var state := State.new()

	func shown_position() -> Vector3:
		return at


# The planted faults: kicks add up without end, or whatever comes last is cut off.
class Piles extends Chase:
	func kick(direction: Vector3, amount: float) -> void:
		_kick += direction.normalized() * amount


class Cuts extends Chase:
	func kick(direction: Vector3, amount: float) -> void:
		_kick += (direction.normalized() * amount).limit_length(maxf(values.kick_most - _kick.length(), 0.0))


# The lens asks where it stands in the world, and the tree holds nothing yet while it starts up.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for mode: String in FAR:
		_feel(mode)
	_same_at_every_rate()
	quit(t.verdict())


# A shaken lens and a gun's recoil cover the same way at every picture rate.
func _same_at_every_rate() -> void:
	var ways: Array[float] = []
	var ends: Array[float] = []
	var turns: Array[float] = []
	for hz: int in [60, 90, 120]:
		var rig := _rig("snap")
		rig.shake(0.5)
		var way := 0.0
		var was := rig.cam.position
		for tick in int(hz * 0.2):
			rig._process(1.0 / hz)
			way += was.distance_to(rig.cam.position) if tick > 0 else 0.0
			was = rig.cam.position
		ways.append(way)
		rig.recoil_kick_curve(0.2, 0.05, 0.02, 0.5, 0.5, 0.0, 0.1, 420.0, 18.0)
		for tick in int(hz * 0.1):
			rig.step_weapon_kick(1.0 / hz)
		ends.append(rig.weapon_kick_offset().length())
		turns.append(rig.weapon_kick_angles().length())
		rig.free()
	@warning_ignore("return_value_discarded")
	t.check("a shake is as strong at 60, 90 and 120 pictures a second", ways.min() > 0.05 and ways.max() < ways.min() * 1.25, str(ways))
	@warning_ignore("return_value_discarded")
	t.check("a gun's recoil stands at the same place after 0.1 s at every rate", ends.min() > 0.001 and ends.max() - ends.min() < 0.0001
		and turns.min() > 0.0001 and turns.max() - turns.min() < 0.00001, "%s m, %s rad" % [ends, turns])


func _feel(mode: String) -> void:
	var off := 0.0
	var shots := 0.0
	var both := 0.0
	var felt := INF
	for hz: int in [60, 90, 120]:
		# One blow alone against the swing worked out by hand: at every rate the same one.
		var alone := _rig(mode)
		alone.kick(Vector3.RIGHT, BLOW)
		var was := Vector3.RIGHT * BLOW
		var start := BLOW
		var speed: float = BLOW * Chase.CameraTuning.live().kick_speed
		var feel: Dictionary = Chase.FEEL_PRESETS[mode]
		for tick in hz:
			alone._process(1.0 / hz)
			if float(feel["kick_spring"]) > 0.0:
				var age := float(tick + 1) / hz
				var half: float = float(feel["kick_damp"]) * 0.5
				var turn := sqrt(float(feel["kick_spring"]) - half * half)
				was = Vector3.RIGHT * exp(-half * age) * (start * cos(turn * age) + (speed + half * start) / turn * sin(turn * age))
			else:
				was = was.lerp(Vector3.ZERO, 1.0 - exp(-float(feel["kick_return"]) / hz))
			off = maxf(off, alone.kick_offset().distance_to(was))
		alone.free()
		shots = maxf(shots, _burst(mode, hz, false).x)
		var hit := _burst(mode, hz, true)
		both = maxf(both, hit.x)
		felt = minf(felt, hit.y)
	t.check("one hard blow alone swings the same at 60, 90 and 120 pictures a second (%s)" % mode, off < 0.004, "%.5f m apart" % off)
	t.check("ten quick shots move the lens no farther than one hard blow (%s)" % mode, shots > SHOT and shots <= FAR[mode], "%.3f m" % shots)
	t.check("ten quick shots and a hard blow move it no farther (%s)" % mode, both <= FAR[mode], "%.3f m" % both)
	t.check("a hard blow among quick shots is felt whole (%s)" % mode, felt >= BLOW * 0.999, "%.3f m its own way" % felt)


# The farthest the lens goes, and how far it stands the blow's own way as that lands.
func _burst(mode: String, hz: int, blow: bool) -> Vector2:
	var rig := _rig(mode)
	var most := 0.0
	var felt := INF
	var fired := 0
	for tick in int(SHOTS * GAP_S * hz) + hz / 4:
		if fired < SHOTS and tick >= fired * GAP_S * hz:
			rig.kick(Vector3(0.2, 0.1, 1.0), SHOT)
			fired += 1
			most = maxf(most, rig.kick_offset().length())
			if blow and fired == SHOTS / 2:
				rig.kick(Vector3.LEFT, BLOW)
				felt = rig.kick_offset().dot(Vector3.LEFT)
				most = maxf(most, rig.kick_offset().length())
		rig._process(1.0 / hz)
		most = maxf(most, rig.kick_offset().length())
	rig.free()
	return Vector2(most, felt)


func _rig(mode: String) -> Chase:
	var rig: Chase = Piles.new() if T.plant_active("--plant-piles-up") else Cuts.new() if T.plant_active("--plant-last-is-cut") else Chase.new()
	root.add_child(rig)
	rig.set_process(false)
	rig.setup(Ball.new(), Tuning.new())
	rig.set_feel_mode(mode)
	return rig

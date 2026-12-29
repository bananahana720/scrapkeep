# smoke: solo timeout=600s fixed-fps=15
extends SceneTree

# A ball held still for twenty seconds beside an awake Warden, nine small machines
# round it: one that is not attacking keeps off. None stays inside 5 m, mostly
# they are 8 to 15 m out and walking, and one that strayed further comes back. In
# the open park a waiting chaser closes in as it always did. And the choice of
# place alone: a waiting machine never walks into the way of a rolling ball, and
# one that the ball charges is left to be rammed.
# PLANT --plant-crowd -> [60 Hz, Warden awake: nobody idle stays inside 5 m]

const HandsOff := preload("res://tests/support/hands_off.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const NEAR_M := 5.0
# Long enough to walk out from where a lunge ended.
const NEAR_S := 2.0
const SETTLE_S := 4
const WARDEN_S := 20
const PARK_S := 10
const BAND_FROM_M := 8.0
const BAND_TO_M := 15.0
const OLD_RING_M := 7.5
const STRAY_M := 18.0
const WALKING := 0.5

var _t: T
var _yard := HandsOff.new()


class Ball:
	extends RefCounted
	var at := Vector3.ZERO
	var v := Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return v


func _initialize() -> void:
	_t = T.new("elbow_room_test")
	if _t.refused:
		return
	_run.call_deferred()


func _run() -> void:
	_choice()
	await _yard.boot(self)
	_yard.held = true
	var hz_before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		await _beside_the_warden(hz)
	await _in_the_open_park(hz_before)
	Engine.physics_ticks_per_second = hz_before
	_yard.game.free()
	quit(_t.verdict())


func _choice() -> void:
	var ball := Ball.new()
	var pace := 5.0
	var room := PackPressure.WAIT_M
	var inward := Vector3(-pace, 0, 0)
	_t.check("too close, it walks out", PackPressure.elbow_room(inward, Vector3(3, 0, 0), ball, pace, room).x > pace * 0.9)
	_t.near("at its distance it does not walk in", PackPressure.elbow_room(inward, Vector3(room, 0, 0), ball, pace, room).x, 0.0, 0.01)
	_t.eq("far off it comes as before", PackPressure.elbow_room(inward, Vector3(30, 0, 0), ball, pace, room), inward)
	_t.eq("with no room asked it comes as before", PackPressure.elbow_room(inward, Vector3(3, 0, 0), ball, pace, 0.0), inward)
	var round_it := Vector3(0, 0, pace * 0.5)
	_t.check("and it goes round while it waits", PackPressure.elbow_room(round_it, Vector3(room, 0, 0), ball, pace, room).is_equal_approx(round_it))
	ball.v = Vector3(0, 0, -14)
	_t.near("it does not step into the way of a rolling ball", PackPressure.elbow_room(inward, Vector3(6, 0, -15), ball, pace, room).x, 0.0, 0.01)
	_t.eq("behind the ball it may cross", PackPressure.elbow_room(inward, Vector3(6, 0, 15), ball, pace, room), inward)
	_t.eq("a machine the ball charges is left as it was", PackPressure.elbow_room(inward, Vector3(0, 0, -6), ball, pace, room), inward)


func _beside_the_warden(hz: int) -> void:
	await _yard.begin(hz, true)
	var since := {}
	var worst := 0.0
	var who := ""
	var free := {false: 0, true: 0}
	var banded := {false: 0, true: 0}
	var walking := 0
	var standing := {}
	var hurt := [0]
	var count := func(_amount: float, _source: String): hurt[0] += 1
	_yard.game.events.player_hit.connect(count)
	for i in WARDEN_S * hz:
		if T.plant_active("--plant-crowd"):
			_yard.put_off(_yard.pack[0], 3.0)
			AttackBudget.clock_out(_yard.pack[0], 1.0)
		await _yard.tick()
		for enemy in _yard.pack:
			if not is_instance_valid(enemy) or enemy.is_dead():
				continue
			var id: int = enemy.get_instance_id()
			if not _yard.free_to_go(enemy):
				since.erase(id)
				continue
			var far := _yard.metres_off(enemy)
			if i >= SETTLE_S * hz:
				var chaser: bool = enemy.kind == "chaser"
				free[chaser] += 1
				banded[chaser] += int(far >= BAND_FROM_M and far <= BAND_TO_M)
				if Vector2(enemy.velocity.x, enemy.velocity.z).length() > WALKING:
					walking += 1
				else:
					standing[enemy.kind] = int(standing.get(enemy.kind, 0)) + 1
			if far >= NEAR_M:
				since.erase(id)
				continue
			since[id] = int(since.get(id, 0)) + 1
			if float(since[id]) / hz > worst:
				worst = float(since[id]) / hz
				who = enemy.kind
	_yard.game.events.player_hit.disconnect(count)
	var where := "%d Hz, Warden awake" % hz
	var all: int = free[false] + free[true]
	_t.check("%s: nobody idle stays inside 5 m" % where, worst <= NEAR_S, "%.2f s, %s" % [worst, who])
	_t.check("%s: waiting chasers stand 8 to 15 m out" % where, banded[true] >= free[true] * 0.5, "%d of %d" % [banded[true], free[true]])
	_t.check("%s: the others mostly do too" % where, banded[false] >= free[false] * 0.6, "%d of %d" % [banded[false], free[false]])
	_t.check("%s: and many of them wait walking" % where, walking >= all * 0.4, "%d of %d, standing %s" % [walking, all, standing])
	_t.check("%s: the ball is still being hit" % where, hurt[0] >= 5, "%d hits in %d s" % [hurt[0], WARDEN_S])
	if hz == 60:
		await _one_that_strayed(hz, where)


# The flipper holds any place out to 20 m in the open park.
func _one_that_strayed(hz: int, where: String) -> void:
	var stray = _yard.pack[HandsOff.PACK.find("ramp_flipper")]
	_yard.put_off(stray, STRAY_M)
	var nearest := STRAY_M
	for i in 8 * hz:
		await _yard.tick()
		nearest = minf(nearest, _yard.metres_off(stray))
	_t.check("%s: one that strayed comes back inside 15 m" % where, nearest <= BAND_TO_M, "%.1f m" % nearest)


func _in_the_open_park(hz: int) -> void:
	await _yard.begin(hz, false)
	var free := 0
	var close := 0
	for i in PARK_S * hz:
		await _yard.tick()
		if i < SETTLE_S * hz:
			continue
		for enemy in _yard.pack:
			if is_instance_valid(enemy) and not enemy.is_dead() and enemy.kind == "chaser" and _yard.free_to_go(enemy):
				free += 1
				close += int(_yard.metres_off(enemy) <= OLD_RING_M)
	_t.check("open park: a waiting chaser still closes in", close >= free * 0.4, "%d of %d" % [close, free])

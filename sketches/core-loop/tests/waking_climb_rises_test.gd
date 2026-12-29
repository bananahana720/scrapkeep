extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=15 (every wait is counted in physics frames)

# PLANT --plant-stuck -> [no ball stays inside a plank or under the ground]

# The climb of the Waking is there all at once when the third floor breaks, while the ball still falls. Here the ball falls
# right where its planks appear: twelve places along it, most of them where the planks are as high as the ball, slow and
# fast, at 60 and 120 Hz. It must lie on the planks or fall free below them, and ride within ten seconds.
# Evidence limit: the ball falls straight down and no blow falls meanwhile.

const PLACES := [1.0, 2.0, 3.0, 3.5, 3.8, 4.0, 4.1, 4.2, 4.3, 4.5, 4.8, 5.1]
const RIDES_IN := 10.0
# A ball that touches the planks is pushed clear of them in this time.
const CLEAR_IN := 0.15

var wedged: Array[String] = []
var slow: Array[String] = []


func _suite_name() -> String:
	return "waking_climb_rises_test"


func _judge() -> void:
	var slowest := 0.0
	var met := 0
	for hz: int in [60, 120]:
		Engine.physics_ticks_per_second = hz
		for angle: float in PLACES:
			for fall: float in [0.0, 25.0]:
				var place := "%d Hz, %.1f rad, falling %s" % [hz, angle, "fast" if fall > 0.0 else "free"]
				var got := await _break_under(angle, fall)
				met += int(absf(got.x) < 1.2)
				var from: float = boss.clock
				var deep := got.y
				var rides := false
				if got.y <= CLEAR_IN and got.z > 0.4:
					rides = await _climbs(RIDES_IN)
				var took: float = boss.clock - from + 1.5
				slowest = maxf(slowest, took if rides else 0.0)
				print("rises: %s: ball %.2f m over the planks as they come, inside for %.3f s, lowest %.2f m, %s" % [place, got.x, deep, got.z,
					"rides after %.1f s" % took if rides else "DOES NOT RIDE"])
				if got.y > CLEAR_IN or got.z <= 0.4:
					wedged.append(place)
				elif not rides or took > RIDES_IN:
					slow.append("%s, %.1f s" % [place, took])
				hands.hold = {}
	print("rises: the slowest rides after %.1f s, %d balls were touching the planks as they came" % [slowest, met])
	t.check("the planks come right at the ball often enough to judge", met >= 6, "%d" % met)
	t.check("no ball stays inside a plank or under the ground", wedged.is_empty(), "; ".join(wedged))
	t.check("every ball rides within ten seconds of the break", slow.is_empty(), "; ".join(slow))


# How far the ball is over the planks when they come, how long it is inside them, and the lowest it gets, in 1.5 seconds.
func _break_under(angle: float, fall: float) -> Vector3:
	boss.exit_arena()
	game.flow.in_arena = true
	boss.enter_arena(Vector3.ZERO)
	boss.jump_to_phase(3)
	f = boss.floors
	hands.hold = {}
	var line := Floors.spoke(2)
	var at := line.rotated(Vector3.UP, angle) * Floors.radius_at(angle)
	f.next_attack = INF
	f.stray = -INF
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	f.swept = Floors.THROWN
	f.leaves[2] = Floors.TORN
	ball.reset_to(boss.arena_center() + at + Vector3.UP * (f.floor_height(3) + 1.02), Vector3.ZERO)
	await physics_frame
	f.lockout = 0.0
	f.last_struck = -1
	var blow := Floors.spoke(2) * Floors.RING
	f.strike(blow, true, 0.0)
	# The whole floor stops carrying in the tick of the blow.
	boss.floor_bodies()[3].collision_layer = 0
	if fall > 0.0:
		ball.body().linear_velocity = Vector3.DOWN * fall
	var over := INF
	var inside := 0
	var longest := 0
	var lowest := INF
	for i in roundi(1.5 * Engine.physics_ticks_per_second):
		await physics_frame
		if boss.phase != 4:
			continue
		var here: Vector3 = ball.body().global_position - boss.arena_center()
		var planks := f.ramp_height(here)
		if T.plant_active("--plant-stuck") and absf(angle - 4.2) < 0.01:
			ball.body().global_position.y = boss.arena_center().y + planks
		if over == INF:
			over = here.y - planks - 1.0
			_calm()
		lowest = minf(lowest, here.y)
		# On the foot's own part the planks and the ground are one.
		inside = inside + 1 if planks > 2.3 and absf(here.y - planks) < 0.75 else 0
		longest = maxi(longest, inside)
	return Vector3(over, longest / float(Engine.physics_ticks_per_second), lowest)

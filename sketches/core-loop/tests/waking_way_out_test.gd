# smoke: timeout=600s fixed-fps=15
extends "res://tests/waking_marks_hit_test.gd"

const Intent := preload("res://src/movement/intent.gd")

# Every mark of the Waking can be left by steering alone. A player who needs 0.45 s to see it and
# then only holds the stick to one side is out of it a tenth of a second before the blow: from rest
# and rolling, on the flat floors and on the ramp, with every class. No boost, no jump, no brake.
# Each case tries both sides and takes the better one. Only a ball that crosses the row of teeth
# turns back, for to its sides the row goes on. The slowest ball is one that just rolls: one at rest
# starts with a burst.
# --plant-short-marks gives every mark the one second it had before.
#
# Evidence limit: the ball and the view are placed, the stick is held perfectly. No human play.

const REACTS := 0.45
const SIDES := {"left": PI * 0.5, "right": -PI * 0.5}
const BACK := {"back": PI}

# How far off the middle of the planks the ball rolls, for each speed.
const OFFS := {0.0: [4.0], 3.0: [0.0, 2.0, 4.0, 5.5], 6.0: [4.0, 5.5], 14.0: [0.0, 4.0], 24.0: [4.0]}

var hands
var worst := {}
var name_of := ""


func _suite_name() -> String:
	return "waking_way_out_test"


func _run() -> void:
	for class_number in 4:
		await _boot_as(class_number)
		for speed: float in OFFS if class_number == 0 else [3.0]:
			await _flat("circle on floor one", 1, false, speed, 0.0)
			for off: float in OFFS[speed] if class_number == 0 else [4.0]:
				await _on_ramp(0.38, speed, off)
		if class_number == 0:
			for speed: float in [3.0, 14.0]:
				await _flat("row of teeth, rolling along it", 2, false, speed, 0.0)
				await _flat("row of teeth, rolling across it", 2, false, speed, PI * 0.5)
				await _flat("slab on floor two", 2, true, speed, 0.0)
				await _on_ramp(0.14, speed, 4.0)
		game.free()
	for place: String in worst:
		print("WAY %s: %.2f s needed at most" % [place, worst[place]])
	quit(t.verdict())


func _boot_as(class_number: int) -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	await physics_frame
	hands = Intent.Scripted.new()
	game.player.source = hands
	game.flow.press_start()
	game.flow.choose_class(class_number)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	name_of = String(game.flow.classes[class_number].id)


func _start(phase: int) -> void:
	hands.hold = {}
	await _fresh(phase)
	game.flow.in_arena = true
	if T.plant_active("--plant-short-marks"):
		for kind in f.warns:
			f.warns[kind] = 1.0


func _flat(place: String, floor_number: int, slab: bool, speed: float, turn: float) -> void:
	var best := INF
	var told := []
	var ways: Dictionary = BACK if turn != 0.0 else SIDES
	for way: String in ways:
		await _start(floor_number)
		var centre: Vector3 = boss.arena_center()
		var roll := Vector3.RIGHT.rotated(Vector3.UP, turn)
		var from := -roll * speed * 0.8 + (Vector3.BACK * 7.0 if floor_number == 1 else Vector3.ZERO)
		f.next_attack = INF
		for i in 20:
			await _hold(centre + from)
		await _settle()
		# The teeth come from the machine, so it stands behind the ball or beside its way.
		f.hump = Vector3.LEFT * f.hump.length() if floor_number == 2 else from + roll * speed * float(f.warns.bite)
		ball.reset_to(ball.shown_position(), roll * speed)
		if slab:
			f.slab_due = true
		else:
			f.next_attack = f.age
		var needed: float = await _leave(way, ways[way], func() -> Vector3: return roll, false)
		best = minf(best, needed)
		told.append("%s %.2f" % [way, needed])
	_judge(place, "%.0f m/s" % speed, best, told)


# Slabs fall at three places of the climb, this many metres off the middle of the planks.
func _on_ramp(share: float, speed: float, off: float) -> void:
	var best := INF
	var told := []
	for way: String in SIDES:
		await _start(4)
		f.climb_slabs = Floors.CLIMB_SLABS.size()
		var angle := share * Floors.RAMP_ARC
		var side := f.ramp_line.rotated(Vector3.UP, angle)
		var at: Vector3 = boss.arena_center() + f.ramp_at(angle) + side * off
		at.y = boss.arena_center().y + f.ramp_surface(at - boss.arena_center()) + 1.0
		# It lands on the deck before the foot of the ramp first, as in a real fight.
		for i in 12:
			await _hold(boss.arena_center() + f.ramp_at(-0.22) * Vector3(1, 0, 1))
		await _settle()
		for i in 12:
			ball.reset_to(at, Vector3.ZERO)
			await physics_frame
		var roll := side.rotated(Vector3.UP, PI * 0.5)
		ball.reset_to(at, roll * speed)
		f.riding = true
		f.ride_angle = angle + 0.001
		f.landed = -INF
		f.climb_slabs = Floors.CLIMB_SLABS.find(share)
		var up := func() -> Vector3:
			return f.ramp_line.rotated(Vector3.UP, f.ramp_angle(ball.shown_position() - boss.arena_center()) + PI * 0.5)
		var needed: float = await _leave(way, SIDES[way], up, speed > 0.0)
		best = minf(best, needed)
		told.append("%s %.2f" % [way, needed])
	_judge("slab on the ramp", "%.0f m/s, %.1f m off the middle" % [speed, off], best, told)


# A ball that is put in its place every tick never touches the ground, and only a touch ends the
# fall onto a new floor. So it is let go until it has landed, two seconds at the most.
func _settle() -> void:
	for i in 2 * Engine.physics_ticks_per_second:
		if not boss.falling():
			return
		await physics_frame
	t.check("the ball lands on the new floor", false, "still falling after 2 s")


# Seconds from the mark's first tick until the ball is out of it for good, INF when it is hit.
func _leave(way: String, over: float, onward: Callable, drives: bool) -> float:
	var mark = null
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		mark = boss.blow()
		if mark != null:
			break
	if mark == null:
		return INF
	var tick := 1.0 / Engine.physics_ticks_per_second
	var since := 0.0
	var left := 0.0
	var began: Vector3 = ball.shown_position()
	var drift := 0.0
	while since < 3.0 and is_instance_valid(mark) and boss.blow() == mark:
		if mark.contains(ball.shown_position()):
			if mark.is_live():
				return INF
			left = since + tick
		var dir: Vector3 = onward.call()
		var acts := since >= REACTS
		if not acts:
			drift = ball.shown_position().distance_to(began)
		game.ctx.camera.yaw = atan2(-dir.x, -dir.z) + (over if acts else 0.0)
		hands.hold = {"move": Vector2(0, 1) if acts or drives else Vector2.ZERO}
		await physics_frame
		since += tick
	if OS.get_cmdline_user_args().has("--trace"):
		print("WAY   %s: %.2f m rolled before the stick moves, out after %.2f s of %.2f, %d ticks a second" % [way, drift, left, f.warn, Engine.physics_ticks_per_second])
	return left


func _judge(place: String, how: String, best: float, told: Array) -> void:
	worst[place] = maxf(worst.get(place, 0.0), best)
	t.check("%s, %s, %s: steering is enough" % [place, how, name_of], best <= f.warn - Floors.SPARE + 0.0001, "%s of %.2f s" % [", ".join(told), f.warn])

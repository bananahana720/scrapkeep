# smoke: fixed-fps=90 args=--table=park
extends "res://tests/support/stay_rig.gd"

# The ride home (src/world/home_ride.gd) in the Pit: the lift throws nobody up the hill before the Warden is beaten.
# Then it lets a ball be that rolls across, and throws one that rests on it and one that slams onto it at speed, onto
# the road, where it lands rolling. A machine beside that road strikes nobody and no new crew comes. Lamps the ball
# rolls through pay and take no speed from it, lamps it comes to too late do not pay, and the find at the end goes by
# their number. Then the ride is closed and all is as before.

const PIT := 3
const FLIGHT_S := 9.0
# How far before a lamp the ball sets off, outside its reach, and how fast.
const ROLL_IN := 11.0
const ROLL := 22.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("home_ride_test")
	await _enter(PIT, false)
	var ride = g.world.home_ride()
	t.check("the Pit has a ride home, and it is shut while the Warden stands", ride != null and not ride.waits())
	for speed: float in [0.0, 25.0]:
		await _enter(PIT, false)
		ride = g.world.home_ride()
		g.flow.unseal()
		await physics_frame
		t.check("beaten: the lift waits", ride.waits())
		await _across(ride)
		await _throw(ride, speed)
		await _road(ride, speed)
	g.free()
	quit(t.verdict())


func _across(ride) -> void:
	for speed: float in [8.0, 25.0]:
		g.player.reset_to(ride.lift_at() + Vector3(0.0, 1.5, 9.0), Vector3(0.0, 0.0, -speed))
		var carried := false
		for i in 2 * _hz():
			await physics_frame
			carried = carried or g.world.carries_ball()
		t.check("a ball that rolls across at %d m/s is let be" % speed, not carried and ride.waits())


# A machine of a pack that stays at its post, however far off the ball is, is on the road when the ball is thrown.
func _throw(ride, speed: float) -> void:
	var stood = g.ctx.spawner.spawn_enemy("drill_crew", ride.lamp_at(5) + Vector3.UP)
	stood.set_meta("pack_seq", 1)
	stood.set_meta("yard_crew", true)
	for i in _hz():
		await physics_frame
	t.check("%d m/s: a crew stands on the road before the throw" % speed, is_instance_valid(stood) and not stood.is_queued_for_deletion())
	var lift: Vector3 = ride.lift_at()
	g.player.reset_to(lift + Vector3.UP * 1.5, Vector3(0.0, 0.0, -speed))
	if speed > 0.0:
		g.events.slammed.emit(lift, 1.0, 1.0)
	var slowest := INF
	for i in int(FLIGHT_S * _hz()):
		await physics_frame
		if ride.rolling():
			break
	for i in int(0.5 * _hz()):
		await physics_frame
		slowest = minf(slowest, g.player.planar_velocity().length())
	t.check("%d m/s: the road is clear" % speed, not is_instance_valid(stood) or stood.is_queued_for_deletion())
	t.check("%d m/s: thrown onto the road" % speed, ride.rolling(), str(g.player.shown_position()))
	t.check("%d m/s: and it lands rolling" % speed, slowest > 12.0, "%.1f m/s" % slowest)


# Every lamp at the first speed, every other one at the second.
func _road(ride, speed: float) -> void:
	var over := []
	ride.ended.connect(func(passed: int, of: int): over.append([passed, of]))
	var cogs: int = g.run.cogs
	var parts: int = g.run.parts.size()
	var all := speed < 10.0
	var foe = g.ctx.spawner.spawn_enemy("burrower", ride.lamp_at(0) + Vector3(3.0, 1.0, 0.0))
	g.player.reset_to(ride.lamp_at(0) + Vector3(0.0, 1.5, 9.0))
	var hull: float = g.run.hp
	for i in 4 * _hz():
		await physics_frame
	t.check("%d m/s: a machine beside the road strikes nobody" % speed, is_instance_valid(foe) and g.run.hp >= hull, "%.0f of %.0f" % [g.run.hp, hull])
	t.check("%d m/s: no blow counts during the ride" % speed, not g.ctx.spawner.blows_live())
	foe.queue_free()
	var crews = g.world.director
	t.check("%d m/s: no new crews come" % speed, crews.paused)
	crews.hold_crews("fight", true)
	crews.hold_crews("fight", false)
	t.check("%d m/s: nor when a fight lets them go meanwhile" % speed, crews.paused)
	var worst := 1.0
	for i in ride.lamps():
		if all or i % 2 == 0:
			worst = minf(worst, await _through(ride, i))
	t.check("%d m/s: no lamp takes speed from the ball" % speed, worst >= 0.95, "%.3f of it left at the worst" % worst)
	var want: int = ride.lamps() if all else ride.lamps() / 2
	if over.is_empty():
		t.eq("%d m/s: the lamps passed" % speed, ride.passed(), want)
		g.player.reset_to(ride.end_at() + Vector3.UP * 1.5)
		await physics_frame
		await physics_frame
	t.eq("%d m/s: the ride is over once, with these lamps" % speed, over, [[want, ride.lamps()]])
	t.check("%d m/s: then it is closed" % speed, not ride.waits() and not ride.rolling())
	# The Warden still stands here, and the road ends in his yard: his fight holds the crews on its own.
	crews.hold_crews("fight", false)
	t.check("%d m/s: and the ride holds no crew back any more" % speed, not crews.paused)
	t.eq("%d m/s: each lamp paid" % speed, g.run.cogs - cogs, want * int(ride.row_of("park_pit").cogs))
	t.eq("%d m/s: one find at the end" % speed, g.run.parts.size() - parts, 1)


# Rolls the ball through a lamp. Returns what is left of its speed two steps after the lamp has paid.
func _through(ride, i: int) -> float:
	var lamp: Vector3 = ride.lamp_at(i)
	var from: Vector3 = ride.ahead_of(lamp, -ROLL_IN)
	var way := Vector3(lamp.x - from.x, 0.0, lamp.z - from.z).normalized()
	g.player.reset_to(from + Vector3.UP * 1.5, way * ROLL)
	var had: int = ride.passed()
	var before := ROLL
	for k in _hz():
		before = g.player.planar_velocity().length()
		await physics_frame
		if ride.passed() > had or not ride.rolling():
			break
	await physics_frame
	await physics_frame
	return g.player.planar_velocity().length() / before


func _hz() -> int:
	return Engine.physics_ticks_per_second

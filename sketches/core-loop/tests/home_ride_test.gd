# smoke: fixed-fps=90 args=--table=park
extends "res://tests/support/stay_rig.gd"

# The ride home (src/world/home_ride.gd) in the Pit. Before the Warden is beaten the lift throws nobody up the hill, and
# nothing of the ride stands in the way. Then the lift lets a ball be that rolls across, and throws one that rests on it
# and one that slams onto it at speed. While the ball flies, chute, bank and ramps rise; they stand before it comes, and
# never rise into a ball that is there. The ball keeps the speed of the throw round the bank and rides home. Meanwhile a
# machine beside the way strikes nobody and no new crew comes. Lamps the ball passes between pay and take no speed from
# it, lamps it comes to too late do not pay. Then the ground sinks, the ride is closed and all is as before.
# --hz=60 or 120 runs it at another rate.

const PIT := 3
const FLIGHT_S := 12.0
const RIDE_S := 40.0
# The ball lands with 90 m/s. The old ride was down to 18 m/s a tenth of a second later.
const CARRIES := 60.0
# How far before a lamp the ball sets off, and how fast.
const ROLL_IN := 11.0
const ROLL := 22.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.get_slice("=", 1))
	await _start("home_ride_test")
	await _enter(PIT, false)
	var ride = g.world.home_ride()
	t.check("the Pit has a ride home, and it is shut while the Warden stands", ride != null and not ride.waits())
	t.check("nothing of it stands in the park", _standing(ride) == 0)
	await _rises_into_nobody(ride)
	for speed: float in [0.0, 25.0]:
		await _enter(PIT, false)
		ride = g.world.home_ride()
		g.flow.unseal()
		await physics_frame
		t.check("beaten: the lift waits, and still nothing stands", ride.waits() and _standing(ride) == 0)
		await _across(ride)
		await _throw(ride, speed)
		if speed == 0.0:
			await _home(ride)
		else:
			await _late(ride)
	g.free()
	quit(t.verdict())


func _standing(ride) -> int:
	return ride.grounds().filter(func(ground) -> bool: return ground.stands()).size()


# A ball at rest where the ramp at the second bench rises.
func _rises_into_nobody(ride) -> void:
	var ground = ride.grounds()[3]
	var spot: Vector3 = ride.ahead_of(ride.lamp_at(3), -10.0)
	g.player.source.hold = {}
	g.player.reset_to(g.ctx.terrain.drop_point(spot.x, spot.z, 1.1))
	await _wait(0.5)
	var was: Vector3 = g.player.shown_position()
	ground.rise(0.0)
	var stood := false
	for i in 3 * _hz():
		await physics_frame
		stood = stood or ground.stands()
	t.check("a ramp does not rise into a ball that is there", not stood)
	t.near("and the ball is left where it was", was.distance_to(g.player.shown_position()), 0.0, 1.0)
	await _wait(2.0)
	ground.rise(0.0)
	g.player.reset_to(g.ctx.terrain.drop_point(spot.x + 40.0, spot.z - 40.0, 1.1))
	await _wait(2.5)
	t.check("without a ball it stands", ground.stands())
	ground.sink()
	await _wait(3.0)
	t.check("and it goes again", not ground.stands() and not ground.view.visible)


func _across(ride) -> void:
	for speed: float in [8.0, 25.0]:
		g.player.reset_to(ride.lift_at() + Vector3(0.0, 1.5, 9.0), Vector3(0.0, 0.0, -speed))
		var carried := false
		for i in 2 * _hz():
			await physics_frame
			carried = carried or g.world.carries_ball()
		t.check("a ball that rolls across at %d m/s is let be" % speed, not carried and ride.waits())


# A machine of a pack that stays at its post, however far off the ball is, is on the way when the ball is thrown.
func _throw(ride, speed: float) -> void:
	var stood = g.ctx.spawner.spawn_enemy("drill_crew", ride.lamp_at(2) + Vector3.UP)
	stood.set_meta("pack_seq", 1)
	stood.set_meta("yard_crew", true)
	await _wait(1.0)
	t.check("%d m/s: a crew stands on the way before the throw" % speed, is_instance_valid(stood) and not stood.is_queued_for_deletion())
	var lift: Vector3 = ride.lift_at()
	g.player.reset_to(lift + Vector3.UP * 1.5, Vector3(0.0, 0.0, -speed))
	if speed > 0.0:
		g.events.slammed.emit(lift, 1.0, 1.0)
	for i in int(FLIGHT_S * _hz()):
		await physics_frame
		if ride.rolling():
			break
	t.check("%d m/s: the way is clear" % speed, not is_instance_valid(stood) or stood.is_queued_for_deletion())
	t.check("%d m/s: thrown to the chute" % speed, ride.rolling(), str(g.player.shown_position()))
	t.eq("%d m/s: all its ground stands before the ball comes" % speed, _standing(ride), ride.grounds().size())
	var slowest := INF
	for i in int(1.6 * _hz()):
		await physics_frame
		slowest = minf(slowest, g.player.planar_velocity().length())
	t.check("%d m/s: chute and bank carry its speed on" % speed, slowest > CARRIES, "%.1f m/s" % slowest)


# Holding forward along the way.
func _home(ride) -> void:
	var over := []
	ride.ended.connect(func(passed: int, of: int): over.append([passed, of]))
	var cogs: int = g.run.cogs - ride.passed() * int(ride.row_of("park_pit").cogs)
	var parts: int = g.run.parts.size()
	var hull: float = g.run.hp
	var slowest := INF
	var calm := true
	for i in int(RIDE_S * _hz()):
		var ball: Vector3 = g.player.shown_position()
		var to: Vector3 = ride.ahead_of(ball, 30.0) - ball
		g.camera.snap(Vector3(to.x, 0.0, to.z).normalized())
		g.player.source.hold = {"move": Vector2(0, 1)}
		await physics_frame
		if not over.is_empty():
			break
		if ride.next_at() != Vector3.INF and ride.passed() < 4:
			slowest = minf(slowest, g.player.planar_velocity().length())
		calm = calm and not g.ctx.spawner.blows_live() and g.world.director.paused
	g.player.source.hold = {}
	t.check("over the benches it never comes to a stop", slowest > ROLL, "%.1f m/s" % slowest)
	t.check("nobody strikes and no new crews come", calm and g.run.hp >= hull, "%.0f of %.0f" % [g.run.hp, hull])
	t.check("whoever only holds forward passes most lamps", over.size() == 1 and over[0][0] >= 4, str(over))
	if over.is_empty():
		return
	var trucks: Array = ride.row_of("park_pit").burst.at
	t.check("and bursts a haul truck at the end", range(trucks.size()).any(func(k: int) -> bool:
		return g.ctx.destructibles.state_of("ride_haul_truck_%d" % k) == "shattered"))
	t.check("each lamp paid", g.run.cogs - cogs >= over[0][0] * int(ride.row_of("park_pit").cogs), "%d cogs" % (g.run.cogs - cogs))
	t.check("a find at the end", g.run.parts.size() > parts)
	await _closed(ride)


# Whoever stays behind: the lamps go out one after another.
func _late(ride) -> void:
	var over := []
	ride.ended.connect(func(passed: int, of: int): over.append([passed, of]))
	var foe = g.ctx.spawner.spawn_enemy("burrower", ride.lamp_at(3) + Vector3(3.0, 1.0, 0.0))
	g.player.source.hold = {}
	g.player.reset_to(ride.lamp_at(3) + Vector3(0.0, 1.5, 9.0))
	var hull: float = g.run.hp
	var crews = g.world.director
	crews.hold_crews("fight", true)
	crews.hold_crews("fight", false)
	t.check("no new crews, also when a fight lets them go meanwhile", crews.paused)
	while ride.dark_m() < 340.0:
		await physics_frame
	t.check("a machine beside the way strikes nobody", is_instance_valid(foe) and g.run.hp >= hull, "%.0f of %.0f" % [g.run.hp, hull])
	foe.queue_free()
	var had: int = ride.passed()
	await _through(ride, 3)
	t.eq("a lamp that is out does not pay", ride.passed(), had)
	var kept := await _through(ride, 4)
	t.eq("the next still burns and pays", ride.passed(), had + 1)
	t.check("and takes no speed from the ball", kept >= 0.95, "%.3f of it left" % kept)
	g.player.reset_to(ride.lamp_at(3) + Vector3.UP * 1.5)
	for i in int(RIDE_S * _hz()):
		await physics_frame
		if not over.is_empty():
			break
	t.eq("the ride is over once", over, [[had + 1, ride.lamps()]])
	await _closed(ride)


func _closed(ride) -> void:
	t.check("then it is closed", not ride.waits() and not ride.rolling())
	# The Warden still stands here, and the way ends in his yard: his fight holds the crews on its own.
	g.world.director.hold_crews("fight", false)
	t.check("the ride holds no crew back any more", not g.world.director.paused)
	await _wait(12.0)
	t.eq("and its ground is gone", _standing(ride), 0)


# Rolls the ball through a lamp. Returns what is left of its speed two steps after the lamp has paid.
func _through(ride, i: int) -> float:
	var lamp: Vector3 = ride.lamp_at(i)
	var from: Vector3 = ride.ahead_of(lamp, -ROLL_IN)
	var way := Vector3(lamp.x - from.x, 0.0, lamp.z - from.z).normalized()
	# The ramp under the lamp may stand, so the ball starts over its face.
	g.player.reset_to(from + Vector3.UP * 4.0, way * ROLL)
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


func _wait(seconds: float) -> void:
	for i in int(seconds * _hz()):
		await physics_frame


func _hz() -> int:
	return Engine.physics_ticks_per_second

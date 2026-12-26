# smoke: fixed-fps=90 args=--table=park
extends "res://tests/support/stay_rig.gd"

# The ride home (src/world/home_ride.gd) in the Pit. Before the Warden is beaten the lift throws nobody up the hill, and
# nothing of the ride stands in the way. Then the lift lets a ball be that rolls across, and throws one that rests on it
# and one that slams onto it at speed. While the ball flies, chute, bank and ramps rise; they stand before it comes, and
# never rise into a ball that is there. The ball keeps the speed of the throw round the bank and rides home. Meanwhile a
# machine beside the way strikes nobody and no new crew comes. Lamps the ball passes between pay and take no speed from
# it, lamps it comes to too late do not pay. From the top of the throw the first lamp calls, and no sign of anything else
# is up until the end. Then the ground sinks, the ride is closed and all is as before.
# --hz=60 or 120 runs it at another rate, --only=ground, home, back, late, each or continue only that part.

const WorldPrompt := preload("res://src/ui/world_prompt.gd")
const RideLamp := preload("res://src/world/ride_lamp.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const RideLook := preload("res://src/presentation/ride_look.gd")
const STORE := "user://home_ride_test/run.json"
const PIT := 3
const FLIGHT_S := 12.0
const RIDE_S := 40.0
# The ball lands with 90 m/s. The old ride was down to 18 m/s a tenth of a second later.
const CARRIES := 60.0
# How far before a lamp the ball sets off, and how fast.
const ROLL_IN := 11.0
const ROLL := 22.0

# What the last lamp the ball rolled through paid, in the step in which it did.
var _paid := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			Engine.physics_ticks_per_second = int(word.get_slice("=", 1))
	await _start("home_ride_test")
	if _plays("ground"):
		await _enter(PIT, false)
		var ride = g.world.home_ride()
		t.check("the Pit has a ride home, and it is shut while the Warden stands", ride != null and not ride.waits())
		t.check("nothing of it stands in the park", _standing(ride) == 0)
		_plates(ride)
		_still_air(ride)
		t.eq("no truck stands in the way to the Warden", _trucks(ride), [0, 0])
		await _rises_into_nobody(ride)
	if _plays("home"):
		await _home(await _thrown(0.0))
	if _plays("back"):
		for speed: float in [0.0, 25.0]:
			await _looks_back(speed)
	if _plays("late"):
		await _late(await _thrown(25.0))
	if _plays("each"):
		await _each()
	if _plays("continue"):
		await _continued()
	g.free()
	quit(t.verdict())


# All parts, or the one that --only= names.
func _plays(part: String) -> bool:
	var only := Array(OS.get_cmdline_user_args()).filter(func(word: String) -> bool: return word.begins_with("--only="))
	return only.is_empty() or "--only=" + part in only


# The Warden is beaten and the lift has thrown the ball that came to it at this speed.
func _thrown(speed: float):
	await _enter(PIT, false)
	var ride = g.world.home_ride()
	g.flow.unseal()
	await physics_frame
	t.check("beaten: the lift waits, and still nothing stands", ride.waits() and _standing(ride) == 0 and _trucks(ride) == [0, 0])
	await _across(ride)
	await _throw(ride, speed)
	return ride


func _standing(ride) -> int:
	return ride.grounds().filter(func(ground) -> bool: return ground.stands()).size()


# Its steel is drawn plate by plate. Past its own edge a plate is black.
func _plates(ride) -> void:
	var past := 0
	var points := 0
	for ground in ride.grounds():
		for view: MeshInstance3D in ground.view.find_children("*", "MeshInstance3D", true, false):
			var arrays := view.mesh.surface_get_arrays(0)
			var place: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var size: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			points += place.size()
			for i in place.size():
				past += int(place[i].x > size[i].x + 0.01 or place[i].y > size[i].y + 0.01)
	t.check("no plate is drawn past its own edge", points > 0 and past == 0, "%d of %d points" % [past, points])


# Would the sign of something right before the camera be up now?
func _sign_up() -> bool:
	var mark := Node3D.new()
	g.add_child(mark)
	mark.global_position = g.camera.cam.global_position - g.camera.cam.global_basis.z * 30.0 + g.camera.cam.global_basis.y * 9.0
	var sign := WorldPrompt.new()
	sign.anchor = mark
	sign.reach = 500.0
	g.hud.add_child(sign)
	sign.set_parts("Spare part", "")
	g.hud.place_prompts(g.get_viewport().get_visible_rect().size, true)
	var up := sign.visible
	sign.free()
	mark.free()
	return up


# The camera looks at the first gate from near by, and the ball stands before it. Is its name up?
func _gates_named() -> bool:
	var gates = g.build.gates
	var eye := Camera3D.new()
	g.add_child(eye)
	var gate: Vector3 = gates.offers[0]["at"]
	eye.global_position = gate + Vector3(0.0, 4.0, 25.0)
	eye.look_at(gate + Vector3.UP * 4.0)
	var was: Camera3D = g.camera.cam
	eye.make_current()
	await process_frame
	var up: bool = not gates.keep_clear_rects().is_empty()
	was.make_current()
	eye.free()
	return up


# How brightly the one goal is shown, 0 when it is not. A lamp at the edge always burns fully.
func _goal_light() -> float:
	var light := 0.0
	for marker in g.hud.edge_markers.markers(g.get_viewport().get_visible_rect().size):
		light = maxf(light, marker.strength if marker.has("lamp") else 1.0)
	return light


func _wind(ride):
	return ride.find_children("RideWind", "", true, false)[0]


# Nobody who asked for less motion gets the wind.
func _still_air(ride) -> void:
	var wind = _wind(ride)
	MotionPrefs.reduced_motion = true
	for i in 30:
		wind.step(90.0, 0.05)
	var still: float = wind.blows()
	MotionPrefs.reduced_motion = false
	for i in 30:
		wind.step(90.0, 0.05)
	t.eq("the wind blows at speed, and not with reduced motion", [still, wind.blows()], [0.0, 1.0])
	for i in 30:
		wind.step(0.0, 0.05)


# How many trucks stand at the end, and how many wear the paint that shows their form in the shade.
func _trucks(ride) -> Array:
	var burst: Dictionary = ride.row_of("park_pit").burst
	var bright := 0
	for view: MeshInstance3D in g.ctx.destructibles.find_children("*", "MeshInstance3D", true, false):
		bright += int(view.material_override is ShaderMaterial and view.material_override.shader == RideLook.TRUCK_SHADER)
	return [range(burst.at.size()).filter(func(k: int) -> bool: return g.ctx.destructibles.body_of("%s_%d" % [burst.id, k]) != null).size(), bright]


# During the whole throw the player looks back at where the trucks will stand. None may appear before their eyes, and all
# are there long before the ball comes.
func _looks_back(speed: float) -> void:
	await _enter(PIT, false)
	var ride = g.world.home_ride()
	g.flow.unseal()
	await physics_frame
	var burst: Dictionary = ride.row_of("park_pit").burst
	var spot := Vector3(burst.at[1].x, g.ctx.terrain.height(burst.at[1].x, burst.at[1].y) + burst.size.y * 0.5, burst.at[1].y)
	var lift: Vector3 = ride.lift_at()
	g.player.source.hold = {}
	g.player.reset_to(lift + Vector3.UP * 1.5, Vector3(0.0, 0.0, -speed))
	if speed > 0.0:
		g.events.slammed.emit(lift, 1.0, 1.0)
	var before := 0
	var popped := []
	var framed := 0
	var came := []
	for i in int((FLIGHT_S + 6.0) * _hz()):
		var ball: Vector3 = g.player.shown_position()
		g.camera.snap(Vector3(spot.x - ball.x, 0.0, spot.z - ball.z).normalized())
		if ride.rolling():
			g.player.source.hold = {"move": Vector2(0, -1)}
		await physics_frame
		framed += int(g.camera.cam.is_position_in_frustum(spot))
		var now: int = _trucks(ride)[0]
		if now > before:
			came.append("%.1f s, ball %.0f m away" % [float(i) / _hz(), ball.distance_to(spot)])
			var at: Vector2 = burst.at[now - 1]
			var top := Vector3(at.x, g.ctx.terrain.height(at.x, at.y) + burst.size.y - 0.5, at.y)
			for rise: float in [0.0, 2.0, 4.0]:
				var ray := PhysicsRayQueryParameters3D.create(g.camera.cam.global_position, top - Vector3.UP * rise, 1)
				ray.exclude = range(burst.at.size()).map(func(k: int): return g.ctx.destructibles.body_of("%s_%d" % [burst.id, k])).filter(func(body) -> bool: return body != null).map(func(body) -> RID: return body.get_rid())
				if g.camera.cam.is_position_in_frustum(ray.to) and g.camera.cam.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
					popped.append(now)
			before = now
		if before == burst.at.size():
			break
	print("home ride: looking back at %.0f m/s the trucks came at %s" % [speed, came])
	t.check("%.0f m/s, looking back: no truck appears before the player's eyes" % speed, popped.is_empty() and framed > _hz(), "%s, their place in the picture %.1f s" % [popped, float(framed) / _hz()])
	t.eq("%.0f m/s, looking back: all the trucks still come" % speed, before, burst.at.size())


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
	g.player.reset_to(g.ctx.terrain.drop_point(spot.x + 40.0, spot.z - 40.0, 1.1))
	await _wait(4.0)
	t.check("once the ball has gone it tries again and stands", ground.stands())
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
	t.check("%d m/s: before the throw a sign on the way is up" % speed, _sign_up())
	t.check("%d m/s: and the names at the gates may be read" % speed, await _gates_named())
	t.check("and all its lamps are cream, for the goal is the gates", ride.all_lamps().all(func(lamp) -> bool: return lamp.state == RideLamp.WAITS))
	var way: Vector3 = ride.lamp_at(0) - ride.lift_at()
	g.camera.snap(Vector3(way.x, 0.0, way.z).normalized())
	var lift: Vector3 = ride.lift_at()
	g.player.reset_to(lift + Vector3.UP * 1.5, Vector3(0.0, 0.0, -speed))
	if speed > 0.0:
		g.events.slammed.emit(lift, 1.0, 1.0)
	var early := false
	var called := 0
	var framed := 0
	for i in int(FLIGHT_S * _hz()):
		await physics_frame
		if ride.rolling():
			break
		var lamp: Vector3 = ride.next_at()
		early = early or lamp.is_finite() and g.player.body().linear_velocity.y > 1.0
		called += int(lamp.is_finite())
		framed += int(lamp.is_finite() and g.camera.cam.is_position_in_frustum(lamp))
	t.check("%d m/s: the first lamp calls from the top of the throw on" % speed, not early and called > 1.7 * _hz(), "%.1f s, in the picture %.1f s" % [float(called) / _hz(), float(framed) / _hz()])
	print("home ride: the first lamp calls %.2f s before the landing, %.2f s of it in the picture" % [float(called) / _hz(), float(framed) / _hz()])
	t.eq("%d m/s: thrown, one lamp is amber, the next" % speed, ride.all_lamps().filter(func(lamp) -> bool: return lamp.state == RideLamp.NEXT).size(), 1)
	t.check("%d m/s: the way is clear" % speed, not is_instance_valid(stood) or stood.is_queued_for_deletion())
	t.check("%d m/s: thrown to the chute" % speed, ride.rolling(), str(g.player.shown_position()))
	t.eq("%d m/s: all its ground stands before the ball comes" % speed, _standing(ride), ride.grounds().size())
	t.eq("%d m/s: and the trucks at the end, painted bright" % speed, _trucks(ride), [3, 3])
	var slowest := INF
	for i in int(1.6 * _hz()):
		await physics_frame
		slowest = minf(slowest, g.player.planar_velocity().length())
	t.check("%d m/s: chute and bank carry its speed on" % speed, slowest > CARRIES, "%.1f m/s" % slowest)


# Holding forward along the way, and at the end toward the last lamp.
func _home(ride) -> void:
	var over := []
	ride.ended.connect(func(passed: int, of: int): over.append([passed, of]))
	var cogs: int = g.run.cogs - ride.passed() * int(ride.row_of("park_pit").cogs)
	var parts: int = g.run.parts.size()
	var hull: float = g.run.hp
	var slowest := INF
	var calm := true
	var dimmest := INF
	var windiest := 0.0
	var gate: Vector3 = ride.lamp_at(ride.lamps() - 1)
	var past := INF
	for i in int(RIDE_S * _hz()):
		var ball: Vector3 = g.player.shown_position()
		# After the last jump the last lamp is in sight, with the trucks before it.
		var last: bool = ride.passed() > 0 and ride.next_at().is_finite() and ride.next_at().is_equal_approx(ride.all_lamps()[ride.lamps() - 1].head_at())
		var to: Vector3 = (ride.lamp_at(ride.lamps() - 1) if last else ride.ahead_of(ball, 30.0)) - ball
		g.camera.snap(Vector3(to.x, 0.0, to.z).normalized())
		g.player.source.hold = {"move": Vector2(0, 1)}
		await physics_frame
		if not over.is_empty():
			break
		if ride.next_at().is_finite():
			dimmest = minf(dimmest, _goal_light())
			windiest = maxf(windiest, _wind(ride).blows())
		if ride.next_at() != Vector3.INF and ride.passed() < 4:
			slowest = minf(slowest, g.player.planar_velocity().length())
		var on: Vector3 = g.player.shown_position()
		if past == INF and (on - gate).dot(Vector3(0.84, 0.0, 0.54)) > -7.0:
			past = (on - gate).dot(Vector3(-0.54, 0.0, 0.84))
		calm = calm and not g.ctx.spawner.blows_live() and g.world.director.paused
	g.player.source.hold = {}
	t.check("over the benches it never comes to a stop", slowest > ROLL, "%.1f m/s" % slowest)
	t.check("its goal's lamp burns on from one goal to the next", dimmest == 1.0, "%.2f at the dimmest" % dimmest)
	t.check("wind runs along the edge of the picture", windiest > 0.2, "%.2f" % windiest)
	t.check("nobody strikes and no new crews come", calm and g.run.hp >= hull, "%.0f of %.0f" % [g.run.hp, hull])
	t.check("whoever only holds forward passes most lamps", over.size() == 1 and over[0][0] >= 4, str(over))
	if over.is_empty():
		return
	var trucks: Array = ride.row_of("park_pit").burst.at
	t.check("and bursts a haul truck at the end", range(trucks.size()).any(func(k: int) -> bool:
		return g.ctx.destructibles.state_of("ride_haul_truck_%d" % k) == "shattered"), "the ball came by %.1f m beside the lamp's middle, %s" % [past, over])
	t.check("each lamp paid", g.run.cogs - cogs >= over[0][0] * int(ride.row_of("park_pit").cogs), "%d cogs" % (g.run.cogs - cogs))
	t.eq("one find at the end", g.run.parts.size() - parts, 1)
	await _closed(ride)


# Every lamp, rolled through at the same speed.
func _each() -> void:
	await _enter(PIT, false)
	var ride = g.world.home_ride()
	g.flow.unseal()
	await _wait(0.5)
	g.player.reset_to(ride.catch_at())
	await physics_frame
	await physics_frame
	var over := []
	ride.ended.connect(func(passed: int, of: int): over.append([passed, of]))
	var parts: int = g.run.parts.size()
	var pays := []
	var left := []
	for i in ride.lamps():
		left.append(snappedf(await _through(ride, i), 0.001))
		pays.append(_paid)
	var cogs := int(ride.row_of("park_pit").cogs)
	t.eq("each of its lamps pays once and exactly", pays, range(ride.lamps()).map(func(_i): return cogs))
	t.check("and none takes speed from the ball", left.all(func(share: float) -> bool: return share >= 0.95), str(left))
	await _wait(4.0)
	t.eq("the ride is over once, with every lamp", over, [[ride.lamps(), ride.lamps()]])
	t.eq("and pays one find", g.run.parts.size() - parts, 1)


# The run is closed and taken up again after the Warden was beaten: before the ride, and after it.
func _continued() -> void:
	DirAccess.make_dir_recursive_absolute(STORE.get_base_dir())
	for ridden: bool in [false, true]:
		if FileAccess.file_exists(STORE):
			DirAccess.remove_absolute(STORE)
		g.free()
		await _boot()
		g.flow.press_start()
		g.flow.choose_class(0)
		await physics_frame
		await _enter(PIT, false)
		g.flow.unseal()
		await _wait(0.5)
		if ridden:
			var ride = g.world.home_ride()
			g.player.reset_to(ride.catch_at())
			await _wait(0.1)
			g.player.reset_to(ride.end_at() + Vector3.UP * 1.5)
			await _wait(4.0)
			t.check("the ride was taken", not ride.waits() and not ride.rolling())
		g.flow.keep_now()
		g.free()
		await _boot()
		t.check("the run is continued in the Pit", g.flow.resume_run() and g.run.stage == PIT)
		await _wait(1.0)
		var again = g.world.home_ride()
		t.eq("after Continue the lift %s" % ("does not wait a second time" if ridden else "waits as before"), again != null and again.waits(), not ridden)


# A game that keeps its run in a file of this test.
func _boot() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	g.run_store_path = STORE
	root.add_child(g)
	while g.flow == null:
		await physics_frame
	g.player.source = Intent.Scripted.new()
	g.ctx.calm = true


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
	t.check("and beside a ball at rest no sign of anything else is up", ride.rolling() and not _sign_up())
	t.check("nor a name at the gates", ride.rolling() and not await _gates_named())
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
	_paid = 0
	for k in _hz():
		before = g.player.planar_velocity().length()
		var cogs: int = g.run.cogs
		await physics_frame
		_paid = g.run.cogs - cogs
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

# smoke: solo timeout=240s fixed-fps=90 (rolls a ball along the raised leaves at three physics rates)
extends SceneTree
# guards: src/presentation/flume_gate_view.gd dress tear

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Gate := preload("res://src/combat/flume_gate.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Augments := preload("res://src/movement/augments.gd")
const PumpView := preload("res://src/presentation/flume_pump.gd")
const T := preload("res://tests/support/t.gd")
# The ball rolls this far beside the leaves' hinge.
const BESIDE := 3.0
# So near the hinge a leaf stands before the whole ball when the view is tilted up.
const CLOSE := 2.0
# Nearer than this the ball fills the picture and nothing of the fight is left in it.
const NEAREST := 3.0
# Pressed against a leaf with the player looking back at the pump, the ball may be out of sight this long.
const BLINK := 0.5
# Up to this speed a leaf holds every ball that does not jump. A faster one that comes straight at it knocks it flat and
# keeps nearly all its speed.
const HELD := 15.0
const KEEPS := 0.85
# The usual tilt of the view, and a view tilted up at the pump: from there a leaf stands before the ball.
const USUAL := -0.30
const FLAT := -0.12
var t := T.new("flume_gate_camera_test")
var game
var driver


func _initialize() -> void:
	_run.call_deferred()


func _seconds(s: float) -> void:
	for tick in roundi(s * Engine.physics_ticks_per_second):
		await physics_frame


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await _seconds(0.1)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _seconds(0.1)
	# A game without a picture builds no looks, and the leaves open round the ball only with theirs.
	var pump := PumpView.new()
	game.flow.warden.add_child(pump)
	pump.build(game.flow.warden)
	game.flow.warden.mount_driver.bind_pump(pump)
	game.ctx.spawner.strike(game.flow.warden, "ram", 400.0)
	driver = game.flow.warden.mount_driver
	physics_frame.connect(_dry)
	var usual := Engine.physics_ticks_per_second
	for hz: int in ([90] if "--one-rate" in OS.get_cmdline_user_args() else [60, 90, 120]):
		Engine.physics_ticks_per_second = hz
		driver = game.flow.warden.mount_driver
		var centre: Vector3 = driver.pressure.origin
		game.player.reset_to(centre + Vector3(-20, 1.05, 12))
		await _seconds(4.0)
		t.check("%d Hz the leaves stand" % hz, driver.gate.shut())
		var looks: Array = driver.gate.flaps.map(func(flap) -> int: return flap.body.find_children("*", "MeshInstance3D", true, false).size())
		t.check("%d Hz every leaf has its look" % hz, looks.min() > 0, str(looks))
		if "--plant-closed-leaf" in OS.get_cmdline_user_args():
			for view in driver.gate.find_children("*", "MeshInstance3D", true, false):
				view.remove_from_group(HordeCover.HULL_GROUP)
		for speed: float in [14.0, 25.0]:
			for way: float in [1.0, -1.0]:
				for look: Vector3 in [Vector3(0, 0, way), Vector3.LEFT, Vector3.RIGHT]:
					await _roll(hz, centre, speed, way, look)
				await _roll(hz, centre, speed, way, Vector3.LEFT, FLAT, CLOSE)
		for speed: float in [15.0, 25.0, 30.0]:
			for aside: float in [0.0, 45.0]:
				for jump: bool in [false, true]:
					await _against(hz, centre, speed, aside, jump)
	Engine.physics_ticks_per_second = usual
	physics_frame.disconnect(_dry)
	game.free()
	await physics_frame
	quit(t.verdict())


# This is about the picture. The marks lie ahead of a rolling ball and nothing here gives health back: after a few of them the
# player is dead and the ball stands still, with every leaf still up.
func _dry() -> void:
	driver.pressure.warning = 0.0


# Along the leaves, looking ahead, at the pump and at the steel. With --plant-closed-leaf the steel does not open round the
# ball, and from low down it is out of sight.
func _roll(hz: int, centre: Vector3, speed: float, way: float, look: Vector3, tilt := USUAL, beside := BESIDE) -> void:
	var p = game.player
	var middle := Gate.FIRST + Gate.WIDTH * Gate.COUNT * 0.5
	var half := Gate.WIDTH * Gate.COUNT * 0.5 - 4.0
	p.reset_to(centre + Vector3(Gate.HINGE - beside, 1.05, middle - way * half), Vector3(0, 0, way * speed))
	game.camera.snap(look, tilt)
	await _seconds(0.1)
	var hidden := 0
	var crossed := 0
	var ticks := 0
	var nearest := INF
	var furthest := -INF
	for tick in roundi(half * 2.0 / speed * hz):
		await physics_frame
		var ball: Vector3 = p.shown_position()
		if (ball.z - centre.z - middle) * way > half:
			break
		var lens: Vector3 = game.camera.cam.global_position
		ticks += 1
		nearest = minf(nearest, lens.distance_to(ball))
		furthest = maxf(furthest, lens.x - centre.x)
		crossed += int(_first(lens, ball) in driver.gate.flaps.map(func(flap) -> Node: return flap.body))
		if _behind_steel(lens, ball):
			hidden += 1
	var label := "%d Hz %.0f m/s %s looking %s" % [hz, speed, "north" if way > 0.0 else "south", look] + (" from low down" if tilt == FLAT else "")
	t.check(label + ": the ball stays in sight", ticks > 20 and hidden == 0, "%d of %d ticks hidden, lens out to %.1f m" % [hidden, ticks, furthest])
	if tilt == FLAT:
		t.check(label + ": a leaf stands before the ball", crossed > ticks / 2, "%d of %d ticks" % [crossed, ticks])
	t.check(label + ": the lens keeps its distance", nearest >= NEAREST, "%.2f m" % nearest)


# Sent at a leaf with the pump in view, straight or at an angle, on the floor or with a jump. Whoever jumps may get out.
# Whoever is fast rolls out over it.
func _against(hz: int, centre: Vector3, speed: float, aside: float, jump: bool) -> void:
	var p = game.player
	var way := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(aside))
	var leaf := Vector3(Gate.HINGE, 1.05, Gate.FIRST + Gate.WIDTH * 2.5)
	# The ball before this one may have got out, and then the leaves have dropped.
	p.reset_to(centre + Vector3(-20, 1.05, 12))
	for tick in 5 * hz:
		if driver.gate.shut():
			break
		await physics_frame
	p.reset_to(centre + leaf - way * 20.0, way * speed)
	game.camera.snap(Vector3.LEFT)
	var hidden := 0
	var longest := 0
	var sunk := 0
	var out := -INF
	var up := 0.0
	var came := 0.0
	var least := INF
	var jumped := not jump
	for tick in roundi(2.5 * hz):
		await physics_frame
		var ball: Vector3 = p.shown_position() - centre
		if not jumped and ball.x > Gate.HINGE - speed * 0.3:
			jumped = true
			game.player.source.press = {"jump_pressed": true}
		out = maxf(out, ball.x)
		var pace: float = p.planar_velocity().length()
		if ball.x < Gate.HINGE - 3.0:
			came = pace
		else:
			least = minf(least, pace)
		if out > Gate.HINGE + Gate.LENGTH:
			break
		if ball.x > Gate.HINGE - 8.0:
			up = maxf(up, ball.y)
			hidden = hidden + 1 if _behind_steel(game.camera.cam.global_position, ball + centre) else 0
			longest = maxi(longest, hidden)
			sunk += int(_sunk(game.camera.cam.global_position, ball + centre))
	var label := "%d Hz %.0f m/s at %.0f degrees%s" % [hz, speed, aside, " with a jump" if jump else ""]
	var over := out > Gate.HINGE + Gate.LENGTH
	print("  %s: %s, %.1f m up, %.1f m out, lens inside the ground %.2f s, came with %.1f m/s, least %.1f" % [label, "OVER" if over else "held", up, out, float(sunk) / hz, came, least])
	if not jump and speed <= HELD:
		t.check(label + ": the leaf holds the ball", not over, "%.1f m up" % up)
	elif not jump:
		t.check(label + ": the ball rolls out over the leaf", over and least >= came * KEEPS, "came with %.1f m/s, least %.1f" % [came, least])
	t.check(label + ": out of sight for a blink at most", longest <= BLINK * hz, "%.2f s" % (float(longest) / hz))


# From inside the ground the lens still sees the ball, for the ground is not drawn from behind.
func _sunk(lens: Vector3, ball: Vector3) -> bool:
	var sight := PhysicsRayQueryParameters3D.create(lens, ball + Vector3.UP * 0.6, Augments.WORLD_MASK)
	var space: PhysicsDirectSpaceState3D = game.player.body().get_world_3d().direct_space_state
	var first := space.intersect_ray(sight)
	sight.hit_back_faces = false
	var front := space.intersect_ray(sight)
	return not first.is_empty() and (front.is_empty() or not front.position.is_equal_approx(first.position))


# What stands first between the lens and the middle of the ball.
func _first(lens: Vector3, ball: Vector3) -> Object:
	var sight := PhysicsRayQueryParameters3D.create(lens, ball, Augments.WORLD_MASK)
	sight.hit_back_faces = false
	return game.player.body().get_world_3d().direct_space_state.intersect_ray(sight).get("collider")


# A leaf that opens round the ball does not hide it. Anything else that is drawn between lens and ball does.
func _behind_steel(lens: Vector3, ball: Vector3) -> bool:
	var sight := PhysicsRayQueryParameters3D.create(lens, ball, Augments.WORLD_MASK)
	sight.hit_back_faces = false
	var shut: Array[RID] = []
	for layer in Gate.COUNT + 1:
		sight.exclude = shut
		var hit: Dictionary = game.player.body().get_world_3d().direct_space_state.intersect_ray(sight)
		if hit.is_empty():
			return false
		if not _opens(hit.collider):
			return true
		shut.append(hit.rid)
	return true


func _opens(steel: Node) -> bool:
	if not driver.gate.flaps.any(func(flap) -> bool: return flap.body == steel):
		return false
	var near := steel.find_children("*", "MeshInstance3D", true, false).filter(func(view) -> bool: return view.visibility_range_begin == 0.0 and view.is_visible_in_tree())
	return not near.is_empty() and near.all(func(view) -> bool: return game.combat.view_cover.covers(view))

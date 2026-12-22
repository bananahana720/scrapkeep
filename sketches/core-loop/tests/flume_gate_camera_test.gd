# smoke: solo timeout=240s fixed-fps=90 (rolls a ball along the raised leaves at three physics rates)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Gate := preload("res://src/combat/flume_gate.gd")
const Augments := preload("res://src/movement/augments.gd")
const T := preload("res://tests/support/t.gd")
# The ball rolls this far beside the leaves' hinge.
const BESIDE := 3.0
# Nearer than this the ball fills the picture and nothing of the fight is left in it.
const NEAREST := 3.0
# Pressed against a leaf with the player looking back at the pump, the ball may be out of sight this long.
const BLINK := 0.5
# Up to this speed a leaf holds every ball that does not jump.
const HELD := 25.0
var t := T.new("flume_gate_camera_test")
var game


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
	game.ctx.spawner.strike(game.flow.warden, "ram", 400.0)
	var usual := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var driver = game.flow.warden.mount_driver
		var centre: Vector3 = driver.pressure.origin
		game.player.reset_to(centre + Vector3(-20, 1.05, 12))
		await _seconds(4.0)
		t.check("%d Hz the leaves stand" % hz, driver.gate.shut())
		for speed: float in [14.0, 25.0]:
			for way: float in [1.0, -1.0]:
				for look: Vector3 in [Vector3(0, 0, way), Vector3.LEFT, Vector3.RIGHT]:
					await _roll(hz, centre, speed, way, look)
		for speed: float in [15.0, 25.0, 30.0]:
			for aside: float in [0.0, 45.0]:
				for jump: bool in [false, true]:
					await _against(hz, centre, speed, aside, jump)
	Engine.physics_ticks_per_second = usual
	game.free()
	await physics_frame
	quit(t.verdict())


# Along the leaves, looking ahead, at the pump and at the steel.
func _roll(hz: int, centre: Vector3, speed: float, way: float, look: Vector3) -> void:
	var p = game.player
	var middle := Gate.FIRST + Gate.WIDTH * Gate.COUNT * 0.5
	var half := Gate.WIDTH * Gate.COUNT * 0.5 - 4.0
	p.reset_to(centre + Vector3(Gate.HINGE - BESIDE, 1.05, middle - way * half), Vector3(0, 0, way * speed))
	game.camera.snap(look)
	await _seconds(0.1)
	var hidden := 0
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
		if _behind_steel(lens, ball):
			hidden += 1
	var label := "%d Hz %.0f m/s %s looking %s" % [hz, speed, "north" if way > 0.0 else "south", look]
	t.check(label + ": the ball stays in sight", ticks > 20 and hidden == 0, "%d of %d ticks hidden, lens out to %.1f m" % [hidden, ticks, furthest])
	t.check(label + ": the lens keeps its distance", nearest >= NEAREST, "%.2f m" % nearest)


# Sent at a leaf with the pump in view, straight or at an angle, on the floor or with a jump. Whoever jumps may get out.
func _against(hz: int, centre: Vector3, speed: float, aside: float, jump: bool) -> void:
	var p = game.player
	var way := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(aside))
	var leaf := Vector3(Gate.HINGE, 1.05, Gate.FIRST + Gate.WIDTH * 2.5)
	p.reset_to(centre + leaf - way * 20.0, way * speed)
	game.camera.snap(Vector3.LEFT)
	var hidden := 0
	var longest := 0
	var out := -INF
	var up := 0.0
	var jumped := not jump
	for tick in roundi(2.5 * hz):
		await physics_frame
		var ball: Vector3 = p.shown_position() - centre
		if not jumped and ball.x > Gate.HINGE - speed * 0.3:
			jumped = true
			game.player.source.press = {"jump_pressed": true}
		out = maxf(out, ball.x)
		if out > Gate.HINGE + Gate.LENGTH:
			break
		if ball.x > Gate.HINGE - 8.0:
			up = maxf(up, ball.y)
			hidden = hidden + 1 if _behind_steel(game.camera.cam.global_position, ball + centre) else 0
			longest = maxi(longest, hidden)
	var label := "%d Hz %.0f m/s at %.0f degrees%s" % [hz, speed, aside, " with a jump" if jump else ""]
	var over := out > Gate.HINGE + Gate.LENGTH
	print("  %s: %s, %.1f m up, %.1f m out" % [label, "OVER" if over else "held", up, out])
	if not jump and speed <= HELD:
		t.check(label + ": the leaf holds the ball", not over, "%.1f m up" % up)
	t.check(label + ": out of sight for a blink at most", longest <= BLINK * hz, "%.2f s" % (float(longest) / hz))


func _behind_steel(lens: Vector3, ball: Vector3) -> bool:
	var sight := PhysicsRayQueryParameters3D.create(lens, ball + Vector3.UP * 0.6, Augments.WORLD_MASK)
	return not game.player.body().get_world_3d().direct_space_state.intersect_ray(sight).is_empty()

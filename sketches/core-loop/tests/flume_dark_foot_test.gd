# smoke: solo timeout=240s fixed-fps=60 (throws the hook at the pump's foot from twelve sides while the wheel is dark)
extends SceneTree

# While the wheel is dark nothing at the pump takes a hook, his solid foot neither: the throw comes home empty, as at the sky.
# The aim says so before the throw. In the step in which the wheel lights up a throw takes the wheel or nothing. A line that
# hangs already stays.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const SIDES := 12
# Written out, so the test also runs on a game that does not know the mark.
const NO_HOLD := &"no_hook_holds"
# The foot ends 8 m from the middle and 9 m up.
const FOOT := Vector2(8.6, 9.5)
const WATCHED := 3.0
var t := T.new("flume_dark_foot_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var driver
var skirt: Node3D
var empty := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		if T.plant_active("--plant-foot-holds") and is_instance_valid(skirt):
			skirt.remove_meta(NO_HOLD)
		await physics_frame
		game.run.hp = game.run.max_hp
		if driver != null:
			driver.pressure.warning = 0.0


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(20)
	w = game.flow.warden
	driver = w.mount_driver
	skirt = w.get_node("PumpSkirt")
	game.events.hook_thrown_empty.connect(func() -> void: empty += 1)
	_place(0.0, 26.0)
	for i in hz:
		await _frames(1)
		if driver.clock > 0.0:
			break
	for lost in 2:
		w.posture_model().chunks -= 1
		await _frames(2)
	if not t.check("the last round", driver.swing.phase == 3, "round %d" % driver.swing.phase):
		quit(t.verdict())
		return
	var slowest := INF
	for side in SIDES:
		slowest = minf(slowest, await _at_foot(TAU * side / SIDES))
	print("FOOT slowest ball within %.0f s of a throw: %.1f m/s" % [WATCHED, slowest])
	for early: int in [-1, 0, 1]:
		await _as_it_lights(early)
	await _hangs_on()
	game.free()
	await physics_frame
	quit(t.verdict())


func _place(yaw: float, away: float) -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	game.player.source.hold = {}
	game.player.release_grapple()
	game.player.reset_to(driver.pressure.origin + out * away + Vector3.UP * 1.05, Vector3.UP.cross(out) * 14.0)
	game.camera.snap(-out)


func _aim(at: Vector3) -> void:
	var to: Vector3 = game.camera.aim_origin().direction_to(at)
	game.camera.yaw = atan2(-to.x, -to.z)
	game.camera.pitch += clampf(asin(to.y) - asin(game.camera.aim_forward().y), -0.05, 0.05)


func _on_foot(at: Vector3) -> bool:
	var off: Vector3 = at - driver.pressure.origin
	return Vector2(off.x, off.z).length() <= FOOT.x and off.y <= FOOT.y


func _throw() -> void:
	game.player.source.press = {"harpoon_pressed": true}
	game.player.source.hold = {"harpoon_held": true}


# The nearest place of the foot to the ball, half way up.
func _foot_before(ball: Vector3) -> Vector3:
	var out: Vector3 = (ball - driver.pressure.origin).slide(Vector3.UP).normalized()
	return driver.pressure.origin + out * 7.5 + Vector3.UP * 2.0


func _at_foot(yaw: float) -> float:
	var p = game.player
	var name_of := "side %.0f" % rad_to_deg(yaw)
	_place(yaw, 18.0)
	# The wheel still takes a hook for a moment after it goes dark.
	for i in roundi(hz * (driver.KEEPS_S + 0.2)):
		_aim(_foot_before(p.shown_position()))
		await _frames(1)
	t.check(name_of + ": the wheel is dark", not w.harpoon_anchor)
	var aim: Dictionary = p.kit.aim
	var held_out: bool = aim.get("state", 0) != 0 and _on_foot(aim.point)
	t.check(name_of + ": the aim offers no hold at the foot", not held_out, "at %.1f m" % p.shown_position().distance_to(aim.point))
	empty = 0
	_throw()
	var on := 0
	var slowest := INF
	for tick in roundi(hz * WATCHED):
		if not p.kit.hooked:
			_aim(_foot_before(p.shown_position()))
		await _frames(1)
		if p.kit.hooked and _on_foot(p.kit.anchor):
			on += 1
			slowest = minf(slowest, p.planar_velocity().length())
	t.eq(name_of + ": no line holds at the foot", on, 0)
	t.check(name_of + ": the throw comes home empty", empty > 0)
	if on > 0:
		print("FOOT %s: the line held for %.1f s of %.0f, slowest ball %.1f m/s" % [name_of, float(on) / hz, WATCHED, slowest])
	return slowest


# `early` ticks off the step in which the wheel lights up.
func _as_it_lights(early: int) -> void:
	var p = game.player
	var name_of := "thrown %+d ticks from the light" % early
	_place(1.0, 26.0)
	driver.swing.catch_crest()
	driver.swing.return_left = 0.5
	var ticks := ceili(0.5 * hz) + early
	for i in ticks:
		_aim(_foot_before(p.shown_position()))
		await _frames(1)
	var lit: bool = w.harpoon_anchor
	_throw()
	var foot := 0
	for i in hz / 2:
		await _frames(1)
		foot += int(p.kit.hooked and _on_foot(p.kit.anchor) and p.kit.get("anchor_body") != w)
	print("FOOT %s: wheel lit at the press %s, on the wheel after it %s" % [name_of, lit, driver.swing.hooked])
	t.eq(name_of + ": never on the foot", foot, 0)


func _hangs_on() -> void:
	var p = game.player
	_place(2.0, 18.0)
	await _frames(2)
	var at := _foot_before(p.shown_position())
	p.grapple_to(at, (p.shown_position() - at).normalized(), null)
	p.source.hold = {"harpoon_held": true}
	await _frames(hz / 2)
	t.check("a line that hangs already stays", p.kit.hooked and not w.harpoon_anchor)

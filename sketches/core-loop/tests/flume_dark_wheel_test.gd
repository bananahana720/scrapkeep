# smoke: solo timeout=240s fixed-fps=60 (rolls in under the pump's wheel in its last round and throws the hook)
extends SceneTree
# guards: src/combat/warden_flume.gd step _offer _takes

# In the last round the wheel goes dark when the ball rolls in under it. A press that was meant for the light still gets the
# wheel shortly after, and that line holds and lights it up. The rule beside the wheel is the same as while it is lit: a
# machine far enough beside it is taken, one right at it is not. Later the dark wheel takes nothing.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const RATES := [60, 90, 120]
const OUT := 26.0
const IN := 22.0
# How long after the light went out, in seconds.
const SOON := 0.3
const LATE := 0.5
var t := T.new("flume_dark_wheel_test")
var game
var w
var driver
var hz := 60


func _initialize() -> void:
	_run.call_deferred()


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
	for rate: int in RATES:
		hz = rate
		Engine.physics_ticks_per_second = rate
		await _begin()
		await _lit()
		await _dark_for(SOON, 0.0)
		t.check("just after the light went out: the wheel is dark", not w.harpoon_anchor, "%d Hz" % hz)
		t.check("just after the light went out: the hook still takes it", _aim() == w, "%d Hz: %s" % [hz, _aim()])
		await _dark_for(LATE - SOON, 0.0)
		t.check("later the dark wheel takes no hook", _aim() != w, "%d Hz: %s" % [hz, _aim()])
		await _machine_beside(4.0, true)
		await _machine_beside(11.0, false)
		await _press()
	game.free()
	await physics_frame
	quit(t.verdict())


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		game.run.hp = game.run.max_hp
		if driver != null:
			driver.pressure.warning = 0.0


func _ticks(seconds: float) -> int:
	return roundi(seconds * hz)


func _aim():
	return game.player.aim_now().get("body")


func _begin() -> void:
	driver = null
	game.player.source.hold = {}
	game.player.release_grapple()
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = game.flow.warden
	driver = w.mount_driver
	_place(IN)
	await _frames(_ticks(1.1))
	for tick in hz * 2:
		if driver.clock > 0.0:
			break
		await _frames(1)
	w.posture_model().chunks = 1
	await _frames(3)
	driver.swing.phase = 3
	driver.booms.standing.assign([true, false, false])
	driver.booms.live = 0


func _place(metres: float) -> void:
	game.player.reset_to(driver.pressure.origin + Vector3.RIGHT.rotated(Vector3.UP, 2.0) * metres + Vector3.UP * 1.05)


# The aim so many degrees beside the wheel's nearer edge, or on its middle.
func _look(beside: float) -> Vector3:
	var to: Vector3 = w.global_position - game.camera.aim_origin()
	if beside <= 0.0:
		return to.normalized()
	return to.normalized().rotated(Vector3.UP, deg_to_rad(beside) + atan(maxf(w.radius, 0.8) / to.length()))


func _stand(seconds: float, metres: float, beside: float, prey: Node3D = null) -> void:
	for tick in _ticks(seconds):
		_place(metres)
		var way := _look(beside)
		game.camera.snap((way * Vector3(1, 0, 1)).normalized(), asin(way.y))
		if prey != null:
			prey.global_position = game.camera.aim_origin() + way * 13.0
		await _frames(1)


func _lit(beside := 0.0, prey: Node3D = null) -> void:
	driver.swing.catch_crest()
	driver.swing.return_left = 0.0
	await _stand(0.3, OUT, beside, prey)
	t.check("out on the bank the wheel is lit", w.harpoon_anchor, "%d Hz" % hz)


func _dark_for(seconds: float, beside: float, prey: Node3D = null) -> void:
	await _stand(seconds, IN, beside, prey)


func _machine_beside(degrees: float, warden_wins: bool) -> void:
	var prey: Node3D = game.ctx.spawner.spawn_enemy("chaser", w.global_position + Vector3(0.0, 0.0, 30.0))
	prey.max_hp = 99999.0
	prey.hp = 99999.0
	prey.process_mode = Node.PROCESS_MODE_DISABLED
	await _lit(degrees, prey)
	var lit = _aim()
	await _dark_for(SOON, degrees, prey)
	var dark = _aim()
	var want = w if warden_wins else prey
	t.check("a machine under the crosshair, %.0f degrees beside the wheel: just after the light went out it is as before" % degrees,
			not w.harpoon_anchor and lit == want and dark == want, "%d Hz: lit %s, dark %s" % [hz, lit, dark])
	await _dark_for(LATE - SOON, degrees, prey)
	t.check("a machine under the crosshair, %.0f degrees beside the wheel: later it takes the hook" % degrees, _aim() == prey, "%d Hz: %s" % [hz, _aim()])
	prey.queue_free()
	await _frames(2)


func _press() -> void:
	var p = game.player
	await _lit()
	await _dark_for(SOON, 0.0)
	t.check("before the press the wheel is dark", not w.harpoon_anchor, "%d Hz" % hz)
	p.source.hold = {"harpoon_held": true}
	p.source.press = {"harpoon_pressed": true}
	await _frames(_ticks(0.1))
	t.check("a press just after the light went out bites the wheel", p.kit.hooked and p.kit.anchor_body == w, "%d Hz: %s" % [hz, p.kit.anchor_body])
	t.check("and lights it up", w.harpoon_anchor, "%d Hz" % hz)
	await _frames(_ticks(1.0))
	t.check("and the line holds", p.kit.hooked and p.kit.anchor_body == w, "%d Hz" % hz)
	p.source.hold = {}
	p.source.press = {"harpoon_released": true}
	await _frames(2)

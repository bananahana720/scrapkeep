extends SceneTree

const AimPose := preload("res://tools/support/aim_pose.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")

# A machine with its hook place six metres up. Who looks at it, view level and never tilted, sees the
# mark up there before the press and hooks it. It takes nothing from who means something else.

const SHELF := Vector3(-45.0, 15.0, 6.0)
const EYE := Vector3(0.0, 3.5, 12.0)
const VIEW_PITCH := -0.30
const GRIP_UP := 6.0
# How far ahead of the ball the grip hangs. It reaches nine metres out towards the ball.
const AHEAD := {30: 20.8, 17: 7.8, 12: 2.8, 11: 1.8}

var _failures := 0
var _game
var _ball
var _source := Intent.Scripted.new()
var _props: Array[Node] = []


func _check(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "ok" if ok else "FAIL"])


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _still() -> bool:
	return false


func _on_shelf(ahead: float, side: float, lift: float) -> Vector3:
	return _game.ctx.terrain.drop_point(SHELF.x + side, SHELF.z - ahead, lift)


func _foe(ahead: float, side := 0.0, lift := 1.5) -> Node3D:
	var foe: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _on_shelf(ahead, side, lift))
	foe.live = Callable(self, "_still")
	_props.append(foe)
	return foe


func _tall(ahead: float, side := 0.0) -> Node3D:
	var foe := _foe(ahead, side, GRIP_UP)
	foe.set_meta(Augments.BODY_FROM, _on_shelf(ahead, side, 0.2))
	return foe


func _wall(size: Vector3, ahead: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	body.global_position = _on_shelf(ahead, 0.0, size.y * 0.5)
	_props.append(body)


func _clear() -> void:
	for prop in _props:
		if is_instance_valid(prop):
			prop.free()
	_props.clear()
	await physics_frame


func _place(speed := 0.0) -> Vector3:
	_source.hold = {}
	_source.press = {"harpoon_released": true}
	_ball.release_grapple()
	_ball.reset_to(_on_shelf(0, 0, 1.05), Vector3(0, 0, -speed))
	_ball.kit.rewind_left = 0.0
	_ball.chain.reset()
	await physics_frame
	_source.press = {}
	return _ball.ball_position() + EYE


func _view(aside := 0.0) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.RIGHT, VIEW_PITCH).rotated(Vector3.UP, deg_to_rad(aside))


# What a look means once it has settled.
func _means(look: Vector3, speed := 0.0) -> Dictionary:
	var eye := await _place(speed)
	_game.aim_along(eye, look)
	return _game.aim_along(eye, look)


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_ball = _game.player
	_ball.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 54:
		await physics_frame
	_game.run.set_max_hp(99999.0)
	for enemy in get_nodes_in_group("enemy"):
		if not enemy.get("kind") in ["warden", "vault"]:
			enemy.queue_free()
	await physics_frame
	await _caught()
	await _aside()
	await _others()
	await _wheel()
	await _hidden()
	print("harpoon_tall_machine_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(1 if _failures > 0 else 0)


func _caught() -> void:
	for metres: int in AHEAD:
		var foe := _tall(AHEAD[metres])
		var aim := await _means(_view())
		var grip := foe.global_position
		var eye: Vector3 = _ball.ball_position() + EYE
		var up := rad_to_deg(asin(eye.direction_to(grip).y) - asin(_view().y))
		var up_ball := rad_to_deg(asin(_ball.ball_position().direction_to(grip).y) - asin(_view().y))
		_check("the mark sits on the grip before the press", aim.get("body") == foe and aim.point.distance_to(grip) < 0.1,
			"%d m away, %.0f degrees above the dot, %.0f from the ball: %s" % [metres, up, up_ball, aim])
		await _place(14.0)
		for tick in 3:
			AimPose.point(_game.camera, _ball.ball_position() + EYE, _view())
			await physics_frame
		var turned: Vector2 = Vector2(_game.camera.yaw, _game.camera.pitch)
		_source.hold = {"harpoon_held": true}
		_source.press = {"harpoon_pressed": true}
		await physics_frame
		_source.press = {}
		_check("the press takes the grip", _ball.kit.hooked and _ball.kit.anchor_body == foe, "%d m away" % metres)
		_check("the view is not turned", turned.is_equal_approx(Vector2(_game.camera.yaw, _game.camera.pitch)), "%d m away" % metres)
		await _clear()
	var plain := _foe(AHEAD[12], 0.0, GRIP_UP)
	var over := await _means(_view())
	_check("a flyer that high is not meant", over.get("body") != plain, "%s" % over)
	await _clear()


func _aside() -> void:
	for row in [[12.0, true], [-12.0, true], [32.0, false], [-32.0, false]]:
		var foe := _tall(AHEAD[17])
		var aim := await _means(_view(row[0]))
		_check("a look past the machine does not mean it", (aim.get("body") == foe) == row[1], "%.0f degrees aside" % row[0])
		await _clear()


func _others() -> void:
	var tall := _tall(16.0, -4.0)
	var small := _foe(16.0, 2.0)
	var eye := await _place()
	var to_small := eye.direction_to(small.global_position)
	var to_tall := eye.direction_to(_on_shelf(16.0, -4.0, 1.5))
	var aim := await _means(to_small)
	_check("a small machine under the dot is meant", aim.get("body") == small, "%s" % aim)
	aim = await _means(to_small.slerp(to_tall, 0.35))
	_check("a small machine nearer to the dot is meant", aim.get("body") == small, "%s" % aim)
	aim = await _means(to_tall)
	_check("the tall one under the dot is meant", aim.get("body") == tall, "%s" % aim)
	var changes := 0
	var last = null
	for tick in 60:
		aim = _game.aim_along(eye, to_small.slerp(to_tall, 0.5).rotated(Vector3.UP, deg_to_rad(0.4 if tick % 2 == 0 else -0.4)))
		changes += int(last != null and aim.get("body") != last)
		last = aim.get("body")
	_check("the choice between them does not flicker", changes == 0 and last in [tall, small], "%d changes in 60 looks" % changes)
	await _clear()
	tall = _tall(20.0)
	small = _foe(12.0)
	aim = await _means((await _place()).direction_to(small.global_position))
	_check("a small machine in front of the tall one is meant", aim.get("body") == small, "%s" % aim)
	await _clear()
	var owner := _foe(8.0)
	var handle := _foe(8.0, 0.0, GRIP_UP)
	handle.remove_from_group("enemy")
	handle.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	owner.set_meta(Augments.HANDLES, [handle])
	aim = await _means(_view())
	_check("a handle high over its own machine is meant", aim.get("body") == handle, "%s" % aim)
	await _clear()


# What the player sees under the dot is what the hook takes, also where a small machine crosses the grip.
func _wheel() -> void:
	var tall := _tall(20.0)
	var grip := tall.global_position
	var eye := await _place()
	var aim := await _means(eye.direction_to(grip))
	_check("the dot on the grip means the grip", aim.get("body") == tall, "%s" % aim)
	var front := _foe(12.0)
	front.global_position = eye.lerp(grip, 0.75)
	aim = await _means(eye.direction_to(grip))
	_check("a small one before the grip is what the dot is on", aim.get("body") == front, "%s" % aim)
	front.global_position = eye.lerp(grip, 1.3)
	aim = await _means(eye.direction_to(grip))
	_check("one behind the grip is not", aim.get("body") == tall, "%s" % aim)
	front.global_position = eye.lerp(grip, 0.75) + Vector3.RIGHT * 3.0
	aim = await _means(eye.direction_to(grip))
	_check("one that has passed the grip gives it back", aim.get("body") == tall, "%s" % aim)
	await _place(14.0)
	for tick in 3:
		eye = _ball.ball_position() + EYE
		AimPose.point(_game.camera, eye, eye.direction_to(grip))
		await physics_frame
	_source.hold = {"harpoon_held": true}
	_source.press = {"harpoon_pressed": true}
	await physics_frame
	_source.press = {}
	_check("and the line bites there", _ball.kit.hooked and _ball.kit.anchor_body == tall, "%s" % _ball.kit.anchor_body)
	await _clear()
	tall = _tall(20.0)
	eye = await _place()
	var beside := _foe(20.0, 3.5, GRIP_UP)
	aim = await _means(eye.direction_to(beside.global_position))
	_check("a small one beside the grip, under the dot, is meant", aim.get("body") == beside, "%s" % aim)
	await _clear()
	tall = _tall(AHEAD[12])
	tall.collision_layer |= Augments.GRAPPLE_HANDLE_MASK
	tall.set_meta(Augments.HANDLES, [tall])
	aim = await _means(_view())
	_check("a machine that lists itself as its handle is caught the same", aim.get("body") == tall and aim.point.distance_to(tall.global_position) < 0.1, "%s" % aim)
	await _clear()


func _hidden() -> void:
	var flyer := _foe(10.0, 0.0, 13.0)
	_wall(Vector3(20, 5, 1), 14.0)
	await physics_frame
	var look := (await _place()).direction_to(_on_shelf(13.5, 0.0, 2.0))
	var aim := await _means(look)
	_check("a flyer above the wall leaves the climb alone", aim.get("body") != flyer and aim.state == Augments.AIM_REACH, "%s" % aim)
	await _clear()
	var tall := _tall(18.0)
	_wall(Vector3(20, 5, 1), 12.0)
	await physics_frame
	look = (await _place()).direction_to(_on_shelf(11.5, 0.0, 0.3))
	aim = await _means(look)
	_check("only what is seen of a tall machine counts", _ball.ball_position().distance_to(tall.global_position) < 30.0 \
			and aim.get("body") != tall, "%s" % aim)
	await _clear()

extends SceneTree

const AimPose := preload("res://tools/support/aim_pose.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")

# Who looks roughly at an enemy while rolling hooks it, and who aims at a post still swings.
# Real presses from a rolling ball on the Spillway's flat shelf, the eye where the chase camera
# rides. Prints a table: hooks per speed, distance and degrees beside the enemy.

const SHELF := Vector3(-45.0, 15.0, 6.0)
const EYE := Vector3(0.0, 3.5, 12.0)
const BOOST_SPEED := 34.0
const DISTANCES := [12.0, 25.0, 40.0]
const DEGREES := [0.0, 5.0, 10.0, 15.0, 19.0]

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


func _foe(ahead: float, side := 0.0) -> Node3D:
	var foe: Node3D = _game.ctx.spawner.spawn_enemy("chaser", _on_shelf(ahead, side, 1.5))
	foe.live = Callable(self, "_still")
	_props.append(foe)
	return foe


# Scenery. A post is marked as a hook point the way the parks mark theirs.
func _box(size: Vector3, ahead: float, side := 0.0, post := false) -> StaticBody3D:
	var mount := Node3D.new()
	if post:
		mount.set_meta("anchor_posts", 1)
	root.add_child(mount)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	mount.add_child(body)
	body.global_position = _on_shelf(ahead, side, size.y * 0.5)
	_props.append(mount)
	return body


func _clear() -> void:
	for prop in _props:
		if is_instance_valid(prop):
			prop.free()
	_props.clear()
	await physics_frame


# Rolls at the given speed with the view "beside" degrees off the mark, presses once, and
# answers with what the line bit: a body, the point on scenery, or null.
func _press(mark: Vector3, beside: float, speed: float):
	_source.hold = {}
	_source.press = {"harpoon_released": true}
	_ball.release_grapple()
	_ball.reset_to(_on_shelf(0, 0, 1.05), Vector3(0, 0, -speed))
	_ball.kit.rewind_left = 0.0
	_ball.chain.reset()
	for tick in 5:
		var eye: Vector3 = _ball.ball_position() + EYE
		AimPose.point(_game.camera, eye, eye.direction_to(mark).rotated(Vector3.UP, deg_to_rad(beside)))
		await physics_frame
		_source.press = {}
	_source.hold = {"harpoon_held": true, "move": Vector2(0, 1)}
	_source.press = {"harpoon_pressed": true}
	await physics_frame
	_source.press = {}
	if not _ball.kit.hooked:
		return null
	return _ball.kit.anchor_body if _ball.kit.on_body else _ball.kit.anchor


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
	await _rough_looks()
	await _corners()
	await _swings()
	await _choice()
	await _too_far()
	print("harpoon_rough_look_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_game.free()
	quit(1 if _failures > 0 else 0)


func _rough_looks() -> void:
	for speed: float in [_game.tuning.tier_cruise(), BOOST_SPEED]:
		var hooked := 0
		var tries := 0
		print("%.0f m/s | ahead m | hooks of 2 at %s degrees" % [speed, DEGREES])
		for ahead: float in DISTANCES:
			var foe := _foe(ahead)
			var row := []
			for beside: float in DEGREES:
				var hits := 0
				for turn: float in [-beside, beside]:
					var bit = await _press(foe.global_position, turn, speed)
					hits += int(bit is Node and bit == foe)
				row.append(hits)
				hooked += hits
				tries += 2
			print("%.0f m/s | %.0f | %s" % [speed, ahead, row])
			await _clear()
		_check("a rough look hooks the enemy", hooked >= tries * 0.8, "%d of %d at %.0f m/s" % [hooked, tries, speed])


func _corners() -> void:
	var speed: float = _game.tuning.tier_cruise()
	var foe := _foe(25.0)
	for side in [-1.0, 1.0]:
		var pillar := _box(Vector3(2, 10, 2), 18.0, side * 0.7)
		var bit = await _press(foe.global_position, side * 4.0, speed)
		_check("a pillar edge does not cost the hook", bit is Node and bit == foe, "pillar on side %d: %s" % [side, bit])
		pillar.free()
	_box(Vector3(30, 20, 1), 18.0)
	var behind = await _press(foe.global_position, 0.0, speed)
	_check("a wall in between does", behind == null or behind is Vector3, "behind a wall: %s" % behind)
	await _clear()


func _swings() -> void:
	var speed: float = _game.tuning.tier_cruise()
	var swung := 0
	for ahead: float in [14.0, 18.0, 22.0, 26.0, 30.0]:
		var post := _box(Vector3(1, 14, 1), ahead, 0.0, true)
		_foe(ahead, (ahead + EYE.z) * tan(deg_to_rad(16.0)))
		var at := post.global_position
		var bit = await _press(at, 0.0, speed)
		swung += int(bit is Vector3 and Vector2(bit.x - at.x, bit.z - at.z).length() < 1.5)
		await _clear()
	_check("an aimed swing goes to the post", swung >= 4, "%d of 5 with an enemy 16 degrees beside" % swung)
	var warden: Node3D = _game.ctx.spawner.spawn_enemy("warden", _on_shelf(25.0, 0.0, 1.5))
	if warden != null:
		warden.live = Callable(self, "_still")
		_props.append(warden)
	var before := _box(Vector3(1, 14, 1), 15.0, 0.0, true)
	var held = await _press(before.global_position, 0.0, speed)
	_check("a post in front of a Warden wins", warden != null and held is Vector3 \
		and Vector2(held.x - before.global_position.x, held.z - before.global_position.z).length() < 1.5, "%s" % held)
	before.free()
	var leg := _box(Vector3(1, 14, 1), 15.0)
	held = await _press(leg.global_position, 0.0, speed)
	_check("a leg in front of a Warden does not", held is Node and held == warden, "%s" % held)
	leg.free()
	await _clear()
	var foe := _foe(20.0, 9.0)
	_box(Vector3(40, 20, 1), 30.0)
	var bite = await _press(_on_shelf(30.0, 0.0, 4.0), 0.0, speed)
	_check("a bare wall never beats an enemy", bite is Node and bite == foe, "wall under the aim: %s" % bite)
	await _clear()


func _choice() -> void:
	var cruise: float = _game.tuning.tier_cruise()
	var near := _foe(14.0, -4.0)
	var far := _foe(38.0, 4.0)
	var bit = await _press(_on_shelf(38.0, 0.0, 1.5), 0.0, cruise)
	_check("the near enemy beats a far one closer to the aim", bit is Node and bit == near, "%s" % bit)
	bit = await _press(far.global_position, 0.0, cruise)
	_check("the far enemy right under the dot is meant", bit is Node and bit == far, "%s" % bit)
	await _clear()
	var pair: Array[Node3D] = [_foe(20.0, -3.0), _foe(20.0, 3.0)]
	_source.hold = {}
	_ball.release_grapple()
	_ball.reset_to(_on_shelf(0, 0, 1.05))
	await physics_frame
	var ball: Vector3 = _ball.ball_position()
	var mark := (pair[0].global_position + pair[1].global_position) * 0.5
	var changes := 0
	var last = null
	for tick in 60:
		var sway := deg_to_rad(0.6 if tick % 2 == 0 else -0.6)
		var aim: Dictionary = _game.aim_along(ball + EYE, (ball + EYE).direction_to(mark).rotated(Vector3.UP, sway))
		changes += int(last != null and aim.get("body") != last)
		last = aim.get("body")
	_check("the choice does not flicker between two", changes == 0 and last in pair, "%d changes in 60 ticks" % changes)
	await _clear()


func _too_far() -> void:
	var ball := Vector3(0, 180, 0)
	var eye := ball + EYE
	var reach: float = _ball.grapple_range()
	var foe := _foe(20.0)
	_ball.reset_to(ball)
	for row in [[1.2, true], [1.6, false]]:
		foe.global_position = ball + Vector3.FORWARD * reach * row[0]
		var aim: Dictionary = _game.aim_along(eye, eye.direction_to(foe.global_position))
		var beyond: Dictionary = aim.get("beyond", {})
		_check("a far enemy is named, not hooked", aim.state == Augments.AIM_NONE and (beyond.get("body") == foe) == row[1],
			"%.1f ropes away: %s" % [row[0], beyond])
	var changes := 0
	var was := true
	foe.global_position = ball + Vector3.FORWARD * (reach - 1.0)
	_game.aim_along(eye, Vector3.FORWARD)
	for tick in 60:
		foe.global_position = ball + Vector3.FORWARD * (reach + (0.8 if tick % 2 == 0 else -0.8))
		var near: bool = _game.aim_along(eye, Vector3.FORWARD).state == Augments.AIM_BODY
		changes += int(near != was)
		was = near
	_check("the mark does not flip at the end of the rope", changes == 0 and was, "%d changes in 60 ticks" % changes)
	await _clear()
	for row in [[Vector3(1, 14, 1), true], [Vector3(1, 14, 1), false], [Vector3(60, 60, 1), false]]:
		var scenery := _box(row[0], 20.0, 0.0, row[1])
		scenery.global_position = ball + Vector3.FORWARD * reach * 1.2
		await physics_frame
		await physics_frame
		var aim: Dictionary = _game.aim_along(eye, eye.direction_to(scenery.global_position))
		_check("a far post is named, a far leg and far rock are not", aim.state == Augments.AIM_NONE and aim.has("beyond") == row[1],
			"%s: %s" % [row[0], aim])
		await _clear()

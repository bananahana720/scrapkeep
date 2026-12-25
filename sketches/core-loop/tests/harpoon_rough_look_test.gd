# smoke: fixed-fps=90 (one picture per tick: a press takes what the last picture showed, so a slow machine would decide)
extends SceneTree

const AimPose := preload("res://tools/support/aim_pose.gd")
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const Harpoon := preload("res://src/movement/harpoon.gd")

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
	T.new("harpoon_rough_look_test")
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
		var pillar := _box(Vector3(0.6, 10, 0.6), 18.0, side * 0.1)
		var bit = await _press(foe.global_position, side * 4.0, speed)
		_check("a thin pillar does not cost the hook", bit is Node and bit == foe, "pillar on side %d: %s" % [side, bit])
		pillar.free()
		pillar = _box(Vector3(2, 10, 0.6), 18.0, side * 0.7)
		bit = await _press(foe.global_position, 0.0, speed)
		_check("a wide pillar over half of the enemy does", not (bit is Node and bit == foe), "pillar on side %d: %s" % [side, bit])
		pillar.free()
	_box(Vector3(30, 20, 1), 18.0)
	var behind = await _press(foe.global_position, 0.0, speed)
	_check("a wall in between does", behind == null or behind is Vector3, "behind a wall: %s" % behind)
	await _clear()
	foe = _foe(25.0)
	for i in 45:
		await physics_frame
	var rock := _box(Vector3(12, 10, 1), 22.0)
	rock.global_position.y = foe.global_position.y + 0.25 - 5.0
	var peeking = await _press(foe.global_position, 0.0, speed)
	_check("an enemy that only peeks over a rock is not hooked through it", peeking == null or peeking is Vector3, "%s" % peeking)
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
	var post := _box(Vector3(1, 14, 1), 28.0, 0.0, true)
	var beside := _foe(12.0, 24.0 * tan(deg_to_rad(11.0)))
	var swing = await _press(_on_shelf(28.0, 0.0, 0.7), 0.0, speed)
	_check("a post under the dot beats a nearer enemy beside it", _at_post(swing, post), "%s" % swing)
	beside.free()
	var cover := _foe(12.0)
	var covering = await _press(cover.global_position, 0.0, speed)
	_check("an enemy that covers the dot beats the post behind it", covering is Node and covering == cover, "%s" % covering)
	await _clear()
	post = _box(Vector3(1, 14, 1), 20.0, 0.0, true)
	beside = _foe(20.0, 32.0 * tan(deg_to_rad(18.0)))
	swing = await _press(_on_shelf(20.0, 0.0, 0.7), -3.0, speed)
	_check("a near miss of a post still swings", _at_post(swing, post), "%s" % swing)
	beside.free()
	var tie := _foe(20.0, 32.0 * tan(deg_to_rad(6.5)))
	swing = await _press(_on_shelf(20.0, 0.0, 0.7), -3.0, speed)
	_check("an enemy as near to the dot as the post wins", swing is Node and swing == tie, "%s" % swing)
	_ball.release_grapple()
	_ball.reset_to(_on_shelf(0, 0, 1.05))
	await physics_frame
	var ball: Vector3 = _ball.ball_position()
	var edge := _on_shelf(20.0, -0.5, 0.7)
	var changes := 0
	var last := ""
	for tick in 60:
		var sway := deg_to_rad(0.4 if tick % 2 == 0 else -0.4)
		var aim: Dictionary = _game.aim_along(ball + EYE, (ball + EYE).direction_to(edge).rotated(Vector3.UP, sway))
		var now := "enemy" if aim.has("body") else "post"
		changes += int(last != "" and now != last)
		last = now
	_check("the choice does not flicker at a post's edge", changes <= 1, "%d changes in 60 ticks, then the %s" % [changes, last])
	await _clear()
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


func _at_post(bit, post: Node3D) -> bool:
	return bit is Vector3 and Vector2(bit.x - post.global_position.x, bit.z - post.global_position.z).length() < 1.5


func _choice() -> void:
	var cruise: float = _game.tuning.tier_cruise()
	var near := _foe(14.0, -4.0)
	var far := _foe(38.0, 4.0)
	var bit = await _press(_on_shelf(38.0, 0.0, 1.5), 0.0, cruise)
	_check("the near enemy beats a far one closer to the aim", bit is Node and bit == near, "%s" % bit)
	bit = await _press(far.global_position, 0.0, cruise)
	_check("the far enemy right under the dot is meant", bit is Node and bit == far, "%s" % bit)
	await _clear()
	far = _foe(40.0)
	near = _foe(10.0, 22.0 * tan(deg_to_rad(5.0)))
	bit = await _press(far.global_position, 0.0, cruise)
	_check("and it beats one ten metres away beside the dot", bit is Node and bit == far, "%s" % bit)
	await _clear()
	var pack: Array[Node3D] = []
	for i in 90:
		pack.append(_foe(26.0 + float(i / 10), -9.0 + 2.0 * float(i % 10)))
	var meant := _foe(20.0)
	_ball.release_grapple()
	_ball.reset_to(_on_shelf(0, 0, 1.05))
	await physics_frame
	var over: Vector3 = _ball.ball_position() + EYE
	var missed := 0
	for look in 32:
		var aim: Dictionary = _game.aim_along(over, over.direction_to(meant.global_position))
		missed += int(aim.get("body") != meant)
	_check("in a crowd the enemy under the dot is meant on every look", missed == 0, "%d of 32 looks took another" % missed)
	missed = 0
	for column in [0, 6, 1, 7, 2, 8, 3, 9]:
		for look in 2:
			var aim: Dictionary = _game.aim_along(over, over.direction_to(pack[column].global_position))
			missed += int(aim.get("body") != pack[column])
		_game.aim_along(over, Vector3.BACK)
	_check("a quick look into the crowd means the enemy under the dot at once", missed == 0, "%d of 16 looks took another" % missed)
	missed = 0
	for turn in 16:
		var column: int = [0, 7, 1, 8, 2, 9, 3, 6][turn % 8]
		var aim: Dictionary = _game.aim_along(over, over.direction_to(pack[column].global_position))
		missed += int(aim.get("body") != pack[column])
	_check("so does a jump from one side of the crowd to the other", missed == 0, "%d of 16 looks took another" % missed)
	missed = 0
	var covered := 0
	for step in 121:
		var look := over.direction_to(pack[5].global_position).rotated(Vector3.UP, deg_to_rad(12.0 - 0.2 * step))
		_game.aim_along(over, look)
		var body = _game.aim_along(over, look).get("body")
		var first := _first_along(pack + [meant], over, look, 0.0)
		if first != null:
			covered += 1
			missed += int(body != first and (body == null or _first_along([body], over, look, Harpoon.ENEMY_HOLD_DEG) == null))
	_check("the first one along the dot is meant all across the crowd", missed == 0 and covered > 60, "%d of %d looks took another" % [missed, covered])
	await _clear()
	var before := _foe(18.0)
	var behind := _foe(25.0, 1.6)
	_ball.reset_to(_on_shelf(0, 0, 1.05))
	await physics_frame
	over = _ball.ball_position() + EYE
	var rim := over.direction_to(before.global_position).rotated(Vector3.UP, -atan(0.8 / over.distance_to(before.global_position)))
	_check("the other one shows past the rim", _first_along([behind], over, rim, 0.0) == behind, "%s" % behind)
	for tremble: float in [0.1, 0.4]:
		var flips := 0
		var was = null
		for tick in 60:
			var body = _game.aim_along(over, rim.rotated(Vector3.UP, deg_to_rad(tremble if tick % 2 == 0 else -tremble))).get("body")
			flips += int(was != null and body != was)
			was = body
		_check("the choice does not flicker on the rim of the front one", flips <= 1, "%d changes in 60 looks at %.1f degrees" % [flips, tremble])
	await _clear()
	var left := _foe(20.0, -1.2)
	var right := _foe(20.0, 1.2)
	_ball.reset_to(_on_shelf(0, 0, 1.05))
	await physics_frame
	over = _ball.ball_position() + EYE
	_game.aim_along(over, over.direction_to(left.global_position))
	var inside := over.direction_to(right.global_position).rotated(Vector3.UP, deg_to_rad(1.0))
	_check("the enemy under the dot takes over at once from its neighbour", _game.aim_along(over, inside).get("body") == right,
		"%.1f degrees off the middle of the other" % rad_to_deg(inside.angle_to(over.direction_to(left.global_position))))
	await _clear()
	var owner := _foe(24.0)
	var beside := _foe(20.0, 3.0)
	var handle := _box(Vector3(1, 1, 1), 20.0, -9.0)
	handle.collision_layer = Augments.GRAPPLE_HANDLE_MASK
	owner.set_meta(Augments.HANDLES, [handle])
	_ball.release_grapple()
	_ball.reset_to(_on_shelf(0, 0, 1.05))
	await physics_frame
	var eye: Vector3 = _ball.ball_position() + EYE
	var toward: Vector3 = eye.direction_to(beside.global_position)
	var taken: Dictionary = _game.aim_along(eye, toward)
	_check("a handle beats the machine right under the dot", taken.get("body") == handle, "%s" % taken)
	handle.collision_layer = 0
	taken = _game.aim_along(eye, toward)
	_check("without the handle that machine is hooked", taken.get("body") == beside, "%s" % taken)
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
		var sway := deg_to_rad(0.4 if tick % 2 == 0 else -0.4)
		var aim: Dictionary = _game.aim_along(ball + EYE, (ball + EYE).direction_to(mark).rotated(Vector3.UP, sway))
		changes += int(last != null and aim.get("body") != last)
		last = aim.get("body")
	_check("the choice does not flicker between two", changes == 0 and last in pair, "%d changes in 60 ticks" % changes)
	await _clear()


# The body nearest to the eye that covers the look, or lies this close beside it.
func _first_along(bodies: Array, eye: Vector3, look: Vector3, beside_deg: float) -> Node3D:
	var first: Node3D = null
	for body: Node3D in bodies:
		var away := eye.distance_to(body.global_position)
		var off := look.angle_to(body.global_position - eye) - atan(maxf(body.get("radius"), 0.8) / away)
		if off <= deg_to_rad(beside_deg) and (first == null or away < eye.distance_to(first.global_position)):
			first = body
	return first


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
	for stretch: float in [1.0, Harpoon.HELD_REACH]:
		changes = 0
		for tick in 60:
			foe.global_position = ball + Vector3.FORWARD * (reach * stretch + (0.3 if tick % 2 == 0 else -0.3))
			var near: bool = _game.aim_along(eye, Vector3.FORWARD).state == Augments.AIM_BODY
			changes += int(near != was)
			was = near
		_check("a small sway never flips the mark back and forth", changes <= 1, "%d changes at %.1f m" % [changes, reach * stretch])
	await _clear()
	var pair: Array[Node3D] = [_foe(20.0), _foe(22.0)]
	for i in 2:
		pair[i].global_position = ball + Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(5.0 if i == 0 else -5.0)) * reach * 1.2
	changes = 0
	var named = null
	for tick in 60:
		var sway := deg_to_rad(0.4 if tick % 2 == 0 else -0.4)
		var aim: Dictionary = _game.aim_along(eye, Vector3.FORWARD.rotated(Vector3.UP, sway))
		var beyond = aim.get("beyond", {}).get("body")
		changes += int(named != null and beyond != named)
		named = beyond
	_check("the name of a far enemy does not flicker between two", changes == 0 and named in pair, "%d changes in 60 ticks" % changes)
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

# smoke: solo fixed-fps=60 timeout=300s
extends SceneTree

# Near the Flume's Warden his housing turns to glass by itself, further off the hole of the game opens round the ball. Where
# the lens crosses from one to the other, no part of the housing may jump in the picture. In a ride the housing never stands
# before the ball there: for that the lens would have to be further from the ball than it ever gets.
# PLANT --plant-long-arm -> [no part of the housing jumps]
# PLANT --plant-dead-lens -> [DID NOT RUN]
# PLANT --plant-far-line -> [the lens never gets so far from the ball]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const T := preload("res://tests/support/t.gd")
const LensFollows := preload("res://tests/support/lens_follows.gd")
const SPEED := 8.0
const ROUND := 1.2
const JUMP := 0.1
const EDGE := 0.75
# The lens is never as far from the ball as this; the search for a housing before the ball ends here.
const LONGEST := 22
const SPARE := 0.5
const PAST := 10.0
# No part of the housing reaches further out from his middle.
const WIDEST := 11.5

var t := T.new("flume_hand_over_test")
var game
var view
var pressure
var foot: Vector3
var eye := Eye.new()
var shapes := {}
var rows := []
var last := {}
var longest := 0.0
var kept := 0.0


# The last node to run in a picture, so it reads the housing as it is drawn.
class Eye extends Node:
	var look := Callable()

	func _init() -> void:
		process_priority = 4096

	func _process(_delta: float) -> void:
		if look.is_valid():
			look.call()


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		game.run.hp = game.run.max_hp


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
	await _frames(6)
	var w = game.flow.warden
	view = View.new()
	w.add_child(view)
	view.build(w)
	w.mount_driver.bind_pump(view)
	pressure = w.mount_driver.pressure
	foot = pressure.origin
	game.player.reset_to(foot + Vector3.BACK * PAST * 2.0 + Vector3.UP * 1.05)
	game.camera.snap(Vector3.FORWARD)
	game.flow.wake_warden()
	if T.plant_active("--plant-dead-lens"):
		game.camera.process_mode = Node.PROCESS_MODE_DISABLED
	if not await LensFollows.wait(self, game, Vector3.RIGHT):
		LensFollows.did_not_run(self, "flume_hand_over_test")
		return
	root.add_child(eye)
	eye.look = _picture
	if T.plant_active("--plant-long-arm"):
		game.camera.process_mode = Node.PROCESS_MODE_DISABLED
		for line: float in [View.HOUSING_NEAR, View.HOUSING_LEFT]:
			for spot: Array in _spots(line, 16.0, false).slice(0, 1):
				await _cross(line, spot)
	else:
		for speed: float in [8.0, 14.0, 20.0, 40.0]:
			if not await _ride(speed):
				LensFollows.did_not_run(self, "flume_hand_over_test")
				return
		for line: float in [View.HOUSING_NEAR, View.HOUSING_LEFT]:
			var least := _least_arm(8.0 if T.plant_active("--plant-far-line") else line)
			t.check("lens at %.0f m: the lens never gets so far from the ball that the housing could stand between" % line, longest + SPARE < least, "it gets %.1f m away, and from %.1f m on it could" % [longest, least])
	eye.look = Callable()
	game.free()
	eye.free()
	await physics_frame
	quit(t.verdict())


# The shortest way on the flat from the lens to a ball behind the housing.
func _least_arm(line: float) -> float:
	for step in range(8, LONGEST * 2):
		if not _spots(line, step * 0.5, false).is_empty():
			return step * 0.5
	return LONGEST


# Once round his foot, while the player keeps looking one way. The lens comes near and goes far again. False: it did not.
func _ride(speed: float) -> bool:
	var body: RigidBody3D = game.player.body()
	game.player.reset_to(foot + Vector3.BACK * PAST + Vector3.UP * 1.05)
	game.camera.snap(Vector3.FORWARD)
	var settle: int = Engine.physics_ticks_per_second
	var way := LensFollows.Way.new()
	for i in settle + ceili(TAU * PAST / speed * Engine.physics_ticks_per_second):
		if i == settle:
			rows.clear()
			last.clear()
			longest = kept
			way = LensFollows.Way.new()
		var now: Vector3 = game.player.shown_position()
		var out := (now - foot).slide(Vector3.UP).normalized()
		var goal := foot + out.rotated(Vector3.UP, speed * 0.25 / PAST) * PAST
		pressure.warning = 0.0
		body.linear_velocity = (goal - now).slide(Vector3.UP).normalized() * speed + Vector3.UP * body.linear_velocity.y
		await _frames(1)
		way.step(game.camera.cam.global_position, game.player.shown_position())
	kept = longest
	print("RIDE %.0f m/s: %.0f m rolled, the lens went %.0f m and was at most %.1f m from the ball" % [speed, way.ball, way.lens, longest])
	if not way.followed():
		return false
	_judge("%.0f m/s" % speed)
	return true


func _judge(what: String) -> void:
	var turns := 0
	for i in range(1, rows.size()):
		if rows[i].own == rows[i - 1].own:
			continue
		turns += 1
		print("TURN %s: lens %.1f m off, %.1f m from the ball, now %s, before the ball: %s, jump %.2f (%s), next %.2f, both %d" % [what, rows[i].off, rows[i].arm, "his own" if rows[i].own else "the game's", rows[i].between, rows[i].most, rows[i].who, rows[mini(i + 1, rows.size() - 1)].most, rows[i].both])
		t.check(what + ": no part of the housing jumps", rows[i].most <= JUMP and rows[i].both == 0, "%.2f, %s" % [rows[i].most, rows[i].who])
	t.check(what + ": the glass changes hands", turns > 0)


# Where the lens can stand on the line with a part of the housing before the ball or a side of it.
func _spots(line: float, arm: float, all := true) -> Array:
	var found := []
	for a in 72:
		if not found.is_empty() and not all:
			break
		var out := Vector3.RIGHT.rotated(Vector3.UP, a * TAU / 72.0)
		for up: float in [2.5, 4.0, 6.0, 8.0]:
			for b in 36:
				var lens := foot + out * line + Vector3.UP * up
				var ball := foot + out * line + Vector3.RIGHT.rotated(Vector3.UP, b * TAU / 36.0) * arm + Vector3.UP * 1.05
				if (ball - foot).slide(Vector3.UP).length() > 9.3 and _passes(lens, ball) and _between(lens, ball) != "":
					found.append([out, lens, ball])
	return found


func _cross(line: float, spot: Array) -> void:
	var cam: Camera3D = game.camera.cam
	rows.clear()
	last.clear()
	var steps := ceili(ROUND * 2.0 / SPEED * Engine.physics_ticks_per_second)
	var settle := 40
	for i in settle + steps * 2 + settle:
		var share := clampf(float(i - settle) / steps, 0.0, 2.0)
		var off := ROUND * (absf(share - 1.0) * 2.0 - 1.0) * (1.0 if line == View.HOUSING_NEAR else -1.0)
		game.player.reset_to(spot[2] + spot[0] * off)
		cam.global_position = spot[1] + spot[0] * off
		cam.look_at(spot[2] + spot[0] * off)
		await _frames(1)
	_judge("line %.0f m" % line)


# What is drawn of each part: 0 is nothing. Under the hole round the ball the rest of a part stays solid.
func _picture() -> void:
	var lens: Vector3 = game.camera.cam.global_position
	var ball: Vector3 = game.player.shown_position()
	var now := {}
	var both := 0
	for part: MeshInstance3D in view.housing():
		if not part.is_visible_in_tree():
			continue
		var hole: bool = game.combat.view_cover.covers(part)
		both += int(hole and view.glass(part) > 0.0)
		var gone: bool = part.layers == 0 or part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or game.combat.near_lens.hides(part)
		now[part] = 0.0 if gone else 1.0 if hole else 1.0 - view.glass(part)
	var most := 0.0
	var who := ""
	for part in now:
		if last.has(part) and absf(now[part] - last[part]) > most:
			most = absf(now[part] - last[part])
			who = "%s %.2f to %.2f" % [part.name, last[part], now[part]]
	last = now
	var arm := (lens - ball).slide(Vector3.UP).length()
	longest = maxf(longest, arm)
	rows.append({"own": now.keys().any(func(part): return View.NearLens.left_to_itself(part)), "most": most, "who": who, "both": both, "arm": arm,
		"off": (lens - foot).slide(Vector3.UP).length(), "between": _between(lens, ball)})


func _passes(lens: Vector3, ball: Vector3) -> bool:
	var flat := Vector3(1, 0, 1)
	return Geometry3D.get_closest_point_to_segment(foot * flat, lens * flat, ball * flat).distance_to(foot * flat) < WIDEST


func _between(from: Vector3, to: Vector3) -> String:
	var side := from.direction_to(to).cross(Vector3.UP).normalized() * EDGE
	for at: Vector3 in [to, to + side, to - side, to + Vector3.UP * EDGE]:
		var part := _hit(from, at)
		if part != "":
			return part
	return ""


func _hit(from: Vector3, to: Vector3) -> String:
	for part: MeshInstance3D in view.housing():
		if not part.is_visible_in_tree():
			continue
		var into := part.global_transform.affine_inverse()
		if not part.get_aabb().intersects_segment(into * from, into * to):
			continue
		if not shapes.has(part):
			shapes[part] = part.mesh.generate_triangle_mesh()
		if shapes[part] != null and not shapes[part].intersect_segment(into * from, into * to).is_empty():
			return part.name
	return ""

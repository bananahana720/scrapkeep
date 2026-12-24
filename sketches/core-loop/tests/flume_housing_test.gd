# smoke: solo fixed-fps=60 timeout=900s
extends SceneTree

# The housing of the Flume's pump makes way for the ball and comes back without a blink: no part of the pump comes back in
# one picture, none turns round twice within half a second, and the ball is never behind solid housing for longer than the
# housing takes to go. In rides round the pump, with a player who looks round, with a ball at rest behind it, and with the
# lens on the border.
# PLANT --plant-building -> [nothing comes back in one picture]
# PLANT --plant-near -> [nothing turns round twice in 0.5 s]
# PLANT --plant-pops-back -> [nothing comes back in one picture]
# PLANT --plant-stays -> [the ball is not behind solid housing]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const Driver := preload("res://src/combat/warden_flume.gd")
const T := preload("res://tests/support/t.gd")
const LensFollows := preload("res://tests/support/lens_follows.gd")
const TEST := "flume_housing_test"
const RATES: Array[int] = [60, 90, 120]
# In this time a part comes back.
const BACK_S := 0.25
const SPARE := 0.02
const TWICE_S := 0.5
const HIDDEN_S := 0.12
const SOLID := 0.5
const HELD_S := 3.0
const MINUTE := 60.0

var t := T.new(TEST)
var game
var w
var view
var foot: Vector3
var hz := 60
var eye := Eye.new()
var shapes := {}
var clock := 0.0
var last := {}
var solid := {}
var turned := {}
var twice := ""
var popped := 0.0
var pop := ""
var turns := 0
var behind := 0.0
var longest := 0.0
var covered := 0.0


# The last node to run in a picture, so it reads the pump as it is drawn.
class Eye extends Node:
	var look := Callable()

	func _init() -> void:
		process_priority = 4096

	func _process(delta: float) -> void:
		if look.is_valid():
			look.call(delta)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		game.run.hp = game.run.max_hp


# A planted fault in the pump's own source, before the first pump is made.
func _break(old: String, new: String) -> bool:
	var script := View as GDScript
	if script.source_code.count(old) != 1:
		return false
	script.source_code = script.source_code.replace(old, new)
	return script.reload() == OK


func _run() -> void:
	for fault: Array in [["--plant-near", "const HOUSING_OUT := 2.0", "const HOUSING_OUT := -99.0"], ["--plant-near", "const HOUSING_BESIDE := 0.3", "const HOUSING_BESIDE := -99.0"],
			["--plant-near", "const HOUSING_AHEAD_S := 1.2", "const HOUSING_AHEAD_S := 0.0"], ["--plant-near", "	return _housing.keys().any(func(part: MeshInstance3D) -> bool: return _pipe", "	return false and _housing.keys().any(func(part: MeshInstance3D) -> bool: return _pipe"],
			["--plant-pops-back", "const COMES_S := 0.25", "const COMES_S := 0.001"], ["--plant-stays", "const HOUSING_GOES_S := 0.12", "const HOUSING_GOES_S := 3.0"]]:
		if T.plant_active(fault[0]) and not _break(fault[1], fault[2]):
			_did_not_run("there is nothing left to break for %s" % fault[0])
			return
	root.add_child(eye)
	var asked := Array(OS.get_cmdline_user_args()).filter(func(arg: String) -> bool: return arg.begins_with("--hz="))
	for rate in RATES:
		if not asked.is_empty() and "--hz=%d" % rate not in asked:
			continue
		hz = rate
		Engine.physics_ticks_per_second = hz
		await _start()
		for ride: Array in [[12.0, 8.0, 0.0], [10.0, 8.0, 0.0], [10.0, 14.0, 0.0], [10.0, 20.0, 0.0], [10.0, 40.0, 0.0], [10.0, 8.0, 1.2], [10.0, 14.0, -1.8]]:
			if not await _ride(ride[0], ride[1], ride[2]):
				_did_not_run("the lens does not follow the ball")
				return
		for heading: float in [0.0, 90.0, 200.0]:
			await _rests(deg_to_rad(heading))
		await _border()
		eye.look = Callable()
		game.free()
		await physics_frame
	eye.free()
	quit(t.verdict())


func _did_not_run(why: String) -> void:
	print("%s: DID NOT RUN, %s" % [TEST, why])
	quit(T.DID_NOT_RUN)


func _start() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(9)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	w = game.flow.warden
	if T.plant_active("--plant-building"):
		w.find_child("PumpSkirt", true, false).remove_meta(View.NearLens.OWN_RULE)
	await _frames(20)
	# The game builds the pump itself where it draws its Wardens. A second one would stand in the first.
	view = w.get_node_or_null("FlumePump")
	if view == null:
		view = View.new()
		w.add_child(view)
		view.build(w)
		w.mount_driver.bind_pump(view)
	foot = w.mount_driver.pressure.origin
	game.flow.wake_warden()
	await _frames(hz)


# Round the foot, for eight seconds or once and a half. `looks` is how fast the player turns the view meanwhile, in radians a second.
func _ride(radius: float, speed: float, looks: float) -> bool:
	var body: RigidBody3D = game.player.body()
	var case := "%d Hz, %.0f m round the pump at %.0f m/s%s" % [hz, radius, speed, ", looking round at %.1f" % looks if looks != 0.0 else ""]
	game.player.reset_to(foot + Vector3.BACK * radius + Vector3.UP * 1.05)
	game.camera.snap(Vector3.FORWARD)
	var way := LensFollows.Way.new()
	var settle := hz
	for i in settle + ceili(maxf(8.0, TAU * 1.5 * radius / speed) * hz):
		if i == settle:
			_begin()
			way = LensFollows.Way.new()
		var now: Vector3 = game.player.shown_position()
		var out := (now - foot).slide(Vector3.UP).normalized()
		var goal := foot + out.rotated(Vector3.UP, speed * 0.25 / radius) * radius
		w.mount_driver.pressure.warning = 0.0
		body.linear_velocity = (goal - now).slide(Vector3.UP).normalized() * speed + Vector3.UP * body.linear_velocity.y
		game.camera.yaw += looks / hz
		await _frames(1)
		way.step(game.camera.cam.global_position, game.player.shown_position())
	_judge(case)
	return way.followed()


# The ball lies right behind the foot, and the player looks at it from the other side.
func _rests(heading: float) -> void:
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, heading)
	for i in roundi((1.0 + HELD_S) * hz):
		if i % hz == 0 and i <= hz:
			game.camera.snap(ahead)
		if i == hz:
			_begin()
		game.player.reset_to(foot + ahead * (Driver.SKIRT + 1.1) + Vector3.UP * 1.05)
		w.mount_driver.pressure.warning = 0.0
		await _frames(1)
	_judge("%d Hz, at rest behind the foot, seen along %.0f" % [hz, rad_to_deg(heading)])
	t.check("%d Hz, at rest behind the foot, seen along %.0f: nothing flips" % [hz, rad_to_deg(heading)], turns <= 1, "%d turns of one part" % turns)


# The lens comes out of the housing and trembles right where the housing would come back.
func _border() -> void:
	var out := Vector3.RIGHT.rotated(Vector3.UP, 2.0)
	game.camera.process_mode = Node.PROCESS_MODE_DISABLED
	var border := 0.0
	while Driver.off_housing(out * border + Vector3.UP * 4.0) < View.HOUSING_OUT:
		border += 0.05
	for i in roundi((1.0 + HELD_S) * hz):
		if i == hz:
			_begin()
		game.player.reset_to(foot + out * (border + 7.0) + Vector3.UP * 1.05)
		var off := border + (0.3 * sin(i * TAU * 5.0 / hz) if i >= hz else -2.5)
		game.camera.cam.global_position = foot + out * off + Vector3.UP * 4.0
		game.camera.cam.look_at(game.player.shown_position())
		w.mount_driver.pressure.warning = 0.0
		await _frames(1)
	t.check("%d Hz, lens on the border for 3 s: the housing changes once at most" % hz, turns <= 1, "%d times" % turns)
	game.camera.process_mode = Node.PROCESS_MODE_INHERIT


func _begin() -> void:
	for d: Dictionary in [last, solid, turned]:
		d.clear()
	clock = 0.0
	twice = ""
	popped = 0.0
	pop = ""
	turns = 0
	behind = 0.0
	longest = 0.0
	covered = 0.0
	eye.look = _look


func _judge(case: String) -> void:
	eye.look = Callable()
	print("RIDE %s: ball behind solid housing for %.2f s at the longest, %.0f %% of it at most; %d turns of one part at most, %.0f a minute" % [case, longest, covered * 100.0, turns, turns * MINUTE / maxf(clock, 0.001)])
	t.check(case + ": nothing comes back in one picture", pop == "", pop)
	t.check(case + ": nothing turns round twice in 0.5 s", twice == "", twice)
	t.check(case + ": the ball is not behind solid housing", longest <= HIDDEN_S + SPARE, "%.2f s" % longest)


# How much of a part is drawn. Under the hole round the ball the rest of a part stays.
func _share(part: MeshInstance3D) -> float:
	if part.layers == 0 or part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or game.combat.near_lens.hides(part):
		return 0.0
	return 1.0 if game.combat.view_cover.covers(part) else 1.0 - view.glass(part)


func _look(delta: float) -> void:
	clock += delta
	var many := {}
	for part: MeshInstance3D in _parts():
		if not part.is_visible_in_tree():
			last.erase(part)
			continue
		var now := _share(part)
		# The pump moves by ticks, so a picture shows whole ticks of the way back, however short it is itself.
		var due := ceilf(delta * hz - 0.001) / hz
		if last.has(part) and now - last[part] > due / BACK_S + SPARE and now - last[part] > popped:
			popped = now - last[part]
			pop = "%s from %.2f to %.2f" % [part.name, last[part], now]
		last[part] = now
		if not view.housing().has(part):
			continue
		var is_solid: bool = now > 0.6 if not solid.get(part, true) else now >= 0.4
		if solid.has(part) and is_solid != solid[part]:
			if turned.has(part) and clock - turned[part][0] < TWICE_S and twice == "":
				twice = "%s after %.2f s" % [part.name, clock - turned[part][0]]
			turned[part] = [clock, turned.get(part, [0.0, 0])[1] + 1]
			turns = maxi(turns, turned[part][1])
		solid[part] = is_solid
	var hides := _hidden_share()
	covered = maxf(covered, hides)
	behind = behind + delta if hides > 0.0 else 0.0
	longest = maxf(longest, behind)


# The wheel, the arm, the horns and the housing. The dark in a horn's mouth goes with its lid.
func _parts() -> Array:
	return view.find_children("*", "MeshInstance3D", true, false).filter(func(part: Node) -> bool: return view.housing().has(part) or part.name in ["Handle", "Hanger", "Arm", "ArmExt", "Horn", "Boom"])


# How much of the ball's round picture lies behind housing that is still solid. The hole of the game counts as open.
func _hidden_share() -> float:
	var lens: Vector3 = game.camera.cam.global_position
	var ball: Vector3 = game.player.shown_position()
	var seen := Basis.looking_at(ball - lens)
	var hit := 0
	var all := 0
	for x in range(-2, 3):
		for y in range(-2, 3):
			var spot := Vector2(x, y) / 2.0
			if spot.length() > 1.0:
				continue
			all += 1
			hit += int(_solid_between(lens, ball + (seen.x * spot.x + seen.y * spot.y) * 0.7))
	return float(hit) / all


func _solid_between(from: Vector3, to: Vector3) -> bool:
	for part: MeshInstance3D in view.housing():
		if not part.is_visible_in_tree() or _share(part) <= SOLID or game.combat.view_cover.covers(part):
			continue
		var into := part.global_transform.affine_inverse()
		if not part.get_aabb().intersects_segment(into * from, into * to):
			continue
		if not shapes.has(part.mesh):
			shapes[part.mesh] = part.mesh.generate_triangle_mesh()
		if shapes[part.mesh] != null and not shapes[part.mesh].intersect_segment(into * from, into * to).is_empty():
			return true
	return false

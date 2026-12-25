extends SceneTree
# smoke: solo fixed-fps=60 timeout=900s
# PLANT --plant-solid -> [stage 5, 60 Hz, 18 m/s: nothing of him is drawn at the lens]
# PLANT --plant-blink -> [stage 5, 60 Hz, 18 m/s: he goes evenly]

# The ball rolls straight through a beaten Warden, behind it the chase camera. In the parks where his whole body stays,
# no picture has any of him right at the lens or between the lens and the ball, he goes in even steps, his shadow
# stays. Measured on the points of his real, posed mesh.
# `--rate=60|90|120`, `--stage=5` for one park.
# Evidence limit: the Warden is made to give out. No picture is drawn here.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

const AT_LENS_M := 1.5
const BESIDE_M := 0.8
const FROM_M := 34.0
const FALLS_S := 1.6
const ROLLS_S := 2.6
const INSIDE_M := 3.0
# So many points of each surface are enough on a body this size.
const POINTS := 400
const SPEEDS := [18.0, 34.0]
# Whole to gone in no less than this.
const QUICKEST_S := 0.12
const ROLLED_S := 0.4

var t := T.new("wreck_lens_test")
var game
var body: Node3D
var hz := 60
var eye := Eye.new()
var seen := {}
var _learnt := []


class Eye extends Node:
	var look := Callable()

	func _init() -> void:
		process_priority = 4096

	func _process(delta: float) -> void:
		if look.is_valid():
			look.call(delta)


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var stages := [3, 4, 5, 6]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--stage="):
			stages = [int(arg.trim_prefix("--stage="))]
	Engine.physics_ticks_per_second = hz
	root.add_child(eye)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	game.run.set_max_hp(100000.0)
	for stage: int in stages:
		for speed: float in SPEEDS:
			await _roll(stage, speed)
	eye.look = Callable()
	game.free()
	eye.free()
	quit(t.verdict())


func _roll(stage: int, speed: float) -> void:
	var label := "stage %d, %d Hz, %.0f m/s: " % [stage, hz, speed]
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 6000:
		if game.ctx.terrain.rows_ready(stage) and game.ctx.terrain.is_ready(stage) and game.flow.state_name() == "stage":
			break
		await physics_frame
	game.flow.wake_warden()
	await _pass(1.0)
	var warden = game.flow.warden
	body = warden.get_node_or_null("HeroWarden") as Node3D if is_instance_valid(warden) else null
	if not t.check(label + "he wears his body", body != null):
		return
	var way: Vector3 = (warden.global_position - game.player.ball_position()).slide(Vector3.UP).normalized()
	var off: Vector3 = warden.global_position - way * 55.0
	game.player.reset_to(game.ctx.terrain.drop_point(off.x, off.z, 1.2), Vector3.ZERO)
	game.camera.snap(way, 0.0)
	warden.give_out()
	await _pass(FALLS_S)
	if not t.check(label + "his body stays", is_instance_valid(body)):
		return
	_learn()
	var shadows := _shadows()
	var middle := Vector3.ZERO
	var points := _points()
	for row in points:
		middle += row.at / points.size()
	# Level with the ground he lies on: a pit wall on the line would drop the ball in one step.
	middle.y = game.ctx.terrain.drop_point(middle.x, middle.z, game.player.tuning.RADIUS + 0.02).y
	var from := middle - way * FROM_M
	game.player.reset_to(from, way * speed)
	game.camera.snap(way, 0.0)
	await physics_frame
	seen = {"pictures": 0, "in_him": 0, "at_lens": 0, "hides": 0, "leap": 0.0, "share": -1.0, "ball": from, "rolled": ROLLED_S, "shadow": shadows}
	eye.look = _look
	for i in roundi(ROLLS_S * hz):
		await physics_frame
		if not is_instance_valid(body):
			break
		# A straight line, whatever stands in the way.
		game.player.reset_to(from + way * speed * (i + 1) / hz, way * speed)
	eye.look = Callable()
	print("LENS %s%s" % [label, seen])
	t.check(label + "the lens does go through him", seen.in_him >= 3, "%d of %d pictures" % [seen.in_him, seen.pictures])
	t.check(label + "nothing of him is drawn at the lens", seen.at_lens == 0, "%d pictures" % seen.at_lens)
	t.check(label + "nothing of him hides the ball", seen.hides == 0, "%d pictures" % seen.hides)
	t.check(label + "he goes evenly", seen.leap <= 1.0 / QUICKEST_S, "%.1f of him a second" % seen.leap)
	t.check(label + "every part that threw a shadow still does", seen.shadow == shadows, "%d of %d parts" % [seen.shadow, shadows])


func _look(delta: float) -> void:
	if not is_instance_valid(body):
		return
	var cam: Camera3D = game.camera.cam
	var lens := cam.global_position
	var ball: Vector3 = game.player.shown_position()
	var back := (lens - ball).normalized()
	if T.plant_active("--plant-solid"):
		for row in _learnt:
			row.part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			row.part.layers = 1
	var share := _share()
	if T.plant_active("--plant-blink"):
		share = roundf(share)
	seen.pictures += 1
	# Off the park's edge the game puts the ball back somewhere else. A ball that comes from there did not roll up to him.
	seen.rolled = seen.rolled + delta if ball.distance_to(seen.ball) < 3.0 * SPEEDS.back() * delta else 0.0
	seen.ball = ball
	if seen.rolled < ROLLED_S:
		seen.share = -1.0
		return
	if seen.share >= 0.0:
		seen.leap = maxf(seen.leap, absf(share - seen.share) / delta)
	seen.share = share
	seen.shadow = mini(seen.shadow, _shadows())
	var inside := false
	var at_lens := false
	var hides := false
	for row in _points():
		var near := lens.distance_to(row.at)
		inside = inside or near < INSIDE_M
		if share <= 0.0 and not row.drawn:
			continue
		at_lens = at_lens or near < AT_LENS_M
		var on := Geometry3D.get_closest_point_to_segment(row.at, ball + back * game.player.tuning.RADIUS, lens)
		hides = hides or on.distance_to(row.at) < BESIDE_M
	seen.in_him += int(inside)
	seen.at_lens += int(at_lens)
	seen.hides += int(hides)
	if hides and "--print" in OS.get_cmdline_user_args():
		print("HIDES picture %d share %.2f ball %s lens %s" % [seen.pictures, share, ball, lens])


# How much of him is drawn: 1 as he was, 0 when nothing but his shadow is left.
func _share() -> float:
	var most := 0.0
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if not _drawn(part):
			continue
		var paint: Material = part.get_active_material(0)
		if paint != null and paint.next_pass is StandardMaterial3D and paint.next_pass.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
			paint = paint.next_pass
		most = maxf(most, paint.albedo_color.a if paint is StandardMaterial3D and paint.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA else 1.0)
	return most


static func _drawn(part: MeshInstance3D) -> bool:
	return part.is_visible_in_tree() and part.layers != 0 and part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _shadows() -> int:
	return _learnt.filter(func(row: Dictionary) -> bool: return is_instance_valid(row.part) and row.part.is_visible_in_tree() \
		and row.part.layers != 0 and row.part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF).size()


# Some points of each part, each with the bone that carries it.
func _learn() -> void:
	_learnt.clear()
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		var held := []
		for i in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(i)
			var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: Variant = arrays[Mesh.ARRAY_BONES]
			var each: int = bones.size() / at.size() if bones != null and part.skin != null else 0
			for v in range(0, at.size(), maxi(1, at.size() / POINTS)):
				var best := -1
				for k in each:
					if best < 0 or arrays[Mesh.ARRAY_WEIGHTS][v * each + k] > arrays[Mesh.ARRAY_WEIGHTS][v * each + best]:
						best = k
				held.append([at[v], bones[v * each + best] if best >= 0 else -1])
		_learnt.append({"part": part, "held": held})


func _points() -> Array:
	var out := []
	for row in _learnt:
		if not is_instance_valid(row.part) or not row.part.is_visible_in_tree():
			continue
		var part: MeshInstance3D = row.part
		var drawn := _drawn(part)
		var skeleton := part.get_node_or_null(part.skeleton) as Skeleton3D if part.skin != null else null
		var binds := {}
		for held in row.held:
			var bind: int = held[1] if skeleton != null else -1
			if not binds.has(bind):
				binds[bind] = part.global_transform
				if bind >= 0:
					var bone := part.skin.get_bind_bone(bind)
					bone = bone if bone >= 0 else skeleton.find_bone(part.skin.get_bind_name(bind))
					binds[bind] = skeleton.global_transform * skeleton.get_bone_global_pose(bone) * part.skin.get_bind_pose(bind)
			out.append({"at": binds[bind] * held[0], "drawn": drawn})
	return out


func _pass(seconds: float) -> void:
	for i in roundi(seconds * hz):
		await physics_frame

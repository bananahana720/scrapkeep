# smoke: timeout=240s fixed-fps=60 (the real Pit, the real ball and the game's own camera, headless)
extends SceneTree

# Nothing the hoist shows as an answer may hide the ball or fill the view. The ball flies over the bar of each gate in the
# middle and to both sides, close over it and higher, with the lamp at rest and turned and the arrow out. On every
# frame no lit part may cross the line from the lens to the ball or to its rim. What a lens can still come near to
# anywhere else is painted to open round the ball and never drawn close up.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Rig := preload("res://src/combat/pit_hoist_rig.gd")

const LIT := "pit_hoist_lit_cream"
const BESIDE := [-7.0, 0.0, 7.0]
# The middle of the ball over the top of the bar.
const OVER := [1.3, 3.5]
const ANSWERS := [Hoist.NOTHING, Hoist.WEAK, Hoist.COUNTED]
const FROM := 26.0
const PAST := 14.0
const SPEED := 30.0
const RISE := 5.0
const RIM := 0.9
const LENS_CLEAR_LEAST := 3.0

var t := T.new("pit_lens_test")
var game
var player
var rig
var fall := 0.0
var parts: Array[MeshInstance3D] = []


func _initialize() -> void:
	seed(1)
	StageLocks.active = false
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.ctx.calm = true
	game.flow.force_warden = true
	player = game.player
	player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for i in 2000:
		await physics_frame
		if i > 40 and game.ctx.terrain.is_ready(3):
			break
	game.run.set_max_hp(99999.0)
	var warden = game.flow.warden
	rig = warden.mount_driver.pit.rig if is_instance_valid(warden) and warden.mount_driver != null else null
	if t.check("the Pit stands its hoist", rig != null):
		for part: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
			if _paint_of(part) != null and _paint_of(part).resource_name == LIT:
				parts.append(part)
		_paints()
		var hoist: Rig = rig
		var _laid := t.check("the game lays the glass on the cage's plate", hoist.plate.has_node("PostFade"))
		await _weigh()
		for skip in rig.skips.size():
			await _flights(skip)
		await _near_lamp()
		await _hook()
	quit(t.verdict())


func _paint_of(part: MeshInstance3D) -> Material:
	return part.get_active_material(0) if part.mesh != null and part.mesh.get_surface_count() > 0 else null


func _paints() -> void:
	var bare := []
	for part in parts:
		var paint := _paint_of(part)
		# The hook's sign turns to the lens, so it cannot open. It is asked by itself.
		if paint is BaseMaterial3D and paint.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			continue
		if not paint is ShaderMaterial or float(paint.get_shader_parameter("clear_m")) < LENS_CLEAR_LEAST:
			bare.append(str(rig.get_path_to(part)))
	t.check("every lit part opens round the ball and is never drawn close to the lens", bare.is_empty() and parts.size() > 20,
		"%d of %d parts do not: %s" % [bare.size(), parts.size(), bare.slice(0, 4)])


# How fast the ball itself falls, so that a throw peaks where it should.
func _weigh() -> void:
	player.source.hold = {}
	player.reset_to(rig.global_position + rig.bearings[0] * Rig.FLARE_FROM + Vector3.UP * Rig.FLARE_FROM)
	for i in 4:
		await physics_frame
	var before: float = player.body().linear_velocity.y
	for i in 12:
		await physics_frame
	fall = (before - player.body().linear_velocity.y) * Engine.physics_ticks_per_second / 12.0
	print("LENS the ball falls at %.1f m/s2" % fall)


func _flights(skip: int) -> void:
	var out: Vector3 = rig.bearings[skip]
	var side := out.cross(Vector3.UP)
	var top: float = rig.global_position.y + rig.bail_top(out, 0.0).y + 0.55
	var hidden := []
	var least := INF
	var frames := 0
	for said: String in ANSWERS:
		for beside: float in BESIDE:
			for over: float in OVER:
				# Up and over: the highest point of the throw is right over the bar.
				var from: Vector3 = rig.global_position + out * (Rig.BAIL_R + FROM) + side * beside
				var seconds := FROM / SPEED
				from.y = top + over - 0.5 * fall * seconds * seconds
				from.y = maxf(from.y, rig.ground.height(from.x, from.z) + 1.5)
				player.source.hold = {}
				player.reset_to(from, -out * SPEED + Vector3.UP * fall * seconds)
				game.camera.snap(-out)
				rig.answer(skip, said, 0.4 if said == Hoist.WEAK else 1.0)
				var clears := false
				for i in 200:
					await process_frame
					var ball: Vector3 = player.shown_position()
					var along: float = (ball - rig.global_position).dot(out) - Rig.BAIL_R
					if along < -PAST:
						break
					if absf(along) < 1.0:
						clears = ball.y > top + 0.8
					var eye: Vector3 = root.get_camera_3d().global_position
					frames += 1
					for part in _in_the_way(eye, ball):
						hidden.append("%s, %+.0f m beside, %.1f over, %.1f m before the bar: %s" % [said, beside, over, along, part])
					least = minf(least, _nearest(eye))
				if not clears:
					hidden.append("%s %+.0f %.1f did not pass over the bar" % [said, beside, over])
	t.check("gate %d: no answer stands between the lens and a ball over the bar" % skip, hidden.is_empty() and frames > 300,
		"%d of %d frames: %s" % [hidden.size(), frames, "; ".join(PackedStringArray(hidden.slice(0, 5)))])
	print("LENS gate %d: the lens came within %.1f m of a lit part, %d frames" % [skip, least, frames])


# The visible lit parts that cross the line from the lens to the ball's middle or to its rim, on the lens's side of it.
func _in_the_way(eye: Vector3, ball: Vector3) -> Array:
	var look := (ball - eye).normalized()
	var right := look.cross(Vector3.UP).normalized()
	var up := right.cross(look)
	var found := []
	for part in parts:
		if not part.is_visible_in_tree():
			continue
		var into := part.global_transform.affine_inverse()
		var skin: TriangleMesh = part.mesh.generate_triangle_mesh()
		for to: Vector3 in [ball, ball + right * RIM, ball - right * RIM, ball + up * RIM, ball - up * RIM]:
			if skin != null and not skin.intersect_segment(into * eye, into * to).is_empty():
				found.append(str(rig.get_path_to(part)))
				break
	return found


func _nearest(eye: Vector3) -> float:
	var least := INF
	for part in parts:
		if part.is_visible_in_tree():
			least = minf(least, maxf(0.0, part.global_position.distance_to(eye) - 1.5))
	return least


# A lens that rides along the limit does not make the lamp flicker, and the ground still tells the pass without it.
func _near_lamp() -> void:
	if not t.check("the answers make way for the lens", rig.has_method("keep_clear")):
		return
	rig.answer(0, Hoist.COUNTED, 1.0)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	var lamp: MeshInstance3D = parts.filter(func(part): return str(rig.get_path_to(part)).begins_with("Skip0/Gantry/Lamp"))[0]
	var at: Vector3 = lamp.get_parent().global_position
	var seen := []
	for off: float in [7.0, 4.6, 4.4, 5.4, 4.6, 5.6, 4.6]:
		rig.keep_clear(at + Vector3.UP * off, at + Vector3.DOWN * 9.0)
		seen.append(lamp.is_visible_in_tree())
	t.eq("the lamp goes at 4.5 m from the lens and comes back at 5.5 m", seen, [true, true, false, false, false, true, true])
	rig.keep_clear(at + Vector3.UP, at + Vector3.DOWN * 9.0)
	var still := parts.filter(func(part): return part.is_visible_in_tree() and part.get_parent().name == "Answer").size()
	t.check("while it is gone the light on the ground still tells the pass", not lamp.is_visible_in_tree() and still >= 5, "%d other lit shapes" % still)


# The sign over the raised machine, with the lens over the middle and the ball beyond the sign, in one line.
func _hook() -> void:
	var out: Vector3 = rig.bearings[0]
	var hidden := 0
	var nearest := INF
	var ball: Vector3 = rig.global_position + out * 11.0 + Vector3.UP * 4.4
	game.camera.snap(out)
	var hook: MeshInstance3D = null
	for part in parts:
		var paint := _paint_of(part)
		if paint is BaseMaterial3D and paint.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
			hook = part
	var hoist: Hoist = game.flow.warden.mount_driver.pit.hoist
	var asked := 0
	for i in 60:
		player.reset_to(ball)
		# Up and shut, where only the harpoon takes a piece: else there is no sign to ask for.
		hoist.height = Hoist.LEVEL * 0.8
		hoist.speed = 0.0
		hoist.open_left = 0.0
		asked += 1 if hoist.wants_hook() else 0
		rig.refuse(ball, true)
		await physics_frame
		await process_frame
		var eye: Vector3 = root.get_camera_3d().global_position
		var line: Vector3 = player.shown_position() - eye
		var share: float = (hook.global_position - eye).dot(line) / line.length_squared()
		if i <= 5 or share <= 0.0 or share >= 1.0:
			continue
		var off: float = hook.global_position.distance_to(eye + line * share)
		nearest = minf(nearest, off)
		hidden += 1 if hook.visible and off < 2.5 else 0
	t.check("the hook's sign never stands between the lens and the ball", hidden == 0 and nearest < 2.5 and asked == 60,
		"in the way on %d frames, its place %.1f m off the line" % [hidden, nearest])

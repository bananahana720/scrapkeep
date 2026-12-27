extends SceneTree
# smoke: fixed-fps=60 timeout=600s
# The big wheel by a cable of the Islands and the lamps on every cable, on a ride at speed.
#   - a ball that misses the hoop rolls in under the wheel: the wheel thins and comes back as one piece, in its own lit paint,
#     from picture to picture, without flicker, and it is thin before the lens is in it or the ball is behind it
#   - a ball that rides the cable passes a wheel that stays whole
#   - each lamp does the same by itself when it lies between the lens and the ball or at the lens, and the rest stay whole
#   - they are drawn after the ball's line, whose dark rim would else be all that is left of it, and before the danger marks
#   - drawn, the first step looks like the whole thing. Headless that is not measured.
# PLANT --plant-dots -> [the wheel's paint cuts no dots]
# PLANT --plant-at-once -> [it thins from picture to picture]
# PLANT --plant-stays -> [thin before the ball]
# PLANT --plant-before-line -> [after the ball's line]
# PLANT --plant-stale-twin -> [its thin paint shines alike]

const T := preload("res://tests/support/t.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const EvenFade := preload("res://src/core/even_fade.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const Scenery := preload("res://src/presentation/highdraft_scenery.gd")
const Terrain := preload("res://src/world/terrain.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const TICKS := 90.0
const BALL_R := 0.9
# The last turn of the ball's line (line_view.gd, grapple_rig.gd).
const LINE_TURN := 11

var a_picture := 0.0
var t := T.new("wheel_fade_test")
var cam := Camera3D.new()


class Park:
	var DEFS := [{"map": "park_islands", "stage": 1, "world": 3}]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	HoopFade.reset_for_tests()
	root.add_child(cam)
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.make_current()
	await _two()
	a_picture = root.get_process_delta_time()
	if not t.check("time runs", a_picture > 0.0):
		quit(t.verdict())
		return
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.7, 0.5, 0.0)
	root.add_child(sun)
	await _wheel()
	await _lamps()
	sun.free()
	cam.free()
	HoopFade.reset_for_tests()
	quit(t.verdict())


func _wheel() -> void:
	var stood := Node3D.new()
	root.add_child(stood)
	var land = Terrain.new(Park.new())
	land.build(stood)
	var wheels := Scenery.build_park(stood, land.maps[0], null, land.ground_callable(1)).find_child("HdBullwheels", true, false)
	if not t.check("a big wheel stands by a cable", wheels != null and wheels.get_child_count() > 0):
		return
	var wheel := wheels.get_child(0) as Node3D
	# It is watched alone.
	stood.visible = false
	wheel.reparent(root)
	stood.free()
	if T.plant_active("--plant-dots"):
		ClearViewProps.mark(wheel)
	var views := wheel.find_children("*", "MeshInstance3D", true, false)
	var own := _paints(views)
	t.check("the wheel's paint cuts no dots", not own.is_empty() and own.all(_smooth), str(own))
	t.check("nothing of the wheel is solid", wheel.find_children("*", "CollisionObject3D", true, false).is_empty())
	t.check("the wheel throws no shadow that could stay behind", views.all(func(view: MeshInstance3D) -> bool: return view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
	if not t.check("the wheel fades as one piece", wheel.has_node("PostFade")):
		return
	for speed: float in [14.0, 28.0, 45.0]:
		var rows := await _pass(wheel.global_position + Vector3(2.0, 1.3, 0.0), speed, func() -> Array: return [_seen(views)])
		_judge("the wheel, %.0f m/s" % speed, rows, 0, func(ball: Vector3, _lens: Vector3) -> bool: return ball.z < wheel.global_position.z - 1.0 and ball.z > wheel.global_position.z - 8.0)
		t.check("the wheel, %.0f m/s: it wears its own paint again" % speed, _paints(views) == own and wheel.find_children("*_DepthPre", "", true, false).is_empty())
	var beside := await _pass(wheel.global_position + Vector3(Scenery.WHEEL_OFF_M, 3.0, 0.0), 28.0, func() -> Array: return [_seen(views)])
	t.check("a ride on the cable leaves the wheel whole", beside.all(func(row: Dictionary) -> bool: return row.seen[0] >= HoopFade.ENTER_FADE), "least %.3f" % beside.map(func(row: Dictionary) -> float: return row.seen[0]).min())
	# Half a metre before its covers.
	_stand(wheel.global_position + Vector3(0.0, 5.0, 8.7), wheel.global_position + Vector3(0.0, 1.0, -9.0))
	await _two()
	var turns: Array[int] = []
	for node: MeshInstance3D in wheel.find_children("*_DepthPre", "MeshInstance3D", true, false):
		turns.append(node.material_override.render_priority)
	for paint: Material in _paints(views):
		turns.append(paint.render_priority)
	_order("the wheel", turns)
	if not AppShell.headless():
		_stand(wheel.global_position + Vector3(6.0, 8.0, 22.0), Vector3.INF)
		await _first_step("the wheel", wheel.get_node("PostFade"))
	wheel.free()
	await process_frame


func _lamps() -> void:
	var marks := GuideMarks.new()
	root.add_child(marks)
	marks.setup(func(x: float, z: float, _lift := 0.0) -> Vector3: return Vector3(x, -30.0, z), 3)
	var from := Vector3(0, 20, 60)
	var to := Vector3(0, 20, -60)
	var holder := marks.cable("tested", from, to)
	var batch := holder.get_node("CableWorkLamps") as MultiMeshInstance3D
	var paint := batch.material_override as ShaderMaterial
	t.check("the lamps' paint cuts no dots", _smooth(paint))
	var fade := batch.get_node_or_null("LampFade")
	if not t.check("each lamp fades by itself", fade != null):
		return
	var thin := fade.get_children()
	for speed: float in [20.0, 28.0, 45.0]:
		# The ball hangs a little under the cable, and a lamp hides it from the lens while it is close behind the ball.
		var rows := await _pass(Vector3(0.0, 19.0, 0.0), speed, func() -> Array: return Array(fade.shown()) + [thin[0].visible])
		var count := batch.multimesh.instance_count
		var pitch := 120.0 / (count + 1)
		for i: int in [count / 2 - 1, count / 2]:
			var at: float = 60.0 - pitch * (i + 1)
			_judge("lamp %d, %.0f m/s" % [i, speed], rows, i, func(ball: Vector3, _lens: Vector3) -> bool: return ball.z < at - 1.9 and ball.z > at - 3.2)
		t.check("lamps, %.0f m/s: only a few are thin at once" % speed, rows.all(func(row: Dictionary) -> bool: return row.seen.slice(0, count).count(1.0) >= count - 5))
		t.check("lamps, %.0f m/s: the thin paint is drawn only while one is thin" % speed, rows.all(func(row: Dictionary) -> bool:
				return row.seen[-1] == row.seen.slice(0, count).any(func(seen: float) -> bool: return seen < HoopFade.ENTER_FADE and seen > HoopFade.GONE)))
	var twin := (thin[1] as MultiMeshInstance3D).material_override as ShaderMaterial
	_order("the lamps", [(thin[0] as MultiMeshInstance3D).material_override.render_priority, twin.render_priority] as Array[int])
	for still: bool in [true, false]:
		marks.stand_still(holder, still)
		marks.update(Vector3.ZERO, null, 0.4)
		if T.plant_active("--plant-stale-twin"):
			twin.set_shader_parameter("emit_idle", 0.3)
		t.check("a lamp that %s: its thin paint shines alike" % ("is out" if still else "runs"), paint.shader.get_shader_uniform_list().all(func(field: Dictionary) -> bool:
				return paint.get_shader_parameter(field.name) == twin.get_shader_parameter(field.name)))
	if not AppShell.headless():
		_stand(from.lerp(to, 0.5) + Vector3(1.5, 1.0, 4.0), Vector3.INF)
		await _first_step("the lamps", fade)
	marks.free()
	await process_frame


# The ball rolls towards -z through `at`, 40 m before it to 40 m behind, and the lens follows it.
func _pass(at: Vector3, speed: float, look: Callable) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var k := 0
	while true:
		# The ball is known by the tick, the lens moves by the picture.
		var ball := at + Vector3(0.0, 0.0, 40.0 - speed * floorf(a_picture * k * TICKS) / TICKS)
		var lens := at + Vector3(0.0, 4.0, 47.5 - speed * a_picture * k)
		if lens.z < at.z - 40.0:
			break
		_stand(lens, ball)
		await process_frame
		rows.append({"ball": ball, "lens": lens, "seen": look.call()})
		k += 1
	return rows


func _judge(what: String, rows: Array[Dictionary], which: int, hides: Callable) -> void:
	var step := 0.0
	var way := 0.0
	var turns := 0
	var hidden := 0.0
	var watched := 0
	for k in range(2, rows.size()):
		var last: float = rows[k - 1].seen[which]
		var seen: float = rows[k].seen[which]
		if T.plant_active("--plant-at-once"):
			last = roundf(last)
			seen = roundf(seen)
		step = maxf(step, absf(EvenFade.gone(seen) - EvenFade.gone(last)))
		if not is_equal_approx(seen, last) and signf(seen - last) != way and maxf(absf(1.0 - seen), absf(1.0 - last)) > 0.001:
			way = signf(seen - last)
			turns += 1
		if hides.call(rows[k].ball, rows[k].lens):
			watched += 1
			hidden = maxf(hidden, 1.0 if T.plant_active("--plant-stays") else seen)
	t.check("%s: it thins from picture to picture" % what, step <= 1.01 * (a_picture / HoopFade.FADE_S + EvenFade.gone(HoopFade.ENTER_FADE)), "at most %.2f in one" % step)
	t.check("%s: it does not flicker" % what, turns == 2, "%d turns" % turns)
	t.check("%s: thin before the ball" % what, watched > 1 and hidden < 0.4, "at most %.2f seen in %d pictures" % [hidden, watched])
	t.check("%s: whole before and after" % what, rows[1].seen[which] >= HoopFade.EXIT_FADE and rows[-1].seen[which] >= HoopFade.EXIT_FADE)


# `turns`: depths first, then colours.
func _order(what: String, turns: Array[int]) -> void:
	if T.plant_active("--plant-before-line"):
		turns[0] = 1
	t.check("%s: thinned, they are drawn after the ball's line and before the danger marks" % what, turns.size() >= 2 and turns.min() > LINE_TURN and turns.max() < Threat.LINE_UNDER_PRIORITY - 1
			and turns[0] < turns[-1], str(turns))


# Whole, and with so little gone that the paint has just changed.
func _first_step(what: String, fade: Node) -> void:
	await _two()
	fade.hold(1.0)
	var was := await _shot()
	fade.hold(0.995)
	var now := await _shot()
	fade.hold(0.0)
	var bare := await _shot()
	var moved: Array[float] = []
	for y in range(0, was.get_height(), 2):
		for x in range(0, was.get_width(), 2):
			var a := was.get_pixel(x, y)
			var none := bare.get_pixel(x, y)
			if absf(a.r - none.r) + absf(a.g - none.g) + absf(a.b - none.b) > 0.06:
				var b := now.get_pixel(x, y)
				moved.append(maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))))
	moved.sort()
	t.check("%s: the first step looks like the whole" % what, moved.size() > 300 and moved[int(moved.size() * 0.98)] < 0.05, "%d places, worst %.3f" % [moved.size(), moved[int(moved.size() * 0.98)] if not moved.is_empty() else -1.0])


func _stand(lens: Vector3, ball: Vector3) -> void:
	HoopFade.set_ball(ball if ball.is_finite() else Vector3.ZERO, BALL_R if ball.is_finite() else 0.0)
	cam.look_at_from_position(lens, ball if ball.is_finite() else lens + Vector3(-0.35, -0.3, -1.0), Vector3.UP)


func _two() -> void:
	for k in 3:
		await process_frame


func _shot() -> Image:
	await _two()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


static func _seen(views: Array) -> float:
	var all := views.map(func(view: MeshInstance3D) -> float: return view.get_instance_shader_parameter("hoop_alpha"))
	return all[0] if all.min() == all.max() else NAN


static func _paints(views: Array) -> Array:
	var out := []
	for view: MeshInstance3D in views:
		for i in view.mesh.get_surface_count():
			out.append(view.get_active_material(i))
	return out


static func _smooth(paint: Material) -> bool:
	return paint is BaseMaterial3D or (paint is ShaderMaterial and not "discard" in paint.shader.code and not "chase_cut" in paint.shader.code)

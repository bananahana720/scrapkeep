extends SceneTree
# smoke: fixed-fps=60 timeout=900s
# A ball rides every cable of every real park to its end and flies on, the lens behind it and above it. Whatever hangs
# at that end, on a mast or on none, never hides the ball: what lies between the two is thin, and what the lens flies
# through is gone. When the lens has left, everything is whole again in its own paint.
# PLANT --plant-untied -> [stage 2, forecourt_headhouse_zip, on a mast: nothing at its end hides the ball]
# PLANT --plant-stays-thin -> [stage 1, bend_cable, on a mast: its end is whole when the lens has left]

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const StageLocks := preload("res://src/world/stage_locks.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const WaterTube := preload("res://src/world/water_tube.gd")
const TubeOutside := preload("res://src/world/tube_outside.gdshader")
const STAGES := 6

const SPEED := 28.0
const BEHIND_M := 7.4
# As in play, and as low as a lens gets where the cable climbs to its end.
const ABOVE_M := [4.0, 1.5]
const BALL_R := 0.9
# From so far before the end to so far behind it.
const RIDE_M := Vector2(25.0, 16.0)
# From here everything at the end is whole.
const AWAY_M := 75.0
# This near to the end a part belongs to it.
const AT_END_M := 2.0
# Of a part that hides the ball at most this much is seen, and of one the lens is in or at next to nothing.
const THIN := 0.3
const GONE := 0.02
const AT_LENS_M := 0.9
# A part this near to the ball touches it and hides nothing behind itself.
const AT_BALL_M := 2.2

var t := T.new("cable_ends_test")
var lens := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	StageLocks.active = false
	root.add_child(lens)
	var ends := {true: 0, false: 0}
	for stage in range(1, STAGES + 1):
		var game := Game.new()
		game.test_mode = true
		game.table = "park"
		root.add_child(game)
		await process_frame
		game.player.source = Intent.Scripted.new()
		game.flow.press_start()
		game.flow.choose_class(0)
		if stage > 1:
			game.flow.enter_stage(stage, Vector3.ZERO, false)
		for i in 3000:
			await physics_frame
			if i > 60 and game.ctx.terrain.is_ready(stage):
				break
		var built: Node3D = game.world.contraptions[stage]
		# From here on only what hangs on the cables still moves.
		game.process_mode = Node.PROCESS_MODE_DISABLED
		built.process_mode = Node.PROCESS_MODE_ALWAYS
		built.set_process(false)
		built.set_physics_process(false)
		lens.make_current()
		print("stage %d: %d cables" % [stage, built.cables.size()])
		for cable: Dictionary in built.cables:
			var id: String = cable.spec.id
			var mast: Node = built.get_node_or_null(NodePath(id + "_MastTo"))
			ends[mast != null] += 1
			await _ride("stage %d, %s, %s" % [stage, id, "on a mast" if mast != null else "no mast"], built, cable)
		game.free()
		HoopFade.reset_for_tests()
		await process_frame
	t.check("ends with and without a mast were ridden", ends[true] > 0 and ends[false] >= 9, str(ends))
	lens.free()
	quit(t.verdict())


func _ride(what: String, built: Node3D, cable: Dictionary) -> void:
	var from: Vector3 = cable.from
	var to: Vector3 = cable.to
	var way := (to - from).normalized()
	var level := way.slide(Vector3.UP).normalized()
	_look(to - level * AWAY_M + Vector3.UP * AWAY_M, to - level * (AWAY_M - 10.0))
	for k in 30:
		await process_frame
	var parts := _parts_at(built, cable)
	var paints := parts.map(_worn)
	var shapes := parts.map(func(view: MeshInstance3D) -> TriangleMesh: return view.mesh.generate_triangle_mesh())
	t.check("%s: something hangs at its end" % what, not parts.is_empty(), str(parts.map(func(view: Node) -> String: return view.name)))
	if T.plant_active("--plant-untied"):
		for holds: String in ["_MastTo", "_EndClamp"]:
			var fade := built.get_node_or_null(NodePath(String(cable.spec.id) + holds + "/PostFade"))
			if fade != null:
				fade.free()
	var a_picture := root.get_process_delta_time()
	var worst := ""
	var most := 0.0
	var hid := 0
	for above: float in ABOVE_M:
		var gone := -minf(RIDE_M.x, from.distance_to(to))
		while gone < RIDE_M.y:
			gone += SPEED * a_picture
			var ball := to + (way * gone if gone < 0.0 else level * gone)
			var eye := ball - level * BEHIND_M + Vector3.UP * above
			_look(eye, ball)
			await process_frame
			for i in parts.size():
				var view: MeshInstance3D = parts[i]
				var over := _over(view, shapes[i], eye, ball)
				if over < 0.0:
					continue
				hid += 1
				if over > most:
					most = over
					worst = "%s %.2f seen, the ball %.1f m past the end, the lens %.1f m up" % [view.name, _seen(view), gone, above]
	t.check("%s: the ride looks at its end" % what, hid > 0 or built.has_node(NodePath(String(cable.spec.id) + "_MastTo")))
	t.check("%s: nothing at its end hides the ball" % what, most <= 1.0, worst)
	_look(to - level * AWAY_M + Vector3.UP * AWAY_M, to - level * (AWAY_M - 10.0))
	for k in 30:
		await process_frame
	if T.plant_active("--plant-stays-thin"):
		parts[0].set_instance_shader_parameter("hoop_alpha", 0.5)
	t.check("%s: its end is whole when the lens has left" % what, parts.all(func(view: MeshInstance3D) -> bool: return is_equal_approx(_seen(view), 1.0))
			and parts.map(_worn) == paints)


func _look(eye: Vector3, ball: Vector3) -> void:
	lens.look_at_from_position(eye, ball, Vector3.UP)
	HoopFade.set_ball(ball, BALL_R)


# Every mesh there except the hoops, which are flown through, the rope, which thins by the metre (steel_rope_near_test),
# and a tube of water, which opens towards the lens by itself.
static func _parts_at(built: Node3D, cable: Dictionary) -> Array:
	return built.find_children("*", "MeshInstance3D", true, false).filter(func(view: MeshInstance3D) -> bool:
		if not view.is_visible_in_tree() or view.mesh == null or view.has_node(^"NearLens") or view.get_parent() is WaterTube or _opens_itself(view):
			return false
		if built.cables.any(func(other: Dictionary) -> bool: return is_instance_valid(other.ring) and (other.ring == view or other.ring.is_ancestor_of(view))):
			return false
		var at := view.global_transform.affine_inverse() * (cable.to as Vector3)
		var box := view.get_aabb()
		return (view.global_transform * at.clamp(box.position, box.end)).distance_to(cable.to) < AT_END_M)


# The outside of a tube is drawn with a hole of its own round the ball.
static func _opens_itself(view: MeshInstance3D) -> bool:
	var skin := view.get_active_material(0) as ShaderMaterial
	return skin != null and skin.shader == TubeOutside


# How much of the part is seen, as a share of what may be: over 1 is too much, less than 0 where it is not in the way.
static func _over(view: MeshInstance3D, shape: TriangleMesh, eye: Vector3, ball: Vector3) -> float:
	var into := view.global_transform.affine_inverse()
	var to_ball := (ball - eye).normalized()
	if not shape.intersect_segment(into * eye, into * (eye + to_ball * AT_LENS_M)).is_empty():
		return _seen(view) / GONE
	return -1.0 if shape.intersect_segment(into * eye, into * (ball - to_ball * AT_BALL_M)).is_empty() else _seen(view) / THIN


static func _seen(view: MeshInstance3D) -> float:
	var alpha: Variant = view.get_instance_shader_parameter("hoop_alpha")
	return alpha if alpha != null else 1.0


static func _worn(view: MeshInstance3D) -> Array:
	return [view.material_override] + range(view.mesh.get_surface_count()).map(func(i: int) -> Material: return view.get_active_material(i))

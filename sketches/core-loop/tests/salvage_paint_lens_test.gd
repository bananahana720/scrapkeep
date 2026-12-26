extends SceneTree

# The salvage paint opens between the lens and the ball, as the walls beside it do: the relic cache's clamps, the
# Flume's lock and the seals. The clamps' posts open down to the foot. What stands behind the ball stays whole.
# PLANT --plant-solid-paint -> [the clamps open round the ball]
# PLANT --plant-foot-stays -> [the clamps open round the ball]
const T := preload("res://tests/support/t.gd")
const Sight := preload("res://tests/support/clear_sight.gd")
const Hardware := preload("res://src/world/salvage_hardware.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")
const COLS := 32
const ROWS := 18
# The clamp's post, in the cache's own measure.
const POST := Vector3(6.42, 4.15, 6.24)

var t := T.new("salvage_paint_lens_test")
var lens := Camera3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(lens)
	var holder := Node3D.new()
	root.add_child(holder)
	var clamps := CrackedCache.hang_clamps(holder)
	var arch := Hardware.part(holder, "PenstockArch", Hardware.new().arch)
	var jaw := Hardware.part(holder, "PressureJaw", Hardware.new().jaw)
	var parts: Array[MeshInstance3D] = [clamps, arch, jaw, Hardware.badge(holder, "diamond")]
	if T.plant_active("--plant-solid-paint"):
		for part in parts:
			part.material_override = StandardMaterial3D.new()
	if T.plant_active("--plant-foot-stays"):
		clamps.set_instance_shader_parameter("post", 0.0)
	await process_frame
	for part in parts:
		t.check("%s wears a paint that opens" % part.name, _opens(part))
	t.eq("the hole is the one this test works out", Sight.formula("chase_coverage").md5_text(), Sight.HOLE_FORMULA)

	# The lens close behind the post and 7.4 m from the ball, from eight sides and at three distances.
	for back: float in [0.9, 1.6, 2.4]:
		var hidden := 0.0
		var before := 0.0
		for side in 8:
			var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * side / 8.0)
			var ball := POST + way * (7.4 - back)
			var seen := _covers(clamps, POST - way * back, ball)
			before = maxf(before, seen.x)
			hidden = maxf(hidden, seen.y)
		t.check("lens %.1f m behind the post: it stands before the lens" % back, before > 0.15, "%.0f%% of the picture" % (before * 100.0))
		t.check("the clamps open round the ball", hidden < 0.05, "lens %.1f m behind the post, %.1f%% of the picture stays covered" % [back, hidden * 100.0])
	var ball_near := POST + Vector3(0, 0, 3)
	lens.look_at_from_position(ball_near + Vector3(0, 0, 7.4), ball_near)
	t.check("a clamp behind the ball stays whole", Sight.kept(lens, ball_near, POST + Vector3(0, 0, 0.28)) == 1.0)
	holder.free()
	lens.free()
	quit(t.verdict())


func _opens(part: MeshInstance3D) -> bool:
	return Sight.opens(part, part.mesh)


# How much of the picture the part covers nearer than the ball: x with a solid paint, y as it is drawn.
func _covers(part: MeshInstance3D, eye: Vector3, ball: Vector3) -> Vector2:
	lens.look_at_from_position(eye, ball)
	var shape := part.mesh.generate_triangle_mesh()
	var into := part.global_transform.affine_inverse()
	var open := _opens(part)
	var post: bool = part.get_instance_shader_parameter("post") == 1.0
	var out := Vector2.ZERO
	var frame := lens.get_viewport().get_visible_rect().size
	for row in ROWS:
		for col in COLS:
			var way := lens.project_ray_normal(Vector2((col + 0.5) / COLS, (row + 0.5) / ROWS) * frame)
			var stays := 0.0
			var from := eye
			var met := false
			while true:
				var hit := shape.intersect_segment(into * from, into * (eye + way * 6.5))
				if hit.is_empty():
					break
				met = true
				var at: Vector3 = part.global_transform * (hit.position as Vector3)
				at.y = maxf(at.y, ball.y) if post else at.y
				stays = maxf(stays, Sight.kept(lens, ball, at, Vector4.ZERO, 0.4, false, part.global_basis * (hit.normal as Vector3)) if open else 1.0)
				from = at + way * 0.01
			out += Vector2(float(met), stays)
	return out / (ROWS * COLS)

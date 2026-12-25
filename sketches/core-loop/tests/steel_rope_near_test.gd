# smoke: fixed-fps=60
extends SceneTree

# A cable's rope wears the paint that thins it only while the lens is close to it, so that every other rope stays opaque.
# The thinned stretch itself is in the shader and has to be looked at.
# PLANT --plant-always-near -> [a rope far from the lens is opaque]
# PLANT --plant-never-near -> [a rope the lens passes along can thin]

const T := preload("res://tests/support/t.gd")
const SteelRope := preload("res://src/world/steel_rope.gd")

const FROM := Vector3(20.0, 30.0, -10.0)
const TO := Vector3(20.0, 50.0, 90.0)

var t := T.new("steel_rope_near_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if t.refused:
		return
	SteelRope.reset_for_tests()
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.make_current()
	var rope: MeshInstance3D = SteelRope.build(FROM, TO, 0.0, "wind")
	root.add_child(rope)
	var opaque := rope.material_override as ShaderMaterial
	var beside := FROM.lerp(TO, 0.5) + Vector3.RIGHT
	for lap in 2:
		await _look_from(lens, beside + Vector3.RIGHT * (0.0 if T.plant_active("--plant-always-near") else 40.0))
		t.check("a rope far from the lens is opaque, lap %d" % lap, rope.material_override == opaque and opaque.shader == SteelRope.SHADER)
		await _look_from(lens, beside + Vector3.RIGHT * (40.0 if T.plant_active("--plant-never-near") else 0.4))
		var near := rope.material_override as ShaderMaterial
		t.check("a rope the lens passes along can thin, lap %d" % lap, near.shader == SteelRope.NEAR_SHADER)
		t.check("and it looks as it did, lap %d" % lap, opaque.shader.get_shader_uniform_list().all(func(row: Dictionary) -> bool:
			return near.get_shader_parameter(row.name) == opaque.get_shader_parameter(row.name)))
	# Between the two distances it keeps what it wears, so it never flickers.
	var between := (SteelRope.NEAR_M.x + SteelRope.NEAR_M.y) * 0.5
	await _look_from(lens, FROM.lerp(TO, 0.5) + Vector3.RIGHT * between)
	t.check("a little farther off it keeps that paint", (rope.material_override as ShaderMaterial).shader == SteelRope.NEAR_SHADER or T.plant_active("--plant-never-near"))
	await _look_from(lens, beside + Vector3.RIGHT * 40.0)
	await _look_from(lens, FROM.lerp(TO, 0.5) + Vector3.RIGHT * between)
	t.check("and coming nearer it stays opaque as long", rope.material_override == opaque)
	var whole := RegEx.create_from_string("ROPE_WHOLE_M = ([0-9.]+)").search(FileAccess.get_file_as_string("res://src/world/steel_rope.gdshaderinc"))
	t.check("the paint changes only where the rope is whole", whole != null and float(whole.get_string(1)) < SteelRope.NEAR_M.x)
	rope.free()
	lens.free()
	SteelRope.reset_for_tests()
	quit(t.verdict())


func _look_from(lens: Camera3D, at: Vector3) -> void:
	lens.global_position = at
	for k in 2:
		await process_frame

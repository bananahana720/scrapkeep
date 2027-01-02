extends SceneTree

# A part tells its box without asking the drawing. tests/part_box_test.gd holds the box of a batch against the one that
# the engine finds, and a copied paint against `duplicate()`.

const PartBox := preload("res://src/core/part_box.gd")
const PaintCopy := preload("res://src/core/paint_copy.gd")
const Forge := preload("res://src/combat/creature_forge.gd")
const BoomTender := preload("res://src/combat/boom_tender.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const Kit := preload("res://src/combat/enemy_model_kit.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("part_box_test")


func _initialize() -> void:
	_batch_of_its_own()
	_rest_glow()
	_paint()
	await _layout()
	quit(_t.verdict())


func _batch_of_its_own() -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = BoxMesh.new()
	many.instance_count = 2
	var part := Forge.Assembly.new(many)
	part.place(0, Transform3D(Basis.IDENTITY, Vector3(4, 0, 0)))
	part.place(1, Transform3D(Basis.IDENTITY, Vector3(-2, 1, 0)))
	_t.eq("A batch with its own places tells its box", PartBox.of(part), AABB(Vector3(-2.5, -0.5, -0.5), Vector3(7, 2, 1)))
	part.place(0, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)))
	_t.eq("The box follows a piece that moves", PartBox.of(part), AABB(Vector3(-2.5, -0.5, -0.5), Vector3(3, 2, 1)))
	part.free()
	var plain := MultiMeshInstance3D.new()
	plain.multimesh = MultiMesh.new()
	plain.multimesh.custom_aabb = AABB(Vector3.ONE, Vector3.ONE)
	_t.eq("Any other batch tells the box its builder gave it", PartBox.of(plain), AABB(Vector3.ONE, Vector3.ONE))
	plain.free()


func _rest_glow() -> void:
	var view := MeshInstance3D.new()
	Kit.glow_at_rest(view, Color.RED, 1.5)
	_t.eq("The glow at rest is kept with the part", view.get_meta(Kit.REST_GLOW), {"color": Color.RED, "energy": 1.5})
	_t.eq("It is drawn too", view.get_instance_shader_parameter(&"inst_emit_energy"), 1.5)
	view.free()


func _paint() -> void:
	var own := ShaderMaterial.new()
	own.shader = Shader.new()
	own.shader.code = "shader_type spatial; uniform float a = 0.5; uniform vec4 b; void fragment() { ALBEDO = b.rgb * a; }"
	own.set_shader_parameter("a", 0.25)
	own.next_pass = StandardMaterial3D.new()
	own.render_priority = 3
	own.set_meta("no_ink", true)
	var copy := PaintCopy.of(own) as ShaderMaterial
	_t.check("A copied paint is its own", copy != own and copy.shader == own.shader)
	_t.eq("It keeps every value, line, rank and note",
		[copy.get_shader_parameter("a"), copy.get_shader_parameter("b"), copy.next_pass, copy.render_priority, copy.get_meta("no_ink")],
		[0.25, null, own.next_pass, 3, true])


func _layout() -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for at: Vector3 in [Vector3.ZERO, Vector3.UP]:
		mesh.surface_set_color(Color.RED)
		mesh.surface_add_vertex(at)
	mesh.surface_end()
	_t.check("A mesh made by hand is asked for its layout, not waited for", HordeCover._layout(mesh, 0) == null)
	await process_frame
	await process_frame
	var layout: Variant = HordeCover._layout(mesh, 0)
	_t.check("The answer is there two pictures later", layout is Vector2i, str(layout))

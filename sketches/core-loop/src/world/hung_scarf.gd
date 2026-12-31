extends Node3D

# The neckerchief of a freed pilot, knotted round a post of the cage: a short end that hangs and a long torn one that the wind takes.
# It has no body, and no script runs here. Its place is where the knot sits; the cloth finds its own way down from there.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Cloth := preload("res://src/world/hung_scarf.gdshader")
const WEAVE_NORMAL := preload("res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png")
const WEAVE_ROUGH := preload("res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png")

# The cloth each pilot wears, and its stripes. A pilot without a row leaves the keeper's scarf that every cage has.
const WORN := {
	"runner_gunner": {"cloth": Color("36522b"), "stripe": Color("6b7654")},
}
# [length, width, how far the wind lifts it] of the two ends, in metres and radians.
const ENDS := [[3.4, 0.95, 0.95], [1.3, 0.6, 0.12]]
const CELLS := Vector2i(24, 6)
const KNOT_R := 0.27
const KNOT_HIGH_M := 0.34
const SEEN_M := 260.0

static var worn := WORN
static var _mesh: ArrayMesh


static func reset_for_tests() -> void:
	worn = WORN
	_mesh = null


# `floor_y` is the height of the floor under the knot, in the world.
func setup(pilot: String, floor_y: float) -> void:
	name = "KeeperScarf"
	var paint := ShaderMaterial.new()
	paint.shader = Cloth
	paint.set_shader_parameter("cloth", worn[pilot].cloth)
	paint.set_shader_parameter("stripe", worn[pilot].stripe)
	paint.set_shader_parameter("floor_y", floor_y)
	paint.set_shader_parameter("sway", 0.0 if MotionPrefs.reduced_motion else 1.0)
	var ends := MeshInstance3D.new()
	ends.name = "Ends"
	ends.mesh = _ends()
	ends.material_override = paint
	ends.custom_aabb = AABB(Vector3.ONE * -ENDS[0][0], Vector3.ONE * ENDS[0][0] * 2.0)
	ends.visibility_range_end = SEEN_M
	add_child(ends)
	var knot := MeshInstance3D.new()
	knot.name = "Knot"
	var round_post := TorusMesh.new()
	round_post.inner_radius = KNOT_R - 0.13
	round_post.outer_radius = KNOT_R
	round_post.rings = 14
	round_post.ring_segments = 8
	var tied := ArrayMesh.new()
	tied.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, round_post.get_mesh_arrays())
	knot.mesh = tied
	knot.scale.y = KNOT_HIGH_M / 0.13
	knot.rotation = Vector3(0.18, 0.0, 0.12)
	var plain := StandardMaterial3D.new()
	plain.albedo_color = worn[pilot].cloth
	plain.roughness = 0.95
	plain.roughness_texture = WEAVE_ROUGH
	plain.normal_enabled = true
	plain.normal_texture = WEAVE_NORMAL
	knot.material_override = plain
	knot.visibility_range_end = SEEN_M
	add_child(knot)
	for view: GeometryInstance3D in [ends, knot]:
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _ends() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_R_FLOAT)
	for end: Array in ENDS:
		for x in CELLS.x:
			for y in CELLS.y:
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var u := (x + corner.x) / float(CELLS.x)
					var v := (y + corner.y) / float(CELLS.y)
					# Gathered at the knot, full width a little on. Its far corner is torn off slantwise.
					var wide: float = end[1] * lerpf(0.25, 1.0, smoothstep(0.0, 0.3, u))
					st.set_uv(Vector2(u, v))
					st.set_uv2(Vector2(end[0] * u * (1.0 - 0.18 * v * u), end[2]))
					st.set_normal(Vector3.BACK)
					st.set_custom(0, Color((v - 0.5) * wide, 0.0, 0.0))
					st.add_vertex(Vector3((v - 0.5) * wide, 0.0, 0.0))
	st.index()
	_mesh = st.commit()
	return _mesh

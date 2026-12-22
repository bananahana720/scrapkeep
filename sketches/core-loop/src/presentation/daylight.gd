extends RefCounted
## Daylight through a fresh hole in a cave roof: a white shaft, a lit patch of floor and one real
## lamp. The lamps live under a host that outlives the stage and are hidden, never freed with it,
## because a Light3D freed with a stage crashes Godot 4.7.2 Forward+.

# Loaded at the first shaft: a title screen must not pull the Dig's scenery in behind Presentation.
const DIG_SCENERY := "res://src/presentation/dig_scenery.gd"

## White daylight: neither the warm of the crew's lamps nor the cold blue of water.
const COLOUR := Color(1.0, 0.98, 0.95)
const LAMPS := "Daylight"
const ABOVE_M := 14.0
const SIDES := 20


## The shaft and the floor patch under `parent`, from a hole `hole_h` above `foot`.
static func shaft(parent: Node3D, foot: Vector3, hole_h: float) -> Node3D:
	var node := Node3D.new()
	node.name = "DayShaft"
	parent.add_child(node)
	var tall := hole_h + ABOVE_M
	for layer in [[5.0, 7.5, 0.30], [2.6, 3.6, 0.34]]:
		var beam := MeshInstance3D.new()
		beam.mesh = _beam(layer[0], layer[1], tall)
		beam.material_override = load(DIG_SCENERY).shaft_material(COLOUR, layer[2])
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(beam)
		beam.global_position = foot + Vector3.UP * tall * 0.48
	var patch := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(17.0, 17.0)
	patch.mesh = disc
	patch.material_override = _patch_material()
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(patch)
	patch.global_position = foot + Vector3.UP * 0.12
	return node


## An open cone around its own middle, wider at the foot. V runs from 0 at the head to 1 at the foot, as the shaft's shader reads it.
static func _beam(top_r: float, foot_r: float, tall: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SIDES:
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var turn := float(i + corner.x) / SIDES
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * turn)
			st.set_normal((out * tall + Vector3.UP * (foot_r - top_r)).normalized())
			st.set_uv(Vector2(turn, corner.y))
			st.add_vertex(out * lerpf(top_r, foot_r, corner.y) + Vector3.UP * tall * (0.5 - corner.y))
	return st.commit()


## Lights lamp `index` under `host` over `foot`, making it the first time.
static func lamp(host: Node, index: int, foot: Vector3, hole_h: float) -> void:
	var holder := host.get_node_or_null(LAMPS)
	if holder == null:
		holder = Node3D.new()
		holder.name = LAMPS
		host.add_child(holder)
	var spot := holder.get_node_or_null("Lamp%d" % index) as SpotLight3D
	if spot == null:
		spot = SpotLight3D.new()
		spot.name = "Lamp%d" % index
		spot.shadow_enabled = false
		spot.light_specular = 0.2
		spot.light_color = COLOUR
		spot.spot_angle = 34.0
		spot.spot_attenuation = 0.5
		holder.add_child(spot)
	var from := foot + Vector3.UP * (hole_h + 4.0)
	spot.spot_range = hole_h + 12.0
	spot.light_energy = 9.0
	spot.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), from)
	spot.visible = true


static func dark(host: Node) -> void:
	var holder := host.get_node_or_null(LAMPS)
	if holder == null:
		return
	for spot: SpotLight3D in holder.get_children():
		spot.visible = false
		spot.light_energy = 0.0


static func _patch_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec4 tint : source_color;
void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = tint.rgb;
	ALPHA = (1.0 - smoothstep(0.45, 1.0, r)) * 0.22;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("tint", COLOUR)
	return mat

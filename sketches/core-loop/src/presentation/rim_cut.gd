extends RefCounted

# What a gallery under rock hangs from its roof: one batch of lamp pools and a closed rail.
const Spill := preload("res://src/presentation/rim_spill.gdshader")


# All the lamp pools of a gallery share a draw. Their transforms stay in its
# local frame so a park can be prepared before it enters the tree.
class LightPools extends MultiMeshInstance3D:
	var volumes: Array[Transform3D] = []
	var _tints := PackedColorArray()

	func add_pool(at: Vector3, colour: Color, energy: float, reach := 38.0) -> void:
		volumes.append(Transform3D(Basis.from_scale(Vector3.ONE * reach), at))
		var tone := colour.srgb_to_linear()
		tone.a = energy
		_tints.append(tone)

	func move_pool(i: int, at: Vector3) -> void:
		volumes[i].origin = at
		multimesh.set_instance_transform(i, volumes[i])

	func build(globe: Mesh) -> void:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = globe
		batch.instance_count = volumes.size()
		for i in volumes.size():
			batch.set_instance_transform(i, volumes[i])
			batch.set_instance_custom_data(i, _tints[i])
		multimesh = batch
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visibility_range_end = 400.0


static func rail_loop(pins: Array[Node], lift_y := 0.0) -> Curve3D:
	var curve := Curve3D.new()
	pins.sort_custom(func(a, b): return String(a.name) < String(b.name))
	var points := PackedVector3Array()
	# Pins keep the gallery's local frame. Parks may be built off-tree.
	for pin: Node3D in pins:
		points.append(pin.position + Vector3.UP * lift_y)
	# The rail is a closed Catmull-Rom spline. Convert the tangents to cubic Bezier handles.
	for i in points.size() + 1:
		var handle := (points[(i + 1) % points.size()] - points[i - 1]) / 6.0
		curve.add_point(points[i % points.size()], -handle, handle)
	return curve


# Project the lamp pools onto cinder without pairing new lights with combat particles.
static func spill_mesh(soft_near_m := 0.0) -> SphereMesh:
	var projection := ShaderMaterial.new()
	projection.shader = Spill
	projection.set_shader_parameter("soft_near_m", soft_near_m)
	projection.set_shader_parameter("grit", load("res://assets/textures/pbr/nb3_w2_cinder_slag_albedo.png"))
	projection.set_shader_parameter("cracks", load("res://assets/textures/pbr/nb3_w2_cinder_slag_normal.png"))
	var globe := SphereMesh.new()
	# Put a ring on the equator so the shader can close the top at the bulb.
	# The shortest chord still clears the unit falloff between facets.
	globe.radius = 1.09
	globe.height = 2.18
	globe.radial_segments = 10
	globe.rings = 5
	globe.material = projection
	return globe

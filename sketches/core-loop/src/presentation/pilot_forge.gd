extends RefCounted

const INK := Color("211c26")
const BONE := Color("fff0bc")
const EMBER := Color("fc762b")
const GOLD := Color("ffc44e")
const RED := Color("cb3727")

var _tool := SurfaceTool.new()


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


func _face(first: Vector3, second: Vector3, third: Vector3, fourth: Vector3, tint: Color) -> void:
	_tool.set_color(tint)
	_tool.add_vertex(first)
	_tool.add_vertex(second)
	_tool.add_vertex(third)
	_tool.add_vertex(first)
	_tool.add_vertex(third)
	_tool.add_vertex(fourth)


func boss(center: Vector3, radius: Vector3, tint: Color, sides := 12) -> void:
	var previous := Vector3.ZERO
	for index in range(sides + 1):
		var angle := TAU * index / sides
		var edge := Vector3(cos(angle) * radius.x, sin(angle) * radius.y, 0.0)
		if index > 0:
			var bevel := Vector3.BACK * radius.z
			var left := center + previous
			var right := center + edge
			var top_left := center + previous * 0.78 + bevel
			var top_right := center + edge * 0.78 + bevel
			_face(left - bevel, right - bevel, right, left, INK)
			_face(left, right, top_right, top_left, tint.lightened(0.2) if edge.y > 0 else tint.darkened(0.26))
			_tool.set_color(tint)
			_tool.add_vertex(top_left)
			_tool.add_vertex(top_right)
			_tool.add_vertex(center + bevel)
			_tool.set_color(tint.darkened(0.35))
			_tool.add_vertex(right - bevel)
			_tool.add_vertex(left - bevel)
			_tool.add_vertex(center - bevel)
		previous = edge


func ridge(spine: Array[Vector4], tint: Color, depth: float) -> void:
	var previous := PackedVector3Array()
	var colors := [INK, tint.darkened(0.28), tint, tint.lightened(0.28), INK, tint.darkened(0.4)]
	for index in spine.size():
		var point := spine[index]
		var tangent := spine[mini(index + 1, spine.size() - 1)] - spine[maxi(0, index - 1)]
		var across := Vector3(-tangent.y, tangent.x, 0.0).normalized() * point.w
		var center := Vector3(point.x, point.y, point.z)
		if depth == 0.0:
			var strip := PackedVector3Array([center - across, center + across * 0.4, center + across])
			if index > 0:
				_face(previous[0], strip[0], strip[1], previous[1], tint)
				_face(previous[1], strip[1], strip[2], previous[2], colors[3])
			previous = strip
			continue
		var rise := Vector3.BACK * clampf(depth, -point.w, point.w)
		var ring := PackedVector3Array([
			center - across - rise, center - across, center - across * 0.75 + rise * 0.7,
			center + across * 0.42 + rise, center + across, center + across - rise,
		])
		if index > 0:
			for edge in ring.size():
				var after := (edge + 1) % ring.size()
				_face(previous[edge], ring[edge], ring[after], previous[after], colors[edge])
		if index == 0 or index == spine.size() - 1:
			_face(ring[0], ring[1], ring[4], ring[5], INK)
			_face(ring[1], ring[2], ring[3], ring[4], tint)
		previous = ring


func finish(shaded := false, metallic := 0.28, roughness := 0.46, rim := 0.50) -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if shaded:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		material.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
		material.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		material.metallic = minf(metallic, 0.16)
		material.roughness = maxf(roughness, 0.44)
		material.rim_enabled = true
		material.rim = maxf(rim, 0.88)
		material.rim_tint = 0.45
		material.backlight_enabled = true
		material.backlight = Color(1.0, 0.94, 0.86)
		material.albedo_color = Color(1.18, 1.16, 1.12)
		_tool.generate_normals()
	else:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tool.set_material(material)
	_tool.index()
	return _tool.commit()


static func connect_link(link: Node3D, end: Vector3) -> void:
	var reach := end - link.position
	if reach.length_squared() < 1e-6:
		return
	var axis := Vector3.BACK if absf(reach.z) < reach.length() * 0.95 else Vector3.UP
	var up := axis.cross(reach).normalized()
	link.basis = Basis(reach, up, reach.cross(up).normalized())


static func strut_mesh(sleeve_tint: Color, band_tint: Color = GOLD, rod_tint: Color = BONE, thickness := 1.0) -> ArrayMesh:
	var forge := new()
	# Inner telescoping rod spanning full 0..1 unit X length so connect_link scales cleanly.
	forge.ridge([Vector4(0.0, 0.0, 0.0, 0.088 * thickness), Vector4(1.0, 0.0, 0.0, 0.078 * thickness)], rod_tint, 0.076 * thickness)
	# Heavy iron flange socket at origin pivot.
	forge.ridge([Vector4(-0.04, 0.0, 0.0, 0.132 * thickness), Vector4(0.14, 0.0, 0.0, 0.124 * thickness)], INK, 0.112 * thickness)
	# Painted outer hydraulic cylinder sleeve.
	forge.ridge([Vector4(0.10, 0.0, 0.0, 0.118 * thickness), Vector4(0.58, 0.0, 0.0, 0.104 * thickness)], sleeve_tint, 0.098 * thickness)
	# Burnished brass/copper clamp band + collar ring.
	forge.ridge([Vector4(0.46, 0.0, 0.0, 0.126 * thickness), Vector4(0.62, 0.0, 0.0, 0.126 * thickness)], band_tint, 0.112 * thickness)
	return forge.finish(true, 0.42, 0.42, 0.55)


static func joint_cap_mesh(ring_tint: Color = GOLD, radius := 0.105) -> ArrayMesh:
	var forge := new()
	forge.boss(Vector3.ZERO, Vector3(radius, radius, radius * 0.62), INK, 8)
	forge.boss(Vector3(0.0, 0.0, radius * 0.64), Vector3(radius * 0.78, radius * 0.78, radius * 0.24), ring_tint, 8)
	forge.boss(Vector3(0.0, 0.0, -radius * 0.64), Vector3(radius * 0.78, radius * 0.78, -radius * 0.24), ring_tint, 8)
	return forge.finish(true, 0.52, 0.36, 0.55)


static func mount(parent: Node3D, part: String, mesh: Mesh) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.name = part
	model.mesh = mesh
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
	return model

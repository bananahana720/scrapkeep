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


func finish() -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tool.set_material(material)
	_tool.index()
	return _tool.commit()


static func mount(parent: Node3D, part: String, mesh: Mesh) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	model.name = part
	model.mesh = mesh
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
	return model

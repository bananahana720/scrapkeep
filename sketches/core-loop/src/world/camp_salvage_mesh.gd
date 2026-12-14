extends RefCounted

const Recipes := preload("res://src/world/park/park_recipes.gd")
const INK := Color("182033")
const LEATHER := Color("5d3430")
const BRASS := Color("ffb53d")
const CREAM := Color("fff3cb")
const ENAMEL := Color("21c5b5")
const LEAVES := [Color("188353"), Color("59ad3e"), Color("127269"), Color("97c444")]

var _tool := SurfaceTool.new()


static func paint(two_sided := false) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.78
	if two_sided:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _mount(parent: Node3D, label: String, mesh: ArrayMesh, two_sided := true) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = mesh
	view.material_override = paint(two_sided)
	parent.add_child(view)
	return view


func _ride(root: Node3D, label: String, pose: Transform3D, surface: ArrayMesh, material: Material = null) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.transform = pose
	body.collision_layer = 0
	body.set_collision_layer_value(Recipes.WORLD_LAYER, true)
	body.collision_mask = 0
	root.add_child(body)
	var shell := _mount(body, "RollableShell", surface, false)
	if material != null:
		shell.material_override = material
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(surface.get_faces())
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	return body


func _begin() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tool.set_smooth_group(-1)


func _finish() -> ArrayMesh:
	_tool.generate_normals()
	_tool.index()
	return _tool.commit()


func _vertex(point: Vector3, ink: Color) -> void:
	_tool.set_color(ink)
	_tool.add_vertex(point)


func _panel(bottom_left: Vector3, bottom_right: Vector3, top_right: Vector3, top_left: Vector3, lower: Color, upper: Color) -> void:
	if bottom_left != bottom_right and bottom_right != top_right:
		_vertex(bottom_left, lower)
		_vertex(bottom_right, lower)
		_vertex(top_right, upper)
	if top_left != top_right and top_left != bottom_left:
		_vertex(bottom_left, lower)
		_vertex(top_right, upper)
		_vertex(top_left, upper)


func _turned(at: Vector3, axes: Basis, rings: Array, sides: int) -> void:
	var last := PackedVector3Array()
	var previous := INK
	for ring: Array in rings:
		var points := PackedVector3Array()
		for edge in sides:
			var angle := TAU * edge / sides
			points.append(at + axes * Vector3(cos(angle) * ring[1], ring[0], sin(angle) * ring[1]))
		if not last.is_empty():
			for edge in sides:
				var next := (edge + 1) % sides
				_panel(last[edge], last[next], points[next], points[edge], previous, ring[2])
		last = points
		previous = ring[2]


func _oval(at: Vector3, radii: Vector3, ink: Color, sides := 7, lean := 0.0) -> void:
	var axes := Basis(Vector3.BACK, lean) * Basis.from_scale(radii)
	_turned(at, axes, [[-1, 0, ink.darkened(0.28)], [-0.52, 0.86, ink.darkened(0.14)],
		[0.24, 1, ink], [0.8, 0.64, ink], [1, 0, ink.lightened(0.12)]], sides)


func _paw(centre: Vector3, axes: Basis) -> void:
	for pad: Vector3 in [Vector3(0, 0.37, 0.12), Vector3(-0.38, 0.14, -0.15), Vector3(-0.15, 0.15, -0.37),
		Vector3(0.15, 0.15, -0.37), Vector3(0.38, 0.14, -0.15)]:
		var middle := centre + axes * Vector3(pad.x, 0, pad.z)
		var ring := axes.scaled_local(Vector3(pad.y, 1, pad.y * 0.89))
		_turned(middle, ring, [[0, 1, Color("bc7448")], [0.005, 0, LEATHER]], 8)


func _leaf(base: Vector3, reach: Vector3, height: float, width: float, ink: Color) -> void:
	var side := reach.cross(Vector3.UP).normalized() * width
	var belly := base + reach * 0.41 + Vector3.UP * height * 0.77
	var fold := belly + Vector3.UP * width * 0.37
	var bend := base + reach * 0.76 + Vector3.UP * height * 0.91
	var tip := base + reach + Vector3.UP * height * 0.73
	var root := Color("052f36")
	var half := side * 0.61
	_panel(base, base, fold, belly - side, root, ink.darkened(0.18))
	_panel(base, base, belly + side, fold, root, ink.darkened(0.4))
	_panel(belly - side, fold, bend, bend - half, ink.darkened(0.18), ink)
	_panel(fold, belly + side, bend + half, bend, ink.darkened(0.4), ink.darkened(0.19))
	_panel(bend - half, bend + half, tip, tip, ink, ink.lightened(0.15))

extends RefCounted

# Loose metal on its way back to the ball: a torn, creased scrap of plate, and a brass cog.
# UV2.x says how worn bright the metal is there, from the dull face at 0 to the edge at 1.
# Each cog contour gives the next step in the stamping, from the back edge to the hub.
const EDGE := [
	# Only the inner half of the bevel catches light. The rest is dark cut metal.
	[1.0, -0.20, 0.0], [1.0, 0.04, -1.0], [0.82, 0.14, 1.0],
]
const HUB := [
	[0.52, 0.14, 0.57], [0.45, 0.18, 1.0], [0.34, 0.18, 0.67],
	[0.28, 0.10, 0.0], [0.28, -0.20, 0.07],
]
const TORN := [
	Vector2(-0.96, -0.36), Vector2(-0.44, -0.66), Vector2(-0.22, -0.40), Vector2(0.56, -0.72),
	Vector2(1.00, -0.10), Vector2(0.58, 0.10), Vector2(0.80, 0.56), Vector2(0.04, 0.40),
	Vector2(-0.36, 0.74), Vector2(-0.74, 0.24),
]


static func scrap() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	# The crease runs off centre, so the two faces never catch the light alike.
	var ridge := Vector3(0.14, -0.08, 0.22)
	var thick := Vector3(0.0, 0.0, -0.07)
	for i in TORN.size():
		var a := Vector3(TORN[i].x, TORN[i].y, -0.10)
		var b := Vector3(TORN[(i + 1) % TORN.size()].x, TORN[(i + 1) % TORN.size()].y, -0.10)
		var inner_a := a.lerp(ridge, 0.24)
		var inner_b := b.lerp(ridge, 0.24)
		for face: Array in [
				[ridge, 0.0, inner_a, 0.1, inner_b, 0.1],
				[inner_a, 0.1, a, 1.0, inner_b, 0.1],
				[inner_b, 0.1, a, 1.0, b, 1.0],
				[a, 1.0, a + thick, 0.6, b, 1.0],
				[b, 1.0, a + thick, 0.6, b + thick, 0.6],
				[ridge + thick, 0.0, b + thick, 0.6, a + thick, 0.6]]:
			for corner in 3:
				tool.set_uv2(Vector2(face[corner * 2 + 1], 0.0))
				tool.add_vertex(face[corner * 2])
	tool.generate_normals()
	tool.index()
	return tool.commit()


static func cog() -> ArrayMesh:
	var rim: Array[Vector2] = []
	var hub: Array[Vector2] = []
	for tooth in 8:
		hub.append(Vector2.from_angle(tooth * TAU / 8.0))
		for side in [-0.32, -0.19, 0.19, 0.32]:
			var radial := Vector2.from_angle((tooth + float(side)) * TAU / 8.0)
			rim.append(radial * (1.0 if absf(side) < 0.2 else 0.76))
	return _stamp(rim, hub)


static func _stamp(rim: Array, hub: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var rows := EDGE + HUB
	for band in range(1, rows.size()):
		var from := hub if band > EDGE.size() else rim
		var to := hub if band >= EDGE.size() else rim
		# Four points define a tooth, but its matching hub facet needs only one.
		var ratio := float(to.size()) / from.size()
		for i in from.size():
			var j := (i + 1) % from.size()
			var a := int(i * ratio)
			var b := int(j * ratio)
			_vertex(tool, from[i], rows[band - 1])
			_vertex(tool, from[j], rows[band - 1])
			_vertex(tool, to[a], rows[band])
			if a != b and rows[band][0] > 0.0:
				_vertex(tool, to[a], rows[band])
				_vertex(tool, from[j], rows[band - 1])
				_vertex(tool, to[b], rows[band])
	tool.generate_normals()
	tool.index()
	return tool.commit()


static func _vertex(tool: SurfaceTool, point: Vector2, row: Array) -> void:
	var p := point * float(row[0])
	tool.set_uv2(Vector2(row[2], 0.0))
	tool.add_vertex(Vector3(p.x, p.y, row[1]))

extends RefCounted

# Each contour gives the next step in the stamping, from the back edge to the hub.
# UV2 carries the finish from dark cut metal through enamel to the polished bevel.
const EDGE := [
	# Only the inner half of the bevel catches light. The rest is dark cut metal.
	[1.0, -0.20, 0.0], [1.0, 0.04, -1.0], [0.82, 0.14, 1.0],
]
const HUB := [
	[0.52, 0.14, 0.57], [0.45, 0.18, 1.0], [0.34, 0.18, 0.67],
	[0.28, 0.10, 0.0], [0.28, -0.20, 0.07],
]
const PLATE := [
	Vector2(-0.96, -0.69), Vector2(0.56, -0.69), Vector2(0.96, -0.29),
	Vector2(0.96, 0.69), Vector2(-0.56, 0.69), Vector2(-0.96, 0.29),
]


static func plate() -> ArrayMesh:
	return _stamp(PLATE, [])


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
	var rows := EDGE + (HUB if not hub.is_empty() else [[0.0, 0.14, 0.46]])
	for band in range(1, rows.size()):
		var from := hub if band > EDGE.size() else rim
		var to := hub if band >= EDGE.size() and not hub.is_empty() else rim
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
	tool.index()
	return tool.commit()


static func _vertex(tool: SurfaceTool, point: Vector2, row: Array) -> void:
	var p := point * float(row[0])
	tool.set_uv(p * 0.5 + Vector2.ONE * 0.5)
	tool.set_uv2(Vector2(row[2], row[1]))
	tool.add_vertex(Vector3(p.x, p.y, row[1]))

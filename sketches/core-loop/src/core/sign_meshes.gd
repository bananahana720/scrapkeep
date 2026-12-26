extends RefCounted

# What a crew's sign is made of: sheet steel and pipe, sawn boards and timber, or sewn cloth. In core
# so that whatever carries a sign can cut one, whichever layer it lives in.

const Icons := preload("res://src/core/icon_shapes.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")

# Thicker than the real sheet, so the edge-on plate does not shimmer away.
const SHEET_M := 0.07
const PIPE_RADIUS_M := 0.11
const CELLS := 40
const BOARD_M := 0.1
# A board panel is wider than the shape sawn out of it, which keeps this share of its half width.
const BOARD_MARGIN := 1.15
const SAWN := 0.72
# Half the gap between two planks, in the panel's own units.
const GAP := 0.022


# One metre of pipe, centred on its middle.
static func pipe() -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_post", _cut_pipe)


static func _cut_pipe() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, PIPE_RADIUS_M, PIPE_RADIUS_M, 1.0, 8, 0.0)
	return st.commit()


# A lit bulb of `size` metres, and the iron cage over it.
static func bulb(size: float) -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_bulb:%.2f" % size, _cut_bulb.bind(size))


static func cage(size: float) -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_cage:%.2f" % size, _cut_cage.bind(size))


# A crew's caged lamp on a short post, its foot at the origin and sunk far enough to stand on a slope. No shadow: it
# is a small light by the road, and every caster costs a draw in each shadow pass.
static func lamp_post(height: float) -> Node3D:
	var made := Node3D.new()
	var size := 0.24
	var iron := PropMeshes.weathered_material(Palette.CHARCOAL, 0.55, 0.55)
	var post := MeshInstance3D.new()
	post.name = "Post"
	post.mesh = pipe()
	post.material_override = iron
	post.scale = Vector3(0.6, height + 0.6, 0.6)
	post.position.y = (height - 0.6) * 0.5
	made.add_child(post)
	for part: Array in [["Cage", cage(size), iron], ["Lamp", bulb(size), Palette.solid(Palette.AMBER, 2.2)]]:
		var view := MeshInstance3D.new()
		view.name = part[0]
		view.mesh = part[1]
		view.material_override = part[2]
		view.position.y = height + size * 1.4
		made.add_child(view)
	for view: MeshInstance3D in made.get_children():
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


static func _cut_bulb(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, size * 0.5, size * 0.5, size * 1.1, 10, size * 0.3)
	return st.commit()


static func _cut_cage(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bar := Vector3(size * 0.09, size * 1.5, size * 0.09)
	for side in 4:
		var at := Vector3(size * 0.7, 0.0, 0.0).rotated(Vector3.UP, side * PI * 0.5)
		PropMeshes.bevel_box(st, at, bar, 0.005)
	PropMeshes.bevel_cyl(st, Vector3.UP * size * 0.8, size * 0.95, size * 0.25, size * 0.35, 10, 0.01)
	PropMeshes.bevel_cyl(st, Vector3.DOWN * size * 0.8, size * 0.75, size * 0.75, size * 0.16, 10, 0.01)
	PropMeshes.bevel_cyl(st, Vector3.DOWN * size * 1.15, size * 0.16, size * 0.16, size * 0.7, 6, 0.0)
	return st.commit()


# The outline of an edge-marker glyph as a slab `width` metres across and SHEET_M thick, so the
# sign in the world and the marker at the screen's edge are the same silhouette.
static func plate(glyph: String, width: float) -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_plate:%s:%.2f" % [glyph, width], _cut_plate.bind(glyph, width))


static func _cut_plate(glyph: String, width: float) -> ArrayMesh:
	var key: String = Icons.SHAPES.get(glyph, "disc")
	var values := _sample(func(p: Vector2) -> float: return Icons.distance(key, p))
	return _slab(values, width * 0.5 / _reach(values), SHEET_M * 0.5)


# Planks side by side with the shape sawn out of them, for a lantern to shine through.
static func board(glyph: String, width: float) -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_board:%s:%.2f" % [glyph, width], _cut_board.bind(glyph, width))


static func _cut_board(glyph: String, width: float) -> ArrayMesh:
	var key: String = Icons.SHAPES.get(glyph, "disc")
	var fit := SAWN / _reach(_sample(func(p: Vector2) -> float: return Icons.distance(key, p)))
	var values := _sample(func(p: Vector2) -> float:
		var d := maxf(maxf(absf(p.x), absf(p.y)) - 0.97, -Icons.distance(key, p / fit) * fit)
		for seam: float in [-0.5, 0.0, 0.5]:
			d = maxf(d, GAP - absf(p.y - seam))
		return d)
	return _slab(values, width * BOARD_MARGIN * 0.5, BOARD_M * 0.5)


# The same planks with nothing sawn out.
static func plain_board(width: float) -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_plain_board:%.2f" % width, _cut_plain_board.bind(width))


static func _cut_plain_board(width: float) -> ArrayMesh:
	var values := _sample(func(p: Vector2) -> float:
		var d := maxf(absf(p.x), absf(p.y)) - 0.97
		for seam: float in [-0.5, 0.0, 0.5]:
			d = maxf(d, GAP - absf(p.y - seam))
		return d)
	return _slab(values, width * BOARD_MARGIN * 0.5, BOARD_M * 0.5)


# A pennant's cloth: the hoist at x 0, streaming along +x to a swallow tail.
static func cloth(length: float, hoist: float) -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_cloth:%.2f:%.2f" % [length, hoist], _cut_cloth.bind(length, hoist))


static func _cut_cloth(length: float, hoist: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 24
	var rows := 6
	var at := func(column: int, row: int) -> Vector3:
		var share := float(column) / columns
		var x := share * length
		var y := (float(row) / rows - 0.5) * hoist * (1.0 - 0.62 * share)
		# The notch: the middle rows stop short, so the fly ends in two tails.
		x -= maxf(0.0, share - 0.75) * 4.0 * (1.0 - absf(float(row) / rows - 0.5) * 2.0) * length * 0.2
		return Vector3(x, y, 0.0)
	for column in columns:
		for row in rows:
			var quad: Array[Vector3] = [at.call(column, row), at.call(column + 1, row), at.call(column + 1, row + 1), at.call(column, row + 1)]
			for i in [0, 2, 1, 0, 3, 2]:
				st.set_normal(Vector3.BACK)
				st.add_vertex(quad[i])
	return st.commit()


static func _sample(distance: Callable) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	values.resize((CELLS + 1) * (CELLS + 1))
	for y in CELLS + 1:
		for x in CELLS + 1:
			var d: float = distance.call(Vector2(x, y) * (2.0 / CELLS) - Vector2.ONE)
			# The border stays outside the shape, so every outline closes.
			if x == 0 or y == 0 or x == CELLS or y == CELLS:
				d = maxf(d, 0.001)
			values[y * (CELLS + 1) + x] = d
	return values


# How far the shape reaches from the middle, in sampled units.
static func _reach(values: PackedFloat32Array) -> float:
	var reach := 0.1
	for y in CELLS + 1:
		for x in CELLS + 1:
			if values[y * (CELLS + 1) + x] <= 0.0:
				var p := Vector2(x, y) * (2.0 / CELLS) - Vector2.ONE
				reach = maxf(reach, maxf(absf(p.x), absf(p.y)))
	return reach


static func _slab(values: PackedFloat32Array, grow: float, half: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in CELLS:
		for x in CELLS:
			var corners: Array[Vector2] = []
			var d: Array[float] = []
			for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				corners.append((Vector2(x + step.x, y + step.y) * (2.0 / CELLS) - Vector2.ONE) * grow)
				d.append(values[(y + step.y) * (CELLS + 1) + x + step.x])
			var inside: Array[Vector2] = []
			var cut: Array[Vector2] = []
			var leaving_first := false
			for i in 4:
				var j := (i + 1) % 4
				if d[i] <= 0.0:
					inside.append(corners[i])
				if (d[i] <= 0.0) != (d[j] <= 0.0):
					var at := corners[i].lerp(corners[j], d[i] / (d[i] - d[j]))
					if cut.is_empty():
						leaving_first = d[i] <= 0.0
					inside.append(at)
					cut.append(at)
			for i in range(1, inside.size() - 1):
				_face(st, [inside[0], inside[i], inside[i + 1]], half, Vector3.BACK)
				_face(st, [inside[0], inside[i + 1], inside[i]], -half, Vector3.FORWARD)
			# Each cut edge runs from where the walk leaves the shape to where it comes back.
			if not cut.is_empty() and not leaving_first:
				cut.append(cut.pop_front())
			for i in range(0, cut.size() - 1, 2):
				_edge(st, cut[i], cut[i + 1], half)
	return st.commit()


# Godot draws clockwise faces: the corners come counter-clockwise from +z, so flip them here.
static func _face(st: SurfaceTool, points: Array, z: float, normal: Vector3) -> void:
	for i in [0, 2, 1]:
		st.set_normal(normal)
		st.add_vertex(Vector3(points[i].x, points[i].y, z))


# The cut edge from `from` to `to`, walking the shape with its inside on the left.
static func _edge(st: SurfaceTool, from: Vector2, to: Vector2, half: float) -> void:
	var along := to - from
	var out := Vector3(along.y, -along.x, 0.0).normalized()
	var quad := [Vector3(from.x, from.y, half), Vector3(to.x, to.y, half), Vector3(to.x, to.y, -half), Vector3(from.x, from.y, -half)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(out)
		st.add_vertex(quad[i])

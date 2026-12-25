extends RefCounted

# What stands before the bare rock under the edge a ball is thrown at, one kind for each row with a "front" field:
#   cloth    one slack arch of sailcloth, long at the corners and short over the lane;
#   planks   a bow of boards on posts that leans out over the gap;
#   hoops    iron bands that hold a split butte together.
# Every piece is a closed body from the solid edge out to its drawn face, and what is drawn is solid: it slants back to the
# rock above and below, so that no ball lies on it, hangs under it or slips behind it.
# An outline is a list of (metres out from the edge, metres down). It runs ever steeper, so a body is the hull of its ends.

const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const Cloth := preload("res://src/presentation/highdraft_cloth.gd")

const WORLD := 3
# A body reaches this far into the solid ground behind the edge.
const IN_M := 0.5
# How steeply a body goes back to the rock: metres down for each metre in.
const ABOVE := 1.2
const BELOW := 1.4

const STRIP_M := 5.0
const STRIP_CELLS := 4
const ROWS := 8
# How far the cloth keeps from the furthest that stone may stand out, and how deep a hem sags between two seams.
const CLEAR_M := 0.5
const HEM_SAG_M := 0.9
# No two neighbouring strips are of one length.
const RAGGED_M := 1.1

# Weavers' houses hang under a cloth with their roofs up in it: model, metres from its floor to the ridge, half its width.
const HOUSES := [["hd_weaver_house_a", 4.6, 3.7], ["hd_weaver_house_b", 7.2, 3.6], ["hd_weaver_house_c", 4.1, 3.0]]
# From the edge out to a house's middle, on to its face, and from its floor down to its beams.
const HOUSE_OUT_M := 3.2
const HOUSE_FACE_M := 2.8
const HOUSE_BEAMS_M := 0.5

const SPAN_M := 30.0
const BOARD_M := Vector2(1.5, 2.4)
const SEAM_M := 0.09
const BOARD_PROUD_M := 0.09
const POST_EVERY_M := 15.0
const POST_WIDE_M := 0.9
const POST_PROUD_M := 0.2
const RAIL_WIDE_M := 0.7
const BOLT_M := 0.26
const BOARD_TONES := [Color(1.0, 0.96, 0.9), Color(0.78, 0.7, 0.62), Color(0.58, 0.5, 0.43)]

# The stone between a hoop and the rock is the rock's own: how open it lies, no moss, not wet, its tone.
const CRAG := "res://assets/park/crag_rock.gdshader"
const PACKED := Color(0.85, 1.0, 0.0, 0.8)
const HOOP_STEPS := 72
const HOOP_TALL_M := 1.8
const PLATE_EVERY := 3
const PLATE_WIDE_M := 2.6
const PLATE_PROUD_M := 0.16


# The bodies alone. Draws nothing.
static func stand(parent: Node3D, park: Dictionary, ground: Callable) -> Node3D:
	var holder := Node3D.new()
	holder.name = "DeckFrontColliders"
	parent.add_child(holder)
	for row: Dictionary in _rows(park):
		var body := StaticBody3D.new()
		body.name = "DeckFrontCol_%s" % row["id"]
		holder.add_child(body)
		for piece: Dictionary in _pieces(row):
			for i in piece["u"].size() - 1:
				var points := PackedVector3Array()
				for k in 2:
					for p: Vector2 in _closed(piece["outlines"][i + k]):
						points.append(piece["at"].call(piece["u"][i + k], p))
				var shape := ConvexPolygonShape3D.new()
				shape.points = points
				var part := CollisionShape3D.new()
				part.shape = shape
				body.add_child(part)
		for seat: Transform3D in hoists(row, ground):
			stand_sheerlegs(holder, seat)
	return holder


static func draw(parent: Node3D, park: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "DeckFronts"
	parent.add_child(root)
	for row: Dictionary in _rows(park):
		match kind(row):
			"cloth":
				_draw_cloth(root, row)
			"planks":
				_draw_planks(root, row)
			"hoops":
				_draw_hoops(root, row)
	return root


static func _rows(park: Dictionary) -> Array:
	return park.get("park_rows", []).filter(func(row: Dictionary) -> bool: return row.has("front"))


static func kind(row: Dictionary) -> String:
	return String(row.get("front", {}).get("kind", ""))


# Where a row's hoists stand on the deck behind its edge.
static func hoists(row: Dictionary, ground: Callable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if not row.get("front", {}).has("hoists"):
		return out
	var f := ParkStamps.frame(row)
	var foot: Vector2 = f["at"] - f["along"] * f["length"] * 0.5
	for spot: Array in row["front"]["hoists"]:
		var p: Vector2 = foot + f["across"] * float(spot[0]) + f["along"] * float(spot[1])
		var turned := Basis(Vector3.UP, atan2(-f["along"].x, -f["along"].y))
		var low := INF
		for leg: Vector2 in [Vector2(-5.2, -0.45), Vector2(5.2, 0.45), Vector2(0.0, -10.6)]:
			var under := turned * Vector3(leg.x, 0.0, leg.y)
			low = minf(low, (ground.call(p.x + under.x, p.y + under.z, 0.0) as Vector3).y)
		out.append(Transform3D(turned, Vector3(p.x, low - 0.55, p.y)))
	return out


# The houses that hang before a row's edge, each a model and its place.
static func houses(row: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not row.get("front", {}).has("houses"):
		return out
	var along: Vector2 = ParkStamps.frame(row)["along"]
	for piece: Dictionary in _pieces(row):
		if piece.has("house"):
			var seat: Vector3 = piece["at"].call((piece["u"][0] + piece["u"][1]) * 0.5, Vector2(HOUSE_OUT_M, piece["floor"]))
			out.append({"model": piece["house"], "at": Transform3D(Basis(Vector3.UP, atan2(along.y, -along.x)), seat)})
	return out


# The three poles of hd_sheerlegs_40.
static func stand_sheerlegs(parent: Node3D, xf: Transform3D) -> void:
	var body := StaticBody3D.new()
	body.name = "SheerlegsCol"
	body.transform = xf
	parent.add_child(body)
	var poles := [
		[Vector3(-5.2, 1.15, -0.45), Vector3(0.55, 36.8, 0.32), 0.50],
		[Vector3(5.2, 1.15, 0.45), Vector3(-0.55, 36.8, -0.32), 0.50],
		[Vector3(0.0, 1.15, -10.6), Vector3(0.0, 36.8, -0.55), 0.44],
	]
	for pole: Array in poles:
		var a: Vector3 = pole[0]
		var b: Vector3 = pole[1]
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = float(pole[2])
		cap.height = a.distance_to(b)
		cs.shape = cap
		var up := (b - a).normalized()
		var side := up.cross(Vector3.FORWARD).normalized()
		if side.length() < 0.1:
			side = Vector3.RIGHT
		cs.transform = Transform3D(Basis(side, up, side.cross(up).normalized()), (a + b) * 0.5)
		body.add_child(cs)


# The bodies of a front. Each has `u`, places along the edge, one outline for each of them, and `at`, which gives the point
# for a `u` and a point of an outline.
static func _pieces(row: Dictionary) -> Array[Dictionary]:
	var front: Dictionary = row["front"]
	var at := _place(row)
	var out: Array[Dictionary] = []
	var half: float = ParkStamps.frame(row)["width"] * 0.5
	match kind(row):
		"cloth":
			var strips := int(roundf(half * 2.0 / STRIP_M))
			var wide := half * 2.0 / strips
			for s in strips:
				var middle := -half + (s + 0.5) * wide
				var deep := _cloth_m(front, middle, half) + RAGGED_M * (0.5 if s % 2 == 0 else -0.5)
				var piece := {"at": at, "u": [], "outlines": []}
				for i in STRIP_CELLS + 1:
					var share := float(i) / STRIP_CELLS
					piece["u"].append(-half + (s + share) * wide)
					piece["outlines"].append(_hanging(deep - HEM_SAG_M * (1.0 - sin(share * PI))))
				out.append(piece)
			for i in front.get("houses", []).size():
				var u := float(front["houses"][i])
				var house: Array = HOUSES[i % HOUSES.size()]
				var roof := _cloth_m(front, u, half)
				var face := HOUSE_OUT_M + HOUSE_FACE_M
				var walls := PackedVector2Array([Vector2(face, roof), Vector2(face, roof + float(house[1]) + HOUSE_BEAMS_M)])
				out.append({"at": at, "u": [u - float(house[2]), u + float(house[2])], "outlines": [walls, walls], "house": house[0], "floor": roof + float(house[1])})
		"planks":
			var spans := int(ceilf(half * 2.0 / SPAN_M))
			var outline := PackedVector2Array([Vector2.ZERO])
			for p: Array in front["outline_m"]:
				outline.append(Vector2(p[0], p[1]))
			var piece := {"at": at, "u": [], "outlines": []}
			for i in spans + 1:
				piece["u"].append(-half + half * 2.0 * i / spans)
				piece["outlines"].append(outline)
			out.append(piece)
		"hoops":
			for hoop: Array in front["hoops_m"]:
				var band := PackedVector2Array([Vector2(hoop[0], hoop[1] - HOOP_TALL_M * 0.5), Vector2(hoop[0], hoop[1] + HOOP_TALL_M * 0.5)])
				var piece := {"at": at, "u": [], "outlines": []}
				for i in HOOP_STEPS + 1:
					piece["u"].append(TAU * half * i / HOOP_STEPS)
					piece["outlines"].append(band)
				out.append(piece)
	return out


# The point `p.x` metres out from the edge and `p.y` metres under it, `u` metres along it.
static func _place(row: Dictionary) -> Callable:
	var f := ParkStamps.frame(row)
	var top: float = f["height"] - float(row.get("catch", {}).get("drop", 0.0))
	if row["stamp"] == "butte":
		var radius: float = f["width"] * 0.5
		return func(u: float, p: Vector2) -> Vector3:
			var at: Vector2 = f["at"] + Vector2.UP.rotated(u / radius) * (radius + p.x)
			return Vector3(at.x, top - p.y, at.y)
	var foot: Vector2 = f["at"] - f["along"] * f["length"] * 0.5
	return func(u: float, p: Vector2) -> Vector3:
		var at: Vector2 = foot + f["across"] * u - f["along"] * p.x
		return Vector3(at.x, top - p.y, at.y)


# How long the arch of cloth is `u` metres from the lane.
static func _cloth_m(front: Dictionary, u: float, half: float) -> float:
	return lerpf(float(front["mid_m"]), float(front["side_m"]), pow(absf(u) / half, 2.0))


# Cloth `deep` metres long, clear of the stone behind it.
static func _hanging(deep: float) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2.ZERO])
	for i in range(1, ROWS + 1):
		var down := deep * pow(float(i) / ROWS, 2.0)
		out.append(Vector2(Cloth.stone_out(down) + CLEAR_M * minf(down, 1.0), down))
	return out


# An outline and its way back into the rock at both ends.
static func _closed(outline: PackedVector2Array) -> PackedVector2Array:
	var first := outline[0]
	var last := outline[-1]
	var out := outline.duplicate()
	out.append(Vector2(-IN_M, last.y + (last.x + IN_M) * BELOW))
	out.append(Vector2(-IN_M, first.y - (first.x + IN_M) * ABOVE if first.x > 0.0 else 0.0))
	return out


# The faces `from` to `to` of a body between two places along the edge, each with the outline it has there.
static func _skin(tool: SurfaceTool, at: Callable, u0: float, u1: float, a: PackedVector2Array, b: PackedVector2Array, from: int, to: int) -> void:
	var long := 0.0
	for i in range(from, to):
		var j := (i + 1) % a.size()
		var way := (a[j] - a[i]).normalized()
		var out: Vector3 = at.call(u0, a[i] + Vector2(way.y, -way.x)) - at.call(u0, a[i])
		var next := long + a[i].distance_to(a[j])
		quad(tool, [at.call(u0, a[i]), at.call(u1, b[i]), at.call(u1, b[j]), at.call(u0, a[j])], out,
			[Vector2(u0, -long), Vector2(u1, -long), Vector2(u1, -next), Vector2(u0, -next)])
		long = next


# Four corners in order round the face, seen from the side `out` points to.
static func quad(tool: SurfaceTool, p: Array, out: Vector3, uv := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]) -> void:
	for corners: Array in [[0, 1, 2], [0, 2, 3]]:
		var normal: Vector3 = (p[corners[0]] - p[corners[2]]).cross(p[corners[0]] - p[corners[1]])
		if normal.length_squared() < 0.000001:
			continue
		if normal.dot(out) < 0.0:
			corners = [corners[0], corners[2], corners[1]]
		for k: int in corners:
			tool.set_uv(uv[k])
			tool.add_vertex(p[k])


# The flat end of a body.
static func _cap(tool: SurfaceTool, at: Callable, u: float, outline: PackedVector2Array, out: Vector3) -> void:
	var closed := _closed(outline)
	for i in range(1, closed.size() - 1):
		quad(tool, [at.call(u, closed[0]), at.call(u, closed[i]), at.call(u, closed[i + 1]), at.call(u, closed[i + 1])], out,
			[Vector2(u, -closed[0].y), Vector2(u, -closed[i].y), Vector2(u, -closed[i + 1].y), Vector2(u, -closed[i + 1].y)])


static func _tool(smooth := true) -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The cloth's shader reads how loose it hangs, every other finish a tint.
	tool.set_color(Color.BLACK if smooth else Color.WHITE)
	if not smooth:
		tool.set_smooth_group(-1)
	return tool


static func _show(root: Node3D, label: String, tool: SurfaceTool, material: Material) -> void:
	tool.generate_normals()
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = tool.commit()
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)


static func _finish(material: String, tint := Color.WHITE) -> Material:
	var finish := CampSurfaces.resolve(WORLD, material, tint != Color.WHITE)
	if tint != Color.WHITE:
		(finish as StandardMaterial3D).albedo_color *= tint
	return finish


static func _draw_cloth(root: Node3D, row: Dictionary) -> void:
	var f := ParkStamps.frame(row)
	var tool := _tool()
	for piece: Dictionary in _pieces(row):
		if piece.has("house"):
			continue
		var u: Array = piece["u"]
		var at: Callable = piece["at"]
		for i in u.size() - 1:
			var a := _closed(piece["outlines"][i])
			_skin(tool, at, u[i], u[i + 1], a, _closed(piece["outlines"][i + 1]), 0, a.size() - 2)
		tool.set_smooth_group(-1)
		var side: Vector3 = at.call(1.0, Vector2.ZERO) - at.call(0.0, Vector2.ZERO)
		_cap(tool, at, u[0], piece["outlines"][0], -side)
		_cap(tool, at, u[-1], piece["outlines"][-1], side)
		tool.set_smooth_group(0)
	_show(root, "Front_" + String(row["id"]), tool, Cloth.sailcloth(Vector4(0.0, 900.0, 1.0, 1.0), f["across"], f["along"], true))


static func _draw_planks(root: Node3D, row: Dictionary) -> void:
	var piece := _pieces(row)[0]
	var at: Callable = piece["at"]
	var outline: PackedVector2Array = piece["outlines"][0]
	var half: float = piece["u"][-1]
	var closed := _closed(outline)
	var side: Vector3 = at.call(1.0, Vector2.ZERO) - at.call(0.0, Vector2.ZERO)
	var dark := _tool(false)
	_skin(dark, at, -half, half, closed, closed, 0, closed.size() - 2)
	_cap(dark, at, -half, outline, -side)
	_cap(dark, at, half, outline, side)
	_show(root, "Front_" + String(row["id"]), dark, _finish("ash_beam", Color(0.3, 0.26, 0.23)))

	var boards: Array[SurfaceTool] = []
	for tone in BOARD_TONES:
		boards.append(_tool(false))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(row["id"])
	var u := -half
	var last := -1
	while u < half - 0.1:
		var wide := minf(rng.randf_range(BOARD_M.x, BOARD_M.y), half - u)
		var tone := (last + rng.randi_range(1, BOARD_TONES.size() - 1)) % BOARD_TONES.size()
		last = tone
		_bar(boards[tone], at, u + SEAM_M * 0.5, u + wide - SEAM_M * 0.5, outline, rng.randf_range(0.03, BOARD_PROUD_M))
		u += wide
	for i in boards.size():
		_show(root, "Boards_%s_%d" % [row["id"], i], boards[i], _finish("ash_planks", BOARD_TONES[i]))

	var posts := _tool(false)
	var bolts: Array[Transform3D] = []
	var count := int(roundf(half * 2.0 / POST_EVERY_M))
	for i in count + 1:
		var middle := clampf(-half + half * 2.0 * i / count, -half + POST_WIDE_M * 0.5, half - POST_WIDE_M * 0.5)
		_bar(posts, at, middle - POST_WIDE_M * 0.5, middle + POST_WIDE_M * 0.5, outline, POST_PROUD_M)
		for k in range(1, outline.size()):
			for back: float in [0.5, 1.3]:
				var way := (outline[k] - outline[k - 1]).normalized()
				bolts.append(_bolt(at, middle, outline[k] - way * back, way, POST_PROUD_M))
	for k in range(1, outline.size()):
		var way := (outline[k] - outline[k - 1]).normalized()
		_bar(posts, at, -half, half, PackedVector2Array([outline[k] - way * RAIL_WIDE_M, outline[k]]), POST_PROUD_M * 0.8)
	_show(root, "Posts_" + String(row["id"]), posts, _finish("ash_beam", Color(0.5, 0.43, 0.37)))
	_draw_bolts(root, String(row["id"]), bolts)


static func _draw_hoops(root: Node3D, row: Dictionary) -> void:
	var bands := _tool(false)
	var packing := _tool(false)
	packing.set_color(PACKED)
	var plates := _tool(false)
	var bolts: Array[Transform3D] = []
	for piece: Dictionary in _pieces(row):
		var u: Array = piece["u"]
		var at: Callable = piece["at"]
		var band: PackedVector2Array = piece["outlines"][0]
		var closed := _closed(band)
		var middle := (band[0] + band[1]) * 0.5
		for i in u.size() - 1:
			_skin(bands, at, u[i], u[i + 1], closed, closed, 0, 1)
			_skin(packing, at, u[i], u[i + 1], closed, closed, 1, 2)
			_skin(packing, at, u[i], u[i + 1], closed, closed, 3, 4)
			if i % PLATE_EVERY == 0:
				var plate := PackedVector2Array([band[0], band[1]])
				_bar(plates, at, u[i] - PLATE_WIDE_M * 0.5, u[i] + PLATE_WIDE_M * 0.5, plate, PLATE_PROUD_M)
				for x: float in [-0.9, 0.9]:
					for y: float in [-0.55, 0.55]:
						bolts.append(_bolt(at, u[i] + x, middle + Vector2(0.0, y), Vector2.DOWN, PLATE_PROUD_M))
	_show(root, "Front_" + String(row["id"]), bands, _finish("worn_iron", Color(0.62, 0.6, 0.6)))
	var stone := ShaderMaterial.new()
	stone.shader = load(CRAG)
	_show(root, "Packing_" + String(row["id"]), packing, stone)
	_show(root, "Plates_" + String(row["id"]), plates, _finish("riveted_plate", Color(0.6, 0.57, 0.55)))
	_draw_bolts(root, String(row["id"]), bolts)


# A bar that lies on an outline between two places along the edge.
static func _bar(tool: SurfaceTool, at: Callable, u0: float, u1: float, outline: PackedVector2Array, proud: float) -> void:
	var over := PackedVector2Array()
	for i in outline.size():
		var way := (outline[mini(i + 1, outline.size() - 1)] - outline[maxi(i - 1, 0)]).normalized()
		over.append(outline[i] + Vector2(way.y, -way.x) * proud)
	_skin(tool, at, u0, u1, over, over, 0, over.size() - 1)
	var side: Vector3 = at.call(u1, Vector2.ZERO) - at.call(u0, Vector2.ZERO)
	for i in outline.size() - 1:
		quad(tool, [at.call(u0, over[i]), at.call(u0, over[i + 1]), at.call(u0, outline[i + 1]), at.call(u0, outline[i])], -side)
		quad(tool, [at.call(u1, over[i]), at.call(u1, over[i + 1]), at.call(u1, outline[i + 1]), at.call(u1, outline[i])], side)
	for end: int in [0, outline.size() - 1]:
		var away: Vector3 = at.call(u0, outline[end]) - at.call(u0, outline[1 if end == 0 else end - 1])
		quad(tool, [at.call(u0, over[end]), at.call(u1, over[end]), at.call(u1, outline[end]), at.call(u0, outline[end])], away)


static func _bolt(at: Callable, u: float, p: Vector2, way: Vector2, proud: float) -> Transform3D:
	var normal := Vector2(way.y, -way.x)
	var origin: Vector3 = at.call(u, p + normal * proud)
	var up: Vector3 = (at.call(u, p + normal * (proud + 1.0)) - origin).normalized()
	var along: Vector3 = (at.call(u + 1.0, p) - at.call(u, p)).normalized()
	return Transform3D(Basis(along, up, along.cross(up)).orthonormalized(), origin)


static func _draw_bolts(root: Node3D, label: String, at: Array[Transform3D]) -> void:
	var head := CylinderMesh.new()
	head.top_radius = BOLT_M * 0.8
	head.bottom_radius = BOLT_M
	head.height = 0.16
	head.radial_segments = 6
	head.rings = 1
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = head
	many.instance_count = at.size()
	for i in at.size():
		many.set_instance_transform(i, at[i])
	var view := MultiMeshInstance3D.new()
	view.name = "Bolts_" + label
	view.multimesh = many
	view.material_override = _finish("cast_bronze")
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)

extends RefCounted

# What people tied to the high decks: landing curves of patched sailcloth (rows with a "catch" field), long cloths
# that hang over the bare cliff below them, rope and shackles along every edge a row calls "roped", and a cloth runner
# with flags at its end over every worn way a row gives a "runner". Also the marks in cloth.
# It follows the ground and carries no collision.

const ParkStamps := preload("res://src/world/park/park_stamps.gd")
const DeckGround := preload("res://src/world/park/deck_ground.gd")
const CampSurfaces := preload("res://src/presentation/camp_surfaces.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const DeckSails := preload("res://src/presentation/deck_sails.gd")
const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const SAILCLOTH := preload("res://assets/materials/highdraft/sailcloth.gdshader")
const RUNNER := preload("res://assets/materials/highdraft/runner_cloth.gdshader")
const WEAVE := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png"
const KIT := "res://assets/models/world_three/"

const WORLD := 3
const TILE_M := 20.0
const CELL_M := 2.0
const STRIP_M := 5.0
# The ground still bends this far beside a road that hangs between two decks. The cloth ends there.
const BESIDE_ROAD_M := 2.0
# How high the planks of an edge lie over the deck. Round a hole the rock comes up between them, so they lie higher.
const EDGE_UP_M := 0.06
const HOLE_EDGE_UP_M := 0.11
const EDGE_WIDE_M := 3.0
# The deck cuts the corners of a hole at a slant. Boards lie there, just under the planks beside them, on the deck as it
# is measured this far out from the corner.
const CORNER_OUT_M := Vector2(5.0, 1.0)
const CORNER_UNDER_M := 0.02
const LIFT_M := 0.14
const FOOT_M := 4.0
# Sheet and spar end where the ground ends, for they must hold a ball. The ground is cut in cells, so that is up to
# three metres in from the foot. It holds as long as it lies no further than this under the curve.
const HOLDS_M := 0.25
const END_STEP_U_M := 0.5
const END_STEP_V_M := 0.25
# The spar piece: from its middle out to its rope, and half its length.
const SPAR_OUT_M := 1.33
const SPAR_HALF_M := 10.0
# The piece brings a strip of canvas for its rope to be sewn to. It reaches down no further than this. A landing sheet is
# that cloth itself, and the strip would lie on it as a grey band.
const SPAR_STRIP_M := 0.4
# The cloths below hang clear of the spar on ropes. Their top hem lies this far out from the foot and this far down.
const HANG_OUT_M := 2.7
const HANG_UNDER_M := 0.8
const HANG_TIE_IN_M := 0.2
const HANG_M := Vector2(3.5, 9.0)
# How far it keeps from the furthest that stone may stand out there.
const HANG_CLEAR_M := 0.5
const HANG_ROWS := 8
const HANG_CELLS := 6  # across one strip
const LANDING_SHARE := 0.62
# A curve that runs right round a deck is sewn from this many sheets.
const RING_SHEETS := 8
const MAST_OUT_M := 2.6
const CREAM := Color(0.94, 0.87, 0.72)
const SAIL_STRIP_M := 2.2
const MAST_ROPE_M := 24.5
const ROPE_M := 0.18
const ROPE_COLOUR := Color("4a3b2e")
# Keys are names of ways used in saved layouts, not names of colours.
const RUNNER_COLOURS := {"madder": Color("c4a676"), "indigo": Color("c7bca2"), "ochre": Color("b3986e")}
const RUNNER_MARKS := ["chevron", "diamond", "bar"]
# It lies clear of the ground's own facets, and starts where the ways have parted.
const RUNNER_LIFT_M := 0.16
const RUNNER_STEP_M := 2.0
const RUNNER_FROM_M := 14.0
const RUNNER_CELLS := 4
const RUNNER_SPARE_M := 2.0
# "dent": a mat a ball came down on. "patch": one new square on old cloth. "split_sail": a torn sail on a mast.
const TRACE_M := {"dent": Vector2(7.0, 13.0), "patch": Vector2(9.0, 9.0), "split_sail": Vector2(5.0, 14.0)}
const TRACE_DENT := Vector4(0.0, 6.5, 1.15, 3.0)
const SPLIT_LEAN := 0.16
const FLAG_BACK_M := 5.0
const FLAG_ASIDE_M := 9.5
const FLAG_M := Vector2(3.2, 13.0)
const FLAG_UP_M := 19.5


static func build(parent: Node3D, map, ground: Callable) -> Node3D:
	for piece: Callable in pieces(parent, map, ground):
		piece.call()
	return parent.get_node("HighdraftCloth")


# Puts the bare cloth under `parent` and hands out its pieces, in the order they are sewn.
static func pieces(parent: Node3D, map, ground: Callable) -> Array[Callable]:
	var root := Node3D.new()
	root.name = "HighdraftCloth"
	parent.add_child(root)
	var sails := DeckSails.new()
	root.add_child(sails)
	var kit := {}
	var ropes: Array[Transform3D] = []
	var rows: Array = map.park.get("park_rows", [])
	# Cloth and planks that end at a terrace run on into the foot of its wall.
	var deck := DeckGround.without_terraces(rows, ground)
	var roads := rows.filter(func(row: Dictionary) -> bool:
		var lay: Dictionary = row.get("lay", {})
		return not lay.is_empty() and lay.get("blend_m", 1.0) == 0.0)
	root.set_meta("roads", roads)
	var out: Array[Callable] = []
	for row: Dictionary in rows:
		if String(row["stamp"]) == "butte" and row.has("catch"):
			for k in RING_SHEETS:
				out.append_array(_ring_sheet(k, root, row, deck, kit, ropes))
		elif row.has("catch"):
			out.append_array(_apron(root, row, deck, _landing(row, map.park.get("wear_rows", [])), kit, ropes, sails))
		if row.get("hem", false):
			out.append(_bare_end.bind(root, row, deck, ropes))
		if row.get("roped", false):
			out.append(_edge.bind(row, deck, kit))
	for row: Dictionary in map.park.get("wear_rows", []):
		if row.has("runner"):
			out.append(_runner.bind(root, row, ground, kit))
	for row: Dictionary in map.park.get("trace_rows", []):
		if TRACE_M.has(row["kind"]):
			out.append(_trace.bind(root, row, ground, kit))
	out.append(_place_kit.bind(root, kit))
	out.append(_ropes.bind(root, ropes))
	return out


static func _edge(row: Dictionary, ground: Callable, kit: Dictionary) -> void:
	var edge := edge_pieces(row, ground)
	for piece: String in edge:
		kit[piece] = (kit.get(piece, [] as Array[Transform3D]) as Array[Transform3D]) + edge[piece]


static func _place_kit(root: Node3D, kit: Dictionary) -> void:
	for piece: String in kit:
		_place(root, piece, kit[piece])


static func _y(ground: Callable, at: Vector2) -> float:
	return (ground.call(at.x, at.y, 0.0) as Vector3).y


# Where a worn track crosses the far edge of the curve, measured across it. That is where balls come in.
static func _landing(row: Dictionary, tracks: Array) -> float:
	var f := ParkStamps.frame(row)
	var edge: Vector2 = f["at"] + f["along"] * f["length"] * 0.5
	var best := 0.0
	var near := 24.0
	for track: Dictionary in tracks:
		var p := Vector2(float(track["points"][0][0]), float(track["points"][0][1])) - edge
		if absf(p.dot(f["along"])) < near:
			near = absf(p.dot(f["along"]))
			best = p.dot(f["across"])
	return best


static func _apron(root: Node3D, row: Dictionary, ground: Callable, landing: float, kit: Dictionary, ropes: Array[Transform3D], sails: DeckSails) -> Array[Callable]:
	var f := ParkStamps.frame(row)
	var along: Vector2 = f["along"]
	var across: Vector2 = f["across"]
	var foot: Vector2 = f["at"] - along * f["length"] * 0.5
	var lie := func(u: float, v: float) -> Vector2: return foot + across * u + along * v
	var sheet := {}
	var out := _sheet(sheet, root, row, ground, landing, kit, ropes, f["length"], f["width"], lie, String(row["id"]))
	out.append(_masts.bind(sheet, f, ground, kit, ropes, sails))
	return out


# The two masts at the far corners of a landing curve, with their sails and stays.
static func _masts(sheet: Dictionary, f: Dictionary, ground: Callable, kit: Dictionary, ropes: Array[Transform3D], sails: DeckSails) -> void:
	var along: Vector2 = f["along"]
	var across: Vector2 = f["across"]
	var half: float = f["width"] * 0.5
	var foot: Vector2 = f["at"] - along * f["length"] * 0.5
	var at: Callable = sheet["at"]
	var spar: float = sheet["end"] + SPAR_OUT_M
	var linen := _material(Vector4(0.0, 900.0, 1.0, 1.0), across, along)
	linen.set_shader_parameter("strip_m", SAIL_STRIP_M)
	for colour: String in ["canvas", "ochre"]:
		linen.set_shader_parameter(colour, CREAM)
	for side: float in [-1.0, 1.0]:
		var beside: Vector2 = foot + along * (f["length"] + 4.0) + across * side * (half - 1.0)
		var base := _y(ground, beside) - 1.0
		beside += across * side * (1.0 + MAST_OUT_M)
		var mast := Vector3(beside.x, base, beside.y)
		_add(kit, "hd_mast", Transform3D(Basis.IDENTITY, mast))
		sails.hang(mast, across * side, linen)
		ropes.append(_rope(mast + Vector3.UP * MAST_ROPE_M, at.call(side * half, spar)))
		ropes.append(_rope(mast + Vector3.UP * MAST_ROPE_M, at.call(side * (half - 20.0), spar)))


# One sheet of the same curve all the way round a deck.
static func _ring_sheet(k: int, root: Node3D, row: Dictionary, ground: Callable, kit: Dictionary, ropes: Array[Transform3D]) -> Array[Callable]:
	var f := ParkStamps.frame(row)
	var radius: float = f["width"] * 0.5
	var middle := TAU * k / RING_SHEETS
	var lie := func(u: float, v: float) -> Vector2: return f["at"] + Vector2.UP.rotated(middle - u / radius) * (radius - v)
	return _sheet({}, root, row, ground, 0.0, kit, ropes, ParkStamps.butte_side_m(f), TAU * radius / RING_SHEETS, lie, "%s_%d" % [row["id"], k])


# One sheet of a landing curve and the cloths that hang below its foot. `lie` gives the place `u` metres along the edge
# from the sheet's middle and `v` metres in from the foot. The first piece puts `at` into `sheet`, the same place on the sheet
# itself, and `end`, the `v` where sheet and spar end.
static func _sheet(sheet: Dictionary, root: Node3D, row: Dictionary, ground: Callable, landing: float, kit: Dictionary, ropes: Array[Transform3D], length: float, width: float, lie: Callable, label: String) -> Array[Callable]:
	var along: Vector2 = (lie.call(0.0, 1.0) - lie.call(0.0, 0.0)).normalized()
	var across: Vector2 = (lie.call(1.0, 0.0) - lie.call(-1.0, 0.0)).normalized()
	var material := _material(Vector4(landing, length * LANDING_SHARE, 7.0, length * 0.27), across, along)
	var at := func(u: float, v: float) -> Vector3:
		var p: Vector2 = lie.call(u, maxf(v, 0.0))
		var y := _y(ground, p)
		if v < FOOT_M:
			# The ground falls away in steps along the foot. The cloth keeps to the curve, from where the ground still has it:
			# further in, a dish in the deck may have lowered it.
			var drop := ParkStamps.catch_rise(row["catch"], FOOT_M / length, length) - ParkStamps.catch_rise(row["catch"], maxf(v, 0.0) / length, length)
			y = maxf(y, _y(ground, lie.call(u, FOOT_M)) - drop)
		y += LIFT_M
		if v < 0.0:
			p = lie.call(u, v)
			y += v * float(row["catch"]["foot_slope"])
		return Vector3(p.x, y, p.y)
	sheet["at"] = at
	sheet["roads"] = root.get_meta("roads", [])
	return [_sew.bind(sheet, root, ground, length, width, label, material),
		func() -> void: _hang(root, at, lie, width, sheet["end"], label, material, ropes),
		_spars.bind(sheet, lie, length, width, kit)]


static func _sew(sheet: Dictionary, root: Node3D, ground: Callable, length: float, width: float, label: String, material: ShaderMaterial) -> void:
	var at: Callable = sheet["at"]
	var half := width * 0.5
	var end := _ground_end(at, ground, half)
	sheet["end"] = end
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var long_cells := int(ceilf((length - end) / CELL_M))
	var wide_cells := int(ceilf(width / CELL_M))
	var roads: Array = sheet["roads"]
	var bare := {}
	for j in long_cells + 1:
		var v := minf(end + j * CELL_M, length)
		for i in wide_cells + 1:
			var u := minf(-half + i * CELL_M, half)
			cloth.set_uv(Vector2(u, v))
			cloth.set_color(Color.BLACK)
			var corner: Vector3 = at.call(u, v)
			cloth.add_vertex(corner)
			if DeckGround.on_road(roads, Vector2(corner.x, corner.z), BESIDE_ROAD_M):
				bare[j * (wide_cells + 1) + i] = true
	_weld(cloth, wide_cells, long_cells, 0, bare)
	_show(root, "Sheet_" + label, cloth, material)


static func _spars(sheet: Dictionary, lie: Callable, length: float, width: float, kit: Dictionary) -> void:
	var at: Callable = sheet["at"]
	var end: float = sheet["end"]
	var tiles := _tiles(width)
	# As long as its share of the edge, so that the last one does not stand out past the side.
	var stretch := Vector3(width / tiles.size() / TILE_M, 1.0, 1.0)
	for u in tiles:
		# Round a deck the ends of a straight spar would stand out over the curve.
		var bow: float = maxf(0.0, ((lie.call(u, 0.0) - lie.call(u + SPAR_HALF_M, 0.0)) as Vector2).dot(_out(lie, u)))
		var low: Vector3 = at.call(u, end + SPAR_OUT_M + bow)
		var high: Vector3 = at.call(u, length - 1.0)
		var out := _out(lie, u)
		var edge: Vector2 = (lie.call(u + 1.0, 0.0) - lie.call(u - 1.0, 0.0)).normalized()
		if not _across_road(sheet["roads"], low, edge):
			_add(kit, "hd_canvas_edge", _seat(low, edge, out, -_pitch(at, u, end + bow), _slant(at, u, end + bow)).scaled_local(stretch))
		if not _across_road(sheet["roads"], high, edge):
			_add(kit, "hd_canvas_edge", _seat(high, edge, -out, _pitch(at, u, length - 2.0), _slant(at, u, length - 1.0)).scaled_local(stretch))


# Whether a spar that lies along `edge` with its middle at `at` would bar a hanging road.
static func _across_road(roads: Array, at: Vector3, edge: Vector2) -> bool:
	return [-1.0, 0.0, 1.0].any(func(way: float) -> bool: return DeckGround.on_road(roads, Vector2(at.x, at.z) + edge * way * SPAR_HALF_M, BESIDE_ROAD_M))


# The cloths of uneven length that hang down before an edge, each on its own ropes. `at` and `lie` as for a sheet, `end` is the
# `v` their ropes are tied at.
static func _hang(root: Node3D, at: Callable, lie: Callable, width: float, end: float, label: String, material: ShaderMaterial, ropes: Array[Transform3D]) -> void:
	var half := width * 0.5
	var hung := SurfaceTool.new()
	hung.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := 0
	var strips := int(floorf(width / STRIP_M))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(label)
	var next := 0
	var drop := 0.0
	while next < strips:
		var wide := mini(rng.randi_range(1, 3), strips - next)
		var left := -half + next * STRIP_M
		# No two neighbours of one length.
		var last := drop
		while absf(drop - last) < 1.8 or drop == 0.0:
			drop = rng.randf_range(HANG_M.x, HANG_M.y)
		var tail := rng.randf_range(-0.3, 0.3)
		# What a cloth hangs from is the same all the way down.
		var tops: Array[Vector3] = []
		var rims: Array[Vector3] = []
		var outs: Array[Vector2] = []
		for i in wide * HANG_CELLS + 1:
			var u := left + float(i) / (wide * HANG_CELLS) * wide * STRIP_M
			tops.append(_hem(at, u))
			rims.append(at.call(u, 0.0))
			outs.append(_out(lie, u))
		for j in HANG_ROWS + 1:
			var down := float(j) / HANG_ROWS
			for i in wide * HANG_CELLS + 1:
				var share := float(i) / (wide * HANG_CELLS)
				var top := tops[i]
				var rim := rims[i]
				var out := outs[i]
				# One side hangs lower, and between the seams the hem sags in a slack curve.
				var ragged := 1.0 - down * (absf(tail) * 0.5 - tail * (share - 0.5) + 0.2 * (1.0 - absf(sin(share * wide * PI))))
				var bulge := sin(down * PI) * 0.8 + down * 0.7
				bulge = maxf(bulge, _stone_out(rim.y - top.y + drop * down * ragged) + HANG_CLEAR_M * (1.0 + down * down) - HANG_OUT_M)
				hung.set_uv(Vector2(left + share * wide * STRIP_M, -HANG_OUT_M - drop * down * ragged))
				hung.set_color(Color(down, 0.0, 0.0))
				hung.add_vertex(top + Vector3(out.x, 0.0, out.y) * bulge + Vector3.DOWN * drop * down * ragged)
		for i in wide:
			ropes.append(_rope(_hem(at, left + i * STRIP_M), _hem(at, left + (i + 1) * STRIP_M)))
		for i in wide + 1:
			var u := left + clampf(i * STRIP_M, HANG_TIE_IN_M, wide * STRIP_M - HANG_TIE_IN_M)
			ropes.append(_rope(at.call(u, end), _hem(at, u)))
		_weld(hung, wide * HANG_CELLS, HANG_ROWS, first)
		first += (wide * HANG_CELLS + 1) * (HANG_ROWS + 1)
		next += wide
	_show(root, "Hung_" + label, hung, material)


# The low end of a deck with no landing curve before it.
static func _bare_end(root: Node3D, row: Dictionary, ground: Callable, ropes: Array[Transform3D]) -> void:
	var f := ParkStamps.frame(row)
	var along: Vector2 = f["along"]
	var across: Vector2 = f["across"]
	var rim: Vector2 = f["at"] - along * f["length"] * 0.5
	var lie := func(u: float, v: float) -> Vector2: return rim + across * u + along * v
	var at := func(u: float, v: float) -> Vector3:
		var p: Vector2 = lie.call(u, v)
		return Vector3(p.x, _y(ground, lie.call(u, maxf(v, CELL_M))) + LIFT_M, p.y)
	_hang(root, at, lie, f["width"], 0.0, String(row["id"]), _material(Vector4(0.0, 0.0, 7.0, 1.0), across, along), ropes)


# The least `v` from which on the ground lies under the whole width of a sheet.
static func _ground_end(at: Callable, ground: Callable, half: float) -> float:
	var end := 0.0
	for i in int(half * 2.0 / END_STEP_U_M) + 1:
		while end < FOOT_M:
			var p: Vector3 = at.call(-half + i * END_STEP_U_M, end)
			if p.y - LIFT_M - _y(ground, Vector2(p.x, p.z)) <= HOLDS_M:
				break
			end += END_STEP_V_M
	return end


# The top hem of the cloths that hang below a sheet.
static func _hem(at: Callable, u: float) -> Vector3:
	return at.call(u, -HANG_OUT_M) + Vector3.DOWN * HANG_UNDER_M


# The furthest that the rock under a deck stands out from its rim, this deep below it: most_out() of tools/park_crags.py.
static func _stone_out(deep: float) -> float:
	return minf(9.0, 0.3 + 1.9 * sqrt(maxf(deep, 0.0)))


# The way out over the foot of a sheet.
static func _out(lie: Callable, u: float) -> Vector2:
	return (lie.call(u, 0.0) - lie.call(u, 1.0)).normalized()


# A cloth laid along the worn way, and two flags to roll out between where it ends.
static func _runner(root: Node3D, row: Dictionary, ground: Callable, kit: Dictionary) -> void:
	var curve := GroundTraces.way(row["points"])
	var half: float = (float(row["width_m"]) + RUNNER_SPARE_M) * 0.5
	var material := ShaderMaterial.new()
	material.shader = RUNNER
	material.set_shader_parameter("weave", load(WEAVE))
	material.set_shader_parameter("cloth", RUNNER_COLOURS[String(row["runner"]["colour"])])
	material.set_shader_parameter("mark", RUNNER_MARKS.find(String(row["runner"]["mark"])))
	material.set_shader_parameter("half_width", half)
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var end := curve.get_baked_length()
	var long := int((end - RUNNER_FROM_M) / RUNNER_STEP_M)
	for j in long + 1:
		var far := RUNNER_FROM_M + j * RUNNER_STEP_M
		var at := curve.sample_baked(far)
		var way := (curve.sample_baked(minf(far + 1.0, end)) - curve.sample_baked(maxf(far - 1.0, 0.0))).normalized()
		var across := Vector2(way.y, -way.x)
		for i in RUNNER_CELLS + 1:
			var u := (float(i) / RUNNER_CELLS * 2.0 - 1.0) * half
			var p := at + across * u
			sheet.set_uv(Vector2(u, far))
			sheet.set_color(Color.BLACK)
			sheet.add_vertex(Vector3(p.x, _y(ground, p) + RUNNER_LIFT_M, p.y))
	_weld(sheet, RUNNER_CELLS, long)
	_show(root, "Runner_" + String(row["id"]), sheet, material)

	var last := curve.sample_baked(end - FLAG_BACK_M)
	var out := (curve.sample_baked(end) - last).normalized()
	var beside := Vector2(out.y, -out.x)
	var flag_cloth := material.duplicate() as ShaderMaterial
	flag_cloth.set_shader_parameter("half_width", FLAG_M.x * 0.5)
	flag_cloth.set_shader_parameter("mark_step", 4.3)
	for side: float in [-1.0, 1.0]:
		var foot := last + beside * side * FLAG_ASIDE_M
		var mast := Vector3(foot.x, _y(ground, foot) - 0.3, foot.y)
		_add(kit, "hd_mast", Transform3D(Basis.IDENTITY, mast))
		var flag := SurfaceTool.new()
		flag.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j in 9:
			var down := j / 8.0
			for i in 3:
				var u := (i * 0.5 - 0.5) * FLAG_M.x
				var p := foot + beside * side * (0.5 + FLAG_M.x * 0.5 + u)
				flag.set_uv(Vector2(u, down * FLAG_M.y))
				flag.set_color(Color(down * 0.9, 0.0, 0.0))
				flag.add_vertex(Vector3(p.x, mast.y + FLAG_UP_M - down * FLAG_M.y, p.y))
		_weld(flag, 2, 8)
		_show(root, "Flag_%s_%s" % [row["id"], "a" if side < 0.0 else "b"], flag, flag_cloth)


# Small things that give a secret away to whoever looks.
static func _trace(root: Node3D, row: Dictionary, ground: Callable, kit: Dictionary) -> void:
	var kind := String(row["kind"])
	var size: Vector2 = TRACE_M[kind]
	var at := Vector2(float(row["at"][0]), float(row["at"][1]))
	var yaw := deg_to_rad(float(row["yaw_deg"]))
	var along := Vector2(sin(yaw), cos(yaw))
	var across := Vector2(along.y, -along.x)
	if kind == "split_sail":
		var foot := _y(ground, at) - 0.3
		_add(kit, "hd_mast", Transform3D(Basis.IDENTITY, Vector3(at.x, foot, at.y)))
		var hem_mat := StandardMaterial3D.new()
		hem_mat.albedo_color = Color(0.54, 0.44, 0.35)
		hem_mat.albedo_texture = load("res://assets/textures/pbr/w3_tarred_rope_albedo.png") as Texture2D
		hem_mat.normal_enabled = true
		hem_mat.normal_texture = load("res://assets/textures/pbr/w3_tarred_rope_normal.png") as Texture2D
		hem_mat.normal_scale = 0.85
		hem_mat.roughness = 0.90
		hem_mat.roughness_texture = load("res://assets/textures/pbr/w3_tarred_rope_roughness.png") as Texture2D
		hem_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		hem_mat.uv1_triplanar = true
		hem_mat.uv1_scale = Vector3.ONE * 1.6
		hem_mat.metallic = 0.0
		var fray_mat := _split_sail_material(false)
		for side: float in [-1.0, 1.0]:
			var torn := _split_sail_material(true, side < 0.0)
			var half := SurfaceTool.new()
			half.begin(Mesh.PRIMITIVE_TRIANGLES)
			var rows := 16
			var cols := 5
			var grid := []
			for j in rows + 1:
				var down := float(j) / float(rows)
				var row_pts: Array[Vector3] = []
				for i in cols + 1:
					var share := float(i) / float(cols)
					# Organic irregular tear along the inner split edge (share == 0).
					var jag := (0.42 * sin(down * 17.3 + side * 1.1) + 0.24 * sin(down * 37.9 - side * 2.4)) * (1.0 - share)
					var u := side * (0.28 + size.x * share * (1.0 - 0.25 * down) + down * size.y * SPLIT_LEAN + jag * (0.35 + 0.65 * down))
					var wy := foot + FLAG_UP_M - down * size.y * (1.0 - 0.18 * share)
					var wp := Vector3(at.x + across.x * u, wy, at.y + across.y * u)
					half.set_uv(Vector2(share, down))
					half.set_color(Color(down, 0.0, 0.0))
					half.add_vertex(wp)
					row_pts.append(wp)
				grid.append(row_pts)
			_weld(half, cols, rows)
			_show(root, "Trace_%s_%s" % [row["id"], "a" if side < 0.0 else "b"], half, torn)

			# Frayed ochre thread ribbons rooted firmly inside the torn canvas edge.
			var fray := SurfaceTool.new()
			fray.begin(Mesh.PRIMITIVE_TRIANGLES)
			for t_idx in 14:
				var fdown := 0.05 + 0.90 * float(t_idx) / 13.0
				var rj := clampi(roundi(fdown * float(rows)), 0, rows)
				var base_edge: Vector3 = grid[rj][0]
				var root_in := base_edge + Vector3(across.x * side * 0.48, 0.0, across.y * side * 0.48)
				var flen := 0.85 + 0.65 * absf(sin(float(t_idx) * 3.7 + side * 1.9))
				var fw := 0.036 + 0.022 * absf(cos(float(t_idx) * 5.3))
				var dir_u := -side
				var sag := -0.45 - 0.35 * absf(sin(float(t_idx) * 2.1))
				var tip := root_in + Vector3(across.x * dir_u * flen, sag * flen, across.y * dir_u * flen)
				var perp := Vector3(0.0, fw, 0.0)
				fray.set_uv(Vector2(0.02, fdown))
				fray.set_color(Color(fdown, 1.0, 0.0))
				fray.add_vertex(root_in + perp)
				fray.set_uv(Vector2(0.02, fdown))
				fray.set_color(Color(fdown, 1.0, 0.0))
				fray.add_vertex(root_in - perp)
				fray.set_uv(Vector2(0.0, fdown))
				fray.set_color(Color(minf(1.0, fdown + 0.08), 1.0, 0.0))
				fray.add_vertex(tip)
			_show(root, "Trace_%s_fray_%s" % [row["id"], "a" if side < 0.0 else "b"], fray, fray_mat)

			# Dark tarred hem rope sewn along top, outer vertical edge, and lower hem.
			var hem := SurfaceTool.new()
			hem.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in cols:
				_add_hem_seg(hem, grid[0][i], grid[0][i + 1], 0.08)
				_add_hem_seg(hem, grid[rows][i], grid[rows][i + 1], 0.08)
			for j in rows:
				_add_hem_seg(hem, grid[j][cols], grid[j + 1][cols], 0.085)
			_show(root, "Trace_%s_hem_%s" % [row["id"], "a" if side < 0.0 else "b"], hem, hem_mat)
		return
	var material: ShaderMaterial
	if kind == "dent":
		material = _material(TRACE_DENT, across, along)
	else:
		material = ShaderMaterial.new()
		material.shader = RUNNER
		material.set_shader_parameter("weave", load(WEAVE))
		material.set_shader_parameter("cloth", RUNNER_COLOURS["ochre"])
		material.set_shader_parameter("mark", RUNNER_MARKS.find("diamond"))
		material.set_shader_parameter("mark_step", size.y)
		material.set_shader_parameter("half_width", size.x * 0.5)
	var mat := SurfaceTool.new()
	mat.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 7:
		for i in 5:
			var u := (i / 4.0 - 0.5) * size.x
			var v := j / 6.0 * size.y
			var p := at + across * u + along * (v - size.y * 0.5)
			mat.set_uv(Vector2(u, v))
			mat.set_color(Color.BLACK)
			mat.add_vertex(Vector3(p.x, _y(ground, p) + RUNNER_LIFT_M, p.y))
	_weld(mat, 4, 6)
	_show(root, "Trace_" + String(row["id"]), mat, material)


# The planks along the edge of a deck or round a hole in it: where each piece of the kit lies.
static func edge_pieces(row: Dictionary, ground: Callable) -> Dictionary:
	var kit := {}
	var f := ParkStamps.frame(row)
	# The rim of a hole looks inward.
	var turn := signf(float(f["height"]))
	var up := EDGE_UP_M if turn > 0.0 else HOLE_EDGE_UP_M
	for side in [[f["along"], f["length"], f["width"]], [-f["along"], f["length"], f["width"]], [f["across"], f["width"], f["length"]], [-f["across"], f["width"], f["length"]]]:
		var out: Vector2 = side[0]
		var tangent := Vector2(out.y, -out.x)
		for u in _tiles(side[2]):
			var p: Vector2 = f["at"] + out * (float(side[1]) * 0.5 - 0.6 * turn + (1.6 if turn < 0.0 else 0.0)) + tangent * u
			var a := _y(ground, p - tangent * 8.0)
			var b := _y(ground, p + tangent * 8.0)
			# Round a hole they follow the deck across their width too, or the net's rings would sink into them.
			var climb := (_y(ground, p) - _y(ground, p + out * EDGE_WIDE_M)) / EDGE_WIDE_M if turn < 0.0 else 0.0
			var seat := _seat(Vector3(p.x, (a + b) * 0.5 + up, p.y), tangent, out * turn, climb, (b - a) / 16.0)
			_add(kit, "hd_deck_edge", seat)
			# The ground beside a hole is cut away in squares of two metres. More boards reach over that.
			if turn < 0.0:
				_add(kit, "hd_deck_back", seat)
	if turn < 0.0:
		_corners(f, ground, kit)
	return kit


# Boards over the four corners of a hole. They end at the lip of the deck, so a ball that lies on them is carried.
static func _corners(f: Dictionary, ground: Callable, kit: Dictionary) -> void:
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var across: Vector2 = f["across"] * sx
			var along: Vector2 = f["along"] * sz
			var corner: Vector2 = f["at"] + across * f["width"] * 0.5 + along * f["length"] * 0.5
			# The deck there, as a plane through three places beside the hole.
			var far := _y(ground, corner + (across + along) * CORNER_OUT_M.x)
			var one := _y(ground, corner + across * CORNER_OUT_M.x + along * CORNER_OUT_M.y)
			var other := _y(ground, corner + across * CORNER_OUT_M.y + along * CORNER_OUT_M.x)
			var step_m := CORNER_OUT_M.x - CORNER_OUT_M.y
			var slope: Vector2 = across * (far - other) / step_m + along * (far - one) / step_m
			var y := far - slope.dot((across + along) * CORNER_OUT_M.x)
			var inward := -(across + along).normalized()
			var tangent := Vector2(inward.y, -inward.x)
			_add(kit, "hd_deck_corner", _seat(Vector3(corner.x, y + HOLE_EDGE_UP_M - CORNER_UNDER_M, corner.y), tangent, inward, slope.dot(inward), slope.dot(tangent)))


static func _tiles(width: float) -> Array[float]:
	var count := maxi(1, roundi(width / TILE_M))
	var out: Array[float] = []
	for i in count:
		out.append(-width * 0.5 + (i + 0.5) * width / count)
	return out


static func _pitch(at: Callable, u: float, v: float) -> float:
	return ((at.call(u, v + 1.0) as Vector3).y - (at.call(u, v) as Vector3).y)


# How much a sheet climbs along its edge.
static func _slant(at: Callable, u: float, v: float) -> float:
	return ((at.call(u + 8.0, v) as Vector3).y - (at.call(u - 8.0, v) as Vector3).y) / 16.0


# x runs along the edge, z points out over it. `climb` is the slope the way it points, `lean` the slope along the edge.
static func _seat(at: Vector3, tangent: Vector2, out: Vector2, climb := 0.0, lean := 0.0) -> Transform3D:
	var x := Vector3(tangent.x, lean, tangent.y).normalized()
	var z := Vector3(out.x, 0.0, out.y)
	if z.cross(x).y < 0.0:
		x = -x
	z = (z + Vector3.UP * climb).normalized()
	var y := z.cross(x).normalized()
	return Transform3D(Basis(x, y, x.cross(y).normalized()), at)


static func _add(kit: Dictionary, piece: String, at: Transform3D) -> void:
	var rows: Array[Transform3D] = kit.get(piece, [] as Array[Transform3D])
	rows.append(at)
	kit[piece] = rows


# A cell with a corner in `bare` stays open.
static func _weld(tool: SurfaceTool, wide: int, long: int, first := 0, bare := {}) -> void:
	for j in long:
		for i in wide:
			var a := first + j * (wide + 1) + i
			var b := a + wide + 1
			if bare.has(a) or bare.has(b) or bare.has(a + 1) or bare.has(b + 1):
				continue
			for index in [a, b, a + 1, a + 1, b, b + 1]:
				tool.add_index(index)


static func _show(root: Node3D, label: String, tool: SurfaceTool, material: Material) -> void:
	tool.generate_normals()
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = tool.commit()
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.extra_cull_margin = 2.0
	root.add_child(view)


static func _material(dent: Vector4, across: Vector2, along: Vector2) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SAILCLOTH
	material.set_shader_parameter("weave", load(WEAVE))
	material.set_shader_parameter("strip_m", STRIP_M)
	material.set_shader_parameter("dent", dent)
	material.set_shader_parameter("across", Vector3(across.x, 0.0, across.y))
	material.set_shader_parameter("along", Vector3(along.x, 0.0, along.y))
	return material


static func _place(root: Node3D, piece: String, at: Array[Transform3D]) -> void:
	var source: Node = (load(KIT + piece + ".glb") as PackedScene).instantiate()
	for part: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		var seat := part.transform
		var above := part.get_parent()
		while above is Node3D and above != source:
			seat = (above as Node3D).transform * seat
			above = above.get_parent()
		var mesh := part.mesh.duplicate() as ArrayMesh
		var canvas := -1
		for s in mesh.get_surface_count():
			if mesh.surface_get_material(s).resource_name == "canvas":
				canvas = s
			var finish := CampSurfaces.resolve(WORLD, mesh.surface_get_material(s).resource_name)
			if finish != null:
				mesh.surface_set_material(s, finish)
		if piece == "hd_canvas_edge" and canvas >= 0:
			_drop_strip(mesh, canvas)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = mesh
		many.instance_count = at.size()
		for i in at.size():
			many.set_instance_transform(i, at[i] * seat)
		var view := MultiMeshInstance3D.new()
		view.name = "%s_%s" % [piece, part.name]
		# A headless run keeps no instance transforms.
		view.set_meta("seats", at)
		view.multimesh = many
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(view)
		GraphicsPreset.register_scenery(view)
	source.free()


# Takes the strip out of a spar piece and leaves the cloth that hangs below its rope.
static func _drop_strip(mesh: ArrayMesh, surface: int) -> void:
	var rows := mesh.surface_get_arrays(surface)
	var material := mesh.surface_get_material(surface)
	var strip := strip_of(rows)
	var kept := PackedInt32Array()
	for i in range(0, (rows[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), 3):
		if not strip.has(i):
			kept.append_array((rows[Mesh.ARRAY_INDEX] as PackedInt32Array).slice(i, i + 3))
	rows[Mesh.ARRAY_INDEX] = kept
	mesh.surface_remove(surface)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rows)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


# Where the triangles of the strip start in the index of a spar piece's canvas.
static func strip_of(rows: Array) -> Dictionary:
	var at: PackedVector3Array = rows[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = rows[Mesh.ARRAY_INDEX]
	var out := {}
	for i in range(0, order.size(), 3):
		if minf(at[order[i]].y, minf(at[order[i + 1]].y, at[order[i + 2]].y)) > -SPAR_STRIP_M:
			out[i] = true
	return out


static func _rope(a: Vector3, b: Vector3) -> Transform3D:
	var z := b - a
	var x := z.cross(Vector3.UP).normalized() * ROPE_M
	var y := z.normalized().cross(x)
	return Transform3D(Basis(x, y, z), (a + b) * 0.5)


static func _ropes(root: Node3D, at: Array[Transform3D]) -> void:
	if at.is_empty():
		return
	var cord := BoxMesh.new()
	var tarred := StandardMaterial3D.new()
	tarred.albedo_color = ROPE_COLOUR
	tarred.roughness = 0.9
	cord.material = tarred
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = cord
	many.instance_count = at.size()
	for i in at.size():
		many.set_instance_transform(i, at[i])
	var view := MultiMeshInstance3D.new()
	view.name = "Stays"
	view.multimesh = many
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(view)


static func _add_hem_seg(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var dir := b - a
	if dir.length_squared() < 0.00001:
		return
	var ax := dir.normalized()
	var up := Vector3.RIGHT if absf(ax.y) > 0.9 else Vector3.UP
	var u := ax.cross(up).normalized()
	var v := ax.cross(u).normalized()
	var sides := 5
	for k in sides:
		var a0 := TAU * float(k) / float(sides)
		var a1 := TAU * float(k + 1) / float(sides)
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var p00 := a + d0 * r
		var p01 := a + d1 * r
		var p10 := b + d0 * r
		var p11 := b + d1 * r
		for tri: Array in [[p00, d0], [p01, d1], [p11, d1], [p00, d0], [p11, d1], [p10, d0]]:
			st.set_normal(tri[1])
			st.add_vertex(tri[0])


static func _split_sail_material(with_patches := true, left_half := true) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D weave : source_color, repeat_enable, filter_linear_mipmap_anisotropic, hint_default_white;
uniform bool show_patches = true;
uniform bool left_half = true;

global uniform float cloth_sway;

varying float v_loose;
varying float v_is_fray;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float soft(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_loose = COLOR.r;
	v_is_fray = COLOR.g;
	float amp = v_is_fray > 0.5 ? 0.35 : (v_loose * v_loose * 0.45);
	float sway = sin(TIME * 1.45 + UV.y * 2.2 + (left_half ? 0.0 : 1.7)) + 0.45 * sin(TIME * 3.1 + UV.y * 5.0);
	VERTEX += NORMAL * sway * amp * cloth_sway;
}

void fragment() {
	// Organic ragged tear edge along UV.x == 0 (never a hard paper-cut edge).
	if (v_is_fray < 0.5) {
		float shred = soft(vec2(UV.y * 46.0, left_half ? 1.7 : 4.3)) * 0.065
			+ soft(vec2(UV.y * 130.0, left_half ? 7.1 : 9.2)) * 0.032;
		if (UV.x < shred) {
			discard;
		}
	}

	// Sun-bleached old ochre canvas (paler upper/center, darker grime below & along seams).
	float bleach = mix(1.08, 0.84, UV.y);
	float grime = mix(0.84, 1.08, soft(UV * vec2(4.2, 6.5) + (left_half ? 0.0 : 3.1)));
	vec3 ochre = vec3(0.70, 0.55, 0.33) * bleach * grime;
	vec3 linen = vec3(0.86, 0.81, 0.69);
	vec3 thread_dark = vec3(0.28, 0.21, 0.14);

	vec3 cloth = v_is_fray > 0.5 ? mix(ochre, linen, 0.35) : ochre;

	if (v_is_fray < 0.5) {
		// Darker horizontal reefing seams & vertical panel seams with faint stitch marks.
		float h_dist = abs(fract(UV.y * 5.0) - 0.5) * 2.0;
		float h_seam = smoothstep(0.90, 0.98, h_dist);
		float v_dist = abs(fract(UV.x * 3.0) - 0.5) * 2.0;
		float v_seam = smoothstep(0.92, 0.99, v_dist);
		float seam = max(h_seam, v_seam * 0.78);
		cloth = mix(cloth, cloth * 0.56, seam);

		// Subtle woven canvas texture.
		vec3 w = texture(weave, UV * vec2(1.4, 3.2)).rgb;
		cloth *= mix(vec3(1.0), w * 1.18, 0.50);

		// Two raw linen patches (one on each sail half, stitched border).
		if (show_patches) {
			vec2 p_center = left_half ? vec2(0.56, 0.31) : vec2(0.48, 0.64);
			vec2 p_half = left_half ? vec2(0.18, 0.085) : vec2(0.20, 0.095);
			vec2 d = abs(UV - p_center);
			if (d.x < p_half.x && d.y < p_half.y) {
				float border = min(p_half.x - d.x, (p_half.y - d.y) * 2.1);
				float stitch = smoothstep(0.018, 0.008, abs(border - 0.018)) * step(0.45, fract((UV.x + UV.y) * 38.0));
				vec3 pcol = linen * mix(0.92, 1.04, soft(UV * 12.0));
				cloth = mix(pcol, thread_dark, stitch * 0.75);
				cloth *= mix(0.86, 1.0, smoothstep(0.0, 0.016, border));
			}
		}

		// Darkened tattered staining right along the ripped edge.
		float edge_stain = 1.0 - smoothstep(0.0, 0.14, UV.x);
		cloth *= (1.0 - edge_stain * 0.30);
	}

	ALBEDO = cloth;
	ROUGHNESS = 0.94;
	METALLIC = 0.0;
	SPECULAR = 0.14;
	BACKLIGHT = cloth * 0.22;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("weave", load(WEAVE))
	mat.set_shader_parameter("show_patches", with_patches)
	mat.set_shader_parameter("left_half", left_half)
	return mat

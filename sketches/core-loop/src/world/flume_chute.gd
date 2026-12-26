extends Node3D

# A dry timber trough on stilts, built from one chute_rows entry: the same half round as the ride's trough
# (trough.gd) with no flood in it, a trickle along its floor, and the light things along it that burst when
# rolled through. Nothing here but the trough and its legs has a body, so nothing can take the ball's speed.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Trough := preload("res://src/world/trough.gd")
const DominoFall := preload("res://src/world/domino_fall.gd")
const SetPieceModels := preload("res://src/world/set_piece_models.gd")

# What trough.gd asks for and only the ride uses: no mouth, no spans, no second way down.
const STILL := {"mouth_m": -2.0, "mouth_len_m": 1.0, "stands_m": 0.0, "spans": 0, "held_spans": 0, "lean_deg": 0.0,
	"low_wall_m": 0.0}
const CRADLE_EVERY_M := 12.0
const CAP_BEAM_M := 1.62
const LEG_KITS := [12, 24, 48]
const LEG_MIN_M := 1.5
# The posts of a kit of any size end this far over its foot. That much of it goes into the ground, under the lowest spot
# the bent spans.
const SILL_M := 1.0
# Across the posts lies a girt at every so many metres of a kit, with crossed braces between them. A ball has room under
# the lowest girt that is left: what would lie across its way is neither built nor drawn.
const GIRT_EVERY_M := 8.0
const OPEN_M := 2.8
# How far the posts lean out for each metre down, and how far apart they start.
const SPLAY := 0.16
const POSTS_M := 6.0
const BOARDS := 6
const BOARD_M := Vector3(3.0, 4.96, 0.4)
const RAIL_M := Vector3(10.0, 1.6, 1.4)
const LOG_M := Vector3(6.6, 1.2, 1.1)
const TRICKLE_M := 2.6
const FLING_S := 2.6
const VIEW_END_M := 700.0
# A wall this high would hide everything beside the ride. Above this lean only the rail planks are drawn, so what
# stands out there shows between them; the wall the ball rides stays whole.
const SOLID_DEG := 60.0
const RAILS := [0, 2, Trough.PROFILE - 3, Trough.PROFILE - 1]
# Every so many stave lengths a dark iron hoop, between them two tones of plank and a worn floor.
const HOOP_EVERY := 4
const PLANKS := [Color(0.62, 0.60, 0.57), Color(0.55, 0.53, 0.51)]
const HOOP := Color(0.40, 0.38, 0.37)
const FLOOR := Color(0.47, 0.47, 0.48)

var trough: Trough

var _ground := Callable()
var _flying: Array[Dictionary] = []
var _water: StandardMaterial3D
var _material := Callable()


static func trough_of(row: Dictionary) -> Trough:
	var full := row.merged(STILL)
	full["ground_points"] = [row["points"][0], row["points"][-1]]
	return Trough.from_row(full)


# `dress` hands out the world's material for a surface by name; without one only the bodies are built.
func setup(row: Dictionary, ground: Callable, pieces: Node, dress: Callable) -> void:
	_material = dress
	var draw := dress.is_valid()
	name = "FlumeChute"
	top_level = true
	transform = Transform3D.IDENTITY
	_ground = ground
	trough = trough_of(row)
	var total := trough.line.total
	var shell := trough.piece(0.0, total)
	_add_body("Deck", shell.faces)
	var legs := PackedVector3Array()
	var batches := {}
	var frames := _frames()
	# Where the way down lands no legs stand: the bent nearest to the row's "open_at" is left out.
	var open_d := _station(row["open_at"])
	for part in frames.cradle:
		_stage(batches, part)
	for d in _every(CRADLE_EVERY_M, CRADLE_EVERY_M * 0.5):
		var at := trough.line.at(d)
		var along := trough.line.tangent(d)
		var flat := DominoFall.heading_yaw(Vector2(along.x, along.z))
		if draw:
			_append(batches, frames.cradle, Transform3D(Basis.looking_at(along, Vector3.UP), at))
		if absf(d - open_d) <= CRADLE_EVERY_M * 0.5:
			continue
		var top := at.y - CAP_BEAM_M
		var under := _ground_span(at, trough.line.side(d), top)
		var tall := top - under.x
		if tall < LEG_MIN_M:
			continue
		var kit: int = LEG_KITS[LEG_KITS.size() - 1]
		for size: int in LEG_KITS:
			if tall <= size * 1.4:
				kit = size
				break
		tall /= 1.0 - SILL_M / kit
		var girts := floorf((kit - SILL_M - (OPEN_M + under.y - under.x) * kit / tall) / GIRT_EVERY_M)
		var place := Transform3D(Basis(Vector3.UP, flat).scaled_local(Vector3(1.0, tall / kit, 1.0)), Vector3(at.x, top, at.z))
		var open := _open_legs(frames, kit, maxf(girts, 0.0) * GIRT_EVERY_M)
		for part in open:
			legs.append_array(place * (part[0] as Mesh).get_faces())
		if draw:
			_append(batches, open, place)
	if not legs.is_empty():
		_add_body("Legs", legs)
	trough.seat_end_skirts(ground)
	var slopes: PackedVector3Array = trough.skirts().get("faces", PackedVector3Array())
	if not slopes.is_empty():
		_add_body("Slopes", slopes)
	_breakables(row, pieces, draw)
	if not draw:
		return
	for d in _every(CRADLE_EVERY_M, 0.0):
		if d > 1.0 and d < total - 1.0:
			_append(batches, frames.band, Transform3D(Basis.looking_at(trough.line.tangent(d), Vector3.UP), trough.line.at(d)))
	_show_boards("Staves", _two_sided(shell.faces, trough.arc_deg))
	if not slopes.is_empty():
		_show_boards("SlopeBoards", _boards(slopes))
	for kind in batches:
		var view := MeshInstance3D.new()
		view.name = "Frame_" + String(kind)
		view.mesh = (batches[kind] as SurfaceTool).commit()
		view.material_override = _material.call(kind)
		view.visibility_range_end = VIEW_END_M
		add_child(view)
	_trickle()
	_head_gate(row)


# The lowest and the highest ground under a bent that reaches down from `top`.
func _ground_span(at: Vector3, side: Vector3, top: float) -> Vector2:
	var low := float(_ground.call(at.x, at.z))
	var high := low
	var level := Vector3(side.x, 0.0, side.z).normalized()
	var reach := POSTS_M + maxf(top - low, 0.0) * SPLAY + 1.0
	for share: float in [-1.0, -0.75, -0.5, -0.25, 0.25, 0.5, 0.75, 1.0]:
		var p := at + level * reach * share
		var y := float(_ground.call(p.x, p.z))
		low = minf(low, y)
		high = maxf(high, y)
	return Vector2(low, high)


# The legs of a kit without what lies under the girt `last` metres down, all but the posts.
static func _open_legs(frames: Dictionary, kit: int, last: float) -> Array:
	var key := "%d:%d" % [kit, int(last)]
	if not frames.has(key):
		frames[key] = frames.legs[kit].map(func(part: Array) -> Array: return [_cut_under(part[0], kit, last)] + part.slice(1))
	return frames[key]


static func _cut_under(mesh: Mesh, kit: int, last: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for i in range(0, corners.size(), 3):
			var a := points[corners[i]].y
			var b := points[corners[i + 1]].y
			var c := points[corners[i + 2]].y
			var low := minf(a, minf(b, c))
			var post := low < SILL_M - kit and maxf(a, maxf(b, c)) > -SILL_M
			if post or low > -last - SILL_M:
				kept.append_array(corners.slice(i, i + 3))
		if kept.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


func _every(step: float, first: float) -> Array:
	var out := []
	var d := first
	while d < trough.line.total:
		out.append(d)
		d += step
	return out


func _frames() -> Dictionary:
	var legs := {}
	for size: int in LEG_KITS:
		legs[size] = _meshes("trough_legs_%d" % size)
	return {"cradle": _meshes("trough_cradle"), "band": _meshes("trough_band"), "legs": legs}


# [mesh, material name] for each mesh of a model.
static func _meshes(model: String) -> Array:
	var out := []
	var scene := SetPieceModels.scene(model).instantiate()
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var authored := node.mesh.surface_get_material(0)
		out.append([node.mesh, authored.resource_name if authored != null else "timber", node.name, node.position])
	scene.free()
	return out


static func _stage(batches: Dictionary, part: Array) -> void:
	if not batches.has(part[1]):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches[part[1]] = surface


# One mesh per material for every repeat of a model, so the whole trestle is a handful of draws.
static func _append(batches: Dictionary, parts: Array, place: Transform3D) -> void:
	for part in parts:
		_stage(batches, part)
		(batches[part[1]] as SurfaceTool).append_from(part[0], 0, place)


func _add_body(title: String, faces: PackedVector3Array) -> void:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var body := StaticBody3D.new()
	body.name = title
	body.add_child(holder)
	add_child(body)


# The shell is seen from inside by the ball and from below by everyone else, and the timber's material draws one side
# only: each face goes in twice, wound and lit for its own side.
static func _two_sided(faces: PackedVector3Array, arc_deg: float) -> Array:
	return _two_sided_faces(faces, func(quad: int) -> Variant:
		# Six corners to a stave's length of one plank, the planks in order across the profile.
		var plank := quad % Trough.PROFILE
		var lean := absf((plank + 0.5) / Trough.PROFILE * 2.0 - 1.0) * arc_deg
		if lean > SOLID_DEG and plank not in RAILS:
			return null
		@warning_ignore("integer_division")
		var hooped := quad / Trough.PROFILE % HOOP_EVERY == 0
		return HOOP if hooped else (FLOOR if absi(plank * 2 + 1 - Trough.PROFILE) <= 3 else PLANKS[plank % 2]))


# `tone` answers the colour of every pair of triangles, or null for one that is left out.
static func _two_sided_faces(faces: PackedVector3Array, tone: Callable) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for i in range(0, faces.size(), 3):
		@warning_ignore("integer_division")
		var colour = tone.call(i / 6)
		if colour == null:
			continue
		var out := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		for corner: int in [0, 1, 2, 0, 2, 1]:
			points.append(faces[i + corner])
			colors.append(colour)
		for side: float in [1.0, 1.0, 1.0, -1.0, -1.0, -1.0]:
			normals.append(out * side)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


# The slopes beside the end, board by board from the wall down.
static func _boards(faces: PackedVector3Array) -> Array:
	return _two_sided_faces(faces, func(quad: int) -> Color: return PLANKS[quad % Trough.SKIRT_STEPS % 2])


func _show_boards(title: String, arrays: Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var view := MeshInstance3D.new()
	view.name = title
	view.mesh = mesh
	view.material_override = _material.call("trough_staves")
	view.visibility_range_end = VIEW_END_M
	add_child(view)


func _trickle() -> void:
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	var steps := ceili(trough.line.total / Trough.STEP_M)
	for i in steps:
		var a := trough.line.total * i / steps
		var b := trough.line.total * (i + 1) / steps
		var quad := []
		for c in [[a, -0.5], [a, 0.5], [b, 0.5], [b, -0.5]]:
			quad.append([trough.line.at(c[0]) + trough.line.side(c[0]) * float(c[1]) * TRICKLE_M + Vector3.UP * 0.05,
				Vector2(float(c[1]) + 0.5, float(c[0]) / 6.0)])
		for v in [0, 1, 2, 0, 2, 3]:
			points.append(quad[v][0])
			uvs.append(quad[v][1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.03
	var texture := NoiseTexture2D.new()
	texture.seamless = true
	texture.width = 128
	texture.height = 128
	texture.noise = noise
	var tone := Gradient.new()
	tone.set_color(0, Color(0.16, 0.28, 0.30, 0.0))
	tone.set_color(1, Color(0.66, 0.80, 0.80, 0.72))
	texture.color_ramp = tone
	_water = StandardMaterial3D.new()
	_water.albedo_texture = texture
	_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water.cull_mode = BaseMaterial3D.CULL_DISABLED
	_water.roughness = 0.15
	var view := MeshInstance3D.new()
	view.name = "Trickle"
	view.mesh = mesh
	view.material_override = _water
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = 250.0
	add_child(view)


func _station(at: Array) -> float:
	return trough.line.locate(Vector3(float(at[0]), 0.0, float(at[1]))).x


func _head_gate(row: Dictionary) -> void:
	var d := _station(row["boards"])
	var along := trough.line.tangent(d)
	var batches := {}
	_append(batches, _meshes("head_gate_frame"), Transform3D(Basis(Vector3.UP, DominoFall.heading_yaw(Vector2(along.x, along.z))), trough.line.at(d)))
	for kind in batches:
		var view := MeshInstance3D.new()
		view.name = "Gate_" + String(kind)
		view.mesh = (batches[kind] as SurfaceTool).commit()
		view.material_override = _material.call(kind)
		view.visibility_range_end = VIEW_END_M
		add_child(view)


func _breakables(row: Dictionary, pieces: Node, draw: bool) -> void:
	if pieces == null:
		return
	var d := _station(row["boards"])
	var along := trough.line.tangent(d)
	var yaw := DominoFall.heading_yaw(Vector2(along.x, along.z))
	var board := _meshes("head_gate_board") if draw else []
	for i in BOARDS:
		var off := (i - (BOARDS - 1) * 0.5) * BOARD_M.x
		var centre := trough.line.at(d) + trough.line.side(d) * off + Vector3.UP * BOARD_M.y * 0.5
		_piece(pieces, "chute_board_%d" % (i + 1), centre, BOARD_M, yaw, board, along)
	var rail := _meshes("rail_run") if draw else []
	for i in (row["rails"] as Array).size():
		var spec: Array = row["rails"][i]
		var at_d := _station(spec)
		var t := trough.line.tangent(at_d)
		var angle := deg_to_rad(float(spec[2]))
		var on := trough.on_wall(at_d, angle)
		var inward := Vector3.UP * cos(angle) - trough.line.side(at_d) * sin(angle)
		var centre := on + inward * RAIL_M.y * 0.5
		# The rail model runs along its own x and stands on its origin.
		var basis := Basis(t, inward, t.cross(inward).normalized()).orthonormalized()
		_piece(pieces, "chute_rail_%d" % (i + 1), centre, RAIL_M, DominoFall.heading_yaw(Vector2(t.x, t.z)) + PI * 0.5, rail, t,
			Transform3D(basis, on))
	var boom := _meshes("boom_log") if draw else []
	for i in (row["logs"] as Array).size():
		var spec: Array = row["logs"][i]
		var at_d := _station(spec)
		var t := trough.line.tangent(at_d)
		var here := trough.line.at(at_d) + trough.line.side(at_d) * float(spec[2])
		var turn := DominoFall.heading_yaw(Vector2(t.x, t.z)) + deg_to_rad(float(spec[3]))
		_piece(pieces, "chute_log_%d" % (i + 1), here + Vector3.UP * LOG_M.y * 0.5, LOG_M, turn, boom, t,
			Transform3D(Basis(Vector3.UP, turn), here))


# A passable destructible dressed with a model. `stand` places the model's own origin; without it the model
# sits on the piece's centre.
func _piece(pieces: Node, id: String, centre: Vector3, size: Vector3, yaw: float, parts: Array, along: Vector3, stand: Variant = null) -> void:
	var row := {"id": id, "tier": 1, "at": centre, "size": size, "yaw_deg": rad_to_deg(yaw), "passable": true}
	if not parts.is_empty():
		var frame := Transform3D(Basis(Vector3.UP, yaw), centre)
		var origin: Transform3D = stand if stand != null else frame
		var local := frame.affine_inverse() * origin
		var whole := Node3D.new()
		var broken := Node3D.new()
		var shards := []
		for part in parts:
			for holder: Node3D in [whole, broken]:
				var view := MeshInstance3D.new()
				view.mesh = part[0]
				view.material_override = _material.call(part[1])
				view.visibility_range_end = 320.0
				view.transform = local * Transform3D(Basis.IDENTITY, part[3])
				holder.add_child(view)
				if holder == broken:
					LoosePaint.wear(view)
					shards.append(view)
		row["visual"] = whole
		row["remains"] = broken
		row["on_break"] = _fling.bind(broken, shards, along)
	pieces.add_piece(row)


func _fling(_id: String, _at: Vector3, holder: Node3D, shards: Array, along: Vector3) -> void:
	var inverse := holder.global_basis.inverse()
	for i in shards.size():
		var view: MeshInstance3D = shards[i]
		var side := Vector3(-along.z, 0.0, along.x) * (1.0 if i % 2 == 0 else -1.0)
		_flying.append({"node": view, "from": view.position, "basis": view.basis, "t": 0.0,
			"velocity": inverse * (along * (9.0 + i) + side * 5.0 + Vector3.UP * (6.0 + i % 3)),
			"spin": Vector3(0.4 + i, 1.0, 0.7).normalized()})


func _process(delta: float) -> void:
	if _water != null:
		_water.uv1_offset.y = fmod(_water.uv1_offset.y - delta * 0.6, 1.0)
	for i in range(_flying.size() - 1, -1, -1):
		var bit := _flying[i]
		var node: MeshInstance3D = bit.node
		if not is_instance_valid(node):
			_flying.remove_at(i)
			continue
		bit.t += delta
		var t: float = bit.t
		node.position = bit.from + bit.velocity * t + Vector3.DOWN * 9.8 * t * t * 0.5
		node.basis = Basis(bit.spin, t * 6.0) * bit.basis
		if t > FLING_S:
			node.visible = false
			_flying.remove_at(i)
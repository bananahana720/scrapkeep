extends Node3D

# A dry timber trough on stilts, built from one chute_rows entry: the same half round as the ride's trough
# (trough.gd) with no flood in it, a trickle along its floor, and the light things along it that burst when
# rolled through. Nothing here but the trough and the posts it stands on has a body, so nothing can take the ball's speed.

const Trough := preload("res://src/world/trough.gd")
const DominoFall := preload("res://src/world/domino_fall.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const SetPieceModels := preload("res://src/world/set_piece_models.gd")

# What trough.gd asks for and only the ride uses: no mouth, no spans, no second way down.
const STILL := {"mouth_m": -2.0, "mouth_len_m": 1.0, "stands_m": 0.0, "spans": 0, "held_spans": 0, "lean_deg": 0.0,
	"low_wall_m": 0.0}
const CRADLE_EVERY_M := 12.0
const CAP_BEAM_M := 1.62
const LEG_KITS := [12, 24, 48]
const LEG_MIN_M := 1.5
# A leg model ends in a sill with a beam close over it, this high in all. They go under the ground: a ball rolls there.
const SILL_M := 1.0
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

# Shows the plates under the posts. Presentation sets it, so a game without pictures has the same posts.
static var _plates_view := Callable()

var trough: Trough
# Every pair of legs: where its model hangs, which one and how far stretched, and its two feet on the ground.
var stands: Array[Dictionary] = []

var _ground := Callable()
var _flying: Array[Dictionary] = []
var _water: StandardMaterial3D
var _material := Callable()


static func reset_for_tests() -> void:
	_plates_view = Callable()


# `make` takes the feet as [place, way across] and the ground, and gives back a view.
static func set_plates_view(make: Callable) -> void:
	_plates_view = make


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
	var legs := StaticBody3D.new()
	legs.name = "Legs"
	add_child(legs)
	var batches := {}
	var frames := _frames()
	for part in frames.cradle:
		_stage(batches, part)
	for d in _every(CRADLE_EVERY_M, CRADLE_EVERY_M * 0.5):
		var at := trough.line.at(d)
		var along := trough.line.tangent(d)
		var flat := DominoFall.heading_yaw(Vector2(along.x, along.z))
		if draw:
			_append(batches, frames.cradle, Transform3D(Basis.looking_at(along, Vector3.UP), at))
		var stand := _stand(Transform3D(Basis(Vector3.UP, flat), at + Vector3.DOWN * CAP_BEAM_M))
		if stand.is_empty():
			continue
		stands.append(stand)
		for post in TroughCourse.posts_of(stand.place.origin, stand.side, stand.feet):
			legs.add_child(post)
		if draw:
			_append(batches, frames.legs[stand.kit], stand.place)
	if draw and _plates_view.is_valid() and not stands.is_empty():
		var feet := []
		for stand in stands:
			for foot: Vector3 in stand.feet:
				feet.append([foot, stand.side])
		add_child(_plates_view.call(feet, _ground))
	_breakables(row, pieces, draw)
	if not draw:
		return
	for d in _every(CRADLE_EVERY_M, 0.0):
		if d > 1.0 and d < total - 1.0:
			_append(batches, frames.band, Transform3D(Basis.looking_at(trough.line.tangent(d), Vector3.UP), trough.line.at(d)))
	_show_shell(shell.faces)
	for kind in batches:
		var view := MeshInstance3D.new()
		view.name = "Frame_" + String(kind)
		view.mesh = (batches[kind] as SurfaceTool).commit()
		view.material_override = _material.call(kind)
		view.visibility_range_end = VIEW_END_M
		add_child(view)
	_trickle()
	_head_gate(row)


# The legs under one cradle, stretched so far that the model's sill lies in the ground at the lowest place under them.
func _stand(cap: Transform3D) -> Dictionary:
	var side := cap.basis.x
	var low := float(_ground.call(cap.origin.x, cap.origin.z))
	var out := {}
	for _it in 5:
		var tall := cap.origin.y - low
		if tall < LEG_MIN_M:
			return {}
		var kit: int = LEG_KITS[-1]
		for size: int in LEG_KITS:
			if tall <= size * 1.4:
				kit = size
				break
		var stretch := tall / (kit - SILL_M)
		var feet := TroughCourse.feet_of(cap.origin, side, TroughCourse.LEG_SPLAY / stretch, _ground)
		out = {"kit": kit, "stretch": stretch, "side": side, "feet": feet, "place": cap.scaled_local(Vector3(1.0, stretch, 1.0))}
		low = minf(low, minf(feet[0].y, feet[1].y))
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
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for i in range(0, faces.size(), 3):
		# Six corners to a stave's length of one plank, the planks in order across the profile.
		@warning_ignore("integer_division")
		var plank := (i / 6) % Trough.PROFILE
		var lean := absf((plank + 0.5) / Trough.PROFILE * 2.0 - 1.0) * arc_deg
		if lean > SOLID_DEG and plank not in RAILS:
			continue
		@warning_ignore("integer_division")
		var hooped := i / (6 * Trough.PROFILE) % HOOP_EVERY == 0
		var tone: Color = HOOP if hooped else (FLOOR if absi(plank * 2 + 1 - Trough.PROFILE) <= 3 else PLANKS[plank % 2])
		var out := (faces[i + 2] - faces[i]).cross(faces[i + 1] - faces[i]).normalized()
		for corner: int in [0, 1, 2, 0, 2, 1]:
			points.append(faces[i + corner])
			colors.append(tone)
		for side: float in [1.0, 1.0, 1.0, -1.0, -1.0, -1.0]:
			normals.append(out * side)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


func _show_shell(inside: PackedVector3Array) -> void:
	var arrays := _two_sided(inside, trough.arc_deg)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var view := MeshInstance3D.new()
	view.name = "Staves"
	view.mesh = mesh
	var material: Material = _material.call("trough_staves")
	view.material_override = material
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
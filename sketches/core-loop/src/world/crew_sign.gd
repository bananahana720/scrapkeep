extends Node3D

# A crew's sign: the activity's own shape cut from sheet steel, two plates welded crosswise on a
# pipe so it reads from any side, and one caged lamp over it. Lamp on: something waits here.
# Lamp blinking: it is running. Lamp out and the sign hanging by a bolt: done.
# The post has no collision; a ball that brushes it lays it down.

const Icons := preload("res://src/core/icon_shapes.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const Tuning := preload("res://src/movement/tuning.gd")

enum {WAITING, RUNNING, DONE}

const WIDTH_M := 2.1
const CENTRE_M := 6.0
# Thicker than the real sheet, so the edge-on plate does not shimmer away.
const SHEET_M := 0.07
const POST_RADIUS_M := 0.11
const BLINK_HZ := 0.8
# Swung about its one remaining bolt until the shape's middle hangs under it.
const HANG_RAD := 0.95
const BOLT := 0.36
const FALL_SECONDS := 0.8
const FALL_RAD := 1.5
const KNOCK_M := Tuning.RADIUS + POST_RADIUS_M + 0.1
const LAMP_COLOR := Palette.AMBER
const LAMP_ENERGY := 2.2
const CELLS := 40

var state := WAITING
var shape := "disc"
var fallen := false

var _width := WIDTH_M
var _centre := CENTRE_M
var _lean: Node3D
var _post: MeshInstance3D
var _head: Node3D
var _hinge: Node3D
var _plates: Node3D
var _lamp: MeshInstance3D
var _bulb: StandardMaterial3D
var _flag: Node3D
var _fall := 0.0
var _fall_axis := Vector3.RIGHT
var _blink := 0.0


static func make(glyph: String, tint: Color, width := WIDTH_M, centre := CENTRE_M) -> Node3D:
	var made := new()
	made.shape = glyph
	made._width = width
	made._build(tint)
	made.set_height(centre)
	return made


func _build(tint: Color) -> void:
	_lean = Node3D.new()
	_lean.name = "Lean"
	add_child(_lean)
	_post = _part("Post", PropMeshes.cached_mesh("crew_sign_post", _post_mesh), _cut_away(_iron()))
	_lean.add_child(_post)
	_head = Node3D.new()
	_head.name = "Head"
	_lean.add_child(_head)
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = Vector3(BOLT, BOLT, 0.0) * _width
	_head.add_child(_hinge)
	_plates = _plate_pair("Plate", shape, tint, _width)
	_plates.position = -_hinge.position
	_hinge.add_child(_plates)
	var lamp_size := _width * 0.13
	var cage := _part("Cage", PropMeshes.cached_mesh("crew_sign_cage:%.2f" % lamp_size, _cage_mesh.bind(lamp_size)), _iron())
	cage.position.y = _width * 0.5 + lamp_size * 1.4
	_head.add_child(cage)
	_bulb = StandardMaterial3D.new()
	_bulb.albedo_color = LAMP_COLOR
	_bulb.emission_enabled = true
	_bulb.emission = LAMP_COLOR
	_lamp = _part("Lamp", PropMeshes.cached_mesh("crew_sign_bulb:%.2f" % lamp_size, _bulb_mesh.bind(lamp_size)), _bulb)
	_lamp.position.y = cage.position.y
	_head.add_child(_lamp)
	_light(true)
	set_process(false)


func set_height(centre: float) -> void:
	_centre = centre
	_head.position.y = centre
	_post.position.y = centre * 0.5
	_post.scale.y = centre


func top_height() -> float:
	return _centre + _width * 0.5 + _width * 0.3


func set_state(next: int) -> void:
	if next == state:
		return
	state = next
	_blink = 0.0
	_light(state != DONE)
	_hinge.rotation.z = HANG_RAD if state == DONE else 0.0
	set_process(state == RUNNING or (fallen and _fall < FALL_SECONDS))


# A second, smaller plate lower on the post: the phase a running site is in.
func flag(glyph: String, tint := Color.WHITE) -> void:
	if _flag != null:
		_flag.free()
		_flag = null
	if glyph == "":
		return
	_flag = _plate_pair("Flag", glyph, tint, _width * 0.5)
	_flag.position.y = _centre * 0.45
	_lean.add_child(_flag)


func lamp_lit() -> bool:
	return state != DONE


# The ball lays the post down, away from itself. No body, so nothing slows it.
func brush(ball: Vector3) -> void:
	if fallen or not is_inside_tree():
		return
	var from := global_position - ball
	var aside := Vector2(from.x, from.z)
	if aside.length() > KNOCK_M or ball.y - global_position.y > _centre or ball.y < global_position.y - Tuning.RADIUS:
		return
	var way := Vector3(from.x, 0.0, from.z).normalized() if aside.length() > 0.05 else Vector3.FORWARD
	_fall_axis = (global_basis.inverse() * Vector3.UP.cross(way)).normalized()
	fallen = true
	set_process(true)


func _process(delta: float) -> void:
	if fallen and _fall < FALL_SECONDS:
		_fall = minf(FALL_SECONDS, _fall + delta)
		var share := _fall / FALL_SECONDS
		_lean.transform.basis = Basis(_fall_axis, FALL_RAD * share * share)
	if state == RUNNING:
		_blink = fmod(_blink + delta * FlashGuard.rate(BLINK_HZ), 1.0)
		_light(FlashGuard.blink(_blink < 0.6))
	elif not fallen or _fall >= FALL_SECONDS:
		set_process(false)


func _light(lit: bool) -> void:
	_bulb.emission_energy_multiplier = FlashGuard.emit(LAMP_ENERGY) if lit else 0.0
	_bulb.albedo_color = LAMP_COLOR if lit else Palette.CHARCOAL


func _plate_pair(part_name: String, glyph: String, tint: Color, width: float) -> Node3D:
	var pair := Node3D.new()
	pair.name = part_name
	var mesh := plate_mesh(glyph, width)
	# The camera cuts through a plate that comes between it and the ball.
	var paint := _cut_away(PropMeshes.weathered_material(tint, 0.62, 0.35))
	for turn in 2:
		var view := _part("Sheet%d" % turn, mesh, paint)
		view.rotation.y = turn * PI * 0.5
		pair.add_child(view)
	return pair


static func _part(part_name: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name = part_name
	view.mesh = mesh
	view.material_override = material
	return view


static func _iron() -> Material:
	return PropMeshes.weathered_material(Palette.CHARCOAL, 0.55, 0.55)


# One cut-away copy of each paint, kept on the paint itself so it dies with it.
static func _cut_away(paint: Material) -> Material:
	if not paint.has_meta("cut_away"):
		paint.set_meta("cut_away", ClearViewProps.material(paint))
	return paint.get_meta("cut_away")


static func _bulb_mesh(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, size * 0.5, size * 0.5, size * 1.1, 10, size * 0.3)
	return st.commit()


static func _post_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, POST_RADIUS_M, POST_RADIUS_M, 1.0, 8, 0.0)
	return st.commit()


static func _cage_mesh(size: float) -> ArrayMesh:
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
static func plate_mesh(glyph: String, width: float) -> ArrayMesh:
	return PropMeshes.cached_mesh("crew_sign_plate:%s:%.2f" % [glyph, width], _cut_plate.bind(glyph, width))


static func _cut_plate(glyph: String, width: float) -> ArrayMesh:
	var key: String = Icons.SHAPES.get(glyph, "disc")
	var values := PackedFloat32Array()
	values.resize((CELLS + 1) * (CELLS + 1))
	var reach := 0.0
	for y in CELLS + 1:
		for x in CELLS + 1:
			var p := Vector2(x, y) * (2.0 / CELLS) - Vector2.ONE
			var d: float = Icons.distance(key, p)
			# The border stays outside the shape, so every outline closes.
			if x == 0 or y == 0 or x == CELLS or y == CELLS:
				d = maxf(d, 0.001)
			values[y * (CELLS + 1) + x] = d
			if d <= 0.0:
				reach = maxf(reach, maxf(absf(p.x), absf(p.y)))
	var grow := width * 0.5 / maxf(reach, 0.1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := SHEET_M * 0.5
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

extends Node3D

const Floors := preload("res://src/boss/waking_floors.gd")
const Palette := preload("res://src/core/palette.gd")

var leaves := {}
var _tools: Node3D
var _hump: Node3D
var _bolt: Node3D
var _broom: Node3D
var _mark: Node3D
var _slab: Node3D
var _brood: Array[Node3D] = []
var _ramp: StaticBody3D
var _chips: Array[Node3D] = []
var _burst := Vector3.ZERO
var _life := 0.0
var _iron := Palette.solid(Color("526574"))
var _gold := Palette.solid(Color("ffc459"), 0.7)
var _mint := Palette.solid(Color("75feda"), 1.0)
var _danger := Palette.solid(Color("ff5522"), 1.5)
var _dark := Palette.solid(Color("201b1d"))


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.position = at
	parent.add_child(view)
	return view


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _mesh(parent, box, at, mat)


func _ring(parent: Node3D, r: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var hoop := TorusMesh.new()
	hoop.inner_radius = r - 0.25
	hoop.outer_radius = r + 0.25
	hoop.rings = 36
	hoop.ring_segments = 6
	return _mesh(parent, hoop, at, mat)


func _nut(parent: Node3D, r: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var nut := CylinderMesh.new()
	nut.radial_segments = 6
	nut.height = r * 0.7
	nut.top_radius = r
	nut.bottom_radius = r
	return _mesh(parent, nut, at, mat)


func build_floor(body: StaticBody3D, k: int, y: float, radius: float) -> void:
	var rows := []
	var points := PackedVector3Array()
	for i in 10:
		var a := (i / 9.0 - 0.5) * Floors.ARC
		points.append(Vector3(sin(a), 0, cos(a)) * radius)
	points.append(Vector3.ZERO)
	var wedge := ConvexPolygonShape3D.new()
	var volume := points.duplicate()
	for p in points:
		volume.append(p + Vector3.DOWN * Floors.THICKNESS)
	wedge.points = volume
	var faces := wedge_faces(points)
	for i in Floors.LEAVES:
		var collision := CollisionShape3D.new()
		collision.shape = wedge
		collision.rotation.y = i * Floors.ARC
		collision.position.y = y
		body.add_child(collision)
		var leaf := Node3D.new()
		leaf.name = "Leaf%d" % i
		body.add_child(leaf)
		leaf.position.y = y
		var screen := _mesh(leaf, faces, Vector3.ZERO, _iron)
		screen.rotation.y = i * Floors.ARC
		var center := Floors.spoke(i) * Floors.RING
		var nut := _nut(leaf, 1.4, center, _gold)
		var ring := _ring(leaf, 3.8, center, _gold)
		var crack := _box(leaf, Vector3(0.36, 0.15, 17), center, _danger)
		crack.rotation.y = i * Floors.ARC
		crack.visible = false
		rows.append({"leaf": leaf, "screen": screen, "ring": ring, "nut": nut, "crack": crack})
	leaves[k] = rows


static func wedge_faces(points: PackedVector3Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var down := Vector3.DOWN * Floors.THICKNESS
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		for p in [b, a, Vector3.ZERO, a + down, b + down, down, a, b, a + down, b, b + down, a + down]:
			st.set_uv(Vector2(p.x, p.z + p.y) / 4.0)
			st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	return st.commit()


func build_tools() -> void:
	_tools = Node3D.new()
	add_child(_tools)
	_hump = _nut(_tools, 4.0, Vector3.ZERO, _gold)
	_ring(_hump, 3.2, Vector3.UP * 1.4, _dark)
	_broom = Node3D.new()
	_tools.add_child(_broom)
	_box(_broom, Vector3(1.5, 1.2, 18), Vector3(0, 0.7, 18), _danger)
	_box(_broom, Vector3(0.5, 0.5, 27), Vector3(0, 1.5, 13.5), _iron)
	for i in 10:
		_box(_broom, Vector3(0.6, 0.15, 1.6), Vector3(0, 0.1, 9.0 + 2 * i), _gold).rotation.y = 0.55
	for i in Floors.LEAVES:
		var bug := _nut(_tools, 1.1, Vector3.ZERO, _dark)
		_nut(bug, 0.42 + 0.2 * (i % 3), Vector3.UP * 0.65, _mint)
		_brood.append(bug)
	_mark = _ring(_tools, 5, Vector3.ZERO, _danger)
	_slab = _box(_tools, Vector3(6, 0.6, 5), Vector3.ZERO, _iron)
	for i in 18:
		var chip := _box(self, Vector3(0.24, 0.27, 1.3), Vector3.ZERO, _gold if i % 3 == 0 else _iron)
		chip.hide()
		_chips.append(chip)
	_ramp = StaticBody3D.new()
	_ramp.collision_layer = 0
	_ramp.collision_mask = 0
	add_child(_ramp)
	_ramp.hide()
	var length := Vector2(Floors.RAMP_RUN, Floors.RAMP_HEIGHT).length()
	var size := Vector3(Floors.RAMP_WIDTH, Floors.THICKNESS, length)
	var slope := atan2(Floors.RAMP_HEIGHT, Floors.RAMP_RUN)
	var mid := Vector3(0, Floors.RAMP_HEIGHT * 0.5, Floors.ENTRY - Floors.RAMP_RUN * 0.5)
	var box := BoxShape3D.new()
	box.size = size
	var collision := CollisionShape3D.new()
	collision.shape = box
	collision.rotation.x = slope
	collision.position = mid - collision.basis.y * size.y * 0.5
	_ramp.add_child(collision)
	var board := _box(_ramp, size, collision.position, _iron)
	board.rotation.x = slope
	for j in 6:
		for side in [-1, 1]:
			var arrow := _box(board, Vector3(5.5, 0.1, 0.5), Vector3(side * 2.3, 0.42, j * 4 - 10), _mint)
			arrow.rotation.y = -side * 0.45
	_bolt = _nut(_ramp, 1.2, Vector3(0, 6, -1), _gold)


func raise_ramp(line: Vector3) -> void:
	_ramp.rotation.y = atan2(line.x, line.z)
	_ramp.collision_layer = 1
	_ramp.show()


func seat_bolt(t: float) -> void:
	_bolt.position.y = 5.0 + 4.0 * (1.0 - smoothstep(0.0, 1.0, t))
	_bolt.rotation.y = t * TAU


func scatter(at: Vector3, y: float, broken: bool) -> void:
	_burst = at + Vector3.UP * y
	_life = 1.0 if broken else 0.6


func _physics_process(dt: float) -> void:
	if _life <= 0.0:
		return
	_life -= dt
	var t := 1.0 - _life
	for i in _chips.size():
		var chip := _chips[i]
		chip.visible = _life > 0.0
		chip.position = _burst + Vector3(sin(i * 2.4) * 6, (10 + i % 4) - 15 * t, cos(i * 2.4) * 6) * t
		chip.rotation = Vector3(t * i, i, t * 3)


func focus(f: Floors) -> Vector3:
	if f.current_floor() == 0:
		return f.ramp_line * Floors.ENTRY
	if f.current_floor() == 2 and not f.repairs.is_empty():
		return f.target(f.repairs.front())
	return f.hump


func pose(f: Floors, y: float) -> void:
	_tools.position.y = y
	var k := f.current_floor()
	_tools.visible = k > 0
	if k == 0:
		return
	_hump.visible = k < 3
	_hump.position = f.hump + Vector3.UP * (-0.85 + 0.25 * sin(f.age * 12.0))
	_mark.visible = f.bite_left > 0 or f.debris_left > 0
	_mark.position = f.hump if f.bite_left > 0 else f.debris
	_slab.visible = f.debris_left > 0
	_slab.position = f.debris + Vector3.UP * f.debris_left * 8
	_broom.visible = k == 3
	_broom.rotation.y = f.broom
	for i in Floors.LEAVES:
		var row: Dictionary = leaves[k][i]
		var state: int = f.leaves[i]
		row.leaf.visible = state != Floors.OPEN
		row.nut.position = f.target(i) + Vector3.UP * (0.4 * absf(sin(f.age * 32)) if f.bite_left > 0 else 0.0)
		row.nut.visible = state != Floors.TORN
		row.crack.visible = state != Floors.WHOLE
		row.ring.position = f.target(i)
		row.ring.material_override = _mint if f.ready(i) else (_danger if state == Floors.CRACK else _gold)
		row.ring.scale.y = 3.0 if f.ready(i) else 1.0
		row.crack.material_override = _mint if state == Floors.PATCH else _dark
		var bug := _brood[i]
		bug.visible = i < f.brood.size() and f.brood[i] != Vector3.ZERO
		if bug.visible:
			bug.position = f.brood[i] + Vector3.UP * (0.6 + sin(f.age * 9.0 + i) * 0.14)

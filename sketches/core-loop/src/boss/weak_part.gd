extends StaticBody3D

const Augments := preload("res://src/movement/augments.gd")
const WeakPoints := preload("res://src/boss/weak_points.gd")
const Palette := preload("res://src/core/palette.gd")

const REACH := 2.8
const GROUP := "weak_part"
const SIZE := Vector3(3.2, 2.4, 0.8)
const COVER := Palette.VERDIGRIS
const EDGE := Palette.SAND
const BORDER := Palette.CHARCOAL
const CAVITY := Palette.CHARCOAL
const WEAR := Palette.RUST
const NOTCH := Palette.ANCIENT
const NOTCH_ENERGY := 2.2
const NOTCH_COUNT := 8

var kind := "waking_part"
var point_id := ""
var state := WeakPoints.SHUT
var radius := 1.8

var _cover: Node3D
var _cavity: MeshInstance3D
var _cavity_material: StandardMaterial3D
var _notches: Node3D
var _notch_material: StandardMaterial3D
var _wreck: Node3D
var _frame: Array = []


func setup(id: String, _facing: Vector3) -> void:
	point_id = id
	name = "WeakPart_%s" % id
	add_to_group(GROUP)
	add_to_group(Augments.STAKE_GROUP)
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = SIZE
	shape.shape = solid
	add_child(shape)
	_cavity_material = _mat(CAVITY, 0.0, 0.72, 0.12)
	_cavity = _box("Cavity", SIZE, Vector3.ZERO, _cavity_material, self)
	for edge in [["Top", Vector3(3.8, 0.3, 0.7), Vector3(0.0, 1.35, -0.1)], ["Bottom", Vector3(3.8, 0.3, 0.7), Vector3(0.0, -1.35, -0.1)],
			["Left", Vector3(0.3, 2.4, 0.7), Vector3(-1.75, 0.0, -0.1)], ["Right", Vector3(0.3, 2.4, 0.7), Vector3(1.75, 0.0, -0.1)]]:
		_frame.append(_box("Frame" + edge[0], edge[1], edge[2], _mat(BORDER, 0.0, 0.62, 0.32), self))
	_build_cover()
	_build_notches()
	_build_wreck()
	set_state(WeakPoints.SHUT)


static func _mat(color: Color, energy := 0.0, roughness := 0.58, metallic := 0.24) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	Palette.surface_grain(material)
	if energy > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = energy
	return material


static func _bevel_mesh(size: Vector3) -> ArrayMesh:
	var h := size * 0.5
	var b := minf(0.03, minf(h.x, minf(h.y, h.z)) * 0.35)
	var xi := h.x - b
	var yi := h.y - b
	var zi := h.z - b
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_quad := func(a: Vector3, c0: Vector3, c1: Vector3, d: Vector3, n: Vector3) -> void:
		var nn := n.normalized()
		if nn.length_squared() < 0.0001:
			return
		var uv := func(p: Vector3) -> Vector2:
			var an := Vector3(absf(nn.x), absf(nn.y), absf(nn.z))
			if an.y >= an.x and an.y >= an.z:
				return Vector2(p.x, p.z) * 0.5
			if an.x >= an.z:
				return Vector2(p.z, p.y) * 0.5
			return Vector2(p.x, p.y) * 0.5
		for tri in [[a, c0, c1], [a, c1, d]]:
			var p0: Vector3 = tri[0]
			var p1: Vector3 = tri[1]
			var p2: Vector3 = tri[2]
			if (p1 - p0).cross(p2 - p0).length_squared() < 1e-12:
				continue
			if (p1 - p0).cross(p2 - p0).dot(nn) > 0.0:
				var tmp := p1
				p1 = p2
				p2 = tmp
			for v in [p0, p1, p2]:
				st.set_normal(nn)
				st.set_uv(uv.call(v))
				st.add_vertex(v)
	add_quad.call(Vector3(-xi, -yi, h.z), Vector3(xi, -yi, h.z), Vector3(xi, yi, h.z), Vector3(-xi, yi, h.z), Vector3.BACK)
	add_quad.call(Vector3(xi, -yi, -h.z), Vector3(-xi, -yi, -h.z), Vector3(-xi, yi, -h.z), Vector3(xi, yi, -h.z), Vector3.FORWARD)
	add_quad.call(Vector3(h.x, -yi, zi), Vector3(h.x, -yi, -zi), Vector3(h.x, yi, -zi), Vector3(h.x, yi, zi), Vector3.RIGHT)
	add_quad.call(Vector3(-h.x, -yi, -zi), Vector3(-h.x, -yi, zi), Vector3(-h.x, yi, zi), Vector3(-h.x, yi, -zi), Vector3.LEFT)
	add_quad.call(Vector3(-xi, h.y, zi), Vector3(xi, h.y, zi), Vector3(xi, h.y, -zi), Vector3(-xi, h.y, -zi), Vector3.UP)
	add_quad.call(Vector3(-xi, -h.y, -zi), Vector3(xi, -h.y, -zi), Vector3(xi, -h.y, zi), Vector3(-xi, -h.y, zi), Vector3.DOWN)
	if b > 0.0001:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				add_quad.call(Vector3(-xi, sy * h.y, sz * zi), Vector3(xi, sy * h.y, sz * zi),
					Vector3(xi, sy * yi, sz * h.z), Vector3(-xi, sy * yi, sz * h.z), Vector3(0.0, sy, sz))
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				add_quad.call(Vector3(sx * xi, sy * h.y, -zi), Vector3(sx * xi, sy * h.y, zi),
					Vector3(sx * h.x, sy * yi, zi), Vector3(sx * h.x, sy * yi, -zi), Vector3(sx, sy, 0.0))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				add_quad.call(Vector3(sx * h.x, -yi, sz * zi), Vector3(sx * h.x, yi, sz * zi),
					Vector3(sx * xi, yi, sz * h.z), Vector3(sx * xi, -yi, sz * h.z), Vector3(sx, 0.0, sz))
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var nn := Vector3(sx, sy, sz).normalized()
					var p0 := Vector3(sx * h.x, sy * yi, sz * zi)
					var p1 := Vector3(sx * xi, sy * h.y, sz * zi)
					var p2 := Vector3(sx * xi, sy * yi, sz * h.z)
					if (p1 - p0).cross(p2 - p0).dot(nn) > 0.0:
						var tmp := p1
						p1 = p2
						p2 = tmp
					for v in [p0, p1, p2]:
						st.set_normal(nn)
						st.set_uv(Vector2(v.x, v.y) * 0.5)
						st.add_vertex(v)
	st.generate_tangents()
	return st.commit()


static func _box(label: String, size: Vector3, at: Vector3, material: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = _bevel_mesh(size)
	mi.material_override = material
	mi.position = at
	if parent != null:
		parent.add_child(mi)
	return mi


func _build_cover() -> void:
	_cover = Node3D.new()
	_cover.name = "Cover"
	_cover.position = Vector3(0.0, 0.0, -0.15)
	add_child(_cover)
	_box("Plate", SIZE, Vector3.ZERO, _mat(COVER, 0.0, 0.52, 0.24), _cover)
	var edge := _mat(EDGE, 0.0, 0.56, 0.18)
	_box("EdgeTop", Vector3(3.2, 0.1, 0.1), Vector3(0.0, 1.2, -0.4), edge, _cover)
	_box("EdgeBottom", Vector3(3.2, 0.1, 0.1), Vector3(0.0, -1.2, -0.4), edge, _cover)
	_box("EdgeLeft", Vector3(0.1, 2.4, 0.1), Vector3(-1.6, 0.0, -0.4), edge, _cover)
	_box("EdgeRight", Vector3(0.1, 2.4, 0.1), Vector3(1.6, 0.0, -0.4), edge, _cover)
	var seam := _mat(BORDER, 0.0, 0.64, 0.30)
	_box("SeamH", Vector3(3.0, 0.06, 0.06), Vector3(0.0, 0.0, -0.4), seam, _cover)
	_box("SeamV", Vector3(0.06, 2.2, 0.06), Vector3(0.0, 0.0, -0.4), seam, _cover)


func _build_notches() -> void:
	_notches = Node3D.new()
	_notches.name = "Notches"
	_notches.position = Vector3(0.0, 0.0, -0.42)
	add_child(_notches)
	_notch_material = _mat(NOTCH, NOTCH_ENERGY, 0.30, 0.08)
	for i in NOTCH_COUNT:
		var angle := TAU * float(i) / float(NOTCH_COUNT)
		var notch := _box("Notch%d" % i, Vector3(0.28, 0.28, 0.1), Vector3(cos(angle) * 0.6, sin(angle) * 0.6, 0.0), _notch_material, _notches)
		notch.rotation.z = angle


func _build_wreck() -> void:
	_wreck = Node3D.new()
	_wreck.name = "Wreck"
	add_child(_wreck)
	var wear := _mat(WEAR, 0.0, 0.72, 0.18)
	_box("StubA", Vector3(0.22, 0.22, 0.55), Vector3(-0.5, 0.3, -0.3), wear, _wreck).rotation = Vector3(0.0, 0.3, 0.4)
	_box("StubB", Vector3(0.18, 0.18, 0.4), Vector3(0.45, -0.35, -0.25), wear, _wreck).rotation = Vector3(0.2, -0.3, -0.5)
	_box("Grit", Vector3(0.9, 0.12, 0.5), Vector3(0.2, -1.05, -0.5), _mat(Palette.SANDSTONE, 0.0, 0.84, 0.04), _wreck)


func set_state(value: int) -> void:
	state = value
	collision_layer = Augments.STAKE_MASK if value == WeakPoints.OPEN else 0
	if _cover == null:
		return
	_cover.visible = value == WeakPoints.SHUT
	_cavity.visible = value != WeakPoints.SHUT
	_notches.visible = value == WeakPoints.OPEN
	_wreck.visible = value == WeakPoints.BROKEN
	_frame[3].visible = value != WeakPoints.BROKEN
	_frame[0].rotation.z = 0.22 if value == WeakPoints.BROKEN else 0.0
	_frame[0].position = Vector3(-0.3, 1.2, -0.1) if value == WeakPoints.BROKEN else Vector3(0.0, 1.35, -0.1)
	_notch_material.emission_energy_multiplier = NOTCH_ENERGY if value == WeakPoints.OPEN else 0.0


func lit_colors() -> Array:
	var out := []
	for mi in find_children("*", "MeshInstance3D", true, false):
		var material := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if mi.is_visible_in_tree() and material != null and material.emission_enabled and material.emission_energy_multiplier > 0.0:
			out.append(material.emission)
	return out


static func make_plate() -> MeshInstance3D:
	var plate := _box("SeamPlate", Vector3(SIZE.x, SIZE.y, 0.2), Vector3.ZERO, _mat(COVER, 0.0, 0.52, 0.24), null)
	_box("PlateEdge", Vector3(SIZE.x + 0.1, 0.1, 0.24), Vector3(0.0, SIZE.y * 0.5, 0.0), _mat(EDGE, 0.0, 0.56, 0.18), plate)
	plate.set_meta("inert", true)
	return plate


func hookable() -> bool:
	return state == WeakPoints.OPEN and collision_layer == Augments.STAKE_MASK


func knock(_direction: Vector3, _force: float) -> void:
	pass


func flash() -> void:
	pass

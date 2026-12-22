extends Node3D
# The six parks on the horizon round the very old hole, each an outline of its own that stands on the
# land with a few lamps lit. Drawn, never live: nothing here collides or casts a shadow. Dusk haze
# takes the inside of a shape away, so the paint is never darker than the haze it stands in.

const FlashGuard := preload("res://src/core/flash_guard.gd")

const FAR_R := 430.0
const STONE := Color(0.93, 0.76, 0.62)
const SHADE := Color(0.83, 0.65, 0.55)
const PALE := Color(0.98, 0.85, 0.70)
const WINDOW := Color(1.0, 0.82, 0.42)
const RED := Color(1.0, 0.18, 0.10)
# In the order they were played, each on its own bearing (degrees from the way home).
const ROWS := [
	{"park": "Dam", "bearing": 34.0},
	{"park": "Flume", "bearing": 88.0},
	{"park": "Yard", "bearing": 142.0},
	{"park": "Pit", "bearing": 196.0},
	{"park": "Isles", "bearing": 262.0},
	{"park": "Crown", "bearing": 320.0},
]

var _paints := {}


func build(ground_y: float) -> void:
	name = "FarParks"
	for row in ROWS:
		var bearing := deg_to_rad(float(row["bearing"]))
		var spot := Node3D.new()
		spot.name = String(row["park"])
		spot.position = Vector3(sin(bearing) * FAR_R, ground_y, cos(bearing) * FAR_R)
		# Each shape's +Z looks back at the bowl.
		spot.rotation.y = bearing + PI
		add_child(spot)
		call("_build_" + String(row["park"]).to_lower(), spot)


# A wide wall with two gate towers, five spill bays and rows of lit windows.
func _build_dam(spot: Node3D) -> void:
	_box(spot, Vector3(150.0, 34.0, 10.0), Vector3(0.0, 17.0, 0.0), STONE)
	_box(spot, Vector3(158.0, 4.0, 14.0), Vector3(0.0, 36.0, 0.0), PALE)
	for k in 5:
		var x := -40.0 + k * 20.0
		_box(spot, Vector3(10.0, 20.0, 1.0), Vector3(x, 14.0, 5.4), SHADE)
		_box(spot, Vector3(3.0, 24.0, 2.0), Vector3(x + 10.0, 12.0, 6.0), PALE)
	for side in [-1.0, 1.0]:
		var x: float = side * 62.0
		_box(spot, Vector3(20.0, 58.0, 14.0), Vector3(x, 29.0, 1.0), STONE)
		_cone(spot, 15.0, 0.0, 14.0, Vector3(x, 65.0, 1.0), SHADE, 4)
		for k in 4:
			_lamp(spot, Vector3(2.6, 3.6, 0.6), Vector3(x, 14.0 + k * 11.0, 8.4), WINDOW)
	for k in 11:
		_lamp(spot, Vector3(2.4, 2.4, 0.6), Vector3(-45.0 + k * 9.0, 29.0, 5.4), WINDOW)


# A water tower on four legs and the trestle that carries the flume away from it.
func _build_flume(spot: Node3D) -> void:
	for side in [-1.0, 1.0]:
		for depth in [-1.0, 1.0]:
			_beam(spot, Vector3(side * 17.0, 0.0, depth * 9.0), Vector3(side * 10.0, 52.0, depth * 6.0), 3.0, SHADE)
	_cone(spot, 17.0, 17.0, 24.0, Vector3(0.0, 64.0, 0.0), STONE, 12)
	_cone(spot, 20.0, 0.0, 14.0, Vector3(0.0, 83.0, 0.0), PALE, 12)
	_box(spot, Vector3(140.0, 4.0, 6.0), Vector3(-75.0, 36.0, 0.0), PALE)
	for k in 6:
		var x := -30.0 - k * 22.0
		for side in [-1.0, 1.0]:
			_beam(spot, Vector3(x + side * 8.0, 0.0, 0.0), Vector3(x + side * 3.0, 35.0, 0.0), 2.0, SHADE)
		_beam(spot, Vector3(x - 7.0, 6.0, 0.0), Vector3(x + 4.0, 30.0, 0.0), 1.4, SHADE)
		_lamp(spot, Vector3(2.6, 2.6, 0.8), Vector3(x, 40.0, 3.0), WINDOW)
	_lamp(spot, Vector3(4.0, 5.0, 0.8), Vector3(0.0, 62.0, 17.5), WINDOW)


# The pithead: an open frame with its wheel, the winding house, and one red lamp.
func _build_yard(spot: Node3D) -> void:
	for side in [-1.0, 1.0]:
		_beam(spot, Vector3(side * 24.0, 0.0, 6.0), Vector3(side * 5.0, 78.0, 0.0), 3.6, STONE)
		_beam(spot, Vector3(side * 6.0, 76.0, 0.0), Vector3(side * 6.0 + 30.0, 0.0, -8.0), 2.6, SHADE)
	for k in 3:
		var y := 18.0 + k * 19.0
		var half := lerpf(24.0, 5.0, y / 78.0)
		_beam(spot, Vector3(-half, y, 3.0), Vector3(half, y, 3.0), 2.2, SHADE)
		_beam(spot, Vector3(-half, y, 3.0), Vector3(half * 0.7, y + 16.0, 2.0), 1.4, SHADE)
	var wheel := TorusMesh.new()
	wheel.inner_radius = 11.0
	wheel.outer_radius = 14.0
	var rim := _part(spot, wheel, Vector3(0.0, 78.0, 1.0), _paint(PALE))
	rim.rotation.x = PI * 0.5
	for k in 3:
		_box(spot, Vector3(25.0, 1.4, 1.4), Vector3(0.0, 78.0, 1.0), PALE).rotation.z = PI * k / 3.0
	_box(spot, Vector3(36.0, 22.0, 14.0), Vector3(-44.0, 11.0, 0.0), STONE)
	_box(spot, Vector3(40.0, 4.0, 16.0), Vector3(-44.0, 24.0, 0.0), SHADE)
	for k in 3:
		_lamp(spot, Vector3(4.0, 5.0, 0.6), Vector3(-55.0 + k * 11.0, 11.0, 7.4), WINDOW)
	_lamp(spot, Vector3(5.0, 5.0, 5.0), Vector3(0.0, 95.0, 1.0), RED)


# All of the Pit is below its ground, so from here it is a broken rim round a shaft of lamp light.
func _build_pit(spot: Node3D) -> void:
	for k in 14:
		var a := TAU * k / 14.0
		var tall := 14.0 + 22.0 * absf(sin(k * 2.7))
		var tooth := _cone(spot, 13.0, 3.0, tall, Vector3(sin(a) * 58.0, tall * 0.5, cos(a) * 30.0), STONE if k % 2 == 0 else SHADE, 5)
		tooth.rotation.z = 0.18 * sin(k * 1.9)
		if k % 3 == 0:
			_lamp(spot, Vector3(3.0, 3.0, 3.0), Vector3(sin(a) * 58.0, tall + 2.0, cos(a) * 30.0), WINDOW)
	var column := CylinderMesh.new()
	column.top_radius = 26.0
	column.bottom_radius = 10.0
	column.height = 90.0
	column.cap_top = false
	column.cap_bottom = false
	var beam := StandardMaterial3D.new()
	beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.albedo_color = Color(1.0, 0.76, 0.42, 0.24)
	_part(spot, column, Vector3(0.0, 45.0, 0.0), beam)


# Three islands riding at three heights, tied down to the rock under them.
func _build_isles(spot: Node3D) -> void:
	_cone(spot, 40.0, 14.0, 16.0, Vector3(0.0, 8.0, 0.0), SHADE, 7)
	for isle in [[Vector3(-44.0, 52.0, 0.0), 24.0], [Vector3(8.0, 78.0, 0.0), 32.0], [Vector3(56.0, 46.0, 0.0), 18.0]]:
		var at: Vector3 = isle[0]
		var wide: float = isle[1]
		_cone(spot, wide, wide, 6.0, at, PALE, 9)
		_cone(spot, 2.0, wide * 0.92, wide * 1.1, at - Vector3(0.0, wide * 0.55 + 3.0, 0.0), STONE, 7)
		for k in 3:
			_cone(spot, 3.4, 0.0, 11.0, at + Vector3((k - 1) * wide * 0.45, 8.5, 0.0), SHADE, 6)
		_beam(spot, at - Vector3(0.0, wide * 1.1, 0.0), Vector3(at.x * 0.45, 14.0, 0.0), 1.1, SHADE)
		for side in [-1.0, 1.0]:
			_lamp(spot, Vector3(2.8, 2.8, 2.8), at + Vector3(side * wide * 0.7, 0.0, wide), WINDOW)


# The spire: stepped, thin, ringed near the top.
func _build_crown(spot: Node3D) -> void:
	for side in [-1.0, 1.0]:
		_beam(spot, Vector3(side * 34.0, 0.0, 0.0), Vector3(side * 8.0, 46.0, 0.0), 4.0, SHADE)
	_cone(spot, 15.0, 9.0, 52.0, Vector3(0.0, 26.0, 0.0), STONE, 8)
	_cone(spot, 8.0, 4.5, 50.0, Vector3(0.0, 77.0, 0.0), STONE, 8)
	_cone(spot, 4.5, 0.0, 46.0, Vector3(0.0, 125.0, 0.0), PALE, 6)
	var halo := TorusMesh.new()
	halo.inner_radius = 17.0
	halo.outer_radius = 20.0
	var ring := _part(spot, halo, Vector3(0.0, 104.0, 0.0), _paint(PALE))
	ring.rotation.x = 0.22
	for y in [34.0, 66.0, 94.0]:
		_lamp(spot, Vector3(3.2, 4.0, 3.2), Vector3(0.0, y, lerpf(14.0, 6.0, y / 100.0)), WINDOW)
	_lamp(spot, Vector3(4.0, 4.0, 4.0), Vector3(0.0, 150.0, 0.0), WINDOW)


func _paint(colour: Color) -> StandardMaterial3D:
	if not _paints.has(colour):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = colour
		_paints[colour] = material
	return _paints[colour]


func _part(spot: Node3D, mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = at
	spot.add_child(view)
	return view


func _box(spot: Node3D, size: Vector3, at: Vector3, colour: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	return _part(spot, box, at, _paint(colour))


func _cone(spot: Node3D, bottom: float, top: float, tall: float, at: Vector3, colour: Color, sides: int) -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.bottom_radius = bottom
	cone.top_radius = top
	cone.height = tall
	cone.radial_segments = sides
	cone.rings = 0
	return _part(spot, cone, at, _paint(colour))


func _beam(spot: Node3D, from: Vector3, to: Vector3, thick: float, colour: Color) -> MeshInstance3D:
	var view := _box(spot, Vector3(thick, from.distance_to(to), thick), (from + to) * 0.5, colour)
	view.basis = Basis(Quaternion(Vector3.UP, (to - from).normalized()))
	return view


func _lamp(spot: Node3D, size: Vector3, at: Vector3, colour: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.emission_enabled = true
	material.emission = colour
	FlashGuard.set_emission(material, 1.0, 2.4)
	var box := BoxMesh.new()
	box.size = size
	return _part(spot, box, at, material)

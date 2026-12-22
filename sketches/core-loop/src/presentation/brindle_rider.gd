extends Node3D

const Shapes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const INK := Color("0a1720")
const COAT := Color("10343e")
const TEAL := Color("347077")
const GOLD := Color("ffb333")
const SUN := Color("fff1a6")
const FUR := Color("fff1c9")
const RUST := Color("ec4a21")
const SEATED_SCALE := 1.65
const SEAT := Vector3(0, 0.44, 0.24)

var _paint := Palette.solid(Color.WHITE, 0.0, false)
var _driver
var _landing := 0.0
var _head: Node3D
var _eyes: Node3D
var _arms: Array[Node3D] = []


func _init() -> void:
	name = "Admiral"
	_paint.vertex_color_use_as_albedo = true
	_paint.next_pass = InkOutline.ink("enemy")
	var weathered := Palette.look_texture("rusted-salvaged-plate-worn", true)
	_paint.roughness_texture = weathered
	_paint.uv1_triplanar = true
	_paint.uv1_scale = Vector3.ONE * 0.72
	Palette.enamel_wear(_paint)
	_part("Greatcoat", _coat(), Vector3.ZERO)
	_head = _part("PeakedCap", _badger(), Vector3(0, 1.47, -0.05))
	_eyes = _part("Eyes", _eyes_open(), Vector3(0, 0.1, -0.86))
	_eyes.reparent(_head, false)
	var sleeve := _sleeve()
	for side in [-1.0, 1.0]:
		_arms.append(_part("Port" if side < 0 else "Starboard", sleeve, Vector3(side * 0.82, 0.83, 0)))
	position = SEAT
	pose(0.0, 0.0)


func _ready() -> void:
	var sled = get_parent()
	if sled.get("role") == "scooter" and sled.boss.phase == 4:
		_driver = sled.boss.ctx.player
		_mount_boosters(sled)


static func _mount_boosters(sled: Node3D) -> void:
	var socket := _surface()
	var exhaust := _surface()
	var length := 0.75 if MotionPrefs.reduced_motion else 1.65
	for side in [-1, 1]:
		var nozzle := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.67 * side, -0.07, 1.23))
		socket.set_color(INK.srgb_to_linear())
		Shapes.bevel_cyl(socket, Vector3.ZERO, 0.32, 0.39, 0.68, 12, 0.05, 0.5, nozzle)
		socket.set_color(GOLD.srgb_to_linear())
		Shapes.bevel_cyl(socket, Vector3.UP * 0.29, 0.42, 0.42, 0.12, 12, 0.03, 0.5, nozzle)
		exhaust.set_color(RUST.srgb_to_linear())
		Shapes.bevel_cyl(exhaust, Vector3.UP * (0.32 + length * 0.5), 0.32, 0.035, length, 8, 0.02, 0.5, nozzle)
		exhaust.set_color(SUN.srgb_to_linear())
		Shapes.bevel_cyl(exhaust, Vector3.UP * 0.44, 0.35, 0.31, 0.22, 12, 0.02, 0.5, nozzle)
	for surface in [socket, exhaust]:
		var view := MeshInstance3D.new()
		view.name = "FurnaceExhaust" if surface == exhaust else "BoosterSockets"
		view.mesh = surface.commit()
		var mat := Palette.solid(Color.WHITE, 0.0, false)
		mat.vertex_color_use_as_albedo = true
		if surface == exhaust:
			mat.emission_enabled = true
			mat.emission = Color("ff5219")
			mat.emission_energy_multiplier = FlashGuard.emit(1.4 if MotionPrefs.reduced_motion else 2.6)
		view.material_override = mat
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sled.add_child(view)


func pose(flight: float, landed: float) -> void:
	var flinch := smoothstep(0.0, 0.23, flight)
	var give := smoothstep(0.56, 1.0, flight)
	var flop := smoothstep(0.0, 0.34, landed)
	var nod := sin(PI * clampf((landed - 0.09) / 0.26, 0.0, 1.0))
	_head.rotation = Vector3(-0.12 + 0.57 * flinch - 0.52 * give + 0.39 * flop, -0.26 * sin(PI * flight), -0.21 * flinch + 0.3 * give - 0.31 * flop + 0.29 * nod)
	_eyes.scale.y = (1.0 + 0.36 * flinch) * (1.0 - 0.94 * smoothstep(0.93, 1.0, flight))
	for index in _arms.size():
		var side := -1.0 if index == 0 else 1.0
		var reach := smoothstep(0.06 * index, 0.36 + 0.1 * index, flight)
		var slack := smoothstep(0.49 + 0.12 * index, 1.0, flight)
		var slap := sin(PI * clampf((landed - 0.07 * index) / 0.28, 0.0, 1.0))
		var spread := 0.15 + (2.21 - 0.4 * index) * reach - 1.58 * slack
		_arms[index].rotation = Vector3(1.26 - reach + 0.92 * slack - 0.69 * slap, 0, side * lerpf(spread, 0.14, flop))


func _part(label: String, mesh: ArrayMesh, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = _paint
	part.position = at
	add_child(part)
	return part


static func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


static func _cut(surface: SurfaceTool, tint: Color, at: Vector3, size: Vector3, angle := 0.0) -> void:
	surface.set_color(tint.srgb_to_linear())
	Shapes.bevel_box(surface, Vector3.ZERO, size, 0.13, 0.5, Transform3D(Basis(Vector3.BACK, angle), at))


static func _ring(surface: SurfaceTool, tint: Color, height: float, bottom: float, top: float, depth: float) -> void:
	surface.set_color(tint.srgb_to_linear())
	Shapes.bevel_cyl(surface, Vector3.UP * height, bottom, top, depth, 12, 0.04, 0.5, Transform3D(Basis.from_scale(Vector3(1, 1, 0.76)), Vector3.ZERO))


static func _coat() -> ArrayMesh:
	var surface := _surface()
	_ring(surface, INK, 0.07, 0.73, 0.78, 0.42)
	_ring(surface, COAT, 0.58, 0.72, 1.0, 0.91)
	_ring(surface, GOLD, 0.27, 0.79, 0.79, 0.1)
	_ring(surface, RUST, 1.01, 0.93, 0.84, 0.35)
	_cut(surface, RUST, Vector3(0, 0.76, -0.71), Vector3(0.59, 0.59, 0.16), PI / 4)
	for side in [-1.0, 1.0]:
		_cut(surface, GOLD, Vector3(0.53 * side, 0.64, -0.56), Vector3(0.1, 0.62, 0.15), -0.62 * side)
		_cut(surface, INK, Vector3(0.49 * side, 0.03, -0.6), Vector3(0.61, 0.49, 0.94), -side * 0.2)
	return surface.commit()


static func _sleeve() -> ArrayMesh:
	var surface := _surface()
	_ring(surface, COAT, -0.4, 0.33, 0.45, 1.13)
	_ring(surface, GOLD, 0.09, 0.49, 0.38, 0.24)
	_ring(surface, SUN, 0.21, 0.39, 0.31, 0.08)
	_ring(surface, GOLD, -0.71, 0.38, 0.39, 0.1)
	_ring(surface, GOLD, -0.93, 0.4, 0.38, 0.16)
	_cut(surface, INK, Vector3(0, -1.24, 0), Vector3(0.66, 0.67, 0.67))
	for finger in [-1, 0, 1]:
		_cut(surface, FUR, Vector3(0.21 * finger, -1.54, -0.19), Vector3(0.13, 0.24, 0.18))
	return surface.commit()


static func _eyes_open() -> ArrayMesh:
	var surface := _surface()
	for side in [-1.0, 1.0]:
		_cut(surface, GOLD, Vector3(side * 0.41, 0, 0), Vector3(0.38, 0.23, 0.1), side * 0.21)
		_cut(surface, INK, Vector3(side * 0.4, 0.02, -0.06), Vector3(0.1, 0.21, 0.05))
		_cut(surface, SUN, Vector3(side * 0.4 - 0.04, 0.06, -0.09), Vector3(0.07, 0.07, 0.04))
	return surface.commit()


static func _badger() -> ArrayMesh:
	var surface := _surface()
	_ring(surface, INK, 0.1, 0.87, 1.14, 1.23)
	for side in [-1.0, 1.0]:
		_cut(surface, FUR, Vector3(side * 0.94, 0.52, -0.02), Vector3(0.49, 0.61, 0.48), -side * 0.46)
		_cut(surface, INK, Vector3(side * 0.97, 0.54, -0.22), Vector3(0.31, 0.4, 0.19), -side * 0.46)
		_cut(surface, FUR, Vector3(side * 0.79, -0.04, -0.34), Vector3(0.59, 0.97, 0.61), side * 0.49)
		_cut(surface, INK, Vector3(side * 0.43, 0.05, -0.64), Vector3(0.66, 0.9, 0.41), -side * 0.4)
		_cut(surface, SUN, Vector3(side * 0.95, 0.05, -0.52), Vector3(0.53, 0.23, 0.21), -side * 0.51)
		_cut(surface, FUR, Vector3(side * 0.41, 0.26, -0.9), Vector3(0.57, 0.1, 0.13), side * 0.28)
	_cut(surface, FUR, Vector3(0, 0.12, -0.78), Vector3(0.32, 0.84, 0.33))
	_cut(surface, FUR, Vector3(0, -0.26, -0.91), Vector3(0.69, 0.47, 0.56))
	_cut(surface, INK, Vector3(0, -0.15, -1.17), Vector3(0.42, 0.27, 0.21))
	_cut(surface, TEAL, Vector3(-0.04, -0.08, -1.27), Vector3(0.19, 0.05, 0.03))
	_cut(surface, INK, Vector3(0, -0.39, -1.18), Vector3(0.24, 0.09, 0.06))
	_ring(surface, INK, 0.53, 0.97, 0.99, 0.25)
	_cut(surface, INK, Vector3(0, 0.48, -0.87), Vector3(1.85, 0.13, 0.72))
	_ring(surface, GOLD, 0.65, 1.03, 1.12, 0.15)
	_ring(surface, COAT, 0.98, 1.08, 1.49, 0.56)
	_ring(surface, SUN, 1.18, 1.385, 1.43, 0.045)
	_ring(surface, GOLD, 1.26, 1.5, 1.46, 0.12)
	_ring(surface, TEAL, 1.43, 1.43, 0.48, 0.26)
	_cut(surface, GOLD, Vector3(0, 1.02, -1.08), Vector3(0.68, 0.68, 0.19), PI / 4)
	_cut(surface, INK, Vector3(0, 1.02, -1.17), Vector3(0.54, 0.54, 0.09), PI / 4)
	_cut(surface, SUN, Vector3(0, 1.03, -1.23), Vector3(0.075, 0.44, 0.04))
	_cut(surface, SUN, Vector3(0, 1.11, -1.23), Vector3(0.26, 0.07, 0.04))
	for side in [-1.0, 1.0]:
		_cut(surface, SUN, Vector3(side * 0.1, 0.88, -1.23), Vector3(0.26, 0.08, 0.04), side * 0.6)
		_cut(surface, GOLD, Vector3(side * 0.63, 1.01, -0.92), Vector3(0.49, 0.09, 0.09), side * 0.3)
	return surface.commit()


# Give the order with one hand, then chop down at the end of the mark.
func signal_order(remaining: float, side: float) -> void:
	var up := smoothstep(0.0, 0.23, remaining)
	var turn := 0.0 if MotionPrefs.reduced_motion else side * 0.18 * up
	_head.rotation = Vector3(-0.19, turn, turn)
	for i in 2:
		var hand := -1.0 if i == 0 else 1.0
		var wave := up if hand == side else 0.0
		_arms[i].rotation = Vector3(1.25 + wave * 0.87, 0.0, hand * (0.18 + wave * 1.03))


func absorb_landing(fraction: float) -> void:
	if MotionPrefs.reduced_motion:
		return
	_landing = fraction
	position = Vector3(-2.75, 3.78, 1.2).lerp(Vector3(-2.75, 1.8, -3.6), fraction)


func _process(_delta: float) -> void:
	if not is_instance_valid(_driver) or get_parent().get("role") != "scooter":
		set_process(false)
		return
	var driver: Vector3 = _driver.shown_position()
	var face := (driver - global_position).slide(Vector3.UP)
	if face.length_squared() > 0.05:
		var pitch := Basis(get_parent_node_3d().global_basis.x, -0.82 * _landing)
		global_basis = pitch * Basis.looking_at(face).scaled(Vector3.ONE * SEATED_SCALE)
	signal_order(1.0, -1.0)

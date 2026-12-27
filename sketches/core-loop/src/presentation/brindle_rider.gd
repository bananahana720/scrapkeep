extends Node3D

const Shapes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Cover := preload("res://src/combat/horde_cover.gd")
const BODY := preload("res://assets/models/bosses/brindle_admiral.glb")
const TRIM := preload("res://assets/models/bosses/brindle_admiral_detail1.glb")
const INK := Color("0a1720")
const COAT := Color("10343e")
const GOLD := Color("ffb333")
const SUN := Color("fff1a6")
const FUR := Color("fff1c9")
const RUST := Color("ec4a21")
const SEATED_SCALE := 1.65
const SEAT := Vector3(0, 0.44, 0.24)

var _driver
var _landing := 0.0
var _head: Node3D
var _jaw: Node3D
var _lids: Node3D
var _tails: Node3D
var _arms: Array[Node3D] = []


func _init() -> void:
	name = "Admiral"
	var body := BODY.instantiate()
	var trim := TRIM.instantiate()
	for part in trim.find_children("*", "MeshInstance3D", true, false):
		var joint := body.find_child(part.name, true, false)
		part.owner = null
		part.get_parent().remove_child(part)
		joint.add_child(part)
		part.transform = Transform3D.IDENTITY
	trim.free()
	for part in body.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i).duplicate() as StandardMaterial3D
			paint.vertex_color_use_as_albedo = true
			paint.next_pass = InkOutline.ink("enemy")
			part.set_surface_override_material(i, paint)
	var rig := body.find_child("Admiral", true, false)
	if rig == null:
		rig = body
	for joint in rig.get_children():
		joint.owner = null
		rig.remove_child(joint)
		add_child(joint)
	body.free()
	_head = get_node("Head")
	_lids = _head.get_node("Lids")
	_jaw = _head.get_node("Jaw")
	_tails = get_node("Tails")
	_arms = [get_node("Port"), get_node("Starboard")]
	position = SEAT
	pose(0.0, 0.0)


func _ready() -> void:
	var sled = get_parent()
	if sled.get("role") == "scooter" and sled.boss.phase == 4:
		_driver = sled.boss.ctx.player
		mount_boosters(sled)
		Cover.register_hull(sled)


# The burners, which the scooter gets only as the last phase begins.
static func warm_views() -> Array[Node]:
	var stand := Node3D.new()
	mount_boosters(stand)
	var views := stand.get_children()
	for view in views:
		stand.remove_child(view)
	stand.free()
	return views


static func mount_boosters(sled: Node3D) -> void:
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
	_lids.rotation.x = -0.6 * smoothstep(0.93, 1.0, flight)
	_jaw.rotation.x = -0.35 * flinch * (1.0 - give)
	_tails.rotation.x = -0.8 * sin(PI * flight)
	for index in _arms.size():
		var side := -1.0 if index == 0 else 1.0
		var reach := smoothstep(0.06 * index, 0.36 + 0.1 * index, flight)
		var slack := smoothstep(0.49 + 0.12 * index, 1.0, flight)
		var slap := sin(PI * clampf((landed - 0.07 * index) / 0.28, 0.0, 1.0))
		var spread := 0.15 + (2.21 - 0.4 * index) * reach - 1.58 * slack
		_arms[index].rotation = Vector3(1.26 - reach + 0.92 * slack - 0.69 * slap, 0, side * lerpf(spread, 0.14, flop))


static func _surface() -> SurfaceTool:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	return surface


# Give the order with one hand, then chop down at the end of the mark.
func signal_order(remaining: float, side: float) -> void:
	var up := smoothstep(0.0, 0.23, remaining)
	var turn := 0.0 if MotionPrefs.reduced_motion else side * 0.18 * up
	_head.rotation = Vector3(-0.19, turn, turn)
	_jaw.rotation.x = -0.25 * up
	for i in 2:
		var hand := -1.0 if i == 0 else 1.0
		var wave := up if hand == side else 0.0
		_arms[i].rotation = Vector3(1.25 + wave * 0.87, 0.0, hand * (0.18 + wave * 1.03))


# One arm straight out before him, thrust three times. The other stays on his ledger.
func point_ahead(elapsed: float, side: float) -> void:
	var out := smoothstep(0.0, 0.18, elapsed)
	var thrust := 0.0 if MotionPrefs.reduced_motion else 0.22 * absf(sin(elapsed * 6.0))
	_head.rotation = Vector3(-0.1, 0.0, 0.0)
	_jaw.rotation.x = -0.3 * out
	for i in 2:
		var hand := -1.0 if i == 0 else 1.0
		var share := out if hand == side else 0.0
		_arms[i].rotation = Vector3(1.25 + share * (0.45 - thrust), 0.0, hand * 0.18 * (1.0 - share))


func absorb_landing(fraction: float) -> void:
	if MotionPrefs.reduced_motion:
		return
	_landing = fraction
	position = Vector3(-2.75, 3.78, 1.2).lerp(Vector3(-2.75, 1.8, -3.6), fraction)


# The middle of his coat and head on the seat, in the scooter's frame.
func torso() -> Transform3D:
	var lean := Basis(Vector3.RIGHT, -0.82 * _landing)
	return Transform3D(lean, position + lean * (Vector3.UP * 1.08 * SEATED_SCALE))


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

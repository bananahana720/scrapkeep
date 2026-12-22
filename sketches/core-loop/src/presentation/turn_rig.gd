extends Node3D

const CraftTurns := preload("res://src/core/craft_turns.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")

# What a pilot's turns look like on the ball. Every turn has its own place, bolted to the part of
# the ball that stays level. "at" is the bolt, "box" the room a part must stay inside.
const PLACES := {
	1: {"at": Vector3(-0.78, 0.34, 0.42), "box": AABB(Vector3(-1.08, 0.34, 0.18), Vector3(0.46, 0.34, 0.48))},
	2: {"at": Vector3(0.78, 0.34, 0.42), "box": AABB(Vector3(0.62, 0.34, 0.18), Vector3(0.46, 0.34, 0.48))},
	3: {"at": Vector3(0.0, 1.0, 0.0), "box": AABB(Vector3(-0.3, 1.02, -0.16), Vector3(0.6, 0.38, 0.32))},
	# The last one is a pair, this is its right half.
	4: {"at": Vector3(0.86, -0.42, -0.1), "box": AABB(Vector3(0.78, -0.76, -0.42), Vector3(0.40, 0.37, 0.64))},
}
const NODE := "TurnRig"
# The poles fan out for the camera behind the ball, so three, two and one read as an outline.
const POLE_FEET := [Vector3(-0.86, 0.38, 0.58), Vector3(-0.78, 0.38, 0.58), Vector3(-0.70, 0.38, 0.58)]
const POLE_TIPS := [Vector3(-1.02, 0.60, 0.58), Vector3(-0.86, 0.63, 0.58), Vector3(-0.68, 0.63, 0.58)]

var _ctx
var _shown: Array = []
var _poles: Array[Node3D] = []
var _shells: Array[Node3D] = []
var _drum_rings: Array[Node3D] = []


static func fit(record: Dictionary, context) -> void:
	var pod := record.get("pod") as Node3D
	if pod == null or pod.has_node(NODE):
		return
	var rig := new()
	rig.name = NODE
	rig._ctx = context
	pod.add_child(rig)
	rig._show_turns()


func poles() -> Array[Node3D]:
	return _poles


func _process(_delta: float) -> void:
	_show_turns()
	var combat = _ctx.get("spawner")
	if combat != null and not _shells.is_empty():
		var full: float = combat.lane_load() * _shells.size()
		for i in _shells.size():
			_shells[i].visible = full >= float(i + 1) - 0.001
	if combat != null and not _drum_rings.is_empty():
		var wound: float = combat.sable.charge() * _drum_rings.size()
		for i in _drum_rings.size():
			_drum_rings[i].visible = wound >= float(i + 1) - 0.001
	if _poles.is_empty():
		return
	var stock = combat.get("poles") if combat != null else null
	var left: int = stock.left() if stock != null else _poles.size()
	for i in _poles.size():
		_poles[i].visible = i < left


func _show_turns() -> void:
	var tree = _ctx.player.tree
	if tree.turns == _shown:
		return
	_shown = tree.turns.duplicate()
	_poles.clear()
	_shells.clear()
	_drum_rings.clear()
	for child in get_children():
		child.queue_free()
	for i in _shown.size():
		match String(CraftTurns.node(tree.class_id, _shown[i]).get("rig", "")):
			"pole_rack":
				_pole_rack()
			"coil":
				_coil(PLACES[i + 1])
			"ram_horn":
				_ram_horn()
			"barrels":
				_barrels()
			"nozzle":
				_nozzle()
			"charge_stack":
				_charge_stack()
			"jaw":
				_jaw()
			"grapnel":
				_grapnel()
			"tag_plate":
				_tag_plate()
			"circuit_ring":
				_circuit_ring()
			"stub_gun":
				_stub_gun()
			"shell_rack":
				_shell_rack()
			"two_weights":
				_two_weights()
			"fence_post":
				_fence_post()
			"storm_drum":
				_storm_drum()
			"trolley":
				_trolley()
			"crown_rod":
				_crown_rod()
			"yard_claws":
				_yard_claws()
			"storm_fins":
				_storm_fins()
			"wall_spike":
				_wall_spike()


func _pole_rack() -> void:
	var copper := PropMeshes.salvage_wear_material(Palette.COPPER, Palette.BRASS.lightened(0.18), Palette.ARC, 0.56, 0.48, 1.35, "sable_stake", 1.2)
	var dark := _dark()
	_box(Vector3(-0.78, 0.375, 0.56), Vector3(0.28, 0.07, 0.12), dark)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), dark)
	for i in POLE_TIPS.size():
		var foot: Vector3 = POLE_FEET[i]
		var tip: Vector3 = POLE_TIPS[i]
		var pole := Node3D.new()
		pole.transform = Transform3D(Basis(Quaternion(Vector3.UP, (tip - foot).normalized())), foot)
		add_child(pole)
		var length: float = foot.distance_to(tip)
		var shaft := CylinderMesh.new()
		shaft.top_radius = 0.03
		shaft.bottom_radius = 0.036
		shaft.height = length
		shaft.radial_segments = 8
		_part(pole, shaft, copper, Vector3.UP * length * 0.5)
		var head := _part(pole, PropMeshes.sable_stake_body(), copper, Vector3.UP * (length - 0.09))
		head.scale = Vector3.ONE * 0.26
		_poles.append(pole)


func _coil(place: Dictionary) -> void:
	var centre: Vector3 = place["box"].get_center()
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.42, 0.6)
	var dark := _dark()
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), dark)
	_drum(centre, 0.12, 0.32, dark)
	for i in 4:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.12
		ring.outer_radius = 0.215
		ring.rings = 18
		ring.ring_segments = 8
		_part(self, ring, copper, centre + Vector3.UP * (float(i) - 1.5) * 0.072)


func _ram_horn() -> void:
	var steel := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	var dark := _dark()
	_box(Vector3(-0.72, 0.40, 0.42), Vector3(0.18, 0.12, 0.26), dark)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), dark)
	var horn := CylinderMesh.new()
	horn.top_radius = 0.0
	horn.bottom_radius = 0.12
	horn.height = 0.36
	horn.radial_segments = 6
	var cone := _part(self, horn, steel, Vector3(-0.90, 0.51, 0.42))
	cone.basis = Basis(Quaternion(Vector3.UP, Vector3(-0.72, 0.62, 0.0).normalized()))


func _barrels() -> void:
	var steel := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	var dark := _dark()
	_box(Vector3(-0.84, 0.40, 0.42), Vector3(0.40, 0.11, 0.24), dark)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), dark)
	for x in [-0.97, -0.73]:
		_drum(Vector3(x, 0.56, 0.42), 0.065, 0.23, steel)


func _nozzle() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	var bell := CylinderMesh.new()
	bell.top_radius = 0.19
	bell.bottom_radius = 0.06
	bell.height = 0.30
	bell.radial_segments = 12
	_part(self, bell, brass, Vector3(-0.85, 0.52, 0.42))


func _charge_stack() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	var dark := _dark()
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), dark)
	_drum(Vector3(-0.85, 0.51, 0.42), 0.05, 0.33, dark)
	for i in 3:
		_drum(Vector3(-0.85, 0.40 + 0.11 * i, 0.42), 0.19, 0.06, brass)


func _jaw() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	var dark := _dark()
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), dark)
	_box(Vector3(-0.85, 0.38, 0.42), Vector3(0.24, 0.07, 0.16), dark)
	for side in [-1.0, 1.0]:
		_bar(Vector3(-0.85 + side * 0.10, 0.40, 0.42), Vector3(-0.85 + side * 0.20, 0.53, 0.42), brass)
		_bar(Vector3(-0.85 + side * 0.20, 0.53, 0.42), Vector3(-0.85 + side * 0.07, 0.66, 0.42), brass)


func _grapnel() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	_bar(Vector3(-0.85, 0.35, 0.42), Vector3(-0.85, 0.65, 0.42), brass)
	for side in [-1.0, 1.0]:
		_bar(Vector3(-0.85, 0.64, 0.42), Vector3(-0.85 + side * 0.20, 0.50, 0.42), brass)


func _tag_plate() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	_bar(Vector3(-0.74, 0.35, 0.42), Vector3(-0.74, 0.67, 0.42), brass)
	_box(Vector3(-0.90, 0.56, 0.42), Vector3(0.30, 0.20, 0.05), brass)


func _circuit_ring() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.10
	hoop.outer_radius = 0.165
	hoop.rings = 20
	hoop.ring_segments = 8
	_part(self, hoop, brass, Vector3(-0.85, 0.51, 0.42)).rotation.x = PI * 0.5


func _stub_gun() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	_box(Vector3(-0.74, 0.44, 0.42), Vector3(0.22, 0.18, 0.20), _dark())
	_bar(Vector3(-0.80, 0.46, 0.42), Vector3(-1.04, 0.60, 0.42), brass)
	_drum(Vector3(-0.98, 0.57, 0.42), 0.09, 0.12, brass)


# The shells stand up one by one while the gun loads.
func _shell_rack() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	_box(Vector3(-0.85, 0.37, 0.42), Vector3(0.44, 0.05, 0.14), _dark())
	for i in 4:
		var shell := CylinderMesh.new()
		shell.top_radius = 0.012
		shell.bottom_radius = 0.042
		shell.height = 0.26
		shell.radial_segments = 8
		_shells.append(_part(self, shell, brass, Vector3(-1.01 + 0.107 * i, 0.525, 0.42)))


# Two posts with a wire between them, on the right shoulder.
func _fence_post() -> void:
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.42, 0.6)
	_box(Vector3(0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	_box(Vector3(0.85, 0.37, 0.42), Vector3(0.42, 0.05, 0.12), _dark())
	for x in [0.68, 1.02]:
		_bar(Vector3(x, 0.38, 0.42), Vector3(x, 0.66, 0.42), copper)
	for y in [0.47, 0.57]:
		_box(Vector3(0.85, y, 0.42), Vector3(0.34, 0.025, 0.025), copper)


# A grooved wheel on a fork, on the crown.
func _trolley() -> void:
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.42, 0.6)
	for x in [-0.08, 0.08]:
		_bar(Vector3(x, 1.02, 0.0), Vector3(x, 1.24, 0.0), _dark())
	for x in [-0.05, 0.05]:
		var wheel := CylinderMesh.new()
		wheel.top_radius = 0.15
		wheel.bottom_radius = 0.15
		wheel.height = 0.04
		wheel.radial_segments = 18
		_part(self, wheel, copper, Vector3(x, 1.24, 0.0)).rotation.z = PI * 0.5


# A tall rod with three prongs, on the crown.
func _crown_rod() -> void:
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.42, 0.6)
	_bar(Vector3(0.0, 1.02, 0.0), Vector3(0.0, 1.38, 0.0), copper)
	for x in [-0.26, 0.26]:
		_bar(Vector3(0.0, 1.10, 0.0), Vector3(x, 1.34, 0.0), copper)


# A big hook on each flank.
func _yard_claws() -> void:
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.42, 0.6)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.84 * side, -0.56, -0.1), Vector3(0.10, 0.20, 0.30), _dark())
		_bar(Vector3(0.90 * side, -0.50, 0.0), Vector3(1.12 * side, -0.50, -0.20), copper)
		_bar(Vector3(1.12 * side, -0.50, -0.20), Vector3(1.06 * side, -0.72, -0.34), copper)


# Three fins swept back on each flank.
func _storm_fins() -> void:
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.42, 0.6)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.84 * side, -0.56, -0.1), Vector3(0.10, 0.12, 0.56), _dark())
		for i in 3:
			var z := -0.30 + 0.18 * i
			_bar(Vector3(0.86 * side, -0.56, z), Vector3(1.14 * side, -0.44, z + 0.14), copper)


# A drum that gets a ring more for every quarter it is charged.
func _storm_drum() -> void:
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.42, 0.6)
	_box(Vector3(0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	_drum(Vector3(0.85, 0.51, 0.42), 0.09, 0.32, _dark())
	for i in 4:
		var hoop := TorusMesh.new()
		hoop.inner_radius = 0.09
		hoop.outer_radius = 0.17
		hoop.rings = 18
		hoop.ring_segments = 8
		_drum_rings.append(_part(self, hoop, copper, Vector3(0.85, 0.39 + 0.08 * i, 0.42)))


func _two_weights() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	_bar(Vector3(-1.00, 0.50, 0.42), Vector3(-0.70, 0.50, 0.42), _dark())
	_drum(Vector3(-0.98, 0.50, 0.42), 0.09, 0.20, brass)
	_drum(Vector3(-0.72, 0.50, 0.42), 0.09, 0.20, brass)


func _wall_spike() -> void:
	var brass := PropMeshes.weathered_material(Palette.BRASS, 0.42, 0.6)
	_box(Vector3(-0.80, 0.16, 0.42), Vector3(0.05, 0.42, 0.08), _dark())
	_box(Vector3(-0.72, 0.50, 0.42), Vector3(0.06, 0.28, 0.28), _dark())
	var spike := CylinderMesh.new()
	spike.top_radius = 0.0
	spike.bottom_radius = 0.07
	spike.height = 0.32
	spike.radial_segments = 8
	_part(self, spike, brass, Vector3(-0.90, 0.50, 0.42)).rotation.z = PI * 0.5


func _bar(from: Vector3, to: Vector3, material: Material) -> void:
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.034
	shaft.bottom_radius = 0.034
	shaft.height = from.distance_to(to)
	shaft.radial_segments = 8
	_part(self, shaft, material, (from + to) * 0.5).basis = Basis(Quaternion(Vector3.UP, from.direction_to(to)))


func _drum(at: Vector3, radius: float, height: float, material: Material) -> void:
	var drum := CylinderMesh.new()
	drum.top_radius = radius
	drum.bottom_radius = radius
	drum.height = height
	drum.radial_segments = 12
	_part(self, drum, material, at)


func _box(at: Vector3, size: Vector3, material: Material) -> void:
	_part(self, PropMeshes.bevel_prop_box(size), material, at)


func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = material
	view.position = at
	parent.add_child(view)
	return view


func _dark() -> Material:
	return PropMeshes.weathered_material(Palette.COPPER.darkened(0.7), 0.7, 0.4)

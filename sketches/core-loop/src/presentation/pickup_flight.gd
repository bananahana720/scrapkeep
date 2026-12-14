extends Node3D

const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const Metal := preload("res://src/presentation/pickup_metal.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SHADER := preload("res://assets/shaders/pickup_flight.gdshader")

const DRAWS := 3
const PACKETS := 5
const PER_KIND := 4
const GATHER := 0.10
const GROUP_RADIUS := 5.0
const THROW := 0.24
const RETURN := 0.32
const LAUNCH_STEP := 0.012
const STAGGER := 0.042
const GLINT := 0.115
const TRAIL := 0.125


class Packet:
	var origin: Vector3
	var age := 0.0
	var turn := 0.0
	var scrap := 0
	var cogs := 0
	var limit := PER_KIND

	func lifetime() -> float:
		var last_rank := maxi(scrap * 2 - 2, cogs * 2 - 1)
		return THROW + RETURN + last_rank * STAGGER + GLINT


var _packets: Array[Packet] = []
var _serial := 0
var _plates: MultiMesh
var _gears: MultiMesh
var _traces: MultiMesh
var _trace_count := 0
var _next_change := 0.0
var _origins := PackedVector4Array()
var _metal: ShaderMaterial
var _trail: ShaderMaterial


func _init() -> void:
	name = "PickupFlight"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_origins.resize(PACKETS)
	_metal = _finish(-1)
	_trail = _finish(-2)
	var ribbon := QuadMesh.new()
	ribbon.subdivide_depth = 7
	# Both a trailing ribbon and a glint can be visible as each part lands.
	_traces = _batch("Traces", ribbon, PACKETS * PER_KIND * 4, _trail)
	_plates = _batch("Plates", Metal.plate(), PACKETS * PER_KIND, _metal)
	_gears = _batch("Gears", Metal.cog(), PACKETS * PER_KIND, _metal)
	hide()


func _finish(priority: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = priority
	material.set_shader_parameter("timing", Vector4(THROW, RETURN, LAUNCH_STEP, STAGGER))
	material.set_shader_parameter("catch_fx", Vector3(GLINT, TRAIL, Tuning.RADIUS))
	return material


func _batch(label: String, mesh: Mesh, capacity: int, material: ShaderMaterial) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	# The shader moves the metal up to five metres beyond its four-metre leash.
	mm.custom_aabb = AABB(Vector3.ONE * -12.0, Vector3.ONE * 24.0)
	for i in capacity:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh = mm
	node.material_override = material
	add_child(node)
	return mm


# The run has already credited these pickups. Pool nearby ticks into one handful.
func credit(at: Vector3, scrap: int, cogs: int, crowded: bool) -> void:
	if scrap <= 0 and cogs <= 0:
		return
	var group: Packet = _packets.back() if not _packets.is_empty() else null
	if group == null or group.age >= GATHER or group.origin.distance_squared_to(at) > GROUP_RADIUS * GROUP_RADIUS:
		if _packets.size() >= PACKETS:
			return
		group = Packet.new()
		group.origin = at
		group.turn = _serial * 1.78
		group.limit = 2 if crowded else PER_KIND
		_serial = (_serial + 1) % 17
		_packets.append(group)
	group.scrap = mini(group.scrap + scrap, group.limit)
	group.cogs = mini(group.cogs + cogs, group.limit)
	_next_change = 0.0
	show()


func clear() -> void:
	_packets.clear()
	_serial = 0
	_next_change = 0.0
	_plates.visible_instance_count = 0
	_gears.visible_instance_count = 0
	_traces.visible_instance_count = 0
	hide()


func step(delta: float, ball: Vector3, view: Basis, governed: Vector3) -> void:
	_next_change -= delta
	for i in range(_packets.size() - 1, -1, -1):
		var group := _packets[i]
		group.age += delta
		if group.age >= group.lifetime():
			_packets.remove_at(i)
			_next_change = 0.0
	if _next_change <= 0.0:
		_repack()
	if _packets.is_empty():
		hide()
		return
	global_transform = Transform3D(view, ball)
	for i in _packets.size():
		var group := _packets[i]
		var from := (group.origin - ball).limit_length(4.0) + Vector3.UP * 0.25
		_origins[i] = Vector4(from.x, from.y, from.z, group.age)
	var finish := Vector4(FlashGuard.info(governed.x), governed.y, FlashGuard.alpha(governed.x), FlashGuard.whiten(1.0))
	_metal.set_shader_parameter("flights", _origins)
	_trail.set_shader_parameter("flights", _origins)
	_metal.set_shader_parameter("finish", finish)
	_trail.set_shader_parameter("finish", finish)


# Between launches, catches and glint expiries only the handfuls' origins and clocks change.
func _repack() -> void:
	_next_change = INF
	_trace_count = 0
	var plates := 0
	var gears := 0
	for i in range(_packets.size() - 1, -1, -1):
		var group := _packets[i]
		for j in group.scrap:
			if _piece(i, j * 2, _plates, plates):
				plates += 1
		for j in group.cogs:
			if _piece(i, j * 2 + 1, _gears, gears):
				gears += 1
	_plates.visible_instance_count = plates
	_gears.visible_instance_count = gears
	_traces.visible_instance_count = _trace_count


func _piece(packet: int, rank: int, mesh: MultiMesh, slot: int) -> bool:
	var group := _packets[packet]
	var launch := rank * LAUNCH_STEP - group.age
	if launch > 0.0:
		_next_change = minf(_next_change, launch)
		return false
	var arrival := THROW + RETURN + rank * STAGGER - group.age
	if arrival <= -GLINT:
		return false
	var angle := group.turn + rank * 2.399963
	_traces.set_instance_custom_data(_trace_count, Color(2.0, packet, rank, angle))
	_trace_count += 1
	if arrival <= 0.0:
		_next_change = minf(_next_change, arrival + GLINT)
		_traces.set_instance_custom_data(_trace_count, Color(3.0, packet, rank, angle))
		_trace_count += 1
		return false
	_next_change = minf(_next_change, arrival)
	mesh.set_instance_custom_data(slot, Color(rank % 2, packet, rank, angle))
	return true

extends Node3D

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Metal := preload("res://src/presentation/pickup_metal.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const SHADER := preload("res://assets/shaders/pickup_flight.gdshader")

const DRAWS := 2
const PACKETS := 5
const PER_KIND := 4
const GATHER := 0.10
const GROUP_RADIUS := 5.0
const THROW := 0.24
const RETURN := 0.32
const LAUNCH_STEP := 0.020
const STAGGER := 0.070
const REVEAL_GAP := 0.115
const LAUNCH_WINDOW := 0.65
const LAUNCH_REACH := 10.0
const GATHER_FROM := 8.0
const GATHER_GAP := 0.06


class Packet:
	var origin: Vector3
	var receipt: Vector3
	var fan := Vector2.ONE
	var age := 0.0
	var paid_at := -INF
	var next_wreck := -INF
	var turn := 0.0
	var catch_delay := 0.0
	var scrap := 0
	var cogs := 0
	var limit := PER_KIND

	func lifetime() -> float:
		var last_rank := maxi(scrap * 2 - 2, cogs * 2 - 1)
		return THROW + RETURN + catch_delay + last_rank * STAGGER


var _packets: Array[Packet] = []
var _launches: Array[Dictionary] = []
var _fans := PackedVector2Array()
var _delays := PackedFloat32Array()
var _serial := 0
var _plates: MultiMesh
var _gears: MultiMesh
var _next_change := 0.0
var _origins := PackedVector4Array()
var _metal: ShaderMaterial


func _init() -> void:
	name = "PickupFlight"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_origins.resize(PACKETS)
	_fans.resize(PACKETS)
	_delays.resize(PACKETS)
	_metal = ShaderMaterial.new()
	_metal.shader = SHADER
	# Under every warning's line.
	_metal.render_priority = -1
	_metal.set_shader_parameter("timing", Vector4(THROW, RETURN, LAUNCH_STEP, STAGGER))
	_metal.set_shader_parameter("ball_radius", Tuning.RADIUS)
	_plates = _batch("Plates", Metal.scrap(), PACKETS * PER_KIND)
	_gears = _batch("Gears", Metal.cog(), PACKETS * PER_KIND)
	hide()


func _batch(label: String, mesh: Mesh, capacity: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	# Include the full eight-metre launch offset plus the widest aerial fan.
	mm.custom_aabb = AABB(Vector3.ONE * -20.0, Vector3.ONE * 40.0)
	for i in capacity:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh = mm
	node.material_override = _metal
	add_child(node)
	return mm


# Receipts arrive at the ball and cogs carry no position. Keep a short
# list of nearby wrecks for launch framing. Only a receipt creates metal.
func note_wreck(at: Vector3, clock: float, power: float, split: float) -> void:
	# Pooled shells split immediately. Leave one short beat for the hit word.
	var release := clock + clampf(split, 0.10, 0.19) + REVEAL_GAP
	var mark := {"at": at, "clock": clock, "power": power, "release": release}
	# A new counter-ram can pay its discovery bonus before damage is resolved.
	# Catch that same undrawn payout without rewinding a loose pickup in flight.
	if not _packets.is_empty():
		var group := _packets.back() as Packet
		if group.paid_at == clock and group.age == 0.0 and group.next_wreck == -INF and group.receipt == at:
			_launch(group, mark, clock)
			_space_catches(group, _packets.size() - 1)
			return
	if _launches.size() >= PACKETS:
		_launches.pop_front()
	_launches.append(mark)


func _nearest_wreck(at: Vector3, clock: float) -> int:
	var best := LAUNCH_REACH * LAUNCH_REACH
	var index := -1
	for i in range(_launches.size() - 1, -1, -1):
		var mark := _launches[i]
		if clock < float(mark.clock):
			continue
		if clock - float(mark.clock) > LAUNCH_WINDOW:
			break
		var d := at.distance_squared_to(mark.at)
		if d < best:
			best = d
			index = i
	return index


func _launch(group: Packet, source: Dictionary, clock: float) -> void:
	group.origin = source.at
	# Receipts can arrive before or after the plates fly apart. Let the
	# split read once, with no second wait for late or unrelated pickups.
	group.age = minf(clock - float(source.release), 0.0)
	group.next_wreck = group.age + GATHER
	var scale := clampf(float(source.power), 0.95, 1.55)
	var height := group.origin.y - group.receipt.y
	# A rotor sheds a wide fan below its wings. A heavy hull throws a taller fountain.
	var sky := smoothstep(1.5, 5.0, height)
	group.fan = Vector2(scale + sky * 0.22, lerpf(scale, 0.29, sky))


func _space_catches(group: Packet, index: int) -> void:
	if index == 0:
		return
	# Find the widest gap in the repeating catches from the other wrecks.
	# Only the return leg waits. Credit and the outward pop keep their clocks.
	var phases: Array[float] = []
	for i in index:
		var prior := _packets[i]
		phases.append(fposmod(group.age - prior.age + prior.catch_delay, STAGGER))
	phases.sort()
	var start := phases[-1] - STAGGER
	var widest := 0.0
	for end in phases:
		if end - start > widest:
			widest = end - start
			group.catch_delay = fposmod(start + widest * 0.5, STAGGER)
		start = end


func credit(at: Vector3, scrap: int, cogs: int, crowded: bool, clock := INF) -> void:
	if scrap <= 0 and cogs <= 0:
		return
	var group: Packet = _packets.back() if not _packets.is_empty() else null
	var wreck := _nearest_wreck(at, clock)
	# The last few pieces of one wreck may reach a fast ball near the next
	# target. Keep that tail together, but give the next kill its own clock.
	var fresh := wreck >= 0 and (group == null or group.age >= group.next_wreck)
	var reach := LAUNCH_REACH if group != null and group.age < 0.0 and wreck < 0 else GROUP_RADIUS
	if fresh or group == null or group.age >= GATHER or group.receipt.distance_squared_to(at) > reach * reach:
		if _packets.size() >= PACKETS:
			return
		var chain := wreck >= 0 and group != null and group.age < GATHER
		group = Packet.new()
		group.origin = at
		group.receipt = at
		group.paid_at = clock
		if wreck >= 0:
			_launch(group, _launches.pop_at(wreck), clock)
		_space_catches(group, _packets.size())
		group.turn = _serial * 1.78
		group.limit = 2 if crowded else (3 if chain else PER_KIND)
		_serial = (_serial + 1) % 17
		_packets.append(group)
	elif wreck >= 0:
		# Adjacent kills inside one beat share the existing fountain.
		_launches.remove_at(wreck)
	group.scrap = mini(group.scrap + scrap, group.limit)
	group.cogs = mini(group.cogs + cogs, group.limit)
	_next_change = 0.0
	show()


# A full load from every side at once, for one great step in weight. It takes the place of whatever is in flight.
func gather(at: Vector3, clock: float) -> void:
	_packets.clear()
	for i in PACKETS:
		var group := Packet.new()
		group.origin = at + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / PACKETS) * GATHER_FROM
		group.receipt = at
		group.paid_at = clock
		group.age = -GATHER_GAP * i
		group.turn = _serial * 1.78
		group.scrap = PER_KIND
		_serial = (_serial + 1) % 17
		_packets.append(group)
	_next_change = 0.0
	show()


func clear() -> void:
	_packets.clear()
	_launches.clear()
	_serial = 0
	_next_change = 0.0
	_plates.visible_instance_count = 0
	_gears.visible_instance_count = 0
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
		var reach := 4.0 if group.origin == group.receipt else 8.0
		var from := (group.origin - ball).limit_length(reach) + Vector3.UP * 0.25
		_origins[i] = Vector4(from.x, from.y, from.z, group.age)
	var finish := Vector2(FlashGuard.info(governed.x), governed.y)
	_metal.set_shader_parameter("flights", _origins)
	_metal.set_shader_parameter("finish", finish)


# Between launches and catches only the handfuls' origins and clocks change.
func _repack() -> void:
	_next_change = INF
	var plates := 0
	var gears := 0
	for i in range(_packets.size() - 1, -1, -1):
		var group := _packets[i]
		_fans[i] = group.fan
		_delays[i] = group.catch_delay
		for j in group.scrap:
			if _piece(i, j * 2, _plates, plates):
				plates += 1
		for j in group.cogs:
			if _piece(i, j * 2 + 1, _gears, gears):
				gears += 1
	_metal.set_shader_parameter("fans", _fans)
	_metal.set_shader_parameter("delays", _delays)
	_plates.visible_instance_count = plates
	_gears.visible_instance_count = gears


func _piece(packet: int, rank: int, mesh: MultiMesh, slot: int) -> bool:
	var group := _packets[packet]
	var launch := rank * LAUNCH_STEP - group.age
	if launch > 0.0:
		_next_change = minf(_next_change, launch)
		return false
	var arrival := THROW + RETURN + group.catch_delay + rank * STAGGER - group.age
	if arrival <= 0.0:
		return false
	# Signed lanes keep the plates on the left and brass on the right, even
	# through a camera turn. Successive pairs catch progressively wider.
	var lane := (0.17 + 0.24 * (rank >> 1) + 0.08 * cos(group.turn)) * (-1.0 if rank % 2 == 0 else 1.0)
	_next_change = minf(_next_change, arrival)
	_stamp(mesh, slot, Color(rank % 2, packet, rank, lane))
	return true


func _stamp(batch: MultiMesh, slot: int, data: Color) -> void:
	batch.set_instance_custom_data(slot, data)

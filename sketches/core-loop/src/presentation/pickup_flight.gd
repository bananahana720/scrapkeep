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


func _init() -> void:
	name = "PickupFlight"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var ribbon := QuadMesh.new()
	ribbon.subdivide_depth = 7
	# Both a trailing ribbon and a glint can be visible as each part lands.
	_traces = _batch("Traces", ribbon, PACKETS * PER_KIND * 4, -2)
	_plates = _batch("Plates", Metal.plate(), PACKETS * PER_KIND, -1)
	_gears = _batch("Gears", Metal.cog(), PACKETS * PER_KIND, -1)
	hide()


func _batch(label: String, mesh: Mesh, capacity: int, priority: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = priority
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
	show()


func clear() -> void:
	_packets.clear()
	_serial = 0
	_plates.visible_instance_count = 0
	_gears.visible_instance_count = 0
	_traces.visible_instance_count = 0
	hide()


func step(delta: float, ball: Vector3, view: Basis, governed: Vector3) -> void:
	var plates := 0
	var gears := 0
	_trace_count = 0
	for i in range(_packets.size() - 1, -1, -1):
		var group := _packets[i]
		group.age += delta
		if group.age >= group.lifetime():
			_packets.remove_at(i)
			continue
		# Keep the whole handful in reach as the player rolls away.
		var from := ball + (group.origin - ball).limit_length(4.0) + Vector3.UP * 0.25
		for j in group.scrap:
			if _fly(group, j * 2, _plates, plates, from, ball, view, governed):
				plates += 1
		for j in group.cogs:
			if _fly(group, j * 2 + 1, _gears, gears, from, ball, view, governed):
				gears += 1
	_plates.visible_instance_count = plates
	_gears.visible_instance_count = gears
	_traces.visible_instance_count = _trace_count
	visible = not _packets.is_empty()


func _fly(group: Packet, rank: int, mesh: MultiMesh, slot: int, from: Vector3, ball: Vector3, view: Basis, governed: Vector3) -> bool:
	var age := group.age - rank * LAUNCH_STEP
	var hang := THROW + rank * (STAGGER - LAUNCH_STEP)
	var landed := age - hang - RETURN
	if age <= 0.0 or landed >= GLINT:
		return false
	var cog := float(rank % 2)
	var angle := group.turn + rank * 2.399963
	var side := cos(angle)
	var aim := (view.z + view.y * 0.76 + view.x * side * 1.05).normalized()
	var end := ball + aim * Tuning.RADIUS
	var arc := Vector3(side * (3.0 + 0.18 * rank), 2.65 + 1.05 * sin(angle * 2.3 + 0.9), sin(angle) * 2.2)
	var tip := minf(age, hang + RETURN)
	var at := _point(tip, hang, from, arc, end)
	var pull := clampf((age - hang) / RETURN, 0.0, 1.0)
	var tail := maxf(0.0, age - TRAIL)
	var past := _point(tail, hang, from, arc, end)
	var path := at - past
	var across := path.cross(view.z)
	if across.length_squared() > 0.002:
		across = across.normalized()
		var width := (0.095 + 0.17 * pull) * governed.y
		var center := (at + past) * 0.5
		var mid := _point((tip + tail) * 0.5, hang, from, arc, end)
		var bend := (mid - center).dot(across) / width
		var alpha := governed.x * (0.52 + 0.48 * pull) * (1.0 - smoothstep(0.0, GLINT, landed))
		_trace(Transform3D(Basis(across * width, path, view.z), center), Color(2.0, cog, bend, FlashGuard.alpha(alpha)))
	if landed >= 0.0:
		var u := landed / GLINT
		var span := (1.34 - u * 0.62) * governed.y
		var axes := view * Basis(Vector3.BACK, side * 0.4)
		var glint := Transform3D(axes.scaled(Vector3.ONE * span), end + view.z * 0.13)
		_trace(glint, Color(3.0, cog, u, FlashGuard.alpha(governed.x)))
		return false
	var spin := angle + age * (4.6 + cog * 2.0)
	var tilt := Basis(Vector3.UP, sin(spin * 1.65) * 0.76) * Basis(Vector3.RIGHT, 0.30 * cos(spin))
	var axes := view * tilt * Basis(Vector3.BACK, spin)
	var radius := (0.42 + cog * 0.075) * governed.y * smoothstep(0.0, 0.10, age) * (1.0 - 0.62 * pow(pull, 6.0))
	mesh.set_instance_transform(slot, Transform3D(axes.scaled(Vector3.ONE * radius), at))
	mesh.set_instance_custom_data(slot, Color(cog, sin(spin * 2.0), FlashGuard.whiten(1.0), FlashGuard.info(governed.x)))
	return true


static func _point(t: float, hang: float, start: Vector3, arc: Vector3, end: Vector3) -> Vector3:
	var rise := minf(t / hang, 1.0)
	var pull := clampf((t - hang) / RETURN, 0.0, 1.0)
	var crest := start + arc.rotated(Vector3.UP, 1.30 * pull) * (rise * (2.0 - rise))
	return crest.lerp(end, pull * pull * (0.5 + 0.5 * pull))


func _trace(at: Transform3D, data: Color) -> void:
	_traces.set_instance_transform(_trace_count, at)
	_traces.set_instance_custom_data(_trace_count, data)
	_trace_count += 1

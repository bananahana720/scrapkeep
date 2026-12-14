extends Node3D

const Layout := preload("res://src/world/camp_layout.gd")
const Meshes := preload("res://src/world/camp_garden_meshes.gd")

class Tender:
	var batch: MultiMesh
	var slot: int
	var home: Vector3
	var size: float
	var rest: float
	var yaw: float
	var greeting := 0.0

var _tenders: Array[Tender] = []
var _mittens: MultiMesh
var _rotors: MultiMesh
var _axles: Array[Transform3D] = []
var _resting := false


func plant(hub) -> void:
	name = "WindGardens"
	hub.root.add_child(self)
	var shapes := Meshes.new()
	var beds := _batch("FlowerBeds", shapes.bed(), Layout.GARDENS.size(), true)
	for index in Layout.GARDENS.size():
		beds.set_instance_transform(index, _place(Layout.GARDENS[index]))
	var stems := _batch("Stems", shapes.stem(), Layout.WIND_FLOWERS.size(), true)
	_rotors = _batch("Windflowers", shapes.rotor(), Layout.WIND_FLOWERS.size(), true)
	var guards: Array[Transform3D] = []
	for index in Layout.WIND_FLOWERS.size():
		var stem := _place(Layout.WIND_FLOWERS[index])
		stems.set_instance_transform(index, stem)
		_axles.append(stem.translated_local(Meshes.AXLE))
		if stem.basis.y.length() > 1.5:
			guards.append(_axles[index])
	var rims := _batch("FanRims", shapes.fan_guard(), guards.size())
	for index in guards.size():
		rims.set_instance_transform(index, guards[index])
	var count := Layout.TENDERS.size()
	var coats := [_batch("Tinkers", shapes.tender(false), ceili(count * 0.5)),
		_batch("Pickers", shapes.tender(true), floori(count * 0.5))]
	_mittens = _batch("Mittens", shapes.mitten(), count)
	for index in count:
		var row: Array = Layout.TENDERS[index]
		var tender := Tender.new()
		tender.batch = coats[index % 2]
		tender.slot = floori(index * 0.5)
		tender.home = Vector3(row[0], maxf(0.0, hub.plaza_top(Vector2(row[0], row[1]))), row[1])
		tender.size = row[3]
		tender.rest = deg_to_rad(row[2])
		tender.yaw = tender.rest
		_tenders.append(tender)
	step(0.0, 0.0, Vector3.INF, false)


func _place(row: Array) -> Transform3D:
	var axes := Basis(Vector3.UP, deg_to_rad(row[2])).scaled(Vector3.ONE * row[3])
	return Transform3D(axes, Vector3(row[0], 0, row[1]))


func _batch(label: String, mesh: Mesh, count: int, two_sided := false) -> MultiMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.78
	if two_sided:
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = count
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = multi
	view.material_override = material
	add_child(view)
	return multi


func step(delta: float, clock: float, ball: Vector3, motion: bool) -> void:
	if not motion and _resting:
		return
	_resting = not motion
	var time := clock if motion else 0.0
	var blend := 1.0 - exp(-delta * 9.0) if motion else 1.0
	for index in _axles.size():
		var spin := index * 2.4 + time * (0.58 + 0.19 * (index % 5))
		_rotors.set_instance_transform(index, _axles[index].rotated_local(Vector3.BACK, spin))
	for index in _tenders.size():
		var tender := _tenders[index]
		var toward := ball - tender.home
		var distance := toward.length() if motion else INF
		var interest := 1.0 - smoothstep(6.0, 14.0, distance)
		var facing := tender.rest
		if distance < 14.0:
			facing = atan2(toward.x, toward.z)
		elif distance < 16.0:
			facing = tender.yaw
		tender.yaw = lerp_angle(tender.yaw, facing, blend)
		tender.greeting = lerpf(tender.greeting, interest, blend)
		var phase := time * 2.9 + index * 2.39
		var reach := (0.5 + 0.5 * sin(phase)) * (1.0 - tender.greeting)
		var wave := sin(phase * 3.0) if motion else 0.0
		var axes := Basis(Vector3.UP, tender.yaw) * Basis(Vector3.RIGHT, 0.31 * reach)
		var feet := tender.home + Vector3.UP * tender.greeting * 0.27 * maxf(0.0, wave)
		var body := Transform3D(axes.scaled(Vector3.ONE * tender.size), feet)
		tender.batch.set_instance_transform(tender.slot, body)
		var arm := body.translated_local(Meshes.SHOULDER)
		arm = arm.rotated_local(Vector3.RIGHT, (1.0 - tender.greeting) * (1.6 + reach))
		arm = arm.rotated_local(Vector3.BACK, -0.66 + tender.greeting * wave * 0.53)
		_mittens.set_instance_transform(index, arm)

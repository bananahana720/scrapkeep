extends RefCounted

const Layout := preload("res://src/world/camp_fair_layout.gd")
const Mail := preload("res://src/world/camp_mail_meshes.gd")
const Crossing := preload("res://src/world/camp_crossing.gd")
const Play := preload("res://src/world/camp_play_meshes.gd")
const RADIUS := 3.85
const RELEASE := 5.45
const STAMP_TIME := 1.24
const CONVOYS := 6

var _points: Array[Vector3] = []
var _markers: Array[MeshInstance3D] = []
var _sleds: Array[MeshInstance3D] = []
var _drivers: Array[MeshInstance3D] = []
var _clerks: Array[MeshInstance3D] = []
var _packet: MeshInstance3D
var _compass: MeshInstance3D
var _seals: Array[MeshInstance3D] = []
var _stars: MultiMesh
var _inside := -1
var _next := -1
var _sent := 0
var _stamp := -INF
var _last: Vector3


func build(parent: Node3D) -> void:
	var route := Node3D.new()
	route.name = "MailRun"
	parent.add_child(route)
	var art := Mail.new()
	var bird := Play.new().duck(true)
	var sled := art.skiff()
	for road: Array in Layout.MAIL_ROADS:
		var start: Vector3 = road[0]
		for span in range(0, road.size() - 1, 3):
			var anchor: Vector3 = road[span]
			var length := ceili(anchor.distance_to(road[span + 3]) / 1.7)
			for index in length:
				_points.append(anchor.bezier_interpolate(road[span + 1], road[span + 2], road[span + 3], float(index) / length))
		var marker := art.letter(route, "Pickup", 1.0)
		marker.position = start + Vector3.UP * 2.86
		_markers.append(marker)
		var clerk := art.resident(route, "Postmaster", bird)
		clerk.position = start + Crossing.CLERK
		_clerks.append(clerk)
	art.build(route, _points, bird)
	for index in CONVOYS:
		var cart := art.resident(route, "Sled", sled)
		_sleds.append(cart)
		_drivers.append(art.resident(cart, "Driver", bird))
	_packet = art.letter(route, "Satchel", 0.58)
	_compass = art.arrow(route)
	for index in Layout.MAIL_ROADS.size():
		_seals.append(art.seal(route))
	_stars = Play.new().sparks(route, "Postmark", 21, Play.GOLD)
	reset()
	step(0.0, Vector3.INF, false)


func reset() -> void:
	_inside = -1
	_next = -1
	_sent = 0
	_stamp = -INF
	_stars.visible_instance_count = 0
	_packet.hide()
	_compass.hide()
	for seal in _seals:
		seal.hide()
	for marker in _markers:
		marker.show()


func _collect(clock: float, visitor: Vector3) -> void:
	if _inside >= 0:
		if visitor.distance_to(Layout.MAIL_ROADS[_inside][0]) <= RELEASE:
			return
		_inside = -1
	for index in Layout.MAIL_ROADS.size():
		if _next >= 0 and index != _next:
			continue
		var stop: Vector3 = Layout.MAIL_ROADS[index][0]
		if visitor.distance_to(stop) > RADIUS:
			continue
		_inside = index
		_stamp = clock
		_last = stop
		_sent = _sent + 1 if _next >= 0 else 0
		_next = (index + 1) % Layout.MAIL_ROADS.size() if _sent < Layout.MAIL_ROADS.size() else -1
		for slot in _markers.size():
			_markers[slot].visible = slot == _next or (_next < 0 and slot != _inside)
		return


func step(clock: float, visitor: Vector3, motion: bool) -> void:
	var time := clock if motion else 0.0
	_convoys(time, visitor, motion)
	if visitor.is_finite():
		_collect(clock, visitor)
	var progress := clampf((clock - _stamp) / STAMP_TIME, 0.0, 1.0)
	var cheer := sin(PI * progress) if motion else 0.0
	for index in _markers.size():
		var at: Vector3 = Layout.MAIL_ROADS[index][0]
		var clerk := _clerks[index]
		var phase := time * 2.7 + index * 1.83
		var tip := cheer if at == _last else 0.0
		clerk.position.y = 0.11 + tip * 1.45
		var nod := Crossing.depot_nod(index, time) if at != Layout.MARKET else 0.0
		clerk.rotation = Vector3(0.13 * sin(phase) + 0.42 * nod, -PI * 0.5 + 0.4 * sin(phase * 0.51) + TAU * tip, -0.12 * cos(phase))
		_markers[index].position.y = 2.86 + 0.19 * sin(phase)
		if _next < 0 and index != _inside:
			_markers[index].show()
	_postmark(progress, motion)
	var carrying := _next >= 0 and visitor.is_finite()
	_packet.visible = carrying
	_compass.visible = carrying
	for index in _seals.size():
		var seal := _seals[index]
		seal.visible = visitor.is_finite() and index < _sent and (carrying or progress < 1.0)
		if seal.visible:
			var arc := (index - 1) * 0.76
			seal.position = visitor + Vector3(sin(arc) * 0.65, 2.55 + cheer * 0.62, cos(arc) * 0.65)
	if carrying:
		var goal: Vector3 = Layout.MAIL_ROADS[_next][0] - visitor
		_packet.position = visitor + Vector3.UP * (1.88 + 0.09 * sin(time * 4.1))
		_compass.transform = Layout.place(visitor, atan2(goal.x, goal.z))


func _postmark(progress: float, motion: bool) -> void:
	if not motion or progress >= 1.0:
		_stars.visible_instance_count = 0
		return
	var complete := _sent == Layout.MAIL_ROADS.size()
	_stars.visible_instance_count = _stars.instance_count if complete else 10
	for index in _stars.visible_instance_count:
		var angle := TAU * index / _stars.visible_instance_count
		var bloom := sin(PI * sqrt(progress))
		var height := 0.5 + bloom * (4.0 + cos(index * 2.4)) * (1.53 if complete else 1.0)
		var at := _last + Vector3.BACK.rotated(Vector3.UP, angle) * (1.0 + 4.0 * progress) + Vector3.UP * height
		_stars.set_instance_transform(index, Layout.place(at, angle).scaled_local(Vector3.ONE * (0.01 + 0.38 * bloom)))


func _convoys(time: float, visitor: Vector3, motion: bool) -> void:
	for index in CONVOYS:
		var offset := fposmod(time * 3.72 + float(index) * _points.size() / CONVOYS, _points.size())
		var span := floori(offset)
		var start := _points[span]
		var end := _points[(span + 1) % _points.size()]
		var at := start.lerp(end, offset - span)
		var heading := start.direction_to(end)
		var sway := sin(time * 3.4 + index * 2.3)
		var cart := _sleds[index]
		var path := Layout.place(at, atan2(heading.x, heading.z))
		cart.transform = path.translated_local(Vector3(-2.27, 0.62 + 0.16 * sway, 0)).rotated_local(Vector3.BACK, sway * 0.092)
		var driver := _drivers[index]
		var close := 1.0 - smoothstep(3.0, 10.0, visitor.distance_to(at)) if motion else 0.0
		driver.position = Vector3(0, 0.42 + close * absf(sway), 0.52)
		driver.rotation = Vector3(0.22 + sway * 0.13, 0.23 * sway + close * 1.28, -0.14 * sway)

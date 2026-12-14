extends Node3D

const Layout := preload("res://src/world/camp_layout.gd")
const Meshes := preload("res://src/world/camp_garden_meshes.gd")
const Play := preload("res://src/world/camp_play_meshes.gd")
const FOLLOWERS := 5
const PADDLERS := 3

class Tender:
	var batch: MultiMesh
	var slot: int
	var home: Vector3
	var size: float
	var rest: float

var _tenders: Array[Tender] = []
var _mittens: MultiMesh
var _rotors: MultiMesh
var _disc: MeshInstance3D
var _skewer: MeshInstance3D
var _axles: Array[Transform3D] = []
var _resting := false
var _ducklings: MultiMesh
var _goose: MultiMesh
var _spray: MultiMesh
var _bears: MultiMesh
var _blankets: Array[Transform3D] = []
var _skaters: MultiMesh
var _jumpers: MultiMesh
var _board: MeshInstance3D
var _track := Layout.ridge().translated_local(Layout.TRACK)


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
	var residents := Layout.TENDERS + Layout.PEN_CATCH
	var count := residents.size()
	var coats := [_batch("Tinkers", shapes.tender(false), ceili(count * 0.5)),
		_batch("Pickers", shapes.tender(true), floori(count * 0.5))]
	_mittens = _batch("Mittens", shapes.mitten(), count)
	for index in count:
		var row: Array = residents[index]
		var tender := Tender.new()
		tender.batch = coats[index % 2]
		tender.slot = floori(index * 0.5)
		tender.home = Vector3(row[0], maxf(0.0, hub.plaza_top(Vector2(row[0], row[1]))), row[1])
		tender.size = row[3]
		tender.rest = deg_to_rad(row[2])
		_tenders.append(tender)
	_disc = shapes.flying_disc(self)
	var fire: Node3D = hub.piece("camp_fire_pit")
	if fire != null:
		_skewer = shapes.cook_at(self, fire.transform)
	var play := Play.new()
	_goose = _batch("PostGoose", play.duck(true), 1)
	_ducklings = _batch("Ducklings", play.duck(false), FOLLOWERS + PADDLERS + Layout.NAPS.size() + 1)
	_spray = _batch("Spray", play.spray(), 15)
	play.bath(self, Layout.BATH)
	_bears = _batch("Dozers", play.dozer(), Layout.NAPS.size())
	var rugs := _batch("PicnicRugs", play.blanket(), Layout.NAPS.size())
	for row: Array in Layout.NAPS:
		var rug := _place(row)
		rug.origin.y = maxf(0.0, hub.plaza_top(Vector2(row[0], row[1])))
		rugs.set_instance_transform(_blankets.size(), rug)
		_blankets.append(rug)
	_skaters = _batch("BoardRace", play.cub(true), 3)
	_jumpers = _batch("Tumblers", play.cub(false), 2)
	_board = play.teeter(self, Layout.ridge().translated_local(Layout.SPRING))
	step(0.0, false)


func _place(row: Array) -> Transform3D:
	var axes := Basis(Vector3.UP, deg_to_rad(row[2])).scaled(Vector3.ONE * row[3])
	return Transform3D(axes, Vector3(row[0], 0, row[1]))


func _batch(label: String, mesh: Mesh, count: int, two_sided := false) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = count
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.multimesh = multi
	view.material_override = Meshes.paint(two_sided)
	add_child(view)
	return multi


func step(clock: float, motion: bool) -> void:
	if not motion and _resting:
		return
	_resting = not motion
	var time := clock if motion else 0.0
	for index in _axles.size():
		var spin := index * 2.4 + time * (0.58 + 0.19 * (index % 5))
		_rotors.set_instance_transform(index, _axles[index].rotated_local(Vector3.BACK, spin))
	if _skewer != null:
		_skewer.rotation = Vector3(0.13 + 0.055 * sin(time * 3.5), 0.2 * sin(time * 2.3), 0.0)
	_play_catch(time)
	_picnic(time)
	_paddle(time)
	_hill_games(time)
	for index in Layout.TENDERS.size():
		var tender := _tenders[index]
		var reach := 0.5 + 0.5 * sin(time * 2.9 + index * 2.39)
		var axes := Basis(Vector3.UP, tender.rest) * Basis(Vector3.RIGHT, 0.54 * reach)
		var body := Transform3D(axes.scaled(Vector3.ONE * tender.size), tender.home)
		tender.batch.set_instance_transform(tender.slot, body)
		var arm := body.translated_local(Meshes.SHOULDER).rotated_local(Vector3.RIGHT, 1.6 + reach)
		_mittens.set_instance_transform(index, arm.rotated_local(Vector3.BACK, -0.66))


func _picnic(time: float) -> void:
	for index in FOLLOWERS + 1:
		var angle := time * 0.64 - 1.95 - index * 0.36
		var waddle := sin(time * (10.0 + index) - index * 1.73)
		var feet := Layout.BROOD + Vector3(3.05 * cos(angle), 0.16 * absf(waddle), 4.5 * sin(angle))
		var axes := Basis(Vector3.UP, atan2(-3.05 * sin(angle), 4.5 * cos(angle))) * Basis(Vector3.BACK, 0.17 * waddle)
		if index == 0:
			_goose.set_instance_transform(0, Transform3D(axes.scaled(Vector3.ONE * 1.33), feet))
		else:
			_ducklings.set_instance_transform(index - 1, Transform3D(axes.scaled(Vector3.ONE * (0.97 - index * 0.064)), feet))
	for index in _blankets.size():
		var breath := sin(time * 2.44 + index * 3.5)
		var bear := _blankets[index].scaled_local(Vector3(1, 1 + breath * 0.055, 1))
		_bears.set_instance_transform(index, bear)
		var perch := bear.translated_local(Vector3(0, 1.52, 0.4)).rotated_local(Vector3.UP, sin(time + index) * 1.4)
		_ducklings.set_instance_transform(FOLLOWERS + index, perch.scaled_local(Vector3.ONE * 0.7))


func _paddle(time: float) -> void:
	var surface := Layout.BATH + Vector3.UP * Play.WATER
	for index in PADDLERS:
		var angle := time * 1.4 + TAU * index / PADDLERS
		var leap := maxf(0.0, sin(time * 4.3 + index * 2.1))
		var point := surface + Vector3(cos(angle), -0.41 + leap * 0.86, sin(angle))
		var axes := Basis(Vector3.UP, -angle) * Basis(Vector3.RIGHT, 0.4 * cos(time * 4.3 + index * 2.1))
		_ducklings.set_instance_transform(FOLLOWERS + _blankets.size() + index, Transform3D(axes, point))
	for index in _spray.instance_count:
		var flight := fposmod(time * 1.86 + index * 0.37, 1.0)
		var angle := index * 2.4
		var point := surface + Vector3(cos(angle), 0, sin(angle)) * (0.6 + 1.1 * flight)
		point.y += (4.4 + index % 4) * flight * (1.0 - flight)
		_spray.set_instance_transform(index, Layout.place(point, angle))


func _hill_games(time: float) -> void:
	for index in _skaters.instance_count:
		var angle := time * 1.98 + index * 1.66 + sin(time * 2.1 + index) * 0.25
		var lap := _track.translated_local(Vector3(cos(angle), 0, sin(angle)) * 2.98).rotated_local(Vector3.UP, -angle)
		var carve := lap.rotated_local(Vector3.BACK, 0.28 + 0.11 * sin(angle * 3.0))
		_skaters.set_instance_transform(index, carve.scaled_local(Vector3.ONE * (1.02 - 0.13 * index)))
	var umpire := _track.rotated_local(Vector3.UP, -time * 1.98).translated_local(Vector3.UP * absf(sin(time * 6.0)) * 0.64)
	_ducklings.set_instance_transform(_ducklings.instance_count - 1, umpire)
	var beat := time * 3.85
	_board.rotation.z = sin(beat) * 0.29
	for index in _jumpers.instance_count:
		var side := 1.0 if index == 0 else -1.0
		var flight := maxf(0.0, side * sin(beat))
		var seat := _board.transform * Vector3(Play.SEAT * side, 0.24, 0)
		var axes := Basis(Vector3.UP, -side * 1.19 + 0.52 * flight)
		var tumble := axes * Basis(Vector3.RIGHT, side * (1.0 - cos(beat)) * PI if flight > 0.0 else 0.0)
		var centre := seat + Vector3.UP * (1.02 + flight * (3.9 if index == 0 else 2.6))
		_jumpers.set_instance_transform(index, Transform3D(tumble, centre - tumble.y * 1.02))


func _play_catch(time: float) -> void:
	var beat := fposmod(time * 1.18, 2.0)
	var left := _catch_hand(Layout.TENDERS.size(), beat)
	var right := _catch_hand(Layout.TENDERS.size() + 1, fposmod(beat + 1.0, 2.0))
	var flight := clampf((fmod(beat, 1.0) - 0.21) / 0.79, 0.0, 1.0)
	var travel := flight if beat < 1.0 else 1.0 - flight
	_disc.position = left.lerp(right, travel) + Vector3.UP * (7.2 * travel * (1.0 - travel))
	_disc.rotation = Vector3(0.24, 0.0, 0.48 * sin(beat * PI))


func _catch_hand(index: int, beat: float) -> Vector3:
	var tender := _tenders[index]
	var throw := smoothstep(0.05, 0.32, beat) * (1.0 - smoothstep(0.32, 0.74, beat))
	var lean := 0.11 + 0.22 * cos(beat * PI) - 0.4 * throw
	var axes := Basis(Vector3.UP, tender.rest) * Basis(Vector3.RIGHT, lean)
	var body := Transform3D(axes.scaled(Vector3.ONE * tender.size), tender.home + Vector3.UP * throw * 0.32)
	tender.batch.set_instance_transform(tender.slot, body)
	var arm := body.translated_local(Meshes.SHOULDER).rotated_local(Vector3.RIGHT, 1.29 - throw)
	arm = arm.rotated_local(Vector3.BACK, -0.39)
	_mittens.set_instance_transform(index, arm)
	return arm * Vector3(0, 0.67, 0.22)

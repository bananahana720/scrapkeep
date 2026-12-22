extends Node3D

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Layout := preload("res://src/world/camp_fair_layout.gd")
const Meshes := preload("res://src/world/camp_garden_meshes.gd")
const Play := preload("res://src/world/camp_play_meshes.gd")
const Crossing := preload("res://src/world/camp_crossing.gd")
const Banks := preload("res://src/world/camp_banks.gd")
const FOLLOWERS := 5
const PADDLERS := 3

class Tender:
	var batch: MultiMesh
	var slot: int
	var home: Vector3
	var size: float
	var rest: float


class TeaPicker:
	var body: MeshInstance3D
	var hand: MeshInstance3D


class Rally:
	const DURATION := 1.8
	const STREAM := 10
	var target: Vector3
	var sparks: MultiMesh
	var started := -INF
	var inside := false
	var from_line := false
	var launch: Vector3
	var end: Vector3

	func _init(at: Vector3, batch: MultiMesh) -> void:
		target = at
		end = Layout.ridge() * (target + Vector3.UP)
		sparks = batch

	func step(time: float, visitor: Vector3, motion: bool) -> float:
		var line := (visitor - Layout.START_LINE).abs()
		var close := visitor.distance_to(target)
		if not motion:
			started = -INF
			inside = false
		elif inside:
			inside = close < 6.0 or (line.x < 5.0 and line.y < 4.0 and line.z < 3.0)
		elif close <= 4.7 or (line.x <= 3.9 and line.y <= 2.85 and line.z <= 1.45):
			inside = true
			if time - started >= DURATION:
				started = time
				from_line = close > 4.7
				launch = Layout.ridge() * visitor
		var turn := clampf((time - started) / DURATION, 0.0, 1.0)
		if turn < 1.0:
			var link := from_line and turn < 0.36
			sparks.visible_instance_count = sparks.instance_count if link else sparks.instance_count - STREAM
			if link:
				for index in STREAM:
					var flight := clampf(turn * 4.2 - index * 0.052, 0.0, 1.0)
					var at := launch.lerp(end, flight) + Vector3.UP * (8.4 * flight * (1.0 - flight))
					var size := maxf(0.001, (0.34 - 0.026 * index) * sin(PI * flight))
					sparks.set_instance_transform(sparks.instance_count - STREAM + index, Layout.place(at, time * 9).scaled_local(Vector3.ONE * size))
		elif sparks.visible_instance_count != 0:
			sparks.visible_instance_count = 0
		return turn


var _tenders: Array[Tender] = []
var _pickers: Array[TeaPicker] = []
var _mittens: MultiMesh
var _rotors: MultiMesh
var _disc: MeshInstance3D
var _skewer: MeshInstance3D
var _fish: MeshInstance3D
var _axles: Array[Transform3D] = []
var _resting := false
var _ducklings: MultiMesh
var _goose: MultiMesh
var _spray: MultiMesh
var _steam: MultiMesh
var _ripples: MultiMesh
var _bears: MultiMesh
var _blankets: Array[Transform3D] = []
var _crossing := Crossing.new()
var _decks: MultiMesh
var _riders: Array[MeshInstance3D] = []
var _streamers: Array[MeshInstance3D] = []
var _boots: MultiMesh
var _legs: MultiMesh
var _gloves: MultiMesh
var _jumpers: MultiMesh
var _sleeves: MultiMesh
var _board: MeshInstance3D
var _sprint: Rally
var _spring: Rally
var _to_ridge := Layout.ridge().affine_inverse()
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
	for plot: Transform3D in Banks.tea_gardens():
		var picker := TeaPicker.new()
		var coat: MultiMesh = coats[_pickers.size() % coats.size()]
		picker.body = _crossing.resident(self, "TeaPicker" + str(_pickers.size()), coat.mesh as ArrayMesh)
		picker.body.transform = plot.translated_local(Vector3(-0.82, 0, 0.21)).rotated_local(Vector3.UP, 0.52).scaled_local(Vector3.ONE * 1.17)
		picker.hand = _crossing.resident(picker.body, "Mitten", _mittens.mesh as ArrayMesh)
		picker.hand.position = Meshes.SHOULDER
		_pickers.append(picker)
	_disc = shapes.flying_disc(self)
	_disc.add_to_group(ParkRecipes.MOVING_GROUP)
	var fire: Node3D = hub.piece("camp_fire_pit")
	if fire != null:
		_skewer = shapes.cook_at(self, fire.transform)
		_fish = _crossing.resident(self, "FlyingSupper", shapes.supper())
		_fish.add_to_group(ParkRecipes.MOVING_GROUP)
	var play := Play.new()
	_goose = _batch("PostGoose", play.duck(true), 1)
	_ducklings = _batch("Ducklings", play.duck(false), FOLLOWERS + PADDLERS + Layout.NAPS.size() + 1)
	_spray = _batch("Spray", play.spray(), PADDLERS * 5)
	_steam = _batch("Steam", play.spray(Color("fff2d4")), 9 if _fish != null else 5)
	_ripples = _batch("Ripples", play.ripple(), PADDLERS * 2, true)
	play.bath(self, Layout.BATH)
	_bears = _batch("Dozers", play.dozer(), Layout.NAPS.size())
	var rugs := _batch("PicnicRugs", play.blanket(), Layout.NAPS.size())
	for row: Array in Layout.NAPS:
		var rug := _place(row)
		rug.origin.y = maxf(0.0, hub.plaza_top(Vector2(row[0], row[1])))
		rugs.set_instance_transform(_blankets.size(), rug)
		_blankets.append(rug)
	var boot := play.boot()
	var feet := _batch("WorkBoots", boot, (Crossing.CREW.size() + Crossing.DEPOTS.size()) * 2)
	_crossing.lay_out(self, feet, get_node_or_null("Cook") as Node3D)
	var sleeve := play.sleeve()
	_decks = _batch("BoardRace", play.deck(), Play.RIDERS.size())
	_boots = _batch("SkateBoots", boot, Play.RIDERS.size() * 2)
	_legs = _batch("SkateLegs", play.trouser(), Play.RIDERS.size() * 2)
	_gloves = _batch("SkateGloves", sleeve, Play.RIDERS.size() * 2)
	for row: Dictionary in Play.RIDERS:
		var rider := play.rider(self, row)
		_riders.append(rider)
		_streamers.append(play.streamers(rider, row))
	_jumpers = _batch("Tumblers", play.cub(), 2)
	_sleeves = _batch("Sleeves", sleeve, 4)
	_board = play.teeter(self, Layout.ridge().translated_local(Layout.SPRING))
	_sprint = Rally.new(Layout.TRACK, play.sparks(self, "WheelSparks", 21 + Rally.STREAM, Play.GOLD))
	_spring = Rally.new(Layout.SPRING, play.sparks(self, "SpringSparks", 24 + Rally.STREAM, Play.SKY))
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


func step(clock: float, motion: bool, visitor := Vector3.INF) -> void:
	if not motion and _resting:
		return
	_resting = not motion
	_spray.visible_instance_count = -1 if motion else 0
	_steam.visible_instance_count = -1 if motion else 0
	_ripples.visible_instance_count = -1 if motion else 0
	var time := clock if motion else 0.0
	for index in _axles.size():
		var spin := index * 2.4 + time * (0.58 + 0.19 * (index % 5))
		_rotors.set_instance_transform(index, _axles[index].rotated_local(Vector3.BACK, spin))
	_crossing.walk(time, visitor if motion else Vector3.INF)
	if _skewer != null:
		_grill(time)
	_play_catch(time)
	_picnic(time)
	_paddle(time)
	var local := _to_ridge * visitor if visitor.is_finite() else Vector3.INF
	_race(time, _sprint.step(time, local, motion))
	_tumble(time, _spring.step(time, local, motion))
	for index in _tenders.size() - Layout.PEN_CATCH.size():
		var tender := _tenders[index]
		var reach := 0.5 + 0.5 * sin(time * 2.9 + index * 2.39)
		var axes := Basis(Vector3.UP, tender.rest) * Basis(Vector3.RIGHT, 0.54 * reach)
		var body := Transform3D(axes.scaled(Vector3.ONE * tender.size), tender.home)
		tender.batch.set_instance_transform(tender.slot, body)
		var arm := body.translated_local(Meshes.SHOULDER).rotated_local(Vector3.RIGHT, 1.6 + reach)
		_mittens.set_instance_transform(index, arm.rotated_local(Vector3.BACK, -0.66))


func _grill(time: float) -> void:
	var flight := minf(fposmod(time, 2.26) / 0.94, 1.0)
	var flick := sin(PI * smoothstep(0.0, 0.42, flight))
	var land := sin(PI * smoothstep(0.71, 1.0, flight))
	_skewer.rotation = Vector3(0.08 - 0.47 * flick + 0.14 * land, 0.2 * sin(time * 2.3), 0.0)
	var spit := (_skewer.get_parent() as Node3D).transform * _skewer.transform
	var grill := spit.translated_local(Meshes.SPIT).rotated_local(Vector3.UP, Meshes.SKEWER_YAW)
	var fish := grill.translated_local(Vector3(0, 0.58, 1.07)).rotated_local(Vector3.UP, PI * 0.5)
	fish.origin.y += 1.78 * sin(PI * flight)
	_fish.transform = fish.rotated_local(Vector3.BACK, TAU * smoothstep(0.05, 0.96, flight))
	for index in 4:
		var rise := fposmod(1.31 * time + 0.25 * index, 1.0)
		var puff := grill.translated_local(Vector3(0.34 * sin(time * 4.7 + index), 0.68 + rise * 1.32, 1.28))
		_steam.set_instance_transform(5 + index, puff.scaled_local(Vector3.ONE * maxf(0.001, sin(PI * rise) * (1.0 - flick))))


func _picnic(time: float) -> void:
	for index in _pickers.size():
		var picker := _pickers[index]
		var pluck := 0.5 + 0.5 * sin(time * (2.1 + 0.17 * index) + index * 2.39)
		picker.body.rotation.x = 0.54 * pluck
		picker.hand.basis = Basis(Vector3.RIGHT, 1.6 + pluck) * Basis(Vector3.BACK, -0.66)
	var spout := Layout.KETTLE + Vector3.UP * 0.18 + Layout.SPOUT.y * 1.16
	for index in 5:
		var rise := fposmod(time * 0.89 + index * 0.2, 1.0)
		var drift := Vector3(-0.55 * rise + 0.11 * sin(time * 4.4 + rise * 7.3), rise * 1.71, 0)
		var puff := Layout.TEA_TABLE.translated_local(spout + drift)
		_steam.set_instance_transform(index, puff.scaled_local(Vector3(1.64, 0.78, 1.37) * maxf(0.001, sin(rise * PI))))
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
		var phase := time * 4.3 + index * 2.1
		var leap := maxf(0.0, sin(phase))
		var point := surface + Vector3(cos(angle) * 0.84, -0.41 + leap * 0.86, sin(angle) * 0.84)
		var axes := Basis(Vector3.UP, -angle) * Basis(Vector3.RIGHT, 0.4 * cos(phase))
		_ducklings.set_instance_transform(FOLLOWERS + _blankets.size() + index, Transform3D(axes, point))
		var age := fposmod(phase - PI, TAU) / 4.3
		var impact := surface + Vector3.RIGHT.rotated(Vector3.UP, 1.4 * age - angle) * 0.84
		for wave in 2:
			var progress := clampf((age - wave * 0.16) / 0.71, 0.0, 1.0)
			var radius := 0.28 + 0.61 * sqrt(progress)
			var swell := Vector3.UP * (0.11 * sin(PI * progress) - 0.064)
			_ripples.set_instance_transform(index * 2 + wave, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * radius), impact + swell))
		for drop in 5:
			var flight := minf(1.0, age / (0.33 + 0.034 * drop))
			var arc := 4.0 * flight * (1.0 - flight)
			var spray := impact + Vector3.RIGHT.rotated(Vector3.UP, drop * 2.4) * (0.32 + flight * 0.58)
			spray.y += (1.42 - drop * 0.14) * arc - 0.21
			_spray.set_instance_transform(index * 5 + drop, Layout.place(spray, drop * 2.4))


func _race(time: float, turn: float) -> void:
	var burst := sin(PI * turn)
	for index in _riders.size():
		var row: Dictionary = Play.RIDERS[index]
		var phase := fposmod(time / row.period + row.delay, 1.0) if not _resting else 0.0
		var angle := time * 1.76 + index * TAU / 3.0 - 0.16 * cos(TAU * phase) + burst * 0.63
		var radius := 2.8 + 0.66 * sin(2.0 * angle + index * 1.8)
		var path := Vector3(cos(angle), 0, sin(angle)) * radius
		var lap := _track.translated_local(path).rotated_local(Vector3.UP, -angle + 0.35 * cos(angle * 2.0 + index * 1.8))
		lap = _skate(index, row, lap, phase, burst)
		if turn < 1.0:
			for step in 7:
				var tail := Vector3(0.18 * sin(time * 28.0 + step), 0.26 + 0.17 * cos(step * 2.4), -0.88 - 0.41 * step)
				var size := (0.24 - step * 0.025) * sin(PI * sqrt(turn))
				_sprint.sparks.set_instance_transform(index * 7 + step, lap.translated_local(tail).scaled_local(Vector3.ONE * size))
	var cheer := sin(PI * clampf(2.2 * turn, 0.0, 1.0))
	var umpire := _track.rotated_local(Vector3.UP, -time * 1.76 - burst).translated_local(Vector3.UP * (absf(sin(time * 6.0)) * 0.64 + cheer * 1.8))
	_ducklings.set_instance_transform(_ducklings.instance_count - 1, umpire)


func _skate(index: int, row: Dictionary, lap: Transform3D, phase: float, burst: float) -> Transform3D:
	var push := sin(PI * smoothstep(0.0, 0.29, phase))
	var coil := sin(PI * smoothstep(0.23, 0.43, phase))
	var flight := clampf((phase - 0.41) / 0.32, 0.0, 1.0)
	var arc := 4.0 * flight * (1.0 - flight)
	var catch := sin(PI * smoothstep(0.71, 0.88, phase))
	var rebound := sin(PI * smoothstep(0.83, 1.0, phase))
	var bend := 0.16 * push + 0.38 * coil + 0.4 * catch - 0.11 * rebound
	var spin := TAU * smoothstep(0.06, 0.94, flight)
	var flip: bool = row.trick == Play.Trick.FLIP
	var manual := sin(PI * smoothstep(0.17, 0.77, phase)) if row.trick == Play.Trick.MANUAL else 0.0
	lap.origin += Vector3.UP * (arc * (row.lift + 0.87 * burst)) + _track.basis.x * (2.42 * burst * arc)
	var stance := lap.scaled_local(Vector3.ONE * row.size).translated_local(Vector3.UP * 0.35)
	if row.trick == Play.Trick.SPIN:
		stance = stance.rotated_local(Vector3.UP, spin)
	stance = stance.translated_local(Vector3.UP * (0.37 * manual)).rotated_local(Vector3.RIGHT, -0.65 * manual - 0.21 * arc)
	var deck := stance.rotated_local(Vector3.BACK, spin if flip else 0.0)
	_decks.set_instance_transform(index, deck.translated_local(Vector3.DOWN * 0.35))
	var tuck := 0.57 * arc if flip else 0.0
	var body := stance.translated_local(Vector3.UP * (0.09 + tuck)).rotated_local(Vector3.RIGHT, bend + 0.34 * push + 0.39 * manual)
	body = body.rotated_local(Vector3.BACK, 0.22 - 0.35 * push - 0.38 * arc)
	_riders[index].transform = body.scaled_local(Vector3(1 + bend * 0.24, 1 - bend, 1))
	var flutter := 0.23 * sin(phase * TAU * 3.0) + arc * 0.47 - 0.59 * catch
	_streamers[index].rotation = Vector3(flutter, 0.55 * sin(spin) - 0.28, 0.37 + 0.62 * push - arc)
	for limb in 2:
		var side := 1.0 if limb else -1.0
		var kick := push if limb else 0.0
		var foot := Vector3(side * 0.24 + kick * 0.55, 0.1 + tuck - 0.44 * kick, -side * 0.26 - 0.78 * kick)
		_boots.set_instance_transform(index * 2 + limb, stance.translated_local(foot).rotated_local(Vector3.RIGHT, 0.8 * kick))
		var ankle := stance * (foot + Vector3.UP * 0.18)
		var leg := _riders[index].transform * Vector3(side * 0.22, 0.48, 0.0) - ankle
		var axes := Basis(Quaternion(Vector3.UP, leg.normalized())).scaled_local(Vector3(row.size, leg.length(), row.size))
		_legs.set_instance_transform(index * 2 + limb, Transform3D(axes, ankle))
		var arm := _riders[index].transform.translated_local(Vector3(0.39 * side, 0.83, 0.06))
		var lift := 2.51 - 1.87 * arc + 0.83 * side * manual + 1.36 * side * tuck
		arm = arm.rotated_local(Vector3.RIGHT, 1.28 * push * side - 1.09 * bend)
		_gloves.set_instance_transform(index * 2 + limb, arm.rotated_local(Vector3.BACK, -side * lift))
	return lap


func _tumble(time: float, turn: float) -> void:
	var boost := sin(PI * sqrt(turn)) if turn < 1.0 else 0.0
	var stroke := time * 3.85 / PI + 0.11 + 2.0 * smoothstep(0.0, 1.0, turn)
	var catch := fposmod(stroke, 1.0)
	var tip := 2.0 * smoothstep(0.0, 0.22, catch) - 1.0
	var flex := sin(PI * smoothstep(0.22, 0.5, catch))
	_board.rotation.z = (tip - flex * 0.12) * (0.29 + 0.064 * boost) * (1.0 if floori(stroke) % 2 == 0 else -1.0)
	for index in _jumpers.instance_count:
		var side := 1.0 if index == 0 else -1.0
		var phase := fposmod(stroke + 1 - index, 2.0)
		var seat := _board.transform * Vector3(Play.SEAT * side, 0.24, 0)
		var height := (3.45 if index == 0 else 2.6) + 1.16 * boost
		_pose_cub(index, seat, phase, height, boost)
		if turn < 1.0:
			for step in 12:
				var rise := fposmod(turn * 2.2 + step / 12.0, 1.0)
				var angle := step * 2.4 + time * 4.3
				var flare := Vector3(cos(angle), 0, sin(angle)) * (0.67 + rise) + Vector3.UP * rise * height
				var size := maxf(0.001, (0.23 - 0.15 * rise) * boost)
				_spring.sparks.set_instance_transform(index * 12 + step, Layout.place(seat + flare, angle).scaled_local(Vector3.ONE * size))


func _pose_cub(index: int, seat: Vector3, phase: float, height: float, boost: float) -> void:
	var flight := clampf((phase - 1.16) / 0.84, 0.0, 1.0)
	var arc := 4.0 * flight * (1.0 - flight)
	var tuck := smoothstep(0.14, 0.91, arc)
	var impact := sin(PI * smoothstep(0.0, 0.4, phase))
	var coil := sin(PI * smoothstep(0.77, 1.15, phase))
	var rebound := sin(PI * smoothstep(1.04, 1.31, phase))
	var bend := 0.38 * impact + 0.26 * coil + 0.19 * tuck - 0.15 * rebound
	var facing := -1.19 if index == 0 else 1.19
	var pitch := TAU * smoothstep(0.05, 0.94, flight) + bend * 0.95
	var axes := _track.basis * Basis(Vector3.UP, facing + 0.45 * arc) * Basis(Vector3.RIGHT, pitch)
	var centre := seat + Vector3.UP * (1.02 * (1.0 - bend) + arc * height) - _track.basis.x * (3.61 * boost * arc)
	var body := Transform3D(axes.scaled_local(Vector3(1 + 0.26 * bend, 1 - bend, 1.0)), centre)
	body = body.translated_local(Vector3.DOWN * 1.02)
	_jumpers.set_instance_transform(index, body)
	for arm in 2:
		var side := 1.0 if arm == 0 else -1.0
		var sleeve := body.translated_local(Vector3(0.39 * side, 0.81, 0.06))
		var spread := 1.47 - 0.82 * rebound - 1.85 * tuck + 0.6 * coil
		sleeve = sleeve.rotated_local(Vector3.RIGHT, 2.05 * tuck + 0.89 * impact)
		_sleeves.set_instance_transform(index * 2 + arm, sleeve.rotated_local(Vector3.BACK, -side * spread))


func _play_catch(time: float) -> void:
	var beat := fposmod(time * 1.18, 2.0)
	var left := _catch_hand(_tenders.size() - 2, beat)
	var right := _catch_hand(_tenders.size() - 1, fposmod(beat + 1.0, 2.0))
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

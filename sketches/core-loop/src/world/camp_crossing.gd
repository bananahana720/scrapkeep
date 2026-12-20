extends "res://src/world/camp_mail_meshes.gd"

const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const Banks := preload("res://src/world/camp_banks.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const StitchRelay := preload("res://src/world/camp_stitch_relay.gd")
enum Load { POST, REELS, LUNCH }
const VISIT := 2.6
const KENNEL := Vector3(-6.62, 0.15, -17.75)
const CLERK := Vector3(4.76, 0.11, 0)
const CREW := [
	{"load": Load.POST, "rate": 0.27, "lead": PI, "pace": 12.3, "size": 1.02, "arrival": 10.48, "returning": Load.LUNCH},
	{"load": Load.LUNCH, "rate": 0.34, "lead": -1.1, "pace": 9.8, "size": 1.03},
	{"load": Load.REELS, "rate": -0.296, "lead": 4.96, "pace": 8.9, "size": 1.12},
	{"load": Load.POST, "rate": 0.237, "lead": 3.86, "pace": 13.4, "size": 0.95, "express": true},
	{"load": Load.LUNCH, "rate": -0.35, "lead": 0.0, "pace": 11.5, "size": 0.91, "arrival": 5.62, "returning": Load.POST},
]
const DEPOTS := [
	{"load": Load.REELS, "rate": 0.43, "lead": 0.0, "pace": 9.3, "size": 1.09, "arrival": 2.4, "returning": Load.POST, "end": Vector3(-7, 0, -13)},
	{"load": Load.POST, "rate": 0.39, "lead": 0.0, "pace": 11.1, "size": 0.93, "arrival": 7.1, "returning": Load.REELS, "end": Vector3(-12, 0, 9)},
	{"load": Load.LUNCH, "rate": 0.4, "lead": 0.0, "pace": 10.6, "size": 1.0, "arrival": 4.2, "returning": Load.REELS, "end": Vector3(-3, 0, 8)},
]

class Errand:
	var body: MeshInstance3D
	var parcel: MeshInstance3D
	var reply: MeshInstance3D
	var host: Node3D
	var home: Transform3D
	var grip := Vector3(0, 0.81, 0.73)
	var start: Vector3
	var span: Vector3
	var width: Vector3

var _steam: Array[MeshInstance3D] = []
var _supper_at: Vector3
var _last_steam := -INF
var _boom: MeshInstance3D
var _landing: Transform3D
var _winch: MeshInstance3D
var _rigger: MeshInstance3D
var _rope: MeshInstance3D
var _crate: MeshInstance3D
var _stops: Array[Transform3D] = []
var _welcome: MeshInstance3D
var _paper: StandardMaterial3D
var _near := -1
var _greeted := 0.0
var _emission := -1.0
var _workers: Array[Errand] = []
var _feet: MultiMesh
var _ridge := Layout.ridge()
var _routes := CREW + DEPOTS
var _relay := StitchRelay.new()


func lay_out(parent: Node3D, boots: MultiMesh, cook: Node3D) -> void:
	_feet = boots
	_make_supper(parent)
	_make_welcome(parent)
	var models := [_mouse(Load.POST, BLUE, CREAM), _mouse(Load.REELS, BRASS, HEMP), _mouse(Load.LUNCH, POPPY, Color("9c8198"))]
	_make_derrick(parent, models[Load.REELS])
	var goods := [_parcel(Load.POST), _parcel(Load.REELS), _parcel(Load.LUNCH)]
	var tailor := resident(parent, "KennelTailor", _tailor())
	for index in _routes.size():
		var row: Dictionary = _routes[index]
		var worker := Errand.new()
		worker.body = resident(parent, ("Porter" if index < CREW.size() else "Runner") + str(index), models[row.load])
		worker.parcel = resident(parent, "Cargo" + str(index), goods[row.load])
		_workers.append(worker)
		if row.get("express", false):
			_relay.set_up(parent, worker.body, worker.parcel, tailor)
		if not row.has("arrival"):
			continue
		worker.reply = resident(parent, "Reply" + str(index), goods[row.returning])
		if index >= CREW.size():
			_depot(worker, index - CREW.size(), row.end)
		elif row.load == Load.POST:
			worker.host = tailor
			worker.home = _ridge * Layout.place(KENNEL, 0.56)
			worker.grip = Vector3(0.44, 0.61, 0.73)
		elif cook != null:
			worker.host = cook
			worker.home = cook.transform
			worker.grip = Vector3(-0.53, 0.8, 0.67)
		else:
			worker.home = Layout.place(Layout.at(160, 15), 0.0)


func _depot(worker: Errand, index: int, offset: Vector3) -> void:
	var yard: Vector3 = Layout.MAIL_ROADS[index][0]
	if yard == Layout.MARKET:
		var stall := Layout.station_pose("moss")
		worker.start = stall * Vector3(-1.4, 0.1, 1.62)
		worker.home = stall.translated_local(Vector3(-1.4, 1.58, -1.17))
		worker.grip = Vector3.ZERO
	else:
		worker.start = yard + Vector3(1.48, 0.11, 0.85)
		worker.home = Layout.place(yard + CLERK, -PI * 0.5)
		worker.grip = Vector3(0.15, 0.56, 0.78)
	worker.span = yard + offset + Vector3.UP * 0.1 - worker.start
	worker.width = worker.span.normalized().cross(Vector3.UP) * 2.18


static func _beat(row: Dictionary, clock: float) -> float:
	var period: float = TAU / absf(row.rate) + VISIT
	return fposmod(clock - row.arrival + 0.6, period) - 0.6


static func depot_nod(index: int, clock: float) -> float:
	return sin(PI * smoothstep(1.34, 1.93, _beat(DEPOTS[index], clock)))


func _road(worker: Errand, row: Dictionary, angle: float) -> Vector3:
	if row.has("end"):
		return worker.start + worker.span * (0.5 - 0.5 * cos(angle)) + worker.width * sin(angle)
	match row.load:
		Load.POST:
			var along := 5.3 + 17.9 * cos(angle)
			var across := 2.31 * sin(angle) + 11.3 * smoothstep(11.2, 23.2, along)
			var yard := smoothstep(9.7, 12.6, -along) if worker.reply != null else 0.0
			return _ridge * Vector3(across - 3.35 * yard, Banks.trail_height(along) + 0.06 * yard, along - 4.52 * yard)
		Load.REELS:
			return _ridge * Vector3(2.1 + 12.9 * cos(angle), 0.1, 20.85 + 2.04 * sin(angle))
		_:
			var kitchen := smoothstep(0.37, 1.0, cos(angle)) if worker.reply != null else 0.0
			return _ridge * Vector3(3.4 + 11.8 * cos(angle) + 6.05 * kitchen, 0.1, 15.24 + 1.9 * sin(angle) + 7.34 * kitchen)


func walk(clock: float, visitor: Vector3) -> void:
	for index in _workers.size():
		var row: Dictionary = _routes[index]
		var worker := _workers[index]
		var beat := _beat(row, clock) if worker.reply != null else clock
		var travel := beat - clampf(beat, 0, VISIT) if worker.reply != null else clock
		var angle: float = travel * row.rate + row.lead
		var foot := _road(worker, row, angle)
		var ahead := _road(worker, row, angle + 0.01 * signf(row.rate)) - foot
		var yaw := atan2(ahead.x, ahead.z)
		var pause := 0.0
		var bow := 0.0
		if worker.reply != null and beat < VISIT + 0.56:
			pause = smoothstep(-0.56, 0.0, beat) * (1.0 - smoothstep(VISIT, VISIT + 0.56, beat))
			var target := worker.home.origin - foot
			yaw = lerp_angle(yaw, atan2(target.x, target.z), pause)
			bow = 0.29 * sin(PI * smoothstep(0.08, 0.6, beat)) + 0.24 * sin(PI * smoothstep(1.88, 2.46, beat))
		var cycle: float = clock * row.pace + row.lead
		var stride := sin(cycle) * (1.0 - pause)
		var pose := Layout.place(foot, yaw).scaled_local(Vector3.ONE * row.size)
		var body := pose.translated_local(Vector3.UP * (0.1 * absf(stride)))
		worker.body.transform = body.rotated_local(Vector3.BACK, stride * 0.105).rotated_local(Vector3.RIGHT, bow + 0.09 + 0.05 * stride)
		var paws := worker.body.transform.translated_local(Vector3(0, 0.61, 0.75))
		if worker.reply != null:
			_trade(worker, row, paws, beat, clock, pause)
		else:
			worker.parcel.transform = paws
		for leg in 2:
			var side := 1.0 if leg else -1.0
			var step := Vector3(0.235 * side, maxf(0.0, cos(cycle) * side * 0.25) * (1.0 - pause), 0.39 * stride * side)
			_feet.set_instance_transform(index * 2 + leg, pose.translated_local(step))
	_relay.step(clock, visitor)
	_serve(clock, visitor)
	# Resident meshes cull at 104 m. Allow for the camera boom and the full crane swing.
	if not visitor.is_finite() or visitor.distance_squared_to(Layout.QUAY) < 128.0 * 128.0:
		_hoist(_beat(DEPOTS[1], clock))
	_greet(clock, visitor)


func _trade(worker: Errand, row: Dictionary, paws: Transform3D, beat: float, clock: float, pause: float) -> void:
	var partner := worker.home
	if worker.host != null:
		var meet := paws.origin - partner.origin
		var yaw := lerp_angle(partner.basis.get_euler().y, atan2(meet.x, meet.z), pause)
		var catch := sin(PI * smoothstep(1.21, 1.83, beat))
		var toss := sin(PI * smoothstep(0.53, 1.07, beat))
		partner.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, 0.3 * catch - 0.2 * toss + 0.045 * sin(clock * 3.2))
		partner.origin.y += 0.19 * toss
		if row.load == Load.LUNCH and beat > 1.84 and beat < 2.46:
			var cheer := sin(PI * smoothstep(1.84, 2.46, beat))
			partner.origin.y += 0.26 * cheer
			partner = partner.rotated_local(Vector3.BACK, -0.19 * cheer)
		worker.host.transform = partner
	var tray := partner.translated_local(worker.grip)
	var period: float = TAU / absf(row.rate) + VISIT
	var reverse := fposmod(clock - row.arrival + 0.6, 2 * period) >= period
	var outgoing := worker.reply if reverse else worker.parcel
	var incoming := worker.parcel if reverse else worker.reply
	# Only interpolate while the parcels are airborne.
	if beat <= 0.49:
		outgoing.transform = paws
		incoming.transform = tray
		return
	if beat >= 1.84:
		outgoing.transform = tray
		incoming.transform = paws
		return
	var send := clampf((beat - 0.49) / 0.91, 0.0, 1.0)
	var reply := clampf((beat - 0.92) / 0.92, 0.0, 1.0)
	outgoing.transform = paws.interpolate_with(tray, send).translated(Vector3.UP * (2.14 * sin(PI * send)))
	incoming.transform = tray.interpolate_with(paws, reply).translated(Vector3.UP * (1.02 * sin(PI * reply)))


func _mouse(load_kind: Load, jacket: Color, fur: Color) -> ArrayMesh:
	_begin()
	var head := Vector3(0, 1.39, 0.04)
	_oval(Vector3(0, 0.7, 0), Vector3(0.52, 0.54, 0.49), jacket, 9)
	_oval(head, Vector3(0.62, 0.56, 0.56), fur, 9)
	_oval(head + Vector3(0, -0.085, 0.52), Vector3(0.32, 0.21, 0.29), CREAM)
	_oval(head + Vector3(0, 0.02, 0.79), Vector3(0.14, 0.11, 0.11), INK)
	for side: float in [-1.0, 1.0]:
		var ear := head + Vector3(0.55 * side, 0.36, -0.08)
		_oval(ear, Vector3(0.34, 0.37, 0.164), fur, 8)
		_oval(ear + Vector3.BACK * 0.092, Vector3(0.25, 0.26, 0.1), Color("ed8273"), 8)
		var eye := head + Vector3(0.257 * side, 0.096, 0.471)
		_oval(eye, Vector3(0.09, 0.128, 0.095), INK)
		_oval(eye + Vector3(0, 0.057, 0.071), Vector3.ONE * 0.039, Color.WHITE, 5)
		_oval(Vector3(0.5 * side, 0.75, 0.21), Vector3(0.171, 0.2, 0.43), jacket)
		_oval(Vector3(0.51 * side, 0.68, 0.64), Vector3.ONE * 0.19, INK)
	_oval(head + Vector3.UP * 0.45, Vector3(0.55, 0.31, 0.5), jacket, 9)
	_oval(head + Vector3(0, 0.36, 0.39), Vector3(0.56, 0.068, 0.4), jacket.lightened(0.25), 9)
	match load_kind:
		Load.POST:
			_oval(Vector3(0, 0.83, -0.53), Vector3(0.52, 0.52, 0.256), LEATHER)
			_envelope(Vector3(0, 1.13, -0.77), Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.37))
			for side: float in [-1.0, 1.0]:
				_oval(head + Vector3(0.22 * side, 0.62, 0.36), Vector3(0.28, 0.086, 0.09), BRASS, 6, side * 0.4)
				_oval(head + Vector3(0.27 * side, 0.76, 0.33), Vector3(0.31, 0.08, 0.08), CREAM, 6, side * 0.72)
		Load.LUNCH:
			var pack := Vector3(0, 0.41, -0.61)
			_turned(pack, Basis.IDENTITY, [[0, 0.34, LEATHER], [0.47, 0.49, HEMP], [0.55, 0.51, BRASS], [0.61, 0, LEATHER]], 9)
			for side: float in [-1.0, 1.0]:
				var carrot := pack + Vector3(0.18 * side, 0.38, -0.18)
				var axis := Basis(Vector3.BACK, -side * 0.55)
				_turned(carrot, axis, [[0, 0.08, POPPY], [0.74, 0.21, BRASS], [0.88, 0, POPPY]], 7)
				for leaf in 3:
					_leaf(carrot + axis.y * 0.8, Vector3(side * (0.23 + 0.21 * leaf), 0, -0.19 * leaf), 0.97 - 0.19 * leaf, 0.21, LEAVES[leaf])
		Load.REELS:
			_basket(Vector3(0, 0.36, -1.02), 1.23, BLUE)
			_turned(head + Vector3(0, 0.54, 0.38), Basis(Vector3.RIGHT, PI / 2), [[0, 0.21, INK], [0.19, 0.2, INK], [0.2, 0, LIGHT]], 8)
	return _finish()


func _parcel(kind: Load) -> ArrayMesh:
	_begin()
	match kind:
		Load.POST:
			for side: float in [-1.0, 1.0]:
				_envelope(Vector3.BACK * side * 0.018, Basis(Vector3.UP, side * PI * 0.5 - PI * 0.5).scaled(Vector3.ONE * 0.58))
		Load.REELS:
			var box := Basis(Vector3.UP, PI * 0.25).scaled(Vector3(1.2, 1.0, 0.88))
			_turned(Vector3.ZERO, box, [[-0.36, 0, INK], [-0.36, 0.66, HEMP], [-0.22, 0.68, BRASS],
				[-0.18, 0.63, LEATHER], [0.18, 0.63, HEMP], [0.21, 0.68, BRASS], [0.34, 0.67, HEMP], [0.34, 0, INK]], 4)
			for side: float in [-1.0, 1.0]:
				_turned(Vector3(side * 0.233, 0.36, 0), Basis(Vector3.RIGHT, 1.55), [[-0.23, 0.2, INK],
					[0.19, 0.21, ENAMEL], [0.24, 0.16, CREAM], [0.24, 0, INK]], 8)
		Load.LUNCH:
			_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.34, 0, INK], [-0.3, 0.42, BLUE], [0.1, 0.53, ENAMEL],
				[0.18, 0.54, CREAM], [0.24, 0, LEATHER]], 10)
			for fruit in 5:
				_oval(Vector3(0.27 * cos(fruit * 2.4), 0.25, 0.26 * sin(fruit * 2.4)), Vector3.ONE * 0.18, POPPY if fruit % 2 else BRASS)
	return _finish()


func _tailor() -> ArrayMesh:
	_begin()
	var russet := Color("dc552c")
	var face := Vector3(0, 1.62, 0.08)
	_oval(Vector3(0, 0.76, 0), Vector3(0.59, 0.68, 0.52), BLUE, 10)
	_oval(Vector3(0, 0.67, 0.33), Vector3(0.48, 0.48, 0.24), ENAMEL)
	_oval(Vector3(0, 1.12, 0), Vector3(0.62, 0.18, 0.58), BRASS, 9)
	_oval(face, Vector3(0.76, 0.61, 0.62), russet, 11)
	for side: float in [-1.0, 1.0]:
		_oval(Vector3(0.29 * side, 0.18, 0.12), Vector3(0.26, 0.19, 0.36), INK)
		if side > 0:
			_oval(Vector3(0.54, 0.85, 0.21), Vector3(0.19, 0.22, 0.44), BLUE)
			_oval(Vector3(0.48, 0.76, 0.62), Vector3.ONE * 0.215, LEATHER)
		var ear := face + Vector3(0.42 * side, 0.33, 0)
		_turned(ear, Basis(Vector3.BACK, -0.44 * side), [[0, 0.31, russet], [0.28, 0.26, INK], [0.5, 0.14, CREAM], [0.57, 0, CREAM]], 7)
		_oval(face + Vector3(0.38 * side, -0.04, 0.45), Vector3(0.31, 0.23, 0.12), CREAM, 7, -0.52 * side)
		_oval(face + Vector3(0.27 * side, 0.06, 0.55), Vector3(0.1, 0.13, 0.09), INK)
		_oval(face + Vector3(0.27 * side, 0.11, 0.63), Vector3.ONE * 0.034, Color.WHITE, 5)
	_oval(face + Vector3(0, -0.11, 0.59), Vector3(0.28, 0.17, 0.22), CREAM)
	_oval(face + Vector3(0, -0.04, 0.79), Vector3(0.12, 0.08, 0.09), INK)
	_oval(face + Vector3(-0.11, 0.48, 0.06), Vector3(0.51, 0.2, 0.53), ENAMEL, 9, 0.21)
	_oval(face + Vector3(-0.24, 0.65, 0.12), Vector3.ONE * 0.13, BRASS)
	return _finish()


func _make_supper(parent: Node3D) -> void:
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[0, 0.32, INK], [0.22, 0.53, BLUE], [0.53, 0.54, INK],
		[0.61, 0.46, INK], [0.65, 0.53, BRASS], [0.72, 0.53, INK], [0.72, 0.44, CREAM], [0.67, 0, POPPY]], 14)
	for side: float in [-1.0, 1.0]:
		_oval(Vector3(0.57 * side, 0.48, 0), Vector3(0.19, 0.09, 0.13), INK)
		var bowl := Vector3(side * 1.02, 0, 0)
		_turned(bowl, Basis.IDENTITY, [[0, 0.15, BLUE], [0.23, 0.33, ENAMEL], [0.29, 0.35, CREAM],
			[0.33, 0.34, CREAM], [0.33, 0.29, BRASS], [0.3, 0, POPPY]], 10)
		_oval(bowl + Vector3(0.06, 0.33, 0), Vector3(0.13, 0.07, 0.08), LEAVES[1])
	for i in 6:
		_oval(Vector3(0.28 * cos(i), 0.71, 0.28 * sin(i)), Vector3(0.11, 0.07, 0.1), BRASS if i % 2 else LEAVES[1])
	_turned(Vector3(0.23, 0.65, 0), Basis(Vector3.BACK, -0.54), [[0, 0.05, LEATHER], [0.67, 0.07, HEMP], [0.74, 0, BRASS]], 7)
	var pot := resident(parent, "IronSupper", _finish())
	for row: Array in Layout.DRESSING:
		if row[0] == "camp_bench":
			var at := Layout.at(row[1], row[2])
			_supper_at = at
			pot.transform = Layout.place(at + Vector3.UP * 0.77, Layout.yaw_to_centre(at.x, at.z))
			break
	_begin()
	for i in 7:
		var u := i / 6.0
		_oval(Vector3(0.105 * sin(TAU * u), u * 0.78, 0), Vector3(0.082, 0.16, 0.068) * (1.0 - 0.69 * u), CREAM, 5)
	var curl := _finish()
	for index in 5:
		var wisp := resident(pot, "Aroma" + str(index), curl)
		(wisp.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_steam.append(wisp)


func _serve(clock: float, visitor: Vector3) -> void:
	var motion := visitor.is_finite()
	if _steam[0].visible != motion:
		for curl in _steam:
			curl.visible = motion
	if not motion:
		_last_steam = -INF
		return
	if visitor.distance_squared_to(_supper_at) > 32.0 * 32.0 and clock >= _last_steam and clock - _last_steam < 1.0 / 30.0:
		return
	_last_steam = clock
	var beat := _beat(CREW[4], clock)
	var fresh := smoothstep(1.4, 1.9, beat) * (1.0 - smoothstep(2.1, 4.6, beat))
	for index in _steam.size():
		var rise := fposmod(clock * 0.71 + index * 0.39, 1.0)
		var bowl := index >= 3
		var x := (-1.02 if index == 3 else 1.02) if bowl else (index - 1) * 0.21
		var point := Vector3(x + rise * 0.18, (0.34 if bowl else 0.71) + rise * 1.18, 0.12 * sin(clock * 3 + index))
		var size := maxf(0.001, sin(PI * rise) * (0.61 if bowl else 1.12) * (1.0 + fresh * 0.44))
		_steam[index].transform = Layout.place(point, clock * 2.2 + index).scaled_local(Vector3.ONE * size)


func _make_welcome(parent: Node3D) -> void:
	for id: String in Layout.STATIONS:
		_stops.append(Layout.station_pose(id))
	for row: Array in Layout.DRESSING:
		if row[0] in ["camp_shift_board", "camp_tarp", "camp_fire_pit"]:
			var at := Layout.at(row[1], row[2])
			_stops.append(Layout.place(at, Layout.yaw_to_centre(at.x, at.z)))
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-0.89, 0, POPPY], [-0.58, 0.16, BRASS], [-0.47, 0.29, LEATHER],
		[-0.36, 0.42, POPPY], [0, 0.51, CREAM], [0.39, 0.42, BRASS], [0.46, 0.31, LEATHER], [0.59, 0, BRASS]], 9)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			_oval(Vector3(0.82 * side, i * 0.36 - 0.36, 0), Vector3(0.17, 0.053, 0.05), BRASS, 5, (i - 1) * side * 0.47)
	_welcome = resident(parent, "WelcomeLantern", _finish())
	_paper = _welcome.material_override as StandardMaterial3D
	_paper.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paper.emission_enabled = true
	_paper.emission = Color("ff9d32")


func _greet(clock: float, visitor: Vector3) -> void:
	if _near >= 0 and (clock < _greeted or visitor.distance_to(_stops[_near].origin) > 17.0):
		_near = -1
	if _near < 0 and visitor.is_finite():
		var radius := 14.0
		for index in _stops.size():
			var gap := visitor.distance_to(_stops[index].origin)
			if gap < radius:
				radius = gap
				_near = index
				_greeted = clock
	if _welcome.visible != (_near >= 0):
		_welcome.visible = _near >= 0
	if _near < 0:
		return
	var age := clock - _greeted
	var pulse := sin(PI * smoothstep(0.0, 0.92, age))
	var size := smoothstep(0.0, 0.22, age) * (0.83 + 0.43 * pulse + 0.06 * sin(age * 4.7))
	size *= 1.0 - smoothstep(15.0, 17.0, visitor.distance_to(_stops[_near].origin))
	var perch := Vector3(2.45, 2.65 + 0.58 * pulse + 0.12 * sin(age * 3.8), 3.55)
	_welcome.transform = _stops[_near].translated_local(perch).scaled_local(Vector3.ONE * maxf(size, 0.001))
	var emission := size * FlashGuard.spike(0.21, 0.21 + 1.6 * pulse)
	if absf(emission - _emission) > 0.002:
		_emission = emission
		_paper.emission_energy_multiplier = emission


func _make_derrick(parent: Node3D, porter: ArrayMesh) -> void:
	var deck := Layout.place(Layout.BARGE_AT, deg_to_rad(Layout.BARGE_YAW_DEG))
	var quay := deck.affine_inverse() * Layout.QUAY
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-9.25, 1.34, INK], [-8.55, 1.34, BRASS], [-8.48, 0.76, INK], [-1, 1.22, INK], [0.42, 1.1, BLUE], [0.62, 0.71, BRASS],
		[4.2, 0.44, HEMP], [4.5, 0.58, INK], [6.0, 0.38, HEMP], [6.4, 0, BRASS]], 8)
	_turned(Vector3.UP * 4.44, Basis(Vector3.BACK, -PI / 2), [[-1.6, 0.49, INK], [0, 0.36, POPPY],
		[5.6, 0.22, BRASS], [6.35, 0.27, INK]], 6)
	_turned(Vector3.UP * 1.1, Basis(Vector3.BACK, -0.87), [[0, 0.23, LEATHER], [5.18, 0.18, BRASS]], 6)
	_turned(Vector3(6, 4.45, 0), Basis(Vector3.RIGHT, PI / 2), [[-0.31, 0, INK], [-0.3, 0.49, INK],
		[0.3, 0.49, POPPY], [0.31, 0, BRASS]], 10)
	_boom = resident(parent, "QuayDerrick", _finish())
	_boom.transform = deck.translated_local(Vector3(quay.x - 6, 4, quay.z))
	_landing = _boom.transform.rotated_local(Vector3.UP, PI).translated_local(Vector3.RIGHT * 6)
	# The camp hull has a raised rim and an open hold. Bridge it with a loading stage.
	_begin()
	var board := Basis.from_scale(Vector3(6.76, 1, 0.67)) * Basis(Vector3.UP, PI / 4)
	for i in range(-3, 4):
		_turned(Vector3(-3.2, 0, i), board, [[-0.36, 1, LEATHER], [-0.04, 1, HEMP], [0, 0.96, BRASS], [0, 0, HEMP]], 4)
	for x: float in [-7.2, 0.5]:
		for z: float in [-2.8, 2.8]:
			_turned(Vector3(x, 0, z), Basis.IDENTITY, [[-9.25, 0.48, INK], [-8.46, 0.48, BRASS], [-8.4, 0.33, INK], [-0.26, 0.29, LEATHER]], 6)
	var stage := resident(parent, "LoadingStage", _finish())
	stage.transform = _boom.transform
	_rigger = resident(stage, "Rigger", porter)
	_rigger.transform = Layout.place(Vector3(-0.53, 0, 2.29), PI).scaled_local(Vector3.ONE * 1.35)
	_begin()
	var axle := Basis(Vector3.RIGHT, PI / 2)
	_turned(Vector3.ZERO, axle, [[0, 0.67, INK], [0.22, 0.77, BRASS], [0.27, 0.56, BLUE], [0.28, 0, BLUE]], 12)
	_turned(Vector3.BACK * 0.34, Basis.IDENTITY, [[-0.13, 0.11, INK], [0.71, 0.11, BRASS]], 6)
	_turned(Vector3.UP * 0.65, axle, [[0.28, 0.14, INK], [0.95, 0.16, POPPY], [0.99, 0, BRASS]], 7)
	_winch = resident(stage, "HandCrank", _finish())
	_winch.position = Vector3(0, 1.64, 0.57)
	_begin()
	_turned(Vector3.ZERO, Basis.IDENTITY, [[-1.0, 0.077, LEATHER], [0, 0.077, INK]], 6)
	_rope = resident(_boom, "Cable", _finish())
	_rope.position = Vector3(6, 4.45, 0)
	_begin()
	var box := Basis(Vector3.UP, PI / 4)
	_turned(Vector3.ZERO, box, [[0, 0, INK], [0, 1.47, INK], [0.21, 1.47, BRASS], [0.24, 1.39, LEATHER],
		[1.46, 1.39, HEMP], [1.5, 1.48, BRASS], [1.68, 1.48, INK], [1.68, 0, HEMP]], 4)
	for side: float in [-1.0, 1.0]:
		_turned(Vector3(0, 0.85, side * 1.02), Basis(Vector3.BACK, 0.96), [[-1.09, 0.12, BRASS], [1.09, 0.12, BRASS]], 4)
		_turned(Vector3.UP * 2.48, Basis(Vector3.BACK, side * 0.82), [[-1.24, 0.08, INK], [0, 0.08, LEATHER]], 6)
	_oval(Vector3.UP * 2.48, Vector3.ONE * 0.19, BRASS)
	_crate = resident(parent, "SalvageCrate", _finish())
	_crate.add_to_group(ParkRecipes.MOVING_GROUP)


func _hoist(beat: float) -> void:
	var lift := smoothstep(1.4, 4.9, beat)
	var swing := smoothstep(4.9, 7.6, beat)
	var land := smoothstep(7.6, 8.9, beat)
	var rewind := smoothstep(9.3, 10.3, beat)
	var back := smoothstep(10.3, 13.0, beat)
	var lower := smoothstep(13.0, 15.8, beat)
	var low := Layout.QUAY.y + 0.15 - _boom.position.y
	var height := lerpf(low, 1.5, lift - lower) - 1.5 * (land - rewind)
	_boom.rotation.y = deg_to_rad(Layout.BARGE_YAW_DEG) + PI * (swing - back)
	_winch.rotation.z = height * 3.2
	_rigger.rotation.x = 0.12 * sin(_winch.rotation.z)
	_rigger.rotation.z = 0.17 * cos(_winch.rotation.z)
	_rope.scale.y = 4.45 - height - 2.48
	_crate.transform = _boom.transform.translated_local(Vector3(6, height, 0)) if beat < 9.3 or beat >= 15.8 else _landing
	_crate.scale = Vector3.ONE * maxf(0.001, 1.0 - smoothstep(13.0, 15.1, beat) + smoothstep(15.8, 17.0, beat))

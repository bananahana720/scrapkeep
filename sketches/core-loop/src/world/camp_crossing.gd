extends "res://src/world/camp_mail_meshes.gd"

const Banks := preload("res://src/world/camp_banks.gd")
enum Load { POST, REELS, LUNCH }
const CREW := [
	{"load": Load.POST, "rate": 0.237, "lead": 0.72, "pace": 12.3, "size": 0.85},
	{"load": Load.LUNCH, "rate": 0.34, "lead": -1.1, "pace": 9.8, "size": 1.03},
	{"load": Load.REELS, "rate": -0.296, "lead": 4.96, "pace": 8.9, "size": 1.12},
	{"load": Load.POST, "rate": 0.237, "lead": 3.86, "pace": 13.4, "size": 0.95},
	{"load": Load.LUNCH, "rate": 0.34, "lead": 2.04, "pace": 11.5, "size": 0.77},
]

var _workers: Array[MeshInstance3D] = []
var _feet: MultiMesh
var _ridge := Layout.ridge()


func lay_out(parent: Node3D, boots: MultiMesh) -> void:
	_feet = boots
	var models := [_mouse(Load.POST, BLUE, CREAM), _mouse(Load.REELS, BRASS, HEMP), _mouse(Load.LUNCH, POPPY, Color("9c8198"))]
	for row: Dictionary in CREW:
		var worker := _mount(parent, "Porter" + str(_workers.size()), models[row.load])
		worker.visibility_range_end = 90.0
		worker.visibility_range_end_margin = 6.0
		_workers.append(worker)


func _road(load_kind: Load, angle: float) -> Vector3:
	match load_kind:
		Load.POST:
			var along := 5.3 + 17.9 * cos(angle)
			var across := 2.31 * sin(angle) + 11.3 * smoothstep(11.2, 23.2, along)
			return Vector3(across, Banks.trail_height(along), along)
		Load.REELS:
			return Vector3(2.1 + 12.9 * cos(angle), 0.1, 20.85 + 2.04 * sin(angle))
		_:
			return Vector3(3.4 + 11.8 * cos(angle), 0.1, 15.24 + 1.9 * sin(angle))


func walk(clock: float) -> void:
	for index in CREW.size():
		var row: Dictionary = CREW[index]
		var angle: float = clock * row.rate + row.lead
		var foot := _road(row.load, angle)
		var ahead := _road(row.load, angle + 0.01 * signf(row.rate)) - foot
		var stride := sin(clock * row.pace + row.lead)
		var pose := _ridge * Layout.place(foot, atan2(ahead.x, ahead.z)).scaled_local(Vector3.ONE * row.size)
		var body := pose.translated_local(Vector3.UP * (0.1 * absf(stride)))
		_workers[index].transform = body.rotated_local(Vector3.BACK, stride * 0.105).rotated_local(Vector3.RIGHT, 0.09 + 0.05 * stride)
		for leg in 2:
			var side := 1.0 if leg else -1.0
			var step := Vector3(0.235 * side, maxf(0.0, cos(clock * row.pace + row.lead) * side * 0.25), 0.39 * stride * side)
			_feet.set_instance_transform(index * 2 + leg, pose.translated_local(step))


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
			_envelope(Vector3(0, 0.76, 0.66), Basis.IDENTITY.scaled(Vector3.ONE * 0.575))
			_oval(Vector3(0, 0.83, -0.53), Vector3(0.52, 0.52, 0.256), LEATHER)
			_envelope(Vector3(0, 1.13, -0.77), Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.37))
		Load.REELS:
			_basket(Vector3(0, 0.36, -1.02), 1.23, BLUE)
			_turned(head + Vector3(0, 0.54, 0.38), Basis(Vector3.RIGHT, PI / 2), [[0, 0.21, INK], [0.19, 0.2, INK], [0.2, 0, LIGHT]], 8)
		Load.LUNCH:
			_turned(Vector3(0, 0, 0.75), Basis.IDENTITY, [[0.42, 0, INK], [0.46, 0.42, BLUE], [0.86, 0.53, ENAMEL],
				[0.94, 0.54, CREAM], [1, 0, LEATHER]], 10)
			for fruit in 5:
				_oval(Vector3(0.27 * cos(fruit * 2.4), 1.01, 0.75 + 0.26 * sin(fruit * 2.4)), Vector3.ONE * 0.18, POPPY if fruit % 2 else BRASS)
	return _finish()

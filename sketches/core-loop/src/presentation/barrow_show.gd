extends Node3D

# The racing wheelbarrow, drawn: how it moves is in barrow_race.gd. One fat wheel, a tray and two handles that stick
# up behind like arms. What it carried for the pump crew flies out in an arc when it is beaten.

const BarrowRace := preload("res://src/presentation/barrow_race.gd")
const PlainShapes := preload("res://src/presentation/plain_shapes.gd")

const SIZE := 1.25
const AXLE := Vector3(0.0, 0.22, 0.0)
const MIDDLE := Vector3(0.0, 0.5, -0.45)
# On its legs when it stands, on the wheel alone when it runs.
const STANDS := -0.1
const RUNS := 0.16
const ENAMEL := Color(0.9, 0.85, 0.7)
const RUBBER := Color(0.1, 0.1, 0.11)
const STEEL := Color(0.62, 0.64, 0.66)
const WOOD := Color(0.56, 0.38, 0.22)
const BRASS := Color(0.85, 0.66, 0.3)
const ARC_S := 0.75
const LIE_S := 6.0

var race := BarrowRace.new()

var _body := Node3D.new()
var _wheel := Node3D.new()
var _load: Array[Node3D] = []
var _from: Array[Vector3] = []
var _to: Array[Vector3] = []
var _spilt := -1.0


func setup(row: Dictionary, seed_number: int, floor_at: Callable) -> void:
	race.setup(row, seed_number, floor_at)
	add_child(_body)
	_body.scale = Vector3.ONE * SIZE
	_wheel.position = AXLE
	_body.add_child(_wheel)
	var lying := Vector3(0.0, 0.0, PI * 0.5)
	_wheel.add_child(PlainShapes.piece(PlainShapes.rod(0.22, 0.13), RUBBER, Vector3.ZERO, lying))
	_wheel.add_child(PlainShapes.piece(PlainShapes.rod(0.12, 0.15), ENAMEL, Vector3.ZERO, lying))
	_wheel.add_child(PlainShapes.piece(PlainShapes.box(0.17, 0.2, 0.05), STEEL, Vector3.ZERO))
	for side: float in [-1.0, 1.0]:
		# One rail from the axle to the grip, and a leg under the tray.
		_body.add_child(PlainShapes.piece(PlainShapes.box(0.05, 0.05, 1.5), WOOD, Vector3(side * 0.22, 0.4, -0.66), Vector3(0.24, side * -0.1, 0.0)))
		_body.add_child(PlainShapes.piece(PlainShapes.rod(0.035, 0.2), RUBBER, Vector3(side * 0.3, 0.59, -1.4), Vector3(PI * 0.5 + 0.24, 0.0, 0.0)))
		_body.add_child(PlainShapes.piece(PlainShapes.box(0.05, 0.4, 0.05), STEEL, Vector3(side * 0.24, 0.22, -0.86)))
		_body.add_child(PlainShapes.piece(PlainShapes.box(0.03, 0.26, 0.82), ENAMEL, Vector3(side * 0.32, 0.62, -0.44), Vector3(0.0, 0.0, side * -0.35)))
	_body.add_child(PlainShapes.piece(PlainShapes.box(0.56, 0.03, 0.72), ENAMEL, Vector3(0.0, 0.5, -0.44)))
	_body.add_child(PlainShapes.piece(PlainShapes.box(0.64, 0.3, 0.03), ENAMEL, Vector3(0.0, 0.64, -0.02), Vector3(0.6, 0.0, 0.0)))
	_body.add_child(PlainShapes.piece(PlainShapes.box(0.62, 0.24, 0.03), ENAMEL, Vector3(0.0, 0.62, -0.84), Vector3(-0.3, 0.0, 0.0)))
	for thing: Array in [["ring", Vector3(0.0, 0.78, -0.4)], ["pipe", Vector3(-0.14, 0.62, -0.42)], ["pipe", Vector3(0.12, 0.64, -0.5)], ["nut", Vector3(0.1, 0.66, -0.2)], ["nut", Vector3(-0.12, 0.7, -0.68)]]:
		var view := _thing(thing[0])
		view.position = thing[1]
		_body.add_child(view)
		_load.append(view)
	_draw()


func step(dt: float, ball: Vector3, velocity: Vector3) -> void:
	race.step(dt, ball, velocity)
	for thing in race.happened:
		if thing[0] == "tips":
			_spill(thing[1])
	_draw()
	_fly(dt)


func _draw() -> void:
	var stands := race.state in [BarrowRace.REST, BarrowRace.BEATEN, BarrowRace.FALLEN]
	var tumble := race.tumble()
	var turned := Basis(Vector3.UP, race.yaw + tumble.y) * Basis(Vector3.BACK, race.roll + tumble.z) * Basis(Vector3.RIGHT, race.pitch + tumble.x + (STANDS if stands else RUNS))
	# Whole turns go round its middle, everything else round the foot of the wheel.
	var about := MIDDLE * SIZE if tumble.length() > 0.0 else Vector3.ZERO
	_body.transform = Transform3D(turned.scaled_local(Vector3.ONE * SIZE), race.pos + about - turned * about)
	_wheel.rotation.x = fmod(race.wheel, TAU)


# Its load leaves the tray and lands in a loose row beyond the gate, where the ball comes by.
func _spill(at: Vector3) -> void:
	_spilt = 0.0
	for i in _load.size():
		_load[i].reparent(self)
		_from.append(_load[i].position)
		var way := Vector3(sin(race.yaw), 0.0, cos(race.yaw))
		_to.append(at + way * (i * 1.1 - 2.2) + way.cross(Vector3.UP) * (0.7 if i % 2 == 0 else -0.7) + Vector3.UP * 0.2)


func _fly(dt: float) -> void:
	if _spilt < 0.0:
		return
	_spilt += dt
	for i in _load.size():
		var k := clampf((_spilt - i * 0.04) / ARC_S, 0.0, 1.0)
		_load[i].position = _from[i].lerp(_to[i], k) + Vector3.UP * sin(PI * k) * 3.2
		if k < 1.0:
			_load[i].rotate_x(12.0 * dt)
		_load[i].visible = _spilt < LIE_S


static func _thing(kind: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"ring":
			root.add_child(PlainShapes.piece(PlainShapes.ring(0.16, 0.23), BRASS, Vector3.ZERO))
			root.add_child(PlainShapes.piece(PlainShapes.box(0.36, 0.04, 0.05), BRASS, Vector3.ZERO))
			root.add_child(PlainShapes.piece(PlainShapes.box(0.05, 0.04, 0.36), BRASS, Vector3.ZERO))
		"pipe":
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.06, 0.6), STEEL, Vector3.ZERO, Vector3(PI * 0.5, 0.0, 0.0)))
			root.add_child(PlainShapes.piece(PlainShapes.rod(0.085, 0.08), BRASS, Vector3(0.0, 0.0, 0.28), Vector3(PI * 0.5, 0.0, 0.0)))
		"nut":
			var nut := PlainShapes.rod(0.11, 0.1)
			nut.radial_segments = 6
			root.add_child(PlainShapes.piece(nut, BRASS, Vector3.ZERO))
	return root

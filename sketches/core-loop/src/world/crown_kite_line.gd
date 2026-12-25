extends Node3D

# The sign over the way into the Crown's bowl: what still flies for the Warden. Three small kites hang on a line between
# two poles while the kite crew's winch turns. Once it is broken the line is cut and hangs from one pole with nothing
# on it. The line is far above the ball, and a pole gives way like any other wood.

const Parts := preload("res://src/world/crown_parts.gd")
const Beam := preload("res://src/movement/weathered_beam.gd")

const HOME := "needle_kites"
const AT_Z := 384.0
const POLE_X := 14.0
const POLE := Vector3(0.7, 13.0, 0.7)
const LINE_UP_M := 12.3
const SAG_M := 1.6
const KITES := 3
const KITE_SCALE := 1.05
const TAIL_M := 8.5
const CORD := 0.16
# The broken rail's grey wood: brown comes out red in the evening light, and red is danger.
const WOOD := Color("c4d0e4")
const HEMP := Color("fff0d0")
# The cut end swings out in this time.
const FALL_S := 0.9

var flying := KITES
var stands := true
var _whole := Node3D.new()
var _tail := Node3D.new()
var _kites: Array[Node3D] = []
var _draw := false
var _time := 0.0
var _fallen := 0.0


func build(pieces, world, draw: bool) -> void:
	_draw = draw
	for side in [-1, 1]:
		var foot: Vector3 = world.terrain.drop_point(side * POLE_X, AT_Z, 0.0)
		var row := {"id": "kite_line_pole_%d" % side, "tier": 1, "at": foot + Vector3.UP * POLE.y * 0.5, "size": POLE, "on_break": _pole_down}
		if draw:
			var pole := Node3D.new()
			Beam.lay(pole, Vector3.DOWN * POLE.y * 0.5, Vector3.UP * POLE.y * 0.5, POLE.x, Beam.ASH, WOOD)
			var arm := Vector3(0, LINE_UP_M - POLE.y * 0.5, 0)
			Beam.lay(pole, arm, arm + Vector3(-side * 2.0, 0, 0), 0.35, Beam.ASH, WOOD)
			row["visual"] = pole
		pieces.add_piece(row)
	add_child(_whole)
	add_child(_tail)
	_tail.hide()
	position = world.terrain.drop_point(0.0, AT_Z, 0.0)
	if not draw:
		return
	var ends := POLE_X - 1.8
	var last := Vector3(-ends, LINE_UP_M, 0)
	for i in range(1, KITES + 2):
		var share := float(i) / (KITES + 1)
		var next := Vector3(lerpf(-ends, ends, share), LINE_UP_M - SAG_M * sin(PI * share), 0)
		Beam.lay(_whole, last, next, CORD, Beam.ROPE, HEMP)
		last = next
		if i > KITES:
			break
		var kite := Parts.model("storm_kite")
		_whole.add_child(kite)
		kite.scale = Vector3.ONE * KITE_SCALE
		kite.position = next
		_kites.append(kite)
	_tail.position = Vector3(-ends, LINE_UP_M, 0)
	Beam.lay(_tail, Vector3.ZERO, Vector3.DOWN * TAIL_M, CORD, Beam.ROPE, HEMP)


# The winch is broken: nothing flies any more. A run that goes on finds the line as it was left.
func cut(at_once := false) -> void:
	if flying == 0:
		return
	flying = 0
	_fallen = FALL_S if at_once else 0.0
	_whole.hide()
	_tail.visible = stands


func step(delta: float) -> void:
	if not _draw or not stands:
		return
	_time += delta
	for i in _kites.size():
		_kites[i].rotation = Vector3(-0.35 + 0.1 * sin(_time * 1.7 + i), 0.25 * sin(_time * 1.1 + i * 0.8), 0.16 * sin(_time * 2.1 + i * 1.3))
	if flying == 0:
		_fallen = minf(FALL_S, _fallen + delta)
		_tail.rotation.z = lerpf(PI * 0.5, 0.05 * sin(_time * 1.6), smoothstep(0.0, 1.0, _fallen / FALL_S))


func _pole_down(_id: String, _at: Vector3) -> void:
	stands = false
	_whole.hide()
	_tail.hide()

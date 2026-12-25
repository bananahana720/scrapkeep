extends Node3D

# What carries a slam on a ramp to the Warden: from the strike plate a cream cable runs out to both edges of the slope, up
# to the tops of the gantry's posts and from there to his hanger. It keeps to the sides, where no ball flies. It is taut, and
# it jumps when that ramp is struck. Drawn only: nothing here is solid.

const Look := preload("res://src/combat/pit_hoist_look.gd")

const THICK := 0.3
const FLAT := Vector2(0.75, 0.14)
const PEG := Vector2(0.55, 1.6)
# The run to his hanger is drawn in so many parts, so that it can bow.
const PARTS := 5
const LEAP := 1.3
const LEAP_TURNS := 32.0
const LEAP_DAMP := 3.5
const STILL := 2.0

var _ups: Array[MeshInstance3D] = []
var _runs: Array[Array] = []
var _pegs: Array[Vector3] = []
var _since: Array[float] = []


# `spines`: for each ramp the two lines, by hand, from the plate over the slope to its edge.
func build(look: Look, spines: Array) -> void:
	name = "Harness"
	for lines: Array in spines:
		_since.append(INF)
		for line: Array in lines:
			var faces := PackedVector3Array()
			Look.beam(faces, line, FLAT.x, FLAT.y, Vector3.UP)
			add_child(Look.view(Look.skin(faces, true), look.cream()))
			var peg: Vector3 = line[-1]
			add_child(Look.view(Look.drum(PEG.x, PEG.y, 10), look.dark_iron(), peg))
			_pegs.append(peg + Vector3.UP * PEG.y * 0.5)
			_ups.append(_rope(look))
			_runs.append(range(PARTS).map(func(_k: int) -> MeshInstance3D: return _rope(look)))


func _rope(look: Look) -> MeshInstance3D:
	var rope := Look.view(Look.drum(THICK, 1.0, 8), look.cream())
	add_child(rope)
	return rope


# Ramp `i` has been struck.
func pluck(i: int) -> void:
	_since[i] = 0.0


func step(delta: float) -> void:
	for i in _since.size():
		_since[i] += delta


# `tops`: for each ramp the tops of its two posts. `hanger`: where he is made fast now.
func pose(tops: Array, hanger: Vector3) -> void:
	for i in tops.size():
		for hand in 2:
			var k: int = i * 2 + hand
			var top: Vector3 = tops[i][hand]
			Look.span(_ups[k], _pegs[k], top)
			var from := top
			for part in PARTS:
				var share := (part + 1.0) / PARTS
				var to := top.lerp(hanger, share) + Vector3.UP * leap(_since[i]) * sin(PI * share)
				Look.span(_runs[k][part], from, to)
				from = to


func leaps(i: int) -> float:
	return leap(_since[i])


# How far the middle of a struck cable is off its line, so many seconds after the blow.
static func leap(since: float) -> float:
	return LEAP * exp(-LEAP_DAMP * since) * sin(LEAP_TURNS * since) if since < STILL else 0.0

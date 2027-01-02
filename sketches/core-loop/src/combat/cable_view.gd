extends Node3D

# The steel line between a crew and the ball: it flies down the lane with its head in front, and is taut from one to
# the other while it pulls. When it breaks or has met nothing it goes slack and its end flies back to the machine.

const Palette := preload("res://src/core/palette.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")

const PIECES := 10
const THICK := 0.16
const SAG_MAX := 1.4
const FLY_BACK_S := 0.25
# The head on its end, and by what share of its flight it is down from the machine to the height of a ball.
const HEAD := Vector3(0.38, 0.38, 1.3)
const DOWN_BY := 0.4
const FLIES_M := 1.0
# Past an edge it flies on no deeper than this under the machine.
const DEEPEST_M := 8.0

var _unit
var _player
var _pieces: MultiMesh
var _end := Vector3.ZERO
var _broken := -1.0
var _goal := Vector3.ZERO


func _init(unit) -> void:
	_unit = unit
	name = "CableView"
	visible = false
	var mesh := BoxMesh.new()
	mesh.size = Vector3(THICK, THICK, 1.0)
	mesh.material = Palette.solid(Palette.STEEL)
	_pieces = MultiMesh.new()
	_pieces.transform_format = MultiMesh.TRANSFORM_3D
	_pieces.mesh = mesh
	_pieces.instance_count = PIECES + 1
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = _pieces
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.custom_aabb = AABB(Vector3.ONE * -60.0, Vector3.ONE * 120.0)
	add_child(drawn)
	set_process(false)


# It leaves the machine for the end of its lane. How far it has come is the machine's to say: flown().
func cast(way: Vector3, length: float) -> void:
	_goal = _unit.global_position + way * length
	_player = null
	_end = _ask(&"line_from")
	_start()


func tie(player) -> void:
	_player = player
	var ball: Object = player
	_end = ball.call(&"shown_position")
	_start()


func _start() -> void:
	_broken = -1.0
	top_level = true
	visible = true
	set_process(true)


func snap() -> void:
	if visible and _broken < 0.0:
		_broken = 0.0


# Untied it lies with its machine, wherever that stands.
func hide_line() -> void:
	visible = false
	top_level = false
	transform = Transform3D.IDENTITY
	set_process(false)


func _process(delta: float) -> void:
	_show(delta)


func _show(delta: float) -> void:
	var from: Vector3 = _ask(&"line_from")
	if _broken < 0.0:
		_end = _player.shown_position() if _player != null else _head(from)
	else:
		_broken += delta / FLY_BACK_S
		if _broken >= 1.0:
			hide_line()
			return
	var to := _end.lerp(from, maxf(0.0, _broken))
	global_transform = Transform3D(Basis.IDENTITY, from)
	var span := to - from
	var sag := SAG_MAX * maxf(0.0, _broken)
	var at := Vector3.ZERO
	for i in PIECES:
		var t := float(i + 1) / PIECES
		var next := span * t + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		_pieces.set_instance_transform(i, _piece(at, next))
		at = next
	_pieces.set_instance_transform(PIECES, _piece(at, at + span.normalized() * 0.1).scaled_local(HEAD / Vector3(THICK, THICK, 0.1)))


func _head(from: Vector3) -> Vector3:
	var share: float = _ask(&"flown")
	var at := from.lerp(_goal, share)
	at.y = lerpf(from.y, _floor(at, from.y) + FLIES_M, minf(1.0, share / DOWN_BY))
	return at


func _ask(what: StringName) -> Variant:
	var unit: Node3D = _unit
	return unit.call(what)


func _floor(at: Vector3, top: float) -> float:
	return top - FLIES_M if _unit.terrain == null else maxf(Telegraph.ground_under(_unit.terrain, at), top - DEEPEST_M)


static func _piece(a: Vector3, b: Vector3) -> Transform3D:
	var way := b - a
	var length := way.length()
	if length < 0.01:
		return Transform3D(Basis.from_scale(Vector3.ONE * 0.001), a)
	var up := Vector3.RIGHT if absf(way.y) > length * 0.95 else Vector3.UP
	return Transform3D(Basis.looking_at(way, up).scaled_local(Vector3(1.0, 1.0, length)), (a + b) * 0.5)

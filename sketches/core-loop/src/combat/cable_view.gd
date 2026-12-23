extends Node3D

# The steel line between a crew and the ball: taut from one to the other while it pulls. When it breaks it
# goes slack and its end flies back to the machine.

const Palette := preload("res://src/core/palette.gd")

const PIECES := 10
const THICK := 0.16
const SAG_MAX := 1.4
const FLY_BACK_S := 0.25

var _unit
var _player
var _pieces: MultiMesh
var _end := Vector3.ZERO
var _broken := -1.0
# What the line has at its far end, or null. It is drawn this far short of the ball.
var _hook: Node3D
var _hook_short := 0.0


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
	_pieces.instance_count = PIECES
	var drawn := MultiMeshInstance3D.new()
	drawn.multimesh = _pieces
	drawn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drawn.custom_aabb = AABB(Vector3.ONE * -60.0, Vector3.ONE * 120.0)
	add_child(drawn)
	set_process(false)


func carry(hook: Node3D, short: float) -> void:
	_hook = hook
	_hook_short = short
	add_child(hook)


func has_hook() -> bool:
	return _hook != null


func tie(player) -> void:
	_player = player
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
	var from: Vector3 = _unit.anchor()
	if _broken < 0.0:
		_end = _player.shown_position()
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
	if _hook != null and span.length() > 0.1:
		var way := span.normalized()
		_hook.transform = Transform3D(Basis.looking_at(way, Vector3.RIGHT if absf(way.y) > 0.95 else Vector3.UP).scaled_local(_hook.scale), span - way * minf(_hook_short, span.length()))


static func _piece(a: Vector3, b: Vector3) -> Transform3D:
	var way := b - a
	var length := way.length()
	if length < 0.01:
		return Transform3D(Basis.from_scale(Vector3.ONE * 0.001), a)
	var up := Vector3.RIGHT if absf(way.y) > length * 0.95 else Vector3.UP
	return Transform3D(Basis.looking_at(way, up).scaled_local(Vector3(1.0, 1.0, length)), (a + b) * 0.5)

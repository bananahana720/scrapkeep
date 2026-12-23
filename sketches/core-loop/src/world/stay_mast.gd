extends Node3D

# A mast that carries a sail of a place to stay (stay_place.gd). It has no body: a ball goes through it as if it were not
# there, and at the first touch it flies apart, whatever the speed. It is one of the stage's breakables, so it sounds
# and splinters like the others, and a stage entered again has it standing.

const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")

const LOG_M := 2.4
const FALL := 24.0
const FLY_S := 3.0
# The lowest log goes ahead of the ball, the higher ones are left behind.
const AHEAD := Vector2(1.3, 0.35)
const ASIDE_MPS := 6.0
const UP_MPS := Vector2(4.0, 9.0)
const SPIN := 5.0

signal broke

var _ctx
var _logs: Array[Dictionary] = []
var _flown := -1.0


func setup(ctx_ref, id: String, foot: Vector3, size: Vector3, draw: bool) -> void:
	_ctx = ctx_ref
	position = foot
	_ctx.destructibles.add_piece({"id": id, "tier": 1, "family": "wood", "at": foot + Vector3.UP * size.y * 0.5, "size": size,
		"passable": true, "scrap_reward": 0, "on_break": _on_break})
	set_process(false)
	if not draw:
		return
	var count := maxi(1, roundi(size.y / LOG_M))
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y / count, size.z)
	for i in count:
		var view := MeshInstance3D.new()
		view.mesh = box
		view.material_override = CraftMeshes.weathered_material(Palette.STEEL, 0.6, 0.5, 0.0, "stay_steel", true)
		view.position.y = (i + 0.5) * box.size.y
		add_child(view)
		_logs.append({"view": view, "speed": Vector3.ZERO, "axis": Vector3.RIGHT})


func _on_break(_id: String, _at: Vector3) -> void:
	var going: Vector3 = _ctx.player.state.velocity
	going.y = 0.0
	var aside := going.cross(Vector3.UP).normalized() if going.length() > 0.1 else Vector3.RIGHT
	for i in _logs.size():
		var high := float(i) / maxi(1, _logs.size() - 1)
		var side := 1.0 if i % 2 == 0 else -1.0
		_logs[i].speed = going * lerpf(AHEAD.x, AHEAD.y, high) + aside * side * ASIDE_MPS + Vector3.UP * lerpf(UP_MPS.y, UP_MPS.x, high)
		_logs[i].axis = (aside + Vector3.UP * side * 0.4).normalized()
	_flown = 0.0
	set_process(true)
	broke.emit()


func _process(delta: float) -> void:
	_flown += delta
	for part in _logs:
		part.speed.y -= FALL * delta
		part.view.position += part.speed * delta
		part.view.rotate(part.axis, SPIN * delta)
	if _flown > FLY_S:
		set_process(false)
		visible = false

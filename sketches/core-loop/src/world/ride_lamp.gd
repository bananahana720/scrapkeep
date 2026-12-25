extends Node3D

# One pair of lamps of the ride home: a steel pole on either side of the way, each with a yard lamp on an arm that leans
# in over it. Or a single lamp on a bracket, where it stands on a wall or a machine. The poles give way to a ball that
# hits them, always. Three states: out, waiting, and the next one to pass.

const Palette := preload("res://src/core/palette.gd")
const RivetedIron := preload("res://src/presentation/riveted_iron.gd")
const HEAD := preload("res://assets/models/world_two/bc_run_lamp_tall.glb")

enum { OUT, WAITS, NEXT }

const TALL_M := 11.0
const ARM_M := 3.0
const THICK_M := 0.55
const HEAD_SCALE := 2.2
const POLE_HP := 0.0

var taken := false
var along_m := 0.0

var _foot := Vector3.ZERO
var _way := Vector2.DOWN
var _wide := 0.0
var _heads: Array[Vector3] = []
var _glass: StandardMaterial3D
var _state := -1


func setup(number: int, foot: Vector3, way: Vector2, along: float, row: Dictionary, pieces, height: Callable, draw: bool) -> void:
	_foot = foot
	_way = way
	along_m = along
	_wide = row.wide
	_glass = _new_glass()
	if row.has("on_wall") or row.has("burst"):
		hang_at(foot + Vector3.UP * 2.0, draw, way)
		return
	var top := float(row.get("top", foot.y + TALL_M))
	for side: float in [-1.0, 1.0]:
		var out := way.orthogonal() * side
		var at := Vector2(foot.x, foot.z) + out * _wide
		var low := Vector3(at.x, float(height.call(at.x, at.y)), at.y)
		var tall := top - low.y
		var view := Node3D.new() if draw else null
		var head := low + Vector3(-out.x * ARM_M, tall - 1.6, -out.y * ARM_M)
		_heads.append(head)
		var piece := {"id": "ride_lamp_%d_%s" % [number, "a" if side < 0.0 else "b"], "tier": 1, "family": "scrap", "dust_kind": "iron",
			"at": low + Vector3.UP * tall * 0.5, "size": Vector3(THICK_M + 0.2, tall, THICK_M + 0.2)}
		if draw:
			_draw_pole(view, tall, Vector3(-out.x, 0.0, -out.y))
			piece["visual"] = view
		if pieces.add_piece(piece):
			pieces.loosen(piece.id, true)


# A single lamp at this point, on a short bracket.
func hang_at(at: Vector3, draw: bool, way := Vector2.DOWN) -> void:
	if _glass == null:
		_glass = _new_glass()
	_heads.append(at)
	if draw:
		_draw_head(self, at, way)


func head_at() -> Vector3:
	var sum := Vector3.ZERO
	for at in _heads:
		sum += at
	return sum / _heads.size()


# Did the ball go between the poles from `was` to `now`?
func crossed(was: Vector3, now: Vector3, below: float, above: float) -> bool:
	var before := Vector2(was.x - _foot.x, was.z - _foot.z)
	var after := Vector2(now.x - _foot.x, now.z - _foot.z)
	return before.dot(_way) < 0.0 and after.dot(_way) >= 0.0 and absf(after.dot(_way.orthogonal())) < _wide \
			and now.y > _foot.y - below and now.y < _foot.y + above


func light(state: int) -> void:
	if state == _state:
		return
	_state = state
	var paint: Color = [Palette.SAND.darkened(0.6), Palette.SAND, Palette.AMBER][state]
	_glass.albedo_color = paint
	_glass.emission_enabled = state != OUT
	_glass.emission = paint
	_glass.emission_energy_multiplier = 2.4 if state == NEXT else 0.7


static func _new_glass() -> StandardMaterial3D:
	return StandardMaterial3D.new()


# `inward` is the way from the pole to the middle. The picture's origin is the middle of the pole.
func _draw_pole(view: Node3D, tall: float, inward: Vector3) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(_foot)
	var iron := RivetedIron.new(dice)
	var ahead := inward.cross(Vector3.UP)
	var foot := Vector3.DOWN * tall * 0.5
	var head := Vector3.UP * tall * 0.5
	iron.laced(foot, head, inward, ahead, THICK_M, RivetedIron.Paint.CREAM)
	iron.bar(head - Vector3.UP * 0.3, head - Vector3.UP * 0.3 + inward * ARM_M, Vector3.UP, 0.3, 0.3, RivetedIron.Paint.CREAM)
	iron.bar(head - Vector3.UP * 2.2, head - Vector3.UP * 0.4 + inward * ARM_M * 0.6, Vector3.UP, 0.18, 0.18, RivetedIron.Paint.IRON)
	iron.show(view)
	_draw_head(view, head + inward * ARM_M + Vector3.DOWN * 1.6, _way)


func _draw_head(parent: Node3D, at: Vector3, way: Vector2) -> void:
	var head: Node3D = HEAD.instantiate()
	parent.add_child(head)
	head.position = at
	head.scale = Vector3.ONE * HEAD_SCALE
	# Its glass looks at whoever comes.
	head.rotation.y = atan2(-way.x, -way.y)
	for mesh: MeshInstance3D in head.find_children("Lamp*", "MeshInstance3D", true, false):
		mesh.material_override = _glass

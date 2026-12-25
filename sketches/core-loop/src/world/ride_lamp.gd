extends Node3D

# One pair of lamps of the ride home: a steel pole on either side of the way, each with a yard lamp on an arm that leans
# in over it. Or a single lamp on a bracket, where it stands on a wall or a machine. The poles give way to a ball that
# hits them, always. Three states: out, waiting, and the next one to pass. presentation/ride_look.gd draws it all.

enum { OUT, WAITS, NEXT }

const TALL_M := 11.0
const ARM_M := 3.0
const THICK_M := 0.55
# The lamp hangs this far under its arm.
const DROP_M := 1.6

# A lamp was hung up, or its light changed.
signal changed

var taken := false
var along_m := 0.0
var state := OUT
var way := Vector2.DOWN
# view: the node to draw it in, its middle is the middle of the pole; tall; inward: from the pole to the middle of the way.
var poles: Array[Dictionary] = []
# Lamps without a pole.
var singles: Array[Vector3] = []

var _foot := Vector3.ZERO
var _wide := 0.0
var _heads: Array[Vector3] = []


func setup(number: int, foot: Vector3, new_way: Vector2, along: float, row: Dictionary, pieces, height: Callable) -> void:
	_foot = foot
	way = new_way
	along_m = along
	_wide = row.wide
	if row.has("on_wall") or row.has("burst"):
		hang_at(foot + Vector3.UP * 2.0)
		return
	var top := float(row.get("top", foot.y + TALL_M))
	for side: float in [-1.0, 1.0]:
		var out := way.orthogonal() * side
		var at := Vector2(foot.x, foot.z) + out * _wide
		var low := Vector3(at.x, float(height.call(at.x, at.y)), at.y)
		var tall := top - low.y
		var inward := Vector3(-out.x, 0.0, -out.y)
		_heads.append(low + inward * ARM_M + Vector3.UP * (tall - DROP_M))
		var view := Node3D.new()
		var piece := {"id": "ride_lamp_%d_%s" % [number, "a" if side < 0.0 else "b"], "tier": 1, "family": "scrap", "dust_kind": "iron",
			"at": low + Vector3.UP * tall * 0.5, "size": Vector3(THICK_M + 0.2, tall, THICK_M + 0.2), "visual": view}
		if pieces.add_piece(piece):
			pieces.loosen(piece.id, true)
			poles.append({"view": view, "tall": tall, "inward": inward})
		else:
			view.free()


# A single lamp at this point, on a short bracket.
func hang_at(at: Vector3) -> void:
	_heads.append(at)
	singles.append(at)
	changed.emit()


func head_at() -> Vector3:
	var sum := Vector3.ZERO
	for at in _heads:
		sum += at
	return sum / _heads.size()


# Did the ball go between the poles from `was` to `now`?
func crossed(was: Vector3, now: Vector3, below: float, above: float) -> bool:
	var before := Vector2(was.x - _foot.x, was.z - _foot.z)
	var after := Vector2(now.x - _foot.x, now.z - _foot.z)
	return before.dot(way) < 0.0 and after.dot(way) >= 0.0 and absf(after.dot(way.orthogonal())) < _wide \
			and now.y > _foot.y - below and now.y < _foot.y + above


func light(new_state: int) -> void:
	if new_state == state:
		return
	state = new_state
	changed.emit()

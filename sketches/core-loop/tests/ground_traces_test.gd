extends SceneTree

# Rule: a row of trace_rows leaves its mark in the ground where the row says, without a gap, on slopes too, drawn for
# the ground it crosses, and nothing a ball could touch.

const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("ground_traces_test")


class Yard extends RefCounted:
	var park := {}

	func material_at(x: float, _z: float) -> String:
		return "net" if x > 300.0 else ("concrete" if x > 100.0 else "sand")


func _initialize() -> void:
	var track := {"id": "bend", "kind": "track", "points": [[0, 0], [8, 40], [0, 80]]}
	var marks := _marks([track])
	_t.check("a bending track over humps has no gap", _covered(marks, GroundTraces.way(track["points"])))
	marks.remove_at(marks.size() / 2)
	_t.check("a missing piece would show", not _covered(marks, GroundTraces.way(track["points"])))

	marks = _marks([{"id": "slide", "kind": "skid", "at": [20, 60], "yaw_deg": 90}])
	_t.near("a skid ends where the row says", _far_end(marks, Vector2(1, 0)), 20.0, GroundTraces.LAP_M)
	_t.near("and lies on that line", (marks[0] as Decal).position.z, 60.0, 0.1)

	marks = _marks([{"id": "wait", "kind": "stop", "at": [50, 0], "yaw_deg": 0}])
	var ovals := marks.filter(func(mark: Decal) -> bool: return "_stop_" in mark.texture_albedo.resource_path)
	_t.eq("a stop has one oval", ovals.size(), 1)
	_t.check("at its place", Vector2(ovals[0].position.x, ovals[0].position.z).distance_to(Vector2(50, 0)) < 0.1)
	_t.check("the way in and the way out join it", _covered(marks, GroundTraces.way([[50, -20], [50, 20]])))

	marks = _marks([{"id": "canal", "kind": "track", "points": [[200, 0], [200, 60]]}])
	_t.check("concrete takes no relief", marks.all(func(mark: Decal) -> bool: return mark.texture_normal == null))
	_t.eq("a net takes no mark", _marks([{"id": "net", "kind": "track", "points": [[400, 0], [400, 60]]}]).size(), 0)
	quit(_t.verdict())


func _ground(x: float, z: float, lift: float) -> Vector3:
	return Vector3(x, 0.12 * z + 0.8 * sin(z * 0.12) + 0.05 * x + lift, z)


func _marks(rows: Array) -> Array:
	var yard := Yard.new()
	yard.park = {"trace_rows": rows}
	var built := GroundTraces.build(root, yard, _ground, 1)
	_t.check("nothing solid", built.find_children("*", "CollisionObject3D", true, false).is_empty())
	return built.get_children()


# Every half metre of the line, the ground there lies well inside one of the boxes.
func _covered(marks: Array, way: Curve2D) -> bool:
	for k in int(way.get_baked_length() * 2.0):
		var at := way.sample_baked(k * 0.5)
		var spot := _ground(at.x, at.y, 0.0)
		if not marks.any(func(mark: Decal) -> bool:
				var inside := mark.transform.affine_inverse() * spot
				return absf(inside.z) <= mark.size.z * 0.5 and absf(inside.x) < 0.25 and absf(inside.y) < mark.size.y * 0.3):
			return false
	return true


func _far_end(marks: Array, ahead: Vector2) -> float:
	var far := -INF
	for mark: Decal in marks:
		var tip := mark.position + mark.basis.z * mark.size.z * 0.5
		far = maxf(far, Vector2(tip.x, tip.z).dot(ahead))
	return far

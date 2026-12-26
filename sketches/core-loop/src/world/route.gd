extends RefCounted


var points := PackedVector2Array()
var lengths := PackedFloat32Array()
var total := 0.0


func _init(route_points := PackedVector2Array()) -> void:
	points = route_points
	lengths.resize(points.size())
	var run := 0.0
	for i in points.size():
		if i > 0:
			run += points[i].distance_to(points[i - 1])
		lengths[i] = run
	total = run


func at(distance: float) -> Vector2:
	var d := clampf(distance, 0.0, total)
	for i in range(1, points.size()):
		if d <= lengths[i]:
			var span := lengths[i] - lengths[i - 1]
			var t := (d - lengths[i - 1]) / span if span > 0.0 else 0.0
			return points[i - 1].lerp(points[i], t)
	return points[points.size() - 1]


func tangent(distance: float) -> Vector2:
	var d := clampf(distance, 0.0, total)
	for i in range(1, points.size()):
		if d <= lengths[i]:
			return (points[i] - points[i - 1]).normalized()
	return (points[points.size() - 1] - points[points.size() - 2]).normalized()


# How far along it is the nearest place to `from` among those that are the nearest to `p` on their piece, and at most
# `slack` farther from it than the best of all.
func sooner(p: Vector2, slack: float, from: float) -> float:
	var spots: Array[Vector2] = []
	var best_off := INF
	for i in range(1, points.size()):
		var near := Geometry2D.get_closest_point_to_segment(p, points[i - 1], points[i])
		spots.append(Vector2(lengths[i - 1] + near.distance_to(points[i - 1]), near.distance_to(p)))
		best_off = minf(best_off, spots[-1].y)
	var best_d := from
	var way := INF
	for spot in spots:
		if spot.y <= best_off + slack and absf(spot.x - from) < way:
			way = absf(spot.x - from)
			best_d = spot.x
	return best_d


func project(p: Vector2) -> Vector2:
	var best_d := 0.0
	var best_off := INF
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var off := p.distance_to(a + ab * t)
		if off < best_off:
			best_off = off
			best_d = lengths[i - 1] + ab.length() * t
	return Vector2(best_d, best_off)

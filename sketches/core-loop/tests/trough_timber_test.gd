extends SceneTree

# The timber under the Flume's trough, on the park's own row and ground heights made up here.
# (a) nothing of a cradle stands inside the trough, where a ball would seem to hit it and roll through;
# (b) where a bend's inside wall is low, the cradle ends at that wall, so the view over it stays open;
# (c) the legs reach the ground under every bent;
# (d) the outer face of the staves is a front face, so it opens up when it comes between the camera and the ball;
# (e) the walkway's boards and the footings show their outsides, never their insides.

const Trough := preload("res://src/world/trough.gd")
const TroughTimber := preload("res://src/presentation/trough_timber.gd")

const DEEP_M := 31.0
const OVER_M := 0.25
const INSIDE_M := 6.98
const EXPECTED_CHECKS := 6

var _t := preload("res://tests/support/t.gd").new("trough_timber_test")


func _initialize() -> void:
	var park: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/park_flume.json"))
	var trough := Trough.from_row(Trough.row_in(park, "trough_big"))
	var timber := TroughTimber.new()
	var inside := []
	var over := []
	var short := []
	var low := 0
	for span in trough.spans:
		for bent: Dictionary in trough.bents(span.x, span.y, 4):
			var walls: Vector2 = bent.walls
			low += int(minf(walls.x, walls.y) < 3.0)
			var points := PackedVector3Array()
			var mesh: ArrayMesh = timber.bake([{"frame": Transform3D.IDENTITY, "tall": DEEP_M, "walls": walls}])
			for s in mesh.get_surface_count():
				points.append_array(mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
			var deepest := 0.0
			for p in points:
				var wall := walls.x if p.x < 0.0 else walls.y
				if Vector2(maxf(absf(p.x) - trough.flat * 0.5, 0.0), p.y - trough.radius).length() < INSIDE_M and p.y > 0.0:
					inside.append(p)
				if wall < 9.0 and p.y > wall + OVER_M:
					over.append(p)
				deepest = minf(deepest, p.y)
			if deepest > -DEEP_M:
				short.append(deepest)
	_t.check("(a) nothing stands inside the trough", inside.is_empty(), "%d points, %s" % [inside.size(), inside.slice(0, 3)])
	_t.check("(b) the bends have low walls to end at", low > 5, str(low))
	_t.check("(b) nothing stands over a low wall", over.is_empty(), "%d points, %s" % [over.size(), over.slice(0, 3)])
	_t.check("(c) the legs reach the ground", short.is_empty(), str(short))
	_t.eq("(d) every outer face is a front face", _turned_in(trough), 0)
	_t.eq("(e) every board and block shows its outside", _inside_out(timber), 0)
	_t.eq("expected check count", _t.checks, EXPECTED_CHECKS)
	quit(_t.verdict())


func _turned_in(trough: Trough) -> int:
	var turned := 0
	var piece := trough.piece(trough.spans[1].x, trough.spans[1].y)
	var drawn: PackedVector3Array = piece.arrays[Mesh.ARRAY_VERTEX]
	for i in range(piece.faces.size(), drawn.size(), 3):
		# Each step starts with the two rims, which face up and not out.
		if (i - piece.faces.size()) % ((Trough.PROFILE + 2) * 6) < 12:
			continue
		var middle := (drawn[i] + drawn[i + 1] + drawn[i + 2]) / 3.0
		var at := trough.line.locate(middle)
		var axis := trough.line.at(at.x) + Vector3.UP * trough.radius
		# A front face is wound clockwise, so its cross product points away from whoever sees it.
		if (drawn[i + 1] - drawn[i]).cross(drawn[i + 2] - drawn[i]).dot(middle - axis) > 0.0:
			turned += 1
	return turned


# A front face is wound clockwise, so its cross product points against its normal.
func _inside_out(timber: TroughTimber) -> int:
	var tall := Vector2(10.0, 10.0)
	var walk := {"walk": 7, "frame": Transform3D.IDENTITY, "to": Transform3D(Basis.IDENTITY, Vector3(0.0, 0.3, -4.0)), "walls": tall, "to_walls": tall}
	var turned := 0
	for mesh: ArrayMesh in [timber.bake([walk]), timber.feet.bake([[Vector3.ZERO, Vector3.RIGHT]])]:
		for s in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(s)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in range(0, points.size(), 3):
				turned += int((points[i + 1] - points[i]).cross(points[i + 2] - points[i]).dot(arrays[Mesh.ARRAY_NORMAL][i]) >= 0.0)
	return turned

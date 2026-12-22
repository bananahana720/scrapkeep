extends SceneTree

# Rule: where a ball can touch a steep wall, the rock it sees lies within 0.3 m of the
# rock it hits, and every steep part of a baked park has drawn rock in place of the plain
# ground. Measured on the baked files. A skin pushed out by half a metre and a skin with a
# tile missing must both be caught.

const T := preload("res://tests/support/t.gd")
const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const Bake := preload("res://tools/park_cliff_bake.gd")
const ParkBake := preload("res://tools/park_region_bake.gd")
const ALLOWED_M := 0.3
const BALL_TOP_M := 5.0
# One point in this many is measured, a different set in every tile.
const EVERY := 5

var t := T.new("cliff_skin_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var seen := 0
	for map_id: String in ParkBake.ALL_MAPS:
		if not CliffSkin.has_bake(map_id):
			continue
		seen += 1
		var dir := "res://assets/park/" + map_id
		var ground := Bake.read_ground(dir)
		var pack: Resource = load(dir + "/cliffs.res")
		var tiles: Array = pack.get_meta(&"tiles")
		var places: PackedVector3Array = pack.get_meta(&"places")
		var off := _measure(ground, tiles, places, 0.0)
		t.check("%s: drawn rock lies on the solid rock where a ball can be" % map_id, off.points > 1000 and off.worst <= ALLOWED_M,
			"%d points, worst %.2f m at %s, %d beyond %.1f m" % [off.points, off.worst, off.at, off.beyond, ALLOWED_M])
		var bare := _bare_cells(ground, tiles, places)
		t.check("%s: every steep cell has drawn rock" % map_id, bare == 0, "%d cells of 2 m without" % bare)
		var turned := _turned_share(ground, tiles, places)
		t.check("%s: the drawn side of the rock is its outside" % map_id, turned < 0.02, "%.1f %% of the area faces the solid" % (turned * 100.0))
		if seen == 1:
			var pushed := _measure(ground, tiles, places, 0.5)
			t.check("a skin half a metre off is caught", pushed.worst > ALLOWED_M, "%.2f m" % pushed.worst)
			t.check("a missing tile is caught", _bare_cells(ground, tiles.slice(1), places.slice(1)) > 0)
	t.check("a park has drawn rock", seen > 0)
	quit(t.verdict())


func _measure(ground: CliffShape.Ground, tiles: Array, places: PackedVector3Array, push: float) -> Dictionary:
	var shape := CliffShape.new(ground, CliffShape.ROCKS.sandstone, 1)
	var out := {"points": 0, "worst": 0.0, "at": Vector3.ZERO, "beyond": 0}
	for i in tiles.size():
		var arrays: Array = tiles[i].surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for p in range(i % EVERY, points.size(), EVERY):
			if colors[p].b > 0.5:
				continue
			var at := points[p] + places[i]
			shape.stand_at(at.x, at.z)
			if at.y > shape.floor_y + BALL_TOP_M or shape.hem < 1.0:
				continue
			if _is_buried(ground.heights, at):
				continue
			out.points += 1
			at.x += push
			var gap := absf(at.y - shape.h) / shape.steepness if push == 0.0 else INF
			if gap > ALLOWED_M:
				gap = _to_ground(ground.heights, at)
			if gap > ALLOWED_M:
				out.beyond += 1
			if gap > out.worst:
				out.worst = gap
				out.at = at
	return out


# Share of the area whose front looks into the solid ground.
func _turned_share(ground: CliffShape.Ground, tiles: Array, places: PackedVector3Array) -> float:
	var shape := CliffShape.new(ground, CliffShape.ROCKS.sandstone, 1)
	var wrong := 0.0
	var whole := 0.0
	for i in range(0, tiles.size(), 7):
		var faces: PackedVector3Array = tiles[i].get_faces()
		for f in range(0, faces.size(), 3):
			var n := (faces[f + 2] - faces[f]).cross(faces[f + 1] - faces[f])
			var at := (faces[f] + faces[f + 1] + faces[f + 2]) / 3.0 + places[i]
			shape.stand_at(at.x, at.z)
			var out := Vector3(-shape.dhx, 1.0, -shape.dhz).normalized()
			if absf(n.normalized().dot(out)) < 0.5:
				continue
			whole += n.length()
			if n.dot(out) < 0.0:
				wrong += n.length()
	return wrong / maxf(whole, 0.001)


# The wall runs on a little below the floor it stands on. Nobody sees it there.
func _is_buried(heights: PackedFloat32Array, at: Vector3) -> bool:
	var i := roundi((at.x + CliffShape.HALF) / CliffShape.STEP)
	var j := roundi((at.z + CliffShape.HALF) / CliffShape.STEP)
	for dj in range(-1, 2):
		for di in range(-1, 2):
			if heights[clampi(j + dj, 0, CliffShape.SIDE - 1) * CliffShape.SIDE + clampi(i + di, 0, CliffShape.SIDE - 1)] < at.y:
				return false
	return true


# Metres to the nearest of the collider's triangles around this point.
func _to_ground(heights: PackedFloat32Array, at: Vector3) -> float:
	var i := int((at.x + CliffShape.HALF) / CliffShape.STEP)
	var j := int((at.z + CliffShape.HALF) / CliffShape.STEP)
	var best := INF
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var a := Vector2i(clampi(i + di, 0, CliffShape.SIDE - 2), clampi(j + dj, 0, CliffShape.SIDE - 2))
			var corners: Array[Vector3] = []
			for step: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var c := a + step
				corners.append(Vector3(c.x * CliffShape.STEP - CliffShape.HALF, heights[c.y * CliffShape.SIDE + c.x], c.y * CliffShape.STEP - CliffShape.HALF))
			best = minf(best, _to_triangle(at, corners[0], corners[1], corners[2]))
			best = minf(best, _to_triangle(at, corners[1], corners[3], corners[2]))
	return best


static func _to_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a).normalized()
	var on := p - n * n.dot(p - a)
	if (b - a).cross(on - a).dot(n) >= 0.0 and (c - b).cross(on - b).dot(n) >= 0.0 and (a - c).cross(on - c).dot(n) >= 0.0:
		return on.distance_to(p)
	return minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)),
		minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)), p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a))))


func _bare_cells(ground: CliffShape.Ground, tiles: Array, places: PackedVector3Array) -> int:
	var drawn := PackedByteArray()
	drawn.resize(CliffShape.SIDE * CliffShape.SIDE)
	for i in tiles.size():
		var arrays: Array = tiles[i].surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var from := places[i] + Vector3(CliffShape.HALF, 0.0, CliffShape.HALF)
		for f in range(0, index.size(), 3):
			var a := points[index[f]] + from
			var b := points[index[f + 1]] + from
			var c := points[index[f + 2]] + from
			for z in range(int(minf(a.z, minf(b.z, c.z)) / 2.0), int(maxf(a.z, maxf(b.z, c.z)) / 2.0) + 1):
				for x in range(int(minf(a.x, minf(b.x, c.x)) / 2.0), int(maxf(a.x, maxf(b.x, c.x)) / 2.0) + 1):
					drawn[clampi(z, 0, 800) * CliffShape.SIDE + clampi(x, 0, 800)] = 1
	var bare := 0
	for z in range(1, 799):
		for x in range(1, 799):
			var k := z * CliffShape.SIDE + x
			if drawn[k] == 0 and mini(mini(ground.hem[k], ground.hem[k + 1]), mini(ground.hem[k + CliffShape.SIDE], ground.hem[k + CliffShape.SIDE + 1])) == CliffShape.ON_WALL:
				bare += 1
	return bare

extends SceneTree

# Rule: where a ball can touch a steep wall, the rock it sees lies within 0.3 m of the
# rock it hits, and every steep part of a baked park has drawn rock in place of the plain
# ground. Measured on the baked files. A skin pushed out by half a metre and a skin with a
# tile missing must both be caught.

const T := preload("res://tests/support/t.gd")
const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Bake := preload("res://tools/park_cliff_bake.gd")
const ParkBake := preload("res://tools/park_region_bake.gd")
const ALLOWED_M := 0.3
const BALL_TOP_M := 5.0
# One point in this many is measured, a different set in every tile.
const EVERY := 5
# Half-metre spots of a whole park that may stay open.
const STRAY := 0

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
		var gaps := _gaps(ground.mask(), tiles, places)
		t.check("%s: no gap between the ground and the drawn rock" % map_id, gaps.size() <= STRAY, "%d spots, first %s" % [gaps.size(), gaps.slice(0, 3)])
		var turned := _turned_share(ground, tiles, places)
		t.check("%s: the drawn side of the rock is its outside" % map_id, turned < 0.1, "%.1f %% of the area faces the solid" % (turned * 100.0))
		if seen == 1:
			var pushed := _measure(ground, tiles, places, 0.5)
			t.check("a skin half a metre off is caught", pushed.worst > ALLOWED_M, "%.2f m" % pushed.worst)
			t.check("a missing tile is caught", _bare_cells(ground, tiles.slice(1), places.slice(1)) > 0)
			t.check("a missing tile leaves gaps", _gaps(ground.mask(), tiles.slice(1), places.slice(1)).size() > STRAY)
		if seen == 1:
			# A stage that opens early asks its ground to finish. The ground shows only once its rock is there.
			var hurried := ParkTerrain.new()
			hurried._skin = CliffSkin.new()
			hurried.add_child(hurried._skin)
			root.add_child(hurried)
			hurried._skin.start(map_id, true)
			hurried.finish()
			t.check("a park that opens early has its rock at once", hurried._skin.is_ready() and hurried._skin.get_child_count() == tiles.size(),
				"%d of %d tiles" % [hurried._skin.get_child_count(), tiles.size()])
			hurried.free()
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


# Spots around the edge of the walls, half a metre apart, where the ground is left out and no rock is drawn.
func _gaps(mask: PackedByteArray, tiles: Array, places: PackedVector3Array) -> PackedVector2Array:
	var open := {}
	for z in range(1, 799):
		for x in range(1, 799):
			var k := z * CliffShape.SIDE + x
			var a := mask[k]
			var b := mask[k + 1]
			var c := mask[k + CliffShape.SIDE]
			var d := mask[k + CliffShape.SIDE + 1]
			if mini(mini(a, b), mini(c, d)) > CliffShape.BARE or maxi(maxi(a, b), maxi(c, d)) <= CliffShape.BARE:
				continue
			var spots := PackedVector2Array()
			for n in 16:
				var u := (n % 4 + 0.53) / 4.0
				var v := (n / 4 + 0.46) / 4.0
				if lerpf(lerpf(a, b, u), lerpf(c, d, u), v) > CliffShape.BARE:
					spots.append(Vector2(x + u, z + v) * CliffShape.STEP - Vector2.ONE * CliffShape.HALF)
			if not spots.is_empty():
				open[Vector2i(x, z)] = spots
	for i in tiles.size():
		var faces: PackedVector3Array = tiles[i].get_faces()
		for f in range(0, faces.size(), 3):
			var a := Vector2(faces[f].x + places[i].x, faces[f].z + places[i].z)
			var b := Vector2(faces[f + 1].x + places[i].x, faces[f + 1].z + places[i].z)
			var c := Vector2(faces[f + 2].x + places[i].x, faces[f + 2].z + places[i].z)
			var low := Vector2i(((a.min(b).min(c) + Vector2.ONE * CliffShape.HALF) / CliffShape.STEP).floor())
			var high := Vector2i(((a.max(b).max(c) + Vector2.ONE * CliffShape.HALF) / CliffShape.STEP).floor())
			for z in range(low.y, high.y + 1):
				for x in range(low.x, high.x + 1):
					var cell := Vector2i(x, z)
					if not open.has(cell):
						continue
					var left := PackedVector2Array()
					for spot: Vector2 in open[cell]:
						if not _covers(spot, a, b, c):
							left.append(spot)
					if left.is_empty():
						open.erase(cell)
					else:
						open[cell] = left
	var out := PackedVector2Array()
	for cell: Vector2i in open:
		out.append_array(open[cell])
	return out


# Thinning moves an edge by a few centimetres. That is no gap.
static func _covers(spot: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	const EDGE_M := 0.1
	return Geometry2D.point_is_inside_triangle(spot, a, b, c) \
		or Geometry2D.get_closest_point_to_segment(spot, a, b).distance_to(spot) < EDGE_M \
		or Geometry2D.get_closest_point_to_segment(spot, b, c).distance_to(spot) < EDGE_M \
		or Geometry2D.get_closest_point_to_segment(spot, c, a).distance_to(spot) < EDGE_M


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
			# The underside of a ledge looks half back at a leaning wall, and rightly so. A tenth is left for the steeper ones.
			if absf(n.normalized().dot(out)) < 0.75:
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

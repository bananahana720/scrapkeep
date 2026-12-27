extends SceneTree

# Rule: where a ball can touch a steep wall, the rock it sees lies within 0.3 m of the
# rock it hits, and every steep part of a baked park has drawn rock in place of the plain
# ground. No piece of it hangs in the air. Measured on the baked files. A skin pushed out by
# half a metre, a skin with a tile missing and a loose block must all be caught.
# However steep the wall, the rock ends at its rim. That is measured on a shaft built here, not on the baked files.
# In a park in the sky nothing but the net lies below the rim, so there the rule is about flight: a ball that
# leaves the rim at half its cruise speed never meets drawn rock, and the drawn top lies on the ground it rolls on.

const T := preload("res://tests/support/t.gd")
const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const CragShape := preload("res://src/world/park/crag_shape.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const CliffSkin := preload("res://src/world/park/cliff_skin.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")
const Bake := preload("res://tools/park_cliff_bake.gd")
const CliffMesher := preload("res://tools/cliff_mesher.gd")
const ParkBake := preload("res://tools/park_region_bake.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const ALLOWED_M := 0.3
const BALL_TOP_M := 5.0
# One point in this many is measured, a different set in every tile.
const EVERY := 5
# Half-metre spots of a whole park that may stay open.
const STRAY := 0
# The camera keeps about this far from a steep face.
const OUT_ALLOWED_M := 0.1
const OVER_ALLOWED_M := 0.02
# A drawn edge this much lower than the solid one is air to roll on. As much as EDGE_M of it may be missing from the
# rim inward, and the voxels of the carver are HALF_VOXEL_M more or less.
const EDGE_DROP_M := 0.5
const EDGE_M := 0.4
const HALF_VOXEL_M := 0.4
const TILE_M := 40.0
# One drawn mesh holds several tiles. Points this near the side of a tile belong to the next one too, points this near each other are one.
const SIDE_M := 2.1
const WELD_M := 0.04
# A shaft in a level top, as deep and as sheer as the steepest one in a park.
const SHAFT_M := 72.0
const SHAFT_HALF_M := 6.0
const TOP_Y := 76.0
const OVER_RIM_M := 0.2


var t := T.new("cliff_skin_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check_rim()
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
		var outline := Bake.outline_of(map_id, ground)
		if outline != null:
			_check_crag(map_id, ground, outline, tiles, places)
			continue
		var off := _measure(ground, tiles, places, 0.0)
		t.check("%s: drawn rock lies on the solid rock where a ball can be" % map_id, off.points > 1000 and off.worst <= ALLOWED_M,
			"%d points, worst %.2f m at %s, %d beyond %.1f m" % [off.points, off.worst, off.at, off.beyond, ALLOWED_M])
		var before := _standing_out(ground, tiles, places)
		t.check("%s: no drawn rock stands before the solid, where the camera may be" % map_id, before < 0.002, "%.2f %% of the points" % (before * 100.0))
		var over := _over_ground(ground, tiles, places)
		t.check("%s: no drawn rock lies on the ground beside a wall" % map_id, over < 0.005, "%.2f %% of the points there" % (over * 100.0))
		var bare := _bare_cells(ground, tiles, places)
		t.check("%s: every steep cell has drawn rock" % map_id, bare == 0, "%d cells of 2 m without" % bare)
		var gaps := _gaps(ground.mask(), tiles, places)
		t.check("%s: no gap between the ground and the drawn rock" % map_id, gaps.size() <= STRAY, "%d spots, first %s" % [gaps.size(), gaps.slice(0, 3)])
		var turned := _turned_share(ground, tiles, places)
		t.check("%s: the drawn side of the rock is its outside" % map_id, turned < 0.1, "%.1f %% of the area faces the solid" % (turned * 100.0))
		var loose := _loose(tiles, places)
		t.check("%s: no piece of rock hangs in the air" % map_id, loose.is_empty(), "%d pieces, first %s" % [loose.size(), loose.slice(0, 3)])
		if seen == 1:
			var block := ArrayMesh.new()
			block.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _loose_block())
			t.check("a loose block is caught", _loose([block], PackedVector3Array([places[0]])).size() == 1)
			t.check("rock pushed a hand up over the ground is caught", _over_ground(ground, tiles, places, 0.2) > 0.2)
			t.check("rock pushed half a metre up is caught", _standing_out(ground, tiles, places, 0.5) > 0.2)
			var pushed := _measure(ground, tiles, places, 0.5)
			t.check("a skin half a metre off is caught", pushed.worst > ALLOWED_M, "%.2f m" % pushed.worst)
			t.check("a missing tile is caught", _bare_cells(ground, tiles.slice(1), places.slice(1)) > 0)
			t.check("a missing tile leaves gaps", _gaps(ground.mask(), tiles.slice(1), places.slice(1)).size() > STRAY)
		if seen == 1:
			# A stage that opens early asks its ground to finish. The ground shows only once its rock is there.
			var hurried := ParkTerrain.new()
			root.add_child(hurried)
			var rock := hurried.hang_rock(map_id, true)
			hurried.finish()
			t.check("a park that opens early has its rock at once", rock.is_ready() and rock.get_child_count() == tiles.size(),
				"%d of %d tiles" % [rock.get_child_count(), tiles.size()])
			hurried.free()
	t.check("a park has drawn rock", seen > 0)
	quit(t.verdict())


func _check_rim() -> void:
	var side := CliffShape.SIDE
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	heights.fill(TOP_Y)
	var middle := side / 2 + int(CliffMesher.TILE_M * 0.5 / CliffShape.STEP)
	var reach := int(SHAFT_HALF_M / CliffShape.STEP)
	for z in range(middle - reach, middle + reach + 1):
		for x in range(middle - reach, middle + reach + 1):
			heights[z * side + x] = TOP_Y - SHAFT_M
	var skip := PackedByteArray()
	skip.resize((side - 1) * (side - 1))
	var ground := CliffShape.Ground.make(heights, skip)
	var tile := int(CliffShape.HALF / CliffMesher.TILE_M)
	for rock: String in CliffShape.ROCKS:
		var worst := -INF
		var on_wall := 0
		var shape := CliffShape.new(ground, CliffShape.ROCKS[rock], 1)
		var mesher := CliffMesher.new(shape)
		mesher.build(tile, tile, 0, false)
		for at in mesher.points:
			worst = maxf(worst, at.y - TOP_Y)
			on_wall += 1 if at.y < TOP_Y - 5.0 else 0
		# The points of a mesh may miss the worst place, so the rule itself is asked too, close behind the rim.
		var rim := (middle - reach) * CliffShape.STEP - CliffShape.HALF
		for n in 24:
			shape.stand_at(rim - CliffShape.STEP + 0.01, rim + n * 0.5)
			for up in 40:
				if shape.solid(TOP_Y + up * 0.05) < 0.0:
					worst = maxf(worst, up * 0.05)
		t.check("%s: the rock of a sheer wall ends at its rim" % rock, on_wall > 1000 and worst <= OVER_RIM_M,
			"up to %.2f m over the rim, %d points on the wall" % [worst, on_wall])


func _check_crag(map_id: String, ground: CliffShape.Ground, outline: CragShape.Outline, tiles: Array, places: PackedVector3Array) -> void:
	var flight := _in_flight(map_id, ground, outline, tiles, places)
	t.check("%s: a ball that leaves the rim meets no drawn rock" % map_id, flight.points > 1000 and flight.share < 0.002,
		"%d points, %.2f %% in its way, worst %.2f m" % [flight.points, flight.share * 100.0, flight.worst])
	t.check("%s: rock pushed out by two metres is caught" % map_id, _in_flight(map_id, ground, outline, tiles, places, 2.0).share > 0.01)
	var top := _on_top(ground, outline, tiles, places)
	t.check("%s: the drawn top lies on the ground a ball rolls on" % map_id, top.points > 1000 and top.share < 0.005,
		"%d points, %.2f %% off, worst %.2f m" % [top.points, top.share * 100.0, top.worst])
	t.check("%s: a top a hand too high is caught" % map_id, _on_top(ground, outline, tiles, places, 0.6).share > 0.5)
	var edge := _on_air(ground, outline, tiles, places)
	t.check("%s: a ball at the rim rolls on drawn rock" % map_id, edge.points > 1000 and edge.share < 0.002,
		"%d spots, %.2f %% on air, first %s" % [edge.points, edge.share * 100.0, edge.first])
	t.check("%s: a rim that sits back by a metre and a half is caught" % map_id, _on_air(ground, outline, tiles, places, 1.5).share > 0.05)
	var left_out := outline.mask(ground)
	for k in left_out.size():
		if outline.off[k] > 0.0:
			left_out[k] = 0
	# A cell on the rim is part rock, part open sky. Only its rock has to be drawn.
	var shape := CragShape.new(ground, CliffShape.ROCKS.granite, 1, outline)
	var on_rock := func(spots: PackedVector2Array) -> PackedVector2Array:
		var kept := PackedVector2Array()
		for spot in spots:
			shape.stand_at(spot.x, spot.y)
			if shape.off <= 0.0:
				kept.append(spot)
		return kept
	var open := _gaps(left_out, tiles, places)
	var gaps: PackedVector2Array = on_rock.call(open)
	t.check("%s: no gap between the ground and the drawn rock" % map_id, gaps.size() <= STRAY,
		"%d spots, first %s, %d more over open sky" % [gaps.size(), gaps.slice(0, 3), open.size() - gaps.size()])
	open = _gaps(left_out, tiles.slice(1), places.slice(1))
	gaps = on_rock.call(open)
	t.check("%s: missing rock leaves gaps" % map_id, gaps.size() > STRAY, "%d spots, %d more over open sky" % [gaps.size(), open.size() - gaps.size()])
	var loose := _loose(tiles, places)
	t.check("%s: no piece of rock hangs in the air" % map_id, loose.is_empty(), "%d pieces, first %s" % [loose.size(), loose.slice(0, 3)])


# The rock outside the outline of the tops, against the way of a ball that leaves them level at half its cruise speed.
# Above the net it also keeps to CragShape.OUT_CAP_M, however high the top.
func _in_flight(map_id: String, ground: CliffShape.Ground, outline: CragShape.Outline, tiles: Array, places: PackedVector3Array, push := 0.0) -> Dictionary:
	var shape := CragShape.new(ground, CliffShape.ROCKS.granite, 1, outline)
	var tuning := Tuning.new()
	var leaves := tuning.f("cruise") * 0.5
	var falls := tuning.f("gravity")
	var net_y := float(JSON.parse_string(FileAccess.get_file_as_string("res://src/world/park/%s.json" % map_id)).air.net_y)
	var out := {"points": 0, "share": 0.0, "worst": 0.0}
	var met := 0
	for i in tiles.size():
		var points: PackedVector3Array = tiles[i].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in range(i % EVERY, points.size(), EVERY):
			var at := points[p] + places[i]
			shape.stand_at(at.x, at.z)
			if not shape.sheer or shape.off < 0.5:
				continue
			out.points += 1
			var flown := leaves * sqrt(2.0 * maxf(shape.rim_y - at.y, 0.0) / falls)
			if at.y > net_y:
				flown = minf(flown, CragShape.OUT_CAP_M)
			var before := shape.off + push - flown
			if before > ALLOWED_M + CragShape.LIP_M:
				met += 1
				out.worst = maxf(out.worst, before)
	out.share = float(met) / maxi(out.points, 1)
	return out


func _on_top(ground: CliffShape.Ground, outline: CragShape.Outline, tiles: Array, places: PackedVector3Array, push := 0.0) -> Dictionary:
	var shape := CragShape.new(ground, CliffShape.ROCKS.granite, 1, outline)
	var out := {"points": 0, "share": 0.0, "worst": 0.0}
	var wrong := 0
	for i in tiles.size():
		# A flat top has few points, so the middle of every face that looks up is measured too.
		var faces: PackedVector3Array = tiles[i].get_faces()
		for p in faces.size():
			var f := p - p % 3
			if absf((faces[f + 1] - faces[f]).cross(faces[f + 2] - faces[f]).normalized().y) < 0.7:
				continue
			var at := faces[p] if p % 3 > 0 else (faces[f] + faces[f + 1] + faces[f + 2]) / 3.0
			at += places[i]
			shape.stand_at(at.x, at.z)
			# Steps on the top belong to the rule for walls. At the outline itself the ground breaks off within a metre.
			if not shape.sheer or shape.off > -1.0 or shape.steepness > 1.4 or at.y < shape.h - 1.0:
				continue
			out.points += 1
			var off := absf(at.y + push - shape.h)
			if off > ALLOWED_M:
				wrong += 1
				out.worst = maxf(out.worst, off)
	out.share = float(wrong) / maxi(out.points, 1)
	return out


# Half-metre spots along the rim of the tops, where the ground itself is not drawn, and the drawn rock under each.
# `back` leaves out all rock that near the rim.
func _on_air(ground: CliffShape.Ground, outline: CragShape.Outline, tiles: Array, places: PackedVector3Array, back := 0.0) -> Dictionary:
	var shape := CragShape.new(ground, CliffShape.ROCKS.granite, 1, outline)
	var bare := outline.mask(ground)
	var side := CliffShape.SIDE
	var spots := {}
	var out := {"points": 0, "share": 0.0, "first": []}
	for z in range(1, side - 2):
		for x in range(1, side - 2):
			var k := z * side + x
			var near := minf(minf(absf(outline.off[k]), absf(outline.off[k + 1])), minf(absf(outline.off[k + side]), absf(outline.off[k + side + 1])))
			if near > 2.0 or mini(mini(bare[k], bare[k + 1]), mini(bare[k + side], bare[k + side + 1])) <= CliffShape.BARE:
				continue
			var here := PackedVector3Array()
			for n in 16:
				var at := Vector2(x + (n % 4 + 0.53) / 4.0, z + (n / 4 + 0.46) / 4.0) * CliffShape.STEP - Vector2.ONE * CliffShape.HALF
				shape.stand_at(at.x, at.y)
				if shape.sheer and shape.off < -EDGE_M - HALF_VOXEL_M and shape.off > -2.0 and shape.steepness < 1.4:
					here.append(Vector3(at.x, shape.h, at.y))
			if not here.is_empty():
				spots[Vector2i(x, z)] = here
				out.points += here.size()
	for i in tiles.size():
		var faces: PackedVector3Array = tiles[i].get_faces()
		for f in range(0, faces.size(), 3):
			var a := faces[f] + places[i]
			var b := faces[f + 1] + places[i]
			var c := faces[f + 2] + places[i]
			var low := Vector2i(((Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z))) + Vector2.ONE * CliffShape.HALF) / CliffShape.STEP).floor())
			var high := Vector2i(((Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z))) + Vector2.ONE * CliffShape.HALF) / CliffShape.STEP).floor())
			for z in range(low.y, high.y + 1):
				for x in range(low.x, high.x + 1):
					var cell := Vector2i(x, z)
					if not spots.has(cell):
						continue
					var left := PackedVector3Array()
					for spot: Vector3 in spots[cell]:
						var hit = Geometry3D.ray_intersects_triangle(spot + Vector3.UP * EDGE_DROP_M, Vector3.DOWN, a, b, c)
						if hit != null and back > 0.0:
							shape.stand_at(spot.x, spot.z)
							if shape.off > -back:
								hit = null
						if hit == null or hit.y < spot.y - EDGE_DROP_M:
							left.append(spot)
					if left.is_empty():
						spots.erase(cell)
					else:
						spots[cell] = left
	var open := 0
	for cell: Vector2i in spots:
		open += spots[cell].size()
		if out.first.size() < 3:
			out.first.append(spots[cell][0])
	out.share = float(open) / maxi(out.points, 1)
	return out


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
				gap = _to_ground(ground, at)
			if gap > ALLOWED_M:
				out.beyond += 1
			if gap > out.worst:
				out.worst = gap
				out.at = at
	return out


# Share of the points more than OUT_ALLOWED_M outside the solid ground.
func _standing_out(ground: CliffShape.Ground, tiles: Array, places: PackedVector3Array, push := 0.0) -> float:
	var shape := CliffShape.new(ground, CliffShape.ROCKS.sandstone, 1)
	var out := 0
	var all := 0
	for i in tiles.size():
		var points: PackedVector3Array = tiles[i].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in range(i % EVERY, points.size(), EVERY):
			var at := points[p] + places[i]
			shape.stand_at(at.x, at.z)
			all += 1
			if (at.y + push - shape.h) / shape.steepness > OUT_ALLOWED_M:
				out += 1
	return float(out) / maxi(all, 1)


# Share of the points over the ground, where the ground is drawn and the rock should run on below it.
func _over_ground(ground: CliffShape.Ground, tiles: Array, places: PackedVector3Array, push := 0.0) -> float:
	var shape := CliffShape.new(ground, CliffShape.ROCKS.sandstone, 1)
	var mask := ground.mask()
	var out := 0
	var all := 0
	for i in tiles.size():
		var points: PackedVector3Array = tiles[i].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for p in range(i % EVERY, points.size(), EVERY):
			var at := points[p] + places[i]
			if _at_map_edge(at):
				continue
			var k := int((at.z + CliffShape.HALF) / CliffShape.STEP) * CliffShape.SIDE + int((at.x + CliffShape.HALF) / CliffShape.STEP)
			if maxi(maxi(mask[k], mask[k + 1]), maxi(mask[k + CliffShape.SIDE], mask[k + CliffShape.SIDE + 1])) > 0:
				continue
			shape.stand_at(at.x, at.z)
			all += 1
			if (at.y + push - shape.h) / shape.steepness > OVER_ALLOWED_M:
				out += 1
	return float(out) / maxi(all, 1)


# The middle of every piece that holds on to nothing. A wall always has an open edge, where it runs into
# the ground. A piece without one is a lump in the air, unless it goes on in the next tile.
func _loose(tiles: Array, places: PackedVector3Array) -> PackedVector3Array:
	var pieces: Array[Dictionary] = []
	var held := PackedByteArray()
	var beside := {}
	for i in tiles.size():
		var arrays: Array = tiles[i].surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors := PackedColorArray()
		if arrays[Mesh.ARRAY_COLOR] != null:
			colors = arrays[Mesh.ARRAY_COLOR]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var top := PackedInt32Array(range(points.size()))
		for f in range(0, index.size(), 3):
			var a := _top_of(top, index[f])
			for other: int in [index[f + 1], index[f + 2]]:
				top[_top_of(top, other)] = a
		var edges := {}
		var middle := {}
		for f in range(0, index.size(), 3):
			var piece := _top_of(top, index[f])
			if not edges.has(piece):
				edges[piece] = {}
				middle[piece] = points[index[f]] + places[i]
			for n in 3:
				var a := index[f + n]
				var b := index[f + (n + 1) % 3]
				if not edges[piece].erase(Vector2i(b, a)):
					edges[piece][Vector2i(a, b)] = true
		var ids := {}
		for piece: int in edges:
			ids[piece] = pieces.size()
			pieces.append({"at": middle[piece], "near": PackedInt32Array()})
			held.append(0)
			for edge: Vector2i in edges[piece]:
				for p: int in [edge.x, edge.y]:
					# Where fine meets coarse the points differ and a hem closes the gap. No telling there.
					if _to_side(points[p]) > SIDE_M or _at_map_edge(points[p] + places[i]) or (not colors.is_empty() and colors[p].b > 0.5):
						held[-1] = 1
		for p in points.size():
			if _to_side(points[p]) > SIDE_M or not ids.has(_top_of(top, p)):
				continue
			var id: int = ids[_top_of(top, p)]
			var key := Vector3i(((points[p] + places[i]) / WELD_M).round())
			for step in 8:
				var spot := key + Vector3i(step & 1, step >> 1 & 1, step >> 2)
				var known: int = beside.get(spot, -1)
				if known >= 0 and known != id:
					pieces[id].near.append(known)
					pieces[known].near.append(id)
				elif known < 0:
					beside[spot] = id
	var open: Array[int] = []
	for id in pieces.size():
		if held[id] == 1:
			open.append(id)
	while not open.is_empty():
		for near: int in pieces[open.pop_back()].near:
			if held[near] == 0:
				held[near] = 1
				open.append(near)
	var out := PackedVector3Array()
	for id in pieces.size():
		if held[id] == 0:
			out.append(pieces[id].at)
	return out


static func _to_side(at: Vector3) -> float:
	return minf(absf(at.x - snappedf(at.x, TILE_M)), absf(at.z - snappedf(at.z, TILE_M)))


static func _at_map_edge(at: Vector3) -> bool:
	return maxf(absf(at.x), absf(at.z)) > CliffShape.HALF - SIDE_M


static func _top_of(top: PackedInt32Array, at: int) -> int:
	while top[at] != at:
		top[at] = top[top[at]]
		at = top[at]
	return at


static func _loose_block() -> Array:
	var block := []
	block.resize(Mesh.ARRAY_MAX)
	block[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(20, 30, 20), Vector3(22, 30, 20), Vector3(20, 32, 20), Vector3(20, 30, 22)])
	block[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 3, 1, 0, 2, 3, 1, 3, 2])
	return block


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
func _to_ground(ground: CliffShape.Ground, at: Vector3) -> float:
	var i := int((at.x + CliffShape.HALF) / CliffShape.STEP)
	var j := int((at.z + CliffShape.HALF) / CliffShape.STEP)
	var best := INF
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var a := Vector2i(clampi(i + di, 0, CliffShape.SIDE - 2), clampi(j + dj, 0, CliffShape.SIDE - 2))
			var cell := a.y * GroundSquares.CELLS + a.x
			var corners: Array[Vector3] = []
			for step in GroundSquares.corners(not ground.squares.is_empty() and ground.squares[cell] == GroundSquares.TURNED):
				var c := a + step
				corners.append(Vector3(c.x * CliffShape.STEP - CliffShape.HALF, ground.heights[c.y * CliffShape.SIDE + c.x], c.y * CliffShape.STEP - CliffShape.HALF))
			best = minf(best, _to_triangle(at, corners[0], corners[1], corners[2]))
			best = minf(best, _to_triangle(at, corners[3], corners[4], corners[5]))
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

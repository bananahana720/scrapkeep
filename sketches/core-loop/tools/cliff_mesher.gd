extends RefCounted

# Turns one tile of a park's drawn rock (src/world/park/cliff_shape.gd) into a mesh
# with sharp edges: dual contouring on a lattice, then faces that are flat anyway
# are thinned out. Neighbouring tiles of one fineness share the points on their
# border. Where the fineness changes they overlap, and a skirt reaches into the rock.

const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const TILE_M := 40.0
# Cells along a tile and how far a point may move when flat faces are thinned out.
const FINENESS := [[50, 0.08], [25, 0.25], [20, 0.6]]
const SKIRT_M := 1.0
const COARSER_M: Array[float] = [0.4, 1.4]
# How far past its border a tile looks for what holds a piece of rock up. More than any overhang is wide.
const HOLD_M := 12.0
const SKIRT := Color(0.3, 0.0, 1.0, 1.0)
const PLAIN_TONE := 0.83
# Full blue is a skirt, so a streak stays well below it. crag_rock.gdshader has the same number.
const STREAK_MOST := 0.45

var CELLS := 50
var LATTICE_M := 0.8
var SIDE := 52
var _thin_m := 0.06
var _pad := 0
var _hold := 0

var shape: CliffShape
var points := PackedVector3Array()
# Only of rock that was carved elsewhere. Built rock takes them from its faces.
var normals := PackedVector3Array()
var shade := PackedFloat32Array()
var bare := PackedFloat32Array()
# Only the bodies of a carved deck have these: how bright each is against the brightest, and water that ran down it.
var tone := PackedFloat32Array()
var streak := PackedFloat32Array()
var faces := PackedInt32Array()
var corner := Vector3.ZERO

var _tx := 0
var _tz := 0
var _low := PackedInt32Array()
var _high := PackedInt32Array()
var _start := PackedInt32Array()
var _signs := PackedByteArray()
var _cell_ids := {}
var _planes: Array[PackedFloat32Array] = []
var _cell_keys := PackedInt64Array()


func _init(of: CliffShape) -> void:
	shape = of


func build(tile_x: int, tile_z: int, fineness: int, skirt: bool) -> bool:
	CELLS = FINENESS[fineness][0]
	_thin_m = FINENESS[fineness][1]
	LATTICE_M = TILE_M / CELLS
	# Where fine meets coarse the points do not match, so the coarse tile runs one cell on under the fine one.
	_pad = 1 if skirt and fineness > 0 else 0
	_hold = ceili(HOLD_M / LATTICE_M)
	SIDE = CELLS + 2 + 2 * _pad + 2 * _hold
	corner = Vector3(tile_x * TILE_M - CliffShape.HALF, 0.0, tile_z * TILE_M - CliffShape.HALF)
	_tx = tile_x * CELLS - int(CliffShape.HALF / LATTICE_M) - 1 - _pad - _hold
	_tz = tile_z * CELLS - int(CliffShape.HALF / LATTICE_M) - 1 - _pad - _hold
	if not _sample():
		return false
	var quads := _cross()
	if quads.is_empty():
		return false
	_place_points()
	_hold_behind_ground()
	_hold_near_ground()
	_hold_behind_ground()
	_make_faces(quads, skirt)
	return not faces.is_empty()


func _sample() -> bool:
	_low.resize(SIDE * SIDE)
	_high.resize(SIDE * SIDE)
	_start.resize(SIDE * SIDE)
	_start.fill(-1)
	var any := false
	# The mesh ends somewhere in the cell before the last sample, so take one ring more than the
	# bare ground needs, and a second where the samples lie as far apart as the ground's own points.
	var rings := 2 if LATTICE_M > 1.0 else 1
	for c in SIDE:
		for a in SIDE:
			shape.stand_at((_tx + a) * LATTICE_M, (_tz + c) * LATTICE_M)
			if not shape.is_near_wall(rings):
				continue
			any = true
			var far := (shape.reach_at(shape.h + 9.0) + CliffShape.SINK_M + 0.05) * shape.steepness
			var low := floori((shape.h - far) / LATTICE_M)
			var high := ceili((shape.h + far) / LATTICE_M)
			var at := c * SIDE + a
			_low[at] = low
			_high[at] = high
			_start[at] = _signs.size()
			for level in range(low, high + 1):
				_signs.append(1 if shape.solid(level * LATTICE_M) < 0.0 else 0)
			# Near the world border the terrain stops and cannot back a carved hole; keep every rim block supported down to the ground while preserving the broken crest above it.
			var wx := (_tx + a) * LATTICE_M
			var wz := (_tz + c) * LATTICE_M
			if maxf(absf(wx), absf(wz)) >= CliffShape.HALF - 8.0:
				var saw_rock := false
				for level in range(high, low - 1, -1):
					var idx := _start[at] + level - low
					if _signs[idx] == 1:
						saw_rock = true
					elif saw_rock:
						_signs[idx] = 1
	if any:
		_drop_strays(1)
		_drop_strays(0)
	return any


# Rock that hangs in the air is taken away (kind 1), a hollow no one can look into is filled (kind 0).
# What reaches the side of the samples, HOLD_M past the tile, may go on there and stays.
func _drop_strays(kind: int) -> void:
	# To the sample above and below in the same column, then to the four columns beside it.
	var near: Array[int] = [0, 0, 1, -1, SIDE, -SIDE]
	var seen := PackedByteArray()
	seen.resize(_signs.size())
	var open := PackedInt64Array()
	for at in SIDE * SIDE:
		if _start[at] < 0:
			continue
		var wx := (_tx + at % SIDE) * LATTICE_M
		var wz := (_tz + at / SIDE) * LATTICE_M
		var out_of_world := absf(wx) >= CliffShape.HALF or absf(wz) >= CliffShape.HALF
		var side := not (kind == 1 and out_of_world) and (at % SIDE == 0 or at % SIDE == SIDE - 1 or at < SIDE or at >= SIDE * (SIDE - 1))
		var base := 0 if kind == 1 else _high[at] - _low[at]
		# Below its samples a column is all rock, above them all air, and what lies beside that hangs on to it.
		var lowest := _high[at]
		var highest := _low[at]
		for turn in range(2, 6):
			var to: int = at + near[turn]
			if to >= 0 and to < SIDE * SIDE and _start[to] >= 0:
				lowest = mini(lowest, _high[to])
				highest = maxi(highest, _low[to])
		for step in _high[at] - _low[at] + 1:
			var held := _low[at] + step < highest if kind == 1 else _low[at] + step > lowest
			if (side or held or step == base) and _signs[_start[at] + step] == kind and seen[_start[at] + step] == 0:
				seen[_start[at] + step] = 1
				open.append(at * 65536 + step)
	while not open.is_empty():
		var here := open[open.size() - 1]
		open.resize(open.size() - 1)
		var at := here / 65536
		var level := here % 65536 + _low[at]
		for turn in 6:
			var to: int = at + near[turn]
			if to < 0 or to >= SIDE * SIDE or _start[to] < 0:
				continue
			var step := level + (1 if turn == 0 else -1 if turn == 1 else 0) - _low[to]
			if step < 0 or step > _high[to] - _low[to]:
				continue
			var k := _start[to] + step
			if seen[k] == 0 and _signs[k] == kind:
				seen[k] = 1
				open.append(to * 65536 + step)
	for at in SIDE * SIDE:
		if _start[at] < 0:
			continue
		for step in _high[at] - _low[at] + 1:
			var k := _start[at] + step
			if _signs[k] == kind and seen[k] == 0:
				_signs[k] = 1 - kind


func _solid_at(at: int, level: int) -> int:
	if level < _low[at]:
		return 1
	if level > _high[at]:
		return 0
	return _signs[_start[at] + level - _low[at]]


# Every lattice edge that leaves the rock gives one point of the surface to the
# four cells around it, and one face between them.
func _cross() -> PackedInt32Array:
	var quads := PackedInt32Array()
	var end := SIDE - _hold
	for c in range(_hold, end):
		for a in range(_hold, end):
			var at := c * SIDE + a
			if _start[at] < 0:
				continue
			for level in range(_low[at] - 1, _high[at] + 1):
				var here := _solid_at(at, level)
				if here != _solid_at(at, level + 1):
					_edge(quads, a, c, level, 1, here == 1)
			if a + 1 < end and _start[at + 1] >= 0:
				for level in range(mini(_low[at], _low[at + 1]), maxi(_high[at], _high[at + 1]) + 1):
					var here := _solid_at(at, level)
					if here != _solid_at(at + 1, level):
						_edge(quads, a, c, level, 0, here == 1)
			if c + 1 < end and _start[at + SIDE] >= 0:
				for level in range(mini(_low[at], _low[at + SIDE]), maxi(_high[at], _high[at + SIDE]) + 1):
					var here := _solid_at(at, level)
					if here != _solid_at(at + SIDE, level):
						_edge(quads, a, c, level, 2, here == 1)
	return quads


func _whole(a: int, c: int) -> bool:
	if a < _hold or c < _hold or a >= SIDE - 1 - _hold or c >= SIDE - 1 - _hold:
		return false
	var at := c * SIDE + a
	return _start[at] >= 0 and _start[at + 1] >= 0 and _start[at + SIDE] >= 0 and _start[at + SIDE + 1] >= 0


func _edge(quads: PackedInt32Array, a: int, c: int, level: int, axis: int, out_ahead: bool) -> void:
	var ax := (_tx + a) * LATTICE_M
	var ay := level * LATTICE_M
	var az := (_tz + c) * LATTICE_M
	var step := Vector3(LATTICE_M, 0, 0) if axis == 0 else Vector3(0, LATTICE_M, 0) if axis == 1 else Vector3(0, 0, LATTICE_M)
	var inside := Vector3(ax, ay, az)
	var outside := inside + step
	if not out_ahead:
		var swap := inside
		inside = outside
		outside = swap
	var in_bed := 0
	var in_part := 0
	var out_bed := 0
	var out_part := 0
	var joint := Vector3.ZERO
	for turn in 5:
		var mid := (inside + outside) * 0.5
		if axis != 1 or turn == 0:
			shape.stand_at(mid.x, mid.z)
		if shape.solid(mid.y) < 0.0:
			inside = mid
			in_bed = shape.bed
			in_part = shape.part
			joint = Vector3(shape.joint_x, 0.0, shape.joint_z)
		else:
			outside = mid
			out_bed = shape.bed
			out_part = shape.part
	var spot := (inside + outside) * 0.5
	var normal := Vector3.ZERO
	var along := (outside - inside).normalized()
	if in_part != 0 and out_part != 0 and (in_bed != out_bed or in_part != out_part):
		if in_bed != out_bed:
			normal = Vector3(0.0, signf(along.y), 0.0) if axis == 1 else Vector3.ZERO
		elif axis != 1 and absf(joint.dot(along)) > 0.3:
			normal = joint * signf(joint.dot(along))
	if normal == Vector3.ZERO:
		normal = _slope(inside if in_part != 0 else spot)
		if normal.dot(along) < 0.05:
			normal = along
	var plane := normal.dot(spot)
	var ids := PackedInt32Array()
	var whole := true
	for q in 4:
		var u := 1 if q == 1 or q == 2 else 0
		var v := 1 if q >= 2 else 0
		var ca := a
		var cc := c
		var cl := level
		match axis:
			0:
				cl -= u
				cc -= v
			1:
				cc -= u
				ca -= v
			2:
				ca -= u
				cl -= v
		if not _whole(ca, cc):
			whole = false
			ids.append(-1)
			continue
		var key := ((ca * SIDE + cc) << 16) + cl + 4096
		var id: int = _cell_ids.get(key, -1)
		if id < 0:
			id = _planes.size()
			_cell_ids[key] = id
			_cell_keys.append(key)
			_planes.append(PackedFloat32Array())
		_planes[id].append_array([spot.x, spot.y, spot.z, normal.x, normal.y, normal.z, plane])
		ids.append(id)
	if not whole or mini(a, c) < 1 + _hold or maxi(a, c) > CELLS + 2 * _pad + _hold:
		return
	# The engine draws the side from which a face runs clockwise.
	if out_ahead:
		quads.append_array([ids[0], ids[3], ids[2], ids[1]])
	else:
		quads.append_array([ids[0], ids[1], ids[2], ids[3]])


func _slope(at: Vector3) -> Vector3:
	const D := 0.04
	shape.stand_at(at.x, at.z)
	var here := shape.solid(at.y)
	var dy := shape.solid(at.y + D) - here
	shape.stand_at(at.x + D, at.z)
	var dx := shape.solid(at.y) - here
	shape.stand_at(at.x, at.z + D)
	var dz := shape.solid(at.y) - here
	return Vector3(clampf(dx, -D, D), clampf(dy, -D, D), clampf(dz, -D, D)).normalized()


func _place_points() -> void:
	points.resize(_planes.size())
	for id in _planes.size():
		var row := _planes[id]
		var count := row.size() / 7
		var at := Vector3.ZERO
		for n in count:
			at += Vector3(row[n * 7], row[n * 7 + 1], row[n * 7 + 2])
		at /= count
		var middle := at
		for turn in 6:
			var push := Vector3.ZERO
			for n in count:
				var normal := Vector3(row[n * 7 + 3], row[n * 7 + 4], row[n * 7 + 5])
				push += normal * (row[n * 7 + 6] - normal.dot(at))
			at += push * (1.4 / count)
		var key := _cell_keys[id]
		var level := (key & 0xffff) - 4096
		var column := key >> 16
		var low := Vector3((_tx + column / SIDE) * LATTICE_M, level * LATTICE_M, (_tz + column % SIDE) * LATTICE_M)
		var spare := Vector3.ONE * LATTICE_M * 0.08
		points[id] = at.clamp(low - spare, low + Vector3.ONE * LATTICE_M + spare) if at.distance_to(middle) < LATTICE_M * 1.5 else middle
	_planes.clear()
	_cell_ids.clear()


# At a kink of the ground the shape's own measure of distance is off. Where a ball can be, no point may be.
func _hold_near_ground() -> void:
	const MOST_M := CliffShape.TIGHT_M + 0.04
	for id in points.size():
		var at := points[id]
		# A point on the border of cells is close only if it is close in all of them, and counts for the highest floor.
		var stand := -INF
		var close := true
		for step: Vector2 in [Vector2(0.05, 0.05), Vector2(-0.05, 0.05), Vector2(0.05, -0.05), Vector2(-0.05, -0.05)]:
			shape.stand_at(at.x + step.x, at.z + step.y)
			stand = maxf(stand, shape.floor_y)
			close = close and absf(at.y - shape.h) < MOST_M * shape.steepness
		if close:
			continue
		if at.y > stand + CliffShape.TIGHT_TOP_M + 0.5:
			continue
		var on := shape.on_ground(at)
		var far := on.distance_to(at)
		if far > MOST_M:
			points[id] = on + (at - on) * (MOST_M / far)


# No point stands out before the solid ground, nor through the ground beside a wall, or the camera could look into the rock from inside.
func _hold_behind_ground() -> void:
	for id in points.size():
		var at := points[id]
		shape.stand_at(at.x, at.z)
		var out := (at.y - shape.h) / shape.steepness - shape.most_out()
		if out > 0.0:
			points[id] = at - Vector3(-shape.dhx, 1.0, -shape.dhz) / shape.steepness * out


func _make_faces(quads: PackedInt32Array, skirt: bool) -> void:
	var raw := PackedInt32Array()
	for q in range(0, quads.size(), 4):
		var a := quads[q]
		var b := quads[q + 1]
		var c := quads[q + 2]
		var d := quads[q + 3]
		if points[a].distance_squared_to(points[c]) <= points[b].distance_squared_to(points[d]):
			raw.append_array([a, b, c, a, c, d])
		else:
			raw.append_array([a, b, d, b, c, d])
	raw = _thin(points, raw, _thin_m)
	# Points in the order the faces use them, so the file packs well.
	var renamed := PackedInt32Array()
	renamed.resize(points.size())
	renamed.fill(-1)
	var kept := PackedVector3Array()
	faces.resize(raw.size())
	for f in raw.size():
		if renamed[raw[f]] < 0:
			renamed[raw[f]] = kept.size()
			kept.append(points[raw[f]])
		faces[f] = renamed[raw[f]]
	points = kept
	_shade(_outward())
	if skirt:
		_add_skirt()


func _outward() -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(points.size())
	for f in range(0, faces.size(), 3):
		var n := (points[faces[f + 2]] - points[faces[f]]).cross(points[faces[f + 1]] - points[faces[f]])
		for at in 3:
			out[faces[f + at]] += n
	for p in out.size():
		out[p] = out[p].normalized()
	return out


func _add_skirt() -> void:
	var open := {}
	for f in range(0, faces.size(), 3):
		for at in 3:
			var a := faces[f + at]
			var b := faces[f + (at + 1) % 3]
			if not open.erase(Vector2i(b, a)):
				open[Vector2i(a, b)] = true
	var normal := _outward()
	var inner := {}
	for edge: Vector2i in open:
		if not (shape.is_seam_open(points[edge.x]) or shape.is_seam_open(points[edge.y])):
			continue
		for p: int in [edge.x, edge.y]:
			if not inner.has(p):
				inner[p] = points.size()
				var at := points[p]
				var pushed := at - normal[p] * SKIRT_M
				shape.stand_at(pushed.x, pushed.z)
				if (pushed.y - shape.h) / shape.steepness - shape.most_out() > 0.0:
					shape.stand_at(at.x, at.z)
					pushed = at - Vector3(-shape.dhx, 1.0, -shape.dhz).normalized() * SKIRT_M
					shape.stand_at(pushed.x, pushed.z)
					if (pushed.y - shape.h) / shape.steepness - shape.most_out() > 0.0:
						pushed = at
				points.append(pushed)
				shade.append(-1.0)
		faces.append_array([edge.y, edge.x, inner[edge.x], edge.y, inner[edge.x], inner[edge.y]])


static func _thin(at: PackedVector3Array, index: PackedInt32Array, error_m: float) -> PackedInt32Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_INDEX] = index
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	# The error it takes is a share of the mesh's longest side.
	var out := tool.generate_lod(error_m / tool.get_aabb().get_longest_axis_size(), 3)
	return out if out.size() >= 3 else index


# Contact shade: how much rock stands in front of a point, near and further off.
func _shade(normals: PackedVector3Array) -> void:
	shade.resize(points.size())
	bare.resize(points.size())
	for p in points.size():
		var n := normals[p]
		shape.stand_at(points[p].x, points[p].z)
		shape.solid(points[p].y)
		bare[p] = shape.scar
		var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(n)
		var shut := 0.0
		for q in 6:
			var turn := TAU * q / 6.0
			var ray := (n * 0.6 + (side * cos(turn) + up * sin(turn)) * 0.8)
			var near := points[p] + n * 0.1 + ray * 0.7
			shape.stand_at(near.x, near.z)
			if shape.solid(near.y) < 0.0:
				shut += 0.6
			var off := points[p] + n * 0.1 + ray * 2.2
			shape.stand_at(off.x, off.z)
			if shape.solid(off.y) < 0.0:
				shut += 0.4
		shade[p] = 1.0 - shut / 6.0


# Several built tiles as one mesh, so the renderer has fewer things to draw. Points count from `from`.
# The rock shader takes the lie of each face from the picture itself.
static func mesh_of(tiles: Array, from: Vector3) -> ArrayMesh:
	var local := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	# The faces as they are, then the coarser lists the renderer takes once their error is under a pixel.
	var lists: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array(), PackedInt32Array()]
	for tile in tiles:
		var first := local.size()
		var mine := PackedVector3Array()
		for p in tile.points.size():
			mine.append(tile.points[p] - from)
			if tile.shade[p] < 0.0:
				colors.append(SKIRT)
			elif tile.tone.is_empty():
				colors.append(Color(tile.shade[p], tile.bare[p], 0.0, PLAIN_TONE))
			else:
				colors.append(Color(tile.shade[p], tile.bare[p], tile.streak[p] * STREAK_MOST, tile.tone[p]))
		local.append_array(mine)
		# The compact format needs normals. These are the mean over the faces around a point.
		normals.append_array(tile._outward() if tile.normals.is_empty() else tile.normals)
		var list: PackedInt32Array = tile.faces
		for level in lists.size():
			if level > 0:
				var thinner: PackedInt32Array = tile._thin(mine, tile.faces, COARSER_M[level - 1])
				if thinner.size() < list.size() * 0.7:
					list = thinner
			for index in list:
				lists[level].append(first + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = local
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = lists[0]
	var coarser := {}
	for level in COARSER_M.size():
		if lists[level + 1].size() < lists[level].size():
			coarser[COARSER_M[level]] = lists[level + 1]
	var kit := ImporterMesh.new()
	kit.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], coarser, null, "", Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return kit.get_mesh()

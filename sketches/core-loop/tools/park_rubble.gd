extends RefCounted

# Lays the stones that fell from a park's steep walls: few big ones against the
# foot, many small ones further out, in heaps with bare floor between them. Stones
# over SOLID_M stay within the foot itself, where the wall already stops a ball,
# and clear of every line the map is built around. Out on the floor and on the cones
# below the notches (src/world/park/park_spill.gd) such blocks are sunk until no more
# than SHOWS_M of them is left to see. Smaller ones may lie anywhere.
# A park with "road_stones" also gets gravel along the edges of its roads, all of it under SOLID_M.
# src/world/park/rubble.gd reads what pack() writes.

const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const ParkSpill := preload("res://src/world/park/park_spill.gd")
const SOLID_M := 0.35
const SHOWS_M := 0.32
const FOOT_M := 0.9
# A solid-sized stone's outer side is never further than this from the wall.
const REACH_M := 0.95
const LINE_CLEAR_M := 5.0
const LEAST_WALL_M := 3.0
# From the least to the most, each one drawn by itself.
const ROOM_M := Vector2(32.0, 95.0)
const SHELF_M := Vector2(5.6, 6.8)
const SHELF_LONG_M := Vector2(5.6, 7.8)
const POST_OUT_M := Vector2(0.4, 0.58)
const SHELF_TURN := 0.3
# How far a post reaches into its slab, for a slab does not lie quite level.
const POST_IN_M := 0.12
# Where a slab one metre long has its underside higher than this it is only a rim, and no post carries that.
const SHELF_THIN := 0.01
const SAME_SHELF_M := 70.0
const FALLEN_SHARE := 0.4
const FALLEN := -1
# assets/shaders draw a road's bed out to some 5.5 metres from its middle and lose it in the ground two metres on.
const ROAD_HALF_M := 5.5
const ROAD_FAR_M := 24.0
# The gravel starts, is thickest from and to, and ends this far from the middle of a road.
const EDGE_M := Vector4(4.3, 5.2, 6.4, 8.8)
const EDGE_WANDER_M := 1.5
const EDGE_STONES_PER_M2 := 0.85
# The wheels leave nothing big on the bed itself.
const BED_STONE_M := 0.13
const EDGE_LEAN := 0.45
const WORKS_SIDE := 1024

var _shape: CliffShape
var _skip: PackedByteArray
var _lines := {}
# How far each kind of block stands out of the floor, for every metre of its length.
var _rise := PackedFloat32Array()
# Where a slab may hang: x and z of the wall's foot, and the way up as an angle.
var _feet: Array[Vector3] = []
var _salt := 0
var _rng := RandomNumberGenerator.new()


func _init(ground: CliffShape.Ground, skip: PackedByteArray, map_id: String) -> void:
	_salt = map_id.hash() & 0xffff
	for kind in 4:
		_rise.append(Rubble.rise_of(map_id, Rubble.BLOCKS + kind))
	_shape = CliffShape.new(ground, CliffShape.ROCKS.sandstone, _salt)
	_skip = skip
	_rng.seed = _salt
	var graph = ParkGraph.read("res://assets/park/%s/graph.bin" % map_id)
	for node in graph.node_count():
		if graph.node_flags[node] & ParkGraph.LINE == 0:
			continue
		var from: Vector3 = graph.position(node)
		_mark_line(from)
		for edge in range(graph.off[node], graph.off[node + 1]):
			if graph.node_flags[graph.to[edge]] & ParkGraph.LINE != 0:
				var on: Vector3 = graph.position(graph.to[edge])
				for step in int(from.distance_to(on) / 2.0):
					_mark_line(from.move_toward(on, step * 2.0))


func _mark_line(at: Vector3) -> void:
	var cell := Vector2i(floori(at.x / LINE_CLEAR_M), floori(at.z / LINE_CLEAR_M))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			_lines[cell + Vector2i(dx, dz)] = true


func _on_line(x: float, z: float) -> bool:
	return _lines.has(Vector2i(floori(x / LINE_CLEAR_M), floori(z / LINE_CLEAR_M)))


func _is_wall(x: float, z: float) -> bool:
	var hem := _shape.ground.hem
	var k := floori((z + CliffShape.HALF) / CliffShape.STEP) * CliffShape.SIDE + floori((x + CliffShape.HALF) / CliffShape.STEP)
	return k >= 0 and k + CliffShape.SIDE + 1 < hem.size() and hem[k] == CliffShape.ON_WALL and hem[k + 1] == CliffShape.ON_WALL \
			and hem[k + CliffShape.SIDE] == CliffShape.ON_WALL and hem[k + CliffShape.SIDE + 1] == CliffShape.ON_WALL


# Every stone as [x, y, z, size in metres, kind, turn from 0 to 1].
# "wall_stands" in the park's file asks for the slabs on posts, `roads` is what roads_of() read, or empty for no gravel.
func lay(spill_rows: Array, wall_stands := false, roads := PackedFloat32Array()) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	for row: Dictionary in spill_rows:
		if row.cone_m > 0.0:
			_cover(out, row)
	var heap := FastNoiseLite.new()
	heap.seed = _rng.seed
	heap.frequency = 1.0
	heap.fractal_type = FastNoiseLite.FRACTAL_NONE
	var ground := _shape.ground
	for j in range(6, CliffShape.SIDE - 6):
		for i in range(6, CliffShape.SIDE - 6):
			var k := j * CliffShape.SIDE + i
			if ground.hem[k] != CliffShape.ON_WALL or ground.heights[k] - ground.foot[k] > 0.4:
				continue
			var up := Vector2(ground.gx[k], ground.gz[k])
			if up.length() < 0.3:
				continue
			up = up.normalized()
			var top := 0.0
			for step in range(2, 6):
				var at := (j + roundi(up.y * step)) * CliffShape.SIDE + i + roundi(up.x * step)
				top = maxf(top, ground.heights[at] - ground.heights[k])
			if top < LEAST_WALL_M:
				continue
			var x := i * CliffShape.STEP - CliffShape.HALF
			var z := j * CliffShape.STEP - CliffShape.HALF
			var much := smoothstep(-0.35, 0.75, heap.get_noise_2d(x / 17.0, z / 17.0)) * clampf(top / 14.0, 0.35, 1.25)
			if wall_stands and top >= 9.0 and _rng.randf() < 0.2:
				_feet.append(Vector3(x, z, up.angle()))
			for n in _count(0.2 * much):
				_drop(out, x, z, up, lerpf(3.0, 5.2, _rng.randf()), true)
			for n in _count(0.14 * much):
				_drop(out, x, z, up, lerpf(2.4, minf(top * 0.5, 5.0), pow(_rng.randf(), 1.5)))
			for n in _count(0.6 * much):
				_drop(out, x, z, up, lerpf(0.75, 2.5, pow(_rng.randf(), 2.2)))
			for n in _count(1.8 * much):
				_drop(out, x, z, up, lerpf(SOLID_M, 0.8, _rng.randf()))
			for n in _count(1.3 * much):
				var from := Vector2(x, z) - up * (1.0 + 6.0 * pow(_rng.randf(), 1.6)) + up.orthogonal() * (_rng.randf() - 0.5) * 2.4
				_sink(out, from.x, from.y, lerpf(0.45, 2.3, pow(_rng.randf(), 2.0)))
			for n in _count(0.35 + 6.5 * much):
				_drop(out, x, z, up, lerpf(0.07, SOLID_M - 0.01, pow(_rng.randf(), 1.7)))
	if wall_stands:
		_shore(out)
	if not roads.is_empty():
		_strew(out, roads)
	return out


# Metres from every ground sample to the middle of the nearest road, from the two maps the ground is painted with.
static func roads_of(dir: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(CliffShape.SIDE * CliffShape.SIDE)
	var lines := FileAccess.open_compressed(dir + "/deposits.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var marks := lines.get_buffer(lines.get_length())
	for k in out.size():
		out[k] = marks[k * 4] / 255.0 * ROAD_FAR_M
	var works := FileAccess.open_compressed(dir + "/works.bin", FileAccess.READ, FileAccess.COMPRESSION_ZSTD) if FileAccess.file_exists(dir + "/works.bin") else null
	if works == null:
		return out
	var origin := Vector2(works.get_float(), works.get_float())
	var lanes := works.get_buffer(WORKS_SIDE * WORKS_SIDE * 4)
	for k in out.size():
		var at := Vector2i(Vector2(k % CliffShape.SIDE, k / CliffShape.SIDE) * CliffShape.STEP - Vector2.ONE * CliffShape.HALF - origin)
		if at.x >= 0 and at.y >= 0 and at.x < WORKS_SIDE and at.y < WORKS_SIDE:
			var lane := lanes[(at.y * WORKS_SIDE + at.x) * 4]
			if lane < 255:
				out[k] = minf(out[k], lane / 255.0 * 2.0 * ROAD_HALF_M)
	return out


# Gravel in heaps and gaps along both edges of every road, so that no straight line shows between bed and ground.
func _strew(out: Array[PackedFloat32Array], roads: PackedFloat32Array) -> void:
	_rng.seed = _salt + 2
	var heap := FastNoiseLite.new()
	heap.seed = _salt + 2
	heap.fractal_type = FastNoiseLite.FRACTAL_NONE
	heap.frequency = 1.0
	for k in roads.size():
		if roads[k] < EDGE_M.x - CliffShape.STEP * 1.5 or roads[k] > EDGE_M.w + CliffShape.STEP * 1.5:
			continue
		var from := Vector2(k % CliffShape.SIDE, k / CliffShape.SIDE) * CliffShape.STEP - Vector2.ONE * CliffShape.HALF
		for n in _count(EDGE_STONES_PER_M2 * 2.2 * CliffShape.STEP * CliffShape.STEP):
			var at := from + Vector2(_rng.randf(), _rng.randf()) * CliffShape.STEP
			var away := ParkSpill.height(roads, at)
			var edge := away + EDGE_WANDER_M * heap.get_noise_2d(at.x / 5.0, at.y / 5.0)
			var thick := smoothstep(EDGE_M.x, EDGE_M.y, edge) * (1.0 - smoothstep(EDGE_M.z, EDGE_M.w, edge))
			var big := pow(_rng.randf(), 1.6)
			if _rng.randf() * 2.2 > thick * lerpf(0.25, 2.2, smoothstep(-0.25, 0.55, heap.get_noise_2d(at.x / 9.0 + 71.0, at.y / 9.0))):
				continue
			var most := lerpf(BED_STONE_M, SOLID_M - 0.01, smoothstep(EDGE_M.x, EDGE_M.y + 0.6, away))
			_shape.stand_at(at.x, at.y)
			if _lean() < EDGE_LEAN:
				var size := lerpf(0.07, most, big)
				_put(out, at.x, at.y, size, Rubble.STONES + _rng.randi() % 4, size * 0.12)


func _count(mean: float) -> int:
	return int(mean) + (1 if _rng.randf() < fposmod(mean, 1.0) else 0)


func _drop(out: Array[PackedFloat32Array], x: float, z: float, up: Vector2, size: float, scree := false) -> void:
	var away := 0.0
	if scree:
		# A heap is some 0.65 times as deep as it is long. Its long side runs along the wall.
		away = FOOT_M - size * 0.32
	elif size >= SOLID_M:
		away = FOOT_M - size * 0.5 - _rng.randf() * 0.35
	else:
		away = minf(-log(maxf(_rng.randf(), 0.001)) * 2.6, 13.0) * lerpf(1.3, 0.7, size / SOLID_M)
	var along := (_rng.randf() - 0.5) * 2.4
	var px := x - up.x * away - up.y * along
	var pz := z - up.y * away + up.x * along
	if size >= SOLID_M:
		# At a corner the wall turns away, so the stone moves in until it is there again.
		var to_wall := up * maxf(REACH_M - size * (0.32 if scree else 0.5), 0.0)
		var tries := 0
		while not _is_wall(px + to_wall.x, pz + to_wall.y):
			tries += 1
			if tries > 8:
				return
			px += up.x * 0.25
			pz += up.y * 0.25
		if _on_line(px, pz):
			return
	var cell := int((pz + CliffShape.HALF) / CliffShape.STEP) * (CliffShape.SIDE - 1) + int((px + CliffShape.HALF) / CliffShape.STEP)
	if cell < 0 or cell >= _skip.size() or _skip[cell] != 0:
		return
	_shape.stand_at(px, pz)
	if size < SOLID_M and _shape.steepness > 1.45:
		return
	var chunk := Rubble.chunk_of(px, pz)
	var pick := (chunk.x * 7 + chunk.y * 3 + _rng.randi() % 2) % 4
	var kind := Rubble.SCREE + pick % 3 if scree else Rubble.BLOCKS + pick if size > 1.3 else Rubble.STONES + pick
	var turn := atan2(up.x, up.y) / TAU if scree else _rng.randf()
	# A heap lies on the floor before the wall, not on its slope.
	var y := _shape.floor_y if scree else _shape.h
	out.append(PackedFloat32Array([px, y - size * 0.02, pz, size, kind, fposmod(turn, 1.0)]))


# The cone below a notch: fine stuff all over it, the blocks rolled to its edge.
func _cover(out: Array[PackedFloat32Array], row: Dictionary) -> void:
	var up := ParkSpill.way_up(row)
	var middle := ParkSpill.apex_of(row)
	var reach := ParkSpill.run_out_of(row)
	var area := PI * 0.5 * reach * reach
	for n in _count(0.2 * area):
		var from := middle - up.rotated((_rng.randf() - 0.5) * 2.9) * reach * lerpf(0.35, 1.3, pow(_rng.randf(), 0.6))
		_sink(out, from.x, from.y, lerpf(0.45, 2.6, pow(_rng.randf(), 1.6)))
	for n in _count(0.7 * area):
		var from := middle - up.rotated((_rng.randf() - 0.5) * 2.9) * reach * 1.35 * sqrt(_rng.randf())
		_put(out, from.x, from.y, lerpf(0.08, SOLID_M - 0.01, pow(_rng.randf(), 1.5)), Rubble.STONES + _rng.randi() % 4, 0.0)


# A block that stands SHOWS_M out of the ground on its lower side at most.
func _sink(out: Array[PackedFloat32Array], x: float, z: float, size: float) -> void:
	if _on_line(x, z):
		return
	# Measured where pack() will put it, a wall rises much in a few centimetres.
	x = snappedf(x + CliffShape.HALF, Rubble.STEP_M) - CliffShape.HALF
	z = snappedf(z + CliffShape.HALF, Rubble.STEP_M) - CliffShape.HALF
	var kind := Rubble.BLOCKS + _rng.randi() % 4
	var low := INF
	for turn in 8:
		low = minf(low, ParkSpill.height(_shape.ground.heights, Vector2(x, z) + Vector2.from_angle(turn * PI / 4.0) * size * 0.4))
	_shape.stand_at(x, z)
	_put(out, x, z, size, kind, maxf(size * _rise[kind] + _shape.h - low - SHOWS_M, size * 0.02))


func _put(out: Array[PackedFloat32Array], x: float, z: float, size: float, kind: int, deep: float) -> void:
	_shape.stand_at(x, z)
	var cell := int((z + CliffShape.HALF) / CliffShape.STEP) * (CliffShape.SIDE - 1) + int((x + CliffShape.HALF) / CliffShape.STEP)
	if cell < 0 or cell >= _skip.size() or _skip[cell] != 0 or _lean() > 0.9:
		return
	out.append(PackedFloat32Array([x, _shape.h - deep, z, size, kind, _rng.randf()]))


# Metres the ground rises here for every metre.
func _lean() -> float:
	return Vector2(_shape.dhx, _shape.dhz).length()


# Slabs that hang out of the walls on posts somebody put under them. The feet are taken in a shuffled order and
# every place wants its own room round it, so they never stand in step. Some places have lost their slab: it lies there.
func _shore(out: Array[PackedFloat32Array]) -> void:
	_rng.seed = _salt + 1
	for n in range(_feet.size() - 1, 0, -1):
		var other := _rng.randi_range(0, n)
		var foot := _feet[n]
		_feet[n] = _feet[other]
		_feet[other] = foot
	var places: Array[Vector2] = []
	var kinds: Array[int] = []
	for foot in _feet:
		var room := lerpf(ROOM_M.x, ROOM_M.y, _rng.randf())
		var at := Vector2(foot.x, foot.y)
		if places.any(func(old: Vector2) -> bool: return old.distance_to(at) < room):
			continue
		var up := Vector2.from_angle(foot.z)
		var free := Rubble.SHELVES.filter(func(kind: int) -> bool:
			return not range(places.size()).any(func(k: int) -> bool: return kinds[k] == kind and places[k].distance_to(at) < SAME_SHELF_M))
		var kind := FALLEN
		if _rng.randf() >= FALLEN_SHARE and not free.is_empty():
			kind = free[_rng.randi() % free.size()]
			if not _stand(out, at, up, kind):
				continue
		else:
			_fall(out, at, up)
		places.append(at)
		kinds.append(kind)


# It starts above every ball, and the posts stand where the wall stops one.
func _stand(out: Array[PackedFloat32Array], foot: Vector2, up: Vector2, kind: int) -> bool:
	var along := up.orthogonal()
	_shape.stand_at(foot.x, foot.y)
	var floor_y := _shape.floor_y
	for side: float in [-3.5, 0.0, 3.5]:
		var before := foot - up * POST_OUT_M.y + along * side
		var behind := before + up * (POST_OUT_M.y + 1.8)
		_shape.stand_at(before.x, before.y)
		if _on_line(before.x, before.y) or absf(_shape.h - floor_y) > 0.25 or not _is_wall(behind.x, behind.y):
			return false
	var long := lerpf(SHELF_LONG_M.x, SHELF_LONG_M.y, _rng.randf())
	var high := lerpf(SHELF_M.x, SHELF_M.y, _rng.randf())
	var yaw := atan2(up.x, up.y) + (_rng.randf() - 0.5) * 2.0 * SHELF_TURN
	var shelf := foot - up * 0.1
	var posts: Array[PackedFloat32Array] = []
	var many := _rng.randi_range(2, 4)
	for n in many:
		var side := ((n + 0.5 + (_rng.randf() - 0.5) * 0.6) / many - 0.5) * long * 0.75
		var post := foot - up * lerpf(POST_OUT_M.x, POST_OUT_M.y, _rng.randf()) + along * side
		var near := foot + up * 0.06 + along * side
		var under := Rubble.underside(kind, (post - shelf).rotated(yaw) / long)
		if _on_line(post.x, post.y) or not _is_wall(near.x, near.y) or under > SHELF_THIN:
			continue
		posts.append(PackedFloat32Array([post.x, floor_y - 0.05, post.y, high + under * long + POST_IN_M, Rubble.POST, _rng.randf()]))
	if posts.size() < 2:
		return false
	out.append(PackedFloat32Array([shelf.x, floor_y + high, shelf.y, long, kind, fposmod(yaw / TAU, 1.0)]))
	out.append_array(posts)
	return true


func _fall(out: Array[PackedFloat32Array], foot: Vector2, up: Vector2) -> void:
	for n in 2:
		_drop(out, foot.x, foot.y, up, lerpf(3.4, 5.2, _rng.randf()), true)
	for n in 3:
		_drop(out, foot.x, foot.y, up, lerpf(2.2, 4.4, _rng.randf()))
	for n in 6:
		_drop(out, foot.x, foot.y, up, lerpf(0.6, 1.8, _rng.randf()))
	for n in 24:
		_drop(out, foot.x, foot.y, up, lerpf(0.1, SOLID_M - 0.01, _rng.randf()))


static func pack(stones: Array[PackedFloat32Array]) -> PackedByteArray:
	var groups := {}
	for stone in stones:
		var key := Rubble.chunk_of(stone[0], stone[2])
		if not groups.has(key):
			groups[key] = []
		groups[key].append(stone)
	var keys := groups.keys()
	keys.sort()
	var out := StreamPeerBuffer.new()
	out.put_u32(keys.size())
	for key: Vector2i in keys:
		out.put_u8(key.x)
		out.put_u8(key.y)
		out.put_u16(groups[key].size())
		for stone: PackedFloat32Array in groups[key]:
			out.put_u16(roundi((stone[0] + CliffShape.HALF) / Rubble.STEP_M))
			out.put_u16(roundi((stone[2] + CliffShape.HALF) / Rubble.STEP_M))
			out.put_u16(roundi((stone[1] + Rubble.DEEP_M) / Rubble.STEP_M))
			out.put_u16(roundi(stone[3] * 1000.0))
			out.put_u8(int(stone[4]))
			out.put_u8(int(stone[5] * 256.0) & 255)
	return out.data_array

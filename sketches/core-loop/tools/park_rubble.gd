extends RefCounted

# Lays the stones that fell from a park's steep walls: few big ones against the
# foot, many small ones further out, in heaps with bare floor between them. Stones
# over SOLID_M stay within the foot itself, where the wall already stops a ball,
# and clear of every line the map is built around. Out on the floor and on the cones
# below the notches (src/world/park/park_spill.gd) such blocks are sunk until no more
# than SHOWS_M of them is left to see. Smaller ones may lie anywhere.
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
const SHORES_EVERY_M := 46.0
const SHELF_M := 6.0
const SHELF_LONG_M := 7.6
const POST_OUT_M := 0.6
const POSTS_M := [-1.9, 0.2, 1.8]

var _shape: CliffShape
var _skip: PackedByteArray
var _lines := {}
# How far each kind of block stands out of the floor, for every metre of its length.
var _rise := PackedFloat32Array()
# The feet of the walls that have a shored slab.
var _shores: Array[Vector2] = []
var _is_mine := false
var _rng := RandomNumberGenerator.new()


func _init(ground: CliffShape.Ground, skip: PackedByteArray, map_id: String) -> void:
	var salt := map_id.hash() & 0xffff
	_is_mine = CliffShape.rock_of(map_id) == "bench"
	for kind in 4:
		_rise.append(Rubble.rise_of(map_id, Rubble.BLOCKS + kind))
	_shape = CliffShape.new(ground, CliffShape.ROCKS.sandstone, salt)
	_skip = skip
	_rng.seed = salt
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
func lay(spill_rows: Array) -> Array[PackedFloat32Array]:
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
			if _is_mine and top >= 9.0 and _rng.randf() < 0.2:
				_shore(out, Vector2(x, z), up)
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
	return out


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


# Now and then a slab that hangs out of a wall, and the posts somebody put under it.
# It starts above every ball, and the posts stand where the wall stops one.
func _shore(out: Array[PackedFloat32Array], foot: Vector2, up: Vector2) -> void:
	var along := up.orthogonal()
	_shape.stand_at(foot.x, foot.y)
	var floor_y := _shape.floor_y
	var shelf := foot - up * 0.1
	for side: float in [-3.5, 0.0, 3.5]:
		var post := foot - up * POST_OUT_M + along * side
		var behind := post + up * (POST_OUT_M + 1.8)
		_shape.stand_at(post.x, post.y)
		if _on_line(post.x, post.y) or absf(_shape.h - floor_y) > 0.25 or not _is_wall(behind.x, behind.y):
			return
	for side: float in POSTS_M:
		var near := foot + up * 0.06 + along * side
		if not _is_wall(near.x, near.y):
			return
	for old: Vector2 in _shores:
		if old.distance_to(foot) < SHORES_EVERY_M:
			return
	_shores.append(foot)
	var turn := fposmod(atan2(up.x, up.y) / TAU, 1.0)
	out.append(PackedFloat32Array([shelf.x, floor_y + SHELF_M, shelf.y, SHELF_LONG_M, Rubble.SHELF, turn]))
	for side: float in POSTS_M:
		var post := foot - up * POST_OUT_M + along * side
		out.append(PackedFloat32Array([post.x, floor_y - 0.05, post.y, SHELF_M - SHELF_LONG_M * 0.09, Rubble.POST, turn]))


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

extends RefCounted

# Lays the stones that fell from a park's steep walls: few big ones against the
# foot, many small ones further out, in heaps with bare floor between them. Stones
# over SOLID_M stay within the foot itself, where the wall already stops a ball,
# and clear of every line the map is built around. Smaller ones may lie anywhere.
# src/world/park/rubble.gd reads what pack() writes.

const CliffShape := preload("res://src/world/park/cliff_shape.gd")
const Rubble := preload("res://src/world/park/rubble.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const SOLID_M := 0.35
const FOOT_M := 0.7
const LINE_CLEAR_M := 5.0
const LEAST_WALL_M := 3.0

var _shape: CliffShape
var _skip: PackedByteArray
var _lines := {}
var _rng := RandomNumberGenerator.new()


func _init(ground: CliffShape.Ground, skip: PackedByteArray, graph_path: String, salt: int) -> void:
	_shape = CliffShape.new(ground, CliffShape.ROCKS.sandstone, salt)
	_skip = skip
	_rng.seed = salt
	var graph = ParkGraph.read(graph_path)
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


# Every stone as [x, y, z, size in metres].
func lay() -> Array[Vector4]:
	var out: Array[Vector4] = []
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
			for n in _count(0.34 * much):
				_drop(out, x, z, up, lerpf(0.75, 2.5, pow(_rng.randf(), 2.2)))
			for n in _count(1.5 * much):
				_drop(out, x, z, up, lerpf(SOLID_M, 0.8, _rng.randf()))
			for n in _count(0.35 + 6.5 * much):
				_drop(out, x, z, up, lerpf(0.07, SOLID_M - 0.01, pow(_rng.randf(), 1.7)))
	return out


func _count(mean: float) -> int:
	return int(mean) + (1 if _rng.randf() < fposmod(mean, 1.0) else 0)


func _drop(out: Array[Vector4], x: float, z: float, up: Vector2, size: float) -> void:
	var away := 0.0
	if size >= SOLID_M:
		away = FOOT_M - size * 0.5 - _rng.randf() * 0.8
	else:
		away = minf(-log(maxf(_rng.randf(), 0.001)) * 2.6, 13.0) * lerpf(1.3, 0.7, size / SOLID_M)
	var along := (_rng.randf() - 0.5) * 2.4
	var px := x - up.x * away - up.y * along
	var pz := z - up.y * away + up.x * along
	if size >= SOLID_M and _on_line(px, pz):
		return
	var cell := int((pz + CliffShape.HALF) / CliffShape.STEP) * (CliffShape.SIDE - 1) + int((px + CliffShape.HALF) / CliffShape.STEP)
	if cell < 0 or cell >= _skip.size() or _skip[cell] != 0:
		return
	_shape.stand_at(px, pz)
	if size < SOLID_M and _shape.steepness > 1.45:
		return
	# Sunk in by a fifth, more on a slope, where the upper side meets the ground first.
	out.append(Vector4(px, _shape.h + size * 0.16, pz, size))


static func pack(stones: Array[Vector4]) -> PackedByteArray:
	var groups := {}
	for stone in stones:
		var key := Rubble.chunk_of(stone.x, stone.z)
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
		for stone: Vector4 in groups[key]:
			out.put_u16(roundi((stone.x + CliffShape.HALF) / Rubble.STEP_M))
			out.put_u16(roundi((stone.z + CliffShape.HALF) / Rubble.STEP_M))
			out.put_u16(roundi((stone.y + Rubble.DEEP_M) / Rubble.STEP_M))
			out.put_u16(roundi(stone.w * 1000.0))
	return out.data_array

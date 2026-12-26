extends RefCounted
## Reads the ground round a lake: where it comes up through the water, for still_lake_edge.gdshader, and a coarse copy
## of the banks for the mirror. It also says where the water is drawn to end. Safe on a worker.

# The ground's own grid, and how many metres up the bank the strip runs at least.
const CELL := 2.0
const LAST_M := 2.8
# The wet ground has bays like the water's own, or it would end in a ruler's line along a gentle bank. The most metres it
# runs on past that, and the most it climbs on the way.
const WASH_M := 4.6
const WASH_RISE := 0.35
# From this climb on a bank is a wall, and the wet ground does not run on.
const WALL := 1.0
# The strip begins out in the water where the bed is this deep, no nearer and no farther than so many metres. There the film
# of water and the soaked bank pass into each other. The mark counts up to 0 from FOOT_MARK on the way in.
const FOOT_DEEP := 0.09
const FOOT_M := Vector2(0.2, 1.4)
const FOOT_MARK := -0.2
# The banks' grid and how far they reach past the lake.
const BANK_CELL := 5.0
const BANK_REACH := 200.0
# The drawn water has no corner tighter than this.
const ROUND_M := 9.0
# Bed this far under the surface may be drawn as a wet bar, and from the second number on it is always under water, so no
# hollow lies bare beside the lake.
const BAR_DEEP := Vector2(0.11, 0.16)


static func read(height: Callable, box: Rect2, level: float, out: Dictionary) -> void:
	var over := _ground_over(height, box, level)
	var real := _from_waterline(over, _grid(box))
	trace(box, level, over, real, out)
	out["shore"] = shore_map(over, real, _grid(box), box.position)
	out["banks"] = _banks(height, box.grow(BANK_REACH))


static func _banks(height: Callable, box: Rect2) -> PackedVector3Array:
	var wide := int(box.size.x / BANK_CELL) + 1
	var deep := int(box.size.y / BANK_CELL) + 1
	var at := func(i: int, j: int) -> Vector3:
		var flat := box.position + Vector2(i, j) * BANK_CELL
		# Never lower than the real ground beside it, or the mirror would look out below the shore.
		var top := float(height.call(flat))
		for step: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			top = maxf(top, float(height.call(flat + step * BANK_CELL)))
		return Vector3(flat.x, top, flat.y)
	var points := PackedVector3Array()
	for j in deep:
		for i in wide:
			points.append(at.call(i, j))
	var out := PackedVector3Array()
	for j in deep - 1:
		for i in wide - 1:
			var k := j * wide + i
			for n: int in [k, k + 1, k + wide, k + 1, k + wide + 1, k + wide]:
				out.append(points[n])
	return out


## Cuts the wet ground out of the ground's own triangles and leaves in `out` the strip's `verts` and `marks`, three to a
## triangle. It lies on the ground everywhere and has no seam where the bank bends. A mark says how many metres up the bank
## a place lies, and how far the wet ground runs on there.
static func trace(box: Rect2, level: float, over: PackedFloat32Array, real: PackedFloat32Array, out: Dictionary) -> void:
	var grid := _grid(box)
	var most := LAST_M + WASH_M
	var verts := PackedVector3Array()
	var marks := PackedVector2Array()
	for j in grid.y - 1:
		for i in grid.x - 1:
			var k := j * grid.x + i
			for three: Array in [[k, k + 1, k + grid.x], [k + 1, k + grid.x + 1, k + grid.x]]:
				if three.all(func(n: int) -> bool: return real[n] > most):
					continue
				var ground := three.map(func(n: int) -> Array: return _shore_point(n, grid, box.position, over, real))
				var bank := _cut(_cut(ground, func(p: Array) -> float: return p[1]), func(p: Array) -> float: return LAST_M + p[2] - p[1])
				var bed := _cut(_cut(ground, func(p: Array) -> float: return -p[1]), func(p: Array) -> float: return p[1] + p[3])
				for part: Array in [bank, bed]:
					for n in range(1, part.size() - 1):
						for p: Array in [part[0], part[n], part[n + 1]]:
							verts.append(Vector3(p[0].x, level + maxf(p[0].y, 0.0) + 0.02, p[0].z))
							marks.append(Vector2(p[1] if part == bank else -FOOT_MARK * p[1] / p[3], p[2]))
	out["verts"] = verts
	out["marks"] = marks


# A point of the ground's grid: where it is above the water's level, how many metres up the bank (below 0 in the water), how
# far the wet ground runs on, and how far out in the water the strip begins.
static func _shore_point(k: int, grid: Vector2i, corner: Vector2, over: PackedFloat32Array, real: PackedFloat32Array) -> Array:
	var flat := corner + Vector2(_cell(k, grid)) * CELL
	# What the bank climbs from the waterline to here.
	var steep := maxf(absf(over[k]) / maxf(real[k], 0.01), 0.01)
	var dry := over[k] >= 0.0
	return [Vector3(flat.x, over[k], flat.y), real[k] if dry else -real[k],
		minf(maxf(WASH_M - 1.2 * _bay(flat), 0.0), WASH_RISE / steep * (1.0 - smoothstep(0.5, WALL, steep))) if dry else 0.0,
		clampf(FOOT_DEEP / steep, FOOT_M.x, FOOT_M.y)]


# What is left of a flat shape where `side` is 0 or more.
static func _cut(shape: Array, side: Callable) -> Array:
	var out := []
	for n in shape.size():
		var a: Array = shape[n]
		var b: Array = shape[posmod(n + 1, shape.size())]
		var at: float = side.call(a)
		var to: float = side.call(b)
		if at >= 0.0:
			out.append(a)
		if (at > 0.0 and to < 0.0) or (at < 0.0 and to > 0.0):
			out.append(range(a.size()).map(func(m: int) -> Variant: return lerp(a[m], b[m], at / (at - to))))
	return out


static func _grid(box: Rect2) -> Vector2i:
	return Vector2i(int(box.size.x / CELL) + 1, int(box.size.y / CELL) + 1)


static func _cell(k: int, grid: Vector2i) -> Vector2i:
	return Vector2i(posmod(k, grid.x), floori(float(k) / grid.x))


static func _ground_over(height: Callable, box: Rect2, level: float) -> PackedFloat32Array:
	var grid := _grid(box)
	var over := PackedFloat32Array()
	over.resize(grid.x * grid.y)
	for k in over.size():
		over[k] = float(height.call(box.position + Vector2(_cell(k, grid)) * CELL)) - level
	return over


## What a shader needs to look a place up in the shore map: its corner, and one over its size.
static func shore_place(box: Rect2) -> Vector4:
	var size := Vector2(_grid(box)) * CELL
	return Vector4(box.position.x - CELL * 0.5, box.position.y - CELL * 0.5, 1.0 / size.x, 1.0 / size.y)


## For every point of the ground's grid how many metres it lies inside the drawn edge of the water, below 0 outside. That
## edge bends into the shallows and never leaves the real water. `over` is the ground above the surface and `real` how far
## each point lies from where the two meet.
static func shore_map(over: PackedFloat32Array, real: PackedFloat32Array, grid: Vector2i, corner: Vector2) -> Image:
	# What a disc of ROUND_M reaches that stays in the water: that rounds the corners.
	var gap := PackedFloat32Array()
	gap.resize(real.size())
	for k in real.size():
		gap[k] = maxf(ROUND_M - real[k], 0.0) if over[k] < 0.0 and real[k] > ROUND_M - CELL else INF
	_spread(gap, grid)
	var out := PackedFloat32Array()
	out.resize(real.size())
	for k in real.size():
		if over[k] >= 0.0:
			out[k] = -real[k]
			continue
		var at := corner + Vector2(_cell(k, grid)) * CELL
		var inside := real[k] if real[k] >= ROUND_M else maxf(ROUND_M - gap[k], -ROUND_M)
		out[k] = lerpf(minf(inside, real[k]) - _bay(at), real[k], smoothstep(BAR_DEEP.x, BAR_DEEP.y, -over[k]))
	return Image.create_from_data(grid.x, grid.y, false, Image.FORMAT_RF, out.to_byte_array())


# How many metres the drawn edge stays back here, from 0 to about 5.
static func _bay(at: Vector2) -> float:
	var swing := sin(at.x * 0.115 + 1.9 * sin(at.y * 0.047)) + sin(at.y * 0.137 + 1.6 * sin(at.x * 0.053) + 2.0) \
			+ 0.6 * sin(at.x * 0.31 - at.y * 0.27 + 0.7)
	return maxf(2.3 + 1.1 * swing, 0.0)


# Metres to the waterline, on both sides of it.
static func _from_waterline(over: PackedFloat32Array, grid: Vector2i) -> PackedFloat32Array:
	var far := PackedFloat32Array()
	far.resize(over.size())
	far.fill(INF)
	for k in over.size():
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var to := _cell(k, grid) + step
			if to.x < 0 or to.y < 0 or to.x >= grid.x or to.y >= grid.y:
				continue
			var there := over[to.y * grid.x + to.x]
			if (there < 0.0) != (over[k] < 0.0):
				far[k] = minf(far[k], CELL * over[k] / (over[k] - there))
	_spread(far, grid)
	return far


# Carries distances on from where they are known, once down the grid and once back up.
static func _spread(far: PackedFloat32Array, grid: Vector2i) -> void:
	for back in [false, true]:
		for n in far.size():
			var k := far.size() - 1 - n if back else n
			var way := -1 if back else 1
			for step: Vector2i in [Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]:
				var to := _cell(k, grid) + step * way
				if to.x >= 0 and to.y >= 0 and to.x < grid.x and to.y < grid.y:
					far[k] = minf(far[k], far[to.y * grid.x + to.x] + CELL * Vector2(step).length())

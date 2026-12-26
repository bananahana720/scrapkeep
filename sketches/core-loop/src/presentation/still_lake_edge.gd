extends RefCounted
## Reads the ground round a lake: where it comes up through the water, for still_lake_edge.gdshader, and a coarse copy
## of the banks for the mirror. It also says where the water is drawn to end. Safe on a worker.

# The ground's own grid, and how many metres up the bank each row of the strip lies.
const CELL := 2.0
const ROWS: Array[float] = [-0.2, 0.0, 0.15, 0.6, 1.5, 2.8]
const SPAN := 1.5
# The wet ground has bays like the water's own, or it would end in a ruler's line along a gentle bank. The most metres it
# runs on past the rows above, the most it climbs on the way, and how much of that each row takes.
const WASH_M := 4.6
const WASH_RISE := 0.35
# The first row lies out in the water until the bed is this deep, no farther than so many metres. There the film of water and
# the soaked bank pass into each other.
const FOOT_DEEP := 0.09
const FOOT_M := 1.4
const WASH_ROWS: Array[float] = [0.0, 0.0, 0.0, 0.25, 0.6, 1.0]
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
	trace(height, box, level, over, real, out)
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


## Follows the water's edge triangle by triangle of the ground's grid and leaves in `out` the strip's `verts` and `marks`,
## three to a triangle. A mark says how many metres up the bank it lies, and how far the wet ground runs on there.
static func trace(height: Callable, box: Rect2, level: float, over: PackedFloat32Array, real: PackedFloat32Array, out: Dictionary) -> void:
	var wide := _grid(box).x
	var deep := _grid(box).y
	var verts := PackedVector3Array()
	var marks := PackedVector2Array()
	for j in deep - 1:
		for i in wide - 1:
			for three: Array in [[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)], [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]]:
				var ends := []
				for n in 3:
					var a: Vector2i = (three[n] as Vector2i) + Vector2i(i, j)
					var b: Vector2i = (three[posmod(n + 1, 3)] as Vector2i) + Vector2i(i, j)
					var ya := over[a.y * wide + a.x]
					var yb := over[b.y * wide + b.x]
					if (ya < 0.0) != (yb < 0.0):
						ends.append(_up_the_bank(height, box, box.position + Vector2(a).lerp(Vector2(b), ya / (ya - yb)) * CELL, level, real))
				if ends.size() != 2:
					continue
				for r in ROWS.size() - 1:
					for corner: Array in [[0, r], [1, r], [1, r + 1], [0, r], [1, r + 1], [0, r + 1]]:
						verts.append(ends[corner[0]]["at"][corner[1]])
						marks.append(Vector2(_row_m(corner[1], ends[corner[0]]["wash"]), ends[corner[0]]["wash"]))
	out["verts"] = verts
	out["marks"] = marks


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


static func _row_m(row: int, wash: float) -> float:
	return ROWS[row] + wash * WASH_ROWS[row]


static func _up_the_bank(height: Callable, box: Rect2, at: Vector2, level: float, real: PackedFloat32Array) -> Dictionary:
	var climb := Vector2(
		float(height.call(at + Vector2(SPAN, 0.0))) - float(height.call(at - Vector2(SPAN, 0.0))),
		float(height.call(at + Vector2(0.0, SPAN))) - float(height.call(at - Vector2(0.0, SPAN)))) / (2.0 * SPAN)
	var way := climb.normalized() / sqrt(1.0 + climb.length_squared())
	var wash := _wash(box, at, way, climb.length(), real)
	return {"wash": wash, "at": range(ROWS.size()).map(func(row: int) -> Vector3:
		var to := at + way * (_row_m(row, wash) if row > 0 else -clampf(FOOT_DEEP / maxf(climb.length(), 0.01), -ROWS[0], FOOT_M))
		return Vector3(to.x, maxf(float(height.call(to)), level) + 0.02, to.y))}


# The water washes far up a gentle bank and hardly up a steep one, and least where its own edge stays back. Round a corner
# of the land the ways up the bank meet, so there it stops before they cross.
static func _wash(box: Rect2, at: Vector2, way: Vector2, steep: float, real: PackedFloat32Array) -> float:
	var wash := minf(maxf(WASH_M - 1.2 * _bay(at), 0.0), WASH_RISE / maxf(steep, 0.01))
	var grid := _grid(box)
	var end := Vector2i(((at + way * (ROWS[-1] + wash) - box.position) / CELL).round()).clamp(Vector2i.ZERO, grid - Vector2i.ONE)
	return minf(wash, maxf(real[end.y * grid.x + end.x] * 1.2 + CELL * 0.5 - ROWS[-1], 0.0))

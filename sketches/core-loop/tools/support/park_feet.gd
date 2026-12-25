extends RefCounted

# Rounds the foot of a steep slope. A flat floor that meets a slope in a sharp line takes speed from the ball, so where
# the ground lies as a corner a round of radius ROUND_M is filled in. It only ever fills, and only where the ball can
# roll: from a floor up to a slope of STEEP_DEG to WALL_DEG. A wall, a gully, a hole and the ground under and around
# everything that stands in the park stay as they are.

const HALF := 800.0
const STEP := 2.0
const SIDE := 801
const CELLS := 800
const ROUND_M := 24.0
const FLOOR_DEG := 12.0
const STEEP_DEG := 30.0
const WALL_DEG := 62.0
# A foot is looked for this many squares around a point.
const NEAR := 4
const LEAST_M := 0.1
# More than this is no foot but a gully.
const MOST_M := 4.4
# Around what stands there: this far nothing changes, and over the next metres the round comes in.
const CLEAR_M := 6.0
const EASE_M := 16.0
# An activity builds its room around its place: half the side of the largest.
const ROOM_M := 16.0
# What only paints or shapes the ground, or names a stretch of it. Everything else in a park file stands somewhere.
const SHAPES := ["spill_rows", "wear_rows", "trace_rows", "district_rows", "routes"]
const LINE_WIDTH_M := 6.0
# A bend down of more than this, and that much more than before, is a new hump.
const HUMP_DEG := 20.0
const HUMP_MORE_DEG := 8.0
const HUMP_TURNS := 12


static func round_off(ground: PackedFloat32Array, holes: PackedByteArray, stands: Array) -> void:
	var feet := _feet(ground)
	var near := _widen(feet, SIDE, NEAR + 1)
	var reach := floori(ROUND_M / STEP)
	var cap := PackedFloat32Array()
	var by := PackedInt32Array()
	for j in range(-reach, reach + 1):
		for i in range(-reach, reach + 1):
			var d2 := STEP * STEP * (i * i + j * j)
			if d2 < ROUND_M * ROUND_M:
				cap.append(sqrt(ROUND_M * ROUND_M - d2) - ROUND_M)
				by.append(j * SIDE + i)
	# A ball of ROUND_M let down on the ground from above: how low its foot comes at each point, and what it leaves open.
	var rest := {}
	var fill := {}
	for k in near:
		if k / SIDE < 2 * reach or k / SIDE >= SIDE - 2 * reach or k % SIDE < 2 * reach or k % SIDE >= SIDE - 2 * reach:
			continue
		var low := INF
		for n in by.size():
			var at: int = k + by[n]
			if not rest.has(at):
				var high := -INF
				for m in by.size():
					high = maxf(high, ground[at + by[m]] + cap[m])
				rest[at] = high
			low = minf(low, rest[at] - cap[n])
		fill[k] = low - ground[k]
	var share := _shares(feet, fill)
	var kept := _kept(holes, stands)
	var raise := {}
	for k in share:
		raise[k] = fill[k] * share[k] * kept[k]
	_lay(ground, raise)


# Raises the ground, and less so wherever that would leave a hump that was not there.
static func _lay(ground: PackedFloat32Array, raise: Dictionary) -> void:
	var was := ground.duplicate()
	for k in raise:
		ground[k] = was[k] + raise[k]
	var look := _widen(raise.keys(), SIDE, 1)
	for turn in HUMP_TURNS:
		var humps := look.keys().filter(func(k):
			var bend := crest(ground, k)
			return bend > HUMP_DEG and bend > crest(was, k) + HUMP_MORE_DEG)
		if humps.is_empty():
			return
		for k in humps:
			raise[k] = raise.get(k, 0.0) * 0.6
			ground[k] = was[k] + raise[k]
		look = _widen(humps, SIDE, 1)


# How sharply the ground bends down at this point, along the grid or across it, in degrees.
static func crest(ground: PackedFloat32Array, k: int) -> float:
	var most := 0.0
	for way in [[1, STEP], [SIDE, STEP], [SIDE + 1, STEP * sqrt(2.0)], [SIDE - 1, STEP * sqrt(2.0)]]:
		most = maxf(most, atan((ground[k] - ground[k - way[0]]) / way[1]) - atan((ground[k + way[0]] - ground[k]) / way[1]))
	return rad_to_deg(most)


# The points at a foot: a floor and a steep slope near, no wall.
static func _feet(ground: PackedFloat32Array) -> Dictionary:
	var floors := PackedInt32Array()
	var steeps := PackedInt32Array()
	var walls := PackedInt32Array()
	var flat := tan(deg_to_rad(FLOOR_DEG))
	var steep := tan(deg_to_rad(STEEP_DEG))
	var wall := tan(deg_to_rad(WALL_DEG))
	for j in range(1, CELLS):
		for i in range(1, CELLS):
			var k := j * SIDE + i
			var rise := Vector2(ground[k + 1] - ground[k - 1], ground[k + SIDE] - ground[k - SIDE]).length() / (2.0 * STEP)
			if rise > wall:
				walls.append(k)
			elif rise > steep:
				steeps.append(k)
			elif rise < flat:
				floors.append(k)
	var by_steep := _widen(steeps, SIDE, NEAR)
	# One square more: the foot point of a wall is itself only half as steep.
	var by_wall := _widen(walls, SIDE, NEAR + 1)
	var by_floor := {}
	for k in floors:
		for j in range(-NEAR, NEAR + 1):
			for i in range(-NEAR, NEAR + 1):
				var at: int = k + j * SIDE + i
				if by_steep.has(at) and not by_wall.has(at):
					by_floor[at] = true
	return by_floor


static func _widen(points, side: int, by: int) -> Dictionary:
	var out := {}
	for k in points:
		for j in range(-by, by + 1):
			for i in range(-by, by + 1):
				out[k + j * side + i] = true
	return out


# How much of the round each point takes, so that it ends softly beside a stretch that takes none.
static func _shares(feet: Dictionary, fill: Dictionary) -> Dictionary:
	var gullies := {}
	for k in fill:
		if fill[k] > MOST_M:
			gullies[k] = true
	gullies = _widen(gullies, SIDE, NEAR)
	var share := {}
	for k in _widen(feet.keys().filter(func(at): return fill.get(at, 0.0) > LEAST_M), SIDE, NEAR):
		if fill.has(k) and not gullies.has(k):
			share[k] = 1.0
	for turn in 2:
		var soft := {}
		for k in share:
			var sum := 0.0
			for j in range(-1, 2):
				for i in range(-1, 2):
					sum += share.get(k + j * SIDE + i, 0.0)
			soft[k] = sum / 9.0
		share = soft
	return share


# 0 where nothing may change, 1 where the round is whole.
static func _kept(holes: PackedByteArray, stands: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SIDE * SIDE)
	out.fill(1.0)
	for spot in stands:
		_keep(out, spot)
	for k in holes.size():
		if holes[k] == 1:
			_keep(out, [Vector2(k % CELLS + 0.5, k / CELLS + 0.5) * STEP - Vector2(HALF, HALF), Vector2(STEP, STEP) * 0.5, 0.0])
	return out


static func _keep(out: PackedFloat32Array, spot: Array) -> void:
	var at: Vector2 = spot[0]
	var half: Vector2 = spot[1]
	var along := Vector2(sin(spot[2]), cos(spot[2]))
	var across := Vector2(along.y, -along.x)
	var far := half.length() + CLEAR_M + EASE_M
	for j in range(maxi(0, ceili((at.y - far + HALF) / STEP)), mini(CELLS, floori((at.y + far + HALF) / STEP)) + 1):
		for i in range(maxi(0, ceili((at.x - far + HALF) / STEP)), mini(CELLS, floori((at.x + far + HALF) / STEP)) + 1):
			var d := Vector2(i, j) * STEP - Vector2(HALF, HALF) - at
			var gap := Vector2(maxf(absf(d.dot(along)) - half.x, 0.0), maxf(absf(d.dot(across)) - half.y, 0.0)).length()
			var k := j * SIDE + i
			out[k] = minf(out[k], smoothstep(CLEAR_M, CLEAR_M + EASE_M, gap))


# Everything in a park file, or in the file of its machines, that has a place: [middle, half its size, its turn].
static func stands_of(data: Dictionary) -> Array:
	var out := []
	for key in data:
		if key == "park_rows":
			for row in data[key]:
				if not String(row["recipe"]).is_empty() or row["hole"]:
					_collect(row, out)
		elif not SHAPES.has(key):
			_collect(data[key], out, ROOM_M if key == "activity_rows" else 0.0)
	return out


static func _collect(what, out: Array, least := 0.0) -> void:
	if what is Array:
		for each in what:
			if each is Dictionary or each is Array:
				_collect(each, out, least)
	if not what is Dictionary:
		return
	var at = what.get("at")
	if at is Array and at.size() in [2, 3] and at.all(func(v): return v is float or v is int):
		var size = what.get("size")
		var half := Vector2(least, least)
		if size is Array and size.size() == 3:
			half = half.max(Vector2(float(size[0]), float(size[2])) * 0.5)
		out.append([Vector2(float(at[0]), float(at[-1])), half, deg_to_rad(float(what.get("yaw_deg", 0.0)))])
	var points = what.get("points")
	if points is Array and not points.is_empty() and points[0] is Array:
		for i in points.size() - 1:
			var a := Vector2(float(points[i][0]), float(points[i][-1]))
			var b := Vector2(float(points[i + 1][0]), float(points[i + 1][-1]))
			out.append([(a + b) * 0.5, Vector2(a.distance_to(b), LINE_WIDTH_M) * 0.5, atan2(b.x - a.x, b.y - a.y)])
	for key in what:
		if what[key] is Dictionary or what[key] is Array:
			_collect(what[key], out, least)

extends RefCounted

# The rock between the roads of a park that lies under ground. It goes into the solid ground of
# tools/park_bake.gd, so machines, nests, shots, routes and the camera all know the same walls.
# Everything inside `box` that no road, room or side room keeps open stands `high_m` over the floor.
# A park's rock_rows are its blocks. Each says:
#   box       [x0, z0, x1, z1], the rock ends in a wall on every side of it
#   high_m    how far the rock stands over the floor
#   ride_m    how high up its walls a ball may ride, 0 or left out where nobody should
#   bed       [[z, y], [z, y]], the height of the floor at both ends of the park
#   roads     {rows: ids of the park rows a road runs along, or points: [[x, z], ..], half_m: to the foot of the wall}
#   rooms     {at, r}
#   sides     {at, r}: a room that gets its own way to the nearest road
#   niches    {points, half_m}: room for a machine that stands in the rock. It is cut last, out of the rock and of any
#             older cliff, with walls so steep that thin rock beside it stays as high as it was

const HALF := 800.0
const STEP := 2.0
const SIDE := 801
const GRID_M := 4.0
# A wall leaves the floor in a curve, so a ball that meets it is turned and not stopped, then it stands.
const CURVE_R_M := 8.0
const CURVE_M := 7.6
const RISE := 3.2
# Over this height the cave's roof hides the wall. From there on it bends upright, a little more with every metre, so the
# rock is far higher than a ball gets without needing a wider foot.
const UPRIGHT_FROM_M := 18.0
const UPRIGHT_BEND := 5.5
# The wall's waviness is gone this deep in the rock, so its top is as high everywhere.
const ROUGH_DEEP := Vector2(9.0, 14.0)
# A wall to ride reaches 45 degrees at RIDE_FOOT_M and goes on so up to the block's `ride_m`.
const RIDE_FOOT_M := 3.0
const RIDE_R_M := RIDE_FOOT_M / (1.0 - 0.70710678)
const RIDE_WIDE_M := RIDE_R_M * 0.70710678
# Rock thinner than twice this falls away, so no ridge stands on a foot too narrow for its height.
const CORE_M := 15.0
const WAY_HALF_M := 11.0
const ROUGH_M := 3.5
# A niche's wall is this much steeper than a wall beside a road.
const NICHE_STEEP := 2.5
const NICHE_FAR_M := 24.0


static func lay(ground: PackedFloat32Array, park: Dictionary) -> void:
	for rock: Dictionary in park.get("rock_rows", []):
		_lay_block(ground, rock, park["park_rows"])


static func _lay_block(ground: PackedFloat32Array, rock: Dictionary, park_rows: Array) -> void:
	var into := deep(rock, park_rows)
	var ride := float(rock.get("ride_m", 0.0))
	var box := Rect2(rock.box[0], rock.box[1], rock.box[2] - rock.box[0], rock.box[3] - rock.box[1])
	var bed: Array = rock.bed
	var rough := FastNoiseLite.new()
	rough.seed = 19
	rough.frequency = 1.0 / 34.0
	rough.fractal_octaves = 2
	var first := Vector2i(((box.position + Vector2.ONE * HALF) / STEP).ceil())
	var last := Vector2i(((box.end + Vector2.ONE * HALF) / STEP).floor())
	var before := ground.duplicate()
	for j in range(maxi(first.y, 0), mini(last.y, SIDE - 1) + 1):
		for i in range(maxi(first.x, 0), mini(last.x, SIDE - 1) + 1):
			var at := Vector2(i, j) * STEP - Vector2.ONE * HALF
			var t := read(into, at)
			if t <= -ROUGH_M:
				continue
			var up := rise(t + rough.get_noise_2dv(at) * ROUGH_M * (1.0 - smoothstep(ROUGH_DEEP.x, ROUGH_DEEP.y, t)), ride)
			if up <= 0.0:
				continue
			var k := j * SIDE + i
			var floor_y := remap(at.y, bed[0][0], bed[1][0], bed[0][1], bed[1][1])
			# The curve starts on the ground that is there and ends level.
			ground[k] = maxf(ground[k], minf(ground[k] + up, floor_y + float(rock.high_m) + rough.get_noise_2dv(at * 1.7) * 3.0))
	for niche: Dictionary in rock.get("niches", []):
		_cut_niche(ground, before, niche, bed, rough)


# Down to the floor that was there before the rock, or to the bed where an older cliff stood.
static func _cut_niche(ground: PackedFloat32Array, before: PackedFloat32Array, niche: Dictionary, bed: Array, rough: FastNoiseLite) -> void:
	var line: Array = niche.points.map(func(p): return Vector2(p[0], p[1]))
	var half := float(niche.half_m)
	var room := Rect2(line[0], Vector2.ZERO)
	for point: Vector2 in line:
		room = room.expand(point)
	room = room.grow(half + NICHE_FAR_M)
	var first := Vector2i(((room.position + Vector2.ONE * HALF) / STEP).ceil()).clampi(0, SIDE - 1)
	var last := Vector2i(((room.end + Vector2.ONE * HALF) / STEP).floor()).clampi(0, SIDE - 1)
	for j in range(first.y, last.y + 1):
		for i in range(first.x, last.x + 1):
			var at := Vector2(i, j) * STEP - Vector2.ONE * HALF
			var out := INF
			for k in line.size() - 1:
				out = minf(out, at.distance_to(Geometry2D.get_closest_point_to_segment(at, line[k], line[k + 1])) - half)
			if out > NICHE_FAR_M:
				continue
			# The waviness only ever makes room.
			var up := rise((out - maxf(rough.get_noise_2dv(at), 0.0) * ROUGH_M) * NICHE_STEEP)
			var k := j * SIDE + i
			ground[k] = minf(ground[k], minf(before[k], remap(at.y, bed[0][0], bed[1][0], bed[0][1], bed[1][1])) + up)


# Height of the wall over its foot, `t` metres into the rock.
static func rise(t: float, ride_m := 0.0) -> float:
	if t <= 0.0:
		return 0.0
	var up := 0.0
	if ride_m < RIDE_FOOT_M:
		var in_curve := minf(t, CURVE_M)
		up = CURVE_R_M - sqrt(CURVE_R_M * CURVE_R_M - in_curve * in_curve) + maxf(t - CURVE_M, 0.0) * RISE
	else:
		var foot := minf(t, RIDE_WIDE_M)
		var slope := ride_m - RIDE_FOOT_M
		up = RIDE_R_M - sqrt(RIDE_R_M * RIDE_R_M - foot * foot) + clampf(t - RIDE_WIDE_M, 0.0, slope) \
				+ maxf(t - RIDE_WIDE_M - slope, 0.0) * RISE
	var over := maxf(up - UPRIGHT_FROM_M, 0.0) / RISE
	return up + UPRIGHT_BEND * over * over * 0.5


# How deep in the rock every place is, in metres, below zero in the open. {cells, wide, from}
static func deep(rock: Dictionary, park_rows: Array) -> Dictionary:
	var places := {}
	for row: Dictionary in park_rows:
		places[row["id"]] = Vector2(row["at"][0], row["at"][1])
	var ways: Array = []
	for road: Dictionary in rock.roads:
		var points: Array = road.points.map(func(p): return Vector2(p[0], p[1])) if road.has("points") \
				else road.rows.map(func(id): return places[id])
		for i in points.size() - 1:
			ways.append([points[i], points[i + 1], float(road.half_m)])
	var roads := ways.duplicate()
	for room: Dictionary in rock.get("rooms", []):
		var at := Vector2(room.at[0], room.at[1])
		ways.append([at, at, float(room.r)])
	for room: Dictionary in rock.get("sides", []):
		var at := Vector2(room.at[0], room.at[1])
		var best := Vector2.INF
		for road: Array in roads:
			var near := Geometry2D.get_closest_point_to_segment(at, road[0], road[1])
			if near.distance_to(at) < best.distance_to(at):
				best = near
		ways.append([at, at, float(room.r)])
		ways.append([at, best, minf(WAY_HALF_M, float(room.r))])
	var core_m := CORE_M + maxf(float(rock.get("ride_m", 0.0)) - RIDE_FOOT_M, 0.0)
	var from := Vector2(rock.box[0], rock.box[1])
	var size := Vector2(rock.box[2], rock.box[3]) - from
	var wide := int(size.x / GRID_M) + 2
	var tall := int(size.y / GRID_M) + 2
	var cells := PackedFloat32Array()
	cells.resize(wide * tall)
	var core := PackedFloat32Array()
	core.resize(wide * tall)
	for j in tall:
		for i in wide:
			var at := from + Vector2(i, j) * GRID_M
			# The sides of the box are open, so the rock ends there in a wall.
			var t := minf(minf(at.x - from.x, from.x + size.x - at.x), minf(at.y - from.y, from.y + size.y - at.y))
			for way: Array in ways:
				t = minf(t, at.distance_to(Geometry2D.get_closest_point_to_segment(at, way[0], way[1])) - way[2])
			cells[j * wide + i] = t
			core[j * wide + i] = 0.0 if t >= core_m else 1e6
	spread(core, wide, tall, GRID_M)
	for k in cells.size():
		if cells[k] > 0.0 and cells[k] < core_m:
			cells[k] = minf(cells[k], core_m - core[k])
	return {"cells": cells, "wide": wide, "tall": tall, "from": from}


static func read(into: Dictionary, at: Vector2) -> float:
	var p: Vector2 = (at - into.from) / GRID_M
	var u := clampf(p.x, 0.0, into.wide - 1.001)
	var v := clampf(p.y, 0.0, into.tall - 1.001)
	var i := int(v) * int(into.wide) + int(u)
	var cells: PackedFloat32Array = into.cells
	return lerpf(lerpf(cells[i], cells[i + 1], u - int(u)), lerpf(cells[i + into.wide], cells[i + into.wide + 1], u - int(u)), v - int(v))


# Fills `field` with the way to its nearest zero, along the grid and its diagonals.
static func spread(field: PackedFloat32Array, wide: int, tall: int, step: float) -> void:
	var diagonal := step * 1.4142
	for y in tall:
		for x in wide:
			var i := y * wide + x
			var best := field[i]
			if x > 0: best = minf(best, field[i - 1] + step)
			if y > 0: best = minf(best, field[i - wide] + step)
			if x > 0 and y > 0: best = minf(best, field[i - wide - 1] + diagonal)
			if x < wide - 1 and y > 0: best = minf(best, field[i - wide + 1] + diagonal)
			field[i] = best
	for y in range(tall - 1, -1, -1):
		for x in range(wide - 1, -1, -1):
			var i := y * wide + x
			var best := field[i]
			if x < wide - 1: best = minf(best, field[i + 1] + step)
			if y < tall - 1: best = minf(best, field[i + wide] + step)
			if x < wide - 1 and y < tall - 1: best = minf(best, field[i + wide + 1] + diagonal)
			if x > 0 and y < tall - 1: best = minf(best, field[i + wide - 1] + diagonal)
			field[i] = best

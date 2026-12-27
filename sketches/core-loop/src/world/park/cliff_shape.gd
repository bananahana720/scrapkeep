extends RefCounted

# Where the drawn rock of a park's steep walls lies. The solid ground is a plain
# ramp of the height map. Here it is cut into beds, and each bed into blocks along
# upright joints. Every block has one flat face, so the ramp turns into ledges,
# columns, slots and overhangs. `reach` keeps the face near the solid ground:
# TIGHT_M where a ball can be, up to the rock's own reach_m higher up.

const RockBeds := preload("res://src/core/rock_beds.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const GroundSquares := preload("res://src/world/park/ground_squares.gd")
const HALF := 800.0
const STEP := 2.0
const SIDE := 801
const TIGHT_M := 0.2
const TIGHT_TOP_M := 5.0
const LOOSE_TOP_M := 7.5
# The camera keeps clear of the solid ground and knows nothing of the drawn rock. So the rock goes
# in behind the solid as far as it likes, and does not stand out before it.
const OUT_M := 0.05
# Across a wall that is nearly upright, that little out would be metres up, and a block would stand over its rim.
const UP_M := 0.1
const INWARD_M := 1.7
const TIGHT_INWARD_M := 0.1
const STEEP := 1.19
const ON_WALL := 4
# A bank lower than this is ground, not a wall.
const LEAST_WALL_M := 3.5
const SINK_M := 0.12
const CALM_SINK_M := 0.1
# From this many on the ground itself is left out, see mask().
const BARE := 220

# The beds are those of src/core/rock_beds.gd. Between the softest and the hardest rock run how far a
# bed stands out (stand_m) and how far apart its upright joints are (joints_m). A bed takes over the
# joints of the bed below as often as `through` says: always gives columns from foot to rim.
# step_m is how far neighbours stand apart, round_m how worn the edges are, ledge how much of that
# wear shows between beds, break_m how deep the broken corners go.
# With a column_m all beds share one set of joints, and every column breaks into pieces of about that
# height at levels of its own. round_out_m makes the columns bulge between their joints, and `plane` says
# how much of a piece's face is one flat plane and how much follows the wall. shift_m is how far the
# beds of two columns may lie apart in height, such beds run into each other without a ledge.
# `merge` is how often a joint block grows together with its neighbour, `whole` how many beds have hardly any
# joints. cleft_m is how far apart the long clefts are that cut through many beds and part the wall into panels,
# half of them calm and smooth, the others broken. scar_m is how deep the wall lies back where a whole arched panel came off and left smooth, pale rock.
const ROCKS := {
	"sandstone": {
		"stand_m": [-1.0, 0.65], "joints_m": [2.2, 7.4], "through": 0.55, "step_m": 2.6, "merge": 0.5, "whole": 0.2, "scar_m": 1.5, "cleft_m": 17.0,
		"break_m": 1.7, "ledge": 1.0,
		"reach_m": 3.0, "round_m": 0.45, "missing": 0.16, "missing_m": 1.7, "slot": 0.30, "swell_m": 2.3, "chip_m": 0.24,
	},
	# Mine benches: broken small, with much of the face already gone.
	"bench": {
		"stand_m": [-0.8, 0.45], "joints_m": [1.5, 4.2], "through": 0.3, "step_m": 3.0,
		"break_m": 2.2, "ledge": 0.8,
		"reach_m": 3.0, "round_m": 0.65, "missing": 0.30, "missing_m": 1.9, "slot": 0.22, "swell_m": 1.8, "chip_m": 0.32,
	},
	# Basalt: upright columns of about 2 m, broken off at uneven heights.
	"basalt": {
		"stand_m": [-0.15, 0.15], "joints_m": [2.1, 2.1], "through": 1.0, "step_m": 3.4,
		"break_m": 0.5, "ledge": 0.0, "column_m": 9.0, "round_out_m": 0.35, "plane": 0.8,
		"reach_m": 3.0, "round_m": 0.12, "missing": 0.30, "missing_m": 2.2, "slot": 0.05, "swell_m": 1.6, "chip_m": 0.05,
	},
	# Granite: tall columns between upright joints, hardly a level ledge. Only for the steps on top of a deck, the
	# decks themselves are carved by tools/park_crags.py.
	"granite": {
		"stand_m": [-0.45, 0.3], "joints_m": [4.4, 4.4], "through": 1.0, "step_m": 3.0,
		"break_m": 1.2, "ledge": 0.0, "column_m": 15.0, "round_out_m": 0.7, "plane": 0.7, "shift_m": 1.5,
		"reach_m": 3.0, "round_m": 0.55, "missing": 0.2, "missing_m": 1.6, "slot": 0.4, "swell_m": 1.1, "chip_m": 0.14,
	},
}


static func rock_of(map_id: String) -> String:
	return ParkDefs.ROCK_OF.get(map_id, "sandstone")


# The same rock for a mesh with points this far apart. Columns thinner than that come out as
# spikes, so whole bundles of them stand for one.
static func coarse(kind: Dictionary, apart_m: float) -> Dictionary:
	if not kind.has("column_m"):
		return kind
	var out := kind.duplicate()
	out.joints_m = kind.joints_m.map(func(wide: float) -> float: return maxf(wide, apart_m * 2.6))
	return out


# The height map and what follows from it for every point of its grid. Shared by all tiles, never written after make().
class Ground extends RefCounted:
	var heights := PackedFloat32Array()
	# What each square is (ground_squares.gd), or empty: then all are split from b to c.
	var squares := PackedByteArray()
	var gx := PackedFloat32Array()
	var gz := PackedFloat32Array()
	var foot := PackedFloat32Array()
	var hem := PackedByteArray()
	# 1 where something is built onto the wall. The rock stays flat behind it.
	var calm := PackedFloat32Array()

	static func make(from: PackedFloat32Array, skip: PackedByteArray, squares := PackedByteArray()) -> Ground:
		var g := Ground.new()
		g.heights = from
		g.squares = squares
		var n := SIDE * SIDE
		var steep := PackedByteArray()
		steep.resize(n)
		g.gx.resize(n)
		g.gz.resize(n)
		g.calm.resize(n)
		for j in SIDE:
			for i in SIDE:
				var k := j * SIDE + i
				var a := from[k - (1 if i > 0 else 0)]
				var b := from[k + (1 if i < SIDE - 1 else 0)]
				var c := from[k - (SIDE if j > 0 else 0)]
				var d := from[k + (SIDE if j < SIDE - 1 else 0)]
				g.gx[k] = (b - a) / (2.0 * STEP)
				g.gz[k] = (d - c) / (2.0 * STEP)
		var cells := SIDE - 1
		for j in cells:
			for i in cells:
				var k := j * SIDE + i
				if skip[j * cells + i] != 0:
					continue
				var h := from[k]
				var dx := maxf(absf(from[k + 1] - h), absf(from[k + SIDE + 1] - from[k + SIDE])) / STEP
				var dz := maxf(absf(from[k + SIDE] - h), absf(from[k + SIDE + 1] - from[k + 1])) / STEP
				if dx * dx + dz * dz > STEEP * STEEP:
					steep[k] = 1
					steep[k + 1] = 1
					steep[k + SIDE] = 1
					steep[k + SIDE + 1] = 1
		for turn in 2:
			g.gx = soften(g.gx)
			g.gz = soften(g.gz)
		g._find_foot(steep)
		g._drop_banks(steep)
		var left_out := func(i: int, j: int) -> bool:
			return skip[j * cells + i] != 0 and skip[(j - 1) * cells + i - 1] != 0
		# On a wall ON_WALL, past its rim one less with every point, at its foot 1 at once.
		g.hem.resize(n)
		for k in n:
			g.hem[k] = ON_WALL * steep[k]
		for ring in range(ON_WALL - 1, 0, -1):
			var found := PackedInt32Array()
			for j in range(1, SIDE - 1):
				for i in range(1, SIDE - 1):
					var k := j * SIDE + i
					if g.hem[k] != 0 or left_out.call(i, j):
						continue
					for near: int in [k - 1, k + 1, k - SIDE, k + SIDE, k - SIDE - 1, k - SIDE + 1, k + SIDE - 1, k + SIDE + 1]:
						if g.hem[near] != ring + 1:
							continue
						var rim := from[k] > g.foot[near] + 3.0
						if rim or steep[near] == 1:
							found.append(k)
							found.append(ring if rim else 1)
							if rim:
								g.foot[k] = g.foot[near]
								break
			for at in range(0, found.size(), 2):
				g.hem[found[at]] = maxi(g.hem[found[at]], found[at + 1])
		# Where a wall runs out sideways, the ground beside it is neither rim nor foot.
		var beside := PackedInt32Array()
		for j in range(1, SIDE - 1):
			for i in range(1, SIDE - 1):
				var k := j * SIDE + i
				if g.hem[k] == 0 and not left_out.call(i, j) and maxi(maxi(maxi(g.hem[k - 1], g.hem[k + 1]), maxi(g.hem[k - SIDE], g.hem[k + SIDE])),
						maxi(maxi(g.hem[k - SIDE - 1], g.hem[k - SIDE + 1]), maxi(g.hem[k + SIDE - 1], g.hem[k + SIDE + 1]))) >= ON_WALL - 1:
					beside.append(k)
		for k in beside:
			g.hem[k] = 1
		return g

	# Marks a box of size.x by size.z around `at`, turned like the park's row.
	func keep_calm(at: Vector2, size: Vector2, yaw_deg: float) -> void:
		var half := size * 0.5 + Vector2.ONE * STEP
		var reach := half.length()
		for j in range(maxi(0, int((at.y - reach + HALF) / STEP)), mini(SIDE, int((at.y + reach + HALF) / STEP) + 2)):
			for i in range(maxi(0, int((at.x - reach + HALF) / STEP)), mini(SIDE, int((at.x + reach + HALF) / STEP) + 2)):
				var off := (Vector2(i, j) * STEP - Vector2.ONE * HALF - at).rotated(deg_to_rad(yaw_deg))
				if absf(off.x) <= half.x and absf(off.y) <= half.y:
					calm[j * SIDE + i] = 1.0

	# One byte per point. Over BARE, blended between the points, the ground is left out:
	# on a wall and one point past its rim, but not on the floor before it.
	func mask() -> PackedByteArray:
		var out := PackedByteArray()
		out.resize(hem.size())
		for k in hem.size():
			out[k] = 250 if hem[k] == ON_WALL else 245 if hem[k] == ON_WALL - 1 else 0
		return out

	static func soften(from: PackedFloat32Array) -> PackedFloat32Array:
		var out := from.duplicate()
		for j in range(1, SIDE - 1):
			for i in range(1, SIDE - 1):
				var k := j * SIDE + i
				out[k] = (from[k] * 4.0 + (from[k - 1] + from[k + 1] + from[k - SIDE] + from[k + SIDE]) * 2.0
					+ from[k - SIDE - 1] + from[k - SIDE + 1] + from[k + SIDE - 1] + from[k + SIDE + 1]) / 16.0
		return out

	# Takes out every steep point with no wall of LEAST_WALL_M around it.
	func _drop_banks(steep: PackedByteArray) -> void:
		var high := PackedFloat32Array()
		high.resize(steep.size())
		for k in steep.size():
			high[k] = heights[k] - foot[k] if steep[k] == 1 else 0.0
		for turn in 2:
			var from := high.duplicate()
			for j in range(1, SIDE - 1):
				for i in range(1, SIDE - 1):
					var k := j * SIDE + i
					if steep[k] == 0:
						continue
					for near: int in [k - 1, k + 1, k - SIDE, k + SIDE, k - SIDE - 1, k - SIDE + 1, k + SIDE - 1, k + SIDE + 1]:
						high[k] = maxf(high[k], from[near])
		for k in steep.size():
			if steep[k] == 1 and high[k] < LEAST_WALL_M:
				steep[k] = 0
				foot[k] = heights[k]

	# The floor a wall stands on, carried up the wall along its steepest way down. A
	# point with no steep way down stands on the floor itself, so a floor that slopes
	# along the wall keeps its own height at every step.
	func _find_foot(steep: PackedByteArray) -> void:
		foot = heights.duplicate()
		var order: Array[Vector2] = []
		for k in steep.size():
			if steep[k] == 1:
				order.append(Vector2(heights[k], k))
		order.sort()
		for entry in order:
			var k := int(entry.y)
			var i := k % SIDE
			var j := k / SIDE
			var fall := STEEP * 0.7 * STEP
			for dj in range(-1, 2):
				for di in range(-1, 2):
					if i + di < 0 or i + di >= SIDE or j + dj < 0 or j + dj >= SIDE:
						continue
					var at := k + dj * SIDE + di
					var drop := (heights[k] - heights[at]) * (0.7071 if di != 0 and dj != 0 else 1.0)
					if drop > fall:
						fall = drop
						foot[k] = foot[at]


class Block extends RefCounted:
	var flat := false
	var x := 0.0
	var z := 0.0
	var nx := 0.0
	var nz := 0.0
	var out := 0.0
	var mid := 0.0
	var lean := 0.0
	var worn := 0.0
	var salt := 0
	# Three broken corners of four numbers: direction along and up, where it starts, how steeply it falls back.
	var breaks := PackedFloat32Array()


var ground: Ground
var rock: Dictionary
var salt := 0

# The place last given to stand_at().
var x := 0.0
var z := 0.0
var h := 0.0
var dhx := 0.0
var dhz := 0.0
var steepness := 1.0
var floor_y := 0.0
var hem := 0.0
var beside_wall := false
var calm := 0.0
var swell := 0.0
var dip := 0.0

# What the last solid() found: which piece of rock the point is in.
var bed := 0
var part := 0
var joint_x := 0.0
var joint_z := 0.0
var level := 0.0
# 1 where a panel came off, 0 on the old face.
var scar := 0.0

var _heights: PackedFloat32Array
var _squares: PackedByteArray
var _gx: PackedFloat32Array
var _gz: PackedFloat32Array
var _foot: PackedFloat32Array
var _hem: PackedByteArray
var _calm: PackedFloat32Array
var _tops := PackedFloat32Array()
var _out := PackedFloat32Array()
var _space := PackedFloat32Array()
var _joints := PackedInt32Array()
var _index := PackedInt32Array()
var _blocks := {}
var _cells := {}
var _sites := {}
var _panels := {}
var _near_u := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var _near_v := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var _near_id := PackedInt64Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var _wave := FastNoiseLite.new()
var _reach := 3.0
var _round := 0.4
var _missing := 0.15
var _missing_m := 1.5
var _slot := 0.3
var _swell_m := 1.0
var _chip := 0.2
var _break := 1.0
var _ledge := 1.0
var _column := 0.0
var _round_out := 0.0
var _plane := 1.0
var _shift := 0.0
var _merge := 0.0
var _scar_m := 0.0
var _cleft_m := 0.0

const PANEL_M := 19.0
const PANEL_EVERY_M := 46.0
const CLEFT_HALF_M := 0.65
const CLEFTS := 4000
const BED_BOTTOM := -288.0
const BED_TOP := 432.0
const BED_INDEX_M := 0.5


func _init(on: Ground, kind: Dictionary, seed_value: int) -> void:
	ground = on
	rock = kind
	salt = seed_value
	_heights = on.heights
	_squares = on.squares
	_gx = on.gx
	_gz = on.gz
	_foot = on.foot
	_hem = on.hem
	_calm = on.calm
	_reach = kind.reach_m
	_round = kind.round_m
	_missing = kind.missing
	_missing_m = kind.missing_m
	_slot = kind.slot
	_swell_m = kind.swell_m
	_chip = kind.chip_m
	_break = kind.break_m
	_ledge = kind.ledge
	_column = kind.get("column_m", 0.0)
	_round_out = kind.get("round_out_m", 0.0)
	_plane = kind.get("plane", 1.0)
	_shift = kind.get("shift_m", 0.0)
	_merge = kind.get("merge", 0.0)
	_scar_m = kind.get("scar_m", 0.0)
	_cleft_m = kind.get("cleft_m", 0.0)
	_wave.seed = seed_value
	_wave.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_wave.frequency = 1.0
	_wave.fractal_type = FastNoiseLite.FRACTAL_NONE
	_lay_beds()


# The shared beds, one pile above the other from below the deepest pit to above the highest
# rim. Two beds in a row may share their joints, then a crack runs through both.
func _lay_beds() -> void:
	var n := 0
	for cycle in range(floori(BED_BOTTOM / RockBeds.PERIOD), ceili(BED_TOP / RockBeds.PERIOD)):
		for row: Dictionary in RockBeds.ROWS:
			_tops.append(cycle * RockBeds.PERIOD + row.height + row.thickness)
			_out.append(lerpf(rock.stand_m[0], rock.stand_m[1], row.hardness) + (hash3(n, 14, salt) - 0.5) * 0.4)
			if n > 0 and hash3(n, 15, salt) < rock.through:
				_space.append(_space[n - 1])
				_joints.append(_joints[n - 1])
			else:
				var few := 3.5 if row.hardness > 0.4 and hash3(n, 17, salt) < rock.get("whole", 0.0) else 1.0
				_space.append(lerpf(rock.joints_m[0], rock.joints_m[1], row.hardness) * lerpf(0.8, 1.25, hash3(n, 16, salt)) * few)
				_joints.append(n)
			n += 1
	var at := 0
	for step in int((BED_TOP - BED_BOTTOM) / BED_INDEX_M):
		while _tops[at] < BED_BOTTOM + step * BED_INDEX_M:
			at += 1
		_index.append(at)


# From -0.5 to 0.5, near nought most of the time. Most neighbours lie flush, a few stand far out.
static func _rarely(roll: float) -> float:
	var off := roll - 0.5
	return off * off * off * 4.0


# Whole numbers along a line whose steps are not all the same length.
static func _uneven(at: float, of: int) -> int:
	var whole := floori(at)
	return whole - 1 if at - whole < hash3(whole, of, 44) * 0.5 else whole


static func hash3(a: int, b: int, c: int) -> float:
	var v := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791)
	v = ((v ^ (v >> 13)) * 1274126177) & 0x7fffffffffff
	v = ((v ^ (v >> 17)) * 668265263) & 0x7fffffffffff
	return float((v ^ (v >> 15)) & 0xffffff) / 16777216.0


func stand_at(at_x: float, at_z: float) -> void:
	x = at_x
	z = at_z
	var u := clampf((x + HALF) / STEP, 0.0, SIDE - 1.001)
	var v := clampf((z + HALF) / STEP, 0.0, SIDE - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var k := j * SIDE + i
	var a := _heights[k]
	var b := _heights[k + 1]
	var c := _heights[k + SIDE]
	var d := _heights[k + SIDE + 1]
	# The triangle that the collider has here.
	var turned := _is_turned(i, j)
	h = GroundSquares.height(a, b, c, d, u, v, turned)
	var north := v <= u if turned else u + v <= 1.0
	var west := v >= u if turned else u + v <= 1.0
	dhx = ((b - a) if north else (d - c)) / STEP
	dhz = ((c - a) if west else (d - b)) / STEP
	steepness = sqrt(1.0 + dhx * dhx + dhz * dhz)
	floor_y = minf(minf(_foot[k], _foot[k + 1]), minf(_foot[k + SIDE], _foot[k + SIDE + 1]))
	calm = maxf(maxf(_calm[k], _calm[k + 1]), maxf(_calm[k + SIDE], _calm[k + SIDE + 1]))
	beside_wall = _hem[k] + _hem[k + 1] + _hem[k + SIDE] + _hem[k + SIDE + 1] > 0
	hem = lerpf(lerpf(_hem[k], _hem[k + 1], u), lerpf(_hem[k + SIDE], _hem[k + SIDE + 1], u), v)
	swell = (_wave.get_noise_2d(x * 0.022, z * 0.022) + 0.5 * _wave.get_noise_2d(x * 0.06 + 40.0, z * 0.06)) * _swell_m
	dip = -RockBeds.dip(x, z)


# Whether anyone can look between two tiles that meet at this point.
func is_seam_open(_at: Vector3) -> bool:
	return true


# Whether a wall or its hem is in this cell of the ground, or in one of the cells around it for 2 rings.
func is_near_wall(rings: int) -> bool:
	if beside_wall or rings < 2:
		return beside_wall
	var i := int(clampf((x + HALF) / STEP, 1.0, SIDE - 3.001))
	var j := int(clampf((z + HALF) / STEP, 1.0, SIDE - 3.001))
	for dj in range(-1, 3):
		for di in range(-1, 3):
			if _hem[(j + dj) * SIDE + i + di] > 0:
				return true
	return false


# How far the drawn rock may leave the solid ground at this height.
func reach_at(y: float) -> float:
	var loose := smoothstep(TIGHT_TOP_M, LOOSE_TOP_M, y - floor_y)
	return lerpf(TIGHT_M, _reach, loose * (1.0 - calm)) * clampf((hem - 1.0) / (ON_WALL - 1), 0.0, 1.0)


# Where the ground is drawn too, the rock goes in below it by this much.
func _sink() -> float:
	return SINK_M * clampf(3.6 - hem, 0.0, 1.0)


# How far the drawn rock may stand out before the solid here. Below zero it has to stay behind it.
func most_out() -> float:
	return _stands_out() - _sink()


func _stands_out() -> float:
	return minf(OUT_M, UP_M / steepness)


func _is_turned(i: int, j: int) -> bool:
	return not _squares.is_empty() and _squares[j * (SIDE - 1) + i] == GroundSquares.TURNED


# The point of the solid ground nearest to this one, looked for one cell around.
func on_ground(at: Vector3) -> Vector3:
	var i := int((at.x + HALF) / STEP)
	var j := int((at.z + HALF) / STEP)
	var best := at
	var far := INF
	for cj in range(maxi(j - 1, 0), mini(j + 2, SIDE - 1)):
		for ci in range(maxi(i - 1, 0), mini(i + 2, SIDE - 1)):
			var k := cj * SIDE + ci
			var ax := ci * STEP - HALF
			var az := cj * STEP - HALF
			var b := Vector3(ax + STEP, _heights[k + 1], az)
			var c := Vector3(ax, _heights[k + SIDE], az + STEP)
			var corners := [Vector3(ax, _heights[k], az), Vector3(ax + STEP, _heights[k + SIDE + 1], az + STEP)]
			if _is_turned(ci, cj):
				var other_way := [b, c]
				b = corners[1]
				c = corners[0]
				corners = other_way
			for corner: Vector3 in corners:
				var n := (b - corner).cross(c - corner).normalized()
				var on := at - n * n.dot(at - corner)
				var u := absf(on.x - corner.x) / STEP
				var v := absf(on.z - corner.z) / STEP
				var inward := Vector2(b.x + c.x - 2.0 * corner.x, b.z + c.z - 2.0 * corner.z)
				if u + v > 1.0 or (on.x - corner.x) * inward.x < 0.0 or (on.z - corner.z) * inward.y < 0.0:
					on = Geometry3D.get_closest_point_to_segment(at, corner, b)
					for other: Vector3 in [Geometry3D.get_closest_point_to_segment(at, b, c), Geometry3D.get_closest_point_to_segment(at, c, corner)]:
						if other.distance_squared_to(at) < on.distance_squared_to(at):
							on = other
				var d := on.distance_squared_to(at)
				if d < far:
					far = d
					best = on
	return best


# Metres outside the drawn rock, below zero inside. Leaves bed, part and the joint
# behind, two points with different ones have a broken edge between them.
func solid(y: float) -> float:
	var away := (y - h) / steepness
	var reach := reach_at(y)
	var sink := _sink()
	bed = 0
	part = 0
	scar = 0.0
	var before := minf(reach, _stands_out())
	if reach < 0.02 or away > before:
		return away + sink if reach < 0.02 else away - before * 0.999 + sink
	if away < -reach:
		return away + reach * 0.999 + sink
	level = y - dip
	var near: Array
	if _column > 0.0:
		# Every pillar has the beds a little higher or lower than its neighbour.
		near = _joint(_joints[0], _space[0])
		level += (hash3(near[0], 7, salt) - 0.5) * _shift
	bed = _index[int((level - BED_BOTTOM) / BED_INDEX_M)]
	while _tops[bed] < level:
		bed += 1
	if _column <= 0.0:
		near = _joint(_joints[bed], _space[bed])
	var piece := bed
	var top := _tops[bed]
	var low := _tops[bed - 1] if bed > 0 else BED_BOTTOM
	if _column > 0.0:
		var from := BED_BOTTOM - hash3(near[0], 6, salt) * _column
		piece = int((level - from) / _column)
		low = from + piece * _column
		top = low + _column
	var block := _block(piece, bed, near, low, top)
	var edge: float = near[3]
	var stand := _out[bed]
	if _shift > 0.0:
		stand = lerpf(_out[bed + 1], stand, smoothstep(-0.2, 1.0, _tops[bed] - level)) * lerpf(0.35, 1.5, hash3(near[0], 8, salt))
	var out := block.out + stand + swell
	var broken := 1.0
	var cleft: Array = []
	if _cleft_m > 0.0:
		cleft = _joint(CLEFTS, _cleft_m)
		broken = lerpf(0.2, 1.25, smoothstep(0.35, 0.65, hash3(cleft[0], 9, salt)))
		out = block.out * broken + stand * lerpf(0.45, 1.0, broken) + swell + (hash3(cleft[0], 10, salt) - 0.5) * 2.4
	if _round_out > 0.0:
		var inward := maxf(0.0, 1.0 - edge / (_space[bed] * 0.42))
		out += _round_out * (sqrt(1.0 - inward * inward) - 0.75)
	part = near[0]
	if edge < near[6] * minf(1.0, broken * 1.6):
		out -= near[7]
		part = -part - 1
	if not cleft.is_empty():
		part ^= int(cleft[0]) * 40503
		var ragged: float = cleft[3] + (hash3(floori(level / 1.3), cleft[0], 45) - 0.5) * 0.7
		if cleft[3] < edge:
			joint_x = cleft[4]
			joint_z = cleft[5]
		# A cleft ends now and then, and goes on some beds higher.
		if ragged < CLEFT_HALF_M and hash3(floori(level / 19.0), cleft[0], 46) < 0.75:
			out -= 3.0
			part = -part - 1
	# Worn edges: a bevel along the open joints, more at the top of a bed than at its foot.
	out -= maxf(0.0, block.worn - edge) * near[8]
	out -= (maxf(0.0, block.worn - (_tops[bed] - level)) * 0.9 + maxf(0.0, block.worn * 0.4 - (level - (_tops[bed - 1] if bed > 0 else BED_BOTTOM))) * 0.6) * _ledge
	var along := (x - block.x) * -block.nz + (z - block.z) * block.nx
	# Corners broke off along slanting planes.
	var cut := 0.0
	for n in 3:
		var at := n * 4
		cut = maxf(cut, minf((along * block.breaks[at] + (level - block.mid) * block.breaks[at + 1] - block.breaks[at + 2]) * block.breaks[at + 3], _break))
	out -= cut * broken
	# Inside a block: thin beds that run on through its neighbours and upright cracks.
	var layer := _uneven(level / 1.7, _joints[bed])
	var column := _uneven(along / 3.2, block.salt)
	out += (hash3(layer, 41, salt) - 0.5) * 2.0 * _chip + (hash3(layer, block.salt, 42) - 0.5) * _chip * broken
	out += _rarely(hash3(column, block.salt, 43)) * 2.6 * _chip * broken
	var loose := 0.0 if block.flat else clampf((reach - TIGHT_M) / (_reach * 0.6), 0.0, 1.0)
	part ^= ((column & 1023) * 4096 + (layer & 4095) + 1) << 34
	var face := (x - block.x) * block.nx + (z - block.z) * block.nz - out + (level - block.mid) * block.lean
	if _plane < 1.0:
		face = lerpf(away - out, face, _plane)
	face += INWARD_M * loose
	if loose < 1.0:
		face = lerpf(away - (out - swell) * 0.5 + TIGHT_INWARD_M, face, loose)
	if _scar_m > 0.0:
		var bare := _bare()
		if bare > 0.0:
			# The scar follows the wall, with a broken lip around it.
			scar = smoothstep(0.0, 0.5, bare)
			face = maxf(face, away - swell + INWARD_M * loose + _scar_m * minf(1.0, 0.55 + bare * 0.25))
			if face > away - swell + INWARD_M * loose:
				bed = -1
				part = -1
	return maxf(minf(face, away + reach), away - before) + CALM_SINK_M * calm + sink


# Metres inside the outline of a panel that came off, below zero outside it: a low arch on a level sill.
func _bare() -> float:
	var ci := floori(x / PANEL_M)
	var cj := floori(z / PANEL_M)
	var best := -1.0
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var id := (ci + di + 512) * 1024 + cj + dj + 512
			var known: PackedFloat32Array = _panels.get(id, PackedFloat32Array())
			if known.is_empty():
				known = [(ci + di + hash3(id, 1, 61)) * PANEL_M, (cj + dj + hash3(id, 2, 61)) * PANEL_M,
					lerpf(4.0, 11.0, hash3(id, 3, 61)), hash3(id, 4, 61) * PANEL_EVERY_M, lerpf(7.0, 24.0, hash3(id, 5, 61))]
				_panels[id] = known
			var off := Vector2(x - known[0], z - known[1]).length()
			if off >= known[2]:
				continue
			var up := fposmod(level - known[3], PANEL_EVERY_M)
			var arch := known[4] * sqrt(1.0 - off * off / (known[2] * known[2]))
			best = maxf(best, minf(up, minf(arch - up, known[2] - off)))
	return best


# A joint block's own point in the grid of its set, and the block it has grown together with.
func _site(ci: int, cj: int, set_id: int) -> Array:
	var id := (ci + 8192) * 16384 + cj + 8192
	var key := set_id << 28 | id
	var known: Variant = _sites.get(key)
	if known != null:
		return known
	var out := [ci + 0.5 + (hash3(ci, cj, set_id * 3 + 1) - 0.5) * 0.75, cj + 0.5 + (hash3(ci, cj, set_id * 3 + 2) - 0.5) * 0.75, id]
	if _merge > 0.0:
		for turn in 12:
			if hash3(ci, cj, set_id * 3 + 700) >= _merge:
				break
			if hash3(ci, cj, set_id * 3 + 701) < 0.5:
				ci -= 1
			else:
				cj -= 1
		out[2] = (ci + 8192) * 16384 + cj + 8192
	_sites[key] = out
	return out


# The nearest joint block of this bed here: [id, site x, site z, metres to its edge, edge normal x, z, slot half width, slot depth, wear]
func _joint(set_id: int, space: float) -> Array:
	var known: Array = _cells.get(set_id, [])
	if known.size() == 9 and _cells.get(-1 - set_id) == Vector2(x, z):
		joint_x = known[4]
		joint_z = known[5]
		return known
	var turn := hash3(set_id, 21, salt) * 0.5
	var ca := cos(turn)
	var sa := sin(turn)
	var u := (x * ca + z * sa) / space
	var v := (-x * sa + z * ca) / (space * 0.8)
	var iu := floori(u)
	var iv := floori(v)
	var best := INF
	var next := INF
	var bx := 0.0
	var bz := 0.0
	var ox := 0.0
	var oz := 0.0
	var bi := 0
	var oi := 0
	for n in 9:
		var site := _site(iu + n % 3 - 1, iv + n / 3 - 1, set_id)
		var ru: float = (site[0] - u) * space
		var rv: float = (site[1] - v) * space * 0.8
		var d := ru * ru + rv * rv
		_near_u[n] = ru
		_near_v[n] = rv
		_near_id[n] = site[2]
		if d < best:
			best = d
			bx = ru
			bz = rv
			bi = site[2]
	for n in 9:
		var d := _near_u[n] * _near_u[n] + _near_v[n] * _near_v[n]
		if d < next and _near_id[n] != bi:
			next = d
			ox = _near_u[n]
			oz = _near_v[n]
			oi = _near_id[n]
	if next == INF:
		next = best + 4.0 * space * space
		ox = bx + 2.0 * space
	var sx := bx
	var sz := bz
	if _merge > 0.0:
		var own := _site(bi / 16384 - 8192, bi % 16384 - 8192, set_id)
		sx = (own[0] - u) * space
		sz = (own[1] - v) * space * 0.8
	var ex := ox - bx
	var ez := oz - bz
	var gap := sqrt(ex * ex + ez * ez)
	var edge := (next - best) / (2.0 * gap)
	ex /= gap
	ez /= gap
	joint_x = ex * ca - ez * sa
	joint_z = ex * sa + ez * ca
	var crack := hash3(mini(bi, oi), maxi(bi, oi), set_id)
	var slot_half := 0.0
	var slot_deep := 0.0
	if crack < _slot:
		slot_half = lerpf(0.3, 0.75, crack / _slot)
		slot_deep = lerpf(1.2, 2.6, hash3(bi ^ oi, 3, set_id))
	# Every other joint is shut and leaves only a line.
	var wear := 0.8 * smoothstep(0.55, 0.3, crack)
	var out := [bi, x + sx * ca - sz * sa, z + sx * sa + sz * ca, edge, joint_x, joint_z, slot_half, slot_deep, wear]
	_cells[set_id] = out
	_cells[-1 - set_id] = Vector2(x, z)
	return out


# The piece of rock between two levels within one joint block.
func _block(piece: int, of_bed: int, near: Array, low: float, top: float) -> Block:
	var id: int = near[0] * 512 + piece
	var known: Block = _blocks.get(id)
	if known != null:
		return known
	var block := Block.new()
	_blocks[id] = block
	block.salt = int(hash3(near[0], piece, salt) * 1048576.0)
	block.mid = (top + low) * 0.5
	# Walk from the middle of the block to where the solid wall has the bed's middle height.
	var px: float = near[1]
	var pz: float = near[2]
	var want := block.mid - RockBeds.dip(px, pz)
	var sx := 0.0
	var sz := 0.0
	block.flat = true
	for turn in 7:
		var u := clampf((px + HALF) / STEP, 0.0, SIDE - 1.001)
		var v := clampf((pz + HALF) / STEP, 0.0, SIDE - 1.001)
		var i := int(u)
		var j := int(v)
		u -= i
		v -= j
		var k := j * SIDE + i
		sx = lerpf(lerpf(_gx[k], _gx[k + 1], u), lerpf(_gx[k + SIDE], _gx[k + SIDE + 1], u), v)
		sz = lerpf(lerpf(_gz[k], _gz[k + 1], u), lerpf(_gz[k + SIDE], _gz[k + SIDE + 1], u), v)
		var here := lerpf(lerpf(_heights[k], _heights[k + 1], u), lerpf(_heights[k + SIDE], _heights[k + SIDE + 1], u), v)
		var g2 := sx * sx + sz * sz
		if g2 < 0.12:
			break
		var miss := want - here
		if absf(miss) < 0.25:
			block.flat = false
			break
		var go := clampf(miss / g2, -4.0 / sqrt(g2), 4.0 / sqrt(g2))
		px += sx * go
		pz += sz * go
	if block.flat or Vector2(px - near[1], pz - near[2]).length() > (24.0 if _merge > 0.0 else 14.0):
		block.flat = true
	var turn_by := (hash3(block.salt, 1, 31) - 0.5) * 0.5
	var facing := Vector2(-sx, -sz).normalized().rotated(turn_by)
	block.x = px
	block.z = pz
	block.nx = facing.x
	block.nz = facing.y
	# Beds with the same joints stand out together, so a column runs on through them.
	block.out = _rarely(hash3(near[0], _joints[of_bed], 32)) * float(rock.step_m) + _rarely(hash3(block.salt, 2, 32)) * 0.4
	if hash3(block.salt, 3, 33) < _missing:
		block.out -= lerpf(0.5, 1.0, hash3(block.salt, 4, 34)) * _missing_m
	block.lean = lerpf(-0.05, 0.16, hash3(block.salt, 5, 35))
	block.breaks.resize(12)
	for n in 3:
		var turn := hash3(block.salt, n, 37) * TAU
		var half := absf(cos(turn)) * _space[of_bed] * 0.5 + absf(sin(turn)) * (top - low) * 0.5
		block.breaks[n * 4] = cos(turn)
		block.breaks[n * 4 + 1] = sin(turn)
		block.breaks[n * 4 + 2] = half * lerpf(-0.1, 1.9, hash3(block.salt, n, 38))
		block.breaks[n * 4 + 3] = lerpf(0.2, 1.1, hash3(block.salt, n, 39))
	block.worn = _round * lerpf(0.3, 1.6, hash3(block.salt, 6, 36))
	return block

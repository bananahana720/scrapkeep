extends "res://src/world/park/cliff_shape.gd"

# The steps on the decks of a park that stands in the sky, and the outline of those decks. The tops end in one sheer
# step of the height map and nothing but the catch net lies below. The stone under them is carved by
# tools/park_crags.py and keeps its most_out(): a ball that leaves the rim at half its cruise speed flies clear.
# Steps on top of a deck, where a ball rolls against the foot, keep the rules of cliff_shape.gd.

# Land below this is no land, there the ground is open sky.
const SKY_Y := 2.0
const BAND_M := 26.0
const FAR := 1000.0
# How far in from the rim the rock is drawn. Further than the ground is left out, see mask() of the ground.
const BEHIND_M := 10.0
const OUT_CAP_M := 9.0
# Even the slowest edge has a worn lip.
const LIP_M := 0.3


# Where the tops end. For every point of the ground: metres to the outline, below zero on the rock, the height
# of the nearest rim, and whether canvas is slung there instead of stone.
class Outline extends RefCounted:
	var off := PackedFloat32Array()
	var rim := PackedFloat32Array()
	var cloth := PackedByteArray()
	# The same as it was handed in: where canvas lies, not where the nearest rim is canvas.
	var cloth_at := PackedByteArray()
	# Slopes too steep for the ground that begin at a rim. The stone of the deck goes on over all of them.
	var slopes := PackedByteArray()
	# How deep the rock is drawn. It ends in cloud.
	var bottom_y := -60.0

	static func make(heights: PackedFloat32Array, is_cloth: PackedByteArray, bottom: float) -> Outline:
		var out := Outline.new()
		out.bottom_y = bottom
		out.cloth_at = is_cloth
		var n := SIDE * SIDE
		out.off.resize(n)
		out.off.fill(FAR)
		out.rim.resize(n)
		out.cloth.resize(n)
		var nearest := PackedInt32Array()
		nearest.resize(n)
		nearest.fill(-1)
		var front := PackedInt32Array()
		for j in range(1, SIDE - 1):
			for i in range(1, SIDE - 1):
				var k := j * SIDE + i
				if heights[k] < SKY_Y:
					continue
				for near: int in [k - 1, k + 1, k - SIDE, k + SIDE, k - SIDE - 1, k - SIDE + 1, k + SIDE - 1, k + SIDE + 1]:
					if heights[near] < SKY_Y:
						nearest[k] = k
						front.append(k)
						break
		for ring in int(BAND_M / STEP):
			var next := PackedInt32Array()
			for k in front:
				var i := k % SIDE
				var j := k / SIDE
				if i < 1 or j < 1 or i > SIDE - 2 or j > SIDE - 2:
					continue
				for near: int in [k - 1, k + 1, k - SIDE, k + SIDE, k - SIDE - 1, k - SIDE + 1, k + SIDE - 1, k + SIDE + 1]:
					var known := nearest[near]
					if known < 0:
						next.append(near)
					if known < 0 or _apart(near, nearest[k]) < _apart(near, known):
						nearest[near] = nearest[k]
			front = next
		for k in n:
			var edge := nearest[k]
			if edge < 0:
				if heights[k] >= SKY_Y:
					out.off[k] = -FAR
				continue
			out.rim[k] = heights[edge]
			out.cloth[k] = is_cloth[edge]
			var on := Vector2(k % SIDE, k / SIDE)
			var best := INF
			for turn in 25:
				var a := edge + turn % 5 - 2 + (turn / 5 - 2) * SIDE
				if a < 0 or a >= n or nearest[a] != a:
					continue
				var from := Vector2(a % SIDE, a / SIDE)
				best = minf(best, on.distance_to(from))
				for step: int in [1, SIDE, SIDE + 1, SIDE - 1]:
					var b := a + step
					if b < n and nearest[b] == b:
						best = minf(best, on.distance_to(Geometry2D.get_closest_point_to_segment(on, from, Vector2(b % SIDE, b / SIDE))))
			out.off[k] = best * STEP * (1.0 if heights[k] < SKY_Y else -1.0)
		out.rim = Ground.soften(Ground.soften(out.rim))
		return out

	# `bare` is the ground's own mask.
	func take_slopes(bare: PackedByteArray) -> void:
		slopes.resize(bare.size())
		var front := PackedInt32Array()
		for k in bare.size():
			if bare[k] > BARE and off[k] <= 0.0 and off[k] > -BEHIND_M:
				slopes[k] = 1
				front.append(k)
		while not front.is_empty():
			var next := PackedInt32Array()
			for k in front:
				for near: int in [k - 1, k + 1, k - SIDE, k + SIDE]:
					if slopes[near] == 0 and bare[near] > BARE and off[near] <= 0.0:
						slopes[near] = 1
						next.append(near)
			front = next

	static func _apart(a: int, b: int) -> float:
		var x := a % SIDE - b % SIDE
		var z := a / SIDE - b / SIDE
		return x * x + z * z

	# The ground's own mask, and besides that all the ground that stands for open sky.
	func mask(ground: Ground) -> PackedByteArray:
		var out := ground.mask()
		for k in out.size():
			if off[k] > 0.0:
				out[k] = 250
		# Rock is drawn only where no corner of a cell is canvas, so the ground stays one point further than the canvas.
		for j in range(1, SIDE - 1):
			for i in range(1, SIDE - 1):
				var k := j * SIDE + i
				# A sail slung steeply is no wall, however far from the rim.
				if cloth_at[k] == 0 and (cloth[k] == 0 or absf(off[k]) > BEHIND_M):
					continue
				for near: int in [k, k - 1, k + 1, k - SIDE, k + SIDE, k - SIDE - 1, k - SIDE + 1, k + SIDE - 1, k + SIDE + 1]:
					if off[near] <= STEP * 1.5:
						out[near] = 0
		return out


var outline: Outline
# Metres from the rim at the place of stand_at(), and the height of the rim there.
var off := FAR
var rim_y := 0.0
var sheer := false

var _off: PackedFloat32Array
var _rim: PackedFloat32Array
var _cloth: PackedByteArray
var _cloth_at: PackedByteArray
var _slopes: PackedByteArray


func _init(on: Ground, kind: Dictionary, seed_value: int, around: Outline) -> void:
	super(on, kind, seed_value)
	outline = around
	_off = around.off
	_rim = around.rim
	_cloth = around.cloth
	_cloth_at = around.cloth_at
	_slopes = around.slopes


# How far drawn rock may stand out this deep below the rim. In the time a ball falls that far it has flown further.
func stand_at(at_x: float, at_z: float) -> void:
	super(at_x, at_z)
	var u := clampf((x + HALF) / STEP, 0.0, SIDE - 1.001)
	var v := clampf((z + HALF) / STEP, 0.0, SIDE - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var k := j * SIDE + i
	off = lerpf(lerpf(_off[k], _off[k + 1], u), lerpf(_off[k + SIDE], _off[k + SIDE + 1], u), v)
	sheer = off > -BEHIND_M and off < BAND_M - STEP
	if off <= -BEHIND_M and not _slopes.is_empty() and _slopes[k] + _slopes[k + 1] + _slopes[k + SIDE] + _slopes[k + SIDE + 1] == 4:
		sheer = true
	if sheer:
		rim_y = lerpf(lerpf(_rim[k], _rim[k + 1], u), lerpf(_rim[k + SIDE], _rim[k + SIDE + 1], u), v)
		if _cloth[k] + _cloth[k + 1] + _cloth[k + SIDE] + _cloth[k + SIDE + 1] > 0:
			_no_rock()
	elif _cloth_at[k] + _cloth_at[k + 1] + _cloth_at[k + SIDE] + _cloth_at[k + SIDE + 1] > 0:
		_no_rock()


func _no_rock() -> void:
	sheer = false
	beside_wall = false
	off = FAR


# A step on a deck ends in the stone of the deck itself, which reaches a little further in than BEHIND_M and is one piece.
func is_seam_open(at: Vector3) -> bool:
	stand_at(at.x, at.z)
	return off > 0.0 or off < -BEHIND_M - 1.4


func is_near_wall(rings: int) -> bool:
	return not sheer and off < 0.0 and super(rings)

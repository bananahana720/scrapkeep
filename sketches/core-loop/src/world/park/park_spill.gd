extends RefCounted

# Where a bench gave way: a notch cut back into the lip of a wall and the cone of broken rock below it.
# Both go into the solid ground of tools/park_bake.gd, so what is seen is what is ridden. A park's
# spill_rows name the places, tools/park_spill_rows.gd proposes them:
#   at        a point at the foot of the wall
#   up_deg    the way up the wall, 0 along +z, 90 along +x
#   wall_m    height of the wall, notch_m how far its lip is cut back, wide_m width of the notch
#   cone_m    how high the broken rock lies against the wall
#   bend      true shifts the whole wall back by notch_m, or forward below zero, and leaves its shape alone,
#             so no bench runs straight. Such rows come first, the notches are cut into what they leave.

const HALF := 800.0
const STEP := 2.0
const SIDE := 801
# Loose rock lies at 34 degrees, steeper under the wall and flatter where it runs out.
# A ball climbs it and is turned aside, nothing stops at it.
const LIE := 0.675
# How far the wall leans back for every metre it rises.
const LEAN := 0.35
# How round the top of a cone is.
const BLUNT_M := 1.5
const HOLLOW := 1.3


static func rows_of(park: Dictionary) -> Array:
	return park.get("spill_rows", [])


static func reach_of(row: Dictionary) -> float:
	return maxf(run_out_of(row) + 4.0, row.wall_m * LEAN + row.notch_m + 6.0) + row.wide_m * 0.5


# Where the top of the cone leans on the back of the notch, and how far it runs out from there.
static func apex_of(row: Dictionary) -> Vector2:
	return Vector2(row.at[0], row.at[1]) + way_up(row) * (row.notch_m + row.cone_m * LEAN * 0.6)


static func run_out_of(row: Dictionary) -> float:
	return row.cone_m / LIE * 1.15


static func lay(ground: PackedFloat32Array, rows: Array) -> void:
	for row: Dictionary in rows:
		if row.get("bend", false):
			_bend(ground, row)
	var before := ground.duplicate()
	var rough := FastNoiseLite.new()
	rough.seed = 7
	rough.frequency = 0.11
	rough.fractal_octaves = 2
	for row: Dictionary in rows:
		if row.get("bend", false):
			continue
		var at := Vector2(row.at[0], row.at[1])
		var up := way_up(row)
		var foot := height(before, at - up * 2.0)
		var top := apex_of(row)
		var run_out := run_out_of(row)
		var box := _box(at, reach_of(row))
		for j in range(box.position.y, box.end.y):
			for i in range(box.position.x, box.end.x):
				var spot := Vector2(i, j) * STEP - Vector2.ONE * HALF
				var off := spot - at
				var into := off.dot(up)
				var side := off.dot(Vector2(up.y, -up.x))
				var k := j * SIDE + i
				var wave := rough.get_noise_2dv(spot)
				var here := ground[k]
				var across := 1.0 - pow(absf(side) / (row.wide_m * (0.5 + 0.2 * wave)), 2.0)
				if across > 0.0 and into > 0.0:
					var back: float = row.notch_m * sqrt(across) * clampf(into / (row.wall_m * LEAN), 0.0, 1.0)
					here = minf(here, height(before, spot - up * back))
				if row.cone_m <= 0.0:
					ground[k] = here
					continue
				# The cone spreads out over the floor in lobes.
				var from := spot - top
				var lobe := 1.0 + 0.4 * rough.get_noise_2dv(at * 3.0 + from.normalized() * 11.0)
				var away := (sqrt(from.length_squared() * lobe * lobe + BLUNT_M * BLUNT_M) - BLUNT_M) / run_out
				var cone: float = foot + row.cone_m * (pow(1.0 - away, HOLLOW) if away < 1.0 else 1.0 - away) + wave * 0.6 * clampf(away * 3.0, 0.0, 1.0)
				var over := cone - here
				if over > -1.0:
					# Its edge runs out into the floor.
					here += (over + 1.0) * (over + 1.0) * 0.25 if over < 1.0 else over
				ground[k] = here


static func _bend(ground: PackedFloat32Array, row: Dictionary) -> void:
	var before := ground.duplicate()
	var at := Vector2(row.at[0], row.at[1])
	var up := way_up(row)
	var box := _box(at, row.wide_m * 0.5 + row.wall_m * LEAN + absf(row.notch_m) + 12.0)
	for j in range(box.position.y, box.end.y):
		for i in range(box.position.x, box.end.x):
			var off := Vector2(i, j) * STEP - Vector2.ONE * HALF - at
			var into := off.dot(up)
			var side: float = absf(off.dot(Vector2(up.y, -up.x))) / (row.wide_m * 0.5)
			var past: float = maxf(-into, into - row.wall_m * LEAN) - absf(row.notch_m)
			if side >= 1.0 or past >= 10.0:
				continue
			var shift: float = row.notch_m * (0.5 + 0.5 * cos(PI * side)) * clampf(1.0 - past / 10.0, 0.0, 1.0)
			ground[j * SIDE + i] = height(before, off + at - up * shift)


static func way_up(row: Dictionary) -> Vector2:
	return Vector2(sin(deg_to_rad(row.up_deg)), cos(deg_to_rad(row.up_deg)))


static func _box(at: Vector2, reach: float) -> Rect2i:
	var low := Vector2i(((at - Vector2.ONE * reach + Vector2.ONE * HALF) / STEP).ceil()).clampi(1, SIDE - 2)
	var high := Vector2i(((at + Vector2.ONE * reach + Vector2.ONE * HALF) / STEP).floor()).clampi(1, SIDE - 2)
	return Rect2i(low, high - low + Vector2i.ONE)


static func height(ground: PackedFloat32Array, at: Vector2) -> float:
	var on := ((at + Vector2.ONE * HALF) / STEP).clampf(0.0, SIDE - 1.001)
	var i := int(on.x)
	var j := int(on.y)
	var k := j * SIDE + i
	return lerpf(lerpf(ground[k], ground[k + 1], on.x - i), lerpf(ground[k + SIDE], ground[k + SIDE + 1], on.x - i), on.y - j)

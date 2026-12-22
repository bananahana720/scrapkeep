extends RefCounted

# Where a bench gave way: a notch cut back into the lip of a wall and the cone of broken rock below it.
# Both go into the solid ground of tools/park_bake.gd, so what is seen is what is ridden. A park's
# spill_rows name the places, tools/park_spill_rows.gd proposes them:
#   at        a point at the foot of the wall
#   up_deg    the way up the wall, 0 along +z, 90 along +x
#   wall_m    height of the wall, notch_m how far its lip is cut back, wide_m width of the notch
#   cone_m    how high the broken rock lies against the wall

const HALF := 800.0
const STEP := 2.0
const SIDE := 801
# Loose rock lies at 34 degrees. A ball climbs it and is turned aside, nothing stops at it.
const LIE := 0.675
# How far the wall leans back for every metre it rises.
const LEAN := 0.35


static func reach_of(row: Dictionary) -> float:
	return maxf(row.cone_m / LIE + 4.0, row.wall_m * LEAN + row.notch_m + 6.0) + row.wide_m * 0.5


static func lay(ground: PackedFloat32Array, rows: Array) -> void:
	var before := ground.duplicate()
	var rough := FastNoiseLite.new()
	rough.seed = 7
	rough.frequency = 0.11
	rough.fractal_octaves = 2
	for row: Dictionary in rows:
		var at := Vector2(row.at[0], row.at[1])
		var up := Vector2(sin(deg_to_rad(row.up_deg)), cos(deg_to_rad(row.up_deg)))
		var foot := height(before, at - up * 2.0)
		var reach := reach_of(row)
		var low := Vector2i(((at - Vector2.ONE * reach + Vector2.ONE * HALF) / STEP).ceil()).clampi(1, SIDE - 2)
		var high := Vector2i(((at + Vector2.ONE * reach + Vector2.ONE * HALF) / STEP).floor()).clampi(1, SIDE - 2)
		for j in range(low.y, high.y + 1):
			for i in range(low.x, high.x + 1):
				var spot := Vector2(i, j) * STEP - Vector2.ONE * HALF
				var off := spot - at
				var into := off.dot(up)
				var side := off.dot(Vector2(up.y, -up.x))
				var k := j * SIDE + i
				var wave := rough.get_noise_2dv(spot)
				var here := ground[k]
				var across := 1.0 - pow(absf(side) / (row.wide_m * (0.5 + 0.12 * wave)), 2.0)
				if across > 0.0 and into > 0.0:
					var back: float = row.notch_m * sqrt(across) * clampf(into / (row.wall_m * LEAN), 0.0, 1.0)
					here = minf(here, height(before, spot - up * back))
				# The cone leans on the back of the notch and spreads out over the floor.
				var from := Vector2(side * 0.8, into - row.notch_m * 0.5).length()
				var cone: float = foot + row.cone_m - from * LIE + wave * 0.35 * clampf(from / 6.0, 0.0, 1.0)
				var over := cone - here
				if over > -1.0:
					# Its edge runs out into the floor.
					here += (over + 1.0) * (over + 1.0) * 0.25 if over < 1.0 else over
				ground[k] = here


static func height(ground: PackedFloat32Array, at: Vector2) -> float:
	var on := ((at + Vector2.ONE * HALF) / STEP).clampf(0.0, SIDE - 1.001)
	var i := int(on.x)
	var j := int(on.y)
	var k := j * SIDE + i
	return lerpf(lerpf(ground[k], ground[k + 1], on.x - i), lerpf(ground[k + SIDE], ground[k + SIDE + 1], on.x - i), on.y - j)

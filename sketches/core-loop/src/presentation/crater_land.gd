extends RefCounted

# The drawn ground round the very old hole. Out to the berm it is the solid bowl itself
# (src/world/old_hole_shape.gd). Past that stands the rim the old blow threw up: two broken tiers of
# wall, notched and uneven, open toward home, and the tableland behind them.
# tools/wall_bake.gd builds the rock from this, tools/crater_land.py the land beyond it.

const Shape := preload("res://src/world/old_hole_shape.gd")

# The crater draws its ground this far each way; the far land takes over there.
const HALF := 320.0
# Level of the tableland behind the rim.
const TABLE_Y := -10.0
# Nothing stands nearer than this: past it a rolling ball has left the bowl.
const WALL_FROM := 128.0
# Half the gap left in the rim for the way home, radians.
const HOME_GAP := 0.3
const SEED := 1122

static var _noise: FastNoiseLite


static func reset_for_tests() -> void:
	_noise = null


static func _wave(x: float, z: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = SEED
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		_noise.frequency = 1.0
	return _noise.get_noise_2d(x, z)


static func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var base := Shape.height(x, z)
	if r <= Shape.RIM_R + Shape.BERM_W:
		return base
	var bearing := atan2(x, z)
	var way := Vector2(sin(bearing), cos(bearing))
	# Wide swings of the wall's line, then bites a few metres across.
	var first := WALL_FROM + 3.0 + 9.0 * maxf(0.0, _wave(way.x * 2.7, way.y * 2.7) + 0.35) \
			+ 4.0 * _wave(x * 0.055, z * 0.055) + 2.0 * _wave(x * 0.17, z * 0.17)
	var tall := 22.0 + 15.0 * _wave(way.x * 4.1 + 9.0, way.y * 4.1) + 3.0 * _wave(x * 0.03, z * 0.03 + 5.0)
	var second := first + 12.0 + 8.0 * _wave(way.x * 5.3, way.y * 5.3 + 3.0) + 3.0 * _wave(x * 0.09, z * 0.09)
	var above := 11.0 + 18.0 * _wave(way.x * 3.3 - 4.0, way.y * 3.3)
	# The rim is not a ring: it has fallen in places and stands as separate tables.
	var standing := smoothstep(-0.34, -0.08, _wave(way.x * 3.9 + 21.0, way.y * 3.9))
	# The side canyon the way home leaves by.
	var gap := smoothstep(HOME_GAP * 0.75, HOME_GAP * 1.25,
			absf(bearing) + 0.09 * _wave(x * 0.06 + 40.0, z * 0.06))
	var up := maxf(5.0, tall) * gap * lerpf(0.32, 1.0, standing)
	var step := maxf(0.0, above) * gap * standing
	var h := base + (up - base) * smoothstep(first, first + 4.5, r) * gap
	h += step * smoothstep(second, second + 4.0, r)
	# Behind the rim the tables break down again to the plateau.
	var last := second + 30.0 + 55.0 * maxf(0.0, _wave(way.x * 2.2, way.y * 2.2 - 8.0) + 0.3) + 7.0 * _wave(x * 0.04, z * 0.04)
	var table := TABLE_Y + 2.5 * _wave(x * 0.018 + 3.0, z * 0.018) + 0.7 * _wave(x * 0.09, z * 0.09 + 9.0)
	var out := smoothstep(last, last + 9.0, r)
	h = lerpf(h, table, out)
	# Low buttes stand out on the tableland.
	var butte := smoothstep(0.52, 0.62, _wave(x * 0.022 - 17.0, z * 0.022 + 4.0))
	h += butte * out * gap * (7.0 + 6.0 * _wave(x * 0.05, z * 0.05))
	# Dead level at the edge: the far land meets it with fewer points and would leave pinholes in a waving one.
	var edge := maxf(absf(x), absf(z))
	h = lerpf(h, table, smoothstep(HALF - 45.0, HALF - 8.0, edge))
	return lerpf(h, TABLE_Y, smoothstep(HALF - 40.0, HALF - 8.0, edge))

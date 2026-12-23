extends "res://src/combat/island_rope.gd"

# The loose end that a plucked rope throws across the bowl: the same hemp, an eighth as thick. It runs out from the drum
# through the air while the lane warns, slaps down flat along it with the blow, whips up once more and is drawn back in.
# It is only drawn. No ball ever touches it.

# From the farthest drum to the other side of the bowl and past it.
const LONG_M := 480.0
const GIRTH := 0.13
const LINKS := 48
# How high it hangs over the lane before it falls, and how far from the drum it has reached half of that.
const AIR_M := 13.0
const FALL_S := 0.2
const LIE_S := 0.15
const WHIP_S := 0.5
const BACK_FROM_S := 0.22
const BACK_S := 0.5
const TREMBLE_M := 1.3
const LENS_M := Vector2(4, 7)

var _age := INF
var _warn := 0.0


func _init() -> void:
	name = "Lash"
	_step = 0.5
	visible = false
	build(Vector3.ZERO, Vector3.FORWARD * LONG_M)
	_paint.set_shader_parameter("girth", GIRTH)
	_paint.set_shader_parameter("lens", LENS_M)


# Along the ground from the drum. Where the bowl ends the rope ends too.
func throw(foot: Vector3, way: Vector3, terrain, warn: float) -> void:
	var points := PackedVector2Array()
	for i in LINKS + 1:
		var at := foot + way * (LONG_M * i / LINKS)
		points.append(Vector2(at.x, at.z))
	var floor_at: PackedFloat64Array = terrain.heights(points)
	var deck := PackedFloat32Array()
	var last := foot.y
	var reach := 0.0
	for i in LINKS + 1:
		# A drum out over the cloud has no ground before the bowl begins.
		if floor_at[i] > foot.y - 8.0 and is_finite(floor_at[i]):
			last = floor_at[i]
			reach = LONG_M * i / LINKS
		deck.append(last)
	_paint.set_shader_parameter("foot", foot)
	_paint.set_shader_parameter("head", foot + way * LONG_M)
	_paint.set_shader_parameter("deck", deck)
	_paint.set_shader_parameter("whole_m", maxf(reach, 20.0))
	custom_aabb = AABB(foot, Vector3.ZERO).expand(foot + way * LONG_M).grow(40.0)
	_warn = warn
	_age = 0.0
	advance(0.0)
	visible = true


func age() -> float:
	return _age


# The blow it was thrown for does not come.
func call_back() -> void:
	if _age < _warn:
		_age = _warn + LIE_S + BACK_FROM_S


func advance(delta: float) -> void:
	if _age == INF:
		return
	_age += delta
	var after := _age - _warn - LIE_S
	if after >= BACK_FROM_S + BACK_S:
		_age = INF
		visible = false
		return
	var lift := smoothstep(0.0, _warn * 0.5, _age)
	if _age > _warn - FALL_S:
		lift = 1.0 - pow(clampf((_age - _warn + FALL_S) / FALL_S, 0.0, 1.0), 1.6)
	if after > 0.0:
		lift = 0.35 * sin(PI * minf(after / WHIP_S, 1.0))
	_paint.set_shader_parameter("lift", lift * AIR_M)
	_paint.set_shader_parameter("tremble", TREMBLE_M * exp(-5.0 * after) if after > 0.0 else 0.0)
	_paint.set_shader_parameter("clock", _age)
	_paint.set_shader_parameter("run_out", smoothstep(0.0, _warn * 0.45, _age) * (1.0 - smoothstep(BACK_FROM_S, BACK_FROM_S + BACK_S, after)))

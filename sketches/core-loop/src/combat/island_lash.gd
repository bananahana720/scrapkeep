extends "res://src/combat/island_rope.gd"

# The loose end that a plucked rope throws across the bowl: the same hemp, an eighth as thick. It runs out from the drum
# along the ground and lies there writhing while the lane warns: something to jump over. Then it pulls tight, snaps with
# the blow and is drawn back in. It is only drawn. No ball ever touches it.

# From the farthest drum to the other side of the bowl and past it.
const LONG_M := 480.0
const GIRTH := 0.13
const LINKS := 48
# Slack, it swings so far to each side of its lane. So long before the blow it starts to pull tight.
const SLACK_M := 2.4
const TIGHT_S := 0.2
const LIE_S := 0.15
const BACK_FROM_S := 0.22
const BACK_S := 0.5
# With the blow it hops so high and shivers so far to each side.
const HOP_M := 0.55
const HOP_S := 0.25
const TREMBLE_M := 1.3
const SNAP_S := 0.05
const LENS_M := Vector2(4, 7)
# How high the rope stands when it lies on the ground, as the shader lays its strands.
const THICK_M := 22.4 * GIRTH

var hop_m := HOP_M
# The highest it stands above the ground just now, 0 when it is not there.
var top_m := 0.0
var _age := INF
var _warn := 0.0
var _called := INF


func _init() -> void:
	name = "Lash"
	_step = 0.5
	pennants = false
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
	_called = INF
	_age = 0.0
	advance(0.0)
	visible = true


func age() -> float:
	return _age


# The blow it was thrown for does not come: it goes back from where it is, as slack as it is.
func call_back() -> void:
	if _age < _warn:
		_called = minf(_called, _age)


func advance(delta: float) -> void:
	if _age == INF:
		return
	_age += delta
	# What it does until the blow stands still from the moment it is called back.
	var since := minf(_age, _called) - _warn
	var back := _age - minf(_called, _warn + LIE_S + BACK_FROM_S)
	if back >= BACK_S:
		_age = INF
		top_m = 0.0
		visible = false
		return
	var slack := 1.0 - smoothstep(-TIGHT_S, 0.0, since)
	var hop := hop_m * sin(PI * clampf(since / HOP_S, 0.0, 1.0))
	top_m = THICK_M + hop
	_paint.set_shader_parameter("slack", slack)
	_paint.set_shader_parameter("swing", slack * SLACK_M)
	_paint.set_shader_parameter("lift", hop)
	_paint.set_shader_parameter("tremble", TREMBLE_M * smoothstep(0.0, SNAP_S, since) * exp(-5.0 * since) if since > 0.0 else 0.0)
	_paint.set_shader_parameter("clock", _age)
	_paint.set_shader_parameter("run_out", smoothstep(0.0, _warn * 0.45, since + _warn) * (1.0 - smoothstep(0.0, BACK_S, back)))

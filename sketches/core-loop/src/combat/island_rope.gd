extends MeshInstance3D

# One of the ropes that hold the mountain: undyed hemp in three thick strands, with tarred bands. It parts in one place.
# Then one end lashes aside and is wound in by its winch, and the other springs up and hangs from the mountain.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const Paint := preload("res://assets/shaders/island_rope.gdshader")
const HEMP := "res://assets/textures/pbr/w1_mooring_rope_%s.png"
const STEP := 2.0
# From the rope's middle to its outside.
const ORBIT_AND_STRAND_M := 11.2
const SIDES := 12
const STRANDS := 3
# The middle of the picture is free this soon after the cut.
const PART_RATE := 9.0
const REEL_AFTER := 0.35
const REEL_S := 1.7
const RING_HZ := 0.85
const RING_DIES := 0.8
const SWAY_M := 9.0
# A knock that does not part it runs up to the mountain in about a second. It is only drawn, and so small that the rope
# is still where it looks.
const SHIVER_M := 1.5
const SHIVER_MPS := 95.0
const SHIVER_S := 1.1
# The rope to cut calls: light runs up it from the winch to where it can be parted, stays there and goes out.
const CALL_EVERY_S := 2.4
const CALL_RUNS_S := 1.0
const CALL_STAYS_S := 0.7
const CALL_HALF_M := 11.0
const CALL_LIGHT := 1.5
# Over a winch the strands draw together and go down through the hole in its lid, which is 4.35 m to its rim. So high over
# the foot are the lid, the place from where the rope is as thick as ever, and the one from where it runs straight.
const LID_M := 4.6
const FULL_M := 14.6
const STRAIGHT_M := 20.0
# So much of its thickness is left in the hole.
const SLIM := 0.3

var parted := false
var shiver_m := SHIVER_M
var _step := STEP
var _paint := ShaderMaterial.new()
var _length := 0.0
var _buried := 0.0
var _reel_s := REEL_S
var _foot := Vector3.ZERO
var _head := Vector3.ZERO
var _side := Vector3.RIGHT
var _since := 0.0
var _ringing := INF
var _ring := Vector3.ZERO
var _pluck := Vector3.ZERO
var _shiver := Vector3.ZERO
var _shivers := INF
var _knocked_m := 0.0
var _calls := false
var _call_s := 0.0


# `wound`: a winch stands at its foot. `down_to`: without one it runs on along its line to this height, out of sight.
func build(foot: Vector3, head: Vector3, wound := false, down_to := INF) -> void:
	_foot = foot
	_head = head
	_length = foot.distance_to(head)
	_side = (head - foot).slide(Vector3.UP).normalized().cross(Vector3.UP)
	_paint.shader = Paint
	_paint.set_shader_parameter("foot", foot)
	_paint.set_shader_parameter("head", head)
	_paint.set_shader_parameter("cut_m", _length * 2.0)
	_paint.set_shader_parameter("aside", _side)
	_paint.set_shader_parameter("neck", Vector4(LID_M, FULL_M, STRAIGHT_M, SLIM) if wound else Vector4.ZERO)
	_paint.set_shader_parameter("call_paint", Palette.LEDGER_CREAM)
	_paint.set_shader_parameter("hemp", load(HEMP % "albedo"))
	_paint.set_shader_parameter("relief", load(HEMP % "normal"))
	_paint.set_shader_parameter("grain", load(HEMP % "roughness"))
	if not wound and down_to < foot.y:
		_buried = ceilf((foot.y - down_to) / (head.y - foot.y) * _length / STEP) * STEP
	_paint.set_shader_parameter("buried", _buried)
	mesh = _strands(_length, _step, _buried)
	material_override = _paint
	# Both loose ends stay inside this, wherever they whip.
	custom_aabb = AABB(foot, Vector3.ZERO).expand(head).grow(_length * 0.9).merge(AABB(low_end(), Vector3.ZERO).grow(ORBIT_AND_STRAND_M))


# Where the drawn rope ends, down there.
func low_end() -> Vector3:
	return _foot + (_foot - _head) / _length * _buried


# From `below` metres under its foot to its head.
static func _strands(length: float, step: float, below := 0.0) -> ArrayMesh:
	var rows := ceili((length + below) / step) + 1
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var round_uv := PackedVector2Array()
	var lay := PackedVector2Array()
	var faces := PackedInt32Array()
	for k in STRANDS:
		var first := points.size()
		for r in rows:
			for i in SIDES + 1:
				points.append(Vector3(0.0, minf(r * step - below, length), 0.0))
				normals.append(Vector3.UP)
				round_uv.append(Vector2(float(i) / SIDES, 0.0))
				lay.append(Vector2(TAU * k / STRANDS, 0.0))
		for r in rows - 1:
			for i in SIDES:
				var a := first + r * (SIDES + 1) + i
				var b := a + SIDES + 1
				faces.append_array([a, a + 1, b, b, a + 1, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = round_uv
	arrays[Mesh.ARRAY_TEX_UV2] = lay
	arrays[Mesh.ARRAY_INDEX] = faces
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# How much of its thickness a rope on a winch has so high over its foot. The shader's `thick` says the same.
static func thickness(high: float) -> float:
	return lerpf(SLIM, 1.0, pow(clampf(inverse_lerp(LID_M, FULL_M, high), 0.0, 1.0), 2.4))


# How far beside its foot it is there, when the straight line goes `steep` metres aside for each metre up. The shader's
# `line` says the same.
static func beside(high: float, steep: float) -> float:
	if high >= STRAIGHT_M:
		return steep * high
	var span := STRAIGHT_M - LID_M
	var t := clampf((high - LID_M) / span, 0.0, 1.0)
	return steep * ((3.0 - 2.0 * t) * t * t * STRAIGHT_M + (t - 1.0) * t * t * span)


# The mountain holds its upper end here.
func hold_at(end: Vector3) -> void:
	_paint.set_shader_parameter("carried", end - _head)


# The middle of the drawn rope at this height while its upper end is held at `end`. The shader's `line` says the same.
func middle_at(height: float, end: Vector3) -> Vector3:
	var pull := end - _head
	var rise := _head.y - _foot.y
	var share := clampf((height - _foot.y) / rise, 0.0, 1.0)
	for k in 5:
		var off := _foot.y + rise * share + pull.y * share * share * share - height
		share = clampf(share - off / maxf(rise + 3.0 * pull.y * share * share, 0.25 * rise), 0.0, 1.0)
	return _foot.lerp(_head, share) + pull * share * share * share


# How the rope leaves an end that is held here: along its own curve, and once it has parted straight down.
func way_up(end: Vector3) -> Vector3:
	var held := ((_head - _foot) / _length + (end - _head) * 3.0 / _length).normalized()
	return held.slerp(Vector3.UP, 1.0 - exp(-PART_RATE * _since)) if parted else held


func bend(displacement: Vector3) -> void:
	_pluck = displacement


# The jerk that goes through a rope when another one parts.
func jerk(displacement: Vector3) -> void:
	_ring = displacement
	_ringing = 0.0


# Knocked at this height and not parted: a shiver runs up from there, to where it can be parted. Not for a player who
# wants less motion.
func shiver(at: Vector3, way: Vector3) -> void:
	if MotionPrefs.reduced_motion:
		return
	_shiver = way * shiver_m
	_shivers = 0.0
	_knocked_m = clampf(inverse_lerp(_foot.y, _head.y, at.y), 0.0, 1.0) * _length


# Whether this is the rope to go for now.
func beckon(on: bool) -> void:
	if on != _calls:
		_calls = on
		_call_s = 0.0


# Where the light is up the rope, half its length and its strength. Reduced motion: it stays where the rope can be parted.
func call_light() -> Vector3:
	var goal := _length * 0.5
	if not _calls or parted:
		return Vector3.ZERO
	var light := FlashGuard.info(CALL_LIGHT) if FlashGuard.on else CALL_LIGHT
	if MotionPrefs.reduced_motion:
		return Vector3(goal, CALL_HALF_M, light * 0.6)
	var on := smoothstep(0.0, 0.25, _call_s) * (1.0 - smoothstep(CALL_RUNS_S + 0.3, CALL_RUNS_S + CALL_STAYS_S, _call_s))
	return Vector3(goal * smoothstep(0.0, CALL_RUNS_S, _call_s), CALL_HALF_M, light * on)


# How far up the rope the shiver is, or -1.
func shiver_at() -> float:
	return _knocked_m + SHIVER_MPS * _shivers if _shivers < SHIVER_S else -1.0


# Parts at this height. The lower end goes to the side the ball did not come through.
func part(at: Vector3) -> void:
	parted = true
	_since = 0.0
	var share := clampf(inverse_lerp(_foot.y, _head.y, at.y), 0.08, 0.92)
	# In the middle of a ring of faces, so that the whole ring is left out.
	var cut := floorf(share * _length / STEP) * STEP + STEP * 0.5
	_paint.set_shader_parameter("cut_m", cut)
	# A longer end goes as fast as a short one, and so takes longer.
	_reel_s = REEL_S * (cut + _buried) / cut
	var middle := _foot.lerp(_head, share)
	_paint.set_shader_parameter("aside", _side if (at - middle).dot(_side) < 0.0 else -_side)


func advance(delta: float) -> void:
	var ring := Vector3.ZERO
	if _ringing < 6.0:
		_ringing += delta
		ring = _ring * sin(TAU * RING_HZ * _ringing) * exp(-RING_DIES * _ringing)
	_paint.set_shader_parameter("pluck", _pluck + ring)
	_call_s = fmod(_call_s + delta, CALL_EVERY_S)
	_paint.set_shader_parameter("call", call_light())
	if _shivers < SHIVER_S:
		_shivers += delta
		var throw := _shiver * smoothstep(0.0, 0.08, _shivers) * (1.0 - smoothstep(0.5 * SHIVER_S, SHIVER_S, _shivers))
		_paint.set_shader_parameter("shiver", Vector4(throw.x, throw.y, throw.z, maxf(0.0, _knocked_m + SHIVER_MPS * _shivers)))
	if not parted:
		return
	_since += delta
	_paint.set_shader_parameter("open", 1.0 - exp(-PART_RATE * _since))
	_paint.set_shader_parameter("fall", smoothstep(REEL_AFTER, REEL_AFTER + REEL_S, _since))
	_paint.set_shader_parameter("wound", smoothstep(REEL_AFTER, REEL_AFTER + _reel_s, _since))
	_paint.set_shader_parameter("sway", _side * SWAY_M * sin(TAU * 0.3 * _since) * exp(-0.25 * _since))

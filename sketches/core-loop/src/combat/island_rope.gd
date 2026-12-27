extends MeshInstance3D

# One of the ropes that hold the mountain: undyed hemp in three thick strands, with tarred bands. It parts in one place.
# Then one end lashes aside and is wound in by its winch, and the other springs up and hangs from the mountain.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EvenFade := preload("res://src/core/even_fade.gd")
const Paint := preload("res://assets/shaders/island_rope.gdshader")
# What melts away before the lens is drawn over the rest: first its depth, then its colour, both after the ball's glass.
# The rope that is whole runs towards the lens and thins on the way, so what is seen less lies before what is seen more. It
# is drawn in that order, by these shares, and a length that is nearly gone never cuts a hole into the one behind it.
const MELT_STEPS := [1.0, 0.7, 0.4, 0.15, 0.0]
const MELTS := [preload("res://assets/shaders/island_rope_melts_depth.gdshader"), preload("res://assets/shaders/island_rope_melts.gdshader")]
const SAIL := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png"
const HEMP := "res://assets/textures/pbr/w1_mooring_rope_%s.png"
const STEP := 2.0
# A length whose outside is nearer to the lens than the first is not drawn, and from the second on it is whole: a rope that
# holds, and the two ends of one that has parted.
const LENS_HOLDS := Vector2(2.0, 8.0)
const LENS_PARTED := Vector2(17.0, 30.0)
const LENS_TURNS_S := 0.25
# A rope that holds gives way as one piece from foot to head, like a hoop. A rope the ball flies at stays whole until it is
# struck, so the player sees what is struck. One the ball only passes would fill the picture: it is thin when its outside
# is nearer to the lens than the first of these, and whole from the second on. One that hides the ball is thin too, and
# whole again so far beside the line of sight.
const THINS_M := Vector2(20.0, 32.0)
const HIDES_M := 5.0
const LEFT := 0.16
const THINS_S := 0.25
const BALL_M := 0.9
# Nothing of it melts while the lens is farther from its straight line than this and it does not lie before the ball. A
# rope that is not cut never swings so far.
const MELTS_WITHIN_M := 90.0
# The ball flies at it when its way comes within the first of these of the rope's outside, and passes it again beyond the
# second, so a way along the edge never flickers. So many metres of its way count.
const STRUCK_WITHIN_M := Vector2(2.0, 4.0)
const LOOKS_AHEAD_M := 60.0
const PIECES := 12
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
# The rope to cut is taut and trembles, and a thick place runs up it like a swallowed lump. The other ropes sag and hang
# still. island_rope.gdshaderinc has RUN_S and LUMP too. The next
# lump is out of the winch before the last one goes into the eye, so one is always to be seen.
const EVERY_S := 1.7
const RUN_S := 2.2
const SAG_M := 10.0
const TIGHTENS_S := 1.8
# The lump: how much thicker the rope is in its middle, and how far from there it is still a good third of that.
const LUMP := 0.6
const LUMP_M := 10.0
# Pennants of sailcloth are tied along every rope: limp on a slack one, and on the one to cut each flips over as the
# lump passes it. From where to where, how far apart, and by how much each is tied further round.
const CLOTH_FROM_M := 28.0
const CLOTH_TO_END_M := 24.0
const CLOTH_EVERY_M := 13.0
const CLOTH_TURN := 1.571
const CLOTH_FIRST_TURN := 0.785
const CLOTH_FOLDS := 8
# Over a winch the strands draw together and go down through the hole in its lid, which is 4.35 m to its rim. So high over
# the foot are the lid, the place from where the rope is as thick as ever, and the one from where it runs straight.
const LID_M := 4.6
const FULL_M := 14.6
const STRAIGHT_M := 20.0
# So much of its thickness is left in the hole.
const SLIM := 0.3

static var _laid := {}

var parted := false
var shiver_m := SHIVER_M
var pennants := true
var _step := STEP
var _paint := ShaderMaterial.new()
var _melts: Array[ShaderMaterial] = []
# What the paints hold. Only what has changed is sent to them.
var _painted := {}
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
var every_s := EVERY_S:
	set(value):
		every_s = value
		_set_paints("every_s", value)
# How long the foremost lump has been on its way.
var _call_s := 0.0
var _alive := 0.0
var _clock := 0.0
var _droop := Vector3.ZERO
var _wound := false
var _passed := false
var _ball := Vector3.INF
# How far the lens' two distances have gone over from the first pair to the second.
var _opens := 0.0
# How far it has given way as a whole, from 0 to 1, in even steps for the eye.
var _gives := 0.0


# `wound`: a winch stands at its foot. `down_to`: without one it runs on along its line to this height, out of sight.
func build(foot: Vector3, head: Vector3, wound := false, down_to := INF) -> void:
	_foot = foot
	_head = head
	_length = foot.distance_to(head)
	_side = (head - foot).slide(Vector3.UP).normalized().cross(Vector3.UP)
	_droop = Vector3.DOWN.slide((head - foot).normalized()).normalized() * SAG_M
	_wound = wound
	_paint.shader = Paint
	for i in (MELT_STEPS.size() - 1) * MELTS.size():
		var melt := ShaderMaterial.new()
		var step := i / MELTS.size()
		melt.shader = MELTS[i % MELTS.size()]
		melt.set_shader_parameter("melt_share", Vector2(MELT_STEPS[step + 1], MELT_STEPS[step]))
		melt.render_priority = i + 1
		if i > 0:
			_melts[-1].next_pass = melt
		_melts.append(melt)
	_set_paints("lens", LENS_HOLDS)
	_set_paints("all_seen", 1.0)
	_set_paints("every_s", every_s)
	_set_paints("sag", _droop)
	_set_paints("sail", load(SAIL))
	_set_paints("foot", foot)
	_set_paints("head", head)
	_set_paints("cut_m", _length * 2.0)
	_set_paints("aside", _side)
	_set_paints("neck", Vector4(LID_M, FULL_M, STRAIGHT_M, SLIM) if wound else Vector4.ZERO)
	_set_paints("hemp", load(HEMP % "albedo"))
	_set_paints("relief", load(HEMP % "normal"))
	_set_paints("grain", load(HEMP % "roughness"))
	if not wound and down_to < foot.y:
		_buried = ceilf((foot.y - down_to) / (head.y - foot.y) * _length / STEP) * STEP
	_set_paints("buried", _buried)
	if pennants:
		mesh = _mesh_of(strands(_length, _step, _buried))
		_tie_pennants(mesh, _length)
	else:
		mesh = _plain(_length, _step, _buried)
	material_override = _paint
	# Both loose ends stay inside this, wherever they whip.
	custom_aabb = AABB(foot, Vector3.ZERO).expand(head).grow(_length * 0.9).merge(AABB(low_end(), Vector3.ZERO).grow(ORBIT_AND_STRAND_M))
	_warm()


# What melts is compiled before the lens comes near: a view that stands in the world undrawn does that.
func _warm() -> void:
	for paint: ShaderMaterial in _melts.slice(0, MELTS.size()):
		var view := MeshInstance3D.new()
		view.mesh = mesh
		view.material_overlay = paint
		view.visible = false
		add_child(view)


# Whether it is near enough to the lens, or to the line from there to the ball, for some of it to melt.
func _look() -> void:
	var lens := get_viewport().get_camera_3d() if is_inside_tree() else null
	var near := parted
	if lens != null and not near:
		var eye := lens.global_position
		var reach := MELTS_WITHIN_M + (eye.distance_to(_ball) if _ball.is_finite() else 0.0)
		near = eye.distance_to(Geometry3D.get_closest_point_to_segment(eye, low_end(), _head)) < reach
	_melt(near)


# What melts is told where the rope is only while it is worn.
func _melt(on: bool) -> void:
	if on == (material_overlay != null):
		return
	material_overlay = _melts[0] if on else null
	if on:
		for what: StringName in _painted:
			for paint in _melts:
				paint.set_shader_parameter(what, _painted[what])


func _set_paints(what: StringName, value: Variant) -> void:
	if _painted.has(what) and _painted[what] == value:
		return
	_painted[what] = value
	_paint.set_shader_parameter(what, value)
	if material_overlay != null:
		for paint in _melts:
			paint.set_shader_parameter(what, value)


# Where the drawn rope ends, down there.
func low_end() -> Vector3:
	return _foot + (_foot - _head) / _length * _buried


# A rope with nothing tied to it is laid once, however many of that length there are.
static func _plain(length: float, step: float, below: float) -> ArrayMesh:
	var key := [length, step, below]
	if not _laid.has(key):
		_laid[key] = _mesh_of(strands(length, step, below))
	return _laid[key]


# One that was laid ahead by strands(), on a worker.
static func keep(length: float, step: float, arrays: Array) -> void:
	if not _laid.has([length, step, 0.0]):
		_laid[[length, step, 0.0]] = _mesh_of(arrays)


static func reset_for_tests() -> void:
	_laid.clear()


static func _mesh_of(arrays: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# From `below` metres under its foot to its head.
static func strands(length: float, step: float, below := 0.0) -> Array:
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
	return arrays


# Each is a strip along x from 0 to 1 and across z from -1 to 1, seen from both sides. The shader hangs it on the rope at
# the height y, at the angle UV2.x round it.
static func _tie_pennants(to: ArrayMesh, length: float) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var across := PackedVector2Array()
	var tied := PackedVector2Array()
	var faces := PackedInt32Array()
	var high := CLOTH_FROM_M
	while high < length - CLOTH_TO_END_M:
		var first := points.size()
		for i in CLOTH_FOLDS + 1:
			for side: float in [-1.0, 0.0, 1.0]:
				points.append(Vector3(float(i) / CLOTH_FOLDS, high, side))
				normals.append(Vector3.UP)
				across.append(Vector2(0.0, side))
				tied.append(Vector2(fposmod(CLOTH_FIRST_TURN + roundf((high - CLOTH_FROM_M) / CLOTH_EVERY_M) * CLOTH_TURN, TAU), 1.0))
		for i in CLOTH_FOLDS:
			for half in 2:
				var a := first + 3 * i + half
				faces.append_array([a, a + 1, a + 3, a + 3, a + 1, a + 4, a, a + 3, a + 1, a + 3, a + 4, a + 1])
		high += CLOTH_EVERY_M
	if faces.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = across
	arrays[Mesh.ARRAY_TEX_UV2] = tied
	arrays[Mesh.ARRAY_INDEX] = faces
	to.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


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
	_set_paints("carried", end - _head)


# The middle of the drawn rope at this height while its upper end is held at `end`. The shader's `middle` says the same.
func middle_at(height: float, end: Vector3) -> Vector3:
	var pull := end - _head
	var rise := _head.y - _foot.y
	var share := clampf((height - _foot.y) / rise, 0.0, 1.0)
	for k in 5:
		var off := _foot.y + rise * share + pull.y * share * share * share + _sag(share).y - height
		var steep := rise + 3.0 * pull.y * share * share + _droop.y * (1.0 - _tight()) * 6.75 * (1.0 - share) * (1.0 - 3.0 * share)
		share = clampf(share - off / maxf(steep, 0.25 * rise), 0.0, 1.0)
	return _foot.lerp(_head, share) + pull * share * share * share + _sag(share)


# How far it hangs beside its straight line at this height.
func sag_at(height: float) -> Vector3:
	return _sag(clampf(inverse_lerp(_foot.y, _head.y, height), 0.0, 1.0))


func _sag(share: float) -> Vector3:
	var held := smoothstep(LID_M, STRAIGHT_M, share * (_head.y - _foot.y)) if _wound else 1.0
	return _droop * (1.0 - _tight()) * 6.75 * share * (1.0 - share) * (1.0 - share) * held


func _tight() -> float:
	return smoothstep(0.0, 1.0, _alive)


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
	if on and not _calls:
		_call_s = 0.0
	_calls = on


# From 0, slack and still, to 1, taut and trembling.
func alive() -> float:
	return _tight()


# How high the foremost lump that runs up it is, or -INF while none does. Reduced motion: it runs nowhere.
func lump_height() -> float:
	if not _calls or parted or MotionPrefs.reduced_motion or _call_s < 0.0:
		return -INF
	return lerpf(_foot.y, _head.y, _call_s / RUN_S)


# How much thicker than ever the lumps make the rope at this height. The shader's `lumps` says the same.
func swell_at(height: float) -> float:
	var share := inverse_lerp(_foot.y, _head.y, height)
	if MotionPrefs.reduced_motion:
		return 1.0 + LUMP * _tight() * _lump(share - 0.5)
	var swell := 0.0
	for since: float in [_call_s, _call_s - every_s]:
		if since >= 0.0:
			swell += _lump(share - since / RUN_S)
	return 1.0 + LUMP * _tight() * swell


func _lump(past: float) -> float:
	return exp(-pow(past * _length / LUMP_M, 2.0))


func _pull(delta: float) -> void:
	_alive = move_toward(_alive, 1.0 if _calls and not parted else 0.0, delta / TIGHTENS_S)
	_call_s += delta
	while _call_s >= RUN_S:
		_call_s -= every_s
	_clock = fmod(_clock + delta, TAU)
	var still := MotionPrefs.reduced_motion
	# A slack rope shows nothing of all this.
	_set_paints("pull", Vector4(0.0 if still else _call_s, _tight(), _clock, 1.0 if still else 0.0) if _alive > 0.0 else Vector4.ZERO)
	_set_paints("sag", _droop * (1.0 - _tight()))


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
	_set_paints("cut_m", cut)
	# A longer end goes as fast as a short one, and so takes longer.
	_reel_s = REEL_S * (cut + _buried) / cut
	var middle := _foot.lerp(_head, share)
	_set_paints("aside", _side if (at - middle).dot(_side) < 0.0 else -_side)


# Where the ball is, and which way it moves.
func heed(ball: Vector3, way: Vector3) -> void:
	_ball = ball
	_passed = parted or how_near(ball, way) > ORBIT_AND_STRAND_M + (STRUCK_WITHIN_M.x if _passed else STRUCK_WITHIN_M.y)


# How near to the rope's middle the ball's way comes, or where it lies when it does not move.
func how_near(ball: Vector3, way: Vector3) -> float:
	var end := ball + way.normalized() * LOOKS_AHEAD_M
	var least := INF
	var from := _foot
	for piece in PIECES:
		var share := (piece + 1) / float(PIECES)
		var to := _foot.lerp(_head, share) + _sag(share)
		var pair := Geometry3D.get_closest_points_between_segments(ball, end, from, to)
		least = minf(least, pair[0].distance_to(pair[1]))
		from = to
	return least


# How much of the whole rope is seen.
func seen() -> float:
	return EvenFade.seen(_gives, LEFT)


# How far it has given way as a whole.
func gives() -> float:
	return _gives


func _give_way(delta: float) -> void:
	if parted and _opens < 1.0:
		_opens = move_toward(_opens, 1.0, delta / LENS_TURNS_S)
		_set_paints("lens", LENS_HOLDS.lerp(LENS_PARTED, _opens))
	# A blow that slows the game does not slow the lens.
	_gives = move_toward(_gives, _in_the_way(), delta / maxf(Engine.time_scale, 0.001) / THINS_S)
	_set_paints("all_seen", seen())


# How far it is to give way as a whole, seen from where the lens is.
func _in_the_way() -> float:
	if parted or material_overlay == null:
		return 0.0
	var eye := get_viewport().get_camera_3d().global_position
	var ball := _ball if _ball.is_finite() else eye
	var open := 0.0
	var from := _foot
	for piece in PIECES:
		var share := (piece + 1) / float(PIECES)
		var to := _foot.lerp(_head, share) + _sag(share)
		var thick := ORBIT_AND_STRAND_M * (thickness(to.y - _foot.y) if _wound else 1.0)
		if _passed:
			var off := eye.distance_to(Geometry3D.get_closest_point_to_segment(eye, from, to)) - thick
			open = maxf(open, 1.0 - smoothstep(THINS_M.x, THINS_M.y, off))
		# Beside the ball or behind it the rope hides nothing.
		var pair := Geometry3D.get_closest_points_between_segments(eye, ball, from, to)
		var before := smoothstep(0.0, BALL_M + thick, pair[0].distance_to(ball))
		open = maxf(open, before * (1.0 - smoothstep(0.0, HIDES_M, pair[0].distance_to(pair[1]) - thick)))
		from = to
	return open


func advance(delta: float) -> void:
	_look()
	_give_way(delta)
	var ring := Vector3.ZERO
	if _ringing < 6.0:
		_ringing += delta
		ring = _ring * sin(TAU * RING_HZ * _ringing) * exp(-RING_DIES * _ringing)
	_set_paints("pluck", _pluck + ring)
	_pull(delta)
	if _shivers < SHIVER_S:
		_shivers += delta
		var throw := _shiver * smoothstep(0.0, 0.08, _shivers) * (1.0 - smoothstep(0.5 * SHIVER_S, SHIVER_S, _shivers))
		_set_paints("shiver", Vector4(throw.x, throw.y, throw.z, maxf(0.0, _knocked_m + SHIVER_MPS * _shivers)))
	if not parted:
		return
	_since += delta
	_set_paints("open", 1.0 - exp(-PART_RATE * _since))
	_set_paints("fall", smoothstep(REEL_AFTER, REEL_AFTER + REEL_S, _since))
	_set_paints("wound", smoothstep(REEL_AFTER, REEL_AFTER + _reel_s, _since))
	_set_paints("sway", _side * SWAY_M * sin(TAU * 0.3 * _since) * exp(-0.25 * _since))

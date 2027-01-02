extends Node3D

# What a blow that counts leaves of the first park's Warden. The shell breaks where it was hit in the very next picture,
# a third of it leaves with the blow and sticks high in the wall of the dam, where every later run-up sees it. The drum
# folds round the blow, swings, and hangs askew for the rest of the fight.
# A picture only: nothing here is solid, takes health or touches the ball. How hard the blow was changes only its look.

const Torn := preload("res://assets/models/world_one/dw_eye_drum_torn.glb")
const Broken := preload("res://assets/textures/pbr/nb3_w1_dam_concrete_albedo.png")
const BrokenNormal := preload("res://assets/textures/pbr/nb3_w1_dam_concrete_normal.png")
const BrokenRough := preload("res://assets/textures/pbr/nb3_w1_dam_concrete_roughness.png")
const BossModel := preload("res://src/boss/boss_model.gd")
const Fx := preload("res://src/presentation/fx_library.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const BLOWS := 2
# A blow from a ball this slow throws the least about, and from one this fast the most.
const SOFT_MPS := 12.0
const HARD_MPS := 32.0
# The side a piece tears off, in the drum's own plane, from its right hand up, in degrees.
const SIDE: Dictionary[int, float] = {1: 28.0, 2: 130.0}
# Where the axle it came off comes to lie, from the Warden's home, and the way its outside faces there: half sunk in the
# sloping wall behind the gates, beside them in the picture of every run-up.
const STICKS: Dictionary[int, Vector3] = {1: Vector3(46.0, 21.8, 47.6), 2: Vector3(-46.0, 21.8, 47.6)}
const FACES: Dictionary[int, Vector3] = {1: Vector3(-0.35, 0.5, -0.79), 2: Vector3(0.35, 0.5, -0.79)}
# The wall's own slope, and how deep behind its face the axle lies.
const WALL := Vector3(0.0, 0.64, -0.768)
const DEEP_M := 3.4
# The broken place it sticks in: its points reach out this far, short and long ones in turn.
const SCAR_M := Vector2(4.6, 8.2)
const SCAR_POINTS := 22
# The wall keeps how hard each blow was: its broken place as wide and as high as the first for the softest, and as the
# second for the hardest. It grows along the slope, which ends ten metres above and below.
const SCAR_SOFT := Vector3(0.7, 0.8, 0.8)
const SCAR_HARD := Vector3(2.4, 1.25, 1.25)
const FLIES_S := Vector2(1.0, 0.75)
const TURNS := 1
const ARC := 5.0
# The hole takes the slats with it: what is left of them covers only the eye.
const SLATS_LEFT := 0.74
# How he hangs after each blow, and how far he folds and swings before he settles there.
const HANGS := {0: 0.0, 1: deg_to_rad(12.0), 2: deg_to_rad(-10.0)}
const FOLDS := deg_to_rad(34.0)
const SWING_S := 1.15
const CALMS := 1.5
# After the hush he answers with his own horn. The lamps count only later.
const ANSWERS_S := 1.9
# The blow carries him on before the rider, who rolls through below while he swings back overhead. His next place is
# behind them or far above, where no picture would show what was done to him.
const SWINGS_S := 1.4
# So far, and so much farther for each metre a second the ball has, for he leaves faster than it comes.
const SWINGS_M := 8.0
const SWINGS_MORE_S := 0.35
const SWINGS_MOST_M := 20.0
const ROPE_M := 24.0
const CLIMBS_M := 6.0
# The lens of a fast rider comes through under him while he swings back: he goes over it at this height, and begins to
# climb this far before it.
const OVER_LENS_M := 8.5
const LENS_FROM_M := 14.0
const LENS_IN_S := 0.35
const LENS_UNTIL_S := 1.5
const HOME_FROM_S := 0.95
const HOME_S := 1.9
const NOSE_UP := 0.8
const RUST := Color("a8562f")
const SPARK := Color("ffc078")
const STONE := Color("b9b4a6")
const HOLE := Color("1d1915")
const CHIPPED := Color("9a8d79")

var lost := 0
var _core: Node3D
var _play: Callable
var _whole: Array[Node3D] = []
# By blow: what stands in for the whole drum after it, and the piece that flew.
var _left: Dictionary[int, Array] = {}
var _pieces: Dictionary[int, Node3D] = {}
var _scars: Dictionary[int, MeshInstance3D] = {}
var _flying := 0
var _flown := 0.0
var _force := 0.0
var _from := Transform3D()
var _since := INF
var _way := Vector3.BACK
var _reach := 0.0


# 0 for a ball that only just gets up there, 1 for one at full tilt. `line` is the share of a fine line it comes from.
static func force(speed: float, line := 0.0) -> float:
	return clampf(inverse_lerp(SOFT_MPS, HARD_MPS, speed) + 0.5 * line, 0.0, 1.0)


func build(core: Node3D, whole: Array[Node3D], coat: BaseMaterial3D, face: BaseMaterial3D, play: Callable) -> void:
	name = "Torn"
	_core = core
	_whole = whole
	_play = play
	var open_coat := _both_sides(coat)
	var open_face := _both_sides(face)
	var parts := Torn.instantiate() as Node3D
	core.add_child(parts)
	for n in range(1, BLOWS + 1):
		var left: Array[Node3D] = []
		for kind: String in ["Hull", "Dial", "Works"]:
			var part := parts.find_child("%s_%d" % [kind, n], true, false) as MeshInstance3D
			if kind == "Works":
				BossModel.colour_view(part)
			else:
				part.material_override = open_coat if kind == "Hull" else open_face
			part.visible = false
			left.append(part)
		_left[n] = left
		var piece := Node3D.new()
		piece.name = "Piece_%d" % n
		add_child(piece)
		for kind: String in ["Cheek", "Face"]:
			var part := parts.find_child("%s_%d" % [kind, n], true, false) as MeshInstance3D
			part.reparent(piece, false)
			part.material_override = open_coat if kind == "Cheek" else open_face
		piece.visible = false
		_pieces[n] = piece
		_scars[n] = _scar(n)


# A dark star of broken stone flat on the wall, so that the piece sits in the dam and does not hang before it.
func _scar(n: int) -> MeshInstance3D:
	var right := Vector3.UP.cross(WALL).normalized()
	var up := WALL.cross(right)
	var star := SurfaceTool.new()
	star.begin(Mesh.PRIMITIVE_TRIANGLES)
	star.set_normal(WALL)
	var rim: Array[Vector3] = []
	for i in SCAR_POINTS:
		var far := SCAR_M.x if i % 2 == 0 else lerpf(SCAR_M.x, SCAR_M.y, 0.5 + 0.5 * sin(i * 2.7 + n))
		var at := TAU * i / SCAR_POINTS
		rim.append((right * cos(at) + up * sin(at)) * far)
	for i in SCAR_POINTS:
		for corner: Vector3 in [Vector3.ZERO, rim[(i + 1) % SCAR_POINTS], rim[i]]:
			star.set_color(HOLE if corner == Vector3.ZERO else CHIPPED)
			star.add_vertex(corner)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.albedo_texture = Broken
	paint.normal_enabled = true
	paint.normal_texture = BrokenNormal
	paint.normal_scale = 2.0
	paint.roughness_texture = BrokenRough
	paint.uv1_triplanar = true
	paint.uv1_scale = Vector3.ONE * 0.3
	var scar := MeshInstance3D.new()
	scar.name = "Scar_%d" % n
	scar.mesh = star.commit()
	scar.material_override = paint
	scar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scar.position = STICKS[n] + WALL * (DEEP_M + 0.15)
	scar.visible = false
	add_child(scar)
	return scar


static func _both_sides(paint: BaseMaterial3D) -> BaseMaterial3D:
	var open := paint.duplicate() as BaseMaterial3D
	open.cull_mode = BaseMaterial3D.CULL_DISABLED
	return open


# The `n`th blow that counts, from a ball that comes with `velocity`. `line` is the share of a fine line it comes from.
func tear(n: int, velocity: Vector3, line := 0.0) -> void:
	if n < 1 or n > BLOWS:
		return
	_land()
	lost = n
	var flat := velocity.slide(Vector3.UP)
	var how_hard := force(flat.length(), line)
	_force = how_hard
	_since = 0.0
	_way = flat.normalized() if flat.length() > 0.1 else Vector3.BACK
	_reach = minf(SWINGS_M + SWINGS_MORE_S * flat.length(), SWINGS_MOST_M)
	for part in _whole:
		part.visible = false
	for k: int in _left:
		for part: Node3D in _left[k]:
			part.visible = k == n
	_flying = n
	_flown = 0.0
	_from = _core.global_transform
	var piece: Node3D = _pieces[n]
	piece.global_transform = _from
	piece.visible = true
	var out := side(n)
	var at := _core.global_position + out * 4.0
	_play.call("boiler_burst", at, 0.72 - 0.12 * how_hard, 4.0 + 4.0 * how_hard)
	_play.call("chain_crash", at, 0.7, 4.0 + 3.0 * how_hard)
	var _chips := Fx.burst(get_parent_node_3d(), "plate_chunks", at, 8 + roundi(8.0 * how_hard), RUST, out + Vector3.BACK, true)
	var _sparks := Fx.burst(get_parent_node_3d(), "brass_spark", at, 6 + roundi(10.0 * how_hard), SPARK, out, true)
	var _scraps := Fx.burst(get_parent_node_3d(), "crack_debris", at, 12 + roundi(20.0 * how_hard), Color.TRANSPARENT, Vector3.BACK + Vector3.UP * 0.5, true)


# Which way the `n`th piece leaves the drum.
func side(n: int) -> Vector3:
	var at := deg_to_rad(SIDE[n])
	return (_core.global_basis * Vector3(cos(at), sin(at), 0.0)).normalized()


# How far he hangs askew now, for the drum to be turned by.
func lean() -> float:
	var rest: float = HANGS[lost]
	if _since == INF:
		return rest
	var was: float = HANGS[maxi(lost - 1, 0)]
	var calm := exp(-CALMS * _since)
	if MotionPrefs.reduced_motion:
		return lerpf(rest, was, calm)
	# It folds towards the side that was struck first and settles last.
	return lerpf(rest, was, calm * cos(TAU * _since / SWING_S)) \
		- signf(rest) * FOLDS * (0.6 + 0.4 * _force) * calm * sin(TAU * _since / SWING_S)


# Whether the last blow still carries him.
func swings() -> bool:
	return _since < HOME_S


# Where he is drawn on his way from the blow to `place`, where he hangs next.
func carried(place: Vector3) -> Vector3:
	if not swings():
		return place
	var swing := _reach * sin(PI * minf(_since / SWINGS_S, 1.0))
	var high := ROPE_M - sqrt(ROPE_M * ROPE_M - swing * swing) + CLIMBS_M * smoothstep(0.5, 1.1, _since)
	var at := (_from.origin + _way * swing + Vector3.UP * high).lerp(place, settled())
	var lens := get_viewport().get_camera_3d()
	if lens != null:
		# In and out by degrees, for a player who looks steeply down has the lens over him from the start.
		var lifts := smoothstep(0.0, LENS_IN_S, _since) * (1.0 - smoothstep(LENS_UNTIL_S, HOME_S, _since))
		at.y = lerpf(at.y, maxf(at.y, _over(lens.global_position, at)), lifts)
	return at


# How high he has to be at `at` to clear the lens with his whole shell.
static func _over(lens: Vector3, at: Vector3) -> float:
	var off := minf((at - lens).slide(Vector3.UP).length() / LENS_FROM_M, 1.0)
	return lens.y + OVER_LENS_M * (1.0 - off * off) - OVER_LENS_M * off * off


# What of his next pose he already takes: none while he swings, all once he is home.
func settled() -> float:
	return smoothstep(HOME_FROM_S, HOME_S, _since)


# How far the blow from below has tipped his face up.
func tipped() -> float:
	if _since >= SWINGS_S or MotionPrefs.reduced_motion:
		return 0.0
	return NOSE_UP * sin(PI * _since / SWINGS_S) * exp(-_since)


func pose(dt: float) -> void:
	if _since < ANSWERS_S and _since + dt >= ANSWERS_S:
		_play.call("quick_sync_horn", _core.global_position, 0.5, 6.0)
	_since += dt
	if _flying == 0:
		return
	_flown += dt
	var u := minf(_flown / lerpf(FLIES_S.x, FLIES_S.y, _force), 1.0)
	var piece: Node3D = _pieces[_flying]
	var to := _rest(_flying)
	var at := _from.origin.lerp(to.origin, u) + Vector3.UP * ARC * 4.0 * u * (1.0 - u)
	var axis := Vector3(0.9, 0.2, -0.4 * signf(to.origin.x - _from.origin.x)).normalized()
	var turn := _from.basis.orthonormalized().slerp(to.basis, u)
	piece.global_transform = Transform3D(Basis(axis, TAU * TURNS * u) * turn, at)
	if u >= 1.0:
		_land()


# How the `n`th piece lies in the wall: its outside to the yard, one end up.
func _rest(n: int) -> Transform3D:
	var at := deg_to_rad(SIDE[n])
	var out := Vector3(cos(at), sin(at), 0.0)
	var faces := FACES[n].normalized()
	var up := (Vector3.UP + Vector3.RIGHT * 0.8 * signf(faces.x)).slide(faces).normalized()
	var turn := Basis(faces, up, faces.cross(up)) * Basis(out, Vector3.BACK, out.cross(Vector3.BACK)).inverse()
	return get_parent_node_3d().global_transform * Transform3D(turn, STICKS[n])


func _land() -> void:
	if _flying == 0:
		return
	var n := _flying
	_flying = 0
	_pieces[n].global_transform = _rest(n)
	_scars[n].scale = SCAR_SOFT.lerp(SCAR_HARD, _force)
	_scars[n].visible = true
	var at: Vector3 = get_parent_node_3d().global_transform * (STICKS[n] + FACES[n] * 4.5)
	_play.call("slam_boom", at, 0.8, 4.0 + 4.0 * _force)
	_play.call("clank", at, 0.5, 6.0)
	var _dust := Fx.burst(get_parent_node_3d(), "slam_dust", at, 24, STONE, Vector3.FORWARD, true)
	var _stones := Fx.burst(get_parent_node_3d(), "crack_debris", at, 10 + roundi(22.0 * _force), STONE, Vector3.FORWARD, true)

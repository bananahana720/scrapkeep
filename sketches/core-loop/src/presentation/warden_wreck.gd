extends RefCounted

# How the zinc Warden lies once he is beaten: the side he fell on is flat, the side towards the player is stove in, a few
# of his cells lie about him, and the floor under him is scarred, dusty and dark where he touches it. All of it is only
# drawn. The floor stays as it was and nothing here is solid, so the ball rolls through as before.
#
# In his own rest: his axis is Y, he falls towards FLAT and FRONT looks at the player.

const GroundTraces := preload("res://src/presentation/ground_traces.gd")
const MineWater := preload("res://src/presentation/mine_water.gd")

const FLAT := Vector3.RIGHT
const FRONT := Vector3.BACK
# From his axis to the flat side, and what is left of all that stood out past it.
const FLAT_AT_M := 2.35
const FLAT_LEFT := 0.12
# So deep the flat side lies in the floor.
const BED_M := 0.42
# From his middle to his side, and to his farthest end.
const HULL_M := Vector2(3.2, 4.5)
const MIDDLE := Vector3(0.0, 4.0, 0.0)
# Where the fall drove him in, as seen from his middle: the way it faces, how far out the hull ends there now, and what is left
# of all that stood out past it. Below 0 it is a hole. They are small and deep with whole hull between them, for wide shallow ones
# only make a smaller egg of him. No side is without one, and one is on his foot.
const BLOWS := [
	[Vector3(-0.55, -0.05, 0.83), 2.2, -1.3],
	[Vector3(-0.30, -0.80, 0.52), 2.6, 0.05],
	[Vector3(-0.75, 0.55, -0.35), 2.4, -1.0],
	[Vector3(-0.15, -0.30, -0.95), 2.2, -1.4],
	[Vector3(-0.95, -0.35, 0.0), 2.3, -1.2],
	[Vector3(0.10, 0.42, -0.90), 2.35, -1.0],
	[Vector3(0.10, 0.45, 0.89), 2.4, -0.9],
]
# Sunk in this deep a plate is as dark as it gets, and stands this far out of true. The others are a little askew.
const SOOT_M := 1.1
const SOOT := 0.42
const ASKEW := Vector2(0.16, 0.6)
const WRINKLE_M := 0.14
# The whole hull is buckled this deep, or it stays smooth wherever no blow fell.
const BUCKLE_M := 0.34
# The last blow drives him off much faster than the ball that dealt it. He crashes after CRASHES_S and slides on until SLIDES_S.
# His speed over the ground as shares of his fastest: it is there after KICK_S, falls to CRASH_SHARE until he crashes, then to 0.
const KICK_S := 0.04
const CRASHES_S := 0.8
const SLIDES_S := 1.3
const CRASH_SHARE := 0.5
const FLIES_FALL := 34.0
# He goes on along the ball's way and only bears off to his place late: this power of his share of the way. Where something
# solid stands in that way, or the player would not see him, he takes the next one. The last goes straight to his place.
const BEARS_OFF: Array[float] = [3.0, 1.6, 1.0]
# The player has to see him this long of the first LOOKS_S: well inside the picture, not between the lens and the ball, and
# so near that he is this share of the picture's height.
const LOOKS_S := 1.5
const LOOKS_EACH_S := 0.1
const SEEN_ENOUGH_S := 1.2
const IN_PICTURE := 0.8
const READ_SHARE := 0.105
# The lens keeps this near the ball, also when the blow finds it farther off.
const LENS_M := 9.2
# His hull is swept along the way there as a ball of this size, this far over the floor. So many ways are swept at most, twice.
const SWEEP_M := 2.4
const SWEEP_OVER_M := 0.4
const SWEEP_EACH_S := 0.13
const SWEEPS := 12
const HULL_BONES := ["Root", "Hull"]
# The cells that tore off leave him at different times after the last blow, land this far from him and fly this long.
const LEAVES_S := Vector2(0.12, 0.85)
const THROW_M := Vector2(5.2, 11.0)
const THROW_S := Vector2(0.5, 1.15)
const THROW_FALLS := 22.0
const THROW_TURNS := 2
const THROW_FASTEST := 60.0
const CELL_ROOM_M := 2.5
const THROW_TRIES := 24
# The hop after the first touch, as a share of its flight's time and of its way.
const HOP := 0.4
const HOP_M := 0.14
# From the first touch until the hull has given way all it does.
const GIVES_S := 0.12
const THROW_FAN := TAU * 0.8
const LEAN := 0.5
const CELL_SUNK_M := 0.15
const SHADOW_M := Vector3(14.0, 2.0, 10.5)
const DUST_M := Vector3(20.0, 1.2, 16.0)
const SCAR_M := Vector3(7.0, 1.6, 17.0)
# What stays of the scar where the lens is near.
const SCAR_LEFT := 0.3
# He throws no shadow once he is this clear, and does again from there on.
const CASTS := Vector2(0.4, 0.6)
const SCAR_TONE := Color(0.16, 0.12, 0.10)
# The floor's slope under a mark is taken over this far to each side.
const LEANS_OVER_M := 3.0
const DUST_TONE := Color(0.72, 0.66, 0.58)
const PICTURE := 128
# What he pushes up out of the floor as he slides: stones along his edge, most of them on the side he slid towards.
const RUBBLE := 26
const RUBBLE_AT_M := Vector2(4.7, 2.7)
const RUBBLE_M := Vector2(0.5, 1.4)

static var _crushed := {}
static var _pictures := {}

var landed := false
var _body: Node3D
var _skel: Skeleton3D
var _view: MeshInstance3D
var _mesh: Mesh
var _giving: Mesh
var _skin: Skin
var _marks: Node3D
var _shadow: Decal
var _scar: Decal
var _rubble: MultiMeshInstance3D
var _slid := Vector3.ZERO
var _axis := Vector3.RIGHT
var _turn := 0.0
var _stood := Basis.IDENTITY
var _thrown := {}
var _touched_at := 0.0
var _given := 0.0
var _casts := true


static func reset_for_tests() -> void:
	_crushed.clear()
	_pictures.clear()


# Made while he still hangs there, so the last blow waits for nothing.
func _init(body: Node3D, skel: Skeleton3D) -> void:
	_body = body
	_skel = skel
	for part: MeshInstance3D in skel.find_children("*", "MeshInstance3D", false, false):
		if part.skin != null:
			_view = part
	if _view != null:
		var made := _crush_mesh(_view.mesh, _view.skin, skel)
		if not made.is_empty():
			_mesh = made[0]
			_skin = made[1]
			_giving = made[2]
	_marks = Node3D.new()
	_marks.name = "WreckMarks"
	_marks.top_level = true
	_marks.visible = false
	body.add_child(_marks)
	_mark(_spot_picture("dust"), DUST_M, DUST_TONE, 0.85)
	_scar = _mark(_spot_picture("scar"), SCAR_M, SCAR_TONE, 0.9)
	_scar.position.z = SCAR_M.z * -0.5 + 1.5
	_scar.set_meta("scar", true)
	_shadow = _mark(_spot_picture("shadow"), SHADOW_M, Color.BLACK, 1.0)
	_rubble = _lumps()
	_marks.add_child(_rubble)


# The last blow came along `away`. He turns as he falls, so that his flat side comes down.
func fell(away: Vector3) -> void:
	_axis = away
	_stood = _body.global_basis
	var side := away.cross(Vector3.UP)
	_turn = (_stood * FLAT).slide(Vector3.UP).normalized().signed_angle_to(side, Vector3.UP)
	if _giving != null:
		_view.mesh = _giving
		# The cells that tear off lie outside its box.
		_view.extra_cull_margin = THROW_M.y + 2.0


func tip(share: float) -> void:
	_body.global_basis = Basis(_axis, PI * 0.5 * share * share) * Basis(Vector3.UP, _turn * smoothstep(0.0, 1.0, share)) * _stood


func middle() -> Vector3:
	return _body.global_transform * MIDDLE


# Where his middle is `lain` seconds after a last blow along `way`, going from `from` to the place `to` on the floor. Once he
# has come down only its x and z count: the floor carries him.
static func flown(lain: float, from: Vector3, to: Vector3, way: Vector3, bears: float) -> Vector3:
	var gone := _way_gone(lain) / _way_gone(SLIDES_S)
	var all := (to - from).slide(Vector3.UP)
	var ahead := way * maxf(all.dot(way), 0.0)
	var on := from + ahead * gone + (all - ahead) * pow(gone, bears)
	var share := lain / CRASHES_S
	on.y = lerpf(from.y, to.y + FLAT_AT_M - BED_M, share) + 0.5 * FLIES_FALL * CRASHES_S * CRASHES_S * share * (1.0 - share)
	return on


# The place he goes to and the way there: `spot`, `way` and `bears` for flown(), or nothing where no way is free. `spots` has the
# best first. The first he can be seen at long enough is taken, and seen coming down. The player's view stays his own: it is
# taken to go on with the ball as it looks now, so a player who looks back at him gets a short fall and one who looks ahead a long one.
static func way_down(space: PhysicsDirectSpaceState3D, lens: Camera3D, from: Vector3, ball: Vector3, velocity: Vector3, spots: PackedVector3Array, ground: Callable) -> Dictionary:
	var looks := _looks_ahead(lens, ball, velocity, ground)
	var flight := velocity.slide(Vector3.UP)
	var others := []
	var swept := 0
	for i in spots.size():
		var way := flight.normalized() if flight.dot(spots[i] - from) > 0.0 else (spots[i] - from).slide(Vector3.UP).normalized()
		for k in BEARS_OFF.size():
			var seen := _seen_s(looks, from, spots[i], way, k)
			if seen < SEEN_ENOUGH_S or swept >= SWEEPS:
				if seen > 0.0:
					others.append([-seen, i, k, way])
				continue
			swept += 1
			if _free_way(space, from, spots[i], way, BEARS_OFF[k], ground):
				return {"spot": spots[i], "way": way, "bears": BEARS_OFF[k]}
	others.sort()
	for each: Array in others.slice(0, SWEEPS):
		if _free_way(space, from, spots[each[1]], each[3], BEARS_OFF[each[2]], ground):
			return {"spot": spots[each[1]], "way": each[3], "bears": BEARS_OFF[each[2]]}
	return {}


# What the lens will see: for each moment the way from the world into its picture, and what flown() needs then.
static func _looks_ahead(lens: Camera3D, ball: Vector3, velocity: Vector3, ground: Callable) -> Array:
	var looks := []
	if lens == null:
		return looks
	var size := lens.get_viewport().get_visible_rect().size
	var high := tan(deg_to_rad(lens.fov) * 0.5) * IN_PICTURE
	var wide := high * size.x / maxf(size.y, 1.0)
	var far := HULL_M.x * IN_PICTURE / high / READ_SHARE
	var sits := lens.global_transform
	sits.origin = ball + (sits.origin - ball).limit_length(LENS_M)
	var ball_sits := sits.affine_inverse() * ball
	for i in range(1, roundi(LOOKS_S / LOOKS_EACH_S) + 1):
		var lain := LOOKS_EACH_S * i
		var on := ball + velocity.slide(Vector3.UP) * lain
		on.y = maxf(ball.y + velocity.y * lain - 0.5 * FLIES_FALL * lain * lain, minf(ball.y, ground.call(on.x, on.z) + 1.0))
		var gone := _way_gone(lain) / _way_gone(SLIDES_S)
		looks.append([sits.translated(on - ball).affine_inverse(), Vector3(wide, high, far), gone, BEARS_OFF.map(func(bears: float) -> float: return pow(gone, bears)), lain, ball_sits])
	looks.push_front(looks.pop_at(roundi(CRASHES_S / LOOKS_EACH_S) - 1))
	return looks


static func _seen_s(looks: Array, from: Vector3, to: Vector3, way: Vector3, k: int) -> float:
	var all := (to - from).slide(Vector3.UP)
	var ahead := way * maxf(all.dot(way), 0.0)
	var aside := all - ahead
	var down := to.y + FLAT_AT_M - BED_M
	var seen := 0.0
	for look: Array in looks:
		var on: Vector3 = from + ahead * look[2] + aside * look[3][k]
		var share: float = look[4] / CRASHES_S
		on.y = down if share >= 1.0 else lerpf(from.y, down, share) + 0.5 * FLIES_FALL * CRASHES_S * CRASHES_S * share * (1.0 - share)
		var off: Vector3 = look[0] * on
		if off.z < 0.0 and absf(off.x) < look[1].x * -off.z and absf(off.y) < look[1].y * -off.z and off.length() > HULL_M.y and off.length() < look[1].z and not _between(off, Vector3.ZERO, look[5]):
			seen += LOOKS_EACH_S
		elif seen == 0.0:
			# The first look is at the crash, and a place where that is missed is not worth another.
			return 0.0
	return seen


# Whether nothing solid stands where his hull goes.
static func _free_way(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, way: Vector3, bears: float, ground: Callable) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = SWEEP_M
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = ball
	query.collision_mask = 1
	var at := from
	for i in range(1, ceili(SLIDES_S / SWEEP_EACH_S) + 1):
		var on := flown(minf(SWEEP_EACH_S * i, SLIDES_S), from, to, way, bears)
		on.y = maxf(on.y, ground.call(on.x, on.z) + SWEEP_M + SWEEP_OVER_M)
		query.transform.origin = at
		query.motion = on - at
		if space.cast_motion(query)[0] < 1.0:
			return false
		at = on
	return true


static func _way_gone(lain: float) -> float:
	var kick := clampf(lain, 0.0, KICK_S)
	var flies := clampf(lain - KICK_S, 0.0, CRASHES_S - KICK_S)
	var slides := clampf(lain - CRASHES_S, 0.0, SLIDES_S - CRASHES_S)
	return kick * kick / KICK_S * 0.5 + flies * (1.0 - (1.0 - CRASH_SHARE) * 0.5 * flies / (CRASHES_S - KICK_S)) + CRASH_SHARE * slides * (1.0 - 0.5 * slides / (SLIDES_S - CRASHES_S))


# Whether his hull stands between the lens and the ball, or the lens is in it.
func hides(lens: Vector3, ball: Vector3) -> bool:
	var at := middle()
	if lens.distance_to(at) < HULL_M.y:
		return true
	return _between(at, lens, ball)


static func _between(at: Vector3, lens: Vector3, ball: Vector3) -> bool:
	return ball.distance_to(at) > HULL_M.x and Geometry3D.get_closest_point_to_segment(at, lens, ball).distance_to(at) < HULL_M.x


# How far his flat side is over a floor at `floor_y`.
func gap(floor_y: float) -> float:
	return (_body.global_transform * (MIDDLE + FLAT * FLAT_AT_M)).y - floor_y + BED_M


# He touches the floor. `came` is the way he came over it.
func land(came: Vector3, lain: float) -> void:
	landed = true
	_touched_at = lain
	_marks.visible = true
	var way := came.slide(Vector3.UP)
	way = way.normalized() if way.length() > 0.5 else _axis
	_marks.global_basis = Basis(Vector3.UP.cross(way), Vector3.UP, way)
	# Shadow and dust lie along him and not along his way.
	var along := _body.global_basis.y.slide(Vector3.UP).normalized()
	_slid = way
	for mark: Decal in _decals():
		if not mark.has_meta("scar"):
			mark.global_basis = Basis(along, Vector3.UP, along.cross(Vector3.UP))


# The hull gives way over a few pictures. Says whether it still moved.
func give(lain: float) -> bool:
	if _given >= 1.0:
		return false
	_given = clampf((lain - _touched_at) / GIVES_S, 0.0, 1.0)
	if _mesh != null and _given >= 1.0:
		_view.mesh = _mesh
		_view.skin = _skin
	elif _mesh != null:
		_view.set_blend_shape_value(0, _given)
	return true


# `ground` gives the floor's height at x, z. Each mark lies on the floor where it is, and leans with it.
func lie(at: Vector3, ground: Callable) -> void:
	if _marks.global_position.is_equal_approx(at):
		return
	_marks.global_position = at
	_lay_rubble(at, ground)
	for mark: Decal in _decals():
		var turned := mark.global_basis.orthonormalized()
		var on := mark.global_position
		var rise := func(way: Vector3) -> Vector3:
			var from := on - way
			var to := on + way
			return Vector3(to.x, ground.call(to.x, to.z), to.z) - Vector3(from.x, ground.call(from.x, from.z), from.z)
		var ahead: Vector3 = rise.call(turned.z.slide(Vector3.UP).normalized() * LEANS_OVER_M)
		var aside: Vector3 = rise.call(turned.x.slide(Vector3.UP).normalized() * LEANS_OVER_M)
		var up := ahead.cross(aside).normalized()
		mark.global_basis = Basis(up.cross(ahead.normalized()).normalized(), up, ahead.normalized()).orthonormalized()
		mark.global_position.y = ground.call(on.x, on.z)


# Where a cell of his sits now that the hull under it has given way.
func seat(home: Transform3D) -> Transform3D:
	var sunk := crush(home.origin)
	var out := (home.origin - MIDDLE).normalized()
	var turns := out.cross(Vector3(sin(home.origin.x * 7.0), sin(home.origin.y * 5.0), sin(home.origin.z * 6.0))).normalized()
	var askew := lerpf(ASKEW.x, ASKEW.y, clampf(sunk.distance_to(home.origin) / SOOT_M, 0.0, 1.0))
	return Transform3D(Basis(turns, askew * _given) * home.basis if turns.is_normalized() else home.basis, home.origin.lerp(sunk, _given))


# A cell that tore off sits on him until its own time comes, then flies out from where it sat, tumbles, hops once and comes to
# lie on the floor, its face up. `lain` counts from the last blow, `about_him` is where he himself comes to lie. `clear` says
# whether there is room for it at a place.
func throw(bone: int, n: int, lain: float, about_him: Vector3, ground: Callable, clear: Callable) -> void:
	var since := lain - lerpf(LEAVES_S.x, LEAVES_S.y, _any(n, 1))
	if since < 0.0:
		_skel.set_bone_global_pose(bone, seat(_skel.get_bone_global_rest(bone)))
		return
	if not _thrown.has(bone):
		_thrown[bone] = [_skel.global_transform * seat(_skel.get_bone_global_rest(bone)), _spot_for(n, about_him, clear), lain]
	# It sets out from where he has carried it by now, and not some way ahead of that.
	since = lain - _thrown[bone][2]
	var from: Transform3D = _thrown[bone][0]
	var spot: Vector3 = _thrown[bone][1]
	var out := (spot - about_him).slide(Vector3.UP).normalized()
	spot.y = ground.call(spot.x, spot.z) - CELL_SUNK_M
	# One that leaves while he is still far off has a long way.
	var flies := maxf(lerpf(THROW_S.x, THROW_S.y, _any(n, 4)), from.origin.distance_to(spot) / THROW_FASTEST)
	var hops := flies * HOP
	var place := from.origin.lerp(spot, minf(since / flies * (1.0 - HOP_M), 1.0 - HOP_M + HOP_M * clampf((since - flies) / hops, 0.0, 1.0)))
	# So long as it flies its height is a throw's own, from where it sat to the floor.
	var share := clampf(since / flies, 0.0, 1.0)
	place.y = lerpf(from.origin.y, spot.y, share) + 0.5 * THROW_FALLS * flies * flies * share * (1.0 - share)
	var hop := clampf((since - flies) / hops, 0.0, 1.0)
	place.y += 0.5 * THROW_FALLS * hops * hops * hop * (1.0 - hop)
	var up := (Vector3.UP + out.rotated(Vector3.UP, n * 1.7) * LEAN).normalized()
	var lies := Basis(Quaternion(from.basis.y.normalized(), up)) * from.basis
	var done := clampf(since / (flies + hops), 0.0, 1.0)
	var about := Vector3(_any(n, 5) - 0.5, _any(n, 6) - 0.5, _any(n, 7) - 0.5).normalized()
	# Whole turns, so that it still ends face up.
	var turned := Basis(about, TAU * (1 + n % THROW_TURNS) * done) * from.basis.orthonormalized().slerp(lies.orthonormalized(), done)
	_skel.set_bone_global_pose(bone, _skel.global_transform.affine_inverse() * Transform3D(turned, place))


# Where the cell comes to lie: its own way and distance, and where that is taken the next one round him that is not.
func _spot_for(n: int, about_him: Vector3, clear: Callable) -> Vector3:
	var out := _axis.rotated(Vector3.UP, PI + (_any(n, 2) - 0.5) * THROW_FAN)
	var far := lerpf(THROW_M.x, THROW_M.y, _any(n, 3))
	for i in THROW_TRIES:
		var spot := about_him + out.rotated(Vector3.UP, TAU * i * 0.618) * (far if i < THROW_TRIES / 2 else THROW_M.x)
		if not clear.is_valid() or clear.call(spot, CELL_ROOM_M):
			return spot
	return about_him + out * THROW_M.x


# 0 to 1, the same for the same cell each time.
static func _any(n: int, what: int) -> float:
	return fposmod(sin(n * 12.9898 + what * 78.233) * 43758.5453, 1.0)


# 0 where the lens is so near that he himself is clear: his dark marks would lie over the ball's own shadow.
func shade(share: float) -> void:
	# What he throws in the sun cannot fade with him, so it goes and comes at once, not twice at one place.
	var casts := share > (CASTS.x if _casts else CASTS.y)
	if casts != _casts:
		_casts = casts
		for part: GeometryInstance3D in _body.find_children("*", "GeometryInstance3D", true, false):
			if not part.has_meta("cast_before"):
				part.set_meta("cast_before", part.cast_shadow)
			part.cast_shadow = part.get_meta("cast_before") if casts else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.modulate.a = share
	_scar.modulate.a = lerpf(SCAR_LEFT, 1.0, share)


# Where a point of his hull goes.
static func crush(at: Vector3) -> Vector3:
	var out := at
	for blow: Array in BLOWS:
		var into: Vector3 = blow[0].normalized()
		var over: float = (out - MIDDLE).dot(into) - blow[1]
		if over > 0.0:
			var folds := sin(at.y * 3.7 + at.x * 2.3) * sin(at.z * 3.1 - at.y * 1.9)
			out += into * (over * (blow[2] - 1.0) + WRINKLE_M * folds * smoothstep(0.0, 0.5, over))
	out += (out - MIDDLE).normalized() * _buckle(at)
	var past := out.dot(FLAT) - FLAT_AT_M
	if past > 0.0:
		out -= FLAT * past * (1.0 - FLAT_LEFT)
		# What was pressed in has to go somewhere: he is wider there.
		out += Vector3(0.0, 0.0, out.z).normalized() * past * 0.25
	return out


# The hull gives way. The cells on it stay whole plates and go in with it. seat() puts their bones there, so the skin that
# comes with the mesh takes that way out again. The mesh has it too, or its box would be that of the whole hull.
static func _crush_mesh(source: Mesh, skin: Skin, skel: Skeleton3D) -> Array:
	if not source is ArrayMesh:
		return []
	if _crushed.has(source):
		return _crushed[source]
	var soft := {}
	var moved := {}
	var seated := skin.duplicate() as Skin
	for bind in skin.get_bind_count():
		var name := String(skin.get_bind_name(bind))
		if name.is_empty():
			name = skel.get_bone_name(skin.get_bind_bone(bind))
		soft[bind] = name in HULL_BONES
		var home := skel.get_bone_global_rest(skel.find_bone(name)).origin
		moved[bind] = Vector3.ZERO if soft[bind] else crush(home) - home
		seated.set_bind_pose(bind, skin.get_bind_pose(bind).translated_local(-moved[bind]))
	var out := ArrayMesh.new()
	out.resource_name = source.resource_name + "_crushed"
	var giving := ArrayMesh.new()
	giving.resource_name = source.resource_name + "_giving"
	giving.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	giving.add_blend_shape("crushed")
	for i in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(i)
		var whole: Array = arrays.duplicate()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		# While he gives way each plate is still carried by its bone alone, in the skin he always had.
		var given := points.duplicate()
		var paint: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var each: int = bones.size() / points.size()
		for v in points.size():
			var most := v * each
			for k in range(1, each):
				if weights[v * each + k] > weights[most]:
					most = v * each + k
			if not soft[bones[most]]:
				points[v] += moved[bones[most]]
				_soot(paint, v, moved[bones[most]].length())
				continue
			var was := points[v]
			var n := normals[v]
			points[v] = crush(was)
			given[v] = points[v]
			_soot(paint, v, was.distance_to(points[v]) - _buckle(was) * 1.6)
			var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized() * 0.05
			var over := n.cross(side)
			var turned := (crush(was + side) - points[v]).cross(crush(was + over) - points[v])
			if turned.length_squared() > 1e-12:
				normals[v] = turned.normalized() * signf(turned.dot(side.cross(over))) * signf(side.cross(over).dot(n))
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		if not paint.is_empty():
			arrays[Mesh.ARRAY_COLOR] = paint
		var format: int = source.surface_get_format(i)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)))
		var shape := []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = given
		shape[Mesh.ARRAY_NORMAL] = normals
		shape[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		giving.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, whole, [shape], {}, format & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)))
		giving.surface_set_name(i, source.surface_get_name(i))
		giving.surface_set_material(i, source.surface_get_material(i))
		out.surface_set_name(i, source.surface_get_name(i))
		out.surface_set_material(i, source.surface_get_material(i))
	_crushed[source] = [out, seated, giving]
	return _crushed[source]


# In folds that run aslant round him, two metres and more from one to the next: his hull has no finer points.
static func _buckle(at: Vector3) -> float:
	var round_him := atan2(at.z, at.x)
	return BUCKLE_M * (sin(round_him * 4.0 + at.y * 1.7) * 0.6 + sin(round_him * 3.0 - at.y * 2.3 + 1.0) * 0.6 - 0.2)


static func _soot(paint: PackedColorArray, v: int, sunk: float) -> void:
	if not paint.is_empty():
		var tone := lerpf(1.0, SOOT, smoothstep(0.1, 1.0, sunk / SOOT_M))
		paint[v] = Color(paint[v].r * tone, paint[v].g * tone, paint[v].b * tone, paint[v].a)


func _decals() -> Array:
	return _marks.get_children().filter(func(mark: Node) -> bool: return mark is Decal)


static func _lumps() -> MultiMeshInstance3D:
	var paint := ShaderMaterial.new()
	paint.shader = MineWater.PAINT
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = MineWater.stone(1)
	many.instance_count = RUBBLE
	many.custom_aabb = AABB(Vector3(-7, -2, -7), Vector3(14, 5, 14))
	var view := MultiMeshInstance3D.new()
	view.multimesh = many
	view.material_override = paint
	view.top_level = true
	return view


# Each lump lies half in the floor where it is.
func _lay_rubble(at: Vector3, ground: Callable) -> void:
	_rubble.global_transform = Transform3D(Basis.IDENTITY, at)
	var along := _body.global_basis.y.slide(Vector3.UP).normalized()
	var across := along.cross(Vector3.UP)
	for i in RUBBLE:
		var turn := TAU * (i + 0.7 * _any(i, 11)) / RUBBLE
		var out := along * cos(turn) * RUBBLE_AT_M.x + across * sin(turn) * RUBBLE_AT_M.y
		var pushed := clampf(0.55 + 0.6 * out.normalized().dot(_slid), 0.25, 1.0)
		var size := lerpf(RUBBLE_M.x, RUBBLE_M.y, _any(i, 12)) * (0.6 + 0.7 * pushed)
		out *= 0.92 + 0.22 * _any(i, 13)
		var on := at + out
		on.y = ground.call(on.x, on.z) + size * 0.08
		_rubble.multimesh.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(_any(i, 14), _any(i, 15) * 6.0, _any(i, 16))).scaled(Vector3.ONE * size), on - at))


func _mark(picture: Texture2D, size: Vector3, tone: Color, share: float) -> Decal:
	var mark := Decal.new()
	mark.texture_albedo = picture
	mark.modulate = tone
	mark.albedo_mix = share
	mark.size = size
	mark.upper_fade = 0.2
	mark.lower_fade = 0.2
	mark.distance_fade_enabled = true
	mark.distance_fade_begin = GroundTraces.FADE_FROM_M
	mark.distance_fade_length = GroundTraces.FADE_OVER_M
	_marks.add_child(mark)
	return mark


# "shadow": darkest where he touches, soft at its edge. "scar": furrows that end under him. "dust": in uneven patches round him.
static func _spot_picture(kind: String) -> Texture2D:
	if _pictures.has(kind):
		return _pictures[kind]
	var image := Image.create_empty(PICTURE, PICTURE, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 1.0
	for y in PICTURE:
		for x in PICTURE:
			var p := Vector2(x + 0.5, y + 0.5) / PICTURE * 2.0 - Vector2.ONE
			var r := p.length()
			var share := 0.0
			if kind == "shadow":
				share = 1.0 - smoothstep(0.58, 1.0, r)
			elif kind == "scar":
				# Furrows along his way: they begin one by one, and are deepest where he stopped.
				var furrow := smoothstep(-0.4, 0.2, noise.get_noise_2d(p.x * 9.0, p.y * 0.7))
				var begins := -0.75 + 0.7 * absf(p.x) + 0.5 * noise.get_noise_2d(p.x * 6.0, 40.0)
				share = 0.85 * furrow * smoothstep(begins, begins + 0.7, p.y) * (1.0 - smoothstep(0.85, 1.0, p.y)) * (1.0 - smoothstep(0.55, 0.95, absf(p.x)))
			else:
				# Thrown up in a wall round him, and not under him.
				var edge := 0.72 + 0.45 * noise.get_noise_2d(p.x * 1.4, p.y * 1.4)
				var grain := smoothstep(-0.35, 0.45, noise.get_noise_2d(p.x * 5.0, p.y * 5.0) + 0.4 * noise.get_noise_2d(p.x * 17.0, p.y * 17.0))
				share = 0.6 * smoothstep(0.28, 0.5, r) * (1.0 - smoothstep(edge * 0.6, edge, r)) * (1.0 - smoothstep(0.85, 1.0, r)) * grain
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, clampf(share, 0.0, 1.0)))
	image.generate_mipmaps()
	_pictures[kind] = ImageTexture.create_from_image(image)
	return _pictures[kind]

extends Node3D

# The Mind's own hands. They stand between the ball and the one way in that it has learned, and leave the other clear.

const BossModel := preload("res://src/boss/boss_model.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const StopSign := preload("res://src/boss/mind_stop_sign.gd")

const MODEL := "res://assets/models/bosses/mind_hand.glb"
const SCALE := 1.05
const SIDE_R := 4.3
const TOP_UP := 6.4
const TOP_R := 1.5
const AWAY_UP := 13.0
const AWAY_R := 7.0
const SPIN := 0.5
const SETTLE := 6.0
# The last glove reaches for a ball that comes at it: radians a second, and how fast the hand follows its arm.
const PARRY_TURN := 14.0
const PARRY_SETTLE := 22.0
# Where a glove holds its stop sign.
const SIGN_AT := Vector3(0.0, 1.7, -0.95)
# A blow this near a glove was turned away by it, and pushes it back this far.
const REFUSES_R := 5.0
const GIVES_WAY := 0.6
# Where no glove stands the tower shows the sign itself: how far out, how far over the ball, and for how long.
const SHUT_OUT := 2.7
const SHUT_OVER := 2.4
const SHUT_UP := Vector2(3.2, 7.5)
const SHUT_SCALE := 1.25
const SHUT_SECONDS := 0.5
const ARROW_R := 7.0
const ARROW_BOB := 0.7
# The cream of a boss's open part (core_discharge.gd), so one colour says "this way, now". The glow stays low enough not
# to burn out to white, and the dark edge parts the arrow from light floor.
const ARROW_COLOR := Color("edd096")
const ARROW_GLOW := 0.5
const ARROW_EDGE := 0.17
const OFFER_UP := 2.2
const OFFER_SETTLE := 5.0
const OFFER_FOLLOWS := 1.4
# How high over the line of sight it rises, and between which distances beside that line the rise fades out.
const OFFER_OVER := 3.2
const OFFER_BESIDE := Vector2(1.2, 3.6)
const KNOCK_OUT := 10.0
const KNOCK_UP := 46.0
const KNOCK_SECONDS := 2.2
const DROP_FROM := 26.0
const STANDS_UP := 1.75
const LIES_UP := 1.05
const TOPPLE := 0.55
const NUDGE_R := 2.6
const NUDGE_SHARE := 0.6
const PULL := 22.0
# A slap: the glove hangs over its mark as far out as the ball is, where the player sees it, and comes down on the beat.
const SLAP_NEAR := 5.0
const SLAP_UP := 8.0
const SLAP_FALLS_AT := 0.86
const SLAP_TIP := 3.5
const SLAP_STAYS := 0.35
const SLAP_SETTLE := 9.0
# An arrow this near a strike's edge points through it.
const ARROW_CLEAR := 1.2

signal landed(at)

var facing := Vector3.FORWARD
# The way to a ball that comes at the shut side of the last glove, or zero.
var parry := Vector3.ZERO
# Height of the floor or the bank under a place, set by the fight.
var ground := func(_x: float, _z: float) -> float: return global_position.y

var _hands: Array[Node3D] = []
var _flying: Array[Dictionary] = []
var _spent: Array[Node3D] = []
var _down: Array[Dictionary] = []
var _from_above: Node3D
var _from_sides: Node3D
var _from_behind: Node3D
var _near: Array = []
var _offer: Node3D
var _offered := 0.0
var _offer_place := Vector3.ZERO
var _clock := 0.0
var _slap: Hazard
var _slap_out := 0.0
var _slap_stays := 0.0
var _slap_end := Transform3D.IDENTITY
var _arm := Vector3.FORWARD
var _signs: Array[StopSign] = []
var _striker: Node3D
var _shut: StopSign
var _shut_left := 0.0


func _init() -> void:
	name = "MindGloves"
	for k in MindGuard.GLOVES:
		var hand := _glove()
		hand.position = Vector3.UP * AWAY_UP
		hand.visible = false
		add_child(hand)
		_hands.append(hand)
		_near.append_array(hand.find_children("*", "MeshInstance3D", true, false))
	var lit := Palette.solid(ARROW_COLOR, ARROW_GLOW, false)
	var edge := Palette.solid(Palette.CHARCOAL, 0.0, false)
	for look: BaseMaterial3D in [lit, edge]:
		look.cull_mode = BaseMaterial3D.CULL_DISABLED
	_from_above = Node3D.new()
	for turn in 2:
		var down := _arrow(lit, edge)
		down.rotation = Vector3(0.0, PI * 0.5 * turn, -PI * 0.5)
		_from_above.add_child(down)
	add_child(_from_above)
	_from_sides = Node3D.new()
	for k in 4:
		var inward := _arrow(lit, edge)
		inward.position = Vector3.RIGHT.rotated(Vector3.UP, -TAU * k / 4.0) * ARROW_R + Vector3.UP * 0.4
		inward.rotation.y = PI - TAU * k / 4.0
		_from_sides.add_child(inward)
	add_child(_from_sides)
	_from_behind = _arrow(lit, edge)
	add_child(_from_behind)
	_shut = StopSign.new()
	_shut.name = "ShutSign"
	_shut.visible = false
	add_child(_shut)
	_signs.append(_shut)


func _process(_delta: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if eye != null:
		BossModel.clear_around(_near, eye.global_position)
	else:
		BossModel.give_back(_near)


func _exit_tree() -> void:
	BossModel.give_back(_near)


func clear_sight(eye: Vector3, ball: Vector3) -> void:
	var out := eye.distance_to(ball)
	for stop in _signs:
		stop.clear_sight(out)


# A flat arrow that points along +x: the way in the gloves leave clear.
func _arrow(material: Material, edge: Material) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = PropMeshes.cached_mesh("mind_way_in", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		PropMeshes.bevel_box(st, Vector3(-0.9, 0.0, 0.0), Vector3(1.8, 0.16, 0.7), 0.04)
		for p in [Vector3(0.0, 0.08, -1.2), Vector3(1.6, 0.08, 0.0), Vector3(0.0, 0.08, 1.2), Vector3(0.0, -0.08, -1.2), Vector3(0.0, -0.08, 1.2), Vector3(1.6, -0.08, 0.0)]:
			st.add_vertex(p)
		st.generate_normals()
		return st.commit())
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rim := MeshInstance3D.new()
	rim.mesh = PropMeshes.cached_mesh("mind_way_in_edge", _arrow_edge)
	rim.material_override = edge
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.add_child(rim)
	return view


# A flat sheet through the middle of the arrow that stands out all round it, seen from either side.
static func _arrow_edge() -> ArrayMesh:
	var shape := PackedVector2Array([Vector2(-1.8, -0.35), Vector2(0.0, -0.35), Vector2(0.0, -1.2), Vector2(1.6, 0.0), Vector2(0.0, 1.2), Vector2(0.0, 0.35), Vector2(-1.8, 0.35)])
	var wide := Geometry2D.offset_polygon(shape, ARROW_EDGE, Geometry2D.JOIN_MITER)[0]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in Geometry2D.triangulate_polygon(wide):
		st.add_vertex(Vector3(wide[i].x, 0.0, wide[i].y))
	return st.commit()


func _glove() -> Node3D:
	var root := Node3D.new()
	var loaded := BossModel.load_scene(MODEL)
	if loaded != null:
		loaded.name = "GloveModel"
		loaded.scale = Vector3.ONE * SCALE
		root.add_child(loaded)
		BossModel.thin_near_camera(loaded)
		var player := BossModel.player_of(loaded)
		if player != null and player.has_animation("brace"):
			BossModel.own_clips(player)
			BossModel.play(player, "brace")
	var stop := StopSign.new()
	stop.position = SIGN_AT
	root.add_child(stop)
	_signs.append(stop)
	return root


# One glove strikes this mark, `out` metres along it.
func reach_out(mark: Hazard, out: float) -> void:
	_slap = mark
	_slap_out = clampf(out, SLAP_NEAR, mark.length - SLAP_TIP)


func slapping() -> bool:
	return is_instance_valid(_slap) or _slap_stays > 0.0


func _step_slap(hand: Node3D, delta: float) -> void:
	if not is_instance_valid(_slap):
		_slap_stays -= delta
		hand.global_transform = _slap_end
		return
	var way := _slap.heading
	var at := _slap.centre + way * _slap_out
	at.y = ground.call(at.x, at.z) + LIES_UP
	var palm := Basis.looking_at(Vector3.DOWN, way).get_rotation_quaternion()
	if _slap.is_live() or _slap.is_done():
		hand.global_transform = Transform3D(Basis(palm), at)
		_slap_end = hand.global_transform
		_slap_stays = SLAP_STAYS
		return
	var falls := clampf((_slap.warn_fraction() - SLAP_FALLS_AT) / (1.0 - SLAP_FALLS_AT), 0.0, 1.0)
	var ease := 1.0 - exp(-SLAP_SETTLE * delta)
	if falls <= 0.0:
		hand.global_position = hand.global_position.lerp(at + Vector3.UP * SLAP_UP, ease)
	else:
		hand.global_position = hand.global_position.lerp(at, falls * falls)
	hand.quaternion = hand.quaternion.slerp(palm, ease)


# While the guard is `open`, arrows show every way in; the way behind the last glove is always shown. `cover` names the way they block, `left` how many are left, `lone` the last glove that turns to face the ball.
func step(delta: float, cover: String, left: int, lone: bool, open: bool) -> void:
	_clock += delta
	_striker = null
	_shut_left = maxf(0.0, _shut_left - delta)
	_shut.visible = _shut_left > 0.0
	var ease := 1.0 - exp(-(SETTLE if parry == Vector3.ZERO else PARRY_SETTLE) * delta)
	var aim := facing if parry == Vector3.ZERO else parry
	_arm = _arm.rotated(Vector3.UP, clampf(_arm.signed_angle_to(aim, Vector3.UP), -PARRY_TURN * delta, PARRY_TURN * delta))
	for k in _hands.size():
		var hand := _hands[k]
		var slaps := k == left - 1 and slapping()
		var there := k < left and (cover != "" or lone or slaps)
		if there and not hand.visible:
			hand.position = Vector3.UP * AWAY_UP + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 4.0) * AWAY_R
		hand.visible = there
		if not there:
			continue
		if slaps:
			_striker = hand
			_step_slap(hand, delta)
			continue
		var out := _arm if lone else Vector3.RIGHT.rotated(Vector3.UP, TAU * k / maxi(1, left) + _clock * SPIN)
		var want := out * SIDE_R
		var stance := Basis.looking_at(out, Vector3.UP)
		if cover == MindGuard.TOP and not lone:
			want = out * TOP_R + Vector3.UP * TOP_UP
			stance = Basis.looking_at(Vector3.UP, out)
		hand.position = hand.position.lerp(want, ease)
		hand.quaternion = hand.quaternion.slerp(stance.get_rotation_quaternion(), ease)
	var bob := 0.0 if MotionPrefs.reduced_motion else ARROW_BOB * absf(sin(_clock * 4.0))
	_from_above.visible = open and cover == MindGuard.SIDES and not lone
	_from_above.position.y = 8.6 + bob
	_from_sides.visible = open and cover != MindGuard.SIDES and not lone
	_from_sides.scale = Vector3.ONE + Vector3(1.0, 0.0, 1.0) * 0.12 * bob
	for arrow: Node3D in _from_sides.get_children():
		arrow.visible = not _under_slap(arrow.global_position)
	_from_behind.visible = lone
	_from_behind.position = -facing * (ARROW_R + bob) + Vector3.UP * 0.4
	_from_behind.rotation.y = atan2(-facing.z, facing.x)
	_step_flying(delta)
	_step_down(delta)


# Where the last glove is, seen from the machine.
func lone_at() -> Vector3:
	return _hands[0].position if not _hands.is_empty() else Vector3.ZERO


func _under_slap(at: Vector3) -> bool:
	return is_instance_valid(_slap) and _slap.lane_along(at) > -ARROW_CLEAR and _slap.lane_along(at) < _slap.length \
		and absf(_slap.lane_lateral(at)) < _slap.half_width + ARROW_CLEAR


# The arrows on the floor that point in from the sides.
func side_arrows() -> Array[Node]:
	return _from_sides.get_children()


# The arrow that lies behind the last glove and points at the open side.
func back_arrow() -> Node3D:
	return _from_behind


# The fight is over: the last glove is the one it will hold out, palm up.
func hold_out() -> void:
	for hand in _hands:
		if hand.visible and _offer == null:
			_offer = hand
	if _offer == null:
		return
	_from_above.visible = false
	_from_sides.visible = false
	_from_behind.visible = false
	_hands.erase(_offer)


# A spent glove comes back out of the sky and is on the floor at `at` in `seconds`.
func drop(at: Vector3, seconds: float) -> void:
	if _spent.is_empty():
		return
	var glove: Node3D = _spent.pop_back()
	glove.visible = true
	_fall(glove, at + Vector3.UP * DROP_FROM, at, seconds)


# The last glove puts its sign away and lets go of the machine.
func let_go(seconds: float) -> void:
	if _offer == null:
		return
	_unsign(_offer)
	var from := _offer.global_position
	_fall(_offer, from, Vector3(from.x, global_position.y, from.z), seconds)


func _fall(glove: Node3D, from: Vector3, at: Vector3, seconds: float) -> void:
	glove.global_position = from
	_down.append({"node": glove, "from": from, "at": at, "seconds": seconds, "age": 0.0, "landed": false,
		"yaw": Basis(Vector3.UP, 2.4 * _down.size()), "hop": Vector3.ZERO})


static func _unsign(glove: Node3D) -> void:
	(glove.get_node("StopSign") as Node3D).visible = false


# It comes down palm first, stands on the floor for a moment and falls over.
func _step_down(delta: float) -> void:
	for piece in _down:
		var glove: Node3D = piece["node"]
		if glove == _offer and _offered > 0.0:
			continue
		piece["age"] += delta
		var share := minf(1.0, piece["age"] / piece["seconds"])
		var over := 0.0
		if piece["landed"]:
			var t: float = clampf((piece["age"] - piece["seconds"]) / TOPPLE, 0.0, 1.0)
			over = t * t - 0.12 * sin(PI * clampf((piece["age"] - piece["seconds"] - TOPPLE) / 0.3, 0.0, 1.0))
			piece["hop"] += Vector3.DOWN * PULL * delta
			piece["at"] += piece["hop"] * delta
			_rest_on_ground(piece, delta)
		elif share >= 1.0:
			piece["landed"] = true
			landed.emit(piece["at"])
		var stands: Vector3 = piece["at"] + Vector3.UP * lerpf(STANDS_UP, LIES_UP, over)
		glove.global_position = (piece["from"] as Vector3).lerp(stands, share * share)
		var palm: Basis = piece["yaw"] * Basis(Vector3.RIGHT, -PI * 0.5 * (1.0 - over))
		glove.global_basis = glove.global_basis.orthonormalized().slerp(palm.orthonormalized(), 1.0 - exp(-14.0 * delta))


# A glove on the floor gives way to the ball, and never slows it.
func nudge(ball: Vector3, velocity: Vector3) -> void:
	for piece in _down:
		var off: Vector3 = piece["at"] - ball
		if piece["landed"] and Vector2(off.x, off.z).length() < NUDGE_R and off.y > -4.0 and piece["hop"].length() < 2.0 and velocity.length() > 2.0:
			var way := Vector3(velocity.x, 0.0, velocity.z) * NUDGE_SHARE + Vector3(off.x, 0.0, off.z).normalized() * 5.0
			piece["hop"] = way + Vector3.UP * 7.0


# A blow from below: every glove that lies on the floor jumps.
func hop(speed: float) -> void:
	for piece in _down:
		if piece["landed"] and piece["hop"].y < 1.0:
			piece["hop"].y = speed


# On the flat it drags to a stop; on the bank it slides back down to the floor.
func _rest_on_ground(piece: Dictionary, delta: float) -> void:
	var at: Vector3 = piece["at"]
	var up: float = ground.call(at.x, at.z)
	if at.y > up:
		return
	var hop: Vector3 = piece["hop"]
	var out := Vector3(-_slope(at, Vector3.RIGHT), 0.0, -_slope(at, Vector3.BACK)) * PULL * delta
	piece["at"].y = up
	piece["hop"] = Vector3(hop.x, maxf(0.0, -0.35 * hop.y), hop.z) * exp(-3.0 * delta) + out.limit_length(PULL * delta)


func _slope(at: Vector3, way: Vector3) -> float:
	return (float(ground.call(at.x + 0.2 * way.x, at.z + 0.2 * way.z)) - float(ground.call(at.x - 0.2 * way.x, at.z - 0.2 * way.z))) / 0.4


func held_out() -> Node3D:
	return _offer


# It comes to `at` with its fingers to the ball, and stays there once it has been there a moment. Where its place comes
# near the line from the player's `eye` to the ball it rises over that line, so it never hides the ball. One that lay
# behind the ball comes down out of the sky.
func offer(delta: float, at: Vector3, ball: Vector3, eye: Vector3) -> void:
	if _offer == null:
		return
	if _offered == 0.0:
		var behind := (_offer.global_position - ball).dot(ball - eye) < 0.0
		_offer_place = at + Vector3.UP * DROP_FROM if behind else _offer.global_position
	_offered += delta
	if _offered <= OFFER_FOLLOWS:
		var ease := 1.0 - exp(-OFFER_SETTLE * delta)
		_offer_place = _offer_place.lerp(at + Vector3.UP * OFFER_UP, ease)
		var to := Vector3(ball.x - at.x, 0.0, ball.z - at.z)
		if to.length() > 0.5:
			_offer.global_basis = Basis(_offer.global_basis.get_rotation_quaternion().slerp(Basis.looking_at(Vector3.UP, to.normalized()).get_rotation_quaternion(), ease))
	_offer.global_position = _over_the_sight(_offer_place, eye, ball)


static func _over_the_sight(at: Vector3, eye: Vector3, ball: Vector3) -> Vector3:
	var flat := Vector3(1.0, 0.0, 1.0)
	var line := (ball - eye) * flat
	var along := clampf(((at - eye) * flat).dot(line) / maxf(line.length_squared(), 0.01), 0.0, 1.0)
	var near := eye.lerp(ball, along)
	var close := 1.0 - smoothstep(OFFER_BESIDE.x, OFFER_BESIDE.y, ((at - near) * flat).length())
	return at + Vector3.UP * maxf(0.0, near.y + OFFER_OVER - at.y) * close


# A blow from `ball` that did not count. The glove it met flashes its sign and gives way a little. Where none stands, or
# the one there is away to strike, the sign shows on the tower over the ball.
func refuse(ball: Vector3) -> StopSign:
	var at := ball - global_position
	var best: Node3D = null
	for hand in _hands:
		if hand.visible and hand != _striker and hand.position.distance_to(at) < REFUSES_R \
				and (best == null or hand.position.distance_to(at) < best.position.distance_to(at)):
			best = hand
	if best != null:
		best.position -= best.position.slide(Vector3.UP).normalized() * GIVES_WAY
		var stop: StopSign = best.get_node("StopSign")
		stop.refuse()
		return stop
	var out := at.slide(Vector3.UP)
	out = out.normalized() if out.length() > 0.1 else Vector3.FORWARD
	_shut.transform = Transform3D(Basis.looking_at(out, Vector3.UP).scaled(Vector3.ONE * SHUT_SCALE),
		out * SHUT_OUT + Vector3.UP * clampf(at.y + SHUT_OVER, SHUT_UP.x, SHUT_UP.y))
	_shut.visible = true
	_shut_left = SHUT_SECONDS
	_shut.refuse()
	return _shut


# The glove nearest the blow leaves for good.
func knock_off(away: Vector3) -> void:
	var best: Node3D = null
	for hand in _hands:
		if hand.visible and _hands.size() > 1 and (best == null or hand.position.dot(away) < best.position.dot(away)):
			best = hand
	if best == null:
		return
	_hands.erase(best)
	_flying.append({"node": best, "velocity": away.normalized() * KNOCK_OUT + Vector3.UP * KNOCK_UP, "left": KNOCK_SECONDS})


func keep_one() -> void:
	while _hands.size() > 1:
		_spend(_hands.pop_back())


# Out of the fight, and out of sight until the end of it.
func _spend(glove: Node3D) -> void:
	glove.visible = false
	_unsign(glove)
	_spent.append(glove)


func _step_flying(delta: float) -> void:
	for piece in _flying.duplicate():
		piece["left"] -= delta
		piece["velocity"] += Vector3.DOWN * PULL * delta
		piece["node"].position += piece["velocity"] * delta
		piece["node"].rotate_x(5.0 * delta)
		if piece["left"] <= 0.0:
			_spend(piece["node"])
			_flying.erase(piece)

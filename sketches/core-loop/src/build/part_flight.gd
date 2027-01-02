extends Node3D
# A part on its way to the ball, taken in passing (an open cache, world/activities.gd). It is the player's already;
# this is its picture: the piece the ball will wear, seen from its long side, with dashes along the way it came.
# All of it is measured from the ball, so it keeps up at any speed and nothing is left behind to rush past the camera.
# What answers at the ball waits for it (SignalWire.listen_part_shown), and so does the piece the ball wears: it lands
# where that piece will be by then, lying as it lies, and a thin ring closes round it: latched on. A flight that ends before (pause, next park) puts it on at once.

const Accretion := preload("res://src/build/accretion.gd")
const Hunts := preload("res://src/build/hunts.gd")
const PairSeat := preload("res://src/build/pair_seat.gd")
const Palette := preload("res://src/core/palette.gd")
const Parts := preload("res://src/build/parts.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const FLY_S := 0.25
const DASH_FADE_S := 0.15
# How high it rises on the way, in metres: less the farther round the ball it has to go, so that it need not hurry.
const RISE := 1.8
const RISE_FAR := 0.2
# How far it keeps from the ball's skin until it lands.
const PASSES_M := 0.2
# It keeps one pace, and slows to this many metres a second as it lands.
const LANDS_AT_M_S := 13.6
const STEPS := 32
# A ball that runs into something turns otherwise from then on, and the place on it is suddenly elsewhere: the part goes
# there no faster than this, and has this much longer for it. It lands from no farther off than LANDS_FROM_M, if it can.
const FASTEST_M_S := 29.0
const LATE_S := 0.16
const LANDS_FROM_M := 0.28
const LANDS_TURNED := deg_to_rad(40.0)
# So near it comes in the picture before, where pictures are long.
const LAST_STEP_M := 0.23
# So deep the worn piece itself sits in the ball. Until the landing the part stays out.
const WORN_DEEP_M := 0.045
# A low place on the ring lies deeper in the ball. From so near the part sinks into it by shares.
const SINKS_FROM_M := 0.5
# Where a part lands that has no place on the ball, in ball radii from its middle: on the upper side it comes from.
const LAND_ASIDE := 0.75
const LAND_UP := 0.85
const SIZE_FROM := 1.0
const SIZE_TO := 1.25
# Leaned toward the camera, so that its side and the ring round its foot are both seen, and rolled upright on the way.
const LEAN := 0.6
const ROLL := -PI * 0.5
const RIM_M := 0.02
# This near to the ball's middle it lies flat to the ball, so that no corner of it cuts in. It turns this fast.
const FLAT_M := 2.4 * Tuning.RADIUS
const TURNS_RAD_S := deg_to_rad(1800.0)
# Until this long before the landing it stays behind the ball or beside it, as the camera sees it.
const COMES_ROUND_S := 0.05
# From the middle of the ball's picture: what the pilot fills, and how near a landing counts as straight in front.
const PILOT := 0.5 * Tuning.RADIUS
const MIDDLE := 0.3 * Tuning.RADIUS
# How much a landing beside the pilot stays on the side it was on, for a place right behind the pilot.
const KEEPS_SIDE := 0.4 * Tuning.RADIUS
const DASHES := 5
const DASH_LONG_M := 0.4
const DASH_STEP_M := 0.75
const DASH_RADIUS := 0.15
# A ring from the part's double width down to its edge.
const LATCH_S := 0.2
const RING_BEGINS := 0.25
const RING_GOES := 0.38
const LATCH_THIN := 0.96
# No dash is drawn over the ball, or nearer to the camera than the ball's near side.
const CLEAR_OF_BALL := 1.4 * Tuning.RADIUS

var landed := false
var _ctx
var _part_id := ""
var _held := false
var _seat := Vector3.ZERO
var _from := Vector3.ZERO
var _lands := Transform3D.IDENTITY
var _ball_was := Basis.IDENTITY
var _spin := Vector3.ZERO
var _ticks_was := 0
var _passed_was := 0.0
var _picture_s := 0.0
var _lies := Basis.IDENTITY
var _shown_s := 0.0
var _path: Array[Vector3] = []
var _piece: Node3D
var _reach := 0.0
var _box := AABB()
var _landed_s := INF
var _long_way := Basis.IDENTITY
var _dashes: Array[MeshInstance3D] = []
var _latch: MeshInstance3D
var _latch_gone := false


# Call it just before the part is gained. The flight belongs to `parent` and goes with it.
func fly(parent: Node, part_id: String, at: Vector3, ctx) -> void:
	dress(part_id)
	parent.add_child(self)
	_leave(part_id, at, ctx)


# Builds the piece and its dashes, not yet on a way: a park's loading draws one to have it ready.
func dress(part_id: String) -> void:
	_part_id = part_id
	name = "PartFlight"
	top_level = true
	_piece = PairSeat.loose_view(part_id) if Hunts.side_of(part_id) >= 0 else Accretion.piece(part_id)
	add_child(_piece)
	var box := AABB()
	var views: Array = _piece.find_children("*", "MeshInstance3D", true, false)
	if _piece is MeshInstance3D:
		views.append(_piece)
	for view: MeshInstance3D in views:
		view.material_overlay = _rim()
		var its := _within(view) * view.mesh.get_aabb()
		box = its if box.size == Vector3.ZERO else box.merge(its)
	_box = box
	_reach = box.get_longest_axis_size() * 0.5
	if box.size.z > box.size.x:
		_long_way = Basis(Vector3.UP, PI * 0.5)
	var d: Resource = Parts.def(part_id)
	var glow := _glowing(RewardGates.rarity_color(String(d.rarity) if d != null else "common"))
	var shape := CylinderMesh.new()
	shape.top_radius = 1.0
	shape.bottom_radius = 0.7
	shape.height = 1.0
	shape.radial_segments = 8
	shape.rings = 1
	for i in DASHES:
		var dash := MeshInstance3D.new()
		dash.name = "Dash%d" % i
		dash.mesh = shape
		dash.material_override = glow
		add_child(dash)
		_dashes.append(dash)
	var ring := TorusMesh.new()
	ring.outer_radius = 1.0
	ring.inner_radius = LATCH_THIN
	ring.rings = 40
	ring.ring_segments = 6
	_latch = MeshInstance3D.new()
	_latch.name = "Latch"
	_latch.mesh = ring
	_latch.material_override = _glowing(Palette.LEDGER_CREAM)
	_latch.scale = Vector3.ONE * _reach
	add_child(_latch)


# From leaving the cache until nothing of it is left to be seen.
func lasts_s() -> float:
	return FLY_S + LATE_S + maxf(DASH_FADE_S, LATCH_S)


func latch() -> MeshInstance3D:
	return _latch


# Where it lands, from the ball's middle.
func lands_at() -> Vector3:
	return _lands.origin


func dashes_shown() -> int:
	return _dashes.filter(func(dash) -> bool: return dash.visible).size()


func piece() -> Node3D:
	return _piece


func metres_to_go() -> float:
	return _path[-1].distance_to(_lands.origin)


func _leave(part_id: String, at: Vector3, ctx) -> void:
	_ctx = ctx
	_from = at - ctx.player.shown_position()
	# A part that lies in the middle of the ball has no side to come from: it comes from above.
	if _from.length() < 0.01:
		_from = Vector3.UP * 0.01
	var aside := Vector3(_from.x, 0.0, _from.z)
	_seat = (aside.limit_length(1.0) * LAND_ASIDE + Vector3.UP * LAND_UP) * Tuning.RADIUS
	_ball_was = ctx.player.roll_node().global_basis.orthonormalized()
	_ticks_was = Engine.get_physics_frames()
	_spin = Vector3.UP.cross(ctx.player.planar_velocity()) / Tuning.RADIUS
	ctx.build.hold_back(part_id)
	_held = true
	_show(0.0)
	var whole := lasts_s()
	var way := create_tween()
	way.tween_method(_show, 0.0, whole, whole)
	way.tween_callback(queue_free)


func put_on() -> void:
	if _held and is_instance_valid(_ctx.build):
		_ctx.build.put_on(_part_id, landed)
	_held = false


func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_DISABLED, NOTIFICATION_EXIT_TREE] and _held:
		put_on()
		hide()
		queue_free()


func _show(seconds: float) -> void:
	var ball: Vector3 = _ctx.player.shown_position()
	global_transform = Transform3D(Basis.IDENTITY, ball)
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else ball + Vector3(0.0, 3.0, 8.0)
	if not landed:
		_follow_roll(seconds - _shown_s)
		_move(seconds, seconds - _shown_s, eye - ball)
		_shown_s = seconds
	_lay_dashes(1.0 - clampf((seconds - _landed_s) / DASH_FADE_S, 0.0, 1.0), eye, ball)
	_close_latch(seconds - _landed_s, (eye - ball).normalized())


# How fast the drawn ball turns, so that the part meets its place on it. Without frame smoothing the ball is drawn in
# ticks, one in this picture and two in the next, so there its turn is shared among the ticks and not over the time.
func _follow_roll(passed: float) -> void:
	var now: Basis = _ctx.player.roll_node().global_basis.orthonormalized()
	var ticks := Engine.get_physics_frames()
	var lasted := passed if get_tree().physics_interpolation else (ticks - _ticks_was) * get_physics_process_delta_time()
	if lasted > 0.0:
		var turn := Quaternion(now * _ball_was.inverse())
		_spin = turn.get_axis() * wrapf(turn.get_angle(), -PI, PI) / lasted if turn.get_angle() > 0.001 else Vector3.ZERO
	if passed > 0.0:
		# One long picture does not make the next one long.
		_picture_s = minf(passed, _passed_was) if _passed_was > 0.0 else passed
		_passed_was = passed
	_ticks_was = ticks
	_ball_was = now


# How far the drawn ball will have turned in `left` seconds.
func _rolls(left: float) -> Vector3:
	if get_tree().physics_interpolation:
		return _spin * left
	var tick := get_physics_process_delta_time()
	return _spin * tick * maxf(0.0, floorf(Engine.get_physics_interpolation_fraction() + left / tick - 0.01))


# Where on the ball it may land, seen from `eye`: at `place`, or if it would lie over the pilot there, at the nearest
# spot beside. The shell is cut open in front of the pilot, so the worn piece is not drawn there either.
func free_place(place: Vector3, eye: Vector3) -> Vector3:
	var beside := place.slide(eye)
	var free := _beside_pilot() * place.length()
	if place.dot(eye) <= 0.0 or beside.length() >= free:
		return place
	var was := (_from if _path.is_empty() else _lands.origin).slide(eye).normalized()
	var out := beside + was * KEEPS_SIDE * (1.0 - beside.length() / free)
	if out.length() < 0.05:
		out = was
	return out.normalized() * free + eye * sqrt(place.length_squared() - free * free)


# How far from the middle of the ball's picture a part lying on the ball must be to leave the pilot free, for a ball
# of radius 1: the distance less the part's half width, which is seen aslant there, is the pilot's half width.
func _beside_pilot() -> float:
	var half := _reach * SIZE_TO / Tuning.RADIUS
	var pilot := PILOT / Tuning.RADIUS
	return minf((pilot + half * sqrt(1.0 + half * half - pilot * pilot)) / (1.0 + half * half), 1.0)


# The shape of its way, from the ball's middle, `t` from 0 to 1, when the camera stands towards `eye`: round the back of the ball, never between
# the camera and the ball. To a place on the near side it comes round the edge at the very end, clear of the pilot.
func way_at(t: float, eye: Vector3) -> Vector3:
	var clear := Tuning.RADIUS + PASSES_M
	var lands := _lands.origin
	var edge := lands.normalized() * maxf(clear, lands.length())
	if lands.dot(eye) > 0.0:
		var out := lands.slide(eye)
		edge = (out if out.length() > MIDDLE else _from.slide(eye)).normalized() * maxf(clear, out.length())
	var turns := 1.0 - COMES_ROUND_S / FLY_S
	var by := minf(t / turns, 1.0)
	var rise := lerpf(RISE, RISE_FAR, smoothstep(0.2, 0.7, _from.angle_to(lands) / PI))
	var at := _from.lerp(edge, smoothstep(0.0, 1.0, by)) + Vector3.UP * sin(by * PI) * rise
	var beside := at.slide(eye)
	var wide := beside.length()
	var nearest := (wide - clear) * 2.0 if wide > clear else -sqrt(clear * clear - wide * wide)
	at = beside + eye * lerpf(at.dot(eye), minf(at.dot(eye), nearest), smoothstep(0.0, 0.4, t))
	return _off_pilot(at.lerp(lands, pow(maxf(0.0, (t - turns) / (1.0 - turns)), 1.5)), eye)


func _off_pilot(at: Vector3, eye: Vector3) -> Vector3:
	var beside := at.slide(eye)
	var free := _beside_pilot() * _lands.origin.length()
	return at + beside.normalized() * (free - beside.length()) if at.dot(eye) > 0.0 and beside.length() < free else at


# How deep the part cuts into the ball there.
func _deep_at(at: Vector3, lies: Basis) -> float:
	var middle := lies.inverse() * -at
	return Tuning.RADIUS - (lies * (middle.clamp(_box.position, _box.end) - middle)).length()


# As far as the part lies, all of it, outside the ball.
func _out_of_ball(at: Vector3, lies: Basis, deep: float) -> Vector3:
	for i in 3:
		var lacks := _deep_at(at, lies) - deep
		if lacks <= 0.0:
			break
		at += at.normalized() * lacks
	return at


# Along that way at one pace, whatever its shape, and slower as it lands.
func _paced(t: float, eye: Vector3) -> Vector3:
	var way: Array[Vector3] = [way_at(0.0, eye)]
	var whole := 0.0
	for i in range(1, STEPS + 1):
		way.append(way_at(float(i) / STEPS, eye))
		whole += way[i].distance_to(way[i - 1])
	var picture := maxf(_picture_s, 1.0 / 60.0)
	var last := minf(minf(LANDS_AT_M_S, LAST_STEP_M / picture) * FLY_S, whole * 0.55)
	var slows := 1.0 - picture / FLY_S * 1.2
	var gone := minf((whole - last * (1.0 - slows)) / slows * t, whole - last * (1.0 - t))
	for i in range(1, STEPS + 1):
		var step := way[i].distance_to(way[i - 1])
		if gone <= step and step > 0.0:
			return way[i - 1].lerp(way[i], maxf(gone, 0.0) / step)
		gone -= step
	return way[-1]


# Where it lands if it does so in `left` seconds: the ball has rolled on by then.
func _place_in(left: float, eye: Vector3) -> Transform3D:
	var rolls := _rolls(left)
	var turn := Basis(rolls.normalized(), rolls.length()) if rolls.length() > 0.0001 else Basis.IDENTITY
	var place: Transform3D = _ctx.build.place_worn(_part_id, Transform3D(Basis.IDENTITY, _seat), turn)
	var free := free_place(place.origin, eye)
	return place if free.is_equal_approx(place.origin) \
		else Transform3D(Basis(Quaternion(place.origin.normalized(), free.normalized())) * place.basis, free)


func _kept_up(at: Vector3, passed: float) -> Vector3:
	var was := _path[-1]
	var most := FASTEST_M_S * passed
	if was.distance_to(at) <= most:
		return at
	if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, was, at).length() >= Tuning.RADIUS:
		return was + (at - was).limit_length(most)
	# Its place is on the other side by now: round the ball, and close to it, where the way is short.
	var across := was.cross(at)
	var closer := clampf(was.length() - Tuning.RADIUS - PASSES_M, 0.0, most * 0.7)
	var far := was.length() - closer
	return was.normalized().rotated((across if across.length() > 0.01 else was.cross(Vector3.UP)).normalized(),
		minf(sqrt(most * most - closer * closer) / was.length(), was.angle_to(at))) * far


# How long until it lands. It does so in a picture, not between two: in the one nearest to the end of its way. A fast
# ball rolls on by more than half a metre from one picture to the next, so its place is reckoned for that very picture.
# If a long picture came in between, its place is elsewhere by then: it lands in the first one it can still be there for.
func _left(seconds: float, passed: float, eye: Vector3) -> float:
	if passed == 0.0:
		return FLY_S
	var pictures := roundi((FLY_S - seconds) / _picture_s)
	if pictures <= 0:
		var here := _place_in(0.0, eye)
		if seconds >= FLY_S + LATE_S - 0.001 or (_path[-1].distance_to(here.origin) <= LANDS_FROM_M and _turned_from(here) <= LANDS_TURNED):
			return 0.0
	var first := maxi(1, pictures)
	var best := first
	var least := INF
	for i in range(first, maxi(first, ceili((FLY_S + LATE_S - seconds) / _picture_s - 0.01)) + 1):
		var place := _place_in(i * _picture_s, eye)
		var lacks := maxf(_way_round(_path[-1], place.origin) - i * _picture_s * FASTEST_M_S, _turned_from(place) - i * _picture_s * TURNS_RAD_S)
		if lacks < least:
			least = lacks
			best = i
		if lacks <= 0.0:
			break
	return best * _picture_s


func _turned_from(place: Transform3D) -> float:
	return Quaternion(_lies).angle_to(Quaternion(place.basis.orthonormalized()))


# As the part flies: straight, or round the ball if that is in the way.
static func _way_round(from: Vector3, to: Vector3) -> float:
	if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, from, to).length() >= Tuning.RADIUS:
		return from.distance_to(to)
	return from.angle_to(to) * (Tuning.RADIUS + PASSES_M) + absf(from.length() - to.length())


func _move(seconds: float, passed: float, back: Vector3) -> void:
	var eye := back.normalized()
	var left := _left(seconds, passed, eye)
	var t := minf(seconds / FLY_S, 1.0) if left > 0.0 else 1.0
	var near := smoothstep(0.0, 1.0, t)
	_lands = _place_in(left, eye)
	landed = left == 0.0
	_piece.visible = not landed
	if landed:
		_landed_s = seconds
		_path.append(_lands.origin)
		_piece.transform = Transform3D(_lands.basis.orthonormalized().scaled(Vector3.ONE * SIZE_TO), _lands.origin)
		put_on()
		return
	var at := _paced(t, eye)
	if not _path.is_empty():
		at = _off_pilot(_kept_up(at, passed), eye)
	back.y = 0.0
	var facing := Basis.looking_at(-back if back.length() > 0.1 else Vector3.FORWARD, Vector3.UP)
	var seen := (facing * Basis(Vector3.BACK, ROLL * (1.0 - near)) * Basis(Vector3.RIGHT, LEAN) * _long_way).orthonormalized()
	_lies = _turned(seen, at, passed, left)
	var drawn := _lies.scaled(Vector3.ONE * lerpf(SIZE_FROM, SIZE_TO, near))
	var lies_deep := _deep_at(_lands.origin, _lands.basis.orthonormalized().scaled(Vector3.ONE * SIZE_TO))
	var deep := WORN_DEEP_M * smoothstep(1.0 - COMES_ROUND_S / FLY_S, 1.0, t)
	at = _out_of_ball(at, drawn, maxf(deep, lies_deep * (1.0 - smoothstep(0.0, SINKS_FROM_M, at.distance_to(_lands.origin)))))
	_path.append(at)
	_piece.transform = Transform3D(drawn, at)


# Its long side to the camera, then flat to the ball, and spun by equal shares into the way the ball wears it.
func _turned(seen: Basis, at: Vector3, passed: float, left: float) -> Basis:
	var most := TURNS_RAD_S * passed
	if at.length() >= FLAT_M:
		return seen if passed == 0.0 else _towards(_lies, Quaternion(seen * _lies.inverse()), most)
	var worn := _lands.basis.orthonormalized()
	var out := worn.inverse() * _lands.origin.normalized()
	var was := seen if passed == 0.0 else _lies
	var now := _towards(was, Quaternion((was * out).normalized(), at.normalized()), PI if passed == 0.0 else most)
	var flat := Basis(Quaternion((now * out).normalized(), at.normalized())) * now
	var home := Basis(Quaternion(_lands.origin.normalized(), at.normalized())) * worn
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	var spin := (flat * side).signed_angle_to(home * side, at.normalized())
	return (Basis((now * out).normalized(), spin * (passed / (left + passed) if passed > 0.0 else 0.0)) * now).orthonormalized()


static func _towards(from: Basis, turn: Quaternion, most: float) -> Basis:
	var angle := wrapf(turn.get_angle(), -PI, PI)
	return from if absf(angle) < 0.0001 else (Basis(turn.get_axis().normalized(), clampf(angle, -most, most)) * from).orthonormalized()


# Round the piece on the ball, as the ball carries it.
func _close_latch(since: float, eye: Vector3) -> void:
	_latch.visible = landed and since <= LATCH_S and not _latch_gone
	if not _latch.visible:
		return
	var place: Vector3 = _ctx.build.place_worn(_part_id, _lands).origin
	var out := place.normalized()
	if not _may_ring(out.dot(eye), since == 0.0):
		_latch_gone = true
		_latch.visible = false
		return
	var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
	var wide := _reach * lerpf(2.0, 1.0, smoothstep(0.0, 1.0, since / LATCH_S))
	_latch.transform = Transform3D(Basis(side, out, side.cross(out)).scaled(Vector3.ONE * wide), place)


# On the pilot's side of the ball a ring would frame the pilot and read as a shield. `toward` is 1 for a place right in
# front of the pilot, 0 at the edge of the ball's picture. It may begin only this side of the first border and is gone
# for good past the second, so it never blinks.
func _may_ring(toward: float, begins: bool) -> bool:
	return toward <= (RING_BEGINS if begins else RING_GOES)


# They go out from the far end once the part has landed.
func _lay_dashes(left: float, eye: Vector3, ball: Vector3) -> void:
	var whole := 0.0
	for i in range(1, _path.size()):
		whole += _path[i].distance_to(_path[i - 1])
	var first := _reach * SIZE_TO + DASH_LONG_M
	var shown := minf(whole, first + DASHES * DASH_STEP_M) * left
	for i in DASHES:
		var near_end := first + i * DASH_STEP_M
		var dash := _dashes[i]
		dash.visible = near_end + DASH_LONG_M <= shown
		if not dash.visible:
			continue
		var head := _back_along(near_end)
		var tail := _back_along(near_end + DASH_LONG_M)
		var way := head - tail
		dash.visible = way.length() > 0.01 and _clear(global_position + head, eye, ball) and _clear(global_position + tail, eye, ball)
		if not dash.visible:
			continue
		var along := way.normalized()
		var across := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
		var wide := DASH_RADIUS * (1.0 - 0.6 * i / DASHES)
		dash.transform = Transform3D(Basis(across * wide, way, across.cross(along) * wide), (head + tail) * 0.5)


static func _clear(at: Vector3, eye: Vector3, ball: Vector3) -> bool:
	var sight := (ball - eye).normalized()
	var to := at - eye
	return to.length() > eye.distance_to(ball) - Tuning.RADIUS and (to - sight * to.dot(sight)).length() > CLEAR_OF_BALL


func _back_along(metres: float) -> Vector3:
	for i in range(_path.size() - 1, 0, -1):
		var step := _path[i].distance_to(_path[i - 1])
		if metres <= step and step > 0.0:
			return _path[i].lerp(_path[i - 1], metres / step)
		metres -= step
	return _path[0]


func _within(view: Node3D) -> Transform3D:
	var at := Transform3D.IDENTITY
	var node := view
	while node != _piece:
		at = node.transform * at
		node = node.get_parent()
	return at


static func _glowing(color: Color) -> Material:
	return PropMeshes.cached_material("part_dash:" + color.to_html(), func(): return Palette.solid(color, 0.9, false))


static func _rim() -> Material:
	return PropMeshes.cached_material("part_flight_rim", func():
		var mat := Palette.solid(Color.BLACK, 0.0, false)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_FRONT
		mat.grow = true
		mat.grow_amount = RIM_M / SIZE_TO
		return mat)

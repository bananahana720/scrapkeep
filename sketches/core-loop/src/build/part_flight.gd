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
const DASHES := 5
const DASH_LONG_M := 0.4
const DASH_STEP_M := 0.75
const DASH_RADIUS := 0.15
# A ring from the part's double width down to its edge; a better part has a second one after it.
const LATCH_S := 0.2
const LATCH_NEXT_S := 0.15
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
var _lies := Basis.IDENTITY
var _shown_s := 0.0
var _path: Array[Vector3] = []
var _piece: Node3D
var _reach := 0.0
var _long_way := Basis.IDENTITY
var _dashes: Array[MeshInstance3D] = []
var _latches: Array[MeshInstance3D] = []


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
	for i in 1 if d == null or String(d.rarity) == "common" else 2:
		var latch := MeshInstance3D.new()
		latch.name = "Latch%d" % i
		latch.mesh = ring
		latch.material_override = _glowing(Palette.LEDGER_CREAM)
		latch.scale = Vector3.ONE * _reach
		add_child(latch)
		_latches.append(latch)


# From leaving the cache until nothing of it is left to be seen.
func lasts_s() -> float:
	return FLY_S + maxf(DASH_FADE_S, LATCH_S + LATCH_NEXT_S * (_latches.size() - 1))


func latches() -> Array[MeshInstance3D]:
	return _latches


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
	var aside := Vector3(_from.x, 0.0, _from.z)
	_seat = (aside.limit_length(1.0) * LAND_ASIDE + Vector3.UP * LAND_UP) * Tuning.RADIUS
	_ball_was = ctx.player.roll_node().global_basis.orthonormalized()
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
		_move(minf(seconds / FLY_S, 1.0), seconds - _shown_s, eye - ball)
		_shown_s = seconds
	_lay_dashes(1.0 - clampf((seconds - FLY_S) / DASH_FADE_S, 0.0, 1.0), eye, ball)
	_close_latches(seconds - FLY_S, (eye - ball).normalized())


# How fast the drawn ball turns, so that the part meets its place on it.
func _follow_roll(passed: float) -> void:
	var now: Basis = _ctx.player.roll_node().global_basis.orthonormalized()
	if passed > 0.0:
		var turn := Quaternion(now * _ball_was.inverse())
		_spin = _spin.lerp(turn.get_axis() * wrapf(turn.get_angle(), -PI, PI) / passed, 0.5) if turn.get_angle() > 0.001 else _spin * 0.5
	_ball_was = now


# Where on the ball it may land, seen from `eye`: at `place`, or if it would lie over the pilot there, at the nearest
# spot beside. The shell is cut open in front of the pilot, so the worn piece is not drawn there either.
func free_place(place: Vector3, eye: Vector3) -> Vector3:
	var beside := place.slide(eye)
	var free := _beside_pilot() * place.length()
	if place.dot(eye) <= 0.0 or beside.length() >= free:
		return place
	var out := beside if beside.length() > 0.05 else _from.slide(eye)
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
	at = at.lerp(lands, pow(maxf(0.0, (t - turns) / (1.0 - turns)), 1.5))
	beside = at.slide(eye)
	var free := _beside_pilot() * lands.length()
	if at.dot(eye) > 0.0 and beside.length() < free:
		at += beside.normalized() * (free - beside.length())
	return at


# Along that way at one pace, whatever its shape, and slower as it lands.
func _paced(t: float, eye: Vector3) -> Vector3:
	var way: Array[Vector3] = [way_at(0.0, eye)]
	var whole := 0.0
	for i in range(1, STEPS + 1):
		way.append(way_at(float(i) / STEPS, eye))
		whole += way[i].distance_to(way[i - 1])
	var last := minf(LANDS_AT_M_S * FLY_S, whole * 0.55)
	var slows := 1.0 - 1.0 / 60.0 / FLY_S * 1.2
	var gone := minf((whole - last * (1.0 - slows)) / slows * t, whole - last * (1.0 - t))
	for i in range(1, STEPS + 1):
		var step := way[i].distance_to(way[i - 1])
		if gone <= step and step > 0.0:
			return way[i - 1].lerp(way[i], maxf(gone, 0.0) / step)
		gone -= step
	return way[-1]


func _move(t: float, passed: float, back: Vector3) -> void:
	var near := smoothstep(0.0, 1.0, t)
	var left := FLY_S * (1.0 - t)
	var turn := Basis(_spin.normalized(), _spin.length() * left) if _spin.length() > 0.001 else Basis.IDENTITY
	_lands = _ctx.build.place_worn(_part_id, Transform3D(Basis.IDENTITY, _seat), turn)
	var free := free_place(_lands.origin, back.normalized())
	if not free.is_equal_approx(_lands.origin):
		_lands = Transform3D(Basis(Quaternion(_lands.origin.normalized(), free.normalized())) * _lands.basis, free)
	var at := _paced(t, back.normalized())
	_path.append(at)
	landed = t == 1.0
	_piece.visible = not landed
	if landed:
		put_on()
	back.y = 0.0
	var facing := Basis.looking_at(-back if back.length() > 0.1 else Vector3.FORWARD, Vector3.UP)
	var seen := (facing * Basis(Vector3.BACK, ROLL * (1.0 - near)) * Basis(Vector3.RIGHT, LEAN) * _long_way).orthonormalized()
	_lies = _turned(seen, at, passed, left)
	_piece.transform = Transform3D(_lies.scaled(Vector3.ONE * lerpf(SIZE_FROM, SIZE_TO, near)), at)


# Its long side to the camera, then flat to the ball, and spun by equal shares into the way the ball wears it.
func _turned(seen: Basis, at: Vector3, passed: float, left: float) -> Basis:
	if left == 0.0:
		return _lands.basis.orthonormalized()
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
	return (Basis((now * out).normalized(), spin * passed / (left + passed)) * now).orthonormalized()


static func _towards(from: Basis, turn: Quaternion, most: float) -> Basis:
	var angle := wrapf(turn.get_angle(), -PI, PI)
	return from if absf(angle) < 0.0001 else (Basis(turn.get_axis().normalized(), clampf(angle, -most, most)) * from).orthonormalized()


# Round the piece on the ball, as the ball carries it. Not to be seen while it would lie over the pilot.
func _close_latches(since: float, eye: Vector3) -> void:
	for i in _latches.size():
		var latch := _latches[i]
		var by := (since - i * LATCH_NEXT_S) / LATCH_S
		latch.visible = landed and by >= 0.0 and by <= 1.0
		if not latch.visible:
			continue
		var place: Vector3 = _ctx.build.place_worn(_part_id, _lands).origin
		var out := place.normalized()
		var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized()
		var wide := _reach * lerpf(2.0, 1.0, smoothstep(0.0, 1.0, by))
		latch.transform = Transform3D(Basis(side, out, side.cross(out)).scaled(Vector3.ONE * wide), place)
		for step in 16:
			var rim := latch.transform * Vector3(cos(TAU * step / 16.0), 0.0, sin(TAU * step / 16.0))
			if rim.dot(eye) > 0.0 and rim.slide(eye).length() < PILOT * 1.2:
				latch.visible = false
				break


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

extends Node3D
# A part on its way to the ball, taken in passing (an open cache, world/activities.gd). It is the player's already;
# this is its picture: the piece the ball will wear, seen from its long side, with dashes along the way it came.
# All of it is measured from the ball, so it keeps up at any speed and nothing is left behind to rush past the camera.
# What answers at the ball waits for it (SignalWire.listen_part_shown), and so does the piece the ball wears.

const Accretion := preload("res://src/build/accretion.gd")
const Hunts := preload("res://src/build/hunts.gd")
const PairSeat := preload("res://src/build/pair_seat.gd")
const Palette := preload("res://src/core/palette.gd")
const Parts := preload("res://src/build/parts.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const FLY_S := 0.22
const DASH_FADE_S := 0.15
const RISE := 1.8
# Where it lands, in ball radii from the ball's middle: on the upper side it comes from, clear of the aim dot.
const LAND_ASIDE := 0.75
const LAND_UP := 0.85
const SIZE_FROM := 1.0
const SIZE_TO := 1.25
# Leaned toward the camera, so that its side and the ring round its foot are both seen, and rolled upright on the way.
const LEAN := 0.6
const ROLL := -PI * 0.5
const RIM_M := 0.02
const DASHES := 5
const DASH_LONG_M := 0.4
const DASH_STEP_M := 0.75
const DASH_RADIUS := 0.15
# No dash is drawn over the ball, or nearer to the camera than the ball's near side.
const CLEAR_OF_BALL := 1.4 * Tuning.RADIUS

var landed := false
var _ctx
var _part_id := ""
var _seat := Vector3.ZERO
var _away := Vector3.ZERO
var _path: Array[Vector3] = []
var _piece: Node3D
var _reach := 0.0
var _long_way := Basis.IDENTITY
var _dashes: Array[MeshInstance3D] = []


static func send(parent: Node, part_id: String, at: Vector3, ctx) -> Node3D:
	var flight = new()
	flight.dress(part_id)
	parent.add_child(flight)
	flight._leave(at, ctx)
	return flight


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


# Where it lands, from the ball's middle.
func lands_at() -> Vector3:
	return _target() - _ctx.player.shown_position()


func dashes_shown() -> int:
	return _dashes.filter(func(dash) -> bool: return dash.visible).size()


func metres_to_go() -> float:
	return _path[-1].length()


func _leave(at: Vector3, ctx) -> void:
	_ctx = ctx
	if Hunts.side_of(_part_id) < 0:
		var aside: Vector3 = at - ctx.player.shown_position()
		aside.y = 0.0
		_seat = (aside.limit_length(1.0) * LAND_ASIDE + Vector3.UP * LAND_UP) * Tuning.RADIUS
	_away = at - _target()
	_ctx.build.accretion.wear(_part_id, false)
	_show(0.0)
	var whole := FLY_S + DASH_FADE_S
	var fly := create_tween()
	fly.tween_method(_show, 0.0, whole, whole)
	fly.tween_callback(queue_free)


func _exit_tree() -> void:
	if _ctx != null and not landed:
		_ctx.build.accretion.wear(_part_id, true)


func _target() -> Vector3:
	return _ctx.build.arrival_point(_part_id) + _seat


func _show(seconds: float) -> void:
	global_transform = Transform3D(Basis.IDENTITY, _target())
	var ball: Vector3 = _ctx.player.shown_position()
	var camera := get_viewport().get_camera_3d()
	var eye := camera.global_position if camera != null else ball + Vector3(0.0, 3.0, 8.0)
	var t := minf(seconds / FLY_S, 1.0)
	var near := smoothstep(0.0, 1.0, t)
	if not landed:
		_path.append(_away * (1.0 - near) + Vector3.UP * sin(t * PI) * RISE)
		landed = t == 1.0
		_piece.visible = not landed
		if landed:
			_ctx.build.accretion.wear(_part_id, true)
		var back := eye - ball
		back.y = 0.0
		var facing := Basis.looking_at(-back if back.length() > 0.1 else Vector3.FORWARD, Vector3.UP)
		_piece.transform = Transform3D((facing * Basis(Vector3.BACK, ROLL * (1.0 - near)) * Basis(Vector3.RIGHT, LEAN) * _long_way)
			.scaled(Vector3.ONE * lerpf(SIZE_FROM, SIZE_TO, near)), _path[-1])
	_lay_dashes(1.0 - clampf((seconds - FLY_S) / DASH_FADE_S, 0.0, 1.0), eye, ball)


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

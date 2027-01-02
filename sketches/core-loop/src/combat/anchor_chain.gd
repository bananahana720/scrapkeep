extends "res://src/combat/cable_view.gd"

# The anchor on its chain, from the tick in which it leaves the mast until it hangs there again. It flies down the lane
# with the blow, bites into the ground or the ball, and is wound home in pulls. Picture only: what the blow does is
# decided in cable_crew.gd. Chain does not stretch: its links leave the mast and go back to it at one distance.

const Tuning := preload("res://src/movement/tuning.gd")

enum Way { IN, OUT, BITES, HELD, HOME }

# The last bit to a ball that it has reached: that one is hurt already.
const TO_BALL_S := 0.07
const ARC := 0.7
const TURNS_IN := 0.3
# It sits in the ground for a moment, then comes home in so many pulls, in this time from the end of the lane.
const BITE_REST_S := 0.14
const HAUL_S := 1.3
const HAUL_LEAST_S := 0.75
const PULLS := 5.0
const PULL_SHARE := 0.72
# On the last stretch it is lifted off the ground and up to the mast.
const LIFT_FROM := 0.74
# The line has parted: it whips back.
const WHIP_S := 0.4
# From the middle of the anchor to its ring, and how far its flukes reach over the ball.
const TO_RING := 0.80
const GRIP := 0.35
const LIES := 0.32
# Never deeper than this under the machine's feet: past an island's edge it hangs.
const DEEPEST := 2.5
const LINKS := 72
const PITCH := 0.27
# Metres of chain for each radian of the drum, wide enough apart that its arms are seen to turn.
const PER_RADIAN := 1.1
# How far slack chain hangs through, and how wide its loops swing as it runs out.
const SLACK := 0.9
const LOOPS := 0.28

var _iron: MeshInstance3D
var _way := Way.IN
var _age := 0.0
var _from := Transform3D.IDENTITY
var _to := Vector3.ZERO
var _parted := false
var _whips := false
var _seat := Transform3D.IDENTITY
# Where it was a tick ago, for the pictures in between.
var _was := Transform3D.IDENTITY
var _slack := 0.0
var _loops := 0.0


func _init(unit: Node3D) -> void:
	super(unit)
	name = "AnchorChain"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_physics_process(false)
	_pieces.instance_count = 0
	var link := link_mesh()
	var paint: Material = _machine().call(&"paint")
	link.surface_set_material(0, paint)
	_pieces.mesh = link
	_pieces.instance_count = LINKS
	_pieces.visible_instance_count = 0
	_iron = _machine().call(&"shot")
	_iron.name = "Anchor"
	add_child(_iron)


# Its anchor is off the mast.
func is_out() -> bool:
	return _way != Way.IN


# Where the anchor is while it is out.
func anchor_spot() -> Vector3:
	return _seat.origin


func cast(way: Vector3, length: float) -> void:
	_leave()
	var feet := _feet()
	_to = feet + way.slide(Vector3.UP).normalized() * length
	_to.y = _ground(_to) + LIES


func tie(player: Object) -> void:
	if _way != Way.OUT:
		_leave()
	_player = player
	_from = _seat
	_age = 0.0
	_parted = false


func snap() -> void:
	_parted = true
	if _way == Way.HELD:
		_go_home(true)
	elif _way == Way.OUT and _player == null:
		_drop()


func hide_line() -> void:
	super()
	set_physics_process(false)
	_way = Way.IN
	_player = null
	_pieces.visible_instance_count = 0
	if _iron != null:
		_iron.visible = false
	var machine := _machine()
	if machine != null:
		machine.set(&"reeled", 0.0)
		machine.call(&"haul", false)
		machine.call(&"show_load", 1.0)


# The next warning begins: whatever is still out hangs on the mast again.
func take_in() -> void:
	if is_out() and _way != Way.HELD:
		hide_line()


func _machine() -> Node3D:
	var unit: Node3D = _unit
	return unit.get(&"machine")


func _leave() -> void:
	var machine := _machine()
	_from = machine.call(&"load_at")
	_seat = _from
	machine.call(&"show_load", 0.0)
	machine.call(&"haul", true)
	_player = null
	_parted = false
	_way = Way.OUT
	_age = 0.0
	top_level = true
	visible = true
	_iron.visible = true
	_was = _seat
	set_process(true)
	set_physics_process(true)


# Its flight is over, at the end of the lane or because the blow was broken off.
func _drop() -> void:
	_way = Way.BITES
	_from = _seat
	_age = 0.0


func _flown() -> float:
	return (_unit as Node3D).call(&"flown")


func _go_home(whips: bool) -> void:
	_way = Way.HOME
	_whips = whips
	_from = _seat
	_age = 0.0


func _physics_process(delta: float) -> void:
	_age += delta
	_was = _seat
	var tug := 0.0
	var slack := 0.0
	var loops := 0.0
	match _way:
		Way.OUT:
			var share := minf(1.0, _age / TO_BALL_S) if _player != null else _flown()
			if _player != null:
				_seat = _from.interpolate_with(_on_ball(), share)
			else:
				var was := _seat.origin
				var spot := _from.origin.lerp(_to, share) + Vector3.UP * ARC * 4.0 * share * (1.0 - share)
				spot.y = maxf(spot.y, _ground(spot) + LIES)
				# It turns into its flight over the first stretch.
				var ahead := _aimed(spot - was).orthonormalized().get_rotation_quaternion()
				var turned := _from.basis.orthonormalized().get_rotation_quaternion().slerp(ahead, smoothstep(0.0, TURNS_IN, share))
				_seat = Transform3D(Basis(turned).scaled(Vector3.ONE * _size()), spot)
			loops = LOOPS * (1.0 - share)
			if share >= 1.0:
				_way = Way.HELD if _player != null and not _parted else Way.BITES
				_from = _seat
				_age = 0.0
		Way.HELD:
			_seat = _on_ball()
		Way.BITES:
			# Off the ball it drops to the ground.
			var low := _from.origin
			low.y = minf(low.y, _ground(low) + LIES)
			_seat.origin = _from.origin.lerp(low, minf(1.0, _age / BITE_REST_S))
			slack = SLACK * minf(1.0, _age / BITE_REST_S)
			if _age >= BITE_REST_S:
				_go_home(false)
		Way.HOME:
			var home: Transform3D = _machine().call(&"load_at")
			var far := _from.origin.distance_to(home.origin)
			var time := WHIP_S if _whips else maxf(HAUL_LEAST_S, HAUL_S * far / 18.0)
			var share := minf(1.0, _age / time)
			if share >= 1.0:
				hide_line()
				return
			if _whips:
				_seat = _from.interpolate_with(home, share * share)
				slack = SLACK * (1.0 - share)
			else:
				var pull := share * PULLS
				var stroke := fposmod(pull, 1.0) / PULL_SHARE
				tug = sin(PI * minf(stroke, 1.0))
				_seat = _dragged(home, (floorf(pull) + smoothstep(0.0, 1.0, stroke)) / PULLS)
				slack = SLACK * (1.0 - tug) * (1.0 - share)
	_slack = slack
	_loops = loops
	_machine().call(&"haul", true, tug)
	_machine().set(&"reeled", _mast_end().distance_to(anchor_spot()) / PER_RADIAN)


# Between two ticks it is drawn where it is on the way.
func _show(_delta: float) -> void:
	var share := Engine.get_physics_interpolation_fraction()
	var seat := _was.interpolate_with(_seat, share)
	# The mast is drawn in the pose of the last tick, on a machine that is on its way there.
	var unit: Node3D = _unit
	var top := _mast_end() + unit.get_global_transform_interpolated().origin - unit.global_position
	# The anchor is a child of this node, which the chain moves: so it comes second.
	_draw_chain(top, _ring_of(seat), _slack, _loops)
	_iron.global_transform = Transform3D(seat.basis.orthonormalized().scaled(Vector3.ONE * _size()), seat.origin)


func _mast_end() -> Vector3:
	return _machine().call(&"socket_at", "Muzzle")


func _ring_of(seat: Transform3D) -> Vector3:
	return seat.origin + seat.basis.orthonormalized().y * TO_RING * _size()


# On the ground, flukes behind, and at the end up to the mast.
func _dragged(home: Transform3D, share: float) -> Transform3D:
	var flat := _from.origin.lerp(home.origin, share)
	flat.y = _ground(flat) + LIES
	var out := (_from.origin - home.origin).slide(Vector3.UP)
	var lies := Transform3D(_aimed(out), flat)
	var settled := Transform3D(_from.basis, _from.origin).interpolate_with(lies, minf(1.0, share * 6.0))
	return settled.interpolate_with(home, smoothstep(LIFT_FROM, 1.0, share))


func _on_ball() -> Transform3D:
	var player: Object = _player
	var ball: Vector3 = player.call(&"ball_position")
	var top := _mast_end()
	var way := (ball - top).normalized()
	return Transform3D(_aimed(way), ball - way * (Tuning.RADIUS + TO_RING * _size() - GRIP))


# Crown ahead, ring behind, flukes level.
func _aimed(way: Vector3) -> Basis:
	if way.length_squared() < 0.0001:
		return _seat.basis
	var up := -way.normalized()
	var side := up.cross(Vector3.UP)
	side = Vector3.RIGHT if side.length_squared() < 0.0001 else side.normalized()
	return Basis(side, up, side.cross(up)).scaled(Vector3.ONE * _size())


func _size() -> float:
	var unit: Node3D = _unit
	return float(unit.get(&"body_size"))


func _feet() -> Vector3:
	var unit: Node3D = _unit
	return unit.global_position + Vector3.DOWN * float(unit.get(&"half_height"))


func _ground(spot: Vector3) -> float:
	var feet := _feet().y
	var unit: Node3D = _unit
	var terrain: Object = unit.get(&"terrain")
	return feet if terrain == null else maxf(Telegraph.ground_under(terrain, spot), feet - DEEPEST)


# Links from the anchor's ring up to the mast, one flat, the next on edge.
func _draw_chain(top: Vector3, ring: Vector3, slack: float, loops: float) -> void:
	global_transform = Transform3D(Basis.IDENTITY, ring)
	var span := top - ring
	var pitch := PITCH * _size()
	# The last one overlaps what hangs from the mast.
	var count := mini(LINKS, ceili(span.length() / pitch))
	_pieces.visible_instance_count = count
	var side := span.cross(Vector3.UP).normalized()
	var low := _ground(ring) + 0.06 - ring.y
	var feet := _feet().y + 0.06 - ring.y
	var before := Vector3.ZERO
	for i in count:
		var t := (i + 1) * pitch / span.length()
		var at := span * t + Vector3.DOWN * droop(t, slack) + side * loops * sin(t * TAU * 3.0)
		at.y = maxf(at.y, lerpf(low, feet, t))
		var way := (at - before).normalized()
		var flat := way.cross(side).normalized().rotated(way, PI * 0.5 * (i % 2))
		_pieces.set_instance_transform(i, Transform3D(Basis(flat.cross(way), flat, -way).scaled(Vector3.ONE * _size()), (at + before) * 0.5))
		before = at


# How far below the straight line the chain hangs at this share of it. A link that reaches past the mast is not thrown up.
static func droop(share: float, slack: float) -> float:
	return slack * 4.0 * maxf(0.0, share * (1.0 - share))


# One link, lying in the plane of X and Z along Z, of the cast iron the machines are made of.
static func link_mesh() -> ArrayMesh:
	const RING := [Vector2(0.085, 0.09), Vector2(0.037, 0.18), Vector2(-0.037, 0.18), Vector2(-0.085, 0.09),
		Vector2(-0.085, -0.09), Vector2(-0.037, -0.18), Vector2(0.037, -0.18), Vector2(0.085, -0.09)]
	const ROUND := 4
	const THICK_R := 0.045
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in RING.size():
		var spot: Vector2 = RING[i]
		var after: Vector2 = RING[(i + 1) % RING.size()]
		var behind: Vector2 = RING[i - 1]
		var ahead: Vector2 = after - behind
		var out := Vector3(ahead.y, 0.0, -ahead.x).normalized()
		for k in ROUND:
			var turn := TAU * k / ROUND + PI / ROUND
			var normal := out * cos(turn) + Vector3.UP * sin(turn)
			tool.set_normal(normal)
			tool.set_uv(Vector2(float(k) / ROUND, float(i) * 0.1))
			# Row 2 of MATERIALS in tools/blender/machines/kit.py is cast iron.
			tool.set_uv2(Vector2(2.1 / 16.0, 0.5 / 16.0))
			tool.set_color(Color(0.45, 1.0, 0.0, 1.0))
			tool.add_vertex(Vector3(spot.x, 0.0, spot.y) + normal * THICK_R)
	for i in RING.size():
		for k in ROUND:
			var a := i * ROUND + k
			var b := i * ROUND + (k + 1) % ROUND
			var c := ((i + 1) % RING.size()) * ROUND + k
			var d := ((i + 1) % RING.size()) * ROUND + (k + 1) % ROUND
			for v: int in [a, c, b, b, c, d]:
				tool.add_index(v)
	tool.generate_tangents()
	return tool.commit()

extends Node3D

# The stretch of the trough that breaks in front of the rider. Its legs snap at the knee one after the other, the deck
# sags between the ones that still stand, the far half tears off and swings down from its far end, and the near half
# tips up under the ball. The near half stands until the ball is far away, then swings down from its own far end.
# trough_ride.gd says when. This node bends the deck, moves the pieces and says what was heard.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")

const BENT_EVERY_M := 9.0
# When each leg goes, in seconds after the first: [bent, 0 on the side the rider sees and 1 on the other, when].
# The far half goes first, because its wall is what the rider sees over the near one. The last bent of the near half keeps
# its other leg, and the deck tips over it.
const SNAPS := [[3, 0, 0.0], [4, 0, 0.35], [2, 0, 0.7], [1, 0, 0.95], [1, 1, 1.25], [3, 1, 1.75], [4, 1, 1.9]]
# With its near legs gone the far half leans out over them, about the foot of its other wall, until it tears off.
const LEANS_S := Vector2(0.2, 2.05)
const LEANS_RAD := 0.4
const LEG_TOP := Vector2(6.0, -1.62)
const LEG_SPLAY := 0.16
# The knee shoots out this far, and this fast. A leg that still carries something stops there.
const KNEE_OUT_M := 3.6
const KNEE_S := 0.4
const TOPPLE := Vector2(0.5, 1.3)
const FLAT_RAD := 1.45
const SWING_HZ := 0.45
# A piece hangs on by its far end this long, and turns about it this hard.
const HINGE_S := 0.6
const HINGE_TURN := 3.0
const GRAVITY := 20.0
const FEEL := 0.02
# Which hoops spring off, when, and how fast outwards and up.
const HOOPS_FLY := [[1, 0.95, 2.5, -1.0], [2, 0.8, 2.5, -1.0], [4, 0.45, 9.0, 7.0], [5, 0.9, 8.0, 6.0]]
const HOOP_OPENS := 0.16
const SPLINTERS := 5
const RIM_SPLINTERS := 9
const EDGE_SPLINTERS := 16
const SPLINTER_GRAVITY := 18.0
const GONE_M := 60.0

# Asked for a half that comes down: its stretch, where it stood, where it is now, and whether it lands in this step.
# True when it has gone to pieces over the ball.
var bursts := func(_reach: Vector2, _stands: Transform3D, _now: Transform3D, _lands: bool) -> bool: return false

var _trough: Trough
var _ground: Callable
var _say: Callable
var _pieces: Array[Piece] = []
var _bents: Array[Bent] = []
var _hoops: Array[Loose] = []
var _splinters: Array[Loose] = []
var _faces: PackedVector3Array
var _sag_by := PackedFloat32Array()
var _tip_by := PackedFloat32Array()
var _bent_to := Vector2.ZERO
var _clock := -1.0
var _side := 1


# A half of the bridge: its deck, what it lies on when it has come down, and how long it has been falling.
class Piece extends RefCounted:
	var node: Node3D
	var reach: Vector2
	var shell: MeshInstance3D
	var deck: CollisionShape3D
	var wreck: StaticBody3D
	var stands: Transform3D
	# Where it was when it tore off.
	var from: Transform3D
	var rests: Transform3D
	var middle: Vector3
	var turn_axis: Vector3
	var falling := -1.0
	var lands_s := 0.0

	# How far it has moved from where it stood.
	func moved() -> Transform3D:
		return node.transform * stands.affine_inverse()

	func pose(late: float) -> Transform3D:
		var swing := minf(late, HINGE_S)
		var basis := Basis(turn_axis, 0.5 * HINGE_TURN * swing * swing) * from.basis
		if late <= HINGE_S:
			return Transform3D(basis, from.origin)
		var start := from.origin + basis * middle
		var after := late - HINGE_S
		var share := clampf(after / lands_s, 0.0, 1.0)
		var at := start.lerp(rests.origin, share)
		at.y = maxf(start.y + _drops(basis) * after - 0.5 * GRAVITY * after * after, rests.origin.y)
		return _about_middle(basis.slerp(rests.basis, share), at)

	func resting() -> Transform3D:
		return _about_middle(rests.basis, rests.origin)

	func tears_off() -> void:
		falling = 0.0
		from = node.transform
		var basis := Basis(turn_axis, 0.5 * HINGE_TURN * HINGE_S * HINGE_S) * from.basis
		var speed := _drops(basis)
		lands_s = maxf((speed + sqrt(speed * speed + 2.0 * GRAVITY * maxf((from.origin + basis * middle).y - rests.origin.y, 0.1))) / GRAVITY, 0.1)

	func _drops(basis: Basis) -> float:
		return (turn_axis * HINGE_TURN * HINGE_S).cross(basis * middle).y

	func _about_middle(basis: Basis, at: Vector3) -> Transform3D:
		return Transform3D(basis.orthonormalized(), at - basis.orthonormalized() * middle)


class Bent extends RefCounted:
	var d := 0.0
	var frame: Transform3D
	var tall := 0.0
	var knee_y := 0.0
	var piece := 0
	var cradle: Node3D
	# Left upper, left lower, right upper, right lower.
	var halves: Array[Node3D] = []
	var solid: Array[CollisionShape3D] = []
	var snaps := PackedFloat32Array([INF, INF])
	var holds := [false, false]
	var heard := [false, false]


# Something that flies off: where from, how fast, how it turns, and when.
class Loose extends RefCounted:
	var node: Node3D
	var from: Transform3D
	var speed: Vector3
	var spin: Vector3
	var at_s := INF
	var opens := 0.0


# Runs on a worker. Everything the bridge will ever show or touch.
static func bake(of: Trough, bents: Array, hoops: Array, timber: RefCounted) -> Dictionary:
	var out := {}
	for step in plan_bakes(of, bents, hoops, timber, out):
		step.call()
	return out


# The same in small steps, in this order, which fill `out`.
static func plan_bakes(of: Trough, bents: Array, hoops: Array, timber: RefCounted, out: Dictionary) -> Array[Callable]:
	out.merge({"pieces": [], "bents": [], "hoops": [], "splinter": null, "sag": PackedFloat32Array(), "tip": PackedFloat32Array()})
	var steps: Array[Callable] = []
	for i in 2:
		steps.append(_bake_piece.bind(of, i, out))
		for bent: Dictionary in bents[i]:
			var knee: float = lerpf(LEG_TOP.y, -float(bent.tall), 0.5)
			steps.append(func() -> void: out.bents.append({"bent": bent, "piece": i, "knee_y": knee, "meshes": timber.bake_broken(bent, knee) if is_instance_valid(timber) else []}))
		steps.append(func() -> void:
			for hoop: Dictionary in hoops[i]:
				out.hoops.append({"frame": hoop.frame, "piece": i, "mesh": timber.bake([{"frame": Transform3D.IDENTITY, "walls": hoop.walls, "band": true}]) if is_instance_valid(timber) else null}))
	if is_instance_valid(timber):
		steps.append(func() -> void: out["splinter"] = timber.bake_splinter())
	return steps


static func _bake_piece(of: Trough, i: int, out: Dictionary) -> void:
	var reach := of.spans[of.break_span - 1 + i]
	var stands := Transform3D(Basis.IDENTITY, of.line.at(reach.x if i == 0 else reach.y))
	var piece := of.piece(reach.x, reach.y, stands)
	var faces: PackedVector3Array = piece.faces
	var uvs: PackedVector2Array = piece.arrays[Mesh.ARRAY_TEX_UV]
	var world := stands * faces
	var fallen := faces.duplicate()
	for k in faces.size():
		fallen[k].y += of.bow(uvs[k].x, 1.0, 1.0 - i)
		if i == 0:
			out.sag.append(of.bow(uvs[k].x, 1.0, 0.0))
			out.tip.append(of.bow(uvs[k].x, 0.0, 1.0))
	out.pieces.append({"stands": stands, "faces": world, "deck": _shape(world), "wreck": _shape(fallen), "mesh": _mesh(piece.arrays)})


static func _shape(faces: PackedVector3Array) -> ConcavePolygonShape3D:
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return shape


static func _mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# `deck` is the body the ball rolls on. `say` is called with a fact and where it happened.
func setup(of: Trough, baked: Dictionary, deck: StaticBody3D, shell: ShaderMaterial, timber: RefCounted, ground: Callable, say: Callable) -> void:
	name = "Bridge"
	_trough = of
	_ground = ground
	_say = say
	_faces = baked.pieces[0].faces
	_sag_by = baked.sag
	_tip_by = baked.tip
	_side = of.inner_side()
	shell.set_shader_parameter("bow_span", of.bow_span())
	shell.set_shader_parameter("bow_m", Vector2(of.sag_m, of.lip_m))
	for i in 2:
		_pieces.append(_build_piece(i, baked.pieces[i], deck, shell))
	var legs := StaticBody3D.new()
	legs.name = "Legs"
	add_child(legs)
	for row: Dictionary in baked.bents:
		_bents.append(_build_bent(row, legs, timber))
	for snap: Array in SNAPS:
		if snap[0] < _bents.size():
			var side: int = _side if snap[1] == 0 else 1 - _side
			_bents[snap[0]].snaps[side] = snap[2]
			_bents[snap[0]].holds[side] = snap[0] == 2
	for i in baked.hoops.size():
		var hoop := Loose.new()
		hoop.from = baked.hoops[i].frame
		hoop.node = _show(baked.hoops[i].mesh, timber)
		hoop.node.transform = hoop.from
		hoop.node.set_meta("piece", baked.hoops[i].piece)
		_hoops.append(hoop)
	for row: Array in HOOPS_FLY:
		if row[0] < _hoops.size():
			var hoop := _hoops[row[0]]
			hoop.at_s = row[1]
			hoop.speed = _outward() * float(row[2]) + Vector3.UP * float(row[3])
			hoop.spin = hoop.from.basis.x * 1.9 + hoop.from.basis.y * 0.8
			hoop.opens = HOOP_OPENS
			LoosePaint.wear(hoop.node)
	_lay_out_splinters(baked.splinter, timber)


func _outward() -> Vector3:
	return _trough.line.side(_trough.spans[_trough.break_span].x) * (1.0 if _side == 1 else -1.0)


func _show(mesh: Mesh, timber: RefCounted) -> Node3D:
	var out: Node3D = timber.view(mesh) if mesh != null and timber != null else Node3D.new()
	add_child(out)
	return out


func _build_piece(i: int, baked: Dictionary, deck: StaticBody3D, shell: ShaderMaterial) -> Piece:
	var out := Piece.new()
	var reach := _trough.spans[_trough.break_span - 1 + i]
	out.stands = baked.stands
	out.reach = reach
	out.node = Node3D.new()
	out.node.name = ["NearHalf", "FarHalf"][i]
	add_child(out.node)
	out.node.transform = out.stands
	out.shell = MeshInstance3D.new()
	out.shell.mesh = baked.mesh
	out.shell.material_override = shell
	out.shell.extra_cull_margin = _trough.sag_m + _trough.lip_m
	out.node.add_child(out.shell)
	out.deck = CollisionShape3D.new()
	out.deck.shape = baked.deck
	deck.add_child(out.deck)
	var half := (reach.x + reach.y) * 0.5
	out.middle = _trough.line.at(half) - out.stands.origin
	out.turn_axis = _trough.line.side(half) * (-1.0 if i == 0 else 1.0)
	out.rests = _rest(half, reach.y - reach.x, i)
	out.wreck = StaticBody3D.new()
	out.wreck.name = out.node.name + "Wreck"
	var holder := CollisionShape3D.new()
	holder.shape = baked.wreck
	holder.disabled = true
	out.wreck.add_child(holder)
	add_child(out.wreck)
	out.wreck.transform = out.resting()
	return out


# Where the middle of a half comes to lie: on the ground below, along its slope, rolled away from the other half.
func _rest(d: float, length: float, i: int) -> Transform3D:
	var at := _trough.line.at(d)
	var along := _trough.line.tangent(d)
	var flat := Vector3(along.x, 0.0, along.z).normalized()
	var side := _trough.line.side(d)
	var reach := flat * length * 0.4
	var wide := side * _trough.radius * 0.6
	var rise := (_ground.call(at.x + reach.x, at.z + reach.z) as float) - (_ground.call(at.x - reach.x, at.z - reach.z) as float)
	var bank := (_ground.call(at.x + wide.x, at.z + wide.z) as float) - (_ground.call(at.x - wide.x, at.z - wide.z) as float)
	var way := -1.0 if i == 0 else 1.0
	var pitch := atan2(rise, reach.length() * 2.0) - asin(clampf(along.y, -1.0, 1.0)) + 0.10 * way
	var roll := atan2(bank, wide.length() * 2.0) * 0.8 - 0.35 * way * (1.0 if _side == 1 else -1.0)
	var turned := Basis(Vector3.UP, 0.18 * way) * Basis(side, pitch) * Basis(flat, -roll)
	return Transform3D(turned, Vector3(at.x, (_ground.call(at.x, at.z) as float) - 0.5, at.z))


func _build_bent(row: Dictionary, body: StaticBody3D, timber: RefCounted) -> Bent:
	var out := Bent.new()
	out.d = row.bent.d
	out.frame = row.bent.frame
	out.tall = row.bent.tall
	out.knee_y = row.knee_y
	out.piece = row.piece
	out.cradle = _show(row.meshes[0] if not row.meshes.is_empty() else null, timber)
	out.cradle.transform = out.frame
	for k in 4:
		var half := _show(row.meshes[k + 1] if not row.meshes.is_empty() else null, timber)
		half.transform = out.frame
		out.halves.append(half)
	for side in 2:
		var top := out.frame * _leg_point(side, LEG_TOP.y)
		var foot := out.frame * _leg_point(side, -out.tall - 0.5)
		var holder := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.72, foot.distance_to(top), 0.72)
		holder.shape = box
		body.add_child(holder)
		var up := (top - foot).normalized()
		holder.transform = Transform3D(Basis(up.cross(out.frame.basis.z).normalized(), up, out.frame.basis.z), (top + foot) * 0.5)
		out.solid.append(holder)
	return out


# The middle of a leg at this height, in its bent's frame. 0 is the left one.
static func _leg_point(side: int, y: float) -> Vector3:
	return Vector3((LEG_TOP.x + (LEG_TOP.y - y) * LEG_SPLAY) * (side * 2.0 - 1.0), y, 0.0)


# From every knee and from the torn edge, always onwards and outwards: whoever comes along the trough sees them go away.
func _lay_out_splinters(mesh: Mesh, timber: RefCounted) -> void:
	if mesh == null:
		return
	var along := _trough.line.tangent(_trough.spans[_trough.break_span].x)
	for bent in _bents:
		for side in 2:
			if bent.snaps[side] < INF:
				var out := bent.frame.basis.x * (side * 2.0 - 1.0)
				for k in SPLINTERS:
					_add_splinter(mesh, timber, bent.frame * _leg_point(side, bent.knee_y), out * lerpf(3.0, 9.0, _luck(k, 1)) + along * lerpf(2.0, 8.0, _luck(k, 2)) + Vector3.UP * lerpf(1.0, 8.0, _luck(k, 3)), bent.snaps[side])
	var edge := _trough.spans[_trough.break_span].x
	var far := _trough.spans[_trough.break_span].y
	for k in RIM_SPLINTERS:
		var d := lerpf(edge - 4.0, far, _luck(k, 13))
		_add_splinter(mesh, timber, _trough.on_wall(d, _trough.arcs(d)[_side] * (_side * 2.0 - 1.0) * lerpf(0.5, 1.0, _luck(k, 14))), _outward() * lerpf(4.0, 11.0, _luck(k, 15)) + along * lerpf(0.0, 7.0, _luck(k, 16)) + Vector3.UP * lerpf(3.0, 10.0, _luck(k, 17)), lerpf(0.05, 1.8, _luck(k, 18)))
	var rim := _trough.ring(edge)
	for k in EDGE_SPLINTERS:
		_add_splinter(mesh, timber, rim[int(_luck(k, 4) * (rim.size() - 1))], along * lerpf(5.0, 14.0, _luck(k, 5)) + Vector3.UP * lerpf(-1.0, 7.0, _luck(k, 6)) + _trough.line.side(edge) * lerpf(-5.0, 5.0, _luck(k, 7)), TroughRide.SNAP_S)


func _add_splinter(mesh: Mesh, timber: RefCounted, from: Vector3, speed: Vector3, at_s: float) -> void:
	var out := Loose.new()
	var k := _splinters.size()
	out.node = _show(mesh, timber)
	out.node.visible = false
	LoosePaint.wear(out.node)
	out.from = Transform3D(Basis(Vector3.FORWARD, _luck(k, 8) * TAU) * Basis.from_scale(Vector3(lerpf(1.6, 3.6, _luck(k, 19)), lerpf(1.6, 5.0, _luck(k, 9)), 1.8)), from)
	out.speed = speed
	out.spin = Vector3(_luck(k, 10) - 0.5, _luck(k, 11) - 0.5, _luck(k, 12) - 0.5) * 18.0
	out.at_s = at_s
	_splinters.append(out)


static func _luck(k: int, salt: int) -> float:
	return fposmod(sin(k * 12.9898 + salt * 78.233) * 43758.5453, 1.0)


func holds(span: int) -> bool:
	return span == _trough.break_span or span == _trough.break_span - 1


func mark_wrecks(layer: int) -> void:
	for piece in _pieces:
		piece.wreck.collision_layer |= layer


# The half that lies on the ground as this body, or null.
func piece_of(wreck: StaticBody3D) -> Piece:
	for piece in _pieces:
		if piece.wreck == wreck:
			return piece
	return null


# This half of the bridge comes down now.
func fall(span: int) -> void:
	var piece := _pieces[span - _trough.break_span + 1]
	piece.tears_off()
	piece.deck.disabled = true
	if _clock < 0.0:
		_clock = 0.0
	for bent in _bents:
		if _pieces[bent.piece] != piece:
			continue
		for side in 2:
			bent.snaps[side] = minf(bent.snaps[side], _clock)
			bent.holds[side] = false


# How far the middle of the far half is under its place, this long after it tore off.
func fallen_m(late: float) -> float:
	var piece := _pieces[1]
	return (piece.stands * piece.middle).y - (piece.pose(late) * piece.middle).y


# Where the ball leaves the near half.
func edge_up_m() -> float:
	return _trough.bow(_trough.spans[_trough.break_span].x, _bent_to.x, _bent_to.y)


func step(delta: float, ride: TroughRide) -> void:
	if ride.breaking_s < 0.0 and _clock < 0.0:
		return
	_clock = maxf(_clock + delta, ride.breaking_s)
	_bend(Vector2(ride.sag, ride.tip))
	if _pieces[1].falling < 0.0:
		_lean_out(smoothstep(LEANS_S.x, LEANS_S.y, ride.breaking_s))
	for i in 2:
		_step_piece(_pieces[i], delta)
	for bent in _bents:
		_step_bent(bent)
	for hoop in _hoops:
		if _clock < hoop.at_s:
			var on := _pieces[hoop.node.get_meta("piece")]
			hoop.node.transform = on.moved() * _lifted(hoop.from)
			hoop.node.visible = on.node.visible
			# It has gone with its half and never flies on its own.
			if not on.node.visible:
				hoop.at_s = INF
		else:
			_fly(hoop, GRAVITY)
	for splinter in _splinters:
		if _clock >= splinter.at_s:
			_fly(splinter, SPLINTER_GRAVITY)


func _bend(to: Vector2) -> void:
	if to == _bent_to:
		return
	_bent_to = to
	_pieces[0].shell.set_instance_shader_parameter("bow", to)
	_pieces[1].shell.set_instance_shader_parameter("bow", Vector2(to.x, 0.0))
	if _pieces[0].falling >= 0.0:
		return
	var faces := _faces.duplicate()
	for k in faces.size():
		faces[k].y += _sag_by[k] * to.x + _tip_by[k] * to.y
	(_pieces[0].deck.shape as ConcavePolygonShape3D).set_faces(faces)


func _lean_out(share: float) -> void:
	var piece := _pieces[1]
	var way := _side * 2.0 - 1.0
	var along := _trough.line.tangent(_trough.spans[_trough.break_span].y)
	var turn := Basis(along, LEANS_RAD * share * share * way)
	var about := piece.stands.origin - _outward() * _trough.radius * 0.7
	piece.node.transform = Transform3D(turn, about + turn * (piece.stands.origin - about))


func _step_piece(piece: Piece, delta: float) -> void:
	if piece.falling < 0.0:
		return
	var before := piece.falling
	piece.falling += delta
	piece.node.transform = piece.pose(piece.falling)
	var lands := HINGE_S + piece.lands_s
	if piece.node.visible and before < lands and bursts.call(piece.reach, piece.stands, piece.node.transform, piece.falling >= lands):
		piece.node.visible = false
	elif piece.node.visible and before < lands and piece.falling >= lands:
		(piece.wreck.get_child(0) as CollisionShape3D).disabled = false
		_say.call("trestle_wrecked", piece.rests.origin + Vector3.UP * 2.0)


# A cradle goes with its deck: up and down while that bends, and all the way when it falls.
func _lifted(frame: Transform3D) -> Transform3D:
	var d := _trough.line.locate(frame.origin).x
	var up := _trough.bow(d, _bent_to.x, _bent_to.y)
	var slope := (_trough.bow(d + 1.0, _bent_to.x, _bent_to.y) - _trough.bow(d - 1.0, _bent_to.x, _bent_to.y)) * 0.5
	return Transform3D(Basis(frame.basis.x, atan(slope)) * frame.basis, frame.origin + Vector3.UP * up)


func _step_bent(bent: Bent) -> void:
	var piece := _pieces[bent.piece]
	var moved := piece.moved() * _lifted(bent.frame)
	bent.cradle.transform = moved
	bent.cradle.visible = piece.node.visible
	var down := piece.falling >= HINGE_S + piece.lands_s
	for side in 2:
		var late := _clock - bent.snaps[side]
		var upper := bent.halves[side * 2]
		var lower := bent.halves[side * 2 + 1]
		var top := _leg_point(side, LEG_TOP.y)
		if late < 0.0:
			upper.transform = moved
			lower.transform = moved if piece.falling < 0.0 else bent.frame
			continue
		if not bent.heard[side]:
			bent.heard[side] = true
			bent.solid[side].disabled = true
			_say.call("trestle_cracked", bent.frame * _leg_point(side, bent.knee_y))
		var way := side * 2.0 - 1.0
		var kick := asin(clampf(KNEE_OUT_M / maxf((LEG_TOP.y + bent.tall) * 0.5, KNEE_OUT_M), 0.0, 1.0))
		var out := kick * (1.0 - pow(1.0 - clampf(late / KNEE_S, 0.0, 1.0), 3.0))
		var after := maxf(late - KNEE_S, 0.0) if not bent.holds[side] else 0.0
		var hangs := out * lerpf(1.0, cos(after * TAU * SWING_HZ), minf(after, 1.0)) * exp(-after * 0.5)
		upper.transform = moved * _turned_about(top, hangs * way)
		upper.visible = not down and piece.node.visible
		var tilt := out + TOPPLE.x * after + 0.5 * TOPPLE.y * after * after
		lower.transform = bent.frame * _turned_about(_leg_point(side, -bent.tall), -minf(tilt, FLAT_RAD) * way)
		lower.visible = tilt < FLAT_RAD


static func _turned_about(at: Vector3, angle: float) -> Transform3D:
	var turn := Basis(Vector3.BACK, angle)
	return Transform3D(turn, at - turn * at)


func _fly(piece: Loose, gravity: float) -> void:
	var late := _clock - piece.at_s
	if not piece.node.visible and late > FEEL * 4.0:
		return
	var at := piece.from.origin + piece.speed * late + Vector3.DOWN * 0.5 * gravity * late * late
	piece.node.visible = at.y > piece.from.origin.y - GONE_M and at.y > float(_ground.call(at.x, at.z)) - 1.0
	var turned := Basis(piece.spin.normalized(), piece.spin.length() * late) * piece.from.basis
	piece.node.transform = Transform3D(turned * Basis.from_scale(Vector3(1.0 + piece.opens * minf(late * 4.0, 1.0), 1.0, 1.0)), at)

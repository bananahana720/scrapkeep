extends Node3D

# A half of the trough that comes down on the ball or an enemy goes to pieces: its staves fly off away from it, its
# posts and cross beams break and tip over outwards, its hoops topple round it, and brown dust stands over both rims for a
# moment. Nothing of it is ever solid. A few boards and two broken posts stay for a while, beside the way the ball rolls.

const Trough := preload("res://src/world/trough.gd")

# So many bursts can lie about at once. The oldest gives its pieces to the next.
const SETS := 2
const STAVES := 44
const HOOPS := 4
# Three bents of it are near enough to be seen breaking: of each a low and a high piece of both posts and two halves of
# the beam across.
const BENTS := 3
const BEAMS := BENTS * 6
const STUMPS := 2
const PIECES := STAVES + HOOPS + BEAMS + STUMPS
enum { STAVE, HOOP, BEAM, STUMP }
# Where the middle of each stands: off the middle of the trough and up from its floor.
const LOW_POST := Vector2(8.6, 2.3)
const HIGH_POST := Vector2(8.9, 6.6)
const CROSS := Vector2(5.8, -1.0)
const HIGH_WALL_M := 6.0
const BEAM_M := 4.2
const BEAM_THICK_M := 0.3
# Heavier than the boards: slower, and tipping over.
const BEAM_OUT_MPS := Vector2(2.0, 5.0)
const BEAM_UP_MPS := Vector2(1.0, 3.5)
const TIPS := Vector2(0.9, 1.9)
const LIES_AT := 0.2
const STUMP_OFF_M := 8.0
const STUMP_DEEP_M := 0.9
const STUMP_LEANS := 0.2
const PUFFS := 4
const PUFF_OFF_M := 9.0
const PUFF_UP_M := 5.0
const PUFF_APART_M := 6.0
# How far outside the staves, over the rims and past the ends still counts as in the way, and how far under the floor.
const BESIDE_M := 1.5
const UNDER_M := 2.5
# No stave starts nearer to the ball than this.
const CLEAR_M := 3.4
const OUT_MPS := Vector2(4.0, 11.0)
const UP_MPS := Vector2(4.0, 11.0)
# What flies ahead of a rolling ball has this share of its speed on top of its own.
const KEEPS := 1.0
const ASIDE_MPS := 9.0
const SPIN := 5.0
const GRAVITY := 20.0
const BOUNCE := 0.25
const SLIDES := 0.8
const STOPS_MPS := 2.0
const FLAT_PER_S := 9.0
const SKID_STOPS := 3.0
const TOPPLE := Vector2(0.9, 5.0)
# Most of it is gone soon. This many boards stay, and only this far off the way the ball rolls.
const LIES_S := 14.0
const GOES_S := 1.5
const STAY := 4
const STAY_OFF_M := 5.0
const SINKS_MPS := 0.6
const GONE_M := 1.2
const STUMP_GONE_M := 3.4

var _trough: Trough
var _ground: Callable
var _loose: Array[Loose] = []
var _next := 0
var _bursts := 0
var _puffs: Array[Node3D] = []
var _timber: RefCounted
# The way the ball rolls, and how many boards may still stay beside it.
var _rolls_from := Vector3.ZERO
var _rolls := Vector3.ZERO
var _stay := 0


class Loose extends RefCounted:
	var node: Node3D
	var kind := STAVE
	var speed: Vector3
	var spin: Vector3
	# A hoop only: how it stood, which way along the trough it falls, how far over it is and how fast that grows.
	var stands: Basis
	var way := 1.0
	var tilt := 0.0
	var tilts := 0.0
	var lies_s := -1.0
	var goes_s := GOES_S


# Runs on a worker.
static func bake(of: Trough, timber: RefCounted) -> Array:
	if timber == null:
		return [null, null, null, null]
	var tall := of.wall_height()
	var beam: Mesh = timber.bake_beam(Vector3(BEAM_THICK_M * 2.0, BEAM_M, BEAM_THICK_M * 2.0))
	return [timber.bake_stave(), timber.bake([{"frame": Transform3D.IDENTITY, "walls": Vector2(tall, tall), "band": true}]), beam, beam]


func setup(of: Trough, baked: Array, timber: RefCounted, ground: Callable) -> void:
	name = "Burst"
	_trough = of
	_ground = ground
	_timber = timber
	for i in SETS * PIECES:
		var piece := Loose.new()
		piece.kind = _kind(i % PIECES)
		var mesh: Mesh = baked[piece.kind]
		piece.node = timber.view(mesh) if mesh != null and timber != null else Node3D.new()
		piece.node.visible = false
		add_child(piece.node)
		_loose.append(piece)
	for i in PUFFS if timber != null else 0:
		_puffs.append(timber.puff())
		add_child(_puffs[i])


static func _kind(i: int) -> int:
	if i < STAVES:
		return STAVE
	return HOOP if i < STAVES + HOOPS else (BEAM if i < STAVES + HOOPS + BEAMS else STUMP)


# Whether this place is in this stretch of the trough, or right under it, once that has moved from `stands` to `now`.
static func covers(of: Trough, reach: Vector2, stands: Transform3D, now: Transform3D, place: Vector3, up_to := INF) -> bool:
	var at := of.line.locate(stands * (now.affine_inverse() * place))
	return at.x > reach.x - BESIDE_M and at.x < reach.y + BESIDE_M and absf(at.y) < of.half_width(at.x) + BESIDE_M \
		and at.z > -UNDER_M and at.z < minf(of.wall_height() + BESIDE_M, up_to)


# Whether this stretch, so moved, is between the eye and the ball: the eye in it, the ball under its floor.
static func hides(of: Trough, reach: Vector2, stands: Transform3D, now: Transform3D, eye: Vector3, ball: Vector3) -> bool:
	var back := stands * now.affine_inverse()
	var under := of.line.locate(back * ball)
	if under.z >= 0.0 or under.x < reach.x or under.x > reach.y:
		return false
	var at := of.line.locate(back * eye)
	return at.x > reach.x - BESIDE_M and at.x < reach.y + BESIDE_M and absf(at.y) < of.half_width(at.x) and at.z > 0.0 and at.z < of.wall_height()


func burst(reach: Vector2, stands: Transform3D, now: Transform3D, ball: Vector3, velocity: Vector3) -> void:
	var moved := now * stands.affine_inverse()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	_rolls_from = ball
	_rolls = flat.normalized() if flat.length() > 1.0 else Vector3.ZERO
	_stay = STAY
	for i in STUMPS:
		_stand(_loose[_next + STAVES + HOOPS + BEAMS + i], lerpf(reach.x, reach.y, 0.25 + 0.5 * i), i * 2.0 - 1.0, moved)
	for i in BEAMS:
		_break(_loose[_next + STAVES + HOOPS + i], i, reach, moved)
	# The dust goes up on both sides of the ball's way, however the piece itself may lie: never on the ball or before it.
	var heads: Vector3 = _rolls if _rolls != Vector3.ZERO else _trough.line.tangent(_trough.line.locate(moved.affine_inverse() * ball).x)
	heads = Vector3(heads.x, 0.0, heads.z).normalized()
	for i in _puffs.size():
		var way := i % 2 * 2.0 - 1.0
		_timber.blow(_puffs[i], ball + heads * (floorf(i * 0.5) - 0.5) * 2.0 * PUFF_APART_M + heads.cross(Vector3.UP) * way * PUFF_OFF_M + Vector3.UP * PUFF_UP_M)
	for i in STAVES + HOOPS:
		var piece := _loose[_next + i]
		var k := i + _bursts * 97
		var d := lerpf(reach.x, reach.y, (float(i % STAVES) + _luck(k, 1)) / STAVES) if piece.kind == STAVE else lerpf(reach.x, reach.y, (i - STAVES + 0.5) / HOOPS)
		var along := moved.basis * _trough.line.tangent(d)
		var arcs := _trough.arcs(d)
		var angle := 0.0 if piece.kind == HOOP else lerpf(-arcs.x, arcs.y, _luck(k, 2))
		var at := moved * _trough.on_wall(d, angle)
		var out := (at - ball) * Vector3(1.0, 0.0, 1.0)
		out = out.normalized() if out.length() > 0.1 else _trough.line.side(d)
		if piece.kind == STAVE and at.distance_to(ball) < CLEAR_M:
			at = ball + (at - ball + out * 0.1).normalized() * CLEAR_M
		piece.lies_s = -1.0
		piece.goes_s = GOES_S
		piece.node.visible = true
		if piece.kind == HOOP:
			var across := moved.basis * _trough.line.side(d)
			piece.stands = Basis(across, across.cross(along).normalized(), -along).orthonormalized()
			# It falls the way the ball rolls, or away from it.
			piece.tilts = TOPPLE.x * lerpf(0.7, 1.4, _luck(k, 3))
			piece.tilt = 0.02
			# It skids along with the ball in its middle until it lies.
			piece.speed = flat
			piece.way = 1.0 if (flat if flat.length() > 1.0 else out).dot(along) > 0.0 else -1.0
			piece.node.transform = Transform3D(piece.stands, at)
			continue
		var inward := moved.basis * (_trough.line.side(d) * -sin(angle) + Vector3.UP * cos(angle))
		piece.node.transform = Transform3D(Basis(along.cross(inward), along, inward).orthonormalized(), at)
		piece.speed = out * lerpf(OUT_MPS.x, OUT_MPS.y, _luck(k, 4)) + Vector3.UP * lerpf(UP_MPS.x, UP_MPS.y, _luck(k, 5)) \
			+ (flat * KEEPS + _aside(flat, out, _luck(k, 9)) * ASIDE_MPS) * maxf(out.dot(flat.normalized()), 0.0)
		piece.spin = Vector3(_luck(k, 6) - 0.5, _luck(k, 7) - 0.5, _luck(k, 8) - 0.5) * 2.0 * SPIN
	_next = (_next + PIECES) % _loose.size()
	_bursts += 1


# A piece of a post or of a beam across: it goes outwards, away from the middle of the trough, and tips over that way.
func _break(piece: Loose, i: int, reach: Vector2, moved: Transform3D) -> void:
	var k := i + _bursts * 31
	var part := i % 6
	var way := part % 2 * 2.0 - 1.0
	var d := lerpf(reach.x, reach.y, (floorf(i / 6.0) + 0.5) / BENTS)
	var arcs := _trough.arcs(d)
	piece.lies_s = -1.0
	piece.goes_s = GOES_S * 2.0
	piece.node.visible = part / 2 != 1 or _trough.radius * (1.0 - cos(arcs[part % 2])) > HIGH_WALL_M
	var off: Vector2 = [LOW_POST, HIGH_POST, CROSS][part / 2]
	var out := moved.basis * _trough.line.side(d) * way
	out = Vector3(out.x, 0.0, out.z).normalized()
	var up := Vector3.UP if part < 4 else out
	var at := moved * (_trough.line.at(d) + _trough.line.side(d) * way * off.x + Vector3.UP * off.y)
	var along := out.cross(Vector3.UP)
	piece.node.basis = Basis(along, up, along.cross(up))
	piece.node.position = at + _clear_of_way(at, up * BEAM_M * 0.5)
	piece.node.position.y = maxf(at.y, _rests_at(piece))
	piece.speed = out * lerpf(BEAM_OUT_MPS.x, BEAM_OUT_MPS.y, _luck(k, 21)) + Vector3.UP * lerpf(BEAM_UP_MPS.x, BEAM_UP_MPS.y, _luck(k, 22))
	piece.spin = Vector3.UP.cross(out) * lerpf(TIPS.x, TIPS.y, _luck(k, 23))


# How far to move a beam sideways so that neither end of it is in the way the ball rolls, also where the trough bends across
# that. `half` leads from its middle to one end.
func _clear_of_way(at: Vector3, half: Vector3) -> Vector3:
	var off := _from_way(at)
	var side := off.normalized()
	return side * maxf(CLEAR_M + BEAM_THICK_M - off.length() + absf(half.dot(side)), 0.0)


# A post that broke low down and still stands, unless the ball would roll through it.
func _stand(piece: Loose, d: float, way: float, moved: Transform3D) -> void:
	var out := moved.basis * _trough.line.side(d) * way
	out = Vector3(out.x, 0.0, out.z).normalized()
	var at := moved * _trough.line.at(d) + out * STUMP_OFF_M
	at.y = float(_ground.call(at.x, at.z)) + STUMP_DEEP_M
	var along := out.cross(Vector3.UP)
	piece.node.transform = Transform3D(Basis(Vector3.UP.cross(out), STUMP_LEANS) * Basis(along, Vector3.UP, along.cross(Vector3.UP)), at)
	piece.lies_s = 0.0
	piece.goes_s = LIES_S
	piece.node.visible = _off_way(at) > STAY_OFF_M


# How far this place is beside the way the ball rolls, or from the ball if it stands.
func _off_way(at: Vector3) -> float:
	return _from_way(at).length()


# From the nearest point of that way to here, on the level.
func _from_way(at: Vector3) -> Vector3:
	var off := (at - _rolls_from) * Vector3(1.0, 0.0, 1.0)
	return off - _rolls * off.dot(_rolls)


# How high the middle of this piece is when it touches the ground.
func _rests_at(piece: Loose) -> float:
	var at := piece.node.position
	var under := 0.08 if piece.kind == STAVE else BEAM_THICK_M + absf(piece.node.basis.y.y) * BEAM_M * 0.5
	return float(_ground.call(at.x, at.z)) + under


# To the side of the way the ball rolls, so what flies ahead of it opens before it. `luck` decides for what is right ahead.
static func _aside(flat: Vector3, out: Vector3, luck: float) -> Vector3:
	var side := flat.cross(Vector3.UP).normalized()
	var over := side.dot(out)
	return side * (signf(over) if absf(over) > 0.05 else signf(luck - 0.5))


func step(delta: float) -> void:
	for piece in _loose:
		if not piece.node.visible:
			continue
		if piece.lies_s >= 0.0:
			_lie(piece, delta)
		elif piece.kind == HOOP:
			_topple(piece, delta)
		else:
			_fly(piece, delta)


func _fly(piece: Loose, delta: float) -> void:
	piece.speed += Vector3.DOWN * GRAVITY * delta
	var at := piece.node.position + piece.speed * delta
	piece.node.basis = (Basis.from_euler(piece.spin * delta) * piece.node.basis).orthonormalized()
	var floor_y := _rests_at(piece)
	if at.y < floor_y and piece.kind == BEAM:
		# Its foot is on the ground, and it goes on tipping until it lies.
		at.y = floor_y
		piece.speed = Vector3(piece.speed.x * exp(-SKID_STOPS * delta), 0.0, piece.speed.z * exp(-SKID_STOPS * delta))
		if absf(piece.node.basis.y.y) < LIES_AT:
			piece.lies_s = 0.0
	elif at.y < floor_y:
		at.y = floor_y
		piece.speed = Vector3(piece.speed.x * SLIDES, -piece.speed.y * BOUNCE, piece.speed.z * SLIDES)
		piece.spin *= 0.4
		if piece.speed.length() < STOPS_MPS:
			piece.lies_s = 0.0
			if _stay > 0 and _off_way(at) > STAY_OFF_M:
				_stay -= 1
				piece.goes_s = LIES_S
	piece.node.position = at


func _topple(piece: Loose, delta: float) -> void:
	piece.tilts += TOPPLE.y * sin(piece.tilt) * delta
	piece.tilt += piece.tilts * delta
	var at := piece.node.position + piece.speed * delta
	at.y = move_toward(at.y, float(_ground.call(at.x, at.z)) + 0.15, GRAVITY * delta)
	if piece.tilt >= PI * 0.5:
		piece.tilt = PI * 0.5
		piece.lies_s = 0.0
	piece.node.transform = Transform3D(piece.stands * Basis(Vector3.RIGHT, -piece.tilt * piece.way), at)


func _lie(piece: Loose, delta: float) -> void:
	piece.lies_s += delta
	if piece.kind == HOOP:
		piece.speed *= exp(-SKID_STOPS * delta)
		var at := piece.node.position + piece.speed * delta
		piece.node.position = Vector3(at.x, float(_ground.call(at.x, at.z)) + 0.15 if piece.lies_s < piece.goes_s else at.y, at.z)
	elif piece.kind != STUMP:
		var heading := piece.node.basis.y * Vector3(1.0, 0.0, 1.0)
		heading = heading.normalized() if heading.length() > 0.05 else Vector3.RIGHT
		var up := Vector3.UP if piece.node.basis.z.y >= 0.0 else Vector3.DOWN
		piece.node.basis = piece.node.basis.slerp(Basis(heading.cross(up), heading, up), minf(FLAT_PER_S * delta, 1.0)).orthonormalized()
	var sunk := (piece.lies_s - piece.goes_s) * SINKS_MPS
	if sunk > 0.0:
		piece.node.position.y -= SINKS_MPS * delta
		piece.node.visible = sunk < (STUMP_GONE_M if piece.kind == STUMP else GONE_M)


# Where the staves of the last burst are now.
func staves() -> PackedVector3Array:
	return PackedVector3Array(pieces_of(STAVE).map(func(node: Node3D) -> Vector3: return node.position))


# What is still to be seen of one kind of piece of the last burst.
func pieces_of(kind: int) -> Array:
	return _loose.slice(posmod(_next - PIECES, _loose.size())).slice(0, PIECES).filter(func(p: Loose) -> bool: return p.kind == kind and p.node.visible).map(func(p: Loose) -> Node3D: return p.node)


static func _luck(k: int, salt: int) -> float:
	return fposmod(sin(k * 12.9898 + salt * 78.233) * 43758.5453, 1.0)

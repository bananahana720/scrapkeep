extends Node3D

# A half of the trough that comes down on the ball or an enemy goes to pieces: its staves fly off away from it, its
# hoops topple round it, and nothing of it is ever solid. They lie on the ground for a while and sink into it.

const Trough := preload("res://src/world/trough.gd")

# So many bursts can lie about at once. The oldest gives its pieces to the next.
const SETS := 2
const STAVES := 44
const HOOPS := 4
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
const LIES_S := 14.0
const SINKS_MPS := 0.6
const GONE_M := 1.2

var _trough: Trough
var _ground: Callable
var _loose: Array[Loose] = []
var _next := 0
var _bursts := 0


class Loose extends RefCounted:
	var node: Node3D
	var hoop := false
	var speed: Vector3
	var spin: Vector3
	# A hoop only: how it stood, which way along the trough it falls, how far over it is and how fast that grows.
	var stands: Basis
	var way := 1.0
	var tilt := 0.0
	var tilts := 0.0
	var lies_s := -1.0


# Runs on a worker.
static func bake(of: Trough, timber: RefCounted) -> Array:
	if timber == null:
		return [null, null]
	var tall := of.wall_height()
	return [timber.bake_stave(), timber.bake([{"frame": Transform3D.IDENTITY, "walls": Vector2(tall, tall), "band": true}])]


func setup(of: Trough, baked: Array, timber: RefCounted, ground: Callable) -> void:
	name = "Burst"
	_trough = of
	_ground = ground
	for i in SETS * (STAVES + HOOPS):
		var piece := Loose.new()
		piece.hoop = i % (STAVES + HOOPS) >= STAVES
		var mesh: Mesh = baked[int(piece.hoop)]
		piece.node = timber.view(mesh) if mesh != null and timber != null else Node3D.new()
		piece.node.visible = false
		add_child(piece.node)
		_loose.append(piece)


# Whether this place is in this stretch of the trough, or right under it, once that has moved from `stands` to `now`.
static func covers(of: Trough, reach: Vector2, stands: Transform3D, now: Transform3D, place: Vector3, up_to := INF) -> bool:
	var at := of.line.locate(stands * (now.affine_inverse() * place))
	return at.x > reach.x - BESIDE_M and at.x < reach.y + BESIDE_M and absf(at.y) < of.half_width(at.x) + BESIDE_M \
		and at.z > -UNDER_M and at.z < minf(of.wall_height() + BESIDE_M, up_to)


func burst(reach: Vector2, stands: Transform3D, now: Transform3D, ball: Vector3, velocity: Vector3) -> void:
	var moved := now * stands.affine_inverse()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	for i in STAVES + HOOPS:
		var piece := _loose[_next + i]
		var k := i + _bursts * 97
		var d := lerpf(reach.x, reach.y, (float(i % STAVES) + _luck(k, 1)) / STAVES) if not piece.hoop else lerpf(reach.x, reach.y, (i - STAVES + 0.5) / HOOPS)
		var along := moved.basis * _trough.line.tangent(d)
		var arcs := _trough.arcs(d)
		var angle := 0.0 if piece.hoop else lerpf(-arcs.x, arcs.y, _luck(k, 2))
		var at := moved * _trough.on_wall(d, angle)
		var out := (at - ball) * Vector3(1.0, 0.0, 1.0)
		out = out.normalized() if out.length() > 0.1 else _trough.line.side(d)
		if not piece.hoop and at.distance_to(ball) < CLEAR_M:
			at = ball + (at - ball + out * 0.1).normalized() * CLEAR_M
		piece.lies_s = -1.0
		piece.node.visible = true
		if piece.hoop:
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
	_next = (_next + STAVES + HOOPS) % _loose.size()
	_bursts += 1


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
		elif piece.hoop:
			_topple(piece, delta)
		else:
			_fly(piece, delta)


func _fly(piece: Loose, delta: float) -> void:
	piece.speed += Vector3.DOWN * GRAVITY * delta
	var at := piece.node.position + piece.speed * delta
	piece.node.basis = (Basis.from_euler(piece.spin * delta) * piece.node.basis).orthonormalized()
	var floor_y := float(_ground.call(at.x, at.z)) + 0.08
	if at.y < floor_y:
		at.y = floor_y
		piece.speed = Vector3(piece.speed.x * SLIDES, -piece.speed.y * BOUNCE, piece.speed.z * SLIDES)
		piece.spin *= 0.4
		if piece.speed.length() < STOPS_MPS:
			piece.lies_s = 0.0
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
	if piece.hoop:
		piece.speed *= exp(-SKID_STOPS * delta)
		var at := piece.node.position + piece.speed * delta
		piece.node.position = Vector3(at.x, float(_ground.call(at.x, at.z)) + 0.15 if piece.lies_s < LIES_S else at.y, at.z)
	else:
		var heading := piece.node.basis.y * Vector3(1.0, 0.0, 1.0)
		heading = heading.normalized() if heading.length() > 0.05 else Vector3.RIGHT
		var up := Vector3.UP if piece.node.basis.z.y >= 0.0 else Vector3.DOWN
		piece.node.basis = piece.node.basis.slerp(Basis(heading.cross(up), heading, up), minf(FLAT_PER_S * delta, 1.0)).orthonormalized()
	var sunk := (piece.lies_s - LIES_S) * SINKS_MPS
	if sunk > 0.0:
		piece.node.position.y -= SINKS_MPS * delta
		piece.node.visible = sunk < GONE_M


# Where the staves of the last burst are now.
func staves() -> PackedVector3Array:
	return PackedVector3Array(_loose.slice(posmod(_next - STAVES - HOOPS, _loose.size())).slice(0, STAVES + HOOPS).filter(func(p: Loose) -> bool: return p.node.visible and not p.hoop).map(func(p: Loose) -> Vector3: return p.node.position))


static func _luck(k: int, salt: int) -> float:
	return fposmod(sin(k * 12.9898 + salt * 78.233) * 43758.5453, 1.0)

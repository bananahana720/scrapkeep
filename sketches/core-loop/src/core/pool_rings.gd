extends RefCounted

# The rings a ball leaves on standing water, up to four at a time, as mine_pool_rings() in mine_ground.gdshaderinc draws
# them, and the soft noise by which that water finds its shore.

const RINGS := &"mine_water_rings"
const RING_S := 2.4
const RING_EVERY_M := 3.4
const SOFT_MPS := 4.0
const HARD_MPS := 26.0

# x, z, seconds old, how strong.
var rings: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _next := 0
var _last := Vector2.INF


# The ball rolls through the water at `at`.
func roll(at: Vector2, speed: float) -> void:
	if speed < SOFT_MPS or (_last != Vector2.INF and at.distance_to(_last) < RING_EVERY_M):
		return
	# The first ring is the splash of going in.
	var hard := lerpf(0.4, 1.0, clampf(inverse_lerp(SOFT_MPS, HARD_MPS, speed), 0.0, 1.0))
	rings[_next] = Vector4(at.x, at.y, 0.0, hard * (1.0 if _last == Vector2.INF else 0.75))
	_next = (_next + 1) % rings.size()
	_last = at


func leave() -> void:
	_last = Vector2.INF


# True while a ring is still to be seen.
func step(delta: float) -> bool:
	var alive := false
	for i in rings.size():
		if rings[i].w > 0.0:
			alive = true
			rings[i].z += delta
			if rings[i].z >= RING_S:
				rings[i] = Vector4.ZERO
	if alive:
		RenderingServer.global_shader_parameter_set(RINGS, Projection(rings[0], rings[1], rings[2], rings[3]))
	return alive


static func still() -> void:
	RenderingServer.global_shader_parameter_set(RINGS, Projection(Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO))


# world_patch() and world_grain() of world_surface.gdshaderinc.
static func patch(p: Vector2) -> float:
	var cell := p.floor()
	var f := p - cell
	f = f * f * (Vector2.ONE * 3.0 - 2.0 * f)
	return lerpf(lerpf(_grain(cell), _grain(cell + Vector2.RIGHT), f.x), lerpf(_grain(cell + Vector2.DOWN), _grain(cell + Vector2.ONE), f.x), f.y)


static func _grain(cell: Vector2) -> float:
	var v := Vector3(cell.x, cell.y, cell.x) * Vector3(0.1031, 0.1030, 0.0973)
	v -= v.floor()
	v += Vector3.ONE * v.dot(Vector3(v.y, v.z, v.x) + Vector3.ONE * 33.33)
	return fposmod((v.x + v.y) * v.z, 1.0)

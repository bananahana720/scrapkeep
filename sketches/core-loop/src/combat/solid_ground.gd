extends RefCounted

# A machine far from the ball moves by calculation, and the director's landing place knows only the ground's height: both
# can put it inside a ramp, a skip or a Warden's iron. Here it is found before the ball gets to it and set on free ground
# beside, out of the player's sight. One that cannot be moved unseen is left to iron_exit.gd.

const EnemyBase := preload("res://src/combat/enemy.gd")
const Footing := preload("res://src/combat/footing.gd")
const Roster := preload("res://src/combat/roster.gd")

const WORLD := 1
# A machine this near the ball moves by its own feet, or is about to.
const FROM_M := 30.0
const TO_M := 85.0
const LOOKS_PER_TICK := 12
const RING_M := 2.0
const RINGS := 10
const WAYS := 12
const ROOF_M := 30.0
# Free of the ball's course: this far aside of where it rolls in the next seconds.
const COURSE_S := 3.0
const COURSE_M := 8.0

# Planted by the test that guards this rule, to prove it can fail.
static var test_blind := false

var _combat
var _next := 0
var _searched
var _ring := 0
var moved := 0


func _init(combat) -> void:
	_combat = combat


static func applies(kind: String) -> bool:
	var row := Roster.row(kind)
	return not row.is_empty() and not Roster.is_warden_or_boss(kind) and kind != "vault" \
		and String(row.get("move_class", "")) != "airborne" and String(row.get("chassis", "")) != "burrower"


# Whether the point lies in solid matter: the body it lies in, or none. A ray that starts in a closed form meets it at once.
# A mesh is not seen from within, so there it is a face over the point, seen from above, with no underside between.
static func iron_round(space: PhysicsDirectSpaceState3D, at: Vector3) -> RID:
	var up := PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * ROOF_M, WORLD)
	up.hit_from_inside = true
	up.hit_back_faces = false
	var under := space.intersect_ray(up)
	if not under.is_empty() and under["normal"] == Vector3.ZERO:
		return under["rid"]
	var from: Vector3 = up.to if under.is_empty() else under["position"] + Vector3.DOWN * 0.01
	var down := PhysicsRayQueryParameters3D.create(from, at, WORLD)
	down.hit_back_faces = false
	var top := space.intersect_ray(down)
	return RID() if top.is_empty() else top["rid"]


# A machine sent to `at`: there, or on the nearest free ground if that is in iron.
func landing(kind: String, at: Vector3) -> Vector3:
	if test_blind or not applies(kind) or _over_ground(at) > Footing.ALOFT_M:
		return at
	var iron := iron_round(_space(), at)
	if not iron.is_valid():
		return at
	for ring in range(1, RINGS + 1):
		var spot := _free_on_ring(at, ring, _over_ground(at), 1.0, iron, false)
		if spot.is_finite():
			_note(kind, at, spot)
			return spot
	return at


# A few machines a tick, and of one in iron one ring of places a tick.
func step(enemies: Array) -> void:
	if test_blind or enemies.is_empty():
		return
	if _searched != null:
		_search()
		return
	var ball: Vector3 = _combat.ctx.player.ball_position()
	for i in mini(LOOKS_PER_TICK, enemies.size()):
		_next = (_next + 1) % enemies.size()
		var body := enemies[_next] as EnemyBase
		if body == null or body.lod_tier == EnemyBase.LodTier.NEAR:
			continue
		var gap := body.global_position.distance_squared_to(ball)
		if gap < FROM_M * FROM_M or gap > TO_M * TO_M or not _may_move(body):
			continue
		if iron_round(_space(), body.global_position).is_valid():
			_searched = body
			_ring = 0
			return


func _search() -> void:
	var body := _searched as EnemyBase if is_instance_valid(_searched) else null
	_ring += 1
	if body == null or _ring > RINGS or body.lod_tier == EnemyBase.LodTier.NEAR or not _may_move(body):
		_searched = null
		return
	var at := body.global_position
	var iron := iron_round(_space(), at)
	if not iron.is_valid() or _seen(at + Vector3.UP * body.half_height):
		_searched = null
		return
	var spot := _free_on_ring(at, _ring, body.half_height, body.radius, iron, true)
	if spot.is_finite():
		_searched = null
		_note(body.kind, at, spot)
		body.set_down(spot)


func _may_move(body: EnemyBase) -> bool:
	return applies(body.kind) and not body.is_dead() and not body.hangs and not body.at_work() and not body.is_telegraphing() \
		and not body.stands_out and not body.is_knocked() and _over_ground(body.global_position) < Footing.ALOFT_M


func _free_on_ring(at: Vector3, ring: int, half_height: float, radius: float, iron: RID, unseen: bool) -> Vector3:
	var through: Array[RID] = [iron]
	for i in WAYS:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / WAYS)
		var spot := at + way * ring * RING_M
		spot.y = _combat.ground.height(spot.x, spot.z) + half_height
		if _on_course(spot) or Footing.too_steep(_combat.ground.height, spot.x, spot.z):
			continue
		if not _clear(spot, half_height, radius) or iron_round(_space(), spot).is_valid():
			continue
		if not _combat.may_stand(spot, at, through) or (unseen and _seen(spot + Vector3.UP * half_height)):
			continue
		return spot
	return Vector3.INF


# Nothing solid stands where the body would.
func _clear(spot: Vector3, half_height: float, radius: float) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = maxf(radius, 0.5)
	query.shape = ball
	query.collision_mask = WORLD
	query.transform.origin = Vector3(spot.x, spot.y - half_height + ball.radius + 0.6, spot.z)
	return _space().intersect_shape(query, 1).is_empty()


func _on_course(spot: Vector3) -> bool:
	var velocity: Vector3 = _combat.ctx.player.state.velocity
	var roll := Vector2(velocity.x, velocity.z)
	if roll.length() < 1.0:
		return false
	var ball: Vector3 = _combat.ctx.player.ball_position()
	var to := Vector2(spot.x - ball.x, spot.z - ball.z)
	var ahead := to.dot(roll.normalized())
	return ahead > 0.0 and ahead < roll.length() * COURSE_S and absf(to.cross(roll.normalized())) < COURSE_M


func _seen(point: Vector3) -> bool:
	var camera: Camera3D = _combat.get_viewport().get_camera_3d()
	if camera == null or not camera.is_position_in_frustum(point):
		return false
	return _space().intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position, point, WORLD)).is_empty()


func _over_ground(at: Vector3) -> float:
	return at.y - _combat.ground.height(at.x, at.z)


func _space() -> PhysicsDirectSpaceState3D:
	return (_combat.ctx.root as Node3D).get_world_3d().direct_space_state


func _note(kind: String, from: Vector3, to: Vector3) -> void:
	moved += 1
	if OS.is_stdout_verbose():
		print("Out of iron: %s from %s to %s" % [kind, from, to])

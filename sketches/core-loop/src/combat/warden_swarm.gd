extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const Caisson := preload("res://src/combat/caisson_fight.gd")
const PitFight := preload("res://src/combat/pit_fight.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")

const HEADFRAME := "headframe"
const SINKHOLE := "sinkhole"
const POOL_STEP := 5.0
const POOL_BELOW_NEST := 21.0
const POOL_OFFSET := Vector3(0.0, 0.0, -38.0)
const POOL_RADIUS := 40.0
const POOL_ON_FLOOR := 3.0
const SWELL_SECONDS := 2.0
const RISE_SECONDS := 3.0
const HOLD_FALLBACK := 6.0
const LIFT := 10.0
const POOL_THICKNESS := 1.0
const SWELL_FACT := "pool_swell"
const LAMP_GUARD := "lamp_swarm"
const LAMP_RAM_FRAMES := 3

var caisson: Caisson
var pit: PitFight
var rides := 0
var _last_mount := 0.0

var pool_centre := Vector3.ZERO
var pool_radius := POOL_RADIUS
var pool_step := POOL_STEP
var pool_floor := 0.0
var pool_target := 0.0
var _pool_base := 0.0
var swell_left := -1.0
var held := 0.0
var swells := 0
var lifts := 0
var _pool_ready := false
var _slab: Node3D

var lamp_pays := 0
var _lamp_guard = null
var _lamp: Node3D
var _lamp_paid := false
var _lamp_ram_frame := -100
var _listening := false


func install(warden) -> void:
	Caisson.mark(warden)


# A caisson's pool lies in the layout's bowl, a metre under its floor.
static func caisson_floor(nest_y: float, bowl: Vector2) -> float:
	return nest_y - bowl.y - 1.0


func mount_offset(warden, mount_clock: float) -> Vector3:
	var dt := maxf(0.0, mount_clock - _last_mount)
	_last_mount = mount_clock
	if caisson != null:
		return caisson.offset(warden, dt)
	if pit == null and warden.mounting == HEADFRAME and PitFight.fits(warden):
		pit = PitFight.new()
		pit.open(warden)
	if pit == null:
		return Vector3.ZERO
	var at := pit.offset(warden, dt)
	rides = pit.arrivals
	return at


# The caisson's tubes turn the held keys.
func keys_turn(ball: Vector3) -> Variant:
	return null if caisson == null else caisson.keys_turn(ball)


func open_share() -> float:
	return -1.0 if caisson == null else caisson.open_share()


func plate_claim() -> String:
	return "" if caisson == null else caisson.plate_claim()


# The death screen's own tip for this fight.
func tip_row() -> String:
	return "" if caisson == null else "warden_caisson"


# Only the local machine can open the guard.
func machine_runs() -> bool:
	return pit != null or caisson != null


func charge_allowed(_warden) -> bool:
	return not machine_runs()


# The Pit's fight waits until the ball goes to the Warden on purpose, and until then he is not announced either.
func in_sight_of(warden, _ball: Vector3) -> bool:
	return pit.awake() if pit != null else not (warden.mounting == HEADFRAME and PitFight.fits(warden))


func in_plain_view(_warden) -> bool:
	return pit == null or pit.awake()


func woken_by(kind: String) -> bool:
	return pit == null or pit.woken_by(kind)


func plate_reading(warden) -> Dictionary:
	if caisson != null:
		return {"mount": warden.mounting, "job": caisson.job()}
	return {"mount": warden.mounting, "job": pit.job(warden)} if pit != null else {}


func plate_targets(warden) -> Array:
	if caisson != null:
		return caisson.targets(warden)
	return pit.targets(warden) if pit != null else []


func step(warden, delta: float) -> void:
	_listen(warden)
	if pit != null:
		pit.step(warden, delta)
	elif warden.mounting == SINKHOLE:
		_step_pool(warden, delta)
	_step_lamp(warden)


func set_pool(centre: Vector3, floor_y: float, radius := POOL_RADIUS) -> void:
	if is_instance_valid(_slab):
		_slab.queue_free()
	_slab = null
	pool_centre = centre
	pool_floor = floor_y
	pool_target = floor_y
	_pool_base = floor_y
	pool_radius = radius
	_pool_ready = true
	_pending_slab = true


var _pending_slab := false


func _ready_pool(warden) -> void:
	if _pool_ready and not _pending_slab:
		return
	if not _pool_ready:
		var spec: Dictionary = warden.spec if warden.get("spec") is Dictionary else {}
		var centre = _vec(spec.get("pool_centre"))
		pool_centre = centre if centre is Vector3 else warden.home + POOL_OFFSET
		pool_floor = float(spec.get("pool_floor", warden.home.y - POOL_BELOW_NEST))
		pool_target = pool_floor
		# The caisson stands in the layout's bowl: the pool is as deep and as wide as that is drawn.
		if warden.terrain != null and Caisson.rows(warden).size() == 3:
			var bowl := Caisson.dish(Caisson.layout(warden), pool_centre)
			if bowl == Vector2.ZERO:
				push_error("The caisson was not built: the layout draws no bowl at %s." % str(pool_centre))
				_pool_ready = true
				_pending_slab = false
				return
			pool_radius = bowl.x
			pool_floor = caisson_floor(warden.home.y, bowl)
			pool_target = pool_floor
			pool_step = bowl.y / BossPosture.CHUNKS
		_pool_base = pool_floor
		pool_centre.y = pool_floor
		_pool_ready = true
	_pending_slab = false
	var terrain = warden.terrain
	if terrain == null or terrain.height(pool_centre.x, pool_centre.z) > pool_floor + 0.5:
		_say_no_caisson(warden, "the ground stands over the pool floor")
		return
	_build_slab(warden)
	if caisson == null:
		_say_no_caisson(warden, "the machine found no way up")


# A layout with three tubes to ride back is a caisson. Without its machine the Warden cannot be
# fought, so say so, with the numbers.
func _say_no_caisson(warden, why: String) -> void:
	if Caisson.rows(warden).size() < 3:
		return
	push_error("The caisson was not built: %s. Ground %.2f, pool floor %.2f, home %.2f." % [
		why, warden.terrain.height(pool_centre.x, pool_centre.z), pool_floor, warden.home.y])


static func _vec(value) -> Variant:
	if value is Vector3:
		return value
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return null


class _PostBreakPoolFlood extends Node:
	var driver

	func _physics_process(delta: float) -> void:
		if driver == null or not is_instance_valid(driver._slab):
			driver = null
			queue_free()
			return
		# Once the fight ends the floor rises continuously, without the combat hold and toss.
		if driver.caisson != null:
			driver.caisson.rig.pose(delta, -1, 0.0)
			driver.caisson.rig.float_on(driver._slab.global_position.y + driver.POOL_THICKNESS * 0.5)
		driver._step_pool_rise(null, delta)
		if driver.swell_left < 0.0 and driver.pool_floor >= driver.pool_target:
			driver = null
			queue_free()


func _build_slab(warden) -> void:
	var body := StaticBody3D.new()
	body.name = "SwarmPoolFloor"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = pool_radius
	cylinder.height = POOL_THICKNESS
	shape.shape = cylinder
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.name = "SwarmPoolMesh"
	mesh.mesh = EnemyBossCraft.swarm_pool_disc(pool_radius, POOL_THICKNESS)
	mesh.material_override = EnemyBossCraft.swarm_pool_material()
	body.add_child(mesh)
	var parent: Node = warden.get("world_root") if warden.get("world_root") is Node else warden.get_parent()
	parent.add_child(body)
	body.global_position = Vector3(pool_centre.x, pool_floor - POOL_THICKNESS * 0.5, pool_centre.z)
	_slab = body
	var tubes := Caisson.rows(warden)
	if tubes.size() == 3:
		# The caisson drains separately. Leave dark iron under the tear
		# and the gaps in the planking when the lift surfaces.
		mesh.material_override = Palette.solid(Color("352d26"), 0.15)
		caisson = Caisson.new()
		caisson.open(warden, body, pool_centre, tubes)
	SignalLifetime.listen(body, warden.tree_exiting, func():
		if not is_instance_valid(body):
			return
		# Strike multipliers can exhaust HP while the core still has chunks.
		var broken: bool = is_instance_valid(warden) and (
			(warden.has_method("is_dead") and warden.is_dead())
			or (warden.has_method("chunks_left") and warden.chunks_left() <= 0))
		if not broken:
			body.queue_free()
			return
		_persist_slab(warden, body))


func _persist_slab(warden, body: Node3D) -> void:
	pool_target = maxf(pool_target, _pool_base + float(BossPosture.CHUNKS) * pool_step)
	if caisson != null:
		caisson.lose(0)
		swell_left = SWELL_SECONDS
	var flood := _PostBreakPoolFlood.new()
	flood.name = "PostBreakPoolFlood"
	flood.driver = self
	body.add_child(flood)
	var fleet = warden.get("fleet")
	if fleet != null and fleet.has_method("events"):
		var events = fleet.events()
		if events != null:
			if events.has_signal("stage_content_cleared"):
				SignalLifetime.listen(body, events.stage_content_cleared, func(_reason = ""):
					if is_instance_valid(body):
						body.queue_free())
			if events.has_signal("stage_entered"):
				SignalLifetime.listen(body, events.stage_entered, func(_next_stage = 0, _retry = false):
					if is_instance_valid(body):
						body.queue_free())
	var terrain = warden.get("terrain")
	var own_stage := int(warden.get("stage")) if warden.get("stage") != null else -1
	if terrain != null and terrain.has_signal("stage_freed"):
		SignalLifetime.listen(body, terrain.stage_freed, func(freed_stage: int):
			if (own_stage < 0 or freed_stage == own_stage) and is_instance_valid(body):
				body.queue_free())


func on_chunk_lost(warden, left: int) -> void:
	if pit != null:
		pit.on_chunk_lost(warden, left)
		return
	if caisson != null:
		caisson.lose(left)
		return
	if warden.mounting != SINKHOLE:
		return
	_ready_pool(warden)
	var lost_total := clampi(BossPosture.CHUNKS - maxi(0, left), 1, BossPosture.CHUNKS)
	var ceiling := _pool_base + float(BossPosture.CHUNKS) * pool_step
	pool_target = clampf(maxf(pool_target + pool_step, _pool_base + float(lost_total) * pool_step), _pool_base, ceiling)
	swell_left = SWELL_SECONDS
	swells += 1
	_fact(warden, SWELL_FACT, Vector3(pool_centre.x, pool_floor, pool_centre.z))


func _step_pool(warden, delta: float) -> void:
	_ready_pool(warden)
	if caisson != null:
		caisson.step(warden, delta)
	else:
		_step_pool_rise(warden.target, delta)


func _step_pool_rise(target, delta: float) -> void:
	if swell_left >= 0.0:
		swell_left -= delta
		if swell_left > 0.0:
			return
		swell_left = -1.0
	if pool_floor >= pool_target:
		held = 0.0
		return
	if _ball_on_pool_target(target):
		held += delta
		if held >= HOLD_FALLBACK:
			_lift_target(target, delta)
			held = 0.0
		return
	held = 0.0
	pool_floor = minf(pool_target, pool_floor + pool_step / RISE_SECONDS * delta)
	if is_instance_valid(_slab):
		_slab.global_position.y = pool_floor - POOL_THICKNESS * 0.5


func swell_fraction() -> float:
	return clampf(1.0 - swell_left / SWELL_SECONDS, 0.0, 1.0) if swell_left >= 0.0 else 0.0


func _ball_on_pool(warden) -> bool:
	return _ball_on_pool_target(warden.target)


func _ball_on_pool_target(target) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var state = target.get("state")
	if state == null or not state.on_floor():
		return false
	var ball: Vector3 = target.ball_position() if target.has_method("ball_position") else target.global_position
	return Vector2(ball.x - pool_centre.x, ball.z - pool_centre.z).length() <= pool_radius \
			and ball.y - pool_floor <= POOL_ON_FLOOR


func _lift(warden, delta: float) -> void:
	_lift_target(warden.target, delta)


func _lift_target(target, delta: float) -> void:
	if target != null and is_instance_valid(target) and target.has_method("crowd_control") \
			and target.crowd_control("pool_swell", Vector3.UP * LIFT / maxf(delta, 0.0001)):
		lifts += 1


func _listen(warden) -> void:
	if _listening or warden.fleet == null:
		return
	_listening = true
	SignalLifetime.listen(warden, warden.fleet.events().enemy_struck, func(enemy: Node3D, hit_kind: String, force: float):
		if hit_kind != "ram" or enemy == null or enemy != _lamp or not is_instance_valid(warden) or not is_instance_valid(warden.target):
			return
		if SpeedTier.of(force, warden.target.tuning.tier_cruise()) >= SpeedTier.CRUISE:
			_lamp_ram_frame = Engine.get_physics_frames())


func _step_lamp(warden) -> void:
	var guard = warden.guard
	if guard != _lamp_guard:
		_lamp_guard = guard
		_lamp = null
		_lamp_paid = false
	if guard == null or warden.guard_kind() != LAMP_GUARD:
		return
	var alive: Array = guard.alive()
	if not alive.is_empty():
		_lamp = alive[0]
		return
	if _lamp_paid or _lamp == null:
		return
	_lamp_paid = true
	if Engine.get_physics_frames() - _lamp_ram_frame <= LAMP_RAM_FRAMES:
		lamp_pays += 1
		warden._apply_posture(warden.judge_hit("guard_rack", 0.0, false, 0))


func snip_progress(warden) -> float:
	return warden.shrug_flare() if warden.flaring_hardpoint() >= 0 else 0.0


func _fact(warden, kind: String, at: Vector3) -> void:
	if warden.fleet != null:
		warden.fleet.events().world_fact.emit(kind, at)

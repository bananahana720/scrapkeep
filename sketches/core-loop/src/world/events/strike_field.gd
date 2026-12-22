extends Node3D

const Relay := preload("res://src/world/events/perch_relay.gd")
const Strike := preload("res://src/world/events/carried_strike.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Jar := preload("res://assets/models/item_parts/part_pylon_capacitor_tripo.glb")
const StrikeRig := preload("res://src/world/strike_rig.gd")
const Whine := preload("res://assets/audio/foley/zipline_whine.wav")

const POP_M := 10.0
const MISS_SHARE := 0.05
const SHOCK := 160.0
const ARC_S := 0.36

const HINGE := 0.95
const RAM_M := 2.0
const RAM_SPEED := 10.0

var _standing := {}
var _falling: Array[Dictionary] = []
var relay: Relay
var carry: Strike
var arcs: Array[Vector3] = []
var _arc_left := 0.0
var _world
var _machines
var _voice: AudioStreamPlayer3D
var _pending := Vector3.INF
var _jar := false


func setup(world, needles: Array, jars := []) -> void:
	_world = world
	var points: Array[Vector3] = []
	for xz in needles:
		var point := Vector3(xz[0], world.terrain.height(xz[0], xz[1]), xz[1])
		points.append(point)
		var rod := StrikeRig.new()
		add_child(rod)
		rod.setup(StrikeRig.NEEDLE, point)
		_standing[point] = rod
	carry = Strike.new(points)
	_machines = world.contraptions.get(world.ctx.flow.stage())
	if _machines != null:
		_machines.bind_strike(carry)
	var events = world.ctx.events
	events.warden_engaged.connect(_engage)
	events.enemy_struck.connect(_contact)
	events.player_died.connect(release)
	events.boss_arena_entered.connect(release)
	events.stage_cleared.connect(release.unbind(1))
	if is_instance_valid(world.ctx.destructibles):
		world.ctx.destructibles.jar_smashed.connect(_smash)
		for xz in jars:
			var at := Vector3(xz[0], world.terrain.height(xz[0], xz[1]) + 2.0, xz[1])
			_add_jar(world.ctx.destructibles, at)
	if not AppShell.headless():
		_voice = AudioStreamPlayer3D.new()
		var loop := Whine.duplicate() as AudioStreamWAV
		loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
		loop.loop_begin = int(loop.mix_rate * 0.2)
		loop.loop_end = int(loop.mix_rate * (loop.get_length() - 0.2))
		_voice.stream = loop
		_voice.bus = "SFX"
		_voice.unit_size = 18
		_voice.max_distance = 95
		add_child(_voice)


func _add_jar(pieces, at: Vector3) -> void:
	var shell: Node3D
	if not AppShell.headless():
		shell = Node3D.new()
		var jar := Jar.instantiate() as Node3D
		jar.scale = Vector3(3.35, 6.85, 3.35)
		jar.position.y = -2.0
		shell.add_child(jar)
	pieces.add_piece({"id": "charge_jar_%d_%d" % [at.x, at.z], "family": "charge_jar", "tier": 1,
		"at": at, "size": Vector3(2, 4, 2), "visual": shell})


func _engage(stage: int) -> void:
	var hand = _world.ctx.flow.warden
	if not is_physics_processing() or not is_instance_valid(hand) or not hand.spec.get("strike_relay", false):
		return
	relay = Relay.new()
	add_child(relay)
	relay.bolt.connect(_relay_bolt)
	relay.fracture.connect(func(at): _world.ctx.events.world_fact.emit("crust_crack_landed", at))
	_world.ctx.events.beacon_unsealed.connect(relay.won.unbind(1))
	relay.start(hand, carry, _world.terrain, _world.terrain.park_rows(stage))


func _relay_bolt(from: Vector3, to: Vector3) -> void:
	_arc(from, to)
	_crack(to)


func release() -> void:
	if relay != null:
		relay.restore()
		relay.queue_free()
		relay = null
	carry.reset()
	arcs.clear()
	_pending = Vector3.INF
	if _voice != null:
		_voice.stop()
	set_physics_process(false)
	visible = false


func _physics_process(delta: float) -> void:
	var ctx = _world.ctx
	if not ctx.flow.in_stage() or not ctx.run.alive():
		return
	var ball: Vector3 = ctx.player.shown_position()
	if not arcs.is_empty():
		_arc_left -= delta
		if _arc_left <= 0.0:
			arcs.clear()
	if _pending.is_finite():
		_discharge()
	_lower_rails(delta, ball)
	if relay != null:
		if carry.tick_fuse(delta):
			_miss(ctx, ball)
		else:
			relay.step(delta, ball)
			_sound(ball)
		return
	var rod := carry.needle()
	var live := carry.live()
	var held := carry.seconds_left() > 0.0
	if carry.step(delta, ball, ctx.player.planar_velocity()):
		_miss(ctx, ball)
		return
	if carry.rescue_due() and _machines != null:
		var mouth: Vector3 = _machines.rescue_thrower(ball)
		if mouth.is_finite():
			_arc(mouth + Vector3.UP * 80.0, mouth)
			_crack(mouth)
	if not held and carry.seconds_left() > 0.0:
		_arc(rod + Vector3.UP * clampf(ball.y - rod.y + 3.0, 3.0, Strike.HEIGHT_M), ball)
		_crack(ball)
	elif not live and carry.live():
		_arc(carry.needle() + Vector3.UP * 80.0, carry.needle())
		_crack(carry.needle())
	_needles(ball, ctx.player.planar_velocity())
	_sound(ball)


func _needles(ball: Vector3, velocity: Vector3) -> void:
	for point: Vector3 in _standing.keys():
		var rod: StrikeRig = _standing[point]
		rod.light(carry.live() and carry.needle() == point)
		if velocity.length() < RAM_SPEED or ball.distance_to(point + Vector3.UP) > RAM_M:
			continue
		_standing.erase(point)
		carry.fell(point)
		var base := point + Vector3.UP * HINGE
		var tip := base + velocity.normalized() * (Strike.HEIGHT_M - HINGE)
		tip.y = _world.terrain.height(tip.x, tip.z) + HINGE
		var along := (tip - base).normalized()
		rod.tip(along)
		_falling.append({"rod": rod, "from": base, "to": base + along * (Strike.HEIGHT_M - HINGE)})
		_crack(point)


func _lower_rails(delta: float, ball: Vector3) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var rail := _falling[i]
		if not rail.rod.fall(delta):
			continue
		var a: Vector3 = rail.from
		var b: Vector3 = rail.to
		# Never insert a collision shape under the ball that just toppled it.
		if ball.distance_to(Geometry3D.get_closest_point_to_segment(ball, a, b)) < 2.5:
			continue
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.44
		shape.height = a.distance_to(b)
		collider.shape = shape
		body.add_child(collider)
		rail.rod.add_child(body)
		body.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), (a + b) * 0.5)
		_world.ctx.events.rail_fell.emit({"id": "needle_%d_%d" % [a.x, a.z], "kind": "rail",
			"from": a, "to": b, "width": 1.0, "floor": 14.0})
		_falling.remove_at(i)


func _miss(ctx, ball: Vector3) -> void:
	_arc(ball, ball + Vector3.UP * POP_M)
	_crack(ball)
	_sound(ball)
	if relay != null and relay.active:
		relay.expire()
		return
	var body: RigidBody3D = ctx.player.body()
	body.apply_central_impulse(Vector3.UP * body.mass * sqrt(2.0 * ctx.tuning.f("gravity") * POP_M))
	ctx.run.damage(ctx.run.max_hp * MISS_SHARE, "lightning")


# enemy_struck precedes the ram's own damage. Reserve the charge once,
# then resolve outside that transaction, even if the first target died.
func _contact(enemy: Node3D, kind: String, _force: float) -> void:
	if relay != null and enemy == _world.ctx.flow.warden:
		return
	if kind in ["ram", "stomp", "slam"] and carry.spend():
		_pending = enemy.global_position
		_jar = false


func _smash(at: Vector3) -> void:
	if carry.spend():
		_pending = at
		_jar = true


func _discharge() -> void:
	var at := _pending
	_pending = Vector3.INF
	_arc(_world.ctx.player.shown_position(), at)
	HazardHits.strike(get_tree(), func(feet: Vector3) -> bool:
		if at.distance_squared_to(feet) > Strike.CHAIN_M * Strike.CHAIN_M:
			return false
		_arc(at, feet + Vector3.UP)
		return true, "lightning", SHOCK, 14.0, {})
	if _jar:
		_world.ctx.destructibles.on_blast(at, Strike.CHAIN_M, "lightning", 1, 3)
	_crack(at)


func _arc(from: Vector3, to: Vector3) -> void:
	arcs.append(from)
	arcs.append(to)
	_arc_left = ARC_S


func _crack(at: Vector3) -> void:
	_world.ctx.events.world_fact.emit("lightning_mark_landed", at)


func _sound(ball: Vector3) -> void:
	if _voice == null:
		return
	var holding := carry.seconds_left() > 0.0
	if not holding and not carry.needle().is_finite():
		_voice.stop()
		return
	var burn := 1.0 - carry.seconds_left() / Strike.FUSE_S
	_voice.global_position = ball if holding else carry.needle() + Vector3.UP * 3.0
	_voice.pitch_scale = lerpf(0.75, 1.85, burn) if holding else (0.7 if carry.live() else 0.48)
	_voice.volume_db = lerpf(-12, -5, burn) if holding else -3.0
	if not _voice.playing:
		_voice.play()

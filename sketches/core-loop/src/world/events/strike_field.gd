extends Node3D

const Strike := preload("res://src/world/events/carried_strike.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Jar := preload("res://assets/models/item_parts/part_pylon_capacitor_tripo.glb")
const Rod := preload("res://assets/models/highdraft/w3_lightning_rod.glb")
const Whine := preload("res://assets/audio/foley/zipline_whine.wav")

const POP_M := 10.0
const MISS_SHARE := 0.05
const SHOCK := 160.0
const ARC_S := 0.36

var carry: Strike
var arcs: Array[Vector3] = []
var _arc_left := 0.0
var _world
var _machines
var _voice: AudioStreamPlayer3D
var _pending := Vector3.INF
var _pops: Array[Vector3] = []


func setup(world, needles: Array, jars := [], throwers := []) -> void:
	_world = world
	var points: Array[Vector3] = []
	for xz in needles:
		var point := Vector3(xz[0], world.terrain.height(xz[0], xz[1]), xz[1])
		points.append(point)
		if not AppShell.headless():
			var rod := Rod.instantiate() as Node3D
			add_child(rod)
			rod.global_position = point
			rod.scale = Vector3.ONE * (Strike.HEIGHT_M / 31.5)
	carry = Strike.new(points)
	_machines = world.contraptions.get(world.ctx.flow.stage())
	if _machines != null:
		_machines.bind_strike(carry, throwers)
	var events = world.ctx.events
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
		jar.name = "crown_charge_jar"
		jar.scale = Vector3(3.35, 6.85, 3.35)
		jar.position.y = -2.0
		shell.add_child(jar)
	pieces.add_piece({"id": "charge_jar_%d_%d" % [at.x, at.z], "family": "charge_jar", "tier": 1,
		"at": at, "size": Vector3(2, 4, 2), "visual": shell, "on_break": _pop})


func release() -> void:
	carry.reset()
	_pops.clear()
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
		_discharge(_pending, false)
		_pending = Vector3.INF
	# Resolve the next ring on the following tick, outside the damage transaction.
	if not _pops.is_empty():
		var batch := _pops
		_pops = []
		for at in batch:
			_discharge(at, true)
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
	_sound(ball)


func _miss(ctx, ball: Vector3) -> void:
	_arc(ball, ball + Vector3.UP * POP_M)
	_crack(ball)
	_sound(ball)
	var body: RigidBody3D = ctx.player.body()
	body.apply_central_impulse(Vector3.UP * body.mass * sqrt(2.0 * ctx.tuning.f("gravity") * POP_M))
	ctx.run.damage(ctx.run.max_hp * MISS_SHARE, "lightning")


# enemy_struck precedes the ram's own damage. Reserve the charge once,
# then resolve outside that transaction, even if the first target died.
func _contact(enemy: Node3D, kind: String, _force: float) -> void:
	if kind in ["ram", "stomp", "slam"] and carry.spend():
		_pending = enemy.global_position


func _pop(_id: String, at: Vector3) -> void:
	_pops.append(at)


func _smash(at: Vector3) -> void:
	if carry.spend():
		_arc(_world.ctx.player.shown_position(), at)


func _discharge(at: Vector3, jar: bool) -> void:
	if jar:
		_arc(at, at + Vector3.UP * 8.0)
	else:
		_arc(_world.ctx.player.shown_position(), at)
	HazardHits.strike(get_tree(), func(feet: Vector3) -> bool:
		if at.distance_squared_to(feet) > Strike.CHAIN_M * Strike.CHAIN_M:
			return false
		_arc(at, feet + Vector3.UP)
		return true, "lightning", SHOCK, 14.0, {})
	if jar:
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

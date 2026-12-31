extends Node3D

const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Kit := preload("res://src/presentation/world_fx/world_fx_kit.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const Grain := preload("res://src/presentation/world_fx/world_fx_grain.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const WorldSound := preload("res://src/presentation/world_fx/world_fx_sound.gd")

const RANK_SECONDS := 0.25
const BURST_POOL := 2
const RESTING := ["title", "class_select", "summary", "dead", "victory"]
const WAKE_SET := "spill_wake"
const WAKE_WORLDS := [1]
const WAKE_EVERY := 1.0 / 15.0
const WAKE_RIDE_M := 1.6
const WAKE_SPEED := 3.0
const WAKE_FULL := 16.0
const SPLASH_SPEED := 7.0
const SPLASH_DROP := 4.0
const SPLASH_COOL := 0.5
# A draped sheet draws its own spreading ring and foam in the surface shader.
const SHEET_SPLASH := {"effects": ["spill_splash_crown"]}
const VOICE_KEEP := 1.25
const VOICE_KEEP_M := 5.0

static var current: Node3D
static var preferred: bool:
	get:
		return Kit.reduced_motion
	set(on):
		Kit.reduced_motion = on

var world := -1
var _air_set := ""
var low := false
var reduced_motion := false
var ambient: Array[GPUParticles3D] = []
var overlay: Array[GPUParticles3D] = []
var overlay_kind := ""
var resting := false
var _camera: Node3D
var _ball: Node3D
var _bursts := {}
var _next := {}
var _voices := {}
var _rank_wait := 0.0
var _relay: Node3D
var _relay_quarters := 0
var wake: Array[GPUParticles3D] = []
var wet := false
var _shallows: Node3D
var _shallows_host: Node3D
var _ctx
var _wake_wait := 0.0
var _blink_wait := 0.0
var _last_ball := Vector3.INF
var _splash_cool := 0.0
var wake_sound: AudioStreamPlayer3D
var _voice_of := {}
var _wake_heard := 0.0


static func install(parent: Node, world_index: int, is_low := false, is_reduced := false) -> Node3D:
	var fx: Node3D = load("res://src/presentation/world_fx/world_fx.gd").new()
	fx.name = "WorldFx"
	fx.world = world_index
	fx.low = is_low
	fx.reduced_motion = is_reduced
	parent.add_child(fx)
	return fx


static func hook(ctx) -> Node3D:
	var fx := install(ctx.root, -1, false, preferred)
	ctx.events.stage_entered.connect(fx._on_stage_entered.bind(ctx))
	ctx.events.flow_changed.connect(fx._on_flow_changed)
	ctx.events.event_started.connect(fx._on_event_started.bind(ctx))
	ctx.events.event_progress.connect(fx._on_event_progress.bind(ctx))
	ctx.events.event_ended.connect(fx._on_event_ended.bind(ctx))
	var bus: Object = ctx.events
	var fact: Signal = bus.get(&"world_fact")
	var _heard := fact.connect(Callable(fx, &"_on_world_fact"))
	load("res://src/presentation/graphics_preset.gd").register_dressing_host(fx)
	return fx


static func lay_overlay(kind: String) -> void:
	if is_instance_valid(current):
		current.set_overlay(kind)


# Whether this world's water is followed here, splash and all.
static func splashes() -> bool:
	@warning_ignore("unsafe_property_access")
	return is_instance_valid(current) and WAKE_WORLDS.has(current.world)


static func on_water() -> bool:
	return is_instance_valid(current) and current.wet


func has_shallows() -> bool:
	return is_instance_valid(_shallows)


static func fire(hook: String, at: Vector3, tint := Color.TRANSPARENT, size := 1.0) -> void:
	if is_instance_valid(current):
		current.play(hook, at, tint, size)


# Builds what `hook` needs, so that its first firing in a fight builds nothing.
static func prepare(hook: String) -> void:
	if is_instance_valid(current):
		current._prepare(hook)


func _prepare(hook: String) -> void:
	for id in Specs.HOOKS[hook]["effects"]:
		_pool(id)
	if not _voices.has(hook) and WorldSound.stream(hook) != null:
		_voices[hook] = range(BURST_POOL).map(func(_i: int) -> AudioStreamPlayer3D:
			var spot := Node3D.new()
			spot.name = "Voice_" + hook
			add_child(spot)
			return WorldSound.voice(hook, spot))


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	_build_ambient()
	for id in Specs.all_sets()[WAKE_SET]:
		wake.append(_add(id))
	var spot := Node3D.new()
	spot.name = "WakeSound"
	add_child(spot)
	wake_sound = WorldSound.voice(WAKE_SET, spot)


func _build_ambient() -> void:
	for p in ambient:
		p.queue_free()
	ambient.clear()
	var set_id: String = _air_set if _air_set != "" else String(Specs.world_sets().get(world, ""))
	_air_set = set_id
	for id in Specs.all_sets().get(set_id, []):
		ambient.append(_add(id))
	_sync()
	_follow()


func enter_world(world_index: int, set_id := "") -> void:
	var resolved := set_id if set_id != "" else String(Specs.world_sets().get(world_index, ""))
	if world_index == world and resolved == _air_set:
		return
	world = world_index
	_air_set = resolved
	_build_ambient()


func _on_stage_entered(stage: int, _retry: bool, ctx) -> void:
	_ctx = ctx
	var next_world: int = ctx.stages.world_of(stage)
	preload("res://src/presentation/smoke_column.gd").enter_stage(ctx, stage)
	preload("res://src/presentation/crack_light.gd").enter_stage(ctx, stage)
	if is_instance_valid(_shallows):
		_shallows.clear()
	_shallows = null
	_shallows_host = null
	if WAKE_WORLDS.has(next_world) and ctx.get("terrain") != null and ctx.terrain.has_method("geometry_root"):
		var geometry: Node3D = ctx.terrain.geometry_root(stage)
		if geometry != null:
			_shallows = geometry.get_node_or_null("SurfaceWater")
			if _shallows == null:
				_shallows_host = geometry
	_wake_wait = 0.0
	_splash_cool = 0.0
	wet = false
	WorldSound.audio = ctx.root.call("audio") if ctx.get("root") != null and ctx.root.has_method("audio") else null
	_last_ball = Vector3.INF
	set_run_seed(int(ctx.run.run_seed) if ctx.get("run") != null else 0)
	var air_set := ""
	if ctx.stages != null and ctx.stages.has_method("of"):
		var row: Dictionary = ctx.stages.of(stage)
		air_set = Specs.air_set_for_park(String(row.get("map", "")))
	enter_world(next_world, air_set)
	set_overlay("")
	if is_instance_valid(_relay):
		_relay.queue_free()
		_relay = null
	bind(ctx.camera, ctx.player)
	set_resting(false)
	# Built before the fight, so the first drum of a park costs no more than the tenth.
	if WAKE_WORLDS.has(next_world):
		_prepare("drum_blast")
		_prepare("drum_blink")


func _on_flow_changed(state: String) -> void:
	set_resting(RESTING.has(state))
	if state in ["title", "class_select"]:
		set_run_seed(0)


func set_run_seed(seed: int) -> void:
	if seed == Grain.run_seed:
		return
	Grain.run_seed = seed
	for p in _owned():
		Grain.apply(p, seed)
	for ref in Anchor.live:
		var a = ref.get_ref()
		if a != null:
			a.set_grain(seed)
	_sync()


func _owned() -> Array[GPUParticles3D]:
	var out: Array[GPUParticles3D] = []
	out.append_array(ambient)
	out.append_array(overlay)
	out.append_array(wake)
	for id in _bursts:
		out.append_array(_bursts[id])
	return out


func set_resting(on: bool) -> void:
	resting = on
	visible = not on
	for p in ambient + overlay:
		p.emitting = not on and p.amount_ratio > 0.0
	if on:
		if is_instance_valid(_shallows):
			_shallows.clear()
		for p in wake:
			p.emitting = false
		wet = false
		_last_ball = Vector3.INF
		_hush_wake()
	_rank()


func _sync_dressing() -> void:
	set_quality(load("res://src/presentation/graphics_preset.gd").current == "low", reduced_motion)


func bind(camera: Node3D, ball: Node3D) -> void:
	_camera = camera
	_ball = ball
	_follow()


func set_quality(is_low: bool, is_reduced: bool) -> void:
	low = is_low
	reduced_motion = is_reduced
	_sync()


func set_overlay(kind: String) -> void:
	for p in overlay:
		p.queue_free()
	overlay.clear()
	overlay_kind = kind
	for id in Specs.OVERLAYS.get(kind, []):
		overlay.append(_add(id))
	_sync()
	_follow()


const RELAY_ID := "hold_the_relay"
const RELAY_RING_M := 24.0


static func _relay_model(ctx) -> Variant:
	var world = ctx.root.get("world") if ctx.root != null else null
	var director = world.get("events") if world != null else null
	if director == null or not director.has_method("offer"):
		return null
	return director.offer(RELAY_ID).get("model")


static func _relay_foot(ctx, model) -> Vector3:
	var y: float = ctx.terrain.height(model.relay.x, model.relay.y) if ctx.get("terrain") != null else 0.0
	return Vector3(model.relay.x, y, model.relay.y)


func _on_world_fact(kind: String, at: Vector3) -> void:
	if kind != "fuel_drum_blew":
		return
	play("drum_blast", at)
	# A line of drums burns down faster than three a second, and that often nothing may flash.
	if not FlashGuard.on and _blink_wait <= 0.0:
		_blink_wait = FlashGuard.MIN_PERIOD
		play("drum_blink", at)


func _on_event_started(id: String, ctx) -> void:
	if id != RELAY_ID:
		return
	var model = _relay_model(ctx)
	if model == null:
		return
	if is_instance_valid(_relay):
		_relay.queue_free()
	_relay = Anchor.make("relay")
	add_child(_relay)
	_relay.global_position = _relay_foot(ctx, model)
	_relay.scale = Vector3.ONE * clampf(model.ring_radius / RELAY_RING_M, 0.25, 2.0)
	_relay.set_level(0.0, not model.inside)
	_relay_quarters = 0


func _on_event_progress(id: String, fraction: float, ctx) -> void:
	if id != RELAY_ID or not is_instance_valid(_relay):
		return
	var model = _relay_model(ctx)
	_relay.set_level(fraction, model != null and not model.inside)
	var quarters := mini(int(fraction * 4.0), 3)
	if quarters > _relay_quarters:
		_relay_quarters = quarters
		play("relay_quarter", _relay.global_position, Color.TRANSPARENT, _relay.scale.x)


func _on_event_ended(id: String, outcome: String, _ctx) -> void:
	if id != RELAY_ID or not is_instance_valid(_relay):
		return
	if outcome == "won":
		play("relay_full", _relay.global_position, Color.TRANSPARENT, _relay.scale.x)
	_relay.queue_free()
	_relay = null


func play(hook: String, at: Vector3, tint := Color.TRANSPARENT, size := 1.0) -> void:
	var row: Dictionary = Specs.HOOKS.get(hook, {})
	if row.is_empty():
		push_warning("WorldFx: no hook %s" % hook)
		return
	_play_row(hook, row, at, tint, size)


func _play_row(hook: String, row: Dictionary, at: Vector3, tint: Color, size: float) -> void:
	for id in row["effects"]:
		var p := _burst(id)
		var share := Grain.share(p, low, reduced_motion)
		if share <= 0.0:
			continue
		p.amount_ratio = share
		p.global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), at)
		p.set_instance_shader_parameter("tint", tint if tint.a > 0.0 else Grain.tint(id, p.get_meta("grain", {})))
		p.restart()
		p.emitting = true
	if WorldSound.row(hook).get("play", "") == "once" and not resting:
		if _voices.has(hook):
			var p: AudioStreamPlayer3D = _voices[hook].pop_front()
			_voices[hook].append(p)
			WorldSound.strike(p, hook, at, linear_to_db(size))
		else:
			WorldSound.one_shot(hook, self, at, linear_to_db(size))


func live_ceiling() -> int:
	var total := 0
	for p in ambient + overlay + (wake if WAKE_WORLDS.has(world) else []):
		total += Kit.cost(p.get_meta("world_fx"), low, reduced_motion)
	return total


func _add(id: String) -> GPUParticles3D:
	var p := Kit.build(id)
	Grain.apply(p, Grain.run_seed)
	add_child(p)
	return p


# How many of one burst can hang in the air at once.
static func pool_of(id: String) -> int:
	var spec: Dictionary = Specs.SPECS[id]
	return int(spec.get("pool", BURST_POOL))


func _pool(id: String) -> Array:
	if not _bursts.has(id):
		var pool: Array[GPUParticles3D] = []
		for i in pool_of(id):
			pool.append(_add(id))
		_bursts[id] = pool
		_next[id] = 0
	return _bursts[id]


func _burst(id: String) -> GPUParticles3D:
	var pool := _pool(id)
	var i: int = _next[id]
	_next[id] = (i + 1) % pool.size()
	return pool[i]


func _sync() -> void:
	for p in ambient + overlay:
		p.amount_ratio = Grain.share(p, low, reduced_motion)
		p.emitting = p.amount_ratio > 0.0 and not resting
	for ref in Anchor.live:
		var a = ref.get_ref()
		if a != null:
			a.set_quality(low, reduced_motion)


var _wfx_accum := 0.0


func prepare_view() -> void:
	_follow()
	_rank()
	# Paused emitters otherwise submit their first particles only after
	# control. Advance the active visual effects by one render tick.
	for p in ambient + overlay:
		if p.emitting and p.is_visible_in_tree():
			p.request_particles_process(1.0 / 60.0)
	for ref in Anchor.live:
		var anchor = ref.get_ref()
		if is_instance_valid(anchor) and anchor.is_visible_in_tree():
			for p in anchor.emitters:
				if p.emitting:
					p.request_particles_process(1.0 / 60.0)


func _process(delta: float) -> void:
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if root != null and bool(root.get_meta("horde_active", false)) and delta > 0.0:
		_wfx_accum += delta
		if _wfx_accum < 0.025:
			return
		delta = _wfx_accum
		_wfx_accum = 0.0
	else:
		_wfx_accum = 0.0
	_blink_wait -= delta
	_follow()
	_step_wake(delta)
	_rank_wait -= delta
	if _rank_wait <= 0.0:
		_rank_wait = RANK_SECONDS
		_rank()


func _lens() -> Node3D:
	var live := get_viewport().get_camera_3d() if is_inside_tree() else null
	if live != null:
		return live
	return _camera if is_instance_valid(_camera) else null


func _ball_place() -> Vector3:
	return _ball.shown_position() if _ball.has_method("shown_position") else _ball.global_position


func _follow() -> void:
	if _camera == null:
		return
	var lens := _lens()
	if lens == null:
		return
	var eye := lens.global_position
	var yaw := Basis(Vector3.UP, lens.global_rotation.y)
	var feet := _ball_place() if is_instance_valid(_ball) else eye
	Kit.set_clear(feet)
	for p in ambient + overlay:
		var s: Dictionary = Specs.SPECS[p.get_meta("world_fx")]
		var offset: Vector3 = s.get("offset", Vector3.ZERO)
		if s["attach"] == "ball":
			p.global_position = feet + offset
		else:
			p.global_position = eye + yaw * offset


func _rank() -> void:
	Anchor.live = Anchor.live.filter(func(r): return r.get_ref() != null)
	var lens := _lens()
	if lens == null:
		return
	var eye := lens.global_position
	var rows: Array = []
	for ref in Anchor.live:
		var a: Node3D = ref.get_ref()
		if a.is_visible_in_tree():
			rows.append([a.global_position.distance_to(eye), a])
	rows.sort_custom(func(x, y): return x[0] < y[0])
	var slots := Specs.ANCHOR_SLOTS
	var nearest := {}
	var holder_at := {}
	for row in rows:
		var a = row[1]
		var within: bool = row[0] <= a.lod_m()
		# The slots are for what is drawn. A place that is only heard costs none.
		var emitters: Array = a.emitters
		var drawn := not emitters.is_empty()
		a.set_range(row[0], within and (slots > 0 or not drawn))
		if within and drawn:
			slots -= 1
		if a.has_voice() and a.slotted and not resting:
			if not nearest.has(a.set_id):
				nearest[a.set_id] = [row[0], a]
			if _voice_of.get(a.set_id) == a:
				holder_at[a.set_id] = row[0]
	for id in nearest:
		if not holder_at.has(id) or float(holder_at[id]) > float(nearest[id][0]) * VOICE_KEEP + VOICE_KEEP_M:
			_voice_of[id] = nearest[id][1]
	for id in _voice_of.keys():
		if not nearest.has(id):
			_voice_of.erase(id)
	for ref in Anchor.live:
		var a: Node3D = ref.get_ref()
		if a.has_voice():
			a.set_voiced(_voice_of.get(a.set_id) == a)


func _step_wake(delta: float) -> void:
	if not is_instance_valid(_shallows) and is_instance_valid(_shallows_host):
		_shallows = _shallows_host.get_node_or_null("SurfaceWater")
		if _shallows != null:
			_shallows_host = null
	var shallow_y := NAN
	if is_instance_valid(_shallows) and not resting and is_instance_valid(_ball):
		shallow_y = _shallows.track(_ball_place(), delta, reduced_motion)
	_splash_cool -= delta
	_wake_wait -= delta
	if _wake_wait > 0.0:
		return
	var dt := WAKE_EVERY - _wake_wait
	_wake_wait = WAKE_EVERY
	if resting or not is_instance_valid(_ball) or _ctx == null or _ctx.get("terrain") == null or not _ctx.terrain.has_method("material_at"):
		_last_ball = Vector3.INF
		_hush_wake()
		return
	var ball := _ball_place()
	var under: Dictionary = _ctx.terrain.material_at(ball)
	var flood: bool = under.get("material", "") == "water"
	var water := float(under["surface_y"]) if flood else shallow_y
	var velocity := Vector3.ZERO
	if _last_ball != Vector3.INF and dt > 0.0 and ball.distance_to(_last_ball) < 30.0:
		velocity = (ball - _last_ball) / dt
	_last_ball = ball
	steer_wake(ball, water, velocity, not flood and not is_nan(shallow_y))


# The ball goes into a pool that only the ground's paint knows, so nobody here watches its water.
static func enter_pool(splash: String, at: Vector3, velocity: Vector3, tint: Color) -> void:
	if not is_instance_valid(current) or current.get("resting") or WAKE_WORLDS.has(current.get("world")):
		return
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed >= SPLASH_SPEED or velocity.y <= -SPLASH_DROP:
		fire(splash, at, tint, _splash_size(speed, velocity))


static func _splash_size(speed: float, velocity: Vector3) -> float:
	return clampf(maxf(speed, -velocity.y) / WAKE_FULL, 0.6, 1.3)


func steer_wake(ball: Vector3, water: float, velocity: Vector3, surface_foam := false) -> void:
	var was := wet
	wet = WAKE_WORLDS.has(world) and not is_nan(water) and ball.y - water <= WAKE_RIDE_M
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	var speed := planar.length()
	if wet and not was and not resting and _splash_cool <= 0.0 and (speed >= SPLASH_SPEED or velocity.y <= -SPLASH_DROP):
		_splash_cool = SPLASH_COOL * (2.0 if surface_foam else 1.0)
		var splash: Dictionary = SHEET_SPLASH if surface_foam else Specs.HOOKS["ball_splash"]
		_play_row("ball_splash", splash, Vector3(ball.x, water, ball.z), Color.TRANSPARENT,
				_splash_size(speed, velocity))
	var on := wet and speed >= WAKE_SPEED and not resting
	for p in wake:
		if on:
			p.global_transform = Transform3D(Basis.IDENTITY, Vector3(ball.x, water + 0.1, ball.z))
			var back := -planar / speed
			(p.process_material as ParticleProcessMaterial).direction = (back + Vector3.UP * 0.8).normalized()
			p.amount_ratio = Grain.share(p, low, reduced_motion) * clampf(speed / WAKE_FULL, 0.3, 1.0)
		p.emitting = on and p.amount_ratio > 0.0 and not (surface_foam and p.get_meta("world_fx") == "spill_wake_foam")
	_steer_wake_sound(on, Vector3(ball.x, water, ball.z), speed)


func _steer_wake_sound(on: bool, at: Vector3, speed: float) -> void:
	if wake_sound == null:
		return
	if not on:
		_hush_wake()
		return
	var spot := wake_sound.get_parent() as Node3D
	spot.global_position = at
	WorldSound.tend(wake_sound, float(WorldSound.row(WAKE_SET)["db"]) + linear_to_db(clampf(speed / WAKE_FULL, 0.3, 1.0)))
	_wake_heard -= WAKE_EVERY
	if not wake_sound.playing:
		wake_sound.play()
		_wake_heard = 0.0
	if _wake_heard <= 0.0:
		_wake_heard = wake_sound.stream.get_length()
		WorldSound.heard(WAKE_SET, wake_sound)


func _hush_wake() -> void:
	if wake_sound != null and wake_sound.playing:
		wake_sound.stop()

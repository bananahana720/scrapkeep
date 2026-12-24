extends RefCounted

const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const Roster := preload("res://src/combat/roster.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Projectile := preload("res://src/combat/projectile.gd")

const FIGHT_RADIUS := 30.0
const LOOP_WINDOW := 10.0
const LOOP_PATH := 60.0
const LOOP_NET := 36.0
const STALL_SPREAD := 18.0
const SAMPLE_S := 0.5
const WARN := 1.2
const RADIUS := 4.5
const DAMAGE := 10.0
const KICK := 9.0
const ENEMY_DAMAGE := 25.0
const ENEMY_TOSS := 14.0
const REST := 4.0
const JITTER := 2.0
const RING_MARGIN := 10.0
const SITE_LEASH := 40.0
const BOIL_STATES := ["stage", "beacon"]

signal rumbled(at: Vector3, seconds_until: float)
signal erupted(at: Vector3, hit_ball: bool, enemies: int)
signal quelled(at: Vector3)

var boils := 0
var ball_hits := 0
var enemy_tosses := 0
var quells := 0
var deal: Callable

var _ctx
var _terrain
var _rng := RandomNumberGenerator.new()
var _samples: Array = []
var _sample_clock := 0.0
var _rest := 0.0
var _ring: Node3D = null
var _ring_age := 0.0
var _vent: Node3D = null
var _vent_core: MeshInstance3D = null
var _vent_core_mat: StandardMaterial3D = null
var _outer_mesh: ArrayMesh
var _core_mesh: ArrayMesh
var _outer_mat: StandardMaterial3D


func setup(ctx, terrain_ref = null) -> void:
	_ctx = ctx
	_terrain = terrain_ref


func strength() -> float:
	if _ctx == null or _ctx.run == null:
		return 0.0
	return ChallengeDials.by_stage_or("hazard.boil_by_stage", int(_ctx.run.stage), 0.0)


func reset(counts := false) -> void:
	_rng.seed = hash([int(_ctx.run.run_seed), int(_ctx.run.stage), "silt_boil"])
	_samples.clear()
	_sample_clock = 0.0
	_rest = REST
	if _ring != null:
		quelled.emit(_ring.center if is_instance_valid(_ring) else Vector3.ZERO)
	_drop_ring()
	if counts:
		boils = 0
		ball_hits = 0
		enemy_tosses = 0
		quells = 0


func step(delta: float, enemies: Array) -> void:
	var k := strength()
	if k <= 0.0 or not _ctx.flow.in_stage():
		if _ring != null:
			_quell()
		return
	var ball: Vector3 = _ctx.player.ball_position()
	if _exempt(ball):
		if _ring != null:
			_quell()
		_samples.clear()
		_sample_clock = 0.0
		return
	_sample_clock += delta
	if _sample_clock >= SAMPLE_S:
		_sample_clock = 0.0
		_samples.append(ball)
		while _samples.size() > int(LOOP_WINDOW / SAMPLE_S) + 1:
			_samples.pop_front()
	if _ring != null:
		if not is_instance_valid(_ring):
			_drop_ring()
			_rest = REST
			quelled.emit(Vector3.ZERO)
			return
		_ring_age += delta
		var progress := clampf(_ring_age / WARN, 0.0, 1.0)
		_ring.set_progress(progress)
		_step_vent(delta, progress)
		if _ring_age >= WARN:
			_erupt(k, enemies)
		return
	_rest -= delta
	if _rest > 0.0 or not _due() or not _stirring() or not _fighting(ball, enemies):
		return
	var at := PackPressure.predict(_ctx.player, WARN)
	_ring = Telegraph.ring(_ctx.root, _terrain, Threat.Type.INSTANT, at, RADIUS)
	_spawn_vent(_ring.center)
	_ring_age = 0.0
	boils += 1
	rumbled.emit(at, WARN)


# A park's first boil waits for its time on the stage clock; until then no ring and no rumble.
func _due() -> bool:
	return _ctx.run.stage_time >= ChallengeDials.by_stage_or("hazard.boil_from_s_by_stage", int(_ctx.run.stage), 0.0)


func _stirring() -> bool:
	if _samples.size() < int(LOOP_WINDOW / SAMPLE_S) + 1:
		return false
	if ChallengeDials.by_stage_or("hazard.boil_stall_by_stage", int(_ctx.run.stage), 0.0) > 0.0:
		return _stalled()
	return _looping()


func _stalled() -> bool:
	return stalled(_samples)


static func stalled(samples: Array) -> bool:
	if samples.size() < int(LOOP_WINDOW / SAMPLE_S) + 1:
		return false
	var centre := Vector3.ZERO
	for at in samples:
		centre += _flat(at)
	centre /= float(samples.size())
	for at in samples:
		if (_flat(at) - centre).length() > STALL_SPREAD:
			return false
	return true


func _looping() -> bool:
	var path := 0.0
	for i in range(1, _samples.size()):
		path += _flat(_samples[i] - _samples[i - 1]).length()
	return path >= LOOP_PATH and _flat(_samples[-1] - _samples[0]).length() < LOOP_NET


func _exempt(ball: Vector3) -> bool:
	return _ctx.get("calm") == true or exempt(_ctx.flow, ball)


static func exempt(flow, ball: Vector3) -> bool:
	return not flow.state_name() in BOIL_STATES or _in_warden_ring(flow, ball)


static func _in_warden_ring(flow, ball: Vector3) -> bool:
	if not flow.engaged():
		return false
	var beacon = flow.get("beacon")
	var warden = flow.get("warden")
	if beacon == null or warden == null or not is_instance_valid(warden):
		return false
	return _flat(beacon.global_position - ball).length() <= float(beacon.radius) + RING_MARGIN


func _fighting(ball: Vector3, enemies: Array) -> bool:
	var crews = null
	for enemy in enemies:
		if DamageDoor.dead(enemy):
			continue
		if set_piece(enemy) or _flat(enemy.global_position - ball).length() > FIGHT_RADIUS:
			continue
		if crews == null:
			crews = _activity_crews()
		if crews.has(enemy) and _flat(enemy.global_position - crews[enemy]).length() <= SITE_LEASH:
			continue
		return true
	return false


func _activity_crews() -> Dictionary:
	var out := {}
	var world = _ctx.root.get_node_or_null("World") if _ctx.root != null else null
	var activities = world.get("activities") if world != null else null
	if activities == null:
		return out
	for site in activities.sites:
		if not is_instance_valid(site):
			continue
		for enemy in site.pack + site.minibosses + [site.brute]:
			if enemy != null and is_instance_valid(enemy):
				out[enemy] = site.global_position
	return out


func _erupt(k: float, enemies: Array) -> void:
	var at: Vector3 = _ring.center if is_instance_valid(_ring) else Vector3.ZERO
	var hit: bool = is_instance_valid(_ring) and _ring.contains(_ctx.player.ball_position())
	if hit:
		ball_hits += 1
		if deal.is_valid():
			deal.call(DAMAGE * k, Vector3.UP * KICK)
	# The run ended in it: ring and vent stay for the picture of that, until the next run clears them.
	if hit and not _ctx.run.alive():
		erupted.emit(at, hit, 0)
		return
	var tossed := 0
	for enemy in enemies:
		if DamageDoor.dead(enemy):
			continue
		if set_piece(enemy) or not is_instance_valid(_ring):
			continue
		if not _ring.contains(enemy.global_position - Vector3.UP * float(enemy.get("half_height"))):
			continue
		tossed += 1
		if enemy.has_method("knock"):
			enemy.knock(Vector3.UP, ENEMY_TOSS)
		if enemy.has_method("take_damage"):
			enemy.set("last_damage_source", "silt_boil")
			enemy.take_damage(ENEMY_DAMAGE)
	enemy_tosses += tossed
	erupted.emit(at, hit, tossed)
	_drop_ring()
	_rest = REST + _rng.randf() * JITTER


func _quell() -> void:
	var at: Vector3 = _ring.center if is_instance_valid(_ring) else Vector3.ZERO
	_drop_ring()
	_rest = REST
	quells += 1
	quelled.emit(at)


# The ground it boils in: {at, reach}, or an empty one.
func mark() -> Dictionary:
	return {"at": _ring.center, "reach": RADIUS} if is_instance_valid(_ring) else {}


func _drop_ring() -> void:
	if is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null
	if is_instance_valid(_vent):
		_vent.queue_free()
	_vent = null
	_vent_core = null
	_vent_core_mat = null
	_ring_age = 0.0


func _spawn_vent(at: Vector3) -> void:
	if _ctx == null or _ctx.root == null:
		return
	if is_instance_valid(_vent):
		_vent.queue_free()
	_ensure_vent_assets()
	_vent = Node3D.new()
	_vent.name = "SiltBoilVent"
	_ctx.root.add_child(_vent)
	_vent.position = at + Vector3.UP * 0.04
	var outer := MeshInstance3D.new()
	outer.name = "BoilPressureRing"
	outer.mesh = _outer_mesh
	outer.material_override = _outer_mat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vent.add_child(outer)
	_vent_core_mat = Palette.solid(Palette.AMBER, Enemy.FlashGuard.spike(0.4, 0.9))
	_vent_core = MeshInstance3D.new()
	_vent_core.name = "BoilCore"
	_vent_core.mesh = _core_mesh
	_vent_core.material_override = _vent_core_mat
	_vent_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vent.add_child(_vent_core)
	_step_vent(0.0, 0.0)


func _step_vent(delta: float, progress: float) -> void:
	if not is_instance_valid(_vent_core) or _vent_core_mat == null:
		return
	var u := clampf(progress, 0.0, 1.0)
	var pulse := 0.0
	if not MotionPrefs.reduced_motion:
		var hz := Enemy.FlashGuard.rate(lerpf(1.5, 4.0, u))
		pulse = 0.5 + 0.5 * sin(u * TAU * hz)
		_vent_core.rotate_y(lerpf(0.6, 2.2, u) * delta)
	var radial := lerpf(0.86, 1.04, u) + 0.04 * pulse
	var lift := lerpf(0.55, 1.75, u) + 0.18 * pulse
	_vent_core.scale = Vector3(radial, lift, radial)
	var tint := Palette.AMBER.lerp(Palette.HAZARD, u)
	_vent_core_mat.albedo_color = tint
	_vent_core_mat.emission = tint
	_vent_core_mat.emission_energy_multiplier = Enemy.FlashGuard.spike(0.35, lerpf(0.45, 1.35, u) + 0.25 * pulse)


func _ensure_vent_assets() -> void:
	if _outer_mesh == null:
		_outer_mesh = _build_outer_mesh()
	if _core_mesh == null:
		_core_mesh = _build_core_mesh()
	if _outer_mat == null:
		_outer_mat = Palette.solid(Color("4a3a2a"))
		_outer_mat.roughness = 0.88
		_outer_mat.metallic = 0.12


static func _build_outer_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RADIUS
	Projectile.add_bevel_ring(st, Vector3(0.0, 0.05, 0.0), r * 0.84, r * 0.99, 0.14, 16, 0.025)
	Projectile.add_bevel_ring(st, Vector3(0.0, 0.03, 0.0), r * 0.52, r * 0.66, 0.09, 16, 0.02)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var tilt := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.28)
		var xf := Transform3D(tilt, Vector3(cos(a) * r * 0.82, 0.10, sin(a) * r * 0.82))
		Projectile.add_bevel_box(st, Vector3.ZERO, Vector3(0.55, 0.22, 0.95), 0.03, xf)
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_name(0, "boil_pressure_ring")
	return mesh


static func _build_core_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RADIUS
	Projectile.add_bevel_ring(st, Vector3(0.0, 0.05, 0.0), r * 0.26, r * 0.44, 0.12, 12, 0.02)
	Projectile.add_bevel_cyl(st, Vector3(0.0, 0.08, 0.0), r * 0.24, r * 0.10, 0.16, 10, 0.02)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var xf := Transform3D(Basis(Vector3.UP, a), Vector3(cos(a) * r * 0.32, 0.09, sin(a) * r * 0.32))
		Projectile.add_bevel_box(st, Vector3.ZERO, Vector3(0.28, 0.16, 0.62), 0.02, xf)
	st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_name(0, "boil_core")
	return mesh


static func set_piece(enemy) -> bool:
	var kind := String(enemy.get("kind"))
	return kind in ["warden", "vault"] or Roster.is_boss_piece(kind)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

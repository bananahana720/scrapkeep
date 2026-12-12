extends Node3D

const Palette := preload("res://src/core/palette.gd")
const Parts := preload("res://src/build/parts.gd")
const Synergies := preload("res://src/build/synergies.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const Triggers := preload("res://src/build/triggers.gd")
const ElementField := preload("res://src/build/element_field.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Grip := preload("res://src/movement/grip.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")

const MAX_SATELLITES := 5
const ORBIT_BASE_RADIUS := 3.1
const ORBIT_TIER_RADIUS_STEP := 0.55
const ORBIT_STACK_RADIUS_STEP := 0.22
const ORBIT_BASE_SPEED := 2.4
const ORBIT_TIER_SPEED_STEP := 1.15
const ORBIT_HIT_RADIUS := 0.95
const ORBIT_HIT_COOLDOWN := 0.35
const ORBIT_BASE_DAMAGE := 11.0
const ORBIT_KNOCK := 4.0
const ORBIT_HEIGHT := 0.75

const GYRO_FOUNDRY_RADIUS := 4.0
const GYRO_FOUNDRY_DAMAGE := 14.0
const ORBITAL_FURNACE_MULT := 1.45
const ORBITAL_FURNACE_SLAG_BONUS := 1.5

const MAX_SLAG_ZONES := 6
const PULSE_MAX_TARGETS := 6
const PENDING_PROC_DRAIN_PER_TICK := 8
const PENDING_PROC_COALESCE_AT := 48
const SLAG_KILL_CADENCE := 5
const SLAG_DURATION_S := 4.0
const SLAG_TICK_S := 0.40
const SLAG_TICK_DAMAGE := 7.0
const SLAG_SEGMENTS := 28

const PRISM_FAN_REACH := 11.0
const PRISM_FAN_SPAN_DEG := 54.0
const PRISM_RAY_WIDTH := 1.15
const PRISM_DAMAGE_SHARE := 0.55
const ARC_PRISM_UNPLATED_SHARE := 0.75
const ARC_PRISM_JUMP_RANGE := 8.5

const DEBT_COOLDOWN_S := 0.35
const DEBT_REACH_M := 22.0

const BASALT_CONE_REACH := 11.0
const BASALT_CONE_HALF_DEG := 24.0
const BASALT_COOLDOWN_S := 0.75

const STORM_MAX_CHARGES := 8
const STORM_DISCHARGE_RADIUS := 8.5
const STORM_BASE_DAMAGE := 10.0

const WHIPLASH_PULL_FORCE := 8.5
const WHIPLASH_PULL_CAP := 1.4

const BURDEN_PARTS := ["load_dividend", "debt_collector", "cracked_plating", "thin_pickings", "slack_coil"]
const ORBITAL_COLORS: Array[Color] = [Palette.AMBER, Palette.COPPER, Palette.BRASS]
const VISUAL_COLORS: Array[Color] = [Palette.AMBER, Palette.COPPER, Palette.BRASS, Palette.ARC, Palette.STEEL, Palette.VERDIGRIS, Palette.LEDGER]

var reduced_motion := false

var ctx
var combat

var _clock := 0.0
var _orbit_angle := 0.0
var _satellite_positions: Array[Vector3] = []
var _satellite_hit_cd := {}
var _satellite_mm: MultiMesh
var _satellite_view: MultiMeshInstance3D

var slag_zones: Array[Dictionary] = []
var _slag_mesh: ImmediateMesh
var _slag_view: MeshInstance3D
var _slag_redraw_left := 0.0

var storm_charges := 0
var _kill_counter := 0
var _shot_counter := 0
var _scrap_counter := 0
var _pickup_counter := 0

var _cooldowns := {}
var _enemy_cd := {}
var _tether_cd := {}

var proc_counts := {}
var last_proc := {}
var _local_bus := Triggers.Bus.new()
var _override_bus: Triggers.Bus = null
var _proc_rng := RandomNumberGenerator.new()
var _slag_registered := false
var _slag_owner_key_cache := ""
var _pending_procs: Array = []


static func orbit_radius_for(tier: int, stacks := 1) -> float:
	var clamped_tier := clampi(tier, SpeedTier.WALK, SpeedTier.BLAZING)
	var extra_stacks := maxi(0, mini(stacks, MAX_SATELLITES) - 1)
	return ORBIT_BASE_RADIUS + float(clamped_tier) * ORBIT_TIER_RADIUS_STEP + float(extra_stacks) * ORBIT_STACK_RADIUS_STEP


static func orbit_speed_for(tier: int) -> float:
	var clamped_tier := clampi(tier, SpeedTier.WALK, SpeedTier.BLAZING)
	return ORBIT_BASE_SPEED + float(clamped_tier) * ORBIT_TIER_SPEED_STEP


static func used_colors() -> Array[Color]:
	return VISUAL_COLORS.duplicate()


static func reset_for_tests() -> void:
	pass


static func build_rotor_drone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hull_dark := Color(0.55, 0.56, 0.58)
	var hull_mid := Color(0.84, 0.84, 0.86)
	var blade_bright := Color(1.0, 0.98, 0.92)
	var core_glow := Color(1.0, 0.96, 0.85)
	var sides := 8
	var r_outer := 0.30
	var r_cap := 0.21
	var y_top := 0.14
	var y_mid := 0.05
	var y_bot := -0.11
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var c0 := Vector3(cos(a0), 0.0, sin(a0))
		var c1 := Vector3(cos(a1), 0.0, sin(a1))
		var top_c := Vector3(0.0, y_top, 0.0)
		var bot_c := Vector3(0.0, y_bot, 0.0)
		var t0 := c0 * r_cap + Vector3(0.0, y_top, 0.0)
		var t1 := c1 * r_cap + Vector3(0.0, y_top, 0.0)
		var m0 := c0 * r_outer + Vector3(0.0, y_mid, 0.0)
		var m1 := c1 * r_outer + Vector3(0.0, y_mid, 0.0)
		var b0 := c0 * r_outer + Vector3(0.0, -y_mid, 0.0)
		var b1 := c1 * r_outer + Vector3(0.0, -y_mid, 0.0)
		var l0 := c0 * r_cap + Vector3(0.0, y_bot, 0.0)
		var l1 := c1 * r_cap + Vector3(0.0, y_bot, 0.0)
		_add_tri(st, top_c, t1, t0, core_glow)
		_add_quad(st, t0, t1, m1, m0, hull_mid)
		_add_quad(st, m0, m1, b1, b0, hull_dark)
		_add_quad(st, b0, b1, l1, l0, hull_dark)
		_add_tri(st, bot_c, l0, l1, hull_dark)
	for b in 3:
		var base_a := TAU * float(b) / 3.0
		var dir := Vector3(cos(base_a), 0.0, sin(base_a))
		var perp := Vector3(-dir.z, 0.0, dir.x)
		var r0 := dir * 0.24
		var r1 := dir * 0.62 + perp * 0.09
		var lead0 := r0 + perp * 0.10 + Vector3(0.0, 0.04, 0.0)
		var trail0 := r0 - perp * 0.08 + Vector3(0.0, -0.03, 0.0)
		var lead1 := r1 + perp * 0.06 + Vector3(0.0, 0.05, 0.0)
		var trail1 := r1 - perp * 0.05 + Vector3(0.0, -0.02, 0.0)
		var tip := dir * 0.72 + perp * 0.06 + Vector3(0.0, 0.02, 0.0)
		_add_quad(st, lead0, lead1, trail1, trail0, blade_bright)
		_add_quad(st, trail0, trail1, lead1, lead0, hull_mid)
		_add_tri(st, lead1, tip, trail1, blade_bright)
		_add_tri(st, trail1, tip, lead1, hull_mid)
	var prow_tip := Vector3(0.0, 0.02, 0.56)
	var prow_l := Vector3(-0.16, 0.02, 0.24)
	var prow_r := Vector3(0.16, 0.02, 0.24)
	var prow_t := Vector3(0.0, 0.13, 0.22)
	_add_tri(st, prow_t, prow_r, prow_tip, blade_bright)
	_add_tri(st, prow_t, prow_tip, prow_l, blade_bright)
	_add_tri(st, prow_l, prow_tip, prow_r, hull_dark)
	st.generate_normals()
	return st.commit()


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_add_tri(st, a, b, c, col)
	_add_tri(st, a, c, d, col)


func setup(ctx_ref, combat_ref) -> void:
	ctx = ctx_ref
	combat = combat_ref
	name = "OrbitalSatellites"
	_proc_rng.seed = 20261128
	_build_visuals()
	_connect_events()
	_ensure_slag_provider()


func _build_visuals() -> void:
	_satellite_mm = MultiMesh.new()
	_satellite_mm.transform_format = MultiMesh.TRANSFORM_3D
	_satellite_mm.use_colors = true
	_satellite_mm.mesh = build_rotor_drone_mesh()
	_satellite_mm.instance_count = MAX_SATELLITES
	_satellite_mm.visible_instance_count = 0
	var sat_mat := StandardMaterial3D.new()
	sat_mat.vertex_color_use_as_albedo = true
	sat_mat.vertex_color_is_srgb = true
	sat_mat.metallic = 0.55
	sat_mat.roughness = 0.34
	sat_mat.emission_enabled = true
	sat_mat.emission = Palette.AMBER
	sat_mat.emission_energy_multiplier = 0.45
	sat_mat.render_priority = 1
	_satellite_view = MultiMeshInstance3D.new()
	_satellite_view.name = "OrbitalSatelliteMesh"
	_satellite_view.multimesh = _satellite_mm
	_satellite_view.material_override = sat_mat
	_satellite_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_satellite_view.top_level = true
	add_child(_satellite_view)

	_slag_mesh = ImmediateMesh.new()
	var slag_mat := StandardMaterial3D.new()
	slag_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slag_mat.vertex_color_use_as_albedo = true
	slag_mat.vertex_color_is_srgb = true
	slag_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	slag_mat.render_priority = 1
	_slag_view = MeshInstance3D.new()
	_slag_view.name = "MoltenSlagMesh"
	_slag_view.mesh = _slag_mesh
	_slag_view.material_override = slag_mat
	_slag_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slag_view.top_level = true
	add_child(_slag_view)


func _connect_events() -> void:
	if ctx == null or ctx.events == null:
		return
	var ev = ctx.events
	if ev.has_signal("run_started"):
		ev.run_started.connect(func(_c: String): reset_attempt())
	if ev.has_signal("stage_entered"):
		ev.stage_entered.connect(func(_s: int, _r: bool): reset_attempt())
	if ev.has_signal("stage_content_cleared"):
		ev.stage_content_cleared.connect(func(_r: String): reset_attempt())
	if ev.has_signal("player_died"):
		ev.player_died.connect(reset_attempt)
	if ev.has_signal("run_ended"):
		ev.run_ended.connect(func(_won: bool): reset_attempt())
	if ev.has_signal("cogs_collected"):
		ev.cogs_collected.connect(_on_cogs_collected)
	if ev.has_signal("scrap_collected"):
		ev.scrap_collected.connect(_on_scrap_collected)
	if ev.has_signal("enemy_killed"):
		ev.enemy_killed.connect(_on_enemy_killed)
	if ev.has_signal("carved"):
		ev.carved.connect(_on_carved)
	if ev.has_signal("world_fact"):
		ev.world_fact.connect(_on_world_fact)
	if ev.has_signal("landed"):
		ev.landed.connect(_on_landed)
	if ev.has_signal("slammed"):
		ev.slammed.connect(_on_slammed)
	if ev.has_signal("player_hit"):
		ev.player_hit.connect(_on_player_hit)
	if ev.has_signal("boosted"):
		ev.boosted.connect(_on_boosted_or_dashed)
	if ev.has_signal("dashed"):
		ev.dashed.connect(_on_boosted_or_dashed)
	if ev.has_signal("jumped"):
		ev.jumped.connect(_on_jumped)
	if ev.has_signal("harpoon_bit"):
		ev.harpoon_bit.connect(_on_harpoon_bit)
	if ev.has_signal("harpoon_smashed"):
		ev.harpoon_smashed.connect(_on_harpoon_smashed)
	if ev.has_signal("enemy_struck"):
		ev.enemy_struck.connect(_on_enemy_struck)


func reset_attempt() -> void:
	_orbit_angle = 0.0
	_satellite_positions.clear()
	_satellite_hit_cd.clear()
	slag_zones.clear()
	storm_charges = 0
	_kill_counter = 0
	_shot_counter = 0
	_scrap_counter = 0
	_pickup_counter = 0
	_cooldowns.clear()
	_enemy_cd.clear()
	_tether_cd.clear()
	_local_bus.clear()
	_pending_procs.clear()
	_unregister_slag_provider()
	if _satellite_mm != null:
		_satellite_mm.visible_instance_count = 0
	if _slag_mesh != null:
		_slag_mesh.clear_surfaces()


func _field():
	var build = ctx.get("build") if ctx != null else null
	return build.get("field") if build != null else null


func _bus() -> Triggers.Bus:
	if _override_bus != null:
		return _override_bus
	var build = ctx.get("build") if ctx != null else null
	var build_bus = build.get("bus") if build != null else null
	if build_bus is Triggers.Bus:
		return build_bus
	return _local_bus


func bind_bus(bus: Triggers.Bus) -> void:
	_override_bus = bus


func run_bus_proc(part_id: String, trigger_kind: int, at: Vector3, enemy: Node3D, damage: float, body: Callable) -> bool:
	return _run_bus_proc(part_id, trigger_kind, at, enemy, damage, body)


func _slag_owner_key() -> String:
	if _slag_owner_key_cache == "":
		var field = _field()
		_slag_owner_key_cache = String(field.next_owner_key("orbital_slag")) if field != null and field.has_method("next_owner_key") else "orbital_slag"
	return _slag_owner_key_cache


func _ensure_slag_provider() -> void:
	if _slag_registered:
		return
	var field = _field()
	if field != null and field.has_method("register_dynamic_material"):
		field.register_dynamic_material("slag", _slag_owner_key(), Callable(self, "slag_material_at"))
		_slag_registered = true


func _unregister_slag_provider() -> void:
	var field = _field()
	if field != null and field.has_method("unregister_material"):
		field.unregister_material("slag", _slag_owner_key())
	_slag_registered = false


func slag_material_at(point: Vector3) -> Dictionary:
	for zone in slag_zones:
		var at: Vector3 = zone["at"]
		var r: float = float(zone["radius"])
		if Vector2(point.x - at.x, point.z - at.z).length() <= r and absf(point.y - at.y) <= ElementField.REACH:
			return {"material": "slag", "surface_y": at.y}
	return {}


func _run_bus_proc(part_id: String, trigger_kind: int, at: Vector3, enemy: Node3D, damage: float, body: Callable) -> bool:
	var b := _bus()
	if b.in_pass:
		var next_depth := b.active_depth() + 1
		var probe := Triggers.Commitment.new(trigger_kind, "orbital:" + part_id, Triggers.DISCRETE_PROC, at, enemy, damage, next_depth, part_id)
		if not b.post(probe):
			return false
		if not b.queue.is_empty() and b.queue[-1] == probe:
			b.queue.pop_back()
		b.mark_fired(part_id, trigger_kind)
		b.max_depth_seen = maxi(b.max_depth_seen, probe.depth)
		body.call(probe.base_proc)
		return true
	var ran := [false]
	var c := Triggers.Commitment.new(trigger_kind, "orbital:" + part_id, Triggers.DISCRETE_PROC, at, enemy, damage, 0, part_id)
	var resolver := func(comm: Triggers.Commitment, draw: float) -> void:
		if comm == c:
			ran[0] = true
			body.call(comm.base_proc)
			return
		var build = ctx.get("build") if ctx != null else null
		if build != null and build.has_method("resolve_commitment"):
			build.resolve_commitment(comm, draw)
	b.run_one(c, resolver, _proc_rng)
	return ran[0]


func resolve_bus_commitment(c: Triggers.Commitment, _draw: float) -> void:
	if not _in_play():
		return
	if c.kind == Triggers.Kind.ON_LAND:
		_release_storm_capacitor(c.at, c.source)
	elif c.kind == Triggers.Kind.ON_KILL and _has_part("slag_furnace"):
		_spawn_slag_zone(c.at)


func clear_telemetry() -> void:
	proc_counts.clear()
	last_proc.clear()


func proc_count(id: String) -> int:
	return int(proc_counts.get(id, 0))


func satellite_positions() -> Array[Vector3]:
	return _satellite_positions.duplicate()


func satellite_count() -> int:
	return _satellite_positions.size()


func slag_zone_count() -> int:
	return slag_zones.size()


func storm_charge_count() -> int:
	return storm_charges


func _in_play() -> bool:
	if ctx == null or ctx.player == null or ctx.run == null:
		return false
	return ctx.flow == null or ctx.flow.in_play()


func _effects():
	var build = ctx.build if ctx != null else null
	return build.get("effects") if build != null else null


func _part_copies(part_id: String) -> int:
	var fx = _effects()
	if fx != null and fx.has_method("part_copies"):
		return int(fx.part_copies(part_id))
	if ctx == null or ctx.run == null:
		return 0
	var n := 0
	for held_id in ctx.run.parts:
		if String(held_id) == part_id:
			n += 1
	return n


func _has_part(part_id: String) -> bool:
	return _part_copies(part_id) > 0


func _has_micro(part_id: String) -> bool:
	if ctx == null or ctx.run == null:
		return false
	var fx = _effects()
	if fx != null and fx.has_method("has_micro_mutation_for"):
		return fx.has_micro_mutation_for(part_id, ctx.run.parts)
	return Parts.has_micro_mutation(ctx.run.parts, part_id)


func _evolution_live(part_id: String) -> bool:
	if ctx == null or ctx.run == null:
		return false
	var fx = _effects()
	if fx != null and fx.has_method("evolved_live_for"):
		return fx.evolved_live_for(part_id, ctx.run.parts)
	return Synergies.evolved_live(part_id, ctx.run.parts)


func _speed_tier() -> int:
	if ctx != null and ctx.player != null:
		if ctx.player.has_method("planar_velocity") and ctx.player.tuning != null:
			var vel: Vector3 = ctx.player.planar_velocity()
			var cruise: float = float(ctx.player.tuning.f("cruise"))
			if cruise > 0.0:
				return SpeedTier.of(vel.length(), cruise)
		if ctx.player.has_method("speed_tier"):
			return int(ctx.player.speed_tier())
	return SpeedTier.WALK


func _burden_count() -> int:
	if ctx == null or ctx.run == null:
		return 0
	var fx = _effects()
	if fx != null and fx.has_method("burden_count_for"):
		return fx.burden_count_for(ctx.run.parts)
	var count := 0
	for held_id in ctx.run.parts:
		if String(held_id) in BURDEN_PARTS:
			count += 1
	return count


func w50_synergy_context(extra := {}) -> Dictionary:
	var c: Dictionary = combat.synergy_context(extra) if combat != null and combat.has_method("synergy_context") else extra.duplicate()
	if not c.has("has_husk"):
		var husks = combat.get("ally_husks") if combat != null else null
		c["has_husk"] = husks != null and husks.has_method("active_count") and int(husks.active_count()) > 0
	return c


func has_w50_cross_synergy(id: String, extra := {}) -> bool:
	if ctx == null or ctx.run == null:
		return false
	var context: Dictionary = {} if (extra.is_empty() and not Synergies.pair_uses_context(id)) else w50_synergy_context(extra)
	var fx = _effects()
	if fx != null and fx.has_method("has_cross_synergy_for"):
		return fx.has_cross_synergy_for(id, ctx.run.parts, context)
	return Synergies.cross_system_awake(id, ctx.run.parts, Callable(self, "_part_info"), context)


func active_w50_cross_synergies(extra := {}) -> Array:
	if ctx == null or ctx.run == null:
		return []
	var context := w50_synergy_context(extra)
	var out: Array = []
	for id in Synergies.CROSS_SYSTEM_W50:
		if Synergies.cross_system_awake(id, ctx.run.parts, Callable(self, "_part_info"), context):
			out.append(id)
	return out


static func _part_info(part_id: String) -> Dictionary:
	var d: Resource = Parts.def(part_id)
	if d == null:
		return {}
	return {"tags": d.tags, "bits": d.bits}


func _weapon_damage_scale() -> float:
	if ctx != null and ctx.tuning != null:
		return maxf(0.5, float(ctx.tuning.mod("weapon_damage")))
	return 1.0


func _cd_ready(key: String, duration: float) -> bool:
	if float(_cooldowns.get(key, -INF)) > _clock:
		return false
	_cooldowns[key] = _clock + duration
	return true


func _note_proc(id: String, detail := {}) -> void:
	proc_counts[id] = int(proc_counts.get(id, 0)) + 1
	var entry := detail.duplicate()
	entry["id"] = id
	entry["source"] = "item_proc"
	entry["clock"] = _clock
	last_proc = entry


func _deal_proc(enemy: Node3D, damage: float, dir: Vector3, knock: float) -> void:
	if combat == null or not is_instance_valid(enemy):
		return
	var eb := enemy as EnemyBase
	if eb != null:
		if eb.is_dead():
			return
	elif enemy.has_method("is_dead") and enemy.is_dead():
		return
	var push := dir if dir.length_squared() > 0.0001 else Vector3.FORWARD
	combat.deal_proc_hit(enemy, combat.SYNERGY, maxf(1.0, damage), push.normalized(), knock, "", "item_proc", "proc")


func pending_proc_count() -> int:
	return _pending_procs.size()


func horde_active() -> bool:
	return _horde_spatial_hash() != null


func _enqueue_pending_proc(enemy: Node3D, damage: float, knock: float, origin: Vector3, color: Color) -> void:
	if not is_instance_valid(enemy):
		return
	if _pending_procs.size() >= PENDING_PROC_COALESCE_AT:
		var eid := enemy.get_instance_id()
		for entry in _pending_procs:
			var prev := entry[0] as Node3D
			if is_instance_valid(prev) and prev.get_instance_id() == eid:
				entry[1] = float(entry[1]) + damage
				entry[3] = maxf(float(entry[3]), knock)
				entry[4] = origin
				entry[5] = color
				return
	_pending_procs.append([enemy, damage, Vector3.ZERO, knock, origin, color])


func _drain_pending_procs(limit := PENDING_PROC_DRAIN_PER_TICK) -> void:
	var n := _pending_procs.size()
	var idx := 0
	var drained := 0
	while idx < n and drained < limit:
		var job: Array = _pending_procs[idx]
		idx += 1
		if not is_instance_valid(job[0]):
			continue
		var enemy := job[0] as Node3D
		if enemy == null:
			continue
		var eb := enemy as EnemyBase
		if eb != null:
			if eb.is_dead():
				continue
		elif enemy.has_method("is_dead") and enemy.is_dead():
			continue
		drained += 1
		var origin := job[4] as Vector3
		var color := job[5] as Color
		_fx_arc(origin, enemy.global_position + Vector3.UP * 0.5, color)
		_deal_proc(enemy, float(job[1]), enemy.global_position - origin, float(job[3]))
	if idx >= n:
		_pending_procs.clear()
	else:
		_pending_procs = _pending_procs.slice(idx)


func _live_enemies(override: Array = []) -> Array:
	var raw: Array = override if not override.is_empty() else (get_tree().get_nodes_in_group("enemy") if get_tree() != null else [])
	var out: Array = []
	for enemy in raw:
		if not is_instance_valid(enemy):
			continue
		var eb := enemy as EnemyBase
		if eb != null:
			if eb.is_dead():
				continue
		elif enemy.has_method("is_dead") and enemy.is_dead():
			continue
		out.append(enemy)
	return out


func _horde_spatial_hash():
	if combat != null and combat.get("spatial_hash") != null and combat.spatial_hash.size() > combat.HORDE_NEAR_CAP:
		return combat.spatial_hash
	return null


func _enemies_in_radius(at: Vector3, radius: float, pad := 2.5, exclude: Object = null) -> Array:
	var sh = _horde_spatial_hash()
	if sh != null:
		return sh.query_radius(at, radius, pad, exclude)
	return _live_enemies()


func _pulse_targets(at: Vector3, radius: float, max_count: int, exclude: Object = null) -> Array:
	var candidates := _enemies_in_radius(at, radius, 0.5, exclude)
	var r2 := radius * radius
	if _horde_spatial_hash() == null:
		var out: Array = []
		for enemy in candidates:
			if not is_instance_valid(enemy) or enemy == exclude:
				continue
			if (enemy as Node3D).global_position.distance_squared_to(at) <= r2:
				out.append(enemy)
		return out
	var near: Array = []
	var near_d2: PackedFloat32Array = PackedFloat32Array()
	for enemy in candidates:
		if not is_instance_valid(enemy) or enemy == exclude:
			continue
		var eb := enemy as EnemyBase
		if eb != null:
			if eb.is_dead():
				continue
		elif enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var d2: float = (enemy as Node3D).global_position.distance_squared_to(at)
		if d2 > r2:
			continue
		if near.size() < max_count:
			var ins := near.size()
			while ins > 0 and near_d2[ins - 1] > d2:
				ins -= 1
			near.insert(ins, enemy)
			near_d2.insert(ins, d2)
		elif d2 < near_d2[max_count - 1]:
			var ins := max_count - 1
			while ins > 0 and near_d2[ins - 1] > d2:
				ins -= 1
			near.insert(ins, enemy)
			near_d2.insert(ins, d2)
			near.resize(max_count)
			near_d2.resize(max_count)
	return near


func _nearest_enemy(at: Vector3, reach: float, exclude_ids: Array = []) -> Node3D:
	var best: Node3D = null
	var best_d := reach
	var candidates := _enemies_in_radius(at, reach, 0.5)
	for enemy in candidates:
		if enemy.get_instance_id() in exclude_ids:
			continue
		var d := at.distance_to((enemy as Node3D).global_position)
		if d <= best_d:
			best_d = d
			best = enemy
	return best


func _fx_ring(at: Vector3, radius: float, color: Color) -> void:
	if combat != null and combat.effects != null:
		combat.effects.ring(at, radius, color)


func _fx_arc(from: Vector3, to: Vector3, color: Color) -> void:
	if combat != null and combat.effects != null:
		combat.effects.arc(from, to, color)


func _fx_beam(from: Vector3, to: Vector3, color: Color, life := 0.22) -> void:
	if combat != null and combat.effects != null:
		combat.effects.beam(from, to, color, life)


func _fx_shockwave(at: Vector3, radius: float, color: Color) -> void:
	if combat != null and combat.effects != null:
		combat.effects.shockwave(at, radius, color)


func step_pending_procs() -> void:
	if not _in_play():
		_pending_procs.clear()
		return
	if not _pending_procs.is_empty():
		var lim := 8 if _pending_procs.size() > 6 else 4
		_drain_pending_procs(lim)


func step(delta: float, enemies: Array) -> void:
	_clock += delta
	if not _in_play():
		_pending_procs.clear()
		if _satellite_mm != null:
			_satellite_mm.visible_instance_count = 0
		return
	var sh = _horde_spatial_hash()
	if not _pending_procs.is_empty():
		var lim := 8 if (_pending_procs.size() > 12 or sh == null) else 2
		_drain_pending_procs(lim)
	var live: Array = enemies if sh != null else _live_enemies(enemies)
	_step_orbitals(delta, live)
	_step_slag_zones(delta, live)
	_step_ghost_conductor(live)


func _step_orbitals(delta: float, enemies: Array) -> void:
	var fx = _effects()
	var count := int(fx.orbital_count()) if fx != null and fx.has_method("orbital_count") else mini(MAX_SATELLITES, _part_copies("orbital_flywheel"))
	if count <= 0:
		_satellite_positions.clear()
		if _satellite_mm != null:
			_satellite_mm.visible_instance_count = 0
		return
	var tier := _speed_tier()
	var radius := orbit_radius_for(tier, count)
	var speed := orbit_speed_for(tier)
	_orbit_angle = wrapf(_orbit_angle + speed * delta, 0.0, TAU)
	var centre: Vector3 = ctx.player.ball_position()
	var furnace := has_w50_cross_synergy("orbital_furnace")
	var furnace_row := Synergies.cross_system_row_read("orbital_furnace") if furnace else {}
	var gyro := _evolution_live("gyro_foundry")
	var dmg := ORBIT_BASE_DAMAGE * _weapon_damage_scale() * (1.0 + 0.20 * float(tier))
	if furnace:
		dmg *= float(furnace_row.get("bonus_damage_mult", ORBITAL_FURNACE_MULT))
	_satellite_positions.clear()
	if _satellite_mm != null:
		_satellite_mm.visible_instance_count = count
	var sh_orb = _horde_spatial_hash()
	var orb_pool: Array = sh_orb.query_radius(centre, radius + ORBIT_HIT_RADIUS + 2.5, 0.5) if sh_orb != null else enemies
	var orb_hits := 0
	for i in count:
		var a := _orbit_angle + TAU * float(i) / float(count)
		var pos := centre + Vector3(cos(a) * radius, ORBIT_HEIGHT, sin(a) * radius)
		_satellite_positions.append(pos)
		if _satellite_mm != null:
			var bank := 0.0 if reduced_motion else (0.16 + 0.13 * float(tier))
			var pitch := 0.0 if reduced_motion else (0.06 + 0.04 * float(tier))
			var rotor_spin := 0.0 if reduced_motion else (_clock * (3.5 + 2.5 * float(tier)) + float(i) * 1.1)
			var rot := Basis(Vector3.UP, -a) * Basis(Vector3.FORWARD, bank) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, rotor_spin * 0.25)
			var flare_scale := 1.0 + 0.07 * float(tier)
			_satellite_mm.set_instance_transform(i, Transform3D(rot.scaled(Vector3.ONE * flare_scale), pos))
			var base_col: Color = Palette.COPPER if furnace else ORBITAL_COLORS[i % ORBITAL_COLORS.size()]
			var col := base_col.lerp(Palette.AMBER, clampf(0.14 * float(tier), 0.0, 0.45))
			_satellite_mm.set_instance_color(i, col)
		if sh_orb != null and orb_hits >= 1:
			continue
		for enemy in orb_pool:
			if sh_orb != null and orb_hits >= 1:
				break
			var e := enemy as Node3D
			if not is_instance_valid(e):
				continue
			var epos := e.global_position
			var dx := epos.x - pos.x
			var dz := epos.z - pos.z
			var d2 := dx * dx + dz * dz
			if d2 > 25.0:
				continue
			var eid := e.get_instance_id()
			if float(_satellite_hit_cd.get(eid, -INF)) > _clock:
				continue
			var r_val = e.get("radius")
			var hull := float(r_val) if r_val != null else 0.9
			var reach := ORBIT_HIT_RADIUS + hull
			if d2 > reach * reach:
				continue
			_satellite_hit_cd[eid] = _clock + ORBIT_HIT_COOLDOWN
			orb_hits += 1
			var tangent := Vector3(-sin(a), 0.0, cos(a))
			_run_bus_proc("orbital_flywheel", Triggers.Kind.ON_HIT, pos, e, dmg, func(proc_scale: float) -> void:
				var scaled_dmg := dmg * proc_scale
				_deal_proc(e, scaled_dmg, tangent, ORBIT_KNOCK)
				_note_proc("orbital_flywheel", {"tier": tier, "count": count, "radius": radius, "damage": scaled_dmg})
				if furnace:
					if combat != null and combat.has_method("apply_heat"):
						combat.apply_heat(e, pos)
					var field = _field()
					if field != null and field.has_method("touch"):
						field.touch(e, "heat")
					_fx_ring(pos, 1.8, Palette.COPPER)
					_note_proc("orbital_furnace", {"damage": scaled_dmg, "tier": tier})
				if gyro:
					_trigger_gyro_foundry(pos, e, enemies)
			)


func _trigger_gyro_foundry(at: Vector3, primary: Node3D, enemies: Array) -> void:
	_fx_shockwave(at, GYRO_FOUNDRY_RADIUS, Palette.AMBER)
	var quake_dmg := GYRO_FOUNDRY_DAMAGE * _weapon_damage_scale()
	var hits := 0
	var sh_gyro = _horde_spatial_hash()
	var candidates: Array = sh_gyro.query_radius(at, GYRO_FOUNDRY_RADIUS, 0.5, primary) if sh_gyro != null else enemies
	for enemy in candidates:
		if sh_gyro != null and hits >= 3:
			break
		var e := enemy as Node3D
		if e == primary or (e.has_method("is_dead") and e.is_dead()):
			continue
		if e.global_position.distance_to(at) <= GYRO_FOUNDRY_RADIUS:
			if sh_gyro != null:
				_enqueue_pending_proc(e, quake_dmg, 5.5, at, Palette.AMBER)
			else:
				_deal_proc(e, quake_dmg, e.global_position - at, 5.5)
			hits += 1
	if ctx != null and ctx.has_method("break_props"):
		ctx.break_props(at, GYRO_FOUNDRY_RADIUS, "gyro_foundry")
	_note_proc("gyro_foundry", {"at": at, "radius": GYRO_FOUNDRY_RADIUS, "hits": hits})


func _spawn_slag_zone(at: Vector3) -> void:
	_run_bus_proc("slag_furnace", Triggers.Kind.ON_KILL, at, null, SLAG_TICK_DAMAGE, func(_proc_scale: float) -> void:
		var fx = _effects()
		var furnace := has_w50_cross_synergy("orbital_furnace")
		var furnace_row := Synergies.cross_system_row_read("orbital_furnace") if furnace else {}
		var extra := float(furnace_row.get("slag_radius_bonus", ORBITAL_FURNACE_SLAG_BONUS)) if furnace else 0.0
		var radius := float(fx.slag_radius(extra)) if fx != null and fx.has_method("slag_radius") else (3.5 + extra)
		if radius <= 0.0:
			radius = 3.5 + extra
		if slag_zones.size() >= MAX_SLAG_ZONES:
			slag_zones.pop_front()
		slag_zones.append({
			"at": Vector3(at.x, at.y + 0.08, at.z),
			"radius": radius,
			"left": SLAG_DURATION_S,
			"tick": 0.0,
			"tag": "heat",
		})
		_ensure_slag_provider()
		var field = _field()
		if field != null and field.has_method("apply"):
			field.apply("heat", at, "slag_furnace")
		_fx_ring(at, radius, Palette.COPPER)
		_note_proc("slag_furnace", {"at": at, "radius": radius, "furnace": furnace})
		if horde_active() and slag_zones.size() > 1:
			_slag_redraw_left = 0.0
		else:
			_redraw_slag_zones()
	)


func _step_slag_zones(delta: float, enemies: Array) -> void:
	if slag_zones.is_empty():
		return
	var kept: Array[Dictionary] = []
	var tick_dmg := SLAG_TICK_DAMAGE * _weapon_damage_scale()
	for zone in slag_zones:
		zone["left"] = float(zone["left"]) - delta
		if float(zone["left"]) <= 0.0:
			continue
		zone["tick"] = float(zone["tick"]) - delta
		if float(zone["tick"]) <= 0.0:
			zone["tick"] = SLAG_TICK_S
			var centre: Vector3 = zone["at"]
			var radius: float = float(zone["radius"])
			var sh_zone = _horde_spatial_hash()
			var zone_candidates: Array = sh_zone.query_radius(centre, radius, 0.5) if sh_zone != null else enemies
			var zone_hits := 0
			for enemy in zone_candidates:
				var e := enemy as Node3D
				var flat := e.global_position - centre
				flat.y = 0.0
				if flat.length() <= radius:
					if sh_zone != null:
						if zone_hits < 4:
							_enqueue_pending_proc(e, tick_dmg, 1.5, centre + Vector3.UP * 0.2, Palette.COPPER)
							zone_hits += 1
					else:
						_deal_proc(e, tick_dmg, flat, 1.5)
					if combat != null and combat.has_method("apply_heat"):
						combat.apply_heat(e, e.global_position)
					var field = _field()
					if field != null and field.has_method("touch"):
						field.touch(e, "heat")
		kept.append(zone)
	var before_n := slag_zones.size()
	slag_zones = kept
	_slag_redraw_left -= delta
	if kept.size() != before_n or _slag_redraw_left <= 0.0:
		_slag_redraw_left = 0.12 if _horde_spatial_hash() != null else 0.05
		_redraw_slag_zones()


func _redraw_slag_zones() -> void:
	if _slag_mesh == null:
		return
	_slag_mesh.clear_surfaces()
	if slag_zones.is_empty():
		return
	_slag_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for zone in slag_zones:
		var at: Vector3 = zone["at"]
		var radius: float = float(zone["radius"])
		var alpha := clampf(float(zone["left"]) / SLAG_DURATION_S, 0.28, 0.86)
		var crust := Color(Palette.CHARCOAL.lerp(Palette.RUST, 0.45), alpha * 0.85)
		var molten := Color(Palette.COPPER, alpha * 0.92)
		var core := Color(Palette.AMBER, alpha)
		var mid_r := radius * 0.78
		var inner_r := radius * 0.44
		for i in SLAG_SEGMENTS:
			var a0 := TAU * float(i) / float(SLAG_SEGMENTS)
			var a1 := TAU * float(i + 1) / float(SLAG_SEGMENTS)
			var d0 := Vector3(cos(a0), 0.0, sin(a0))
			var d1 := Vector3(cos(a1), 0.0, sin(a1))
			_slag_mesh.surface_set_color(core)
			_slag_mesh.surface_add_vertex(at + Vector3(0.0, 0.03, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d0 * inner_r + Vector3(0.0, 0.025, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d1 * inner_r + Vector3(0.0, 0.025, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d0 * inner_r + Vector3(0.0, 0.025, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d0 * mid_r + Vector3(0.0, 0.015, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d1 * mid_r + Vector3(0.0, 0.015, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d0 * inner_r + Vector3(0.0, 0.025, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d1 * mid_r + Vector3(0.0, 0.015, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d1 * inner_r + Vector3(0.0, 0.025, 0.0))
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d0 * mid_r + Vector3(0.0, 0.015, 0.0))
			_slag_mesh.surface_set_color(crust)
			_slag_mesh.surface_add_vertex(at + d0 * radius)
			_slag_mesh.surface_set_color(crust)
			_slag_mesh.surface_add_vertex(at + d1 * radius)
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d0 * mid_r + Vector3(0.0, 0.015, 0.0))
			_slag_mesh.surface_set_color(crust)
			_slag_mesh.surface_add_vertex(at + d1 * radius)
			_slag_mesh.surface_set_color(molten)
			_slag_mesh.surface_add_vertex(at + d1 * mid_r + Vector3(0.0, 0.015, 0.0))
	_slag_mesh.surface_end()


func _step_ghost_conductor(enemies: Array) -> void:
	var husks_mgr = combat.get("ally_husks") if combat != null else null
	if husks_mgr == null:
		return
	var husk_list: Array = husks_mgr.get("husks") if husks_mgr.get("husks") is Array else []
	if husk_list.is_empty():
		return
	if not has_w50_cross_synergy("ghost_conductor", {"has_husk": true}):
		return
	var row := Synergies.cross_system_row_read("ghost_conductor")
	var width := float(row.get("link_width_m", 1.8))
	var cd := float(row.get("tick_cooldown_s", 0.50))
	var max_links := int(row.get("max_links", 4))
	var dmg := float(row.get("damage_base", 18.0)) * _weapon_damage_scale()
	var ball: Vector3 = ctx.player.ball_position()
	var linked := 0
	for husk in husk_list:
		if linked >= max_links:
			break
		if not is_instance_valid(husk):
			continue
		linked += 1
		var hpos: Vector3 = (husk as Node3D).global_position
		var sh_line = _horde_spatial_hash()
		var line_candidates: Array = sh_line.query_segment(ball, hpos, width * 0.5, 2.5) if sh_line != null else enemies
		for enemy in line_candidates:
			var e := enemy as Node3D
			var eid := e.get_instance_id()
			if float(_tether_cd.get(eid, -INF)) > _clock:
				continue
			var hull := float(e.get("radius")) if e.get("radius") != null else 0.9
			if combat.in_line(ball, hpos, width, e.global_position, hull):
				_tether_cd[eid] = _clock + cd
				_fx_arc(ball + Vector3.UP * 0.5, hpos + Vector3.UP * 0.5, Palette.AMBER)
				_deal_proc(e, dmg, hpos - ball, 3.0)
				_note_proc("ghost_conductor", {"damage": dmg, "links": linked})


func stamp_bolt(record: Dictionary, p: Resource) -> void:
	if String(record.get("source", "")) != "weapon":
		return
	var fx = _effects()
	if _has_part("boomerang_spool"):
		var bstats: Dictionary = fx.boomerang_stats() if fx != null and fx.has_method("boomerang_stats") else {"pause_s": 0.15, "damage_mult": 1.15, "width_mult": 1.25}
		record["boomerang"] = true
		record["boomerang_pause_s"] = float(bstats.get("pause_s", 0.15))
		record["boomerang_damage_mult"] = float(bstats.get("damage_mult", 1.15))
		record["boomerang_width_mult"] = float(bstats.get("width_mult", 1.25))
		if _evolution_live("whiplash_spool"):
			record["whiplash_pull"] = true
	if has_w50_cross_synergy("railgun_ricochet"):
		var bits := int(record.get("bits", 0))
		var has_bounce := ShotBits.has(bits, ShotBits.bit("bounce")) or int(record.get("extra_bounces", 0)) > 0
		var has_pierce := int(record.get("pierce", 0)) > 0 or ShotBits.has(bits, ShotBits.bit("pierce")) or (p != null and int(p.get("pierce")) > 0)
		if has_bounce or has_pierce:
			var rrow := Synergies.cross_system_row_read("railgun_ricochet")
			record["railgun_ricochet"] = true
			record["railgun_speed_mult"] = float(rrow.get("speed_mult", 1.40))
			record["railgun_damage_mult"] = float(rrow.get("damage_mult", 1.35))
			record["railgun_max_stacks"] = int(rrow.get("max_stacks", 2))
			if not has_bounce:
				record["extra_bounces"] = maxi(int(record.get("extra_bounces", 0)), 1)
	if _has_micro("gatling_heart"):
		var grow := Parts.micro_mutation_read("gatling_heart")
		var every := maxi(1, int(grow.get("every_shots", 12)))
		_shot_counter += 1
		if _shot_counter % every == 0:
			_fire_gatling_vent(record, grow)


func _fire_gatling_vent(record: Dictionary, grow: Dictionary) -> void:
	var origin: Vector3 = Vector3(record.get("origin", ctx.player.ball_position()))
	var dir: Vector3 = Vector3(record.get("dir", Vector3.FORWARD)).normalized()
	var dmg := float(grow.get("damage_base", 18.0)) * _weapon_damage_scale()
	var reach := float(grow.get("radius_m", 5.5))
	var knock := float(grow.get("knock", 6.0))
	_fx_beam(origin, origin + dir * reach, Palette.BRASS, 0.16)
	var hits := 0
	for enemy in _enemies_in_radius(origin, reach, 0.5):
		var e := enemy as Node3D
		var to_e := e.global_position - origin
		var dist := to_e.length()
		if dist <= reach and (dist < 0.1 or to_e.normalized().dot(dir) >= 0.5):
			_deal_proc(e, dmg, dir, knock)
			hits += 1
	_note_proc("gatling_heart", {"shots": _shot_counter, "hits": hits, "damage": dmg, "radius": reach})


func on_bolt_hit(bolt: Dictionary, enemy: Node3D, point: Vector3, _part := "") -> void:
	if not _in_play() or not is_instance_valid(enemy):
		return
	var src := String(bolt.get("source", ""))
	if bool(bolt.get("boomerang_returned", false)):
		_note_proc("boomerang_return_hit", {"damage": float(bolt.get("damage", 0.0))})
		if bool(bolt.get("whiplash_pull", false)) and not (enemy.has_method("is_dead") and enemy.is_dead()):
			_apply_whiplash_pull(enemy)
		return
	if src != "weapon":
		return
	if _has_part("prism_splitter"):
		_maybe_prism_refract(bolt, enemy, point)
	if _has_micro("horizon_optic"):
		_maybe_horizon_ping(bolt, enemy, point)
	if _has_part("storm_capacitor"):
		_maybe_charge_storm()
	if has_w50_cross_synergy("overclocked_circuit"):
		_maybe_overclocked_circuit(point, enemy)


func _apply_whiplash_pull(enemy: Node3D) -> void:
	var body_heft := Grip.heft_of(enemy)
	var pilot_heft := float(combat.heft()) if combat != null and combat.has_method("heft") else 1.0
	if body_heft > pilot_heft:
		return
	var to_ball: Vector3 = ctx.player.ball_position() - enemy.global_position
	to_ball.y = 0.0
	if to_ball.length_squared() < 0.01:
		return
	var force := WHIPLASH_PULL_FORCE * minf(pilot_heft / maxf(body_heft, 0.01), WHIPLASH_PULL_CAP)
	if enemy.has_method("knock"):
		enemy.knock(to_ball.normalized(), force)
	_fx_arc(enemy.global_position + Vector3.UP * 0.5, ctx.player.ball_position() + Vector3.UP * 0.5, Palette.LEDGER)
	_note_proc("whiplash_spool", {"force": force, "heft": body_heft})


func _is_plated_target(enemy: Node3D) -> bool:
	if combat != null and combat.has_method("plating_of") and float(combat.plating_of(enemy)) > 0.0:
		return true
	var p = enemy.get("plating")
	return p != null and float(p) > 0.0


func _maybe_prism_refract(bolt: Dictionary, enemy: Node3D, point: Vector3) -> void:
	var plated := _is_plated_target(enemy)
	var evolved := _evolution_live("arc_prism")
	if not plated and not evolved:
		return
	var fx = _effects()
	var rays := int(fx.prism_rays()) if fx != null and fx.has_method("prism_rays") else clampi(2 + _part_copies("prism_splitter"), 3, 5)
	if rays < 3:
		rays = 3
	var base_dir := Vector3(bolt.get("dir", Vector3.FORWARD))
	base_dir.y = 0.0
	base_dir = base_dir.normalized() if base_dir.length_squared() > 0.0001 else Vector3.FORWARD
	var dmg := float(bolt.get("damage", 10.0)) * PRISM_DAMAGE_SHARE * (1.0 if plated else ARC_PRISM_UNPLATED_SHARE)
	var struck_id := enemy.get_instance_id()
	var hit_ids := [struck_id]
	var enemies := _enemies_in_radius(point, PRISM_FAN_REACH, 2.5)
	var span := deg_to_rad(PRISM_FAN_SPAN_DEG)
	var total_hits := 0
	for i in rays:
		var frac := (float(i) / float(maxi(1, rays - 1))) * 2.0 - 1.0
		var rdir := base_dir.rotated(Vector3.UP, frac * span * 0.5).normalized()
		var tip := point + rdir * PRISM_FAN_REACH
		_fx_beam(point, tip, Palette.AMBER if i % 2 == 0 else Palette.COPPER, 0.22)
		for cand in enemies:
			var ce := cand as Node3D
			var cid := ce.get_instance_id()
			if cid in hit_ids:
				continue
			var hull := float(ce.get("radius")) if ce.get("radius") != null else 0.9
			if combat.in_line(point, tip, PRISM_RAY_WIDTH, ce.global_position, hull):
				hit_ids.append(cid)
				_deal_proc(ce, dmg, rdir, 3.0)
				total_hits += 1
				if evolved:
					var jump := _nearest_enemy(ce.global_position, ARC_PRISM_JUMP_RANGE, hit_ids)
					if jump != null:
						hit_ids.append(jump.get_instance_id())
						_fx_arc(ce.global_position + Vector3.UP * 0.5, jump.global_position + Vector3.UP * 0.5, Palette.ARC)
						_deal_proc(jump, dmg * 0.65, jump.global_position - ce.global_position, 2.0)
						_note_proc("arc_prism", {"rays": rays, "plated": plated, "jump_damage": dmg * 0.65})
	_note_proc("prism_splitter", {"rays": rays, "hits": total_hits, "plated": plated, "evolved": evolved})


func _maybe_horizon_ping(bolt: Dictionary, enemy: Node3D, point: Vector3) -> void:
	var hrow := Parts.micro_mutation_read("horizon_optic")
	var min_range := float(hrow.get("min_range_m", 22.0))
	var origin: Vector3 = Vector3(bolt.get("fired_from", bolt.get("origin", point)))
	var dist := maxf(origin.distance_to(point), float(bolt.get("travelled", 0.0)))
	if dist < min_range:
		return
	var eid := enemy.get_instance_id()
	var key := "horizon_" + str(eid)
	if float(_enemy_cd.get(key, -INF)) > _clock:
		return
	_enemy_cd[key] = _clock + float(hrow.get("cooldown_s", 0.60))
	var bonus := float(bolt.get("damage", 10.0)) * float(hrow.get("bonus_share", 0.20))
	_fx_beam(origin, point, Palette.ARC, 0.16)
	_deal_proc(enemy, bonus, Vector3(bolt.get("dir", Vector3.FORWARD)), 2.5)
	_note_proc("horizon_optic", {"dist": dist, "damage": bonus})


func _maybe_charge_storm() -> void:
	var airborne := ctx.player.state != null and not bool(ctx.player.state.grounded)
	var gliding := ctx.player.kit != null and bool(ctx.player.kit.gliding)
	if not airborne and not gliding:
		return
	storm_charges = mini(STORM_MAX_CHARGES, storm_charges + 1)
	_note_proc("storm_capacitor_charge", {"charges": storm_charges, "gliding": gliding})


func _maybe_overclocked_circuit(at: Vector3, primary: Node3D) -> void:
	var row := Synergies.cross_system_row_read("overclocked_circuit")
	var tier := _speed_tier()
	if tier < int(row.get("min_tier", SpeedTier.FAST)):
		return
	if not _cd_ready("overclocked_circuit", float(row.get("cooldown_s", 0.45))):
		return
	var radius := float(row.get("radius_m", 9.0))
	var dmg := float(row.get("damage_base", 20.0)) * _weapon_damage_scale()
	_fx_ring(at, radius, Palette.ARC)
	var hits := 0
	var horde := _horde_spatial_hash() != null
	for enemy in _pulse_targets(at, radius, PULSE_MAX_TARGETS, primary):
		var e := enemy as Node3D
		if horde and hits >= 1:
			_enqueue_pending_proc(e, dmg, 3.0, at + Vector3.UP * 0.5, Palette.ARC)
		else:
			_fx_arc(at + Vector3.UP * 0.5, e.global_position + Vector3.UP * 0.5, Palette.ARC)
			_deal_proc(e, dmg, e.global_position - at, 3.0)
		hits += 1
	_note_proc("overclocked_circuit", {"tier": tier, "radius": radius, "hits": hits, "damage": dmg})


func on_bolt_bounce(bolt: Dictionary, at: Vector3) -> void:
	if bool(bolt.get("railgun_boosted_last", false)):
		var dir := Vector3(bolt.get("dir", Vector3.FORWARD)).normalized()
		_fx_beam(at, at + dir * 5.0, Palette.LEDGER, 0.20)
		_note_proc("railgun_ricochet", {
			"boosts": int(bolt.get("railgun_boosts", 0)),
			"speed": float(bolt.get("speed", 0.0)),
			"damage": float(bolt.get("damage", 0.0)),
		})


func strike_mult(_enemy: Node3D, _kind: String, cls: String) -> float:
	if cls == "item_proc" or ctx == null or ctx.run == null:
		return 1.0
	var mult := 1.0
	if _has_part("patch_tether"):
		var held_consumable: bool = ctx.run.has_method("has_consumable") and bool(ctx.run.has_consumable())
		var fx = _effects()
		var bonus := float(fx.pocket_aura_bonus(held_consumable)) if fx != null and fx.has_method("pocket_aura_bonus") else (0.18 if held_consumable else 0.0)
		if bonus > 0.0:
			mult *= 1.0 + bonus
	if has_w50_cross_synergy("heavy_dividend"):
		var row := Synergies.cross_system_row_read("heavy_dividend")
		var per := float(row.get("per_burden", 0.12))
		var cap := float(row.get("cap_bonus", 0.60))
		var burdens := maxi(1, _burden_count())
		mult *= 1.0 + minf(cap, float(burdens) * per)
	return mult


func _on_cogs_collected(amount: int, _total: int) -> void:
	if amount <= 0 or not _in_play():
		return
	if _has_part("debt_collector") and _cd_ready("debt_collector", DEBT_COOLDOWN_S):
		var ball: Vector3 = ctx.player.ball_position()
		var target := _nearest_enemy(ball, DEBT_REACH_M)
		if target != null:
			var fx = _effects()
			var dmg := float(fx.coin_shot_damage()) if fx != null and fx.has_method("coin_shot_damage") else 14.0
			dmg *= _weapon_damage_scale()
			if _horde_spatial_hash() != null:
				_enqueue_pending_proc(target, dmg, 3.5, ball + Vector3.UP * 0.5, Palette.BRASS)
			else:
				_fx_beam(ball + Vector3.UP * 0.5, target.global_position + Vector3.UP * 0.5, Palette.BRASS, 0.20)
				_deal_proc(target, dmg, target.global_position - ball, 3.5)
			_note_proc("debt_collector", {"damage": dmg})
	_tick_scrap_magnetron()


func _on_scrap_collected(amount: int, _at: Vector3, _total: int) -> void:
	if amount <= 0 or not _in_play():
		return
	var horde := _horde_spatial_hash() != null
	if _has_micro("magnet_spool"):
		var mrow := Parts.micro_mutation_read("magnet_spool")
		var every := maxi(1, int(mrow.get("every_scrap", 5)))
		_scrap_counter += 1
		if _scrap_counter % every == 0:
			var ball: Vector3 = ctx.player.ball_position()
			var target := _nearest_enemy(ball, float(mrow.get("reach_m", 10.0)))
			if target != null:
				var dmg := float(mrow.get("damage_base", 12.0)) * _weapon_damage_scale()
				if horde:
					_enqueue_pending_proc(target, dmg, 2.5, ball + Vector3.UP * 0.5, Palette.VERDIGRIS)
				else:
					_fx_arc(ball + Vector3.UP * 0.5, target.global_position + Vector3.UP * 0.5, Palette.VERDIGRIS)
					_deal_proc(target, dmg, target.global_position - ball, 2.5)
				_note_proc("magnet_spool", {"count": _scrap_counter, "damage": dmg})
	_tick_scrap_magnetron()


func _tick_scrap_magnetron() -> void:
	if not has_w50_cross_synergy("scrap_magnetron"):
		return
	var row := Synergies.cross_system_row_read("scrap_magnetron")
	var every := int(row.get("pickup_threshold", 4))
	_pickup_counter += 1
	if _pickup_counter % maxi(1, every) != 0:
		return
	if not _cd_ready("scrap_magnetron", float(row.get("cooldown_s", 0.50))):
		return
	var ball: Vector3 = ctx.player.ball_position()
	var radius := float(row.get("radius_m", 8.0))
	var dmg := float(row.get("damage_base", 22.0)) * _weapon_damage_scale()
	_fx_ring(ball, radius, Palette.ARC)
	var hits := 0
	var horde := _horde_spatial_hash() != null
	for enemy in _pulse_targets(ball, radius, PULSE_MAX_TARGETS):
		var e := enemy as Node3D
		if horde:
			_enqueue_pending_proc(e, dmg, 3.5, ball + Vector3.UP * 0.5, Palette.ARC)
		else:
			_fx_arc(ball + Vector3.UP * 0.5, e.global_position + Vector3.UP * 0.5, Palette.ARC)
			_deal_proc(e, dmg, e.global_position - ball, 3.5)
		hits += 1
	_note_proc("scrap_magnetron", {"pickups": _pickup_counter, "hits": hits, "damage": dmg, "radius": radius})


func _on_enemy_killed(_kind: String, at: Vector3, _scrap_value: int) -> void:
	if not _in_play() or not _has_part("slag_furnace"):
		return
	_kill_counter += 1
	if _kill_counter % SLAG_KILL_CADENCE == 0:
		_spawn_slag_zone(at)


func _on_carved(at: Vector3, seconds: float, _speed: float) -> void:
	if not _in_play():
		return
	if _has_micro("grip_tread") and seconds >= 0.35:
		var grow := Parts.micro_mutation("grip_tread")
		if _cd_ready("grip_tread", float(grow.get("cooldown_s", 0.60))):
			var radius := float(grow.get("radius_m", 2.8))
			var dmg := float(grow.get("damage_base", 12.0)) * _weapon_damage_scale()
			var knock := float(grow.get("knock", 5.0))
			_fx_ring(at, radius, Palette.COPPER)
			var hits := 0
			for enemy in _enemies_in_radius(at, radius, 0.5):
				var e := enemy as Node3D
				if e.global_position.distance_to(at) <= radius:
					_deal_proc(e, dmg, e.global_position - at, knock)
					hits += 1
			_note_proc("grip_tread", {"seconds": seconds, "hits": hits, "damage": dmg, "radius": radius})
	if _has_part("basalt_ram"):
		_fire_basalt_cone(at, "carve")


func _on_world_fact(kind: String, at: Vector3) -> void:
	if not _in_play() or kind != "piece_shattered":
		return
	if _has_part("basalt_ram"):
		_fire_basalt_cone(at, "breach")


func _fire_basalt_cone(at: Vector3, trigger_kind: String) -> void:
	if not _cd_ready("basalt_ram", BASALT_COOLDOWN_S):
		return
	var fx = _effects()
	var dmg := float(fx.basalt_cone_damage()) if fx != null and fx.has_method("basalt_cone_damage") else 18.0
	dmg *= _weapon_damage_scale()
	var vel: Vector3 = ctx.player.planar_velocity() if ctx.player.has_method("planar_velocity") else Vector3.ZERO
	vel.y = 0.0
	var dir: Vector3 = vel.normalized() if vel.length_squared() > 0.05 else Vector3(ctx.aim_forward())
	dir.y = 0.0
	dir = dir.normalized() if dir.length_squared() > 0.01 else Vector3.FORWARD
	var cos_half := cos(deg_to_rad(BASALT_CONE_HALF_DEG))
	for side in [-1.0, 0.0, 1.0]:
		var edge: Vector3 = dir.rotated(Vector3.UP, deg_to_rad(BASALT_CONE_HALF_DEG) * float(side))
		_fx_beam(at + Vector3.UP * 0.4, at + Vector3.UP * 0.4 + edge * BASALT_CONE_REACH, Palette.COPPER, 0.24)
	var hits := 0
	for enemy in _enemies_in_radius(at, BASALT_CONE_REACH, 0.5):
		var e := enemy as Node3D
		var flat := e.global_position - at
		flat.y = 0.0
		var dist := flat.length()
		if dist <= BASALT_CONE_REACH and (dist < 0.1 or flat.normalized().dot(dir) >= cos_half):
			_deal_proc(e, dmg, dir, 6.5)
			hits += 1
	_note_proc("basalt_ram", {"trigger": trigger_kind, "hits": hits, "damage": dmg})


func _on_landed(impact: float) -> void:
	if impact <= 0.0 or not _in_play():
		return
	_release_storm_capacitor(ctx.player.ball_position(), "land")


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if strength < 0.05 or not _in_play():
		return
	_release_storm_capacitor(at, "slam")


func _release_storm_capacitor(at: Vector3, trigger_kind: String) -> void:
	if storm_charges <= 0 or not _has_part("storm_capacitor"):
		return
	var trig_kind := Triggers.Kind.ON_SMASH if trigger_kind == "slam" else Triggers.Kind.ON_LAND
	_run_bus_proc("storm_capacitor", trig_kind, at, null, STORM_BASE_DAMAGE * float(storm_charges), func(proc_scale: float) -> void:
		var spent := storm_charges
		storm_charges = 0
		var fx = _effects()
		var mult := float(fx.storm_static_mult()) if fx != null and fx.has_method("storm_static_mult") else 1.25
		var dmg := STORM_BASE_DAMAGE * float(spent) * mult * _weapon_damage_scale() * proc_scale
		_fx_shockwave(at, STORM_DISCHARGE_RADIUS, Palette.ARC)
		var field = _field()
		if field != null and field.has_method("apply"):
			field.apply("arc", at, "storm_capacitor")
		var hits := 0
		for enemy in _enemies_in_radius(at, STORM_DISCHARGE_RADIUS, 0.5):
			var e := enemy as Node3D
			if e.global_position.distance_to(at) <= STORM_DISCHARGE_RADIUS:
				_fx_arc(at + Vector3.UP * 0.6, e.global_position + Vector3.UP * 0.6, Palette.ARC)
				_deal_proc(e, dmg, e.global_position - at, 5.5)
				if field != null and field.has_method("touch"):
					field.touch(e, "arc")
				hits += 1
		_note_proc("storm_capacitor", {"trigger": trigger_kind, "charges": spent, "hits": hits, "damage": dmg})
	)


func _on_player_hit(amount: float, _source: String) -> void:
	if amount <= 0.0 or not _in_play() or not _has_micro("rivet_plating"):
		return
	var row := Parts.micro_mutation("rivet_plating")
	if not _cd_ready("rivet_plating", float(row.get("cooldown_s", 1.0))):
		return
	var ball: Vector3 = ctx.player.ball_position()
	var radius := float(row.get("radius_m", 4.5))
	var dmg := float(row.get("damage_base", 14.0)) * _weapon_damage_scale()
	var knock := float(row.get("knock", 7.0))
	_fx_ring(ball, radius, Palette.STEEL)
	var hits := 0
	for enemy in _enemies_in_radius(ball, radius, 0.5):
		var e := enemy as Node3D
		if e.global_position.distance_to(ball) <= radius:
			_deal_proc(e, dmg, e.global_position - ball, knock)
			hits += 1
	_note_proc("rivet_plating", {"hits": hits, "damage": dmg, "radius": radius})


func _on_boosted_or_dashed(direction: Vector3) -> void:
	if not _in_play() or not _has_micro("vent_baffle"):
		return
	var row := Parts.micro_mutation("vent_baffle")
	if not _cd_ready("vent_baffle", float(row.get("cooldown_s", 0.50))):
		return
	var ball: Vector3 = ctx.player.ball_position()
	var back := -direction
	back.y = 0.0
	back = back.normalized() if back.length_squared() > 0.01 else Vector3.BACK
	var vent_at := ball + back * 2.0
	var radius := float(row.get("radius_m", 5.0))
	var dmg := float(row.get("damage_base", 12.0)) * _weapon_damage_scale()
	var knock := float(row.get("knock", 9.0))
	_fx_ring(vent_at, radius, Palette.COPPER)
	var hits := 0
	for enemy in _enemies_in_radius(vent_at, radius, 0.5):
		var e := enemy as Node3D
		if e.global_position.distance_to(vent_at) <= radius:
			_deal_proc(e, dmg, back, knock)
			hits += 1
	_note_proc("vent_baffle", {"hits": hits, "damage": dmg, "radius": radius})


func _on_jumped(air: bool) -> void:
	if air or not _in_play() or not _has_micro("spring_shims"):
		return
	var row := Parts.micro_mutation("spring_shims")
	if not _cd_ready("spring_shims", float(row.get("cooldown_s", 0.50))):
		return
	var ball: Vector3 = ctx.player.ball_position()
	var radius := float(row.get("radius_m", 4.0))
	var dmg := float(row.get("damage_base", 10.0)) * _weapon_damage_scale()
	var knock := float(row.get("knock", 6.0))
	_fx_ring(ball, radius, Palette.AMBER)
	var hits := 0
	for enemy in _enemies_in_radius(ball, radius, 0.5):
		var e := enemy as Node3D
		if e.global_position.distance_to(ball) <= radius:
			_deal_proc(e, dmg, e.global_position - ball, knock)
			hits += 1
	_note_proc("spring_shims", {"hits": hits, "damage": dmg, "radius": radius})


func _on_harpoon_bit(enemy: Node3D, at: Vector3) -> void:
	if not _in_play() or not _has_micro("live_line"):
		return
	var row := Parts.micro_mutation("live_line")
	if not _cd_ready("live_line", float(row.get("cooldown_s", 0.50))):
		return
	var exclude := [enemy.get_instance_id()] if is_instance_valid(enemy) else []
	var other := _nearest_enemy(at, float(row.get("reach_m", 7.0)), exclude)
	if other == null:
		return
	var dmg := float(row.get("damage_base", 16.0)) * _weapon_damage_scale()
	_fx_arc(at + Vector3.UP * 0.5, other.global_position + Vector3.UP * 0.5, Palette.ARC)
	_deal_proc(other, dmg, other.global_position - at, 3.0)
	_note_proc("live_line", {"damage": dmg})


func _on_harpoon_smashed(_enemy: Node3D, at: Vector3, _speed: float) -> void:
	if not _in_play() or not _has_micro("winch_pawl"):
		return
	var row := Parts.micro_mutation("winch_pawl")
	if not _cd_ready("winch_pawl", float(row.get("cooldown_s", 0.45))):
		return
	var radius := float(row.get("radius_m", 4.5))
	var dmg := float(row.get("damage_base", 16.0)) * _weapon_damage_scale()
	var knock := float(row.get("knock", 7.0))
	_fx_ring(at, radius, Palette.AMBER)
	var hits := 0
	for e in _enemies_in_radius(at, radius, 0.5):
		var en := e as Node3D
		if en.global_position.distance_to(at) <= radius:
			_deal_proc(en, dmg, en.global_position - at, knock)
			hits += 1
	_note_proc("winch_pawl", {"hits": hits, "damage": dmg, "radius": radius})


func _on_enemy_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if kind != "ram" or not _in_play() or not _has_micro("ram_plow"):
		return
	var row := Parts.micro_mutation("ram_plow")
	if _speed_tier() < int(row.get("min_tier", SpeedTier.FAST)) or not is_instance_valid(enemy):
		return
	if not _cd_ready("ram_plow", float(row.get("cooldown_s", 0.40))):
		return
	var at := enemy.global_position
	var radius := float(row.get("radius_m", 4.5))
	var dmg := float(row.get("damage_base", 20.0)) * _weapon_damage_scale()
	var knock := float(row.get("knock", 9.0))
	_fx_ring(at, radius, Palette.COPPER)
	var hits := 0
	for cand in _pulse_targets(at, radius, PULSE_MAX_TARGETS, enemy):
		var ce := cand as Node3D
		if ce == enemy:
			continue
		if ce.global_position.distance_to(at) <= radius:
			_deal_proc(ce, dmg, ce.global_position - at, knock)
			hits += 1
	_note_proc("ram_plow", {"hits": hits, "damage": dmg, "radius": radius})

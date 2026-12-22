extends "res://src/boss/colossal_boss.gd"

const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const Worlds := preload("res://src/core/worlds.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const MindDress := preload("res://src/boss/mind_dress.gd")
const ArenaMindDress := preload("res://src/presentation/arena_mind_dress.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const AttackRupture := preload("res://src/boss/attack_rupture.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")

const BOSS_ID := "mind"
const ATTACK_PERIOD := 3.5
const ISLAND_RADIUS := 4.0
const ISLAND_HEIGHT := 6.0
const DRAFT_RADIUS := 3.5
const HAND_CAP := 2
const SEAL_HP := 60.0
const SEAT_REMOVES := ["split_lane", "rush"]
const HAND_PHASE := 2
const HAND_OFFSET := 10.0
const HAND_EDGE := 4.0
const SEAT_REACH := Warden.FAMILY_REACH
const TAKEOVER_COOLDOWN := 9.0
const TAKEOVER_RANGE := 42.0
const TAKEOVER_POSTURE_BONUS := 18.0
const POSTURE_GAIN := 0.42
const RANGED_POSTURE_GAIN := 0.20
const HIT_CAP := 20.0
const STALL_SPEED_SHARE := 0.75
const CAMP_PERIOD_MIN := 2.4
const STALL_RAMP_SECONDS := 1.5
const CAMP_RADIUS := 6.0
const CAMP_DELAY := 1.5
const WARN_STALL_SCALE := 0.85
const HAND_STALL_SUMMON_PERIOD := 2.4
const HAND_REST_DEFAULT := 3.0
const HAND_REST_STALL := 1.8

var attacks: Array = []
var landings: Array = []
var hands: Array = []
var _music_phase_emitted := 1
var attack_count := 0
var takeovers_started := 0
var takeovers_interrupted := 0
var takeovers_completed := 0
var _takeover_husk: AllyHusk.HuskUnit = null
var _takeover_cd := 3.0
var _drafts: Array[Vector3] = []
var _opening_attack := ""
var _attack_clock := 0.0
var _combo_left := -1
var _family := ""
var _plate_verb := ""
var _plate_desc := {}
var _hand_slots := {}
var _hand_braced := {}
var _brace_due := false
var _plate_until := -INF
var _arena_dress
var _hidden_stage_nodes: Array = []
var _disabled_colliders: Array = []
var _paused_viewports: Array = []
var _stall_seconds := 0.0
var _camp_seconds := 0.0
var _camp_anchor := Vector3.ZERO
var _hand_summon_clock := 0.0
var _phases: FightPhases
var _preview: Node3D = null


func setup(ctx_ref) -> void:
	super(ctx_ref)
	name = "MindBoss"
	ctx.events.enemy_struck.connect(_on_enemy_struck)


func _row() -> Dictionary:
	return Worlds.BOSSES[BOSS_ID]


func _boss_id() -> String:
	return BOSS_ID


func _route(elapsed: float) -> Vector3:
	var radius: float = [2.0, 3.5, 5.0, 16.0][phase - 1]
	var angle := elapsed * (0.6 if phase == 4 else 0.9)
	var orbit := Vector3(sin(angle), 0.0, cos(angle))
	if phase == 2:
		orbit.z *= cos(angle)
	if phase == 3:
		orbit *= 0.75 + 0.25 * cos(3.0 * angle)
	return orbit * radius


func _warden_spec() -> Dictionary:
	var spec := super()
	spec["family"] = Roster.MIND
	spec["variant"] = "choir"
	spec["monster_heft"] = MonsterHeft.mind_threshold()
	if _weak_wanted():
		var numbers: Dictionary = spec.get("posture", {}).duplicate()
		var base: Dictionary = BossPosture.BASE.duplicate()
		base.merge(numbers.get("base", {}), true)
		for kind in base:
			base[kind] = float(base[kind]) * POSTURE_GAIN
		numbers["base"] = base
		numbers["smash_base"] = float(numbers.get("smash_base", BossPosture.SMASH_BASE)) * POSTURE_GAIN
		numbers["other_base"] = float(numbers.get("other_base", BossPosture.OTHER_BASE)) * RANGED_POSTURE_GAIN
		numbers["other_base_charging"] = float(numbers.get("other_base_charging", BossPosture.OTHER_BASE_CHARGING)) * RANGED_POSTURE_GAIN
		numbers["hit_cap"] = HIT_CAP
		numbers["hit_cap_until_stagger"] = false
		numbers["contact_gain_scale"] = 0.0
		spec["posture"] = numbers
	spec["fleet"] = ctx.spawner.fleet if ctx.spawner != null and "fleet" in ctx.spawner else null
	return spec


static func prepare_arena() -> void:
	ArenaMindDress.prepare()
	MindDress.prepare()


static func settle_arena() -> void:
	ArenaMindDress.settle()
	MindDress.settle()


static func warm_arena() -> bool:
	return ArenaMindDress.warm_kit()


func enter_arena(entry_velocity: Vector3) -> void:
	super(entry_velocity)
	phase = 1
	_music_phase_emitted = 1
	_attack_clock = 0.0
	_combo_left = -1
	_family = ""
	_plate_verb = ""
	_plate_desc = {}
	_brace_due = false
	_opening_attack = ""
	_plate_until = -INF
	_takeover_husk = null
	_takeover_cd = 3.0
	_stall_seconds = 0.0
	_camp_seconds = 0.0
	_camp_anchor = ctx.player.ball_position()
	_hand_summon_clock = 0.0
	_phases = FightPhases.boss(BOSS_ID, ctx.events, FightPhases.BOSS_MAX)
	_phases.enter(1, 0.0)
	_clear_preview()
	AttackRupture.prepare(self)
	_arena_dress = ArenaMindDress.attach(self)
	_dress = MindDress.attach(self)
	_hide_stage_behind_arena()


func _build_pad(center: Vector3) -> void:
	super(center)
	var deck := PropMeshes.cached_mesh("mind_wind_island", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		BossModel.turn_profile(st, Vector3.ZERO, Vector2.ONE, 12, [
			[-1.6, 0.0, Palette.CHARCOAL], [-1.6, 2.4, Palette.CHARCOAL],
			[-0.6, ISLAND_RADIUS, Palette.VERDIGRIS], [-0.36, ISLAND_RADIUS, Palette.AMBER],
			[0.0, ISLAND_RADIUS, Palette.COPPER], [0.0, ISLAND_RADIUS - 0.35, Palette.SLATE], [0.0, 0.0, Palette.SLATE]])
		st.generate_normals()
		return st.commit())
	var grating := PropMeshes.cached_mesh("turbine_tread", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 28:
			var blade := Basis(Vector3.UP, TAU * i / 28.0)
			var xf := Transform3D(blade.rotated(Vector3.UP, 0.28), blade.z * 2.25)
			PropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.18, 0.07, 2.75), 0.02, 0.5, xf)
		PropMeshes.bevel_cyl(st, Vector3.ZERO, 1.02, 0.96, 0.14, 16)
		return st.commit())
	var copper := PropMeshes.weathered_material(Palette.COPPER, 0.44, 0.72)
	var paint := Palette.solid(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	for k in 3:
		var ray := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 3.0)
		var island := MeshInstance3D.new()
		island.name = "WindIsland%d" % k
		island.mesh = deck
		island.material_override = paint
		island.position = ray * (PAD_RADIUS - ISLAND_RADIUS - 1.0) + Vector3.UP * (ISLAND_HEIGHT + PAD_THICK * 0.5)
		pad.add_child(island)
		var tread := MeshInstance3D.new()
		tread.mesh = grating
		tread.material_override = copper
		island.add_child(tread)
		var shape := CollisionShape3D.new()
		shape.shape = deck.create_convex_shape()
		shape.position = island.position
		pad.add_child(shape)
		var offset := ray * (PAD_RADIUS - 3.0 * ISLAND_RADIUS - 1.0)
		_vent(pad, offset, DRAFT_RADIUS)
		_drafts.append(pad.global_position + offset + Vector3.UP * (PAD_THICK * 0.5))


func _hide_stage_behind_arena() -> void:
	_restore_stage_behind_arena()
	if _arena_dress == null or ctx == null or ctx.terrain == null:
		return
	var stage_root: Node3D = ctx.terrain.geometry_root(ctx.terrain.stage)
	_arena_dress.take_distance(stage_root, ctx.terrain.environment)
	if stage_root != null and is_instance_valid(stage_root) and stage_root != pad:
		if stage_root.visible:
			_hidden_stage_nodes.append(stage_root)
			stage_root.visible = false
		_disable_stage_colliders(stage_root)
	if ctx.root != null and is_instance_valid(ctx.root):
		for child in ctx.root.get_children():
			var cname := String(child.name)
			if cname.begins_with("ParkRender"):
				if child is Node3D:
					if (child as Node3D).visible:
						_hidden_stage_nodes.append(child)
						(child as Node3D).visible = false
					_disable_stage_colliders(child)
				for sv: SubViewport in child.find_children("*", "SubViewport", true, false):
					_paused_viewports.append({"vp": sv, "mode": sv.render_target_update_mode})
					sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for sv: SubViewport in ctx.root.find_children("*", "SubViewport", true, false):
			if sv.render_target_update_mode == SubViewport.UPDATE_DISABLED:
				continue
			var parent := sv.get_parent()
			if parent is CanvasItem and not (parent as CanvasItem).is_visible_in_tree():
				_paused_viewports.append({"vp": sv, "mode": sv.render_target_update_mode})
				sv.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _disable_stage_colliders(node: Node) -> void:
	if node is CollisionObject3D and node != pad and node != warden:
		var co := node as CollisionObject3D
		if co.collision_layer != 0:
			_disabled_colliders.append({"body": co, "layer": co.collision_layer})
			co.collision_layer = 0
	for child in node.find_children("*", "CollisionObject3D", true, false):
		if child == pad or child == warden:
			continue
		var co := child as CollisionObject3D
		if co.collision_layer != 0:
			_disabled_colliders.append({"body": co, "layer": co.collision_layer})
			co.collision_layer = 0


func _restore_stage_behind_arena() -> void:
	for entry in _disabled_colliders:
		var body = entry["body"]
		if is_instance_valid(body):
			(body as CollisionObject3D).collision_layer = int(entry["layer"])
	_disabled_colliders.clear()
	for node in _hidden_stage_nodes:
		if is_instance_valid(node):
			(node as Node3D).visible = true
	_hidden_stage_nodes.clear()
	for entry in _paused_viewports:
		var vp: SubViewport = entry["vp"]
		if is_instance_valid(vp):
			vp.render_target_update_mode = int(entry["mode"])
	_paused_viewports.clear()


func exit_arena() -> void:
	_drafts.clear()
	_restore_stage_behind_arena()
	if is_instance_valid(_arena_dress):
		_arena_dress.release()
		_arena_dress.get_parent().remove_child(_arena_dress)
		_arena_dress.queue_free()
	_arena_dress = null
	if is_instance_valid(_dress):
		remove_child(_dress)
		_dress.queue_free()
	_dress = null
	_music_phase_emitted = 1
	if is_instance_valid(_takeover_husk):
		_takeover_husk.clear_takeover()
	_takeover_husk = null
	_clear_attacks()
	_clear_preview()
	_phases = null
	_free_hands()
	super()


func _physics_process(delta: float) -> void:
	super(delta)
	if not active() or not is_instance_valid(warden):
		return
	if _phases != null:
		_phases.tick(clock)
	_step_preview(delta)
	for draft in _drafts:
		if _ride_vent(draft, DRAFT_RADIUS):
			break
	var next := clampi(1 + BossPosture.CHUNKS - warden.chunks_left(), 1, MindAttacks.phase_cap())
	if next > phase:
		_enter_phase(next)
	else:
		phase = next
	var next_music_phase := MindAttacks.anthem_phase(phase)
	if next_music_phase > _music_phase_emitted:
		_music_phase_emitted = next_music_phase
		ctx.events.emit_signal("boss_phase_changed", next_music_phase, MindAttacks.anthem_phase_name(phase))
	for hand in hands:
		if is_instance_valid(hand):
			hand.boss_phase = phase
	if weak.active():
		_step_hands()
	_step_attacks(delta)
	if not active() or not is_instance_valid(warden):
		return
	if clock < Rules.INTRO_SECONDS or _in_transition():
		return
	_step_movement_pressure(delta)
	var base_period := ChallengeDials.period("mind", ATTACK_PERIOD, phase)
	var eff_period := effective_attack_period()
	var accel := base_period / maxf(eff_period, 0.1)
	_step_husk_takeover(delta * accel)
	_step_hand_timers(delta, accel)
	var clock_rate := 1.0 if (_combo_left > 0 or (_family == "plate" and clock <= _plate_until) or warden.staggered()) else accel
	_attack_clock -= delta * clock_rate
	if _attack_clock > 0.0:
		return
	_combo_left = ChallengeDials.combo_step("mind", _combo_left)
	if _combo_left > 0:
		_attack_clock = ChallengeDials.WARN_GAP
	else:
		_combo_left = -1
		_attack_clock = base_period
	_commit_attack("plate" if _brace_due else _opening_attack)
	_opening_attack = ""
	_brace_due = false
	_send_hand()


func _player_speed() -> float:
	if ctx == null or ctx.player == null:
		return 0.0
	var vel: float = (ctx.player.state.velocity as Vector3).length() if ctx.player.get("state") != null else 0.0
	return maxf(float(ctx.player.planar_velocity().length()), vel)


func ball_slow_or_camping() -> bool:
	if ctx == null or ctx.player == null or ctx.tuning == null:
		return false
	var cruise := float(ctx.tuning.f("cruise"))
	var speed := _player_speed()
	if speed >= cruise:
		return false
	return speed < STALL_SPEED_SHARE * cruise or _camp_seconds >= CAMP_DELAY


func stall_pressure() -> float:
	if not ball_slow_or_camping():
		return 0.0
	return lerpf(0.35, 1.0, clampf(_stall_seconds / STALL_RAMP_SECONDS, 0.0, 1.0))


func effective_attack_period() -> float:
	var base := ChallengeDials.period("mind", ATTACK_PERIOD, phase)
	var p := stall_pressure()
	if p <= 0.0:
		return base
	return minf(base, lerpf(base, CAMP_PERIOD_MIN, p))


func effective_warn_scale() -> float:
	return lerpf(1.0, WARN_STALL_SCALE, stall_pressure())


func _step_movement_pressure(delta: float) -> void:
	if ctx == null or ctx.player == null or ctx.tuning == null:
		return
	var cruise := float(ctx.tuning.f("cruise"))
	var speed := _player_speed()
	var ball: Vector3 = ctx.player.ball_position()
	if speed >= cruise:
		_stall_seconds = 0.0
		_camp_seconds = 0.0
		_camp_anchor = ball
		return
	if Vector2(ball.x - _camp_anchor.x, ball.z - _camp_anchor.z).length() <= CAMP_RADIUS:
		_camp_seconds += delta
	else:
		_camp_seconds = 0.0
		_camp_anchor = ball
	if speed < STALL_SPEED_SHARE * cruise or _camp_seconds >= CAMP_DELAY:
		_stall_seconds = minf(STALL_RAMP_SECONDS, _stall_seconds + delta)
	else:
		_stall_seconds = maxf(0.0, _stall_seconds - delta)


func _step_hand_timers(delta: float, accel: float) -> void:
	var p := stall_pressure()
	if p <= 0.0:
		_hand_summon_clock = 0.0
		for hand in hands:
			if is_instance_valid(hand) and not hand.is_dead() and "rest_seconds" in hand:
				hand.rest_seconds = HAND_REST_DEFAULT
		return
	_hand_summon_clock += delta * accel
	if phase >= HAND_PHASE and _hand_summon_clock >= HAND_STALL_SUMMON_PERIOD:
		_hand_summon_clock = 0.0
		_send_hand()
	var bonus := delta * maxf(0.0, accel - 1.0)
	for hand in hands:
		if not is_instance_valid(hand) or hand.is_dead():
			continue
		if "rest_seconds" in hand:
			hand.rest_seconds = lerpf(HAND_REST_DEFAULT, HAND_REST_STALL, p)
		if "_rest" in hand and float(hand._rest) > 0.0:
			hand._rest = maxf(0.0, float(hand._rest) - bonus)
		if "_takeover_cd" in hand and float(hand._takeover_cd) > 0.0:
			hand._takeover_cd = maxf(0.0, float(hand._takeover_cd) - bonus)
	if is_instance_valid(warden):
		warden.advance_choir_clock(bonus)


func _end_combo() -> void:
	if _combo_left > 0:
		_attack_clock = ChallengeDials.period("mind", ATTACK_PERIOD, phase)
	_combo_left = -1


func _publish_posture() -> void:
	if is_instance_valid(warden) and warden.fleet != null:
		return
	super()


func _on_warden_died(at: Vector3, scrap: int) -> void:
	if state == FIGHT:
		_discover("mind_quiet_gun", at)
		if ctx.run.class_def != null and ctx.run.class_def.id == "remembered_cannon":
			_discover("cannon_old_tune", at)
	_clear_attacks()
	_clear_preview()
	_phases = null
	_free_hands()
	if is_instance_valid(_arena_dress):
		_arena_dress.lights_down()
	super(at, scrap)


static func nearest_seat(bearing: float) -> int:
	var best := 0
	var gap := INF
	for k in 3:
		var d := absf(angle_difference(-k * TAU / 3.0, bearing))
		if d < gap - 0.0001:
			gap = d
			best = k
	return best


func _weak_parts() -> Array:
	var parts := []
	for k in 3:
		parts.append({"id": "seat_%d" % k, "seal_hp": SEAL_HP, "removes": ""})
	for k in HAND_CAP:
		parts.append({"id": "hand_%d" % k, "seal_hp": SEAL_HP, "removes": ""})
	return parts


func weak_open() -> Array:
	return super().filter(func(id): return not String(id).begins_with("hand_"))


func seat_position(k: int) -> Vector3:
	var lens: Vector3 = warden.family_point_at()
	var ring := Vector3.RIGHT * Warden.CHOIR_RADIUS
	return lens - ring.rotated(Vector3.UP, warden.open_lens * TAU / 3.0) + ring.rotated(Vector3.UP, k * TAU / 3.0)


func _weak_position(id: String) -> Vector3:
	if id.begins_with("seat_") and is_instance_valid(warden):
		return seat_position(int(id.substr(5)))
	return super(id)


func _weak_point_for(part: String, kind: String) -> String:
	if not is_instance_valid(warden) or (kind != "" and not kind in Rules.CONTACT_KINDS):
		return ""
	var ball: Vector3 = ctx.player.ball_position()
	var best := ""
	var gap := INF
	for id in weak_open():
		if not String(id).begins_with("seat_"):
			continue
		var at := seat_position(int(String(id).substr(5)))
		var d := Vector2(ball.x - at.x, ball.z - at.z).length()
		if d <= SEAT_REACH and d < gap:
			gap = d
			best = id
	return best


func _brace_scale(kind: String) -> float:
	if _plate_desc.is_empty() or clock > _plate_until:
		return 1.0
	return MindAttacks.hit_mult(_plate_desc, kind)


func _step_hands() -> void:
	for hand in hands:
		if not is_instance_valid(hand) or hand.is_dead():
			continue
		var key: int = hand.get_instance_id()
		if not _hand_slots.has(key):
			continue
		var braced: bool = hand.braced()
		if braced and not bool(_hand_braced.get(key, false)):
			_open_weak("hand_%d" % int(_hand_slots[key]), true)
		_hand_braced[key] = braced


func _hand_cap() -> int:
	var cap := HAND_CAP
	for k in HAND_CAP:
		cap -= 1 if weak.state("hand_%d" % k) == WeakPoints.BROKEN else 0
	return cap


func _assign_slot(hand: Node3D) -> void:
	var held := []
	for other in hands:
		if other != hand and is_instance_valid(other):
			held.append(int(_hand_slots.get(other.get_instance_id(), -1)))
	for k in HAND_CAP:
		if weak.state("hand_%d" % k) != WeakPoints.BROKEN and not held.has(k):
			_hand_slots[hand.get_instance_id()] = k
			return


func _hand_struck(hand: Node3D, kind: String, force: float) -> void:
	var key: int = hand.get_instance_id()
	var id := "hand_%d" % int(_hand_slots[key])
	if state != FIGHT or not hand.braced() or not kind in Rules.CONTACT_KINDS:
		return
	var frame := Engine.get_physics_frames()
	var smash: bool = ctx.player.smash_landing == hand
	var kit = ctx.player.kit
	var reeled: bool = kit.reel_body == hand and kit.reel_left > 0.0
	var reel: bool = reeled or (ctx.spawner.is_reel_impact(kind, smash) if ctx.spawner != null and ctx.spawner.has_method("is_reel_impact") \
			else smash or (kit.hooked and kit.winching))
	if reel and int(_reel_frame.get(id, -1)) == frame:
		reel = false
	var punch: float = ctx.spawner.punch_of(kind, force) if ctx.spawner != null and ctx.spawner.has_method("punch_of") else force
	var answer: Dictionary = weak.judge({"point": id, "reel": reel, "punch": punch, "gain": 0.0})
	weak.apply(answer, clock)
	if float(answer["gain_scale"]) >= 1.0 and reel:
		_reel_frame[id] = frame
		if reeled:
			kit.reel_body = null
			kit.reel_left = 0.0
	if float(answer["damage"]) > 0.0 or bool(answer["broke"]):
		ctx.events.boss_weak_point_hit.emit(id)
	if bool(answer["broke"]):
		hands.erase(hand)
		hand.button_bound = false
		hand.take_damage(hand.hp + 1.0)


func _removed_families() -> Array:
	var broken := 0
	for k in 3:
		broken += 1 if weak.state("seat_%d" % k) == WeakPoints.BROKEN else 0
	return SEAT_REMOVES.slice(0, mini(broken, SEAT_REMOVES.size()))


func _commit_attack(family := "") -> void:
	var ball: Vector3 = ctx.player.ball_position()
	var center := pad.global_position if is_instance_valid(pad) else warden.global_position
	center.y = _top()
	attack_count += 1
	var seed: int = attack_count * 7919 + ctx.run.stage
	var safe := MindAttacks.commit_safe(family, seed, ball, center, phase, ctx.tuning.f("cruise"), PAD_RADIUS, _removed_families(), effective_warn_scale())
	var descriptors: Array = safe["descriptors"]
	if MindAttacks.FALLBACK_PATHS.has(safe["path"]):
		push_warning("mind: attack %d had no escape; fell back to %s" % [attack_count, safe["path"]])
	if descriptors.is_empty():
		return
	var laid: Array = []
	var aimed := false
	for d in descriptors:
		aimed = aimed or MindAttacks.covers(d, ball)
		var h = MindAttacks.build(d)
		h.ground = Callable(self, "ground_height_at")
		ctx.root.add_child(h)
		laid.append(h)
		AttackRupture.attach(h, d["family"])
		MindDress.attach_contact(h)
		_family = String(d["family"])
		if d.has("verb"):
			_plate_verb = String(d["verb"])
			_plate_desc = d
			_end_combo()
			_plate_until = clock + h.warn_seconds + h.live_seconds + ChallengeDials.punish("mind", MindAttacks.PLATE_WINDOW)
			_open_weak("seat_%d" % nearest_seat((float(d["from_angle"]) + float(d["to_angle"])) * 0.5))
		elif weak.active() and phase == 1 and weak.open_points().is_empty() and not weak.bare() and d.has("dir"):
			var lv: Vector3 = d["dir"]
			_open_weak("seat_%d" % nearest_seat(atan2(lv.z, lv.x) + PI))
		ctx.events.boss_attack_telegraphed.emit(String(d["id"]), h.warn_seconds)
	var ledger: Dictionary = ctx.run.get_meta("boss_attacks", {})
	ledger[_family] = int(ledger.get(_family, 0)) + 1
	ctx.run.set_meta("boss_attacks", ledger)
	attacks.append({"hazards": laid, "family": _family, "landed": false, "aimed": aimed})


func _step_attacks(delta: float) -> void:
	var ball: Vector3 = ctx.player.ball_position()
	var kept: Array = []
	for attack in attacks:
		var done := true
		for h in attack["hazards"]:
			if not is_instance_valid(h):
				continue
			h.step(delta)
			if h.is_live() and not attack["landed"] and h.contains(ball):
				attack["landed"] = true
				landings.append({"id": h.attack_id, "frame": Engine.get_physics_frames()})
				ctx.run.big_hit("mind_%s" % attack["family"], ChallengeDials.damage("mind", 1.0, phase))
			if not (h.is_done() and h.age >= h.warn_seconds + h.live_seconds + 0.5):
				done = false
		if done:
			_free_hazards(attack)
			if attack["aimed"] and not attack["landed"] and attack["family"] in ["lane", "split_lane", "rush"]:
				_discover("mind_" + String(attack["family"]), ball)
		else:
			kept.append(attack)
	attacks = kept


func _on_enemy_struck(enemy: Node3D, kind: String, force: float) -> void:
	if weak.active() and _hand_slots.has(enemy.get_instance_id()):
		_hand_struck(enemy, kind, force)
		return
	if state != FIGHT or enemy != warden or not warden.staggered() or clock > _plate_until:
		return
	if kind in Rules.CONTACT_KINDS and kind != _plate_verb:
		_discover(CodexEntries.MIND_PLATE, ctx.player.ball_position())


func _free_hands() -> void:
	_hand_slots.clear()
	_hand_braced.clear()
	for hand in hands:
		if is_instance_valid(hand):
			hand.queue_free()
	hands.clear()


func _clear_attacks() -> void:
	for attack in attacks:
		_free_hazards(attack)
	attacks.clear()


func _in_transition() -> bool:
	return _phases != null and phase <= FightPhases.BOSS_MAX and _phases.in_transition()


func preview() -> Node3D:
	return _preview if is_instance_valid(_preview) else null


func jump_to_phase(next: int) -> void:
	if not active() or not is_instance_valid(warden):
		return
	var target := clampi(next, 1, MindAttacks.phase_cap())
	var chunks := BossPosture.CHUNKS - (target - 1)
	warden.posture_model().chunks = chunks
	_enter_phase(target)


func _enter_phase(next: int) -> void:
	if next == MindAttacks.phase_cap() and next > phase:
		_brace_due = true
		_opening_attack = ""
	phase = clampi(next, 1, MindAttacks.phase_cap())
	_clear_attacks()
	_attack_clock = 0.0
	if _phases != null and phase <= FightPhases.BOSS_MAX:
		_phases.enter(phase, clock)
		_opening_attack = MindAttacks.exposed(phase, _removed_families()).back()
		_show_preview(phase)
	else:
		_clear_preview()
		_music_phase_emitted = phase
		ctx.events.emit_signal("boss_phase_changed", phase, "Breakaway")


func _show_preview(next: int) -> void:
	_clear_preview()
	if not _in_transition() or not next in [2, 3]:
		return
	var center := pad.global_position if is_instance_valid(pad) else warden.global_position
	center.y = _top()
	var ball: Vector3 = ctx.player.ball_position() if ctx != null and ctx.player != null else center + Vector3.FORWARD * 10.0
	var dir := Vector3(ball.x - center.x, 0.0, ball.z - center.z)
	var desc := FightPhases.preview_descriptor(BOSS_ID, next, center, dir, PAD_RADIUS)
	if desc.is_empty():
		return
	var beat: float = _phases.transition()
	var h := Hazard.new()
	h.ground = Callable(self, "ground_height_at")
	h.color = Palette.SAND
	if beat < Hazard.MIN_WARN:
		h.warn_floor = 0.01
	if String(desc["shape"]) == "lane":
		h.commit_lane(String(desc["id"]), Hazard.Threat.Type.LANE, desc["from"], desc["dir"], float(desc["behind"]), float(desc["ahead"]), float(desc["half"]), 0.0, beat, 0.01)
	else:
		h.commit_annulus(String(desc["id"]), Hazard.Threat.Type.INSTANT, desc["at"], desc["band"], 0.0, beat, 0.01)
	ctx.root.add_child(h)
	_preview = h


func _step_preview(delta: float) -> void:
	if _preview == null:
		return
	if not is_instance_valid(_preview) or state != FIGHT or not _in_transition():
		_clear_preview()
	else:
		_preview.step(delta)


func _clear_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null


func _free_hazards(attack: Dictionary) -> void:
	for h in attack["hazards"]:
		if is_instance_valid(h):
			h.queue_free()


func _send_hand() -> void:
	hands = hands.filter(func(hand): return is_instance_valid(hand) and not hand.is_dead())
	if phase < HAND_PHASE or hands.size() >= _hand_cap() or not ctx.can_spawn():
		return
	var center := pad.global_position if is_instance_valid(pad) else warden.global_position
	var ball: Vector3 = ctx.player.ball_position()
	var out := Vector3(ball.x - center.x, 0.0, ball.z - center.z)
	var side := Vector3.UP.cross(out.normalized() if out.length() > 0.1 else Vector3.FORWARD)
	if attack_count % 2 == 0:
		side = -side
	var flat := Vector3(ball.x, 0.0, ball.z) + side * HAND_OFFSET - Vector3(center.x, 0.0, center.z)
	flat = flat.limit_length(PAD_RADIUS - HAND_EDGE)
	var hand = ctx.spawner.spawn_enemy("mind_hand", drop_point(center.x + flat.x, center.z + flat.z))
	if hand != null:
		hand.boss_phase = phase
		hand.patrol_deck(center, PAD_RADIUS - HAND_EDGE)
		hands.append(hand)
		if weak.active():
			_assign_slot(hand)
			hand.button_bound = true


func _step_husk_takeover(delta: float) -> void:
	_takeover_cd = maxf(0.0, _takeover_cd - delta)
	if is_instance_valid(_takeover_husk):
		if not _takeover_husk.takeover_active:
			_takeover_husk = null
		return
	if _takeover_cd > 0.0 or ctx == null or ctx.spawner == null:
		return
	var mgr = ctx.spawner.get("ally_husks")
	if mgr == null or not mgr.has_method("first_takeover_target"):
		return
	var origin: Vector3 = warden.global_position if is_instance_valid(warden) else Vector3.ZERO
	var husk: AllyHusk.HuskUnit = mgr.first_takeover_target(origin, TAKEOVER_RANGE)
	if husk != null:
		attempt_husk_takeover(husk)


func attempt_husk_takeover(husk: AllyHusk.HuskUnit) -> bool:
	if ctx == null or ctx.spawner == null or husk == null or not is_instance_valid(husk):
		return false
	var mgr = ctx.spawner.get("ally_husks")
	if mgr == null or not mgr.begin_takeover(husk, self, AllyHusk.TAKEOVER_WARN_SECONDS):
		return false
	_takeover_husk = husk
	takeovers_started += 1
	return true


func on_takeover_interrupted(_husk) -> void:
	_takeover_husk = null
	_takeover_cd = TAKEOVER_COOLDOWN
	takeovers_interrupted += 1
	_end_combo()
	_attack_clock = maxf(_attack_clock, 1.5)
	if is_instance_valid(warden) and warden.has_method("apply_posture_hit"):
		warden.apply_posture_hit({"gain": TAKEOVER_POSTURE_BONUS, "full": true, "crack": false, "shatter": false, "dealt": 0.0})


func on_takeover_completed(_husk) -> void:
	_takeover_husk = null
	_takeover_cd = TAKEOVER_COOLDOWN
	takeovers_completed += 1


func music_state() -> Dictionary:
	var state := super()
	if not state.is_empty():
		state["id"] = String(_row().get("music", BOSS_ID))
		state["phase"] = MindAttacks.anthem_phase(phase)
		state["anthem_bpm_delta"] = MindAttacks.anthem_bpm_delta(phase)
		state["finale_lift_semitones"] = MindAttacks.finale_lift_semitones(phase)
	return state


func objective_text() -> String:
	if state != FIGHT or not is_instance_valid(warden):
		return super()
	var who := String(_row().get("name", "the boss"))
	if warden.staggered():
		var braced := "nothing" if warden.braced_kinds.is_empty() else "/".join(warden.braced_kinds)
		return "%s is staggered: hit its open lens. It braces against %s." % [who, braced]
	var text := "Fill %s's bar to stagger it. %d chunks left." % [who, warden.chunks_left()]
	if phase == 4:
		text = "Chase the loose lens and smash the last chunk."
	elif _family != "":
		text += " Incoming: %s." % _family.replace("_", " ")
	if _family == "plate" and _plate_verb != "":
		text += " Its plate braces %s." % _plate_verb
	if not weak_open().is_empty():
		text += " Its lens seat is open: hook it and haul in."
	return text

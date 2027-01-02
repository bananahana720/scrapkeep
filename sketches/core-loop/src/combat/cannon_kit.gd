extends RefCounted

const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const GameContext := preload("res://src/core/context.gd")
const Palette := preload("res://src/core/palette.gd")
const Relics := preload("res://src/build/relics.gd")
const Augments := preload("res://src/movement/augments.gd")
const Indicator := preload("res://src/movement/indicator.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const CombatHost := preload("res://src/combat/combat_host.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const Effects := preload("res://src/combat/effects.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const Ultimate := preload("res://src/combat/ultimate.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const WeaponFeelRegistry := preload("res://src/core/weapon_feel_registry.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const MUZZLE := 1.25
const AIM_SLACK := 14.0
const CHIP := 0.2
const WALK_WINDOW := 2.0
const WALK_REACH := 6.0
const WAKE_DAMAGE := 0.5
const WAKE_MIN_TRAVEL := 1.0
const WAKE_GRACE := 0.5
const CANNON_BRACKET_M := 3.0

var ctx: GameContext
var combat: CombatHost
var mind_attacks: Object
var _lane_shape := -1
var hazards: Array = []
var count := 0
var walk := {}
var wake := {}
var last_paint := {}
var recital_index := 0
var recital_at := -INF
var recoil_airborne := false
var recoil_air_grace := 0.0
var piton := {}
var last_piton := {}
var last_recoil_reset := {}
var lane_rolled := 0.0

var _ground_cache: Dictionary = {}
var _mark_ground_cache: Dictionary = {}
var _ground_stage := -1
var _ground_arena := false


func setup(ctx_ref: GameContext, combat_ref: CombatHost, mind_attacks_ref: Object = null) -> void:
	ctx = ctx_ref
	combat = combat_ref
	mind_attacks = mind_attacks_ref
	_lane_shape = -1
	if mind_attacks != null:
		var hazard_cls: Object = mind_attacks.get("Hazard")
		if hazard_cls != null:
			var shape_enum: Dictionary = hazard_cls.get("Shape")
			_lane_shape = int(shape_enum["LANE"])


# Called from Combat._exit_tree(): parent nodes are busy tearing down, so never call remove_child().
func dispose() -> void:
	clear_ground_cache()
	recital_index = 0
	recital_at = -INF
	for entry: Dictionary in hazards:
		var list: Array = entry["hazards"]
		for h_val: Variant in list:
			if is_instance_valid(h_val):
				var h: Node = h_val
				if h.get_parent() == null:
					h.free()
	hazards = []
	walk = {}
	wake = {}
	recoil_airborne = false
	recoil_air_grace = 0.0
	piton = {}
	last_paint = {}
	ctx = null
	combat = null
	mind_attacks = null


func clear_ground_cache() -> void:
	_ground_cache.clear()
	_mark_ground_cache.clear()


func floor_y(at: Vector3) -> float:
	var hit: Dictionary = combat.floor_hit(at)
	if not hit.is_empty():
		var pos: Vector3 = hit["position"]
		return pos.y
	var top: float = float(ctx.terrain.call("height", at.x, at.z)) if ctx.terrain != null and not _ground_arena else -INF
	return maxf(top, combat.ground_under(at).y)


func _phase() -> int:
	var stages_obj: Object = ctx.stages
	return clampi(int(stages_obj.call("world_of", ctx.run.stage)), 1, 3) if stages_obj != null else 1


func _sync_ground_cache() -> void:
	var st := int(ctx.run.stage) if ctx != null and ctx.run != null else -1
	var arena := bool(ctx.flow.get("in_arena")) if ctx != null and ctx.flow != null else false
	if st != _ground_stage or arena != _ground_arena:
		_ground_stage = st
		_ground_arena = arena
		clear_ground_cache()


func ground(p: Vector3) -> float:
	_sync_ground_cache()
	var key := Vector3i(roundi(p.x * 2.0), roundi(p.y * 0.5), roundi(p.z * 2.0))
	var cached: Variant = _ground_cache.get(key)
	if cached != null:
		return float(cached)
	var y := floor_y(p + Vector3.UP)
	if _ground_cache.size() >= 4096:
		_ground_cache.clear()
	_ground_cache[key] = y
	return y


func mark_ground(p: Vector3) -> float:
	_sync_ground_cache()
	var key := Vector3i(roundi(p.x * 2.0), roundi(p.y * 0.5), roundi(p.z * 2.0))
	if not _mark_ground_cache.has(key):
		if _mark_ground_cache.size() >= 4096:
			_mark_ground_cache.clear()
		_mark_ground_cache[key] = floor_y(p + Vector3.UP)
	return float(_mark_ground_cache[key])


func ground_many(points: PackedVector2Array, ref_y: float) -> PackedFloat64Array:
	_sync_ground_cache()
	var n := points.size()
	var out := PackedFloat64Array()
	var _resized := out.resize(n)
	if n == 0:
		return out
	var iy := roundi(ref_y * 0.5)
	for i in n:
		var pt := points[i]
		var key := Vector3i(roundi(pt.x * 2.0), iy, roundi(pt.y * 2.0))
		var cached: Variant = _ground_cache.get(key)
		if cached != null:
			out[i] = float(cached)
		else:
			var y := floor_y(Vector3(pt.x, ref_y + 1.0, pt.y))
			if _ground_cache.size() >= 4096:
				_ground_cache.clear()
			_ground_cache[key] = y
			out[i] = y
	return out


func commit(family: String, target: Vector3, centre: Vector3, radius: float, damage: float, source: String,
		expose := false, overrides := {}) -> Dictionary:
	count += 1
	var seed_val: int = count * 7919 + ctx.run.stage
	var phase := _phase()
	var descriptors: Array = mind_attacks.call("commit", family, seed_val, target, centre, phase, radius)
	var entry_hazards: Array = []
	var entry := {"family": family, "hazards": entry_hazards, "damage": damage, "source": source, "struck": {}, "expose": expose,
		"verb": "", "window": 0.0, "seed": seed_val, "target": target, "centre": centre, "radius": radius,
		"phase": phase, "options": overrides, "noted": false, "born": combat.clock_now()}
	for d: Dictionary in descriptors:
		d["id"] = "cannon_%s_%d" % [String(d["id"]).trim_prefix("mind_"), count]
		for key: String in ["warn", "live", "from", "dir", "ahead", "half", "band"]:
			if overrides.has(key):
				d[key] = overrides[key]
		var h: Node3D = mind_attacks.call("build", d)
		if overrides.has("warn"):
			h.set("warn_seconds", maxf(0.0, float(overrides["warn"])))
		h.set("color", overrides["color"] if overrides.has("color") else ClassDef.CANNON_COLOR)
		h.set("ground", ground)
		var h_centre: Vector3 = h.get("centre")
		h.set("ground_many", ground_many.bind(h_centre.y))
		ctx.root.add_child(h)
		entry_hazards.append(h)
		if d.has("verb"):
			entry["verb"] = String(d["verb"])
			entry["window"] = float(d["weak_window"])
	hazards.append(entry)
	return entry


func step(delta: float) -> void:
	combat.step_exposure()
	step_recoil_airborne(delta)
	step_piton()
	var load_rate := maxf(1.0, combat.rate_of(Weapons.CANNON_LANE) / float(Weapons.BASE[Weapons.CANNON_LANE]["rate"]))
	lane_rolled = minf(lane_rolled + ctx.player.planar_velocity().length() * delta * load_rate, Weapons.LOAD_METRES)
	track_wake()
	step_paint()
	_sync_line_indicator()
	if hazards.is_empty():
		return
	var enemies: Array = combat.enemies_pool()
	var kept := []
	for entry: Dictionary in hazards:
		if _step_entry(entry, delta, enemies):
			kept.append(entry)
	hazards = kept


func _sync_line_indicator() -> void:
	var abilities: AbilityState = ctx.player.abilities
	if abilities.id_of(AbilityState.LINE) != "cannon_lane_charge":
		return
	var ind: Indicator = ctx.player.indicator
	if abilities.selected == AbilityState.LINE and ctx.player.kit.hooked:
		ind.set_shape(AbilityState.LINE, line_geometry(1.0))
	else:
		ind.clear(AbilityState.LINE)


func _step_entry(entry: Dictionary, delta: float, enemies: Array) -> bool:
	var done := true
	var clock: float = combat.clock_now()
	var list: Array = entry["hazards"]
	for h_val: Variant in list:
		if not is_instance_valid(h_val):
			continue
		var h: Node3D = h_val
		var options: Dictionary = entry["options"]
		if options.has("live_at"):
			h.set("age", maxf(0.0, float(h.get("warn_seconds")) + clock - float(options["live_at"])))
			h.call("step", 0.0)
		else:
			h.call("step", delta)
		var is_live := bool(h.call("is_live"))
		if is_live and not bool(entry["noted"]):
			entry["noted"] = true
			strikes_crowd(h)
			entry["live_clock"] = clock
			_note(entry)
		if not bool(h.call("is_done")):
			done = false
		if is_live:
			strike(entry, h, enemies)
	if done:
		for h_val: Variant in list:
			if is_instance_valid(h_val):
				var h: Node = h_val
				h.queue_free()
		return false
	return true


func strikes_crowd(h: Node3D) -> void:
	var centre: Vector3 = h.get("centre")
	if int(h.get("shape")) != _lane_shape:
		ctx.strike_crowd(centre, float(h.get("r_out")))
		return
	var heading: Vector3 = h.get("heading")
	var back: float = float(h.get("back"))
	var length: float = float(h.get("length"))
	var from: Vector3 = centre - heading * back
	var long_m: float = back + length
	var wide: float = maxf(float(h.get("half_width")), 1.0)
	for n in ceili(long_m / wide) + 1:
		ctx.strike_crowd(from + heading * minf(n * wide, long_m), wide)


func strike(entry: Dictionary, h: Node3D, enemies: Array) -> void:
	var candidates := _strike_candidates(entry, h, enemies)
	var row := 1.0
	var options: Dictionary = entry["options"]
	var struck: Dictionary = entry["struck"]
	if bool(options.get("shot", false)):
		var fresh := candidates.filter(func(enemy: Node3D) -> bool:
			return not DamageDoor.dead(enemy) and not struck.has(enemy.get_instance_id()) and bool(h.call("contains", enemy.global_position))).size()
		row = combat.cannon_turns.row_factor(struck.size() + fresh)
	for enemy: Node3D in candidates:
		if DamageDoor.dead(enemy):
			continue
		var id: int = enemy.get_instance_id()
		if struck.has(id) or (enemy != options.get("forced") and not bool(h.call("contains", enemy.global_position))):
			continue
		struck[id] = true
		_apply_strike_hit(entry, h, enemy, row)


func _strike_candidates(entry: Dictionary, h: Node3D, enemies: Array) -> Array:
	if combat.spatial_hash.size() <= 0:
		return enemies
	var candidates: Array
	var centre: Vector3 = h.get("centre")
	if int(h.get("shape")) == _lane_shape:
		var heading: Vector3 = h.get("heading")
		var p0: Vector3 = centre - heading * float(h.get("back"))
		var p1: Vector3 = centre + heading * float(h.get("length"))
		candidates = combat.spatial_hash.query_segment(p0, p1, float(h.get("half_width")), 2.5)
	else:
		candidates = combat.spatial_hash.query_radius(centre, float(h.get("r_out")), 2.5)
	var options: Dictionary = entry["options"]
	var forced: Variant = options.get("forced")
	if forced != null and is_instance_valid(forced) and not candidates.has(forced):
		candidates.append(forced)
	return candidates


func _apply_strike_hit(entry: Dictionary, h: Node3D, enemy: Node3D, row: float) -> void:
	var centre: Vector3 = h.get("centre")
	var heading: Vector3 = h.get("heading")
	var push: Vector3 = heading if int(h.get("shape")) == _lane_shape else enemy.global_position - centre
	var options: Dictionary = entry["options"]
	var struck: Dictionary = entry["struck"]
	if options.has("budget"):
		var dealt := set_piece_hit(enemy, float(entry["damage"]), centre, false, false, options["budget"])
		var record: Dictionary = options["record"]
		if struck.size() == 1:
			record["zone_hits"] = int(record.get("zone_hits", 0)) + 1
		record["volley_hits"] = int(record.get("volley_hits", 0)) + 1
		record["damage"] = float(record.get("damage", 0.0)) + dealt
	else:
		var chip := Weapons.CANNON_AIR_RAIL_CHIP if bool(options.get("overpenetrate", false)) \
			else (Weapons.PIERCE_CHIP if bool(options.get("pierce_chip", false)) else CHIP)
		combat.hit_target(enemy, "cannon", float(entry["damage"]) * row * combat.damage_mod(Weapons.CANNON_LANE),
			push, Weapons.CANNON_KNOCK, "", String(entry["source"]), "", chip)
	if not bool(entry.get("recital_checked", false)):
		entry["recital_checked"] = true
		if bool(options.get("recoil", false)):
			combat.cannon_turns.recoil_hit()
		if String(entry["source"]) != "item_proc" and not options.has("budget"):
			recital(String(entry["family"]), enemy.global_position)
		if options.has("discovery"):
			combat.discover("cannon_lane_charge", enemy.global_position)
	if bool(entry["expose"]) and is_instance_valid(enemy) and not bool(enemy.call("is_dead")):
		combat.expose_target(enemy, float(entry["window"]), String(entry["verb"]))


func free_all() -> void:
	clear_ground_cache()
	recital_index = 0
	recital_at = -INF
	if combat != null:
		combat.enemy_ledger.clear_exposure()
	for entry: Dictionary in hazards:
		var list: Array = entry["hazards"]
		for h_val: Variant in list:
			if is_instance_valid(h_val):
				var h: Node = h_val
				if h.get_parent() != null:
					h.get_parent().remove_child(h)
				h.queue_free()
	hazards = []
	walk = {}
	wake = {}
	recoil_airborne = false
	recoil_air_grace = 0.0
	piton = {}
	clear_paint()


func reset_w47_h2() -> void:
	recoil_airborne = false
	recoil_air_grace = 0.0
	piton = {}
	last_piton = {}
	last_recoil_reset = {}


func clear_paint() -> void:
	last_paint = {}
	if ctx != null and ctx.player != null and ctx.player.indicator != null:
		var ind: Indicator = ctx.player.indicator
		ind.clear("cannon_paint")
		ind.clear("cannon_bracket_l")
		ind.clear("cannon_bracket_r")


func _relic_overdrive(slot: String) -> float:
	if ctx == null or ctx.run == null:
		return 1.0
	var relic_id := String(Relics.held(ctx.run.parts).get(slot, ""))
	return Relics.overdrive_of(relic_id) if relic_id != "" else 1.0


func lane_load() -> float:
	return clampf(lane_rolled / Weapons.LOAD_METRES, 0.0, 1.0) if bool(combat.knob("lane_load")) else 1.0


func lane_turn() -> Vector3:
	var turn: Vector3 = combat.cannon_turns.shot_factor()
	if bool(combat.knob("lane_load")):
		var full := lane_load()
		return turn * Vector3(lerpf(Weapons.LOAD_DAMAGE.x, Weapons.LOAD_DAMAGE.y, full),
			lerpf(Weapons.LOAD_WIDTH.x, Weapons.LOAD_WIDTH.y, full),
			lerpf(Weapons.LOAD_REACH.x, Weapons.LOAD_REACH.y, full))
	return turn * Vector3(1.0, 1.0, Weapons.KICK_REACH if bool(combat.knob("lane_kick")) else 1.0)


func lane_plan(reach_base: float, width_mult: float, allow_walk := true) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var ball: Vector3 = ctx.player.ball_position()
	var reach: float = reach_base * ctx.tuning.mod("weapon_range")
	var aim := Hitscan.aim(space, ctx.aim_origin(), ctx.aim_forward(), ball, reach + AIM_SLACK)
	var point: Vector3 = aim["point"]
	var centre: Vector3 = combat.ground_under(ball)
	var flat_aim: Vector3 = combat.flat_aim()
	var target := point if Vector2(point.x - centre.x, point.z - centre.z).length() >= 1.5 else centre + flat_aim * 10.0
	var abilities: AbilityState = ctx.player.abilities
	var mutation: String = String(abilities.cap(AbilityState.WEAPON, "mutation", ""))
	var walked := allow_walk and walk_extends(mutation, walk, combat.clock_now())
	var half: float = float(mind_attacks.get("LANE_HALF")) * maxf(width_mult, Pattern.MIN_LOCK_WIDTH_MULT)
	var radius := reach
	var ahead: float = maxf(1.0, reach - half)
	var walk_od := 1.0
	if walked:
		walk_od = _relic_overdrive(AbilityState.WEAPON)
		var walk_reach := WALK_REACH * walk_od
		var flat := Vector3(target.x - centre.x, 0.0, target.z - centre.z)
		var dir_w := flat.normalized() if flat.length_squared() > 0.0001 else flat_aim
		var end_at: Vector3 = walk["end"]
		centre = combat.floor_at(end_at + Vector3.UP)
		target = centre + dir_w * 10.0
		radius = walk_reach + half
		ahead = walk_reach
	var flat_dir := Vector3(target.x - centre.x, 0.0, target.z - centre.z)
	var heading := flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else flat_aim
	return {
		"aim": aim, "point": point, "centre": centre, "target": target, "heading": heading,
		"radius": radius, "ahead": ahead, "half": half, "to": centre + heading * ahead,
		"walked": walked, "overdrive": walk_od, "mutation": mutation, "ball": ball,
	}


func step_paint() -> void:
	var abilities: AbilityState = ctx.player.abilities
	var is_lane: bool = String(abilities.cap(AbilityState.WEAPON, "family", "")) == "lane"
	var snap: Dictionary = combat.weapon_driver.state_snapshot()
	if not is_lane or not bool(snap.get("painted", false)):
		if not last_paint.is_empty():
			clear_paint()
		return
	var p: Pattern = combat.pattern_of(combat.active_weapon())
	if p == null:
		clear_paint()
		return
	var stage: String = String(snap.get("lock_stage", WeaponDriver.SHOT_PULSE))
	var style := _paint_stage_style(p, stage)
	var turn := lane_turn()
	var plan := lane_plan(float(style["reach"]) * turn.z, float(style["width"]) * turn.y, true)
	var from: Vector3 = plan["centre"]
	var to: Vector3 = plan["to"]
	var half: float = float(plan["half"])
	var heading: Vector3 = plan["heading"]
	var color: Color = style["color"]
	var bracket_gap: float = float(snap.get("lock_bracket", 0.0)) * 1.6
	var offset := Vector3.UP.cross(heading).normalized() * (half + bracket_gap)
	var bracket_from := to - heading * CANNON_BRACKET_M
	var ind: Indicator = ctx.player.indicator
	ind.set_shape("cannon_paint", {"kind": "line", "from": from, "to": to, "full_to": to,
		"width": half * 2.0, "color": color, "ticks": "lane", "fill": 1.0 if stage == WeaponDriver.SHOT_RAIL else 0.5})
	ind.set_shape("cannon_bracket_l", {"kind": "line", "from": bracket_from + offset, "to": to + offset, "width": 0.24, "color": color, "fill": 1.0})
	ind.set_shape("cannon_bracket_r", {"kind": "line", "from": bracket_from - offset, "to": to - offset, "width": 0.24, "color": color, "fill": 1.0})
	last_paint = {"stage": stage, "from": from, "to": to, "ahead": float(plan["ahead"]),
		"half": half, "width": half * 2.0, "color": color, "bracket_gap": bracket_gap,
		"air_lock_overpen": bool(style["air_overpen"])}


func _paint_stage_style(p: Pattern, stage: String) -> Dictionary:
	var reach_base: float = p.lock_pulse_reach if p.lock_pulse_reach > 0.0 else p.range_m
	var width_mult: float = p.lock_pulse_width_mult
	var color: Color = ClassDef.CANNON_COLOR
	var air_overpen := false
	if stage == WeaponDriver.SHOT_RAIL:
		reach_base = p.lock_rail_reach if p.lock_rail_reach > 0.0 else p.range_m
		width_mult = p.lock_rail_width_mult
		if is_recoil_airborne():
			width_mult *= Weapons.CANNON_AIR_RAIL_WIDTH_MULT
			air_overpen = true
		color = Palette.ARC
	elif stage == WeaponDriver.SHOT_BARRAGE:
		reach_base = p.range_m
		width_mult = p.lock_barrage_width_mult
		color = Palette.SLATE
	return {"reach": reach_base, "width": width_mult, "color": color, "air_overpen": air_overpen}


func fire_lane(weapon: String, shot_desc := {}, source := "weapon") -> void:
	var spec := _lane_fire_spec(weapon, shot_desc, source)
	var feel: WeaponFeelProfile = spec["feel"]
	var use_bal: bool = spec["use_bal"]
	var piton_anchored: bool = spec["piton_anchored"]
	var plan := lane_plan(float(spec["reach_base"]), float(spec["width_mult"]), source == "weapon")
	var walk_od: float = float(plan["overdrive"])
	var damage: float = float(spec["damage"]) * (walk_od if bool(plan["walked"]) else 1.0)
	var shot_kind: String = spec["shot_kind"]
	var overrides := {"warn": Weapons.LANE_SHOT_WARN, "ahead": plan["ahead"], "half": plan["half"],
		"pierce_chip": spec["pierce"], "overpenetrate": spec["overpenetrate"], "shot": source == "weapon"}
	if shot_kind == WeaponDriver.SHOT_RAIL:
		overrides["color"] = Palette.SAND
	var entry := commit("lane", plan["target"], plan["centre"], plan["radius"], damage, source, false, overrides)
	var entry_hazards: Array = entry["hazards"]
	var h: Node3D = entry_hazards[0]
	_attach_hooked_forced(entry, h)
	var h_centre: Vector3 = h.get("centre")
	var h_heading: Vector3 = h.get("heading")
	var end: Vector3 = h_centre + h_heading * float(h.get("length"))
	var breached_props := _lane_fx_and_breach(h, end, shot_kind, spec["air_lock_overpen"], spec["breaks_props"])
	_post_lane_weapon_state(source, plan, end, damage)
	var ball_at: Vector3 = plan["ball"]
	var muzzle: Vector3 = ball_at + h_heading * MUZZLE
	if use_bal:
		_fire_lane_ordnance(weapon, feel, shot_desc, shot_kind, piton_anchored, h, muzzle, end)
	combat.volleys += 1
	var aim_dict: Dictionary = plan["aim"]
	combat.last_shot = {"weapon_id": weapon, "from": muzzle, "to": end, "point": plan["point"],
		"blocked": aim_dict["blocked"], "bolts": 0, "volley": combat.volleys, "sprung": false,
		"kind": shot_kind, "pierce_chip": spec["pierce"], "damage": damage, "overdrive": walk_od,
		"width_mult": spec["width_mult"], "reach": spec["reach_base"], "breaks_props": spec["breaks_props"],
		"air_lock_overpen": spec["air_lock_overpen"], "overpenetrate": spec["overpenetrate"],
		"breached_props": breached_props, "heat_seam": bool(shot_desc.get("heat_seam", false)),
		"breech_primed": bool(shot_desc.get("breech_primed", false))}
	ctx.events.shot_fired.emit(weapon, muzzle, end)


func _lane_base_damage(p: Pattern, shot_desc: Dictionary) -> float:
	if shot_desc.has("damage"):
		return float(shot_desc["damage"])
	if p != null and p.trigger == Pattern.TRIGGER_HOLD_AUTO:
		return p.damage
	return Weapons.LANE_DAMAGE


func _lane_fire_spec(weapon: String, shot_desc: Dictionary, source: String) -> Dictionary:
	var p: Pattern = combat.pattern_of(weapon)
	var has_lock := shot_desc.has("damage")
	var damage := _lane_base_damage(p, shot_desc)
	var reach_base: float = float(shot_desc.get("reach", Weapons.CANNON_LANE_REACH)) if has_lock else Weapons.CANNON_LANE_REACH
	var width_mult: float = float(shot_desc.get("width_mult", 1.0)) if has_lock else 1.0
	var is_w := source == "weapon"
	var air_lock_overpen: bool = is_w and bool(shot_desc.get("air_lock_overpen", false))
	if is_w:
		var turn := lane_turn()
		damage *= turn.x
		width_mult *= turn.y
		reach_base *= turn.z
	var feel: WeaponFeelProfile = WeaponFeelRegistry.profile_for(weapon) if is_w else null
	var use_bal := feel != null and bool(feel.recoil_ballistics_enabled)
	var piton_anchored := use_bal and piton_staked() and bool(feel.piton_cancels_recoil)
	if piton_anchored:
		reach_base *= float(feel.piton_reach_mult)
	return {
		"shot_kind": String(shot_desc.get("kind", "plain")), "damage": damage, "reach_base": reach_base, "width_mult": width_mult,
		"pierce": is_w and bool(shot_desc.get("pierce", false)), "air_lock_overpen": air_lock_overpen,
		"overpenetrate": is_w and (bool(shot_desc.get("overpenetrate", false)) or air_lock_overpen),
		"breaks_props": is_w and (bool(shot_desc.get("breaks_props", false)) or air_lock_overpen),
		"feel": feel, "use_bal": use_bal, "piton_anchored": piton_anchored,
	}


func _attach_hooked_forced(entry: Dictionary, h: Node3D) -> void:
	var hooked: Node3D = combat.hooked_foe()
	if ctx.player.kit.hooked and ctx.player.kit.on_body and hooked != null:
		var held: Vector3 = hooked.global_position
		if bool(h.call("contains", Vector3(held.x, float(h.call("ground_at", held)) + 1.0, held.z))) and not bool(h.call("contains", held)):
			var opts: Dictionary = entry["options"]
			opts["forced"] = hooked


func _lane_fx_and_breach(h: Node3D, end: Vector3, shot_kind: String, air_lock_overpen: bool, breaks_props: bool) -> Array[String]:
	var h_centre: Vector3 = h.get("centre")
	var h_heading: Vector3 = h.get("heading")
	var h_half: float = float(h.get("half_width"))
	if shot_kind == WeaponDriver.SHOT_RAIL:
		var side: Vector3 = Vector3.UP.cross(h_heading).normalized() * h_half
		var fx: Effects = combat.effects_host()
		fx.beam(h_centre + side, end + side, ClassDef.CANNON_COLOR, Effects.RING_LIFE)
		fx.beam(h_centre - side, end - side, ClassDef.CANNON_COLOR, Effects.RING_LIFE)
		if air_lock_overpen:
			fx.beam(h_centre, end, Palette.SAND, Effects.RING_LIFE)
	var breached_props: Array[String] = []
	if air_lock_overpen:
		if ctx.destructibles != null and is_instance_valid(ctx.destructibles) and ctx.destructibles.has_method("on_rail_breach"):
			breached_props = ctx.destructibles.call("on_rail_breach",
				h_centre, end, h_half, Weapons.CANNON_AIR_RAIL_MAX_TIER, "cannon_air_rail")
	elif breaks_props:
		for blast: Array in combat.shape_blasts({"kind": "line", "from": h_centre, "to": end, "width": h_half * 2.0}):
			ctx.break_props(blast[0], float(blast[1]), "cannon_rail")
	return breached_props


func _post_lane_weapon_state(source: String, plan: Dictionary, end: Vector3, damage: float) -> void:
	if source != "weapon":
		return
	if String(plan["mutation"]) == "cannon_lane_walk":
		walk = {} if bool(plan["walked"]) else {"end": end, "at": combat.clock_now()}
	clear_paint()
	if bool(combat.knob("lane_kick")):
		ctx.player.push_on(Weapons.KICK_PUSH)
	elif lane_load() >= 1.0 and bool(combat.knob("lane_load")):
		ctx.player.keep_chain()
	lane_rolled = 0.0
	combat.cannon_turns.shot(plan, damage)


func _fire_lane_ordnance(weapon: String, feel: WeaponFeelProfile, shot_desc: Dictionary, shot_kind: String,
		piton_anchored: bool, h: Node3D, muzzle: Vector3, end: Vector3) -> void:
	var heading: Vector3 = h.get("heading")
	var h_len: float = float(h.get("length"))
	var aim_fwd: Vector3 = ctx.aim_forward()
	var fire_dir: Vector3 = aim_fwd.normalized() if aim_fwd.length_squared() > 0.01 else heading
	if not piton_anchored:
		var _kick := combat.apply_weapon_recoil(feel, fire_dir, shot_desc)
	var ord_dir: Vector3 = (end - muzzle).normalized() if end.distance_squared_to(muzzle) > 0.01 else heading
	var mortars: Bolts = combat.bolts_host()
	if shot_kind == WeaponDriver.SHOT_BARRAGE:
		for m_i in 3:
			var spread_a := deg_to_rad(float(m_i - 1) * float(feel.cant_alt_deg))
			var right_b := Vector3.UP.cross(ord_dir).normalized()
			var m_dir := ord_dir.rotated(Vector3.UP, spread_a).rotated(right_b, deg_to_rad(14.0)).normalized()
			var m_dist := h_len * (0.45 + 0.25 * float(m_i))
			mortars.fire({
				"origin": muzzle + Vector3.UP * 0.4, "fired_from": muzzle, "dir": m_dir,
				"speed": float(feel.finisher_muzzle_speed_mps), "max_dist": maxf(m_dist, 4.0),
				"damage": 0.0, "kind": "cannon", "weapon_id": weapon, "radius": 0.28,
				"knock": 8.0 * float(shot_desc.get("knock_mult", 1.0)), "chain_jumps": 0, "chain_range": 0.0, "chain_falloff": 1.0,
				"color": ClassDef.CANNON_COLOR, "wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0,
				"pierce": 0, "source": "weapon", "bits": 0, "width_scale": 1.4,
				"ballistic": true, "gravity": float(feel.finisher_gravity_mps2), "accel": 0.0,
				"min_speed": float(feel.min_speed_mps), "max_speed": float(feel.max_speed_mps),
				"cannon_mortar": true, "mortar_radius": 2.6, "mortar_damage": 0.0,
			})
	else:
		var is_rail := shot_kind == WeaponDriver.SHOT_RAIL
		mortars.fire({
			"origin": muzzle + Vector3.UP * 0.3, "fired_from": muzzle, "dir": ord_dir,
			"speed": float(feel.alt_muzzle_speed_mps) if is_rail else float(feel.muzzle_speed_mps),
			"max_dist": maxf(h_len, 4.0), "damage": 0.0, "kind": "cannon",
			"weapon_id": weapon, "radius": 0.30 if is_rail else 0.24, "knock": 0.0,
			"chain_jumps": 0, "chain_range": 0.0, "chain_falloff": 1.0,
			"color": Palette.SAND if is_rail else ClassDef.CANNON_COLOR,
			"wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0,
			"pierce": int(feel.alt_pierce_bonus) if is_rail else 0, "source": "weapon", "bits": 0,
			"width_scale": 1.9 if is_rail else 1.25, "ballistic": true,
			"gravity": float(feel.alt_gravity_mps2) if is_rail else float(feel.gravity_mps2),
			"accel": float(feel.alt_accel_mps2) if is_rail else float(feel.accel_mps2),
			"min_speed": float(feel.min_speed_mps), "max_speed": float(feel.max_speed_mps),
			"skip_bounces": 0 if is_rail else int(feel.skip_bounces),
			"skip_max_grazing_deg": float(feel.skip_max_grazing_deg),
			"skip_speed_mult": float(feel.skip_speed_mult), "skip_damage_mult": float(feel.skip_damage_mult),
		})


static func walk_extends(mutation: String, walk_state: Dictionary, clock: float) -> bool:
	return mutation == "cannon_lane_walk" and not walk_state.is_empty() and clock - float(walk_state["at"]) <= WALK_WINDOW


# Returns true when piton stake cancels recoil velocity (caller applies set_velocity_now).
func on_dashed(dir: Vector3) -> bool:
	var abilities: AbilityState = ctx.player.abilities
	if String(abilities.cap(AbilityState.MOVEMENT, "family", "")) != "split_lane":
		return false
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else combat.flat_aim()
	var centre: Vector3 = combat.ground_under(ctx.player.ball_position())
	if not combat.cannon_turns.kicked(flat, centre, float(mind_attacks.get("LANE_HALF"))):
		var _committed := commit("split_lane", centre - flat * 10.0, centre, Weapons.RECOIL_REACH,
			Weapons.RECOIL_DAMAGE * combat.cannon_turns.recoil_factor(), "special", false,
			combat.cannon_turns.recoil_marks())
	if piton_staked():
		piton["recoil_cancelled"] = true
		recoil_airborne = false
		recoil_air_grace = 0.0
		last_piton = {"mode": "stake", "at": piton["anchor"], "recoil_cancelled": true, "hits": 0, "walls_broken": []}
		return true
	recoil_airborne = true
	recoil_air_grace = Weapons.CANNON_RECOIL_AIR_GRACE_S
	return false


func plate_geometry(f: float) -> Dictionary:
	return ctx.player.yours({"kind": "cone", "apex": combat.ground_under(ctx.player.ball_position()), "dir": combat.flat_aim(),
		"length": 2.0 * float(mind_attacks.get("PLATE_HALF_BAND")), "half_angle": float(mind_attacks.get("PLATE_HALF_SPAN")), "fill": f})


func fire_plate(f: float, shape: Dictionary) -> void:
	var apex: Vector3 = shape["apex"]
	var dir: Vector3 = shape["dir"]
	var damage := AbilityState.Gauge.scaled(f, Weapons.PLATE_DAMAGE_MIN, Weapons.PLATE_DAMAGE_MAX)
	var _committed := commit("plate", apex + dir * float(mind_attacks.get("PLATE_HALF_BAND")), apex, float(shape["length"]), damage, "special", true)
	combat.last_burst = {"at": apex, "damage": damage * combat.damage_mod(Weapons.CANNON_LANE), "kind": "cannon_plate", "breaks_props": false}


func on_slammed(at: Vector3, strength: float) -> void:
	var abilities: AbilityState = ctx.player.abilities
	if strength < 0.05 or String(abilities.cap(AbilityState.SMASH, "family", "")) != "rush":
		return
	var landing: Vector3 = combat.floor_at(at + Vector3.UP)
	var target: Vector3 = landing + combat.flat_aim() * 6.0
	var best := Weapons.RUSH_REACH
	var candidates: Array = combat.spatial_hash.query_radius(landing, Weapons.RUSH_REACH, 0.5) if combat.spatial_hash.size() > 0 else combat.enemies_pool()
	for enemy: Node3D in candidates:
		if enemy.has_method("is_dead") and bool(enemy.call("is_dead")):
			continue
		var d := Vector2(enemy.global_position.x - landing.x, enemy.global_position.z - landing.z).length()
		if d <= best:
			best = d
			target = enemy.global_position
	var _committed := commit("rush", target, landing, Weapons.RUSH_REACH, Weapons.RUSH_DAMAGE * clampf(strength, 0.5, 1.5), "drop_or_slam")
	var from_recoil_surf := recoil_airborne or recoil_air_grace > 0.0
	recoil_airborne = false
	recoil_air_grace = 0.0
	if from_recoil_surf and String(abilities.cap(AbilityState.MOVEMENT, "family", "")) == "split_lane":
		abilities.grant(AbilityState.MOVEMENT)
		combat.effects_host().ring(landing, 3.0, Palette.ANCIENT)
		last_recoil_reset = {"at": landing, "clock": combat.clock_now()}
	if wake_follows("drop_or_slam", String(abilities.cap(AbilityState.SMASH, "mutation", ""))):
		_lay_wake(landing)


static func wake_follows(source: String, mutation: String) -> bool:
	return source == "drop_or_slam" and mutation == "cannon_rush_wake"


func track_wake() -> void:
	var abilities: AbilityState = ctx.player.abilities
	if String(abilities.cap(AbilityState.SMASH, "mutation", "")) != "cannon_rush_wake":
		if not wake.is_empty():
			wake.clear()
		return
	if ctx.player.kit.slamming:
		if wake.is_empty() or float(wake["until"]) < INF:
			wake = {"from": ctx.player.ball_position(), "until": INF}
	elif not wake.is_empty() and float(wake["until"]) == INF:
		wake["until"] = combat.clock_now() + WAKE_GRACE


func _lay_wake(landing: Vector3) -> void:
	var held := wake
	wake = {}
	if held.is_empty() or combat.clock_now() > float(held["until"]):
		return
	var from: Vector3 = held["from"]
	var back := Vector3(from.x - landing.x, 0.0, from.z - landing.z)
	back = back.normalized() if back.length() >= WAKE_MIN_TRAVEL else -combat.flat_aim()
	var reach: float = Weapons.CANNON_LANE_REACH * ctx.tuning.mod("weapon_range")
	var _committed := commit("lane", landing + back * 10.0, landing, reach, Weapons.LANE_DAMAGE * WAKE_DAMAGE, "item_proc")


func audio() -> Node:
	var presentation: Object = ctx.root.get("presentation")
	if presentation == null:
		return null
	var snd: Node = presentation.get("audio")
	return snd


func _note(entry: Dictionary) -> void:
	var snd: Node = audio()
	if snd != null:
		var kind: String = {"weapon": "cannon_weapon", "line": "cannon_line_live", "drop_or_slam": "cannon_smash"}.get(entry["source"], "cannon_live")
		var opts: Dictionary = entry["options"]
		if String(entry["family"]) == "split_lane" and String(entry["source"]) == "special" and not opts.has("budget"):
			kind = "cannon_recoil"
		snd.call("cannon_family", String(entry["family"]), false, kind)


func line_geometry(fraction: float) -> Dictionary:
	var kit := ctx.player.kit
	var ball: Vector3 = ctx.player.ball_position()
	var from: Vector3 = combat.ground_under(ball)
	var flat_aim: Vector3 = combat.flat_aim()
	var dir := flat_aim
	var lane_half := float(mind_attacks.get("LANE_HALF"))
	var ahead := Weapons.CANNON_LANE_REACH - lane_half
	if kit.hooked and kit.on_body:
		var to_body := Vector3(kit.anchor.x - ball.x, 0.0, kit.anchor.z - ball.z).normalized()
		dir = to_body if to_body.length() >= 0.01 else flat_aim
		ahead = Vector2(kit.anchor.x - ball.x, kit.anchor.z - ball.z).length() + Weapons.LANE_CHARGE_PAST
	elif kit.hooked:
		var fl: Variant = floor_below(kit.anchor)
		if fl != null:
			from = fl
			var normal: Vector3 = kit.anchor_normal
			if absf(normal.y) < 0.7 and Vector2(normal.x, normal.z).length() > 0.01:
				dir = Vector3(normal.x, 0.0, normal.z).normalized()
		else:
			var to_anchor := Vector3(kit.anchor.x - ball.x, 0.0, kit.anchor.z - ball.z).normalized()
			dir = to_anchor if to_anchor.length() >= 0.01 else flat_aim
	return ctx.player.yours({"kind": "line", "from": from, "to": from + dir * ahead,
		"full_to": from + dir * ahead, "width": lane_half * 2.0, "fill": fraction})


func line_body(target: Node3D, fraction: float, mult: float) -> void:
	line_fire(fraction, mult, target)


func line_world(anchor: Vector3, fraction: float, mult: float) -> void:
	line_fire(fraction, mult, null)
	arm_piton(anchor, ctx.player.kit.anchor_normal, mult)


func line_fire(fraction: float, mult: float, target: Node3D) -> void:
	var shape := line_geometry(fraction)
	var from: Vector3 = shape["from"]
	var to: Vector3 = shape["to"]
	var _committed := commit("lane", to, from, from.distance_to(to) + float(mind_attacks.get("LANE_HALF")),
		Weapons.LANE_CHARGE_DAMAGE * mult, "line", false,
		{"warn": Weapons.LANE_CHARGE_WARN, "live": Weapons.LANE_CHARGE_LIVE,
		"from": from, "dir": (to - from).normalized(), "ahead": from.distance_to(to), "forced": target,
		"discovery": "cannon_lane_charge"})
	var snd: Node = audio()
	if snd != null:
		snd.call("cannon_line", ctx.player.chain.combo)


func floor_below(at: Vector3) -> Variant:
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.1,
		at - Vector3.UP * Weapons.VOID_DROP, Augments.WORLD_MASK))
	if hit.is_empty():
		return null
	var normal: Vector3 = hit["normal"]
	return hit["position"] if normal.y >= 0.7 else null


func recital(family: String, at: Vector3) -> void:
	var clock: float = combat.clock_now() if combat != null else 0.0
	if clock - recital_at > Weapons.RECITAL_SECONDS:
		recital_index = 0
	var families: Array = mind_attacks.get("FAMILIES")
	if family == String(families[recital_index]):
		if recital_index == 0:
			recital_at = clock
		recital_index += 1
	elif family == "lane":
		recital_at = clock
		recital_index = 1
	else:
		recital_index = 0
	if recital_index == families.size():
		recital_index = 0
		if combat != null:
			combat.discover("cannon_recital", at)
		if ctx != null:
			var snd: Node = audio()
			if snd != null:
				snd.call("cannon_motif", "cannon_recital", true)


func set_piece_hit(enemy: Node3D, damage: float, at: Vector3, landing: bool, mortar: bool, budget: Dictionary) -> float:
	if combat.has_posture_hook(enemy):
		if landing and bool(enemy.call("staggered")):
			return combat.ult_hit_target(enemy, "ultimate", damage, at, true)
		var judged: Dictionary = enemy.call("judge_hit", "slam" if landing else "cannon",
			damage if landing else damage * Ultimate.WARDEN_VOLLEY, landing, 0)
		var id := enemy.get_instance_id()
		var spent := float(budget.get(id, 0.0))
		judged["gain"] = minf(float(judged.get("gain", 0.0)), maxf(0.0, Ultimate.cap_for_warden(enemy) - spent))
		judged["shatter"] = false
		judged["crack"] = false
		budget[id] = spent + float(judged["gain"])
		combat.apply_posture_hit(enemy, judged)
		combat.effects_host().spark(enemy.global_position + Vector3.UP, Palette.SLATE)
		return 0.0
	return combat.ult_hit_target(enemy, "slam" if mortar and landing else "ultimate", damage, at, landing)


func is_recoil_airborne() -> bool:
	if not recoil_airborne or ctx == null or ctx.player == null:
		return false
	return not ctx.player.state.grounded or recoil_air_grace > 0.0


func step_recoil_airborne(delta: float) -> void:
	if recoil_air_grace > 0.0:
		recoil_air_grace = maxf(0.0, recoil_air_grace - delta)
	if recoil_airborne and recoil_air_grace <= 0.0 and ctx != null and ctx.player != null and ctx.player.state.grounded and not ctx.player.kit.slamming:
		recoil_airborne = false


func on_grapple_fired(anchor: Vector3) -> void:
	if ctx == null or ctx.player == null or ctx.player.abilities == null:
		return
	var abilities: AbilityState = ctx.player.abilities
	if abilities.id_of(AbilityState.LINE) != "cannon_lane_charge":
		return
	var kit := ctx.player.kit
	if kit.hooked and not kit.on_body:
		arm_piton(anchor, kit.anchor_normal, ctx.player.chain.multiplier())


func arm_piton(anchor: Vector3, normal: Vector3, mult := 1.0) -> void:
	piton = {
		"anchor": anchor, "normal": normal, "staked": true, "mult": maxf(mult, 1.0),
		"recoil_cancelled": false, "armed_at": combat.clock_now() if combat != null else 0.0,
	}
	last_piton = {"mode": "stake", "at": anchor, "recoil_cancelled": false, "hits": 0, "walls_broken": []}


func piton_staked() -> bool:
	return not piton.is_empty() and bool(piton.get("staked", false)) \
		and ctx != null and ctx.player != null and ctx.player.kit.hooked and not ctx.player.kit.on_body


func step_piton() -> void:
	if piton.is_empty():
		return
	var kit := ctx.player.kit
	if not kit.hooked or kit.on_body:
		if String(kit.line_end) == "reset":
			piton = {}
		else:
			var _breach := detonate_piton()


func detonate_piton() -> Dictionary:
	if piton.is_empty():
		return {}
	var held := piton
	piton = {}
	var anchor: Vector3 = held["anchor"]
	var mult: float = float(held.get("mult", 1.0))
	var radius := Weapons.CANNON_PITON_BREACH_RADIUS
	var broken: Array[String] = []
	if ctx.destructibles != null and is_instance_valid(ctx.destructibles) and ctx.destructibles.has_method("on_piton_breach"):
		broken = ctx.destructibles.call("on_piton_breach", anchor, radius, Weapons.CANNON_PITON_MAX_TIER, "cannon_piton_breach")
	var dmg: float = Weapons.CANNON_PITON_BREACH_DAMAGE * mult * combat.damage_mod(Weapons.CANNON_LANE)
	var hits := 0
	var candidates: Array = combat.spatial_hash.query_radius(anchor, radius, 2.5) if combat.spatial_hash.size() > 0 else combat.enemies_pool()
	for enemy: Node3D in candidates:
		if DamageDoor.dead(enemy) or not combat.in_ring_target(anchor, radius, enemy):
			continue
		combat.hit_target(enemy, "cannon", dmg, enemy.global_position - anchor, Weapons.CANNON_PITON_BREACH_KNOCK, "", "special")
		hits += 1
	var fx: Effects = combat.effects_host()
	fx.ring(anchor, radius, Palette.ANCIENT)
	fx.spark(anchor + Vector3.UP * 0.4, Palette.SAND)
	last_piton = {
		"mode": "breach", "at": anchor, "radius": radius, "hits": hits, "damage": dmg,
		"walls_broken": broken, "recoil_cancelled": bool(held.get("recoil_cancelled", false)),
	}
	return last_piton

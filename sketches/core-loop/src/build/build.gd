extends Node

const Companion := preload("res://src/core/companion.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const CalledShot := preload("res://src/build/called_shot.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const HullMark := preload("res://src/world/hull_mark.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const ElementField := preload("res://src/build/element_field.gd")
const Elements := preload("res://src/build/elements.gd")
const Accretion := preload("res://src/build/accretion.gd")
const Parts := preload("res://src/build/parts.gd")
const HotwireRules := preload("res://src/build/hotwire_rules.gd")
const Synergies := preload("res://src/build/synergies.gd")
const StatCache := preload("res://src/build/stat_cache.gd")
const Palette := preload("res://src/core/palette.gd")
const Triggers := preload("res://src/build/triggers.gd")
const ItemEffects := preload("res://src/build/item_effects.gd")
const RunClock := preload("res://src/build/run_clock.gd")
const Shop := preload("res://src/build/shop.gd")
const Lanes := preload("res://src/build/lanes.gd")
const RunState := preload("res://src/core/run_state.gd")
const BuffLedger := preload("res://src/core/buff_ledger.gd")
const Relics := preload("res://src/build/relics.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ActiveOffers := preload("res://src/combat/actives/active_offers.gd")
const MakerBonuses := preload("res://src/build/maker_bonuses.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Panels := preload("res://src/build/panels.gd")
const PanelShell := preload("res://src/build/panel_shell.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const Consumables := preload("res://src/build/consumables.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")


const GATE_CHOICES := 2
const SHELL_SCRAP_PER_HP := 5.0
const SHELL_AIR_FACTOR := 0.75
const RIVETED_SHELL := "riveted_shell"
const RIVETED_ARMOUR := HotwireRules.RIVETED_ARMOUR
const RIVETED_AIR_FACTOR := HotwireRules.RIVETED_AIR_FACTOR
const SHELL_VAULT_WINDOW := 2.0
const SHELL_AIR_FACTOR_VAULT := 1.25
const SHELL_AIR_FACTOR_SPRINT := 1.0
signal shell_air_changed(factor: float, rose: bool)
signal set_completed(set_id: String, title: String, text: String, color: Color)
const PARTICIPANTS := ["player"]
const LEVEL_NAMES := ["", "II", "III"]
const FROST_TRAIL := 0.7
const PUFF_EVERY := 3
const ARC_RADIUS := 8.0
const ARC_DAMAGE := 18.0
const REFREEZE_RING := 4.0
const WARDEN_LINE := 20.0
const ROD_REACH := 12.0
const ROD_DAMAGE := 10.0
const ROD_PER_SECOND := 6.0
const TESLA_REACH := 12.0
const TESLA_DAMAGE := 12.0
const TESLA_EVERY := 0.5
const TESLA_TARGETS := 2
const WRECK_RADIUS := 6.0
const SYNERGY_KIND := "synergy"
const SYNERGY_PUNCH := 1.2
const WRECK_FORCE := 18.0
const SHRAPNEL_RADIUS := 6.0
const SHRAPNEL_FORCE := 14.0
const SHRAPNEL_TARGETS := 3
const SHRAPNEL_PER_SECOND := 6.0
const GLACIER_IMPACT := 9.0
const GLACIER_RADIUS := 5.0
const PINWHEEL_RADIUS := 4.5
const PINWHEEL_FORCE := 10.0
const PINWHEEL_EVERY := 0.3
const PINWHEEL_TIER := 2
const PINWHEEL_TARGETS := 4

var ctx
var scrap
var gates
var fabricators
var field
var accretion
var panel_shell
var dropper = Panels.Dropper.new()
var panel_rng := RandomNumberGenerator.new()
var scrap_rng := RandomNumberGenerator.new()
var chain_rng := RandomNumberGenerator.new()
var _vaults_paid := 0
var _overtimes_paid := 0
var called_shot: Node3D
var panel_overflow := 0
var panel_effective := {}
var _stage_dry := 0
var _no_cells_logged := {}
var _caches_pending := false
var _caches_wait := 0
var _cache_spots: Array = []
var kill_log: Array = []
const KILL_LOG_CAP := 4000
var _woken := {}
var _sets_fresh: Array = []
var sheet
var stat_cache = StatCache.new()
var _shot_masks: Array = []
var _shot_by_live := {}
var bus
var effects
var clock
var shop
var lanes
var makers
var _next_modifiers := {}
var _offered := {}
var loot_rng := RandomNumberGenerator.new()
const LOOT_SEED := 20260927
var _active_proc_part := ""
var _last_strike_kind := ""
var _last_smash_frame := -1
var _lent_ef_frame := -1
var _lent_ef_seen := {}
var _speed_tier := 0
var _redraw_defer := false
var _redraw_dirty := false
var _redraw_force := true
var _redraw_queued := false
var _recompute_parts_sig: Array = []
var _recompute_tier := -1
var _recompute_shot_mask := -1
var _recompute_table = null
var _recompute_player = null
var _recompute_class_def = null
var _mass_hp := 0.0

var _trail := 0.0
var _trail_ticks := 0
var _slams: Array[Dictionary] = []
var _rams: Array[Vector3] = []
var _kills: Array[Vector3] = []
var _pending_synergy_strikes: Array = []
var _landings: Array[float] = []
var _shots: Array[Vector3] = []
var _rod_budget := ROD_PER_SECOND
var _shrapnel_budget := SHRAPNEL_PER_SECOND
var _shell_window := 0.0
var _air_seen := 0.0
var _air_rest := 0.0
var _sprint_seen := false
var _glide_seen := false
var _hotwire_id := ""
var _hotwire_state := ""
var _hotwire_spent := false
var _hotwire_world := 1
var _tread_recovery := 0.0
var _tread_frame := -1
var _tread_kind := ""
var _tread_hits: Array[Dictionary] = []
var tread_fires := 0
var _tesla_clock := 0.0
var _pinwheel_clock := 0.0
var _pinwheel_cut := {}
const WRECK_TARGETS := 4
const GLACIER_TARGETS := 4
const ROD_STRIKE_BATCH := 1
const ARC_TARGETS := 6
const HORDE_BUS_ROOT_BUDGET := 14
const HORDE_BUS_STEADY_ROOTS := 1
const HORDE_BUS_EVENT_BUDGET := 22
const HORDE_BUS_STEADY_EVENTS := 2
const HORDE_BUS_BACKLOG_EVENTS := 28
const HORDE_SLAM_BUDGET := 2
const HORDE_SYNERGY_STRIKE_BUDGET := 9
const HORDE_SYNERGY_STEADY_BUDGET := 1
var _horde_redraw_tick := -100
const HORDE_RAM_BUDGET := 1
const HORDE_KILL_BUDGET := 1
const HORDE_LAND_BUDGET := 1
var _pending_rod_shots := 0
var _pending_cogs := 0
var _cog_defer_streak := 0
var _horde_pickup_count := 0
var _horde_pickup_at := Vector3.ZERO
var _horde_pickup_lent := false
var _lenticular_state := {}
var _live: Array = []
var _discovered := {}
var _armed := {}
var _fired := {}
var _found := {}
var _declared := false


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "Build"
	Synergies.table = ctx.stages
	sheet = stat_cache.sync([])
	scrap = ScrapField.new()
	scrap.name = "Scrap"
	ctx.root.add_child(scrap)
	scrap.setup()
	gates = RewardGates.new()
	gates.name = "RewardGates"
	ctx.root.add_child(gates)
	gates.setup(ctx.terrain)
	called_shot = CalledShot.new()
	ctx.root.add_child(called_shot)
	called_shot.setup(ctx)
	gates.mark_for = offer_mark
	gates.active_row = _active_row
	gates.playing = func() -> bool: return ctx.flow == null or ctx.flow.in_play()
	gates.chosen.connect(_on_gate_chosen)
	fabricators = Fabricators.new()
	fabricators.name = "Fabricators"
	ctx.root.add_child(fabricators)
	fabricators.mark_for = offer_mark
	field = ElementField.new()
	field.name = "ElementField"
	ctx.root.add_child(field)
	field.setup(ctx)
	if ctx.terrain != null and ctx.terrain.has_method("register_with_field"):
		ctx.terrain.register_with_field(field)
	field.resolved.connect(_on_element_resolved)
	field.fused.connect(_on_fused)
	field.extended_fused.connect(_on_fused)
	accretion = Accretion.new()
	ctx.player.roll_node().add_child(accretion)
	accretion.setup()
	panel_shell = PanelShell.new()
	ctx.player.roll_node().add_child(panel_shell)
	panel_shell.warm_views()
	bus = Triggers.Bus.new()
	effects = ItemEffects.new(self)
	clock = RunClock.new()
	shop = Shop.new(ctx, self)
	lanes = Lanes.new()
	makers = MakerBonuses.new(self)
	ctx.build = self
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.stage_content_cleared.connect(_on_stage_content_cleared)
	ctx.events.enemy_killed.connect(_on_enemy_killed)
	ctx.events.flow_changed.connect(_on_flow_changed)
	ctx.events.part_gained.connect(_on_part_gained)
	ctx.events.part_gained.connect(_on_relic_gained)
	ctx.events.panel_gained.connect(func(_id: String, _count: int, _at: Vector3, _jackpot: bool):
		if _defer_panel_recompute:
			_panel_recompute_dirty = true
		else:
			recompute())
	ctx.events.scrap_collected.connect(_on_scrap_collected)
	ctx.events.milestone_won.connect(_on_milestone_won)
	ctx.events.dashed.connect(_on_dashed)
	ctx.events.slammed.connect(_on_slammed)
	ctx.events.landed.connect(_on_landed)
	ctx.events.enemy_struck.connect(_on_enemy_struck)
	ctx.events.shot_fired.connect(_on_shot_fired)
	ctx.events.run_started.connect(_on_run_started)
	ctx.events.scrap_lost.connect(_on_scrap_lost)
	ctx.events.line_state_changed.connect(_on_line_state)
	ctx.run.armor_hit.connect(_on_armor_hit)
	if ctx.run.has_signal("curses_changed"):
		ctx.run.curses_changed.connect(func(_total: int, _key: String): sync_curses())
	ctx.run.death_save_hook = effects.death_save_hull
	_sync_scrap_flags()
	ctx.events.heft_class_changed.connect(func(_c: int, _h: float):
		_redraw_force = true
		_redraw())
	_connect_triggers()
	ctx.events.beacon_unsealed.connect(func(_stage: int): clock.warden_broken())
	ctx.events.warden_engaged.connect(func(_stage: int): clock.warden_engaged())
	ctx.events.beacon_unsealed.connect(_on_warden_broken_hotwire)
	ctx.events.beacon_unsealed.connect(func(_stage: int): HullMark.lift(ctx.run))
	ctx.events.enemy_struck.connect(_on_tread_struck)
	ctx.events.player_died.connect(func(): shop.note_death(ctx.run.cogs))
	ctx.events.core_gained.connect(_on_core_gained)
	ctx.events.activity_done.connect(func(_id: String, at: Vector3): Companion.on_yard_cleared(ctx.run, ctx.spawner, at))
	ctx.events.stage_cleared.connect(_on_stage_cleared_contracts)
	ctx.events.world_fact.connect(_on_world_fact_overrides)
	makers.setup()
	if _codex() != null and not _declared:
		_declare()


func pattern_level(pattern_id: String) -> int:
	return sheet.pattern_level(pattern_id)


func patterns() -> Dictionary:
	return sheet.patterns.duplicate()


func has_transformer(transformer_id: String) -> bool:
	return not sheet.transformers.is_empty() and transformer_id in sheet.transformers


func weapon_mod(key: String) -> float:
	return sheet.mod(key)


func punch_bonus() -> float:
	return sheet.punch


func panel_punch() -> float:
	return sheet.panel_punch


func shot_bits() -> int:
	return int(_shot_fold()["bits"]) if _weapon_fires_bolts() else 0


func dropped_shot_bits() -> Array:
	return ShotBits.names(int(_shot_fold()["dropped"])) if _weapon_fires_bolts() else []


func _shot_fold() -> Dictionary:
	var live_mask := int(ctx.tuning.f("shot_bits_live"))
	if not _shot_by_live.has(live_mask):
		_shot_by_live[live_mask] = ShotBits.shot(_shot_masks.map(func(mask: int) -> int: return ShotBits.live(mask, live_mask)))
	return _shot_by_live[live_mask]


func _weapon_fires_bolts() -> bool:
	var abilities = ctx.player.get("abilities") if ctx.player != null else null
	return abilities == null or bool(abilities.cap(AbilityState.WEAPON, "bolts", true))


func _fold_shot_masks() -> void:
	_shot_masks = []
	for part_id in ctx.run.parts:
		var d: Resource = Parts.def(part_id)
		if d != null:
			_shot_masks.append(int(d.bits))
	_shot_by_live = {}


func active_synergies() -> Array:
	return sheet.synergies.duplicate()


func power() -> float:
	return sheet.power()


func part_info(part_id: String) -> Dictionary:
	var d: Resource = Parts.def(part_id)
	if d == null:
		return {"id": part_id, "name": Parts.display_name(part_id)}
	return {"id": d.id, "name": d.display_name, "verb": d.verb, "text": d.text, "punch": d.punch,
		"tags": d.tags, "rarity": d.rarity, "tier": d.tier, "family": d.family}


func codex_declarations() -> Array:
	var cards: Array = Synergies.declarations(func(maker: String) -> String: return String(MakerSets.SETS.get(maker, {}).get("name", maker)))
	for entry in Lanes.ENTRIES:
		cards.append(entry.duplicate())
	return cards


func discovered() -> Array:
	return _discovered.keys()


func found() -> Array:
	return _found.values()


func is_known(synergy_id: String) -> bool:
	var codex = _codex()
	if codex != null and codex.known(synergy_id):
		return true
	return _discovered.has(synergy_id)


func apply_element(element_id: String, at: Vector3, source := "") -> Dictionary:
	return field.apply(element_id, at, source)


func material_at(point: Vector3) -> Dictionary:
	return field.material_at(point)


func register_material(material_id: String, provider: Callable) -> void:
	field.register_material(material_id, provider)


static func resolve(element_id: String, material_id: String) -> Dictionary:
	return Elements.resolve(element_id, material_id)


func offer_mark(part_id: String) -> String:
	var held: Array = ctx.run.parts
	var completes := Parts.completed_by(part_id, held)
	if completes != "":
		return "* completes %s *" % String(Synergies.row_any(completes).get("name", completes))
	var level := Parts.level_of(part_id, held)
	if level > 0 and level < LEVEL_NAMES.size():
		return "* level %s *" % LEVEL_NAMES[level]
	var starts := Parts.started_by(part_id, held) if has_perk("lens") else ""
	if starts != "":
		return "* starts %s *" % String(Synergies.row_any(starts).get("name", starts))
	return ""


func enemies_near(at: Vector3, radius: float, count: int) -> Array[Node3D]:
	return _enemies_near(at, radius, count)


func item_hit(enemy: Node3D, damage: float, element := "", source_part := "") -> void:
	if not is_instance_valid(enemy) or damage <= 0.0:
		return
	var prev_part := _active_proc_part
	if source_part != "":
		_active_proc_part = source_part
	var at := enemy.global_position
	_strike(enemy, SYNERGY_KIND, damage * sheet.mod("weapon_damage") * damage_mult())
	if element != "":
		field.apply(element, at, "item")
	_active_proc_part = prev_part


func item_procs() -> Dictionary:
	return effects.procs.duplicate()


func maker_counts() -> Dictionary:
	makers.refresh()
	return makers.counted.duplicate()


func maker_bonuses() -> Array:
	makers.refresh()
	return makers.live.duplicate()


func maker_fires_twice() -> bool:
	return makers.fires_twice()


func trigger_stats() -> Dictionary:
	return {"passes": bus.passes, "fired": bus.fired.duplicate(), "refused": bus.refused,
		"max_same_kind": bus.max_same_kind, "leaked": bus.leaked(),
		"depth_capped": bus.depth_capped, "budget_capped": bus.budget_capped,
		"duplicate_refused": bus.duplicate_refused, "max_depth_seen": bus.max_depth_seen,
		"last_pass_events": bus.last_pass_events}


func has_perk(perk: String) -> bool:
	return effects.perks.has(perk)


func set_modifiers(chosen: Dictionary) -> void:
	_next_modifiers = chosen.duplicate()


func run_tags() -> Array:
	return clock.tags()


func scrapless() -> bool:
	return clock.on(RunClock.SCRAPLESS)


func clock_record() -> Dictionary:
	return clock.record(has_perk("par"))


func clock_paused() -> bool:
	return shop.clock_paused()


func _refresh_seams() -> void:
	var spawner = ctx.spawner
	var patterns: PackedStringArray = spawner.transformer_ids() if spawner != null and spawner.has_method("transformer_ids") else PackedStringArray()
	Parts.seams = {
		"spawner.extend_cloak": spawner != null and spawner.has_method("extend_cloak"),
		"spawner.fan_spread": "fan_spread" in patterns,
		"spawner.helix_drill": "helix_drill" in patterns,
		"player.set_vault_cooldown_scale": ctx.player.has_method("set_vault_cooldown_scale"),
		"player.set_vault_charges": ctx.player.has_method("set_vault_charges"),
	}


func _post(kind: int, source: String, proc: float, at: Vector3, enemy: Node3D = null, amount := 0.0,
		origin_part := "", extra_context: Dictionary = {}) -> void:
	if proc <= 0.0:
		return
	var flow = ctx.get("flow") if ctx != null else null
	if flow != null and not flow.in_play():
		return
	bus.post(Triggers.Commitment.new(kind, source, proc, at, enemy, amount, 0, origin_part, extra_context))
	if _has_any_lenticular and not bus.in_pass and source != "lenticular" and source != "lenticular_bond":
		_post_lenticular_commitments(kind, at, enemy)


func _lenticular_held() -> Array:
	var held: Array = []
	var run = ctx.get("run") if ctx != null else null
	if run == null:
		return held
	held.append_array(run.parts)
	held.append_array(run.panels)
	for slot in run.relics:
		var rid := String(run.relics[slot])
		if rid != "" and not rid in held:
			held.append(rid)
	return held


func dispatch_lenticular_bus(kind: int, at := Vector3.ZERO) -> int:
	var run = ctx.get("run") if ctx != null else null
	if bus == null or bus.in_pass or run == null:
		return 0
	return Parts.apply_lenticular_bus(bus, _lenticular_held(), field, run, kind, at, loot_rng, _lenticular_state)


var _lenticular_cache_dirty := true
var _lenticular_parts_n := -1
var _lenticular_panels_n := -1
var _lenticular_relics_n := -1
var _lenticular_muts_by_trig := {}
var _lenticular_bonds_by_trig := {}
var _lenticular_muts_by_kind: Array = []
var _lenticular_mut_meta_by_kind: Array = []
var _lenticular_bonds_by_kind: Array = []
var _lenticular_batch_ctx_by_kind: Array = []
var _has_any_lenticular := false
var _has_lightning_rod := false
var _has_tesla_pylon := false
var _has_pinwheel := false
var _has_shrapnel_bloom := false
var _has_wrecking_ball := false
var _has_glacier_hull := false
var _has_storm_lattice := false
var _has_linked_spiral := false
var _has_elements_shot := false
var _defer_panel_recompute := false
var _panel_recompute_dirty := false
var _eligible_scratch: Array = []
var _director_cached = null
var _run_cached = null
var _stage_pay_stage := -1
var _stage_pay_cached := 1.0
var _horde_loot_accum := 0.0
var _lenticular_tag_set := {}
var _lenticular_bond_tag_set := {}
var _lent_applied_elems := {}


var _lenticular_panel_set := {}


func _sync_lenticular_cache(run) -> void:
	var pn: int = run.parts.size()
	var pan: int = run.panels.size()
	var rn: int = run.relics.size()
	if not _lenticular_cache_dirty and pn == _lenticular_parts_n and rn == _lenticular_relics_n:
		if pan == _lenticular_panels_n:
			return
		var new_panel := false
		for pid in run.panels:
			if not _lenticular_panel_set.has(pid):
				new_panel = true
				break
		if not new_panel:
			_lenticular_panels_n = pan
			return
	_lenticular_cache_dirty = false
	_lenticular_parts_n = pn
	_lenticular_panels_n = pan
	_lenticular_relics_n = rn
	_lenticular_panel_set.clear()
	for pid in run.panels:
		_lenticular_panel_set[pid] = true
	_lenticular_muts_by_trig.clear()
	_lenticular_bonds_by_trig.clear()
	_has_any_lenticular = false
	var kind_count := Triggers.Kind.size()
	if _lenticular_muts_by_kind.size() != kind_count:
		_lenticular_muts_by_kind.resize(kind_count)
		_lenticular_mut_meta_by_kind.resize(kind_count)
		_lenticular_bonds_by_kind.resize(kind_count)
		_lenticular_batch_ctx_by_kind.resize(kind_count)
	for k in kind_count:
		_lenticular_muts_by_kind[k] = []
		_lenticular_mut_meta_by_kind[k] = []
		_lenticular_bonds_by_kind[k] = []
		_lenticular_batch_ctx_by_kind[k] = {}
	var held := _lenticular_held()
	if held.is_empty():
		return
	for m in Parts.active_lenticular_mutations(held):
		var t := String(m.get("trigger", ""))
		if t != "":
			if not _lenticular_muts_by_trig.has(t):
				_lenticular_muts_by_trig[t] = []
			(_lenticular_muts_by_trig[t] as Array).append(m)
			_has_any_lenticular = true
	for bond in Parts.active_pair_bonds(held):
		var t := String(bond.get("trigger", ""))
		if t != "":
			if not _lenticular_bonds_by_trig.has(t):
				_lenticular_bonds_by_trig[t] = []
			(_lenticular_bonds_by_trig[t] as Array).append(bond)
			_has_any_lenticular = true
	for k in kind_count:
		var tname := Triggers.name_of(k)
		if _lenticular_muts_by_trig.has(tname):
			var muts_k: Array = _lenticular_muts_by_trig[tname]
			_lenticular_muts_by_kind[k] = muts_k
			var metas_k: Array = []
			for m_raw in muts_k:
				var ms := m_raw as Dictionary
				var pid := String(ms.get("part_id", ""))
				var elem := String(ms.get("element", ""))
				metas_k.append({
					"dmg": float(ms.get("damage", 0.0)),
					"elem": elem,
					"pid": pid,
					"fk": "frost:%.2f" % float(ms.get("radius_m", 2.0)) if elem == "frost" else elem,
					"is_bus": String(ms.get("hook", "")) == "trigger_bus",
					"flash_id": "lenticular_" + pid,
					"flash_icon": "el_" + elem if elem != "" else "cat_offense",
					"flash_life": clampf(float(ms.get("duration_s", 1.2)), 0.4, 2.5),
					"name": String(ms.get("name", "")),
					"last_gen": -1,
					"last_id": 0,
					"last_t": -1.0,
				})
			_lenticular_mut_meta_by_kind[k] = metas_k
		if _lenticular_bonds_by_trig.has(tname):
			_lenticular_bonds_by_kind[k] = _lenticular_bonds_by_trig[tname]
		var n_m: int = (_lenticular_muts_by_kind[k] as Array).size()
		var n_b: int = (_lenticular_bonds_by_kind[k] as Array).size()
		if n_m + n_b == 1:
			if n_m == 1:
				_lenticular_batch_ctx_by_kind[k] = {"lenticular_spec": _lenticular_muts_by_kind[k][0], "out": _lenticular_state}
			else:
				_lenticular_batch_ctx_by_kind[k] = {"pair_bond_spec": _lenticular_bonds_by_kind[k][0], "out": _lenticular_state}
		else:
			_lenticular_batch_ctx_by_kind[k] = {
				"lenticular_muts": _lenticular_muts_by_kind[k],
				"lenticular_mut_metas": _lenticular_mut_meta_by_kind[k],
				"lenticular_bonds": _lenticular_bonds_by_kind[k],
				"out": _lenticular_state,
			}


func _post_lenticular_commitments(kind: int, at: Vector3, enemy: Node3D = null) -> void:
	var run = ctx.get("run") if ctx != null else null
	if bus == null or run == null:
		return
	_sync_lenticular_cache(run)
	if not _has_any_lenticular or kind < 0 or kind >= _lenticular_muts_by_kind.size():
		return
	var muts: Array = _lenticular_muts_by_kind[kind]
	var bonds: Array = _lenticular_bonds_by_kind[kind]
	if muts.is_empty() and bonds.is_empty():
		return
	if muts.size() + bonds.size() == 1:
		var single_ctx: Dictionary = _lenticular_batch_ctx_by_kind[kind]
		if not muts.is_empty():
			var m: Dictionary = muts[0]
			bus.post(Triggers.Commitment.new(kind, "lenticular", 1.0, at, enemy, float(m.get("damage", 0.0)), 0, String(m.get("part_id", "")), single_ctx))
		else:
			var bond: Dictionary = bonds[0]
			bus.post(Triggers.Commitment.new(kind, "lenticular_bond", 1.0, at, enemy, 0.0, 0, String(bond.get("id", "")), single_ctx))
		return
	var batch_ctx: Dictionary = _lenticular_batch_ctx_by_kind[kind]
	bus.post(Triggers.Commitment.new(kind, "lenticular", 1.0, at, enemy, 0.0, 0, "", batch_ctx))


func _on_lenticular_spec_resolved(c: Triggers.Commitment, spec: Dictionary, buffs_in = null, meta: Dictionary = {}, elem_already_applied := false, do_hit := true) -> void:
	if not meta.is_empty():
		var dmg := float(meta["dmg"])
		if do_hit and dmg > 0.0 and c.enemy != null and is_instance_valid(c.enemy):
			var pid := String(meta["pid"])
			item_hit(c.enemy, dmg * c.base_proc, "" if elem_already_applied else String(meta["elem"]), pid if pid != "" else c.part_id)
		if bool(meta["is_bus"]) and buffs_in != null:
			if buffs_in is BuffLedger:
				var bl := buffs_in as BuffLedger
				var bid := bl.get_instance_id()
				var bgen := bl.step_gen
				var st_t: float = float(ctx.run.stage_time) if ctx != null and ctx.run != null else 0.0
				var prev_t: float = float(meta["last_t"])
				var recently_flashed: bool = prev_t >= 0.0 and st_t > 0.0 and st_t >= prev_t and (st_t - prev_t) < 0.15
				if not recently_flashed and (int(meta["last_id"]) != bid or int(meta["last_gen"]) != bgen or prev_t < 0.0 or st_t < prev_t or (st_t - prev_t) >= 0.15):
					meta["last_id"] = bid
					meta["last_gen"] = bgen
					meta["last_t"] = st_t
					var pid := String(meta["pid"])
					var fid := String(meta["flash_id"]) if pid != "" else ("lenticular_" + c.part_id)
					bl.post_short_flash(fid, String(meta["flash_icon"]), Palette.AMBER, float(meta["flash_life"]), "", String(meta["name"]), true)
			elif buffs_in.has_method("post_short_flash"):
				var pid := String(meta["pid"])
				var fid := String(meta["flash_id"]) if pid != "" else ("lenticular_" + c.part_id)
				buffs_in.post_short_flash(fid, String(meta["flash_icon"]), Palette.AMBER, float(meta["flash_life"]), "", String(meta["name"]), true)
		return
	var dmg := float(spec.get("damage", 0.0))
	if do_hit and dmg > 0.0 and c.enemy != null and is_instance_valid(c.enemy):
		item_hit(c.enemy, dmg * c.base_proc, "" if elem_already_applied else String(spec.get("element", "")), String(spec.get("part_id", c.part_id)))
	var buffs = buffs_in if buffs_in != null else (ctx.get("buffs") if ctx != null else null)
	if buffs != null and buffs.has_method("post_short_flash") and String(spec.get("hook", "")) == "trigger_bus":
		var pid := String(spec.get("part_id", c.part_id))
		var elem := String(spec.get("element", ""))
		var icon := "el_" + elem if elem != "" else "cat_offense"
		var life := clampf(float(spec.get("duration_s", 1.2)), 0.4, 2.5)
		buffs.post_short_flash("lenticular_" + pid, icon, Palette.AMBER, life, "", String(spec.get("name", "")), true)


func _on_lenticular_resolved(c: Triggers.Commitment, _out: Dictionary) -> void:
	if c == null or not c.context.has("lenticular_spec"):
		return
	_on_lenticular_spec_resolved(c, c.context["lenticular_spec"])


func _connect_triggers() -> void:
	var events = ctx.events
	events.enemy_struck.connect(_on_struck_trigger)
	events.enemy_killed.connect(func(_kind: String, at: Vector3, _scrap: int):
		if ctx.run.last_kill_triggerless:
			return
		_post(Triggers.Kind.ON_KILL, _last_strike_kind, Triggers.strike_proc(_last_strike_kind), at))
	for smash in ["slammed", "arc_slammed", "skid_smashed", "demo_slammed"]:
		if events.has_signal(smash):
			events.connect(smash, _on_smash_trigger.unbind(_argc(events, smash)))
	if events.has_signal("enemy_rebounded"):
		events.enemy_rebounded.connect(func(enemy: Node3D, speed: float):
			_post(Triggers.Kind.ON_REBOUND, "rebound", Triggers.DISCRETE_PROC, ctx.player.ball_position(), enemy, speed))
	if events.has_signal("vault_kicked"):
		events.vault_kicked.connect(func(at: Vector3, speed: float):
			_post(Triggers.Kind.ON_VAULT, "vault", Triggers.DISCRETE_PROC, at, null, speed)
			_open_shell_window())
	if events.has_signal("gauge_released"):
		events.gauge_released.connect(func(ability_id: String, fraction: float):
			_post(Triggers.Kind.ON_CHARGE_RELEASE, ability_id, Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, fraction))
	if events.has_signal("cloak_broken"):
		events.cloak_broken.connect(func(reason: String):
			_post(Triggers.Kind.ON_CLOAK_BREAK, reason, Triggers.DISCRETE_PROC, ctx.player.ball_position()))
	events.landed.connect(func(impact: float):
		_post(Triggers.Kind.ON_LAND, "land", Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, impact))
	events.player_hit.connect(func(amount: float, source: String):
		_post(Triggers.Kind.ON_DAMAGE_TAKEN, source, Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, amount))
	if events.has_signal("grapple_released"):
		events.grapple_released.connect(_on_grapple_released_trigger)
	if events.has_signal("enemy_pinned"):
		events.enemy_pinned.connect(func(victim: Node3D, damage: float):
			effects.note_pin(victim, damage)
			lanes.note_pin(victim))
	if events.has_signal("enemy_rebounded"):
		events.enemy_rebounded.connect(func(enemy: Node3D, _speed: float): lanes.note_rebound(enemy))


func _on_struck_trigger(enemy: Node3D, kind: String, force: float) -> void:
	_last_strike_kind = kind
	var player_node = ctx.get("player") if ctx != null else null
	var at: Vector3 = enemy.global_position if is_instance_valid(enemy) else (player_node.ball_position() if player_node != null else Vector3.ZERO)
	_post(Triggers.Kind.ON_HIT, kind, Triggers.strike_proc(kind), at, enemy, force, _active_proc_part)


func _on_grapple_released_trigger() -> void:
	var at: Vector3 = ctx.player.ball_position()
	_post(Triggers.Kind.ON_GRAPPLE_RELEASE, "grapple", Triggers.DISCRETE_PROC, at)
	for element in sheet.elements_for("grapple"):
		field.apply(element, at, "grapple")
	for element in sheet.elements_for("line"):
		field.apply(element, at, "grapple")


func _on_smash_trigger() -> void:
	var frame := Engine.get_physics_frames()
	if frame == _last_smash_frame:
		return
	_last_smash_frame = frame
	_post(Triggers.Kind.ON_SMASH, "smash", Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, 1.0)


static func _argc(events: Object, signal_name: String) -> int:
	for info in events.get_signal_list():
		if info["name"] == signal_name:
			return (info["args"] as Array).size()
	return 0


func resolve_commitment(c: Triggers.Commitment, draw: float) -> void:
	if c.context.has("lenticular_muts") or c.context.has("lenticular_bonds"):
		var run = ctx.get("run") if ctx != null else null
		var buffs = ctx.get("buffs") if ctx != null else null
		var muts: Array = c.context.get("lenticular_muts", [])
		var metas: Array = c.context.get("lenticular_mut_metas", [])
		var has_metas := metas.size() == muts.size()
		var has_field := field != null
		var frame := Engine.get_physics_frames()
		if frame != _lent_ef_frame:
			_lent_ef_frame = frame
			for _ef_k in _lent_ef_seen:
				(_lent_ef_seen[_ef_k] as Dictionary).clear()
		var cell_x := roundi(c.at.x * 0.5)
		var cell_z := roundi(c.at.z * 0.5)
		var cell_key := (cell_x & 0xFFFF) | ((cell_z & 0xFFFF) << 16)
		var applied_elems := _lent_applied_elems
		applied_elems.clear()
		var batched_hit_dmg := 0.0
		var batched_hit_part := ""
		for i in muts.size():
			var mspec := muts[i] as Dictionary
			var meta: Dictionary = metas[i] if has_metas else {}
			var elem := String(meta["elem"]) if has_metas else String(mspec.get("element", ""))
			var ef_arg = null
			if has_field:
				if elem == "":
					ef_arg = field
				elif elem == "frost":
					var fk: String = String(meta["fk"]) if has_metas else ("frost:%.2f" % float(mspec.get("radius_m", 2.0)))
					if not applied_elems.has(fk):
						applied_elems[fk] = true
						var seen_d: Dictionary = _lent_ef_seen.get(fk, {})
						if not seen_d.has(cell_key):
							seen_d[cell_key] = true
							_lent_ef_seen[fk] = seen_d
							ef_arg = field
				elif not applied_elems.has(elem):
					applied_elems[elem] = true
					var seen_e: Dictionary = _lent_ef_seen.get(elem, {})
					if not seen_e.has(cell_key):
						seen_e[cell_key] = true
						_lent_ef_seen[elem] = seen_e
						ef_arg = field
			var mid := String(mspec.get("id", ""))
			var vtag := String(mspec.get("verb_tag", ""))
			if ef_arg != null or vtag == "curse_synergy" or mid == "" or not _lenticular_tag_set.has(mid):
				Parts.resolve_lenticular_spec(mspec, c, _lenticular_state, ef_arg, run)
				if mid != "":
					_lenticular_tag_set[mid] = true
			if not meta.is_empty():
				var dmg := float(meta["dmg"])
				if dmg > 0.0 and (has_field or elem == ""):
					batched_hit_dmg += dmg
					if batched_hit_part == "":
						var pid := String(meta["pid"])
						batched_hit_part = pid if pid != "" else c.part_id
					_on_lenticular_spec_resolved(c, mspec, buffs, meta, true, false)
				elif bool(meta["is_bus"]):
					_on_lenticular_spec_resolved(c, mspec, buffs, meta, has_field and elem != "")
			else:
				var dmg := float(mspec.get("damage", 0.0))
				if dmg > 0.0 and (has_field or elem == ""):
					batched_hit_dmg += dmg
					if batched_hit_part == "":
						batched_hit_part = String(mspec.get("part_id", c.part_id))
					_on_lenticular_spec_resolved(c, mspec, buffs, meta, true, false)
				elif String(mspec.get("hook", "")) == "trigger_bus":
					_on_lenticular_spec_resolved(c, mspec, buffs, meta, has_field and elem != "")
		if batched_hit_dmg > 0.0 and c.enemy != null and is_instance_valid(c.enemy):
			item_hit(c.enemy, batched_hit_dmg * c.base_proc, "", batched_hit_part)
		var bonds: Array = c.context.get("lenticular_bonds", [])
		for b in bonds:
			var bspec := b as Dictionary
			var belem := String(bspec.get("element", ""))
			var bf_arg = null
			if has_field:
				if belem == "":
					bf_arg = field
				elif belem == "frost":
					var bfk := "frost:2.50"
					if not applied_elems.has(bfk):
						applied_elems[bfk] = true
						var seen_bf: Dictionary = _lent_ef_seen.get(bfk, {})
						if not seen_bf.has(cell_key):
							seen_bf[cell_key] = true
							_lent_ef_seen[bfk] = seen_bf
							bf_arg = field
				elif not applied_elems.has(belem):
					applied_elems[belem] = true
					var seen_be: Dictionary = _lent_ef_seen.get(belem, {})
					if not seen_be.has(cell_key):
						seen_be[cell_key] = true
						_lent_ef_seen[belem] = seen_be
						bf_arg = field
			var bid := String(bspec.get("id", ""))
			if bf_arg != null or bid == "" or not _lenticular_bond_tag_set.has(bid):
				Parts.resolve_pair_bond_spec(bspec, c, _lenticular_state, bf_arg)
				if bid != "":
					_lenticular_bond_tag_set[bid] = true
		return
	if c.source == "lenticular" or c.source == "lenticular_bond" \
			or (not c.context.is_empty() and (c.context.has("lenticular_spec") or c.context.has("pair_bond_spec"))):
		var run = ctx.get("run") if ctx != null else null
		var lent_out := Parts.resolve_lenticular_commitment(c, field, run)
		_on_lenticular_resolved(c, lent_out)
		return
	if c.kind == Triggers.Kind.ON_DAMAGE_TAKEN or (c.kind == Triggers.Kind.ON_HIT and effects.has_armed_hit()):
		effects.resolve_globals(c)
	var entries: Array = effects.by_kind.get(c.kind, [])
	if entries.is_empty():
		return
	if c.kind == Triggers.Kind.ON_DAMAGE_TAKEN:
		_eligible_scratch.clear()
		for entry in entries:
			var part_id: String = entry["id"]
			if effects.is_part_ready(part_id) and bus.can_fire(part_id, c.kind):
				_eligible_scratch.append(entry)
		for entry in _eligible_scratch:
			bus.mark_fired(entry["id"], c.kind)
		for entry in _eligible_scratch:
			effects.resolve_entry(entry, c, draw)
		_eligible_scratch.clear()
		return
	for entry in entries:
		var part_id: String = entry["id"]
		if (entry["has_every_cd"] and not effects.is_part_ready(part_id)) or not bus.can_fire(part_id, c.kind):
			continue
		bus.mark_fired(part_id, c.kind)
		var prev_part := _active_proc_part
		_active_proc_part = part_id
		effects.resolve_entry_ready(entry, c, draw)
		_active_proc_part = prev_part


func _step_loot(delta: float) -> void:
	var tier: int = ctx.player.speed_tier()
	if tier > _speed_tier:
		_post(Triggers.Kind.ON_SPEED_TIER_UP, "speed", Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, tier)
	_speed_tier = tier
	var horde_now := _horde_active()
	var pend_n: int = bus.pending.size()
	if horde_now and pend_n == 0 and (Engine.get_physics_frames() & 1) == 0:
		_horde_loot_accum += delta
		return
	var step_dt := delta + _horde_loot_accum
	_horde_loot_accum = 0.0
	effects.tick(step_dt, bus)
	if horde_now:
		var root_budget := 16 if pend_n > 16 else (6 if pend_n > 4 else HORDE_BUS_STEADY_ROOTS)
		var event_budget := 32 if pend_n > 16 else (12 if pend_n > 4 else HORDE_BUS_STEADY_EVENTS)
		bus.run(resolve_commitment, loot_rng, root_budget, event_budget)
	else:
		bus.run(resolve_commitment, loot_rng, 0)


func recompute(immediate := false) -> void:
	_sync_scrap_flags()
	var tier := Parts.active_tier()
	var live_mask: int = int(ctx.tuning.f("shot_bits_live")) if ctx != null and ctx.tuning != null else -1
	var same_parts: bool = _recompute_tier == tier and _recompute_shot_mask == live_mask and is_same(Synergies.table, _recompute_table) and is_same(ctx.player, _recompute_player) and is_same(ctx.run.class_def, _recompute_class_def) and ctx.run.parts == _recompute_parts_sig
	if not same_parts:
		_lenticular_cache_dirty = true
	sheet = stat_cache.sync(ctx.run.parts)
	if not same_parts:
		_fold_shot_masks()
	_fold_panels()
	if not same_parts:
		effects.refresh(ctx.run.parts)
	var mass_hp: float = effects.mass_health(ctx.run.mass)
	if ctx.run.armor_mode:
		mass_hp = maxf(mass_hp, _mass_hp)
	_mass_hp = mass_hp
	sheet.max_hp_bonus += _mass_hp
	sheet.apply(ctx.tuning, ctx.run)
	_apply_shell()
	sync_curses()
	if not same_parts:
		effects.apply_abilities(ctx.player)
	scrap.magnet_scale = sheet.magnet * Companion.vacuum_scale(ctx.run.companion)
	field.shatter_scale = sheet.dial("shatter_damage")
	if not same_parts:
		for synergy_id in _live:
			if not synergy_id in sheet.synergies:
				_fired.erase(synergy_id)
		for synergy_id in sheet.synergies:
			if not synergy_id in _live:
				_on_synergy_live(synergy_id)
		_live = sheet.synergies.duplicate()
		_sets_fresh = []
		for trick_id in sheet.synergies:
			if Synergies.told_on_wake(trick_id) and not _woken.has(trick_id):
				_woken[trick_id] = true
				_sets_fresh.append(trick_id)
				_discovered[trick_id] = true
				var codex = _codex()
				if codex != null:
					if not _declared:
						_declare()
					codex.mark_known(trick_id, PARTICIPANTS)
		_recompute_parts_sig = ctx.run.parts.duplicate()
		_recompute_tier = tier
		_recompute_shot_mask = live_mask
		_recompute_table = Synergies.table
		_recompute_player = ctx.player
		_recompute_class_def = ctx.run.class_def
	_redraw_force = true
	_redraw(immediate)
	_has_lightning_rod = has_transformer("lightning_rod")
	_has_tesla_pylon = has_transformer("tesla_pylon")
	_has_shrapnel_bloom = has_transformer("shrapnel_bloom")
	_has_pinwheel = has_transformer("pinwheel")
	_has_wrecking_ball = has_transformer("wrecking_ball")
	_has_glacier_hull = has_transformer("glacier_hull")
	_has_storm_lattice = has_transformer("storm_lattice")
	_has_linked_spiral = has_transformer("linked_spiral")
	_has_elements_shot = not sheet.elements_for("shot").is_empty()


func _fold_panels() -> void:
	panel_overflow = 0
	panel_effective = {}
	if ctx.run.panels.is_empty():
		return
	var weapon_id: String = ctx.run.class_def.weapon_id if ctx.run.class_def != null else ""
	var rate := Panels.weapon_rate(weapon_id, ctx.run.parts)
	var room := Panels.louvre_room(rate, sheet.mod("weapon_rate")) if rate > 0.0 else -1
	var eff: Dictionary = Panels.effective(ctx.run.panel_counts(), _class_id(), room)
	panel_overflow = int(eff["converted"])
	panel_effective = eff["counts"]
	Panels.fold(sheet, eff["counts"])


func shell_fitted() -> bool:
	return ctx != null and ctx.tuning != null and ctx.tuning.option("hotwire_shell") == "on"


func shell_held() -> bool:
	return shell_fitted() and ctx.run != null and RIVETED_SHELL in ctx.run.parts


func shell_rest_factor() -> float:
	if not shell_fitted():
		return 1.0
	return SHELL_AIR_FACTOR * (RIVETED_AIR_FACTOR if shell_held() else 1.0)


func shell_air_factor() -> float:
	if not shell_fitted():
		return 1.0
	var factor := shell_rest_factor()
	if _shell_window > 0.0 and _face_runner_s4():
		factor = maxf(factor, SHELL_AIR_FACTOR_VAULT)
	if _sprinting() and _second_wind_r6():
		factor = maxf(factor, SHELL_AIR_FACTOR_SPRINT)
	if _gliding() and _smoke_trail_k5():
		factor = maxf(factor, SHELL_AIR_FACTOR_VAULT)
	return factor


func _second_wind_r6() -> bool:
	var tree = ctx.player.tree if ctx != null and ctx.player != null else null
	return tree != null and tree.world_one and "r_second_wind" in tree.picks


func _smoke_trail_k5() -> bool:
	var tree = ctx.player.tree if ctx != null and ctx.player != null else null
	return tree != null and tree.world_one and "k_smoke_trail" in tree.picks


func _gliding() -> bool:
	return ctx != null and ctx.player != null and ctx.player.kit != null and ctx.player.kit.gliding


func _sprinting() -> bool:
	return ctx != null and ctx.player != null and ctx.player.kit != null and ctx.player.kit.sprinting


func _face_runner_s4() -> bool:
	var tree = ctx.player.tree if ctx != null and ctx.player != null else null
	return tree != null and tree.world_one and "s_face_runner" in tree.picks


func _open_shell_window() -> void:
	if not shell_fitted() or not _face_runner_s4():
		return
	_shell_window = SHELL_VAULT_WINDOW
	_refresh_air_mod()


func _refresh_air_mod() -> void:
	ctx.tuning.set_mod("air_control", sheet.mod("air_control") * shell_air_factor())
	_note_air_factor()


func _note_air_factor() -> void:
	if not shell_fitted():
		_air_seen = 0.0
		_air_rest = 0.0
		return
	var factor := shell_air_factor()
	var rest := shell_rest_factor()
	var before := _air_seen
	var rest_before := _air_rest
	_air_seen = factor
	_air_rest = rest
	if before > 0.0 and not is_equal_approx(before, factor) and is_equal_approx(rest_before, rest):
		shell_air_changed.emit(factor, factor > rest)


func shell_scrap_per_hp() -> float:
	if not shell_fitted():
		return RunState.SCRAP_PER_HP
	return SHELL_SCRAP_PER_HP / (RIVETED_ARMOUR if shell_held() else 1.0)


func _on_warden_broken_hotwire(_stage: int) -> void:
	var world := maxi(ctx.run.world, 1)
	if world != _hotwire_world:
		_hotwire_world = world
		_hotwire_spent = false
		_hotwire_id = ""
		_hotwire_state = ""
	if _hotwire_spent:
		return
	_hotwire_spent = true
	_hotwire_save()
	var ids := Parts.hotwire_offer(ctx.run.armor_mode, ctx.run.parts, ctx.run.world)
	if ids.is_empty():
		return
	_hotwire_id = ids[0]
	_hotwire_state = "fit"
	_hotwire_save()
	_hotwire_to_open_gates()


func _hotwire_to_open_gates() -> void:
	if gates.is_open() and not _hotwire_id in gates.offers.map(func(offer): return offer["part_id"]):
		var ids: Array = gates.offers.map(func(offer): return offer["part_id"])
		ids.append(_hotwire_id)
		ctx.events.reward_offered.emit(gates.open(ids, ctx.player.ball_position(), _heading(), ctx.run.parts))


func _hotwire_save() -> void:
	if ctx != null and ctx.run != null:
		ctx.run.extra["hotwire"] = {"id": _hotwire_id, "state": _hotwire_state, "spent": _hotwire_spent, "world": _hotwire_world}


func _hotwire_restore(retry := false) -> void:
	if ctx == null or ctx.run == null:
		return
	if retry and not ctx.run.extra.has("hotwire"):
		_hotwire_id = ""
		_hotwire_state = ""
		_hotwire_spent = false
		_hotwire_world = 1
		return
	if (_hotwire_spent and not retry) or not ctx.run.extra.has("hotwire"):
		return
	var saved: Dictionary = ctx.run.extra["hotwire"]
	_hotwire_id = String(saved.get("id", ""))
	_hotwire_state = String(saved.get("state", ""))
	_hotwire_spent = bool(saved.get("spent", false))
	_hotwire_world = int(saved.get("world", 1))
	if _hotwire_state == "open":
		_hotwire_state = "fit"
		_hotwire_save()


func hotwire_pending() -> Dictionary:
	return {"part_id": _hotwire_id, "state": _hotwire_state}


func _hotwire_gate_ids() -> Array:
	if _hotwire_state == "fit" and not _hotwire_id in ctx.run.parts:
		return [_hotwire_id]
	return []


func tread_fitted() -> bool:
	return ctx != null and ctx.run != null and ctx.tuning != null \
		and HotwireRules.fitted(ctx.run.parts, ctx.tuning.option("hotwire_tread"))


func _on_tread_struck(enemy: Node3D, kind: String, force: float) -> void:
	if not (kind in HotwireRules.ELIGIBLE) or not tread_fitted() or not is_instance_valid(enemy):
		return
	var frame := Engine.get_physics_frames()
	if frame != _tread_frame or kind != _tread_kind:
		var speed: float = ctx.player.planar_velocity().length()
		if not HotwireRules.eligible(kind, _tread_recovery, speed, ctx.tuning.f("cruise"), ctx.run.mass):
			return
		_tread_frame = frame
		_tread_kind = kind
		_tread_recovery = HotwireRules.RECOVERY
		tread_fires += 1
	var punch: float = ctx.spawner.punch_of(kind, force) if ctx.spawner != null and ctx.spawner.has_method("punch_of") else force
	_tread_hits.append({"enemy": enemy, "damage": HotwireRules.bonus_damage(punch)})


func _step_tread(delta: float) -> void:
	_tread_recovery = maxf(0.0, _tread_recovery - delta)
	if _tread_hits.is_empty():
		return
	var hits := _tread_hits
	_tread_hits = []
	var prev_part := _active_proc_part
	_active_proc_part = "spark_tread"
	for hit in hits:
		if is_instance_valid(hit["enemy"]):
			_strike(hit["enemy"], SYNERGY_KIND, hit["damage"])
	_active_proc_part = prev_part


func _apply_shell() -> void:
	ctx.run.scrap_per_hp = shell_scrap_per_hp()
	if shell_fitted():
		ctx.tuning.set_mod("air_control", ctx.tuning.mod("air_control") * shell_air_factor())
	_note_air_factor()


func _want_chunks() -> int:
	var want := Accretion.chunks_for(ctx.run.mass)
	return mini(want, 6) if _horde_active() else want


func _redraw(immediate := false) -> void:
	if immediate:
		_redraw_defer = false
	if _redraw_defer:
		_redraw_dirty = true
		return
	var need: bool = _redraw_force or accretion.chunk_count() != _want_chunks()
	if not need:
		_redraw_dirty = false
		return
	if not immediate and Engine.is_in_physics_frame() and _horde_active():
		_redraw_dirty = true
		if not _redraw_queued:
			_redraw_queued = true
			_flush_horde_redraw.call_deferred()
		return
	_redraw_dirty = false
	_redraw_force = false
	accretion.show_build(ctx.run.mass, ctx.run.parts, sheet.synergies, ctx.run.heft_class())
	panel_shell.show_panels(ctx.run.panels, ctx.run.run_seed)


func _flush_horde_redraw() -> void:
	_redraw_queued = false
	if not is_inside_tree() or ctx == null or ctx.run == null or accretion == null or panel_shell == null:
		return
	if _redraw_defer:
		return
	if not (_redraw_force or accretion.chunk_count() != _want_chunks()):
		_redraw_dirty = false
		return
	_redraw_dirty = false
	_redraw_force = false
	accretion.show_build(ctx.run.mass, ctx.run.parts, sheet.synergies, ctx.run.heft_class())
	panel_shell.show_panels(ctx.run.panels, ctx.run.run_seed)


func _codex():
	return ctx.codex


func _declare() -> void:
	_declared = true
	var codex = _codex()
	if codex == null:
		return
	for card in codex_declarations():
		codex.declare({"id": card["id"], "category": card["category"], "name": card["name"],
			"hint": card["hint"], "clue": String(card.get("clue", "")), "text": card["text"]})


func _exit_tree() -> void:
	if Synergies.table == ctx.stages:
		Synergies.table = null


func _on_synergy_live(synergy_id: String) -> void:
	if _armed.has(synergy_id):
		return
	_armed[synergy_id] = true
	ctx.events.cause_armed.emit(synergy_id)


func _fire(synergy_id: String, body: Node3D, at: Vector3) -> void:
	ctx.events.cause_fired.emit(synergy_id, body, at)
	if _fired.has(synergy_id):
		return
	_fired[synergy_id] = true
	_discovered[synergy_id] = true
	var codex = _codex()
	if codex != null:
		if not _declared:
			_declare()
		codex.mark_discovered(synergy_id, ctx.player.ball_position(), PARTICIPANTS)


func _note_found(key: String, text: String) -> void:
	_found[key] = text
	var codex = _codex()
	if codex != null:
		codex.mark_found(text, Synergies.CATEGORY, PARTICIPANTS)


func _on_element_resolved(result: Dictionary) -> void:
	ctx.events.element_resolved.emit(result["element"], result["material"], result["behaviour"], result["at"])
	var key: String = result.get("key", "")
	if key == "arc:ice" and result.get("source", "") == "slam" and has_transformer("thermal_shock") and result.get("shattered", 0) > 0:
		_fire("thermal_shock", null, ctx.player.ball_position())
	var row := Elements.all_rows().get(key, {}) as Dictionary
	if row.has("found"):
		_note_found("element:" + key, row["found"])
	var react_part := "element:" + key if key != "" else ""
	_post(Triggers.Kind.ON_ELEMENT_REACT, String(result.get("behaviour", "react")), Triggers.DISCRETE_PROC,
		result.get("at", Vector3.ZERO), null, float(result.get("struck", 0)), react_part, result)


func _on_fused(result: Dictionary) -> void:
	var row: Dictionary = Elements.all_fusions().get(String(result["key"]), {})
	if not row.is_empty():
		_note_found("fusion:" + String(result["key"]), Elements.card_text(row))
	var fusion_key := String(result.get("key", ""))
	_post(Triggers.Kind.ON_FUSION, String(result.get("behaviour", "fusion")), Triggers.DISCRETE_PROC,
		result.get("at", Vector3.ZERO), null, float(result.get("damage", 0.0)),
		"fusion:" + fusion_key if fusion_key != "" else "", result)


func _class_id() -> String:
	return ctx.run.class_id()


func set_element(trick_id: String) -> String:
	return Synergies.element(trick_id)


func _on_part_gained(part_id: String, source: String) -> void:
	recompute()
	for trick_id in _sets_fresh.duplicate():
		var row: Dictionary = Synergies.row_any(trick_id)
		if not row.is_empty():
			set_completed.emit(trick_id, row["name"], row["text"], row["color"])
	_grant_evolutions()
	var d: Resource = Parts.def(part_id)
	if d != null and d.effect.get("do", "") == "ballast":
		ctx.run.add_scrap(int(d.effect.get("mass", 0)), ctx.player.ball_position())
	if source not in ["duplicator_spool", "alt_loadout", "evolution"] and not Relics.is_relic(part_id) \
			and not Parts.maxed(part_id, ctx.run.parts):
		Consumables.try_clone_pickup(ctx, ctx.spawner, "part", part_id, ctx.player.ball_position())


func _on_core_gained(source: String, at: Vector3, _total: int) -> void:
	if source != "duplicator_spool":
		Consumables.try_clone_pickup(ctx, ctx.spawner, "core", 1, at)


func _on_stage_cleared_contracts(_stage: int) -> void:
	if ctx == null or ctx.run == null or clock == null:
		return
	var at: Vector3 = ctx.player.ball_position() if ctx.player != null else Vector3.ZERO
	TradePockets.settle_overtime_contract(ctx.run, float(clock.stage_seconds), at)


func note_offered(part_id: String) -> void:
	if part_id != "":
		_offered[part_id] = int(_offered.get(part_id, 0)) + 1


func _on_world_fact_overrides(kind: String, _at: Vector3) -> void:
	if kind != "wall_crumbled" or scrapless() or ctx == null or ctx.run == null:
		return
	if not ctx.run.override_on("drops_from_wrecks") or loot_rng.randf() >= 0.20:
		return
	var picks: Array = Parts.roll(loot_rng, ["common", "rare"], _class_id(), ctx.run.parts, 1)
	if not picks.is_empty():
		ctx.run.add_part(picks[0], "wreck_drop")


func _on_scrap_collected(_amount: int, _at: Vector3, _total: int) -> void:
	var mass_hp: float = effects.mass_health(ctx.run.mass)
	if ctx.run.armor_mode:
		mass_hp = maxf(mass_hp, _mass_hp)
	var horde := _horde_active()
	if mass_hp != _mass_hp:
		sheet.max_hp_bonus += mass_hp - _mass_hp
		_mass_hp = mass_hp
		ctx.run.set_max_hp(HullMark.ceiling(ctx.run, ctx.run.base_max_hp() + sheet.max_hp_bonus))
		if horde:
			var ftick := Engine.get_physics_frames()
			if _redraw_defer or ftick - _horde_redraw_tick < 24:
				_redraw_dirty = true
			else:
				_redraw_force = true
				_horde_redraw_tick = ftick
				_redraw()
		else:
			_redraw_force = true
			_redraw()
	elif accretion.chunk_count() != _want_chunks():
		if horde:
			var ftick := Engine.get_physics_frames()
			if _redraw_defer or ftick - _horde_redraw_tick < 18:
				_redraw_dirty = true
			else:
				_horde_redraw_tick = ftick
				_redraw()
		else:
			_redraw()


func _on_run_started(_class_id_value: String) -> void:
	_director_cached = null
	_sh_cached = null
	_redraw_defer = false
	_redraw_dirty = false
	_redraw_force = true
	_redraw_queued = false
	_recompute_parts_sig.clear()
	_recompute_tier = -1
	_recompute_table = null
	_recompute_player = null
	_recompute_class_def = null
	_relic_fx.clear()
	_live = []
	_armed.clear()
	_fired.clear()
	_mass_hp = 0.0
	_shell_window = 0.0
	_air_seen = 0.0
	_air_rest = 0.0
	_hotwire_id = ""
	_hotwire_state = ""
	_hotwire_spent = false
	_hotwire_world = 1
	_tread_recovery = 0.0
	_tread_frame = -1
	_tread_hits = []
	tread_fires = 0
	_discovered.clear()
	_found.clear()
	_woken.clear()
	_lenticular_tag_set.clear()
	_lenticular_bond_tag_set.clear()
	_defer_panel_recompute = false
	_panel_recompute_dirty = false
	_refresh_seams()
	reset_queues()
	effects.reset_run()
	clock.begin_run(_next_modifiers)
	if ctx.codex != null:
		clock.load_best(ctx.codex.storage_dir.path_join("runs.ndjson"), Engine.physics_ticks_per_second)
	ctx.run.set_meta("run_tags", clock.tags())
	_sync_scrap_flags()
	_apply_route()
	_grant_companion_stub()
	shop.reset_run()
	lanes.reset()
	dropper.reset()
	kill_log.clear()
	_no_cells_logged.clear()
	recompute(true)


func _on_stage_entered(stage: int, retry: bool) -> void:
	_director_cached = null
	sync_relics()
	_hotwire_restore(retry)
	if retry:
		_fired.clear()
		shop.inside = false
		shop.rewind_stage()
	gates.close()
	field.clear()
	if ctx.terrain != null and ctx.terrain.has_method("register_with_field"):
		ctx.terrain.register_with_field(field)
	_trail = 0.0
	reset_queues()
	effects.reset_stage()
	clock.enter_stage(stage)
	lanes.reset()
	_offered = {}
	_vaults_paid = 0
	_overtimes_paid = 0
	loot_rng.seed = hash([LOOT_SEED, ctx.flow.run_key(), stage, "loot"])
	panel_rng.seed = hash([ctx.run.run_seed, stage, "panels"])
	scrap_rng.seed = hash([ctx.flow.run_key(), stage, "scrap"])
	chain_rng.seed = hash([ctx.flow.run_key(), stage, "chain"])
	scrap.clear_caches()
	_caches_pending = true
	_caches_wait = 0
	_cache_spots = []
	if retry:
		dropper.dry = _stage_dry
	else:
		_stage_dry = dropper.dry
	_speed_tier = ctx.player.speed_tier()
	scrap.lay_out(ctx.terrain, ctx.terrain.scrap_lines(stage), ctx.flow.stage_def()["scrap_density"], ctx.rng)
	scrap.lay_trail(ctx.terrain, ctx.terrain.scrap_trail(stage))
	scrap.set_deferred_sync(true)
	fabricators.lay_out(ctx.terrain, stage, _class_id(), ctx.rng, ctx.run.parts)
	recompute(true)


func _on_stage_content_cleared(reason: String) -> void:
	if reason == "arena_retry":
		_fired.clear()
	sync_relics()
	scrap.clear()
	fabricators.clear()
	gates.close()
	field.clear()
	_trail = 0.0
	reset_queues()
	scrap.set_deferred_sync(false)
	recompute(true)


func reset_queues() -> void:
	_slams.clear()
	_rams.clear()
	_kills.clear()
	_landings.clear()
	_shots.clear()
	_pending_synergy_strikes.clear()
	_pinwheel_cut.clear()
	_pending_rod_shots = 0
	_pending_cogs = 0
	_cog_defer_streak = 0
	_horde_pickup_count = 0
	_horde_pickup_at = Vector3.ZERO
	_horde_pickup_lent = false
	_lent_ef_frame = -1
	_lent_ef_seen.clear()
	_rod_budget = ROD_PER_SECOND
	_shrapnel_budget = SHRAPNEL_PER_SECOND
	_tesla_clock = 0.0
	_pinwheel_clock = 0.0
	if bus != null:
		bus.clear()


func horde_active() -> bool:
	return _horde_active()


func queue_stats() -> Dictionary:
	return {
		"slams": _slams.size(),
		"rams": _rams.size(),
		"kills": _kills.size(),
		"landings": _landings.size(),
		"shots": _shots.size(),
		"synergy_strikes": _pending_synergy_strikes.size(),
		"bus_pending": bus.pending.size() if bus != null else 0,
	}


func _on_enemy_killed(kind: String, at: Vector3, scrap_value: int) -> void:
	if (_has_shrapnel_bloom or has_transformer("shrapnel_bloom")) and not ctx.run.last_kill_triggerless:
		_kills.append(at)
	if not ctx.flow.in_stage():
		return
	var cur_stage: int = ctx.flow.stage()
	if cur_stage != _stage_pay_stage:
		_stage_pay_stage = cur_stage
		_stage_pay_cached = float(ctx.flow.stage_def().get("kill_scrap", 1.0))
	var amount := int(round(scrap_value * sheet.kill_scrap * _stage_pay_cached)) if not scrapless() else 0
	if kind == "warden":
		scrap.begin_batch()
		scrap.drop_line(at, _heading(), WARDEN_LINE, amount, scrap_rng)
		scrap.drop_cogs_line(at, _heading(), WARDEN_LINE, amount)
		scrap.end_batch()
	else:
		scrap.begin_batch()
		scrap.drop(at, amount, scrap_rng)
		scrap.drop_cogs(at, amount)
		scrap.end_batch()
	_drop_panel(kind, at)
	if kind != "warden" and kind != "vault" and not scrapless() and ctx.run.override_on("drops_from_wrecks"):
		if loot_rng.randf() < 0.15:
			var wreck_picks: Array = Parts.roll(loot_rng, ["common", "rare"], _class_id(), ctx.run.parts, 1)
			if not wreck_picks.is_empty():
				ctx.run.add_part(wreck_picks[0], "wreck_drop")
	Companion.on_salvage_kill(ctx.run)
	if kind == "vault":
		_vaults_paid += 1
		var stage: int = ctx.flow.stage()
		var vault_rarities := Parts.source_rarities("vault", stage)
		var vault_rng := _offer_rng("vault_%d" % _vaults_paid)
		var tree = ctx.player.tree if ctx.player != null else null
		var picks: Array = Parts.roll_high_impact(vault_rng, vault_rarities, _class_id(), ctx.run.parts, 1, [], _offered, stage, stage >= Parts.WORLD_ESCALATION_STAGE_W2, tree)
		if not picks.is_empty() and not scrapless():
			ctx.run.add_part(picks[0], "vault")
		ctx.run.add_core("vault", at)
		var active := active_offer_for_channel("vault", vault_rarities, vault_rng, stage >= Parts.WORLD_ESCALATION_STAGE_W2)
		if active != "" and not scrapless():
			active_rack().take(active, ctx.player.ball_position())


func _drop_panel(kind: String, at: Vector3) -> void:
	if kind in Panels.NO_DROP_KINDS or scrapless():
		return
	var tags: Dictionary = ctx.run.kill_tags
	if bool(tags.get("yard", false)):
		if kill_log.size() < KILL_LOG_CAP:
			kill_log.append([ctx.flow.stage(), kind, false, 1.0, false, false, true])
		return
	var jackpot := bool(tags.get("jackpot", false))
	var elite := bool(tags.get("elite", false))
	var rib := _rib_mult(at)
	dropper.world = ctx.stages.world_of(ctx.flow.stage()) if ctx.stages != null else 1
	var dropped: bool = dropper.roll(panel_rng, elite, rib, jackpot)
	if kill_log.size() < KILL_LOG_CAP:
		kill_log.append([ctx.flow.stage(), kind, elite, rib, jackpot, dropped])
	if dropped:
		scrap.drop_panel(at, Panels.draw(panel_rng, _class_id()), jackpot)


func yard_cleared(at: Vector3) -> void:
	if scrapless():
		return
	if kill_log.size() < KILL_LOG_CAP:
		kill_log.append([ctx.flow.stage(), "yard_clear", false, 1.0, false, true, false])
	scrap.drop_panel(at, Panels.draw(panel_rng, _class_id()))
	Companion.on_yard_cleared(ctx.run, ctx.spawner, at)


func overtime_paid(at: Vector3, rings: int) -> void:
	if scrapless() or rings <= 0:
		return
	_overtimes_paid += 1
	var stage: int = ctx.flow.stage()
	var rng := _offer_rng("overtime_%d" % _overtimes_paid)
	var tree = ctx.player.tree if ctx.player != null else null
	scrap.drop_panel(at, Panels.draw(rng, _class_id()))
	var rares := (1 if rings >= 2 else 0) + (1 if rings >= 3 else 0)
	for i in rares:
		var is_top := rings >= 3 and i == rares - 1
		var table: Array = ["rare", "relic"] if is_top else ["rare"]
		var picks: Array = Parts.roll_high_impact(rng, table, _class_id(), ctx.run.parts, 1, [], _offered, stage, is_top, tree)
		if not picks.is_empty():
			ctx.run.add_part(picks[0], "overtime")
	if rings >= 3:
		ctx.run.add_core("overtime", at)
		var active := active_offer_for_channel("vault", ["rare", "relic"], rng, true)
		if active != "":
			active_rack().take(active, ctx.player.ball_position())


func _rib_mult(at: Vector3) -> float:
	if not is_instance_valid(_director_cached):
		var world = ctx.root.get_node_or_null("World")
		var d = world.get("director") if world != null else null
		_director_cached = d if d != null and d.has_method("off_spine") else null
	var director = _director_cached
	var cell: int = director.off_spine(at) if director != null else -1
	if cell < 0:
		var stage: int = ctx.flow.stage()
		if not _no_cells_logged.has(stage):
			_no_cells_logged[stage] = true
			print("panels: stage %d has no cell data, rib drops pay 1.0" % stage)
		return 1.0
	return float(Panels.DROP["rib"]) if cell == 1 else 1.0


func _place_rib_caches() -> void:
	if scrapless():
		_caches_pending = false
		return
	var world = ctx.root.get_node_or_null("World")
	var director = world.get("director") if world != null else null
	if director == null or not director.has_method("rib_cache_spots"):
		_caches_pending = false
		return
	var stage: int = ctx.flow.stage()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([ctx.run.run_seed, stage, "rib_caches"])
	var spot_seed := rng.randi()
	if _cache_spots.is_empty():
		_cache_spots = director.rib_cache_spots(Panels.RIB_CACHES, spot_seed)
	var spots: Array = []
	for at in _cache_spots:
		var ground = _cache_ground(at)
		if ground == null and _caches_wait < CACHE_WAIT_TICKS:
			_caches_wait += 1
			return
		spots.append(at if ground == null else ground)
	_caches_pending = false
	for at in spots:
		scrap.drop_panel(at, Panels.draw(rng, _class_id()), false, true)


const CACHE_RAY_UP := 2.0
const CACHE_RAY_DOWN := 1.0
const CACHE_WAIT_TICKS := 30
const CACHE_STAND_NORMAL := 0.5
const CACHE_SLIDE_STEP := 3.0
const CACHE_SLIDE_M := 12.0
const CACHE_SLIDE_DOWN := 10.0
const CACHE_SLIDE_BEARINGS := 8


func _cache_ground(at: Vector3):
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * CACHE_RAY_UP, at + Vector3.DOWN * CACHE_RAY_DOWN, 1))
	if hit.is_empty():
		return null
	if hit["normal"].y >= CACHE_STAND_NORMAL:
		return hit["position"]
	var r := CACHE_SLIDE_STEP
	while r <= CACHE_SLIDE_M:
		var best := {}
		for k in CACHE_SLIDE_BEARINGS:
			var a := TAU * k / CACHE_SLIDE_BEARINGS
			var side := at + Vector3(cos(a), 0.0, sin(a)) * r
			var query := PhysicsRayQueryParameters3D.create(side + Vector3.UP * CACHE_RAY_UP, side + Vector3.DOWN * CACHE_SLIDE_DOWN, 1)
			query.hit_back_faces = false
			var low := space.intersect_ray(query)
			if not low.is_empty() and low["normal"].y >= CACHE_STAND_NORMAL and (best.is_empty() or low["normal"].y > best["normal"].y):
				best = low
		if not best.is_empty():
			return best["position"]
		r += CACHE_SLIDE_STEP
	return hit["position"]


func grant_panel(panel_id: String) -> void:
	ctx.run.add_panel(panel_id, ctx.player.ball_position())


func active_rack():
	var rack = ctx.spawner.get("actives") if ctx.spawner != null else null
	return rack if rack != null and rack.enabled() else null


func active_offer(source: String, rarities: Array, rng: RandomNumberGenerator) -> String:
	var rack = active_rack()
	if rack == null:
		return ""
	return ActiveOffers.roll(rng, source, rack.rows(), rarities, rack.held())


func active_offer_for_channel(source: String, rarities: Array, rng: RandomNumberGenerator, boosted := false) -> String:
	var rack = active_rack()
	if rack == null:
		return ""
	var rows: Dictionary = rack.rows()
	var ids := ActiveOffers.pool(rows, rarities, rack.held())
	if ids.is_empty():
		return ""
	var base_share := float(ActiveOffers.SHARE.get(source, 0.0))
	var spell_lean := Parts.dominant_archetype(ctx.run.parts) == "spell_cast"
	var counted := maker_counts()
	var set_ids: Array = []
	for aid in ids:
		var m := String(rows[aid].get("maker", ""))
		if m != "" and MakerSets.SETS.has(m) and int(counted.get(m, 0)) == int(MakerSets.SETS[m]["pieces"]) - 1:
			set_ids.append(aid)
	var share := base_share
	if boosted:
		share = minf(0.85, share + 0.2)
	if spell_lean or not set_ids.is_empty():
		share = minf(0.85, share + 0.15)
	if rng.randf() >= share:
		return ""
	var pool := set_ids if not set_ids.is_empty() else ids
	return ActiveOffers.offer_id(String(pool[rng.randi_range(0, pool.size() - 1)]))


func _active_row(id: String) -> Dictionary:
	var rack = active_rack()
	return rack.row_of(id) if rack != null else {}


func _on_flow_changed(state: String) -> void:
	if state != "gates" or gates.is_open():
		return
	var stage: int = ctx.flow.stage()
	var rarities: Array = called_shot.gate_rarities()
	var call_met: bool = called_shot.high_impact_met()
	var gate_rng := _offer_rng("gates")
	var tree = ctx.player.tree if ctx.player != null else null
	var picks: Array
	if call_met:
		picks = Parts.roll_high_impact(gate_rng, rarities, _class_id(), ctx.run.parts, GATE_CHOICES, [], _offered, stage, "relic" in rarities, tree)
	elif stage >= Parts.WORLD_ESCALATION_STAGE_W2:
		picks = Parts.roll_for_stage(gate_rng, rarities, _class_id(), ctx.run.parts, GATE_CHOICES, stage, [], _offered, false)
	else:
		picks = Parts.roll_gate(gate_rng, rarities, _class_id(), ctx.run.parts, GATE_CHOICES, stage, _offered)
	picks = Parts.floor_gate(gate_rng, picks, _class_id(), ctx.run.parts, _offered, GATE_CHOICES)
	var quick: Array = []
	if clock.quick_break():
		quick = Parts.roll_for_stage(_offer_rng("quick_break"), rarities, _class_id(), ctx.run.parts, 1, stage, picks, _offered, stage >= Parts.WORLD_ESCALATION_STAGE_W2) \
			if stage >= Parts.WORLD_ESCALATION_STAGE_W2 \
			else Parts.roll(_offer_rng("quick_break"), rarities, _class_id(), ctx.run.parts, 1, picks, _offered)
		picks += quick
	var stake_rolls := StakeDevices.warden_gate_bonus_rolls(ctx.run)
	if stake_rolls > 0:
		var stake_rarities: Array = ["rare", "relic"] if stake_rolls >= 2 or stage >= Parts.WORLD_ESCALATION_STAGE_W2 else ["rare"]
		picks += Parts.roll_high_impact(_offer_rng("challenge_stake"), stake_rarities, _class_id(), ctx.run.parts, stake_rolls, picks, _offered, stage, stake_rolls >= 2, tree)
	if ctx.run.override_on("warden_extra_cobalt"):
		picks += Parts.roll_high_impact(_offer_rng("override_cobalt"), ["rare"], _class_id(), ctx.run.parts, 1, picks, _offered, stage, false, tree)
	for part_id in picks:
		_offered[part_id] = _offered.get(part_id, 0) + 1
	picks += _hotwire_gate_ids()
	var active := active_offer_for_channel("gate", rarities, gate_rng, call_met or stake_rolls > 0) \
		if (ctx.run.bonus_cores > 0 or call_met or stake_rolls > 0) else ""
	if active != "":
		picks.append(active)
	var offers: Array = gates.open(picks, ctx.player.ball_position(), _heading(), ctx.run.parts)
	ctx.events.reward_offered.emit(offers)
	for offer in offers:
		if offer["part_id"] in quick:
			ctx.events.quick_break.emit(stage, clock.fight_seconds(), offer["at"])


func _offer_rng(source: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([ctx.rng.seed, ctx.flow.run_key(), ctx.flow.stage(), source])
	return rng


func _on_gate_chosen(part_id: String) -> void:
	if ActiveOffers.is_offer(part_id):
		var rack = active_rack()
		if rack != null and not scrapless():
			rack.take(part_id, ctx.player.ball_position())
	elif Consumables.is_offer(part_id):
		if not scrapless():
			if part_id == Consumables.BELT_OFFER_ID:
				ctx.run.expand_consumable_belt()
			else:
				var cid := Consumables.offer_consumable_id(part_id)
				if cid != "" and not ctx.run.add_consumable(cid) and ctx.spawner != null and ctx.spawner.has_method("drop_consumable"):
					ctx.spawner.drop_consumable(cid, ctx.player.ball_position())
	elif not scrapless():
		ctx.run.add_part(part_id, "gate")
	ctx.events.reward_chosen.emit(part_id)


func _on_milestone_won(event_id: String) -> void:
	if not scrapless():
		ctx.run.add_part(Parts.milestone_for(event_id, ctx.run.parts), "milestone")


func _on_scrap_lost(_amount: int, at: Vector3, _total: int, _cause: String) -> void:
	var want := Accretion.chunks_for(ctx.run.mass)
	if accretion.chunk_count() > want:
		accretion.fling(accretion.chunk_count() - want, at, ctx.root)
	_redraw_force = true
	_redraw()


func _on_dashed(_direction: Vector3) -> void:
	if not sheet.elements_for("dash").is_empty():
		_trail = FROST_TRAIL
		_trail_ticks = 0


func _on_line_state(id: String, _target: Node3D, at: Vector3, cause: String) -> void:
	if id != "chain_end" or cause != "paid" or scrapless() or not ctx.flow.in_stage():
		return
	var stage_pay := float(ctx.flow.stage_def().get("kill_scrap", 1.0))
	var amount := int(round(ctx.player.chain.last_burst() * sheet.kill_scrap * stage_pay))
	if amount > 0:
		scrap.drop(at, amount, chain_rng)


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	_slams.append({"at": at, "strength": clampf(strength, 0.3, 1.6)})


func _on_landed(impact: float) -> void:
	if _has_glacier_hull and impact >= GLACIER_IMPACT:
		_landings.append(impact)


func _on_enemy_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if kind == "ram" and _has_wrecking_ball and is_instance_valid(enemy):
		_rams.append(enemy.global_position)


func _on_shot_fired(_weapon_id: String, _from: Vector3, to: Vector3) -> void:
	if _has_storm_lattice:
		_fire("storm_lattice", null, ctx.player.ball_position())
	if _has_elements_shot:
		_shots.append(to)
	if _has_linked_spiral:
		_note_found("trick:linked_spiral", String(Synergies.row_any("linked_spiral").get("found", "")))


func _heading() -> Vector3:
	var flat: Vector3 = ctx.player.planar_velocity()
	if flat.length() > 3.0:
		return flat.normalized()
	return ctx.heading()


func _sync_scrap_flags() -> void:
	if ctx == null or ctx.tuning == null or ctx.run == null:
		return
	ctx.run.armor_mode = ctx.tuning.armor()
	ctx.run.wear_on = ctx.tuning.wear_on()


func _apply_route() -> void:
	if ctx.tuning == null:
		return
	var route_seed := int(ctx.tuning.base("route_seed"))
	if route_seed > 0:
		ctx.rng.seed = route_seed
		seed(route_seed)  # lint: route seed
	var start := float(ctx.tuning.base("start_mass"))
	if start > 0.0:
		ctx.run.grant_start_mass(start)


func _grant_companion_stub() -> void:
	if ctx.tuning == null or ctx.tuning.option("companion_stub") != "on" or not ctx.run.companion.is_empty():
		return
	var model := Companion.new()
	for id in ["primer_coil", "ram_prow", "escape_vent"]:
		model.acquire(id)
	ctx.run.companion = model.to_dict()


func _on_armor_hit(_removed: float, spill: int, _source: String) -> void:
	_redraw_force = true
	if scrapless():
		ctx.run.metrics["destroyed"] += spill
		_redraw()
		return
	if not ctx.flow.in_stage():
		var boss = ctx.boss if "boss" in ctx else null
		if boss == null or not boss.has_method("take_spill") or not boss.take_spill(ctx.player.ball_position(), _heading(), spill):
			ctx.run.metrics["destroyed"] += spill
			ctx.run.metrics["arena_destroyed"] += spill
		_redraw()
		return
	scrap.drop_recovery(ctx.terrain, ctx.player.ball_position(), _heading(), spill, RunState.SPILL_CLUSTERS, scrap_rng)
	_redraw()


func _step_armor(ball: Vector3, delta: float) -> void:
	var run = ctx.run
	for value in scrap.recovered_values:
		run.recover_mass(value)
	for value in scrap.expired_values:
		run.note_spill_expired(value)
	run.mitigation = effects.damage_reduction
	run.brace_hook = effects.brace_share_for
	run.deflect_hook = effects.deflect_for
	run.ward_hook = effects.ward_floor_for
	var grounded: bool = ctx.player.state.grounded and ctx.flow.state in [ctx.flow.STAGE, ctx.flow.BEACON, ctx.flow.GATES]
	var planar: Vector3 = ctx.player.planar_velocity()
	var wear_delta := delta * HotwireRules.wear_scale(tread_fitted())
	run.wear_step(wear_delta, planar.length(), ctx.tuning.f("cruise"), grounded and not get_tree().paused and not shop.clock_paused())
	if scrap.recovery_count() > 0 and planar.length() > 1.0 and planar.dot(ctx.terrain.entry_heading(run.stage)) < 0.0:
		run.metrics["reverse_seconds"] += delta


func _physics_process(delta: float) -> void:
	if ctx == null or not ctx.flow.in_play():
		return
	if not _declared:
		_declare()
	var run = ctx.run
	if run != null:
		_sync_lenticular_cache(run)
	var ball: Vector3 = ctx.player.ball_position()
	var speed: float = ctx.player.planar_velocity().length()
	scrap.heft = ctx.run.heft()
	if _shell_window > 0.0:
		_shell_window -= delta
		if _shell_window <= 0.0:
			_shell_window = 0.0
			_refresh_air_mod()
	var sprinting_now := _sprinting()
	if sprinting_now != _sprint_seen:
		_sprint_seen = sprinting_now
		if shell_fitted():
			_refresh_air_mod()
	var gliding_now := _gliding()
	if gliding_now != _glide_seen:
		_glide_seen = gliding_now
		if shell_fitted():
			_refresh_air_mod()
	var horde_now := _horde_active()
	var b_tick := Engine.get_physics_frames()
	_step_tread(delta)
	if not horde_now or b_tick % 6 == 5:
		makers.step(delta * 6.0 if horde_now else delta)
	_rod_budget = minf(ROD_PER_SECOND, _rod_budget + ROD_PER_SECOND * delta)
	_shrapnel_budget = minf(SHRAPNEL_PER_SECOND, _shrapnel_budget + SHRAPNEL_PER_SECOND * delta)
	if not horde_now or (b_tick % 3) == 0:
		scrap.magnet_scale = sheet.magnet * effects.magnet_boost()
	clock.paused = shop.clock_paused()
	clock.cursed = ctx.run.cursed()
	clock.advance(delta, ctx.run.run_time, ctx.flow.in_stage())
	if ctx.flow.in_stage():
		scrap.horde_active = _horde_active()
		scrap.set_deferred_sync(true)
		if _caches_pending:
			_place_rib_caches()
		if not scrapless():
			_redraw_defer = true
			var ran_scrap: bool = not horde_now or (b_tick % 3) == 0
			var taken: Array[Vector3] = []
			if ran_scrap:
				taken = scrap.step(ball, speed, delta * 3.0 if horde_now else delta)
			else:
				scrap.step_panels(ball, speed, delta)
			if not taken.is_empty():
				var has_rod := _has_lightning_rod
				var has_pickup_listeners := not (effects.by_kind.get(Triggers.Kind.ON_PICKUP, []) as Array).is_empty()
				ctx.run.add_scrap(taken.size(), taken[0])
				var horde_pick := _horde_active()
				if has_pickup_listeners:
					if horde_pick:
						_horde_pickup_count += taken.size()
						_horde_pickup_at = taken[0]
						_horde_pickup_lent = false
						if _horde_pickup_count >= 4 or (Engine.get_physics_frames() & 3) == 0:
							var batch_proc := Triggers.DISCRETE_PROC * minf(float(_horde_pickup_count), 4.0)
							_horde_pickup_count = 0
							_post(Triggers.Kind.ON_PICKUP, "scrap", batch_proc, _horde_pickup_at)
					elif taken.size() <= 3:
						for pos in taken:
							_post(Triggers.Kind.ON_PICKUP, "scrap", Triggers.DISCRETE_PROC, pos)
					else:
						var posts := 3
						var step_i := maxi(1, taken.size() / posts)
						var batch_proc := Triggers.DISCRETE_PROC * minf(float(taken.size()) / float(posts), 4.0)
						for p_idx in posts:
							_post(Triggers.Kind.ON_PICKUP, "scrap", batch_proc, taken[mini(p_idx * step_i, taken.size() - 1)])
				else:
					var has_lent_pickup := _has_any_lenticular and (
						not (_lenticular_muts_by_kind[Triggers.Kind.ON_PICKUP] as Array).is_empty()
						or not (_lenticular_bonds_by_kind[Triggers.Kind.ON_PICKUP] as Array).is_empty()
					)
					if has_lent_pickup:
						if horde_pick:
							_horde_pickup_count += taken.size()
							_horde_pickup_at = taken[0]
							_horde_pickup_lent = true
							if _horde_pickup_count >= 4 or (Engine.get_physics_frames() & 3) == 0:
								_horde_pickup_count = 0
								_post(Triggers.Kind.ON_PICKUP, "scrap", Triggers.DISCRETE_PROC, _horde_pickup_at)
						else:
							_post(Triggers.Kind.ON_PICKUP, "scrap", Triggers.DISCRETE_PROC, taken[0])
				if has_rod and _rod_budget >= 1.0:
					_pending_rod_shots = mini(_pending_rod_shots + taken.size(), int(ROD_PER_SECOND))
			if taken.is_empty() and _horde_pickup_count > 0 and (Engine.get_physics_frames() & 3) == 0:
				var pend_proc := Triggers.DISCRETE_PROC if _horde_pickup_lent else Triggers.DISCRETE_PROC * minf(float(_horde_pickup_count), 4.0)
				_horde_pickup_count = 0
				_post(Triggers.Kind.ON_PICKUP, "scrap", pend_proc, _horde_pickup_at)
			if taken.is_empty() and _pending_rod_shots > 0 and _has_lightning_rod and _rod_budget >= 1.0:
				var rod_target: Node3D = null
				var rod_queried := false
				var rod_sent := 0
				var rod_cap: int = 1 if _horde_active() else ROD_STRIKE_BATCH
				while _pending_rod_shots > 0 and rod_sent < rod_cap and _rod_budget >= 1.0:
					if not rod_queried or not is_instance_valid(rod_target) or (rod_target.has_method("is_dead") and rod_target.is_dead()):
						rod_queried = true
						var targets := _enemies_near(ball, ROD_REACH, 1)
						rod_target = targets[0] if not targets.is_empty() else null
					if rod_target == null:
						_pending_rod_shots = 0
						break
					_pending_rod_shots -= 1
					rod_sent += 1
					_lightning_rod_hit(ball, rod_target)
			elif not _has_lightning_rod:
				_pending_rod_shots = 0
			if ran_scrap and not scrap.cog_values.is_empty():
				for value in scrap.cog_values:
					_pending_cogs += int(value)
			if _pending_cogs > 0:
				if taken.is_empty() or _cog_defer_streak >= 1:
					_cog_defer_streak = 0
					var cog_pay := _pending_cogs
					_pending_cogs = 0
					ctx.run.add_cogs(cog_pay)
					ctx.events.cogs_collected.emit(cog_pay, ctx.run.cogs)
				else:
					_cog_defer_streak += 1
			var had_panel: bool = not scrap.panel_takes.is_empty()
			if had_panel:
				_defer_panel_recompute = true
				_panel_recompute_dirty = false
				for take in scrap.panel_takes:
					ctx.run.add_panel(String(take["id"]), take["at"], bool(take["jackpot"]))
				scrap.panel_takes.clear()
				_defer_panel_recompute = false
				if _panel_recompute_dirty:
					_panel_recompute_dirty = false
					recompute()
			_redraw_defer = false
			if _redraw_dirty:
				var ftick := Engine.get_physics_frames()
				if not horde_now or ((ftick % 24) == 11 and ftick - _horde_redraw_tick >= 24):
					_horde_redraw_tick = ftick
					_redraw()
		var horde_tick := horde_now
		var ftick := Engine.get_physics_frames()
		if not horde_tick or (ftick % 6) == 2:
			var world_dt := delta * 6.0 if horde_tick else delta
			_step_fabricators(ball, world_dt)
	var horde_out := horde_now
	var ftick_out := Engine.get_physics_frames()
	if not horde_out or (ftick_out % 6) == 2:
		var out_dt := delta * 6.0 if horde_out else delta
		if ctx.run.armor_mode:
			_step_armor(ball, out_dt)
		if gates.step(ball, _heading()):
			ctx.events.reward_offered.emit(gates.offers)
	_step_elements(ball, delta)
	_step_synergies(ball, delta)
	field.step(delta)
	_step_loot(delta)
	if not horde_now or (b_tick % 5) == 4:
		for score in lanes.step(delta * 5.0 if horde_now else delta):
			if ctx.codex != null:
				ctx.codex.mark_discovered(score[0], score[1], PARTICIPANTS)
	if not horde_now or (b_tick % 3) == 2:
		scrap.flush_multimeshes()


func _step_fabricators(ball: Vector3, delta: float) -> void:
	for fab in fabricators.step(ball, delta, ctx.run.cogs, ctx.run.parts):
		ctx.events.world_fact.emit("fabricator_used", fab["at"])
		var part_id: String = fab["part_id"]
		if ctx.run.spend_cogs(Fabricators.hoop_price(part_id, Parts.priced_count(ctx.run.parts))):
			fabricators.sold(fab)
			ctx.run.add_part(part_id, "fabricator")


func _step_elements(ball: Vector3, delta: float) -> void:
	if _trail <= 0.0 and _shots.is_empty() and _slams.is_empty() and Engine.get_physics_frames() % 4 != 0:
		return
	if _trail > 0.0:
		_trail -= delta
		_trail_ticks += 1
		for element in sheet.elements_for("dash"):
			field.apply(element, ball, "dash")
		if _trail_ticks % PUFF_EVERY == 0:
			field.puff(ball)
	if Engine.get_physics_frames() % 4 == 0:
		for element in sheet.elements_for("roll_on_water"):
			field.apply(element, ball, "roll")
	for at in _shots:
		for element in sheet.elements_for("shot"):
			field.apply(element, at, "shot")
	_shots.clear()
	var horde := _horde_active()
	if not _slams.is_empty():
		var slam_budget := mini(HORDE_SLAM_BUDGET, _slams.size()) if horde else _slams.size()
		for _si in slam_budget:
			var slam: Dictionary = _slams.pop_front()
			_resolve_slam(slam["at"], slam["strength"])


func _resolve_slam(at: Vector3, strength: float) -> void:
	var elements: Array = sheet.elements_for("slam")
	for element in elements:
		if element == "arc":
			_arc_burst(at, strength)
		elif element != "frost":
			field.apply(element, at, "slam")
	field.apply("kinetic", at, "slam")
	if "frost" in elements:
		_frost_ring(at)


func _arc_burst(at: Vector3, strength: float) -> void:
	var reach := ARC_RADIUS * (0.6 + 0.4 * strength)
	field.flash_ring(at + Vector3.DOWN * 0.8, reach, Palette.ARC)
	var damage: float = ARC_DAMAGE * strength * sheet.mod("weapon_damage") * damage_mult()
	var horde := _horde_active()
	var hits := 0
	for enemy in _enemies_near(at, reach, ARC_TARGETS):
		if horde and hits >= 1:
			_pending_synergy_strikes.append([enemy, "arc", damage, "arc_burst"])
		else:
			_strike(enemy, "arc", damage)
		hits += 1
	field.apply("arc", at, "slam")


func _frost_ring(at: Vector3) -> void:
	field.apply("frost", at, "slam")
	var horde := _horde_active()
	if horde:
		return
	var existing: int = field.slab_count()
	if existing >= 40:
		return
	var step := 2 if existing >= 24 else 1
	for i in range(0, 6, step):
		var angle := TAU * float(i) / 6.0
		field.apply("frost", at + Vector3(cos(angle), 0.0, sin(angle)) * REFREEZE_RING, "slam")


func _grant_evolutions() -> void:
	for part_id in Synergies.evolutions_ready(ctx.run.parts):
		ctx.events.evolution_fired.emit(part_id)
		ctx.run.add_part(part_id, "evolution")


func synergy_read() -> Array:
	return sheet.synergies.map(func(key):
		var row := Synergies.row_any(String(key))
		return {"id": key, "name": row.get("name", key), "maker": row.get("maker", "")})


func _step_synergies(ball: Vector3, delta: float) -> void:
	if _rams.is_empty() and _kills.is_empty() and _landings.is_empty() and _pending_synergy_strikes.is_empty() and not _has_tesla_pylon and not _has_pinwheel and _pinwheel_cut.is_empty():
		_tesla_clock = 0.0
		_pinwheel_clock = 0.0
		return
	var horde := _horde_active()
	var struck := 0
	var hit_cap: int = (HORDE_SYNERGY_STRIKE_BUDGET if _pending_synergy_strikes.size() > 10 else HORDE_SYNERGY_STEADY_BUDGET) if horde else 9999
	if not _pending_synergy_strikes.is_empty():
		var drain_budget := hit_cap if horde else _pending_synergy_strikes.size()
		var si := 0
		var n := _pending_synergy_strikes.size()
		while si < n and struck < drain_budget:
			var job: Array = _pending_synergy_strikes[si]
			si += 1
			if not is_instance_valid(job[0]):
				continue
			var target: Node3D = job[0] as Node3D
			if target == null or (target.has_method("is_dead") and target.is_dead()):
				continue
			struck += 1
			var syn_id := String(job[3])
			if syn_id == "tesla_pylon":
				_strike(target, String(job[1]), float(job[2]))
				_fire(syn_id, target, target.global_position)
				field.zap_line(ball, target.global_position)
			elif syn_id == "arc_burst":
				_strike(target, String(job[1]), float(job[2]))
			else:
				_synergy_hit(target, float(job[2]), syn_id)
		if si >= n:
			_pending_synergy_strikes.clear()
		else:
			_pending_synergy_strikes = _pending_synergy_strikes.slice(si)
	if not _rams.is_empty():
		var ram_budget := mini(HORDE_RAM_BUDGET, _rams.size()) if horde else _rams.size()
		for _ri in ram_budget:
			var at: Vector3 = _rams.pop_front()
			field.flash_ring(at, WRECK_RADIUS, Palette.AMBER)
			var wrecked := false
			var hits := 0
			for enemy in _enemies_near(at, WRECK_RADIUS, WRECK_TARGETS):
				if enemy.global_position.distance_squared_to(at) > 0.25:
					wrecked = true
					if horde and (hits >= 1 or struck >= hit_cap):
						_pending_synergy_strikes.append([enemy, SYNERGY_KIND, WRECK_FORCE, "wrecking_ball"])
					else:
						_synergy_hit(enemy, WRECK_FORCE, "wrecking_ball")
						struck += 1
					hits += 1
			if not wrecked:
				_fire("wrecking_ball", null, at)
	if not _kills.is_empty():
		if _shrapnel_budget >= 1.0:
			var kill_budget := mini(HORDE_KILL_BUDGET, _kills.size()) if horde else _kills.size()
			var ki := 0
			while ki < kill_budget and not _kills.is_empty() and _shrapnel_budget >= 1.0:
				var at: Vector3 = _kills.pop_front()
				ki += 1
				_shrapnel_budget -= 1.0
				field.shard_burst(at)
				var burst_targets := _enemies_near(at, SHRAPNEL_RADIUS, SHRAPNEL_TARGETS)
				var hits := 0
				for enemy in burst_targets:
					if horde and (hits >= 1 or struck >= hit_cap):
						_pending_synergy_strikes.append([enemy, SYNERGY_KIND, SHRAPNEL_FORCE, "shrapnel_bloom"])
					else:
						_synergy_hit(enemy, SHRAPNEL_FORCE, "shrapnel_bloom")
						struck += 1
					hits += 1
				if burst_targets.is_empty():
					_fire("shrapnel_bloom", null, at)
			if _shrapnel_budget < 1.0:
				_kills.clear()
		else:
			_kills.clear()
	if not _landings.is_empty():
		var land_budget := mini(HORDE_LAND_BUDGET, _landings.size()) if horde else _landings.size()
		for _li in land_budget:
			var impact: float = float(_landings.pop_front())
			field.flash_ring(ball + Vector3.DOWN * 0.8, GLACIER_RADIUS, ElementField.ICE)
			var ring_targets := _enemies_near(ball, GLACIER_RADIUS, GLACIER_TARGETS)
			var hits := 0
			for enemy in ring_targets:
				if horde and (hits >= 1 or struck >= hit_cap):
					_pending_synergy_strikes.append([enemy, SYNERGY_KIND, impact * 1.5, "glacier_hull"])
				else:
					_synergy_hit(enemy, impact * 1.5, "glacier_hull")
					struck += 1
				hits += 1
			if ring_targets.is_empty():
				_fire("glacier_hull", null, ball)
		_frost_ring(ball)
	if _has_tesla_pylon and (ctx.player.kit.mounted or ctx.player.kit.hooked):
		_tesla_clock -= delta
		if _tesla_clock <= 0.0:
			_tesla_clock = TESLA_EVERY
			var arc_dmg: float = TESLA_DAMAGE * float(sheet.mod("weapon_damage")) * damage_mult()
			var hits := 0
			for enemy in _enemies_near(ball, TESLA_REACH, TESLA_TARGETS):
				if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
					continue
				if horde and (hits >= 1 or struck >= hit_cap):
					_pending_synergy_strikes.append([enemy, "arc", arc_dmg, "tesla_pylon"])
				else:
					_strike(enemy, "arc", arc_dmg)
					_fire("tesla_pylon", enemy, enemy.global_position)
					field.zap_line(ball, enemy.global_position)
					struck += 1
				hits += 1
	else:
		_tesla_clock = 0.0
	if not _pinwheel_cut.is_empty() and (not horde or (Engine.get_physics_frames() & 3) == 0):
		var cut_dt := delta * 4.0 if horde else delta
		for id in _pinwheel_cut.keys():
			_pinwheel_cut[id] -= cut_dt
			if _pinwheel_cut[id] <= 0.0:
				_pinwheel_cut.erase(id)
	if _has_pinwheel and ctx.player.speed_tier() >= PINWHEEL_TIER:
		_pinwheel_clock -= delta
		if _pinwheel_clock <= 0.0:
			_pinwheel_clock = PINWHEEL_EVERY
			field.flash_ring(ball, PINWHEEL_RADIUS, Palette.AMBER)
		if (not horde and Engine.get_physics_frames() % 3 == 0) or (horde and Engine.get_physics_frames() % 6 == 0):
			var hits := 0
			for enemy in _enemies_near(ball, PINWHEEL_RADIUS, PINWHEEL_TARGETS):
				if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
					continue
				if not _pinwheel_cut.has(enemy.get_instance_id()):
					_pinwheel_cut[enemy.get_instance_id()] = PINWHEEL_EVERY
					if horde and (hits >= 1 or struck >= hit_cap):
						_pending_synergy_strikes.append([enemy, SYNERGY_KIND, PINWHEEL_FORCE, "pinwheel"])
					else:
						_synergy_hit(enemy, PINWHEEL_FORCE, "pinwheel")
						struck += 1
					hits += 1
	else:
		_pinwheel_clock = 0.0


func _lightning_rod(ball: Vector3) -> void:
	if _rod_budget < 1.0:
		return
	var targets := _enemies_near(ball, ROD_REACH, 1)
	if targets.is_empty():
		return
	_lightning_rod_hit(ball, targets[0])


func _lightning_rod_hit(ball: Vector3, target: Node3D) -> void:
	if _rod_budget < 1.0 or not is_instance_valid(target):
		return
	_rod_budget -= 1.0
	field.zap_line(ball, target.global_position)
	_strike(target, "arc", ROD_DAMAGE * sheet.mod("weapon_damage") * damage_mult())
	_fire("lightning_rod", target, target.global_position)


var _sh_cached = null


func _horde_active() -> bool:
	if _sh_cached == null and ctx != null:
		var spawner = ctx.spawner
		if spawner != null:
			_sh_cached = spawner.get("spatial_hash")
		if _sh_cached == null:
			var combat_ref = ctx.get("combat")
			_sh_cached = combat_ref.get("spatial_hash") if combat_ref != null else null
	return _sh_cached != null and _sh_cached.size() > 24


func _enemies_near(at: Vector3, radius: float, count: int) -> Array[Node3D]:
	if count <= 0:
		return []
	if _sh_cached == null and ctx != null:
		var spawner = ctx.spawner
		if spawner != null:
			_sh_cached = spawner.get("spatial_hash")
		if _sh_cached == null:
			var combat_ref = ctx.get("combat")
			_sh_cached = combat_ref.get("spatial_hash") if combat_ref != null else null
	var sh = _sh_cached
	if sh != null and sh.size() > 0:
		return sh.query_nearest_k(at, radius, count)
	var radius_sq := radius * radius
	var candidates: Array = get_tree().get_nodes_in_group("enemy")
	if count == 1:
		var best: Node3D = null
		var best_d2 := radius_sq
		for node in candidates:
			var enemy := node as Node3D
			if enemy != null and is_instance_valid(enemy):
				var d2 := enemy.global_position.distance_squared_to(at)
				if d2 <= best_d2:
					best_d2 = d2
					best = enemy
		var out_one: Array[Node3D] = []
		if best != null:
			out_one.append(best)
		return out_one
	var near: Array[Node3D] = []
	var near_d2: PackedFloat32Array = PackedFloat32Array()
	for node in candidates:
		var enemy := node as Node3D
		if enemy != null and is_instance_valid(enemy):
			var d2 := enemy.global_position.distance_squared_to(at)
			if d2 <= radius_sq:
				if near.size() < count:
					var ins := near.size()
					while ins > 0 and near_d2[ins - 1] > d2:
						ins -= 1
					near.insert(ins, enemy)
					near_d2.insert(ins, d2)
				elif d2 < near_d2[count - 1]:
					var ins := count - 1
					while ins > 0 and near_d2[ins - 1] > d2:
						ins -= 1
					near.insert(ins, enemy)
					near_d2.insert(ins, d2)
					near.pop_back()
					near_d2.resize(count)
	return near


func _strike(enemy: Node3D, kind: String, force: float) -> void:
	var spawner = ctx.get("spawner") if ctx != null else null
	if spawner != null and is_instance_valid(enemy):
		spawner.strike(enemy, kind, force)


func _synergy_hit(enemy: Node3D, force: float, synergy_id: String) -> void:
	if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
		return
	_strike(enemy, SYNERGY_KIND, force * SYNERGY_PUNCH * ctx.run.heft())
	_fire(synergy_id, enemy, enemy.global_position)


var _relic_fx := {}


func damage_mult() -> float:
	if is_instance_valid(_run_cached) and _run_cached is RunState:
		return 1.0 + (_run_cached as RunState).curse_damage_bonus()
	var run = ctx.get("run") if ctx != null else null
	if run is RunState:
		_run_cached = run
		return 1.0 + (run as RunState).curse_damage_bonus()
	return 1.0 + (float(run.curse_damage_bonus()) if run != null and run.has_method("curse_damage_bonus") else 0.0)


func sync_curses() -> void:
	var run = ctx.get("run") if ctx != null else null
	if run == null:
		return
	if clock != null:
		clock.cursed = run.cursed()
	var tuning = ctx.get("tuning") if ctx != null else null
	if sheet != null and tuning != null:
		tuning.set_mod("weapon_damage", sheet.mod("weapon_damage") * damage_mult())


func _on_relic_gained(_part_id: String, _source: String) -> void:
	sync_relics()


func sync_relics() -> void:
	var abilities = ctx.player.get("abilities") if ctx.player != null else null
	if abilities == null:
		return
	_adopt_saved_relics()
	var held := Relics.held(ctx.run.parts)
	var touched := false
	for slot in AbilityState.SLOTS:
		var want: String = held.get(slot, "")
		if not Relics.has(want):
			want = ""
		var fx: Dictionary = _relic_fx.get(slot, {})
		if String(fx.get("relic", "")) == want:
			continue
		if not fx.is_empty():
			_relic_undo(abilities, slot, fx)
			_relic_fx.erase(slot)
		if want != "":
			_relic_fx[slot] = _relic_apply(abilities, slot, want)
		touched = true
	if touched and ctx.player.has_method("refit"):
		ctx.player.refit()


func _adopt_saved_relics() -> void:
	if ctx.run.relics.is_empty():
		return
	for slot in ctx.run.relics:
		var part_id := Relics.part_of(String(ctx.run.relics[slot]))
		if part_id != "" and not part_id in ctx.run.parts:
			ctx.run.parts.append(part_id)
	ctx.run.relics.clear()
	recompute()


func _relic_apply(abilities, slot: String, relic_id: String) -> Dictionary:
	var row := Relics.row(relic_id)
	var fx := {"relic": relic_id, "prev": abilities.id_of(slot), "swapped": false,
		"cooldown": float(row.get("cooldown", 1.0)), "charges": int(row.get("charges", 0))}
	if Relics.swap_of(relic_id) != "":
		abilities.swap(slot, Relics.swap_of(relic_id))
		fx["swapped"] = true
	var s = abilities.slot(slot)
	abilities.set_cooldown_scale(slot, s.cooldown_scale * fx["cooldown"])
	if fx["charges"] > 0:
		abilities.set_max_charges(slot, s.max_charges + fx["charges"])
		abilities.grant(slot, fx["charges"])
	return fx


func _relic_undo(abilities, slot: String, fx: Dictionary) -> void:
	var s = abilities.slot(slot)
	if fx["charges"] > 0:
		abilities.set_max_charges(slot, s.max_charges - fx["charges"])
	abilities.set_cooldown_scale(slot, s.cooldown_scale / fx["cooldown"])
	var tree = ctx.player.tree if ctx.player != null else null
	var tree_owns: bool = tree != null and tree.gives_swap(slot, Relics.swap_of(fx["relic"]))
	if fx["swapped"] and abilities.id_of(slot) == Relics.swap_of(fx["relic"]) and not tree_owns:
		abilities.swap(slot, fx["prev"])

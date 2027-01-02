extends Node

const Tuning := preload("res://src/movement/tuning.gd")
const Companion := preload("res://src/core/companion.gd")
const InPieces := preload("res://src/core/in_pieces.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const CalledShot := preload("res://src/build/called_shot.gd")
const HookRacks := preload("res://src/build/hook_racks.gd")
const RingRows := preload("res://src/core/ring_rows.gd")
const HullMark := preload("res://src/world/hull_mark.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const ElementField := preload("res://src/build/element_field.gd")
const FieldRig := preload("res://src/build/field_rig.gd")
const Elements := preload("res://src/build/elements.gd")
const Accretion := preload("res://src/build/accretion.gd")
const PairSeat := preload("res://src/build/pair_seat.gd")
const RamWave := preload("res://src/build/ram_wave.gd")
const TornTools := preload("res://src/build/torn_tools.gd")
const RuleBreakers := preload("res://src/build/rule_breakers/rules.gd")
const Parts := preload("res://src/build/parts.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const HotwireRules := preload("res://src/build/hotwire_rules.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Hunts := preload("res://src/build/hunts.gd")
const StatCache := preload("res://src/build/stat_cache.gd")
const Palette := preload("res://src/core/palette.gd")
const Triggers := preload("res://src/build/triggers.gd")
const ItemEffects := preload("res://src/build/item_effects.gd")
const RunClock := preload("res://src/build/run_clock.gd")
const Shop := preload("res://src/build/shop.gd")
const Lanes := preload("res://src/build/lanes.gd")
const RunState := preload("res://src/core/run_state.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Relics := preload("res://src/build/relics.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ActiveOffers := preload("res://src/combat/actives/active_offers.gd")
const MakerBonuses := preload("res://src/build/maker_bonuses.gd")
const MakerSets := preload("res://src/build/maker_sets.gd")
const Panels := preload("res://src/build/panels.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const PanelShell := preload("res://src/build/panel_shell.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const Consumables := preload("res://src/build/consumables.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")


const GATE_CHOICES := 2
# The rarities of the part that a second and a third ring add.
const OVERTIME_TABLES := [["rare"], ["rare", "relic"]]
const OVERTIME_ACTIVES := ["rare", "relic"]
const SHELL_SCRAP_PER_HP := 5.0
const SHELL_AIR_FACTOR := 0.75
const RIVETED_SHELL := "riveted_shell"
const RIVETED_ARMOUR := HotwireRules.RIVETED_ARMOUR
const RIVETED_SHARE := HotwireRules.RIVETED_SHARE
const RIVETED_AIR_FACTOR := HotwireRules.RIVETED_AIR_FACTOR
# What scrap must pay of one blow before the shell shows its plate, in health: a harm that goes on asks 1 or 2 a tick.
const SHELL_SIGN_FROM_HP := 4.0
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
# How far beside that line a piece can lie.
const WARDEN_LINE_WIDE := 8.0
# One whose wreck stays lies in his scrap: it is thrown this wide and still within what flies after the ball.
const WRECK_SCATTER_M := 5.5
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
var _combat
var scrap
var gates
var racks
var field
var field_rig := FieldRig.new()
var accretion
var pair_seat: PairSeat
var waves: RamWave
var torn_tools: TornTools
var rules: RuleBreakers
var panel_shell
var dropper = Panels.Dropper.new()
var panel_rng := RandomNumberGenerator.new()
var scrap_rng := RandomNumberGenerator.new()
var chain_rng := RandomNumberGenerator.new()
const GATE_CARDS := "gate_cards"
const TABLE_CLEARED := "park_table_cleared"
const LOOT := "loot"
const LAID := "laid_scrap"
const LYING := "lying"
const BOULDER := "boulder"
const RACKS := "racks"
var _vaults_paid := 0
var _overtimes_paid := 0
# What the yard's pot shows: drawn when the bell is offered and paid as it was shown.
var _overtime_shown: OvertimeDraw = null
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
var loot_rng := RandomNumberGenerator.new()
const LOOT_SEED := 20260927
var _active_proc_part := ""
var _last_strike_kind := ""
var _last_smash_frame := -1
var _reaction_frame := -1
var _reaction_cells := {}
var _speed_tier := 0
var _redraw_defer := false
var _collecting_panels := false
var _redraw_dirty := false
var _redraw_force := true
var _redraw_queued := false
var _recompute_parts_sig: Array = []
var _recompute_tier := -1
var _recompute_shot_mask := -1
var _recompute_table = null
var _recompute_player = null
var _recompute_class_def = null
var _recompute_panel_keys: Array = []
var _recompute_weapon_id := ""
var _recompute_weapon_rate := -1.0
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
var _shell_shut_left := 0.0
var _air_seen := 0.0
var _air_rest := 0.0
var _sprint_seen := false
var _glide_seen := false
# Where the pieces of the Warden lie, from one end of the line to the other. Empty: none here.
var _warden_dropped: Array[Vector3] = []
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
const BIG_WRECK_RADIUS := 11.0
const BIG_WRECK_TARGETS := 12
const GLACIER_TARGETS := 4
const ARC_TARGETS := 6
const HORDE_BUS_ROOT_BUDGET := 12
const HORDE_SLAM_BUDGET := 2
const HORDE_SYNERGY_STRIKE_BUDGET := 9
const HORDE_TICK_STRIKE_BUDGET := 3
var _horde_redraw_tick := -100
const HORDE_RAM_BUDGET := 1
const HORDE_KILL_BUDGET := 1
const HORDE_LAND_BUDGET := 1
var _pending_rod_shots := 0
var _tick_discoveries := 0
var _horde_pickup_count := 0
var _horde_pickup_at := Vector3.ZERO
var _eligible_scratch: Array = []
var _director_cached = null
var _run_cached = null
var _stage_pay_stage := -1
var _stage_pay_cached := 1.0
var _horde_loot_accum := 0.0
var _reactions: Dictionary[int, Reaction] = {}
var _charged_hit: Reaction
var _hit_count := 0
var _charge_after := 0
var _seam := {}
var _weld_scrap := 0
var _live: Array = []
var _discovered := {}
var _armed := {}
var _fired := {}
var _found := {}
var _declared := false


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	_combat = ctx.spawner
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
	gates.playing = func() -> bool: return (ctx.flow == null or ctx.flow.in_play()) and not (ctx.screen_busy != null and ctx.screen_busy.trophy_up())
	gates.steers = func() -> Vector3: return ctx.player.held_heading()
	@warning_ignore("unsafe_method_access")
	gates.launched = func() -> bool: return ctx.player.in_launch()
	SignalWire.listen(ctx.events, "boosted", gates.ball_dashed)
	SignalWire.listen(ctx.events, "blink_used", gates.ball_dashed)
	gates.chosen.connect(_on_gate_chosen)
	gates.unbarred.connect(_on_gate_unbarred)
	if ctx.player != null and ctx.player.has_signal("put_elsewhere"):
		ctx.player.put_elsewhere.connect(gates.ball_put_down)
	field = ElementField.new()
	field.name = "ElementField"
	ctx.root.add_child(field)
	field.setup(ctx)
	field_rig.setup(ctx)
	if ctx.terrain != null and ctx.terrain.has_method("register_with_field"):
		ctx.terrain.register_with_field(field)
	field.resolved.connect(_on_element_resolved)
	field.fused.connect(_on_fused)
	field.extended_fused.connect(_on_fused)
	accretion = Accretion.new()
	ctx.player.roll_node().add_child(accretion)
	accretion.setup()
	var mount: Node3D = ctx.player.pod_mount()
	accretion.carrier = mount
	pair_seat = PairSeat.new()
	mount.add_child(pair_seat)
	pair_seat.closed.connect(_on_pair_closed)
	waves = RamWave.new()
	ctx.root.add_child(waves)
	waves.setup(ctx.terrain)
	torn_tools = TornTools.new()
	@warning_ignore("unsafe_method_access")
	ctx.root.add_child(torn_tools)
	torn_tools.setup(ctx)
	rules = RuleBreakers.new(ctx)
	panel_shell = PanelShell.new()
	ctx.player.roll_node().add_child(panel_shell)
	panel_shell.warm_views()
	bus = Triggers.Bus.new()
	effects = ItemEffects.new(self)
	clock = RunClock.new()
	shop = Shop.new(ctx, self)
	racks = HookRacks.new()
	racks.name = "HookRacks"
	ctx.root.add_child(racks)
	racks.setup(ctx)
	lanes = Lanes.new()
	makers = MakerBonuses.new(self)
	ctx.build = self
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.stage_content_cleared.connect(_on_stage_content_cleared)
	ctx.events.enemy_killed.connect(_on_enemy_killed)
	ctx.events.flow_changed.connect(_on_flow_changed)
	if ctx.get("given") != null:
		ctx.given.keep(GATE_CARDS, func() -> Array: return gates.offers.map(func(offer): return offer["part_id"]))
		ctx.given.keep(LOOT, _loot_now)
		ctx.given.keep(LAID, scrap.laid_gone)
		ctx.given.keep(LYING, scrap.lying)
		var given: ParkGiven = ctx.given
		given.keep(BOULDER, rules.boulder_now)
		ctx.given.keep(RACKS, racks.as_it_stands)
	ctx.events.part_gained.connect(_on_part_gained)
	ctx.events.part_gained.connect(_on_relic_gained)
	ctx.events.panel_gained.connect(func(_id: String, _count: int, _at: Vector3, _jackpot: bool):
		if not _collecting_panels:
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


func held_shot_bits() -> int:
	return int(_shot_fold()["bits"])


func shot_bits() -> int:
	return held_shot_bits() if _weapon_fires_bolts() else 0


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
		if not Synergies.evolution_live(part_id, ctx.run.parts):
			continue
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
		return "* completes %s *" % String(Synergies.row(completes).get("name", completes))
	var level := Parts.level_of(part_id, held)
	if level > 0 and level < LEVEL_NAMES.size():
		return "* level %s *" % LEVEL_NAMES[level]
	var starts := Parts.started_by(part_id, held) if has_perk("lens") else ""
	if starts != "":
		return "* starts %s *" % String(Synergies.row(starts).get("name", starts))
	return ""


# What the gun in hand fires in this step, before it leaves the barrel.
func on_shots(shots: Array) -> void:
	if rules != null:
		rules.on_shots(shots)


func enemies_near(at: Vector3, radius: float, count: int) -> Array[Node3D]:
	return _combat.nearest_enemies(at, radius, count) if _combat != null else []


# A blow of an item's own size: the build's weapon damage and curses raise it.
func item_hit(enemy: Node3D, damage: float, element := "", source_part := "") -> void:
	share_hit(enemy, damage * sheet.mod("weapon_damage") * damage_mult(), element, source_part)


# A share of a blow that already landed. That blow carried every modifier, so none is applied again.
func share_hit(enemy: Node3D, damage: float, element := "", source_part := "") -> void:
	if not is_instance_valid(enemy) or damage <= 0.0:
		return
	var prev_part := _active_proc_part
	if source_part != "":
		_active_proc_part = source_part
	var at := enemy.global_position
	_strike(enemy, SYNERGY_KIND, damage)
	if element != "":
		field.apply(element, at, "item")
	_active_proc_part = prev_part


func item_procs() -> Dictionary:
	return effects.procs.duplicate()


func maker_target() -> String:
	var counts := MakerBonuses.project_counts(ctx.run.parts, makers.racked_id())
	var best := ""
	for maker in counts:
		if counts[maker] > counts.get(best, 0):
			best = maker
	return best


func preview_change(remove_id: String, add_id: String, active_id := "") -> Dictionary:
	var held: Array = ctx.run.parts
	var projected := held.duplicate()
	var stacks := {}
	if active_id == "":
		active_id = makers.racked_id()
	var next_active := active_id
	if ActiveOffers.is_offer(remove_id):
		if ActiveOffers.active_of(remove_id) == active_id:
			next_active = ""
	elif remove_id in projected:
		projected.erase(remove_id)
		stacks[remove_id] = -1
	if ActiveOffers.is_offer(add_id):
		next_active = ActiveOffers.active_of(add_id)
	elif add_id != "":
		projected.append(add_id)
		stacks[add_id] = stacks.get(add_id, 0) + 1
	var before := MakerBonuses.project_counts(held, active_id)
	var after := MakerBonuses.project_counts(projected, next_active)
	var old_sets := MakerSets.live_bonuses(before)
	var new_sets := MakerSets.live_bonuses(after)
	var old_tricks := Synergies.active(Parts.maker_counts(held), held)
	var new_tricks := Synergies.active(Parts.maker_counts(projected), projected)
	return {
		"before": before, "after": after, "active_before": active_id, "active_after": next_active,
		"gained": new_sets.filter(func(id): return id not in old_sets),
		"lost": old_sets.filter(func(id): return id not in new_sets),
		"completed": new_tricks.filter(func(id): return id not in old_tricks),
		"broken": old_tricks.filter(func(id): return id not in new_tricks), "stacks": stacks,
	}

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
		"max_events_seen": bus.max_events_seen, "leaked": bus.leaked(),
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


func post_trigger(kind: int, source: String, proc: float, at: Vector3, enemy: Node3D = null, amount := 0.0,
		origin_part := "", extra_context: Dictionary = {}) -> void:
	if proc <= 0.0:
		return
	var flow = ctx.get("flow") if ctx != null else null
	if flow != null and not flow.in_play():
		return
	bus.post(Triggers.Commitment.new(kind, source, proc, at, enemy, amount, 0, origin_part, extra_context))
	if bus.in_pass:
		return
	var reaction: Reaction = _reactions.get(kind)
	if kind == Triggers.Kind.ON_HIT:
		if reaction == null and _charged_hit == null:
			return
		if source == SYNERGY_KIND or source == "fusion" or (_combat != null and _combat.pending_strike_source() == "item_proc"):
			return
		if _charged_hit != null:
			_hit_count += 1
			if _hit_count == _charge_after:
				_hit_count = 0
				reaction = _charged_hit
	if reaction != null:
		bus.post(PartHit.new(kind, reaction, at, enemy))


# Fit once when gear changes. A shot already in flight keeps that loadout.
class Reaction:
	var count := 0
	var first_id := ""
	var damage := 0.0
	var damage_part := ""
	var elements: Array[Dictionary] = []
	var links: Array[Dictionary] = []
	var flashes: Array[Dictionary] = []
	var last_flash := -1.0

	func add(row: Dictionary) -> void:
		var link := row.has("pair")
		var id := String(row.id if link else row.part_id)
		count += 1
		if count == 1:
			first_id = id
		var amount := float(row.get("damage", 0.0))
		if amount > 0.0:
			if damage_part == "":
				damage_part = id
			damage += amount
		var element := String(row.get("element", ""))
		if element != "":
			var radius := float(row.get("radius_m", 2.5 if link else 2.0))
			var targets := links if link else elements
			targets.append({
				"element": element, "radius": radius,
				"key": "frost:%.2f" % radius if element == "frost" else element,
				"source": "lenticular_bond" if link else "lenticular",
			})
		if row.get("hook") == "trigger_bus":
			flashes.append({
				"id": "lenticular_" + id, "name": row.get("name", ""),
				"icon": "el_" + element if element != "" else "cat_offense",
				"life": clampf(float(row.get("duration_s", 1.2)), 0.4, 2.5),
			})

	func flash(buffs, now: float) -> void:
		if buffs == null or flashes.is_empty():
			return
		if last_flash >= 0.0 and now >= last_flash and now - last_flash < 0.15:
			return
		last_flash = now
		for f in flashes:
			buffs.post_short_flash(f.id, f.icon, Palette.AMBER, f.life, "", f.name, true)


class PartHit extends Triggers.Commitment:
	var reaction: Reaction

	func _init(event_kind: int, fitted: Reaction, point: Vector3, target: Node3D) -> void:
		super(event_kind, "lenticular", 1.0, point, target, fitted.damage, 0, fitted.first_id if fitted.count == 1 else "")
		reaction = fitted


func _fit_reactions() -> void:
	_reactions.clear()
	_reaction_cells.clear()
	var held: Array = ctx.run.parts + ctx.run.panels
	_seam = {}
	_charged_hit = Reaction.new() if "runner_overclock" in held else null
	if _charged_hit == null:
		_hit_count = 0
	if "rivet_seam" not in held:
		_weld_scrap = 0
	for spec in Parts.active_lenticular_mutations(held) + Parts.active_pair_bonds(held):
		if spec.get("part_id") == "rivet_seam":
			_seam = spec
			continue
		var kind := Triggers.kind_of(spec.get("trigger", ""))
		if kind < 0:
			continue
		if kind == Triggers.Kind.ON_HIT and _charged_hit != null:
			_charged_hit.add(spec)
			if spec.get("part_id") == "runner_overclock":
				_charge_after = spec.every
				continue
		if not _reactions.has(kind):
			_reactions[kind] = Reaction.new()
		_reactions[kind].add(spec)


func _apply_elements(entries: Array[Dictionary], at: Vector3) -> void:
	if entries.is_empty() or field == null:
		return
	var frame := Engine.get_physics_frames()
	if frame != _reaction_frame:
		_reaction_frame = frame
		_reaction_cells.clear()
	var cell := Vector3i((at * 0.5).round())
	for row in entries:
		var seen: Dictionary = _reaction_cells.get_or_add(row.key, {})
		if seen.has(cell):
			continue
		seen[cell] = true
		if row.element == "frost":
			field.frost_patch(at, row.radius, row.source)
		else:
			field.apply(row.element, at, row.source)


func _resolve_part_hit(hit: PartHit) -> void:
	var reaction := hit.reaction
	_apply_elements(reaction.elements, hit.at)
	if reaction.damage > 0.0:
		var damage := hit.amount * hit.base_proc
		if is_instance_valid(hit.enemy):
			item_hit(hit.enemy, damage, "", reaction.damage_part)
		else:
			for foe in enemies_near(hit.at, 6.0, 3):
				item_hit(foe, damage, "", reaction.damage_part)
	reaction.flash(ctx.get("buffs"), ctx.run.stage_time)
	_apply_elements(reaction.links, hit.at)


func _connect_triggers() -> void:
	var events = ctx.events
	events.enemy_struck.connect(_on_struck_trigger)
	events.enemy_killed.connect(func(_kind: String, at: Vector3, _scrap: int):
		if ctx.run.last_kill_triggerless:
			return
		post_trigger(Triggers.Kind.ON_KILL, _last_strike_kind, Triggers.strike_proc(_last_strike_kind), at))
	for smash in ["slammed", "arc_slammed", "skid_smashed", "demo_slammed"]:
		if events.has_signal(smash):
			events.connect(smash, _on_smash_trigger.unbind(_argc(events, smash)))
	if events.has_signal("enemy_rebounded"):
		events.enemy_rebounded.connect(func(enemy: Node3D, speed: float):
			post_trigger(Triggers.Kind.ON_REBOUND, "rebound", Triggers.DISCRETE_PROC, ctx.player.ball_position(), enemy, speed))
	if events.has_signal("vault_kicked"):
		events.vault_kicked.connect(func(at: Vector3, speed: float):
			post_trigger(Triggers.Kind.ON_VAULT, "vault", Triggers.DISCRETE_PROC, at, null, speed)
			_open_shell_window())
	if events.has_signal("gauge_released"):
		events.gauge_released.connect(func(ability_id: String, fraction: float):
			post_trigger(Triggers.Kind.ON_CHARGE_RELEASE, ability_id, Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, fraction))
	if events.has_signal("cloak_broken"):
		events.cloak_broken.connect(func(reason: String):
			post_trigger(Triggers.Kind.ON_CLOAK_BREAK, reason, Triggers.DISCRETE_PROC, ctx.player.ball_position()))
	events.landed.connect(func(impact: float):
		post_trigger(Triggers.Kind.ON_LAND, "land", Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, impact))
	events.player_hit.connect(func(amount: float, source: String):
		post_trigger(Triggers.Kind.ON_DAMAGE_TAKEN, source, Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, amount))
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
	post_trigger(Triggers.Kind.ON_HIT, kind, Triggers.strike_proc(kind), at, enemy, _punch_behind(enemy, force), _active_proc_part)


# What the blow being announced is worth in damage. A ram announces its speed, a slam its strength.
func _punch_behind(enemy: Node3D, force: float) -> float:
	if _combat == null or not _combat.has_method("pending_strike_result"):
		return force
	return float(_combat.pending_strike_result(enemy).get("punch", force))


func _on_grapple_released_trigger() -> void:
	var at: Vector3 = ctx.player.ball_position()
	post_trigger(Triggers.Kind.ON_GRAPPLE_RELEASE, "grapple", Triggers.DISCRETE_PROC, at)
	for element in sheet.elements_for("grapple"):
		field.apply(element, at, "grapple")
	for element in sheet.elements_for("line"):
		field.apply(element, at, "grapple")


func _on_smash_trigger() -> void:
	var frame := Engine.get_physics_frames()
	if frame == _last_smash_frame:
		return
	_last_smash_frame = frame
	post_trigger(Triggers.Kind.ON_SMASH, "smash", Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, 1.0)


static func _argc(events: Object, signal_name: String) -> int:
	for info in events.get_signal_list():
		if info["name"] == signal_name:
			return (info["args"] as Array).size()
	return 0


func resolve_commitment(c: Triggers.Commitment, draw: float) -> void:
	if c is PartHit:
		_resolve_part_hit(c)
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
			if effects.is_part_ready(part_id) and bus.claim(part_id, c.kind):
				_eligible_scratch.append(entry)
		for entry in _eligible_scratch:
			if bus.is_cancelled():
				break
			effects.resolve_entry(entry, c, draw)
		_eligible_scratch.clear()
		return
	for entry in entries:
		var part_id: String = entry["id"]
		if (entry["has_every_cd"] and not effects.is_part_ready(part_id)) or not bus.claim(part_id, c.kind):
			continue
		var prev_part := _active_proc_part
		_active_proc_part = part_id
		effects.resolve_entry_ready(entry, c, draw)
		_active_proc_part = prev_part


func _step_loot(delta: float) -> void:
	var tier: int = ctx.player.speed_tier()
	if tier > _speed_tier:
		post_trigger(Triggers.Kind.ON_SPEED_TIER_UP, "speed", Triggers.DISCRETE_PROC, ctx.player.ball_position(), null, tier)
	_speed_tier = tier
	var horde_now := horde_active()
	var pending_n: int = bus.waiting()
	var used_load: int = _horde_tick_load() if horde_now else 0
	var busy_tick: bool = horde_now and used_load >= 3 and pending_n < HORDE_BUS_ROOT_BUDGET
	if horde_now and ((pending_n == 0 and (Engine.get_physics_frames() & 1) == 0) or (busy_tick and _horde_loot_accum < 0.035)):
		_horde_loot_accum += delta
		return
	var step_dt := delta + _horde_loot_accum
	_horde_loot_accum = 0.0
	effects.tick(step_dt, bus)
	var root_budget := 0
	if horde_now:
		root_budget = HORDE_BUS_ROOT_BUDGET if pending_n >= HORDE_BUS_ROOT_BUDGET else maxi(2, mini(HORDE_BUS_ROOT_BUDGET, (HORDE_TICK_STRIKE_BUDGET + 2 - used_load) * 2))
	bus.run(resolve_commitment, loot_rng, root_budget)


func recompute(immediate := false) -> void:
	_sync_scrap_flags()
	var tier := Parts.active_tier()
	var live_mask: int = int(ctx.tuning.f("shot_bits_live")) if ctx != null and ctx.tuning != null else -1
	var same_parts: bool = _recompute_tier == tier and _recompute_shot_mask == live_mask and is_same(Synergies.table, _recompute_table) and is_same(ctx.player, _recompute_player) and is_same(ctx.run.class_def, _recompute_class_def) and ctx.run.parts == _recompute_parts_sig
	sheet = stat_cache.sync(ctx.run.parts)
	if not same_parts:
		_fold_shot_masks()
		_recompute_weapon_rate = -1.0
	# Reactions depend on which panels were picked up, before any excess converts to stats.
	var panel_keys := _fold_panels()
	if not same_parts or panel_keys != _recompute_panel_keys:
		_fit_reactions()
		_recompute_panel_keys = panel_keys
	if not same_parts:
		effects.refresh(ctx.run.parts)
		rules.sync(ctx.run.parts, func(id: String) -> Dictionary: return Parts.def(id).get("effect"))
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


func _fold_panels() -> Array:
	panel_overflow = 0
	panel_effective = {}
	if ctx.run.panels.is_empty():
		return []
	var weapon_id: String = ctx.run.class_def.weapon_id if ctx.run.class_def != null else ""
	if _recompute_weapon_rate < 0.0 or weapon_id != _recompute_weapon_id:
		_recompute_weapon_id = weapon_id
		_recompute_weapon_rate = Panels.weapon_rate(weapon_id, ctx.run.parts)
	var rate := _recompute_weapon_rate
	var room := Panels.louvre_room(rate, sheet.mod("weapon_rate")) if rate > 0.0 else -1
	var counts: Dictionary = ctx.run.panel_counts()
	var eff: Dictionary = Panels.effective(counts, _class_id(), room)
	panel_overflow = int(eff["converted"])
	panel_effective = eff["counts"]
	Panels.fold(sheet, eff["counts"])
	return counts.keys()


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


# The cards of these upgrades name the sharper steering in every world (world_one_cards.gd), so it stays in every world.
func _card_steers(upgrade: String) -> bool:
	var tree = ctx.player.tree if ctx != null and ctx.player != null else null
	var tuning: Tuning = ctx.tuning if ctx != null else null
	return tree != null and tuning.world_one() and upgrade in tree.picks


func _second_wind_r6() -> bool:
	return _card_steers("r_second_wind")


func _smoke_trail_k5() -> bool:
	return _card_steers("k_smoke_trail")


func _gliding() -> bool:
	return ctx != null and ctx.player != null and ctx.player.kit != null and ctx.player.kit.gliding


func _sprinting() -> bool:
	return ctx != null and ctx.player != null and ctx.player.kit != null and ctx.player.kit.sprinting


func _face_runner_s4() -> bool:
	return _card_steers("s_face_runner")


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


## The held shell is shut while the ball rolls fast, and only then takes its bigger part of a hit.
func shell_shut() -> bool:
	return _shell_shut_left > 0.0 and shell_held()


## Whether the shut shell took a blow worth a sign, and not one more tick of a harm that goes on.
func shell_saves(blow: Dictionary) -> bool:
	return shell_shut() and float(blow["armoured"]) >= SHELL_SIGN_FROM_HP


func shell_armour_share() -> float:
	return RIVETED_SHARE if shell_shut() else DamageRule.ARMOUR_SHARE


func _step_shell_shut(delta: float) -> void:
	var tier: int = ctx.player.state.tier
	_shell_shut_left = HotwireRules.RIVETED_LINGER_S if tier >= SpeedTier.FAST else maxf(0.0, _shell_shut_left - delta)
	ctx.run.armour_share = shell_armour_share()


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
		var offers: Array = gates.open(ids, ctx.player.ball_position(), _heading(), ctx.run.parts)
		gates.visible = gates.is_open()
		if gates.visible:
			ctx.events.reward_offered.emit(offers)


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
	ctx.run.armour_share = shell_armour_share()
	if shell_fitted():
		ctx.tuning.set_mod("air_control", ctx.tuning.mod("air_control") * shell_air_factor())
	_note_air_factor()


func _want_chunks() -> int:
	var want := Accretion.chunks_for(ctx.run.mass)
	return mini(want, 6) if horde_active() else want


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
	if not immediate and Engine.is_in_physics_frame() and horde_active():
		_redraw_dirty = true
		if not _redraw_queued:
			_redraw_queued = true
			_flush_horde_redraw.call_deferred()
		return
	_redraw_dirty = false
	_redraw_force = false
	_show_shell()


# How far the parts and armour on the ball stand out from its middle, in metres.
func shell_reach() -> float:
	return maxf(accretion.reach(), PanelShell.extent(ctx.run.panels.size()))


func _show_shell() -> void:
	pair_seat.show_parts(ctx.run.parts)
	if not pair_seat.locking():
		pair_seat.charge(_big_hit_waits(pair_seat.pair_shown()))
	accretion.show_build(ctx.run.mass, PairSeat.rest(ctx.run.parts), sheet.synergies, ctx.run.heft_class())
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
	_show_shell()


func _codex() -> Variant:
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
	# A hunted pair wakes with its lock, which has a look and a sound of its own.
	if not Hunts.has(synergy_id):
		ctx.events.cause_armed.emit(synergy_id)


# A part that flies to the ball works at once, but the ball wears it only when it has landed. put_on() must follow.
func hold_back(part_id: String) -> void:
	accretion.hold_back(part_id)
	pair_seat.hold_back(part_id)


func put_on(part_id: String, pop := true) -> void:
	if is_instance_valid(accretion):
		accretion.put_on(part_id, pop)
	if is_instance_valid(pair_seat):
		pair_seat.put_on(part_id)


# Where the ball wears a part, from the ball's middle, once the ball has rolled on by `turn`. `none` if it has no place.
func place_worn(part_id: String, none: Transform3D, turn := Basis.IDENTITY) -> Transform3D:
	var middle: Vector3 = ctx.player.shown_position()
	var piece: Node3D = accretion.piece_of(part_id)
	if piece != null:
		var at := Transform3D(piece.global_basis.orthonormalized(), piece.global_position - middle)
		return at if accretion.on_ring() else Transform3D(turn, Vector3.ZERO) * at
	if Hunts.pair_of(part_id) != "" and pair_seat.pair_shown() == Hunts.pair_of(part_id):
		return Transform3D(pair_seat.global_basis.orthonormalized(), pair_seat.global_position - middle)
	return none


# Where on the ball a part that flies in arrives.
func arrival_point(part_id: String) -> Vector3:
	return pair_seat.global_position if Hunts.pair_of(part_id) != "" else ctx.player.shown_position()


# How a part drawn on its own must stand at the end of its way, so that the ball's own takes over unseen.
func arrival_pose(part_id: String) -> Transform3D:
	return pair_seat.arrival_pose(part_id) if Hunts.pair_of(part_id) != "" else Transform3D(Basis.IDENTITY, ctx.player.shown_position())


# The look of a pair's trick without its damage, for a guard that wears half of it.
func show_trick(synergy_id: String, at: Vector3) -> void:
	match synergy_id:
		"wrecking_ball":
			waves.start(at, WRECK_RADIUS)


func fire_synergy(synergy_id: String, body: Node3D, at: Vector3) -> void:
	ctx.events.cause_fired.emit(synergy_id, body, at)
	if _fired.has(synergy_id):
		return
	_tick_discoveries += 1
	_fired[synergy_id] = true
	_discovered[synergy_id] = true
	var entry := Synergies.row(synergy_id)
	if entry.has("found"):
		_note_found("trick:" + synergy_id, entry.found)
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
		fire_synergy("thermal_shock", null, ctx.player.ball_position())
	var row := Elements.all_rows().get(key, {}) as Dictionary
	if row.has("found"):
		_note_found("element:" + key, row["found"])
	var react_part := "element:" + key if key != "" else ""
	post_trigger(Triggers.Kind.ON_ELEMENT_REACT, String(result.get("behaviour", "react")), Triggers.DISCRETE_PROC,
		result.get("at", Vector3.ZERO), null, float(result.get("struck", 0)), react_part, result)


func _on_fused(result: Dictionary) -> void:
	var row: Dictionary = Elements.all_fusions().get(String(result["key"]), {})
	if not row.is_empty():
		_note_found("fusion:" + String(result["key"]), Elements.card_text(row))
	var fusion_key := String(result.get("key", ""))
	post_trigger(Triggers.Kind.ON_FUSION, String(result.get("behaviour", "fusion")), Triggers.DISCRETE_PROC,
		result.get("at", Vector3.ZERO), null, float(result.get("damage", 0.0)),
		"fusion:" + fusion_key if fusion_key != "" else "", result)


func _class_id() -> String:
	return ctx.run.class_id()


func set_element(trick_id: String) -> String:
	return Synergies.element(trick_id)


func _on_part_gained(part_id: String, source: String) -> void:
	recompute()
	_follow_hunt(part_id)
	for trick_id in _sets_fresh.duplicate():
		var row: Dictionary = Synergies.row(trick_id)
		if not row.is_empty():
			set_completed.emit(trick_id, row["name"], row["text"], row["color"])
	grant_evolutions()
	var d: Resource = Parts.def(part_id)
	if d != null and d.effect.get("do", "") == "ballast":
		ctx.run.add_scrap(int(d.effect.get("mass", 0)), ctx.player.ball_position(), 1.0)
	if source not in ["duplicator_spool", "alt_loadout", "evolution"] and not Relics.is_relic(part_id) \
			and not Parts.stacked_out(part_id, ctx.run.parts):
		Consumables.try_clone_pickup(ctx, ctx.spawner, "part", part_id, ctx.player.ball_position())


func _on_core_gained(source: String, at: Vector3, _total: int) -> void:
	if source != "duplicator_spool":
		Consumables.try_clone_pickup(ctx, ctx.spawner, "core", 1, at)


func _on_stage_cleared_contracts(_stage: int) -> void:
	if ctx == null or ctx.run == null or clock == null:
		return
	var at: Vector3 = ctx.player.ball_position() if ctx.player != null else Vector3.ZERO
	var caught: Array[Vector3] = scrap.settle_bursts()
	if not caught.is_empty():
		ctx.run.add_scrap(ShiftVariants.loose_scrap_value(ctx.run, caught.size()), caught[0])
	_credit_cogs()
	TradePockets.settle_overtime_contract(ctx.run, float(clock.stage_seconds), at)


func note_offered(part_id: String) -> void:
	if part_id != "":
		ctx.run.part_offers[part_id] = int(ctx.run.part_offers.get(part_id, 0)) + 1


func _on_world_fact_overrides(kind: String, _at: Vector3) -> void:
	if kind != "wall_crumbled" or scrapless() or ctx == null or ctx.run == null:
		return
	if not ctx.run.override_on("drops_from_wrecks") or loot_rng.randf() >= 0.20:
		return
	var picks: Array = Parts.roll(loot_rng, ["common", "rare"], _class_id(), ctx.run.parts, 1)
	if not picks.is_empty():
		ctx.run.add_part(picks[0], "wreck_drop")


func _on_scrap_collected(amount: int, _at: Vector3, _total: int) -> void:
	_weld(amount)
	var mass_hp: float = effects.mass_health(ctx.run.mass)
	if ctx.run.armor_mode:
		mass_hp = maxf(mass_hp, _mass_hp)
	var horde := horde_active()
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
	rules.forget()
	_hit_count = 0
	waves.clear()
	_weld_scrap = 0
	_director_cached = null
	_redraw_defer = false
	_redraw_dirty = false
	_redraw_force = true
	_redraw_queued = false
	_recompute_parts_sig.clear()
	_recompute_tier = -1
	_recompute_table = null
	_recompute_player = null
	_recompute_class_def = null
	_recompute_panel_keys.clear()
	_recompute_weapon_id = ""
	_recompute_weapon_rate = -1.0
	_relic_fx.clear()
	_live = []
	_armed.clear()
	_fired.clear()
	_mass_hp = 0.0
	_shell_window = 0.0
	_shell_shut_left = 0.0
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
	rules.forget()
	_director_cached = null
	sync_relics()
	_hotwire_restore(retry)
	if retry:
		shop.rewind_stage()
		_fired.clear()
	gates.close()
	field.clear()
	if ctx.terrain != null and ctx.terrain.has_method("register_with_field"):
		ctx.terrain.register_with_field(field)
	_trail = 0.0
	reset_queues()
	effects.reset_stage()
	clock.enter_stage(stage)
	lanes.reset()
	_vaults_paid = 0
	_overtimes_paid = 0
	_overtime_shown = null
	loot_rng.seed = hash([LOOT_SEED, ctx.flow.run_key(), stage, "loot"])
	panel_rng.seed = hash([ctx.flow.run_key(), stage, "panels"])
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
	racks.lay_out(ctx.terrain, stage)
	for at in racks.on_the_road():
		scrap.keep_clear(at, racks.CLEAR_M)
	scrap.note_laid(_kept(LAID, []))
	scrap.lay_again(_kept(LYING, []))
	scrap.set_deferred_sync(true)
	racks.stand_as_left(_kept(RACKS))
	_loot_as_left(_kept(LOOT))
	recompute(true)
	rules.boulder_as_left(_kept(BOULDER))
	grant_evolutions(true)
	InPieces.then(gates.stand_ready)


func _kept(id: String, fallback: Variant = null) -> Variant:
	return ctx.given.kept(id, fallback) if ctx.get("given") != null else fallback


# The luck of the park's drops goes on where it stood: leaving never draws again. A stream's state needs all 64 bits,
# more than a JSON number holds.
func _loot_now() -> Dictionary:
	return {"vaults": _vaults_paid, "overtimes": _overtimes_paid, "dry": dropper.dry,
		"streams": [loot_rng, panel_rng, scrap_rng, chain_rng].map(func(rng): return str(rng.state)),
		"caches": _caches_before() if _caches_pending else scrap.caches().map(func(cache): return ParkGiven.spot(cache["foot"]))}


# The caches that waited when the run was closed, or null when all of them are still to come.
func _caches_before() -> Variant:
	var loot: Variant = _kept(LOOT)
	return loot.get("caches") if loot is Dictionary else null


func _loot_as_left(left: Variant) -> void:
	if not left is Dictionary:
		return
	_vaults_paid = int(left.get("vaults", 0))
	_overtimes_paid = int(left.get("overtimes", 0))
	dropper.dry = int(left.get("dry", 0))
	var streams: Variant = left.get("streams")
	if streams is Array and streams.size() == 4 and streams.all(func(state): return state is String and state.is_valid_int()):
		var i := 0
		for rng in [loot_rng, panel_rng, scrap_rng, chain_rng]:
			rng.state = String(streams[i]).to_int()
			i += 1


func _on_stage_content_cleared(reason: String) -> void:
	if reason == "arena_retry":
		_fired.clear()
	sync_relics()
	scrap.clear()
	_warden_dropped = []
	racks.clear()
	gates.close()
	field.clear()
	_trail = 0.0
	reset_queues()
	scrap.set_deferred_sync(false)
	recompute(true)


func reset_queues() -> void:
	field_rig.reset()
	_slams.clear()
	_rams.clear()
	_kills.clear()
	_landings.clear()
	_shots.clear()
	_pending_synergy_strikes.clear()
	_pinwheel_cut.clear()
	_pending_rod_shots = 0
	_tick_discoveries = 0
	_horde_pickup_count = 0
	_horde_pickup_at = Vector3.ZERO
	_reaction_frame = -1
	_reaction_cells.clear()
	_rod_budget = ROD_PER_SECOND
	_shrapnel_budget = SHRAPNEL_PER_SECOND
	_horde_loot_accum = 0.0
	_tesla_clock = 0.0
	_pinwheel_clock = 0.0
	if bus != null:
		bus.clear()


func horde_active() -> bool:
	return _combat != null and _combat.horde_active()


func _horde_tick_load() -> int:
	if _combat == null:
		return _tick_discoveries * 2
	return int(_combat.tick_strike_count()) + int(_combat.tick_kill_count()) * 2 + _tick_discoveries * 2


func queue_stats() -> Dictionary:
	return {
		"slams": _slams.size(),
		"rams": _rams.size(),
		"kills": _kills.size(),
		"landings": _landings.size(),
		"shots": _shots.size(),
		"synergy_strikes": _pending_synergy_strikes.size(),
		"bus_pending": bus.waiting() if bus != null else 0,
	}


# Cogs from somebody who is no machine, at most as many as one worth that much would have dropped here.
func give_cogs(at: Vector3, worth: float) -> int:
	if scrapless() or not ctx.flow.in_stage():
		return 0
	var amount := int(round(worth * float(ctx.flow.stage_def().get("kill_scrap", 1.0))))
	scrap.drop_cogs(ctx.terrain.loot_point(at, ctx.player.ball_position()), amount)
	return amount


func _on_enemy_killed(kind: String, at: Vector3, scrap_value: int) -> void:
	if has_transformer("shrapnel_bloom") and not ctx.run.last_kill_triggerless:
		_kills.append(at)
	if not ctx.flow.in_stage():
		return
	var cur_stage: int = ctx.flow.stage()
	if cur_stage != _stage_pay_stage:
		_stage_pay_stage = cur_stage
		_stage_pay_cached = float(ctx.flow.stage_def().get("kill_scrap", 1.0))
	if ctx.terrain != null and ctx.terrain.has_method("loot_point"):
		at = ctx.terrain.loot_point(at, ctx.player.ball_position())
	var amount := int(round(scrap_value * sheet.kill_scrap * _stage_pay_cached)) if not scrapless() else 0
	if ctx.run.override_on("double_packs_scrap") and kind not in ["warden", "vault"]:
		amount *= 2
	if kind == "warden":
		scrap.begin_batch()
		var wide := WRECK_SCATTER_M if ctx.flow.warden != null and ctx.flow.warden.resting_place().is_valid() else ScrapField.LINE_WIDE_M
		scrap.drop_line(at, _heading(), WARDEN_LINE, amount, scrap_rng, wide)
		scrap.drop_cogs_line(at, _heading(), WARDEN_LINE, amount, wide)
		_warden_dropped = [at, at + _heading() * WARDEN_LINE]
		scrap.end_batch()
	else:
		scrap.begin_batch()
		scrap.drop(at, amount - rules.take_scrap(at, amount), scrap_rng, true)
		scrap.drop_cogs(at, amount, true)
		scrap.end_batch()
	_drop_panel(kind, at)
	if kind != "warden" and kind != "vault" and not scrapless() and _earned() and ctx.run.override_on("drops_from_wrecks"):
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
		var picks: Array = Parts.roll_high_impact(vault_rng, vault_rarities, _class_id(), ctx.run.parts, 1, [], ctx.run.part_offers, stage, stage >= Parts.WORLD_ESCALATION_STAGE_W2, tree)
		if not picks.is_empty() and not scrapless():
			ctx.run.add_part(picks[0], "vault")
		ctx.run.add_core("vault", at)
		var active := active_offer_for_channel("vault", vault_rarities, vault_rng, stage >= Parts.WORLD_ESCALATION_STAGE_W2)
		if active != "" and not scrapless():
			active_rack().take(active, ctx.player.ball_position())


func _earned() -> bool:
	return not ctx.flow.grows_by_hand() or bool(ctx.run.kill_tags.get("hand", false))


func _drop_panel(kind: String, at: Vector3) -> void:
	if kind in Panels.NO_DROP_KINDS or scrapless() or not _earned():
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


# Without a name the piece is a surprise.
func job_paid(at: Vector3, panel := "") -> void:
	if not scrapless():
		scrap.drop_panel(at, panel if panel != "" else Panels.draw(panel_rng, _class_id()))


# What the gates of the park's table show until its next peak: no two alike, and a run that is continued shows the same.
func table_pieces(count: int, peaks_paid: int) -> Array[String]:
	var out: Array[String] = []
	if scrapless():
		return out
	var rng: RandomNumberGenerator = _offer_rng("park_table_pieces_%d" % peaks_paid)
	while out.size() < mini(count, Panels.ROWS.size()):
		var id := Panels.draw(rng, _class_id())
		if not id in out:
			out.append(id)
	return out


# Every shot of the park's table was made once: the way out hangs one part more.
func table_cleared() -> void:
	var given: ParkGiven = ctx.given
	given.take(TABLE_CLEARED)


# One prize a ring, as it is drawn: a panel, a rare part, and a better part that comes with a core.
class OvertimeDraw:
	var rng: RandomNumberGenerator
	var stage := 0
	var panel := ""
	var parts: Array[String] = []
	# What the third ring puts in the active slot, or nothing.
	var active := ""
	var whole := false

	func _init(from: RandomNumberGenerator, at_stage: int, pilot: String) -> void:
		rng = from
		stage = at_stage
		panel = Panels.draw(rng, pilot)


func _overtime_part(drawn: OvertimeDraw, nth: int) -> String:
	var picks: Array = Parts.roll_high_impact(drawn.rng, OVERTIME_TABLES[nth], _class_id(), ctx.run.parts, 1, drawn.parts, ctx.run.part_offers, drawn.stage, nth == 1,
		ctx.player.tree if ctx.player != null else null)
	return String(picks[0]) if not picks.is_empty() else ""


# One that has come into the pilot's hands since it was shown is swapped for another.
func _overtime_active(drawn: OvertimeDraw) -> String:
	if not drawn.whole:
		drawn.whole = true
		drawn.active = active_offer_for_channel("vault", OVERTIME_ACTIVES, drawn.rng, true)
	var rack: Object = active_rack()
	if rack == null:
		return ""
	var held: Array = rack.call("held")
	if drawn.active == "" or ActiveOffers.active_of(drawn.active) not in held:
		return drawn.active
	var rows: Dictionary = rack.call("rows")
	var others := ActiveOffers.pool(rows, OVERTIME_ACTIVES, held)
	return ActiveOffers.offer_id(String(others[drawn.rng.randi_range(0, others.size() - 1)])) if not others.is_empty() else ""


func _overtime_stage() -> int:
	return ctx.flow.stage()


# The shapes of what one, two and three rings add to the yard's pot, ring by ring. It pays these.
func overtime_shapes() -> Array[Array]:
	if scrapless():
		return []
	var drawn := OvertimeDraw.new(_offer_rng("overtime_%d" % (_overtimes_paid + 1)), _overtime_stage(), _class_id())
	_overtime_shown = drawn
	_settle_overtime(drawn)
	return _overtime_look(drawn)


# The shapes anew once what the pot pays has changed, because the pilot got one of the prizes elsewhere. Otherwise nothing.
func overtime_changed() -> Array[Array]:
	var drawn := _overtime_shown
	if drawn == null or drawn.stage != _overtime_stage():
		return []
	var parts := drawn.parts.duplicate()
	var active := drawn.active
	_settle_overtime(drawn)
	return _overtime_look(drawn) if parts != drawn.parts or active != drawn.active else ([] as Array[Array])


# Draws what is missing for so many rings and swaps what would no longer help.
func _settle_overtime(drawn: OvertimeDraw, rings := OVERTIME_TABLES.size() + 1) -> void:
	for i in mini(rings - 1, OVERTIME_TABLES.size()):
		if i >= drawn.parts.size():
			drawn.parts.append(_overtime_part(drawn, i))
		elif drawn.parts[i] != "" and (Parts.stacked_out(drawn.parts[i], ctx.run.parts) or Relics.slot_taken(drawn.parts[i], ctx.run.parts)):
			drawn.parts[i] = _overtime_part(drawn, i)
	if rings > OVERTIME_TABLES.size():
		drawn.active = _overtime_active(drawn)


func _overtime_look(drawn: OvertimeDraw) -> Array[Array]:
	var hooks: HookRacks = racks
	var out: Array[Array] = [[ScrapField.ground_plate(drawn.panel)]]
	for i in OVERTIME_TABLES.size():
		out.append([hooks.hung_mesh(drawn.parts[i])] if drawn.parts[i] != "" else [])
	out[2].append(hooks.hung_mesh("core"))
	if drawn.active != "":
		out[2].append(ActiveOffers.shape_of(ActiveOffers.active_of(drawn.active)))
	return out


# In hand, the panel goes straight to the pilot instead of on the ground.
func overtime_paid(at: Vector3, rings: int, finds: Array = [], in_hand := false) -> void:
	if scrapless() or rings <= 0:
		return
	_overtimes_paid += 1
	var stage := _overtime_stage()
	var shown := _overtime_shown
	_overtime_shown = null
	var drawn := shown if shown != null and shown.stage == stage else OvertimeDraw.new(_offer_rng("overtime_%d" % _overtimes_paid), stage, _class_id())
	var rng := drawn.rng
	var tree = ctx.player.tree if ctx.player != null else null
	if in_hand:
		grant_panel(drawn.panel)
	else:
		scrap.drop_panel(at, drawn.panel)
	_settle_overtime(drawn, rings)
	for part: String in drawn.parts.slice(0, rings - 1):
		if part != "":
			ctx.run.add_part(part, "overtime")
	for rarity in finds:
		var found: Array = Parts.roll_high_impact(rng, [rarity], _class_id(), ctx.run.parts, 1, [], ctx.run.part_offers, stage, rarity == "relic", tree)
		if not found.is_empty():
			ctx.run.add_part(found[0], "overtime")
	if rings >= 3:
		ctx.run.add_core("overtime", at)
		if drawn.active != "":
			active_rack().take(drawn.active, ctx.player.ball_position())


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
	rng.seed = hash([ctx.flow.run_key(), stage, "rib_caches"])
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
	var waiting: Variant = _caches_before()
	var on_field: ScrapField = scrap
	var left: Array[Vector3] = []
	if waiting is Array:
		for foot: Variant in waiting:
			left.append(ParkGiven.at_spot(foot, Vector3.INF))
	for at: Vector3 in spots:
		var panel := Panels.draw(rng, _class_id())
		var same := func(foot: Vector3) -> bool: return foot.distance_to(at) < CACHE_SAME_M
		if not waiting is Array or left.any(same):
			on_field.drop_panel(at, panel, false, true)
		left = left.filter(func(foot: Vector3) -> bool: return not same.call(foot))
	# A run closed when the park drew other places keeps its caches where they lay.
	for foot: Vector3 in left:
		if foot.is_finite():
			on_field.drop_panel(foot, Panels.draw(rng, _class_id()), false, true)


const CACHE_SAME_M := 1.0
const CACHE_RAY_UP := 2.0
const CACHE_RAY_DOWN := 1.0
const CACHE_WAIT_TICKS := 30
const CACHE_STAND_NORMAL := 0.5
const CACHE_SLIDE_STEP := 3.0
const CACHE_SLIDE_M := 12.0
const CACHE_SLIDE_DOWN := 10.0
const CACHE_SLIDE_BEARINGS := 8


func _cache_ground(at: Vector3) -> Variant:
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


func active_rack() -> Variant:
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
	if state != "gates" or gates.is_open() or gate_taken():
		return
	var stage: int = ctx.flow.stage()
	if _open_same_gates(stage):
		return
	var rarities: Array = called_shot.gate_rarities()
	var call_met: bool = called_shot.high_impact_met()
	var gate_rng := _offer_rng("gates")
	var prior: Dictionary = ctx.run.snapshot_value("part_offers") if ctx.run.has_snapshot() else {}
	var tree = ctx.player.tree if ctx.player != null else null
	var picks: Array
	if call_met:
		picks = Parts.roll_high_impact(gate_rng, rarities, _class_id(), ctx.run.parts, GATE_CHOICES, [], prior, stage, "relic" in rarities, tree)
	elif stage >= Parts.WORLD_ESCALATION_STAGE_W2:
		picks = Parts.roll_for_stage(gate_rng, rarities, _class_id(), ctx.run.parts, GATE_CHOICES, stage, [], prior, false)
	else:
		picks = Parts.roll_gate(gate_rng, rarities, _class_id(), ctx.run.parts, GATE_CHOICES, stage, prior)
	picks = Parts.floor_gate(gate_rng, picks, _class_id(), ctx.run.parts, prior, GATE_CHOICES)
	var quick: Array = []
	if clock.quick_break():
		quick = Parts.roll_for_stage(_offer_rng("quick_break"), rarities, _class_id(), ctx.run.parts, 1, stage, picks, prior, stage >= Parts.WORLD_ESCALATION_STAGE_W2) \
			if stage >= Parts.WORLD_ESCALATION_STAGE_W2 \
			else Parts.roll(_offer_rng("quick_break"), rarities, _class_id(), ctx.run.parts, 1, picks, prior)
		picks += quick
	var stake_rolls := StakeDevices.warden_gate_bonus_rolls(ctx.run)
	if stake_rolls > 0:
		var stake_rarities: Array = ["rare", "relic"] if stake_rolls >= 2 or stage >= Parts.WORLD_ESCALATION_STAGE_W2 else ["rare"]
		picks += Parts.roll_high_impact(_offer_rng("challenge_stake"), stake_rarities, _class_id(), ctx.run.parts, stake_rolls, picks, prior, stage, stake_rolls >= 2, tree)
	if ctx.run.override_on("warden_extra_cobalt"):
		picks += Parts.roll_high_impact(_offer_rng("override_cobalt"), ["rare"], _class_id(), ctx.run.parts, 1, picks, prior, stage, false, tree)
	# Every shot of the park's table was made: one more part to choose from.
	var told: Object = ctx
	var given: ParkGiven = told.get(&"given")
	if given != null and given.taken(TABLE_CLEARED):
		picks += Parts.roll_high_impact(_offer_rng("park_table"), ["rare"], _class_id(), ctx.run.parts, 1, picks, prior, stage, false, tree)
	for part_id in picks:
		note_offered(part_id)
	picks += _hotwire_gate_ids()
	var active := active_offer_for_channel("gate", rarities, gate_rng, call_met or stake_rolls > 0) \
		if (ctx.run.bonus_cores > 0 or call_met or stake_rolls > 0) else ""
	if active != "":
		picks.append(active)
	var offers: Array = gates.open(picks, ctx.player.ball_position(), _heading(), ctx.run.parts)
	# Shown at once unless the exit ride still hides them or they wait for a place; each gate takes only once it has been seen.
	gates.visible = ctx.flow.presenting_gates() and gates.is_open()
	if gates.visible:
		_hang_dear_piece(offers, stage)
		ctx.events.reward_offered.emit(offers)
	for offer in offers:
		if offer["part_id"] in quick:
			ctx.events.quick_break.emit(stage, clock.fight_seconds(), offer["at"])


# The cards that hung there when the run was closed.
func _open_same_gates(stage: int) -> bool:
	var before: Variant = ctx.given.kept(GATE_CARDS) if ctx.get("given") != null else null
	if not before is Array or before.is_empty() or not before.all(func(id): return id is String and _is_offer(id)):
		return false
	var offers: Array = gates.open(before.duplicate(), ctx.player.ball_position(), _heading(), ctx.run.parts)
	gates.visible = ctx.flow.presenting_gates() and gates.is_open()
	if gates.visible:
		_hang_dear_piece(offers, stage)
		ctx.events.reward_offered.emit(offers)
	return true


static func _is_offer(id: String) -> bool:
	return ActiveOffers.is_offer(id) or Consumables.is_offer(id) or Parts.def(id) != null


# Whether the park's card has been taken already.
func gate_taken() -> bool:
	return ctx.get("given") != null and ctx.given.taken(GATE_CARDS)


func _offer_rng(source: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([ctx.rng.seed, ctx.flow.run_key(), ctx.flow.stage(), source])
	return rng


func _on_gate_unbarred(_index: int, at: Vector3) -> void:
	ctx.events.world_fact.emit("gate_unbarred", at)


# Both ends of the line the last Warden's scrap was thrown along, or nothing.
func warden_line() -> Array[Vector3]:
	return _warden_dropped


func _on_gate_chosen(part_id: String) -> void:
	# The water carries the ball off, so what the Warden dropped flies after it.
	if ctx.flow.riding_exit() and not _warden_dropped.is_empty():
		scrap.pull_along_segment(_warden_dropped[0], _warden_dropped[1], WARDEN_LINE_WIDE, 0.0)
	if ctx.get("given") != null:
		ctx.given.take(GATE_CARDS)
	# The card ends the park, and without a river there is no time for what the Warden dropped to fly to the ball.
	if not _warden_dropped.is_empty() and not ctx.flow.riding_exit():
		var ball: Vector3 = ctx.player.ball_position()
		scrap.pull_along_segment(_warden_dropped[0], _warden_dropped[1], WARDEN_LINE_WIDE, 0.0)
		scrap.bring_caught(ball)
		collect_pickups(ball, ctx.player.planar_velocity().length(), 0.0)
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
	field_rig.slam(at)
	_slams.append({"at": at, "strength": clampf(strength, 0.3, 1.6)})


func _on_landed(impact: float) -> void:
	field_rig.landed()
	if has_transformer("glacier_hull") and impact >= GLACIER_IMPACT:
		_landings.append(impact)


func _on_enemy_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if kind != "ram" or not is_instance_valid(enemy):
		return
	field_rig.ram(enemy)
	if has_transformer("wrecking_ball"):
		_rams.append(enemy.global_position)


func _on_shot_fired(_weapon_id: String, _from: Vector3, to: Vector3) -> void:
	if has_transformer("storm_lattice"):
		fire_synergy("storm_lattice", null, ctx.player.ball_position())
	if not sheet.elements_for("shot").is_empty():
		_shots.append(to)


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
	run.mitigation = effects.damage_reduction
	run.brace_hook = effects.brace_share_for
	run.deflect_hook = effects.deflect_for
	run.ward_hook = effects.ward_floor_for
	var grounded: bool = ctx.player.state.grounded and ctx.flow.state in [ctx.flow.STAGE, ctx.flow.BEACON, ctx.flow.GATES]
	var planar: Vector3 = ctx.player.planar_velocity()
	var wear_delta := delta * HotwireRules.wear_scale(tread_fitted())
	run.wear_step(wear_delta, planar.length(), ctx.tuning.f("cruise"), grounded and not get_tree().paused)
	if scrap.recovery_count() > 0 and planar.length() > 1.0 and planar.dot(ctx.terrain.entry_heading(run.stage)) < 0.0:
		run.metrics["reverse_seconds"] += delta


func _weld(count: int) -> void:
	if _seam.is_empty():
		return
	_weld_scrap += count
	if _weld_scrap < _seam.every:
		return
	var repairs := floori(float(_weld_scrap) / _seam.every)
	_weld_scrap %= int(_seam.every)
	ctx.run.heal(repairs * _seam.heal)
	if ctx.buffs != null:
		ctx.buffs.post_short_flash("lenticular_rivet_seam", "cat_defense", Palette.AMBER, 1.2, "", _seam.name, true)


func _trigger_pickups(taken: Array[Vector3], horde: bool) -> void:
	var pickup := Triggers.Kind.ON_PICKUP
	var per_item: bool = effects.by_kind.has(pickup)
	if not per_item and not _reactions.has(pickup):
		_horde_pickup_count = 0
		return
	if horde or _horde_pickup_count > 0:
		if not taken.is_empty():
			_horde_pickup_count += taken.size()
			_horde_pickup_at = taken[0]
		if horde and _horde_pickup_count < 4 and Engine.get_physics_frames() % 4 != 0:
			return
		var grouped := mini(_horde_pickup_count, 4) if per_item else 1
		_horde_pickup_count = 0
		post_trigger(pickup, "scrap", Triggers.DISCRETE_PROC * grouped, _horde_pickup_at)
		return
	var posts := mini(taken.size(), 3) if per_item else 1
	var weight := minf(float(taken.size()) / posts, 4.0) if per_item else 1.0
	var stride := taken.size() / posts
	for i in posts:
		post_trigger(pickup, "scrap", Triggers.DISCRETE_PROC * weight, taken[i * stride])


# Pays the gears the field just handed over.
func _credit_cogs() -> void:
	if scrap.cog_values.is_empty():
		return
	var payout := 0
	for value in scrap.cog_values:
		payout += value
	ctx.run.add_cogs(payout)
	ctx.events.cogs_collected.emit(payout, ctx.run.cogs)


func collect_pickups(ball: Vector3, speed: float, delta: float) -> void:
	if scrapless():
		return
	var horde_now := horde_active()
	_redraw_defer = true
	var taken: Array[Vector3] = scrap.step(ball, speed, delta)
	if ctx.run.armor_mode:
		for value in scrap.recovered_values:
			ctx.run.recover_mass(value)
		for value in scrap.expired_values:
			ctx.run.note_spill_expired(value)
	if not taken.is_empty():
		ctx.run.add_scrap(ShiftVariants.loose_scrap_value(ctx.run, taken.size()), taken[0])
	if not taken.is_empty() or _horde_pickup_count > 0:
		_trigger_pickups(taken, horde_now)
	if not has_transformer("lightning_rod"):
		_pending_rod_shots = 0
	elif _rod_budget >= 1.0 and (not taken.is_empty() or _pending_rod_shots > 0):
		_pending_rod_shots = mini(_pending_rod_shots + taken.size(), int(ROD_PER_SECOND))
		if not (horde_now and _horde_tick_load() >= 1):
			var targets := enemies_near(ball, ROD_REACH, 1)
			if targets.is_empty():
				_pending_rod_shots = 0
			else:
				_pending_rod_shots -= 1
				_lightning_rod_hit(ball, targets[0])
	_credit_cogs()
	if not scrap.panel_takes.is_empty():
		var before: int = ctx.run.panels.size()
		_collecting_panels = true
		for take in scrap.panel_takes:
			ctx.run.add_panel(String(take["id"]), take["at"], bool(take["jackpot"]))
		scrap.panel_takes.clear()
		_collecting_panels = false
		if ctx.run.panels.size() != before:
			recompute()
	_redraw_defer = false
	if _redraw_dirty:
		var ftick := Engine.get_physics_frames()
		if not horde_now or ((ftick % 24) == 11 and ftick - _horde_redraw_tick >= 24 and _horde_tick_load() == 0):
			_horde_redraw_tick = ftick
			_redraw()


func _physics_process(delta: float) -> void:
	_tick_discoveries = 0
	if ctx == null or not ctx.flow.in_play():
		return
	if not _declared:
		_declare()
	field_rig.discharge()
	var ball: Vector3 = ctx.player.ball_position()
	var speed: float = ctx.player.planar_velocity().length()
	field_rig.step(delta, speed)
	scrap.heft = ctx.run.heft()
	if _shell_window > 0.0:
		_shell_window -= delta
		if _shell_window <= 0.0:
			_shell_window = 0.0
			_refresh_air_mod()
	_step_shell_shut(delta)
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
	var horde_now := horde_active()
	var b_tick := Engine.get_physics_frames()
	_step_tread(delta)
	if not horde_now or b_tick % 6 == 5:
		makers.step(delta * 6.0 if horde_now else delta)
	_rod_budget = minf(ROD_PER_SECOND, _rod_budget + ROD_PER_SECOND * delta)
	_shrapnel_budget = minf(SHRAPNEL_PER_SECOND, _shrapnel_budget + SHRAPNEL_PER_SECOND * delta)
	if not horde_now or (b_tick % 3) == 0:
		scrap.magnet_scale = sheet.magnet * Companion.vacuum_scale(ctx.run.companion) * effects.magnet_boost()
	racks.step(ball, ctx.player.state.velocity, delta)
	clock.cursed = ctx.run.cursed()
	clock.advance(delta, ctx.run.run_time, ctx.flow.in_stage())
	if ctx.flow.in_stage():
		scrap.horde_active = horde_active()
		scrap.set_deferred_sync(true)
		if _caches_pending:
			_place_rib_caches()
		collect_pickups(ball, speed, delta)
	var horde_out := horde_now
	var ftick_out := Engine.get_physics_frames()
	if not horde_out or (ftick_out % 6) == 1:
		var out_dt := delta * 6.0 if horde_out else delta
		if ctx.run.armor_mode:
			_step_armor(ball, out_dt)
		if gates.is_open() and not gates.visible and ctx.flow.presenting_gates():
			gates.visible = true
			_hang_dear_piece(gates.offers, ctx.flow.stage())
			ctx.events.reward_offered.emit(gates.offers)
		gates.beside = racks.dear_on_sale() if gates.visible else {}
		gates.step(ball, _heading())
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


func _hang_dear_piece(offers: Array, stage: int) -> void:
	if offers.is_empty() or RingRows.dear_price(stage) <= 0 or ctx.stages.is_world_last(stage) or not racks.open_for_trade() or racks.has_dear():
		return
	var held_relics := Relics.held(ctx.run.parts)
	var world_num: int = int(ctx.stages.world_of(stage)) if ctx.stages != null else maxi(1, ctx.run.world)
	var tree = ctx.player.tree if ctx.player != null else null
	var pool: Array = Relics.eligible(_class_id(), held_relics, tree, world_num)
	if pool.is_empty():
		pool = Relics.eligible(_class_id(), held_relics, tree, 0)
	if pool.is_empty():
		return
	pool.sort()
	var rng := _offer_rng("dear_ring")
	var relic_id := String(pool[rng.randi_range(0, pool.size() - 1)])
	var facing: Vector3 = offers[0]["facing"]
	var side: Vector3 = facing.cross(Vector3.UP).normalized()
	var right_offer: Dictionary = offers[0]
	var left_offer: Dictionary = offers[0]
	var max_proj := -INF
	var min_proj := INF
	for o in offers:
		var proj := (o["at"] as Vector3).dot(side)
		if proj > max_proj:
			max_proj = proj
			right_offer = o
		if proj < min_proj:
			min_proj = proj
			left_offer = o
	var right_spot: Vector3 = (right_offer["at"] as Vector3) + side * RingRows.DEAR_SIDE_OFFSET
	var left_spot: Vector3 = (left_offer["at"] as Vector3) - side * RingRows.DEAR_SIDE_OFFSET
	var right_at: Vector3 = ctx.terrain.drop_point(right_spot.x, right_spot.z, 0.0)
	var left_at: Vector3 = ctx.terrain.drop_point(left_spot.x, left_spot.z, 0.0)
	var right_drop := absf(right_at.y - (right_offer["at"] as Vector3).y)
	var left_drop := absf(left_at.y - (left_offer["at"] as Vector3).y)
	var at: Vector3 = left_at if left_drop + 0.5 < right_drop else right_at
	racks.hang_dear(at, facing, Relics.part_of(relic_id), stage)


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
	var horde := horde_active()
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
	var horde := horde_active()
	var hits := 0
	var over_tick_cap: bool = horde and _horde_tick_load() >= HORDE_TICK_STRIKE_BUDGET
	for enemy in enemies_near(at, reach, ARC_TARGETS):
		if enemy.has_method("note_hand"):
			enemy.note_hand()
		if horde and (hits >= 1 or over_tick_cap):
			_pending_synergy_strikes.append([enemy, "arc", damage, "arc_burst"])
		else:
			_strike(enemy, "arc", damage)
		hits += 1
	field.apply("arc", at, "slam")


func _frost_ring(at: Vector3) -> void:
	field.apply("frost", at, "slam")
	var horde := horde_active()
	if horde:
		return
	var existing: int = field.slab_count()
	if existing >= 40:
		return
	var step := 2 if existing >= 24 else 1
	for i in range(0, 6, step):
		var angle := TAU * float(i) / 6.0
		field.apply("frost", at + Vector3(cos(angle), 0.0, sin(angle)) * REFREEZE_RING, "slam")


func _follow_hunt(part_id: String) -> void:
	var pair_id := Hunts.pair_of(part_id)
	if pair_id == "" or ctx.run.part_count(part_id) != 1:
		return
	if Hunts.closes(part_id, ctx.run.parts):
		var seen: bool = pair_seat.take_in(part_id, ctx.run.parts)
		ctx.events.hunt_locked.emit(pair_id)
		if not seen:
			ctx.events.hunt_closed.emit(pair_id)
		return
	pair_seat.show_parts(ctx.run.parts)
	ctx.events.hunt_opened.emit(pair_id)


func _on_pair_closed(pair_id: String) -> void:
	pair_seat.charge(_big_hit_waits(pair_id))
	ctx.events.hunt_closed.emit(pair_id)


# A hunted pair hits oversized once in a run, however often it closes.
func _big_hit_waits(pair_id: String) -> bool:
	return Hunts.closed(pair_id, ctx.run.parts) and not pair_id in ctx.run.hunts_hit


func _take_big_hit(pair_id: String) -> bool:
	if not _big_hit_waits(pair_id):
		return false
	ctx.run.hunts_hit.append(pair_id)
	if pair_seat.pair_shown() == pair_id:
		pair_seat.charge(false)
	return true


# A hunted pair keeps its lock to itself: what it grows into arrives with the next park.
func grant_evolutions(park_start := false) -> void:
	for part_id in Synergies.evolutions_ready(ctx.run.parts):
		if not park_start and Hunts.has(Synergies.evolution_of(part_id)):
			continue
		ctx.events.evolution_fired.emit(part_id)
		ctx.run.add_part(part_id, "evolution")


func _step_synergies(ball: Vector3, delta: float) -> void:
	if _rams.is_empty() and _kills.is_empty() and _landings.is_empty() and _pending_synergy_strikes.is_empty() and not has_transformer("tesla_pylon") and not has_transformer("pinwheel") and _pinwheel_cut.is_empty():
		_tesla_clock = 0.0
		_pinwheel_clock = 0.0
		return
	var horde := horde_active()
	var struck := 0
	var hit_cap := 9999
	var backlog_floor := 0
	if horde:
		var used_load: int = _horde_tick_load()
		var pend_n: int = _pending_synergy_strikes.size()
		if pend_n >= 6 or (pend_n > 0 and not (_rams.is_empty() and _kills.is_empty() and _landings.is_empty() and _slams.is_empty())):
			backlog_floor = mini(HORDE_SYNERGY_STRIKE_BUDGET, ceili(float(pend_n) * 0.5))
		var room := maxi(backlog_floor, HORDE_TICK_STRIKE_BUDGET - used_load)
		hit_cap = mini(room, HORDE_SYNERGY_STRIKE_BUDGET)
	if not _pending_synergy_strikes.is_empty():
		var drain_budget := hit_cap if horde else _pending_synergy_strikes.size()
		var si := 0
		var n := _pending_synergy_strikes.size()
		while si < n and struck < drain_budget and (not horde or struck < backlog_floor or _horde_tick_load() < HORDE_TICK_STRIKE_BUDGET):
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
				fire_synergy(syn_id, target, target.global_position)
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
			var big := _take_big_hit("wrecking_ball")
			var reach := BIG_WRECK_RADIUS if big else WRECK_RADIUS
			waves.start(at, reach)
			var wrecked := false
			var hits := 0
			for enemy in enemies_near(at, reach, BIG_WRECK_TARGETS if big else WRECK_TARGETS):
				if enemy.global_position.distance_squared_to(at) > 0.25:
					wrecked = true
					if horde and (hits >= 1 or struck >= hit_cap or _horde_tick_load() >= HORDE_TICK_STRIKE_BUDGET):
						_pending_synergy_strikes.append([enemy, SYNERGY_KIND, WRECK_FORCE, "wrecking_ball"])
					else:
						_synergy_hit(enemy, WRECK_FORCE, "wrecking_ball")
						struck += 1
					hits += 1
			if not wrecked:
				fire_synergy("wrecking_ball", null, at)
	if not _kills.is_empty():
		if _shrapnel_budget >= 1.0:
			var kill_budget := mini(HORDE_KILL_BUDGET, _kills.size()) if horde else _kills.size()
			var ki := 0
			while ki < kill_budget and not _kills.is_empty() and _shrapnel_budget >= 1.0:
				var at: Vector3 = _kills.pop_front()
				ki += 1
				_shrapnel_budget -= 1.0
				field.shard_burst(at)
				var burst_targets := enemies_near(at, SHRAPNEL_RADIUS, SHRAPNEL_TARGETS)
				var hits := 0
				for enemy in burst_targets:
					if horde and (hits >= 1 or struck >= hit_cap or _horde_tick_load() >= HORDE_TICK_STRIKE_BUDGET):
						_pending_synergy_strikes.append([enemy, SYNERGY_KIND, SHRAPNEL_FORCE, "shrapnel_bloom"])
					else:
						_synergy_hit(enemy, SHRAPNEL_FORCE, "shrapnel_bloom")
						struck += 1
					hits += 1
				if burst_targets.is_empty():
					fire_synergy("shrapnel_bloom", null, at)
			if _shrapnel_budget < 1.0:
				_kills.clear()
		else:
			_kills.clear()
	if not _landings.is_empty():
		var land_budget := mini(HORDE_LAND_BUDGET, _landings.size()) if horde else _landings.size()
		for _li in land_budget:
			var impact: float = float(_landings.pop_front())
			field.flash_ring(ball + Vector3.DOWN * 0.8, GLACIER_RADIUS, ElementField.ICE)
			var ring_targets := enemies_near(ball, GLACIER_RADIUS, GLACIER_TARGETS)
			var hits := 0
			for enemy in ring_targets:
				if horde and (hits >= 1 or struck >= hit_cap or _horde_tick_load() >= HORDE_TICK_STRIKE_BUDGET):
					_pending_synergy_strikes.append([enemy, SYNERGY_KIND, impact * 1.5, "glacier_hull"])
				else:
					_synergy_hit(enemy, impact * 1.5, "glacier_hull")
					struck += 1
				hits += 1
			if ring_targets.is_empty():
				fire_synergy("glacier_hull", null, ball)
		_frost_ring(ball)
	var tier: int = ctx.player.speed_tier()
	if has_transformer("tesla_pylon") and ctx.player.kit.hooked:
		# Hanging still pays nothing: the ball has to swing at the speed the blade ring asks for.
		_tesla_clock = maxf(0.0, _tesla_clock - delta)
		if _tesla_clock <= 0.0 and tier >= PINWHEEL_TIER:
			_tesla_clock = TESLA_EVERY
			var arc_dmg: float = TESLA_DAMAGE * float(sheet.mod("weapon_damage")) * damage_mult()
			var hits := 0
			for enemy in enemies_near(ball, TESLA_REACH, TESLA_TARGETS):
				if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
					continue
				if horde and (hits >= 1 or struck >= hit_cap or _horde_tick_load() >= HORDE_TICK_STRIKE_BUDGET):
					_pending_synergy_strikes.append([enemy, "arc", arc_dmg, "tesla_pylon"])
				else:
					_strike(enemy, "arc", arc_dmg)
					fire_synergy("tesla_pylon", enemy, enemy.global_position)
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
	if has_transformer("pinwheel") and tier >= PINWHEEL_TIER:
		_pinwheel_clock -= delta
		if _pinwheel_clock <= 0.0:
			_pinwheel_clock = PINWHEEL_EVERY
			field.flash_ring(ball, PINWHEEL_RADIUS, Palette.AMBER)
		if (not horde and Engine.get_physics_frames() % 3 == 0) or (horde and Engine.get_physics_frames() % 6 == 0):
			var hits := 0
			for enemy in enemies_near(ball, PINWHEEL_RADIUS, PINWHEEL_TARGETS):
				if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
					continue
				if not _pinwheel_cut.has(enemy.get_instance_id()):
					_pinwheel_cut[enemy.get_instance_id()] = PINWHEEL_EVERY
					if horde and (hits >= 1 or struck >= hit_cap or _horde_tick_load() >= HORDE_TICK_STRIKE_BUDGET):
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
	var targets := enemies_near(ball, ROD_REACH, 1)
	if targets.is_empty():
		return
	_lightning_rod_hit(ball, targets[0])


func _lightning_rod_hit(ball: Vector3, target: Node3D) -> void:
	if _rod_budget < 1.0 or not is_instance_valid(target):
		return
	_rod_budget -= 1.0
	field.zap_line(ball, target.global_position)
	_strike(target, "arc", ROD_DAMAGE * sheet.mod("weapon_damage") * damage_mult())
	fire_synergy("lightning_rod", target, target.global_position)


func _strike(enemy: Node3D, kind: String, force: float) -> void:
	var spawner = ctx.get("spawner") if ctx != null else null
	if spawner != null and is_instance_valid(enemy):
		spawner.strike(enemy, kind, force)


# Rings that a ram or a hard landing sends out.
const SET_OFF_BY_BALL := ["wrecking_ball", "glacier_hull"]


func _synergy_hit(enemy: Node3D, force: float, synergy_id: String) -> void:
	if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
		return
	if synergy_id in SET_OFF_BY_BALL and enemy.has_method("note_hand"):
		enemy.note_hand()
	_strike(enemy, SYNERGY_KIND, force * SYNERGY_PUNCH * ctx.run.heft())
	fire_synergy(synergy_id, enemy, enemy.global_position)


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
	if touched:
		_fit_reactions()
		if ctx.player.has_method("refit"):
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

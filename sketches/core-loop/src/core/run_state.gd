extends RefCounted


const DamageRule := preload("res://src/core/damage_rule.gd")
const FieldTools := preload("res://src/core/field_tools.gd")
const Companion := preload("res://src/core/companion.gd")
const Relics := preload("res://src/build/relics.gd")
const StartPicks := preload("res://src/core/start_picks.gd")
const Profile := preload("res://src/core/profile.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const Roster := preload("res://src/combat/roster.gd")
const Parts := preload("res://src/build/parts.gd")
const Panels := preload("res://src/build/panels.gd")
const Consumables := preload("res://src/build/consumables.gd")
const MetaOptions := preload("res://src/core/meta_options.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const MAX_HP := DamageRule.STANDARD_HULL
const CONSUMABLE_SLOTS_DEFAULT := 1
const CONSUMABLE_SLOTS_MAX := 2
const ONE_SHOT_GUARD := true
const SCRIPTED_KILL := 9999.0
const GROWN_BLOW_SHARE := 2.0 / 3.0
const REGEN_DELAY := 5.0
const REGEN_RATE := 6.0
const ESCAPE_LOW_HULL := 0.25
const ESCAPE_WINDOW_SECONDS := 2.0
const HEFT_PER_MASS := 1.0 / 450.0
const HEFT_PER_PART := 0.2
# How much of a piece of loose scrap stays on the ball as weight. The Wardens make the ball heavy (lift_weight). Up to
# LIGHT_HEFT every piece counts whole: a lighter ball is thrown back by a machine that runs at it.
const LOOSE_WEIGHT := 0.35
const LIGHT_HEFT := 2.0
const HEFT_CLASS_AT := [1.0, 1.5, 2.2, 3.2, 4.6]
const CORE_TIER_CAP := 2
const FREED_KEY := "freed"
const SCRAP_PER_HP := 10.0
const SPILL_SHARE := 0.75
const SPILL_CLUSTERS := 6
const WEAR_PER_MINUTE := 30.0
const CLASS_HYSTERESIS := 0.05
const CURSE_STACK_MAX := 99
const CURSE_POWER_CAP := 0.75
const CURSE_SOURCES := ["trade_pocket", "blood_shrine", "burden", "hotwired", "custom"]

signal armor_hit(removed: float, spill: int, source: String)
signal wear_taken(removed: float)
signal death_saved(hp: float)
# Health given at one stroke, not the slow mending. `at` is where it came from, INF for nowhere.
signal mended(at: Vector3)
signal curses_changed(total_stacks: int, curse_id: String)

var events
var class_def: Resource
var stage := 1
var max_hp := MAX_HP
var hp := MAX_HP
var one_shot_guard := ONE_SHOT_GUARD
var scrap := 0
var mass := 0.0
var bonus_cores := 0
var pocket_draw_cache := {}
var part_offers := {}
var _pocket_draw_entrance_doc := {}
var trade_memory := TradePockets.memory()
var trade_contracts: Dictionary = {}
var curses: Dictionary = {}
var _parts_ref = null
var companion_salvage: Dictionary = {}
var consumable_state: Dictionary = {}
var scrap_ingots: Dictionary = {}
var loop_tally: Dictionary = {}
var run_id := ""
var parts: Array[String] = []
var panels: Array[String] = []
var consumables: Array[String] = []
var consumable_slots := CONSUMABLE_SLOTS_DEFAULT
var consumable_grace_left := 0.0
var relics := {}
var kills := 0
var events_won: Array[String] = []
var run_time := 0.0
var _tallies := {}
var _seen_wardens := {}
var stage_time := 0.0
var since_damage := 99.0
var _big_hit_wait := 0.0
# What the last blow left open: how much can be won back, the seconds left, and who dealt it.
var _wound := 0.0
var _wound_left := 0.0
var _wound_by := 0
var retries := 0
var over := false
var bot_driven := false
var anomalies: Array[Dictionary] = []

var armor_mode := false
var scrap_per_hp := SCRAP_PER_HP
# How much of a hit armour takes. The build sets it, like the scrap it costs.
var armour_share := DamageRule.ARMOUR_SHARE
var wear_on := false
var mitigation := 0.0
var brace_hook := Callable()
var deflect_hook := Callable()
var ward_hook := Callable()
var death_save_hook := Callable()
var death_save_spent := false
# Whether a death save caught the blow being told.
var _caught := false
var defend_hook := Callable()
var ride_hook := Callable()
# The road out of a cleared stage, where nothing hurts; the time from a boss's
# fall until the ball rolls on, where nothing at all takes health; how hard the
# fight in front of the ball hits, and which machine it is. Flow answers all four.
var ride_out_hook := Callable()
var won_hook := Callable()
var fight_scale_hook := Callable()
var fight_body_hook := Callable()
var _wear_accum := 0.0
var metrics := {}

var run_seed := 0
var run_seed_override = null
var route_seed := 0
var world := 0
var cogs := 0
var earned_cogs := 0
var spent_cogs := 0
var companion := {}
var start_pick := {}
var run_tier := 0:
	set(value):
		run_tier = value
		ChallengeDials.set_rung(RunTier.run_dials(value))
var event_core_grants := 0
var carried_core := 0
var brew := 0
var brew_stage := 0
var core_seat := ""
var arrived_core := 0
var cleared := false
var pick_opened := false
var landed := false
var _stage_entered := false
# Hunted pairs whose guard is beaten or passed. A park begun again puts its guard back.
var hunts_met := {}
# Hunted pairs that have had their one oversized hit.
var hunts_hit: Array[String] = []
var _tier_closed := false
var settled: Array[String] = []
var escape_window_left := 0.0
var escape_window_active: bool:
	get:
		return escape_window_left > 0.0 and alive()
var retries_spent := {}
var extra := {}
var tree_picks: Array[String] = []
var tree_allowed := 0
var tree_late_skipped := false
var craft_turns: Array[String] = []
# The Warden under the island fell: the sails on the decks are open for the rest of the run.
var sails_out := false
var _loaded_class_id := ""

var _snapshot: RunSnapshot = null
var _heft_class := 1
var _stage_starts: Dictionary = {}
var _id_rng := RandomNumberGenerator.new()


class RunSnapshot extends RefCounted:
	var stage: int = 1
	var max_hp: float = MAX_HP
	var hp: float = MAX_HP
	var scrap: int = 0
	var mass: float = 0.0
	var heft_class: int = 1
	var wear_accum: float = 0.0
	var bonus_cores: int = 0
	var carried_core: int = 0
	var core_seat: String = ""
	var brew: int = 0
	var brew_stage: int = 0
	var cogs: int = 0
	var earned_cogs: int = 0
	var spent_cogs: int = 0
	var parts: Array[String] = []
	var panels: Array[String] = []
	var consumables: Array[String] = []
	var consumable_slots: int = CONSUMABLE_SLOTS_DEFAULT
	var scrap_ingots: Dictionary = {}
	var relics: Dictionary = {}
	var kills: int = 0
	var events_won: Array[String] = []
	var hunts_hit: Array[String] = []
	var sails_out: bool = false
	var run_tier: int = 0
	var event_core_grants: int = 0
	var start_pick: Dictionary = {}
	var trade_memory: Dictionary = {}
	var trade_contracts: Dictionary = {}
	var curses: Dictionary = {}
	var pocket_draw_cache: Dictionary = {}
	var part_offers: Dictionary = {}
	var field_tools: Array = []
	var hotwire: Dictionary = {}
	var entry_position: Vector3 = Vector3.ZERO
	var entry_velocity: Vector3 = Vector3.ZERO
	var camera_yaw: float = 0.0

	static func start_pick_from(value: Variant) -> Dictionary:
		if typeof(value) != TYPE_DICTIONARY or (value as Dictionary).is_empty():
			return {}
		var options := []
		for id in value.get("options", []):
			options.append(String(id))
		var pick := {"options": options, "rerolls_left": int(value.get("rerolls_left", 0)), "taken": String(value.get("taken", ""))}
		if value.get("deferred", false) == true:
			pick["deferred"] = true
		return pick

	static func sanitize_curses(raw: Variant) -> Dictionary:
		var out := {}
		if typeof(raw) != TYPE_DICTIONARY:
			return out
		for k in raw:
			var key := String(k).strip_edges()
			if key.is_empty():
				continue
			var val: Variant = raw[k]
			if val is Dictionary:
				var stacks := clampi(int(val.get("stacks", 0)), 0, CURSE_STACK_MAX)
				if stacks <= 0:
					continue
				var src := String(val.get("source", "custom")).strip_edges()
				if not src in CURSE_SOURCES:
					src = "custom"
				var tier := maxi(1, int(val.get("tier", 1)))
				out[key] = {"stacks": stacks, "source": src, "tier": tier}
			elif typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
				var stacks := clampi(int(val), 0, CURSE_STACK_MAX)
				if stacks > 0:
					out[key] = {"stacks": stacks, "source": "custom", "tier": 1}
		return out

	static func capture(run: RefCounted, pos: Vector3, vel: Vector3, yaw: float) -> RunSnapshot:
		var s := RunSnapshot.new()
		s.stage = run.stage
		s.max_hp = run.max_hp
		s.hp = run.hp
		s.scrap = run.scrap
		s.mass = run.mass
		s.heft_class = run._heft_class
		s.wear_accum = run._wear_accum
		s.bonus_cores = run.bonus_cores
		s.carried_core = run.carried_core
		s.core_seat = run.core_seat
		s.brew = run.brew
		s.brew_stage = run.brew_stage
		s.cogs = run.cogs
		s.earned_cogs = run.earned_cogs
		s.spent_cogs = run.spent_cogs
		s.parts.assign(run.parts)
		s.panels.assign(run.panels)
		s.consumables.assign(run.consumables)
		s.consumable_slots = run.consumable_slots
		s.scrap_ingots = Fabricators.ingots_to_doc(run)
		s.relics = run.relics.duplicate()
		s.kills = run.kills
		s.events_won.assign(run.events_won)
		s.hunts_hit.assign(run.hunts_hit)
		s.sails_out = run.sails_out
		s.run_tier = run.run_tier
		s.event_core_grants = run.event_core_grants
		s.start_pick = run.start_pick.duplicate(true)
		s.trade_memory = run.trade_memory.duplicate(true)
		s.trade_contracts = run.trade_contracts.duplicate(true)
		s.curses = run.curses.duplicate(true)
		s.pocket_draw_cache = run.pocket_draw_cache.duplicate(true)
		s.part_offers = run.part_offers.duplicate()
		s.field_tools = FieldTools.active(run)
		s.hotwire = (run.extra.get("hotwire", {}) as Dictionary).duplicate(true)
		s.entry_position = pos
		s.entry_velocity = vel
		s.camera_yaw = yaw
		return s

	func clone() -> RunSnapshot:
		var s := RunSnapshot.new()
		s.stage = stage
		s.max_hp = max_hp
		s.hp = hp
		s.scrap = scrap
		s.mass = mass
		s.heft_class = heft_class
		s.wear_accum = wear_accum
		s.bonus_cores = bonus_cores
		s.carried_core = carried_core
		s.core_seat = core_seat
		s.brew = brew
		s.brew_stage = brew_stage
		s.cogs = cogs
		s.earned_cogs = earned_cogs
		s.spent_cogs = spent_cogs
		s.parts.assign(parts)
		s.panels.assign(panels)
		s.consumables.assign(consumables)
		s.consumable_slots = consumable_slots
		s.scrap_ingots = scrap_ingots.duplicate(true)
		s.relics = relics.duplicate()
		s.kills = kills
		s.events_won.assign(events_won)
		s.hunts_hit.assign(hunts_hit)
		s.sails_out = sails_out
		s.run_tier = run_tier
		s.event_core_grants = event_core_grants
		s.start_pick = start_pick.duplicate(true)
		s.trade_memory = trade_memory.duplicate(true)
		s.trade_contracts = trade_contracts.duplicate(true)
		s.curses = curses.duplicate(true)
		s.pocket_draw_cache = pocket_draw_cache.duplicate(true)
		s.part_offers = part_offers.duplicate()
		s.field_tools = field_tools.duplicate(true)
		s.hotwire = hotwire.duplicate(true)
		s.entry_position = entry_position
		s.entry_velocity = entry_velocity
		s.camera_yaw = camera_yaw
		return s

	func apply_to(run: RefCounted) -> void:
		run.part_offers = part_offers.duplicate()
		run.pocket_draw_cache = pocket_draw_cache.duplicate(true)
		run.trade_memory = trade_memory.duplicate(true)
		run.trade_contracts = trade_contracts.duplicate(true)
		run.curses = RunSnapshot.sanitize_curses(curses)
		run.stage = stage
		run.max_hp = max_hp
		run.hp = hp
		run.scrap = scrap
		run.cogs = cogs
		run.spent_cogs = spent_cogs
		run.earned_cogs = earned_cogs
		run.mass = mass
		run.bonus_cores = bonus_cores
		if run.carried_core > carried_core:
			run.end_ride()
		run.carried_core = carried_core
		run.core_seat = core_seat
		run.brew = brew
		run.brew_stage = brew_stage
		run.parts.assign(parts)
		run.panels.assign(panels)
		run.consumables.assign(consumables)
		run.consumable_slots = clampi(consumable_slots, CONSUMABLE_SLOTS_DEFAULT, CONSUMABLE_SLOTS_MAX)
		if not scrap_ingots.is_empty():
			Fabricators.ingots_from_doc(run, scrap_ingots)
		else:
			Fabricators.reset_ingots(run)
		run.relics = relics.duplicate()
		run.kills = kills
		run.sails_out = sails_out
		run.events_won.assign(events_won)
		run.hunts_hit.assign(hunts_hit)
		FieldTools.restore(run, field_tools)
		if hotwire.is_empty():
			run.extra.erase("hotwire")
		else:
			run.extra["hotwire"] = hotwire.duplicate(true)
		run.start_pick = RunSnapshot.start_pick_from(start_pick)
		run.run_tier = run_tier
		run.event_core_grants = event_core_grants
		if run.armor_mode:
			run._heft_class = heft_class
			run._wear_accum = wear_accum
		else:
			run._heft_class = run.heft_class()


func _init(events_ref = null, session_seed = null) -> void:
	_id_rng.seed = session_seed if session_seed != null else randi() # lint: session seed
	events = events_ref
	for key in Profile.RUN_TALLY_KEYS:
		if key != "time" and key != "wardens_seen":
			_tallies[key] = 0
	reset_metrics()
	if events != null:
		events.stage_entered.connect(_on_stage_entered)
		events.stage_cleared.connect(func(_stage: int): _tallies["stages_cleared"] += 1)
		events.enemy_killed.connect(func(_kind: String, _at: Vector3, _scrap: int): _tallies["kills"] += 1)
		events.player_died.connect(func(): _tallies["deaths"] += 1)
		events.warden_engaged.connect(_on_warden_engaged)
		events.rescue_completed.connect(bring_home)


# Who is home from a cage in this run, by quest, in the order they got there. It rides in the run save.
func freed() -> Array:
	return Array(extra.get(FREED_KEY, []))


# A run that has recorded from its first stage answers for itself, even when it freed nobody.
func records_freed() -> bool:
	return extra.has(FREED_KEY)


# Out of the cage, now or in an earlier run after which no cage stands for them any more.
func bring_home(quest: String) -> void:
	var held := freed()
	if not quest in held:
		held.append(quest)
		extra[FREED_KEY] = held


func _on_warden_engaged(index: int) -> void:
	_seen_wardens["%d/%d" % [world, index]] = true


var class_rewarded := 1


func _unix_time() -> float:
	return Time.get_unix_time_from_system()


func begin(chosen_class: Resource) -> void:
	class_def = chosen_class
	_loaded_class_id = ""
	stage = 1
	_heft_class = 1
	max_hp = base_max_hp()
	hp = max_hp
	scrap = 0
	mass = 0.0
	bonus_cores = 0
	carried_core = 0
	core_seat = ""
	brew = 0
	brew_stage = 0
	arrived_core = 0
	cleared = false
	pick_opened = false
	landed = false
	panels.clear()
	consumables.clear()
	consumable_slots = CONSUMABLE_SLOTS_DEFAULT
	consumable_grace_left = 0.0
	_heft_class = 1
	class_rewarded = 1
	_stage_starts = {}
	pocket_draw_cache = {}
	part_offers = {}
	_pocket_draw_entrance_doc = {}
	trade_memory = TradePockets.memory()
	trade_contracts = {}
	curses = {}
	if run_seed_override != null:
		run_id = "bot-%d" % int(run_seed_override)
	else:
		run_id = "%d-%06d" % [int(_unix_time()), _id_rng.randi() % 1000000]
	run_seed = hash(["route", route_seed]) if route_seed > 0 and run_seed_override == null else hash(run_id)
	world = 0
	cogs = 0
	earned_cogs = 0
	spent_cogs = 0
	start_pick = {}
	hunts_met = {}
	hunts_hit.clear()
	run_tier = 0
	event_core_grants = 0
	_parts_ref = Parts
	_parts_ref.bind_run(self)
	_stage_entered = false
	var pick_class := String(chosen_class.get("id")) if chosen_class != null and chosen_class.get("id") != null else ""
	if pick_class != "":
		start_pick = {"options": StartPicks.draw(pick_class, run_seed, 0), "rerolls_left": StartPicks.REROLLS, "taken": ""}
	companion = {}
	settled.clear()
	escape_window_left = 0.0
	retries_spent = {}
	death_save_spent = false
	extra = {}
	companion_salvage = {}
	consumable_state = {}
	scrap_ingots = {}
	loop_tally = {}
	if has_meta("w50_trade_contracts"):
		remove_meta("w50_trade_contracts")
	_loaded_class_id = ""
	tree_picks.clear()
	tree_allowed = 0
	tree_late_skipped = false
	craft_turns.clear()
	sails_out = false
	parts.clear()
	relics = {}
	kills = 0
	events_won.clear()
	run_time = 0.0
	_seen_wardens.clear()
	for key in _tallies:
		_tallies[key] = 0
	stage_time = 0.0
	since_damage = 99.0
	_wound = 0.0
	_wound_left = 0.0
	_wound_by = 0
	_big_hit_wait = 0.0
	retries = 0
	over = false
	anomalies.clear()
	_snapshot = null
	_wear_accum = 0.0
	_tier_closed = false
	_caught = false
	last_kill_triggerless = false
	last_kill_source = ""
	kill_tags = {}
	reset_metrics()


func alive() -> bool:
	return hp > 0.0 and not over


func class_id() -> String:
	return class_def.id if class_def != null else _loaded_class_id


func active_overrides() -> Array:
	var raw = extra.get("overrides", [])
	return raw if raw is Array else []


func override_on(effect_key: String) -> bool:
	var active := active_overrides()
	if active.is_empty():
		return false
	for cid in active:
		var row: Dictionary = MetaOptions.override_row(String(cid))
		if String(row.get("upside", "")) == effect_key or String(row.get("downside", "")) == effect_key:
			return true
	return false


func base_max_hp() -> float:
	var pilot := class_def
	if pilot == null and _loaded_class_id != "":
		pilot = ClassDef.by_id(_loaded_class_id)
	var base := MAX_HP
	if pilot != null and pilot.get("base_hp") != null:
		base = float(pilot.base_hp) + float(pilot.hp_growth) * (_heft_class - 1)
	if override_on("hull_half"):
		return maxf(10.0, round(base * 0.5))
	return base


func advance(delta: float, rolling := true, big_fight := false) -> void:
	if not alive():
		return
	run_time += delta
	stage_time += delta
	escape_window_left = maxf(0.0, escape_window_left - maxf(0.0, delta))
	consumable_grace_left = maxf(0.0, consumable_grace_left - maxf(0.0, delta))
	since_damage += delta
	_big_hit_wait = maxf(0.0, _big_hit_wait - delta)
	_wound_left = maxf(0.0, _wound_left - delta)
	if since_damage > REGEN_DELAY * ChallengeDials.f("pilot.regen_delay_mult") and hp < max_hp and (rolling or not regen_needs_roll()):
		var share := ChallengeDials.f("pilot.regen_calm_mult")
		if big_fight:
			share = minf(share, DamageRule.FIGHT_MEND_SHARE)
		hp = minf(max_hp, hp + REGEN_RATE * share * ChallengeDials.f("pilot.regen_rate_mult") * delta)


func regen_needs_roll() -> bool:
	return ChallengeDials.by_stage_or("pilot.regen_rolling_by_stage", stage, 0.0) > 0.0


# `weight` is the share of it that stays on the ball: 1.0 for what was the ball's own before.
func add_scrap(amount: int, at: Vector3, weight := LOOSE_WEIGHT) -> void:
	if amount <= 0 or not alive():
		return
	scrap += amount
	var whole := clampf((LIGHT_HEFT - heft()) / HEFT_PER_MASS, 0.0, amount)
	mass += whole + (amount - whole) * weight
	metrics["fresh"] += amount
	events.scrap_collected.emit(amount, at, scrap)
	_publish_heft_class()


## Makes the ball at least this heavy, in one step. A ball that is heavier stays as it is. Its roll does not change.
func lift_weight(least_heft: float) -> void:
	var missing := least_heft - heft()
	if missing <= 0.0 or not is_finite(missing) or not alive():
		return
	mass += missing / HEFT_PER_MASS
	events.weight_lifted.emit(heft())
	_publish_heft_class()


func lose_scrap(amount: int, at: Vector3, cause: String) -> int:
	if amount <= 0:
		return 0
	var taken := int(minf(float(amount), mass))
	mass = maxf(0.0, mass - amount)
	scrap -= mini(amount, scrap)
	events.scrap_lost.emit(taken, at, scrap, cause)
	_publish_heft_class()
	return taken


func reset_metrics() -> void:
	metrics = {"fresh": 0.0, "hit_loss": 0.0, "wear_loss": 0.0, "recovered": 0.0, "destroyed": 0.0,
		"expired": 0.0, "hull_damage": 0.0, "won_back": 0.0, "class_changes": 0, "class_drops": 0, "min_heft": -1.0, "heft_at_hits": [], "reverse_seconds": 0.0, "arena_destroyed": 0.0}


func heft() -> float:
	var panel_heft := panels.size() * Panels.PANEL_MASS * HEFT_PER_MASS
	if armor_mode:
		return 1.0 + mass * HEFT_PER_MASS + panel_heft
	return 1.0 + mass * HEFT_PER_MASS + HEFT_PER_PART * parts.size() + panel_heft


func raw_heft_class(h: float) -> int:
	var result := 1
	for i in HEFT_CLASS_AT.size():
		if h >= HEFT_CLASS_AT[i]:
			result = i + 1
	return result


func heft_class() -> int:
	var h := heft()
	var raw := raw_heft_class(h)
	if not armor_mode:
		return raw
	var held := clampi(_heft_class, 1, HEFT_CLASS_AT.size())
	if raw >= held:
		return raw
	while held > raw and held > 1:
		var below: float = HEFT_CLASS_AT[held - 1]
		var interval: float = HEFT_CLASS_AT[held - 1] - HEFT_CLASS_AT[held - 2]
		if h >= below - CLASS_HYSTERESIS * interval:
			break
		held -= 1
	return maxi(held, raw)


func remove_part(part_id: String) -> bool:
	var i: int = parts.rfind(part_id)
	if i < 0:
		return false
	parts.remove_at(i)
	_publish_heft_class()
	return true


func _publish_heft_class() -> void:
	var c := heft_class()
	if c == _heft_class:
		return
	var previous_base := base_max_hp()
	var rose := c > _heft_class
	_heft_class = c
	set_max_hp(max_hp + base_max_hp() - previous_base)
	metrics["class_changes"] += 1
	if not rose:
		metrics["class_drops"] += 1
	if rose:
		events.heft_class_changed.emit(c, heft())
	else:
		events.heft_class_dropped.emit(c, heft())


func add_core(source: String, at: Vector3) -> void:
	bonus_cores += 1
	events.core_gained.emit(source, at, bonus_cores)


func selected_run_tier() -> int:
	return run_tier


func select_run_tier(value: int, profile, check_unlock := true) -> bool:
	if value < RunTier.BASE or value > RunTier.TOP or not run_tier_open():
		return false
	if value != RunTier.BASE and check_unlock and not RunTier.unlocked(profile, value):
		return false
	_keep_run_tier(value)
	return true


func run_tier_open() -> bool:
	return stage == 1 and start_pick_pending() and _stage_entered and not _tier_closed


func close_run_tier() -> void:
	_tier_closed = true


func lab_run_tier(value: int) -> void:
	_keep_run_tier(clampi(value, RunTier.BASE, RunTier.TOP))


func _keep_run_tier(value: int) -> void:
	run_tier = value
	if _snapshot != null:
		_snapshot.run_tier = value
	if _stage_starts.has(stage):
		(_stage_starts[stage] as RunSnapshot).run_tier = value


func add_event_core(at: Vector3) -> void:
	if run_tier == 0:
		add_core("event", at)
		return
	var multiplier: float = RunTier.row(run_tier).event_core_multiplier
	var before := floori(event_core_grants * multiplier)
	event_core_grants += 1
	var amount := floori(event_core_grants * multiplier) - before
	for core in amount:
		add_core("event", at)


func can_stow_core() -> bool:
	return carried_core == 0 and bonus_cores > arrived_core and not companion.is_empty()


func stow_core() -> bool:
	if not can_stow_core():
		return false
	bonus_cores -= 1
	carried_core = 1
	var out: Array = Companion.unseat(companion)
	companion = out[0]
	core_seat = out[1]
	return true


func stow_cost() -> String:
	if carried_core > 0:
		return ""
	return String(Companion.unseat(companion)[1])


func companion_seats() -> int:
	return Companion.SOCKETS - carried_core


func companion_whole() -> Dictionary:
	return Companion.reseat(companion, core_seat)


# As it is without a core on board; one that rides along takes its seat out of it.
func fit_companion(sockets: Array) -> void:
	companion["sockets"] = sockets.duplicate()
	if carried_core > 0:
		var out: Array = Companion.unseat(companion)
		companion = out[0]
		core_seat = out[1]


func end_ride() -> void:
	companion = companion_whole()
	core_seat = ""
	carried_core = 0


func lose_core() -> bool:
	if bonus_cores <= 0:
		return false
	bonus_cores -= 1
	return true


func burn_cores() -> int:
	var burned := bonus_cores
	bonus_cores = 0
	return burned


func gate_tier_bonus() -> int:
	return mini(bonus_cores, CORE_TIER_CAP)


func add_cogs(amount: int) -> void:
	if amount <= 0 or not alive():
		return
	cogs += amount
	earned_cogs += amount


func _restore_cogs(record: Dictionary) -> void:
	cogs = int(record.get("cogs", 0))
	spent_cogs = int(record.get("spent_cogs", 0))
	earned_cogs = int(record.get("earned_cogs", cogs + spent_cogs))


func spend_cogs(amount: int) -> bool:
	if amount < 0 or cogs < amount:
		return false
	cogs -= amount
	spent_cogs += amount
	return true


func spend_scrap(amount: int) -> bool:
	if amount < 0 or scrap < amount:
		return false
	scrap -= amount
	return true


# One more than a part can hold (Parts.stacked_out) never goes on the ball: it pays what it is worth in cogs, and says so.
# A saved run that holds more keeps them.
func add_part(part_id: String, source: String) -> void:
	if RunTier.is_variant_id(part_id):
		return
	if Parts.stacked_out(part_id, parts):
		var paid := Fabricators.surplus_price(part_id, stage) if alive() else 0
		add_cogs(paid)
		if paid > 0:
			Signal(events, "cogs_collected").emit(paid, cogs)
		Signal(events, "part_surplus").emit(part_id, paid)
		return
	parts.append(part_id)
	events.part_gained.emit(part_id, source)
	_publish_heft_class()


func add_panel(panel_id: String, at: Vector3, jackpot := false) -> void:
	if not Panels.ROWS.has(panel_id):
		return
	panels.append(panel_id)
	if events != null:
		events.panel_gained.emit(panel_id, panels.count(panel_id), at, jackpot)
	_publish_heft_class()


func panel_counts() -> Dictionary:
	return Panels.counts(panels)


func consumable_capacity() -> int:
	var cap := clampi(consumable_slots, CONSUMABLE_SLOTS_DEFAULT, CONSUMABLE_SLOTS_MAX)
	if Consumables.BELT_PART_ID in parts:
		cap = CONSUMABLE_SLOTS_MAX
	return cap


func expand_consumable_belt(slots := CONSUMABLE_SLOTS_MAX) -> bool:
	var target := clampi(slots, CONSUMABLE_SLOTS_DEFAULT, CONSUMABLE_SLOTS_MAX)
	if consumable_slots >= target:
		return false
	consumable_slots = target
	return true


func can_hold_consumable() -> bool:
	return consumables.size() < consumable_capacity()


func has_consumable() -> bool:
	return not consumables.is_empty()


func peek_consumable() -> String:
	return consumables[0] if not consumables.is_empty() else ""


func add_consumable(consumable_id: String, replace_oldest := false) -> bool:
	if not Consumables.is_valid(consumable_id):
		return false
	var cap := consumable_capacity()
	if consumables.size() >= cap:
		if not replace_oldest:
			return false
		while consumables.size() >= cap:
			consumables.pop_front()
	consumables.append(consumable_id)
	return true


func pop_consumable() -> String:
	if consumables.is_empty():
		return ""
	return String(consumables.pop_front())


func clear_consumables() -> void:
	consumables.clear()


func grant_consumable_grace(seconds: float) -> void:
	consumable_grace_left = maxf(consumable_grace_left, maxf(0.0, seconds))


func consumable_grace_active() -> bool:
	return consumable_grace_left > 0.0 and alive()


# A boss has fallen and the ball has not rolled on yet. The fight is won, so not even a scripted kill counts.
func fight_won() -> bool:
	return won_hook.is_valid() and bool(won_hook.call())


# Nothing counts during a grace time, after a won fight or on the ride out.
func shielded() -> bool:
	return consumable_grace_active() or fight_won() or (ride_out_hook.is_valid() and bool(ride_out_hook.call()))


# What a big marked hit costs here. `harder` is a harder-run setting or a
# glancing touch; how hard the fight hits is its stage or boss row.
func marked(harder := 1.0) -> float:
	var fight := float(fight_scale_hook.call()) if fight_scale_hook.is_valid() else 1.0
	return DamageRule.marked(fight * harder)


func add_relic(relic_id: String, source: String) -> bool:
	if not Relics.can_hold(relic_id, class_id(), relics):
		return false
	relics[Relics.slot_of(relic_id)] = relic_id
	events.part_gained.emit(Relics.part_of(relic_id), source)
	return true


func meet_guard(pair_id: String) -> void:
	hunts_met[pair_id] = true


func part_count(part_id: String) -> int:
	return parts.count(part_id)


func start_pick_options() -> Array:
	return (start_pick.get("options", []) as Array).duplicate()


# One of the three is always this part. It takes the last place, or `place`, unless the draw already holds it.
func hold_in_start_pick(part_id: String, place := -1) -> void:
	var options := start_pick_options()
	if start_pick_pending() and not options.is_empty() and not part_id in options and StartPicks.Parts.has(part_id):
		options[place] = part_id
		start_pick["options"] = options


# The pick offers something else from the pilot's own list instead.
func keep_out_of_start_pick(part_id: String) -> void:
	var options := start_pick_options()
	var at := options.find(part_id)
	if at < 0 or not start_pick_pending():
		return
	options[at] = StartPicks.ids_for(class_id()).filter(func(id: String) -> bool: return id != part_id and not id in options)[0]
	start_pick["options"] = options


func defer_start_pick() -> void:
	if start_pick_pending():
		start_pick["deferred"] = true


func start_pick_pending() -> bool:
	return alive() and not start_pick.is_empty() and String(start_pick.get("taken", "")) == "" \
			and (stage == 1 or start_pick.get("deferred", false))


func reroll_start_pick() -> bool:
	if not start_pick_pending():
		return false
	var left := int(start_pick.get("rerolls_left", 0))
	if left <= 0:
		return false
	var options := StartPicks.draw(class_id(), run_seed, StartPicks.REROLLS - left + 1)
	if options.size() != StartPicks.OFFERED:
		return false
	start_pick["options"] = options
	start_pick["rerolls_left"] = left - 1
	return true


func take_start_pick(index: int) -> bool:
	if not start_pick_pending() or not _stage_entered:
		return false
	var options := start_pick_options()
	if index < 0 or index >= options.size():
		return false
	return take_hung_gift(String(options[index]))


# By name: a gift rack gives what hangs on it, also when the run's three have changed since.
func take_hung_gift(id: String) -> bool:
	if not start_pick_pending() or not _stage_entered or not StartPicks.apply(self, class_id(), id):
		return false
	start_pick["taken"] = id
	return true



func set_max_hp(value: float) -> void:
	var gained := maxf(0.0, value - max_hp)
	max_hp = maxf(1.0, value)
	hp = minf(max_hp, hp + gained)


func heal(amount: float, at := Vector3.INF) -> void:
	if not alive():
		return
	var before := hp
	hp = minf(max_hp, hp + amount)
	if hp > before:
		mended.emit(at)


# Part of the blow just taken, given back: a smaller loss, and no gift.
func soften(amount: float) -> void:
	if alive():
		hp = minf(max_hp, hp + amount)


# A piece knocked off a Warden or boss: attacking is how you heal.
func mend_piece(at := Vector3.INF) -> void:
	heal(max_hp * DamageRule.PIECE_MEND_SHARE, at)


func _open_wound(hull: float, by: Variant) -> void:
	if not alive() or hull < max_hp * DamageRule.WOUND_LEAST:
		return
	_wound = hull * DamageRule.WOUND_SHARE
	_wound_left = DamageRule.WOUND_S
	var dealer: Object = by if is_instance_valid(by) else null
	_wound_by = dealer.get_instance_id() if dealer != null else 0


## The health that striking back would win now, 0 when no wound is open.
func wound() -> float:
	return minf(_wound, max_hp - hp) if _wound_left > 0.0 and alive() else 0.0


## Whether `body` dealt the blow whose wound is open.
func wounded_by(body: Node3D) -> bool:
	return wound() > 0.0 and body.get_instance_id() == _wound_by


## The ball's own hard hit on `body`. It wins the open wound back when `body` dealt it or is `heavy`; returns how much.
func strike_back(body: Node3D, heavy: bool) -> float:
	var won := wound()
	if won <= 0.0 or not heavy and not wounded_by(body):
		return 0.0
	_wound_left = 0.0
	heal(won, body.global_position)
	metrics["won_back"] += won
	return won


func big_hit_open() -> bool:
	return alive() and not shielded() and _big_hit_wait <= 0.0001


# Takes the one big-hit slot. False means the ball is shielded or another landed
# too recently, and the caller drops this one whole: no damage, no shove.
func claim_big_hit() -> bool:
	if not big_hit_open():
		return false
	_big_hit_wait = DamageRule.BIG_HIT_GAP_S
	return true


# A boss's or machine's marked blow. `harder` is for a harder run or a glancing
# touch; armour, parts and pilots still apply. False when the blow was refused.
func big_hit(source: String, harder := 1.0) -> bool:
	if harder <= 0.0 or not claim_big_hit():
		return false
	var by = fight_body_hook.call() if fight_body_hook.is_valid() else null
	damage(marked(harder), source, {"marked": true, "by": by, "from": by.global_position if by != null else Vector3.INF})
	return true


# `blow` is what is known about where it came from, for what the player is shown.
func damage(amount: float, source: String, blow := {}) -> void:
	_caught = false
	if not alive() or amount <= 0.0 or fight_won():
		return
	if shielded() and amount < SCRIPTED_KILL and source != "foreman_memo":
		return
	if amount < SCRIPTED_KILL:
		amount = _sized(amount)
	if defend_hook.is_valid():
		amount = float(defend_hook.call(amount, hp))
	if armor_mode:
		_damage_armored(amount, source, blow)
		return
	var before := hp
	hp = _after_hit(amount)
	var hull := before - hp
	since_damage = 0.0
	_finish_hit(amount, source, blow, amount, hull)


# The hurt dial's blow. A bigger dial never lifts one past GROWN_BLOW_SHARE of full health: a third past armour.
func _sized(amount: float) -> float:
	var grown := amount * ChallengeDials.blow_size()
	return grown if grown <= amount else maxf(amount, minf(grown, max_hp * GROWN_BLOW_SHARE))


## Whether the blow being told took the last health: it ended the run, or a death save caught it.
func took_last_health() -> bool:
	return hp <= 0.0 or _caught


# Sent before anything answers the hit, so what answers it knows where it came from.
# `lost` is what got past the armour share, `armoured` what the armour mass paid of it
# and `hull` the health that went, both in health points.
func _tell(amount: float, source: String, blow: Dictionary, lost: float, hull := 0.0, armoured := 0.0) -> void:
	events.player_blow.emit({"amount": amount, "lost": lost, "hull": hull, "armoured": armoured, "source": source, "from": blow.get("from", Vector3.INF), "attack": blow.get("attack", ""),
		"by": blow.get("by"), "side": blow.get("side", blow.get("from", Vector3.INF)),
		"marked": blow.get("marked", false), "shove": blow.get("shove", Vector3.ZERO), "frame": Engine.get_physics_frames()})


func _after_hit(amount: float, hit: float = -1.0) -> float:
	var whole := amount if hit < 0.0 else hit
	if one_shot_guard and whole < SCRIPTED_KILL and hp >= max_hp - 0.001 and hp - amount <= 0.0:
		return 1.0
	return maxf(0.0, hp - amount)


func _damage_armored(amount: float, source: String, blow: Dictionary) -> void:
	var share := clampf(mitigation, 0.0, 1.0)
	if brace_hook.is_valid():
		var brace: float = clampf(float(brace_hook.call(source)), 0.0, 1.0)
		share = 1.0 - (1.0 - share) * (1.0 - brace)
	var deflected: bool = deflect_hook.is_valid() and bool(deflect_hook.call(source))
	var left := 0.0 if deflected else amount * (1.0 - share)
	since_damage = 0.0
	if left <= 0.0:
		_tell(amount, source, blow.merged({"side": Vector3.INF}, true), 0.0)
		_try_escape_window()
		events.player_hit.emit(amount, source)
		return
	var riding: bool = ride_hook.is_valid() and bool(ride_hook.call())
	var absorbed := 0.0 if riding else minf(left * armour_share, mass / scrap_per_hp)
	var removed := absorbed * scrap_per_hp
	var overflow := left - absorbed
	var before := hp
	if removed > 0.0:
		mass = maxf(0.0, mass - removed)
		var spill := int(round(removed * SPILL_SHARE))
		metrics["hit_loss"] += removed
		metrics["destroyed"] += removed - spill
		_publish_heft_class()
		metrics["min_heft"] = heft() if metrics["min_heft"] < 0.0 else minf(metrics["min_heft"], heft())
		if metrics["heft_at_hits"].size() < 200:
			metrics["heft_at_hits"].append(snappedf(heft(), 0.01))
		armor_hit.emit(removed, spill, source)
	if overflow > 0.0:
		var after := _after_hit(overflow, amount)
		if ward_hook.is_valid():
			after = maxf(after, float(ward_hook.call(after)))
		metrics["hull_damage"] += hp - after
		hp = after
	var hull := before - hp
	_finish_hit(amount, source, blow, left, hull, absorbed)


func _finish_hit(amount: float, source: String, blow: Dictionary, lost: float, hull: float, armoured := 0.0) -> void:
	_try_death_save()
	_open_wound(hull, blow.get("by"))
	_tell(amount, source, blow, lost, hull, armoured)
	_try_escape_window()
	events.player_hit.emit(amount, source)
	if hp <= 0.0:
		events.player_died.emit()


func _try_death_save() -> void:
	if hp > 0.0 or death_save_spent or not death_save_hook.is_valid():
		return
	var saved: float = float(death_save_hook.call())
	if saved <= 0.0:
		return
	death_save_spent = true
	_caught = true
	hp = minf(max_hp, saved)
	death_saved.emit(hp)
	@warning_ignore("unsafe_method_access")
	events.death_averted.emit(hp)


func _try_escape_window() -> void:
	if not alive():
		escape_window_left = 0.0
		return
	if hp > max_hp * ESCAPE_LOW_HULL:
		return
	var model := Companion.new()
	if not model.from_dict(companion) or not model.spend_escape():
		return
	companion["escape_ready"] = false
	companion["escape_spent"] = true
	escape_window_left = ESCAPE_WINDOW_SECONDS
	events.escape_window.emit(ESCAPE_WINDOW_SECONDS)


func _on_stage_entered(_index: int, retry: bool) -> void:
	escape_window_left = 0.0
	consumable_grace_left = 0.0
	if retry:
		return
	if world == 0 and stage == 1 and not records_freed():
		extra[FREED_KEY] = []
	var model := Companion.new()
	if model.from_dict(companion):
		model.reset_escape()
		companion["escape_ready"] = true
		companion["escape_spent"] = false


func recover_mass(amount: int) -> void:
	if amount <= 0 or not alive():
		return
	mass += amount
	metrics["recovered"] += amount
	_publish_heft_class()


func note_spill_expired(amount: int) -> void:
	metrics["expired"] += amount


static func wear_rate(speed: float, cruise: float) -> float:
	if cruise <= 0.0:
		return 0.0
	return WEAR_PER_MINUTE / 60.0 * clampf(speed / cruise, 0.0, 1.0)


func wear_step(delta: float, speed: float, cruise: float, active: bool) -> void:
	if not armor_mode or not wear_on or not active or not alive() or delta <= 0.0 or mass < 1.0:
		return
	_wear_accum += wear_rate(speed, cruise) * delta
	var whole := minf(floorf(_wear_accum), floorf(mass))
	if whole < 1.0:
		return
	_wear_accum -= whole
	mass -= whole
	metrics["wear_loss"] += whole
	_publish_heft_class()
	wear_taken.emit(whole)


func grant_start_mass(amount: float) -> void:
	var previous_base := base_max_hp()
	mass = maxf(0.0, amount)
	_heft_class = raw_heft_class(heft())
	set_max_hp(max_hp + base_max_hp() - previous_base)


const TRIGGERLESS_SOURCES := ["spark", "hazard"]
var last_kill_triggerless := false
var last_kill_source := ""
var kill_tags := {}


func record_kill(kind: String, at: Vector3, scrap_value: int, source := "") -> void:
	kills += 1
	last_kill_source = source
	last_kill_triggerless = source in TRIGGERLESS_SOURCES
	events.enemy_killed.emit(kind, at, scrap_value)
	if kind in Roster.SPECIALS: events.special_broken.emit(kind)
	last_kill_triggerless = false
	kill_tags = {}


func note_anomaly(kind: String) -> void:
	anomalies.append({"stage": stage, "kind": kind, "ticks": int(round(stage_time * Engine.physics_ticks_per_second))})


func record_milestone(event_id: String) -> void:
	events_won.append(event_id)
	events.milestone_won.emit(event_id)


func add_curse(curse_id: String, stacks := 1, source := "custom", tier := 1) -> int:
	var key := curse_id.strip_edges()
	if key.is_empty() or stacks <= 0:
		return 0
	var existing: Dictionary = curses.get(key, {}) as Dictionary
	var prev := int(existing.get("stacks", 0))
	var next_stacks := clampi(prev + stacks, 1, CURSE_STACK_MAX)
	var src := source.strip_edges()
	if src.is_empty():
		src = String(existing.get("source", "custom"))
	if not src in CURSE_SOURCES:
		src = "custom"
	var next_tier := maxi(int(existing.get("tier", 1)), maxi(1, tier))
	curses[key] = {"stacks": next_stacks, "source": src, "tier": next_tier}
	curses_changed.emit(curse_stacks(), key)
	return next_stacks


func remove_curse(curse_id: String, stacks := 1) -> int:
	var key := curse_id.strip_edges()
	if key.is_empty() or not curses.has(key):
		return 0
	if stacks <= 0:
		curses.erase(key)
		curses_changed.emit(curse_stacks(), key)
		return 0
	var entry: Dictionary = curses[key] as Dictionary
	var next_stacks := int(entry.get("stacks", 0)) - stacks
	if next_stacks <= 0:
		curses.erase(key)
		curses_changed.emit(curse_stacks(), key)
		return 0
	entry["stacks"] = next_stacks
	curses[key] = entry
	curses_changed.emit(curse_stacks(), key)
	return next_stacks


func clear_curses() -> void:
	if curses.is_empty():
		return
	curses.clear()
	curses_changed.emit(0, "")


func record_blood_shrine_curse(tier := 1) -> int:
	return add_curse("blood_shrine_pact", 1, "blood_shrine", tier)


func _trade_memory_curse_stacks() -> int:
	var total := 0
	for offer in trade_memory.get("seen", []):
		if offer.get("curse", false) and bool(trade_memory.get("decisions", {}).get(str(offer.stage), false)):
			var stage_key := "trade_stage_%d" % int(offer.stage)
			if curses.has(stage_key):
				continue
			total += maxi(1, int(offer.get("tier", 1)))
	return total


func curse_stacks(curse_id := "") -> int:
	var key := curse_id.strip_edges()
	if not key.is_empty():
		var entry = curses.get(key)
		if entry is Dictionary:
			return maxi(0, int(entry.get("stacks", 0)))
		if typeof(entry) == TYPE_INT or typeof(entry) == TYPE_FLOAT:
			return maxi(0, int(entry))
		return 0
	var total := 0
	for k in curses:
		total += curse_stacks(String(k))
	return total + _trade_memory_curse_stacks()


func curse_source_stacks(source: String) -> int:
	var total := 0
	for k in curses:
		var entry = curses[k]
		if entry is Dictionary and String(entry.get("source", "")) == source:
			total += maxi(0, int(entry.get("stacks", 0)))
	if source == "trade_pocket":
		total += _trade_memory_curse_stacks()
	return total


func curse_ids() -> Array[String]:
	var out: Array[String] = []
	for k in curses:
		out.append(String(k))
	out.sort()
	return out


func active_curses() -> Array[String]:
	var ids := curse_ids()
	for offer in trade_memory.get("seen", []):
		if offer.get("curse", false) and bool(trade_memory.get("decisions", {}).get(str(offer.stage), false)):
			var stage_key := "trade_stage_%d" % int(offer.stage)
			if not stage_key in ids:
				ids.append(stage_key)
	ids.sort()
	return ids


func sync_curses() -> void:
	var dirty := false
	for offer in trade_memory.get("seen", []):
		if offer.get("curse", false) and bool(trade_memory.get("decisions", {}).get(str(offer.stage), false)):
			var stage_key := "trade_stage_%d" % int(offer.stage)
			if not curses.has(stage_key):
				curses[stage_key] = {
					"stacks": maxi(1, int(offer.get("tier", 1))),
					"source": "trade_pocket",
					"tier": maxi(1, int(offer.get("tier", 1))),
				}
				dirty = true
	if dirty:
		curses_changed.emit(curse_stacks(), "")


func curses_snapshot() -> Dictionary:
	return curses.duplicate(true)


func burden_count() -> int:
	var count := 0
	for part_id in parts:
		var pid := String(part_id)
		if _parts_ref != null and _parts_ref.is_burden(pid):
			count += 1
		elif _parts_ref == null and pid in ["cracked_plating", "thin_pickings", "slack_coil"]:
			count += 1
	return count


func cursed() -> bool:
	return curse_stacks() > 0


func curse_damage_bonus() -> float:
	var total := curse_stacks()
	var burdens := burden_count()
	var effective := total + burdens
	if total <= 0 and burdens <= 0:
		return 0.0
	var dividend := "load_dividend" in parts or "debt_collector" in parts
	if total <= 0 and not dividend:
		return 0.0
	var raw := CURSE_POWER_CAP * (float(effective) / (float(effective) + 4.0))
	if dividend and total > 0:
		raw = minf(CURSE_POWER_CAP, raw * 1.25)
	return snappedf(raw, 0.001)


func curse_payout_bonus() -> float:
	var total := curse_stacks()
	if total <= 0:
		return 0.0
	var shrine := curse_source_stacks("blood_shrine")
	var burdens := burden_count()
	var weight := float(total) + 0.5 * float(shrine + burdens)
	var bonus := 0.5 * (weight / (weight + 3.0))
	if "load_dividend" in parts:
		bonus = minf(0.65, bonus + 0.08 * float(maxi(1, burdens)))
	return snappedf(bonus, 0.001)


func curse_summary() -> Dictionary:
	var total := curse_stacks()
	var trade_stacks := _trade_memory_curse_stacks()
	var explicit := total - trade_stacks
	var burdens := burden_count()
	var shrine := curse_source_stacks("blood_shrine")
	return {
		"cursed": total > 0,
		"total_stacks": total,
		"explicit_stacks": explicit,
		"trade_stacks": trade_stacks,
		"burdens": burdens,
		"blood_shrine_stacks": shrine,
		"has_dividend": "load_dividend" in parts or "debt_collector" in parts,
		"damage_bonus": curse_damage_bonus(),
		"payout_bonus": curse_payout_bonus(),
		"entries": curses_snapshot(),
	}



func enter_stage(index: int) -> void:
	if index != stage:
		trade_contracts = {}
		for offer in trade_memory.seen:
			if int(offer.stage) == stage and not trade_memory.decisions.has(str(stage)):
				TradePockets.decide(trade_memory, offer, false)
	if carried_core > 0:
		arrived_core = carried_core
		end_ride()
	elif index != stage:
		arrived_core = 0
	stage = index
	cleared = false
	pick_opened = false
	landed = false
	bonus_cores = arrived_core
	event_core_grants = 0
	_stage_entered = true
	_tier_closed = false


func snapshot(entry_position: Vector3, entry_velocity: Vector3, camera_yaw: float) -> void:
	stage_time = 0.0
	_wound_left = 0.0
	_big_hit_wait = 0.0
	_snapshot = RunSnapshot.capture(self, entry_position, entry_velocity, camera_yaw)
	if not _stage_starts.has(stage):
		_stage_starts[stage] = _snapshot.clone()


func set_snapshot_entry(entry_position: Vector3, entry_velocity: Vector3, camera_yaw: float) -> void:
	var records: Array[RunSnapshot] = []
	if _snapshot != null:
		records.append(_snapshot)
	if _stage_starts.has(stage):
		records.append(_stage_starts[stage] as RunSnapshot)
	for record: RunSnapshot in records:
		if record.stage != stage:
			continue
		if record == _snapshot or record.entry_position == Vector3.ZERO:
			record.entry_position = entry_position
			record.entry_velocity = entry_velocity
			record.camera_yaw = camera_yaw
			record.pocket_draw_cache = pocket_draw_cache.duplicate(true)
	_pocket_draw_entrance_doc.clear()
	_pocket_draw_entrance_doc.merge(PocketDraw.to_doc(pocket_draw_cache))


func has_stage_start(index: int) -> bool:
	return _stage_starts.has(index)


func use_stage_start(index: int) -> bool:
	if not _stage_starts.has(index):
		return false
	_snapshot = (_stage_starts[index] as RunSnapshot).clone()
	return true


func has_snapshot() -> bool:
	return _snapshot != null


func snapshot_value(key: String) -> Variant:
	if _snapshot == null:
		return null
	if key == FieldTools.RUN_KEY:
		return _snapshot.field_tools
	return _snapshot.get(key)


func restore() -> void:
	escape_window_left = 0.0
	consumable_grace_left = 0.0
	cleared = false
	landed = false
	_tier_closed = false
	_snapshot.apply_to(self)
	hunts_met = {}
	_parts_ref = Parts
	_parts_ref.bind_run(self)
	stage_time = 0.0
	since_damage = 99.0
	_wound = 0.0
	_wound_left = 0.0
	_wound_by = 0
	_big_hit_wait = 0.0
	retries += 1
	over = false


func tallies() -> Dictionary:
	var totals := _tallies.duplicate()
	totals["time"] = run_time
	totals["wardens_seen"] = _seen_wardens.size()
	return totals


func reconcile_tallies(saved: Dictionary) -> void:
	for key in _tallies:
		_tallies[key] = maxi(int(_tallies[key]), int(saved.get(key, 0)))
	run_time = maxf(run_time, float(saved.get("time", 0.0)))


func summary() -> Dictionary:
	return {
		"class": class_def.display_name if class_def != null else "",
		"stages": stage,
		"scrap": scrap,
		"cogs": cogs,
		"mass": mass,
		"heft": heft(),
		"parts": parts.duplicate(),
		"panels": panels.duplicate(),
		"kills": kills,
		"events_won": events_won.size(),
		"time": run_time,
		"retries": retries,
		"save_used": 1 if death_save_spent else 0,
		"tallies": tallies(),
		"trade_pockets": (trade_memory.seen as Array).duplicate(true),
	}


const ENTRANCE_SCHEMA := 1
const ENTRANCE_KEYS := {
	"schema": "int", "run_id": "str", "class_id": "str", "seed": "int", "stage": "int",
	"world": "int", "max_hp": "num", "hp": "num", "mass": "num", "scrap": "int",
	"heft_class": "int", "wear_accum": "num", "bonus_cores": "int", "class_rewarded": "int",
	"parts": "strs", "kills": "int", "events_won": "strs", "run_time": "num", "retries": "int",
	"entry_position": "vec3", "entry_velocity": "vec3", "camera_yaw": "num",
	"tree_picks": "strs", "tree_allowed": "int", "retries_spent": "dict",
}
const ENTRANCE_OPTIONAL := {"cogs": "int", "earned_cogs": "int", "spent_cogs": "int", "companion": "dict", "settled": "strs", "hunts_met": "strs", "hunts_hit": "strs", "relics": "dict", "start_pick": "dict", "run_tier": "int", "event_core_grants": "int", "run_tallies": "dict", "seen_wardens": "strs", "trade_memory": "dict", "trade_contracts": "dict", "curses": "dict", "pocket_draw_cache": "dict", "part_offers": "dict", "tree_late_skipped": "bool", "craft_turns": "strs", "death_save_spent": "bool", "panels": "strs", "consumables": "strs", "consumable_slots": "int", "scrap_ingots": "dict", "arrived_core": "int", "cleared": "bool", "pick_opened": "bool", "landed": "bool", "carried_core": "int", "core_seat": "str", "brew": "int", "brew_stage": "int", "codex_run": "discoveries", "lamps": "num", "sails_out": "bool", "owed_picks": "dict", "ultimate_charge": "num"}


func to_entrance_doc(tree: Variant = null) -> Dictionary:
	if tree != null:
		tree_picks.assign(tree.picks)
		tree_allowed = int(tree.allowed)
		if "turns" in tree:
			craft_turns.assign(tree.turns)
		tree_late_skipped = tree.has_method("late_skipped") and tree.late_skipped()
	var pos: Vector3 = _snapshot.entry_position if _snapshot != null else Vector3.ZERO
	var vel: Vector3 = _snapshot.entry_velocity if _snapshot != null else Vector3.ZERO
	var yaw: float = _snapshot.camera_yaw if _snapshot != null else 0.0
	var spent := {}
	for w in retries_spent:
		spent[str(int(w))] = int(retries_spent[w])
	_pocket_draw_entrance_doc = PocketDraw.to_doc(pocket_draw_cache)
	var doc := {}
	for key in extra:
		doc[key] = extra[key]
	doc.merge({
		"schema": ENTRANCE_SCHEMA,
		"run_id": run_id,
		"class_id": class_id(),
		"seed": run_seed,
		"stage": stage,
		"world": world,
		"max_hp": max_hp,
		"hp": hp,
		"mass": mass,
		"scrap": scrap,
		"heft_class": _heft_class,
		"wear_accum": _wear_accum,
		"bonus_cores": bonus_cores,
		"class_rewarded": class_rewarded,
		"parts": Array(parts),
		"kills": kills,
		"events_won": Array(events_won),
		"run_time": run_time,
		"retries": retries,
		"entry_position": [pos.x, pos.y, pos.z],
		"entry_velocity": [vel.x, vel.y, vel.z],
		"camera_yaw": yaw,
		"tree_picks": Array(tree_picks),
		"tree_allowed": tree_allowed,
		"tree_late_skipped": tree_late_skipped,
		"craft_turns": Array(craft_turns),
		"death_save_spent": death_save_spent,
		"retries_spent": spent,
		"earned_cogs": earned_cogs,
		"spent_cogs": spent_cogs,
		"cogs": cogs,
		"companion": companion.duplicate(true),
		"settled": Array(settled),
		"relics": relics.duplicate(),
		"start_pick": start_pick.duplicate(true),
		"run_tier": run_tier,
		"event_core_grants": event_core_grants,
		"run_tallies": tallies(),
		"seen_wardens": _seen_wardens.keys(),
		"pocket_draw_cache": _pocket_draw_entrance_doc,
		"part_offers": (_snapshot.part_offers if _snapshot != null else part_offers).duplicate(),
		"trade_memory": TradePockets.to_doc(_snapshot.trade_memory if _snapshot != null else trade_memory),
	}, true)
	if sails_out:
		doc["sails_out"] = true
	if not hunts_hit.is_empty():
		doc["hunts_hit"] = Array(hunts_hit)
	if not panels.is_empty():
		doc["panels"] = Array(panels)
	if not curses.is_empty():
		doc["curses"] = curses.duplicate(true)
	var contracts_doc: Dictionary = TradePockets.contracts_to_doc(trade_contracts)
	if not contracts_doc.is_empty():
		doc["trade_contracts"] = contracts_doc
	if not consumables.is_empty():
		doc["consumables"] = Array(consumables)
	if consumable_slots > CONSUMABLE_SLOTS_DEFAULT:
		doc["consumable_slots"] = consumable_slots
	var ingot_doc: Dictionary = Fabricators.ingots_to_doc(self)
	if int(ingot_doc.get("1", 0)) > 0 or int(ingot_doc.get("2", 0)) > 0 or int(ingot_doc.get("3", 0)) > 0:
		doc["scrap_ingots"] = ingot_doc
	if arrived_core > 0:
		doc["arrived_core"] = arrived_core
	if run_tier == 0:
		doc.erase("run_tier")
		doc.erase("event_core_grants")
	return doc


func to_cleared_doc(tree: Variant, launch_velocity: Vector3) -> Dictionary:
	cleared = true
	var doc := to_entrance_doc(tree)
	doc["cleared"] = true
	doc["entry_velocity"] = [launch_velocity.x, launch_velocity.y, launch_velocity.z]
	doc["part_offers"] = part_offers.duplicate()
	doc["trade_memory"] = TradePockets.to_doc(trade_memory)
	if pick_opened:
		doc["pick_opened"] = true
	if landed:
		doc["landed"] = true
	if carried_core > 0:
		doc["carried_core"] = carried_core
		doc["core_seat"] = core_seat
	if brew > 0:
		doc["brew"] = brew
		doc["brew_stage"] = brew_stage
	return doc


# What a run holds in the middle of a park and no entrance document carries.
const PARK_ONLY := {"stage_time": "num", "tier_closed": "bool", "companion_salvage": "dict", "consumable_state": "dict", "loop_tally": "dict"}


# The run as it stands inside a park: today's values in the form of an entrance document, and what only a park knows.
func to_now_doc(tree: Variant) -> Dictionary:
	var was := cleared
	var doc := to_cleared_doc(tree, Vector3.ZERO)
	cleared = was
	if not hunts_met.is_empty():
		doc["hunts_met"] = hunts_met.keys()
	return {"run": doc.duplicate(true), "park": {
		"stage_time": stage_time, "tier_closed": _tier_closed, "companion_salvage": companion_salvage.duplicate(true),
		"consumable_state": consumable_state.duplicate(true), "loop_tally": loop_tally.duplicate(),
	}}


static func validate_now_doc(doc: Variant) -> String:
	if not doc is Dictionary or not doc.get("run") is Dictionary or not doc.get("park") is Dictionary:
		return "not a run inside a park"
	for key in PARK_ONLY:
		if not _entrance_kind_ok(doc.park.get(key), PARK_ONLY[key]):
			return "wrong type for %s (expected %s)" % [key, PARK_ONLY[key]]
	if float(doc.park.stage_time) < 0.0:
		return "stage_time is negative"
	return validate_entrance_doc(doc.run)


# Puts the run back as it stood inside the park it has just entered. What a retry returns to stays the entrance.
func take_up_now(doc: Dictionary) -> bool:
	if validate_now_doc(doc) != "" or String(doc.run.run_id) != run_id or int(doc.run.stage) != stage:
		return false
	var entrance: RunSnapshot = _snapshot
	var starts := _stage_starts
	var spent := death_save_spent
	var tries := retries_spent
	var ran := run_time
	var totals := tallies()
	var met := _seen_wardens
	# Drawn on the way in and already standing. The saved list leaves out what is drawn again each time.
	var drawn := pocket_draw_cache
	from_entrance_doc(doc.run)
	pocket_draw_cache = drawn
	_snapshot = entrance
	_stage_starts = starts
	cleared = false
	landed = false
	death_save_spent = death_save_spent or spent
	merge_retries_spent(tries)
	_seen_wardens.merge(met)
	run_time = maxf(run_time, ran)
	reconcile_tallies(totals)
	stage_time = float(doc.park.stage_time)
	_tier_closed = bool(doc.park.tier_closed)
	companion_salvage = _whole_numbers(doc.park.companion_salvage)
	consumable_state = _whole_numbers(doc.park.consumable_state)
	loop_tally = _whole_numbers(doc.park.loop_tally)
	return true


# JSON hands every number back as a float.
static func _whole_numbers(from: Dictionary) -> Dictionary:
	var out := from.duplicate(true)
	for key in out:
		if out[key] is float and out[key] == floorf(out[key]) and not String(key).ends_with("_left"):
			out[key] = int(out[key])
	return out


static func _entrance_kind_ok(value: Variant, kind: String) -> bool:
	var t := typeof(value)
	var is_num := t == TYPE_INT or t == TYPE_FLOAT
	match kind:
		"int":
			return t == TYPE_INT or (t == TYPE_FLOAT and is_finite(value) and value == floorf(value))
		"num":
			return is_num and is_finite(value)
		"str":
			return t == TYPE_STRING
		"bool":
			return t == TYPE_BOOL
		"dict":
			return t == TYPE_DICTIONARY
		"discoveries":
			return t == TYPE_DICTIONARY and _entrance_kind_ok(value.get("seen"), "strs") \
				and _entrance_kind_ok(value.get("found"), "strs")
		"vec3", "strs":
			if t != TYPE_ARRAY:
				return false
			if kind == "vec3":
				if value.size() != 3:
					return false
				for n in value:
					if not (typeof(n) == TYPE_INT or typeof(n) == TYPE_FLOAT) or not is_finite(n):
						return false
				return true
			for item in value:
				if typeof(item) != TYPE_STRING:
					return false
			return true
	return false


static func validate_entrance_doc(doc: Variant) -> String:
	if typeof(doc) != TYPE_DICTIONARY:
		return "entrance doc is not a Dictionary"
	if not doc.has("schema"):
		return "missing key: schema"
	if not _entrance_kind_ok(doc["schema"], "int"):
		return "wrong type for schema"
	if int(doc["schema"]) > ENTRANCE_SCHEMA:
		return "schema %d is newer than known schema %d" % [int(doc["schema"]), ENTRANCE_SCHEMA]
	if int(doc["schema"]) < 1:
		return "schema %d is invalid" % int(doc["schema"])
	if doc.has("run_tier") and (not _entrance_kind_ok(doc.run_tier, "int") or (int(doc.run_tier) < RunTier.BASE or int(doc.run_tier) > RunTier.TOP)):
		return "invalid run_tier"
	if doc.has("event_core_grants") and (not _entrance_kind_ok(doc.event_core_grants, "int") or doc.event_core_grants < 0):
		return "invalid event_core_grants"
	for key in ENTRANCE_KEYS:
		if not doc.has(key):
			return "missing key: %s" % key
		if not _entrance_kind_ok(doc[key], ENTRANCE_KEYS[key]):
			return "wrong type for %s (expected %s)" % [key, ENTRANCE_KEYS[key]]
	for key in ENTRANCE_OPTIONAL:
		if doc.has(key) and not _entrance_kind_ok(doc[key], ENTRANCE_OPTIONAL[key]):
			return "wrong type for %s (expected %s)" % [key, ENTRANCE_OPTIONAL[key]]
	var range_error := _entrance_range_error(doc)
	if not range_error.is_empty():
		return range_error
	for key in doc.get("part_offers", {}):
		var n = doc.part_offers[key]
		if not key is String or key.is_empty() or not _entrance_kind_ok(n, "int") or n < 1:
			return "invalid part offer"
	if doc.has("pocket_draw_cache"):
		var draw_error := PocketDraw.validate_doc(doc.pocket_draw_cache, int(doc.stage))
		if not draw_error.is_empty():
			return draw_error
	if doc.has("trade_memory"):
		var trade_error := TradePockets.validate_doc(doc.trade_memory, int(doc.stage))
		if not trade_error.is_empty():
			return trade_error
	if doc.has("trade_contracts"):
		var contracts_error := TradePockets.validate_contracts_doc(doc["trade_contracts"], int(doc["stage"]))
		if not contracts_error.is_empty():
			return contracts_error
	if doc.has("curses"):
		var raw_curses: Dictionary = doc["curses"]
		for k in raw_curses:
			if typeof(k) != TYPE_STRING or String(k).strip_edges().is_empty():
				return "invalid curse key"
			var entry = raw_curses[k]
			if entry is Dictionary:
				if not _entrance_kind_ok(entry.get("stacks"), "int") or int(entry.get("stacks", 0)) < 1 or int(entry.get("stacks", 0)) > CURSE_STACK_MAX:
					return "invalid curse stacks for %s" % String(k)
				if entry.has("source") and typeof(entry["source"]) != TYPE_STRING:
					return "invalid curse source for %s" % String(k)
				if entry.has("tier") and (not _entrance_kind_ok(entry["tier"], "int") or int(entry["tier"]) < 1):
					return "invalid curse tier for %s" % String(k)
			elif _entrance_kind_ok(entry, "int"):
				if int(entry) < 1 or int(entry) > CURSE_STACK_MAX:
					return "invalid curse stacks for %s" % String(k)
			else:
				return "invalid curse entry for %s" % String(k)
	for part_id in doc["parts"]:
		if RunTier.is_variant_id(part_id):
			return "part versions must share the base id"
	for panel_id in doc.get("panels", []):
		if not Panels.ROWS.has(panel_id):
			return "unknown panel: %s" % panel_id
	for cons_id in doc.get("consumables", []):
		if not Consumables.is_valid(String(cons_id)):
			return "unknown consumable: %s" % str(cons_id)
	if doc.has("consumable_slots") and (int(doc["consumable_slots"]) < CONSUMABLE_SLOTS_DEFAULT or int(doc["consumable_slots"]) > CONSUMABLE_SLOTS_MAX):
		return "consumable_slots %d is outside %d..%d" % [int(doc["consumable_slots"]), CONSUMABLE_SLOTS_DEFAULT, CONSUMABLE_SLOTS_MAX]
	if doc.has("scrap_ingots"):
		var ingots: Dictionary = doc["scrap_ingots"]
		for k in ingots:
			var ks := str(k)
			if not ks in ["1", "2", "3"]:
				return "invalid scrap_ingots tier: %s" % ks
			if not _entrance_kind_ok(ingots[k], "int") or int(ingots[k]) < 0:
				return "invalid scrap_ingots[%s]" % ks
	for w in doc["retries_spent"]:
		if not str(w).is_valid_int():
			return "retries_spent key %s is not a world id" % str(w)
		if not _entrance_kind_ok(doc["retries_spent"][w], "int"):
			return "wrong type for retries_spent[%s]" % str(w)
	if doc.has("run_tallies"):
		var totals: Dictionary = doc["run_tallies"]
		if totals.size() != Profile.RUN_TALLY_KEYS.size():
			return "run_tallies must have %d keys" % Profile.RUN_TALLY_KEYS.size()
		for key in Profile.RUN_TALLY_KEYS:
			if not _entrance_kind_ok(totals.get(key), "num" if key == "time" else "int") or totals[key] < 0:
				return "invalid run tally: %s" % key
		if totals["time"] != doc["run_time"]:
			return "run tally time differs from run_time"
	var seen := {}
	for id in doc.get("seen_wardens", []):
		var ids: PackedStringArray = id.split("/")
		if ids.size() != 2 or not ids[0].is_valid_int() or not ids[1].is_valid_int():
			return "invalid seen Warden: %s" % id
		if int(ids[0]) < 0 or int(ids[1]) < 1 or id != "%d/%d" % [int(ids[0]), int(ids[1])] or seen.has(id):
			return "invalid seen Warden: %s" % id
		seen[id] = true
	if doc.has("seen_wardens") and doc.has("run_tallies") and doc["run_tallies"]["wardens_seen"] != seen.size():
		return "run tally Wardens differ from seen_wardens"
	return ""


static func _entrance_range_error(doc: Dictionary) -> String:
	if float(doc["max_hp"]) <= 0.0:
		return "max_hp %s is not above zero" % doc["max_hp"]
	if float(doc["hp"]) <= 0.0 or float(doc["hp"]) > float(doc["max_hp"]) + 0.001:
		return "hp %s is outside (0, max_hp %s]" % [doc["hp"], doc["max_hp"]]
	if int(doc["stage"]) < 1:
		return "stage %d is not a stage" % int(doc["stage"])
	if int(doc["heft_class"]) < 1 or int(doc["heft_class"]) > HEFT_CLASS_AT.size():
		return "heft_class %d is outside 1..%d" % [int(doc["heft_class"]), HEFT_CLASS_AT.size()]
	for key in ["mass", "scrap", "kills", "retries", "bonus_cores", "class_rewarded", "tree_allowed", "run_time", "wear_accum"]:
		if float(doc[key]) < 0.0:
			return "%s %s is negative" % [key, doc[key]]
	if doc.has("carried_core") and (int(doc["carried_core"]) < 0 or int(doc["carried_core"]) > 1):
		return "carried_core %d is outside 0..1" % int(doc["carried_core"])
	if doc.has("brew") and (int(doc["brew"]) < 0 or int(doc["brew"]) > 3):
		return "brew %d is outside 0..3" % int(doc["brew"])
	for key in ["pick_opened", "landed", "carried_core", "core_seat", "brew", "brew_stage"]:
		if doc.has(key) and not bool(doc.get("cleared", false)):
			return "%s belongs to a cleared stage" % key
	if doc.has("cogs") and int(doc["cogs"]) < 0:
		return "cogs %d is negative" % int(doc["cogs"])
	for w in doc["retries_spent"]:
		if typeof(doc["retries_spent"][w]) in [TYPE_INT, TYPE_FLOAT] and int(doc["retries_spent"][w]) < 0:
			return "retries_spent[%s] is negative" % str(w)
	return ""


func from_entrance_doc(doc: Variant) -> bool:
	if validate_entrance_doc(doc) != "":
		return false
	escape_window_left = 0.0
	consumable_grace_left = 0.0
	run_id = doc["run_id"]
	_loaded_class_id = doc["class_id"]
	if class_def != null and class_def.id != _loaded_class_id:
		class_def = null
	run_seed = int(doc["seed"])
	stage = int(doc["stage"])
	world = int(doc["world"])
	max_hp = float(doc["max_hp"])
	hp = float(doc["hp"])
	mass = float(doc["mass"])
	scrap = int(doc["scrap"])
	_heft_class = int(doc["heft_class"])
	_wear_accum = float(doc["wear_accum"])
	bonus_cores = int(doc["bonus_cores"])
	class_rewarded = int(doc["class_rewarded"])
	parts.assign(doc["parts"])
	panels.assign(doc.get("panels", []))
	consumables.assign(doc.get("consumables", []))
	consumable_slots = clampi(int(doc.get("consumable_slots", CONSUMABLE_SLOTS_DEFAULT)), CONSUMABLE_SLOTS_DEFAULT, CONSUMABLE_SLOTS_MAX)
	if doc.has("scrap_ingots"):
		Fabricators.ingots_from_doc(self, doc["scrap_ingots"])
	else:
		Fabricators.reset_ingots(self)
	relics = (doc["relics"] as Dictionary).duplicate() if doc.has("relics") else {}
	kills = int(doc["kills"])
	events_won.assign(doc["events_won"])
	run_time = float(doc["run_time"])
	_seen_wardens = {}
	for id in doc.get("seen_wardens", []):
		_seen_wardens[id] = true
	var totals: Dictionary = doc.get("run_tallies", {})
	for key in _tallies:
		_tallies[key] = int(totals.get(key, kills if key == "kills" else 0))
	retries = int(doc["retries"])
	tree_picks.assign(doc["tree_picks"])
	tree_allowed = int(doc["tree_allowed"])
	tree_late_skipped = bool(doc.get("tree_late_skipped", false))
	craft_turns.assign(doc.get("craft_turns", []))
	death_save_spent = bool(doc.get("death_save_spent", false))
	sails_out = bool(doc.get("sails_out", false))
	retries_spent = {}
	for w in doc["retries_spent"]:
		retries_spent[int(str(w))] = int(doc["retries_spent"][w])
	_restore_cogs(doc)
	companion = Companion.sanitize(doc["companion"])[0] if doc.has("companion") else {}
	carried_core = int(doc.get("carried_core", 0))
	core_seat = String(doc.get("core_seat", ""))
	brew = int(doc.get("brew", 0))
	brew_stage = int(doc.get("brew_stage", 0))
	arrived_core = clampi(int(doc.get("arrived_core", 0)), 0, 1)
	cleared = bool(doc.get("cleared", false))
	pick_opened = bool(doc.get("pick_opened", false))
	landed = bool(doc.get("landed", false))
	settled.assign(doc.get("settled", []))
	hunts_met = {}
	for pair_id in doc.get("hunts_met", []):
		hunts_met[pair_id] = true
	hunts_hit.assign(doc.get("hunts_hit", []))
	start_pick = RunSnapshot.start_pick_from(doc.get("start_pick", {}))
	run_tier = int(doc.get("run_tier", 0))
	event_core_grants = int(doc.get("event_core_grants", 0))
	_parts_ref = Parts
	_parts_ref.bind_run(self)
	extra = {}
	for key in doc:
		if not ENTRANCE_KEYS.has(key) and not ENTRANCE_OPTIONAL.has(key):
			extra[key] = doc[key]
	var p: Array = doc["entry_position"]
	var v: Array = doc["entry_velocity"]
	over = false
	stage_time = 0.0
	since_damage = 99.0
	_wound = 0.0
	_wound_left = 0.0
	_wound_by = 0
	_big_hit_wait = 0.0
	_stage_starts = {}
	part_offers = doc.get("part_offers", {}).duplicate()
	pocket_draw_cache = PocketDraw.from_doc(doc.pocket_draw_cache) if doc.has("pocket_draw_cache") else {}
	trade_memory = TradePockets.from_doc(doc.trade_memory) if doc.has("trade_memory") else TradePockets.memory()
	trade_contracts = TradePockets.contracts_from_doc(doc["trade_contracts"]) if doc.has("trade_contracts") else {}
	curses = RunSnapshot.sanitize_curses(doc.get("curses", {}))
	_snapshot = null
	snapshot(Vector3(p[0], p[1], p[2]), Vector3(v[0], v[1], v[2]), float(doc["camera_yaw"]))
	return true


func merge_retries_spent(other: Dictionary) -> void:
	for w in other:
		var id := int(str(w))
		retries_spent[id] = maxi(int(retries_spent.get(id, 0)), int(other[w]))

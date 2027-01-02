extends Node

const RunState := preload("res://src/core/run_state.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")
const Chaser := preload("res://src/combat/chaser.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const Warden := preload("res://src/combat/warden.gd")
const Vault := preload("res://src/combat/vault.gd")
const CodexEntries := preload("res://src/combat/codex_entries.gd")
const Context := preload("res://src/core/context.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Hitscan := preload("res://src/combat/hitscan.gd")
const HotWire := preload("res://src/combat/hot_wire.gd")
const Pattern := preload("res://src/combat/pattern.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const GameContext := preload("res://src/core/context.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const WeaponFeelRegistry := preload("res://src/core/weapon_feel_registry.gd")
const BuffLedger := preload("res://src/core/buff_ledger.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const StandingPoles := preload("res://src/combat/standing_poles.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const Effects := preload("res://src/combat/effects.gd")
const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Ground := preload("res://src/combat/ground.gd")
const WearTrail := preload("res://src/combat/wear_trail.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const MindAttacks := preload("res://src/boss/mind_attacks.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Sticky := preload("res://src/combat/sticky.gd")
const Devices := preload("res://src/core/devices.gd")
const CurseBall := preload("res://src/combat/curse_ball.gd")
const NearMiss := preload("res://src/combat/near_miss.gd")
const WayOutPaint := preload("res://src/presentation/way_out_paint.gd")
const Redline := preload("res://src/combat/redline.gd")
const Flail := preload("res://src/combat/flail.gd")
const Augments := preload("res://src/movement/augments.gd")
const Grip := preload("res://src/movement/grip.gd")
const Ultimate := preload("res://src/combat/ultimate.gd")
const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const KestKit := preload("res://src/combat/kest_kit.gd")
const Sight := preload("res://src/combat/sight.gd")
const Fleet := preload("res://src/combat/fleet.gd")
const Dunk := preload("res://src/combat/dunk.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const Roster := preload("res://src/combat/roster.gd")
const RunTier := preload("res://src/core/run_tier.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const SpecialCues := preload("res://src/combat/special_cues.gd")
const Companion := preload("res://src/core/companion.gd")
const DamageFamilies := preload("res://src/combat/damage_families.gd")
const DamageDoor := preload("res://src/combat/damage_door.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const ChurnGround := preload("res://src/combat/churn_ground.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")
const HazardHits := preload("res://src/world/events/hazard_hits.gd")
const Synergies := preload("res://src/build/synergies.gd")
const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const Consumables := preload("res://src/build/consumables.gd")
const Bindings := preload("res://src/core/bindings.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const BallTuning := preload("res://src/movement/tuning.gd")
const FeelTuning := preload("res://src/movement/feel_tuning.gd")
const OrbitalSatellites := preload("res://src/combat/orbital_satellites.gd")
const ConsumablesRuntime := preload("res://src/combat/consumables_runtime.gd")
const TallyKit := preload("res://src/combat/tally_kit.gd")
const PatchKit := preload("res://src/combat/patch_kit.gd")
const SableKit := preload("res://src/combat/sable_kit.gd")
const RivetTurns := preload("res://src/combat/rivet_turns.gd")
const CannonTurns := preload("res://src/combat/cannon_turns.gd")
const BallRules := preload("res://src/movement/ball_rules.gd")
const AllyHusk := preload("res://src/combat/ally_husk.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const SideStep := preload("res://src/combat/side_step.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const DustRows := preload("res://src/core/dust_rows.gd")
const LAUNCH_CLEAR_M := 8.0
const HeroFx := preload("res://src/presentation/hero_fx.gd")
const CrowdPace := preload("res://src/core/crowd_pace.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const HordeCover := preload("res://src/combat/horde_cover.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const MachineThrow := preload("res://src/combat/machine_throw.gd")
const ThrowBeacon := preload("res://src/combat/throw_beacon.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const HordeSoA := preload("res://src/combat/horde_soa.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")

const Footing := preload("res://src/combat/footing.gd")
# How far under a new machine a floor may be that carries it, and how level that floor is.
const FOOTHOLD_M := 4.0
const FOOTHOLD_UP := 0.5
const HORDE_NEAR_CAP := CrowdPace.HORDE_FROM
const CROWD_PER_BOLT := 2
const CROWD_PER_LINE := 40
const NIP_LEAVES := 0.2
const DEFAULT_LOD_PRESET := "A"
const HORDE_MID_CAP := 14
const LOD_PRESETS := {
	"A": {"near_promote": 45.0, "near_demote": 55.0, "far_promote": 105.0, "far_demote": 120.0},
	"B": {"near_promote": 32.0, "near_demote": 40.0, "far_promote": 75.0, "far_demote": 90.0},
}

const MUZZLE := 1.25
const AIM_SLACK := 14.0
const KINDS := ["chaser", "lobber", "miniboss", "warden", "vault"]
const _KINDS_SET := {"chaser": true, "lobber": true, "miniboss": true, "warden": true, "vault": true}
const CONTACT_KINDS := ["stomp", "ram", "slam"]
const ARC_MARK_FRACTION := 0.10
const ARC_MARK_SECONDS := 5.0
const ARC_MARK_KIND := "arc"
# A timed shot leaves its mark live this long: ram the machine and the lightning goes on through the others.
const LIVE_MARK_SECONDS := 3.0
const LIVE_MARK_RANGE_M := 11.0
const LIVE_MARK_SHARE := 0.6
const LIVE_MARK_FALLOFF := 0.85
const MASS_K_RADIUS := 0.25
const MASS_K_SATURATION := 990.0
const SYNERGY := "synergy"
const DEBRIS := "debris"
const WARDEN_FELL_S := 8.0
# While the gates stand the peace is given again in pieces this long. A strike this soon after the win still belongs to it.
const GATES_PEACE_S := 0.5
const GATES_FIRST_S := 1.5
# By an open stall whoever fights may shop again once they have struck nobody for this long. Long enough for those they
# struck to answer: resting between two blows does not keep them quiet.
const STALL_REST_S := 5.0
const STALL_NEAR_M := 22.0
const STALL_KEEP_M := 28.0
# How far from the stall the machines stand back in the quiet: past the reach a piece is bought from, and a roll more.
const STALL_ROOM_M := 16.0
const ARRIVAL_S := 8.0
const ARRIVAL_STILL_S := 20.0
const ARRIVAL_ROLLS_MPS := 1.0
# What items and devices do by themselves. Every other strike is the player's own.
const BY_ITSELF := ["item_proc", "persistent_actor"]
# How long a timed shot has to land and still wins health back.
const TIMED_SHOT_S := 1.0
# Falls the ball causes without a strike before them.
const BALL_FALLS := ["air_ram", "boomerang_bat", "tear"]
const HAND_LINE := ["latched_body", "smash_committed", "fling", "tether_fling"]
const FIGHT_GROUPS := ["enemy", "enemy_shot", "telegraph", "ally_husk", "ally_zone", "leader_debris"]
const CHIP := 0.2
# A face leaning further than this is a wall of rock; anything flatter is ground.
const STEEP_FACE := 0.6
# A charge this close to a standing piece, or to the ground, throws up that.
const STUFF_REACH := 1.5
const WARDEN_FALLBACK := [
	{"warden_plating": 30.0, "warden_hp": 400.0},
	{"warden_plating": 60.0, "warden_hp": 700.0},
	{"warden_plating": 95.0, "warden_hp": 1000.0},
]
const VAULT_TOP_SCALE := 1.2
const MINIBOSS_PLATING_SCALE := 1.25
const SHELL_RETURN_DAMAGE := 40.0
const BAT_REACH := 2.4
const PARTING_WINDOW := 1.0
const CRUSH_WINDOW := 1.0
const CRUSH_CHAIN := 3
const SHRED_PER_PUNCH := 0.017
const SHRED_HOLD_DECAY := 0.05
const SHRED_REST_DECAY := 1.0
const SHRED_GRACE := 1.5
const SHRED_FLOOR := 0.5
const PROW_SHOVE := 12.0
const PROW_STAGGER := 0.8
# A shot let go while rolling fast hits harder and flies thicker, one entry per speed tier.
const ROLL_SHOT_DAMAGE: Array[float] = [1.0, 1.0, 1.5, 2.0]
const ROLL_SHOT_WIDTH: Array[float] = [1.0, 1.0, 1.8, 2.6]
const SPRING_WINDOW := 3.0
const SPRING_MULT := 1.5
const RAKE_DELAY := 0.25
const RAKE_DAMAGE := 0.6
const WALK_WINDOW := 2.0
const WALK_REACH := 6.0
const WAKE_DAMAGE := 0.5
const WAKE_MIN_TRAVEL := 1.0
const WAKE_GRACE := 0.5
const PIKE_RADIUS_MULT := 2.0
const PIKE_RING_RADIUS := 1.5
const GRAPESHOT_ANGLE_DEG := 8.0
const GRAPESHOT_KNOCK_SHARE := 0.5
const HOAR_FROST_RADIUS := 2.0
const FAULT_DELAY := 0.45
const FAULT_DAMAGE := 0.5
const FAULT_LAYER := "fault_hammer"

const STRIKE_DAMAGE := {
	"stomp": [30.0, 1.1],
	"ram": [14.0, 1.3],
	"slam": [0.0, 1.2],
}

const RANGE_NEAR_M := 6.0
const RANGE_MID_M := 16.0
const RANGE_NEAR_SQ := RANGE_NEAR_M * RANGE_NEAR_M
const RANGE_MID_SQ := RANGE_MID_M * RANGE_MID_M

# A laid strip that stands shorter than this wears no ticks: they would only flash by as beads.
const TICKED_LIFE_S := 1.0
const CANNON_BRACKET_M := 3.0

var ctx
var fleet
var bolts
# What came of the last strike.
var _judged := {}
var effects
var ground
var volleys := 0
var _pike_count := 0
var _pike_last := -INF
# The wires, rails and strips that lie on the ground now.
var strips: Array = []
var _bells: Array = []
var _verb_serial := 0
var _reel_hits := {}
var _reel_frame := -1
var _wake_frame := -1
var last_strip := {}
var last_reel_arc := {}
var last_bell := {}
var last_shot := {}
var last_burst := {}
var heft_override := -1.0
var deflections := 0
var discovered := {}
var discovery_log: Array = []
var _ledger := {}
var _warden_slam_hits := 0
var _boss_add_ids := {}
var _forced_source := ""
var _by_hand := false
var _timed_until := -1.0
var _warden_warned := {}
var stage_defs = null

var _patterns := {}
var _part_map := {}
var weapon_driver := WeaponDriver.new()
var _sweep_sign := 1.0
var _pinch_hits := {}
var _pinch_seq := 0
var _prev_mech_seq := 0
var _sandbox_firing := false
var _cooldown: float:
	get:
		return weapon_driver.cooldown_s()
	set(value):
		weapon_driver.set_cooldown_s(value)
var _overdrive := 0.0
var _mounted_boost_left := 0.0
var _last_flight_breaks_props := false
var _last_flight_break_radius := 2.2
var _last_flight_weapon := ""
var _since_slingshot := INF
var _crushes: Array = []
var _clock := 0.0
const REEL_MARK := "panel_reel_at"
const REEL_KILL_WINDOW := 0.25
var _pending := {}
var _shred := {}
var _guards := {}

var _specials := {}
var _special_buffer := 0.0
var _line_buffer := 0.0
var _active_buffer := 0.0
var relic_swaps
var _line_skills := {}
var _line_load := {}
var last_line := {}
var sticky
var devices
var wear_trail
var last_committed := {}
var cloak_left := 0.0
var cloak_at := Vector3.ZERO
var _rocket_left := 0.0
var rocket_cooldown_scale := 1.0
var _pinned := {}
var _hulks: Array = []
var machine_throw := MachineThrow.new()
var throw_beacon := ThrowBeacon.new()
var pins := 0
var _proc_ready := {}
var _echo := {}
var _echoing := false
var _marks := {}
var _primed := {}
var _prow_until := {}
var _spring_until := -1.0
signal escape_acted(piece: String, style: String)
var drivers: Dictionary = Companion.DRIVERS
signal companion_assisted(assist: Dictionary)
signal companion_assist_full
signal flung(enemy: Node3D)
var assist_charge := 0.0
var assists := 0
var last_assist := {}
var escape_lane := {}
var _escape := {}
var _clamped := {}
var _rakes: Array = []
var _aftershocks: Array = []
var _fault_layer_count := 0
var _has_grapeshot := false
var _has_hoar := false
var _has_fault := false
var orbitals
var _air_steer_surge_left := 0.0
var _air_dash_bat_left := 0.0
var _boost_active_left := 0.0
var _cadence_window_extended := false
var _cadence_extended_weapon := ""
var _prev_window_state := WeaponDriver.WINDOW_IDLE
var _pendulum_zapped := {}
var _pendulum_swing_charged := false
var _pendulum_swing_origin := Vector3.INF
var _pendulum_line := HotWire.new()
var _thermobaric_pins := {}
var _pulled_recent := {}
var _long_barrel_ready_at := -INF
var _gravity_ledger_ready_at := -INF
var last_micro_mutation := {}
var last_cross_synergy := {}
var _micro_counts := {}
var _cross_counts := {}
var _hot_wire := HotWire.new()
var _det_cord_queue: Array = []
var _tether_live := {}
var _live_bus_charged_until := -1.0
var _live_bus_charges := 0
var _tether_slam_armed := {}
var _grapple_mut_counts := {}
var last_grapple_mut := {}
var _active_grapple_slots := {}
var _grapple_sync_rev := -1
var _grapple_sync_size := -1
var _grapple_sync_hash := 0
const SLAG_VENT_RADIUS := 7.0
const FURNACE_VENT_RADIUS := 9.0
const SLAG_SHATTER_RADIUS := 9.0
const FURNACE_SHATTER_RADIUS := 11.0
const SLAG_SHATTER_MULT := 1.75
const FURNACE_SHATTER_MULT := 2.15
const SLAG_VENT_COOLDOWN_S := 0.25
const PACK_RELAY_COOLDOWN_S := 0.50
const PACK_RELAY_RANGE := 16.0
const COMMAND_GRID_RANGE := 20.0
const PACK_RELAY_MAX_NODES := 3
const COMMAND_GRID_MAX_NODES := 5
const PACK_RELAY_TETHER_DAMAGE := 16.0
# Steering counts as against the escape lane from this share of the held way that points back along it.
const AGAINST_LANE := 0.1
# How much of the way from the ball's speed to the slam's own its one push goes, at any tick rate.
const TETHER_SLAM_SHARE := 2.0 / 3.0
const BAITED_KILL_RADIUS := 7.5
const BAITED_KILL_DAMAGE := 24.0
const MAX_DUNK_SPLASH_TARGETS := 5
const MAX_SLAG_VENT_TARGETS := 5
const MAX_FURNACE_VENT_TARGETS := 6
const MAX_SLAG_SHATTER_TARGETS := 6
const MAX_FURNACE_SHATTER_TARGETS := 8
const MAX_BAITED_KILL_TARGETS := 5
var _in_w52_proc := false
var _w52_proc_depth := 0
var max_w52_proc_depth := 0
var _w52_proc_counts := {}
var last_w52_proc := {}
var _slag_vent_ready_at := -INF
var _pack_relay_ready_at := -INF
const HEAT_GLOW := 2.0
const HEAT_BONUS := 1.15
var _heated := {}
const PULL_KNOCK := 7.0
const PULL_RATIO_CAP := 1.5
const PULL_FALLOFF := 0.6
var _cannon := []
var _cannon_count := 0
var _walk := {}
var _wake := {}
var _exposed := {}
var last_cannon_paint := {}
var tally := TallyKit.new()
var patch := PatchKit.new()
var sable := SableKit.new()
var rivet_turns := RivetTurns.new()
var cannon_turns := CannonTurns.new()
var consumables := ConsumablesRuntime.new()
var bay: int:
	get:
		return tally.bay
	set(value):
		tally.bay = value
var plate: Dictionary:
	get:
		return tally.plate
	set(value):
		tally.plate = value
var link_group: Dictionary:
	get:
		return tally.link_group
	set(value):
		tally.link_group = value
var last_card: Dictionary:
	get:
		return tally.last_card
	set(value):
		tally.last_card = value
var clip_post: Dictionary:
	get:
		return tally.clip_post
	set(value):
		tally.clip_post = value
var tally_piece: String:
	get:
		return tally.tally_piece
	set(value):
		tally.tally_piece = value
var ride_clips: Dictionary:
	get:
		return tally.ride_clips
	set(value):
		tally.ride_clips = value
var tally_last_settle: Dictionary:
	get:
		return tally.tally_last_settle
	set(value):
		tally.tally_last_settle = value
var consumable_uses: int:
	get:
		return consumables.consumable_uses
	set(value):
		consumables.consumable_uses = value
var overclock_skilled_shots: int:
	get:
		return consumables.overclock_skilled_shots
	set(value):
		consumables.overclock_skilled_shots = value
var last_consumable: Dictionary:
	get:
		return consumables.last_consumable
	set(value):
		consumables.last_consumable = value
var _overclock_left: float:
	get:
		return consumables.overclock_left
	set(value):
		consumables.overclock_left = value
var _memo_left: float:
	get:
		return consumables.memo_left
	set(value):
		consumables.memo_left = value
const TALLY_PIECES := TallyKit.TALLY_PIECES
const PUNCH_TAPE_CASTS := TallyKit.PUNCH_TAPE_CASTS
const BOOKS_SETTLES := TallyKit.BOOKS_SETTLES
const EYESHADE_SETTLES := TallyKit.EYESHADE_SETTLES
const CLIP_IDS := TallyKit.CLIP_IDS
const INK_SECONDS := TallyKit.INK_SECONDS
const INK_HEIGHT := TallyKit.INK_HEIGHT
var near_miss
var curse_ball: CurseBall
var flail
var ultimate
var actives
var ally_husks
var last_player_hit := {}
var _peace: Array[Callable] = []
var _arriving := false
# The gates stand and the player has struck nobody since the win. Counted from when they came up.
var _gates_quiet := false
var _gates_stood_s := -1.0
# The nearest open stall within so many metres of a place, or Vector3.INF. The racks say so.
var stall_near := Callable()
# The stall the machines stand back from.
var _stall := Vector3.INF
var _unstruck_s := 0.0
var _awaits_roll := false
var _hit_attack := ""
var _hit_big := 0.0
var _hit_from := Vector3.INF
# Who sent what struck the ball, where that was not its own body.
var _hit_shooter: Node3D
var _hit_body: Node = null
# The blow comes from a horde's leader: speed is no armour against it.
var _hit_heavy := false
var last_impact := {}
# The tick of the last one: all that a slam strikes, it strikes in one.
var _time_given_at := -1
var _cloud := {}
var _sentry := {}
var _pulse_left := 0.0
var _cloak_held := 0.0
var _actions := {}
var door := DamageDoor.new(
	{"armour": _door_armour, "caps": _door_caps, "crit": _door_crit,
		"announce": _door_announce, "plates": _door_plates, "health": _door_health,
		"execute": _door_execute, "events": _door_events})
var _deferred_procs: Array = []
var _draining_procs := false
var _pressure_chasers := 0
var _reinforcement_tier := 0
var churn
var boils
var spatial_hash := SpatialHash.new()
var horde_pool := HordePool.new()
var view_cover := HordeCover.new()
var near_lens := HordeCover.NearLens.new()
var lod_preset := DEFAULT_LOD_PRESET
var horde_lod_enabled := true
var _lod_mid_list: Array[EnemyBase] = []
var _plated_enemies: Array = []
var _enemy_group_dirty := true
var _enemy_group_count := -1
var _reaction_lean_target: Node3D = null


func _init() -> void:
	door.hook("hit", "primer_mesh", _hook_primer_mesh)
	door.hook("hit", "companion_ram", _hook_companion_ram)
	door.hook("hit", "companion_assist", _hook_companion_assist)


func _stage_table() -> Variant:
	return stage_defs if stage_defs != null else ctx.stages


# A fence that breaks at the speed the ball has that way does not stop it.
func ball_can_roll(from: Vector3, to: Vector3) -> bool:
	var pace: float = ctx.player.planar_velocity().dot((to - from).slide(Vector3.UP).normalized())
	return NearMiss.WayOut.can_roll(from, to, ctx.player.active_body(), func(body: Object) -> bool:
		return body.has_meta("destructible_id") and is_instance_valid(ctx.destructibles) \
			and ctx.destructibles.gives_way(String(body.get_meta("destructible_id")), pace, ctx.run.heft_class()))


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "Combat"
	process_priority = 92  # after the picture and companion have settled
	ctx.spawner = self
	ctx.root.set_meta("combat_reaction_dispatch", true)
	ctx.root.set_meta("horde_active", false)
	CrowdPace.tell(ctx.root, 0)
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		get_tree().root.set_meta("horde_active", false)
		CrowdPace.tell(get_tree().root, 0)
	horde_pool.setup(ctx.root)
	_arc_ring()
	AttackBudget.set_spatial_query(_query_spatial_units)
	ground = Ground.new(ctx)
	fleet = Fleet.new()
	add_child(fleet)
	fleet.setup(ctx, self)
	effects = Effects.new()
	ctx.root.add_child(effects)
	effects.setup()
	effects.watch_ball(func(): return ctx.player.shown_position() if ctx.player != null else Vector3.DOWN * 100000.0)
	@warning_ignore("unsafe_method_access")
	effects.watch_ground(func(at: Vector3) -> Color: return DustRows.under(ctx.terrain, at, Color.TRANSPARENT))
	bolts = Bolts.new()
	ctx.root.add_child(bolts)
	bolts.setup()
	bolts.on_hit = _on_bolt_hit
	bolts.on_shell = func(_bolt: Dictionary, shell: Node3D) -> bool: return _bat(shell)
	bolts.on_stop = func(at: Vector3, color: Color):
		effects.spark(at, color)
		if _last_flight_breaks_props:
			_last_flight_breaks_props = false
			ctx.break_props(at, _last_flight_break_radius, _last_flight_weapon)
	bolts.on_world_hit = func(bolt: Dictionary, collider: Object, at: Vector3, normal: Vector3):
		effects.strike(_stuff_of(collider, at, normal), at, bolt.get("dir", Vector3.FORWARD), normal)
		if ctx != null and ctx.destructibles != null and is_instance_valid(ctx.destructibles) \
				and collider is Node and (collider as Node).has_meta("destructible_id") \
				and ctx.destructibles.has_method("on_damage"):
			ctx.destructibles.on_damage(at, float(bolt.get("radius", 0.4)) + 0.6, float(bolt.get("damage", 0.0)),
				ctx.destructibles.BY_ITSELF if bolt.get("source", "weapon") in BY_ITSELF else String(bolt.get("weapon", "damage")),
				bolt.get("dir", Vector3.FORWARD))
	bolts.on_bounce = _on_bolt_bounce
	bolts.on_flight = _on_bolt_flight
	bolts.on_bolt_end = _on_bolt_end
	sticky = Sticky.new()
	sticky.name = "StickyCharges"
	ctx.root.add_child(sticky)
	var bouncer: Sticky = sticky
	var _bounce := bouncer.bounced.connect(_on_charge_bounced)
	devices = Devices.new()
	sticky.ledger = devices
	wear_trail = WearTrail.new()
	wear_trail.setup(ctx, effects, _floor_at)
	wear_trail.deal = _trail_deal
	churn = ChurnGround.new()
	churn.setup(ctx)
	boils = SiltBoil.new()
	boils.setup(ctx, ground)
	boils.deal = func(amount: float, shove: Vector3): _on_player_hit(amount, shove, "silt_boil")
	curse_ball = CurseBall.new()
	add_child(curse_ball)
	curse_ball.setup(ctx)
	curse_ball.deal = _curse_bites
	curse_ball.burst = _curse_bursts
	near_miss = NearMiss.new()
	add_child(near_miss)
	flail = Flail.new()
	flail.name = "Flail"
	add_child(flail)
	flail.setup(ctx, self)
	# Loaded with the park, not in the step of the first warning.
	GroundLight.shared_material()
	if ctx.terrain != null and ctx.terrain.has_signal("surface_changed"):
		if not ctx.terrain.surface_changed.is_connected(_clear_cannon_ground_cache):
			ctx.terrain.surface_changed.connect(_clear_cannon_ground_cache)
	near_miss.setup(ctx.events, Callable(ctx.player, "ball_position"), Callable(ctx.player, "planar_velocity"),
		func(along: float, across: float) -> float: return BallRules.push_towards(ctx.tuning, along, across),
		ball_can_roll, Callable(ctx.player, "held_heading"), Callable(ground, "height"),
		Callable(ctx.player, "pull_way"))
	near_miss.ground_on = _ball_has_ground
	var way_out := WayOutPaint.new()
	near_miss.add_child(way_out)
	way_out.setup(near_miss, Callable(ctx.player, "ball_position"), Callable(ground, "height"))
	_wire_redline()
	var events: GameEvents = ctx.events
	var _heard := events.near_miss.connect(_on_near_miss)
	if not ctx.events.player_blow.is_connected(_on_player_blow):
		ctx.events.player_blow.connect(_on_player_blow)
	if _arc_mark_mesh == null:
		_arc_ring()
	for _i in 12:
		var pre_arc := arc_mark_view()
		pre_arc.visible = false
		_arc_mark_pool.append(pre_arc)
	_specials = {
		"cross_connect": {"tap": _cross_connect},
		"detonation_gauge": {"geometry": _discharge_geometry, "fire": _fire_discharge},
		"overdrive_blast": {"geometry": _overdrive_geometry, "fire": _fire_overdrive},
		"detonation_line": {"geometry": _line_geometry, "fire": _fire_line},
		"point_blank": {"geometry": _point_blank_geometry, "fire": _fire_point_blank},
		"clamp": {"geometry": _clamp_geometry, "fire": _fire_clamp, "snaps": _clamp_snaps},
		"cannon_plate": {"geometry": _plate_geometry, "fire": _fire_plate},
		"gather_plate": {"tap": _tap_gather, "commit": _card_aim},
	}
	_line_skills = {
		"line_reel": {"on_body": _line_reel_body, "on_world": _reel_burst, "geometry": _line_reel_geometry},
		"bank_shot": {"on_body": _bank_body, "on_world": _bank_world, "geometry": _bank_geometry},
		"line_drive": preload("res://src/combat/rivet_kit.gd").line_row(self),
		"cable_charge": KestKit.line_row(self),
		"claw_drag": preload("res://src/combat/tarn_claw.gd").line_row(self),
		"link_clips": {"on_body": _link_clips_body, "on_world": _link_clips_world, "geometry": _clip_geometry},
		"link_double": {"on_body": _link_clips_body, "on_world": _link_clips_world, "geometry": _clip_geometry},
		"cannon_lane_charge": {"on_body": _cannon_line_body, "on_world": _cannon_line_world, "geometry": _cannon_line_geometry},
	}
	ctx.player.line_load_of = line_load
	ctx.player.indicator.ground_at = _mark_ground
	ultimate = KestKit.new()
	add_child(ultimate)
	ultimate.setup(ctx, self)
	ultimate.register("ult_default", {"tech": _ult_volley, "peak": _ult_peak, "landing": _ult_landing})
	poles = StandingPoles.new()
	ctx.root.add_child(poles)
	poles.setup(ctx)
	ctx.player.pole_throw = _throw_pole
	ctx.events.dismounted.connect(_leave_pole)
	actives = preload("res://src/combat/actives/active_rack.gd").new()
	add_child(actives)
	actives.setup(ctx, self)
	ally_husks = AllyHusk.new()
	add_child(ally_husks)
	ally_husks.setup(ctx, self)
	orbitals = OrbitalSatellites.new()
	add_child(orbitals)
	orbitals.setup(ctx, self)
	relic_swaps = preload("res://src/combat/relic_swaps.gd").new()
	add_child(relic_swaps)
	relic_swaps.setup(ctx, self)
	ctx.events.harpoon_bit.connect(OnTheHook.bite)
	ctx.events.grapple_fired.connect(func(anchor: Vector3):
		_bite_load()
		_wake_pole()
		_on_grapple_fired_muts(anchor)
		_on_cannon_grapple_fired(anchor))
	ctx.events.player_died.connect(_on_player_died)
	ctx.events.dismounted.connect(_on_launched_off)
	ctx.player.ran_through.connect(_on_ran_through)
	consumables.setup(ctx, self)
	tally.setup(ctx, self)
	add_child(patch)
	patch.setup(ctx, self)
	add_child(sable)
	sable.setup(ctx, self)
	add_child(rivet_turns)
	rivet_turns.setup(ctx, self)
	add_child(cannon_turns)
	cannon_turns.setup(ctx, self)
	ctx.events.slammed.connect(func(at: Vector3, _strength: float, _flatness: float):
		var smash = ctx.player.abilities
		if smash.cap(AbilityState.SMASH, "flavour", "") != "stamp":
			tally.grant_pressure(1)
		else:
			if smash.cap(AbilityState.SMASH, "mutation", "") == "stamp_ink":
				tally.book_ink(at)
			if ally_husks != null and ghost_shift_unlocked():
				ally_husks.refresh_all_shifts())
	_actions = _proc_actions()
	var facts := {}
	for class_id in UpgradeTree.TREES:
		for n in UpgradeTree.TREES[class_id]:
			for proc in n.get("proc", []):
				facts[proc["on"]] = true
	for kind in facts:
		if not ctx.events.has_signal(kind):
			continue
		var argc: int = _signal_argc(ctx.events, kind)
		ctx.events.connect(kind, _on_proc_fact.bind(kind).unbind(argc))
	ctx.events.slammed.connect(_on_slammed_upgrade)
	ctx.events.slammed.connect(_on_cannon_slammed)
	ctx.events.slammed.connect(_on_fault_slammed)
	ctx.events.slammed.connect(_on_thermobaric_slammed)
	ctx.events.dashed.connect(_on_cannon_dashed)
	ctx.events.dashed.connect(_on_wake_dash)
	ctx.events.dashed.connect(_on_dashed_micro)
	ctx.events.boosted.connect(_on_wake_dash)
	ctx.events.boosted.connect(_on_boosted_micro)
	ctx.events.vault_kicked.connect(_on_vault_kicked_w47)
	ctx.events.grapple_released.connect(_on_grapple_released_w47)
	ctx.events.world_fact.connect(_on_world_fact_w47)
	if ctx.events.has_signal("consumable_used"):
		var c_argc: int = _signal_argc(ctx.events, "consumable_used")
		if c_argc >= 2:
			ctx.events.connect("consumable_used", func(cid: String, at: Vector3): on_consumable_used(cid, at))
		elif c_argc == 1:
			ctx.events.connect("consumable_used", func(cid: String): on_consumable_used(cid))
		else:
			ctx.events.connect("consumable_used", func(): on_consumable_used("consumable"))
	if ctx.events.has_signal("environment_baited_kill"):
		ctx.events.connect("environment_baited_kill", _on_environment_baited_kill)
	ctx.events.harpoon_smashed.connect(_on_reel_chain)
	ctx.events.harpoon_smashed.connect(_on_mutation_smash)
	ctx.events.slammed.connect(_ground_fault)
	ctx.events.enemy_struck.connect(_dispatch_reaction_hit)
	_wire_throw()
	ctx.events.enemy_struck.connect(func(_enemy: Node3D, kind: String, _force: float):
		if _by_hand:
			_end_arrival()
			if not _is_bump(kind):
				_break_gates_quiet())
	ctx.events.line_state_changed.connect(_dispatch_reaction_line)
	ctx.events.slammed.connect(_on_slam_crack)
	ctx.events.dismounted.connect(_on_dismounted_sentry)
	ctx.events.tree_picked.connect(func(_c: String, _n: String, _d: int): _rebuild_patterns())
	ctx.player.heft_of = heft
	ctx.player.pressure_grant = _grant_pressure
	ctx.player.hulk_launch = _bowl_rammed
	ctx.player.mass_of = func() -> float: return ctx.run.mass
	_reset_ledger()
	ctx.events.demo_slammed.connect(_on_demo_slammed)
	ctx.events.arc_slammed.connect(func(at: Vector3): effects.ring(at, 12.0, ClassDef.SABLE_COLOR))
	ctx.events.skid_smashed.connect(func(at: Vector3, _hits: int):
		effects.ring(at, 4.0, ClassDef.RIVET_COLOR)
		weapon_driver.top_up_cylinder())
	ctx.events.blink_used.connect(_on_blink)
	ctx.events.line_state_changed.connect(_on_chain_state)
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.warden_engaged.connect(func(_stage: int): _end_arrival())
	ctx.events.threat_rose.connect(_on_threat_rose)
	ctx.events.escape_window.connect(func(_seconds: float): _escape_act())
	ctx.events.stage_content_cleared.connect(_on_stage_content_cleared)
	ctx.events.run_ended.connect(func(_won: bool):
		_clear_devices()
		_clear_cannon_paint()
		_clear_input_buffers()
		_reset_w47_h1_state()
		_reset_w47_h2_state()
		_reset_w52_state(true)
		weapon_driver.reset())
	ctx.events.flow_changed.connect(func(state_name: String):
		if state_name in ["summary", "title"]:
			_clear_cannon_paint()
			_clear_input_buffers()
			_reset_w47_h1_state()
			_reset_w47_h2_state()
			_reset_w52_state(true)
			weapon_driver.reset())
	ctx.events.run_started.connect(func(_class_id: String):
		churn.reset(true)
		boils.reset(true)
		curse_ball.new_run()
		_armour_known = {}
		discovered = {}
		discovery_log = []
		_proc_ready = {}
		_echo = {}
		_marks = {}
		_primed = {}
		assist_charge = 0.0
		assists = 0
		last_assist = {}
		_prow_until = {}
		_guards.clear()
		_clamped = {}
		_rakes = []
		_deferred_procs.clear()
		_clear_aftershocks()
		_heated = {}
		_escape = {}
		escape_lane = {}
		_free_cannon()
		_cannon_count = 0
		_reset_cards()
		_line_load = {}
		_cast_pending = {}
		_clear_input_buffers()
		_bite_pending = false
		_pike_count = 0
		_pike_last = -INF
		_clear_verb_items()
		_reset_w47_c2_state(true)
		_reset_grapple_muts_state(true)
		_reset_w47_h1_state()
		_reset_w47_h2_state()
		_cloud = {}
		_sentry = {}
		_pulse_left = 0.0
		_boss_add_ids = {}
		_mounted_boost_left = 0.0
		_overdrive = 0.0
		_spring_until = -1.0
		cloak_left = 0.0
		_clear_combat_buffs()
		weapon_driver.reset()
		_reset_ledger()
		_lod_last_count = -1
		_horde_mid_radius = 0.0
		_horde_mid_cache.clear()
		_enemy_group_dirty = true
		_enemy_group_count = -1
		_clear_lod_roster()
		_reaction_lean_target = null
		_sim_tick = 0
		_tick_counter_frame = -1
		_tick_strikes = 0
		_tick_kills = 0
		_rebuild_patterns())
	ctx.events.beacon_unsealed.connect(func(stage: int):
		_ledger["warden_slam_hits"][str(stage)] = _warden_slam_hits
		_warden_slam_hits = 0)
	if ctx.events.has_signal("boss_arena_entered"):
		ctx.events.boss_arena_entered.connect(_rebuild_enemy_hash)
	if ctx.events.has_signal("boss_phase_changed"):
		ctx.events.boss_phase_changed.connect(func(_phase: int, _name: String): _rebuild_enemy_hash())
	ctx.events.boss_defeated.connect(func():
		_record_retirement("boss")
		_rebuild_enemy_hash())
	ctx.events.dismounted.connect(func(v: Vector3):
		_mounted_boost_left = 0.0
		weapon_driver.interrupt(WeaponDriver.INTERRUPT_MOUNT)
		if v.length() > 0.1:
			_since_slingshot = 0.0
		_on_dismounted_kinetic_pylon(v))
	ctx.events.part_gained.connect(func(_part: String, _source: String): _rebuild_patterns())
	ctx.events.mounted.connect(func(_at: Vector3, _banked_speed: float):
		_mounted_boost_left = Weapons.CHARGE_MOUNT_BOOST_S
		weapon_driver.interrupt(WeaponDriver.INTERRUPT_MOUNT))
	ctx.events.mounted.connect(_on_mounted)
	ctx.events.ultimate_started.connect(func(_id: String, _path: String, _from: Vector3, _to: Vector3, _seconds: float):
		weapon_driver.interrupt(WeaponDriver.INTERRUPT_ULTIMATE)
		_clear_input_buffers()
		_clear_cannon_paint()
		var wg = ctx.player.abilities.gauge(AbilityState.WEAPON)
		if wg != null and wg.cancel():
			ctx.player.indicator.clear("weapon")
			ctx.player.indicator.clear("landing"))
	_rebuild_patterns()
	var env_preset := OS.get_environment("HORDE_LOD_PRESET")
	if LOD_PRESETS.has(env_preset):
		lod_preset = env_preset
	var env_outline := OS.get_environment("HORDE_OUTLINE_MODE")
	if env_outline == "next_pass":
		EnemyModelKit.single_pass_outline_enabled = false
	elif env_outline == "single":
		EnemyModelKit.single_pass_outline_enabled = true
	_declare_codex()


# They join the tree in setup(). Without it nobody else frees them.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for kit: Node in [patch, sable, rivet_turns, cannon_turns]:
			if is_instance_valid(kit) and kit.get_parent() == null:
				kit.free()


func _exit_tree() -> void:
	view_cover.clear()
	near_lens.clear()
	EnemyModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	AttackBudget.clear_spatial_query()
	AttackBudget.reset_tree(get_tree())
	_reaction_lean_target = null
	if ctx != null and is_instance_valid(ctx.root):
		ctx.root.remove_meta("combat_reaction_dispatch")
		ctx.root.remove_meta("horde_active")
		CrowdPace.forget(ctx.root)
	if is_inside_tree() and get_tree() != null and get_tree().root != null and get_tree().root.has_meta("horde_active"):
		get_tree().root.remove_meta("horde_active")
		CrowdPace.forget(get_tree().root)
	spatial_hash.clear()
	_enemy_group_dirty = true
	_enemy_group_count = -1
	_tick_counter_frame = -1
	_tick_strikes = 0
	_tick_kills = 0
	horde_pool.clear()
	for mark in _arc_mark_pool:
		if is_instance_valid(mark):
			mark.free()
	_arc_mark_pool.clear()


func _dispatch_reaction_hit(enemy: Node3D, hit: String, force: float) -> void:
	if is_instance_valid(enemy) and enemy.has_method("on_reaction_hit"):
		enemy.on_reaction_hit(hit, force)


func _dispatch_reaction_line(state: String, held: Node3D, at: Vector3, cause: String) -> void:
	if state.begins_with("chain_"):
		return
	if state in HAND_LINE and is_instance_valid(held) and held.has_method("note_hand"):
		held.note_hand()
	if is_instance_valid(_reaction_lean_target) and _reaction_lean_target != held and _reaction_lean_target.has_method("on_reaction_line"):
		_reaction_lean_target.on_reaction_line(state, held, at, cause)
	if is_instance_valid(held) and held.has_method("on_reaction_line"):
		held.on_reaction_line(state, held, at, cause)
	if state == "latched_body":
		_reaction_lean_target = held if is_instance_valid(held) else null
	elif state != "smash_committed":
		_reaction_lean_target = null


static func _reset() -> void:
	EnemyModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	AttackBudget.clear_spatial_query()


func _query_spatial_units(center: Vector3, radius: float, group: String) -> Variant:
	if group != "enemy" or spatial_hash.size() == 0:
		return null
	return spatial_hash.query_radius(center, radius, 0.0)


func cache_enemy_dressing(kind: String, enemy: Node3D) -> void:
	if horde_lod_enabled and enemy is EnemyBase and not enemy.is_shadow_caster_kind():
		horde_pool.cache_dressing(kind, enemy.crowd_model_root())


# Where this park keeps `kind` away from its landmark: `centre`, `radius` and who stands `instead`.
func clear_ground(kind: String) -> Dictionary:
	var radii: Dictionary = Roster.row(kind).get("clear_of_landmark", {})
	if radii.is_empty() or ctx.terrain == null:
		return {}
	var map = ctx.terrain.map()
	if map == null or not map.has_method("warden_spec") or not map.ok or not radii.has(map.title):
		return {}
	return {"centre": map.landmark, "radius": radii[map.title], "instead": Roster.row(kind)["stand_in"]}


# Whether a new machine of `kind` is one to move off a face: it drives or stands on the floor, and nothing else holds it.
# Flyers, burrowers (still under the ground), Wardens and their pieces, and whatever is perched keep their place.
func _sent_to_the_floor(kind: String, at: Vector3, perch: Vector3) -> bool:
	if ctx.flow == null or ctx.flow.in_arena or perch.is_finite() or kind in ["warden", "vault"] or Roster.is_boss_piece(kind):
		return false
	var row := Roster.row(kind)
	if String(row.get("move_class", "")) == "airborne" or String(row.get("chassis", "")) == "burrower":
		return false
	if not Footing.too_steep(ground.height, at.x, at.z):
		return false
	# A level deck or rock under it carries it.
	var down := _world_hit(at + Vector3.UP * 0.5, at + Vector3.DOWN * FOOTHOLD_M)
	return down.is_empty() or down.normal.y < FOOTHOLD_UP or down.position.y < ground.height(down.position.x, down.position.z) + 0.5


func _world_hit(from: Vector3, to: Vector3) -> Dictionary:
	var space := (ctx.root as Node3D).get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


# A place a machine sent for at `from` may be given instead: dry, not over a hole, no nearer the ball than the spawn rule
# allows, and with no gate or wall between.
func _may_stand(spot: Vector3, from: Vector3) -> bool:
	if ground.on_water(spot):
		return false
	var terrain = ctx.terrain
	if terrain.has_method("map") and ground.height(spot.x, spot.z) < terrain.map().sky_below():
		return false
	var ball: Vector3 = ctx.player.ball_position()
	var gap := Vector2(spot.x - ball.x, spot.z - ball.z).length()
	if gap < minf(Footing.MIN_GAP, Vector2(from.x - ball.x, from.z - ball.z).length()):
		return false
	var start := spot + Vector3.UP * 1.5
	var goal := Vector3(from.x, maxf(from.y, ground.height(from.x, from.z)) + 1.5, from.z)
	var way := (goal - start).normalized()
	for i in 8:
		var hit := _world_hit(start, goal)
		if hit.is_empty():
			return true
		# The face itself is in the way of its own foot; anything that stands over the ground is a wall or a gate.
		if hit.position.y > ground.height(hit.position.x, hit.position.z) + 0.75:
			return false
		start = hit.position + way * 0.2
		if (goal - start).dot(way) <= 0.0:
			return true
	return true


# What a body that comes later is made of is read now, while the ball rolls.
func read_ahead(kind: String) -> void:
	if Rogue.ROWS.has(kind):
		Rogue.read_ahead(kind)


func spawn_enemy(kind: String, at: Vector3, affix_id := "", perch := Vector3.INF, health_scale: float = 1.0, director_world := 0, rank := {}) -> Node3D:
	var clear := clear_ground(kind)
	if not clear.is_empty() and Vector2(at.x - clear["centre"].x, at.z - clear["centre"].z).length() < clear["radius"]:
		kind = clear["instead"]
	var enemy: Node3D
	var reused_from_pool := false
	var pooled := horde_pool.acquire_enemy(kind)
	if pooled != null:
		enemy = pooled
		reused_from_pool = true
	else:
		match kind:
			"lobber":
				enemy = Lobber.new()
			"miniboss":
				enemy = Miniboss.new()
			"warden":
				enemy = Warden.new()
			"vault":
				enemy = Vault.new()
			"chaser":
				enemy = Chaser.new()
			_ when Rogue.ROWS.has(kind):
				enemy = Rogue.make(kind)
			_ when fleet.makes(kind):
				enemy = fleet.make(kind)
			_:
				push_warning("spawn_enemy: unknown kind '%s', spawning a chaser" % kind)
				kind = "chaser"
				enemy = Chaser.new()
		if horde_pool.is_poolable_kind(kind) and "pooled_archetype" in enemy:
			enemy.set("pooled_archetype", true)
	if enemy is EnemyBase:
		(enemy as EnemyBase).shove_body = bowl_body
	if _sent_to_the_floor(kind, at, perch):
		at = Footing.settle(ground.height, at, _may_stand.bind(at))
	enemy.position = ctx.root.global_transform.affine_inverse() * at
	if enemy.get_parent() == null:
		ctx.root.add_child(enemy)
	if ctx.flow != null and ctx.flow.in_arena:
		_boss_add_ids[enemy.get_instance_id()] = true
	var want_sight: bool = Sight.REACH.has(kind) or fleet.makes(kind)
	var target
	if want_sight:
		if reused_from_pool and enemy is EnemyBase and (enemy as EnemyBase).target is Sight:
			var old_sight := (enemy as EnemyBase).target as Sight
			old_sight.player = ctx.player
			old_sight.combat = self
			old_sight.reach = Sight.REACH.get(kind, Sight.DEFAULT_REACH)
			target = old_sight
		else:
			target = Sight.new(ctx.player, self, enemy, kind)
	else:
		target = ctx.player
	var health := _threat()
	var enemy_spec: Dictionary = fleet.dress(kind, _spec_for(kind))
	if kind == "lobber" and ctx.flow.in_stage():
		enemy_spec["lead"] = ChallengeDials.by_stage_or("mobs.lobber_lead_by_stage", ctx.flow.stage(), Lobber.LEAD)
	if affix_id == EliteAffixes.PLATED:
		enemy_spec["armour"] = EliteAffixes.PLATED
	if kind == "dispatcher" and perch.is_finite():
		enemy_spec["perch"] = perch
	if kind not in ["warden", "vault"]:
		var director = _director()
		if director != null:
			health = director.hp_scale()
			enemy_spec["rest_scale"] = director.rest_scale()
		if director != null and director.run_tier() >= 1:
			enemy_spec["stage_threat"] = _threat()
			if kind == "plated_brute" and director.run_tier() >= RunTier.HARD and not EliteAffixes.row(affix_id).is_empty():
				enemy_spec.merge(RunTier.row(director.run_tier()).elite_stats, true)
				enemy_spec["affix"] = affix_id
				enemy_spec["affix_world"] = director.world
		var pressure := PackPressure.crew_row(int(ctx.run.stage))
		if ctx.flow.in_stage() and (pressure.lead > 0.0 or pressure.rest != 1.0 or pressure.flank > 0.0):
			if kind == "chaser" and pressure.flank > 0.0:
				_pressure_chasers += 1
				pressure["flanker"] = _pressure_chasers % 2 == 0
			enemy_spec["pressure"] = pressure
		if kind == "chaser" and ctx.flow.in_stage():
			enemy_spec["run_speed"] = Chaser.stage_speed(int(ctx.run.stage))
	# The pilot's peace holds the crews. The Warden whose fight asked for it goes on falling.
	var plays := Callable(ctx.flow, "in_play") if kind == "warden" else blows_live
	enemy.setup(target, ground, ctx.root, plays, health * health_scale, enemy_spec)
	if not rank.is_empty() and enemy is EnemyBase:
		(enemy as EnemyBase).take_rank(rank)
		at = enemy.global_position
	cache_enemy_dressing(kind, enemy)
	if "threat_level" in enemy:
		enemy.threat_level = _threat()
	if "landed_attack" in enemy:
		enemy.hit_player.connect(func(_amount: float, _shove: Vector3): _hit_attack = String(enemy.landed_attack))
	if "big_scale" in enemy:
		enemy.hit_player.connect(func(_amount: float, _shove: Vector3):
			_hit_big = enemy.big_scale
			_hit_body = enemy
			_hit_from = enemy.global_position if enemy.big_scale > 0.0 else Vector3.INF)
	enemy.hit_player.connect(_on_player_hit.bind(kind))
	if enemy.has_signal("counter_hit"):
		enemy.counter_hit.connect(_on_player_hit.bind("warden_counter"))
	enemy.died.connect(func(where: Vector3, scrap: int):
		_sync_tick_counters()
		_tick_kills += 1
		var eb := enemy as EnemyBase
		var source: String = eb.last_damage_source if eb != null else (String(enemy.get("last_damage_source")) if "last_damage_source" in enemy else "")
		if enemy.has_meta(HazardHits.STRUCK):
			source = "hazard"
		if source != "fuse":
			ctx.run.kill_tags = _kill_tags(enemy, affix_id)
			ctx.run.record_kill(kind, where, scrap, source)
			if source != "hazard" and ctx.flow != null and ctx.flow.in_stage() and consumables.live_drop_count() < 8:
				consumables.try_drop_for_counter_kill(kind, where)
		var id := enemy.get_instance_id()
		if enemy is EnemyBase:
			enemy.track_movement(null)
		spatial_hash.remove(enemy)
		if not enemy.is_in_group("enemy") and _enemy_group_count > 0:
			_enemy_group_count -= 1
		else:
			_enemy_group_dirty = true
		consumables.erase_frozen(id)
		if not _primed.is_empty(): _primed.erase(id)
		if not _prow_until.is_empty(): _prow_until.erase(id)
		_record_retirement(_class_for_id(id, kind))
		if not _clamped.is_empty(): _clamped.erase(id)
		if not _heated.is_empty(): _heated.erase(id)
		if not _exposed.is_empty():
			pass_mark_on(enemy, where)
			_drop_exposed(id)
			_drop_exposed(_arc_key(id))
		if not _boss_add_ids.is_empty(): _boss_add_ids.erase(id)
		if not _pendulum_zapped.is_empty(): _pendulum_zapped.erase(id)
		if not _pulled_recent.is_empty(): _pulled_recent.erase(id)
		_hot_wire.forget(id)
		if ally_husks != null and ghost_shift_unlocked():
			ally_husks.record_wreck(enemy)
		if eb != null and eb.leads_pack and not eb.ringed_out and source != "fuse":
			var world = ctx.root.get_node_or_null("World")
			if world != null and world.has_method("leader_fell"):
				world.leader_fell(eb, kind, eb.wreck_direction(), _threat()))
	if enemy.has_signal("fired"):
		enemy.fired.connect(_on_lobber_fired.bind(enemy))
	if not reused_from_pool:
		SpecialCues.attach(enemy)
		if enemy is EnemyBase:
			(enemy as EnemyBase).cache_lod_nodes()
	spatial_hash.insert(enemy)
	if enemy is EnemyBase:
		enemy.track_movement(spatial_hash)
	if enemy.is_in_group("enemy") and _enemy_group_count >= 0:
		_enemy_group_count += 1
	else:
		_enemy_group_dirty = true
	if ctx != null and ctx.player != null and at.distance_squared_to(ctx.player.ball_position()) <= 2304.0:
		_horde_mid_dirty = true
	if reused_from_pool and enemy is EnemyBase:
		var old_eb := enemy as EnemyBase
		_lod_candidates.erase(old_eb)
		_lod_mid_list.erase(old_eb)
		_horde_soa.remove_node(old_eb)
	if horde_lod_enabled and enemy is EnemyBase and spatial_hash.size() > HORDE_NEAR_CAP + HORDE_MID_CAP:
		var eb := enemy as EnemyBase
		if not eb.is_shadow_caster_kind() and horde_pool.has_dressing(eb.kind) and ctx != null and ctx.player != null:
			var preset: Dictionary = LOD_PRESETS.get(lod_preset, LOD_PRESETS[DEFAULT_LOD_PRESET])
			var near_p := float(preset["near_promote"])
			var far_p := float(preset["far_promote"])
			var dist_sq := at.distance_squared_to(ctx.player.ball_position())
			var flow_ref = ctx.get("flow")
			var flow_cb := blows_live if flow_ref != null else Callable()
			if dist_sq >= far_p * far_p:
				eb.set_lod_horde_context(HORDE_NEAR_CAP + HORDE_MID_CAP, true)
				eb.set_lod_tier(EnemyBase.LodTier.FAR)
				_lod_candidates.append(eb)
				_horde_soa.register_spawned(eb, ctx.player, flow_cb, cloak_left <= 0.0)
			elif dist_sq > 196.0:
				eb.set_lod_horde_context(HORDE_NEAR_CAP, true)
				eb.set_lod_tier(EnemyBase.LodTier.MID)
				if dist_sq <= near_p * near_p:
					eb.set_proxy_rendered(false)
				if not _lod_mid_list.has(eb):
					_lod_mid_list.append(eb)
				_lod_candidates.append(eb)
				_horde_soa.register_spawned(eb, ctx.player, flow_cb, cloak_left <= 0.0)
	if enemy is CollisionObject3D and (reused_from_pool or not enemy.global_position.is_equal_approx(at)):
		_reenter_space(enemy)
	# Only the director promotes ordinary arrivals. Direct spawns retain their tier rules.
	if director_world > 0 and affix_id != "" and not enemy.has_meta("elite_affix"):
		EliteAffixes.apply_to_enemy(enemy, affix_id, director_world)
	ctx.events.enemy_spawned.emit(enemy, kind)
	fleet.on_spawned(enemy, kind)
	return enemy


func muster(rank: Dictionary, at: Vector3, affix_id := "", perch := Vector3.INF, health_scale := 1.0, director_world := 0) -> Node3D:
	return spawn_enemy(String(rank["kind"]), at, affix_id, perch, health_scale, director_world, rank)


static func _reenter_space(body: CollisionObject3D) -> void:
	var rid := body.get_rid()
	var space := PhysicsServer3D.body_get_space(rid)
	PhysicsServer3D.body_set_space(rid, RID())
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, body.global_transform)
	PhysicsServer3D.body_set_space(rid, space)


# Whether the player had a hand in this machine's fall: in the last four seconds the ball, the line, a shot they
# fired, their special or something they set off touched it.
func had_hand_in(enemy: Node3D) -> bool:
	var eb := enemy as EnemyBase
	if eb == null:
		return true
	var kit = ctx.player.kit
	if kit != null and kit.hooked and kit.anchor_body == eb:
		return true
	return eb.had_hand() or eb.last_damage_source in BALL_FALLS


func _kill_tags(enemy: Node3D, affix_id: String) -> Dictionary:
	var jackpot := false
	if enemy.has_meta(REEL_MARK):
		jackpot = _clock - float(enemy.get_meta(REEL_MARK)) <= REEL_KILL_WINDOW
	var tags := {"elite": bool(enemy.get_meta("elite_pack", false)) or affix_id != "",
		"jackpot": jackpot, "yard": bool(enemy.get_meta("yard_crew", false)), "hand": had_hand_in(enemy),
		"id": enemy.get_instance_id()}
	var look := ImpactLook.current(enemy)
	if look.has("wreck"):
		tags["wreck"] = look.wreck
		tags["contact"] = look.at
	return tags


func build_read() -> Dictionary:
	return fleet.build_read()


func strike(enemy: Node3D, kind: String, force: float, part := "", source := "", impact := "", chip := CHIP,
		contact := Vector3.INF, element := "") -> void:
	if not is_instance_valid(enemy):
		return
	var eb := enemy as EnemyBase
	if eb != null:
		if eb.is_dead():
			return
	elif not enemy.has_method("take_damage") or (enemy.has_method("is_dead") and enemy.is_dead()):
		return
	var is_contact_kind: bool = kind == "slam" or kind == "ram" or kind == "stomp"
	if ultimate != null and is_contact_kind and ultimate.active() and enemy.has_method("_apply_posture") \
			and enemy.has_method("staggered") and not enemy.staggered():
		ultimate.warden_posture(enemy, resolve(enemy, kind, force, part, 0.0,
			panel_punch(kind, _classify_source(kind, source if source != "" else _forced_source)), chip))
		return
	var dunk := 0.0
	var reel := false
	if is_contact_kind:
		var player_node = ctx.player if ctx != null else null
		var has_kit: bool = player_node != null and player_node.get("kit") != null
		dunk = _dunk_bonus(enemy, kind)
		reel = has_kit and is_reel_impact(kind, player_node.smash_landing == enemy)
		if has_kit and (dunk > 0.0 or reel):
			enemy.set_meta(REEL_MARK, _clock)
	_sync_tick_counters()
	_tick_strikes += 1
	var outer := _by_hand
	var live_jumps := _spend_live_mark(_marked_near(enemy)) if is_contact_kind and source == "" else 0
	var struck_at := enemy.global_position
	_by_hand = outer or not (source in BY_ITSELF or _classify_source(kind, source if source != "" else _forced_source) in BY_ITSELF)
	if _by_hand and eb != null:
		eb.note_hand()
	var hit := door.pass_hit({"enemy": enemy, "kind": kind, "force": force, "part": part, "source": source,
		"impact": impact, "dunk": dunk, "chip": chip, "contact": contact, "element": element})
	if eb != null and is_instance_valid(eb) and eb.is_dead() and not kind in ["ram", "pin"]:
		_take_wreck(eb)
	if _by_hand:
		_strike_back(enemy, kind, String(hit["cls"]), force)
		var result: Dictionary = hit["result"]
		if bool(result["full"]) and kind in CONTACT_KINDS and _good_blow(kind, String(hit["cls"]), force):
			_give_time_back(struck_at)
	_by_hand = outer
	if live_jumps > 0:
		_ram_the_live_mark(enemy, struck_at, _dealt_of(hit), live_jumps)
	_judged = hit["result"]
	if reel:
		_note_reel(enemy, float(hit.get("result", {}).get("dealt", 0.0)))


# A slam, or a ram at full roll.
func _good_blow(kind: String, cls: String, force: float) -> bool:
	var tuning: Tuning = ctx.tuning
	return cls == "drop_or_slam" or kind in CONTACT_KINDS and cls == "ram_or_contact" \
		and SpeedTier.of(force, tuning.tier_cruise()) >= SpeedTier.FAST


func _on_near_miss(_kind: String, at: Vector3) -> void:
	_give_time_back(at)


# What keeps the ball in the fight brings its next move closer. One blow pays once, however many machines it strikes.
func _give_time_back(at: Vector3) -> void:
	var tick := Engine.get_physics_frames()
	if tick == _time_given_at:
		return
	var player: PlayerBall = ctx.player
	var abilities: AbilityState = player.abilities
	if abilities.give_back() > 0.0:
		_time_given_at = tick
		_discover("time_back", at)


# A ram at full roll, a slam or a timed or fully charged shot wins the last blow back. Plain fire does not: only what
# lands within TIMED_SHOT_S of such a shot.
func _strike_back(enemy: Node3D, kind: String, cls: String, force: float) -> void:
	var run: RunState = ctx.run
	if run.wound() <= 0.0 or not is_instance_valid(enemy):
		return
	var shot := cls == "weapon"
	if shot and _timed_until < _clock or not shot and not _good_blow(kind, cls, force):
		return
	var heavy := bool(enemy.get_meta("elite_pack", false)) or enemy.has_method("is_big_body") and bool(enemy.call("is_big_body"))
	if run.strike_back(enemy, heavy) <= 0.0:
		return
	_discover("strike_back", enemy.global_position)
	if shot:
		_timed_until = -1.0


func _door_armour(hit: Dictionary) -> void:
	hit["cls"] = _classify_source(hit["kind"], hit["source"] if hit["source"] != "" else _forced_source)
	hit["bonus"] = panel_punch(hit["kind"], hit["cls"])
	var chip: float = float(hit.get("chip", CHIP))
	hit["result"] = resolve(hit["enemy"], hit["kind"], hit["force"], hit["part"], hit["dunk"], hit["bonus"], chip)
	if hit["dunk"] > 0.0 and bool(hit["result"].get("guarded", false)):
		hit["dunk"] = 0.0
		hit["result"] = resolve(hit["enemy"], hit["kind"], hit["force"], hit["part"], 0.0, hit["bonus"], chip)


var _override_run_cached = null
var _override_run_has := false


func _door_caps(hit: Dictionary) -> void:
	var enemy: Node3D = hit["enemy"]
	var result: Dictionary = hit["result"]
	result["base_dealt"] = float(result["dealt"])
	result["dealt"] = float(result["dealt"]) * _strike_mult(enemy, hit["kind"], hit["cls"])
	if ctx != null and ctx.run != null:
		if not is_same(ctx.run, _override_run_cached):
			_override_run_cached = ctx.run
			_override_run_has = ctx.run.has_method("override_on")
		if _override_run_has and ctx.run.override_on("impact_force_2x"):
			result["dealt"] = float(result["dealt"]) * 2.0
	_read_armour(enemy, hit, result)
	var eb := enemy as EnemyBase
	if eb != null:
		if eb.absorbs_hit(result):
			result["absorbed"] = true
		# A hit that changes nothing is announced like one that glances off.
		if eb.hit_is_futile(result):
			result["futile"] = true
			result["full"] = false
	elif enemy.has_method("absorbs_hit") and enemy.absorbs_hit(result):
		result["absorbed"] = true
	if hit["dunk"] > 0.0:
		if bool(result.get("absorbed", false)) and enemy.absorbs_hit(
				resolve(enemy, hit["kind"], hit["force"], hit["part"], 0.0, hit["bonus"])):
			hit["dunk"] = 0.0
		else:
			ctx.player.dunk.spend(enemy)
			result["dunk"] = hit["dunk"]
	if not _exposed.is_empty() and hit["kind"] in CONTACT_KINDS and _exposed.has(enemy.get_instance_id()) \
			and float(_exposed[enemy.get_instance_id()]["until"]) <= _clock:
		_drop_exposed(enemy.get_instance_id())
	if hit["kind"] == ARC_MARK_KIND:
		_arc_mark(enemy)


func _dunk_bonus(enemy: Node3D, kind: String) -> float:
	if ctx == null or ctx.player == null or not ctx.player.get("dunk"):
		return 0.0
	var smash: bool = ctx.player.smash_landing == enemy
	var kit = ctx.player.kit
	var reeled: bool = (kind == "stomp" or kind == "ram" or kind == "slam") and kit.reel_body == enemy and kit.reel_left > 0.0
	if not reeled and (not is_reel_impact(kind, smash) or not (smash or kit.anchor_body == enemy)):
		return 0.0
	return ctx.player.dunk.peek()


func is_reel_impact(kind: String, smash: bool) -> bool:
	var kit = ctx.player.kit
	return Dunk.is_reel_impact(kind, smash, kit.hooked, kit.winching)


func _read_armour(enemy: Node3D, hit: Dictionary, result: Dictionary) -> void:
	var eb := enemy as EnemyBase
	var armour: String
	if eb != null:
		armour = eb.armour_class()
		if armour == "":
			armour = String(DamageFamilies.ARMOUR_OF.get(eb.kind, ""))
	else:
		armour = DamageFamilies.armour_of(enemy)
	var read := DamageFamilies.verdict(armour, hit["kind"], hit["cls"]) if bool(result.get("full", false)) else ""
	if read != "" or armour != "" or enemy.has_meta("armour_read"):
		enemy.set_meta("armour_read", read)
	if read == "":
		return
	result["dealt"] = float(result["dealt"]) * DamageFamilies.mult(armour, hit["kind"], hit["cls"])
	result["read"] = read
	if _armour_known.has(armour):
		return
	_armour_known[armour] = true
	match armour:
		"plated":
			_discover("armour_plated", enemy.global_position)
		"wet":
			_discover("armour_wet", enemy.global_position)


func _door_crit(hit: Dictionary) -> void:
	hit["spent"] = _primer_hit(hit["enemy"], hit["kind"], hit["cls"])


func _door_announce(hit: Dictionary) -> void:
	var enemy: Node3D = hit["enemy"]
	var kind: String = hit["kind"]
	var force: float = hit["force"]
	var result: Dictionary = hit["result"]
	hit["at"] = enemy.global_position
	hit["id"] = enemy.get_instance_id()
	_detect_before(enemy, kind, result)
	var outer := _pending
	_pending = {"id": enemy.get_instance_id(), "kind": kind, "force": force, "part": result["part"], "dunk": hit["dunk"],
		"bonus": hit["bonus"], "result": result, "source": hit["cls"]}
	hit["hp_before"] = _hp_of(enemy)
	var outer_impact := last_impact
	last_impact = {"key": hit["impact"], "enemy": enemy.get_instance_id()} if hit["impact"] != "" else {}
	if enemy is EnemyBase:
		var look := ImpactLook.strike(enemy, hit, ctx.player, plating_of(enemy), heated(enemy))
		hit["previous_look"] = enemy.exchange_impact(look)
	ctx.events.enemy_struck.emit(enemy, kind, force)
	last_impact = outer_impact
	if not result["full"]:
		deflections += 1
		ctx.events.strike_deflected.emit(enemy, kind, result["punch"], result["plating"])
	_pending = outer


func _door_plates(hit: Dictionary) -> void:
	var enemy: Node3D = hit["enemy"]
	var result: Dictionary = hit["result"]
	var eb := enemy as EnemyBase
	if eb != null:
		eb.on_struck(hit["kind"], result["part"], result)
	elif enemy.has_method("on_struck"):
		enemy.on_struck(hit["kind"], result["part"], result)
	var hk: String = hit["kind"]
	if (hk == "stomp" or hk == "slam") and float(result["dealt"]) > 0.0 and _target_class(enemy) == "Warden":
		_warden_slam_hits += 1


func _door_health(hit: Dictionary) -> void:
	hit["removed"] = DamageDoor.health(hit["enemy"], hit["result"]["dealt"], hit["hp_before"])
	# The ball lights a machine up at the contact, and so does every blow that reaches its health.
	var told: Dictionary = hit["result"]
	if told.get("futile", false) and hit["enemy"] is EnemyBase:
		var struck: EnemyBase = hit["enemy"]
		struck.put_out()
	if hit.has("previous_look") and is_instance_valid(hit.enemy):
		hit.enemy.exchange_impact(hit.previous_look)


func _door_execute(hit: Dictionary) -> void:
	hit["killed"] = DamageDoor.dead(hit["enemy"])


func _door_events(hit: Dictionary) -> void:
	var enemy: Node3D = hit["enemy"]
	var result: Dictionary = hit["result"]
	if result.get("shred", true):
		_add_shred(enemy, result["punch"])
	_detect_after(enemy, hit["kind"], result)
	var src: String = hit["source"] if hit["source"] != "" else _forced_source
	_record_delivered(enemy, hit["kind"], hit["removed"], result["dealt"], src)
	_consume_grapple_mut_strike(hit)
	if float(result.get("dunk", 0.0)) > 0.0:
		_on_dunk_cashed_in(enemy, hit["at"], float(result["dunk"]))
	if hit["kind"] in CONTACT_KINDS and src != "item_proc" and src != "persistent_actor":
		_on_contact_slag_vent(enemy, hit["at"], hit["kind"], float(result.get("dealt", 0.0)))


func _hook_primer_mesh(hit: Dictionary) -> void:
	if String(hit.get("spent", "")) != "primer_mesh":
		return
	var enemy = hit.get("enemy", null)
	if not hit.has("at") and not is_instance_valid(enemy):
		return
	var at: Vector3 = hit["at"] if hit.has("at") else (enemy as Node3D).global_position
	var id: int = int(hit["id"]) if hit.has("id") else (enemy.get_instance_id() if is_instance_valid(enemy) else 0)
	var result: Dictionary = hit.get("result", {})
	_primer_mesh(at, id, float(result.get("dealt", 0.0)))


func _hook_companion_ram(hit: Dictionary) -> void:
	if ctx == null or ctx.run == null or ctx.run.companion.is_empty():
		return
	var kind: String = String(hit.get("kind", ""))
	if kind == "":
		return
	var enemy: Node3D = hit.get("enemy", null) as Node3D
	var result: Dictionary = hit.get("result", {})
	_companion_ram(enemy, kind, result)


func _hook_companion_assist(hit: Dictionary) -> void:
	if ctx == null or ctx.run == null or ctx.run.companion.is_empty():
		return
	var result: Dictionary = hit.get("result", {})
	var dealt := float(result.get("dealt", 0.0))
	if dealt <= 0.0:
		return
	var enemy = hit.get("enemy", null)
	if is_instance_valid(enemy) and _fights_posture(enemy):
		return
	var kind: String = String(hit.get("kind", ""))
	if kind == "":
		return
	if kind == Companion.ASSIST_TRIGGER and assist_ready():
		var at: Vector3 = hit["at"] if hit.has("at") else ((enemy as Node3D).global_position if is_instance_valid(enemy) else ctx.player.ball_position())
		_call_assist(at, dealt)
		return
	_charge_assist(kind)


func _charge_assist(kind: String) -> void:
	if ctx.run.companion.is_empty():
		return
	var was := assist_ready()
	assist_charge = Companion.assist_charge(assist_charge, kind)
	if assist_ready() and not was:
		companion_assist_full.emit()


func assist_ready() -> bool:
	return assist_charge >= Companion.ASSIST_FULL


func assist_fill() -> float:
	return clampf(assist_charge / Companion.ASSIST_FULL, 0.0, 1.0)


func _call_assist(at: Vector3, dealt: float) -> void:
	var sockets: Array = ctx.run.companion.get("sockets", [])
	var row := Companion.assist_of(sockets)
	var heft: int = ctx.run.heft_class() if ctx.run.has_method("heft_class") else 1
	var power := Companion.assist_power(heft)
	var radius: float = power["radius"]
	var ball: Vector3 = ctx.player.ball_position()
	var travel: Vector3 = ctx.player.planar_velocity()
	travel.y = 0.0
	var dir := travel.normalized() if travel.length_squared() > 0.01 else (at - ball).normalized()
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	var damage := maxf(dealt, Companion.ASSIST_DAMAGE_FLOOR)
	assist_charge = 0.0
	assists += 1
	var struck := _assist_targets(row["shape"], at, ball, dir, radius)
	for enemy in struck:
		_trail_deal(enemy, damage, "companion_assist", "item_proc")
		if DamageDoor.dead(enemy):
			continue
		if row["prime"]:
			_primed[enemy.get_instance_id()] = _clock + Companion.PRIMER_SECONDS
		if row["shove"] and enemy.has_method("knock"):
			var flat: Vector3 = enemy.global_position - (ball if row["shape"] == "lane" else at)
			flat.y = 0.0
			var away := flat.normalized() if flat.length_squared() > 0.0001 else dir
			var weight = enemy.get("weight")
			enemy.knock(away + Vector3.UP * 0.35, Companion.ASSIST_KNOCK * float(power["knock"]) * (float(weight) if weight != null else 1.0))
	if row["slick"] and (escape_lane.is_empty() or _clock >= float(escape_lane["until"])):
		escape_lane = {"from": ball, "dir": dir, "length": radius * 2.0, "half_width": Companion.ESCAPE_LANE_HALF_WIDTH,
			"friction": Companion.ESCAPE_LANE_FRICTION, "hold": maxf(travel.dot(dir), Companion.ESCAPE_LANE_FLOOR),
			"until": _clock + Companion.ASSIST_SLICK_SECONDS}
	if row["shape"] == "lane":
		effects.arc(ball, ball + dir * radius * 2.0, Palette.VERDIGRIS)
	else:
		effects.ring(at, radius, Palette.VERDIGRIS)
	last_assist = {"id": row["id"], "name": row["name"], "cue": row["cue"], "at": at,
		"radius": radius, "knock": power["knock"], "area": power["area"], "layers": power["layers"],
		"hits": struck.size(), "mark": int(Companion.mark_of(heft)["mark"])}
	companion_assisted.emit(last_assist)
	if _synergy_live("pack_relay"):
		trigger_pack_relay(at, "spil9")


func _assist_targets(shape: String, at: Vector3, ball: Vector3, dir: Vector3, radius: float) -> Array:
	var found := []
	var nearest: Node3D = null
	var best := INF
	var candidates: Array
	if spatial_hash.size() > 0:
		candidates = spatial_hash.query_radius(ball + dir * radius, radius * 1.5, 2.5) if shape == "lane" else spatial_hash.query_radius(at, radius * 2.5, 2.5)
	else:
		candidates = _enemies_pool()
	for enemy in candidates:
		if DamageDoor.dead(enemy) or _fights_posture(enemy):
			continue
		var flat: Vector3 = enemy.global_position - at
		flat.y = 0.0
		match shape:
			"single":
				if flat.length() <= radius and flat.length() < best:
					best = flat.length()
					nearest = enemy
			"ring":
				if flat.length() <= radius:
					found.append(enemy)
			"lane":
				var rel: Vector3 = enemy.global_position - ball
				rel.y = 0.0
				var along := rel.dot(dir)
				if along >= 0.0 and along <= radius * 2.0 and (rel - dir * along).length() <= radius * Companion.ASSIST_LANE_HALF_WIDTH:
					found.append(enemy)
	if nearest != null:
		found.append(nearest)
	return found


func _primer_hit(enemy: Node3D, kind: String, cls: String, _result := {}) -> String:
	var row := _primer_driver(enemy, kind, cls)
	var id := enemy.get_instance_id()
	match String(row.get("act", "")):
		"prime":
			var live: bool = float(_primed.get(id, -1.0)) > _clock
			_primed[id] = _clock + Companion.PRIMER_SECONDS
			if not live:
				effects.spark(enemy.global_position + Vector3.UP * 0.5, Palette.VERDIGRIS)
		"consume":
			_primed.erase(id)
			effects.arc(ctx.player.ball_position() + Vector3.UP * 0.5, enemy.global_position + Vector3.UP * 0.5, Palette.VERDIGRIS)
			return Companion.seated(ctx.run.companion, Companion.CONDUCTIVE_PRIMER)
	return ""


func _primer_driver(enemy: Node3D, kind: String, cls: String) -> Dictionary:
	if ctx == null or ctx.run == null or ctx.run.companion.is_empty():
		return {}
	var piece := Companion.seated(ctx.run.companion, Companion.CONDUCTIVE_PRIMER)
	if piece == "" or _fights_posture(enemy):
		return {}
	var on := "weapon" if cls == "weapon" else ("contact" if kind in CONTACT_KINDS else ("special" if cls == "special" else "other"))
	return Companion.pick({"piece": piece, "on": on,
		"primed": float(_primed.get(enemy.get_instance_id(), -1.0)) > _clock}, drivers)


func _primer_consumes(enemy: Node3D, kind: String, cls: String) -> String:
	if _primer_driver(enemy, kind, cls).get("act", "") != "consume":
		return ""
	return Companion.seated(ctx.run.companion, Companion.CONDUCTIVE_PRIMER)


func _strike_mult(enemy: Node3D, kind: String, cls: String) -> float:
	var mult := 1.0
	if not _exposed.is_empty():
		var id := enemy.get_instance_id()
		if kind in CONTACT_KINDS:
			var exp_row = _exposed.get(id)
			if exp_row != null and float((exp_row as Dictionary).get("until", -INF)) > _clock:
				mult *= MindAttacks.BRACE_MULT
		if _arc_marked(enemy):
			mult *= 1.0 + ARC_MARK_FRACTION
	if _memo_exposed(enemy):
		mult *= float(Consumables.row_of(Consumables.FOREMAN_MEMO).get("weak_mult", 1.5))
	if _primer_consumes(enemy, kind, cls) == "primer_coil":
		mult *= Companion.PRIMER_COIL_MULT
	if live_bus_charged() and cls != "debris" and kind != "live_bus":
		mult *= float(Parts.GRAPPLE_MUTATIONS["live_bus"]["bonus_mult"])
	if _tether_slam_matches(enemy, kind):
		mult *= float(Parts.GRAPPLE_MUTATIONS["tether_slam"]["crush_mult"])
	if orbitals != null:
		mult *= orbitals.strike_mult(enemy, kind, cls)
	if cls != "item_proc" and kind != SYNERGY and ctx != null and ctx.player != null:
		var redline = ctx.player.get("redline")
		if redline != null and redline.has_method("is_hot") and redline.is_hot() and _synergy_live("slag_vent") and _is_slagged_or_chilled(enemy):
			mult *= float(redline.spend_bonus_mult()) * (1.20 if _evolution_live("furnace_core") else 1.0)
	return mult


func _primer_mesh(at: Vector3, struck_id: int, dealt: float) -> void:
	var found := []
	var candidates := spatial_hash.query_radius(at, Companion.PRIMER_MESH_RANGE, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if enemy.get_instance_id() == struck_id or enemy.is_dead() or _fights_posture(enemy):
			continue
		var distance: float = enemy.global_position.distance_to(at)
		if distance <= Companion.PRIMER_MESH_RANGE:
			found.append([distance, enemy])
	found.sort_custom(func(a, b): return a[0] < b[0])
	for i in mini(Companion.PRIMER_MESH_TARGETS, found.size()):
		var n: Node3D = found[i][1]
		effects.arc(at + Vector3.UP * 0.5, n.global_position + Vector3.UP * 0.5, Palette.VERDIGRIS)
		if n.has_method("flash"):
			n.flash()
		_trail_deal(n, dealt * Companion.PRIMER_MESH_SHARE, "primer_mesh", "item_proc")


# The weight the ball has at least once the Warden of this park is beaten.
func weight_after_warden(stage: int) -> float:
	return MonsterHeft.after_warden(stage)


func _fights_posture(enemy: Node3D) -> bool:
	return enemy.has_method("fight") and enemy.call("fight") == "posture"


func primed(enemy: Node3D) -> bool:
	return is_instance_valid(enemy) and float(_primed.get(enemy.get_instance_id(), -1.0)) > _clock


func primer_expired(enemy_id: int) -> bool:
	return _primed.has(enemy_id) and float(_primed[enemy_id]) <= _clock


func _companion_ram(enemy: Node3D, kind: String, result: Dictionary) -> void:
	var piece := Companion.seated(ctx.run.companion, Companion.RAM_BRACE)
	if piece == "":
		return
	var valid := is_instance_valid(enemy)
	var free: bool = valid and not enemy.has_method("staggered") and not (enemy.has_method("is_dead") and enemy.is_dead())
	var row := Companion.pick({"piece": piece, "on": kind, "foe_free": free,
		"prow_ready": valid and _clock >= float(_prow_until.get(enemy.get_instance_id(), -1.0)),
		"dealt": float(result.get("dealt", 0.0)) > 0.0}, drivers)
	match String(row.get("act", "")):
		"shove":
			if not valid:
				return
			_prow_until[enemy.get_instance_id()] = _clock + PROW_STAGGER
			var flat: Vector3 = enemy.global_position - ctx.player.ball_position()
			flat.y = 0.0
			var flat_dir: Vector3 = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
			var weight = enemy.get("weight")
			if enemy.has_method("knock"):
				enemy.knock(flat_dir + Vector3.UP * 0.35, PROW_SHOVE * (float(weight) if weight != null else 1.0))
			effects.ring(enemy.global_position, 2.5, Palette.VERDIGRIS)
		"arm":
			_spring_until = _clock + SPRING_WINDOW
			_post_buff("spring", {"icon": "spring", "tone": Palette.AMBER, "kind": BuffLedger.KIND_TIMER,
				"duration_s": SPRING_WINDOW, "left_s": SPRING_WINDOW})
			effects.spark(ctx.player.ball_position(), Palette.VERDIGRIS)


func _escape_act() -> void:
	var piece := Companion.seated(ctx.run.companion, Companion.ESCAPE_CORRIDOR)
	var esc := Companion.escape_of(piece)
	var row := Companion.pick({"piece": piece, "on": "escape_window", "alive": ctx.run.alive()}, drivers)
	if esc.is_empty() or row.is_empty():
		return
	var style := String(row["act"])
	_escape = {"piece": piece, "style": style, "until": _clock + float(esc["seconds"])}
	var ball: Vector3 = ctx.player.ball_position()
	var v: Vector3 = ctx.player.planar_velocity()
	var speed := v.length()
	var away := Vector3.ZERO
	if not last_player_hit.is_empty() and int(last_player_hit.get("frame", -1)) == Engine.get_physics_frames():
		away = ball - Vector3(last_player_hit["from"])
		away.y = 0.0
	if speed >= DamageRule.KEEP_SPEED or away.length_squared() < 0.0001:
		away = v
	away = away.normalized() if away.length_squared() > 0.0001 else Vector3.FORWARD
	if style == "shove":
		var after := v + away * maxf(Companion.ESCAPE_SHOVE_FLOOR, speed * Companion.ESCAPE_SHOVE_SHARE)
		var cap := maxf(speed * Companion.ESCAPE_SHOVE_CAP, Companion.ESCAPE_SHOVE_FLOOR)
		if after.length() > cap:
			after = after.normalized() * cap
		if after.length() < speed:
			after = after.normalized() * speed
		ctx.player.add_external_accel((after - v) / get_physics_process_delta_time())
		effects.ring(ball, 2.0, Palette.VERDIGRIS)
	else:
		var dir := v.normalized() if speed > 1.0 else away
		escape_lane = {"from": ball, "dir": dir, "length": Companion.ESCAPE_LANE_LENGTH,
			"half_width": Companion.ESCAPE_LANE_HALF_WIDTH, "friction": Companion.ESCAPE_LANE_FRICTION,
			"hold": maxf(v.dot(dir), Companion.ESCAPE_LANE_FLOOR), "until": _escape["until"]}
		effects.arc(ball, ball + dir * Companion.ESCAPE_LANE_LENGTH, Palette.VERDIGRIS)
	escape_acted.emit(piece, style)


func _step_escape_lane() -> void:
	if escape_lane.is_empty():
		return
	if _clock >= float(escape_lane["until"]):
		escape_lane = {}
		return
	# What the lane gave last tick. The ball shows a push only on the second tick after it.
	var given: Vector3 = escape_lane.get("given", Vector3.ZERO)
	escape_lane["given"] = Vector3.ZERO
	var dir: Vector3 = escape_lane["dir"]
	var rel: Vector3 = ctx.player.ball_position() - Vector3(escape_lane["from"])
	rel.y = 0.0
	var along := rel.dot(dir)
	if along < -0.5 or along > float(escape_lane["length"]) or (rel - dir * along).length() > float(escape_lane["half_width"]):
		return
	# The player who brakes, or holds the way back, wants out of the lane's push.
	if ctx.player.intent.brake_held or ctx.player.held_heading().dot(dir) < -AGAINST_LANE:
		return
	var going: Vector3 = ctx.player.planar_velocity() + given
	var short := float(escape_lane["hold"]) - going.length()
	if short > 0.0:
		# A ball on its way back out of the lane is not braked.
		var push := DamageRule.never_brake(dir * short * (1.0 - float(escape_lane["friction"])), going)
		escape_lane["given"] = push
		ctx.player.add_external_accel(push / get_physics_process_delta_time())


func escape_phase() -> String:
	if Companion.seated(ctx.run.companion, Companion.ESCAPE_CORRIDOR) == "":
		return "none"
	if not _escape.is_empty() and _clock < float(_escape["until"]):
		return "acting"
	return "spent" if ctx.run.companion.get("escape_spent", false) == true else "ready"


func escape_style() -> String:
	return String(_escape.get("style", ""))


func prow_staggered(enemy: Node3D) -> bool:
	return is_instance_valid(enemy) and _clock < float(_prow_until.get(enemy.get_instance_id(), -1.0))


func spring_armed() -> bool:
	return _clock < _spring_until


func _hp_of(enemy: Node3D) -> float:
	return DamageDoor.hp_of(enemy)


func _record_delivered(enemy: Node3D, kind: String, removed: float, dealt: float, raw_source: String, known_class := "") -> void:
	if _ledger.is_empty():
		_reset_ledger()
	var source := _classify_source(kind, raw_source)
	var target_class := known_class if known_class != "" else _target_class(enemy)
	_ledger["hits"] = int(_ledger["hits"]) + 1
	if removed <= 0.0:
		_ledger["zero_damage_hits"] = int(_ledger["zero_damage_hits"]) + 1
	_ledger["total"] = float(_ledger["total"]) + removed
	_ledger["overkill"] = float(_ledger["overkill"]) + maxf(0.0, dealt - removed)
	var by_src := _ledger["by_source"] as Dictionary
	by_src[source] = float(by_src.get(source, 0.0)) + removed
	var by_act := _ledger["by_action"] as Dictionary
	by_act[kind] = float(by_act.get(kind, 0.0)) + removed
	var by_cls := _ledger["by_target_class"] as Dictionary
	by_cls[target_class] = float(by_cls.get(target_class, 0.0)) + removed
	var bucket := _range_bucket(enemy)
	var by_rng := _ledger["by_range"] as Dictionary
	by_rng[bucket] = float(by_rng.get(bucket, 0.0)) + removed


func _trail_deal(enemy: Node3D, amount: float, action := "spark", source := "persistent_actor") -> float:
	var target_class := _target_class(enemy)
	if _by_hand and enemy is EnemyBase:
		enemy.note_hand()
	var removed := DamageDoor.health(enemy, amount, _hp_of(enemy))
	_record_delivered(enemy, action, removed, amount, source, target_class)
	return removed


func _record_retirement(target_class: String) -> void:
	if _ledger.is_empty():
		_reset_ledger()
	_ledger["retirements"][target_class] = int(_ledger["retirements"].get(target_class, 0)) + 1


static func _bump(map: Dictionary, key: String, amount: float) -> void:
	map[key] = float(map.get(key, 0.0)) + amount


func _classify_source(kind: String, explicit: String) -> String:
	if kind == DEBRIS:
		return DEBRIS
	if explicit != "":
		return explicit
	if kind == SYNERGY:
		return "item_proc"
	if kind in CONTACT_KINDS:
		return "drop_or_slam" if kind == "slam" else "ram_or_contact"
	if kind == "pin" or kind == "shell":
		return "ram_or_contact"
	return "item_proc"


func _target_class(enemy: Node3D) -> String:
	if not _boss_add_ids.is_empty() and _boss_add_ids.has(enemy.get_instance_id()):
		return "boss_adds"
	return _target_class_of_kind(_spawn_kind_of(enemy))


func _class_for_id(id: int, kind: String) -> String:
	if _boss_add_ids.has(id):
		return "boss_adds"
	return _target_class_of_kind(kind)


func _spawn_kind_of(enemy: Node3D) -> String:
	var eb := enemy as EnemyBase
	if eb != null:
		if eb.spec.has("kind"):
			return String(eb.spec["kind"])
		return eb.kind
	var spec_val = enemy.get("spec")
	if spec_val is Dictionary and (spec_val as Dictionary).has("kind"):
		return String((spec_val as Dictionary)["kind"])
	var k = enemy.get("kind")
	return String(k) if k != null else ""


func _target_class_of_kind(kind: String) -> String:
	if kind == "warden":
		return "Warden"
	if Roster.is_boss_piece(kind):
		return "boss"
	if kind == "vault":
		return "cache"
	if _KINDS_SET.has(kind) or Rogue.ROWS.has(kind):
		return "enemy"
	if not Roster.is_reinforcement(kind) and not Roster.row(kind).has("priority") and not Roster.row(kind).has("world"):
		push_warning("_target_class_of_kind: '%s' is neither a v1 kind nor a Fleet reinforcement; counting it under 'adds'" % kind)
	return "adds"


func _range_bucket(enemy: Node3D) -> String:
	if ctx == null or ctx.player == null:
		return "far"
	var d2 := enemy.global_position.distance_squared_to(ctx.player.ball_position())
	if d2 <= RANGE_NEAR_SQ:
		return "near"
	if d2 <= RANGE_MID_SQ:
		return "mid"
	return "far"


func _reset_ledger() -> void:
	_ledger = {
		"total": 0.0, "overkill": 0.0, "hits": 0, "zero_damage_hits": 0,
		"by_source": {}, "by_action": {}, "by_target_class": {}, "by_range": {"near": 0.0, "mid": 0.0, "far": 0.0},
		"retirements": {}, "warden_slam_hits": {},
	}
	_warden_slam_hits = 0
	if ctx != null and ctx.run != null:
		ctx.run.set_meta("delivered_damage", _ledger)


func delivered_damage() -> Dictionary:
	return _ledger


func pending_strike_source() -> String:
	return _pending.get("source", "")


# "futile" is true when the target takes nothing at all just now, however hard the hit.
func pending_strike_result(enemy: Node3D) -> Dictionary:
	if is_instance_valid(enemy) and not _pending.is_empty() and int(_pending.get("id", 0)) == enemy.get_instance_id():
		var pend_res = _pending.get("result")
		if pend_res is Dictionary:
			return pend_res
	return {}


func resolve(enemy: Node3D, kind: String, force: float, part := "", dunk := 0.0, bonus := 0.0, chip := CHIP) -> Dictionary:
	if not _pending.is_empty() and _pending["id"] == enemy.get_instance_id() \
			and _pending["kind"] == kind and _pending["force"] == force:
		if _pending.has("result") and (part == "" or part == _pending["part"]):
			return (_pending["result"] as Dictionary).duplicate()
		if part == "":
			part = _pending["part"]
		if dunk == 0.0:
			dunk = _pending["dunk"]
		bonus = maxf(bonus, float(_pending.get("bonus", 0.0)))
	var eb := enemy as EnemyBase
	if part == "" and kind in CONTACT_KINDS:
		if eb != null:
			part = eb.contact_part(ctx.player.ball_position(), kind)
		elif enemy.has_method("contact_part"):
			part = enemy.contact_part(ctx.player.ball_position(), kind)
	if kind == SYNERGY:
		part = ""
	var punch := punch_of(kind, force) + dunk + bonus
	var fight_kind: String = eb.fight() if eb != null else (String(enemy.fight()) if enemy.has_method("fight") else "")
	if fight_kind == "posture":
		var tier: int = SpeedTier.of(force, ctx.player.tuning.tier_cruise()) if kind == "ram" else 0
		var smash: bool = ctx.player.smash_landing == enemy
		var judged: Dictionary = enemy.judge_hit(kind, punch, smash, tier, part) \
				if enemy.get_method_argument_count("judge_hit") >= 5 else enemy.judge_hit(kind, punch, smash, tier)
		if not judged.is_empty():
			judged["reel"] = is_reel_impact(kind, smash)
			return judged
	var guard := guard_of(enemy) if not _guards.is_empty() else null
	if guard != null and guard.blocks(kind):
		return {"punch": punch, "plating": guard.DISH_PLATING, "full": false, "dealt": 0.0, "part": part, "shred": false,
			"guarded": true, "futile": true}
	var reported: float = eb.plating_for(kind, part) if eb != null else (enemy.plating_for(kind, part) if enemy.has_method("plating_for") else 0.0)
	var plating := maxf(0.0, reported - (shred_of(enemy) if not _shred.is_empty() else 0.0))
	var full := punch >= plating
	var mult: float = (eb.hit_mult(kind, part) if eb != null else (enemy.hit_mult(kind, part) if enemy.has_method("hit_mult") else 1.0)) if full else 1.0
	var dealt := punch * mult if full else punch * chip
	return {"punch": punch, "plating": plating, "full": full, "dealt": dealt, "part": part}


func guard_of(enemy: Node3D) -> Node3D:
	if enemy == null or not is_instance_valid(enemy):
		return null
	var linker = _guards.get(enemy.get_instance_id())
	if linker == null or not is_instance_valid(linker) or not linker.guarding(enemy):
		return null
	return linker


func guard(partner: Node3D, linker: Node3D) -> bool:
	var held = _guards.get(partner.get_instance_id())
	if held != null and held != linker and is_instance_valid(held) and held.holds_partner(partner):
		return false
	_guards[partner.get_instance_id()] = linker
	return true


func guard_holder(enemy: Node3D) -> Node3D:
	var held = _guards.get(enemy.get_instance_id())
	return held if held != null and is_instance_valid(held) and held.holds_partner(enemy) else null


func unguard(partner: Node3D, linker: Node3D) -> void:
	if partner == null or not is_instance_valid(partner):
		for id in _guards.keys():
			if _guards[id] == linker:
				_guards.erase(id)
		return
	if _guards.get(partner.get_instance_id()) == linker:
		_guards.erase(partner.get_instance_id())


func punch_of(kind: String, force: float) -> float:
	if STRIKE_DAMAGE.has(kind):
		var row: Array = STRIKE_DAMAGE[kind]
		var scale := 1.0
		if ctx != null and ctx.player.kit.sprinting:
			scale = _knob("sprint_punch") + Weapons.GEAR_PUNCH * ctx.player.kit.sprint_gear
		elif ctx != null and ctx.player.kit.hooked and ctx.player.kit.winching:
			scale = _knob("winch_punch")
		if kind == "ram" and ctx != null and ctx.tuning != null:
			scale *= ctx.tuning.mod("ram_force")
		return (row[0] + _part_punch() + force * row[1]) * heft() * scale
	return force


# The "+N punch" on the parts the player holds. It goes in before the ball's weight, so it counts as much in the last
# park as in the first. Punch Rivet panels stay out: `panel_punch` adds them to the blow itself.
func _part_punch() -> float:
	var build = ctx.build if ctx != null else null
	if build == null or not build.has_method("punch_bonus") or not build.has_method("panel_punch"):
		return 0.0
	return float(build.punch_bonus()) - float(build.panel_punch())


func panel_punch(kind: String, cls: String) -> float:
	if not (cls == "weapon" or (kind in CONTACT_KINDS and cls in ["ram_or_contact", "drop_or_slam"])):
		return 0.0
	var build = ctx.build if ctx != null else null
	if build == null or not build.has_method("panel_punch"):
		return 0.0
	return float(build.panel_punch())


func heft() -> float:
	if heft_override >= 0.0:
		return heft_override
	if ctx != null and ctx.run != null and ctx.run.has_method("heft"):
		return ctx.run.heft()
	return 1.0


func punch_now() -> float:
	var weapon := active_weapon()
	var shot: float = _patterns[weapon].damage * _damage_mod(weapon) + panel_punch("", "weapon") if _patterns.has(weapon) else 0.0
	return maxf(ram_punch_now(), shot)


func ram_punch_now() -> float:
	var planar: float = ctx.player.planar_velocity().length()
	if SpeedTier.of(planar, ctx.player.tuning.tier_cruise()) < SpeedTier.CRUISE:
		return 0.0
	return punch_of("ram", planar) + panel_punch("ram", "ram_or_contact")


func _damage_mod(weapon: String) -> float:
	var scale: float = ctx.tuning.mod("weapon_damage")
	if weapon == Weapons.PYLON_TURRET:
		scale *= ctx.tuning.mod("turret_damage")
	return scale


func plating_of(enemy: Node3D) -> float:
	if not is_instance_valid(enemy) or not enemy.has_method("plating_now"):
		return 0.0
	return maxf(0.0, enemy.plating_now() - shred_of(enemy))


func shred_of(enemy: Node3D) -> float:
	if not is_instance_valid(enemy):
		return 0.0
	return float(_shred.get(enemy.get_instance_id(), {}).get("amount", 0.0))


func wipe_shred(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	_shred.erase(enemy.get_instance_id())


func integrity_of(enemy: Node3D) -> float:
	if not is_instance_valid(enemy):
		return 1.0
	if (enemy.has_method("is_dead") and enemy.is_dead()) or float(enemy.get("max_hp")) <= 0.0:
		return 0.0
	return clampf(float(enemy.get("hp")) / float(enemy.get("max_hp")), 0.0, 1.0)


func would_crush(enemy: Node3D, kind: String, force: float) -> bool:
	if not is_instance_valid(enemy) or enemy.is_dead():
		return false
	if enemy.has_method("crushable") and not enemy.crushable():
		return false
	var cls := _classify_source(kind, _forced_source)
	var result := resolve(enemy, kind, force, "", 0.0, panel_punch(kind, cls))
	var dealt: float = float(result["dealt"]) * _strike_mult(enemy, kind, cls)
	if bool(result.get("full", false)):
		dealt *= DamageFamilies.mult(DamageFamilies.armour_of(enemy), kind, cls)
	return result["plating"] <= 0.0 and dealt >= enemy.hp


func register_part(part_id: String, transformer_ids: Array) -> void:
	_part_map[part_id] = transformer_ids.duplicate()
	_rebuild_patterns()


func transformer_ids() -> PackedStringArray:
	return PackedStringArray(Pattern.TRANSFORMERS.keys())


func active_transformers() -> Array:
	var ids := []
	if ctx == null or ctx.run == null:
		return ids
	for part in ctx.run.parts:
		if _part_map.has(part):
			ids.append_array(_part_map[part])
		elif Pattern.has_transformer(part):
			ids.append(part)
	return ids


func pattern(weapon_id: String) -> Resource:
	return (_patterns[weapon_id] as Resource).copy()


func live_projectiles() -> int:
	return bolts.live()


func active_weapon() -> String:
	var def = ctx.run.class_def
	if def == null:
		return ""
	var abilities = ctx.player.abilities
	var weapon: String = abilities.id_of(AbilityState.WEAPON)
	var mounted_as = abilities.cap(AbilityState.WEAPON, "mounted", null)
	if mounted_as != null and (ctx.player.kit.mounted or (_knob("air_turret") and not ctx.player.state.on_floor())):
		return mounted_as
	return String(abilities.cap(AbilityState.WEAPON, "pattern", weapon))


func discharge_preview(speed: float) -> Dictionary:
	var p: Resource = _patterns[Weapons.PYLON_TURRET]
	var scale: float = p.damage * _damage_mod(Weapons.PYLON_TURRET) / Weapons.base_damage(Weapons.PYLON_TURRET)
	var burst := Weapons.burst(speed, p.burst_scale, scale)
	burst["radius"] = float(burst["radius"]) + ctx.tuning.add("area_radius")
	return burst


var _tick_counter_frame := -1
var _tick_strikes := 0
var _tick_kills := 0


func _sync_tick_counters() -> void:
	var f := Engine.get_physics_frames()
	if f != _tick_counter_frame:
		_tick_counter_frame = f
		_tick_strikes = 0
		_tick_kills = 0


func tick_strike_count() -> int:
	_sync_tick_counters()
	return _tick_strikes


func tick_kill_count() -> int:
	_sync_tick_counters()
	return _tick_kills


func _process(delta: float) -> void:
	var count := spatial_hash.size()
	horde_pool.present_proxies(count >= HORDE_NEAR_CAP * 2)
	if ctx != null and ctx.player is Node3D and ctx.player.has_method("shown_position"):
		var ball: Vector3 = ctx.player.shown_position()
		EnemyModelKit.set_ball_silhouette(ball, BallTuning.RADIUS, true)
		var camera := get_viewport().get_camera_3d()
		LoosePaint.look(ball.distance_to(camera.global_position) if camera != null and ctx.camera != null and camera == ctx.camera.cam else INF)
		if camera != null:
			# The crowd list is empty while a fight is small, and its machines hide the ball and come up to the lens too.
			var bodies: Array = spatial_hash.all() if _lod_candidates.is_empty() else _lod_candidates
			# A picture of its own, such as an ending, shows its machines whole.
			if ctx.camera != null and camera == ctx.camera.cam:
				near_lens.step(bodies, camera, ball, delta, get_tree().get_nodes_in_group(HordeCover.NearLens.STANDS))
			else:
				near_lens.clear()
			view_cover.present(bodies, camera.global_position, ball, BallTuning.RADIUS,
				get_tree().get_nodes_in_group(HordeCover.HULL_GROUP), near_lens)
			return
	else:
		EnemyModelKit.set_ball_silhouette(Vector3.ZERO, 0.0)
	view_cover.clear()
	near_lens.clear()


func _physics_process(delta: float) -> void:
	_sync_tick_counters()
	if ctx == null:
		return
	var playing: bool = ctx.flow.in_play()
	ctx.camera.shoulder_target = 1.0 if (playing or _sandbox_firing) and ctx.player.kit.mounted else 0.0
	var seen: Context = ctx
	seen.tell_camera(playing)
	if not playing or ctx.run.class_def == null:
		machine_throw.clear()
		throw_beacon.clear()
	if not playing:
		if _sandbox_firing and ctx.run.class_def != null:
			_step_sandbox_weapons(delta)
		return
	if ctx.run.class_def == null:
		return
	_clock += delta
	_since_slingshot += delta
	_watch_ball()
	_watch_arrival()
	_watch_gates(delta)
	var had_overdrive := _overdrive > 0.0
	_overdrive = maxf(0.0, _overdrive - delta)
	if had_overdrive and _overdrive <= 0.0:
		_clear_buff("overdrive")
	if _mounted_boost_left > 0.0:
		_mounted_boost_left = maxf(0.0, _mounted_boost_left - delta)
	if _spring_until >= 0.0 and _clock >= _spring_until:
		_spring_until = -1.0
		_clear_buff("spring")
	if _pike_count > 0:
		var pike_row := _pike_row()
		if pike_row.is_empty() or _clock - _pike_last >= float(pike_row.get("idle_s", 3.0)):
			_pike_count = 0
			_clear_buff("pike")
	_rocket_left = maxf(0.0, _rocket_left - delta)
	_tick_cloak(delta)
	_tick_upgrades(delta)
	_step_micro_mutations(delta)
	_step_escape_lane()
	var tick := _sim_tick
	_sim_tick += 1
	var group_count := get_tree().get_node_count_in_group("enemy")
	if group_count != _enemy_group_count or _enemy_group_dirty:
		_sync_enemy_hash()
	var enemies_pre := spatial_hash.all()
	var horde_active := enemies_pre.size() > HORDE_NEAR_CAP
	if ctx != null and is_instance_valid(ctx.root):
		ctx.root.set_meta("horde_active", horde_active)
		CrowdPace.tell(ctx.root, enemies_pre.size())
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		if bool(get_tree().root.get_meta("horde_active", false)) != horde_active or not get_tree().root.has_meta("horde_active"):
			get_tree().root.set_meta("horde_active", horde_active)
		CrowdPace.tell(get_tree().root, enemies_pre.size())
	_step_horde_lod(delta, enemies_pre)
	horde_pool.step_scatter(delta)
	var ball_now: Vector3 = ctx.player.ball_position()
	var is_hooked: bool = ctx.player.kit != null and ctx.player.kit.hooked
	var need_ball_near: bool = is_hooked or consumables.nitro_left > 0.0
	var local_radius := 34.0 if is_hooked else (28.0 if consumables.nitro_left > 0.0 else 16.0)
	var ball_near_pre: Array = (spatial_hash.query_radius(ball_now, local_radius) if enemies_pre.size() > HORDE_NEAR_CAP else enemies_pre) if consumables.nitro_left > 0.0 else []
	_step_consumables(delta, ball_near_pre)
	var intent = ctx.player.intent
	var weapon := active_weapon()
	var is_cards: bool = ctx.player.abilities.cap(AbilityState.WEAPON, "cards", null) != null
	var is_lane: bool = not is_cards and ctx.player.abilities.cap(AbilityState.WEAPON, "family", "") == "lane"
	var is_lob: bool = not is_cards and not is_lane and ctx.player.abilities.cap(AbilityState.WEAPON, "lob", 0) > 0
	var p: Resource = _patterns.get(weapon)
	var cadence_rate: float = _rate(weapon) if not is_cards and not is_lob and p != null else 0.0
	# Before any tool goes off, or the same press would wreck the machine that it is to throw.
	machine_throw.step(delta)
	throw_beacon.step(delta)
	machine_throw.quiet_the_gun()
	if intent.fire_pressed and ctx.player.gun_silent():
		_refuse_cast(AbilityState.WEAPON, "jammed")
	if intent.fire_pressed and _carrying():
		get_node("TarnClaw").throw_carried()
	weapon_driver.set_feel_profile(WeaponFeelRegistry.profile_for(weapon))
	var shots: Array = weapon_driver.step(delta, intent, weapon, p, cadence_rate,
		_weapon_step_context(weapon, p, cadence_rate))
	_handle_mech_events(weapon)
	if _overclock_left > 0.0 and not shots.is_empty():
		shots = _apply_overclock_shots(shots, p)
	var fitted: Node = ctx.build
	if fitted != null and not shots.is_empty() and fitted.has_method("on_shots"):
		fitted.call("on_shots", shots)
	if is_cards:
		_step_cards(delta, shots)
	elif is_lane:
		for shot: Dictionary in shots:
			_fire_cannon_lane(weapon, shot)
	elif is_lob:
		_step_sticky_weapon(intent, delta, shots)
	else:
		for shot: Dictionary in shots:
			_fire(weapon, "weapon", shot)
	if is_lob:
		var wsnap: Dictionary = weapon_driver.state_snapshot()
		var snap_tok: int = int(wsnap.get("snap_token", 0))
		if snap_tok > 0:
			sticky.sync_snap_state(snap_tok, String(wsnap.get("window", "")))
	_step_cadence_micro(weapon, p, shots)
	_step_cast()
	_step_special(intent, delta)
	_step_line(intent, delta)
	_step_active_buffer(intent, delta)
	_step_cannon(delta)
	var enemies := spatial_hash.all()
	var local_enemies := enemies
	var mid_range: Array
	if horde_active:
		var mid_mask := 15 if enemies.size() > 60 else (7 if enemies.size() > 40 else 3)
		var mid_target := 5 if enemies.size() > 60 else (3 if enemies.size() > 40 else 1)
		var mid_radius := 44.0 if is_cards else 24.0
		if (tick & mid_mask) == mid_target or _horde_mid_cache.is_empty() or _horde_mid_dirty or mid_radius > _horde_mid_radius:
			_horde_mid_cache = spatial_hash.query_radius(ball_now, mid_radius)
			_horde_mid_radius = mid_radius
			_horde_mid_dirty = false
		mid_range = _horde_mid_cache
	else:
		_horde_mid_cache.clear()
		_horde_mid_radius = 0.0
		mid_range = local_enemies
	var ball_near: Array = []
	if need_ball_near:
		if not horde_active:
			ball_near = enemies
		elif not ball_near_pre.is_empty() and enemies.size() == enemies_pre.size():
			ball_near = ball_near_pre
		else:
			ball_near = spatial_hash.query_radius(ctx.player.ball_position(), local_radius)
	_step_verb_items()
	_step_cross_synergies(delta, mid_range)
	_step_grapple_mutations(delta, ball_near if is_hooked else mid_range)
	poles.step(delta)
	patch.step(delta)
	sable.step(delta)
	rivet_turns.step(delta)
	cannon_turns.step()
	_step_kinetic_pylon(delta, mid_range)
	_step_kest_fuse_trace(delta, mid_range if horde_active else enemies)
	if relic_swaps != null and (not horde_active or (tick & 1) == 0):
		relic_swaps.step(delta * 2.0 if horde_active else delta, mid_range)
	var has_bolts: bool = int(bolts.live()) > 0
	_sync_waiting_charges()
	var has_sticky: bool = not sticky.charges.is_empty()
	var need_bat_shells: bool = ctx.player.speed_tier() >= SpeedTier.CRUISE or (_air_dash_bat_left > 0.0 and _has_micro_mutation("dash_vane"))
	var shells: Array = get_tree().get_nodes_in_group("enemy_shot") if ((has_bolts or need_bat_shells) and get_tree().get_node_count_in_group("enemy_shot") > 0) else []
	if has_bolts or has_sticky:
		var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
		if has_bolts:
			bolts.step(delta, space, spatial_hash if horde_active else enemies, shells)
		if has_sticky:
			for charge in sticky.step(delta, space, enemies):
				_detonate(charge)
	elif not horde_active:
		var quiet: Sticky = sticky
		var _quiet_step := quiet.step(delta, null, [])
	_step_devices(delta)
	if ally_husks != null and (not horde_active or not ally_husks.husks.is_empty() or not ally_husks.wrecks.is_empty()):
		var husk_enemies: Array = enemies if (not horde_active or ally_husks.husks.is_empty()) else (
			spatial_hash.query_radius(ally_husks.husks[0].global_position, 34.0)
			if ally_husks.husks.size() == 1 and is_instance_valid(ally_husks.husks[0])
			else enemies
		)
		ally_husks.step(delta, husk_enemies)
	if orbitals != null:
		if not horde_active or (tick & 1) == 1:
			var alt_dt := delta * 2.0 if horde_active else delta
			orbitals.step(alt_dt, mid_range)
		else:
			orbitals.step_pending_procs()
	_step_deferred_procs()
	curse_ball.step(delta)
	if not horde_active or (tick + 1) % 4 == 0:
		var trail_dt := delta * 4.0 if horde_active else delta
		wear_trail.step(trail_dt, mid_range)
		boils.step(trail_dt, mid_range)
	PackPressure.observe(ctx.player.planar_velocity(), ctx.player.tuning.f("cruise"))
	if not horde_active or (tick + 2) % 3 == 0:
		churn.step(delta * 3.0 if horde_active else delta)
	_pin_step(EnemyBase.knocked_candidates() if horde_active else enemies, 4 if horde_active else 9999)
	_hulk_step(enemies, delta, 3 if horde_active else 9999)
	_bat_by_ball(shells)
	_decay_shred(delta)
	if horde_active:
		if (tick & 1) == 0:
			var tint_slice: Array = []
			var tint_slot := int((tick >> 1) % 4)
			for enemy in _plated_enemies:
				if not is_instance_valid(enemy):
					continue
				if enemy is EnemyBase:
					var eb := enemy as EnemyBase
					if eb.plating > 0.0 and not eb.is_dead() and (eb.tint_state == "" or ((eb.lod_tier == EnemyBase.LodTier.NEAR or not eb.is_proxy_rendered()) and (eb.lod_slot_id() % 4) == tint_slot)):
						tint_slice.append(eb)
				else:
					tint_slice.append(enemy)
			if not tint_slice.is_empty():
				_tint(tint_slice)
	elif mid_range.size() <= 8 or punch_now() != _last_tint_punch or ram_punch_now() != _last_tint_ram or (tick + 2) % 3 == 0:
		_tint(mid_range)


func _enemies_pool() -> Array:
	if spatial_hash.size() > 0:
		return spatial_hash.all()
	return get_tree().get_nodes_in_group("enemy")


func _sync_enemy_hash() -> void:
	if not is_inside_tree() or get_tree() == null:
		_enemy_group_dirty = true
		return
	var enemies_raw := get_tree().get_nodes_in_group("enemy")
	var live_ids := {}
	for enemy in enemies_raw:
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		var eb := enemy as EnemyBase
		if eb != null:
			if eb.is_dead():
				spatial_hash.remove(eb)
				eb.track_movement(null)
				continue
			live_ids[eb.get_instance_id()] = true
			if not eb.is_tracking_movement(spatial_hash):
				spatial_hash.insert(eb)
				eb.track_movement(spatial_hash)
		else:
			if enemy.has_method("is_dead") and enemy.is_dead():
				spatial_hash.remove(enemy)
				continue
			live_ids[enemy.get_instance_id()] = true
			spatial_hash.insert(enemy)
			if enemy.has_method("track_movement"):
				enemy.track_movement(spatial_hash)
	if spatial_hash.size() > live_ids.size():
		var stale: Array = []
		for existing in spatial_hash.all():
			if not is_instance_valid(existing) or not live_ids.has(existing.get_instance_id()):
				stale.append(existing)
		for s in stale:
			spatial_hash.remove(s)
	_enemy_group_dirty = false
	_enemy_group_count = enemies_raw.size()


func _rebuild_enemy_hash() -> void:
	if not is_inside_tree() or get_tree() == null:
		_enemy_group_dirty = true
		return
	var enemies_raw := get_tree().get_nodes_in_group("enemy")
	spatial_hash.rebuild(enemies_raw)
	for enemy in enemies_raw:
		if not is_instance_valid(enemy) or enemy.is_queued_for_deletion():
			continue
		if enemy is EnemyBase:
			(enemy as EnemyBase).track_movement(null if (enemy as EnemyBase).is_dead() else spatial_hash)
		elif enemy.has_method("track_movement"):
			enemy.track_movement(spatial_hash)
	_enemy_group_dirty = false
	_enemy_group_count = enemies_raw.size()


var _lod_last_count := -1
var _sim_tick := 0
var _horde_mid_cache: Array = []
var _horde_mid_radius := 0.0
var _horde_mid_dirty := false
var _lod_candidates: Array[EnemyBase] = []
var _horde_soa := HordeSoA.new()


# The table the crowd is stepped from.
func crowd_table() -> HordeSoA:
	return _horde_soa


func _clear_lod_roster() -> void:
	_lod_candidates.clear()
	_lod_mid_list.clear()
	_plated_enemies.clear()
	_horde_soa.clear()


func _step_horde_lod(delta: float, enemies: Array) -> void:
	EnemyBase.crowded = horde_lod_enabled and enemies.size() > CrowdPace.FROM
	if not horde_lod_enabled or enemies.size() <= 8:
		if _lod_candidates.is_empty() and enemies.size() == _lod_last_count:
			return
		_lod_last_count = enemies.size()
		_clear_lod_roster()
		for e in enemies:
			if is_instance_valid(e) and e is EnemyBase:
				var eb := e as EnemyBase
				eb.set_lod_horde_context(0, false)
				eb.set_lod_tier(EnemyBase.LodTier.NEAR)
				eb.set_afar(false)
				eb.set_lod_separation(Vector3.ZERO)
		return
	_lod_last_count = enemies.size()
	var player_ref = ctx.get("player") if ctx != null else null
	var ball: Vector3 = player_ref.ball_position() if player_ref != null else Vector3.ZERO
	var flow_ref = ctx.get("flow") if ctx != null else null
	var flow_cb := blows_live if flow_ref != null else Callable()
	var flow_live: bool = flow_ref == null or blows_live()
	var uncloaked: bool = cloak_left <= 0.0
	var preset: Dictionary = LOD_PRESETS.get(lod_preset, LOD_PRESETS[DEFAULT_LOD_PRESET])
	_horde_soa.step_combat(self, delta, enemies, preset, HORDE_NEAR_CAP, HORDE_MID_CAP,
		player_ref, ball, flow_cb, flow_live, uncloaked, ground, horde_pool, spatial_hash,
		_lod_candidates, _lod_mid_list, _plated_enemies)


var _last_tint_punch := -1.0
var _last_tint_ram := -1.0


func _tint(enemies = null) -> void:
	var punch := punch_now()
	var ram := ram_punch_now()
	_last_tint_punch = punch
	_last_tint_ram = ram
	var pool: Array = enemies if enemies is Array else _enemies_pool()
	for enemy in pool:
		if not is_instance_valid(enemy):
			continue
		var eb := enemy as EnemyBase
		if eb != null:
			if eb.is_dead() or eb.plating <= 0.0:
				continue
			var against: float = ram if eb.has_method("tint_verb") and eb.tint_verb() == "ram" else punch
			var eff_plating: float = eb.plating_now() if _shred.is_empty() else maxf(0.0, eb.plating_now() - shred_of(eb))
			eb.set_tint("amber" if against >= eff_plating else "slate")
			continue
		if not enemy.has_method("set_tint") or enemy.is_dead() or enemy.plating <= 0.0:
			continue
		var against: float = ram if enemy.has_method("tint_verb") and enemy.tint_verb() == "ram" else punch
		enemy.set_tint("amber" if against >= plating_of(enemy) else "slate")


func _add_shred(enemy: Node3D, punch: float) -> void:
	var eb := enemy as EnemyBase
	if eb != null:
		if eb.is_dead() or eb.kind == "warden":
			return
	else:
		if enemy.has_method("is_dead") and enemy.is_dead():
			return
		if enemy.get("kind") == "warden":
			return
	var id := enemy.get_instance_id()
	var entry: Dictionary
	if _shred.has(id):
		entry = _shred[id]
	else:
		entry = {"amount": 0.0, "cap": 0.0, "idle": 0.0}
		_shred[id] = entry
	if eb != null:
		entry["cap"] = maxf(entry["cap"], eb.plating_now())
	elif enemy.has_method("plating_now"):
		entry["cap"] = maxf(entry["cap"], enemy.plating_now())
	entry["amount"] = minf(entry["amount"] + punch * SHRED_PER_PUNCH, entry["cap"])
	entry["idle"] = 0.0


func _decay_shred(delta: float) -> void:
	if _shred.is_empty():
		return
	for id in _shred.keys():
		var enemy := instance_from_id(id) as Node3D
		if DamageDoor.dead(enemy):
			_shred.erase(id)
			continue
		var entry: Dictionary = _shred[id]
		entry["idle"] += delta
		var resting: bool = entry["idle"] > SHRED_GRACE
		entry["amount"] *= exp(-(SHRED_REST_DECAY if resting else SHRED_HOLD_DECAY) * delta)
		if resting and entry["amount"] < SHRED_FLOOR:
			_shred.erase(id)


func _bat_by_ball(shells: Array) -> void:
	var dash_bat: bool = _air_dash_bat_left > 0.0 and _has_micro_mutation("dash_vane")
	if ctx.player.speed_tier() < SpeedTier.CRUISE and not dash_bat:
		return
	var reach := BAT_REACH + (float(_micro_row("dash_vane").get("reach_bonus", 0.6)) if dash_bat else 0.0)
	var ball: Vector3 = ctx.player.ball_position()
	for shell in shells:
		if is_instance_valid(shell) and not shell.returned and shell.global_position.distance_to(ball) <= reach:
			if _bat(shell) and dash_bat:
				_note_micro("dash_vane", {"at": shell.global_position})


func _bat(shell: Node3D) -> bool:
	if not is_instance_valid(shell) or not shell.bat():
		return false
	effects.spark(shell.global_position, Palette.AMBER)
	return true


func _rate(weapon: String) -> float:
	var rate: float = clampf(_patterns[weapon].rate * ctx.tuning.mod("weapon_rate"), Pattern.MIN_RATE, Pattern.MAX_RATE)
	if _overdrive > 0.0:
		rate *= Weapons.OVERDRIVE_RATE
	return rate


func reset_recoil_state() -> void:
	_sweep_sign = 1.0
	_pinch_hits.clear()


func set_weapon_feel_mode(next_mode: String) -> String:
	var res := WeaponFeelRegistry.set_mode(next_mode)
	var weapon := active_weapon()
	weapon_driver.set_feel_profile(WeaponFeelRegistry.profile_for(weapon))
	reset_recoil_state()
	return res


var _sandbox_saved_class: Resource = null
var _sandbox_has_saved_class := false


func equip_sandbox_pilot(class_def: Resource) -> void:
	var flying: Bolts = bolts
	var charges: Sticky = sticky
	if ctx == null or ctx.run == null or ctx.player == null:
		return
	if class_def == null:
		set_sandbox_firing(false)
		if _sandbox_has_saved_class:
			ctx.run.class_def = _sandbox_saved_class
			if _sandbox_saved_class != null:
				var saved_pilot: PlayerBall = ctx.player
				saved_pilot.fit_class(_sandbox_saved_class)
			_sandbox_saved_class = null
			_sandbox_has_saved_class = false
			_rebuild_patterns()
		return
	if not _sandbox_has_saved_class:
		_sandbox_saved_class = ctx.run.class_def
		_sandbox_has_saved_class = true
	ctx.run.class_def = class_def
	var new_pilot: PlayerBall = ctx.player
	new_pilot.fit_class(class_def)
	flying.clear()
	charges.clear()
	_clear_cannon_paint()
	_free_cannon()
	reset_recoil_state()
	weapon_driver.reset()
	_rebuild_patterns()
	var w := active_weapon()
	weapon_driver.set_feel_profile(WeaponFeelRegistry.profile_for(w) if w != "" else null)


func set_sandbox_firing(active: bool) -> void:
	var flying: Bolts = bolts
	var charges: Sticky = sticky
	if _sandbox_firing == active:
		return
	_sandbox_firing = active
	if not active:
		flying.clear()
		charges.clear()
		_clear_cannon_paint()
		_free_cannon()
		reset_recoil_state()
		weapon_driver.reset()


func _step_sandbox_weapons(delta: float) -> void:
	var flying: Bolts = bolts
	var charges: Sticky = sticky
	_clock += delta
	var intent: Variant = ctx.player.intent
	var weapon := active_weapon()
	if weapon == "" or not _patterns.has(weapon):
		return
	var held: AbilityState = ctx.player.abilities
	var is_cards: bool = held.cap(AbilityState.WEAPON, "cards", null) != null
	var is_lane: bool = not is_cards and held.cap(AbilityState.WEAPON, "family", "") == "lane"
	var is_lob: bool = not is_cards and not is_lane and held.cap(AbilityState.WEAPON, "lob", 0) > 0
	var p: Resource = _patterns.get(weapon)
	var cadence_rate: float = _rate(weapon) if not is_cards and not is_lob and p != null else 0.0
	weapon_driver.set_feel_profile(WeaponFeelRegistry.profile_for(weapon))
	var shots: Array = weapon_driver.step(delta, intent, weapon, p, cadence_rate,
		_weapon_step_context(weapon, p, cadence_rate))
	_handle_mech_events(weapon)
	if is_cards:
		_step_cards(delta, shots)
	elif is_lane:
		_step_cannon_paint()
		for shot: Dictionary in shots:
			_fire_cannon_lane(weapon, shot)
	elif is_lob:
		_step_sticky_weapon(intent, delta, shots)
	else:
		for shot: Dictionary in shots:
			_fire(weapon, "weapon", shot)
	if is_lob:
		var wsnap: Dictionary = weapon_driver.state_snapshot()
		var snap_tok: int = int(wsnap.get("snap_token", 0))
		if snap_tok > 0:
			charges.sync_snap_state(snap_tok, String(wsnap.get("window", "")))
	_step_cannon(delta)
	var sandbox_enemies: Array = get_tree().get_nodes_in_group("enemy")
	var world_root: Node3D = ctx.root
	var space: PhysicsDirectSpaceState3D = world_root.get_world_3d().direct_space_state
	if flying.live() > 0:
		flying.step(delta, space, sandbox_enemies, [])
	if not charges.charges.is_empty():
		for charge: Dictionary in charges.step(delta, space, sandbox_enemies):
			_detonate(charge)
	else:
		var _still := charges.step(delta, null, [])


func _handle_mech_events(weapon: String) -> void:
	var wsnap: Dictionary = weapon_driver.state_snapshot()
	var seq: int = int(wsnap.get("mech_event_seq", 0))
	if seq == _prev_mech_seq:
		return
	_prev_mech_seq = seq
	var ev := String(wsnap.get("mech_event_kind", ""))
	var feel: WeaponFeelProfile = WeaponFeelRegistry.profile_for(weapon)
	if ev == "return_vent" and feel != null and float(feel.cycle_armor_extend_s) > 0.0:
		var tarn_claw: Node = get_node_or_null("TarnClaw")
		if tarn_claw != null and tarn_claw.has_method("extend_frontal_armor"):
			tarn_claw.call("extend_frontal_armor", float(feel.cycle_armor_extend_s), _flat_aim())
	var pilot: PlayerBall = ctx.player
	var sparks: Effects = effects
	if ev in ["breech_lock", "coil_blowback", "ribbon_jam", "thermal_lock", "lead_whip", "overcook"]:
		sparks.spark(pilot.ball_position() + Vector3.UP * 0.6, Palette.LEDGER_CREAM)
	elif ev in ["vent_hit", "breech_cycle", "return_vent", "coil_overcharge", "short_circuit"]:
		sparks.spark(pilot.ball_position() + Vector3.UP * 0.6, Palette.ARC)


func _recoil_opts(feel: WeaponFeelProfile) -> Dictionary:
	return {
		"recoil_sign": float(feel.recoil_sign),
		"ground_recoil_mult": float(feel.ground_recoil_mult),
		"carve_recoil_mult": float(feel.carve_recoil_mult),
		"air_recoil_mult": float(feel.air_recoil_mult),
		"mounted_recoil_mult": float(feel.mounted_recoil_mult),
		"air_up_cap_mps": float(feel.air_up_cap_mps),
		"air_recoil_decay": float(feel.air_recoil_decay),
		"speed_cap_mps": float(feel.speed_cap_mps),
	}


# The gun's lit window. Only a shot fired in it kicks the ball on; every other shot is plain and lands just as true.
static func timed_shot(shot_desc: Dictionary) -> bool:
	return String(shot_desc.get("kind", "")) in [WeaponDriver.SHOT_OVERCHARGE, WeaponDriver.SHOT_SHORT_CIRCUIT, WeaponDriver.SHOT_PHASE_SNAP,
			WeaponDriver.SHOT_AUDIT_CLOSE, WeaponDriver.SHOT_STAMP, WeaponDriver.SHOT_BEAT_3] \
		or ["heat_seam", "sixth_hot", "primer_hot", "breech_primed"].any(func(key: String) -> bool: return bool(shot_desc.get(key, false)))


func apply_weapon_recoil(feel: WeaponFeelProfile, forward: Vector3, shot_desc: Dictionary) -> Vector3:
	if feel == null or not bool(feel.recoil_ballistics_enabled) or not timed_shot(shot_desc):
		return Vector3.ZERO
	var kind := String(shot_desc.get("kind", WeaponDriver.SHOT_PLAIN))
	var raw_mps: float = float(feel.recoil_mps)
	if kind in [WeaponDriver.SHOT_OVERCHARGE, WeaponDriver.SHOT_SHORT_CIRCUIT, WeaponDriver.SHOT_AUDIT_CLOSE,
			WeaponDriver.SHOT_BEAT_3, WeaponDriver.SHOT_BARRAGE, WeaponDriver.SHOT_SNAP_AIRBURST] \
			or bool(shot_desc.get("sixth_hot", false)):
		raw_mps = float(feel.recoil_finisher_mps)
	elif kind in [WeaponDriver.SHOT_CHARGED, WeaponDriver.SHOT_HOT, WeaponDriver.SHOT_FAN,
			WeaponDriver.SHOT_BEAT_2, WeaponDriver.SHOT_STAMP, WeaponDriver.SHOT_RAIL, WeaponDriver.SHOT_PHASE_SNAP]:
		raw_mps = float(feel.recoil_alt_mps)
	if raw_mps <= 0.0001:
		return Vector3.ZERO
	var pilot: PlayerBall = ctx.player
	return pilot.apply_recoil_impulse(forward, raw_mps, _recoil_opts(feel))


func _weapon_step_context(weapon: String, p: Resource, cadence_rate: float) -> Dictionary:
	var rate_mult := 1.0
	if p != null and cadence_rate > 0.0 and Weapons.BASE.has(weapon):
		var base_rate := float(Weapons.BASE[weapon].get("rate", 1.0))
		if base_rate > 0.0:
			rate_mult = cadence_rate / base_rate
	var reload_rate_mult := (rate_mult / Weapons.OVERDRIVE_RATE) if _overdrive > 0.0 else rate_mult
	var charge_rate := 1.0
	if weapon == Weapons.PYLON_TURRET:
		if _mounted_boost_left > 0.0:
			var banked: float = float(ctx.player.kit.mount_banked)
			charge_rate = WeaponDriver.charge_rate_for_tier(SpeedTier.of(banked, ctx.player.tuning.tier_cruise()))
	else:
		charge_rate = WeaponDriver.charge_rate_for_tier(ctx.player.speed_tier())
	var wg = ctx.player.abilities.gauge(AbilityState.WEAPON)
	var is_cards: bool = ctx.player.abilities.cap(AbilityState.WEAPON, "cards", null) != null
	var is_lob: bool = not is_cards and ctx.player.abilities.cap(AbilityState.WEAPON, "lob", 0) > 0
	var cast_cost: float = float(p.cast_cost) if is_cards and p != null else 1.0
	var charge_in_flight := false
	if is_lob and sticky != null:
		var charges: Sticky = sticky
		for c: Dictionary in charges.live():
			if not bool(c.get("stuck", true)):
				charge_in_flight = true
				break
	var pilot: PlayerBall = ctx.player
	return {
		"rate_mult": rate_mult,
		"reload_rate_mult": reload_rate_mult,
		"charge_rate": charge_rate,
		"sprinting": bool(ctx.player.kit.sprinting),
		"silent": ctx.player.gun_silent() or _carrying(),
		"planar_speed": ctx.player.planar_velocity().length(),
		"airborne": not pilot.state.on_floor(),
		"carving": bool(ctx.player.state.carving),
		"mounted": bool(ctx.player.kit.mounted) or weapon == Weapons.PYLON_TURRET,
		"managed_gauge": is_lob,
		"managed_commit": is_cards,
		"slot_ready": ctx.player.abilities.ready(AbilityState.WEAPON, cast_cost),
		"lob_charging": wg != null and wg.charging,
		"lob_hold_s": float(wg.held) if wg != null and wg.charging else 0.0,
		"charge_in_flight": charge_in_flight,
		"recoil_airborne": cannon_recoil_airborne(),
	}


func _range_ping(ball: Vector3, forward: Vector3, reach: float, damage: float) -> void:
	var barrel := _has_micro_mutation("long_barrel") and _clock >= _long_barrel_ready_at
	var optic := _has_micro_mutation("horizon_optic")
	if not (barrel or optic):
		return
	if barrel:
		_long_barrel_ready_at = _clock + 0.25
	var space := ctx.root.get_world_3d().direct_space_state as PhysicsDirectSpaceState3D
	for foe in nearest_enemies(ball, reach, 12):
		var target: Vector3 = foe.global_position
		var dist := ball.distance_to(target)
		var shove := barrel and dist > float(_micro_row("long_barrel").min_range_m)
		var ping := optic and dist >= float(_micro_row("horizon_optic").min_range_m)
		if not (shove or ping) or forward.dot(ball.direction_to(target)) < 0.97:
			continue
		var apex := ball.lerp(target, 0.8)
		apex.y = maxf(ball.y, target.y) + 4.0
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(ball, apex, Augments.WORLD_MASK)).is_empty() \
				or not space.intersect_ray(PhysicsRayQueryParameters3D.create(apex, target, Augments.WORLD_MASK)).is_empty():
			continue
		if shove:
			_hit(foe, SYNERGY, damage * 0.12, forward, 6.0, "", "item_proc", "proc")
			effects.arc(ball, apex, Palette.COPPER)
			effects.arc(apex, target, Palette.COPPER)
			_note_micro("long_barrel", {"dist": dist, "knock": 6.0})
		if ping and orbitals != null and is_instance_valid(foe) and not foe.is_dead():
			orbitals.horizon_ping({"origin": ball, "damage": damage, "dir": forward}, foe, target)
		return


func stamp_ballistic_bolt(rec: Dictionary, feel: WeaponFeelProfile, shot_desc: Dictionary, p_vel: Vector3, mark_m := 0.0) -> void:
	var kind := String(shot_desc.get("kind", WeaponDriver.SHOT_PLAIN))
	var is_finisher := kind in [WeaponDriver.SHOT_OVERCHARGE, WeaponDriver.SHOT_SHORT_CIRCUIT, WeaponDriver.SHOT_BEAT_3] \
		or bool(shot_desc.get("sixth_hot", false))
	var is_alt := kind in [WeaponDriver.SHOT_CHARGED, WeaponDriver.SHOT_HOT, WeaponDriver.SHOT_FAN,
		WeaponDriver.SHOT_BEAT_2, WeaponDriver.SHOT_PHASE_SNAP]
	var base_spd: float = float(feel.finisher_muzzle_speed_mps) if is_finisher else (
		float(feel.alt_muzzle_speed_mps) if is_alt else float(feel.muzzle_speed_mps))
	var rec_dir: Vector3 = rec["dir"]
	var dir := rec_dir.normalized()
	var fwd_v := maxf(p_vel.dot(dir), 0.0)
	var spd := clampf(base_spd + fwd_v * float(feel.inherit_fwd_share), float(feel.min_speed_mps), float(feel.max_speed_mps))
	rec["speed"] = spd
	rec["ballistic"] = true
	rec["gravity"] = float(feel.finisher_gravity_mps2) if is_finisher else (
		float(feel.alt_gravity_mps2) if is_alt else float(feel.gravity_mps2))
	rec["accel"] = float(feel.alt_accel_mps2) if (is_alt or is_finisher) else float(feel.accel_mps2)
	rec["min_speed"] = float(feel.min_speed_mps)
	rec["max_speed"] = float(feel.max_speed_mps)
	# Aimed over the crosshair by what the bolt will fall, so that it lands on it.
	var far := minf(mark_m, float(rec["max_dist"]))
	if far > 0.0:
		var t := Bolts.leg_time(spd, float(rec["accel"]), float(feel.min_speed_mps), float(feel.max_speed_mps), far)
		rec["dir"] = (dir * far + Vector3.UP * (0.5 * float(rec["gravity"]) * t * t)).normalized()
	if float(feel.kinetic_damage_scale) > 0.0 and base_spd > 0.1:
		var spd_ratio := clampf((spd - base_spd) / base_spd, -0.2, 0.5)
		rec["damage"] = float(rec["damage"]) * (1.0 + spd_ratio * float(feel.kinetic_damage_scale))
	var skip_b: int = int(feel.alt_skip_bounces) if (is_alt or is_finisher) else int(feel.skip_bounces)
	if skip_b > 0:
		rec["skip_bounces"] = skip_b
		rec["skip_max_grazing_deg"] = float(feel.alt_skip_max_grazing_deg) if (is_alt or is_finisher) else float(feel.skip_max_grazing_deg)
		rec["skip_speed_mult"] = float(feel.alt_skip_speed_mult) if (is_alt or is_finisher) else float(feel.skip_speed_mult)
		rec["skip_damage_mult"] = float(feel.alt_skip_damage_mult) if (is_alt or is_finisher) else float(feel.skip_damage_mult)
		rec["skip_chain_bonus"] = int(feel.skip_chain_bonus)
		rec["skip_home_turn"] = float(feel.skip_home_turn)
		rec["skip_home_reach_m"] = float(feel.skip_home_reach_m)
	var extra_p := int(feel.alt_pierce_bonus) if (is_alt or is_finisher) else int(feel.base_pierce_bonus)
	if extra_p > 0:
		rec["pierce"] = int(rec.get("pierce", 0)) + extra_p
	if int(feel.pierce_on_weakpoint) > 0:
		rec["pierce_on_weakpoint"] = int(feel.pierce_on_weakpoint)
	if int(feel.timed_ram_jumps) > 0 and timed_shot(shot_desc):
		rec["live_mark_jumps"] = int(feel.timed_ram_jumps)
	elif int(feel.timed_ram_jumps) > 0 and kind == WeaponDriver.SHOT_CHARGED and float(shot_desc.get("charge", 0.0)) >= 0.999:
		rec["live_mark_jumps"] = 1
	rec["pierce_speed_keep"] = float(feel.pierce_speed_keep)
	rec["pierce_damage_keep"] = float(feel.pierce_damage_keep)
	rec["pierce_plating_shred_bonus"] = float(feel.pierce_plating_shred_bonus)


func _fire(weapon: String, source := "weapon", shot_desc := {}) -> void:
	var p: Resource = _patterns[weapon]
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var ball: Vector3 = ctx.player.ball_position()
	var reach: float = p.range_m * ctx.tuning.mod("weapon_range")
	var damage: float = p.damage * _damage_mod(weapon)
	var pierce_chip := false
	var extra_pierce := 0
	var no_chain := false
	var breaks_props := false
	var spark_count := 1
	var extra_spread := 0.0
	var knock_mult := 1.0
	var range_mult := 1.0
	var chain_bonus := 0
	var chain_range_bonus := 0.0
	if source == "weapon" and not shot_desc.is_empty():
		damage *= float(shot_desc.get("damage_mult", 1.0))
		extra_pierce = int(shot_desc.get("pierce_pass", 0))
		pierce_chip = bool(shot_desc.get("pierce", false)) or extra_pierce > 0 or int(p.pierce) > 0
		no_chain = bool(shot_desc.get("no_chain", false))
		breaks_props = bool(shot_desc.get("breaks_props", false)) or bool(p.breaks_props)
		spark_count = maxi(1, int(shot_desc.get("spark_count", 1)))
		extra_spread = float(shot_desc.get("spread_deg", 0.0))
		knock_mult = float(shot_desc.get("knock_mult", 1.0))
		range_mult = float(shot_desc.get("range_mult", 1.0))
		chain_bonus = int(shot_desc.get("chain_bonus", 0))
		chain_range_bonus = float(shot_desc.get("chain_range_bonus", 0.0))
	elif source == "weapon":
		pierce_chip = int(p.pierce) > 0
		breaks_props = bool(p.breaks_props)
	if source == "weapon":
		damage *= ROLL_SHOT_DAMAGE[_ball_tier()]
	reach *= range_mult
	var sprung := source == "weapon" and spring_armed()
	if sprung:
		damage *= SPRING_MULT
		_spring_until = -1.0
		_clear_buff("spring")
	var aim := Hitscan.aim(space, ctx.aim_origin(), ctx.aim_forward(), ball, reach + AIM_SLACK)
	var point: Vector3 = aim["point"]
	var forward := point - ball
	if forward.length() < MUZZLE * 1.5:
		forward = ctx.aim_forward()
	forward = forward.normalized()
	var feel: WeaponFeelProfile = WeaponFeelRegistry.profile_for(weapon) if source == "weapon" else null
	var use_bal := feel != null and bool(feel.recoil_ballistics_enabled)
	var shot_kind := String(shot_desc.get("kind", "plain"))
	var cant_sign := _sweep_sign
	if use_bal:
		_sweep_sign = -_sweep_sign
	var total_spread := extra_spread
	if total_spread > 0.0:
		var up_hint := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
		var right := forward.cross(up_hint).normalized()
		var up := right.cross(forward).normalized()
		var phase := float(volleys) * 2.3999632
		var half_rad := deg_to_rad(total_spread * 0.5)
		forward = (forward + (right * cos(phase) + up * sin(phase)) * tan(half_rad)).normalized()
	var muzzle := ball + forward * MUZZLE
	if sprung:
		effects.ring(muzzle, 1.5, Palette.VERDIGRIS)
	var layout_pat: Resource = p
	if source == "weapon":
		var loose_trigger: bool = _has_micro_mutation("loose_trigger") and p.window_s == Vector2.ZERO
		if spark_count > 1 or loose_trigger:
			layout_pat = p.copy()
			layout_pat.count = clampi(int(p.count) + spark_count - 1, 1, Pattern.MAX_VOLLEY)
			layout_pat.spread_deg = maxf(float(layout_pat.spread_deg), 6.0)
		if loose_trigger:
			var prev_bolts: int = layout_pat.volley_size()
			layout_pat.count = mini(int(layout_pat.count) + 1, Pattern.MAX_VOLLEY)
			var next_bolts: int = layout_pat.volley_size()
			damage *= (float(prev_bolts) * 1.2) / float(next_bolts)
			_note_micro("loose_trigger", {"weapon": weapon, "sparks": spark_count + 1})
		if _has_micro_mutation("long_barrel") or _has_micro_mutation("horizon_optic"):
			_range_ping(ball, forward, reach, damage)
	var layout: Array = layout_pat.layout(forward, volleys)
	var shot: int = _shot_bits() if source == "weapon" else 0
	var ricochet_carve: bool = source == "weapon" and ctx.player.state.carving and _has_cross_synergy("ricochet_canyon")
	var rc_row: Dictionary = Synergies.cross_system_row("ricochet_canyon") if ricochet_carve else {}
	var sixth_hot: bool = source == "weapon" and weapon == Weapons.RAPID_LASER and bool(shot_desc.get("sixth_hot", false))
	var pike := _pike_press(source)
	var fired := layout.size()
	var p_vel: Vector3 = ctx.player.state.velocity
	var delivery := String(feel.delivery_mode) if use_bal else WeaponFeelProfile.DELIVERY_STANDARD
	var pair_id := 0
	if use_bal and (delivery == WeaponFeelProfile.DELIVERY_PINCH or (delivery == WeaponFeelProfile.DELIVERY_CRESCENT and shot_kind == WeaponDriver.SHOT_BEAT_3)):
		_pinch_seq += 1
		pair_id = _pinch_seq
	if pike.get("ring", false):
		effects.ring(muzzle, PIKE_RING_RADIUS, Palette.COPPER)
	var guns: Bolts = bolts
	if pike.get("fuse", false):
		var centre: Dictionary = layout[0]
		for entry in layout:
			if entry["centre"]:
				centre = entry
				break
		var fused := pike_bolt(_bolt_record(weapon, p, {"dir": forward, "centre": true, "phase": centre["phase"]}, muzzle, reach, damage, source, shot),
			layout.size(), _pike_row())
		fused["knock"] = float(fused["knock"]) * knock_mult
		if extra_pierce > 0:
			fused["pierce"] = int(fused["pierce"]) + extra_pierce
		if chain_bonus > 0 and not no_chain:
			fused["chain_jumps"] = int(fused["chain_jumps"]) + chain_bonus
			fused["chain_range"] = float(fused["chain_range"]) + chain_range_bonus
		if no_chain:
			fused["chain_jumps"] = 0
		if source == "weapon" and shot_desc.has("charge"):
			fused["charge"] = float(shot_desc["charge"])
		if pierce_chip:
			fused["pierce_chip"] = true
		if breaks_props:
			fused["breaks_props"] = true
			fused["prop_break_radius"] = 2.2
		if ricochet_carve:
			_stamp_ricochet_canyon(fused, rc_row)
		if sixth_hot:
			_stamp_rivet_sixth_hot(fused)
		if use_bal:
			stamp_ballistic_bolt(fused, feel, shot_desc, p_vel, muzzle.distance_to(point))
		_evolve_record(fused, p)
		bolts.fire(fused)
		fired = 1
		_pike_cue()
	elif use_bal and delivery == WeaponFeelProfile.DELIVERY_CRESCENT:
		var sweeps: Array[float] = [cant_sign] if shot_kind != WeaponDriver.SHOT_BEAT_3 else [-1.0, 1.0]
		fired = sweeps.size()
		var split_dmg := damage / float(sweeps.size())
		var aim_dist := clampf(ball.distance_to(point), float(feel.arc_r_start_m) + 1.0, reach)
		for sw_sign: float in sweeps:
			var rec := _bolt_record(weapon, p, {"dir": forward, "centre": true, "phase": 0.0}, ball, reach, split_dmg, source, shot)
			rec["knock"] = float(rec["knock"]) * knock_mult
			if extra_pierce > 0:
				rec["pierce"] = int(rec["pierce"]) + extra_pierce
			if pierce_chip:
				rec["pierce_chip"] = true
			if breaks_props:
				rec["breaks_props"] = true
				rec["prop_break_radius"] = 2.4
			stamp_ballistic_bolt(rec, feel, shot_desc, p_vel, muzzle.distance_to(point))
			rec["shape_mode"] = "crescent"
			rec["arc_start_deg"] = float(feel.arc_start_deg) * float(sw_sign)
			rec["arc_end_deg"] = float(feel.arc_end_deg) * float(sw_sign)
			rec["arc_r_start"] = float(feel.arc_r_start_m)
			rec["arc_r_end"] = maxf(float(feel.arc_r_end_m) * range_mult, aim_dist)
			rec["arc_cant_deg"] = float(feel.cant_alt_deg) * float(sw_sign)
			rec["radius"] = float(rec["radius"]) * 1.15
			if pair_id > 0:
				rec["pinch_pair_id"] = pair_id
				rec["pinch_bonus_mult"] = float(feel.pinch_bonus_mult)
			guns.fire(rec)
	elif use_bal and delivery == WeaponFeelProfile.DELIVERY_PINCH:
		var focus_d := minf(muzzle.distance_to(point), float(feel.pinch_range_m.y))
		var idx := 0
		for entry: Dictionary in layout:
			# Both bolts of the pair meet on the crosshair, so neither keeps the fan's own angle.
			var rec := _bolt_record(weapon, p, {"dir": forward, "centre": entry["centre"], "phase": entry["phase"]}, muzzle, reach, damage, source, shot)
			rec["knock"] = float(rec["knock"]) * knock_mult
			if extra_pierce > 0:
				rec["pierce"] = int(rec["pierce"]) + extra_pierce
			if chain_bonus > 0 and not no_chain:
				rec["chain_jumps"] = int(rec["chain_jumps"]) + chain_bonus
				rec["chain_range"] = float(rec["chain_range"]) + chain_range_bonus
			if no_chain:
				rec["chain_jumps"] = 0
			if pierce_chip:
				rec["pierce_chip"] = true
			if breaks_props:
				rec["breaks_props"] = true
				rec["prop_break_radius"] = 2.2
			if ricochet_carve:
				_stamp_ricochet_canyon(rec, rc_row)
			stamp_ballistic_bolt(rec, feel, shot_desc, p_vel, muzzle.distance_to(point))
			var side_sign := -1.0 if (idx % 2) == 0 else 1.0
			rec["shape_mode"] = "pinch"
			rec["pinch_side"] = side_sign
			rec["pinch_offset_m"] = float(feel.pinch_offset_m)
			rec["pinch_focus_m"] = focus_d
			rec["braid_amp"] = float(feel.braid_amp) * (0.25 if shot_kind in [WeaponDriver.SHOT_PHASE_SNAP, WeaponDriver.SHOT_SHORT_CIRCUIT] else 1.0)
			rec["braid_hz"] = float(feel.braid_hz)
			rec["pinch_pair_id"] = pair_id
			rec["pinch_bonus_mult"] = float(feel.pinch_bonus_mult)
			guns.fire(rec)
			idx += 1
	else:
		for entry in layout:
			var rec := _bolt_record(weapon, p, entry, muzzle, reach, damage, source, shot)
			rec["knock"] = float(rec["knock"]) * knock_mult
			if extra_pierce > 0:
				rec["pierce"] = int(rec["pierce"]) + extra_pierce
			if chain_bonus > 0 and not no_chain:
				rec["chain_jumps"] = int(rec["chain_jumps"]) + chain_bonus
				rec["chain_range"] = float(rec["chain_range"]) + chain_range_bonus
			if no_chain:
				rec["chain_jumps"] = 0
			if source == "weapon" and shot_desc.has("charge"):
				rec["charge"] = float(shot_desc["charge"])
			if pierce_chip:
				rec["pierce_chip"] = true
			if breaks_props:
				rec["breaks_props"] = true
				rec["prop_break_radius"] = 2.2
			if ricochet_carve:
				_stamp_ricochet_canyon(rec, rc_row)
			if sixth_hot:
				_stamp_rivet_sixth_hot(rec)
			if use_bal:
				stamp_ballistic_bolt(rec, feel, shot_desc, p_vel, muzzle.distance_to(point))
			guns.fire(rec)
	if use_bal:
		var _kick := apply_weapon_recoil(feel, forward, shot_desc)
	if sixth_hot:
		var hfx = _hero_fx()
		if hfx != null:
			hfx.add_rivet_hot_tracer(muzzle, aim["to"])
		effects.beam(muzzle, aim["to"], Palette.COPPER, 0.16)
	if ricochet_carve:
		_note_cross("ricochet_canyon", {"extra_bounces": int(rc_row.get("extra_bounces", 2)), "bolts": fired})
	if source == "weapon" and breaks_props and weapon == Weapons.CLAW_SWEEP:
		ctx.break_props(muzzle + forward * (reach * 0.5), reach * 0.5, weapon)
	var beat3_lunge := false
	if source == "weapon" and weapon == Weapons.CLAW_SWEEP and shot_kind == WeaponDriver.SHOT_BEAT_3:
		var tarn_claw = get_node_or_null("TarnClaw")
		if tarn_claw != null and tarn_claw.has_method("trigger_beat3_lunge"):
			tarn_claw.trigger_beat3_lunge(forward)
			beat3_lunge = true
	if rake_follows(source, ctx.player.abilities.cap(AbilityState.WEAPON, "mutation", "")):
		_rakes.append({"at": _clock + RAKE_DELAY, "weapon": weapon, "forward": forward,
			"damage": p.damage * _damage_mod(weapon), "volley": volleys})
	if relic_swaps != null: relic_swaps.on_weapon_fire(weapon, source, shot_desc, muzzle, forward, reach, damage)
	volleys += 1
	last_shot = {"weapon_id": weapon, "from": muzzle, "to": aim["to"], "point": point,
		"blocked": aim["blocked"], "bolts": fired, "volley": volleys, "sprung": sprung, "fused": pike.get("fuse", false),
		"kind": shot_kind, "pierce_chip": pierce_chip,
		"beat": int(shot_desc.get("beat", 0)), "knock_mult": knock_mult, "breaks_props": breaks_props,
		"sixth_hot": sixth_hot, "instant_charge": bool(shot_desc.get("instant_charge", false)),
		"beat3_lunge": beat3_lunge, "overcharge": bool(shot_desc.get("overcharge", false)),
		"misfire": bool(shot_desc.get("misfire", false)), "heat_seam": bool(shot_desc.get("heat_seam", false)),
		"phase_snap": bool(shot_desc.get("phase_snap", false)), "short_circuit": bool(shot_desc.get("short_circuit", false))}
	ctx.events.shot_fired.emit(weapon, muzzle, aim["to"])


func _pike_row() -> Dictionary:
	var build = ctx.build if ctx != null else null
	var held = build.get("effects") if build != null else null
	return held.pike_fuse() if held != null and held.has_method("pike_fuse") else {}


func _pike_press(source: String) -> Dictionary:
	if source != "weapon":
		return {}
	var row := _pike_row()
	if row.is_empty():
		_pike_count = 0
		_clear_buff("pike")
		return {}
	var step := pike_advance(_pike_count, _pike_last, _clock, row)
	_pike_count = int(step["count"])
	_pike_last = _clock
	if _pike_count > 0:
		_post_buff("pike", {"icon": "pike", "tone": Palette.AMBER, "kind": BuffLedger.KIND_COUNT,
			"stacks": _pike_count, "max_stacks": maxi(1, int(row.get("every", 6)) - 1)})
	else:
		_clear_buff("pike")
	return step


static func pike_advance(count: int, last: float, now: float, row: Dictionary) -> Dictionary:
	var every := int(row.get("every", 6))
	var n := 0 if now - last >= float(row.get("idle_s", 3.0)) else count
	n += 1
	var fuse := n >= every
	return {"count": 0 if fuse else n, "ring": n == every - 1, "fuse": fuse}


static func pike_bolt(record: Dictionary, volley_size: int, row: Dictionary) -> Dictionary:
	var out := record.duplicate()
	var one: float = float(record["damage"])
	out["damage"] = minf(one * volley_size, one * float(row.get("cap_mult", 6.0)))
	out["max_dist"] = float(record["max_dist"]) * float(row.get("range_mult", 1.25))
	out["radius"] = float(record["radius"]) * PIKE_RADIUS_MULT
	out["width_scale"] = float(record.get("width_scale", 1.0)) * PIKE_RADIUS_MULT
	out["color"] = ShotBits.TABLE["pierce"]["color"]
	out["bits"] = fused_bits(int(record.get("bits", 0)))
	return out


static func fused_bits(bits: int) -> int:
	var pierce := ShotBits.bit("pierce")
	if ShotBits.has(bits, pierce):
		return bits
	if ShotBits.count(bits) >= ShotBits.MAX_SHOT_BITS:
		for i in range(ShotBits.NAMES.size() - 1, -1, -1):
			var b := ShotBits.bit(ShotBits.NAMES[i])
			if ShotBits.has(bits, b):
				bits = ShotBits.without(bits, b)
				break
	return ShotBits.union(bits, pierce)


func _audio() -> Variant:
	var presentation = ctx.root.get("presentation") if ctx != null and ctx.root != null else null
	return presentation.get("audio") if presentation != null else null


func _pike_cue() -> void:
	var audio = _audio()
	if audio != null:
		audio.play("shot_pierce", 0.0, 1.0, "SFX", String(ShotBits.TABLE["pierce"]["sound"]))


# The ram went through a machine: its own look and its own low clang, so it is not one more knock.
func _on_ran_through(body: Node3D) -> void:
	if not ctx.player.gun_silent():
		return
	var way: Vector3 = ctx.player.planar_velocity().normalized()
	effects.bow_wave(body.global_position, way if way != Vector3.ZERO else _flat_aim(), Weapons.RAM_WAVE, ClassDef.RIVET_COLOR, Palette.LEDGER_CREAM)
	var audio = _audio()
	if audio != null:
		audio.play("enemy_struck", 2.0, 0.72, "SFX", Weapons.RAM_SOUND)


func _verb(effect_id: String) -> Dictionary:
	var build = ctx.build if ctx != null else null
	var held = build.get("effects") if build != null else null
	return held.verb_row(effect_id) if held != null and held.has_method("verb_row") else {}


func leash_scale() -> float:
	var row := _verb("line_leash")
	return maxf(1.0, float(row.get("load_mult", 1.0))) if not row.is_empty() else 1.0


func _weapon_hit() -> float:
	var weapon := active_weapon()
	var p: Resource = _patterns.get(weapon)
	return p.damage * _damage_mod(weapon) if p != null else 0.0


func _lay_strip(item: String, from: Vector3, to: Vector3, width: float, damage: float, life: float, knock: float) -> Dictionary:
	_verb_serial += 1
	var shape: Dictionary = ctx.player.my_strike({"kind": "line", "from": from, "to": to, "width": width})
	if life < TICKED_LIFE_S:
		shape.erase("ticks")
	var strip := {"item": item, "layer": "verb_strip_%d" % _verb_serial, "damage": damage, "knock": knock,
		"until": _clock + life, "struck": {}, "hits": 0, "source": "item_proc", "bits": 0,
		"shape": shape}
	ctx.player.indicator.set_shape(strip["layer"], strip["shape"])
	strips.append(strip)
	_strike_strip(strip)
	last_strip = strip
	return strip


func _strike_strip(strip: Dictionary, enemies = null) -> void:
	var shape: Dictionary = strip["shape"]
	var pool: Array = enemies if enemies is Array else (spatial_hash.query_segment(shape["from"], shape["to"], float(shape["width"]) * 0.5) if spatial_hash.size() > 0 else _enemies_pool())
	for enemy in pool:
		if not is_instance_valid(enemy):
			continue
		var id: int = enemy.get_instance_id()
		if strip["struck"].has(id) or enemy.is_dead() \
				or not in_line(shape["from"], shape["to"], shape["width"], enemy.global_position, _hull(enemy)):
			continue
		strip["struck"][id] = true
		strip["hits"] = int(strip["hits"]) + 1
		_hit(enemy, SYNERGY, float(strip["damage"]), enemy.global_position - Vector3(shape["from"]), float(strip["knock"]),
			"", "item_proc", "proc")


func _step_verb_items(enemies = null) -> void:
	if strips.is_empty() and _bells.is_empty():
		return
	if not strips.is_empty():
		for strip in strips.duplicate():
			if _clock >= float(strip["until"]):
				ctx.player.indicator.clear(String(strip["layer"]))
				strips.erase(strip)
			else:
				_strike_strip(strip, enemies)
	if not _bells.is_empty():
		for bell in _bells.duplicate():
			if _clock >= float(bell["at"]):
				_bells.erase(bell)
				_toll(bell, enemies)


func _clear_verb_items() -> void:
	if ctx != null and ctx.player != null and ctx.player.indicator != null:
		for record in strips + _bells:
			ctx.player.indicator.clear(String(record["layer"]))
	strips.clear()
	_bells.clear()
	_reel_hits = {}
	_reel_frame = -1
	_wake_frame = -1


func splice_rail(from: Vector3, to: Vector3, damage: float) -> int:
	return int(_lay_strip("switchyard", from, to, 2.0, damage, 4.0, 6.0).hits)


func _cross_connect() -> bool:
	var from: Vector3 = ctx.player.ball_position()
	var forward := _flat_aim()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var end: Vector3 = ctx.player.kit.anchor if ctx.player.kit.hooked else from + forward * 14.0
	_lay_strip("cross_connect", from, end, 2.4, 18.0, 3.0, 7.0)
	var mid := from.lerp(end, 0.5)
	_lay_strip("cross_connect", mid - side * 6.0, mid + side * 6.0, 2.4, 18.0, 3.0, 7.0)
	return true


func _ground_fault(at: Vector3, strength: float, _flatness: float) -> void:
	if ctx.player.kit.smash_id != "ground_fault":
		return
	for enemy in nearest_enemies(at, 10.0, 3):
		_lay_strip("ground_fault", at, enemy.global_position, 1.5, 7.0 + strength * 5.0, 1.2, 4.0)


func _on_wake_dash(dir: Vector3) -> void:
	if ctx.player.kit.movement_id == "wire_skip":
		var at: Vector3 = ctx.player.ball_position()
		_lay_strip("wire_skip", at, at + dir * 9.0, 1.6, 9.0, 1.5, 4.0)
	var row := _verb("dash_wake")
	var frame := Engine.get_physics_frames()
	if row.is_empty() or ctx.run.class_def == null or _wake_frame == frame:
		return
	_wake_frame = frame
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else _flat_aim()
	var from := _ground_under(ctx.player.ball_position())
	_lay_strip("dash_wake", from, from - flat * float(row.get("length", 4.0)), float(row.get("width", 2.0)),
		float(row.get("mult", 0.4)) * _weapon_hit(), float(row.get("life", 1.5)), float(row.get("knock", 4.0)))


func _note_reel(enemy: Node3D, dealt: float) -> void:
	var frame := Engine.get_physics_frames()
	if frame != _reel_frame:
		_reel_frame = frame
		_reel_hits = {}
	var id := enemy.get_instance_id()
	_reel_hits[id] = float(_reel_hits.get(id, 0.0)) + dealt


func _on_reel_chain(enemy: Node3D, at: Vector3, _speed: float) -> void:
	var row := _verb("reel_chain")
	if row.is_empty() or _reel_frame != Engine.get_physics_frames() or _reel_hits.is_empty():
		return
	var first: Node3D = enemy if enemy != null and is_instance_valid(enemy) else null
	var damage := float(_reel_hits.get(first.get_instance_id(), 0.0)) if first != null else float(_reel_hits.values().max())
	_reel_hits = {}
	if damage <= 0.0:
		return
	var from: Vector3 = first.global_position if first != null else at
	var mult := float(row.get("mult", 0.7))
	var next := _chain(first, from, {"damage": damage, "chain_jumps": 1, "chain_falloff": mult,
		"chain_range": float(row.get("reach", 6.0)), "color": ctx.player.class_color(), "kind": SYNERGY,
		"knock": float(row.get("knock", 6.0)), "source": "item_proc", "bits": 0}, 1.0)
	last_reel_arc = {"from": from, "damage": damage * mult, "source": "item_proc", "bits": 0, "target": next}


func _on_slam_crack(at: Vector3, strength: float, _flatness: float) -> void:
	var row := _verb("slam_crack")
	if row.is_empty() or strength < 0.05 or ctx.run.class_def == null:
		return
	var heading: Vector3 = ctx.player.planar_velocity()
	heading.y = 0.0
	heading = heading.normalized() if heading.length() > 1.0 else _flat_aim()
	var from := _ground_under(at)
	var length := float(row.get("length", 8.0))
	_lay_strip("slam_crack", from, from + heading * length, float(row.get("width", 2.5)),
		float(row.get("mult", 0.5)) * strength * punch_of("slam", Augments.SLAM_KNOCK), float(row.get("life", 0.5)),
		float(row.get("knock", 8.0)))
	for along in row.get("props", [2.0, 4.5, 7.0]):
		ctx.break_props(from + heading * minf(float(along), length), float(row.get("prop_radius", 2.5)), "faultline_cap")


func _bell_mark() -> Dictionary:
	return {"burst": last_burst}


func _ring_bell(id: String, shape: Dictionary, mark: Dictionary) -> void:
	var row := _verb("second_bell")
	if row.is_empty():
		return
	var bell := {"id": id, "at": _clock + float(row.get("delay", 1.0)), "source": "item_proc", "bits": 0,
		"knock": float(row.get("knock", 6.0)), "breaks": false}
	if shape.is_empty():
		if plate.is_empty() or String(last_card.get("card", "")) != id:
			return
		bell["mode"] = "gather"
		bell["shape"] = ctx.player.yours({"kind": "ring", "centre": plate["at"],
			"radius": Weapons.GATHER_RADIUS * float(row.get("gather_scale", 0.5))})
	else:
		if is_same(last_burst, mark["burst"]) or float(last_burst.get("damage", 0.0)) <= 0.0:
			return
		bell["mode"] = "pulse"
		bell["damage"] = float(last_burst["damage"]) * float(row.get("mult", 0.5))
		bell["limit"] = int(last_burst.get("targets", -1))
		bell["breaks"] = bool(last_burst.get("breaks_props", false))
		var drawn := {}
		for key in ["kind", "centre", "radius", "from", "to", "width", "apex", "dir", "length", "half_angle"]:
			if shape.has(key):
				drawn[key] = shape[key]
		bell["shape"] = ctx.player.yours(drawn)
	_verb_serial += 1
	bell["layer"] = "second_bell_%d" % _verb_serial
	ctx.player.indicator.set_shape(bell["layer"], bell["shape"])
	_bells.append(bell)


func _toll(bell: Dictionary, enemies = null) -> void:
	ctx.player.indicator.clear(String(bell["layer"]))
	var shape: Dictionary = bell["shape"]
	var color: Color = shape["color"]
	var hits := 0
	var pool: Array = enemies if enemies is Array else _enemies_pool()
	if bell["mode"] == "gather":
		_gather_pull(shape["centre"], float(shape["radius"]), pool)
		effects.ring(shape["centre"], float(shape["radius"]), color)
	else:
		var origin := _shape_origin(shape)
		var found: Array = []
		for enemy in pool:
			if is_instance_valid(enemy) and not enemy.is_dead() and in_shape(shape, enemy):
				found.append([enemy.global_position.distance_to(origin), enemy])
		found.sort_custom(func(a, b): return a[0] < b[0])
		var limit: int = int(bell["limit"]) if int(bell["limit"]) >= 0 else found.size()
		for pair in found.slice(0, limit):
			var enemy: Node3D = pair[1]
			if not is_instance_valid(enemy) or enemy.is_dead():
				continue
			_hit(enemy, SYNERGY, float(bell["damage"]), enemy.global_position - origin, float(bell["knock"]), "", "item_proc", "proc")
			hits += 1
		_draw_shape(shape, color)
		if bell["breaks"]:
			for blast in _shape_blasts(shape):
				ctx.break_props(blast[0], blast[1], "second_bell")
	last_bell = bell.duplicate()
	last_bell["hits"] = hits
	last_bell["rung_at"] = _clock


static func in_shape(shape: Dictionary, enemy: Node3D) -> bool:
	match String(shape.get("kind", "")):
		"ring":
			return in_ring(shape["centre"], float(shape["radius"]), enemy)
		"line":
			return in_line(shape["from"], shape["to"], float(shape["width"]), enemy.global_position, _hull(enemy))
		"cone":
			var flat: Vector3 = enemy.global_position - Vector3(shape["apex"])
			flat.y = 0.0
			var hull := _hull(enemy)
			var reach := flat.length()
			if reach - hull > float(shape["length"]) * (1.0 + AbilityState.FORGIVENESS):
				return false
			if reach <= hull:
				return true
			var dir: Vector3 = shape["dir"]
			var off := acos(clampf((flat / reach).dot(Vector3(dir.x, 0.0, dir.z).normalized()), -1.0, 1.0))
			return off <= float(shape["half_angle"]) * (1.0 + AbilityState.FORGIVENESS) + atan2(hull, reach)
	return false


static func _shape_origin(shape: Dictionary) -> Vector3:
	match String(shape.get("kind", "")):
		"line":
			return shape["from"]
		"cone":
			return shape["apex"]
	return shape.get("centre", Vector3.ZERO)


static func _shape_blasts(shape: Dictionary) -> Array:
	match String(shape.get("kind", "")):
		"line":
			var from: Vector3 = shape["from"]
			var to: Vector3 = shape["to"]
			var r := maxf(float(shape["width"]) * 0.5, from.distance_to(to) / 6.0)
			return [[from.lerp(to, 1.0 / 6.0), r], [from.lerp(to, 0.5), r], [from.lerp(to, 5.0 / 6.0), r]]
		"cone":
			var half := float(shape["length"]) * 0.5
			return [[Vector3(shape["apex"]) + Vector3(shape["dir"]) * half, half]]
	return [[shape["centre"], float(shape["radius"])]]


func _draw_shape(shape: Dictionary, color: Color) -> void:
	match String(shape.get("kind", "")):
		"ring":
			effects.ring(shape["centre"], float(shape["radius"]), color)
		"line":
			effects.beam(shape["from"], shape["to"], color, Effects.RING_LIFE)
		"cone":
			var apex: Vector3 = shape["apex"]
			var dir: Vector3 = shape["dir"]
			for side in [-1.0, 0.0, 1.0]:
				var edge := dir.rotated(Vector3.UP, float(shape["half_angle"]) * side)
				effects.beam(apex, apex + edge * float(shape["length"]), color, Effects.RING_LIFE)


func _ball_tier() -> int:
	var ball: PlayerBall = ctx.player
	return ball.speed_tier()


func _bolt_record(weapon: String, p: Resource, entry: Dictionary, muzzle: Vector3, reach: float, damage: float, source: String, bits := 0) -> Dictionary:
	var record := {
		"origin": muzzle, "fired_from": muzzle, "dir": entry["dir"], "speed": p.speed, "max_dist": reach,
		"damage": damage, "kind": Weapons.strike_kind(weapon), "weapon_id": weapon, "radius": p.bolt_radius,
		"knock": p.knock, "chain_jumps": p.chain_jumps, "chain_range": p.chain_range,
		"chain_falloff": p.chain_falloff, "lattice_chain_falloff": p.lattice_chain_falloff, "color": Weapons.color(weapon),
		"wave_amp": 0.0 if entry["centre"] else p.wave_amp, "wave_hz": p.wave_hz, "phase": entry["phase"],
		"pierce": p.pierce,
		"source": source,
		"bits": bits,
	}
	if source == "weapon" and record.wave_amp > 0.0 and _synergy_live("linked_spiral"):
		record.spiral_falloff = p.linked_spiral_falloff()
		if record.chain_jumps == 0:
			record.chain_jumps = 1
			record.chain_range = Pattern.TRANSFORMERS.chain_arc.min.chain_range
			record.chain_falloff = record.spiral_falloff
	if source == "weapon":
		record["ball_tier"] = _ball_tier()
		record["width_scale"] = ROLL_SHOT_WIDTH[_ball_tier()]
	_evolve_record(record, p)
	if orbitals != null:
		orbitals.stamp_bolt(record, p)
	return record


func _evolve_record(record: Dictionary, p: Resource) -> void:
	if String(record.get("source", "")) != "weapon":
		return
	if _has_grapeshot:
		record["split_angle_deg"] = GRAPESHOT_ANGLE_DEG
		record["split_knock"] = maxf(float(p.knock), Augments.SLAM_KNOCK * GRAPESHOT_KNOCK_SHARE)
	if _has_hoar and (int(p.pierce) > 0 or ShotBits.has(int(record.get("bits", 0)), ShotBits.bit("pierce"))):
		record["hoar"] = true
		record["hoar_spared"] = []


func _synergy_live(id: String) -> bool:
	return ctx != null and ctx.build != null and ctx.build.has_transformer(id)


func _evolution_live(part_id: String) -> bool:
	return ctx != null and ctx.run != null and Synergies.evolved_live(part_id, ctx.run.parts)


func _field() -> Variant:
	var build = ctx.build if ctx != null else null
	return build.get("field") if build != null else null


func _on_bolt_flight(bolt: Dictionary, from: Vector3, to: Vector3) -> bool:
	_last_flight_breaks_props = bool(bolt.get("breaks_props", false)) and String(bolt.get("source", "")) == "weapon"
	_last_flight_break_radius = float(bolt.get("prop_break_radius", 2.2))
	_last_flight_weapon = String(bolt.get("weapon_id", "weapon"))
	var told: Callable = ctx.shot_passed
	if told.is_valid() and String(bolt.get("source", "")) == "weapon":
		told.call(from, to)
	_shoot_crowd(bolt, from, to)
	if not bool(bolt.get("hoar", false)) or String(bolt.get("source", "")) != "weapon":
		return false
	var field = _field()
	if field == null or field.slab_count() < 1:
		return false
	var burst: Dictionary = field.detonate_crossed_slabs(from, to, bolt["dir"], ctx.player.ball_position(), BallTuning.RADIUS,
		"item_proc", bolt.get("hoar_spared", []))
	return int(burst["detonated"]) > 0


# The horde's light machines have no body a bolt could meet. It goes through one and is spent on the next, a piercing
# one goes on.
func _shoot_crowd(bolt: Dictionary, from: Vector3, to: Vector3) -> void:
	var crowd: Callable = ctx.crowd_shot
	if not crowd.is_valid():
		return
	var had := int(bolt.get("crowd_left", CROWD_PER_BOLT + int(bolt.get("pierce", 0))))
	var met: int = crowd.call(from, to, float(bolt["radius"]), had)
	if met == 0:
		return
	var left := had - met
	bolt["crowd_left"] = left
	if left <= 0:
		bolt["max_dist"] = bolt["travelled"]


## A nip of the horde's light machines at a ball that has lost its speed. It never throws the ball and holds back no
## blow of a full machine. It wears the ball down to NIP_LEAVES of its health and no further: the heavy ones kill.
func crowd_nips(health: float, from: Vector3) -> void:
	var run: Object = ctx.run
	if ctx.run.hp <= ctx.run.max_hp * NIP_LEAVES:
		return
	if blows_live() and not AttackBudget.at_peace() and not run.call(&"shielded"):
		run.call(&"damage", health, "horde", {"from": from})


func _hoar_patch(bolt: Dictionary, at: Vector3, point: Vector3) -> void:
	var field = _field()
	if field == null:
		return
	var slab: Dictionary = field.frost_patch(at, HOAR_FROST_RADIUS, "item_proc")
	effects.frost_flash(point)
	if not slab.is_empty() and bolt.get("hoar_spared") is Array:
		(bolt["hoar_spared"] as Array).append(int(slab["id"]))


func _on_fault_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if strength < 0.05 or not ctx.flow.in_play() or not _has_fault:
		return
	_aftershocks.append({"at": at, "radius": float(ctx.player.slam_radius()), "damage": fault_damage(strength, heft()),
		"born": _clock, "due": _clock + FAULT_DELAY})
	_draw_aftershock()


static func fault_damage(strength: float, pilot_heft: float) -> float:
	return Dunk.slam_damage(Augments.SLAM_KNOCK * strength, STRIKE_DAMAGE["slam"], pilot_heft) * FAULT_DAMAGE


func _tick_aftershocks() -> void:
	if _aftershocks.is_empty():
		return
	var due: Array = []
	var waiting: Array = []
	for shock in _aftershocks:
		if float(shock["due"]) <= _clock:
			due.append(shock)
		else:
			waiting.append(shock)
	_aftershocks = waiting
	for shock in due:
		_aftershock(shock)
	_draw_aftershock()


func _aftershock(shock: Dictionary) -> void:
	var at: Vector3 = shock["at"]
	var radius: float = shock["radius"]
	effects.shockwave(at, radius, ctx.player.class_color())
	var candidates := spatial_hash.query_radius(at, radius, 2.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var reach: float = enemy.global_position.distance_to(at)
		if reach > radius:
			continue
		if enemy.has_method("flash"):
			enemy.flash()
		strike(enemy, SYNERGY, float(shock["damage"]) * (1.0 - reach / radius), "", "item_proc")
	var field = _field()
	if field != null:
		field.shatter_slabs_in_ring(at, radius, "item_proc")
	ctx.break_props(at, radius, "fault_hammer")


static func _fault_layer(index: int) -> String:
	return FAULT_LAYER if index == 0 else "%s_%d" % [FAULT_LAYER, index]


func _draw_aftershock() -> void:
	var indicator = ctx.player.indicator
	for i in _aftershocks.size():
		var shock: Dictionary = _aftershocks[i]
		indicator.set_shape(_fault_layer(i), ctx.player.yours({"kind": "ring", "centre": shock["at"], "radius": shock["radius"],
			"fill": clampf((_clock - float(shock["born"])) / FAULT_DELAY, 0.0, 1.0)}))
	for i in range(_aftershocks.size(), _fault_layer_count):
		indicator.clear(_fault_layer(i))
	_fault_layer_count = _aftershocks.size()


func _clear_aftershocks() -> void:
	_aftershocks.clear()
	if ctx != null and ctx.player != null and ctx.player.indicator != null:
		for i in _fault_layer_count:
			ctx.player.indicator.clear(_fault_layer(i))
	_fault_layer_count = 0


static func rake_follows(source: String, mutation: String) -> bool:
	return source == "weapon" and mutation == "claw_rake"


func _tick_rakes() -> void:
	var waiting: Array = []
	for rake in _rakes:
		if float(rake["at"]) > _clock:
			waiting.append(rake)
		else:
			_rake_return(rake)
	_rakes = waiting


func _rake_return(rake: Dictionary) -> void:
	var weapon: String = rake["weapon"]
	if not _patterns.has(weapon):
		return
	var p: Resource = _patterns[weapon]
	var forward: Vector3 = rake["forward"]
	var muzzle: Vector3 = ctx.player.ball_position() + forward * MUZZLE
	var reach: float = p.range_m * ctx.tuning.mod("weapon_range")
	var damage: float = float(rake["damage"]) * RAKE_DAMAGE
	var up_hint := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	var right := forward.cross(up_hint).normalized()
	var up := right.cross(forward).normalized()
	for entry in p.layout(forward, int(rake.get("volley", volleys))):
		var dir: Vector3 = entry["dir"]
		var mirrored := (forward * dir.dot(forward) - right * dir.dot(right) + up * dir.dot(up)).normalized()
		var bolt := _bolt_record(weapon, p, {"dir": mirrored, "centre": entry["centre"], "phase": PI - float(entry["phase"])},
			muzzle, reach, damage, "item_proc")
		bolt["wave_hz"] = -float(p.wave_hz)
		bolt["bits"] = 0
		bolts.fire(bolt)


static func _did_something(judged: Dictionary) -> bool:
	var dealt: float = judged.get("dealt", 0.0)
	var gain: float = judged.get("gain", 0.0)
	return not judged.get("futile", false) and (dealt > 0.0 or gain > 0.0)


func _on_bolt_hit(bolt: Dictionary, enemy: Node3D, point: Vector3, part := "") -> void:
	if bool(bolt.get("tally_slug", false)) and int(bolt.get("pierce", 0)) <= 0:
		return
	effects.spark(point, bolt["color"])
	var from: Vector3 = enemy.global_position
	var damage: float = bolt["damage"]
	var pair_id := int(bolt.get("pinch_pair_id", 0))
	if pair_id > 0:
		var eid := enemy.get_instance_id()
		var prev: Variant = _pinch_hits.get(pair_id)
		if prev is Dictionary and int(prev.get("enemy_id", 0)) == eid and (_clock - float(prev.get("at", -INF))) <= 0.15:
			damage *= float(bolt.get("pinch_bonus_mult", 1.25))
			var _paired := _pinch_hits.erase(pair_id)
			var sparks: Effects = effects
			sparks.ring(point, 1.4, Palette.ARC)
			sparks.spark(point + Vector3.UP * 0.4, Palette.ARC)
		else:
			_pinch_hits[pair_id] = {"enemy_id": eid, "at": _clock}
			if _pinch_hits.size() > 24:
				_pinch_hits.clear()
	if bolt["kind"] == "claw":
		var id := enemy.get_instance_id()
		if float(_clamped.get(id, -INF)) > _clock:
			damage *= Weapons.CLAMP_BONUS
		else:
			_clamped.erase(id)
	var acts := int(bolt.get("acts", 0))
	if ShotBits.has(int(bolt.get("bits", 0)), ShotBits.bit("heat")):
		var heat := _heat(enemy, point)
		damage *= float(heat["mult"])
		if heat["lit"] or heat["bonus"]:
			acts = ShotBits.union(acts, ShotBits.bit("heat"))
	var pull_plan := _pull_plan(enemy, bolt) if Bolts.bit_ready(bolt, "pull") else {}
	var hit_knock := 0.0 if not pull_plan.is_empty() else float(bolt["knock"])
	var long_barrel_stagger := false
	if String(bolt.get("source", "")) == "weapon" and _has_micro_mutation("long_barrel"):
		var lb_row := _micro_row("long_barrel")
		var origin_pt: Vector3 = Vector3(bolt.get("fired_from", bolt["origin"]))
		var hit_dist := maxf(point.distance_to(origin_pt), float(bolt.get("travelled", 0.0)))
		if hit_dist > float(lb_row.get("min_range_m", 20.0)):
			hit_knock *= 1.0 + float(lb_row.get("knock_bonus", 0.15))
			long_barrel_stagger = true
			_note_micro("long_barrel", {"dist": hit_dist, "knock": hit_knock})
	var chip := Weapons.PIERCE_CHIP if bool(bolt.get("pierce_chip", false)) else CHIP
	var element := "frost" if bool(bolt.get("hoar", false)) else ("heat" if ShotBits.has(acts, ShotBits.bit("heat")) else "")
	var face: Vector3 = (enemy as EnemyBase).armour_at(point, bolt["dir"]) if enemy is EnemyBase else point
	bolt["face"] = face
	var feels: bool = not (enemy is EnemyBase and (enemy as EnemyBase).hit_is_futile({}))
	_judged = {}
	_hit(enemy, bolt["kind"], damage, bolt["dir"], hit_knock, part, bolt.get("source", "weapon"), "", chip, face, element)
	var shred_bonus := float(bolt.get("pierce_plating_shred_bonus", 1.0))
	if shred_bonus > 1.001 and bool(bolt.get("pierce_chip", false)) and is_instance_valid(enemy) and not _is_down(enemy) and plating_of(enemy) > 0.0:
		_add_shred(enemy, damage * (shred_bonus - 1.0) * 0.25)
	if bolt.has("charge") and is_instance_valid(enemy) and enemy is EnemyBase:
		(enemy as EnemyBase).deepen_shot(float(bolt["charge"]))
	if _did_something(_judged) and String(bolt.get("source", "weapon")) == "weapon":
		var flying: Bolts = bolts
		flying.tick(bolt, face)
	if feels and String(bolt.get("source", "weapon")) == "weapon" and is_instance_valid(enemy) and enemy is EnemyBase:
		effects.strike("metal", face, bolt["dir"], Vector3.ZERO, float(EventKinds.force_class((enemy as EnemyBase).weight)["chips"]),
			float((EventKinds.SHOT_FORCE.get(bolt["kind"], {}) as Dictionary).get("sparks", 1.0)) * (1.0 + float(bolt.get("charge", 0.0))) * float(bolt.get("width_scale", 1.0)), Bolts.spark_tone(bolt))
	if String(bolt.get("source", "weapon")) == "weapon":
		ctx.player.feed_sprint()
	if long_barrel_stagger and is_instance_valid(enemy) and not enemy.is_dead() and enemy.has_method("react"):
		enemy.react("stagger", bolt["dir"], true)
	if bool(bolt.get("breaks_props", false)) and String(bolt.get("source", "")) == "weapon":
		ctx.break_props(point, float(bolt.get("prop_break_radius", 2.2)), String(bolt.get("weapon_id", "weapon")))
	if bool(bolt.get("hoar", false)) and String(bolt.get("source", "")) == "weapon":
		_hoar_patch(bolt, from, point)
	if not pull_plan.is_empty() and is_instance_valid(enemy) and not enemy.is_dead():
		enemy.knock(pull_plan["dir"], float(pull_plan["force"]))
		acts = ShotBits.union(acts, ShotBits.bit("pull"))
		_check_gravity_ledger(enemy.global_position, [enemy])
	_bit_tell(acts, bolt, point)
	if bool(bolt.get("sixth_hot", false)) and not bool(bolt.get("sixth_hot_ricocheted", false)):
		_resolve_rivet_armor_ricochet(bolt, enemy, point, part)
	if bolt["chain_jumps"] > 0:
		_chain(enemy, from, bolt)
	if int(bolt.get("live_mark_jumps", 0)) > 0 and feels:
		_mark_or_next(enemy, point, int(bolt["live_mark_jumps"]), LIVE_MARK_SECONDS)
	if orbitals != null:
		orbitals.on_bolt_hit(bolt, enemy, point, part)


# What the face a shot met is made of, for what flies off it.
func _stuff_of(collider: Object, at: Vector3, normal: Vector3) -> String:
	var node := collider as Node
	if node == null or ctx == null:
		return ""
	if node.has_meta("destructible_id") and ctx.destructibles != null and is_instance_valid(ctx.destructibles):
		return ctx.destructibles.stuff_of(String(node.get_meta("destructible_id")))
	if normal.y < STEEP_FACE:
		return "rock"
	return _stuff_under(at)


# What a charge lies against: a standing piece, water, or the ground.
func _stuff_under(at: Vector3) -> String:
	if ctx == null or ctx.terrain == null:
		return ""
	if ctx.destructibles != null and is_instance_valid(ctx.destructibles):
		var piece: String = ctx.destructibles.stuff_near(at, STUFF_REACH)
		if piece != "":
			return piece
	var under: Dictionary = ctx.terrain.material_at(at)
	if under.is_empty() or absf(at.y - float(under["surface_y"])) > STUFF_REACH:
		return ""
	match String(under["material"]):
		"water":
			return "water"
		"concrete":
			return "rock"
	return "sand"


func _on_bolt_bounce(bolt: Dictionary, at: Vector3) -> void:
	if bool(bolt.get("sixth_hot", false)) and not bool(bolt.get("sixth_hot_ricocheted", false)):
		_resolve_rivet_wall_ricochet(bolt, at)
		return
	if bool(bolt.get("skipped", false)):
		var trail: Effects = effects
		trail.spark(at, bolt["color"])
	_bit_tell(ShotBits.bit("bounce"), bolt, at)
	if orbitals != null:
		orbitals.on_bolt_bounce(bolt, at)


func _on_bolt_end(bolt: Dictionary, at: Vector3, _reason: String) -> void:
	if bool(bolt.get("tally_slug", false)) and tally != null:
		var _stamped := tally.resolve_stamp_impact(at, bolt)
		return
	if bool(bolt.get("cannon_mortar", false)):
		var rad := float(bolt.get("mortar_radius", 2.8))
		var dmg := float(bolt.get("mortar_damage", 0.0))
		var sparks: Effects = effects
		sparks.ring(at, rad, ClassDef.CANNON_COLOR)
		sparks.spark(at + Vector3.UP * 0.4, Palette.SAND)
		if dmg > 0.0:
			for enemy: Node3D in get_tree().get_nodes_in_group("enemy"):
				if not is_instance_valid(enemy) or _is_down(enemy):
					continue
				if (enemy.global_position - at).length() - _hull(enemy) <= rad:
					_hit(enemy, "cannon", dmg, enemy.global_position - at, float(bolt.get("knock", 6.0)), "", String(bolt.get("source", "weapon")))


static func hit_tell(acts: int) -> String:
	var tells := ShotBits.tells(acts)
	return String(tells[0]["sound"]) if not tells.is_empty() else ""


func _bit_tell(acts: int, bolt: Dictionary, point: Vector3) -> void:
	var sound := hit_tell(acts)
	if sound == "":
		return
	var bit_name := String(ShotBits.names(acts)[0])
	effects.bit_hit(bit_name, point, bolt["dir"], _bit_aim(bit_name, bolt, point),
		float(bolt.get("split_angle_deg", Bolts.SPLIT_ANGLE_DEG)))
	var presentation = ctx.root.get("presentation") if ctx != null and ctx.root != null else null
	var audio = presentation.get("audio") if presentation != null else null
	if audio != null:
		audio.play("shot_" + String(ShotBits.names(acts)[0]), 0.0, 1.0, "SFX", sound)


func _bit_aim(bit_name: String, bolt: Dictionary, point: Vector3) -> Vector3:
	if bit_name == "pull" and ctx != null and ctx.player != null:
		return ctx.player.ball_position() - point
	if bit_name == "bounce":
		var normal: Vector3 = bolt.get("origin", point) - point
		if normal.length_squared() > 0.000001:
			return -(bolt["dir"] as Vector3).bounce(normal.normalized())
	return Vector3.ZERO


func _pull_plan(enemy: Node3D, bolt: Dictionary) -> Dictionary:
	var nth := int(bolt.get("pulled", 0))
	bolt["pulled"] = nth + 1
	if not is_instance_valid(enemy) or enemy.is_dead():
		return {}
	var force := pull_force(heft(), Grip.heft_of(enemy), nth)
	var toward: Vector3 = ctx.player.ball_position() - enemy.global_position
	toward.y = 0.0
	if force <= 0.0 or toward.length() < 0.01:
		return {}
	return {"dir": toward.normalized(), "force": force}


static func pull_force(pilot_heft: float, body_heft: float, nth: int) -> float:
	if body_heft == INF or body_heft > pilot_heft:
		return 0.0
	return PULL_KNOCK * minf(pilot_heft / maxf(body_heft, 0.01), PULL_RATIO_CAP) * pow(PULL_FALLOFF, nth)


func _shot_bits() -> int:
	var build = ctx.build if ctx != null else null
	return int(build.shot_bits()) if build != null and build.has_method("shot_bits") else 0


func _heat(enemy: Node3D, point: Vector3) -> Dictionary:
	var hit := heat_hit(_heated, enemy.get_instance_id(), _clock)
	if hit["lit"] or hit["bonus"]:
		var radius = enemy.get("radius")
		effects.ring(point, (float(radius) if radius != null else 1.0) + (0.6 if hit["bonus"] else 0.3), ShotBits.TABLE["heat"]["color"])
	return hit


func heated(enemy: Node3D) -> bool:
	return float(_heated.get(enemy.get_instance_id(), {}).get("glow", -INF)) > _clock


static func heat_hit(state: Dictionary, id: int, now: float) -> Dictionary:
	var entry: Dictionary = state.get(id, {"glow": -INF, "ready": -INF})
	var glowing := float(entry["glow"]) > now
	var bonus := glowing and now >= float(entry["ready"])
	if bonus:
		entry["ready"] = now + HEAT_GLOW
	entry["glow"] = now + HEAT_GLOW
	state[id] = entry
	return {"mult": HEAT_BONUS if bonus else 1.0, "lit": not glowing, "bonus": bonus}


func deal_proc_hit(enemy: Node3D, kind: String, damage: float, direction: Vector3, knock: float, part := "", source := "item_proc", impact := "", chip := CHIP) -> void:
	if door.in_pass():
		if _draining_procs:
			return
		_deferred_procs.append({"enemy": enemy, "kind": kind, "damage": damage, "direction": direction,
			"knock": knock, "part": part, "source": source, "impact": impact, "chip": chip, "hand": _by_hand})
		return
	_hit(enemy, kind, damage, direction, knock, part, source, impact, chip)


func _step_deferred_procs() -> void:
	if _deferred_procs.is_empty():
		return
	if ctx != null and ctx.run != null and not ctx.run.alive():
		_deferred_procs.clear()
		return
	var batch := _deferred_procs
	_deferred_procs = []
	_draining_procs = true
	for entry in batch:
		var enemy = entry["enemy"]
		if DamageDoor.dead(enemy):
			continue
		_by_hand = entry["hand"]
		_hit(enemy, entry["kind"], float(entry["damage"]), entry["direction"], float(entry["knock"]),
			entry["part"], entry["source"], entry["impact"], float(entry["chip"]))
	_by_hand = false
	_draining_procs = false


func horde_active() -> bool:
	return spatial_hash.size() > HORDE_NEAR_CAP


func nearest_enemies(at: Vector3, reach: float, limit: int, exclude: Array = []) -> Array[Node3D]:
	if spatial_hash.size() > 0:
		return spatial_hash.query_nearest_k(at, reach, limit, exclude)
	return SpatialHash.nearest_in(get_tree().get_nodes_in_group("enemy"), at, reach, limit, exclude)


func apply_heat(enemy: Node3D, point: Vector3) -> Dictionary:
	return _heat(enemy, point)


func post_consumable_buff(buff_id: String, icon: String, tone: Color, duration_s: float) -> void:
	_post_consumable_buff(buff_id, icon, tone, duration_s)


func clear_buff(id: String) -> void:
	_clear_buff(id)


func synergy_context(extra := {}) -> Dictionary:
	return _synergy_context(extra)


func shot_bits() -> int:
	return _shot_bits()


func floor_at(at: Vector3) -> Vector3:
	return _floor_at(at)


func apply_kit_hit(enemy: Node3D, kind: String, damage: float, direction: Vector3, opts := {}) -> void:
	_hit(enemy, kind, damage, direction, float(opts.get("knock", 0.0)), String(opts.get("part", "")),
		String(opts.get("source", "")), String(opts.get("impact", "")), float(opts.get("chip", CHIP)))


func apply_ult_hit(enemy: Node3D, kind: String, damage: float, from: Vector3, landing: bool) -> float:
	return _ult_hit(enemy, kind, damage, from, landing)


func chain_from(first: Node3D, from: Vector3, bolt: Dictionary, knock_scale := 0.5) -> Node3D:
	return _chain(first, from, bolt, knock_scale)


# An enemy that stands in the stage but not in the fight: nothing aims at it, hits it or runs into it, and it does
# nothing. Every body it carries goes with it, also the one that keeps the camera out. Whoever sets it aside moves it.
func set_aside(enemy: Node3D) -> void:
	enemy.remove_from_group("enemy")
	enemy.track_movement(null)
	spatial_hash.remove(enemy)
	_enemy_group_dirty = true
	var bodies: Array = [enemy] + enemy.find_children("*", "CollisionObject3D", true, false)
	enemy.set_meta("aside_layers", bodies.map(func(body): return [body, body.collision_layer, body.collision_mask]))
	for body in bodies:
		body.collision_layer = 0
		body.collision_mask = 0
	enemy.set_physics_process(false)


func bring_back(enemy: Node3D) -> void:
	if not enemy.has_meta("aside_layers"):
		return
	var layers: Array = enemy.get_meta("aside_layers")
	enemy.remove_meta("aside_layers")
	for row in layers:
		if is_instance_valid(row[0]):
			row[0].collision_layer = row[1]
			row[0].collision_mask = row[2]
	enemy.set_physics_process(true)
	enemy.add_to_group("enemy")
	spatial_hash.insert(enemy)
	enemy.track_movement(spatial_hash)
	_enemy_group_dirty = true


func nearest_enemy(at: Vector3, reach: float, exclude := []) -> Node3D:
	var targets := nearest_enemies(at, reach, 1, exclude)
	return targets.front() if not targets.is_empty() else null


static func enemy_hull(enemy: Node3D) -> float:
	return _hull(enemy)


func flat_aim() -> Vector3:
	return _flat_aim()


func discover(id: String, at: Vector3) -> void:
	_discover(id, at)


func discover_when_known(id: String, after: String, at: Vector3) -> bool:
	var codex = _codex()
	if codex == null or not codex.known(after):
		return false
	_discover(id, at)
	return true


func sim_clock() -> float:
	return _clock


func rocket_left() -> float:
	return _rocket_left


func damage_mod(weapon: String) -> float:
	return _damage_mod(weapon)


func target_class(enemy: Node3D) -> String:
	return _target_class(enemy)


func trail_deal(enemy: Node3D, amount: float, action := "spark", source := "persistent_actor") -> float:
	return _trail_deal(enemy, amount, action, source)


func detonate_charge(charge: Dictionary, snapped := false) -> void:
	_detonate(charge, snapped)


func start_cloak() -> void:
	_start_cloak()


func boost_for(seconds: float) -> void:
	_boost(seconds)


func clamp_enemy(enemy: Node3D, seconds: float) -> void:
	_clamped[enemy.get_instance_id()] = _clock + seconds


func reel_burst(anchor: Vector3, fraction: float, mult: float) -> void:
	_reel_burst(anchor, fraction, mult)


func pattern_of(weapon: String) -> Resource:
	return _patterns.get(weapon, null)


func spawn_bolt(weapon: String, spec: Dictionary) -> Dictionary:
	var p: Resource = _patterns.get(weapon)
	return _bolt_record(weapon, p, spec["entry"], spec["muzzle"], float(spec["reach"]),
		float(spec["damage"]), String(spec.get("source", "item_proc")), int(spec.get("bits", 0)))


func register_line_skill(id: String, row: Dictionary) -> void:
	_line_skills[id] = row


func line_skill_row(id: String) -> Dictionary:
	return _line_skills.get(id, {})


func register_special(id: String, row: Dictionary) -> void:
	_specials[id] = row


func bank_geometry(fraction: float) -> Dictionary:
	return _bank_geometry(fraction)


func bank_body(target: Node3D, fraction: float, mult: float) -> void:
	_bank_body(target, fraction, mult)


func bank_world(anchor: Vector3, fraction: float, mult: float) -> void:
	_bank_world(anchor, fraction, mult)


func discharge_geometry(fraction: float) -> Dictionary:
	return _discharge_geometry(fraction)


func fire_discharge(fraction: float, shape: Dictionary) -> void:
	_fire_discharge(fraction, shape)


func line_geometry(fraction: float) -> Dictionary:
	return _line_geometry(fraction)


func line_reel_geometry(fraction: float) -> Dictionary:
	return _line_reel_geometry(fraction)


func fire_line(fraction: float, shape: Dictionary) -> void:
	_fire_line(fraction, shape)


func ledger_hit(enemy: Node3D, damage: float, from: Vector3, knock: float, source := "weapon") -> float:
	return tally.ledger_hit(enemy, damage, from, knock, source) if tally != null else 0.0


func cannon_floor(at: Vector3) -> Variant:
	return _cannon_floor(at)


func cannon_audio() -> Variant:
	return _cannon_audio()


func step_cannon(delta: float) -> void:
	_step_cannon(delta)


func commit_cannon_zone(spec: Dictionary) -> Dictionary:
	return _commit_cannon(String(spec["family"]), spec["target"], spec["centre"], float(spec["radius"]),
		float(spec["damage"]), String(spec.get("source", "special")), bool(spec.get("expose", false)),
		spec.get("overrides", {}))


func cannon_set_piece_hit(spec: Dictionary) -> float:
	return _cannon_set_piece_hit(spec["enemy"], float(spec["damage"]), spec["at"],
		bool(spec.get("landing", false)), bool(spec.get("mortar", false)), spec.get("budget", {}))


func add_shred(enemy: Node3D, punch: float) -> void:
	_add_shred(enemy, punch)


func spawn_kind_of(enemy: Node3D) -> String:
	return _spawn_kind_of(enemy)


func check_gravity_ledger(centre: Vector3, pulled_enemies: Array) -> void:
	_check_gravity_ledger(centre, pulled_enemies)


func refuse_cast(slot: String, reason: String) -> void:
	_refuse_cast(slot, reason)


func _hit(enemy: Node3D, kind: String, damage: float, direction: Vector3, knock: float, part := "", source := "", impact := "", chip := CHIP,
		contact := Vector3.INF, element := "") -> void:
	if _knob("clamp_carry") and get_node("TarnClaw").holds(enemy):
		return
	var push := Vector3(direction.x, 0.0, direction.z)
	push = push.normalized() if push.length() > 0.01 else Vector3.FORWARD
	var imp: Dictionary = EventKinds.impact(impact if impact != "" else kind)
	# A pylon's stake can be struck and has nothing to shove.
	if enemy.has_method("knock"):
		enemy.call("knock", push + Vector3.UP * float(imp["lift"]), knock)
	var eb := enemy as EnemyBase
	if eb != null:
		eb.react(String(imp["react"]), push, true)
		eb.take_shot(impact if impact != "" else kind, push, contact, knock / maxf(float(imp["knock"]), 0.1))
	elif enemy.has_method("react"):
		enemy.react(String(imp["react"]), push, true)
	enemy.flash()
	strike(enemy, kind, damage, part, source, impact, chip, contact, element)
	var id := enemy.get_instance_id()
	if _marks.has(id) and enemy.is_dead():
		var live: bool = _marks[id] > _clock
		_marks.erase(id)
		if live and _knob("mark_burst"):
			_detonate({"pos": enemy.global_position, "radius": Weapons.BASE[Weapons.STICKY_CHARGE]["bolt_radius"],
				"damage": _patterns[Weapons.STICKY_CHARGE].damage * _damage_mod(Weapons.STICKY_CHARGE), "crit": false, "born": _clock,
				"_source": "item_proc"})


func _chain(first: Node3D, from: Vector3, bolt: Dictionary, knock_scale := 0.5) -> Node3D:
	var visited: Array = [first] if first != null else []
	if bolt.has("exclude"):
		visited.append_array(bolt["exclude"])
	var damage: float = bolt["damage"]
	var at := from
	var first_jump: Node3D = null
	for jump in int(bolt["chain_jumps"]):
		var falloff: float = bolt["chain_falloff"]
		if jump == int(bolt["chain_jumps"]) - 1 and float(bolt.get("lattice_chain_falloff", 0.0)) > 0.0:
			falloff = bolt["lattice_chain_falloff"]
		var next := nearest_enemy(at, bolt["chain_range"], visited)
		if next == null:
			break
		damage *= falloff
		if first_jump == null:
			first_jump = next
		visited.append(next)
		var to: Vector3 = next.global_position
		effects.arc(at, to, bolt["color"])
		_hit(next, bolt["kind"], damage, to - at, bolt["knock"] * knock_scale, "", bolt.get("source", "weapon"))
		at = to
	var spiral_falloff := float(bolt.get("spiral_falloff", 0.0))
	if first_jump != null and spiral_falloff > 0.0 and not DamageDoor.dead(first):
		var home := first.global_position
		effects.arc(at, home, bolt.color)
		deal_proc_hit(first, SYNERGY, damage * spiral_falloff, home - at, 0.0)
		ctx.build.fire_synergy("linked_spiral", first, home)
	return first_jump


func _knob(name: String) -> Variant:
	return ctx.player.tree.knob(name)


func _clear_input_buffers() -> void:
	_special_buffer = 0.0
	_line_buffer = 0.0
	_active_buffer = 0.0


func _slot_ready_wait(abilities, slot_name: String) -> float:
	var s = abilities.slot(slot_name)
	if not s.available:
		return INF
	var wait := 0.0
	if abilities.silenced(slot_name):
		wait = maxf(wait, float(abilities.jam_left))
	if abilities.casting != AbilityState.UNSTARTED and abilities.casting != slot_name:
		wait = maxf(wait, float(abilities.cast_left))
	var payer_name: String = abilities.pool_of(slot_name)
	var payer = abilities.slot(payer_name)
	if payer.is_pressure:
		if payer.pressure_val + AbilityState.PRESSURE_EPS < 1.0:
			return INF
	elif payer.charges <= 0:
		var cd: float = abilities.cooldown_of(payer_name)
		if cd <= 0.0:
			return INF
		wait = maxf(wait, maxf(0.0, cd - payer.recharge))
	return wait


func _step_active_buffer(intent, delta: float) -> void:
	if actives == null or not actives.enabled() or actives.active_id == "":
		_active_buffer = 0.0
		return
	var had_buffer := _active_buffer > 0.0
	if had_buffer:
		_active_buffer = maxf(0.0, _active_buffer - delta)
	if intent.cancel_pressed:
		_active_buffer = 0.0
		had_buffer = false
	var row: Dictionary = actives.row_of(actives.active_id)
	var rate: float = ctx.tuning.mod("active_recharge") if ctx.tuning != null else 1.0
	var recharge_s: float = float(row.get("recharge", 0.0))
	var lock_wait: float = maxf(0.0, actives.lock_remaining() - delta)
	var charge_wait := 0.0
	if actives.charges < 1:
		if recharge_s > 0.0 and rate > 0.0:
			var prog_after: float = float(actives.progress) + delta * rate / recharge_s
			charge_wait = 0.0 if prog_after >= 1.0 else (1.0 - prog_after) * recharge_s / rate
		else:
			charge_wait = INF
	var ready_this_tick: bool = actives.winding <= 0.0 and lock_wait <= 0.0 and charge_wait <= 0.0
	var wait_s: float = maxf(maxf(lock_wait, charge_wait), float(actives.winding) if actives.winding > 0.0 else 0.0)
	if intent.active_pressed:
		if ready_this_tick:
			_active_buffer = 0.0
			return
		if wait_s <= FeelTuning.live().action_buffer_s + 0.0001:
			_active_buffer = FeelTuning.live().action_buffer_s
			intent.active_pressed = false
		return
	if had_buffer and ready_this_tick:
		_active_buffer = 0.0
		intent.active_pressed = true


func _step_special(intent, delta: float) -> void:
	var had_buffer := _special_buffer > 0.0
	if had_buffer:
		_special_buffer = maxf(0.0, _special_buffer - delta)
	if intent.cancel_pressed:
		_special_buffer = 0.0
		had_buffer = false
	var abilities = ctx.player.abilities
	var kit = ctx.player.kit
	var id: String = abilities.id_of(AbilityState.SPECIAL)
	var gauge = abilities.gauge(AbilityState.SPECIAL)
	if not _specials.has(id):
		return
	var row: Dictionary = _specials[id]
	if gauge == null:
		if abilities.casting == AbilityState.SPECIAL:
			if intent.special_pressed or intent.cancel_pressed:
				_special_buffer = 0.0
				var dropped: String = abilities.cancel_cast()
				if dropped != "":
					ctx.events.gauge_cancelled.emit(dropped, "cancel")
			return
		if row.has("tap"):
			if intent.special_pressed:
				if abilities.ready(AbilityState.SPECIAL) and abilities.casting == AbilityState.UNSTARTED:
					_special_buffer = 0.0
					_tap(AbilityState.SPECIAL, id, row["tap"], row.get("commit", Callable()))
				else:
					var tap_wait := _slot_ready_wait(abilities, AbilityState.SPECIAL)
					if tap_wait > 0.0 and tap_wait <= FeelTuning.live().action_buffer_s + 0.0001:
						_special_buffer = FeelTuning.live().action_buffer_s
					else:
						_tap(AbilityState.SPECIAL, id, row["tap"], row.get("commit", Callable()))
			elif had_buffer and abilities.ready(AbilityState.SPECIAL) and abilities.casting == AbilityState.UNSTARTED:
				_special_buffer = 0.0
				_tap(AbilityState.SPECIAL, id, row["tap"], row.get("commit", Callable()))
		return
	var auto: bool = _knob("mounted_autogauge") and kit.mounted
	if gauge.charging and (intent.special_pressed or intent.cancel_pressed):
		_special_buffer = 0.0
		gauge.cancel()
		ctx.player.indicator.collapse("special")
		ctx.events.gauge_cancelled.emit(id, "cancel")
		return
	if not gauge.charging and intent.special_pressed and not abilities.ready(AbilityState.SPECIAL):
		var wait := _slot_ready_wait(abilities, AbilityState.SPECIAL)
		if wait > 0.0 and wait <= FeelTuning.live().action_buffer_s + 0.0001:
			_special_buffer = FeelTuning.live().action_buffer_s
		else:
			_refuse_cast(AbilityState.SPECIAL, "cooling")
	if not gauge.charging and (intent.special_pressed or had_buffer or auto) and abilities.ready(AbilityState.SPECIAL) \
			and (not row.has("can") or row["can"].call()):
		_special_buffer = 0.0
		gauge.begin()
		ctx.events.gauge_charging.emit(id)
		if _knob("sprint_full_blast") and kit.sprinting:
			gauge.held = gauge.charge_max
	if not gauge.charging:
		ctx.player.indicator.clear("special")
		return
	var held: bool = (intent.special_held or auto) and not (_knob("sprint_full_blast") and kit.sprinting)
	if held and row.has("snaps") and row["snaps"].call(row["geometry"].call(gauge.fraction())):
		held = false
	var step: float = delta * (_knob("air_charge") if not ctx.player.state.on_floor() else 1.0)
	if not gauge.step(step, held):
		ctx.player.indicator.set_shape("special", row["geometry"].call(gauge.fraction()))
		return
	var f: float = gauge.fired_fraction
	var shape: Dictionary = row["geometry"].call(f)
	ctx.player.indicator.set_shape("special", shape)
	ctx.player.indicator.clear("special")
	if row.has("can") and not row["can"].call():
		ctx.events.gauge_cancelled.emit(id, "blocked")
		return
	abilities.spend(AbilityState.SPECIAL)
	last_committed = {"id": id, "fraction": f, "geometry": shape}
	var mark := _bell_mark()
	row["fire"].call(f, shape)
	if _knob("special_echo") > 0.0:
		_echo = {"row": row, "fraction": f * 0.6, "left": _knob("special_echo")}
	_ring_bell(id, shape, mark)
	ctx.events.gauge_released.emit(id, f)
	ctx.events.special_used.emit(id, ctx.player.ball_position())
	ctx.events.slot_cast.emit(AbilityState.SPECIAL, id, ctx.player.ball_position())


func _tap(slot: String, id: String, cast: Callable, commit := Callable()) -> void:
	var abilities = ctx.player.abilities
	if abilities.casting == slot:
		return
	if not abilities.ready(slot):
		_refuse_cast(slot, "cooling")
		return
	if abilities.cast_of(slot) > 0.0:
		var fire := cast
		if commit.is_valid():
			var aim: Dictionary = commit.call()
			if not bool(aim.get("valid", true)):
				_refuse_cast(slot, "no_target")
				return
			fire = cast.bind(aim)
		if not abilities.begin_cast(slot):
			_refuse_cast(slot, "cooling")
			return
		_cast_pending = {"slot": slot, "id": id, "fire": fire}
		ctx.events.gauge_charging.emit(id)
		return
	_land_tap(slot, id, cast)


func _step_cast() -> void:
	var done: String = ctx.player.abilities.take_cast_done()
	var swapped: String = ctx.player.abilities.take_swap_dropped()
	if _cast_pending.is_empty():
		return
	if swapped != "":
		ctx.player.indicator.collapse(String(_cast_pending["slot"]))
		ctx.events.gauge_cancelled.emit(swapped, "swap")
		_cast_pending = {}
		return
	if done == "":
		if ctx.player.abilities.casting == "":
			_cast_pending = {}
		return
	var pending := _cast_pending
	_cast_pending = {}
	if done == String(pending["slot"]):
		ctx.events.gauge_released.emit(String(pending["id"]), 1.0)
		_land_tap(done, String(pending["id"]), pending["fire"])


func _land_tap(slot: String, id: String, cast: Callable) -> void:
	var abilities = ctx.player.abilities
	if not abilities.ready(slot):
		_refuse_cast(slot, "cooling")
		return
	var mark := _bell_mark()
	if not bool(cast.call()):
		_refuse_cast(slot, "no_target")
		return
	abilities.spend(slot)
	var at: Vector3 = ctx.player.ball_position()
	if slot == AbilityState.SPECIAL:
		_ring_bell(id, {}, mark)
		ctx.events.special_used.emit(id, at)
	ctx.events.slot_cast.emit(slot, id, at)


func _refuse_cast(slot: String, reason: String) -> void:
	if reason == "cooling" and ctx.player.abilities.silenced(slot):
		reason = "jammed"
	if ctx.player.abilities.selected == slot:
		ctx.events.verb_failed.emit("fire", reason, ctx.player.ball_position())


func _tick_echo(delta: float) -> void:
	if _echo.is_empty():
		return
	_echo["left"] -= delta
	if _echo["left"] > 0.0:
		return
	var row: Dictionary = _echo["row"]
	var f: float = _echo["fraction"]
	_echo = {}
	if row.has("can") and not row["can"].call():
		return
	_echoing = true
	row["fire"].call(f, row["geometry"].call(f))
	_echoing = false


static func in_ring(centre: Vector3, radius: float, enemy: Node3D) -> bool:
	var flat := enemy.global_position - centre
	flat.y = 0.0
	return flat.length() - _hull(enemy) <= radius * (1.0 + AbilityState.FORGIVENESS)


static func in_line(from: Vector3, to: Vector3, width: float, point: Vector3, hull := 0.0) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var p := Vector2(point.x, point.z)
	var along := b - a
	var length := along.length()
	if length < 0.001:
		return false
	var t := (p - a).dot(along / length)
	var slack := AbilityState.FORGIVENESS
	if t < -hull or t > length * (1.0 + slack) + hull:
		return false
	var side := absf((p - a).cross(along / length))
	return side - hull <= width * 0.5 * (1.0 + slack)


static func _hull(enemy: Node3D) -> float:
	var r = enemy.get("radius")
	return float(r) if r != null else 1.0


func _ground_under(at: Vector3) -> Vector3:
	return at + Vector3.DOWN * 0.9


var _floor_ray: PhysicsRayQueryParameters3D = null
var _cannon_ground_cache: Dictionary = {}
var _mark_ground_cache: Dictionary = {}
var _cannon_ground_stage := -1
var _cannon_ground_arena := false


func _clear_cannon_ground_cache() -> void:
	_cannon_ground_cache.clear()
	_mark_ground_cache.clear()


func _floor_at(at: Vector3) -> Vector3:
	var hit := _floor_hit(at)
	return hit["position"] if not hit.is_empty() else _ground_under(at)


func _floor_hit(at: Vector3) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	if _floor_ray == null:
		_floor_ray = PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 80.0, 1)
	else:
		_floor_ray.from = at
		_floor_ray.to = at + Vector3.DOWN * 80.0
	return space.intersect_ray(_floor_ray)


# The floor a cannon mark lies on, looked for from `at` down. Inside a hill there is none below: the mark climbs to its top.
func _cannon_floor_y(at: Vector3) -> float:
	var hit := _floor_hit(at)
	if not hit.is_empty():
		return hit["position"].y
	var top: float = ctx.terrain.height(at.x, at.z) if ctx.terrain != null and not _cannon_ground_arena else -INF
	return maxf(top, _ground_under(at).y)


func _flat_aim() -> Vector3:
	var dir: Vector3 = ctx.aim_forward()
	dir.y = 0.0
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD


func _discharge_speed(f: float) -> float:
	var speed := maxf(f * Weapons.DISCHARGE_FULL_SPEED, 0.75 * ctx.player.state.velocity.length())
	if ctx.player.kit.mounted:
		speed = maxf(speed, ctx.player.kit.mount_banked)
	return speed


func _discharge_geometry(f: float) -> Dictionary:
	var burst := discharge_preview(_discharge_speed(f) * sable.by_hand())
	return ctx.player.yours({"kind": "ring", "centre": _ground_under(ctx.player.ball_position()), "radius": burst["radius"],
		"full_radius": discharge_preview(_discharge_speed(1.0) * sable.by_hand())["radius"], "fill": f})


func _fire_discharge(f: float, shape: Dictionary) -> void:
	var kit = ctx.player.kit
	var prev_source := _forced_source
	_forced_source = "special"
	_discharge(ctx.player.ball_position(), _discharge_speed(f) * sable.by_hand(), "turret" if kit.mounted else "arc", shape["centre"])
	_forced_source = prev_source


func _overdrive_geometry(f: float) -> Dictionary:
	return ctx.player.yours({"kind": "ring", "centre": _ground_under(ctx.player.ball_position()),
		"radius": Weapons.OVERDRIVE_RADIUS * AbilityState.Gauge.scaled(f, 1.0, Weapons.OVERDRIVE_FULL),
		"full_radius": Weapons.OVERDRIVE_RADIUS * Weapons.OVERDRIVE_FULL, "fill": f})


func _fire_overdrive(f: float, shape: Dictionary) -> void:
	var prev_source := _forced_source
	_forced_source = "special"
	_overdrive_blast(ctx.player.ball_position(), AbilityState.Gauge.scaled(f, 1.0, Weapons.OVERDRIVE_FULL), shape)
	_forced_source = prev_source


func _point_blank_geometry(f: float) -> Dictionary:
	var shape := _overdrive_geometry(f)
	shape["radius"] = float(shape["radius"]) * Weapons.POINT_BLANK_RADIUS
	shape["full_radius"] = float(shape["full_radius"]) * Weapons.POINT_BLANK_RADIUS
	return shape


func _fire_point_blank(f: float, shape: Dictionary) -> void:
	var prev_source := _forced_source
	_forced_source = "special"
	_overdrive_blast(ctx.player.ball_position(), AbilityState.Gauge.scaled(f, 1.0, Weapons.OVERDRIVE_FULL), shape,
		Weapons.POINT_BLANK_RADIUS, Weapons.POINT_BLANK_DAMAGE)
	_forced_source = prev_source


func _clamp_geometry(f: float) -> Dictionary:
	return ctx.player.yours({"kind": "ring", "centre": _ground_under(ctx.player.ball_position()),
		"radius": AbilityState.Gauge.scaled(f, Weapons.CLAMP_RADIUS_MIN, Weapons.CLAMP_RADIUS_MAX),
		"full_radius": Weapons.CLAMP_RADIUS_MAX, "fill": f})


# A clamp that carries closes by itself on the first machine in reach. At speed no hand can time it.
func _clamp_snaps(shape: Dictionary) -> bool:
	if not _knob("clamp_carry") or _carrying():
		return false
	var near := nearest_enemies(shape["centre"], float(shape["radius"]) + 4.0, 8)
	return get_node("TarnClaw").can_seize(near.filter(func(e): return in_ring(shape["centre"], shape["radius"], e)))


func _carrying() -> bool:
	var claw = get_node_or_null("TarnClaw")
	return claw != null and claw.carrying()


func _fire_clamp(f: float, shape: Dictionary) -> void:
	var prev_source := _forced_source
	_forced_source = "special"
	var ball: Vector3 = ctx.player.ball_position()
	var centre: Vector3 = shape["centre"]
	var radius: float = shape["radius"]
	var damage := AbilityState.Gauge.scaled(f, Weapons.CLAMP_DAMAGE_MIN, Weapons.CLAMP_DAMAGE_MAX) * _damage_mod(Weapons.CLAW_SWEEP)
	var seconds := AbilityState.Gauge.scaled(f, Weapons.CLAMP_SECONDS_MIN, Weapons.CLAMP_SECONDS_MAX)
	var hit := 0
	var pulled: Array = []
	var candidates := spatial_hash.query_radius(centre, radius, 2.5) if spatial_hash.size() > 0 else _enemies_pool()
	var seized_enemy: Node3D = null
	var claw = get_node_or_null("TarnClaw")
	var keeps: bool = _knob("clamp_carry") and claw != null and not _echoing
	if keeps:
		seized_enemy = claw.try_seize(candidates.filter(func(e): return not e.is_dead() and in_ring(centre, radius, e)))
	for enemy in candidates:
		if enemy.is_dead() or not in_ring(centre, radius, enemy):
			continue
		_clamped[enemy.get_instance_id()] = _clock + seconds
		_hit(enemy, "claw", damage, ball - enemy.global_position, Weapons.CLAMP_KNOCK, "", "special", "clamp")
		if is_instance_valid(enemy) and not enemy.is_dead():
			pulled.append(enemy)
		hit += 1
	if not pulled.is_empty():
		_check_gravity_ledger(centre, pulled)
	if not keeps and not _echoing and not pulled.is_empty() and ctx.run != null and ctx.run.class_def != null and ctx.run.class_def.id == "tarn":
		if claw != null and claw.has_method("try_seize"):
			seized_enemy = claw.try_seize(pulled)
	effects.ring(centre, radius, ClassDef.TARN_COLOR)
	last_burst = {"at": centre, "radius": radius, "damage": damage, "hit": hit, "kind": "clamp",
		"breaks_props": false, "seized": seized_enemy != null}
	_forced_source = prev_source


func _cannon_phase() -> int:
	return clampi(ctx.stages.world_of(ctx.run.stage), 1, 3) if ctx.stages != null else 1


func _sync_cannon_ground_cache() -> void:
	var st := int(ctx.run.stage) if ctx != null and ctx.run != null else -1
	var arena := bool(ctx.flow.in_arena) if ctx != null and ctx.flow != null else false
	if st != _cannon_ground_stage or arena != _cannon_ground_arena:
		_cannon_ground_stage = st
		_cannon_ground_arena = arena
		_clear_cannon_ground_cache()


func _cannon_ground(p: Vector3) -> float:
	_sync_cannon_ground_cache()
	var key := Vector3i(roundi(p.x * 2.0), roundi(p.y * 0.5), roundi(p.z * 2.0))
	var cached = _cannon_ground_cache.get(key)
	if cached != null:
		return float(cached)
	var y := _cannon_floor_y(p + Vector3.UP)
	if _cannon_ground_cache.size() >= 4096:
		_cannon_ground_cache.clear()
	_cannon_ground_cache[key] = y
	return y


# The same floor for the drawn marks, remembered apart: what is drawn may never move what a shot reads.
func _mark_ground(p: Vector3) -> float:
	_sync_cannon_ground_cache()
	var key := Vector3i(roundi(p.x * 2.0), roundi(p.y * 0.5), roundi(p.z * 2.0))
	if not _mark_ground_cache.has(key):
		if _mark_ground_cache.size() >= 4096:
			_mark_ground_cache.clear()
		_mark_ground_cache[key] = _cannon_floor_y(p + Vector3.UP)
	return _mark_ground_cache[key]


func _cannon_ground_many(points: PackedVector2Array, ref_y: float) -> PackedFloat64Array:
	_sync_cannon_ground_cache()
	var n := points.size()
	var out := PackedFloat64Array()
	out.resize(n)
	if n == 0:
		return out
	var iy := roundi(ref_y * 0.5)
	for i in n:
		var pt := points[i]
		var key := Vector3i(roundi(pt.x * 2.0), iy, roundi(pt.y * 2.0))
		var cached = _cannon_ground_cache.get(key)
		if cached != null:
			out[i] = float(cached)
		else:
			var y := _cannon_floor_y(Vector3(pt.x, ref_y + 1.0, pt.y))
			if _cannon_ground_cache.size() >= 4096:
				_cannon_ground_cache.clear()
			_cannon_ground_cache[key] = y
			out[i] = y
	return out


func cannon_ground_reader() -> Callable:
	return _cannon_ground


func cannon_hazard_sets() -> int:
	return _cannon.size()


func fire_cannon_family(family: String, target: Vector3, centre: Vector3, radius: float, damage: float, overrides := {}) -> void:
	_commit_cannon(family, target, centre, radius, damage, "special", false, overrides)


func _commit_cannon(family: String, target: Vector3, centre: Vector3, radius: float, damage: float, source: String,
		expose := false, overrides := {}) -> Dictionary:
	_cannon_count += 1
	var seed: int = _cannon_count * 7919 + ctx.run.stage
	var phase := _cannon_phase()
	var descriptors: Array = MindAttacks.commit(family, seed, target, centre, phase, radius)
	var entry := {"family": family, "hazards": [], "damage": damage, "source": source, "struck": {}, "expose": expose,
		"verb": "", "window": 0.0, "seed": seed, "target": target, "centre": centre, "radius": radius, "phase": phase, "options": overrides, "noted": false, "born": _clock}
	for d in descriptors:
		d["id"] = "cannon_%s_%d" % [String(d["id"]).trim_prefix("mind_"), _cannon_count]
		for key in ["warn", "live", "from", "dir", "ahead", "half", "band"]:
			if overrides.has(key):
				d[key] = overrides[key]
		var h = MindAttacks.build(d)
		if overrides.has("warn"):
			h.warn_seconds = maxf(0.0, float(overrides["warn"]))
		h.color = overrides["color"] if overrides.has("color") else ClassDef.CANNON_COLOR
		h.ground = _cannon_ground
		h.ground_many = _cannon_ground_many.bind(h.centre.y)
		ctx.root.add_child(h)
		entry["hazards"].append(h)
		if d.has("verb"):
			entry["verb"] = String(d["verb"])
			entry["window"] = float(d["weak_window"])
	_cannon.append(entry)
	return entry


func _step_cannon(delta: float) -> void:
	_step_cannon_exposure()
	_step_cannon_recoil_airborne(delta)
	_step_cannon_piton()
	# What calls a lane faster loads a rolling gun faster; what calls it slower takes nothing from the load.
	var load_rate := maxf(1.0, _rate(Weapons.CANNON_LANE) / float(Weapons.BASE[Weapons.CANNON_LANE]["rate"]))
	_lane_rolled = minf(_lane_rolled + ctx.player.planar_velocity().length() * delta * load_rate, Weapons.LOAD_METRES)
	_track_wake()
	_step_cannon_paint()
	if ctx.player.abilities.selected == AbilityState.LINE and ctx.player.abilities.id_of(AbilityState.LINE) == "cannon_lane_charge" and ctx.player.kit.hooked:
		ctx.player.indicator.set_shape(AbilityState.LINE, _cannon_line_geometry(1.0))
	elif ctx.player.abilities.id_of(AbilityState.LINE) == "cannon_lane_charge":
		ctx.player.indicator.clear(AbilityState.LINE)
	if _cannon.is_empty():
		return
	var enemies := _enemies_pool()
	var kept := []
	for entry in _cannon:
		var done := true
		for h in entry["hazards"]:
			if not is_instance_valid(h):
				continue
			var options: Dictionary = entry["options"]
			if options.has("live_at"):
				h.age = maxf(0.0, h.warn_seconds + _clock - float(options["live_at"]))
				h.step(0.0)
			else:
				h.step(delta)
			if h.is_live() and not entry["noted"]:
				entry["noted"] = true
				_cannon_strikes_crowd(h)
				entry["live_clock"] = _clock
				_cannon_note(entry)
			if not h.is_done():
				done = false
			if h.is_live():
				_cannon_strike(entry, h, enemies)
		if done:
			for h in entry["hazards"]:
				if is_instance_valid(h):
					h.queue_free()
		else:
			kept.append(entry)
	_cannon = kept


# A lane goes through the horde's light machines from end to end, a ring takes what stands in it.
func _cannon_strikes_crowd(h: MindAttacks.Hazard) -> void:
	var here: Context = ctx
	if h.shape != MindAttacks.Hazard.Shape.LANE:
		here.strike_crowd(h.centre, h.r_out)
		return
	var from: Vector3 = h.centre - h.heading * h.back
	var long: float = h.back + h.length
	var wide: float = maxf(h.half_width, 1.0)
	for n in ceili(long / wide) + 1:
		here.strike_crowd(from + h.heading * minf(n * wide, long), wide)


func _cannon_strike(entry: Dictionary, h: Node3D, enemies: Array) -> void:
	var candidates: Array = enemies
	if spatial_hash.size() > 0:
		if h.shape == MindAttacks.Hazard.Shape.LANE:
			var p0: Vector3 = h.centre - h.heading * h.back
			var p1: Vector3 = h.centre + h.heading * h.length
			candidates = spatial_hash.query_segment(p0, p1, h.half_width, 2.5)
		else:
			candidates = spatial_hash.query_radius(h.centre, h.r_out, 2.5)
		var forced = entry["options"].get("forced")
		if forced != null and is_instance_valid(forced) and not candidates.has(forced):
			candidates.append(forced)
	var row := cannon_turns.row_factor(entry["struck"].size() + candidates.filter(func(enemy):
		return not DamageDoor.dead(enemy) and not entry["struck"].has(enemy.get_instance_id()) and h.contains(enemy.global_position)).size()) \
		if entry["options"].get("shot", false) else 1.0
	for enemy in candidates:
		if DamageDoor.dead(enemy):
			continue
		var id: int = enemy.get_instance_id()
		if entry["struck"].has(id) or (enemy != entry["options"].get("forced") and not h.contains(enemy.global_position)):
			continue
		entry["struck"][id] = true
		var push: Vector3 = h.heading if h.shape == MindAttacks.Hazard.Shape.LANE else enemy.global_position - h.centre
		var options: Dictionary = entry["options"]
		if options.has("budget"):
			var dealt := _cannon_set_piece_hit(enemy, float(entry["damage"]), h.centre, false, false, options["budget"])
			var record: Dictionary = options["record"]
			if entry["struck"].size() == 1:
				record["zone_hits"] = int(record.get("zone_hits", 0)) + 1
			record["volley_hits"] = int(record.get("volley_hits", 0)) + 1
			record["damage"] = float(record.get("damage", 0.0)) + dealt
		else:
			var chip := Weapons.CANNON_AIR_RAIL_CHIP if bool(options.get("overpenetrate", false)) \
				else (Weapons.PIERCE_CHIP if bool(options.get("pierce_chip", false)) else CHIP)
			_hit(enemy, "cannon", float(entry["damage"]) * row * _damage_mod(Weapons.CANNON_LANE), push, Weapons.CANNON_KNOCK, "", entry["source"], "", chip)
		if not entry.get("recital_checked", false):
			entry["recital_checked"] = true
			if options.get("recoil", false):
				cannon_turns.recoil_hit()
			# The set piece fires all four families by itself: that is no recital.
			if entry["source"] != "item_proc" and not options.has("budget"):
				_cannon_recital(entry["family"], enemy.global_position)
			if options.has("discovery"):
				_discover("cannon_lane_charge", enemy.global_position)
		if entry["expose"] and is_instance_valid(enemy) and not enemy.is_dead():
			_cannon_expose(enemy, float(entry["window"]), entry["verb"])


func _free_cannon() -> void:
	_clear_cannon_ground_cache()
	_recital_index = 0
	_recital_at = -INF
	_clear_exposed()
	for entry in _cannon:
		for h in entry["hazards"]:
			if is_instance_valid(h):
				if h.get_parent() != null:
					h.get_parent().remove_child(h)
				h.queue_free()
	_cannon = []
	_walk = {}
	_wake = {}
	_cannon_recoil_airborne = false
	_cannon_recoil_air_grace = 0.0
	_cannon_piton = {}
	_clear_cannon_paint()


func _clear_cannon_paint() -> void:
	last_cannon_paint = {}
	if ctx != null and ctx.player != null and ctx.player.get("indicator") != null:
		ctx.player.indicator.clear("cannon_paint")
		ctx.player.indicator.clear("cannon_bracket_l")
		ctx.player.indicator.clear("cannon_bracket_r")


func _relic_overdrive(slot: String) -> float:
	if ctx == null or ctx.run == null:
		return 1.0
	var relic_id := String(Relics.held(ctx.run.parts).get(slot, ""))
	return Relics.overdrive_of(relic_id) if relic_id != "" else 1.0


# How full a gun is that loads by rolling, 0 to 1; always full for a gun that does not.
func lane_load() -> float:
	return clampf(_lane_rolled / Weapons.LOAD_METRES, 0.0, 1.0) if _knob("lane_load") else 1.0


# What a turn makes of a lane: damage, width and reach as factors. The painted lane uses the same ones.
func _lane_turn() -> Vector3:
	var turn := cannon_turns.shot_factor()
	if _knob("lane_load"):
		var full := lane_load()
		return turn * Vector3(lerpf(Weapons.LOAD_DAMAGE.x, Weapons.LOAD_DAMAGE.y, full), lerpf(Weapons.LOAD_WIDTH.x, Weapons.LOAD_WIDTH.y, full),
			lerpf(Weapons.LOAD_REACH.x, Weapons.LOAD_REACH.y, full))
	return turn * Vector3(1.0, 1.0, Weapons.KICK_REACH if _knob("lane_kick") else 1.0)


func _cannon_lane_plan(reach_base: float, width_mult: float, allow_walk := true) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var ball: Vector3 = ctx.player.ball_position()
	var reach: float = reach_base * ctx.tuning.mod("weapon_range")
	var aim := Hitscan.aim(space, ctx.aim_origin(), ctx.aim_forward(), ball, reach + AIM_SLACK)
	var point: Vector3 = aim["point"]
	var centre := _ground_under(ball)
	var target := point
	if Vector2(point.x - centre.x, point.z - centre.z).length() < 1.5:
		target = centre + _flat_aim() * 10.0
	var mutation: String = ctx.player.abilities.cap(AbilityState.WEAPON, "mutation", "")
	var walked := allow_walk and walk_extends(mutation, _walk, _clock)
	var half: float = MindAttacks.LANE_HALF * maxf(width_mult, Pattern.MIN_LOCK_WIDTH_MULT)
	var radius := reach
	var ahead: float = maxf(1.0, reach - half)
	var walk_od := 1.0
	if walked:
		walk_od = _relic_overdrive(AbilityState.WEAPON)
		var walk_reach := WALK_REACH * walk_od
		var flat := Vector3(target.x - centre.x, 0.0, target.z - centre.z)
		var dir_w := flat.normalized() if flat.length_squared() > 0.0001 else _flat_aim()
		var end_at: Vector3 = _walk["end"]
		centre = _floor_at(end_at + Vector3.UP)
		target = centre + dir_w * 10.0
		radius = walk_reach + half
		ahead = walk_reach
	var flat_dir := Vector3(target.x - centre.x, 0.0, target.z - centre.z)
	var heading := flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else _flat_aim()
	return {
		"aim": aim, "point": point, "centre": centre, "target": target, "heading": heading,
		"radius": radius, "ahead": ahead, "half": half, "to": centre + heading * ahead,
		"walked": walked, "overdrive": walk_od, "mutation": mutation, "ball": ball,
	}


func _step_cannon_paint() -> void:
	var is_lane: bool = ctx.player.abilities.cap(AbilityState.WEAPON, "family", "") == "lane"
	var snap: Dictionary = weapon_driver.state_snapshot()
	if not is_lane or not bool(snap.get("painted", false)):
		if not last_cannon_paint.is_empty():
			_clear_cannon_paint()
		return
	var weapon := active_weapon()
	var p: Resource = _patterns.get(weapon)
	if p == null:
		_clear_cannon_paint()
		return
	var stage: String = String(snap.get("lock_stage", WeaponDriver.SHOT_PULSE))
	var reach_base: float = float(p.lock_pulse_reach) if float(p.lock_pulse_reach) > 0.0 else float(p.range_m)
	var width_mult: float = float(p.lock_pulse_width_mult)
	var color: Color = ClassDef.CANNON_COLOR
	var air_overpen := false
	if stage == WeaponDriver.SHOT_RAIL:
		reach_base = float(p.lock_rail_reach) if float(p.lock_rail_reach) > 0.0 else float(p.range_m)
		width_mult = float(p.lock_rail_width_mult)
		if cannon_recoil_airborne():
			width_mult *= Weapons.CANNON_AIR_RAIL_WIDTH_MULT
			air_overpen = true
		color = Palette.ARC
	elif stage == WeaponDriver.SHOT_BARRAGE:
		reach_base = float(p.range_m)
		width_mult = float(p.lock_barrage_width_mult)
		color = Palette.SLATE
	var turn := _lane_turn()
	var plan := _cannon_lane_plan(reach_base * turn.z, width_mult * turn.y, true)
	var from: Vector3 = plan["centre"]
	var to: Vector3 = plan["to"]
	var half: float = float(plan["half"])
	var heading: Vector3 = plan["heading"]
	var side := Vector3.UP.cross(heading).normalized()
	var bracket_norm: float = float(snap.get("lock_bracket", 0.0))
	var bracket_gap: float = bracket_norm * 1.6
	var lane_shape := {"kind": "line", "from": from, "to": to, "full_to": to, "width": half * 2.0,
		"color": color, "ticks": "lane", "fill": 1.0 if stage == WeaponDriver.SHOT_RAIL else 0.5}
	var offset := side * (half + bracket_gap)
	# The brackets close in where the shot lands, away from the ball.
	var bracket_from := to - heading * CANNON_BRACKET_M
	var left_bracket := {"kind": "line", "from": bracket_from + offset, "to": to + offset, "width": 0.24, "color": color, "fill": 1.0}
	var right_bracket := {"kind": "line", "from": bracket_from - offset, "to": to - offset, "width": 0.24, "color": color, "fill": 1.0}
	ctx.player.indicator.set_shape("cannon_paint", lane_shape)
	ctx.player.indicator.set_shape("cannon_bracket_l", left_bracket)
	ctx.player.indicator.set_shape("cannon_bracket_r", right_bracket)
	last_cannon_paint = {"stage": stage, "from": from, "to": to, "ahead": float(plan["ahead"]),
		"half": half, "width": half * 2.0, "color": color, "bracket_gap": bracket_gap,
		"air_lock_overpen": air_overpen}


func _fire_cannon_lane(weapon: String, shot_desc := {}, source := "weapon") -> void:
	var p: Resource = _patterns.get(weapon)
	var shot_kind := String(shot_desc.get("kind", "plain"))
	var has_lock_desc := shot_desc.has("damage")
	var damage: float = float(shot_desc["damage"]) if has_lock_desc else (float(p.damage) if (p != null and String(p.trigger) == Pattern.TRIGGER_HOLD_AUTO) else Weapons.LANE_DAMAGE)
	var reach_base: float = float(shot_desc.get("reach", Weapons.CANNON_LANE_REACH)) if has_lock_desc else Weapons.CANNON_LANE_REACH
	var width_mult: float = float(shot_desc.get("width_mult", 1.0)) if has_lock_desc else 1.0
	var pierce: bool = source == "weapon" and bool(shot_desc.get("pierce", false))
	var air_lock_overpen: bool = source == "weapon" and bool(shot_desc.get("air_lock_overpen", false))
	var overpenetrate: bool = source == "weapon" and (bool(shot_desc.get("overpenetrate", false)) or air_lock_overpen)
	var breaks_props: bool = source == "weapon" and (bool(shot_desc.get("breaks_props", false)) or air_lock_overpen)
	if source == "weapon":
		var turn := _lane_turn()
		damage *= turn.x
		width_mult *= turn.y
		reach_base *= turn.z
	var feel: WeaponFeelProfile = WeaponFeelRegistry.profile_for(weapon) if source == "weapon" else null
	var use_bal := feel != null and bool(feel.recoil_ballistics_enabled)
	var piton_anchored := use_bal and cannon_piton_staked() and bool(feel.piton_cancels_recoil)
	if piton_anchored:
		reach_base *= float(feel.piton_reach_mult)
	var plan := _cannon_lane_plan(reach_base, width_mult, source == "weapon")
	var walk_od: float = float(plan["overdrive"])
	if bool(plan["walked"]):
		damage *= walk_od
	var aim: Dictionary = plan["aim"]
	var point: Vector3 = plan["point"]
	var ball: Vector3 = plan["ball"]
	var overrides := {"warn": Weapons.LANE_SHOT_WARN, "ahead": plan["ahead"], "half": plan["half"], "pierce_chip": pierce, "overpenetrate": overpenetrate, "shot": source == "weapon"}
	if shot_kind == WeaponDriver.SHOT_RAIL:
		overrides["color"] = Palette.SAND
	var entry := _commit_cannon("lane", plan["target"], plan["centre"], plan["radius"], damage, source, false, overrides)
	var h = entry["hazards"][0]
	var hooked := _hooked_foe()
	if ctx.player.kit.hooked and ctx.player.kit.on_body and hooked != null:
		var held: Vector3 = hooked.global_position
		if h.contains(Vector3(held.x, h.ground_at(held) + 1.0, held.z)) and not h.contains(held):
			(entry["options"] as Dictionary)["forced"] = hooked
	var end: Vector3 = (h.centre as Vector3) + (h.heading as Vector3) * float(h.length)
	if shot_kind == WeaponDriver.SHOT_RAIL:
		var side: Vector3 = Vector3.UP.cross(h.heading as Vector3).normalized() * float(h.half_width)
		effects.beam((h.centre as Vector3) + side, end + side, ClassDef.CANNON_COLOR, Effects.RING_LIFE)
		effects.beam((h.centre as Vector3) - side, end - side, ClassDef.CANNON_COLOR, Effects.RING_LIFE)
		if air_lock_overpen:
			effects.beam(h.centre as Vector3, end, Palette.SAND, Effects.RING_LIFE)
	var breached_props: Array[String] = []
	if air_lock_overpen:
		if ctx.destructibles != null and is_instance_valid(ctx.destructibles) and ctx.destructibles.has_method("on_rail_breach"):
			breached_props = ctx.destructibles.on_rail_breach(
				h.centre as Vector3, end, float(h.half_width), Weapons.CANNON_AIR_RAIL_MAX_TIER, "cannon_air_rail")
	elif breaks_props:
		for blast in _shape_blasts({"kind": "line", "from": h.centre, "to": end, "width": h.half_width * 2.0}):
			ctx.break_props(blast[0], float(blast[1]), "cannon_rail")
	if source == "weapon" and String(plan["mutation"]) == "cannon_lane_walk":
		_walk = {} if bool(plan["walked"]) else {"end": end, "at": _clock}
	if source == "weapon":
		_clear_cannon_paint()
		if _knob("lane_kick"):
			ctx.player.push_on(Weapons.KICK_PUSH)
		elif lane_load() >= 1.0 and _knob("lane_load"):
			ctx.player.keep_chain()
		_lane_rolled = 0.0
		cannon_turns.shot(plan, damage)
	var muzzle: Vector3 = ball + h.heading * MUZZLE
	if use_bal:
		var context: GameContext = ctx
		var heading: Vector3 = h.heading
		var fire_dir: Vector3 = context.aim_forward().normalized() if context.aim_forward().length_squared() > 0.01 else heading
		if not piton_anchored:
			var _kick := apply_weapon_recoil(feel, fire_dir, shot_desc)
		var ord_dir: Vector3 = (end - muzzle).normalized() if end.distance_squared_to(muzzle) > 0.01 else heading
		var mortars: Bolts = bolts
		if shot_kind == WeaponDriver.SHOT_BARRAGE:
			for m_i in 3:
				var spread_a := deg_to_rad(float(m_i - 1) * float(feel.cant_alt_deg))
				var right_b := Vector3.UP.cross(ord_dir).normalized()
				var m_dir := ord_dir.rotated(Vector3.UP, spread_a).rotated(right_b, deg_to_rad(14.0)).normalized()
				var m_dist := float(h.length) * (0.45 + 0.25 * float(m_i))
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
				"max_dist": maxf(float(h.length), 4.0), "damage": 0.0, "kind": "cannon",
				"weapon_id": weapon, "radius": 0.30 if is_rail else 0.24, "knock": 0.0,
				"chain_jumps": 0, "chain_range": 0.0, "chain_falloff": 1.0,
				"color": Palette.SAND if is_rail else ClassDef.CANNON_COLOR,
				"wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0,
				"pierce": int(feel.alt_pierce_bonus) if is_rail else 0, "source": "weapon", "bits": 0,
				"width_scale": 1.9 if is_rail else 1.25,
				"ballistic": true,
				"gravity": float(feel.alt_gravity_mps2) if is_rail else float(feel.gravity_mps2),
				"accel": float(feel.alt_accel_mps2) if is_rail else float(feel.accel_mps2),
				"min_speed": float(feel.min_speed_mps), "max_speed": float(feel.max_speed_mps),
				"skip_bounces": 0 if is_rail else int(feel.skip_bounces),
				"skip_max_grazing_deg": float(feel.skip_max_grazing_deg),
				"skip_speed_mult": float(feel.skip_speed_mult),
				"skip_damage_mult": float(feel.skip_damage_mult),
			})
	volleys += 1
	last_shot = {"weapon_id": weapon, "from": muzzle, "to": end, "point": point, "blocked": aim["blocked"], "bolts": 0,
		"volley": volleys, "sprung": false, "kind": shot_kind, "pierce_chip": pierce,
		"damage": damage, "overdrive": walk_od, "width_mult": width_mult, "reach": reach_base, "breaks_props": breaks_props,
		"air_lock_overpen": air_lock_overpen, "overpenetrate": overpenetrate, "breached_props": breached_props,
		"heat_seam": bool(shot_desc.get("heat_seam", false)), "breech_primed": bool(shot_desc.get("breech_primed", false))}
	ctx.events.shot_fired.emit(weapon, muzzle, end)


static func walk_extends(mutation: String, walk: Dictionary, clock: float) -> bool:
	return mutation == "cannon_lane_walk" and not walk.is_empty() and clock - float(walk["at"]) <= WALK_WINDOW


func _on_cannon_dashed(dir: Vector3) -> void:
	if ctx.player.abilities.cap(AbilityState.MOVEMENT, "family", "") != "split_lane":
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else _flat_aim()
	var centre := _ground_under(ctx.player.ball_position())
	if not cannon_turns.kicked(flat, centre, MindAttacks.LANE_HALF):
		_commit_cannon("split_lane", centre - flat * 10.0, centre, Weapons.RECOIL_REACH, Weapons.RECOIL_DAMAGE * cannon_turns.recoil_factor(), "special", false, cannon_turns.recoil_marks())
	if cannon_piton_staked():
		ctx.player.set_velocity_now(Vector3.ZERO, "piton_stake")
		_cannon_piton["recoil_cancelled"] = true
		_cannon_recoil_airborne = false
		_cannon_recoil_air_grace = 0.0
		last_cannon_piton = {
			"mode": "stake",
			"at": _cannon_piton["anchor"],
			"recoil_cancelled": true,
			"hits": 0,
			"walls_broken": [],
		}
	else:
		_cannon_recoil_airborne = true
		_cannon_recoil_air_grace = Weapons.CANNON_RECOIL_AIR_GRACE_S


func _plate_geometry(f: float) -> Dictionary:
	return ctx.player.yours({"kind": "cone", "apex": _ground_under(ctx.player.ball_position()), "dir": _flat_aim(),
		"length": 2.0 * MindAttacks.PLATE_HALF_BAND, "half_angle": MindAttacks.PLATE_HALF_SPAN, "fill": f})


func _fire_plate(f: float, shape: Dictionary) -> void:
	var apex: Vector3 = shape["apex"]
	var dir: Vector3 = shape["dir"]
	var damage := AbilityState.Gauge.scaled(f, Weapons.PLATE_DAMAGE_MIN, Weapons.PLATE_DAMAGE_MAX)
	_commit_cannon("plate", apex + dir * MindAttacks.PLATE_HALF_BAND, apex, shape["length"], damage, "special", true)
	last_burst = {"at": apex, "damage": damage * _damage_mod(Weapons.CANNON_LANE), "kind": "cannon_plate", "breaks_props": false}


func _on_cannon_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if strength < 0.05 or ctx.player.abilities.cap(AbilityState.SMASH, "family", "") != "rush":
		return
	var landing := _floor_at(at + Vector3.UP)
	var target := landing + _flat_aim() * 6.0
	var best := Weapons.RUSH_REACH
	var candidates := spatial_hash.query_radius(landing, Weapons.RUSH_REACH, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if enemy.has_method("is_dead") and enemy.is_dead():
			continue
		var d := Vector2(enemy.global_position.x - landing.x, enemy.global_position.z - landing.z).length()
		if d <= best:
			best = d
			target = enemy.global_position
	_commit_cannon("rush", target, landing, Weapons.RUSH_REACH, Weapons.RUSH_DAMAGE * clampf(strength, 0.5, 1.5),
		"drop_or_slam")
	var from_recoil_surf := _cannon_recoil_airborne or _cannon_recoil_air_grace > 0.0
	_cannon_recoil_airborne = false
	_cannon_recoil_air_grace = 0.0
	if from_recoil_surf and ctx.player.abilities.cap(AbilityState.MOVEMENT, "family", "") == "split_lane":
		ctx.player.abilities.grant(AbilityState.MOVEMENT)
		effects.ring(landing, 3.0, Palette.ANCIENT)
		last_cannon_recoil_reset = {"at": landing, "clock": _clock}
	if wake_follows("drop_or_slam", ctx.player.abilities.cap(AbilityState.SMASH, "mutation", "")):
		_lay_wake(landing)


static func wake_follows(source: String, mutation: String) -> bool:
	return source == "drop_or_slam" and mutation == "cannon_rush_wake"


func _track_wake() -> void:
	if ctx.player.abilities.cap(AbilityState.SMASH, "mutation", "") != "cannon_rush_wake":
		if not _wake.is_empty():
			_wake.clear()
		return
	if ctx.player.kit.slamming:
		if _wake.is_empty() or float(_wake["until"]) < INF:
			_wake = {"from": ctx.player.ball_position(), "until": INF}
	elif not _wake.is_empty() and float(_wake["until"]) == INF:
		_wake["until"] = _clock + WAKE_GRACE


func _lay_wake(landing: Vector3) -> void:
	var wake := _wake
	_wake = {}
	if wake.is_empty() or _clock > float(wake["until"]):
		return
	var from: Vector3 = wake["from"]
	var back := Vector3(from.x - landing.x, 0.0, from.z - landing.z)
	back = back.normalized() if back.length() >= WAKE_MIN_TRAVEL else -_flat_aim()
	var reach: float = Weapons.CANNON_LANE_REACH * ctx.tuning.mod("weapon_range")
	_commit_cannon("lane", landing + back * 10.0, landing, reach, Weapons.LANE_DAMAGE * WAKE_DAMAGE, "item_proc")


const CannonAugments := preload("res://src/movement/augments.gd")
var _recital_index := 0
var _recital_at := -INF
static var _exposure_mesh: ArrayMesh
static var _exposure_material: ShaderMaterial


func _cannon_audio() -> Variant:
	var presentation = ctx.root.get("presentation")
	return presentation.audio if presentation != null else null


func _cannon_note(entry: Dictionary) -> void:
	var audio = _cannon_audio()
	if audio != null:
		var kind: String = {"weapon": "cannon_weapon", "line": "cannon_line_live", "drop_or_slam": "cannon_smash"}.get(entry["source"], "cannon_live")
		if entry["family"] == "split_lane" and entry["source"] == "special" and not entry["options"].has("budget"):
			kind = "cannon_recoil"
		audio.cannon_family(entry["family"], false, kind)


func _cannon_line_geometry(fraction: float) -> Dictionary:
	var kit = ctx.player.kit
	var ball: Vector3 = ctx.player.ball_position()
	var from := _ground_under(ball)
	var dir := _flat_aim()
	var ahead := Weapons.CANNON_LANE_REACH - MindAttacks.LANE_HALF
	if kit.hooked and kit.on_body:
		dir = Vector3(kit.anchor.x - ball.x, 0.0, kit.anchor.z - ball.z).normalized()
		if dir.length() < 0.01:
			dir = _flat_aim()
		ahead = Vector2(kit.anchor.x - ball.x, kit.anchor.z - ball.z).length() + Weapons.LANE_CHARGE_PAST
	elif kit.hooked:
		var floor = _cannon_floor(kit.anchor)
		if floor != null:
			from = floor
			var normal: Vector3 = kit.anchor_normal
			if absf(normal.y) < 0.7 and Vector2(normal.x, normal.z).length() > 0.01:
				dir = Vector3(normal.x, 0.0, normal.z).normalized()
		else:
			dir = Vector3(kit.anchor.x - ball.x, 0.0, kit.anchor.z - ball.z).normalized()
			if dir.length() < 0.01:
				dir = _flat_aim()
	return ctx.player.yours({"kind": "line", "from": from, "to": from + dir * ahead,
		"full_to": from + dir * ahead, "width": MindAttacks.LANE_HALF * 2.0, "fill": fraction})


func _cannon_line_body(target: Node3D, fraction: float, mult: float) -> void:
	_cannon_line_fire(fraction, mult, target)


func _cannon_line_world(anchor: Vector3, fraction: float, mult: float) -> void:
	_cannon_line_fire(fraction, mult, null)
	_arm_cannon_piton(anchor, ctx.player.kit.anchor_normal, mult)


func _cannon_line_fire(fraction: float, mult: float, target: Node3D) -> void:
	var shape := _cannon_line_geometry(fraction)
	var from: Vector3 = shape["from"]
	var to: Vector3 = shape["to"]
	_commit_cannon("lane", to, from, from.distance_to(to) + MindAttacks.LANE_HALF,
		Weapons.LANE_CHARGE_DAMAGE * mult, "line", false,
		{"warn": Weapons.LANE_CHARGE_WARN, "live": Weapons.LANE_CHARGE_LIVE,
		"from": from, "dir": (to - from).normalized(), "ahead": from.distance_to(to), "forced": target,
		"discovery": "cannon_lane_charge"})
	var audio = _cannon_audio()
	if audio != null:
		audio.cannon_line(ctx.player.chain.combo)


func _cannon_floor(at: Vector3) -> Variant:
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.1,
		at - Vector3.UP * Weapons.VOID_DROP, CannonAugments.WORLD_MASK))
	return hit["position"] if not hit.is_empty() and (hit["normal"] as Vector3).y >= 0.7 else null


func _cannon_recital(family: String, at: Vector3) -> void:
	if _clock - _recital_at > Weapons.RECITAL_SECONDS:
		_recital_index = 0
	if family == MindAttacks.FAMILIES[_recital_index]:
		if _recital_index == 0:
			_recital_at = _clock
		_recital_index += 1
	elif family == "lane":
		_recital_at = _clock
		_recital_index = 1
	else:
		_recital_index = 0
	if _recital_index == MindAttacks.FAMILIES.size():
		_recital_index = 0
		_discover("cannon_recital", at)
		var audio = _cannon_audio()
		if audio != null:
			audio.cannon_motif("cannon_recital", true)


func _cannon_set_piece_hit(enemy: Node3D, damage: float, at: Vector3, landing: bool, mortar: bool, budget: Dictionary) -> float:
	if enemy.has_method("_apply_posture") and enemy.has_method("staggered"):
		if landing and enemy.staggered():
			return _ult_hit(enemy, "ultimate", damage, at, true)
		var judged: Dictionary = enemy.judge_hit("slam" if landing else "cannon",
			damage if landing else damage * Ultimate.WARDEN_VOLLEY, landing, 0)
		var id := enemy.get_instance_id()
		var spent := float(budget.get(id, 0.0))
		judged["gain"] = minf(float(judged.get("gain", 0.0)), maxf(0.0, Ultimate.cap_for_warden(enemy) - spent))
		judged["shatter"] = false
		judged["crack"] = false
		budget[id] = spent + float(judged["gain"])
		enemy._apply_posture(judged)
		effects.spark(enemy.global_position + Vector3.UP, Palette.SLATE)
		return 0.0
	return _ult_hit(enemy, "slam" if mortar and landing else "ultimate", damage, at, landing)


func _cannon_expose(enemy: Node3D, window: float, verb: String) -> void:
	var id := enemy.get_instance_id()
	var mark: MeshInstance3D = enemy.get_node_or_null("CannonExposure")
	if mark == null:
		if _exposure_mesh == null:
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 24:
				if i % 6 == 0:
					continue
				var a := TAU * i / 24.0
				var b := TAU * (i + 0.8) / 24.0
				for p in [Vector2(a, 1.1), Vector2(b, 1.1), Vector2(a, 1.25),
					Vector2(b, 1.1), Vector2(b, 1.25), Vector2(a, 1.25)]:
					surface.add_vertex(Vector3(cos(p.x) * p.y, 0.12, sin(p.x) * p.y))
			_exposure_mesh = surface.commit()
			_exposure_material = ShaderMaterial.new()
			var shader := Shader.new()
			shader.code = "shader_type spatial; render_mode unshaded, cull_disabled; uniform vec4 tint : source_color; instance uniform float left = 1.0; void fragment(){ ALBEDO = tint.rgb; ALPHA = left; }"
			_exposure_material.shader = shader
			_exposure_material.set_shader_parameter("tint", Palette.ANCIENT)
			_exposure_mesh.surface_set_material(0, _exposure_material)
		mark = MeshInstance3D.new()
		mark.name = "CannonExposure"
		mark.mesh = _exposure_mesh
		enemy.add_child(mark)
	if enemy is EnemyBase:
		(enemy as EnemyBase).has_combat_mark = true
	mark.set_instance_shader_parameter("left", 1.0)
	_exposed[id] = {"until": _clock + window, "verb": verb, "window": window, "mark": mark}


static var _arc_mark_mesh: ArrayMesh
var _arc_mark_pool: Array[MeshInstance3D] = []


static func _arc_key(id: int) -> String:
	return "arc:%d" % id


func _arc_marked(enemy: Node3D) -> bool:
	if _exposed.is_empty():
		return false
	var row = _exposed.get(_arc_key(enemy.get_instance_id()))
	return row != null and float((row as Dictionary).get("until", -INF)) > _clock


func _arc_mark(enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		return
	var id := enemy.get_instance_id()
	var radius := _hull(enemy)
	var mark: MeshInstance3D = enemy.get_node_or_null("ArcMark")
	if mark == null or mark.is_queued_for_deletion():
		while not _arc_mark_pool.is_empty():
			var pooled_mark: MeshInstance3D = _arc_mark_pool.pop_back()
			if is_instance_valid(pooled_mark) and not pooled_mark.is_queued_for_deletion():
				mark = pooled_mark
				break
		if mark == null or mark.is_queued_for_deletion():
			mark = arc_mark_view()
		mark.visible = true
		enemy.add_child(mark)
	else:
		mark.visible = true
	if enemy is EnemyBase:
		(enemy as EnemyBase).has_combat_mark = true
	var parent_scale: Vector3 = enemy.global_basis.get_scale()
	mark.scale = Vector3(radius / maxf(parent_scale.x, 0.0001), 1.0, radius / maxf(parent_scale.z, 0.0001))
	mark.set_instance_shader_parameter("left", 1.0)
	var before: Dictionary = _exposed.get(_arc_key(id), {})
	_exposed[_arc_key(id)] = {"kind": ARC_MARK_KIND, "id": id, "until": _clock + ARC_MARK_SECONDS,
		"window": ARC_MARK_SECONDS, "radius": radius, "mark": mark,
		"live_until": before.get("live_until", -INF), "jumps": before.get("jumps", 0)}


# A timed shot is never wasted on a machine that dies of it: the mark goes to the nearest one still standing.
func _mark_or_next(enemy: Node3D, at: Vector3, jumps: int, seconds: float) -> void:
	var takes := enemy
	if DamageDoor.dead(enemy):
		takes = nearest_enemy(at, LIVE_MARK_RANGE_M, [enemy])
		if takes == null:
			return
		var fx: Effects = effects
		fx.arc(at, takes.global_position, Palette.ARC)
	set_mark_live(takes, jumps, seconds)


func pass_mark_on(enemy: Node3D, at: Vector3) -> void:
	var left := live_mark_left(enemy)
	if left > 0.0:
		_mark_or_next(enemy, at, _spend_live_mark(enemy), left)


func set_mark_live(enemy: Node3D, jumps: int, seconds := LIVE_MARK_SECONDS) -> void:
	# Anew each time, so that an older mark's end never cuts this one short.
	_arc_mark(enemy)
	var row: Dictionary = _exposed[_arc_key(enemy.get_instance_id())]
	row["live_until"] = _clock + seconds
	row["jumps"] = jumps
	# The ground ring alone is lost at speed, so a live mark also rings the machine at its middle.
	var mark: MeshInstance3D = row["mark"]
	var belt := mark.get_node_or_null("Live") as MeshInstance3D
	if belt == null:
		belt = MeshInstance3D.new()
		belt.name = "Live"
		belt.mesh = _arc_ring()
		mark.add_child(belt)
	belt.position = Vector3.UP * _hull(enemy)
	belt.scale = Vector3(1.25, 4.0, 1.25)
	belt.visible = true


func live_mark_left(enemy: Node3D) -> float:
	if not _arc_marked(enemy):
		return 0.0
	var row: Dictionary = _exposed[_arc_key(enemy.get_instance_id())]
	return maxf(0.0, minf(float(row.get("live_until", -INF)), float(row["until"])) - _clock)


# A ram beside a marked machine sets its mark off as well, so nobody has to turn back for it.
func _marked_near(enemy: Node3D) -> Node3D:
	if live_mark_left(enemy) > 0.0:
		return enemy
	var best: Node3D = null
	var best_m := LIVE_MARK_RANGE_M
	for row: Dictionary in _exposed.values():
		if float(row.get("live_until", -INF)) <= _clock:
			continue
		var held := instance_from_id(int(row["id"])) as Node3D
		if not is_instance_valid(held) or _is_down(held):
			continue
		var far := held.global_position.distance_to(enemy.global_position)
		if far < best_m:
			best_m = far
			best = held
	return best


func _spend_live_mark(enemy: Node3D) -> int:
	if enemy == null or _exposed.is_empty() or live_mark_left(enemy) <= 0.0:
		return 0
	var row: Dictionary = _exposed[_arc_key(enemy.get_instance_id())]
	row["live_until"] = -INF
	_hide_live_belt(row)
	return int(row["jumps"])


static func _hide_live_belt(row: Dictionary) -> void:
	var mark: Variant = row.get("mark")
	if not is_instance_valid(mark):
		return
	var body: Node3D = mark
	var belt := body.get_node_or_null("Live") as MeshInstance3D
	if belt != null:
		belt.visible = false


func _on_charge_bounced(at: Vector3) -> void:
	var sparks: Effects = effects
	sparks.spark(at, ClassDef.KEST_COLOR)


static func _is_down(body: Node) -> bool:
	return bool(body.call("is_dead"))


static func _dealt_of(hit: Dictionary) -> float:
	var result: Dictionary = hit.get("result", {})
	return float(result.get("dealt", 0.0))


# The harder the ram, the harder the lightning, so rolling fast into the marked machine is what pays.
func _ram_the_live_mark(enemy: Node3D, at: Vector3, dealt: float, jumps: int) -> void:
	if dealt <= 0.0:
		return
	var sparks: Effects = effects
	sparks.ring(at, 2.4, Palette.ARC)
	var _last := _chain(enemy, at, {"damage": dealt * LIVE_MARK_SHARE, "chain_jumps": jumps, "chain_range": LIVE_MARK_RANGE_M,
		"chain_falloff": LIVE_MARK_FALLOFF, "color": Palette.ARC, "kind": ARC_MARK_KIND, "knock": 10.0, "source": "special"})


static func arc_mark_view() -> MeshInstance3D:
	var mark := MeshInstance3D.new()
	mark.name = "ArcMark"
	mark.mesh = _arc_ring()
	return mark


static func _arc_ring() -> ArrayMesh:
	if _arc_mark_mesh != null:
		return _arc_mark_mesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		if i % 4 == 3:
			continue
		var a := TAU * i / 16.0
		var b := TAU * (i + 0.7) / 16.0
		for p in [Vector2(a, 0.86), Vector2(b, 0.86), Vector2(a, 1.0),
			Vector2(b, 0.86), Vector2(b, 1.0), Vector2(a, 1.0)]:
			surface.add_vertex(Vector3(cos(p.x) * p.y, 0.14, sin(p.x) * p.y))
	_arc_mark_mesh = surface.commit()
	var material := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = "shader_type spatial; render_mode unshaded, cull_disabled; uniform vec4 tint : source_color; instance uniform float left = 1.0; void fragment(){ ALBEDO = tint.rgb; ALPHA = left; }"
	material.shader = shader
	material.set_shader_parameter("tint", Palette.ARC)
	_arc_mark_mesh.surface_set_material(0, material)
	return _arc_mark_mesh


func _drop_exposed(key) -> void:
	var row = _exposed.get(key)
	if row is Dictionary:
		_hide_live_belt(row)
		var mark = row.get("mark")
		if is_instance_valid(mark):
			if mark.get_parent() != null:
				mark.get_parent().remove_child(mark)
			if mark is MeshInstance3D and mark.name == "ArcMark" and not mark.is_queued_for_deletion() and _arc_mark_pool.size() < 64:
				(mark as MeshInstance3D).visible = false
				_arc_mark_pool.append(mark as MeshInstance3D)
			else:
				mark.queue_free()
	_exposed.erase(key)


func _clear_exposed() -> void:
	for key in _exposed.keys():
		_drop_exposed(key)


func _step_cannon_exposure() -> void:
	for key in _exposed.keys():
		var row: Dictionary = _exposed[key]
		var left := float(row["until"]) - _clock
		var mark = row.get("mark")
		if left <= 0.0 or not is_instance_valid(instance_from_id(int(row.get("id", key)))):
			_drop_exposed(key)
		elif is_instance_valid(mark):
			mark.set_instance_shader_parameter("left", left / float(row["window"]))
			if row.has("live_until") and float(row["live_until"]) <= _clock:
				_hide_live_belt(row)

const LINE_LOAD_SECONDS := 4.0
const LINE_REEL_DAMAGE := 10.0
const LINE_REEL_KNOCK := 12.0
const REEL_BURST := 8.0

var _cast_pending := {}
var _armour_known := {}
var _bite_pending := false


func line_load() -> Dictionary:
	return _line_load.duplicate()


func _bite_load() -> void:
	if not _line_load.is_empty():
		_bite_pending = true


func _step_line(intent, delta: float) -> void:
	var had_buffer := _line_buffer > 0.0
	if had_buffer:
		_line_buffer = maxf(0.0, _line_buffer - delta)
	if intent.cancel_pressed:
		_line_buffer = 0.0
		had_buffer = false
	var abilities = ctx.player.abilities
	var kit = ctx.player.kit
	if _bite_pending:
		_bite_pending = false
		if not _line_load.is_empty() and kit.hooked:
			var waiting := _line_load
			_line_load = {}
			_fire_line_skill(String(waiting["id"]), float(waiting["fraction"]))
			_discover("loaded_line", kit.anchor)
	if not _line_load.is_empty():
		_line_load["left"] = float(_line_load["left"]) - delta
		if float(_line_load["left"]) <= 0.0:
			var gone := String(_line_load["id"])
			_line_load = {}
			ctx.events.line_skill_expired.emit(gone)
	var id: String = abilities.id_of(AbilityState.LINE)
	if not _line_skills.has(id):
		return
	var gauge = abilities.gauge(AbilityState.LINE)
	var fraction := 1.0
	if gauge != null:
		if gauge.charging and (intent.line_pressed or intent.cancel_pressed):
			_line_buffer = 0.0
			gauge.cancel()
			ctx.player.indicator.collapse(AbilityState.LINE)
			ctx.events.gauge_cancelled.emit(id, "cancel")
			return
		if not gauge.charging:
			if intent.line_pressed:
				if _line_load.is_empty() and abilities.ready(AbilityState.LINE):
					_line_buffer = 0.0
					gauge.begin()
					ctx.events.gauge_charging.emit(id)
				else:
					var load_wait := float(_line_load["left"]) if not _line_load.is_empty() else 0.0
					var wait := maxf(load_wait, _slot_ready_wait(abilities, AbilityState.LINE))
					if wait > 0.0 and wait <= FeelTuning.live().action_buffer_s + 0.0001:
						_line_buffer = FeelTuning.live().action_buffer_s
					else:
						_line_cast_ok()
			elif had_buffer and _line_load.is_empty() and abilities.ready(AbilityState.LINE):
				_line_buffer = 0.0
				gauge.begin()
				ctx.events.gauge_charging.emit(id)
		if not gauge.charging:
			ctx.player.indicator.clear(AbilityState.LINE)
			return
		if not gauge.step(delta, intent.line_held):
			ctx.player.indicator.set_shape(AbilityState.LINE, _line_skills[id]["geometry"].call(gauge.fraction()))
			return
		ctx.player.indicator.clear(AbilityState.LINE)
		fraction = gauge.fired_fraction
		if not abilities.ready(AbilityState.LINE) or not _line_load.is_empty():
			ctx.events.gauge_cancelled.emit(id, "blocked")
			return
		ctx.events.gauge_released.emit(id, fraction)
	elif intent.line_pressed:
		if _line_load.is_empty() and abilities.ready(AbilityState.LINE):
			_line_buffer = 0.0
		else:
			var load_wait := float(_line_load["left"]) if not _line_load.is_empty() else 0.0
			var wait := maxf(load_wait, _slot_ready_wait(abilities, AbilityState.LINE))
			if wait > 0.0 and wait <= FeelTuning.live().action_buffer_s + 0.0001:
				_line_buffer = FeelTuning.live().action_buffer_s
			else:
				_line_cast_ok()
			return
	elif had_buffer and _line_load.is_empty() and abilities.ready(AbilityState.LINE):
		_line_buffer = 0.0
	else:
		return
	_cast_line(id, fraction)


func _line_cast_ok() -> bool:
	if not _line_load.is_empty():
		ctx.events.verb_failed.emit("select", "loaded", ctx.player.ball_position())
		return false
	if not ctx.player.abilities.ready(AbilityState.LINE):
		_refuse_cast(AbilityState.LINE, "cooling")
		return false
	return true


func _cast_line(id: String, fraction: float) -> void:
	var abilities = ctx.player.abilities
	abilities.spend(AbilityState.LINE)
	ctx.events.slot_cast.emit(AbilityState.LINE, id, ctx.player.ball_position())
	if ctx.player.kit.hooked:
		_fire_line_skill(id, fraction)
		return
	var seconds := float(AbilityState.ABILITIES.get(id, {}).get("load_seconds", LINE_LOAD_SECONDS)) * leash_scale()
	_line_load = {"id": id, "fraction": fraction, "left": seconds}
	ctx.events.line_skill_loaded.emit(id, seconds)


func _fire_line_skill(id: String, fraction: float) -> void:
	var row: Dictionary = _line_skills.get(id, {})
	if row.is_empty():
		return
	var kit = ctx.player.kit
	var mult := float(ctx.player.chain.multiplier())
	var target: Node3D = _hooked_foe() if kit.on_body and is_instance_valid(kit.anchor_body) and not (id in AbilityState.BANK_LINES and Augments.anchor_line(kit.anchor_body)) else null
	var at: Vector3 = kit.anchor
	var on := "body" if target != null else "world"
	var prev_source := _forced_source
	_forced_source = "special"
	if target != null:
		row["on_body"].call(target, fraction, mult)
	else:
		row["on_world"].call(at, fraction, mult)
	_forced_source = prev_source
	last_line = {"id": id, "on": on, "target": target, "at": at, "fraction": fraction, "mult": mult}
	ctx.events.line_skill_fired.emit(id, target, at, on)


func _line_reel_body(target: Node3D, _fraction: float, mult: float) -> void:
	if target.has_method("is_dead") and target.is_dead():
		return
	_hit(target, "line", LINE_REEL_DAMAGE * mult, ctx.player.ball_position() - target.global_position, LINE_REEL_KNOCK, "", "special")


func _ult_volley(_beat: int, ball: Vector3, aim: Vector3, _heft_mult: float) -> int:
	var picks: Array = []
	var bias := deg_to_rad(Ultimate.VOLLEY_BIAS_DEG)
	var candidates := spatial_hash.query_radius(ball, Ultimate.VOLLEY_RADIUS, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if DamageDoor.dead(enemy):
			continue
		var gap: float = enemy.global_position.distance_to(ball)
		if gap > Ultimate.VOLLEY_RADIUS:
			continue
		var to: Vector3 = enemy.global_position - ball
		var biased: bool = aim.length() > 0.01 and to.length() > 0.01 and aim.angle_to(to) <= bias
		picks.append([(0.0 if biased else 100.0) + gap, enemy])
	picks.sort_custom(func(a, b): return a[0] < b[0])
	var weapon := active_weapon()
	var kind := weapon if weapon != "" else "ultimate"
	var hits := 0
	for entry in picks.slice(0, ultimate.volley_targets()):
		var enemy: Node3D = entry[1]
		effects.arc(ball + Vector3.UP * 0.5, enemy.global_position + Vector3.UP * 0.5, ctx.player.class_color())
		_ult_hit(enemy, kind, Ultimate.VOLLEY_DAMAGE * _heft_mult, ball, false)
		hits += 1
	return hits


func _ult_peak(at: Vector3) -> void:
	effects.ring(at, Ultimate.VOLLEY_RADIUS, ctx.player.class_color())


func _ult_landing(at: Vector3, heft_mult: float, chain_mult: float) -> Array:
	var radius: float = ultimate.landing_radius()
	effects.ring(at, radius, ctx.player.class_color())
	ctx.break_props(at, radius, "ultimate")
	var hits := 0
	var dealt := 0.0
	var candidates := spatial_hash.query_radius(at, radius, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if DamageDoor.dead(enemy):
			continue
		if enemy.global_position.distance_to(at) > radius:
			continue
		dealt += _ult_hit(enemy, "ultimate", Ultimate.LANDING_DAMAGE * heft_mult * chain_mult, at, true)
		hits += 1
	return [hits, dealt]


func _ult_hit(enemy: Node3D, kind: String, damage: float, from: Vector3, landing: bool) -> float:
	if enemy.has_method("_apply_posture") and enemy.has_method("staggered"):
		if landing and enemy.staggered():
			_discover("set_piece_core", enemy.global_position)
			var held: Node3D = ctx.player.smash_landing
			ctx.player.smash_landing = enemy
			_hit(enemy, "slam", damage, enemy.global_position - from, 0.0, "", "special", "slam")
			ctx.player.smash_landing = held
			return damage
		var punch := damage if landing else damage * Ultimate.WARDEN_VOLLEY
		ultimate.warden_posture(enemy, enemy.judge_hit("slam" if landing else kind, punch, landing, 0))
		effects.spark(enemy.global_position + Vector3.UP, Palette.SLATE)
		return 0.0
	if _target_class(enemy) == "boss":
		damage *= Ultimate.BOSS_MULT
	if not (enemy.has_method("knock") and enemy.has_method("flash")):
		strike(enemy, kind, damage, "", "special")
		return damage
	_hit(enemy, kind, damage, enemy.global_position - from, Ultimate.LANDING_KNOCK if landing else 3.0, "", "special",
		"slam" if landing else "")
	return damage


func _reel_burst(anchor: Vector3, _fraction: float, _mult: float) -> void:
	var body = ctx.player.body()
	var toward: Vector3 = anchor - body.global_position
	if toward.length() > 0.01:
		body.set_live_velocity(body.linear_velocity + toward.normalized() * REEL_BURST)


func _line_reel_geometry(f: float) -> Dictionary:
	var ball: Vector3 = ctx.player.ball_position()
	var kit = ctx.player.kit
	var to: Vector3 = kit.anchor if kit.hooked else ball + _flat_aim() * ctx.player.grapple_range()
	return ctx.player.yours({"kind": "line", "from": ball, "to": to, "width": 1.0, "full_to": to, "fill": f})


func _reset_cards() -> void:
	tally.reset()


func _step_cards(delta: float, shots: Array) -> void:
	tally.step(delta, shots)


func _card_aim() -> Dictionary:
	return tally.card_aim()


func _ordinary(enemy: Node3D) -> bool:
	var kind: String = spawn_kind_of(enemy)
	if kind in ["chaser", "lobber"]:
		return target_class(enemy) == "enemy"
	return Roster.has(kind) and Roster.faction_of(kind) == Roster.SWARM and target_class(enemy) == "adds"


func _tap_gather(aim := {}) -> bool:
	return tally.tap_gather(aim)


func _gather_pull(at: Vector3, radius: float, enemies = null) -> void:
	tally.gather_pull(at, radius, enemies)


func _grant_pressure(count: int) -> void:
	tally.grant_pressure(count)


func _run_gather(point: Vector3, valid: bool) -> bool:
	return tally.run_gather(point, valid)


func run_balance_card(point: Vector3, valid: bool, shot_desc := {}, source := "weapon") -> bool:
	return _run_balance(point, valid, shot_desc, source)


func _run_balance(point: Vector3, valid: bool, shot_desc := {}, source := "weapon") -> bool:
	var out: Dictionary = tally.run_balance_result(point, valid, shot_desc, source) if tally != null else {}
	if not bool(out.get("ok", false)):
		return false
	if bool(out.get("dispatched", false)):
		return true
	var cue_color: Color = out["cue_color"]
	effects.ring(point, Weapons.BALANCE_RADIUS, cue_color)
	if bool(out.get("paid", false)):
		effects.ring(point, Weapons.BALANCE_RADIUS * 0.72, Palette.AMBER)
		effects.shockwave(point, Weapons.BALANCE_RADIUS, Palette.LEDGER_CREAM)
	return true


func _clip_geometry(f: float) -> Dictionary:
	return tally.clip_geometry(f)


func _link_clips_body(target: Node3D, fraction: float, mult: float) -> void:
	tally.link_clips_body(target, fraction, mult)


func _link_clips_world(anchor: Vector3, fraction: float, mult: float) -> void:
	tally.link_clips_world(anchor, fraction, mult)


func _on_card_struck(enemy: Node3D, kind: String, force: float) -> void:
	tally.on_card_struck(enemy, kind, force)


func tally_tech(id: String, beat: int, ball: Vector3, aim: Vector3, heft: float) -> int:
	return tally.tech(id, beat, ball, aim, heft) if tally != null else 0


func tally_landing(id: String, at: Vector3, heft: float, chain: float) -> Array:
	return tally.landing(id, at, heft, chain) if tally != null else [0, 0.0]


func flail_hit(enemy: Node3D, damage: float, from: Vector3, knock: float) -> void:
	flung.emit(enemy)
	if (enemy.has_method("apply_posture_hit") and enemy.has_method("staggered")) or _target_class(enemy) == "boss":
		_ult_hit(enemy, "flail", damage, from, false)
		return
	if not (enemy.has_method("knock") and enemy.has_method("flash")):
		strike(enemy, "flail", damage, "", "flail")
		return
	_hit(enemy, "flail", damage, enemy.global_position - from, knock, "", "flail")



func _line_geometry(f: float) -> Dictionary:
	var from := _ground_under(ctx.player.ball_position())
	var length := AbilityState.Gauge.scaled(f, Weapons.LINE_MIN, Weapons.LINE_MAX)
	var shape: Dictionary = ctx.player.yours({"kind": "line", "from": from, "to": from + _flat_aim() * length, "width": Weapons.LINE_WIDTH,
		"full_to": from + _flat_aim() * Weapons.LINE_MAX, "fill": f})
	var points: Array = []
	for charge in _caught_line(shape):
		points.append(charge["pos"])
	shape["caught"] = points
	shape["bonus"] = 1.0 + Weapons.LINE_PER_CHARGE * mini(points.size(), Weapons.LINE_MAX_CAUGHT)
	ctx.player.indicator.set_shape("kest_caught", ctx.player.yours({"kind": "marks", "points": points}))
	return shape


func _caught_line(shape: Dictionary) -> Array:
	var live: Array = sticky.charges.duplicate()
	if ultimate != null:
		live.append_array(ultimate.caught_charges())
	return live.filter(func(c): return not c.get("_inert", false) and ((sticky.waits and sticky.charges.has(c))
		or in_line(shape["from"], shape["to"], shape["width"], c["pos"])))


func _sync_waiting_charges() -> void:
	var waits: bool = _knob("sticky_wait")
	if waits != sticky.waits:
		sticky.waits = waits
		devices.set_cap(Devices.MINI, Sticky.WAIT_LIVE if waits else Devices.MINI_CAP)
		devices.set_cap(Devices.STICKY, Sticky.WAIT_LIVE if waits else int(_knob("sticky_max_live")))


func _fire_line(f: float, shape: Dictionary) -> void:
	var caught := []
	var called: int = sticky.call_all(ctx.player.ball_position()) if sticky.waits else 0
	for charge in _caught_line(shape):
		if called > 0 and sticky.charges.has(charge):
			continue
		caught.append(sticky.take(charge) if sticky.charges.has(charge) else ultimate.take_charge(charge))
	if called > 0:
		ctx.player.keep_chain()
	var bonus := 1.0 + Weapons.LINE_PER_CHARGE * mini(caught.size() + called, Weapons.LINE_MAX_CAUGHT)
	var damage := AbilityState.Gauge.scaled(f, Weapons.LINE_DAMAGE_MIN, Weapons.LINE_DAMAGE_MAX) * bonus \
		* _damage_mod(Weapons.STICKY_CHARGE) * _cloak_shot()
	var snapped_tokens := {}
	for charge in caught:
		var tok: int = int(charge.get("snap_token", 0))
		if tok > 0 and not snapped_tokens.has(tok) and weapon_driver.consume_snap_window(tok):
			snapped_tokens[tok] = true
	for charge in caught:
		var tok: int = int(charge.get("snap_token", 0))
		_detonate(charge, snapped_tokens.has(tok))
	var hit := 0
	var from: Vector3 = shape["from"]
	var to: Vector3 = shape["to"]
	var candidates := spatial_hash.query_segment(from, to, float(shape["width"]) * 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if enemy.is_dead() or not in_line(from, to, shape["width"], enemy.global_position, _hull(enemy)):
			continue
		if _knob("line_marks") > 0.0:
			_marks[enemy.get_instance_id()] = _clock + _knob("line_marks")
		_hit(enemy, "line", damage, to - from, Weapons.LINE_KNOCK, "", "special")
		hit += 1
	var along: int = _knob("line_charges")
	for i in along:
		var spot: Vector3 = from.lerp(to, (float(i) + 0.5) / float(along))
		var fuse_charge: Dictionary = sticky.drop(spot, Weapons.MINI_DAMAGE * _damage_mod(Weapons.STICKY_CHARGE), Weapons.MINI_RADIUS,
			Weapons.MINI_FUSE, Weapons.MINI_ARM, _knob("sticky_reach"), _clock)
		fuse_charge["_source"] = "item_proc"
	effects.arc(from + Vector3.UP * 0.5, to + Vector3.UP * 0.5, ClassDef.KEST_COLOR)
	var crowd: Callable = ctx.crowd_shot
	if crowd.is_valid():
		var _met: int = crowd.call(from, to, float(shape["width"]) * 0.5, CROWD_PER_LINE)
	_start_cloak()
	last_burst = {"at": from, "to": to, "damage": damage, "hit": hit, "kind": "line", "caught": caught.size() + called,
		"breaks_props": not caught.is_empty() or called > 0}


func _throw_pole() -> bool:
	if _knob("yard_poles"):
		return false
	var from: Vector3 = ctx.player.ball_position()
	var pole = poles.throw(from, -ctx.player.drive_basis.z, ctx.player.planar_velocity().length())
	if pole != null:
		ctx.player.kit.offer_pole(pole)
		effects.arc(from, pole.global_position, Palette.ARC)
		effects.ring(pole.global_position, 2.2, Palette.ARC)
	return pole != null


func _leave_pole(velocity: Vector3) -> void:
	var kit = ctx.player.kit
	if _knob("yard_poles"):
		return
	if ctx.flow.in_play() and velocity.length() > 0.1 and kit.mount_normal != Vector3.ZERO:
		sable.launched_from(kit.mount_face)
	if _knob("throw_poles") and ctx.flow.in_play() and velocity.length() > 0.1 and kit.mount_normal != Vector3.ZERO \
			and (ultimate == null or not ultimate.active()):
		poles.stand(kit.mount_face, kit.mount_normal)


# Wakes the place the line hangs on, like a pole planted there.
func wake_place(at: Vector3) -> void:
	_plant_beachhead_pylon(at)


# The pole on the line is the live one: circle it and it strikes, like the one planted on a wall.
func _wake_pole() -> void:
	var body = ctx.player.kit.anchor_body
	if poles.owns(body):
		_plant_beachhead_pylon(body.global_position)


func _on_mounted(at: Vector3, banked_speed: float) -> void:
	if ultimate != null and ultimate.active() and ultimate.active_id() == "outpost":
		return
	if ctx.run.class_def == null or not ctx.flow.in_play():
		return
	if ctx.run.class_def.id == "pylon_engineer":
		_plant_beachhead_pylon(at)
	if _knob("throw_poles"):
		return
	var abilities = ctx.player.abilities
	if not abilities.cap(AbilityState.SPECIAL, "plant_discharge", false):
		return
	var prev_source := _forced_source
	_forced_source = "special"
	_discharge(at, banked_speed, "turret", null, 64 if _knob("plant_all") else -1)
	_forced_source = prev_source
	ctx.events.special_used.emit(abilities.id_of(AbilityState.SPECIAL), at)


func _discharge(at: Vector3, speed: float, kind: String, drawn_centre = null, limit := -1) -> void:
	var burst := discharge_preview(speed)
	var count: int = burst["targets"] if limit < 0 else limit
	var targets: Array
	if drawn_centre == null:
		targets = nearest_enemies(at, burst["radius"], count)
	else:
		targets = _nearest_in_ring(drawn_centre, burst["radius"], count)
	var color := Weapons.color(Weapons.PYLON_TURRET)
	for enemy in targets:
		var to: Vector3 = enemy.global_position
		effects.arc(at, to, color)
		_hit(enemy, kind, burst["damage"], to - at, Weapons.BURST_KNOCK, "", "", "burst")
	if _knob("discharge_chain"):
		for enemy in targets:
			if not is_instance_valid(enemy):
				continue
			var next := nearest_enemy(enemy.global_position, Weapons.BASE[Weapons.ARC_CASTER]["chain_range"], targets)
			if next != null:
				effects.arc(enemy.global_position, next.global_position, color)
				_hit(next, kind, burst["damage"] * 0.5, next.global_position - enemy.global_position, Weapons.BURST_KNOCK * 0.5, "", "", "spill")
	effects.ring(at, burst["radius"], color)
	var here: Context = ctx
	here.strike_crowd(at if drawn_centre == null else drawn_centre, burst["radius"])
	last_burst = burst.duplicate()
	last_burst["at"] = at
	last_burst["hit"] = targets.size()
	last_burst["kind"] = kind
	last_burst["breaks_props"] = false


func discharge_at(at: Vector3, speed: float) -> void:
	_discharge(at, speed, "arc")


func _nearest_in_ring(centre: Vector3, radius: float, limit: int) -> Array:
	var found := []
	var candidates := spatial_hash.query_radius(centre, radius, 2.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if not enemy.is_dead() and in_ring(centre, radius, enemy):
			found.append([enemy.global_position.distance_to(centre), enemy])
	found.sort_custom(func(a, b): return a[0] < b[0])
	return found.slice(0, limit).map(func(pair): return pair[1])


func _overdrive_blast(at: Vector3, scale := 1.0, shape := {}, radius_scale := 1.0, damage_scale := 1.0, boost := true) -> void:
	var p: Resource = _patterns[Weapons.RAPID_LASER]
	var damage: float = Weapons.OVERDRIVE_DAMAGE * scale * damage_scale * p.damage * _damage_mod(Weapons.RAPID_LASER) \
		/ Weapons.base_damage(Weapons.RAPID_LASER)
	var radius := Weapons.OVERDRIVE_RADIUS * scale * radius_scale
	var centre: Vector3 = shape.get("centre", at)
	var pull: bool = _knob("blast_pull") and not _echoing
	var hit := 0
	var candidates := spatial_hash.query_radius(centre, radius, 2.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if enemy.is_dead() or not in_ring(centre, radius, enemy):
			continue
		var away: Vector3 = enemy.global_position - at
		_hit(enemy, "runner", damage, -away if pull else away, Weapons.OVERDRIVE_KNOCK * scale, "", "", "overdrive")
		hit += 1
	if boost:
		_boost(Weapons.OVERDRIVE_SECONDS * p.special_scale)
	effects.ring(at, radius, ClassDef.RIVET_COLOR)
	var here: Context = ctx
	here.strike_crowd(centre, radius)
	last_burst = {"at": at, "radius": radius, "damage": damage, "hit": hit, "kind": "runner",
		"overdrive": _overdrive, "breaks_props": false}


func _boost(seconds: float) -> void:
	_overdrive = minf(Weapons.OVERDRIVE_MAX, _overdrive + seconds) if _overdrive > 0.0 else seconds
	_post_buff("overdrive", {"icon": "overdrive", "tone": Palette.COPPER, "kind": BuffLedger.KIND_TIMER,
		"duration_s": maxf(Weapons.OVERDRIVE_SECONDS, _overdrive), "left_s": _overdrive})
	if _knob("overdrive_immune"):
		ctx.player.grant_immunity(_overdrive)


func _step_sticky_weapon(intent, delta: float, shots: Array = []) -> void:
	var abilities = ctx.player.abilities
	var gauge = abilities.gauge(AbilityState.WEAPON)
	if gauge == null:
		return
	var p: Resource = _lob_pattern()
	if p != null and p.trigger == Pattern.TRIGGER_LOB_SNAP:
		for shot: Dictionary in shots:
			var skind := String(shot.get("kind", ""))
			if skind == WeaponDriver.SHOT_SNAP or skind == WeaponDriver.SHOT_SNAP_AIRBURST:
				if gauge.charging:
					gauge.cancel()
				ctx.player.indicator.clear("weapon")
				ctx.player.indicator.clear("landing")
				var tok: int = int(shot.get("token", 0))
				var targets: Array = []
				for c: Dictionary in sticky.live():
					if tok <= 0 or int(c.get("snap_token", 0)) == tok:
						targets.append(c)
				for c in targets:
					_detonate(sticky.take(c), true, shot)
				return
			if skind == WeaponDriver.SHOT_MISFIRE:
				if gauge.charging:
					var charge_gauge: Object = gauge
					charge_gauge.call("cancel")
				weapon_driver.set_lob_charging(false)
				var marks: Object = ctx.player.indicator
				marks.call("clear", "weapon")
				marks.call("clear", "landing")
				var held_now: AbilityState = abilities
				var _spent := held_now.spend(AbilityState.WEAPON)
				var dud_land := _throw_landing(0.0, 0.0)
				_throw_sticky(dud_land["point"], 0, true, 0.0, false, float(shot.get("damage_mult", 0.70)))
				return
		var snap: Dictionary = weapon_driver.state_snapshot()
		var snap_locked: bool = bool(snap.get("snap_locked", false))
		var can_open: bool = abilities.ready(AbilityState.WEAPON) and not snap_locked \
			and (float(p.floor_s) <= 0.601 or float(snap.get("cooldown", 0.0)) <= 0.0)
		var want_open: bool = intent.fire_pressed or (intent.fire_held and not snap_locked) or bool(snap.get("buffered", false))
		if not gauge.charging and want_open and can_open:
			weapon_driver.consume_buffer()
			gauge.begin()
		weapon_driver.set_lob_charging(gauge.charging)
		if not gauge.charging:
			ctx.player.indicator.clear("weapon")
			ctx.player.indicator.clear("landing")
			return
		var held_before: float = gauge.held
		var primer_hot_before: bool = bool(snap.get("primer_hot", false))
		if not gauge.step(delta, intent.fire_held):
			weapon_driver.set_lob_charging(gauge.charging)
			_draw_throw(_throw_landing(gauge.fraction(), gauge.held), gauge.fraction(), primer_hot_before)
			return
		weapon_driver.set_lob_charging(false)
		var landing := _throw_landing(gauge.fired_fraction, held_before)
		_draw_throw(landing, gauge.fired_fraction, primer_hot_before)
		if landing["blocked"]:
			ctx.player.indicator.collapse("weapon")
			ctx.player.indicator.collapse("landing")
			ctx.events.gauge_cancelled.emit(abilities.id_of(AbilityState.WEAPON), "blocked")
			return
		ctx.player.indicator.clear("weapon")
		ctx.player.indicator.clear("landing")
		abilities.spend(AbilityState.WEAPON)
		var thrower: PlayerBall = ctx.player
		var tok: int = weapon_driver.commit_lob_throw(1.0, primer_hot_before, not thrower.state.on_floor())
		_throw_sticky(landing["point"], tok, bool(landing.get("tail_drop", false)), gauge.fired_fraction, primer_hot_before)
		return
	if not gauge.charging and (intent.fire_pressed or intent.fire_held) and abilities.ready(AbilityState.WEAPON):
		gauge.begin()
	if not gauge.charging:
		ctx.player.indicator.clear("weapon")
		ctx.player.indicator.clear("landing")
		return
	if not gauge.step(delta, intent.fire_held):
		_draw_throw(_throw_landing(gauge.fraction()))
		return
	var landing := _throw_landing(gauge.fired_fraction)
	_draw_throw(landing)
	if landing["blocked"]:
		ctx.player.indicator.collapse("weapon")
		ctx.player.indicator.collapse("landing")
		ctx.events.gauge_cancelled.emit(abilities.id_of(AbilityState.WEAPON), "blocked")
		return
	ctx.player.indicator.clear("weapon")
	ctx.player.indicator.clear("landing")
	abilities.spend(AbilityState.WEAPON)
	_throw_sticky(landing["point"])


func _throw_origin() -> Vector3:
	return ctx.player.ball_position() + _flat_aim() * MUZZLE + Vector3.UP * 0.6


func _lob_pattern() -> Resource:
	var abilities = ctx.player.abilities
	return _patterns[abilities.cap(AbilityState.WEAPON, "pattern", abilities.id_of(AbilityState.WEAPON))]


func _throw_landing(f: float, held_s := -1.0) -> Dictionary:
	var p: Resource = _lob_pattern()
	var tail_drop := false
	var flat: Vector3
	if p != null and p.trigger == Pattern.TRIGGER_LOB_SNAP:
		var hold_time := held_s if held_s >= 0.0 else f * Weapons.STICKY_CHARGE_MAX
		var ride: bool = _knob("blast_ride")
		if hold_time < (Weapons.RIDE_TAP_S if ride else Weapons.STICKY_TAIL_HOLD_S):
			tail_drop = true
			var pv: Vector3 = ctx.player.planar_velocity()
			var tail_dir: Vector3 = -pv.normalized() if pv.length() > 0.5 else -_flat_aim()
			flat = ctx.player.ball_position() + tail_dir * Weapons.STICKY_TAIL_OFFSET
			if ride:
				return {"point": flat + Vector3.DOWN * 0.6, "blocked": false, "tail_drop": true}
		else:
			var reach := AbilityState.Gauge.scaled(f, 0.0, p.range_m * ctx.tuning.mod("weapon_range"))
			flat = ctx.player.ball_position() + _flat_aim() * reach
	else:
		var reach := AbilityState.Gauge.scaled(f, Weapons.STICKY_THROW_MIN, p.range_m * ctx.tuning.mod("weapon_range"))
		flat = ctx.player.ball_position() + _flat_aim() * reach
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(flat + Vector3.UP * 30.0, flat + Vector3.DOWN * 60.0, 1))
	if hit.is_empty():
		return {"point": flat + Vector3.DOWN * 0.9, "blocked": true, "tail_drop": tail_drop}
	return {"point": hit["position"], "blocked": false, "tail_drop": tail_drop}


func _sticky_ballistic_opts(feel: WeaponFeelProfile, landing: Vector3, frac: float, primer_hot: bool) -> Dictionary:
	# Thrown onto the landing ring: a longer hold and a hot primer make the throw flatter and quicker, never longer than the ring.
	var origin := _throw_origin()
	var pace := lerpf(feel.sticky_speed_range.x, feel.sticky_speed_range.y, clampf(frac, 0.0, 1.0)) * (1.25 if primer_hot else 1.0)
	var flight := clampf(origin.distance_to(landing) / pace, 0.2, 1.4)
	var vel := (landing - origin) / flight + Vector3.UP * (0.5 * float(feel.gravity_mps2) * flight)
	return {
		"velocity": vel,
		"gravity": float(feel.gravity_mps2),
		"bounces": int(feel.skip_bounces),
		"restitution": float(feel.sticky_restitution),
		"stick_normal_y": float(feel.sticky_stick_normal_y),
		"bank_bonus_mult": float(feel.sticky_bank_bonus_mult),
		"primer_hot": primer_hot,
		"flight": flight,
		"max_flight": 2.4,
	}


func _draw_throw(landing: Dictionary, frac := -1.0, primer_hot := false) -> void:
	var at: Vector3 = landing["point"]
	var blocked: bool = landing["blocked"]
	var feel: WeaponFeelProfile = WeaponFeelRegistry.profile_for(Weapons.STICKY_CHARGE)
	var pts: PackedVector3Array
	if feel != null and bool(feel.recoil_ballistics_enabled) and not bool(landing.get("tail_drop", false)) and frac >= 0.0:
		var bopts := _sticky_ballistic_opts(feel, at, frac, primer_hot)
		pts = Sticky.arc_points_ballistic(_throw_origin(), bopts["velocity"], bopts["flight"], float(bopts["gravity"]))
	else:
		pts = Sticky.arc_points(_throw_origin(), at)
	ctx.player.indicator.set_shape("weapon", ctx.player.yours({"kind": "arc",
		"points": pts, "blocked": blocked}))
	ctx.player.indicator.set_shape("landing", ctx.player.yours({"kind": "ring", "centre": at,
		"radius": _lob_pattern().bolt_radius * mass_radius_scale(), "blocked": blocked}))


func mass_radius_scale() -> float:
	if not ctx.tuning.world_one():
		return 1.0
	return 1.0 + MASS_K_RADIUS * clampf(ctx.run.mass / MASS_K_SATURATION, 0.0, 1.0)


func _throw_sticky(landing: Vector3, snap_token := 0, tail_drop := false, frac := 0.5, primer_hot := false, dmg_mult := 1.0) -> void:
	var p: Resource = _lob_pattern()
	var ability_lob: int = ctx.player.abilities.cap(AbilityState.WEAPON, "lob", 1)
	var pattern_lob: int = int(p.count) if p != null else 1
	var count: int = maxi(ability_lob, pattern_lob)
	var origin := _throw_origin()
	var crit := cloak_left > 0.0
	var damage: float = p.damage * _damage_mod(Weapons.STICKY_CHARGE) * _cloak_shot() * dmg_mult
	var ring: float = p.bolt_radius * mass_radius_scale()
	var radius: float = ring
	if ability_lob > 1:
		damage *= Weapons.RAIN_DAMAGE / float(ability_lob)
		radius *= Weapons.RAIN_RADIUS
	var live_cap: int = int(p.max_live) if (p != null and int(p.max_live) > 0) else int(_knob("sticky_max_live"))
	if sticky.waits:
		live_cap = Sticky.WAIT_LIVE
	devices.set_cap(Devices.STICKY, live_cap if sticky.waits else live_cap * count)
	var feel: WeaponFeelProfile = WeaponFeelRegistry.profile_for(Weapons.STICKY_CHARGE)
	var use_bal := feel != null and bool(feel.recoil_ballistics_enabled) and not tail_drop
	var eff_win: Vector2 = weapon_driver.state_snapshot().get("window_range", p.window_s if p != null else Vector2.ZERO)
	var scatter_r: float = ring if ability_lob > 1 else minf(ring * 0.55, 1.4)
	for i in count:
		var live: Array = sticky.live()
		if live.size() >= devices.cap(Devices.STICKY):
			var oldest: Dictionary = sticky.take(live[0])
			if not sticky.waits:
				_detonate(oldest)
		var spot := landing
		if count > 1:
			var angle := TAU * float(i) / float(count)
			spot = landing + Vector3(cos(angle), 0.0, sin(angle)) * scatter_r
		var bopts := _sticky_ballistic_opts(feel, spot, frac, primer_hot) if use_bal else {}
		var thrown: Dictionary = sticky.throw(origin, spot, damage, radius, _knob("sticky_fuse"), crit,
			_knob("sticky_reach"), _clock, _knob("sticky_ride"), tail_drop, bopts)
		thrown["_source"] = "weapon"
		if snap_token > 0 and p != null and p.trigger == Pattern.TRIGGER_LOB_SNAP:
			thrown["snap_mult"] = float(p.window_mult)
			if sticky.waits:
				weapon_driver.notify_lob_charge_gone(snap_token)
			else:
				sticky.set_snap_cue(thrown, eff_win, snap_token)
		if tail_drop and _knob("blast_ride"):
			_detonate(sticky.take(thrown))
	if feel != null and bool(feel.recoil_ballistics_enabled):
		var context: GameContext = ctx
		var aim_fwd2: Vector3 = context.aim_forward()
		var throw_dir: Vector3 = aim_fwd2.normalized() if aim_fwd2.length_squared() > 0.01 else _flat_aim()
		var _kick := apply_weapon_recoil(feel, throw_dir, {"kind": WeaponDriver.SHOT_THROW, "primer_hot": primer_hot})
	volleys += 1
	last_shot = {"weapon_id": Weapons.STICKY_CHARGE, "from": origin, "to": landing, "point": landing,
		"blocked": false, "bolts": count, "volley": volleys, "radius": radius, "tail_drop": tail_drop,
		"primer_hot": primer_hot, "misfire": dmg_mult < 0.99}
	refresh_kest_fuse_trace()
	ctx.events.shot_fired.emit(Weapons.STICKY_CHARGE, origin, landing)


func _detonate(charge: Dictionary, snapped := false, snap_shot := {}) -> void:
	var at: Vector3 = charge["pos"]
	var radius: float = charge["radius"]
	var damage: float = charge["damage"]
	var knock: float = Weapons.BASE[Weapons.STICKY_CHARGE]["knock"]
	if snapped:
		if not snap_shot.is_empty() and String(snap_shot.get("kind", "")) == WeaponDriver.SHOT_SNAP_AIRBURST:
			damage *= float(snap_shot.get("damage_mult", Weapons.STICKY_SNAP_MULT))
			radius *= float(snap_shot.get("radius_mult", Weapons.STICKY_SNAP_RADIUS_MULT))
			knock *= float(snap_shot.get("knock_mult", Weapons.STICKY_SNAP_KNOCK_MULT))
		else:
			damage *= float(charge.get("snap_mult", Weapons.STICKY_SNAP_MULT))
			radius *= Weapons.STICKY_SNAP_RADIUS_MULT
			knock *= Weapons.STICKY_SNAP_KNOCK_MULT
	if _knob("blast_ride") and not charge.has("_kest_cast"):
		damage *= Weapons.RIDE_DAMAGE
	if _knob("sticky_grow"):
		damage *= 1.0 + Weapons.GROW_PER_SECOND * minf(Weapons.GROW_MAX_SECONDS, _clock - float(charge.get("born", _clock)))
	if bool(charge.get("relay_overclock", false)):
		damage *= 1.55 if _evolution_live("command_grid") else 1.35
	var charge_src: String = charge.get("_source", "weapon")
	var on_metal := false
	var candidates := spatial_hash.query_line(at, at, radius * (1.0 + AbilityState.FORGIVENESS)) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if enemy.is_dead():
			continue
		var gap := Footprint.body_gap(enemy, at, _hull(enemy))
		if gap > radius * (1.0 + AbilityState.FORGIVENESS):
			continue
		var dealt := damage
		if float(enemy.get("plating") if enemy.get("plating") != null else 0.0) > 0.0:
			dealt *= _knob("sticky_breach")
		on_metal = on_metal or gap < STUFF_REACH
		if _marks.get(enemy.get_instance_id(), -1.0) > _clock:
			dealt *= Weapons.MARK_BONUS
		if charge.has("_kest_cast"):
			ultimate.blast_hit(charge, enemy, dealt, at)
		else:
			_hit(enemy, "sticky", dealt, enemy.global_position - at, knock, "", charge_src)
	if snapped:
		effects.ring(at, radius * 0.88, Palette.SAND)
		effects.ring(at, radius, Palette.AMBER)
	else:
		effects.ring(at, radius, ClassDef.KEST_COLOR)
	# An item's borrowed spark stays light.
	if charge_src != "item_proc":
		effects.blast(at, radius, "metal" if on_metal else _stuff_under(at))
	ctx.break_props(at, radius, "sticky")
	ctx.events.sticky_detonated.emit(at, charge["crit"])
	if charge_src != "item_proc" and _synergy_live("pack_relay"):
		trigger_pack_relay(at, "sticky")
	_rocket_jump(at)
	_start_cloak()
	var tok: int = int(charge.get("snap_token", 0))
	if tok > 0 and not snapped:
		var still_live := false
		for other in sticky.charges:
			if int(other.get("snap_token", 0)) == tok:
				still_live = true
				break
		if not still_live:
			weapon_driver.notify_lob_charge_gone(tok)
	if _knob("sticky_chain") > 0.0:
		var live: Array = sticky.charges.duplicate()
		live.append_array(ultimate.caught_charges())
		for other in live:
			if other.get("_inert", false) or (not sticky.charges.has(other) and not ultimate.caught_charges().has(other)):
				continue
			if (other["pos"] as Vector3).distance_to(at) <= _knob("sticky_chain"):
				_detonate(sticky.take(other) if sticky.charges.has(other) else ultimate.take_charge(other))


func _rocket_jump(at: Vector3) -> void:
	var player = ctx.player
	if not player.abilities.cap(AbilityState.MOVEMENT, "rocket", false) or _rocket_left > 0.0:
		return
	if not player.intent.jump_held and not _knob("rocket_auto"):
		return
	var away: Vector3 = player.ball_position() - at
	var reach := away.length()
	if reach > Weapons.ROCKET_REACH:
		return
	if _knob("blast_ride"):
		_ride_blast(at)
		return
	var dir := (away.normalized() if reach > 0.01 else Vector3.ZERO) + Vector3.UP
	dir = dir.normalized()
	var speed := AbilityState.Gauge.scaled(1.0 - reach / Weapons.ROCKET_REACH, Weapons.ROCKET_MIN, Weapons.ROCKET_MAX)
	var v: Vector3 = player.state.velocity
	var gain := maxf(0.0, speed - v.dot(dir))
	player.add_external_accel(dir * gain / get_physics_process_delta_time())
	_rocket_left = AbilityState.floored(Weapons.ROCKET_COOLDOWN, rocket_cooldown_scale)
	ctx.events.rocket_jumped.emit(at, speed)


# The blast throws the ball on along its own way. It never takes speed.
func _ride_blast(at: Vector3) -> void:
	var player = ctx.player
	var v: Vector3 = player.state.velocity
	var flat: Vector3 = player.planar_velocity()
	var way: Vector3 = flat.normalized() if flat.length() > 1.0 else _flat_aim()
	var dir := (way + Vector3.UP * Weapons.RIDE_LIFT).normalized()
	var along := v.dot(dir)
	var speed := maxf(along, minf(Augments.LAUNCH_CEILING, maxf(Weapons.ROCKET_MIN, along + Weapons.RIDE_PUSH)))
	player.add_external_accel(dir * (speed - along) / get_physics_process_delta_time())
	player.keep_chain()
	_rocket_left = AbilityState.floored(Weapons.RIDE_COOLDOWN, rocket_cooldown_scale)
	ctx.events.rocket_jumped.emit(at, speed)


func _on_demo_slammed(at: Vector3) -> void:
	if not ctx.flow.in_play():
		return
	var heading: Vector3 = ctx.player.planar_velocity()
	var turn := atan2(heading.z, heading.x) if heading.length() > 0.5 else 0.0
	var count: int = _knob("mini_count")
	var scale := 1.0
	if _knob("slam_fall_scale"):
		scale = clampf(ctx.player.kit.slam_landed / Weapons.DIVE_FALL, 1.0, Weapons.DIVE_MAX)
	var linger: float = _knob("mini_linger")
	var mass_scale := mass_radius_scale()
	for i in count:
		var angle := turn + TAU * float(i) / float(count)
		var spot := at + Vector3(cos(angle), 0.0, sin(angle)) * Weapons.MINI_SPREAD * sqrt(scale)
		var slam_charge: Dictionary = sticky.drop(spot, Weapons.MINI_DAMAGE * scale * _damage_mod(Weapons.STICKY_CHARGE), Weapons.MINI_RADIUS * sqrt(scale) * mass_scale,
			linger if linger > 0.0 else Weapons.MINI_FUSE, 0.0 if linger > 0.0 else Weapons.MINI_ARM, _knob("sticky_reach"), _clock)
		slam_charge["_source"] = "drop_or_slam"


func _on_blink(from: Vector3, to: Vector3) -> void:
	effects.ring(from, 2.5, ClassDef.KEST_COLOR)
	_start_cloak()
	if _knob("blink_cut"):
		var candidates := spatial_hash.query_segment(from, to, Weapons.BLINK_CUT_WIDTH * 0.5) if spatial_hash.size() > 0 else _enemies_pool()
		for enemy in candidates:
			if not enemy.is_dead() and in_line(from, to, Weapons.BLINK_CUT_WIDTH, enemy.global_position, _hull(enemy)):
				_hit(enemy, "sticky", _patterns[Weapons.STICKY_CHARGE].damage * _damage_mod(Weapons.STICKY_CHARGE), to - from, EventKinds.IMPACT["proc"]["knock"], "", "item_proc", "proc")
	if _knob("smoke_cloud") > 0.0:
		_cloud = {"at": from, "left": _knob("smoke_cloud")}


func _start_cloak() -> void:
	if not ctx.player.abilities.cap(AbilityState.MOVEMENT, "cloak", false):
		return
	var fresh := cloak_left <= 0.0
	cloak_left = maxf(cloak_left, Weapons.CLOAK_SECONDS)
	_post_buff("cloak", {"icon": "cloak", "tone": Palette.STEEL, "kind": BuffLedger.KIND_TIMER,
		"duration_s": cloak_left, "left_s": cloak_left})
	if fresh:
		cloak_at = ctx.player.ball_position()
		_cloak_held = 0.0
		ctx.events.cloak_started.emit(cloak_left)


func _tick_cloak(delta: float) -> void:
	var kit = ctx.player.kit
	if not _cloud.is_empty():
		_cloud["left"] -= delta
		if _cloud["left"] <= 0.0:
			_cloud = {}
		elif ctx.player.ball_position().distance_to(_cloud["at"]) <= Weapons.SMOKE_CLOUD_RADIUS:
			_start_cloak()
	if _knob("glide_cloak") and kit.gliding:
		_start_cloak()
	kit.cloaked = cloak_left > 0.0
	if cloak_left <= 0.0:
		return
	_cloak_held += delta
	var holding: bool = _knob("cloak_hold_fast") and ctx.player.speed_tier() >= SpeedTier.FAST \
		and _cloak_held < Weapons.CLOAK_HOLD_MAX
	if not holding:
		cloak_left -= delta
	if cloak_left <= 0.0:
		cloak_left = 0.0
		kit.cloaked = false
		_clear_buff("cloak")
		ctx.events.cloak_broken.emit("faded")


func _cloak_shot() -> float:
	if cloak_left <= 0.0:
		return 1.0
	if not _knob("cloak_keep"):
		cloak_left = 0.0
		ctx.player.kit.cloaked = false
		_clear_buff("cloak")
		ctx.events.cloak_broken.emit("shot")
	return Weapons.CLOAK_CRIT


func cloak_sight() -> float:
	return _knob("cloak_sight")


func _on_proc_fact(kind: String) -> void:
	if ctx == null or ctx.player == null or ctx.player.tree == null or not ctx.player.tree.has_procs():
		return
	if not ctx.flow.in_play() or ctx.run.class_def == null:
		return
	if kind == "enemy_killed" and ctx.run.last_kill_triggerless:
		return
	for proc in ctx.player.tree.procs():
		if proc["on"] != kind:
			continue
		var key: String = "%s:%s" % [proc["node"], kind]
		if _clock < float(_proc_ready.get(key, -INF)):
			continue
		_proc_ready[key] = _clock + float(proc["gap"])
		(_actions[proc["do"]] as Callable).call(float(proc.get("scale", 1.0)))


func _proc_actions() -> Dictionary:
	var abilities = func(): return ctx.player.abilities
	return {
		"discharge": _proc_discharge,
		"blast": _proc_blast,
		"volley": _proc_volley,
		"charge": _proc_charges,
		"detonate": _proc_detonate,
		"grant_special": func(_scale: float): _grant_special(abilities.call()),
		"grant_move": func(_scale: float): abilities.call().grant(AbilityState.MOVEMENT),
		"refund_special": func(scale: float): _refund_special(abilities.call(), scale),
		"refund_move": func(scale: float): abilities.call().refund(AbilityState.MOVEMENT, scale),
		"overdrive": func(scale: float): _boost(scale),
		"air": func(_scale: float): ctx.player.state.air_actions = 1,
	}


func _grant_special(abilities) -> void:
	abilities.grant(abilities.pool_of(AbilityState.SPECIAL))


func _refund_special(abilities, scale: float) -> void:
	if scale <= 0.0:
		return
	var pool: String = abilities.pool_of(AbilityState.SPECIAL)
	if pool == AbilityState.SPECIAL:
		abilities.refund(AbilityState.SPECIAL, scale)
	else:
		abilities.grant(pool)


func _proc_volley(scale: float) -> void:
	var weapon := active_weapon()
	if not _patterns.has(weapon) or ctx.player.abilities.cap(AbilityState.WEAPON, "lob", 0) > 0:
		return
	var is_cards: bool = ctx.player.abilities.cap(AbilityState.WEAPON, "cards", null) != null
	var is_lane: bool = not is_cards and ctx.player.abilities.cap(AbilityState.WEAPON, "family", "") == "lane"
	var p: Resource = _patterns[weapon]
	for i in int(scale):
		if is_cards:
			var aim := _card_aim()
			_run_balance(aim["point"], aim["valid"], {}, "item_proc")
		elif is_lane:
			var pulse_reach: float = float(p.lock_pulse_reach) if float(p.lock_pulse_reach) > 0.0 else float(p.range_m)
			_fire_cannon_lane(weapon, {
				"kind": WeaponDriver.SHOT_PULSE, "damage": float(p.damage), "reach": pulse_reach,
				"width_mult": float(p.lock_pulse_width_mult), "pierce": false, "breaks_props": false,
			}, "item_proc")
		else:
			_fire(weapon, "item_proc")


func _proc_discharge(scale: float) -> void:
	var prev_source := _forced_source
	_forced_source = "item_proc"
	_discharge(ctx.player.ball_position(), scale * Weapons.DISCHARGE_FULL_SPEED, "arc")
	_forced_source = prev_source


func _proc_blast(scale: float) -> void:
	var prev_source := _forced_source
	_forced_source = "item_proc"
	_overdrive_blast(ctx.player.ball_position(), scale, {}, 1.0, 1.0, false)
	_forced_source = prev_source


func _proc_detonate(scale: float) -> void:
	_detonate({"pos": _floor_at(ctx.player.ball_position()),
		"radius": Weapons.BASE[Weapons.STICKY_CHARGE]["bolt_radius"] * scale,
		"damage": _patterns[Weapons.STICKY_CHARGE].damage * _damage_mod(Weapons.STICKY_CHARGE) * scale,
		"crit": false, "born": _clock, "_source": "item_proc"})


func _proc_charges(scale: float) -> void:
	var ground := _floor_at(ctx.player.ball_position())
	var count := int(scale)
	for i in count:
		var angle := TAU * float(i) / float(count)
		var spot := ground + (Vector3(cos(angle), 0.0, sin(angle)) * Weapons.MINI_SPREAD if count > 1 else Vector3.ZERO)
		var proc_charge: Dictionary = sticky.drop(spot, Weapons.MINI_DAMAGE * _damage_mod(Weapons.STICKY_CHARGE), Weapons.MINI_RADIUS,
			Weapons.MINI_FUSE, Weapons.MINI_ARM, _knob("sticky_reach"), _clock)
		proc_charge["_source"] = "item_proc"


func _tick_upgrades(delta: float) -> void:
	var kit = ctx.player.kit
	_tick_echo(delta)
	_tick_rakes()
	_tick_aftershocks()
	_pulse_left = maxf(0.0, _pulse_left - delta)
	if _pulse_left <= 0.0:
		if kit.hooked and _knob("anchor_pulse") > 0.0:
			var prev_source := _forced_source
			_forced_source = "item_proc"
			_discharge(kit.anchor, Weapons.DISCHARGE_FULL_SPEED * 0.2, "arc")
			_forced_source = prev_source
			_pulse_left = _knob("anchor_pulse")
		elif kit.mounted and _knob("mount_pulse") > 0.0:
			var prev_source := _forced_source
			_forced_source = "item_proc"
			_discharge(ctx.player.ball_position(), kit.mount_banked * 0.5, "turret")
			_forced_source = prev_source
			_pulse_left = _knob("mount_pulse")
		elif kit.gliding and _knob("glide_bombs") > 0.0:
			var ground := _floor_at(ctx.player.ball_position())
			var glide_charge: Dictionary = sticky.drop(ground, Weapons.MINI_DAMAGE * _damage_mod(Weapons.STICKY_CHARGE), Weapons.MINI_RADIUS,
				Weapons.MINI_FUSE, Weapons.MINI_ARM, _knob("sticky_reach"), _clock)
			glide_charge["_source"] = "item_proc"
			_pulse_left = _knob("glide_bombs")
	_tick_sentry(delta)


func _on_dismounted_sentry(_velocity: Vector3) -> void:
	if _knob("sentry") > 0.0 and ctx.flow.in_play():
		var at: Vector3 = ctx.player.kit.mount_face + ctx.player.kit.mount_normal * 1.2
		var placed: Dictionary = devices.deploy(Devices.SENTRY, at)
		if int(placed["id"]) <= 0:
			return
		_sentry = {"at": at, "left": _knob("sentry"), "next": 0.0, "id": int(placed["id"])}
		if _synergy_live("pack_relay"):
			trigger_pack_relay(at, "pylon")


func _tick_sentry(delta: float) -> void:
	if _sentry.is_empty():
		return
	_sentry["left"] -= delta
	_sentry["next"] -= delta
	if _sentry["left"] <= 0.0:
		devices.remove(int(_sentry.get("id", 0)), "expired")
		_sentry = {}
		return
	if _sentry["next"] > 0.0:
		return
	var from: Vector3 = _sentry["at"]
	var target := nearest_enemy(from, Weapons.SENTRY_REACH, [])
	if target == null:
		return
	var p: Resource = _patterns[Weapons.PYLON_TURRET]
	_sentry["next"] = 1.0 / maxf(0.5, p.rate * Weapons.SENTRY_RATE)
	var dir: Vector3 = (target.global_position + Vector3.UP * 0.8 - from).normalized()
	bolts.fire({
		"origin": from, "dir": dir, "speed": p.speed, "max_dist": Weapons.SENTRY_REACH,
		"damage": p.damage * _damage_mod(Weapons.PYLON_TURRET), "kind": Weapons.strike_kind(Weapons.PYLON_TURRET),
		"weapon_id": Weapons.PYLON_TURRET, "radius": p.bolt_radius, "knock": p.knock, "chain_jumps": p.chain_jumps,
		"chain_range": p.chain_range, "chain_falloff": p.chain_falloff,
		"lattice_chain_falloff": p.lattice_chain_falloff, "color": Weapons.color(Weapons.PYLON_TURRET),
		"wave_amp": 0.0, "wave_hz": 0.0, "phase": 0.0,
		"source": "persistent_actor",
	})
	if _synergy_live("pack_relay"):
		trigger_pack_relay(from, "pylon")


func _step_devices(delta: float) -> void:
	if not _sentry.is_empty():
		devices.move(int(_sentry.get("id", 0)), _sentry["at"])
	for charge in ultimate.caught_charges():
		devices.move(int(charge.get("device_id", 0)), charge["pos"])
	for stake in ultimate.stakes.nodes:
		devices.move(stake.device_id, stake.global_position)
	for gone in devices.step(delta, ctx.player.ball_position()):
		if gone["kind"] == Devices.SENTRY:
			if int(_sentry.get("id", 0)) == int(gone["id"]):
				_sentry = {}
		elif gone["kind"] == Devices.SABLE_STAKE:
			ultimate.stakes.recall(int(gone["id"]))
		elif gone["kind"] in [Devices.KEST_MINE, Devices.KEST_RAID]:
			ultimate.payloads.recall(int(gone["id"]))
		else:
			var recaller: Sticky = sticky
			var _recalled := recaller.recall(int(gone["id"]))


func _on_slammed_upgrade(at: Vector3, _strength: float, _flatness: float) -> void:
	var abilities = ctx.player.abilities
	if not ctx.flow.in_play() or not abilities.cap(AbilityState.SMASH, "spends_special", false):
		return
	if abilities.spend(AbilityState.SPECIAL):
		_discharge(at, Weapons.DISCHARGE_FULL_SPEED, "arc")
		ctx.events.special_used.emit(abilities.id_of(AbilityState.SPECIAL), at)


var _pinned_last_prune := -INF


func _pin_step(enemies: Array, max_pins := 9999) -> void:
	if not _pinned.is_empty() and (_clock - _pinned_last_prune >= 0.25 or _clock < _pinned_last_prune):
		_pinned_last_prune = _clock
		for key in _pinned.keys():
			if _clock - float(_pinned[key]) > 3.0:
				_pinned.erase(key)
	var pins_now := 0
	for carrier in enemies:
		if pins_now >= max_pins:
			break
		if not is_instance_valid(carrier):
			continue
		if carrier is EnemyBase:
			var eb := carrier as EnemyBase
			if eb.is_dead() or not eb.is_knocked() or eb.lod_tier == EnemyBase.LodTier.FAR:
				continue
		elif not _pinnable(carrier) or not carrier.has_method("_knocked_speed"):
			continue
		var speed: float = carrier._knocked_speed()
		if speed <= Weapons.PIN_MIN_SPEED:
			continue
		var heading := Vector3(carrier.velocity.x, 0.0, carrier.velocity.z)
		heading = heading.normalized() if heading.length_squared() > 0.01 else Vector3.ZERO
		if heading == Vector3.ZERO or machine_throw.is_aloft(carrier):
			continue
		var victims: Array = spatial_hash.query_radius(carrier.global_position, _hull(carrier) + Weapons.PIN_RADIUS, 2.5, carrier) if spatial_hash.size() > 0 else enemies
		for victim in victims:
			if victim == carrier:
				continue
			if victim is EnemyBase:
				if (victim as EnemyBase).is_dead():
					continue
			elif not _pinnable(victim) or victim.get("weight") == null:
				continue
			var to: Vector3 = victim.global_position - carrier.global_position
			var rise := absf(to.y)
			to.y = 0.0
			var reach := _hull(carrier) + _hull(victim) + Weapons.PIN_RADIUS
			if rise > maxf(reach, Weapons.PIN_HEIGHT) or to.length_squared() > reach * reach:
				continue
			if to.normalized().dot(heading) < 0.5:
				continue
			var key := "%d:%d:%d" % [carrier.get_instance_id(), carrier.knocks, victim.get_instance_id()]
			if _pinned.has(key) or machine_throw.has_met(carrier, victim):
				continue
			_pinned[key] = _clock
			_pin(victim, to, speed, machine_throw.hits(carrier), machine_throw.breaks(carrier))
			machine_throw.sends_on(carrier, {}, victim, to, speed)
			var skips := machine_throw.has_hit(carrier, victim, speed)
			pins_now += 1
			if skips or pins_now >= max_pins:
				break


# A thrown machine that Kest bursts in the air. Close to the ball it lifts it as any blast of Kest's does.
func _burst_thrown(at: Vector3, on_beat: bool) -> void:
	var context: GameContext = ctx
	var shows: Effects = effects
	shows.ring(at, MachineThrow.BURST_M, Palette.ARC if on_beat else ClassDef.KEST_COLOR)
	# Less smoke than reach, or it would hide whom the blast left standing.
	shows.blast(at, MachineThrow.BURST_M * 0.55, "metal")
	context.break_props(at, MachineThrow.BURST_M, "sticky")
	context.events.sticky_detonated.emit(at, on_beat)
	_rocket_jump(at)


func _pin(victim: Node3D, to: Vector3, speed: float, mult := 1.0, chip := CHIP) -> void:
	var damage := MachineThrow.pin_damage(speed) * mult
	pins += 1
	ctx.events.enemy_pinned.emit(victim, damage)
	victim.knock(to + Vector3.UP * 0.2, speed * Weapons.PIN_CARRY * float(victim.weight))
	victim.flash()
	strike(victim, "pin", damage, "", "", "", chip)
	if is_instance_valid(victim) and victim.is_dead():
		var hulk := bowl_hulk(victim, to, speed * Weapons.PIN_CARRY)
		if not hulk.is_empty() and machine_throw.takes(victim as EnemyBase):
			machine_throw.wrecked(victim as EnemyBase, hulk)


# What a dead leader leaves behind hits harder than a knocked body, and rolls no further bodies on.
func wreck_hit(victim: Node3D, to: Vector3, speed: float, damage: float) -> void:
	pins += 1
	ctx.events.enemy_pinned.emit(victim, damage)
	if victim.has_method("knock"):
		victim.knock(to + Vector3.UP * 0.2, speed * Weapons.PIN_CARRY * float(victim.get("weight") if victim.get("weight") != null else 1.0))
	if victim.has_method("flash"):
		victim.flash()
	strike(victim, "pin", damage)


func _hulks_full() -> bool:
	return _hulks.size() >= (4 if spatial_hash.size() > HORDE_NEAR_CAP else 12)


# A beaten machine shoved into a pack hits it like any other knocked one. False when enough bodies roll already.
func bowl_body(at: Vector3, velocity: Vector3, radius: float) -> bool:
	if _hulks_full() or velocity.length() <= Weapons.PIN_MIN_SPEED:
		return false
	_hulks.append({"at": at, "vel": velocity, "radius": radius, "left": Weapons.HULK_SECONDS, "hit": {}, "mult": heft()})
	return true


# A machine that a blow wrecks close before the ball is as good as rammed.
func _take_wreck(enemy: EnemyBase) -> void:
	if not machine_throw.takes(enemy):
		return
	var rolls: Vector3 = machine_throw.player.state.velocity
	var way := rolls.slide(Vector3.UP)
	var hulk := bowl_hulk(enemy, way, maxf(way.length(), Weapons.PIN_MIN_SPEED + 1.0))
	if not hulk.is_empty():
		# It hits nothing until it is thrown: only a ram sends a wreck on by itself.
		hulk["rides"] = true
		machine_throw.wrecked(enemy, hulk)


func _bowl_rammed(enemy: Node3D, direction: Vector3, speed: float) -> void:
	var hulk := bowl_hulk(enemy, direction, speed)
	if not hulk.is_empty():
		machine_throw.wrecked(enemy as EnemyBase, hulk)


func _wire_throw() -> void:
	var events: GameEvents = ctx.events
	machine_throw.player = ctx.player
	machine_throw.looks = Callable(ctx, "aim_forward")
	machine_throw.strike = strike
	machine_throw.wreck = bowl_hulk
	machine_throw.heft = heft
	machine_throw.meets = func(enemy: Node3D) -> bool: return _pinnable(enemy) and enemy.get("weight") != null
	machine_throw.tell = events.machine_thrown.emit
	machine_throw.tell_load = events.machine_loaded.emit
	machine_throw.find = func(effect: String) -> bool: return not _verb(effect).is_empty()
	machine_throw.walled = events.enemy_walled.emit
	machine_throw.pin = _pin
	machine_throw.burst = _burst_thrown
	throw_beacon.player = ctx.player
	throw_beacon.effects = effects
	throw_beacon.tally = tally
	throw_beacon.spares = machine_throw.has
	throw_beacon.taps = machine_throw.taps
	machine_throw.plant = func(at: Vector3) -> void:
		# Nobody could roll over one that hangs over an abyss.
		var under := _floor_hit(at + Vector3.UP)
		if not under.is_empty():
			throw_beacon.plant(under["position"])
	machine_throw.style = func() -> String: return ctx.run.class_def.throws if ctx.run.class_def != null else ""
	var _heard := events.enemy_walled.connect(machine_throw.live_walled)
	var _linked := events.enemy_struck.connect(_ring_rammed)


func _ring_rammed(enemy: Node3D, kind: String, _force: float) -> void:
	if kind == "ram" and enemy is EnemyBase:
		machine_throw.rammed(enemy as EnemyBase)


func bowl_hulk(enemy: Node3D, direction: Vector3, speed: float) -> Dictionary:
	# A body leaves one wreck. A later blow in the same tick only sends it another way.
	for held: Dictionary in _hulks:
		if "of" in held and held["of"] == enemy.get_instance_id():
			if "thrown" in held:
				return {}
			held["vel"] = Vector3(direction.x, 0.0, direction.z).normalized() * maxf(speed, Weapons.PIN_MIN_SPEED + 1.0)
			_shows_wreck(enemy, held)
			return held
	if _hulks_full():
		return {}
	var flat := Vector3(direction.x, 0.0, direction.z)
	if speed <= Weapons.PIN_MIN_SPEED or flat.length_squared() < 0.0001 or not is_instance_valid(enemy) or enemy.get("swarm") != null:
		return {}
	var hulk := {"at": enemy.global_position, "vel": flat.normalized() * speed, "radius": _hull(enemy), "of": enemy.get_instance_id(),
		"left": Weapons.HULK_SECONDS, "hit": {enemy.get_instance_id(): true}, "mult": heft()}
	_hulks.append(hulk)
	_shows_wreck(enemy, hulk)
	return hulk


# The body goes the way of its wreck, also when a later blow turned that.
func _shows_wreck(enemy: Node3D, hulk: Dictionary) -> void:
	if enemy is EnemyBase:
		(enemy as EnemyBase).follow_hulk(hulk)


func _hulk_step(enemies: Array, delta: float, max_pins := 9999) -> void:
	if _hulks.is_empty():
		return
	var stepping := _hulks
	_hulks = []
	var live: Array = []
	var hulk_pins := 0
	for hulk in stepping:
		var vel: Vector3 = hulk["vel"]
		var speed := vel.length()
		hulk["left"] = float(hulk["left"]) - delta
		if "rides" in hulk:
			hulk["at"] += vel * delta
			live.append(hulk)
			continue
		if machine_throw.lobs(hulk, delta):
			live.append(hulk)
			continue
		var over: bool = speed <= Weapons.PIN_MIN_SPEED or float(hulk["left"]) <= 0.0
		if not over and machine_throw.meets_wall(hulk, delta):
			over = not machine_throw.bounces(hulk, delta)
			if not over:
				live.append(hulk)
				continue
		if over:
			if machine_throw.comes_back(hulk):
				live.append(hulk)
			else:
				machine_throw.breaks_up(hulk)
			continue
		var heading := vel / speed
		var at: Vector3 = hulk["at"]
		if hulk_pins < max_pins:
			var victims: Array = spatial_hash.query_radius(at, float(hulk["radius"]) + Weapons.PIN_RADIUS, 2.5) if spatial_hash.size() > 0 else enemies
			for victim in victims:
				if not _pinnable(victim) or victim.get("weight") == null or (hulk["hit"] as Dictionary).has(victim.get_instance_id()):
					continue
				if victim.has_method("fight") and victim.fight() == "posture":
					continue
				if victim.get("swarm") != null:
					continue
				var to: Vector3 = victim.global_position - at
				to.y = 0.0
				if to.length() - float(hulk["radius"]) - _hull(victim) > Weapons.PIN_RADIUS or to.normalized().dot(heading) < 0.5:
					continue
				hulk["hit"][victim.get_instance_id()] = true
				_pin(victim, to, speed, float(hulk["mult"]), MachineThrow.breaks_of(hulk))
				machine_throw.sends_on(null, hulk, victim, to, speed)
				if "once" in hulk and hulk["once"]:
					hulk["left"] = 0.0
					break
				if machine_throw.skips_on(hulk):
					vel = hulk["vel"]
					break
				if float(hulk["left"]) <= 0.0:
					break
				hulk_pins += 1
				if hulk_pins >= max_pins:
					break
		hulk["at"] = at + vel * delta
		hulk["vel"] = vel.move_toward(Vector3.ZERO, EnemyBase.KNOCK_DECAY * delta)
		live.append(hulk)
	var max_hulks := 4 if spatial_hash.size() > HORDE_NEAR_CAP else 12
	if _hulks.size() > max_hulks:
		_hulks.resize(max_hulks)
	_hulks = live + _hulks


## Where everything the player threw flew in this step, wrecks too: from, to.
func thrown_flown(delta: float) -> Array[PackedVector3Array]:
	var out := machine_throw.flown(delta)
	for hulk: Dictionary in _hulks:
		if hulk.has("thrown"):
			var now: Vector3 = hulk["at"]
			var speed: Vector3 = hulk["vel"]
			out.append(PackedVector3Array([now - speed * delta, now]))
	return out


static func _pinnable(enemy) -> bool:
	if not is_instance_valid(enemy):
		return false
	if enemy is EnemyBase:
		return not enemy.is_dead()
	return enemy.has_method("knock") and enemy.has_method("is_dead") and not enemy.is_dead()


func _director() -> Variant:
	var world = ctx.root.get_node_or_null("World") if ctx.root != null else null
	var director = world.get("director") if world != null else null
	if director == null:
		_warn_no_director()
	return director


var _director_warned := false


func _warn_no_director() -> void:
	if not _director_warned:
		_director_warned = true
		push_warning("combat: no World director; enemy and hit scales read neutral")


# The booking table needs to know when the ball is slow or mounted, and which
# side the pack should leave open.
func _watch_ball() -> void:
	var player = ctx.player
	var mounted: bool = player.kit.mounted
	LandingBook.watch(player.shown_position(), player.state.velocity.length(), mounted, ctx.run.stage, ctx.flow != null and ctx.flow.big_fight_on())
	player.set_hemmed_in(mounted and LandingBook.under_attack())
	if not LandingBook.stopped() or (LandingBook.exit_open() and not mounted):
		return
	var launch := Vector3.ZERO
	if mounted and not player.kit.slingshot_aim.is_empty():
		launch = player.kit.slingshot_aim["dir"]
	var bodies: Array = []
	if not LandingBook.exit_open():
		for enemy in get_tree().get_nodes_in_group("enemy"):
			if enemy is Node3D:
				bodies.append((enemy as Node3D).global_position)
	LandingBook.choose_exit(launch, bodies, _room_along)


# The one way out that every sign shows, level: out of the warning the ball stands in, else through the gap the pack
# leaves round a stopped ball. On a mount it is where the launch goes. ZERO while there is none.
func open_way() -> Vector3:
	var out: Vector3 = Vector3.ZERO if LandingBook.launch_leads() else near_miss.escape().get("dir", Vector3.ZERO)
	if out == Vector3.ZERO and LandingBook.exit_open():
		out = Vector3(sin(LandingBook.exit_yaw()), 0.0, cos(LandingBook.exit_yaw()))
	return out


# How many metres along a line have ground under them, INF where no drop comes.
func _ball_has_ground(line: Array[Vector3]) -> float:
	return NearMiss.WayOut.ground_ahead(line, ctx.player.active_body(), func(body: Object) -> bool:
		return body.has_meta("destructible_id"))


# How far the ball could roll along a heading before rock stops it. Ground that ends at a drop counts for less, by as much
# as the drop is nearer than a boost carries.
func _room_along(yaw: float) -> float:
	var from: Vector3 = ctx.player.shown_position() + Vector3.UP * 0.4
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(sin(yaw), 0.0, cos(yaw)) * LandingBook.EXIT_REACH, 1)
	var hit: Dictionary = ctx.player.get_world_3d().direct_space_state.intersect_ray(query)
	var room: float = LandingBook.EXIT_REACH if hit.is_empty() else from.distance_to(hit["position"])
	var line: Array[Vector3] = [from, from + Vector3(sin(yaw), 0.0, cos(yaw)) * NearMiss.WayOut.ROLL_ON_M]
	return minf(room, LandingBook.EXIT_REACH * _ball_has_ground(line) / NearMiss.WayOut.ROLL_ON_M)


# A launch off a mount shoves clear everything near it and breaks what they were
# winding up.
func _on_launched_off(velocity: Vector3) -> void:
	if velocity.length() < 1.0 or not ctx.flow.in_play():
		return
	var at: Vector3 = ctx.player.ball_position()
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is EnemyBase and not enemy.is_dead() and enemy.global_position.distance_to(at) <= LAUNCH_CLEAR_M:
			enemy.shoved_off(at)


# While this says yes nobody starts a blow, running ones are called off and none lands. A fight asks for it when a moment
# belongs to the pilot. It ends by itself, also when whoever is asked has gone.
func hold_blows_while(asked: Callable) -> void:
	_peace.append(asked)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is EnemyBase and enemy.kind != "warden":
			enemy.drop_everything()
	for shot in get_tree().get_nodes_in_group("enemy_shot"):
		if shot.has_method("call_off"):
			shot.call_off()


# A Warden has fallen: what the crews had begun is called off and nobody starts a blow for a while, so the pilot may
# look at the gates. They go on moving and can be hit, with their lamps out and their heads to him.
func warden_fell(at: Vector3) -> void:
	# First of all, for a crew that is called off in a peace keeps its turn.
	AttackBudget.make_peace(WARDEN_FELL_S)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is EnemyBase and enemy.kind != "warden":
			enemy.drop_everything()
	_all_look_at(at)
	for shot in get_tree().get_nodes_in_group("enemy_shot"):
		if shot.has_method("call_off"):
			shot.call_off()


# Their lamps go out and their heads turn to `at`, for as long as the peace lasts.
func _all_look_at(at: Vector3) -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy is EnemyBase and is_instance_valid(enemy.machine):
			enemy.machine.daze(at, func() -> bool: return AttackBudget.at_peace())


# Whoever comes into a park sees it and feels the ball before anybody strikes: the peace is counted from the first
# roll in open view, and a ball that never rolls has a longer one that ends by itself. The player's first strike on a
# machine ends it: whoever is struck may answer.
func _begin_arrival() -> void:
	_awaits_roll = ctx.root != null and ctx.root.get("bot_driven") == false
	_arriving = _awaits_roll
	if _arriving:
		AttackBudget.make_peace(ARRIVAL_STILL_S)


func _watch_arrival() -> void:
	if not _arriving:
		return
	if not AttackBudget.at_peace():
		_arriving = false
		return
	if not _awaits_roll:
		return
	var take = ctx.root.get("launch_take")
	if take != null and take.busy() or not ctx.player.state.grounded or ctx.player.planar_velocity().length() < ARRIVAL_ROLLS_MPS:
		return
	_awaits_roll = false
	AttackBudget.end_peace()
	AttackBudget.make_peace(ARRIVAL_S)


func _end_arrival() -> void:
	if _arriving:
		_arriving = false
		AttackBudget.end_peace()


# After a win nobody starts a blow for as long as the gates stand, so the player may read them, also after a Continue
# there. It ends with the way out, or when the player strikes a machine first. By an open stall it comes back once the
# player has struck nobody for a while, and there the machines stand back from the stall.
func _watch_gates(delta: float) -> void:
	if not ctx.flow.calm():
		_gates_quiet = false
		_gates_stood_s = -1.0
		_stand_back_from(Vector3.INF)
		return
	if _gates_stood_s < 0.0:
		_gates_stood_s = 0.0
		_gates_quiet = true
		if not AttackBudget.at_peace():
			warden_fell(ctx.player.shown_position())
	_gates_stood_s += delta
	_unstruck_s += delta
	var player: PlayerBall = ctx.player
	var ball := player.ball_position()
	var stall := Vector3.INF
	if stall_near.is_valid():
		stall = stall_near.call(ball, STALL_KEEP_M if _stall.is_finite() else STALL_NEAR_M)
	if not _gates_quiet and stall.is_finite() and _unstruck_s >= STALL_REST_S:
		_gates_quiet = true
		warden_fell(ball)
	if _gates_quiet:
		AttackBudget.make_peace(GATES_PEACE_S)
	_stand_back_from(stall if _gates_quiet else Vector3.INF)


# The machine gives way, not the ball: they back out of the stall's room, and stand at its edge with their heads to it.
func _stand_back_from(stall: Vector3) -> void:
	if not stall.is_finite() and not _stall.is_finite():
		return
	if stall.is_finite() and stall != _stall:
		_all_look_at(stall)
	_stall = stall
	for foe: Node in get_tree().get_nodes_in_group("enemy"):
		var enemy := foe as EnemyBase
		if enemy != null and enemy.kind != "warden":
			enemy.stand_back(stall, STALL_ROOM_M)


# By the quiet stall, a ball that rolls no faster than a walk and touches a machine has bumped into it, or it into the
# ball. That is no attack.
# A tool of the kit may strike as a ram too, from a ball at rest: that is one.
func _is_bump(kind: String) -> bool:
	var player: PlayerBall = ctx.player
	var tuning: Tuning = ctx.tuning
	var came := player.pre_contact_velocity()
	return _stall.is_finite() and kind == "ram" and _pending.get("source", "") == "ram_or_contact" and SpeedTier.of(Vector2(came.x, came.z).length(), tuning.tier_cruise()) == SpeedTier.WALK


func _break_gates_quiet() -> void:
	_unstruck_s = 0.0
	if _gates_quiet and _gates_stood_s > GATES_FIRST_S:
		_gates_quiet = false
		AttackBudget.end_peace()


func blows_live() -> bool:
	if not ctx.flow.in_play():
		return false
	for i in range(_peace.size() - 1, -1, -1):
		if not _peace[i].is_valid() or not _peace[i].call():
			_peace.remove_at(i)
	return _peace.is_empty()


func _on_player_hit(amount: float, shove: Vector3, source: String) -> void:
	var attack := _hit_attack
	var big := _hit_big
	var from := _hit_from
	_hit_attack = ""
	_hit_big = 0.0
	_hit_from = Vector3.INF
	var body := _hit_body
	_hit_body = null
	var heavy := _hit_heavy
	_hit_heavy = false
	var shooter := _hit_shooter
	_hit_shooter = null
	if not blows_live() or AttackBudget.at_peace() or (ctx.run != null and (ctx.run.shielded() or (big > 0.0 and not ctx.run.claim_big_hit()))):
		# Refused whole: nothing that goes with the blow happens either.
		if big > 0.0 and is_instance_valid(body):
			body.blow_landed = false
		return
	var glanced := false
	var dealer: Vector3 = from if from != Vector3.INF and shove.is_zero_approx() else ctx.player.ball_position() - shove
	if big == 0.0:
		# Speed is armour against a pack's ordinary strikes: from cruise up they
		# glance off, pushing without costing or taking speed.
		if not heavy and ctx.player.planar_velocity().length() >= ctx.tuning.f("cruise"):
			glanced = amount > 0.0
			amount = 0.0
			shove = DamageRule.shove(ctx.player.state.velocity, shove)
		# One booking for the whole field: a second strike inside the stage's gap
		# is spent, whoever deals it.
		elif amount > 0.0 and not LandingBook.open():
			return
	# Nothing is a pull or a lure, which shoves and costs nothing. Anything else
	# costs what the damage rule says, whatever number the attacker carries.
	if amount > 0.0:
		amount = ctx.run.marked(big) if big > 0.0 else DamageRule.ordinary(LandingBook.hit_share(ctx.run.stage))
	if source not in ["warden", "warden_counter", "vault"]:
		var director = _director()
		if director != null:
			amount *= director.damage_scale()
		if source != "mind_hand":
			amount *= ChallengeDials.stage_mult("mobs.damage", ctx.run.stage)
	if ctx.run != null and ctx.run.class_def != null and ctx.run.class_def.id == "tarn":
		var tarn_claw = get_node_or_null("TarnClaw")
		if tarn_claw != null and tarn_claw.has_method("frontal_armor_scale"):
			var armor_mult: float = float(tarn_claw.frontal_armor_scale(shove))
			if armor_mult < 1.0:
				amount *= armor_mult
				shove *= 0.35
	# A blow that does not push still has a side it came from.
	if from == Vector3.INF or not shove.is_zero_approx():
		from = ctx.player.ball_position() - shove
	# What the player is shown: the attacker's own place, not the way it pushed.
	var side: Vector3 = body.global_position if is_instance_valid(body) else from
	var riding: bool = ultimate != null and ultimate.active()
	if amount > 0.0:
		LandingBook.landed()
	elif glanced:
		ctx.events.blow_glanced.emit(side if is_instance_valid(body) else dealer)
	ctx.run.damage(amount, source, {"from": from, "attack": attack, "marked": big > 0.0, "shove": shove,
		"by": body if is_instance_valid(body) else shooter, "side": side})
	if not riding:
		_charge_assist("hull")
	if ctx.calm or riding:
		return
	if amount > 0.0:
		shove = DamageRule.shove(ctx.player.state.velocity, shove)
	ctx.player.crowd_control("knock", shove / get_physics_process_delta_time())


# The marked ground a blow of `source` came out of: {at, reach}, or an empty one.
func ground_mark(source: String) -> Dictionary:
	return boils.mark() if source == "silt_boil" else {}


# The armour shell shuts on the side the blow came from. A blow from all sides has no side to shut.
func _show_shell(blow: Dictionary) -> void:
	var side: Vector3 = blow["side"]
	var build: Node = ctx.build
	if side == Vector3.INF or build == null or not build.call("shell_saves", blow):
		return
	var roller: Node = ctx.player
	var ball: Vector3 = roller.call("ball_position")
	var drawn: Effects = effects
	drawn.shut_plate(side - ball, Palette.ARC)


# The blow the ball just took, however it was dealt.
func _on_player_blow(blow: Dictionary) -> void:
	_show_shell(blow)
	last_player_hit = blow
	# A boss's blow never passes _on_player_hit, and the pack keeps its distance
	# from it too.
	if blow["marked"]:
		LandingBook.landed()


# The player sees its front for a while and rolls into it, so speed is no armour here. It pushes nobody.
func _curse_bites(amount: float, at: Vector3) -> void:
	_hit_from = at
	_hit_heavy = true
	_on_player_hit(amount, Vector3.ZERO, CurseBall.SOURCE)


# A broken curse is a blow to every machine round it.
func _curse_bursts(at: Vector3) -> void:
	for node: Node3D in spatial_hash.query_radius(at, CurseBall.BURST_M, 2.0):
		var enemy := node as EnemyBase
		if enemy != null and not enemy.is_dead():
			enemy.knock(Vector3.UP, CurseBall.BURST_TOSS)
			enemy.last_damage_source = CurseBall.SOURCE
			var _dealt := enemy.take_damage(CurseBall.BURST_DAMAGE)
	var drawn: Effects = effects
	drawn.ring(at, CurseBall.BURST_M, Palette.LEDGER_CREAM)


func _wire_redline() -> void:
	var redline = ctx.player.get("redline") if ctx.player != null else null
	if redline == null:
		return
	redline.skimmed.connect(_on_redline_skimmed)
	redline.detonated.connect(_on_redline_detonated)
	redline.cooked_off.connect(func(_at: Vector3, _force: float):
		if ctx.flow.in_play():
			ctx.run.damage(ctx.run.max_hp * Redline.COOK_OFF_SELF_HULL, Redline.COOK_OFF_SOURCE))


func _on_lobber_fired(origin: Vector3, landing: Vector3, flight: float, lobber: Node3D) -> void:
	var shell := Projectile.new()
	ctx.root.add_child(shell)
	var cover: bool = ctx.flow.in_stage() and ChallengeDials.by_stage_or("hazard.shell_cover_by_stage", ctx.flow.stage(), 0.0) > 0.5
	shell.setup(ctx.player, ground, ctx.root, Callable(ctx.flow, "in_play"), origin, landing, flight, lobber, cover)
	# The shell can outlive whoever fired it.
	var sender: WeakRef = weakref(lobber)
	shell.hit_player.connect(func(_amount: float, _shove: Vector3): _hit_shooter = sender.get_ref())
	shell.hit_player.connect(_on_player_hit.bind("lobber"))
	shell.returned_landed.connect(_on_shell_returned)
	shell.hit_friend.connect(func(friend: Node3D): strike(friend, "shell", SHELL_RETURN_DAMAGE))
	shell.exploded.connect(func(at: Vector3, blast: float, _hit: bool): effects.ring(at, blast, Palette.HAZARD))


## A horde's leader throws `thing` at a place. It can be sent back like any shell, and a fast ball does not shrug it off.
func leader_throws(leader: Node3D, landing: Vector3, flight: float, thing: Mesh) -> void:
	var enemy := leader as EnemyBase
	if enemy == null or enemy.is_dead() or not blows_live() or AttackBudget.at_peace():
		return
	var shell := Projectile.new()
	shell.thing = thing
	shell.add_to_group("leader_shot")
	var root: Node = ctx.root
	root.add_child(shell)
	var land: Object = ground
	var flow: Object = ctx.flow
	var rings: Object = effects
	var from := leader.global_position + Vector3.UP * (enemy.half_height + 1.0)
	var to := Vector3(landing.x, land.call(&"height", landing.x, landing.z), landing.z)
	shell.setup(ctx.player, ground, root, Callable(flow, &"in_play"), from, to, flight, leader)
	var sender: WeakRef = weakref(leader)
	var kind := enemy.kind
	var _struck_ball := shell.hit_player.connect(func(amount: float, shove: Vector3) -> void:
		_hit_shooter = sender.get_ref()
		_hit_heavy = true
		_on_player_hit(amount, shove, kind))
	var _back := shell.returned_landed.connect(_on_shell_returned)
	var _friend := shell.hit_friend.connect(func(friend: Node3D) -> void: strike(friend, "shell", SHELL_RETURN_DAMAGE))
	# danger: the thrown machine bursts here.
	var _done := shell.exploded.connect(func(at: Vector3, blast: float, _struck: bool) -> void: rings.call(&"ring", at, blast, Palette.HAZARD))


func _on_shell_returned(shell: Node3D) -> void:
	var ring: Node3D = shell.ring
	var candidates := spatial_hash.query_radius(ring.global_position, float(ring.get("radius")) + 2.0, 2.0) if (is_instance_valid(ring) and ring.get("radius") != null and spatial_hash.size() > 0) else _enemies_pool()
	for enemy in candidates:
		if enemy.is_dead() or not is_instance_valid(ring) or not ring.contains(enemy.global_position - Vector3.UP * enemy.half_height):
			continue
		var owned: bool = enemy == shell.lobber
		strike(enemy, "shell", SHELL_RETURN_DAMAGE)
		if owned and enemy.is_dead():
			_discover("shell_return", enemy.global_position)


func _threat() -> float:
	return ctx.flow.stage_def()["threat"]


func _warn_warden_once(stage: int, text: String) -> void:
	if not _warden_warned.has(stage):
		_warden_warned[stage] = true
		push_warning("warden_spec: " + text)


func warden_spec(stage: int) -> Dictionary:
	var def: Dictionary = ctx.flow.stage_def() if stage == ctx.flow.stage() else _stage_table().of(stage)
	var fallback: Dictionary = WARDEN_FALLBACK[clampi(stage, 1, 3) - 1]
	var uses_fallback := false
	for key in fallback:
		uses_fallback = uses_fallback or not def.has(key)
	if stage > WARDEN_FALLBACK.size() and uses_fallback:
		_warn_warden_once(stage, "WARDEN_FALLBACK clamps stage %d to %d" % [stage, WARDEN_FALLBACK.size()])
	var family: String
	if def.has("warden_family"):
		family = String(def["warden_family"])
	else:
		family = Roster.warden_family(stage)
		if stage > Roster.WARDEN_FAMILIES.size():
			_warn_warden_once(stage, "stage %d row has no warden_family; Roster clamps it to %s" % [stage, family])
	var spec := {
		"family": family,
		"plating": float(def.get("warden_plating", fallback["warden_plating"])),
		"hp": float(def.get("warden_hp", fallback["warden_hp"])),
		"hit_scale": float(def.get("warden_hit", 1.0)),
		"posture": def.get("posture", {}),
	}
	if def.has("warden_lies_s"):
		spec["lies_s"] = float(def["warden_lies_s"])
	return spec


func _spec_for(kind: String) -> Dictionary:
	var stage: int = ctx.flow.stage()
	match kind:
		"warden":
			var w := warden_spec(stage)
			w["stage"] = stage
			w["reach"] = float(ctx.flow.stage_def().get("beacon_radius", 30.0))
			if ctx.stages == preload("res://src/core/park_defs.gd"):
				const ParkMap := preload("res://src/world/park/park_map.gd")
				var map = ctx.terrain.map()
				if map is ParkMap and map.ok:
					w.merge(map.warden_spec(), true)
					w["reach"] = map.reach_m
					w["park_landmark"] = true
			return w
		"miniboss":
			return {"plating": float(roundi(MINIBOSS_PLATING_SCALE * warden_spec(stage)["plating"]))}
		_ when Rogue.ROWS.has(kind):
			return {"kind": kind, "plating": float(roundi(MINIBOSS_PLATING_SCALE * warden_spec(stage)["plating"]))}
		"vault":
			var next_plating: float = roundf(VAULT_TOP_SCALE * warden_spec(stage)["plating"]) if ctx.stages.is_last(stage) \
					else warden_spec(stage + 1)["plating"]
			return {"stage": stage, "plating": next_plating, "hp": 400.0 * stage}
	return {}


func codex_entries() -> Array:
	return CodexEntries.all()


func _codex() -> Variant:
	return ctx.get("codex") if ctx != null else null


func _declare_codex() -> void:
	var codex = _codex()
	if codex == null or not codex.has_method("declare"):
		return
	for entry in CodexEntries.all():
		codex.declare(entry)


func _discover(id: String, at: Vector3) -> void:
	if ctx.flow != null and not ctx.flow.in_play():
		return
	if not discovered.has(id):
		discovery_log.append(id)
	discovered[id] = at
	var codex = _codex()
	if codex != null and codex.has_method("mark_discovered"):
		codex.mark_discovered(id, at, ["player"])


func _on_chain_state(state: String, _target: Node3D, at: Vector3, _cause: String) -> void:
	if state == "chain_link" and ctx.player.chain.combo >= 3:
		_discover("chain", at)


func _detect_before(enemy: Node3D, kind: String, _result: Dictionary) -> void:
	if kind != "ram":
		return
	var eb := enemy as EnemyBase
	var raw_kind = enemy.get("kind")
	var target_kind: String = eb.kind if eb != null else (String(raw_kind) if raw_kind != null else "")
	if target_kind == "chaser" and enemy.state_name() == "windup":
		_discover("counter_ram", enemy.global_position)


func _detect_after(enemy: Node3D, kind: String, result: Dictionary) -> void:
	var eb := enemy as EnemyBase
	var dead: bool = eb.is_dead() if eb != null else (enemy.has_method("is_dead") and enemy.is_dead())
	if not dead:
		return
	var at: Vector3 = enemy.global_position
	if kind == "ram" and result["plating"] <= 0.0:
		_crushes.append(_clock)
		while not _crushes.is_empty() and _clock - _crushes[0] > CRUSH_WINDOW:
			_crushes.pop_front()
		if _crushes.size() >= CRUSH_CHAIN:
			_discover("crush_chain", at)
	if kind in ["runner", "arc", "turret", "sticky", "line"] and _since_slingshot <= PARTING_WINDOW:
		_discover("parting_shot", at)


func _on_threat_rose(tier: int) -> void:
	if ctx.calm or not ctx.flow.in_stage() or tier <= _reinforcement_tier:
		return
	var stage: Dictionary = ctx.flow.stage_def()
	if not stage.get("threat_reinforcements", true):
		return
	var reserves: Array = Roster.THREAT_REINFORCEMENTS.get(stage.get("ancient", ""), [])
	if tier > reserves.size():
		return
	var director = _director()
	if director == null or director.paused:
		return
	_reinforcement_tier = tier
	var ball: Vector3 = ctx.player.shown_position()
	var heading: Vector3 = ctx.heading()
	director.request_arrivals(reserves[tier - 1], 1, Vector2(ball.x, ball.z), Vector2(heading.x, heading.z))


func _on_stage_entered(stage: int, _retry: bool) -> void:
	if ctx.stages != null:
		ctx.player.indicator.lie_on(String(ctx.stages.of(stage).get("map", "")))
	_reinforcement_tier = 0
	_start_attempt()
	churn.reset()
	boils.reset()
	curse_ball.reset()
	_pressure_chasers = 0
	_line_load = {}
	_escape = {}
	escape_lane = {}
	_reset_cards()
	ctx.camera.shoulder_target = 0.0
	volleys = 0
	last_shot = {}
	last_burst = {}
	_since_slingshot = INF
	_rebuild_patterns()
	consumables.lay_again()
	_begin_arrival()


func _on_player_died() -> void:
	_line_load = {}
	_cast_pending = {}
	_clear_input_buffers()
	_bite_pending = false
	_clear_verb_items()
	_reset_w47_c2_state()
	_reset_grapple_muts_state()
	_reset_w47_h1_state()
	_reset_w47_h2_state()
	_clear_consumables_runtime()
	if ally_husks != null:
		ally_husks.reset()
	if orbitals != null:
		orbitals.reset_attempt()
	if relic_swaps != null: relic_swaps.reset()
	_clear_aftershocks()
	_rakes.clear()
	_deferred_procs.clear()
	_clear_cannon_paint()
	_lane_rolled = 0.0
	reset_recoil_state()
	_prev_mech_seq = 0
	weapon_driver.reset()


func _on_stage_content_cleared(_reason: String) -> void:
	_start_attempt()
	_line_load = {}
	_escape = {}
	escape_lane = {}
	_reset_cards()


func _start_attempt() -> void:
	AttackBudget.reset_tree(get_tree())
	last_player_hit = {}
	_clear_fight()
	reset_recoil_state()
	_prev_mech_seq = 0
	_clear_input_buffers()
	_deferred_procs.clear()
	_lane_rolled = 0.0
	_crushes.clear()
	_shred.clear()
	_guards.clear()
	_pinned.clear()
	_hulks.clear()
	machine_throw.clear()
	throw_beacon.clear()
	pins = 0
	_echo = {}
	_marks = {}
	_cloud = {}
	_sentry = {}
	_pulse_left = 0.0
	_prow_until.clear()
	_primed.clear()
	assist_charge = 0.0
	_clamped.clear()
	_rakes.clear()
	_clear_aftershocks()
	_heated.clear()
	_clear_exposed()
	_cast_pending = {}
	_bite_pending = false
	_pike_count = 0
	_pike_last = -INF
	_clear_verb_items()
	_reset_w47_c2_state(true)
	_reset_grapple_muts_state(true)
	_reset_w47_h1_state()
	_reset_w47_h2_state()
	_clear_consumables_runtime()
	if ally_husks != null:
		ally_husks.reset()
	if orbitals != null:
		orbitals.reset_attempt()
	if relic_swaps != null: relic_swaps.reset()
	if ctx != null and ctx.run != null:
		consumables.seed_rng(int(ctx.run.run_seed), int(ctx.run.stage))
		SideStep.begin_stage(int(ctx.run.run_seed), int(ctx.run.stage), int(ctx.run.retries))
	_spring_until = -1.0
	_warden_slam_hits = 0
	_mounted_boost_left = 0.0
	weapon_driver.reset()
	_overdrive = 0.0
	_rocket_left = 0.0
	cloak_left = 0.0
	_clear_combat_buffs()
	last_committed = {}
	for id in ctx.player.abilities.cancel_gauges():
		ctx.events.gauge_cancelled.emit(id, "reset")
	ctx.player.indicator.clear_all()


func _clear_fight() -> void:
	for group in FIGHT_GROUPS:
		for node in get_tree().get_nodes_in_group(group):
			node.remove_from_group(group)
			node.process_mode = Node.PROCESS_MODE_DISABLED
			node.queue_free()
	spatial_hash.clear()
	_enemy_group_dirty = true
	_enemy_group_count = -1
	_tick_counter_frame = -1
	_tick_strikes = 0
	_tick_kills = 0
	horde_pool.clear()
	if ctx != null and ctx.root != null:
		horde_pool.setup(ctx.root)
	bolts.clear()
	_clear_devices()
	effects.clear()
	_free_cannon()


func _clear_devices() -> void:
	sticky.clear()
	ultimate.clear_payloads()
	ultimate.stakes.fold()
	devices.remove(int(_sentry.get("id", 0)))
	_sentry = {}
	devices.clear()


func _refresh_evolutions() -> void:
	_has_grapeshot = _evolution_live("grapeshot_press")
	_has_hoar = _evolution_live("hoar_barrel")
	_has_fault = _evolution_live("fault_hammer")


func _on_build_recomputed(_categories: Array) -> void:
	_refresh_evolutions()
	_sync_grapple_mutations()


func _rebuild_patterns() -> void:
	if ctx != null and ctx.build != null and ctx.build.get("stat_cache") != null \
			and not ctx.build.stat_cache.recomputed.is_connected(_on_build_recomputed):
		ctx.build.stat_cache.recomputed.connect(_on_build_recomputed)
	_refresh_evolutions()
	_sync_grapple_mutations()
	var ids := active_transformers()
	var lattice_falloff := 0.0
	if ctx != null and ctx.run != null:
		var sheet: RefCounted = preload("res://src/build/build_sheet.gd").from_parts(ctx.run.parts)
		for _jump in sheet.lattice_chain_jumps():
			ids.append("chain_arc")
			lattice_falloff = Pattern.new().chain_falloff
	for weapon in Weapons.ALL:
		var p: Resource = Weapons.base(weapon).transformed(ids)
		p.lattice_chain_falloff = lattice_falloff
		if ctx != null:
			for row in ctx.player.tree.pattern_ops(weapon):
				p._apply(row)
			p._clamp()
		_patterns[weapon] = p
	if ctx != null and ctx.run != null and ctx.run.class_def != null:
		var active := active_weapon()
		if _patterns.has(active):
			_cadence_window_extended = false
			_cadence_extended_weapon = ""
			weapon_driver.sync_pattern(active, _patterns[active])


func _post_buff(id: String, spec: Dictionary) -> void:
	if ctx != null and ctx.get("buffs") != null:
		ctx.buffs.post(id, spec)


func _clear_buff(id: String) -> void:
	if ctx != null and ctx.get("buffs") != null:
		ctx.buffs.clear_id(id)


func _clear_combat_buffs() -> void:
	for id in ["overdrive", "cloak", "spring", "pike", "grapple_mut_live_bus", "pack_relay_overclock",
			"consumable_nitro_siphon", "consumable_anchor_flare",
			"consumable_overclock_card", "consumable_foreman_memo"]:
		_clear_buff(id)


static func _signal_argc(obj: Object, kind: String) -> int:
	for sig in obj.get_signal_list():
		if sig["name"] == kind:
			return sig["args"].size()
	return 0


func _bank_body(target: Node3D, _fraction: float, mult: float) -> void:
	var launch: Dictionary = ctx.player.bank_geometry()
	var damage := 10.0 * mult * (0.5 if _target_class(target) == "boss" else 1.0)
	if _target_class(target) != "boss" and target.has_method("knock"):
		target.knock(-(launch["dir"] as Vector3), 12.0)
	if target.has_method("flash"):
		target.flash()
	strike(target, "arc", damage, "", "special")
	_bank_world(ctx.player.kit.anchor, _fraction, mult)


func _bank_world(_anchor: Vector3, _fraction: float, _mult: float) -> void:
	var kit = ctx.player.kit
	var stake = kit.anchor_body
	var switched: bool = is_instance_valid(stake) and stake.is_in_group(Augments.STAKE_GROUP)
	var learned: bool = ctx.codex != null and ctx.codex.known("loaded_line")
	ctx.player.bank_shot()
	if learned:
		_discover("bank_shot", _anchor)
		if switched:
			_discover("switchback", _anchor)


func _bank_geometry(_fraction: float) -> Dictionary:
	return ctx.player.bank_geometry()


func _reset_w47_c2_state(clear_counts := false) -> void:
	_air_steer_surge_left = 0.0
	_air_dash_bat_left = 0.0
	_boost_active_left = 0.0
	_cadence_window_extended = false
	_cadence_extended_weapon = ""
	_prev_window_state = WeaponDriver.WINDOW_IDLE
	_pendulum_zapped.clear()
	_pendulum_swing_charged = false
	_pendulum_swing_origin = Vector3.INF
	_pendulum_line.let_go()
	_thermobaric_pins.clear()
	_pulled_recent.clear()
	_long_barrel_ready_at = -INF
	_gravity_ledger_ready_at = -INF
	if clear_counts:
		last_micro_mutation = {}
		last_cross_synergy = {}
		_micro_counts.clear()
		_cross_counts.clear()
	_reset_w52_state(clear_counts)
	assert(_pendulum_zapped.is_empty() and _thermobaric_pins.is_empty() and _pulled_recent.is_empty())


func _has_micro_mutation(part_id: String) -> bool:
	if ctx == null or ctx.run == null:
		return false
	var build = ctx.build
	var fx = build.get("effects") if build != null else null
	if fx != null and fx.has_method("has_micro_mutation_for"):
		return fx.has_micro_mutation_for(part_id, ctx.run.parts)
	return Parts.has_micro_mutation(ctx.run.parts, part_id)


func _micro_row(part_id: String) -> Dictionary:
	return Parts.micro_mutation_read(part_id)


func _synergy_context(extra := {}) -> Dictionary:
	var c := extra.duplicate()
	if ctx != null and ctx.run != null:
		if not c.has("heft_class") and ctx.run.has_method("heft_class"):
			c["heft_class"] = ctx.run.heft_class()
		if not c.has("mass"):
			c["mass"] = float(ctx.run.mass)
	if not c.has("has_active"):
		c["has_active"] = actives != null and actives.active_id != ""
	if not c.has("has_consumable") and ctx != null and ctx.run != null:
		c["has_consumable"] = ctx.run.has_consumable()
	if not c.has("has_pull") and ctx != null and ctx.player != null and ctx.player.abilities != null:
		var sp_id: String = ctx.player.abilities.id_of(AbilityState.SPECIAL)
		c["has_pull"] = sp_id in ["gather_plate", "clamp"]
	return c


func _has_cross_synergy(id: String, extra := {}) -> bool:
	if ctx == null or ctx.run == null:
		return false
	var context: Dictionary = {} if (extra.is_empty() and not Synergies.pair_uses_context(id)) else _synergy_context(extra)
	var build = ctx.build
	var fx = build.get("effects") if build != null else null
	if fx != null and fx.has_method("has_cross_synergy_for"):
		return fx.has_cross_synergy_for(id, ctx.run.parts, context)
	return Synergies.cross_system_awake(id, ctx.run.parts, Callable(self, "_part_synergy_info"), context)


static func _part_synergy_info(part_id: String) -> Dictionary:
	var d: Resource = Parts.def(part_id)
	if d == null:
		return {}
	return {"tags": d.tags, "bits": d.bits}


func micro_mutation_count(part_id: String) -> int:
	return int(_micro_counts.get(part_id, 0))


func cross_synergy_count(id: String) -> int:
	return int(_cross_counts.get(id, 0))


func air_steer_surge_left() -> float:
	return _air_steer_surge_left


func cadence_window_extended() -> bool:
	return _cadence_window_extended


func active_window_range() -> Vector2:
	return weapon_driver.state_snapshot().get("window_range", Vector2.ZERO)


static func extended_window(base: Vector2, extend_frac: float) -> Vector2:
	if base.y <= base.x or extend_frac <= 0.0:
		return base
	return Vector2(base.x, base.y + (base.y - base.x) * extend_frac)


func _note_micro(part_id: String, details := {}) -> void:
	_micro_counts[part_id] = int(_micro_counts.get(part_id, 0)) + 1
	var entry := details.duplicate()
	entry["part_id"] = part_id
	entry["at_clock"] = _clock
	last_micro_mutation = entry


func _note_cross(id: String, details := {}) -> void:
	_cross_counts[id] = int(_cross_counts.get(id, 0)) + 1
	var entry := details.duplicate()
	entry["id"] = id
	entry["at_clock"] = _clock
	last_cross_synergy = entry


func _stamp_ricochet_canyon(rec: Dictionary, rc_row: Dictionary) -> void:
	rec["extra_bounces"] = clampi(int(rc_row.get("extra_bounces", 2)), 0, Bolts.MAX_EXTRA_BOUNCES)
	rec["ricochet_home"] = true
	rec["ricochet_home_reach"] = float(rc_row.get("home_reach_m", Bolts.RICOCHET_HOME_REACH))
	rec["ricochet_home_turn"] = float(rc_row.get("home_turn", Bolts.RICOCHET_HOME_TURN))


func _step_micro_mutations(delta: float) -> void:
	if _has_micro_mutation("tread_plating") and ctx.player.state.carving:
		var bonus := float(_micro_row("tread_plating").get("rate_bonus", 0.25))
		var refund_s := delta * bonus
		if ctx.player.abilities != null:
			ctx.player.abilities.refund(AbilityState.MOVEMENT, refund_s)
		if ctx.player.state.boost_cooldown > 0.0:
			ctx.player.state.boost_cooldown = maxf(0.0, ctx.player.state.boost_cooldown - refund_s)
		_note_micro("tread_plating", {"refund_s": refund_s})
	if _air_steer_surge_left > 0.0:
		_air_steer_surge_left = maxf(0.0, _air_steer_surge_left - delta)
		if not ctx.player.state.grounded and _has_micro_mutation("long_spool"):
			var wish := _air_steer_wish()
			if wish.length_squared() > 0.0001:
				var mult := float(_micro_row("long_spool").get("steer_mult", 1.65))
				var extra_accel: float = ctx.player.tuning.f("drive_accel") * ctx.player.tuning.f("air_control") * maxf(0.0, mult - 1.0)
				ctx.player.add_external_accel(wish * extra_accel)
	if _air_dash_bat_left > 0.0:
		_air_dash_bat_left = maxf(0.0, _air_dash_bat_left - delta)
	if _boost_active_left > 0.0:
		_boost_active_left = maxf(0.0, _boost_active_left - delta)


func _air_steer_wish() -> Vector3:
	var intent = ctx.player.intent
	if intent == null or intent.move.length_squared() < 0.02:
		return Vector3.ZERO
	return BallRules.wish_direction(intent, ctx.player.drive_basis, ctx.player.state)


func _on_grapple_released_w47() -> void:
	_pendulum_zapped.clear()
	_pendulum_swing_charged = false
	_pendulum_swing_origin = Vector3.INF
	_pendulum_line.let_go()
	_on_grapple_released_muts()
	if not _cannon_piton.is_empty():
		_detonate_cannon_piton()
	if not ctx.flow.in_play() or not _has_micro_mutation("long_spool"):
		return
	var dur := float(_micro_row("long_spool").get("duration_s", 0.4))
	_air_steer_surge_left = maxf(_air_steer_surge_left, dur)
	_note_micro("long_spool", {"duration_s": dur})


func _on_dashed_micro(_dir: Vector3) -> void:
	if not ctx.flow.in_play():
		return
	if _has_micro_mutation("dash_vane") and not ctx.player.state.grounded:
		_air_dash_bat_left = maxf(_air_dash_bat_left, float(_micro_row("dash_vane").get("window_s", 0.28)))
	if _has_micro_mutation("boost_coil"):
		_boost_active_left = maxf(_boost_active_left, float(_micro_row("boost_coil").get("window_s", 0.5)))


func _on_boosted_micro(_dir: Vector3) -> void:
	if not ctx.flow.in_play():
		return
	if _has_micro_mutation("boost_coil"):
		_boost_active_left = maxf(_boost_active_left, float(_micro_row("boost_coil").get("window_s", 0.5)))


static func _full_charge(shot: Dictionary) -> bool:
	return String(shot.get("kind", "")) == WeaponDriver.SHOT_CHARGED and float(shot.get("charge", 0.0)) >= 0.99 \
		and not bool(shot.get("instant_charge", false))


static func _timed(shot: Dictionary) -> bool:
	return bool(shot.get("overclock_skilled", false)) or String(shot.get("kind", "")) in [WeaponDriver.SHOT_SNAP,
		WeaponDriver.SHOT_BEAT_3, WeaponDriver.SHOT_STAMP, WeaponDriver.SHOT_RAIL]


# Whether one of this step's shots was timed. A timed shot, or one let go at full charge, loads a wound power hit.
func note_shots(shots: Array, in_window := false) -> bool:
	var timed: bool = in_window or shots.any(_timed)
	if timed or shots.any(_full_charge):
		_timed_until = _clock + TIMED_SHOT_S
		var items: RefCounted = ctx.build.effects
		if items.call("timed_shot"):
			var drawn: Effects = effects
			drawn.ball_ring(2.4, Palette.ARC)
	return timed


func _step_cadence_micro(weapon: String, p: Resource, shots: Array) -> void:
	var wsnap: Dictionary = weapon_driver.state_snapshot()
	var cur_state := String(wsnap.get("window", WeaponDriver.WINDOW_IDLE))
	var skilled_hit := note_shots(shots, cur_state == WeaponDriver.WINDOW_HIT and _prev_window_state != WeaponDriver.WINDOW_HIT)
	if skilled_hit and _has_micro_mutation("loose_trigger") and p != null and p.window_s.y > p.window_s.x:
		var extend_frac := float(_micro_row("loose_trigger").get("window_extend", 0.25))
		var widened: Resource = p.copy()
		widened.window_s = extended_window(p.window_s, extend_frac)
		weapon_driver.sync_pattern(weapon, widened)
		_cadence_window_extended = true
		_cadence_extended_weapon = weapon
		_note_micro("loose_trigger", {"weapon": weapon, "base": p.window_s, "extended": widened.window_s})
	elif _cadence_window_extended:
		var missed: bool = cur_state == WeaponDriver.WINDOW_SPENT and _prev_window_state != WeaponDriver.WINDOW_SPENT
		var swapped: bool = weapon != _cadence_extended_weapon
		if (missed or swapped or not _has_micro_mutation("loose_trigger")) and p != null:
			_cadence_window_extended = false
			_cadence_extended_weapon = ""
			weapon_driver.sync_pattern(weapon, p)
	_prev_window_state = cur_state


func _on_world_fact_w47(kind: String, at: Vector3) -> void:
	if kind != "piece_shattered" or not ctx.flow.in_play():
		return
	if _has_micro_mutation("boost_coil") and (_boost_active_left > 0.0 or ctx.player.kit.sprinting):
		var share := float(_micro_row("boost_coil").get("cd_refresh", 0.5))
		var full_boost: float = ctx.player.tuning.boost_cooldown()
		if ctx.player.state.boost_cooldown > 0.0:
			ctx.player.state.boost_cooldown = maxf(0.0, ctx.player.state.boost_cooldown - full_boost * share)
		if ctx.player.abilities != null:
			var mv_cd: float = ctx.player.abilities.cooldown_of(AbilityState.MOVEMENT)
			if mv_cd > 0.0:
				ctx.player.abilities.refund(AbilityState.MOVEMENT, mv_cd * share)
		_boost_active_left = 0.0
		_note_micro("boost_coil", {"at": at, "refresh_share": share})
	if _has_cross_synergy("demolition_derby"):
		var row := Synergies.cross_system_row("demolition_derby")
		var radius := float(row.get("radius_m", 12.0))
		var dmg := maxf(float(row.get("damage_base", 24.0)), _weapon_hit()) * heft()
		var knock := float(row.get("knock", 10.0))
		effects.shockwave(at, radius, row.get("color", Palette.AMBER))
		var hits := 0
		var candidates := spatial_hash.query_radius(at, radius, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
		for enemy in candidates:
			if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
				continue
			var reach: float = enemy.global_position.distance_to(at)
			if reach > radius:
				continue
			var scale := clampf(1.0 - reach / (radius * 1.25), 0.35, 1.0)
			_hit(enemy, SYNERGY, dmg * scale, enemy.global_position - at, knock, "", "item_proc", "proc")
			hits += 1
		ctx.player.state.boost_cooldown = 0.0
		if ctx.player.abilities != null:
			ctx.player.abilities.grant(AbilityState.MOVEMENT)
		_note_cross("demolition_derby", {"at": at, "radius": radius, "hits": hits})


func _step_cross_synergies(delta: float, enemies: Array) -> void:
	_step_pendulum_tesla(enemies, delta)
	_step_thermobaric_pins(enemies)
	_step_pack_relay(enemies)


# The line shocks what the player swings it through, never what it only pulls on or lies against.
func _step_pendulum_tesla(enemies: Array, delta: float) -> void:
	var kit = ctx.player.kit
	if not kit.hooked:
		if not _pendulum_zapped.is_empty():
			_pendulum_zapped.clear()
		_pendulum_swing_charged = false
		_pendulum_swing_origin = Vector3.INF
		_pendulum_line.let_go()
		return
	if not _has_cross_synergy("pendulum_tesla"):
		return
	var row := Synergies.cross_system_row("pendulum_tesla")
	var a: Vector3 = ctx.player.ball_position()
	var b: Vector3 = kit.anchor
	_pendulum_line.follow(a, b, delta)
	if not _pendulum_swing_origin.is_finite():
		_pendulum_swing_origin = a
	if a.distance_squared_to(b) < 0.25:
		return
	var width := float(row.get("cable_width_m", 1.8))
	var dmg := maxf(float(row.get("damage_base", 18.0)), _weapon_hit() * 0.85)
	var color: Color = row.get("color", Palette.ARC)
	var zapped_now := 0
	for enemy in enemies:
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var id: int = enemy.get_instance_id()
		if _pendulum_zapped.has(id):
			continue
		var closest := Geometry3D.get_closest_point_to_segment(enemy.global_position, a, b)
		if closest.distance_to(enemy.global_position) > width + _hull(enemy) or _pendulum_line.speed_at(closest) < HotWire.CUTS_AT:
			continue
		_pendulum_zapped[id] = true
		effects.arc(closest, enemy.global_position + Vector3.UP * 0.5, color)
		_hit(enemy, SYNERGY, dmg, enemy.global_position - closest, 3.0, "", "item_proc", "proc")
		zapped_now += 1
	var swept_far: bool = a.distance_to(_pendulum_swing_origin) >= 3.0 and _pendulum_line.speed_at(a) >= HotWire.CUTS_AT
	if not _pendulum_swing_charged and (zapped_now > 0 or swept_far):
		_pendulum_swing_charged = true
		var share := float(row.get("special_charge_share", 0.15))
		var abilities = ctx.player.abilities
		if abilities != null:
			var sp_cd: float = abilities.cooldown_of(AbilityState.SPECIAL)
			if sp_cd > 0.0:
				_refund_special(abilities, sp_cd * share)
			else:
				_grant_special(abilities)
		_note_cross("pendulum_tesla", {"zapped": zapped_now, "special_share": share})
	elif zapped_now > 0:
		_note_cross("pendulum_tesla", {"zapped": zapped_now})


func _on_thermobaric_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if strength < 0.05 or not ctx.flow.in_play() or not _has_cross_synergy("thermobaric_dunk"):
		return
	var row := Synergies.cross_system_row("thermobaric_dunk")
	var launch_r := float(row.get("launch_radius_m", 10.0))
	var nearby: Array = []
	var has_heated := false
	var candidates := spatial_hash.query_radius(at, launch_r, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		if enemy.global_position.distance_to(at) > launch_r:
			continue
		nearby.append(enemy)
		if heated(enemy):
			has_heated = true
	if not has_heated:
		return
	var launch_speed := float(row.get("launch_speed", 14.0))
	var det_r := float(row.get("detonate_radius_m", 6.5))
	var det_dmg := float(row.get("detonate_damage", 28.0)) * heft()
	var timeout_s := float(row.get("pin_timeout_s", 1.6))
	var color: Color = row.get("color", Palette.RUST)
	var launched := 0
	for enemy in nearby:
		if _fights_posture(enemy) or _target_class(enemy) == "boss":
			continue
		var id: int = enemy.get_instance_id()
		if _thermobaric_pins.has(id):
			continue
		var away: Vector3 = enemy.global_position - at
		away.y = 0.0
		var dir := (away.normalized() * 0.55 + Vector3.UP * 1.4).normalized()
		if enemy.has_method("knock"):
			var weight = enemy.get("weight")
			enemy.knock(dir, launch_speed * (float(weight) if weight != null else 1.0))
		_thermobaric_pins[id] = {
			"enemy": enemy,
			"start_y": enemy.global_position.y,
			"peak_y": enemy.global_position.y,
			"airborne": false,
			"launched_at": _clock,
			"until": _clock + timeout_s,
			"radius": det_r,
			"damage": det_dmg,
			"color": color,
			"last_pos": enemy.global_position,
		}
		launched += 1
	if launched > 0:
		effects.ring(at, launch_r, color)
		_note_cross("thermobaric_dunk", {"stage": "launch", "launched": launched, "at": at})


func _step_thermobaric_pins(enemies: Array) -> void:
	if _thermobaric_pins.is_empty():
		return
	for id in _thermobaric_pins.keys():
		var pin: Dictionary = _thermobaric_pins[id]
		var enemy = pin["enemy"]
		var valid: bool = is_instance_valid(enemy) and not (enemy.has_method("is_dead") and enemy.is_dead())
		var pos: Vector3 = enemy.global_position if valid else Vector3(pin["last_pos"])
		pin["last_pos"] = pos
		var elapsed := _clock - float(pin["launched_at"])
		if valid:
			pin["peak_y"] = maxf(float(pin["peak_y"]), pos.y)
			if pos.y > float(pin["start_y"]) + 0.35 or elapsed >= 0.12:
				pin["airborne"] = true
		var impacted := not valid or _clock >= float(pin["until"])
		if not impacted and bool(pin["airborne"]) and elapsed >= 0.12:
			if enemy is CharacterBody3D and enemy.is_on_floor():
				impacted = true
			elif pos.y <= float(pin["start_y"]) + 0.15 and float(pin["peak_y"]) > float(pin["start_y"]) + 0.35:
				impacted = true
		if not impacted:
			continue
		_thermobaric_pins.erase(id)
		var det_r := float(pin["radius"])
		var det_dmg := float(pin["damage"])
		var color: Color = pin["color"]
		effects.shockwave(pos, det_r, color)
		var hits := 0
		var det_candidates := spatial_hash.query_radius(pos, det_r, 2.5) if spatial_hash.size() > HORDE_NEAR_CAP else enemies
		for other in det_candidates:
			if not is_instance_valid(other) or (other.has_method("is_dead") and other.is_dead()):
				continue
			if other.global_position.distance_to(pos) > det_r:
				continue
			_hit(other, SYNERGY, det_dmg, other.global_position - pos, 8.0, "", "item_proc", "proc")
			hits += 1
		_note_cross("thermobaric_dunk", {"stage": "detonate", "at": pos, "hits": hits})


func _check_gravity_ledger(centre: Vector3, pulled_enemies: Array) -> void:
	if not ctx.flow.in_play() or not _has_cross_synergy("gravity_ledger"):
		return
	for e in pulled_enemies:
		if is_instance_valid(e) and not (e.has_method("is_dead") and e.is_dead()):
			_pulled_recent[e.get_instance_id()] = _clock
	for id in _pulled_recent.keys():
		if _clock - float(_pulled_recent[id]) > 0.6:
			_pulled_recent.erase(id)
	if _clock < _gravity_ledger_ready_at:
		return
	var row := Synergies.cross_system_row("gravity_ledger")
	var cluster_r := float(row.get("cluster_radius_m", 5.5))
	var cluster: Array = []
	for id in _pulled_recent.keys():
		var e = instance_from_id(int(id))
		if not is_instance_valid(e) or (e.has_method("is_dead") and e.is_dead()):
			_pulled_recent.erase(id)
			continue
		if e.global_position.distance_to(centre) <= cluster_r:
			cluster.append(e)
	if cluster.size() < 2:
		return
	_gravity_ledger_ready_at = _clock + float(row.get("cooldown_s", 0.35))
	var mid := Vector3.ZERO
	for e in cluster:
		mid += e.global_position
	mid /= float(cluster.size())
	var dmg := float(row.get("crush_damage", 22.0)) * heft()
	var color: Color = row.get("color", Palette.VERDIGRIS)
	effects.ring(mid, cluster_r * 0.6, color)
	for e in cluster:
		if is_instance_valid(e) and not e.is_dead():
			_hit(e, SYNERGY, dmg, mid - e.global_position, 6.0, "", "item_proc", "proc")
	var cogs := int(row.get("cog_count", 3))
	if ctx.build != null and ctx.build.get("scrap") != null and ctx.build.scrap.has_method("drop_cogs") \
			and (ctx.flow == null or ctx.flow.in_stage()):
		ctx.build.scrap.drop_cogs(mid, cogs)
	_note_cross("gravity_ledger", {"at": mid, "crushed": cluster.size(), "cogs": cogs})


func on_consumable_used(consumable_id: String, at := Vector3.INF) -> Dictionary:
	if ctx == null or ctx.flow == null or not ctx.flow.in_play():
		return {}
	if actives == null or actives.active_id == "":
		return {}
	if not _has_cross_synergy("catalyst_cartridge", {"has_consumable": true, "has_active": true}):
		return {}
	var row := Synergies.cross_system_row("catalyst_cartridge")
	var gain := float(row.get("active_charge_gain", 0.40))
	var radius := float(row.get("burst_radius_m", 8.0))
	var pos: Vector3 = at if at.is_finite() else ctx.player.ball_position()
	actives.recharge(gain)
	var active_row: Dictionary = actives.row_of(actives.active_id)
	var ring_color: Color = active_row.get("color", row.get("color", Palette.SAND))
	effects.ring(pos, radius, ring_color)
	var result := {
		"fired": true,
		"consumable_id": consumable_id,
		"active_id": actives.active_id,
		"charge_gain": gain,
		"radius": radius,
		"at": pos,
	}
	_note_cross("catalyst_cartridge", result)
	return result


func _reset_grapple_muts_state(clear_counts := false) -> void:
	_hot_wire.let_go()
	_det_cord_queue.clear()
	_tether_live.clear()
	_live_bus_charged_until = -1.0
	_live_bus_charges = 0
	_tether_slam_armed.clear()
	_clear_buff("grapple_mut_live_bus")
	if ctx != null and ctx.destructibles != null and ctx.destructibles.has_method("set_swing_heft_bonus"):
		ctx.destructibles.set_swing_heft_bonus(0)
	if clear_counts:
		_grapple_mut_counts.clear()
		last_grapple_mut = {}
	assert(_det_cord_queue.is_empty() and _tether_live.is_empty() and _tether_slam_armed.is_empty())


func _sync_grapple_mutations() -> void:
	if ctx == null:
		return
	var held: Array = ctx.run.parts if ctx.run != null else []
	var h_size := held.size()
	var h_hash := held.hash()
	var build_mod = ctx.build
	var fx = build_mod.get("effects") if build_mod != null else null
	var rev: int = int(fx.refresh_rev()) if fx != null and fx.has_method("refresh_rev") else -1
	if rev == _grapple_sync_rev and h_size == _grapple_sync_size and h_hash == _grapple_sync_hash:
		return
	var slots := {}
	if fx != null and fx.has_method("grapple_mutations_read") and ctx.run != null:
		if fx.get("_held_parts") != held:
			fx.refresh(held)
			rev = int(fx.refresh_rev())
		slots = fx.grapple_mutations_read()
	elif ctx.run != null:
		slots = Parts.active_grapple_mutations(held)
	_grapple_sync_rev = rev
	_grapple_sync_size = h_size
	_grapple_sync_hash = h_hash
	_active_grapple_slots = slots
	if ctx.player != null and ctx.player.get("chain") != null and ctx.player.chain.has_method("set_mutations"):
		ctx.player.chain.set_mutations(slots)


func active_grapple_mutations() -> Dictionary:
	_sync_grapple_mutations()
	return _active_grapple_slots.duplicate(true)


func has_grapple_mutation(mut_id: String) -> bool:
	var mid := Parts.grapple_mutation_id_of(mut_id)
	if mid == "":
		return false
	for slot in _active_grapple_slots:
		var row: Variant = _active_grapple_slots[slot]
		if row is Dictionary and String((row as Dictionary).get("id", "")) == mid:
			return true
	return false


func _grapple_mut_row(mut_id: String) -> Dictionary:
	var mid := Parts.grapple_mutation_id_of(mut_id)
	for slot in _active_grapple_slots:
		var row: Variant = _active_grapple_slots[slot]
		if row is Dictionary and String((row as Dictionary).get("id", "")) == mid:
			return row as Dictionary
	return {}


func grapple_mut_count(mut_id: String) -> int:
	return int(_grapple_mut_counts.get(Parts.grapple_mutation_id_of(mut_id), 0))


func live_bus_charged() -> bool:
	return _live_bus_charges > 0 and _clock < _live_bus_charged_until


func det_cord_pending() -> int:
	return _det_cord_queue.size()


func wrecking_flail_taut_active() -> bool:
	if not has_grapple_mutation("wrecking_flail") or ctx == null or ctx.player == null:
		return false
	var kit = ctx.player.kit
	if kit == null or not kit.hooked:
		return false
	return _tether_is_taut(kit, ctx.player.ball_position(), kit.anchor)


func _note_grapple_mut(mut_id: String, details := {}) -> void:
	_grapple_mut_counts[mut_id] = int(_grapple_mut_counts.get(mut_id, 0)) + 1
	var entry := details.duplicate()
	entry["id"] = mut_id
	entry["at_clock"] = _clock
	last_grapple_mut = entry


func _tether_is_taut(kit, ball: Vector3, anchor: Vector3) -> bool:
	if kit == null or not kit.hooked:
		return false
	var dist := ball.distance_to(anchor)
	if dist < 1.0:
		return false
	return dist >= kit.rope * 0.80 or kit.winching or kit.line_state == Augments.LINE_SMASH \
		or ctx.player.state.velocity.length() >= 4.0


static func is_pendulum_apex(ball: Vector3, anchor: Vector3, vel: Vector3, min_y: float, hook_time: float, crossed_bottom: bool) -> bool:
	if hook_time < 0.05:
		return false
	if ball.y >= anchor.y - 0.5:
		return false
	var planar := Vector2(vel.x, vel.z).length()
	if planar < 4.0:
		return false
	return crossed_bottom or (absf(vel.y) <= 6.5 and ball.y <= min_y + 1.8)


func _on_grapple_fired_muts(anchor: Vector3) -> void:
	if ctx == null or ctx.flow == null or not ctx.flow.in_play():
		return
	_sync_grapple_mutations()
	_hot_wire.let_go()
	var ball: Vector3 = ctx.player.ball_position()
	var vel: Vector3 = ctx.player.state.velocity
	var kit = ctx.player.kit
	var body: Node3D = kit.anchor_body if kit != null and is_instance_valid(kit.anchor_body) else null
	_tether_live = {
		"from": ball,
		"to": anchor,
		"body": body,
		"hook_time": 0.0,
		"min_y": ball.y,
		"prev_vy": vel.y,
		"crossed_bottom": false,
		"prev_smash": kit != null and kit.line_state == Augments.LINE_SMASH,
		"prev_winch": kit != null and kit.winching,
		"live_bus_checked": false,
	}
	_try_charge_live_bus(body, anchor, ball)


func _try_charge_live_bus(body: Node3D, anchor: Vector3, ball: Vector3) -> void:
	if not has_grapple_mutation("live_bus"):
		return
	if bool(_tether_live.get("live_bus_checked", false)):
		return
	_tether_live["live_bus_checked"] = true
	if not _is_powered_world_prop(body, anchor):
		return
	var row := _grapple_mut_row("live_bus")
	var dur := float(row.get("charge_duration_s", 8.0))
	_live_bus_charges = 1
	_live_bus_charged_until = _clock + dur
	_post_buff("grapple_mut_live_bus", {
		"icon": "cat_damage",
		"tone": Palette.AMBER,
		"duration_s": dur,
		"left_s": dur,
		"kind": BuffLedger.KIND_TIMER,
		"stacks": 1,
		"max_stacks": 1,
	})
	effects.arc(anchor, ball, Palette.AMBER)
	effects.spark(ball, Palette.AMBER)
	_note_grapple_mut("live_bus", {"stage": "charge", "anchor": anchor, "color": Palette.AMBER})


func _is_powered_world_prop(body: Node3D, anchor: Vector3) -> bool:
	if is_instance_valid(body):
		if body.is_in_group("sluice_valve_bite") or body.has_meta("sluice_valve_id"):
			return true
		if body.is_in_group("powered_prop") or bool(body.get_meta("powered", false)):
			return true
		if body.is_in_group(Augments.ANCHOR_GROUP) or body.is_in_group(Augments.WORLD_ANCHOR_GROUP) \
				or body.is_in_group(Augments.STAKE_GROUP) or body.is_in_group(Consumables.BALLOON_GROUP):
			return true
		var bname := body.name.to_lower()
		for kw in ["sluice", "valve", "relay", "mast", "pylon", "conduit", "warden"]:
			if kw in bname:
				return true
	if ctx != null and ctx.root != null:
		for grp in ["sluice_valve_bite", "powered_prop", Augments.STAKE_GROUP, Augments.WORLD_ANCHOR_GROUP]:
			for node in get_tree().get_nodes_in_group(grp):
				if node is Node3D and is_instance_valid(node) and (node as Node3D).global_position.distance_to(anchor) <= 4.0:
					return true
	return false


func _on_grapple_released_muts() -> void:
	_hot_wire.let_go()
	if ctx != null and ctx.destructibles != null and ctx.destructibles.has_method("set_swing_heft_bonus"):
		ctx.destructibles.set_swing_heft_bonus(0)
	if _tether_live.is_empty():
		return
	var snap := _tether_live
	_tether_live = {}
	if ctx == null or ctx.flow == null or not ctx.flow.in_play():
		return
	_sync_grapple_mutations()
	var from: Vector3 = snap.get("from", ctx.player.ball_position())
	var to: Vector3 = snap.get("to", from)
	if has_grapple_mutation("det_cord"):
		_enqueue_det_cord(from, to)
	if has_grapple_mutation("sonic_snap_sling"):
		var ball: Vector3 = ctx.player.ball_position()
		var vel: Vector3 = ctx.player.state.velocity
		if is_pendulum_apex(ball, to, vel, float(snap.get("min_y", ball.y)),
				float(snap.get("hook_time", 0.0)), bool(snap.get("crossed_bottom", false))):
			_fire_sonic_snap_sling(ball, vel)


func _enqueue_det_cord(from: Vector3, to: Vector3) -> void:
	var span := from.distance_to(to)
	if span < 1.5:
		return
	var row := _grapple_mut_row("det_cord")
	var spacing := maxf(1.0, float(row.get("spacing_m", 3.5)))
	var max_nodes := clampi(int(row.get("max_nodes", 6)), 2, 8)
	var count := clampi(int(ceil(span / spacing)), 2, max_nodes)
	var step_delay := float(row.get("step_delay_s", 0.06))
	var radius := float(row.get("blast_radius_m", 4.2))
	var dmg := maxf(float(row.get("damage_base", 22.0)), _weapon_hit() * 0.9) * heft()
	var knock := float(row.get("knock", 9.0))
	for i in count:
		var frac := float(i + 1) / float(count + 1)
		_det_cord_queue.append({
			"at": from.lerp(to, frac),
			"due": _clock + float(i) * step_delay,
			"radius": radius,
			"damage": dmg,
			"knock": knock,
			"index": i,
		})
	_note_grapple_mut("det_cord", {"stage": "queued", "nodes": count, "from": from, "to": to})


func _step_det_cord(enemies: Array) -> void:
	if _det_cord_queue.is_empty():
		return
	var i := 0
	while i < _det_cord_queue.size():
		var entry: Dictionary = _det_cord_queue[i]
		if _clock < float(entry["due"]):
			i += 1
			continue
		_det_cord_queue.remove_at(i)
		assert(not _det_cord_queue.has(entry))
		var at: Vector3 = entry["at"]
		var radius := float(entry["radius"])
		var dmg := float(entry["damage"])
		var knock := float(entry["knock"])
		effects.shockwave(at, radius, Palette.BRASS)
		effects.spark(at, Palette.AMBER)
		var hits := 0
		var cord_candidates := spatial_hash.query_radius(at, radius, 2.5) if spatial_hash.size() > HORDE_NEAR_CAP else enemies
		for enemy in cord_candidates:
			if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
				continue
			if enemy.global_position.distance_to(at) > radius + _hull(enemy):
				continue
			_hit(enemy, SYNERGY, dmg, enemy.global_position - at, knock, "", "item_proc", "proc")
			hits += 1
		if ctx.destructibles != null and ctx.destructibles.has_method("on_blast"):
			var hc: int = ctx.run.heft_class() if ctx.run != null and ctx.run.has_method("heft_class") else 1
			ctx.destructibles.on_blast(at, radius, "det_cord", 1, hc)
		_note_grapple_mut("det_cord", {"stage": "detonate", "at": at, "hits": hits, "index": int(entry["index"])})


func _fire_sonic_snap_sling(ball: Vector3, vel: Vector3) -> void:
	var row := _grapple_mut_row("sonic_snap_sling")
	var burst := float(row.get("burst_speed", 12.0))
	var flat := Vector3(vel.x, 0.0, vel.z)
	var cur_speed := flat.length()
	var dir := flat.normalized() if cur_speed > 0.1 else _flat_aim()
	var cruise: float = ctx.player.tuning.f("cruise")
	var blazing_floor: float = cruise * float(SpeedTier.MULTIPLES[SpeedTier.BLAZING])
	var target_speed := minf(Augments.POLE_EXIT_CAP, maxf(cur_speed + burst, blazing_floor))
	target_speed = maxf(target_speed, cur_speed + burst)
	ctx.player.set_velocity_now(Vector3(dir.x * target_speed, maxf(vel.y, 2.0), dir.z * target_speed), "sonic_snap_sling")
	ctx.player.refresh_air()
	effects.ring(ball, 4.0, Palette.COPPER)
	effects.spark(ball, Palette.AMBER)
	_note_grapple_mut("sonic_snap_sling", {
		"before_speed": cur_speed,
		"after_speed": target_speed,
		"delta_speed": target_speed - cur_speed,
		"air_refreshed": true,
	})


var _grapple_fx_cached = null
var _destructibles_swing_cached: Node = null
var _destructibles_has_swing := false
var _destructibles_last_swing := -1


func _step_grapple_mutations(delta: float, enemies: Array) -> void:
	var held: Array = ctx.run.parts if ctx != null and ctx.run != null else []
	if _grapple_fx_cached == null and ctx != null and ctx.build != null:
		_grapple_fx_cached = ctx.build.effects
	var fx = _grapple_fx_cached
	var rev: int = int(fx.refresh_rev()) if fx != null else -1
	if held.size() != _grapple_sync_size or rev != _grapple_sync_rev:
		_sync_grapple_mutations()
	_step_det_cord(enemies)
	if _live_bus_charges > 0 and _clock >= _live_bus_charged_until:
		_live_bus_charges = 0
		_live_bus_charged_until = -1.0
		_clear_buff("grapple_mut_live_bus")
	if not _tether_slam_armed.is_empty() and _clock >= float(_tether_slam_armed.get("until", -1.0)):
		_tether_slam_armed.clear()
	var kit = ctx.player.kit
	if kit == null or not kit.hooked:
		if ctx.destructibles != null:
			if _destructibles_swing_cached != ctx.destructibles:
				_destructibles_swing_cached = ctx.destructibles
				_destructibles_has_swing = ctx.destructibles.has_method("set_swing_heft_bonus")
				_destructibles_last_swing = -1
			if _destructibles_has_swing and _destructibles_last_swing != 0:
				_destructibles_last_swing = 0
				ctx.destructibles.set_swing_heft_bonus(0)
		if not _tether_live.is_empty():
			_on_grapple_released_muts()
		return
	_destructibles_last_swing = -1
	var ball: Vector3 = ctx.player.ball_position()
	var anchor: Vector3 = kit.anchor
	var vel: Vector3 = ctx.player.state.velocity
	var body: Node3D = kit.anchor_body if is_instance_valid(kit.anchor_body) else null
	if _tether_live.is_empty():
		_tether_live = {
			"from": ball,
			"to": anchor,
			"body": body,
			"hook_time": 0.0,
			"min_y": ball.y,
			"prev_vy": vel.y,
			"crossed_bottom": false,
			"prev_smash": false,
			"prev_winch": false,
			"live_bus_checked": false,
		}
	var prev_vy := float(_tether_live.get("prev_vy", vel.y))
	_tether_live["from"] = ball
	_tether_live["to"] = anchor
	_tether_live["body"] = body
	_tether_live["hook_time"] = float(_tether_live.get("hook_time", 0.0)) + delta
	_tether_live["min_y"] = minf(float(_tether_live.get("min_y", ball.y)), ball.y)
	if prev_vy < -0.5 and vel.y >= -6.5:
		_tether_live["crossed_bottom"] = true
	_tether_live["prev_vy"] = vel.y
	_try_charge_live_bus(body, anchor, ball)

	var taut := _tether_is_taut(kit, ball, anchor)
	if has_grapple_mutation("hot_wire"):
		_hot_wire.follow(ball, anchor, delta)
		if taut:
			_step_hot_wire(ball, anchor, body, enemies)
	if has_grapple_mutation("dragnet_siphon"):
		_step_dragnet_siphon(delta, ball, anchor)
	if has_grapple_mutation("tether_slam"):
		_step_tether_slam(ball, anchor, kit, enemies)
	if has_grapple_mutation("wrecking_flail"):
		_step_wrecking_flail(delta, ball, anchor, kit, taut, enemies)
	elif ctx.destructibles != null and ctx.destructibles.has_method("set_swing_heft_bonus"):
		ctx.destructibles.set_swing_heft_bonus(0)


func _step_hot_wire(ball: Vector3, anchor: Vector3, hooked: Node3D, enemies: Array) -> void:
	var row := _grapple_mut_row("hot_wire")
	var width := float(row.get("line_width_m", 1.6))
	var float_reach := float(row.get("float_reach_m", 2.2))
	var dmg := maxf(float(row.get("damage_base", 48.0)), _weapon_hit() * 2.3) * heft()
	var sliced_enemies := 0
	var popped_floats := 0
	for enemy in enemies:
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var kind := _spawn_kind_of(enemy)
		if kind == "boom_tender":
			var popped_arr = enemy.get("popped")
			if popped_arr is Array and enemy.has_method("float_position") and enemy.has_method("pop_float_at"):
				for fi in popped_arr.size():
					if bool(popped_arr[fi]):
						continue
					var fpos: Vector3 = enemy.float_position(fi)
					var c_pt := Geometry3D.get_closest_point_to_segment(fpos, ball, anchor)
					if c_pt.distance_to(fpos) <= float_reach and enemy.pop_float_at(fi, true):
						effects.spark(fpos + Vector3.UP * 0.5, Palette.AMBER)
						popped_floats += 1
		if _fights_posture(enemy) or _target_class(enemy) in ["Warden", "boss"]:
			continue
		if hooked != null and (enemy == hooked or hooked.get_parent() == enemy):
			continue
		var closest := Geometry3D.get_closest_point_to_segment(enemy.global_position, ball, anchor)
		var deep := _hot_wire.cut(enemy, closest, closest.distance_to(enemy.global_position), width + _hull(enemy))
		if deep <= 0.0:
			continue
		effects.arc(closest, enemy.global_position + Vector3.UP * 0.5, Palette.AMBER)
		effects.spark(closest, Palette.AMBER)
		_hit(enemy, SYNERGY, dmg * deep, enemy.global_position - closest, 6.0, "", "item_proc", "proc")
		if is_instance_valid(enemy) and not (enemy.has_method("is_dead") and enemy.is_dead()):
			var eid: int = enemy.get_instance_id()
			_heated[eid] = {"glow": _clock + HEAT_GLOW, "ready": float(_heated.get(eid, {}).get("ready", -INF))}
		sliced_enemies += 1
	var cut_props: Array[String] = []
	if ctx.destructibles != null and ctx.destructibles.has_method("on_segment_cut"):
		cut_props = ctx.destructibles.on_segment_cut(ball, anchor, int(row.get("max_destructible_tier", 2)), width, "hot_wire")
		for pid in cut_props:
			var b: AABB = ctx.destructibles.bounds_of(pid)
			effects.spark(b.get_center(), Palette.AMBER)
	if sliced_enemies > 0 or popped_floats > 0 or not cut_props.is_empty():
		_note_grapple_mut("hot_wire", {
			"enemies": sliced_enemies,
			"floats": popped_floats,
			"props": cut_props,
			"color": Palette.AMBER,
		})


func _on_mutation_smash(enemy: Node3D, at: Vector3, _speed: float) -> void:
	if has_grapple_mutation("tether_slam") and _tether_slam_armed.is_empty():
		trigger_tether_slam()
	if has_grapple_mutation("dragnet_siphon") and _pinnable(enemy):
		var pull: Vector3 = ctx.player.ball_position() - at
		if pull.length_squared() > 0.01 and not _fights_posture(enemy):
			enemy.knock(pull.normalized(), 12.0)
			_note_grapple_mut("dragnet_siphon", {"snagged": at})


func _step_dragnet_siphon(delta: float, ball: Vector3, anchor: Vector3) -> void:
	var row := _grapple_mut_row("dragnet_siphon")
	var radius := float(row.get("vacuum_radius_m", 5.0))
	var pull_speed := float(row.get("pull_speed", 26.0))
	var pulled_scrap := 0
	var pulled_consumables := 0
	var scrap = ctx.build.get("scrap") if ctx.build != null else null
	if scrap != null and scrap.has_method("pull_along_segment"):
		pulled_scrap = scrap.pull_along_segment(ball, anchor, radius, pull_speed * delta)
	if ctx.run != null and ctx.run.has_method("can_hold_consumable") and ctx.run.can_hold_consumable():
		pulled_consumables = consumables.pull_drops_along_segment(ball, anchor, radius, pull_speed * delta)
	if pulled_scrap > 0 or pulled_consumables > 0:
		_note_grapple_mut("dragnet_siphon", {"scrap_pulled": pulled_scrap, "consumables_pulled": pulled_consumables})


func _step_tether_slam(ball: Vector3, anchor: Vector3, kit, enemies: Array) -> void:
	var is_smash: bool = kit.line_state == Augments.LINE_SMASH
	var is_winch: bool = bool(kit.winching)
	var prev_smash := bool(_tether_live.get("prev_smash", false))
	var prev_winch := bool(_tether_live.get("prev_winch", false))
	_tether_live["prev_smash"] = is_smash
	_tether_live["prev_winch"] = is_winch
	if (is_smash and not prev_smash) or (is_winch and not prev_winch):
		trigger_tether_slam()
	elif not _tether_slam_armed.is_empty():
		var mid: Vector3 = _tether_slam_armed.get("mid", anchor)
		var target = _tether_slam_armed.get("target")
		var meet_at: Vector3 = target.global_position if is_instance_valid(target) else mid
		if ball.distance_to(meet_at) <= 3.2:
			_detonate_tether_slam_midpoint(meet_at, enemies)


func trigger_tether_slam() -> Dictionary:
	if ctx == null or ctx.player == null or ctx.player.kit == null or not ctx.player.kit.hooked:
		return {}
	if not has_grapple_mutation("tether_slam"):
		return {}
	var kit = ctx.player.kit
	var row := _grapple_mut_row("tether_slam")
	var ball: Vector3 = ctx.player.ball_position()
	var target: Node3D = kit.anchor_body if is_instance_valid(kit.anchor_body) else null
	var target_pos: Vector3 = target.global_position if target != null else kit.anchor
	var mid := (ball + target_pos) * 0.5
	var yank_speed := float(row.get("yank_speed", 24.0))
	var to_mid := mid - ball
	if to_mid.length_squared() > 0.01:
		var spd := maxf(ctx.player.state.velocity.length(), yank_speed)
		var dv: Vector3 = to_mid.normalized() * spd - ctx.player.state.velocity
		ctx.player.add_external_accel(dv * TETHER_SLAM_SHARE / get_physics_process_delta_time())
	var yanked_target := false
	if target != null and target.is_in_group("enemy") and not _fights_posture(target) and _target_class(target) != "boss":
		var pull_dir := mid - target.global_position
		if pull_dir.length_squared() > 0.01:
			var weight = target.get("weight")
			if target.has_method("knock"):
				target.knock(pull_dir.normalized() + Vector3.UP * 0.2, yank_speed * (float(weight) if weight != null else 1.0))
			target.global_position = target.global_position.lerp(mid, 0.5)
			yanked_target = true
			_check_gravity_ledger(mid, [target])
	var armed_window := float(row.get("armed_window_s", 1.2))
	_tether_slam_armed = {
		"target": target,
		"mid": mid,
		"until": _clock + armed_window,
		"mult": float(row.get("crush_mult", 2.0)),
	}
	effects.ring(mid, 3.0, Palette.COPPER)
	var result := {"mid": mid, "yanked_target": yanked_target, "mult": float(_tether_slam_armed["mult"])}
	_note_grapple_mut("tether_slam", {"stage": "yank", "mid": mid, "yanked_target": yanked_target})
	return result


func _detonate_tether_slam_midpoint(at: Vector3, enemies: Array) -> void:
	var row := _grapple_mut_row("tether_slam")
	var mult := float(_tether_slam_armed.get("mult", row.get("crush_mult", 2.0)))
	var radius := float(row.get("slam_radius_m", 8.0))
	var base_dmg := maxf(float(row.get("damage_base", 32.0)), punch_of("slam", Augments.SLAM_KNOCK))
	var dmg := base_dmg * mult
	var knock := float(row.get("knock", 16.0))
	_tether_slam_armed.clear()
	effects.shockwave(at, radius, Palette.COPPER)
	var hits := 0
	for enemy in enemies:
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		if enemy.global_position.distance_to(at) > radius + _hull(enemy):
			continue
		_hit(enemy, SYNERGY, dmg, enemy.global_position - at, knock, "", "item_proc", "proc")
		hits += 1
	if ctx.destructibles != null and ctx.destructibles.has_method("on_blast"):
		var hc: int = ctx.run.heft_class() if ctx.run != null and ctx.run.has_method("heft_class") else 1
		ctx.destructibles.on_blast(at, radius, "tether_slam", 1, hc)
	_note_grapple_mut("tether_slam", {"stage": "crush", "at": at, "mult": mult, "hits": hits})


func _tether_slam_matches(enemy: Node3D, kind: String) -> bool:
	if _tether_slam_armed.is_empty() or _clock >= float(_tether_slam_armed.get("until", -1.0)):
		return false
	if not (kind in CONTACT_KINDS):
		return false
	var target = _tether_slam_armed.get("target")
	return target == null or target == enemy


func _step_wrecking_flail(delta: float, ball: Vector3, _anchor: Vector3, _kit, taut: bool, enemies: Array) -> void:
	var row := _grapple_mut_row("wrecking_flail")
	var bonus := clampi(int(row.get("heft_bonus", 1)), 0, 1) if taut else 0
	if ctx.destructibles != null and ctx.destructibles.has_method("set_swing_heft_bonus"):
		ctx.destructibles.set_swing_heft_bonus(bonus)
	if not taut:
		return
	var vel: Vector3 = ctx.player.state.velocity
	var reach := float(row.get("swing_reach_m", 3.2))
	var hc: int = ctx.run.heft_class() if ctx.run != null and ctx.run.has_method("heft_class") else 1
	var broken: Array[String] = []
	if ctx.destructibles != null and ctx.destructibles.has_method("on_taut_swing"):
		broken = ctx.destructibles.on_taut_swing(ball, vel, hc, bonus, reach, delta)
		for pid in broken:
			var b: AABB = ctx.destructibles.bounds_of(pid)
			effects.ring(b.get_center(), 3.2, Palette.STEEL)
			effects.spark(b.get_center(), Palette.AMBER)
	var shredded := 0
	var flat_speed := Vector2(vel.x, vel.z).length()
	if flat_speed >= float(row.get("min_speed", 8.0)):
		var shred_amt := float(row.get("armor_shred_bonus", 25.0))
		for enemy in enemies:
			if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
				continue
			if enemy.global_position.distance_to(ball) > reach + _hull(enemy):
				continue
			var had_armor := false
			if _sheds_plate(enemy):
				had_armor = true
			if enemy.has_method("plating_for") and float(enemy.plating_for("ram", "")) > 0.0:
				_add_shred(enemy, shred_amt)
				had_armor = true
			if had_armor:
				effects.spark(enemy.global_position + Vector3.UP * 0.5, Palette.AMBER)
				shredded += 1
	if not broken.is_empty() or shredded > 0:
		_note_grapple_mut("wrecking_flail", {"broken": broken, "shredded": shredded, "effective_heft": mini(Destructibles.TIER_MAX, hc + bonus)})


func _consume_grapple_mut_strike(hit: Dictionary) -> void:
	var enemy: Node3D = hit["enemy"]
	var kind: String = hit["kind"]
	var cls: String = hit["cls"]
	var dealt := float(hit["result"].get("dealt", 0.0))
	if live_bus_charged() and cls != "debris" and kind != "live_bus" and dealt > 0.0:
		var row := _grapple_mut_row("live_bus")
		var bonus_flat := float(row.get("bonus_flat", 24.0))
		var arc_r := float(row.get("arc_radius_m", 8.0))
		_live_bus_charges = 0
		_live_bus_charged_until = -1.0
		_clear_buff("grapple_mut_live_bus")
		var at: Vector3 = hit["at"]
		effects.arc(ctx.player.ball_position() + Vector3.UP * 0.5, at + Vector3.UP * 0.5, Palette.AMBER)
		effects.ring(at, 4.5, Palette.AMBER)
		var arced_to: Node3D = null
		var candidates := spatial_hash.query_radius(at, arc_r, 0.5, enemy) if spatial_hash.size() > 0 else _enemies_pool()
		for other in candidates:
			if other == enemy or not is_instance_valid(other) or (other.has_method("is_dead") and other.is_dead()):
				continue
			if _fights_posture(other):
				continue
			if other.global_position.distance_to(at) <= arc_r:
				arced_to = other
				break
		if arced_to != null:
			effects.arc(at + Vector3.UP * 0.5, arced_to.global_position + Vector3.UP * 0.5, Palette.AMBER)
			_trail_deal(arced_to, bonus_flat, "live_bus", "item_proc")
		_note_grapple_mut("live_bus", {"stage": "discharge", "at": at, "dealt": dealt, "arced": arced_to != null, "color": Palette.AMBER})
	if _tether_slam_matches(enemy, kind) and dealt > 0.0:
		var mult := float(_tether_slam_armed.get("mult", 2.0))
		_tether_slam_armed.clear()
		effects.shockwave(hit["at"], 6.0, Palette.COPPER)
		_note_grapple_mut("tether_slam", {"stage": "contact_crush", "at": hit["at"], "mult": mult, "dealt": dealt})
	if wrecking_flail_taut_active() and kind in CONTACT_KINDS and is_instance_valid(enemy):
		_add_shred(enemy, float(_grapple_mut_row("wrecking_flail").get("armor_shred_bonus", 25.0)))
		if enemy.has_method("shed_plate") and not enemy.call("is_dead"):
			var _shed := _sheds_plate(enemy)


# Takes the armour of a machine that has some, and says whether any came off.
func _sheds_plate(enemy: Node3D) -> bool:
	return enemy.has_method("shed_plate") and enemy.call("shed_plate")


func nitro_siphon_left() -> float:
	return consumables.nitro_left


func overclock_card_left() -> float:
	return consumables.overclock_left


func foreman_memo_left() -> float:
	return consumables.memo_left


func active_balloons() -> Array:
	return consumables.active_balloons() if consumables != null else []


func live_consumable_drops() -> Array:
	return consumables.live_drops() if consumables != null else []


func _memo_exposed(enemy: Node3D) -> bool:
	return consumables.memo_exposed(enemy)


func drop_consumable(consumable_id: String, at: Vector3) -> Node3D:
	return consumables.drop(consumable_id, at) if consumables != null else null


func _step_consumables(delta: float, enemies: Array) -> void:
	consumables.step(delta, enemies)


func use_consumable(override_id := "") -> Dictionary:
	return consumables.use(override_id) if consumables != null else {}


func _apply_overclock_shots(shots: Array, p: Resource) -> Array:
	return consumables.apply_overclock_shots(shots, p)


func _post_consumable_buff(buff_id: String, icon: String, tone: Color, duration_s: float) -> void:
	consumables.post_buff(buff_id, icon, tone, duration_s)


func _clear_consumables_runtime() -> void:
	consumables.clear()



func _ghost_shift_ops() -> Array:
	var out: Array = []
	if ctx == null or ctx.player == null or ctx.player.tree == null:
		return out
	for p in ctx.player.tree.procs():
		var gs := String(p.get("ghost_shift", ""))
		if gs != "" and not out.has(gs):
			out.append(gs)
	return out


func ghost_shift_unlocked() -> bool:
	return not _ghost_shift_ops().is_empty()


func ghost_shift_extra_seats() -> int:
	return 1 if _ghost_shift_ops().has("seat_and_bits") else 0


func ghost_shift_has_severance() -> bool:
	return _ghost_shift_ops().has("severance_and_bits")


func ghost_shift_inherits_bits() -> bool:
	var ops := _ghost_shift_ops()
	return ops.has("seat_and_bits") or ops.has("severance_and_bits")


func ghost_shift_shot_bits() -> int:
	if not ghost_shift_inherits_bits():
		return 0
	var build = ctx.build if ctx != null else null
	return int(build.held_shot_bits()) if build != null and build.has_method("held_shot_bits") else _shot_bits()


func ally_husk_hit(_husk: Node3D, enemy: Node3D, damage: float, origin: Vector3, shot_bits := 0) -> float:
	if enemy == null or not is_instance_valid(enemy) or DamageDoor.dead(enemy):
		return 0.0
	var final_damage := damage
	var chip := CHIP
	var knock := Weapons.LEDGER_KNOCK
	if ShotBits.has(shot_bits, ShotBits.bit("heat")):
		var heat := _heat(enemy, enemy.global_position)
		final_damage *= float(heat["mult"])
	if ShotBits.has(shot_bits, ShotBits.bit("pierce")):
		chip = Weapons.PIERCE_CHIP
	if ShotBits.has(shot_bits, ShotBits.bit("bounce")):
		knock *= 1.35
	var pull_dir := Vector3.ZERO
	var pull_mag := 0.0
	if ShotBits.has(shot_bits, ShotBits.bit("pull")):
		pull_mag = pull_force(heft(), Grip.heft_of(enemy), 0)
		var toward: Vector3 = origin - enemy.global_position
		toward.y = 0.0
		if pull_mag > 0.0 and toward.length() > 0.01:
			pull_dir = toward.normalized()
			knock = 0.0
	var dealt := 0.0
	if (enemy.has_method("_apply_posture") and enemy.has_method("staggered")) or _target_class(enemy) == "boss":
		dealt = _ult_hit(enemy, "ledger", final_damage, origin, false)
	elif not (enemy.has_method("knock") and enemy.has_method("flash")):
		strike(enemy, "ledger", final_damage, "", "persistent_actor", "", chip)
		dealt = final_damage
	else:
		_hit(enemy, "ledger", final_damage, enemy.global_position - origin, knock, "", "persistent_actor", "", chip)
		dealt = final_damage
	if pull_mag > 0.0 and pull_dir != Vector3.ZERO and is_instance_valid(enemy) and not enemy.is_dead():
		enemy.knock(pull_dir, pull_mag)
	if ShotBits.has(shot_bits, ShotBits.bit("split")):
		var best: Node3D = null
		var best_d := 6.0
		var candidates := spatial_hash.query_radius(enemy.global_position, best_d, 0.5, enemy) if spatial_hash.size() > 0 else _enemies_pool()
		for other in candidates:
			if other == enemy or not is_instance_valid(other) or DamageDoor.dead(other):
				continue
			var d: float = other.global_position.distance_to(enemy.global_position)
			if d <= best_d:
				best_d = d
				best = other
		if best != null:
			effects.arc(enemy.global_position + Vector3.UP * 0.8, best.global_position + Vector3.UP * 0.8, Palette.AMBER)
			ally_husk_hit(_husk, best, damage * 0.5, enemy.global_position, 0)
	if not _in_w52_proc and not _draining_procs and _synergy_live("pack_relay"):
		trigger_pack_relay(origin, "husk")
	return dealt


var poles
var _beachhead_pylon := {}
var last_kinetic_arc := {}
var last_ricochet := {}
var _kest_trace_left := 0.0
var last_kest_trace := {}


func _reset_w47_h1_state() -> void:
	_beachhead_pylon = {}
	last_kinetic_arc = {}
	last_ricochet = {}
	_kest_trace_left = 0.0
	last_kest_trace = {}
	var hfx = _hero_fx()
	if hfx != null:
		hfx.clear()


func _hero_fx() -> Variant:
	var pres = ctx.root.get("presentation") if ctx != null and ctx.root != null else null
	var vfx_node = pres.get("vfx") if pres != null else null
	return vfx_node.get("hero_fx") if vfx_node != null else null


func _h1_audio() -> Variant:
	var pres = ctx.root.get("presentation") if ctx != null and ctx.root != null else null
	return pres.get("audio") if pres != null else null


func _plant_beachhead_pylon(at: Vector3) -> void:
	_beachhead_pylon = {
		"at": at,
		"life": Weapons.KINETIC_PYLON_LIFE_S,
		"overcharge_left": 0.0,
		"arc_cd": 0.0,
		"orbit_accum": 0.0,
		"prev_angle": INF,
		"arcs_fired": 0,
		"reason": "",
	}
	var hfx = _hero_fx()
	if hfx != null:
		hfx.set_sable_pylon_ring(at, Weapons.KINETIC_PYLON_ORBIT_RADIUS, false, true)


func _on_dismounted_kinetic_pylon(velocity: Vector3) -> void:
	if ctx == null or ctx.run == null or ctx.run.class_def == null or ctx.run.class_def.id != "pylon_engineer":
		return
	if _beachhead_pylon.is_empty():
		return
	var cruise := float(ctx.player.tuning.f("cruise"))
	if velocity.length() >= cruise:
		_overcharge_kinetic_pylon("vault_kick")


func _on_vault_kicked_w47(at: Vector3, _speed: float) -> void:
	if ctx == null or ctx.run == null or ctx.run.class_def == null or not ctx.flow.in_play():
		return
	if ctx.run.class_def.id != "pylon_engineer":
		return
	weapon_driver.arm_instant_max_charge(Weapons.VAULT_INSTANT_CHARGE_S)
	if not _beachhead_pylon.is_empty():
		var pylon_at: Vector3 = _beachhead_pylon["at"]
		if at.distance_to(pylon_at) <= Weapons.KINETIC_PYLON_VAULT_RADIUS:
			_overcharge_kinetic_pylon("vault_kick")
			return
	if ultimate != null and ultimate.stakes != null:
		for stake in ultimate.stakes.nodes:
			if is_instance_valid(stake) and at.distance_to(stake.global_position) <= Weapons.KINETIC_PYLON_VAULT_RADIUS:
				_plant_beachhead_pylon(stake.global_position)
				_overcharge_kinetic_pylon("vault_kick")
				return


func _overcharge_kinetic_pylon(reason: String) -> void:
	if _beachhead_pylon.is_empty():
		return
	_beachhead_pylon["overcharge_left"] = maxf(float(_beachhead_pylon.get("overcharge_left", 0.0)), Weapons.KINETIC_PYLON_OVERCHARGE_S)
	_beachhead_pylon["life"] = maxf(float(_beachhead_pylon.get("life", 0.0)), Weapons.KINETIC_PYLON_OVERCHARGE_S + 2.0)
	_beachhead_pylon["reason"] = reason
	_beachhead_pylon["orbit_accum"] = 0.0
	var at: Vector3 = _beachhead_pylon["at"]
	effects.ring(at, 4.0, Palette.ARC)
	var hfx = _hero_fx()
	if hfx != null:
		hfx.set_sable_pylon_ring(at, Weapons.KINETIC_PYLON_ORBIT_RADIUS, true, true)


func _step_kinetic_pylon(delta: float, enemies: Array) -> void:
	if ctx == null or ctx.run == null or ctx.run.class_def == null or ctx.run.class_def.id != "pylon_engineer":
		if not _beachhead_pylon.is_empty():
			_beachhead_pylon = {}
			var hfx_off = _hero_fx()
			if hfx_off != null:
				hfx_off.set_sable_pylon_ring(Vector3.ZERO, 0.0, false, false)
		return
	if _beachhead_pylon.is_empty():
		return
	_beachhead_pylon["life"] = float(_beachhead_pylon["life"]) - delta
	if float(_beachhead_pylon["life"]) <= 0.0:
		_beachhead_pylon = {}
		var hfx_end = _hero_fx()
		if hfx_end != null:
			hfx_end.set_sable_pylon_ring(Vector3.ZERO, 0.0, false, false)
		return
	var at: Vector3 = _beachhead_pylon["at"]
	var player = ctx.player
	var cruise := float(player.tuning.f("cruise"))
	var speed: float = player.state.velocity.length()
	var moving_at_speed: bool = not player.kit.mounted and speed >= cruise
	var hfx = _hero_fx()
	if not moving_at_speed:
		_beachhead_pylon["overcharge_left"] = maxf(0.0, float(_beachhead_pylon["overcharge_left"]) - delta)
		_beachhead_pylon["prev_angle"] = INF
		if hfx != null:
			hfx.set_sable_pylon_ring(at, Weapons.KINETIC_PYLON_ORBIT_RADIUS, false, true)
		return
	var offset: Vector3 = player.ball_position() - at
	var planar_dist := Vector2(offset.x, offset.z).length()
	if planar_dist <= Weapons.KINETIC_PYLON_ORBIT_RADIUS and planar_dist >= 0.5:
		var ang := atan2(offset.z, offset.x)
		var prev_ang := float(_beachhead_pylon.get("prev_angle", INF))
		if is_finite(prev_ang):
			var sweep := absf(angle_difference(prev_ang, ang))
			_beachhead_pylon["orbit_accum"] = float(_beachhead_pylon.get("orbit_accum", 0.0)) + sweep
			if float(_beachhead_pylon["orbit_accum"]) >= Weapons.KINETIC_PYLON_ORBIT_RAD \
					or (player.kit.hooked and sweep > 0.05):
				_overcharge_kinetic_pylon("orbit")
		_beachhead_pylon["prev_angle"] = ang
	else:
		_beachhead_pylon["prev_angle"] = INF
	var over_left := float(_beachhead_pylon["overcharge_left"])
	if hfx != null:
		hfx.set_sable_pylon_ring(at, Weapons.KINETIC_PYLON_ORBIT_RADIUS, over_left > 0.0, true)
	if over_left <= 0.0:
		return
	_beachhead_pylon["overcharge_left"] = maxf(0.0, over_left - delta)
	_beachhead_pylon["arc_cd"] = float(_beachhead_pylon.get("arc_cd", 0.0)) - delta
	if float(_beachhead_pylon["arc_cd"]) > 0.0:
		return
	var tier := int(player.speed_tier())
	var cadence := Weapons.KINETIC_PYLON_BLAZING_CADENCE if tier >= SpeedTier.BLAZING \
		else (Weapons.KINETIC_PYLON_FAST_CADENCE if tier >= SpeedTier.FAST else Weapons.KINETIC_PYLON_ARC_CADENCE)
	var tier_scale := 1.45 if tier >= SpeedTier.BLAZING else (1.20 if tier >= SpeedTier.FAST else 1.0)
	var dmg := Weapons.KINETIC_PYLON_ARC_DAMAGE * tier_scale * _damage_mod(Weapons.ARC_CASTER)
	var candidates: Array = spatial_hash.query_radius(at, Weapons.KINETIC_PYLON_ARC_RADIUS) if spatial_hash.size() > HORDE_NEAR_CAP else enemies
	var picks: Array = []
	for enemy in candidates:
		if not is_instance_valid(enemy) or DamageDoor.dead(enemy):
			continue
		var d: float = enemy.global_position.distance_to(at)
		if d <= Weapons.KINETIC_PYLON_ARC_RADIUS:
			picks.append([d, enemy])
	picks.sort_custom(func(a, b): return a[0] < b[0])
	if picks.is_empty():
		return
	_beachhead_pylon["arc_cd"] = cadence
	var hit_enemies: Array = []
	var dealt_total := 0.0
	for pair in picks.slice(0, Weapons.KINETIC_PYLON_ARC_TARGETS):
		var target: Node3D = pair[1]
		effects.arc(at + Vector3.UP * 0.6, target.global_position + Vector3.UP * 0.6, Palette.ARC)
		_hit(target, "arc", dmg, target.global_position - at, 4.0, "", "persistent_actor")
		hit_enemies.append(target)
		dealt_total += dmg
		var chain_next := nearest_enemy(target.global_position, Weapons.BASE[Weapons.ARC_CASTER]["chain_range"], hit_enemies)
		if chain_next != null:
			effects.arc(target.global_position + Vector3.UP * 0.6, chain_next.global_position + Vector3.UP * 0.6, Palette.ARC)
			_hit(chain_next, "arc", dmg * 0.6, chain_next.global_position - target.global_position, 2.0, "", "persistent_actor")
			hit_enemies.append(chain_next)
			dealt_total += dmg * 0.6
	_beachhead_pylon["arcs_fired"] = int(_beachhead_pylon.get("arcs_fired", 0)) + hit_enemies.size()
	last_kinetic_arc = {
		"at": at,
		"hits": hit_enemies.size(),
		"damage": dealt_total,
		"color": Palette.ARC,
		"reason": String(_beachhead_pylon.get("reason", "")),
	}


func kinetic_pylon_state() -> Dictionary:
	return _beachhead_pylon.duplicate()


func _stamp_rivet_sixth_hot(rec: Dictionary) -> void:
	rec["sixth_hot"] = true
	rec["sixth_hot_ricocheted"] = false
	rec["extra_bounces"] = mini(int(rec.get("extra_bounces", 0)) + 1, Bolts.MAX_EXTRA_BOUNCES)
	rec["ricochet_home"] = true
	rec["ricochet_home_reach"] = Weapons.RIVET_RICOCHET_REACH
	rec["ricochet_home_turn"] = 1.0
	rec["color"] = Palette.AMBER.lerp(Palette.COPPER, 0.35)
	rec["width_scale"] = maxf(float(rec.get("width_scale", 1.0)), 1.45)


func _resolve_rivet_wall_ricochet(bolt: Dictionary, at: Vector3) -> void:
	bolt["sixth_hot_ricocheted"] = true
	bolt["extra_bounces"] = 0
	var origin: Vector3 = bolt.get("origin", at)
	var target := _pick_ricochet_target(origin, bolt.get("exclude", []))
	var target_end: Vector3 = origin + (bolt["dir"] as Vector3) * minf(float(bolt.get("max_dist", 20.0)), 14.0)
	if not target.is_empty():
		var to_pt: Vector3 = (target["point"] as Vector3) - origin
		if to_pt.length_squared() > 0.0001:
			var dir := to_pt.normalized()
			bolt["dir"] = dir
			bolt["vel_dir"] = dir
			var up_hint := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
			bolt["right"] = dir.cross(up_hint).normalized()
			bolt["up"] = (bolt["right"] as Vector3).cross(dir).normalized()
			target_end = target["point"]
	bolt["color"] = Palette.AMBER
	var hfx = _hero_fx()
	if hfx != null:
		hfx.add_rivet_hot_tracer(bolt.get("fired_from", at), at, target_end)
	effects.beam(at, target_end, Palette.AMBER, 0.22)
	effects.spark(at, Palette.COPPER)
	_play_rivet_klang_ping(at)
	last_ricochet = {
		"surface": "rock",
		"at": at,
		"to": target_end,
		"target": target.get("enemy", null),
		"part": String(target.get("part", "")),
		"color": Palette.COPPER,
		"accent": Palette.AMBER,
		"sound": "klang_ping",
	}


func _resolve_rivet_armor_ricochet(bolt: Dictionary, enemy: Node3D, point: Vector3, _part: String) -> void:
	bolt["sixth_hot_ricocheted"] = true
	var exclude: Array = (bolt.get("exclude", []) as Array).duplicate()
	exclude.append(enemy.get_instance_id())
	var target := _pick_ricochet_target(point, exclude)
	if target.is_empty():
		return
	var target_pt: Vector3 = target["point"]
	var to_target := target_pt - point
	if to_target.length_squared() < 0.0001:
		return
	var dir := to_target.normalized()
	var kid := Bolts.child(bolt, {
		"origin": point + dir * 0.2,
		"dir": dir,
		"speed": Weapons.RIVET_RICOCHET_SPEED,
		"max_dist": minf(Weapons.RIVET_RICOCHET_REACH, to_target.length() + 4.0),
		"damage": float(bolt["damage"]) * Weapons.RIVET_RICOCHET_DAMAGE_MULT,
		"pierce": 0,
		"source": "item_proc",
		"color": Palette.AMBER,
		"width_scale": 1.45,
	})
	kid["bits"] = 0
	kid["spent"] = 0
	kid["extra_bounces"] = 0
	kid["sixth_hot"] = true
	kid["sixth_hot_ricocheted"] = true
	kid["exclude"] = exclude
	bolts.fire(kid)
	var hfx = _hero_fx()
	if hfx != null:
		hfx.add_rivet_hot_tracer(bolt.get("fired_from", point), point, target_pt)
	effects.beam(point, target_pt, Palette.AMBER, 0.22)
	effects.spark(point, Palette.COPPER)
	_play_rivet_klang_ping(point)
	last_ricochet = {
		"surface": "armor",
		"at": point,
		"to": target_pt,
		"target": target.get("enemy", null),
		"part": String(target.get("part", "")),
		"color": Palette.COPPER,
		"accent": Palette.AMBER,
		"sound": "klang_ping",
	}


func _pick_ricochet_target(origin: Vector3, exclude: Array) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state if ctx != null and ctx.root != null and ctx.root.is_inside_tree() else null
	var best := {}
	var best_score := INF
	var candidates := spatial_hash.query_radius(origin, Weapons.RIVET_RICOCHET_REACH, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if not is_instance_valid(enemy) or DamageDoor.dead(enemy):
			continue
		if enemy.get_instance_id() in exclude:
			continue
		var weaks: Array = enemy.weak_points() if enemy.has_method("weak_points") else []
		var target_pt: Vector3 = weaks[0]["at"] if not weaks.is_empty() else enemy.global_position + Vector3.UP * 0.6
		var part_id := String(weaks[0].get("id", "weak")) if not weaks.is_empty() else ""
		var dist := origin.distance_to(target_pt)
		if dist > Weapons.RIVET_RICOCHET_REACH or dist < 0.1:
			continue
		var los := true
		if space != null:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, target_pt, Hitscan.WORLD))
			if not hit.is_empty() and origin.distance_to(hit["position"]) < dist - 0.5:
				los = false
		var score := dist + (0.0 if los else 100.0) - (2.0 if part_id != "" else 0.0)
		if score < best_score:
			best_score = score
			best = {"enemy": enemy, "point": target_pt, "part": part_id, "los": los}
	return best


func _play_rivet_klang_ping(at: Vector3) -> void:
	var audio = _h1_audio()
	if audio == null:
		return
	audio.play_at("ricochet_klang", at, -1.0, 1.05, "SFX", "clank")
	audio.play_at("ricochet_ping", at, -2.0, 1.25, "SFX", "crit_ping")


func refresh_kest_fuse_trace(seconds := Weapons.KEST_FUSE_TRACE_HOLD_S) -> void:
	if ctx == null or ctx.run == null or ctx.run.class_def == null or ctx.run.class_def.id != "demolitions_caster":
		return
	_kest_trace_left = maxf(_kest_trace_left, maxf(seconds, 0.0))


var _kest_trace_cleared := true


func _step_kest_fuse_trace(delta: float, enemies: Array) -> void:
	if ctx == null or ctx.run == null or ctx.run.class_def == null or ctx.run.class_def.id != "demolitions_caster":
		_kest_trace_left = 0.0
		if not _kest_trace_cleared:
			_kest_trace_cleared = true
			last_kest_trace = {}
			var hfx_c = _hero_fx()
			if hfx_c != null:
				hfx_c.clear_kest_fuse_trace()
		return
	_kest_trace_left = maxf(0.0, _kest_trace_left - delta)
	var wg = ctx.player.abilities.gauge(AbilityState.WEAPON)
	var drawing: bool = (wg != null and wg.charging) or bool(ctx.player.air_draw_active)
	if not drawing and _kest_trace_left <= 0.0:
		if not _kest_trace_cleared:
			_kest_trace_cleared = true
			var hfx_c = _hero_fx()
			if hfx_c != null:
				hfx_c.clear_kest_fuse_trace()
		return
	_kest_trace_cleared = false
	var hfx = _hero_fx()
	var space: PhysicsDirectSpaceState3D = ctx.root.get_world_3d().direct_space_state
	var eye: Vector3 = ctx.player.ball_position() + Vector3.UP * 0.65
	var forward: Vector3 = ctx.aim_forward()
	var scan_pool: Array = spatial_hash.query_radius(eye, Weapons.KEST_FUSE_TRACE_RANGE) if spatial_hash.size() > HORDE_NEAR_CAP else enemies
	last_kest_trace = HeroFx.scan_kest_sightline(space, eye, forward, scan_pool, ctx.destructibles, Weapons.KEST_FUSE_TRACE_RANGE)
	if hfx != null:
		hfx.set_kest_fuse_trace(last_kest_trace)


var _cannon_recoil_airborne := false
var _cannon_recoil_air_grace := 0.0
var _cannon_piton := {}
var last_cannon_piton := {}
var last_cannon_recoil_reset := {}
var _lane_rolled := 0.0


func _reset_w47_h2_state() -> void:
	_cannon_recoil_airborne = false
	_cannon_recoil_air_grace = 0.0
	_cannon_piton = {}
	last_cannon_piton = {}
	last_cannon_recoil_reset = {}
	var tarn_claw = get_node_or_null("TarnClaw")
	if tarn_claw != null and tarn_claw.has_method("_clear"):
		tarn_claw._clear()


func cannon_recoil_airborne() -> bool:
	if not _cannon_recoil_airborne or ctx == null or ctx.player == null:
		return false
	return not ctx.player.state.grounded or _cannon_recoil_air_grace > 0.0


func _step_cannon_recoil_airborne(delta: float) -> void:
	if _cannon_recoil_air_grace > 0.0:
		_cannon_recoil_air_grace = maxf(0.0, _cannon_recoil_air_grace - delta)
	if _cannon_recoil_airborne and _cannon_recoil_air_grace <= 0.0 and ctx != null and ctx.player != null and ctx.player.state.grounded and not ctx.player.kit.slamming:
		_cannon_recoil_airborne = false


func _on_cannon_grapple_fired(anchor: Vector3) -> void:
	if ctx == null or ctx.player == null or ctx.player.abilities == null:
		return
	if ctx.player.abilities.id_of(AbilityState.LINE) != "cannon_lane_charge":
		return
	var kit = ctx.player.kit
	if kit.hooked and not kit.on_body:
		_arm_cannon_piton(anchor, kit.anchor_normal, float(ctx.player.chain.multiplier()))


func _arm_cannon_piton(anchor: Vector3, normal: Vector3, mult := 1.0) -> void:
	_cannon_piton = {
		"anchor": anchor,
		"normal": normal,
		"staked": true,
		"mult": maxf(mult, 1.0),
		"recoil_cancelled": false,
		"armed_at": _clock,
	}
	last_cannon_piton = {
		"mode": "stake",
		"at": anchor,
		"recoil_cancelled": false,
		"hits": 0,
		"walls_broken": [],
	}


func cannon_piton_staked() -> bool:
	return not _cannon_piton.is_empty() and bool(_cannon_piton.get("staked", false)) \
		and ctx != null and ctx.player != null and ctx.player.kit.hooked and not ctx.player.kit.on_body


func cannon_piton_state() -> Dictionary:
	return _cannon_piton.duplicate()


func _step_cannon_piton() -> void:
	if _cannon_piton.is_empty():
		return
	var kit = ctx.player.kit
	if not kit.hooked or kit.on_body:
		if String(kit.line_end) == "reset":
			_cannon_piton = {}
		else:
			_detonate_cannon_piton()


func _detonate_cannon_piton() -> Dictionary:
	if _cannon_piton.is_empty():
		return {}
	var piton := _cannon_piton
	_cannon_piton = {}
	var anchor: Vector3 = piton["anchor"]
	var mult: float = float(piton.get("mult", 1.0))
	var radius := Weapons.CANNON_PITON_BREACH_RADIUS
	var broken: Array[String] = []
	if ctx.destructibles != null and is_instance_valid(ctx.destructibles) and ctx.destructibles.has_method("on_piton_breach"):
		broken = ctx.destructibles.on_piton_breach(anchor, radius, Weapons.CANNON_PITON_MAX_TIER, "cannon_piton_breach")
	var dmg: float = Weapons.CANNON_PITON_BREACH_DAMAGE * mult * _damage_mod(Weapons.CANNON_LANE)
	var hits := 0
	var candidates := spatial_hash.query_radius(anchor, radius, 2.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if DamageDoor.dead(enemy) or not in_ring(anchor, radius, enemy):
			continue
		var push: Vector3 = enemy.global_position - anchor
		_hit(enemy, "cannon", dmg, push, Weapons.CANNON_PITON_BREACH_KNOCK, "", "special")
		hits += 1
	effects.ring(anchor, radius, Palette.ANCIENT)
	effects.spark(anchor + Vector3.UP * 0.4, Palette.SAND)
	last_cannon_piton = {
		"mode": "breach",
		"at": anchor,
		"radius": radius,
		"hits": hits,
		"damage": dmg,
		"walls_broken": broken,
		"recoil_cancelled": bool(piton.get("recoil_cancelled", false)),
	}
	return last_cannon_piton


func w52_proc_count(id: String) -> int:
	return int(_w52_proc_counts.get(id, 0))


func reset_w52_telemetry() -> void:
	_w52_proc_counts.clear()
	last_w52_proc = {}
	max_w52_proc_depth = 0


func _reset_w52_state(clear_counts := false) -> void:
	_in_w52_proc = false
	_w52_proc_depth = 0
	_slag_vent_ready_at = -INF
	_pack_relay_ready_at = -INF
	_grapple_sync_rev = -1
	_grapple_sync_size = -1
	_grapple_sync_hash = 0
	if clear_counts:
		_w52_proc_counts.clear()
		last_w52_proc = {}
		max_w52_proc_depth = 0


func _begin_w52_proc() -> bool:
	if _in_w52_proc or _draining_procs:
		return false
	_in_w52_proc = true
	_w52_proc_depth += 1
	max_w52_proc_depth = maxi(max_w52_proc_depth, _w52_proc_depth)
	assert(_w52_proc_depth <= 1)
	return true


func _end_w52_proc() -> void:
	_w52_proc_depth = maxi(0, _w52_proc_depth - 1)
	_in_w52_proc = false


func _note_w52_proc(id: String, detail := {}) -> void:
	_w52_proc_counts[id] = int(_w52_proc_counts.get(id, 0)) + 1
	var rec := detail.duplicate(true)
	rec["id"] = id
	rec["count"] = _w52_proc_counts[id]
	last_w52_proc = rec


func _refund_boost_cooldown(amount_or_share: float, is_share := true) -> void:
	if ctx == null or ctx.player == null or ctx.player.get("state") == null:
		return
	var cd := float(ctx.player.state.boost_cooldown)
	if cd <= 0.0 or amount_or_share <= 0.0:
		return
	if is_share:
		ctx.player.state.boost_cooldown = maxf(0.0, cd * (1.0 - clampf(amount_or_share, 0.0, 1.0)))
	else:
		ctx.player.state.boost_cooldown = maxf(0.0, cd - amount_or_share)


func _is_slagged_or_chilled(enemy: Node3D) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if heated(enemy):
		return true
	if consumables != null and consumables.memo_exposed(enemy):
		return true
	if ctx != null and ctx.build != null and ctx.build.get("field") != null and ctx.build.field.has_method("status_of"):
		var st := String(ctx.build.field.status_of(enemy))
		if st == "frost" or st == "heat":
			return true
	return false


func _on_redline_skimmed(_at: Vector3) -> void:
	if ctx == null or ctx.player == null:
		return
	var redline = ctx.player.get("redline")
	if redline == null or not redline.has_method("skim_boost_refund"):
		return
	_refund_boost_cooldown(float(redline.skim_boost_refund()), false)


func _on_dunk_cashed_in(primary: Node3D, at: Vector3, dunk_damage: float) -> void:
	if ctx == null or ctx.player == null:
		return
	var tier := int(ctx.player.speed_tier()) if ctx.player.has_method("speed_tier") else 0
	var redline = ctx.player.get("redline")
	var hot: bool = redline != null and redline.has_method("is_hot") and bool(redline.is_hot())
	var pressure := Dunk.cash_in_pressure(tier, hot)
	var refund_share := float(pressure.get("boost_refund_share", 0.0))
	if refund_share > 0.0:
		_refund_boost_cooldown(refund_share, true)
	var heat_gain := float(pressure.get("heat_gain", 0.0))
	if heat_gain > 0.0 and redline != null and redline.has_method("on") and redline.on() and not redline.redline():
		redline.add_heat(heat_gain)
	if (tier < SpeedTier.FAST and not hot) or not _begin_w52_proc():
		return
	var blast_mult := float(pressure.get("blast_mult", 1.0))
	var radius := 6.5
	var r2 := radius * radius
	var splash_dmg := dunk_damage * 0.60 * blast_mult
	var hits := 0
	var candidates := spatial_hash.query_radius(at, radius, 0.5, primary) if spatial_hash.size() > 0 else _enemies_pool()
	for other in candidates:
		if other == primary or DamageDoor.dead(other):
			continue
		if other.global_position.distance_squared_to(at) > r2:
			continue
		deal_proc_hit(other, SYNERGY, splash_dmg, other.global_position - at, 9.0, "", "item_proc", "proc")
		hits += 1
		if hits >= MAX_DUNK_SPLASH_TARGETS:
			break
	if hits > 0:
		var chain := Dunk.dunk_chain_bonus(hits)
		var extra_refund := float(chain.get("refund_share", 0.0))
		if extra_refund > 0.0:
			_refund_boost_cooldown(extra_refund)
		var extra_heat := float(chain.get("heat_gain", 0.0))
		if extra_heat > 0.0 and redline != null and redline.has_method("on") and redline.on() and not redline.redline():
			redline.add_heat(extra_heat)
		effects.ring(at, radius, Palette.AMBER)
	_note_w52_proc("dunk_kinetic_splash", {"at": at, "hits": hits, "mult": blast_mult, "refund_share": refund_share})
	_end_w52_proc()


func _on_contact_slag_vent(primary: Node3D, at: Vector3, kind: String, dealt: float) -> void:
	if ctx == null or ctx.player == null or not ctx.flow.in_play():
		return
	var has_vent := _synergy_live("slag_vent")
	var has_furnace := _evolution_live("furnace_core")
	if not has_vent and not has_furnace:
		return
	if _clock < _slag_vent_ready_at:
		return
	var redline = ctx.player.get("redline")
	var hot: bool = redline != null and redline.has_method("is_hot") and bool(redline.is_hot())
	var tier := int(ctx.player.speed_tier()) if ctx.player.has_method("speed_tier") else 0
	var high_speed_ram := (tier >= SpeedTier.FAST and _boost_active_left > 0.0) or tier >= SpeedTier.BLAZING
	if not hot and not high_speed_ram:
		return
	if not _begin_w52_proc():
		return
	_slag_vent_ready_at = _clock + SLAG_VENT_COOLDOWN_S
	var radius := FURNACE_VENT_RADIUS if has_furnace else SLAG_VENT_RADIUS
	var r2 := radius * radius
	var cap := MAX_FURNACE_VENT_TARGETS if has_furnace else MAX_SLAG_VENT_TARGETS
	var red_mult: float = float(redline.spend_bonus_mult()) if (redline != null and redline.has_method("spend_bonus_mult") and hot) else 1.25
	var burst_dmg := maxf(24.0, dealt * 0.70) * red_mult * (1.30 if has_furnace else 1.0)
	var hits := 0
	var candidates := spatial_hash.query_radius(at, radius, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if DamageDoor.dead(enemy):
			continue
		if enemy.global_position.distance_squared_to(at) > r2:
			continue
		_heat(enemy, enemy.global_position)
		if enemy != primary:
			deal_proc_hit(enemy, SYNERGY, burst_dmg, enemy.global_position - at, 8.0, "", "item_proc", "proc")
			hits += 1
			if hits >= cap:
				break
	effects.ring(at, radius, Palette.COPPER)
	_refund_boost_cooldown(0.30, true)
	if ctx.build != null:
		ctx.build.fire_synergy("slag_vent", primary, at)
	_note_w52_proc("slag_vent", {"at": at, "kind": kind, "hits": hits, "damage": burst_dmg, "furnace": has_furnace})
	_end_w52_proc()


func _on_redline_detonated(at: Vector3, force: float) -> void:
	if ctx == null or ctx.player == null:
		return
	var redline = ctx.player.get("redline")
	if redline != null and redline.has_method("spend_boost_refund"):
		_refund_boost_cooldown(float(redline.spend_boost_refund()), true)
	var has_vent := _synergy_live("slag_vent")
	var has_furnace := _evolution_live("furnace_core")
	if not has_vent and not has_furnace:
		return
	if not _begin_w52_proc():
		return
	var radius := FURNACE_SHATTER_RADIUS if has_furnace else SLAG_SHATTER_RADIUS
	var r2 := radius * radius
	var cap := MAX_FURNACE_SHATTER_TARGETS if has_furnace else MAX_SLAG_SHATTER_TARGETS
	var shatter_mult := FURNACE_SHATTER_MULT if has_furnace else SLAG_SHATTER_MULT
	var base_dmg := maxf(force, 24.0) * heft()
	var shattered := 0
	var seared := 0
	var candidates := spatial_hash.query_radius(at, radius, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if DamageDoor.dead(enemy):
			continue
		if enemy.global_position.distance_squared_to(at) > r2:
			continue
		if _is_slagged_or_chilled(enemy):
			deal_proc_hit(enemy, SYNERGY, base_dmg * shatter_mult, enemy.global_position - at, 12.0, "", "item_proc", "proc")
			shattered += 1
		else:
			_heat(enemy, enemy.global_position)
			deal_proc_hit(enemy, SYNERGY, base_dmg * 0.55, enemy.global_position - at, 6.0, "", "item_proc", "proc")
			seared += 1
		if shattered + seared >= cap:
			break
	effects.shockwave(at, radius, Palette.COPPER)
	effects.ring(at, radius, Palette.AMBER)
	_refund_boost_cooldown(0.65 if has_furnace else 0.45, true)
	if has_furnace and ctx.player.abilities != null:
		ctx.player.abilities.grant(AbilityState.MOVEMENT)
	if ctx.build != null:
		ctx.build.fire_synergy("slag_vent", null, at)
	_note_w52_proc("furnace_core" if has_furnace else "slag_vent_detonate", {
		"at": at, "shattered": shattered, "seared": seared, "mult": shatter_mult, "radius": radius,
	})
	_end_w52_proc()


func _collect_pack_relay_nodes() -> Array[Vector3]:
	var nodes: Array[Vector3] = []
	if ally_husks != null:
		for p in ally_husks.active_positions():
			nodes.append(p)
	if not _sentry.is_empty() and _sentry.has("at"):
		nodes.append(Vector3(_sentry["at"]))
	if sticky != null:
		for charge in sticky.charges:
			if charge is Dictionary and charge.has("pos"):
				nodes.append(Vector3(charge["pos"]))
	if ultimate != null and ultimate.get("stakes") != null:
		for stake in ultimate.stakes.nodes:
			if is_instance_valid(stake):
				nodes.append(stake.global_position)
	if ctx != null and ctx.run != null and not ctx.run.companion.is_empty() and ctx.player != null:
		nodes.append(ctx.player.ball_position() + Vector3.UP * 1.1)
	return nodes


# The body on the hook, if it is one to hit. A hanging load, a mast, a stake or a valve only holds the line.
func _hooked_foe() -> Node3D:
	var body = ctx.player.kit.anchor_body
	return body if DamageDoor.takes_blows(body) and not body.is_in_group(Augments.WORLD_ANCHOR_GROUP) else null


func _pick_pack_relay_target(origin: Vector3, reach: float, enemies: Array) -> Node3D:
	var reach2 := reach * reach
	if ctx != null and ctx.player != null and ctx.player.get("kit") != null:
		var hooked := _hooked_foe()
		if hooked != null and not DamageDoor.dead(hooked):
			if hooked.global_position.distance_squared_to(origin) <= reach2 * 2.25:
				return hooked
	var best: Node3D = null
	var best_d2 := reach2
	for enemy in enemies:
		if DamageDoor.dead(enemy):
			continue
		var d2: float = (enemy as Node3D).global_position.distance_squared_to(origin)
		if d2 <= best_d2:
			best_d2 = d2
			best = enemy as Node3D
	return best


func _step_pack_relay(enemies: Array) -> void:
	if ctx == null or not ctx.flow.in_play() or _clock < _pack_relay_ready_at:
		return
	if not _synergy_live("pack_relay") and not _evolution_live("command_grid"):
		return
	var nodes := _collect_pack_relay_nodes()
	if nodes.is_empty():
		return
	_pack_relay_ready_at = _clock + PACK_RELAY_COOLDOWN_S
	trigger_pack_relay(nodes[0], "cadence", enemies)


func trigger_pack_relay(origin: Vector3, trigger_kind := "relay", enemies: Array = []) -> int:
	if ctx == null or ctx.player == null:
		return 0
	var has_relay := _synergy_live("pack_relay")
	var has_grid := _evolution_live("command_grid")
	if not has_relay and not has_grid:
		return 0
	if not _begin_w52_proc():
		return 0
	var overclock_s := float(Synergies.ROWS["pack_relay"]["dials"]["relay_overclock_s"])
	_post_buff("pack_relay_overclock", {
		"icon": "chain",
		"tone": Palette.AMBER,
		"kind": BuffLedger.KIND_TIMER,
		"duration_s": overclock_s,
		"left_s": overclock_s,
	})
	if ally_husks != null:
		ally_husks.share_overclock(overclock_s, has_grid)
	if not _sentry.is_empty():
		_sentry["next"] = minf(float(_sentry.get("next", 0.0)), 0.15)
	if sticky != null:
		for charge in sticky.charges:
			if charge is Dictionary:
				charge["relay_overclock"] = true
	if ctx.run != null and not ctx.run.companion.is_empty():
		assist_charge = minf(Companion.ASSIST_FULL, assist_charge + 0.35)
	var nodes := _collect_pack_relay_nodes()
	if nodes.is_empty():
		nodes.append(origin)
	var pool: Array = enemies if not enemies.is_empty() else _enemies_pool()
	var reach := COMMAND_GRID_RANGE if has_grid else PACK_RELAY_RANGE
	var target := _pick_pack_relay_target(origin, reach, pool)
	var hits := 0
	if target != null:
		var max_nodes := COMMAND_GRID_MAX_NODES if has_grid else PACK_RELAY_MAX_NODES
		var used := mini(nodes.size(), max_nodes)
		var dial_mult := float(Synergies.ROWS["pack_relay"]["dials"]["relay_tether_mult"])
		var per_node := 0.35 if has_grid else 0.25
		var scale_mult := minf(2.4, 1.0 + per_node * float(maxi(0, used - 1)))
		var tether_dmg := PACK_RELAY_TETHER_DAMAGE * dial_mult * scale_mult * heft()
		for i in used:
			effects.arc(nodes[i] + Vector3.UP * 0.9, target.global_position + Vector3.UP * 0.8, Palette.AMBER)
		deal_proc_hit(target, SYNERGY, tether_dmg, target.global_position - origin, 5.0, "", "item_proc", "proc")
		hits += 1
		if has_grid:
			var hop_best: Node3D = null
			var hop_d2 := 100.0
			for other in pool:
				if other == target or DamageDoor.dead(other):
					continue
				var d2: float = (other as Node3D).global_position.distance_squared_to(target.global_position)
				if d2 <= hop_d2:
					hop_d2 = d2
					hop_best = other as Node3D
			if hop_best != null:
				effects.arc(target.global_position + Vector3.UP * 0.8, hop_best.global_position + Vector3.UP * 0.8, Palette.ARC)
				deal_proc_hit(hop_best, SYNERGY, tether_dmg * 0.70, hop_best.global_position - target.global_position, 4.0, "", "item_proc", "proc")
				hits += 1
	if ctx.build != null:
		ctx.build.fire_synergy("pack_relay", null, origin)
	_note_w52_proc("command_grid" if has_grid else "pack_relay", {
		"trigger": trigger_kind, "nodes": nodes.size(), "hits": hits, "at": origin,
	})
	_end_w52_proc()
	return hits


func _on_environment_baited_kill(enemy_pos: Vector3, cause: String) -> void:
	if ctx == null or ctx.flow == null or not ctx.flow.in_play():
		return
	var redline = ctx.player.get("redline") if ctx.player != null else null
	var redline_live: bool = redline != null and redline.has_method("on") and bool(redline.on())
	var has_vent := _synergy_live("slag_vent")
	var has_relay := _synergy_live("pack_relay")
	var has_syn: bool = ctx.build != null and not ctx.build.sheet.synergies.is_empty()
	if not redline_live and not has_syn:
		return
	if not _begin_w52_proc():
		return
	_refund_boost_cooldown(0.35, true)
	if redline_live and not redline.redline():
		redline.skim(Redline.SKIM_MIN_TIER, enemy_pos)
	if has_relay and ally_husks != null:
		ally_husks.share_overclock(AllyHusk.OVERCLOCK_SECONDS, _evolution_live("command_grid"))
	var dmg := BAITED_KILL_DAMAGE * heft() * (1.50 if (has_vent or has_relay) else 1.0)
	var r2 := BAITED_KILL_RADIUS * BAITED_KILL_RADIUS
	var hits := 0
	var candidates := spatial_hash.query_radius(enemy_pos, BAITED_KILL_RADIUS, 0.5) if spatial_hash.size() > 0 else _enemies_pool()
	for enemy in candidates:
		if DamageDoor.dead(enemy):
			continue
		if enemy.global_position.distance_squared_to(enemy_pos) > r2:
			continue
		if has_vent:
			_heat(enemy, enemy.global_position)
		deal_proc_hit(enemy, SYNERGY, dmg, enemy.global_position - enemy_pos, 9.0, "", "item_proc", "proc")
		hits += 1
		if hits >= MAX_BAITED_KILL_TARGETS:
			break
	effects.ring(enemy_pos, BAITED_KILL_RADIUS, Palette.AMBER)
	if ctx.player != null:
		effects.arc(enemy_pos + Vector3.UP * 0.8, ctx.player.ball_position() + Vector3.UP * 0.6, Palette.AMBER)
	var audio = _h1_audio()
	if audio != null:
		audio.play_at("baited_kill_refund", enemy_pos, -2.0, 1.15, "SFX", "crit_ping")
	_note_w52_proc("environment_baited_kill", {"cause": cause, "at": enemy_pos, "hits": hits, "damage": dmg})
	_end_w52_proc()

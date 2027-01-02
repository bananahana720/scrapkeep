extends Node3D

const BallStep := preload("res://src/movement/ball_step.gd")
const InPieces := preload("res://src/core/in_pieces.gd")
const GroundRoom := preload("res://src/world/ground_room.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const IndustrialKit := preload("res://src/world/park/industrial_kit.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Heavy := preload("res://src/core/heavy.gd")
const AlphaDefs := preload("res://src/core/alpha_defs.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const ActivityView := preload("res://src/world/activity_view.gd")
const MonsoonRunoff := preload("res://src/world/monsoon_runoff.gd")
const Companion := preload("res://src/core/companion.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Cards := preload("res://src/world/director_cards.gd")
const HoldRelay := preload("res://src/world/hold_relay.gd")
const RelayStake := preload("res://src/world/relay_stake.gd")
const SurvivalCount := preload("res://src/world/survival_count.gd")
const Interact := preload("res://src/world/interact.gd")
const ItemGen := preload("res://src/build/item_gen.gd")
const OddsReadout := preload("res://src/build/odds_readout.gd")
const Palette := preload("res://src/core/palette.gd")
const Worlds := preload("res://src/core/worlds.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const Parts := preload("res://src/build/parts.gd")
const PartFlight := preload("res://src/build/part_flight.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const ParkGraph := preload("res://src/world/park/park_graph.gd")
const StocktakeDress := preload("res://src/world/stocktake_dress.gd")
const PocketFog := preload("res://src/world/events/pocket_fog.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const StakeDevices := preload("res://src/world/stake_devices.gd")
const PocketDraw := preload("res://src/world/pockets/pocket_draw.gd")
const SideEnds := preload("res://src/world/side_ends.gd")
const PocketLibrary := preload("res://src/world/pockets/pocket_library.gd")
const Secrets := preload("res://src/core/secrets.gd")
const PilotStory := preload("res://src/core/pilot_story.gd")
const AmbushAltar := preload("res://src/world/ambush_altar.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const LensRoom := preload("res://src/world/lens_room.gd")
const CrackedCache := preload("res://src/world/cracked_cache.gd")
const SecretFronts := preload("res://src/world/secret_fronts.gd")
const FindKit := preload("res://src/world/find_kit.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const BoostLock := preload("res://src/world/boost_lock.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const WorldFxAnchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const StageModifier := preload("res://src/world/events/stage_modifier.gd")
const ShiftVariants := preload("res://src/core/shift_variants.gd")
const SurgeCourse := preload("res://src/world/surge_course.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const PlaceBus := preload("res://src/core/place_bus.gd")
# How far outside the wing of a trough's mouth its sign stands.
const SIGN_BESIDE_M := 2.5
const EventDirector := preload("res://src/world/event_director.gd")
const EnemyCampBodies := preload("res://src/world/enemy_camp_bodies.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const ParkTerrain := preload("res://src/world/park/park_terrain.gd")

signal sluice_opened(row_id: String)
signal sluice_closed(row_id: String)

const OUTPOST_WARNING := 0.75
const OUTPOST_CLEARANCE := 3.0
const PAY_RARITIES := ["common", "rare"]
const PAY_SCRAP := 180
const POCKET_KIT := "res://assets/models/world_one/pocket_kit.glb"
const POCKET_PARTS := ["PocketBlock", "PocketPost"]
const POCKET_BLOCK := Vector3(4.0, 3.0, 4.0)
const SITE_VIEW_END_M := 420.0
const PROP_VIEW_END_M := 360.0
const VIEW_MARGIN_M := 30.0
const RULES := {
	"trade_risk": {"starts": "none", "ring": 6.0, "finishes": "trade", "pay": {"scrap": 0, "rarities": [], "source": "trade_risk", "where": "device"}, "cue": {"view": "cracked_cache"}},
	"trade_safe": {"starts": "none", "ring": 6.0, "finishes": "trade", "pay": {"scrap": 0, "rarities": [], "source": "trade_safe", "where": "device"}, "cue": {"view": "cracked_cache"}},
	"curse": {"starts": "none", "ring": 6.0, "finishes": "trade", "pay": {"scrap": 0, "rarities": [], "source": "curse", "where": "device"}, "cue": {"view": "cracked_cache"}},
	"sacrifice": {"starts": "none", "ring": 6.0, "finishes": "trade", "pay": {"scrap": 0, "rarities": [], "source": "sacrifice", "where": "device"}, "cue": {"view": "cracked_cache"}},
	"movement_course": {
		"starts": "ring", "ring": 8.0, "finishes": "course", "bundle": ["course", "chest"],
		"cue": {"view": "surge_run", "word": "Course", "telegraph": "event_announced", "clear": "event_ended", "pay": "reward_chosen"},
		"pay": {"scrap": PAY_SCRAP, "rarities": ["common"], "tier": 1, "parts": 1, "source": "pocket_course", "where": "stand"},
	},
	"arena": {
		"starts": "ring", "ring": 8.0, "finishes": "arena", "pack": ["chaser", "chaser", "lobber"], "bundle": ["spawners", "hazard", "heal", "chest"],
		"cue": {"view": "enemy_camp", "word": "Arena", "telegraph": "event_announced", "clear": "event_ended", "pay": "reward_chosen"},
		"pay": {"scrap": PAY_SCRAP, "rarities": ["rare"], "tier": 2, "parts": 1, "source": "pocket_arena", "where": "stand"},
	},
	"elite_arena": {
		"starts": "ring", "ring": 8.0, "finishes": "elite", "pack": ["chaser", "lobber", "miniboss"], "bundle": ["elite", "spawners", "hazard", "heal", "chest"],
		"cue": {"view": "hauler_bounty", "word": "Elite arena", "telegraph": "event_announced", "clear": "event_ended", "pay": "reward_chosen"},
		"pay": {"scrap": PAY_SCRAP, "rarities": ["rare"], "tier": 3, "parts": 2, "source": "pocket_elite", "where": "stand"},
	},
	"objective_limit": {
		"starts": "ring", "ring": 8.0, "finishes": "timed_pickup", "limit_ticks": 600, "bundle": ["timed_pickup", "chest"],
		"cue": {"view": "cracked_cache", "word": "Pickup course", "telegraph": "event_announced", "clear": "event_ended", "pay": "reward_chosen"},
		"pay": {"scrap": PAY_SCRAP, "rarities": ["rare"], "tier": 4, "parts": 3, "source": "pocket_objective", "where": "stand"},
	},
	"round_arena": {
		"starts": "ring", "ring": 8.0, "finishes": "rounds", "rounds": 3, "base": 12.0, "step": 6.0, "difficulty_cap": 3.0, "enemy_credit": 6.0,
		"elements": ["chaser", "lobber", "plated_brute"], "bundle": ["spawners", "hazard", "safe_zone", "heal", "round_chests"],
		"cue": {"view": "enemy_camp", "word": "Round arena", "telegraph": "event_announced", "clear": "event_ended", "pay": "reward_chosen"},
		"pay": {"scrap": PAY_SCRAP, "rarities": ["rare"], "tier": 2, "parts": 1, "source": "pocket_round", "where": "safe_zone"},
	},
	"ambush": {
		"starts": "ring", "ring": 8.0, "finishes": "waves", "waves": [["chaser"], ["chaser", "lobber", "chaser"], ["chaser", "lobber", "chaser", "lobber", "chaser"]],
		"bundle": ["spawners", "hazard", "heal", "chest"],
		"cue": {"view": "ambush_altar", "word": "Ambush", "telegraph": "event_announced", "clear": "event_ended", "pay": "reward_chosen"},
		"pay": {"scrap": PAY_SCRAP, "rarities": ["rare"], "tier": 2, "parts": 1, "source": "pocket_ambush", "where": "stand"},
	},
	"scattered_marks": {
		"starts": "none", "ring": 8.0, "finishes": "marks", "bundle": ["marks", "chest"],
		"cue": {"view": "cracked_cache", "word": "Scattered marks", "telegraph": "event_announced", "clear": "event_ended", "pay": "reward_chosen"},
		"pay": {"scrap": PAY_SCRAP, "rarities": ["rare"], "tier": 2, "parts": 1, "source": "pocket_marks", "where": "stand"},
	},
	"enemy_camp": {
		"starts": "ring", "ring": 8.0, "pack": ["chaser", "chaser", "chaser"], "finishes": "pack_dead",
		"pay": {"scrap": PAY_SCRAP, "rarities": ["common"], "cogs": 240, "reward_kind": "starter",
			"held_by": "Enemy outpost", "held_do": "Smash it for a part",
			"fallback_rarities": ["common"], "source": "activity_camp", "where": "camp"},
		"comes_m": 6.0,
	},
	"ambush_altar": {
		"starts": "ring", "ring": 8.0, "pack": ["chaser", "chaser", "lobber"], "finishes": "pack_dead",
		"pay": {"scrap": PAY_SCRAP, "rarities": PAY_RARITIES, "cogs": 140, "reward_kind": "curse", "curse": 1,
			"fallback_rarities": ["rare"], "source": "activity_ambush", "where": "altar"},
	},
	"cracked_cache": {
		"starts": "none", "ring": 5.0, "finishes": "wall_broken", "face": Vector2(0.0, -1.0),
		"pay": {"scrap": PAY_SCRAP, "rarities": PAY_RARITIES, "source": "activity_cache", "where": "pedestal"},
		"refused": {"worlds": [1], "floor": 0.4, "gap_s": 3.0},
	},
	"hold_the_relay": {
		"starts": "ring", "ring": HoldRelay.RULE["radius"], "finishes": "relay", "pack": ["chaser", "chaser", "lobber"],
		"waves": 3, "wave_s": 6.0, "pack_gap_s": 0.5, "miniboss_at": 0.35, "miniboss_step": 0.12,
		"stay_s": 2.5, "post_out": 26.0, "retry_s": 12.0, "budget": {"start": 6, "per_class": 1, "per_world": 2, "cap": 12},
		"pay": {"scrap": PAY_SCRAP, "rarities": PAY_RARITIES, "cogs": 150, "reward_kind": "maker", "maker_policy": "target",
			"fallback_rarities": PAY_RARITIES, "source": "activity_relay", "where": "relay"},
	},
	"stocktake_yard": {
		"starts": "ring", "ring": 40.0, "finishes": "count", "pack": [], "form": "yard", "arrive_s": 0.4, "out_s": 4.0,
		"pay_ahead_m": 12.0, "pay": {"scrap": 0, "rarities": [], "source": "activity_yard", "where": "gate"},
		"cue": {"view": "hauler_bounty", "word": "Stocktake"},
	},
	"stocktake_muster": {
		"starts": "ring", "ring": 24.0, "finishes": "count", "pack": [], "form": "muster", "arrive_s": 0.4, "out_s": 4.0,
		"one_in": 3, "call_m": 100.0, "siren_s": 6.0,
		"pay_ahead_m": 12.0, "pay": {"scrap": 0, "rarities": [], "source": "activity_yard", "where": "gate"},
		"cue": {"view": "hauler_bounty", "word": "Stocktake"},
	},
	"surge_run": {
		"starts": "ring", "ring": 7.0, "finishes": "surge", "fallback_s": 10.0, "retry_s": 12.0,
		"pay": {"scrap": PAY_SCRAP, "rarities": PAY_RARITIES, "cogs": 160, "reward_kind": "movement", "speed_bonus": 100,
			"fallback_rarities": PAY_RARITIES, "source": "activity_surge", "where": "ball"},
	},
	"hauler_bounty": {
		"starts": "near_or_hit", "ring": 4.0, "wake": 30.0, "leash": 40.0, "return_speed": 9.0, "kind": "plated_brute",
		"finishes": "brute_dead",
		"pay": {"scrap": PAY_SCRAP, "rarities": PAY_RARITIES, "cogs": 120, "reward_kind": "offense",
			"fallback_rarities": ["rare"], "source": "activity_bounty", "where": "fall"},
	},
}

# A part is taken this close to it. A rule with "comes_m" sends its part to a ball that is as near as that.
const PICKUP_REACH := 1.7
const PICKUP_HEIGHT := 3.0
const RING_RISE_M := 10.0
const RING_SLOPE := 0.45
const SITE_PAD_M := 20.0
const RING_MIN_RUN_M := 6.0
const MUSTER_WAIT_S := 20.0
const MUSTER_CHECK_S := 0.2
# A landing this late gets a second, shorter call first.
const MUSTER_LATE_S := 2.0
const MUSTER_RECALL_S := 1.5
const MUSTER_ROOM_M := 6.0
# A ball a little off free ground gets its ring at the nearest free place that still holds it, looked for this often.
const MUSTER_SEEK_S := 0.1
const MUSTER_NEAR_M := [9.0, 18.0]
# With no such place for this long, one a short roll away will do.
const MUSTER_WIDEN_S := 0.4
const MUSTER_WIDE_M := [9.0, 18.0, 27.0, 36.0]
const MUSTER_SIDES := 12
# The middle of a ring, where the player drives, holds nothing solid this far out.
const MUSTER_PATH_M := 12.0
# The room a machine needs where it lands.
const MACHINE_ROOM_M := 2.5
const MUSTER_ROLLS_MPS := 0.5
const CONTRAPTION_M := 6.0
const SURVIVAL_KINDS := ["stocktake_yard", "stocktake_muster"]
const RING_HEIGHT := 8.0
const BRUTE_DROP := 2.4
const RIM_STEP_M := 0.5
const CRATE_IN_M := 4.0
const SPAWN_CLEARANCE := 2.4
const PACK_TURN := PI / 6.0

const WALL_HALF_W := 6.0
const WALL_DEPTH := 8.0
const WALL_HEIGHT := 6.0
const WALL_SINK := 3.0
const WALL_REACH := 3.0
const WALL_CONTACT := 1.2
const SLAM_REACH := 7.0
const SLAM_MIN_PER_CRUISE := 1.0
const RAM_MIN_PER_CRUISE := 0.85
# A cache whose row bars it with "blazing" opens for a boost and for nothing else, at whatever speed the ball then comes
# (boost_lock.gd says which boost counts). Speed cannot tell the two apart, because a slope brings a plain roll as fast
# as a boosted one. Its walls give way to any other ball: they start down GATE_LEAD_S before the ball is there.
const BOOST_BAR := "blazing"
const GATE_LEAD_S := 0.2
const GATE_LEAD_MS := 0.3
# A ball that comes to a cache for a boost without one hears the lock rattle this early, while the cage is still in view.
const RATTLE_LEAD_S := 0.6
# A ball farther off than this, and than it rolls in FAR_S on top, can not touch, open or rattle a cache in this step.
const FAR_M := 30.0
const FAR_S := 1.3
# A cache has no roof, so a ball can drop in over its walls. It lets that ball out: the walls in its lane sink and
# stay down until the ball is GATE_CLEAR_M past them, then rise again with the part still sealed in. A rising wall
# sinks again only for a ball within GATE_BACK_M, so one that waits at the edge does not make it bob.
const GATE_SINK_M := WALL_HEIGHT + WALL_SINK
const GATE_DROP_S := 0.12
const GATE_RISE_S := 0.45
const GATE_CLEAR_M := 1.6
const GATE_BACK_M := 1.1
const GATE_CLUNK := "warden_gate_clunk"
const GATE_GRIND := "ride_rolling_metal"
const GATE_DOWN_PITCH := 1.2
const GATE_SHUT_PITCH := 0.7
const LOCK_RATTLE := "reveal_clank"
const LOCK_PITCH := 0.8
const PEDESTAL_BACK := 4.0
# The front wall's relief stands out this far.
const CACHE_FACE_Z := 0.68
# A ball rolls through the doorway of a cache for a boost, so its sign stands this far beside the middle.
const CACHE_SIGN_X := 11.0
const CACHE_LANE_OFFSET := 6.0
const ROOM_LOG_HEIGHT := 4.5
const ROOM_LOG_WIDTH_PX := 1240.0
const ROOM_BOARD_SIZE := Vector2(7.0, 1.5)
const ROOM_TALLY_AT := Vector3(3.6, 1.3, 0.52)
const ROOM_TALLY_STROKE := Vector2(0.14, 1.1)
const ROOM_GLOVE_AT := Vector3(2.3, 2.3, 0.5)
const ROOM_GLOVE_SCALE := 1.6
const CACHE_FIRED_GLOW := {"energy": 0.45, "fade_s": 1.1}
const FIND_SEEP_STREAKS := [Vector3(-2.6, 0.4, 0.5), Vector3(-1.9, 0.1, 0.3), Vector3(2.2, 0.6, 0.4)]
const FIND_AERIAL_M := 3.2
const DOOR_CLOCK_M := 1.6
static var _find_wet: StandardMaterial3D

const AT_HAND_M := 80.0
const LET_GO_M := 100.0

var ctx
var sites: Array = []
var job_pays := Callable()
var _keep_map
var _keep_rows: Array = []
var _piece_paid := false
# Whose piece the jobs of this object pay: the lockers behind a valve or a wall share the one of the park.
var piece_owner = null
var _pending_stage := false
var _wire_waiting := {}
var _elite_arrivals := 0
var _graph
var _graph_map := ""
var _draw_layout := {}
var _draw_map := ""
var stage_modifier := {}
var _mark_pools := {}
var _prep := {}
static var _shared_graphs := {}
var last_entry_usec := 0
var last_entry_steps := PackedStringArray()
var _ahead := {}
var _site_parent: Node = null
const AHEAD_PLAN_TICKS := 2
const SITE_BUILD_SLICE_USEC := 2000
var last_ahead_plan_usec := 0
var last_ahead_steps := PackedStringArray()
var last_entry_adopted := 0
var _holders: Array = []
var wards: Array = []
# The jobs of this park that were built and found their state.
var _stood := {}
var plates: Array = []
var _pending_entries: Array = []
var _housing_props: Array[Node3D] = []
var _pending_wards: Array = []
var _pending_plates: Array = []
var _pending_bounties: Array = []
var _pending_guests: Array = []
var _entry_skip_frame := -1
var _last_ahead_frame := -1
var _ahead_frame_usec := 0
const AHEAD_FRAME_BUDGET_USEC := 8000
var _loading_glbs: Array[String] = []
var _pending_stage_id := -1
# The tick of the last kick off a wall. It says "dashed" like a boost, but no key made it.
var _kick_tick := -1
static var _interior_block: StandardMaterial3D
static var _wall: PhysicsMaterial
var _owns_shared := false

const POCKET_HEAL_SHARE := 0.15
const POCKET_FOG_SIZE := Vector3(32, 8, 32)
const POCKET_SAFE_M := 4.0
const POCKET_DAMAGE_PER_S := 8.0
const MARK_SPACING_M := 80.0
const MARK_POOL_SIZE := 16
const RELAY_SLEEP := 4.0
const RELAY_PROGRESS_STEP := 0.01
const SURGE_WORDS := {
	"open": "Head gate: wheel turning. Stay ahead of the water.",
	"won": "Head gate log: wheel shut. One ball through, flume dry.",
	"lost": "Head gate: winding the wheel back.",
}


class Site extends Node3D:
	var id := ""
	var row_id := ""
	var rule := {}
	var view
	var stakes: Label
	var done := false
	var started := false
	var pack: Array = []
	var brute
	var wall: Node3D
	var back_wall: StaticBody3D
	var gate_down := 0.0
	var gate_layers := {}
	var gate_rising := false
	var lock: BoostLock
	var was_ahead := 0.0
	# Where the ball was last while it was too far off for the cache to look at it. INF: it is looked at.
	var far_ball := Vector3.INF
	var shell: MeshInstance3D
	var pedestal := Vector3.ZERO
	var pending_drop := Vector3.INF
	var pickup: Node3D
	var pickup_part := ""
	var pickup_parts: Array = []
	var reward_parts: Array = []
	var cap: Node3D
	var pickup_taken := false
	var double_cogs := false
	var inside_pickup := true
	var pickup_ball := Vector3.INF
	var fired_glow: StandardMaterial3D
	var hazards: Array = []
	var fog
	var graph
	var targets: Array = []
	var target_views: Array = []
	var taken := {}
	var marks_taken := 0
	var crew_left := false
	var next_target := 0
	var ticks := 0
	var failed := false
	var heal_paid := false
	var difficulty := 1.0
	var refused_frame := -1
	var round := 0
	var round_elements: Array = []
	var round_credits := 0.0
	var round_payments := 0
	var round_rewards: Array = []
	var awaiting_round := false
	var wave := 0
	var spawn_positions: Array = []
	var drawn := false
	var interior := {}
	var interior_collision_ready := false
	var trade := {}
	var trade_devices: Array = []
	var bounty_active := false
	var trade_sign: Label3D
	var price_mask := -1
	var footprint := POCKET_FOG_SIZE
	var relay
	var stake_post: Node3D
	var relay_credit := 0.0
	var relay_wave_s := 0.0
	var relay_gap_s := 0.0
	var relay_wave_left := 0
	var relay_shown := -1.0
	var relay_cooldown := 0.0
	var relay_stay := 0.0
	var minibosses_sent := 0
	var minibosses: Array = []
	var course
	var surge_row := ""
	var surge_live := false
	var camp_piece_id := ""
	var camp_broken := false
	var warning_left := -1.0
	var crew_exits: Array[Vector3] = []
	var crew_forward := Vector3.ZERO
	var camp_enemy_kind := ""
	var surge_wait := 0.0
	var surge_shown := -1.0
	var yard
	var yard_owed: Array = []
	var yard_wait := 0.0
	var yard_out := 0.0
	var yard_may_bank := false
	var yard_called := false
	var yard_siren := -1.0
	var yard_recall := -1.0
	var yard_seeks := 0
	var yard_stood := false
	var yard_check_wait := 0.0
	var yard_checks := 0
	var yard_dress
	var yard_mast: Node3D
	# Its name in the list of what the park has given.
	var given_id := ""

	func _exit_tree() -> void:
		for enemy in pack + minibosses:
			if is_instance_valid(enemy):
				enemy.queue_free()
		if is_instance_valid(yard_mast):
			yard_mast.queue_free()


class MendWard extends Node3D:
	const RING_M := 5.0
	const GUARD_M := 9.0
	const CHARGE_S := 8.0
	const DRAIN := 0.5
	const HEAL_SHARE := 0.4
	const PACK := ["chaser", "chaser", "lobber"]

	var ward_id := ""
	var charge := 0.0
	var woke := false
	var paid := false
	var guard: Array = []
	var fill: MeshInstance3D

	func step(delta: float, inside: bool) -> String:
		if paid:
			return ""
		if not woke:
			if not inside:
				return ""
			woke = true
			return "wake"
		if guard.is_empty():
			return ""
		charge = clampf(charge + (delta if inside else -delta * DRAIN), 0.0, CHARGE_S)
		if charge < CHARGE_S:
			return ""
		paid = true
		return "mend"

	func share() -> float:
		return charge / CHARGE_S

	func _exit_tree() -> void:
		for enemy in guard:
			if is_instance_valid(enemy):
				enemy.queue_free()


class LorePlate extends Node3D:
	const REACH_M := 2.6
	const HEIGHT_M := 3.0
	const BELOW_M := 0.25

	var note := ""
	var read := false
	var seated := false
	var reseat := false
	var at := Vector2.ZERO
	var face: MeshInstance3D

	func touch() -> bool:
		if read:
			return false
		read = true
		return true


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	_owns_shared = true
	name = "Activities"
	ctx.events.stage_entered.connect(_on_stage_entered)
	ctx.events.stage_content_cleared.connect(func(_reason: String):
		clear()
		_drop_ahead())
	ctx.events.launched.connect(_on_launched)
	ctx.events.flow_changed.connect(_on_flow_changed)
	if ctx.terrain != null and ctx.terrain.has_signal("surface_changed"):
		ctx.terrain.surface_changed.connect(_on_surface_changed)
	ctx.events.boosted.connect(func(_dir: Vector3): _boost_locks())
	ctx.events.vault_kicked.connect(func(_at: Vector3, _speed: float): _kick_tick = Engine.get_physics_frames())
	ctx.events.dashed.connect(func(_dir: Vector3):
		if Engine.get_physics_frames() != _kick_tick:
			_boost_locks())
	ctx.events.slammed.connect(func(at: Vector3, strength: float, _flatness: float): _slammed(at, strength))
	ctx.events.world_fact.connect(_on_world_fact)
	ctx.events.player_died.connect(_forfeit_yards)
	ctx.events.warden_engaged.connect(func(_stage: int): _step_back())
	if _given() != null:
		_given().keep("jobs", _under_way)
	Palette.look_texture("rusted-salvaged-plate-worn", true)
	BakeLook.ramp()
	_prepare_stage(1)
	if ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds():
		_prefetch_activity_glbs()


func _exit_tree() -> void:
	for path: String in _loading_glbs:
		BackgroundLoads.drop(path)
	_loading_glbs.clear()
	StageReaper.flush(self)
	for id in _prep:
		_settle(id)
	if not _owns_shared:
		return
	load("res://src/world/director.gd").release_parks()
	load("res://src/presentation/set_dressing.gd").release_shared()
	load("res://src/presentation/park_props.gd").release_shared()
	_interior_block = null
	_wall = null


func _settle(id: String) -> void:
	if not _prep.has(id) or not _prep[id].has("task"):
		return
	WorkerThreadPool.wait_for_task_completion(_prep[id].task)
	var done: Dictionary = _prep[id].out
	_adopt_graph(graph_path(id), done.graph)
	_prep[id] = {"pool": done.pool, "layout": done.layout, "worker_layout": not done.layout.is_empty()}


## Reads on a worker what the entry of this park asks for, ahead of it.
func prepare_park(stage: int) -> void:
	_prepare_stage(stage)


func _prepare_stage(stage_number: int) -> void:
	var terrain = ctx.terrain
	if terrain == null or not "maps" in terrain or not terrain.has_method("map_for"):
		return
	if stage_number >= 1 and stage_number <= terrain.maps.size():
		_prepare_map(terrain.map_for(stage_number))


static func graph_path(map_id: String) -> String:
	return "res://assets/park/%s/graph.bin" % map_id


static func shared_graph(path: String) -> Variant:
	if not _shared_graphs.has(path):
		_shared_graphs[path] = ParkGraph.read(path) if FileAccess.file_exists(path) else null
	return _shared_graphs[path]


static func _adopt_graph(path: String, graph) -> void:
	if graph == null:
		return
	var played: ParkGraph = _shared_graphs.get(path)
	if played == null:
		_shared_graphs[path] = graph
	else:
		# Somebody read the park before the worker was done, and holds on to that reading.
		SideEnds.hand_over(graph, played)


func _prepare_map(map) -> void:
	if map == null or not "park" in map or map.park.is_empty():
		return
	var id := String(map.park.map)
	if _prep.has(id):
		return
	var rows := map_rows(map)
	var out := {}
	var path := graph_path(id)
	_prep[id] = {"task": WorkerThreadPool.add_task(_prepare_data_task.bind(path, rows, true, out), false, "activities prep " + id), "out": out}
	load("res://src/world/director.gd").prepare_park(id)


# The part of a map that the background preparation works on, as a copy of its own.
static func map_rows(map) -> Dictionary:
	return {"park": map.park.duplicate(true), "activity_sites": map.activity_sites.duplicate(true), "play_rect": map.play_rect, "scrap_trail": map.scrap_trail.duplicate(true)}


static func _prepare_data_task(path: String, rows: Dictionary, layout: bool, out: Dictionary) -> void:
	out.merge(prepare_data(path, rows, layout))


static func prepare_data(path: String, map, layout: bool) -> Dictionary:
	var graph = ParkGraph.read(path) if FileAccess.file_exists(path) else null
	if not is_instance_valid(graph):
		return {"graph": null, "pool": PackedInt32Array(), "layout": {}}
	if int(graph.zone_count()) > 0:
		graph.zone_nodes(0)
		var _ends := SideEnds.of(graph)
	return {"graph": graph, "pool": TradePockets.candidates(graph, map), "layout": PocketDraw.prepare_world(graph, map) if layout else {}}


func _entry_data(map) -> Dictionary:
	var id := String(map.park.map)
	_settle(id)
	var graph = shared_graph(graph_path(id))
	if not _prep.has(id):
		_prep[id] = {"pool": TradePockets.candidates(graph, map) if graph != null else PackedInt32Array(), "layout": {}}
		# Nobody made this park ready: the slow search belongs to its entry, not to the ball already rolling.
		var read: ParkGraph = graph
		if read != null and read.zone_count() > 0:
			var _ends := SideEnds.of(read)
	return _prep[id]


func _on_stage_entered(_stage: int, retry: bool) -> void:
	var started := Time.get_ticks_usec()
	last_entry_steps = PackedStringArray()
	_enter_stage(retry)
	last_entry_usec = Time.get_ticks_usec() - started


func _enter_stage(retry: bool) -> void:
	var cleared := Time.get_ticks_usec()
	clear()
	last_entry_steps.append("clear %.1f" % ((Time.get_ticks_usec() - cleared) / 1000.0))
	_elite_arrivals = 0
	stage_modifier = {}
	last_entry_adopted = 0
	_site_parent = null
	if not retry:
		_piece_paid = _given() != null and _given().taken(ParkGiven.COMPANION_PIECE)
	elif _piece_paid and _given() != null:
		_given().take(ParkGiven.COMPANION_PIECE)
	var map = ctx.terrain.map()
	var entry_data := _use_map(map)
	if "stage" in ctx.terrain:
		_prepare_stage(int(ctx.terrain.stage) + 1)
	if not "activity_sites" in map:
		_drop_ahead()
		StageModifier.set_air({})
		return
	var plan := {"sites": [], "modifier": {}}
	_plan(map, entry_data, plan)
	InPieces.then(func(): _begin_sites(plan, map, retry))


func _begin_sites(plan: Dictionary, map, retry: bool) -> void:
	stage_modifier = plan.modifier
	var ahead := {}
	if not retry and int(_ahead.get("stage", 0)) == ctx.run.stage and not _ahead.plan.is_empty():
		ahead = _ahead
		_ahead = {}
	else:
		_drop_ahead()
	_settle_glbs()
	_pending_stage_id = ctx.run.stage
	for i in plan.sites.size():
		InPieces.then(func(): _enter_site(ahead, i, plan.sites[i]))
	InPieces.then(func(): _end_entry(ahead, map))


func _enter_site(ahead: Dictionary, i: int, entry: Dictionary) -> void:
	var site: Site = _adopt(ahead, i, entry)
	if site == null:
		site = _build_entry(entry, stage_modifier)
	else:
		_arm(site)
		last_entry_adopted += 1
	_attach_stage_site(site, entry)


func _end_entry(ahead: Dictionary, map) -> void:
	if not ahead.is_empty():
		_uncover(ahead)
	if _graph_map != "":
		InPieces.then(func(): _build_wards_and_plates(map))
		InPieces.then(func(): _build_housing_props())
	StageModifier.set_air(stage_modifier)
	InPieces.then(func(): _pending_stage = true)


# Prebuilding a site during flight must not register a body in the outgoing park.
func _attach_stage_site(site: Site, entry: Dictionary) -> void:
	sites.append(site)
	site.given_id = site_given_id(entry)
	if site.id == "enemy_camp":
		if entry.spec.has("home"):
			# This job pays for the existing machine. Its workers belong to the home.
			site.camp_piece_id = "camp_" + String(entry.spec.home)
			site.camp_enemy_kind = site.rule.pack[0]
			site.started = true
		else:
			_host_camp_machine(site)
	if entry.spec.get("runoff", false):
		var runoff := MonsoonRunoff.new()
		site.add_child(runoff)
		runoff.setup(ctx)
	if site.has_meta("pending_guest_pilot"):
		_pending_guests.append({"site": site, "info": site.get_meta("pending_guest_pilot")})
		site.remove_meta("pending_guest_pilot")
	_stand_as_left(site)


# The name of a job in the list of what its park has given: its row in the park's data. A place that has no row of its
# own is named by its kind and the spot the data gives it.
static func site_given_id(entry: Dictionary) -> String:
	var spec: Dictionary = entry.spec
	var spot := "%d_%d" % [roundi(entry.at.x), roundi(entry.at.y)]
	for key in ["row", "home", "secret"]:
		if String(spec.get(key, "")) != "":
			return "site/%s/%s/%s" % [entry.id, spec[key], spot]
	return "site/%s/%s" % [entry.id, spot]


func _given() -> Variant:
	return ctx.get("given") if ctx != null else null


# Marks a job as over, with what still lies there: `parts` waits at `at` until it is `paid`.
func _remember(s: Site, won: bool, at: Vector3) -> void:
	if s.given_id == "" or _given() == null:
		return
	var parts := s.pickup_parts if not s.pickup_parts.is_empty() else ([s.pickup_part] if s.pickup_part != "" else [])
	_given().take(s.given_id, {"won": won, "at": ParkGiven.spot(at), "parts": parts.duplicate(), "paid": s.pickup == null,
		"double": s.double_cogs, "ground": ParkGiven.spot(s.global_position)})


# What is half done, read whenever the list is written.
func _under_way() -> Dictionary:
	var out := {}
	# Jobs that are not built yet are as they were when the run was closed.
	var before: Variant = _given().kept("jobs")
	if before is Dictionary:
		for id in before:
			if not _stood.has(id):
				out[id] = before[id]
	for s in sites:
		if not is_instance_valid(s) or s.given_id == "":
			continue
		var left := {}
		if s.id == "round_arena" and s.round_payments > 0:
			left["rounds"] = s.round_payments
		var waiting: Array = s.round_rewards.map(func(reward): return {"at": ParkGiven.spot(reward.pickup.global_position), "parts": reward.parts.duplicate()})
		if not waiting.is_empty():
			left["rewards"] = waiting
		if not s.done and not s.failed:
			if s.id == "scattered_marks" and s.marks_taken > 0:
				left["marks"] = s.taken.keys().map(func(i): return ParkGiven.spot(s.targets[i]))
			elif s.id == "objective_limit" and s.started:
				left["ticks"] = s.ticks
			elif s.yard != null and s.started:
				left["left_yard"] = true
		if s.failed and s.started:
			left["failed"] = true
		if not left.is_empty():
			out[s.given_id] = left
	return out


# A run that is continued finds each job as it was left. A normal entrance has nothing to look up.
func _stand_as_left(s: Site) -> void:
	if _given() == null:
		return
	_stood[s.given_id] = true
	var under_way: Variant = _given().kept("jobs", {})
	var left: Variant = under_way.get(s.given_id, {}) if under_way is Dictionary else {}
	if left is Dictionary:
		_take_up_job(s, left)
	var over: Variant = _given().left_of(s.given_id)
	if over is Dictionary and not s.done:
		_stand_over(s, over)


## A locker built outside the site list, such as the one behind a valve, is remembered under `id`. True once it was opened.
func stand_as_left(s: Site, id: String) -> bool:
	s.given_id = id
	_stand_as_left(s)
	return s.done


func _take_up_job(s: Site, left: Dictionary) -> void:
	if s.id == "round_arena":
		s.round_payments = clampi(int(left.get("rounds", 0)), 0, int(s.rule.rounds))
		s.round = s.round_payments
		s.round_elements = s.rule.elements.slice(0, s.round)
	for reward in left.get("rewards", []):
		_lay_round_reward(s, ParkGiven.at_spot(reward.get("at"), s.global_position), reward.get("parts", []).filter(_is_part), false)
	for spot in left.get("marks", []):
		var at := ParkGiven.at_spot(spot, Vector3.INF)
		for i in s.targets.size():
			if not s.taken.has(i) and s.targets[i].distance_to(at) < 0.5:
				s.taken[i] = true
				s.marks_taken += 1
				s.target_views[i].visible = false
	if left.has("ticks"):
		s.started = true
		s.ticks = int(left.ticks)
	if left.has("failed"):
		s.failed = true
		s.view.finish()
		for marker in s.target_views:
			marker.visible = false
	# The ball no longer stands in the yard, so the yard is lost as if it had rolled away.
	if left.has("left_yard"):
		s.yard_owed = []
		s.done = true
		if s.yard_dress != null:
			s.yard_dress.stand_down()
		s.view.finish()
		_remember(s, false, s.global_position)


func _stand_over(s: Site, over: Dictionary) -> void:
	s.done = true
	s.started = true
	s.double_cogs = bool(over.get("double", false))
	if s.id == "elite_arena":
		_elite_arrivals += 1
	s.view.finish()
	if s.cap != null:
		s.cap.visible = false
	for marker in s.target_views:
		marker.visible = false
	if s.wall != null:
		s.wall.position += Vector3.DOWN * 400.0
		s.wall.visible = false
		_open_back_wall(s)
		if s.lock != null:
			s.lock.give()
		if s.has_meta("front_state"):
			SecretFronts.stand_open(s, s.get_meta("front_state"))
	if s.stake_post != null:
		s.stake_post.stand_spent()
	if s.yard_dress != null:
		s.yard_dress.stand_down()
	if s.stakes != null and bool(over.get("won", false)) and not s.rule.pay.has("curse"):
		s.stakes.set_parts("")
	if s.camp_piece_id.begins_with("activity_camp_"):
		s.camp_broken = true
		var pieces = _camp_destructibles()
		if pieces != null:
			pieces.settle_broken(s.camp_piece_id)
	s.pickup_taken = true
	if bool(over.get("paid", true)):
		return
	var parts: Array = over.get("parts", []).filter(_is_part) if over.get("parts") is Array else []
	if parts.is_empty():
		return
	if s.yard != null:
		s.global_position = ParkGiven.at_spot(over.get("ground"), s.global_position)
		s.visible = true
	s.pickup_taken = false
	s.pickup_part = parts[0]
	if s.rule.has("bundle") or s.yard != null or s.rule.pay.has("reward_kind"):
		s.pickup_parts = parts
	_lay_pickup(s, ParkGiven.at_spot(over.get("at"), s.global_position))


static func _is_part(id: Variant) -> bool:
	return id is String and Parts.def(id) != null


func _lay_pickup(s: Site, at: Vector3) -> void:
	s.pickup = ActivityView.gem(String(s.rule.cue.view) if s.rule.has("bundle") or s.yard != null else s.id)
	s.add_child(s.pickup)
	s.pickup.global_position = at


func is_built() -> bool:
	return _pending_entries.is_empty() and _pending_wards.is_empty() and _pending_plates.is_empty() and _pending_guests.is_empty()


func _prefetch_activity_glbs() -> void:
	if AppShell.headless():
		return
	for path in [POCKET_KIT, WARD_MODEL, CrackedCache.MODEL, AmbushAltar.MODEL, "res://assets/models/world_one/bet_crate.glb", FindKit.ROOMS, FindKit.MODEL, "res://assets/models/world_one/enemy_plated_brute.glb"]:
		if not _loading_glbs.has(path) and not ResourceLoader.has_cached(path) and ResourceLoader.exists(path):
			BackgroundLoads.request(path)
			_loading_glbs.append(path)


func _poll_glbs() -> void:
	for path: String in _loading_glbs.duplicate():
		var status := BackgroundLoads.status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			BackgroundLoads.take(path)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.drop(path)
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_loading_glbs.erase(path)


func _settle_glbs() -> void:
	for path: String in _loading_glbs:
		if BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			BackgroundLoads.take(path)
	_loading_glbs.clear()


func finish_build() -> void:
	_settle_glbs()
	while not _pending_entries.is_empty():
		var entry: Dictionary = _pending_entries.pop_front()
		var site := _build_entry(entry, stage_modifier)
		_attach_stage_site(site, entry)
		if site.id == "hauler_bounty":
			_pending_bounties.append(site)
	while not _pending_wards.is_empty():
		wards.append(_build_ward(_pending_wards.pop_front()))
	while not _pending_plates.is_empty():
		plates.append(_build_plate(_pending_plates.pop_front()))
	_step_pending_guests(true)


func _process(_delta: float) -> void:
	_poll_glbs()
	if is_built():
		return
	if _entry_skip_frame == Engine.get_process_frames():
		return
	_entry_skip_frame = -1
	if ctx == null or _pending_stage_id != ctx.run.stage:
		_pending_entries.clear()
		_pending_wards.clear()
		_pending_plates.clear()
		_pending_guests.clear()
		return
	if not _loading_glbs.is_empty():
		return
	var deadline := Time.get_ticks_usec() + SITE_BUILD_SLICE_USEC
	while not _pending_entries.is_empty():
		var entry: Dictionary = _pending_entries.pop_front()
		var site := _build_entry(entry, stage_modifier)
		_attach_stage_site(site, entry)
		if site.id == "hauler_bounty":
			_pending_bounties.append(site)
		if Time.get_ticks_usec() >= deadline:
			return
	while not _pending_wards.is_empty():
		wards.append(_build_ward(_pending_wards.pop_front()))
		if Time.get_ticks_usec() >= deadline:
			return
	while not _pending_plates.is_empty():
		plates.append(_build_plate(_pending_plates.pop_front()))
		if Time.get_ticks_usec() >= deadline:
			return
	_step_pending_guests(false)


func _step_pending_guests(blocking: bool) -> void:
	if _pending_guests.is_empty() or ctx == null:
		return
	var presentation = ctx.root.get_node_or_null("Presentation")
	var hero = presentation.hero_assets if presentation != null else null
	if hero == null:
		_pending_guests.clear()
		return
	var remain: Array = []
	for item in _pending_guests:
		var site = item["site"]
		var info: Dictionary = item["info"]
		var rack = info.get("rack")
		if not is_instance_valid(site) or not is_instance_valid(rack):
			continue
		var pid := String(info["pilot"])
		if not blocking and not hero.poll_pilot_scene(pid):
			remain.append(item)
			continue
		FindKit.attach_guest_pilot(rack, pid, info["color"], hero)
		var place: Site = site
		if place.has_meta("wakes_late"):
			place.remove_meta("wakes_late")
			_wake_sleeper(place)
	_pending_guests = remain


func _use_map(map) -> Dictionary:
	_graph = null
	_graph_map = ""
	_mark_pools.clear()
	if "park" in map and not map.park.is_empty():
		_graph_map = String(map.park.map)
		var entry_data := _entry_data(map)
		_graph = shared_graph(graph_path(_graph_map))
		return entry_data
	return {}


func _wire_sites() -> Array:
	return Secrets.patch_wire_sites(_graph_map, ctx.run.run_seed, ctx.get("codex"), ctx.run)


# Fills in `plan`, which begins empty.
func _plan(map, entry_data: Dictionary, plan: Dictionary) -> void:
	InPieces.then(func(): _plan_rows(map, plan.sites))
	if _graph_map != "":
		InPieces.then(func(): _plan_finds(map, plan.sites))
	if _graph != null:
		InPieces.then(func(): _plan_trade(map, entry_data, plan))


func _crates_shut() -> bool:
	return ctx != null and ctx.run != null and ctx.run.has_method("override_on") and ctx.run.override_on("shops_and_crates_shut")


func _plan_rows(map, out: Array) -> void:
	var crates_shut := _crates_shut()
	for authored in map.activity_sites:
		var spec := drawn(authored)
		var id := String(spec["id"])
		if not RULES.has(id):
			continue
		if crates_shut and id == "cracked_cache":
			continue
		if ctx.calm and String(RULES[id]["finishes"]) != "wall_broken":
			continue
		var map_id := _graph_map if _graph_map != "" else String(ctx.stages.of(ctx.terrain.stage).get("map", ""))
		var entry := PocketLibrary.for_site(map_id, String(spec.get("row", id)))
		var built_spec: Dictionary = spec
		if not entry.is_empty() and entry.activity == id:
			built_spec = spec.merged(PocketLibrary.site_spec(entry), true)
			if not spec.get("pack", []).is_empty():
				built_spec.pack = spec.pack.duplicate()
				built_spec.tell = spec.get("tell", {}).duplicate(true)
		out.append({"kind": "row", "id": id, "at": spec["at"], "spec": built_spec})
	for kind in SURVIVAL_KINDS:
		var stand := survival_spec(map, kind)
		if not stand.is_empty():
			out.append({"kind": "row", "id": kind, "at": stand["at"], "spec": stand})


func _plan_finds(_map, out: Array) -> void:
	var tuning = ctx.get("tuning")
	var sitting: bool = tuning != null and tuning.has_method("sitting") and tuning.sitting()
	for room_spec in Secrets.stage_room_sites(_graph_map, ctx.get("profile"), sitting):
		out.append({"kind": "room", "id": "cracked_cache", "at": room_spec["at"], "spec": room_spec, "secret": String(room_spec["secret"])})
	var finds := Secrets.find_sites(_graph_map, hash([ctx.rng.seed, ctx.run.run_seed, "field_finds"]))
	var world_seed := hash([ctx.rng.seed, ctx.run.run_seed, "world_finds"])
	for spot in Secrets.find_sites(_graph_map, world_seed, Secrets.WORLD_FINDS):
		if spot.has("front"):
			finds.append(spot)
	finds.append_array(_wire_sites())
	for spec in finds:
		out.append({"kind": "find", "id": spec.id, "at": spec.at, "spec": spec})
	for door_spec in Secrets.door_sites(_graph_map, ctx.get("profile")):
		out.append({"kind": "door", "id": "cracked_cache", "at": door_spec["at"], "spec": door_spec})
	for variant_spec in ShiftVariants.extra_sites(_graph_map, ctx.run):
		out.append({"kind": "row", "id": String(variant_spec["id"]), "at": variant_spec["at"], "spec": variant_spec})


func _plan_trade(map, entry_data: Dictionary, plan: Dictionary) -> void:
	var out: Array = plan.sites
	var pool: PackedInt32Array = entry_data.pool
	var trade_spec := TradePockets.stage_site(_graph, map, ctx.run, ctx.rng.seed, pool)
	if not trade_spec.is_empty():
		out.append({"kind": "trade", "id": trade_spec.id, "at": trade_spec.at, "spec": trade_spec})
	InPieces.then(func(): _plan_drawn(map, entry_data, plan, trade_spec))


func _plan_drawn(map, entry_data: Dictionary, plan: Dictionary, trade_spec: Dictionary) -> void:
	if _draw_map != _graph_map:
		_draw_layout = {}
		_draw_map = _graph_map
	if _draw_layout.is_empty():
		if entry_data.layout.is_empty():
			entry_data.layout = PocketDraw.prepare_world(_graph, map)
		_draw_layout = entry_data.layout
	InPieces.then(func(): _plan_rooms(map, plan, trade_spec))


func _plan_rooms(map, plan: Dictionary, trade_spec: Dictionary) -> void:
	var crates_shut := _crates_shut()
	var rolled := StageModifier.rolled(ctx.run, ctx.terrain, ctx.run.stage)
	for drawn_spec in PocketDraw.stage_sites(_graph, map, ctx.run, ctx.rng.seed, trade_spec, _draw_layout, rolled, true, ctx.stages):
		if crates_shut and String(drawn_spec.id) == "cracked_cache":
			continue
		if not ctx.calm or RULES[drawn_spec.id].finishes == "wall_broken":
			plan.sites.append({"kind": "drawn", "id": drawn_spec.id, "at": drawn_spec.at, "spec": drawn_spec})
	# Which rooms were drawn has a say in it.
	InPieces.then(func(): plan.modifier = StageModifier.for_stage(ctx.run, ctx.terrain, ctx.run.stage))


func survival_spec(map, kind: String) -> Dictionary:
	var tuning = ctx.get("tuning")
	if tuning == null or tuning.option("stocktake") != "on" or ctx.calm or not "survival_sites" in map:
		return {}
	var form := String(RULES[kind]["form"])
	var rows: Array = map.survival_sites.filter(func(row: Dictionary) -> bool: return row["form"] == form)
	if rows.is_empty() or not SurvivalCount.supports(ctx.stages.world_of(ctx.run.stage)):
		return {}
	if posmod(hash([ctx.rng.seed, ctx.run.run_seed, "survival_called_" + form]), int(RULES[kind].get("one_in", 1))) != 0:
		return {}
	return rows[posmod(hash([ctx.rng.seed, ctx.run.run_seed, "survival_" + form]), rows.size())]


func drawn(spec: Dictionary) -> Dictionary:
	return variant(spec, hash([ctx.rng.seed, ctx.run.run_seed, "site_variants"]))


static func variant(spec: Dictionary, seed: int) -> Dictionary:
	var alts: Array = spec.get("alts", [])
	var pick := posmod(hash([seed, String(spec.get("row", ""))]), alts.size() + 1)
	if pick == 0:
		return spec
	var out := spec.duplicate(true)
	out.erase("pack")
	out.erase("alts")
	out.merge(alts[pick - 1].duplicate(true), true)
	return out


static func called(id: String) -> String:
	return String(RULES.get(id, {}).get("cue", {}).get("word", ""))


func _build_entry(entry: Dictionary, modifier: Dictionary) -> Site:
	var site := _build(entry.id, entry.at, entry.spec)
	match String(entry.kind):
		"room":
			_hang_room_log(site, entry.secret)
		"find":
			var dressed := Time.get_ticks_usec()
			_dress_find(site)
			last_entry_steps.append("find %s %.1f" % [site.row_id, (Time.get_ticks_usec() - dressed) / 1000.0])
		"door":
			_dress_door(site)
		"drawn", "trade":
			site.view.set_sight(float(modifier.get("sight_scale", 1.0)))
			StageModifier.mark_far(modifier, site)
	return site


func _arm(site: Site) -> void:
	var interact: Node = ctx.root.get_node("Interact")
	for device in site.trade_devices:
		interact.register(device)
	if site.stake_post != null:
		interact.register(site.stake_post)


func _on_launched(_velocity: Vector3) -> void:
	var flow = ctx.get("flow")
	# A ride emits launched at the crest, in the very tick that takes the sites.
	if flow != null and flow.has_method("riding_exit") and flow.riding_exit() and flow.state_name() == "launch":
		return
	_drop_ahead()
	if flow == null or not flow.state_name() in ["gates", "launch"] or ctx.stages.is_world_last(ctx.run.stage):
		return
	_start_ahead(ctx.run.stage + 1)


func _on_flow_changed(state: String) -> void:
	if state == "launch" and ctx.flow.has_method("riding_exit") and ctx.flow.riding_exit():
		_drop_ahead()
		if not ctx.stages.is_world_last(ctx.run.stage):
			_start_ahead(ctx.run.stage + 1)
		return
	if state != "victory":
		return
	_drop_ahead()
	var flow = ctx.get("flow")
	if flow == null or not flow.has_method("run_ends_after") or flow.run_ends_after(ctx.run.stage):
		return
	_start_ahead(ctx.run.stage + 1)


func _start_ahead(stage: int) -> void:
	if ctx.terrain == null or not ctx.terrain.has_method("worker_builds") or not ctx.terrain.worker_builds():
		return
	if not "maps" in ctx.terrain or stage > ctx.terrain.maps.size() or not ctx.terrain.is_ready(stage):
		return
	var map = ctx.terrain.map_for(stage)
	if not "park" in map or map.park.is_empty() or not "activity_sites" in map:
		return
	var holder := Node3D.new()
	holder.name = "AheadSites_%d" % stage
	holder.visible = false
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(holder)
	_ahead = {"stage": stage, "holder": holder, "plan": {}, "built": [], "grounds": [], "run": _run_key(), "wait": AHEAD_PLAN_TICKS}


func _plan_ahead() -> void:
	var stage: int = _ahead.stage
	var map = ctx.terrain.map_for(stage)
	var started := Time.get_ticks_usec()
	last_ahead_steps = PackedStringArray()
	var memory: Dictionary = ctx.run.trade_memory
	var draws: Dictionary = ctx.run.pocket_draw_cache
	ctx.run.trade_memory = memory.duplicate(true)
	ctx.run.pocket_draw_cache = draws.duplicate(true)
	for offer in ctx.run.trade_memory.seen:
		if int(offer.stage) == stage - 1 and not ctx.run.trade_memory.decisions.has(str(stage - 1)):
			TradePockets.decide(ctx.run.trade_memory, offer, false)
	_as_stage(stage, map, func():
		_ahead.plan = {"sites": [], "modifier": {}}
		_plan(map, _entry_data(map), _ahead.plan))
	ctx.run.trade_memory = memory
	ctx.run.pocket_draw_cache = draws
	last_ahead_plan_usec = Time.get_ticks_usec() - started
	if _ahead.plan.is_empty():
		_drop_ahead()


func _run_key() -> int:
	return hash([ctx.run.parts, ctx.run.max_hp, ctx.run.class_id(), ctx.run.heft_class()])


func _step_ahead() -> void:
	var i: int = _ahead.built.size()
	var entry: Dictionary = _ahead.plan.sites[i]
	var map = ctx.terrain.map_for(int(_ahead.stage))
	var steps := last_entry_steps
	var started := Time.get_ticks_usec()
	_site_parent = _ahead.holder
	_as_stage(int(_ahead.stage), map, func():
		_ahead.built.append(_build_entry(entry, _ahead.plan.modifier))
		_ahead.grounds.append(ctx.terrain.height(float(entry.at.x), float(entry.at.y))))
	_site_parent = null
	last_entry_steps = steps
	last_ahead_steps.append("%s %.1f" % [entry.id, (Time.get_ticks_usec() - started) / 1000.0])
	if _ahead.built.size() <= i:
		_ahead.plan.sites.resize(i)


func _as_stage(stage: int, map, fn: Callable) -> void:
	var saved := [ctx.run.stage, ctx.terrain.stage, ctx.terrain.overlays.duplicate(), _graph, _graph_map, _draw_layout, _draw_map, _mark_pools]
	ctx.run.stage = stage
	ctx.terrain.stage = stage
	ctx.terrain.overlays.clear()
	if "start_overlays" in map:
		ctx.terrain.overlays.append_array(map.start_overlays)
	_mark_pools = {}
	_graph_map = String(map.park.map)
	_settle(_graph_map)
	_graph = shared_graph(graph_path(_graph_map))
	fn.call()
	ctx.run.stage = saved[0]
	ctx.terrain.stage = saved[1]
	ctx.terrain.overlays.assign(saved[2])
	_graph = saved[3]
	_graph_map = saved[4]
	_draw_layout = saved[5]
	_draw_map = saved[6]
	_mark_pools = saved[7]


func _adopt(ahead: Dictionary, i: int, entry: Dictionary) -> Site:
	if ahead.is_empty() or i >= ahead.built.size() or i >= ahead.plan.sites.size() or ahead.run != _run_key():
		return null
	var planned: Dictionary = ahead.plan.sites[i]
	if not _same_entry(planned, entry) or (String(entry.kind) in ["drawn", "trade"] and hash(ahead.plan.modifier) != hash(stage_modifier)):
		return null
	if absf(float(ahead.grounds[i]) - ctx.terrain.height(float(entry.at.x), float(entry.at.y))) > 0.01:
		return null
	var site: Site = ahead.built[i]
	ahead.built[i] = null
	return site


static func _same_entry(a: Dictionary, b: Dictionary) -> bool:
	return a.kind == b.kind and a.id == b.id and a.at == b.at and hash(a.spec) == hash(b.spec) \
		and a.get("secret", "") == b.get("secret", "")


func _uncover(ahead: Dictionary) -> void:
	var taken := sites.filter(func(site): return is_instance_valid(site) and site.get_parent() == ahead.holder)
	if taken.is_empty():
		_free_holder(ahead)
		return
	for child in ahead.holder.get_children():
		if not child in taken and not taken.any(func(site): return site.yard_mast == child):
			ahead.holder.remove_child(child)
			child.queue_free()
	ahead.holder.visible = true
	ahead.holder.process_mode = Node.PROCESS_MODE_INHERIT
	_holders.append(ahead.holder)


func _drop_ahead() -> void:
	if not _ahead.is_empty():
		_free_holder(_ahead)
	_ahead = {}


func _free_holder(ahead: Dictionary) -> void:
	if is_instance_valid(ahead.holder):
		ahead.holder.queue_free()


func clear() -> void:
	_wire_waiting = {}
	_stood = {}
	_pending_entries.clear()
	_pending_wards.clear()
	_pending_plates.clear()
	_pending_bounties.clear()
	_pending_guests.clear()
	_pending_stage_id = -1
	var defer_free: bool = _graph_map != "" and ctx != null and ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds() and is_inside_tree()
	var dying: Array = []
	var free_shells: Array[Node] = []
	for site in sites:
		if is_instance_valid(site):
			for device in site.trade_devices:
				ctx.root.get_node("Interact").unregister(device)
			if site.stake_post != null:
				ctx.root.get_node("Interact").unregister(site.stake_post)
			for enemy in site.minibosses:
				if is_instance_valid(enemy):
					enemy.queue_free()
			site.minibosses.clear()
			for hazard in site.hazards:
				hazard.stop()
			for enemy in site.pack:
				if is_instance_valid(enemy):
					enemy.queue_free()
			site.pack.clear()
			if is_instance_valid(site.yard_mast):
				if defer_free:
					dying.append(site.yard_mast)
				else:
					site.yard_mast.queue_free()
				site.yard_mast = null
			if defer_free:
				for child in site.get_children():
					dying.append(child)
			free_shells.append(site)
	sites.clear()
	for holder in _holders:
		if is_instance_valid(holder):
			if defer_free:
				for child in holder.get_children():
					if not child in free_shells:
						dying.append(child)
			free_shells.append(holder)
	_holders.clear()
	for node in wards + plates:
		if is_instance_valid(node):
			if node is MendWard:
				for enemy in (node as MendWard).guard:
					if is_instance_valid(enemy):
						enemy.queue_free()
				(node as MendWard).guard.clear()
			node.queue_free()
	wards.clear()
	plates.clear()
	for hp in _housing_props:
		if is_instance_valid(hp):
			hp.queue_free()
	_housing_props.clear()
	if defer_free and not dying.is_empty():
		StageReaper.take(self, dying, 1500)
	for shell in free_shells:
		if is_instance_valid(shell):
			shell.queue_free()
	var fallback_dest := get_node_or_null("CampActivityDestructibles")
	if fallback_dest != null and is_instance_valid(fallback_dest):
		if fallback_dest.has_method("teardown"):
			fallback_dest.teardown()
		remove_child(fallback_dest)
		fallback_dest.queue_free()
	_pending_stage = false


# Where the signs point: at the place, and once a ride down the flume has begun at its end.
static func goal_of(s: Node3D) -> Vector3:
	var course = s.get("course")
	return course.goal_point() if course is TroughCourse and s.started else s.global_position


func on_offer() -> Array:
	return sites.filter(func(s) -> bool: return is_instance_valid(s) and not s.done and not s.has_meta("find") and s.visible)


# Whether the player has started on this place. An outpost's crew and a hauler wake for any ball that rolls by, so there
# it takes one of them hurt, or the machine broken. Everything else starts only by the player's own doing.
func is_begun(s: Site) -> bool:
	if s.done or s.failed or not s.started:
		return false
	return s.id not in ["enemy_camp", "hauler_bounty"] or s.camp_broken or s.crew_left or _hurt(s.brute) \
		or _alive(s.pack) < s.pack.size() or s.pack.any(_hurt)


func _hurt(enemy: Variant) -> bool:
	@warning_ignore("unsafe_method_access")
	return is_instance_valid(enemy) and (enemy.is_dead() or enemy.hp < enemy.max_hp)


# Whether a place of this kind has been done in this park. What hides behind a front of its own is no such place to the eye.
func any_done(id: String) -> bool:
	for one: Variant in sites:
		if is_instance_valid(one):
			var place: Site = one
			if place.id == id and place.done and not (place.has_meta("find") or place.has_meta("room") or place.has_meta("door")):
				return true
	return false


# Sites that are won and whose prize still lies there.
func unclaimed() -> Array:
	return sites.filter(func(s) -> bool: return is_instance_valid(s) and s.done and not s.pickup_taken and is_instance_valid(s.pickup) and not s.has_meta("find"))


func site(id: String) -> Site:
	for s in sites:
		if s.id == id:
			return s
	return null


# This place, or the nearest one where a body of this radius stands beside a ride the ball can be on, never in it.
func beside_rides(place: Vector3, body_radius: float) -> Vector3:
	for s in sites:
		if is_instance_valid(s) and s.course is TroughCourse and s.course.trough != null:
			place = s.course.trough.beside(place, body_radius)
	return place


func standing() -> int:
	var n := 0
	for s in sites:
		if s.brute != null and is_instance_valid(s.brute) and not s.brute.is_dead():
			n += 1
	return n


func keeps(enemy: Node) -> bool:
	for s in sites:
		if s.brute == enemy:
			return true
	return false


func _build(id: String, at: Vector2, spec := {}) -> Site:
	var started := Time.get_ticks_usec()
	var site := _build_site(id, at, spec)
	last_entry_steps.append("%s %.1f" % [id, (Time.get_ticks_usec() - started) / 1000.0])
	return site


func _build_site(id: String, at: Vector2, spec: Dictionary) -> Site:
	var s := Site.new()
	s.id = id
	s.row_id = String(spec.get("row", ""))
	s.rule = RULES[id]
	s.interior = spec.get("interior", {})
	s.drawn = spec.get("drawn", false)
	s.trade = spec.get("trade", {})
	var spec_pay: Dictionary = spec.get("pay", {})
	if id in ["enemy_camp", "hold_the_relay", "ambush_altar"] or id in SURVIVAL_KINDS or not spec_pay.is_empty() or spec.has("face") or spec.has("front") or s.rule.has("bundle") or not s.interior.is_empty():
		s.rule = s.rule.duplicate(true)
	if not s.interior.is_empty():
		s.footprint = spec.footprint
		s.difficulty = clampf(float(spec.get("difficulty", 1.0)), 1.0, float(s.rule.get("difficulty_cap", 3.0)))
		s.rule["ring"] = spec.ring
		if not spec.pack.is_empty():
			s.rule["pack"] = spec.pack.duplicate()
			if id == "ambush":
				s.rule["waves"] = [spec.pack.slice(0, 1), spec.pack.slice(0, ceili(spec.pack.size() * 0.5)), spec.pack.duplicate()]
		if s.rule.has("cue") and not spec.get("tell", {}).is_empty():
			s.rule.cue.word = spec.tell.word
	if id == "enemy_camp":
		s.rule["pack"] = spec.get("pack", s.rule["pack"])
	elif id in ["hold_the_relay", "ambush_altar"] and not spec.get("pack", []).is_empty():
		s.rule["pack"] = spec.pack.duplicate()
	for key in ["rarities", "named", "cogs", "reward_kind", "maker_policy", "fallback_rarities", "speed_bonus", "curse"]:
		if spec_pay.has(key):
			s.rule["pay"][key] = spec_pay[key]
	if spec.has("face"):
		s.rule["face"] = spec["face"]
		s.rule["aside"] = spec.get("aside", 0.0)
	if spec.has("front"):
		s.rule["front"] = spec["front"]
	if spec.has("housing"):
		s.rule["housing"] = spec["housing"]
	if spec.has("workshop"):
		s.rule["workshop"] = spec["workshop"]
	if spec.has("size"):
		s.rule["size"] = spec["size"]
	if String(spec.get("bar", "")) == BOOST_BAR:
		s.rule = s.rule.duplicate(true)
		s.rule["boost_only"] = true
	if bool(spec.get("through", false)):
		s.rule = s.rule.duplicate(true)
		s.rule["through"] = true
	if spec.get("extra", "") == "card_2":
		s.set_meta("extra", String(spec.get("row", id)))
	s.name = "Activity_" + id
	(_site_parent if _site_parent != null else self).add_child(s)
	s.global_position = ctx.terrain.drop_point(at.x, at.y, 0.0)
	if s.drawn:
		s.rotation.y = -spec.get("turn", 0) * PI * 0.5
	s.view = ActivityView.new()
	s.view.world_row = Worlds.row(ctx.stages.world_of(ctx.run.stage))
	s.add_child(s.view)
	var presentation: Node = ctx.root.get_node_or_null("Presentation")
	var tell_audio = presentation.audio if presentation != null and not s.interior.is_empty() else null
	s.view.build(String(s.rule.cue.view) if s.rule.has("cue") else id, float(s.rule["ring"]), spec.get("tell", {}), tell_audio)
	if s.rule.has("bundle"):
		_build_pocket(s, spec)
	elif id == "enemy_camp" and not spec.has("home") and (spec.has("site") or not s.interior.is_empty()):
		_build_hazard(s)
	match id:
		"hold_the_relay":
			_build_relay(s)
		"stocktake_yard", "stocktake_muster":
			s.yard = SurvivalCount.new(ctx.stages.world_of(ctx.run.stage), String(s.rule["form"]))
			s.view.say(String(s.rule.cue.word))
			s.visible = not s.rule.has("siren_s")
			var onward: Vector2 = ctx.terrain.map().beacon - Vector2(s.global_position.x, s.global_position.z)
			if s.visible:
				s.yard_dress = StocktakeDress.attach(s, float(s.rule["ring"]), onward, ctx.terrain.height)
			else:
				s.yard_mast = StocktakeDress.mast(s.get_parent(), Vector2(s.global_position.x, s.global_position.z), onward, ctx.terrain.height)
		"surge_run":
			_build_surge(s, spec)
		"ambush_altar":
			_build_altar(s)
		"cracked_cache":
			_build_cache(s)
	if not s.interior.is_empty():
		_build_interior(s)
	if s.rule.finishes == "trade":
		_build_trade(s)
	if s.rule.pay.has("reward_kind"):
		s.stakes = StakeDevices.route_prompt(s, s.rule.pay)
	s.view.ring.seat(ctx.terrain.height)
	_range_tree(s, SITE_VIEW_END_M, s.view)
	return s


static func _range_tree(root: Node, end_m: float, skip: Node = null) -> void:
	if root == null or root == skip:
		return
	if root is GeometryInstance3D:
		var view := root as GeometryInstance3D
		if view.visibility_range_end <= 0.0:
			view.visibility_range_end = end_m
			view.visibility_range_end_margin = VIEW_MARGIN_M
			view.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for child in root.get_children():
		_range_tree(child, end_m, skip)


func _build_trade(s: Site) -> void:
	var seats := counter_seats(s)
	for i in TradePockets.devices(s.trade).size():
		var spec: Dictionary = TradePockets.devices(s.trade)[i].duplicate()
		spec["id"] = "trade_%d_%s_%d" % [ctx.run.stage, s.trade.interior_id, i]
		var device := StakeDevices.new()
		s.add_child(device)
		# Each counter stands on its own ground, not at the height of the stall's middle.
		device.position = Vector3(seats[i].x, _drop(s, seats[i]), seats[i].y)
		device.setup(ctx, ctx.root.get_node("Interact"), spec)
		if _site_parent == null:
			ctx.root.get_node("Interact").register(device)
		s.trade_devices.append(device)
	var door: Array = s.interior.entrances[0].at
	var label := Label3D.new()
	label.name = "TradePrices"
	label.position = Vector3(door[0], 3.4, door[1] + 1.0)
	label.font_size = 36
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	s.add_child(label)
	s.trade_sign = label
	_update_prices(s)


# How far the ground lies over or under the stall's middle at `at`, in the stall's own metres.
func _drop(s: Site, at: Vector2) -> float:
	var stand := s.transform * Vector3(at.x, 0.0, at.y)
	return ctx.terrain.height(stand.x, stand.z) - stand.y


# The most that the ground under a counter at `at` rises or falls away from the stall's middle.
func _step(s: Site, at: Vector2) -> float:
	var most := 0.0
	for side: Vector2 in [Vector2.ZERO, Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		most = maxf(most, absf(_drop(s, at + side * COUNTER_FOOT_M)))
	return most


# The two counters face each other across the stall. At a cliff or a deck's rim the pair turns until both have ground,
# and in a corner or a cleft they take the two places nearest to the stall's own height.
func counter_seats(s: Site) -> Array[Vector2]:
	for turn: int in [0, 1, -1, 2, -2, 3, -3, 4]:
		var out := Vector2.RIGHT.rotated(turn * PI / 8.0) * COUNTER_OUT_M
		if _step(s, -out) <= SEAT_M and _step(s, out) <= SEAT_M:
			return [-out, out]
	var ground: Array[Vector3] = []
	for reach: float in COUNTER_REACH_M:
		for turn in 16:
			var at := Vector2.LEFT.rotated(turn * PI / 8.0) * reach
			ground.append(Vector3(at.x, at.y, _step(s, at)))
	ground.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	var first := Vector2(ground[0].x, ground[0].y)
	for row in ground:
		var at := Vector2(row.x, row.y)
		if at.distance_to(first) >= COUNTER_APART_M:
			return [first, at]
	return [first, -first]


# A block or a gatepost of a stall settles on the ground under it. One that has none is left out.
func _seat_piece(s: Site, piece: Node3D, at: Vector2) -> void:
	var drop := _drop(s, at)
	piece.visible = absf(drop) <= SEAT_M
	if piece.visible:
		piece.position.y += drop


func _update_prices(s: Site) -> void:
	# Offers are rolled once. A ward's line disappears while there is nothing to mend.
	var mask := 0
	for i in s.trade_devices.size():
		if s.trade_devices[i].price_visible():
			mask |= 1 << i
	if mask == s.price_mask:
		return
	s.price_mask = mask
	var lines := [TradePockets.door_words(s.trade, s.interior.tell.word)]
	for i in s.trade_devices.size():
		if mask & (1 << i):
			lines.append(s.trade_devices[i].sign_words())
	s.trade_sign.text = "\n".join(lines)


func near_trade_counter(ball: Vector3, reach: float) -> bool:
	for site in sites:
		if not is_instance_valid(site) or site.done:
			continue
		for device in site.trade_devices:
			if is_instance_valid(device) and not device.spent and ball.distance_squared_to(device.reach_point()) <= reach * reach:
				return true
	return false


func _watch_trade(s: Site, ball: Vector3) -> void:
	if s.trade_sign != null:
		_update_prices(s)
	if not s.started and _planar(ball, s.global_position) <= s.footprint.z * 0.5 + 16.0:
		s.started = true
		TradePockets.see(ctx.run.trade_memory, s.trade)
	if not s.done and s.trade_devices.any(func(device): return device.spent):
		s.done = true
		TradePockets.see(ctx.run.trade_memory, s.trade)
		TradePockets.decide(ctx.run.trade_memory, s.trade, true)
		ctx.events.trade_taken.emit(s.id, s.global_position)


func _build_interior(s: Site) -> void:
	var root := Node3D.new()
	var finish: String = AlphaDefs.ACTIVITY_KITS[ctx.stages.world_of(ctx.run.stage)].finish
	root.name = "Interior_" + String(s.interior.id)
	s.add_child(root)
	for block in s.interior.terrain:
		var size := Vector3(block.size[0], block.size[1], block.size[2])
		var at := Vector3(block.at[0], size.y * 0.5, block.at[1])
		if finish != "sluice":
			IndustrialKit.new().barrier(root, finish, size, at)
			continue
		var holder := Node3D.new()
		holder.position = at
		root.add_child(holder)
		var view := ModelKit.part(POCKET_KIT, POCKET_PARTS, "PocketBlock", holder)
		if view != null:
			view.scale = size / POCKET_BLOCK
			for sub in view.find_children("*", "GeometryInstance3D", true, false):
				(sub as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if view is GeometryInstance3D:
				(view as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			PropMeshes.weather_node_materials(view, 3.6)
			continue
		holder.free()
		if _interior_block == null:
			_interior_block = PropMeshes.weathered_material(Palette.VERDIGRIS, 0.82, 0.14, 0.0, "interior_block")
		_mesh_box(root, size, at, _interior_block)
	for entrance in s.interior.entrances:
		for side in [-1.0, 1.0]:
			var post_at := Vector3(entrance.at[0] + side * entrance.width * 0.5, 1.0, entrance.at[1])
			if finish != "sluice":
				var kit := IndustrialKit.new()
				kit.pier(post_at + Vector3.UP, 0, 0.32)
				kit.mount(root, "Gatepost", finish)
				continue
			var post := ModelKit.part(POCKET_KIT, POCKET_PARTS, "PocketPost", root)
			if post != null:
				post.position = post_at
				post.material_override = _solid(EventKinds.activity_color(s.view.id))
			else:
				_mesh_box(root, Vector3(0.3, 2.0, 0.3), post_at, _solid(EventKinds.activity_color(s.view.id)))
	if s.rule.finishes == "trade":
		var feet: Array[Vector2] = []
		for block in s.interior.terrain:
			feet.append(Vector2(block.at[0], block.at[1]))
		for entrance in s.interior.entrances:
			for side in [-1.0, 1.0]:
				feet.append(Vector2(entrance.at[0] + side * entrance.width * 0.5, entrance.at[1]))
		for i in feet.size():
			_seat_piece(s, root.get_child(i), feet[i])
	if finish == "sluice":
		load("res://src/presentation/spillway_scenery.gd").dress_props(root)


func _wall_material() -> PhysicsMaterial:
	if _wall == null:
		_wall = PhysicsMaterial.new()
		_wall.friction = 0.0
		_wall.bounce = 0.3
	return _wall


func _activate_interior_collision(s: Site) -> void:
	var root := s.get_node("Interior_" + String(s.interior.id))
	for i in s.interior.terrain.size():
		if not root.get_child(i).visible:
			continue
		var block: Dictionary = s.interior.terrain[i]
		var body := StaticBody3D.new()
		body.physics_material_override = _wall_material()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(block.size[0], block.size[1], block.size[2])
		shape.shape = box
		body.add_child(shape)
		root.get_child(i).add_child(body)
	s.interior_collision_ready = true


func _build_altar(s: Site) -> void:
	s.view.spill_on_win(Vector3(0.0, 5.4, 1.15), 1.05)
	s.cap = AmbushAltar.dress(s)
	if s.cap != null:
		var views: Array[MeshInstance3D] = []
		for part: String in ["AltarPost", "AltarBand", "AltarCap"]:
			var view: MeshInstance3D = s.get_node(part)
			ClearViewProps.mark(view, {}, 0.0, true)
			views.append(view)
		LensRoom.mount(s, AmbushAltar.BLOCKS, views, AmbushAltar.LENS_M)
		return
	_mesh_cylinder(s, 0.45, 3.2, Vector3.UP * 1.6, _solid(Palette.VERDIGRIS))
	s.cap = _mesh_box(s, Vector3(1.4, 0.6, 1.4), Vector3.UP * 3.5, _solid(Palette.BRASS))
	_mesh_box(s, Vector3(1.42, 0.12, 1.42), Vector3.UP * 3.22, _solid(Palette.SAND))


func _build_cache(s: Site) -> void:
	var front_info := SecretFronts.from_spec(s.rule)
	var is_own := String(front_info.get("front", "")) == SecretFronts.OWN
	if not s.drawn:
		var face: Vector2 = s.rule["face"]
		s.rotation.y = atan2(face.x, face.y)
		if not is_own:
			s.global_position += s.global_basis.z * CACHE_LANE_OFFSET + s.global_basis.x * float(s.rule.get("aside", 0.0))
			s.global_position.y = ctx.terrain.height(s.global_position.x, s.global_position.z)
	var local := Vector3(0.0, 0.0, -PEDESTAL_BACK)
	s.pedestal = s.to_global(local)
	s.pedestal.y = ctx.terrain.height(s.pedestal.x, s.pedestal.z)
	s.fired_glow = StandardMaterial3D.new()
	s.fired_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	s.fired_glow.albedo_color = Color.BLACK
	s.fired_glow.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if not front_info.is_empty():
		s.view.visible = false
		if s.view.ring != null:
			s.view.ring.visible = false
		var fstate := SecretFronts.build(s, front_info, Callable(self, "_wall_body"))
		s.wall = fstate["wall"]
		if String(front_info.get("housing", "")) != "":
			s.pedestal = s.to_global(fstate["reward_at"])
			s.pedestal.y = ctx.terrain.height(s.pedestal.x, s.pedestal.z)
		s.set_meta("front", String(front_info["front"]))
		s.set_meta("front_state", fstate)
		return
	s.view.spill_on_win(Vector3(0.0, WALL_HEIGHT * 0.5, 1.75), 1.36)
	if not _model_cache(s):
		_greybox_cache(s)
	if s.rule.has("boost_only"):
		s.lock = BoostLock.new()
		s.lock.setup(s, ActivityView.gem(s.id), WALL_HALF_W + 0.5, WALL_HEIGHT, PEDESTAL_BACK, CACHE_FACE_Z)
		var beside := s.to_global(Vector3(-CACHE_SIGN_X, 0.0, 0.0))
		beside.y = ctx.terrain.height(beside.x, beside.z)
		s.view.stand_sign(s.view.to_local(beside))


func _model_cache(s: Site) -> bool:
	var shell := CrackedCache.model_part("CacheShell", s)
	if shell == null:
		return false
	s.shell = shell
	var tall := WALL_HEIGHT + WALL_SINK
	var mid := tall * 0.5 - WALL_SINK
	var rise := tall / (CrackedCache.HEIGHT + CrackedCache.SINK)
	var deep := WALL_DEPTH / (CrackedCache.HALF_D * 2.0 + 0.5)
	var front := CrackedCache.HALF_D + 0.5
	shell.transform = Transform3D(Basis.from_scale(Vector3(1.0, rise, deep)),
		Vector3(0.0, WALL_HEIGHT - CrackedCache.HEIGHT * rise, -front * deep)) * shell.transform
	s.wall = _wall_body(s, Vector3(WALL_HALF_W * 2.0, tall, 1.0), Vector3(0.0, mid, 0.0))
	var panel := CrackedCache.model_part("CacheWall", s.wall)
	panel.transform = Transform3D(Basis.from_scale(Vector3(1.0, rise, 1.0)) * panel.basis, Vector3.ZERO)
	Heavy.mark(s.wall, "rock", tall, [panel], true)
	for side in [-1.0, 1.0]:
		Heavy.mark(_wall_body(s, Vector3(1.0, tall, WALL_DEPTH), Vector3(side * (WALL_HALF_W + 0.5), mid, -WALL_DEPTH * 0.5)), "rock", tall, [shell])
	s.back_wall = _wall_body(s, Vector3(WALL_HALF_W * 2.0 + 2.0, tall, 1.0), Vector3(0.0, mid, -WALL_DEPTH - 0.5))
	Heavy.mark(s.back_wall, "rock", tall, [shell])
	var pedestal := CrackedCache.model_part("CachePedestal", s)
	pedestal.position = s.to_local(s.pedestal)
	pedestal.material_overlay = s.fired_glow
	return true


func _greybox_cache(s: Site) -> void:
	var concrete := PropMeshes.weathered_material(Palette.VERDIGRIS.lerp(Palette.CHARCOAL, 0.35), 0.84, 0.14, 0.0, "cache_concrete")
	var tall := WALL_HEIGHT + WALL_SINK
	var mid := tall * 0.5 - WALL_SINK
	s.wall = _mesh_box(s, Vector3(WALL_HALF_W * 2.0, tall, 1.0), Vector3(0.0, mid, 0.0),
		PropMeshes.weathered_material(Palette.SANDSTONE.lerp(Palette.VERDIGRIS, 0.3), 0.80, 0.12, 0.0, "cache_face"), true)
	for k in 3:
		var crack := _mesh_box(s.wall, Vector3(WALL_HALF_W * 1.3, 0.2, 1.1), Vector3(0.0, -1.2 + k * 1.6, 0.0),
			_solid(Palette.CHARCOAL))
		crack.rotation.z = 0.5 - k * 0.45
	for side in [-1.0, 1.0]:
		_mesh_box(s, Vector3(1.0, tall, WALL_DEPTH), Vector3(side * (WALL_HALF_W + 0.5), mid, -WALL_DEPTH * 0.5), concrete, true)
	s.back_wall = _mesh_box(s, Vector3(WALL_HALF_W * 2.0 + 2.0, tall, 1.0), Vector3(0.0, mid, -WALL_DEPTH - 0.5), concrete, true)
	var pedestal := _mesh_cylinder(s, 0.8, 0.6, s.to_local(s.pedestal) + Vector3.UP * 0.3, _solid(Palette.CHARCOAL))
	load("res://src/presentation/spillway_scenery.gd").dress_props(s, s.view)
	pedestal.material_overlay = s.fired_glow


func _dress_find(s: Site) -> void:
	var id := s.row_id
	var f: Dictionary = PilotStory.PATCH_TRAIL[id] if PilotStory.PATCH_TRAIL.has(id) else Secrets.find_entry(id)
	# In a shell the workshop stands against its back wall and is shrunk to its width.
	var room := SecretFronts.room_of(s.get_meta("front_state", {}))
	var back := WALL_DEPTH
	var fit := 1.0
	if room != Vector3.ZERO:
		back = room.z - 0.1
		fit = minf(1.0, (room.x - 0.2) / FindKit.RACK_WIDTH_M)
	var game: Object = ctx
	var sleeper := "line_splicer" if PilotStory.patch_sleeps_in(id, game.get("profile")) else ""
	if f.has("workshop") and FindKit.workshop(s, f, Vector3.FORWARD * back, ctx, fit, sleeper):
		s.name = "Find_" + id
		var bench := FindKit.BENCH_DEPTH * fit
		_wall_body(s, Vector3(WALL_HALF_W * 2.0 * fit, WALL_HEIGHT + WALL_SINK, bench),
			Vector3(0.0, (WALL_HEIGHT - WALL_SINK) * 0.5, -back + bench * 0.5))
	else:
		_hang_board(s, "Find_" + id, f.name, f.log)
	s.set_meta("find", id)
	s.view.clear_mark()
	if f.has("codex") and ctx.get("codex") != null:
		ctx.codex.declare(f.codex)
	if s.get_meta("front", "") == SecretFronts.OWN:
		if f.kind == "radio":
			s.wall.add_child(_find_sound("find_radio", Secrets.RADIO_HEAR_M))
		_range_tree(s, SITE_VIEW_END_M, s.view)
		return
	match f.kind:
		"wire":
			_radio_tell(s, "find_patch")
		"radio":
			_radio_tell(s, "find_radio")
		_:
			_seep_tell(s)
	_range_tree(s, SITE_VIEW_END_M, s.view)


func _seep_tell(s: Site) -> void:
	if _find_wet == null:
		_find_wet = _solid(Palette.CHARCOAL.lerp(Palette.VERDIGRIS, 0.35))
	var wet := _find_wet
	var has_front := s.has_meta("front_state")
	var seep_z := 0.52
	if has_front:
		var fsz: Vector3 = (s.get_meta("front_state") as Dictionary).get("size", Vector3(WALL_HALF_W * 2.0, WALL_HEIGHT, 1.0))
		seep_z = fsz.z * 0.5 + 0.14
	for k in FIND_SEEP_STREAKS.size():
		var streak: Vector3 = FIND_SEEP_STREAKS[k]
		var mark: Node3D = FindKit.part("FindSeep", s.wall)
		if mark != null:
			mark.position = Vector3(streak.x, streak.y, seep_z)
			mark.scale = Vector3(streak.z, WALL_HEIGHT * 0.8, 1.0)
		else:
			mark = _mesh_box(s.wall, Vector3(streak.z, WALL_HEIGHT * 0.8, 0.04), Vector3(streak.x, streak.y, seep_z), wet)
		mark.name = "FindSeep%d" % k
		if has_front:
			mark.visible = false
	var glint: Node3D = WorldFxAnchor.make("secret")
	glint.name = "FindGlint"
	glint.position = Vector3(0.0, WALL_HEIGHT * 0.6, 1.2)
	s.wall.add_child(glint)
	s.wall.add_child(_find_sound("find_drip", Secrets.DRIP_HEAR_M))


func _dress_door(s: Site) -> void:
	_hang_board(s, "Door_clock", String(Secrets.DOOR["name"]), String(Secrets.DOOR["log"]))
	s.set_meta("door", true)
	if ctx.get("codex") != null:
		ctx.codex.declare(Secrets.DOOR["codex"])
	var clock := Node3D.new()
	clock.name = "DoorClock"
	var clock_z := 0.52
	if s.has_meta("front_state"):
		var fsz: Vector3 = (s.get_meta("front_state") as Dictionary).get("size", Vector3(WALL_HALF_W * 2.0, WALL_HEIGHT, 1.0))
		clock_z = fsz.z * 0.5 + 0.06
	clock.position = Vector3(0.0, 1.3, clock_z)
	s.wall.add_child(clock)
	var casing := MeshInstance3D.new()
	casing.mesh = PropMeshes.door_clock_casing(DOOR_CLOCK_M)
	casing.material_override = PropMeshes.weathered_material(Palette.BRASS, 0.52, 0.52, 0.0, "clock_brass")
	clock.add_child(casing)
	var dial := MeshInstance3D.new()
	dial.mesh = PropMeshes.door_clock_face(DOOR_CLOCK_M)
	dial.position = Vector3(0.0, 0.0, 0.05)
	dial.material_override = PropMeshes.weathered_material(Palette.LEDGER.darkened(0.12), 0.78, 0.06, 0.0, "clock_face")
	clock.add_child(dial)
	var ink := _solid(Palette.CHARCOAL)
	var hour := MeshInstance3D.new()
	hour.mesh = PropMeshes.door_clock_hand(0.1, DOOR_CLOCK_M * 0.3)
	hour.position = Vector3(0.0, DOOR_CLOCK_M * 0.15, 0.1)
	hour.material_override = ink
	hour.name = "HourHand"
	clock.add_child(hour)
	var minute := Node3D.new()
	minute.position = Vector3(0.0, 0.0, 0.12)
	minute.rotation.z = deg_to_rad(30.0)
	clock.add_child(minute)
	var min_hand := MeshInstance3D.new()
	min_hand.mesh = PropMeshes.door_clock_hand(0.07, DOOR_CLOCK_M * 0.42)
	min_hand.position = Vector3(0.0, DOOR_CLOCK_M * 0.21, 0.0)
	min_hand.material_override = ink
	minute.add_child(min_hand)
	_range_tree(s, SITE_VIEW_END_M, s.view)


func _radio_tell(s: Site, sound: String) -> void:
	var aerial: Node3D = FindKit.part("FindAerial", s)
	var ax := WALL_HALF_W + 0.5
	var ay := WALL_HEIGHT
	var az := -1.0
	if s.has_meta("front_state"):
		var fsz: Vector3 = (s.get_meta("front_state") as Dictionary).get("size", Vector3(WALL_HALF_W * 2.0, WALL_HEIGHT, 1.0))
		# Outside the shell, where there is one that would otherwise hide the mast in its wall.
		ax = maxf(fsz.x * 0.5, SecretFronts.shell_reach(s.get_meta("front_state"))) + 0.65
		ay = 0.0
		az = 0.0
	if aerial != null:
		aerial.position = Vector3(ax, ay, az)
	else:
		aerial = _mesh_box(s, Vector3(0.12, FIND_AERIAL_M, 0.12), Vector3(ax, ay + FIND_AERIAL_M * 0.5, az),
			_solid(Palette.BRASS))
	aerial.name = "FindAerial"
	s.wall.add_child(_find_sound(sound, Secrets.RADIO_HEAR_M))


func _find_sound(id: String, reach: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = "FindTell"
	p.stream = SfxBank.loop_stream(id)
	p.bus = PlaceBus.LANE
	p.volume_db = SfxBank.trim_db(id)
	p.unit_size = reach * 0.25
	p.max_distance = reach
	p.position = Vector3(0.0, 2.0, 0.6)
	p.autoplay = true
	return p


func _hang_room_log(s: Site, room_id: String) -> void:
	var room: Dictionary = Secrets.room_by_id(room_id)
	_hang_board(s, "Secret_" + room_id, String(room["name"]), String(room["log"]))
	s.set_meta("room", room_id)
	if s.get_meta("front", "") != SecretFronts.OWN:
		_chalk_tally(s.wall)
		_hang_glove(s)
	_range_tree(s, SITE_VIEW_END_M, s.view)


func _hang_board(s: Site, site_name: String, title: String, text: String) -> void:
	s.name = site_name
	var board_y := ROOM_LOG_HEIGHT
	var board_z := -WALL_DEPTH + 0.06
	var has_front := s.has_meta("front_state")
	if has_front:
		var bp: Vector3 = (s.get_meta("front_state") as Dictionary).get("board_pos", Vector3(0.0, ROOM_LOG_HEIGHT, -WALL_DEPTH + 0.06))
		board_y = bp.y
		board_z = bp.z
	var frame: Node3D = FindKit.part("FindBoardFrame", s)
	var board: Node3D = FindKit.part("FindBoard", s)
	if frame != null and board != null:
		frame.position = Vector3(0.0, board_y, board_z - 0.04)
		board.position = frame.position
		(board as MeshInstance3D).material_override = _solid(Palette.CHARCOAL)
	else:
		frame = _mesh_box(s, Vector3(ROOM_BOARD_SIZE.x + 0.3, ROOM_BOARD_SIZE.y + 0.3, 0.08),
			Vector3(0.0, board_y, board_z), _solid(Palette.BRASS))
		board = _mesh_box(s, Vector3(ROOM_BOARD_SIZE.x, ROOM_BOARD_SIZE.y, 0.08),
			Vector3(0.0, board_y, board_z + 0.04), _solid(Palette.CHARCOAL))
	frame.name = "RoomBoardFrame"
	board.name = "RoomBoard"
	var label := Label3D.new()
	label.name = "RoomLog"
	label.text = "%s\n%s" % [title.to_upper(), text]
	label.position = Vector3(0.0, board_y, board_z + 0.1)
	label.font_size = 40
	label.outline_size = 4
	label.outline_modulate = Palette.CHARCOAL
	label.width = ROOM_LOG_WIDTH_PX
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Palette.LEDGER
	label.render_priority = 2
	label.outline_render_priority = 1
	s.add_child(label)
	if has_front:
		var fs: Dictionary = s.get_meta("front_state")
		var bnodes: Array = fs.get("board_nodes", [])
		for n in [frame, board, label]:
			n.visible = false
			bnodes.append(n)
		fs["board_nodes"] = bnodes


func _chalk_tally(wall: Node3D) -> void:
	var chalk := _solid(Palette.LEDGER)
	var tally := Node3D.new()
	tally.name = "RoomTally"
	var pos := ROOM_TALLY_AT
	var owner: Node = wall.get_parent()
	if owner != null and owner.has_meta("front_state"):
		var fsz: Vector3 = (owner.get_meta("front_state") as Dictionary).get("size", Vector3(WALL_HALF_W * 2.0, WALL_HEIGHT, 1.0))
		pos = Vector3(-minf(fsz.x * 0.25, 2.2), 0.2, fsz.z * 0.5 + 0.06)
	tally.position = pos
	wall.add_child(tally)
	var stroke_mesh := PropMeshes.chalk_stroke(ROOM_TALLY_STROKE.x, ROOM_TALLY_STROKE.y)
	for k in 4:
		var stroke := MeshInstance3D.new()
		stroke.mesh = stroke_mesh
		stroke.material_override = chalk
		stroke.position = Vector3(-0.39 + k * 0.26, 0.0, 0.0)
		stroke.rotation.z = 0.06 * (k % 2 * 2 - 1)
		tally.add_child(stroke)
	var bar := MeshInstance3D.new()
	bar.mesh = PropMeshes.chalk_stroke(ROOM_TALLY_STROKE.x, ROOM_TALLY_STROKE.y * 1.25)
	bar.material_override = chalk
	bar.position = Vector3(0.0, 0.0, 0.01)
	bar.rotation.z = -1.05
	tally.add_child(bar)


func _hang_glove(s: Site) -> void:
	var glove := Node3D.new()
	glove.name = "RoomGlove"
	glove.position = ROOM_GLOVE_AT + Vector3(0.0, 0.0, 0.1 * ROOM_GLOVE_SCALE + 0.02)
	glove.basis = (Basis(Vector3.BACK, 0.22) * Basis(Vector3.RIGHT, -PI * 0.5)).scaled(Vector3.ONE * ROOM_GLOVE_SCALE)
	s.wall.add_child(glove)
	var hand := MeshInstance3D.new()
	hand.mesh = PropMeshes.work_glove_leather()
	hand.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.78, 0.12, 0.0, "glove_leather")
	glove.add_child(hand)
	var cuff := MeshInstance3D.new()
	cuff.mesh = PropMeshes.work_glove_cuff()
	cuff.material_override = PropMeshes.weathered_material(Palette.LEDGER.darkened(0.16), 0.88, 0.02, 0.0, "glove_cuff")
	glove.add_child(cuff)
	var peg := MeshInstance3D.new()
	peg.mesh = PropMeshes.work_glove_peg()
	peg.material_override = PropMeshes.weathered_material(Palette.CHARCOAL, 0.65, 0.45, 0.0, "glove_peg")
	glove.add_child(peg)


static var _parts := {}


static func _solid(color: Color) -> StandardMaterial3D:
	var key := "solid:" + color.to_html()
	if not _parts.has(key):
		_parts[key] = PropMeshes.weathered_material(color, 0.76, 0.22, 0.0, "act_" + color.to_html(false))
	return _parts[key]


func _mesh_box(parent: Node3D, size: Vector3, at: Vector3, mat: Material, solid := false) -> Node3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = PropMeshes.bevel_prop_box(size)
	mesh.material_override = mat
	if not solid:
		mesh.position = at
		parent.add_child(mesh)
		return mesh
	var body := _wall_body(parent, size, at)
	body.add_child(mesh)
	return body


func _wall_body(parent: Node3D, size: Vector3, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.physics_material_override = _wall_material()
	body.add_child(shape)
	body.position = at
	parent.add_child(body)
	return body


func _mesh_cylinder(parent: Node3D, radius: float, height: float, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = PropMeshes.fluted_plume_column(radius, radius, height)
	mesh.material_override = mat
	mesh.position = at
	parent.add_child(mesh)
	return mesh


func _physics_process(delta: float) -> void:
	if not _ahead.is_empty():
		var threaded: bool = ctx != null and ctx.terrain != null and ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds()
		var frame := Engine.get_process_frames()
		if _last_ahead_frame != frame:
			_last_ahead_frame = frame
			_ahead_frame_usec = 0
		if not threaded or _ahead_frame_usec < AHEAD_FRAME_BUDGET_USEC:
			var ahead_started := Time.get_ticks_usec()
			if _ahead.wait > 0:
				_ahead.wait -= 1
				if _ahead.wait == 0:
					_plan_ahead()
			elif _ahead.built.size() < _ahead.plan.sites.size():
				_step_ahead()
			_ahead_frame_usec += maxi(1, Time.get_ticks_usec() - ahead_started)
	if ctx == null or not ctx.flow.in_stage():
		return
	if _pending_stage and ctx.spawner != null and not ctx.calm:
		_pending_stage = false
		for s in sites:
			if s.id == "hauler_bounty" and s.brute == null and not s.done:
				_spawn_bounty(s)
	elif not _pending_bounties.is_empty() and ctx.spawner != null and not ctx.calm:
		if not _loading_glbs.has("res://assets/models/world_one/enemy_plated_brute.glb"):
			var bs: Site = _pending_bounties.pop_front()
			if is_instance_valid(bs) and bs.brute == null and not bs.done:
				_spawn_bounty(bs)
	var ball: Vector3 = ctx.player.ball_position()
	# A fallen rogue can reveal a room during play. Keep stone out of a rider's path.
	if not _wire_waiting.is_empty() and Vector2(ball.x, ball.z).distance_to(_wire_waiting.at) > Secrets.RADIO_HEAR_M:
		var room := _build(_wire_waiting.id, _wire_waiting.at, _wire_waiting)
		_dress_find(room)
		_attach_stage_site(room, {"id": _wire_waiting.id, "at": _wire_waiting.at, "spec": _wire_waiting})
		_wire_waiting = {}
	var turn := Engine.get_physics_frames()
	for s in sites:
		if not is_instance_valid(s):
			continue
		if not s.interior.is_empty() and not s.interior_collision_ready:
			var local: Vector3 = s.to_local(ball)
			if absf(local.x) <= s.footprint.x * 0.5 and absf(local.z) <= s.footprint.z * 0.5 \
					and local.y >= 0.0 and local.y <= s.footprint.y:
				_activate_interior_collision(s)
		var knock: String = s.view.knocked(ball, ctx.player.state.velocity)
		if knock != "":
			ctx.events.world_fact.emit(knock, ball)
		# A sign turns to the ball and speaks up in every second step, half of the signs in each.
		if (turn + s.get_index()) & 1 == 0:
			s.view.near(ball, 2)
			s.view.running(s.started)
		if s.rule.finishes == "trade":
			_watch_trade(s, ball)
			continue
		if s.rule.has("bundle"):
			step_pocket(s, delta, ball)
			_watch_pickup(s, ball)
			continue
		# The step that takes the ball out of reach still gets the full look, so a jump right through is seen.
		var far := _far_from_cache(s, ball)
		var far_ball: Vector3 = s.far_ball
		if far and far_ball.is_finite():
			_pass_cache_by(s, delta, ball)
			continue
		if s.lock != null:
			if not s.done and _rolls_through(s, ball, RATTLE_LEAD_S):
				_rattle(s)
			s.lock.step(delta, ball, ctx.player.state.velocity, ctx.player.kit.sprinting)
		if s.pending_drop != Vector3.INF:
			_finish_on_surface(s, s.pending_drop)
		elif not s.done:
			match String(s.rule["finishes"]):
				"relay":
					_watch_relay(s, delta, ball)
				"count":
					_watch_yard(s, delta, ball)
				"surge":
					_watch_surge(s, delta, ball)
				"pack_dead":
					_watch_ambush(s, ball, delta)
				"brute_dead":
					if is_instance_valid(s.brute) and s.bounty_active != s.brute.bounty_woken:
						s.bounty_active = s.brute.bounty_woken
						_activity_music(s.id, "telegraph" if s.bounty_active else "end")
				"wall_broken":
					_watch_gate(s, ball, delta)
					_watch_wall(s, ball)
			_advance_hazards(s, delta, ball)
		_watch_pickup(s, ball)
		if far:
			s.far_ball = ball
	for ward in wards:
		_watch_ward(ward, delta, ball)
	for plate in plates:
		_watch_plate(plate, ball)


func _planar(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func at_hand(ball: Vector3, held: Site = null) -> Site:
	if is_instance_valid(held) and _hand_metres(held, ball) <= LET_GO_M:
		return held
	var best: Site = null
	var best_m := AT_HAND_M
	for s in sites:
		var m := _hand_metres(s, ball)
		if m <= best_m:
			best = s
			best_m = m
	return best


func _hand_metres(s: Site, ball: Vector3) -> float:
	if not is_instance_valid(s) or s.done or s.failed or not s.started or s.has_meta("find") or s.rule.finishes == "trade":
		return INF
	if s.id == "hauler_bounty":
		return _planar(ball, s.brute.global_position) if is_instance_valid(s.brute) and s.brute.bounty_met else INF
	return 0.0 if s.surge_live else _planar(ball, s.global_position)


func _build_pocket(s: Site, spec: Dictionary) -> void:
	s.graph = spec.get("graph", _graph)
	s.difficulty = clampf(float(spec.get("difficulty", 1.0)), 1.0, float(s.rule.get("difficulty_cap", 3.0)))
	_show_reward(s)
	if "hazard" in s.rule.bundle:
		_build_hazard(s)
	match s.id:
		"movement_course":
			for offset in [12.0, 24.0, 36.0]:
				s.targets.append(ctx.terrain.drop_point(s.global_position.x + offset, s.global_position.z, 0.0))
		"objective_limit":
			s.targets.append(ctx.terrain.drop_point(s.global_position.x + 24.0, s.global_position.z, 0.0))
		"scattered_marks":
			if s.graph != null:
				var graph_id: int = s.graph.get_instance_id()
				if not _mark_pools.has(graph_id):
					_mark_pools[graph_id] = mark_candidates(s.graph)
				var pool: Array = _mark_pools[graph_id]
				for n in draw_marks(s.graph, ctx.rng.seed, pool):
					s.targets.append(s.graph.position(n))
			if s.targets.size() < 3:
				s.failed = true
	for target in s.targets:
		var marker := ActivityView.gem(String(s.rule.cue.view))
		s.add_child(marker)
		marker.global_position = target
		s.target_views.append(marker)


func _show_reward(s: Site) -> void:
	var suffix := "round_%d" % maxi(1, s.round) if s.id == "round_arena" else "clear"
	s.reward_parts = _reward_parts(s, suffix)
	var shown := stand_odds(s)
	s.view.say("%s — Tier %d (%s)" % [s.rule.cue.word, shown.tier, shown.reward_text])


func step_pocket(s: Site, delta: float, ball: Vector3) -> void:
	_watch_round_pickups(s, ball)
	if s.done or s.failed:
		return
	if s.id == "scattered_marks":
		for i in s.targets.size():
			if not s.taken.has(i) and _touches(ball, s.targets[i]):
				s.taken[i] = true
				s.marks_taken += 1
				s.target_views[i].visible = false
				_cue(s, "telegraph")
		if s.marks_taken == s.targets.size() and s.marks_taken >= 3:
			_finish(s, s.global_position)
		return
	if not s.started:
		if _planar(ball, s.global_position) > float(s.rule.ring) or absf(ball.y - s.global_position.y) > RING_HEIGHT or _warden_first():
			return
		if s.id in ["arena", "elite_arena", "round_arena", "ambush"] and (ctx.calm or ctx.spawner == null):
			return
		if s.id == "elite_arena" and _elite_arrivals >= 3:
			return
		s.started = true
		_cue(s, "telegraph")
		match s.id:
			"arena", "elite_arena":
				_spawn_pocket_pack(s, s.rule.pack)
				if s.pack.is_empty():
					_activity_music(s.id, "end")
					s.started = false
					return
				_begin_hazards(s, 1)
				if s.id == "elite_arena":
					_elite_arrivals += 1
					s.brute = s.pack.back()
					s.brute.died.connect(func(_at, _scrap): _elite_clear(s))
			"round_arena":
				_begin_round(s)
			"ambush":
				_begin_hazards(s, 1)
				_next_wave(s)
	_advance_hazards(s, delta, ball)
	match String(s.rule.finishes):
		"course":
			if s.next_target < s.targets.size() and _touches(ball, s.targets[s.next_target]):
				s.target_views[s.next_target].visible = false
				s.next_target += 1
			if s.next_target == s.targets.size():
				_finish(s, s.global_position)
		"timed_pickup":
			s.ticks += 1
			if s.ticks > int(s.rule.limit_ticks):
				s.failed = true
				s.view.finish()
				for marker in s.target_views:
					marker.visible = false
				ctx.events.event_ended.emit(s.id, "lost")
			elif _touches(ball, s.targets[0]):
				s.target_views[0].visible = false
				_finish(s, s.global_position)
		"arena":
			if _alive(s.pack) == 0:
				_finish(s, s.global_position)
		"elite":
			if is_instance_valid(s.brute) and s.brute.is_dead():
				_elite_clear(s)
		"waves":
			if _alive(s.pack) == 0:
				if s.wave == s.rule.waves.size():
					_finish(s, s.global_position)
				else:
					_next_wave(s)
		"rounds":
			if s.awaiting_round:
				if s.fog.active:
					s.awaiting_round = false
					var kinds := []
					for i in maxi(s.round_elements.size(), floori(s.round_credits / float(s.rule.enemy_credit))):
						kinds.append(s.round_elements[i % s.round_elements.size()])
					if not s.interior.is_empty():
						kinds.clear()
						for i in maxi(s.rule.pack.size(), floori(s.round_credits / float(s.rule.enemy_credit))):
							kinds.append(s.rule.pack[i % s.rule.pack.size()])
					_spawn_pocket_pack(s, kinds)
			elif _alive(s.pack) == 0:
				_pay_round(s)
				if s.round == int(s.rule.rounds):
					_finish(s, s.global_position)
				else:
					_begin_round(s)


func _touches(ball: Vector3, at: Vector3) -> bool:
	return _planar(ball, at) <= PICKUP_REACH and absf(ball.y - at.y) <= PICKUP_HEIGHT


func _build_hazard(s: Site) -> void:
	if not s.interior.is_empty():
		for box in s.interior.hazards:
			var hazard := PocketFog.new()
			s.add_child(hazard)
			var centre := s.global_position + Vector3(box.at[0], 0, box.at[1])
			var size := Vector3(box.size[0], box.size[1], box.size[2])
			if s.drawn:
				centre = s.to_global(Vector3(box.at[0], 0, box.at[1]))
				size = (s.global_basis * size).abs()
				hazard.top_level = true
				hazard.global_transform = Transform3D.IDENTITY
			hazard.setup(centre, size, POCKET_SAFE_M, POCKET_DAMAGE_PER_S, ctx.rng.seed)
			s.hazards.append(hazard)
		if not s.hazards.is_empty():
			s.fog = s.hazards[0]
		return
	s.fog = PocketFog.new()
	s.add_child(s.fog)
	s.fog.setup(s.global_position, s.footprint, POCKET_SAFE_M, POCKET_DAMAGE_PER_S, ctx.rng.seed)
	s.hazards.append(s.fog)


func _begin_hazards(s: Site, round_number: int) -> void:
	for hazard in s.hazards:
		hazard.begin(round_number)


func _advance_hazards(s: Site, delta: float, ball: Vector3) -> void:
	for hazard in s.hazards:
		for fact in hazard.advance(delta, ball):
			if fact.kind == "world":
				ctx.events.world_fact.emit(fact.fact, fact.at)
		var damage: float = hazard.damage_at(ball) * delta
		if damage > 0.0:
			ctx.run.damage(damage, "pocket_veil")


func _activity_music(id: String, phase: String, sound := "") -> void:
	var presentation: Node = ctx.root.get_node_or_null("Presentation")
	if presentation == null:
		return
	if sound != "":
		presentation.audio.play(sound)
	if presentation.audio.has_method("activity_cue"):
		presentation.audio.activity_cue(id, phase)


func _cue(s: Site, phase: String) -> void:
	var kind := String(s.rule.cue[phase])
	var row := EventKinds.row(kind)
	_activity_music(s.id, phase, kind)
	s.view.cue(String(row.shape), row.color)


func _pocket_roll(s: Site, suffix: String, count := 1) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = Interact.luck_seed(ctx.rng.seed, ctx.run.run_id, ctx.run.stage, s.id + suffix)
	return Parts.roll(rng, pay_table(s).rarities, ctx.run.class_id(), ctx.run.parts, count)


func _reward_parts(s: Site, suffix: String) -> Array:
	var table := pay_table(s)
	if table.named != "":
		return [table.named]
	return _pocket_roll(s, suffix, int(s.rule.pay.parts))


func _heal(s: Site) -> void:
	if s.heal_paid or not "heal" in s.rule.get("bundle", []):
		return
	ctx.run.heal(ctx.run.max_hp * POCKET_HEAL_SHARE)
	s.heal_paid = true


func _elite_clear(s: Site) -> void:
	if not is_instance_valid(s) or s.done:
		return
	for enemy in s.pack:
		if is_instance_valid(enemy) and enemy != s.brute:
			enemy.queue_free()
	s.pack.clear()
	s.brute = null
	_finish(s, s.global_position)


# Sites are shared by all three worlds. The crew that answers one is not.
func muster(kinds: Array) -> Array[Dictionary]:
	var world: int = ctx.stages.world_of(ctx.run.stage)
	var local := kinds.map(func(kind) -> String: return miniboss_kind_for_world(world) if String(kind) == "miniboss" else String(kind))
	return PackMuster.form(local, world, int(ctx.run.stage))


const CREW_DOORS := ["pocket", "ring", "relay", "outpost", "stocktake", "hauler"]


# Sends a site's crew through one of its doors now, whatever the ball is doing.
func call_crew(door: String, s: Site) -> void:
	var ball: Vector3 = ctx.player.ball_position()
	match door:
		"pocket":
			_spawn_pocket_pack(s, s.rule.pack)
		"ring":
			_spawn_pack(s)
		"relay":
			_relay_pack(s, ball)
		"outpost":
			_release_crew(s)
		"stocktake":
			s.yard_owed = muster(s.rule.pack).map(func(rank: Dictionary) -> Array: return [rank, 1.0])
			while not s.yard_owed.is_empty():
				_yard_arrive(s, ball)
		"hauler":
			_spawn_bounty(s)


func call_guard(w: MendWard) -> void:
	_raise_guard(w, ctx.player.ball_position())


func _spawn_pocket_pack(s: Site, kinds: Array) -> void:
	s.pack.clear()
	var ranks := muster(kinds)
	var positions := pocket_positions(s, ranks.size())
	if positions.size() != ranks.size():
		s.failed = true
		for hazard in s.hazards:
			hazard.stop()
		return
	for i in ranks.size():
		var spot: Vector3 = positions[i]
		var enemy = PackMuster.send(ctx.spawner, ranks[i], ctx.terrain.drop_point(spot.x, spot.z, SPAWN_CLEARANCE))
		if enemy != null:
			_track_attacker(s.pack, enemy)
			s.spawn_positions.append(enemy.global_position)


func pocket_positions(s: Site, count: int) -> Array:
	if not s.interior.is_empty():
		return _library_positions(s, count)
	var result := []
	for i in count:
		var angle := PACK_TURN + TAU * float(i) / count
		var point := s.global_position + Vector3(cos(angle), 0, sin(angle)) * float(s.rule.ring)
		if s.id == "ambush" and s.interior.is_empty():
			if s.graph == null:
				return []
			var candidates: PackedInt32Array = s.graph.disc_nodes(Vector2(point.x, point.z), float(s.rule.ring))
			var eligible := PackedInt32Array()
			for n in candidates:
				if s.graph.flags(n) & ParkGraph.DOOR_OK != 0 and s.graph.flags(n) & ParkGraph.LINE == 0:
					eligible.append(n)
			var node: int = s.graph.nearest_in(eligible, point)
			if node < 0:
				return []
			point = s.graph.position(node)
		result.append(point)
	return result


func _library_positions(s: Site, count: int) -> Array:
	var entry := Vector2(s.interior.entry_spot[0], s.interior.entry_spot[1])
	var rear := entry.angle() + PI
	var radius := maxf(float(s.rule.ring), minf(s.footprint.x, s.footprint.z) * 0.35)
	var result := []
	for i in count:
		var angle := rear - PI * 0.25 + PI * 0.5 * (float(i) + 0.5) / count
		result.append(s.to_global(Vector3(cos(angle), 0, sin(angle)) * radius))
	return result


func _next_wave(s: Site) -> void:
	var kinds: Array = s.rule.waves[s.wave]
	s.wave += 1
	_spawn_pocket_pack(s, kinds)


func _begin_round(s: Site) -> void:
	s.round += 1
	s.round_elements.append(s.rule.elements[s.round - 1])
	s.round_credits = (float(s.rule.base) + float(s.rule.step) * (s.round - 1)) * s.difficulty
	s.awaiting_round = true
	_begin_hazards(s, s.round)
	_show_reward(s)


func _pay_round(s: Site) -> void:
	for hazard in s.hazards:
		hazard.stop()
	s.heal_paid = false
	_heal(s)
	var picks: Array = s.reward_parts.duplicate()
	_lay_round_reward(s, s.fog.committed.safe_at, picks, _touches(ctx.player.ball_position(), s.fog.committed.safe_at))
	s.round_payments += 1
	_cue(s, "clear")


func _lay_round_reward(s: Site, at: Vector3, parts: Array, inside: bool) -> void:
	var pickup := ActivityView.gem(String(s.rule.cue.view))
	s.add_child(pickup)
	pickup.global_position = at
	s.round_rewards.append({"pickup": pickup, "parts": parts, "inside": inside})


func _watch_round_pickups(s: Site, ball: Vector3) -> void:
	for reward in s.round_rewards.duplicate():
		var now := _touches(ball, reward.pickup.global_position)
		if now and not reward.inside:
			for part in reward.parts:
				ctx.run.add_part(_paid(s, part), String(s.rule.pay.source))
			pay_scrap(s, reward.pickup.global_position)
			reward.pickup.queue_free()
			s.round_rewards.erase(reward)
			_cue(s, "pay")
		else:
			reward.inside = now


static func mark_far_m(graph) -> float:
	var farthest := 0.0
	for n in graph.node_count():
		if graph.flags(n) & ParkGraph.DOOR_OK != 0 and is_finite(graph.d_spawn_node(n)):
			farthest = maxf(farthest, graph.d_spawn_node(n))
	return farthest * 0.5


static func mark_candidates(graph) -> Array:
	var far := mark_far_m(graph)
	var nodes := []
	for n in graph.node_count():
		if graph.flags(n) & ParkGraph.DOOR_OK != 0 and is_finite(graph.d_spawn_node(n)) and is_finite(graph.d_landmark_node(n)) and graph.d_spawn_node(n) >= far:
			nodes.append(n)
	nodes.sort_custom(func(a, b): return graph.d_spawn_node(a) < graph.d_spawn_node(b))
	var pool := []
	if nodes.is_empty():
		return pool
	var anchor := PackedInt32Array([nodes[0]])
	var from_anchor: PackedByteArray = graph.reach(anchor)
	var to_anchor: PackedFloat32Array = graph.search(anchor, true)
	nodes = nodes.filter(func(n): return from_anchor[n] != 0 and is_finite(to_anchor[n]))
	for i in mini(MARK_POOL_SIZE, nodes.size()):
		pool.append(nodes[roundi(float(i) * (nodes.size() - 1) / (MARK_POOL_SIZE - 1))])
	return pool


static func draw_marks(graph, seed_value: int, pool: Array = []) -> Array:
	if pool.is_empty():
		pool = mark_candidates(graph)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var count := rng.randi_range(3, 4)
	var candidates := pool.duplicate()
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = swap
	var marks := []
	for n in candidates:
		if marks.all(func(other): return absf(graph.d_spawn_node(n) - graph.d_spawn_node(other)) >= MARK_SPACING_M):
			marks.append(n)
			if marks.size() == count:
				return marks
	return marks


func event_in_progress() -> bool:
	for site in sites:
		if not is_instance_valid(site) or site.done or site.failed or site.rule.finishes == "trade":
			continue
		if site.rule.finishes == "brute_dead":
			if site.bounty_active:
				return true
		elif site.started or site.warning_left >= 0.0:
			return true
	return false


# A Warden's fight comes before every side job: none starts by itself while it runs.
func _warden_first() -> bool:
	return ctx.flow != null and ctx.flow.has_method("big_fight_on") and ctx.flow.big_fight_on()


# The jobs that were running when a Warden's fight begins make way for it. Water that already carries the ball runs
# out by itself, and a crew that is out can still be beaten.
func _step_back() -> void:
	_forfeit_yards()
	for s in sites:
		if not is_instance_valid(s) or s.done or s.failed:
			continue
		if s.warning_left >= 0.0:
			s.warning_left = -1.0
			_activity_music(s.id, "end")
		if not s.started:
			continue
		if s.relay != null:
			s.relay.call_off()
			_let_rest(s)
			ctx.events.event_ended.emit(s.id, "canceled")
		elif s.course != null and not s.surge_live:
			_let_rest(s)
			if not s.surge_row.is_empty():
				sluice_closed.emit(s.surge_row)


func _let_rest(s: Site) -> void:
	s.started = false
	s.relay_cooldown = float(s.rule["retry_s"])


func live_camp_sites() -> Array:
	var out := []
	for s in sites:
		if not is_instance_valid(s) or s.done or s.id != "enemy_camp" or s.camp_piece_id == "":
			continue
		if not s.camp_piece_id.begins_with("camp_") and not _is_camp_machine_broken(s):
			var yaw_deg := rad_to_deg(atan2(-s.global_position.x, -s.global_position.z))
			var smoke3 := EnemyCampBodies.smoke_world(s.camp_enemy_kind, s.global_position, yaw_deg)
			out.append({"id": s.row_id if s.row_id != "" else s.camp_piece_id, "at": s.global_position, "smoke_at": smoke3})
	return out


func rebuild_stage_sites(retry := false) -> void:
	_enter_stage(retry)


func step_camp_watch(s: Site, ball: Vector3, delta := 1.0 / 60.0) -> void:
	_watch_ambush(s, ball, delta)


# What holds the outposts' machines: they are hit and asked for by `camp_piece_id`.
func camp_machines() -> Variant:
	return _camp_destructibles()


func _camp_destructibles() -> Variant:
	var pieces = ctx.get("destructibles") if ctx != null else null
	if pieces != null and is_instance_valid(pieces):
		return pieces
	var existing := get_node_or_null("CampActivityDestructibles")
	if existing != null and is_instance_valid(existing) and not existing.is_queued_for_deletion():
		return existing
	var fallback := Destructibles.new()
	fallback.name = "CampActivityDestructibles"
	fallback.build({"destructible_rows": []}, {"ctx": ctx, "root": self, "no_visuals": not ParkTerrain.draw_regions})
	return fallback


func _host_camp_machine(s: Site) -> void:
	var kinds: Array = muster(s.rule.get("pack", [])).map(func(rank: Dictionary) -> String: return rank["kind"])
	var enemy_kind := String(kinds[0]) if not kinds.is_empty() else "chaser"
	var suffix := s.row_id if s.row_id != "" else "%d_%d" % [roundi(s.global_position.x), roundi(s.global_position.z)]
	var piece_id := "activity_camp_" + suffix
	var pieces = _camp_destructibles()
	if pieces == null:
		return
	s.camp_piece_id = piece_id
	s.camp_enemy_kind = enemy_kind
	s.camp_broken = false
	var yaw_deg := rad_to_deg(atan2(-s.global_position.x, -s.global_position.z))
	var mouth := EnemyCampBodies.door_world(enemy_kind, s.global_position, yaw_deg)
	s.crew_forward = EnemyCampBodies.door_forward(enemy_kind, yaw_deg)
	var side := s.crew_forward.cross(Vector3.UP)
	s.crew_exits.clear()
	for i in kinds.size():
		var slot := mouth + side * (float(i) - (kinds.size() - 1) * 0.5) * 1.6 * PackMuster.CREW_SIZE
		s.crew_exits.append(ctx.terrain.drop_point(slot.x, slot.z, 1.0))
	if pieces.has_piece(piece_id):
		return
	var row := EnemyCampBodies.make_piece_row(
		piece_id, enemy_kind, s.global_position, yaw_deg, 60.0, "ram", 0, ParkTerrain.draw_regions,
		{
			"on_break": func(_id: String, at: Vector3) -> void: _on_activity_camp_broken(s, at),
		})
	pieces.add_piece(row)


func _on_activity_camp_broken(s: Site, at: Vector3) -> void:
	if not is_instance_valid(s):
		return
	s.camp_broken = true
	_knockdown_pack(s, at)
	if ctx != null and ctx.events != null and is_instance_valid(ctx.events):
		ctx.events.world_fact.emit("camp_broken", at)


func _knockdown_pack(s: Site, at: Vector3) -> void:
	var pieces = ctx.get("destructibles") if ctx != null else null
	for enemy in s.pack:
		if enemy == null or not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var away: Vector3 = enemy.global_position - at
		away.y = 0.0
		var dir := away.normalized() if away.length_squared() > 0.0001 else Vector3.FORWARD
		if enemy.has_method("knockdown"):
			enemy.knockdown(3.0, dir + Vector3.UP * 0.35, 16.0)
		elif enemy.has_method("knock"):
			enemy.knock(dir + Vector3.UP * 0.35, 16.0)
		if pieces != null and is_instance_valid(pieces) and pieces.has_method("spawn_sparks"):
			pieces.spawn_sparks(enemy.global_position + Vector3.UP * 0.9, 8, Vector3.UP, 12.0)


func _is_camp_machine_broken(s: Site) -> bool:
	if s.camp_piece_id == "":
		return true
	if s.camp_broken:
		return true
	var pieces = ctx.get("destructibles") if ctx != null else null
	if pieces == null or not is_instance_valid(pieces):
		pieces = get_node_or_null("CampActivityDestructibles")
	if pieces == null or not is_instance_valid(pieces) or not pieces.has_piece(s.camp_piece_id):
		return true
	return String(pieces.state_of(s.camp_piece_id)) == "shattered"


func _watch_ambush(s: Site, ball: Vector3, delta: float) -> void:
	if s.done:
		return
	var machine_dead := _is_camp_machine_broken(s)
	if s.id == "enemy_camp" and machine_dead:
		if _alive(s.pack) == 0:
			_finish(s, s.global_position)
		elif s.stakes != null and not s.crew_left:
			# The post is down and its crew still holds it.
			s.crew_left = true
			s.stakes.set_stakes(s.rule.pay.merged({"held_do": "Smash its crew for a part"}, true))
		return
	if not s.started:
		if ctx.calm or not ctx.can_spawn() or _warden_first():
			return
		if s.warning_left < 0.0:
			if _planar(ball, s.global_position) > float(s.rule["ring"]) or absf(ball.y - s.global_position.y) > RING_HEIGHT:
				return
			if s.id == "enemy_camp":
				if not _mouth_clear(s, ball):
					return
				_camp_destructibles().open_piece_door(s.camp_piece_id)
				s.warning_left = OUTPOST_WARNING
				_activity_music(s.id, "telegraph")
				return
			_spawn_pack(s)
			if s.started:
				_activity_music(s.id, "telegraph")
		else:
			s.warning_left -= delta
			if s.warning_left <= 0.0:
				s.warning_left = -1.0
				if _mouth_clear(s, ball):
					_release_crew(s)
		return
	if _alive(s.pack) == 0 and machine_dead:
		if s.id == "ambush_altar":
			ctx.events.ambush_ended.emit(s.id, true, s.global_position)
		_finish(s, s.global_position)


# A player may roll into any of the final slots during the warning.
func _mouth_clear(s: Site, ball: Vector3) -> bool:
	for point in s.crew_exits:
		if _planar(point, ball) < OUTPOST_CLEARANCE:
			return false
	return true


func _release_crew(s: Site) -> void:
	var ranks := muster(s.rule.pack)
	for i in ranks.size():
		var enemy = PackMuster.send(ctx.spawner, ranks[i], s.crew_exits[i])
		if enemy != null:
			_track_attacker(s.pack, enemy)
			enemy.rally_to(s.crew_exits[i] + s.crew_forward * 4.0, 0.65)
	s.started = not s.pack.is_empty()
	if s.started:
		if not s.interior.is_empty():
			_begin_hazards(s, 1)
		if s.fog != null:
			s.fog.begin(1)


func _spawn_pack(s: Site) -> void:
	if not s.interior.is_empty():
		_spawn_pocket_pack(s, s.rule.pack)
		s.started = not s.pack.is_empty()
		if s.started:
			_begin_hazards(s, 1)
		return
	var kinds := muster(s.rule["pack"])
	s.pack.clear()
	var entry: Vector3 = ctx.player.ball_position() - s.global_position
	var first := atan2(entry.z, entry.x) + PI + PACK_TURN
	for i in kinds.size():
		var a := first + TAU * float(i) / kinds.size()
		var spot := s.global_position + Vector3(cos(a), 0.0, sin(a)) * float(s.rule["ring"])
		var enemy = PackMuster.send(ctx.spawner, kinds[i], ctx.terrain.drop_point(spot.x, spot.z, SPAWN_CLEARANCE))
		if enemy != null:
			_track_attacker(s.pack, enemy)
	s.started = not s.pack.is_empty()
	if s.started and s.fog != null:
		s.fog.begin(1)


static func _track_attacker(pack: Array, enemy: Node3D) -> void:
	pack.append(enemy)
	# The same body can return in another fight. Keep slots stable if damage is iterating this pack.
	enemy.died.connect(func(_at: Vector3, _scrap: int):
		var index := pack.find(enemy)
		if index >= 0:
			pack[index] = null, CONNECT_ONE_SHOT)


static func _compact_pack(pack: Array) -> void:
	for index in range(pack.size() - 1, -1, -1):
		if not is_instance_valid(pack[index]):
			pack.remove_at(index)


static func _alive(pack: Array) -> int:
	var n := 0
	for enemy in pack:
		if is_instance_valid(enemy) and not (enemy.has_method("is_dead") and enemy.is_dead()):
			n += 1
	return n


func _build_relay(s: Site) -> void:
	var at := Vector2(s.global_position.x, s.global_position.z)
	s.relay = HoldRelay.new({"relay": at, "ring": at}, s.global_position.y)
	var post := RelayStake.new()
	post.relay = s.relay
	s.add_child(post)
	var spawn: Vector3 = ctx.terrain.spawn_point(ctx.run.stage)
	var toward := Vector2(spawn.x, spawn.z) - at
	toward = toward.normalized() if toward.length() > 0.01 else Vector2(0.0, -1.0)
	var post_at := at + toward * (float(s.rule["ring"]) + float(s.rule["post_out"]))
	post.global_position = ctx.terrain.drop_point(post_at.x, post_at.y, 0.0)
	post.setup(ctx, ctx.root.get_node("Interact"), {"id": "relay_stake_%d_%s" % [ctx.run.stage, s.name]})
	if _site_parent == null:
		ctx.root.get_node("Interact").register(post)
	s.stake_post = post
	s.view.say(s.relay.stake_line())


func relay_pack_cost(s: Site) -> float:
	return Cards.cost(s.rule["pack"])


func relay_miniboss_count(s: Site) -> int:
	return int(round(s.relay.miniboss_credit(1.0)))


func relay_budget(s: Site) -> int:
	var b: Dictionary = s.rule["budget"]
	var world: int = ctx.stages.world_of(ctx.run.stage)
	return mini(int(b["cap"]), int(b["start"]) + int(b["per_class"]) * maxi(0, ctx.run.heft_class() - 1) + int(b["per_world"]) * maxi(0, world - 1))


func relay_standing(s: Site) -> int:
	return _alive(s.pack) + _alive(s.minibosses)


func _watch_relay(s: Site, delta: float, ball: Vector3) -> void:
	var relay = s.relay
	# Its ring lies across the road, so a ball that only rolls through at 20 m/s or more starts nothing.
	var inside := _planar(ball, s.global_position) <= float(s.rule["ring"]) and absf(ball.y - s.global_position.y) <= HoldRelay.REACH_UP
	# It wakes while the ball stays and falls asleep faster than it woke.
	var stay_s := float(s.rule["stay_s"])
	s.relay_stay = minf(s.relay_stay + delta, stay_s) if inside else maxf(0.0, s.relay_stay - delta * RELAY_SLEEP)
	var rests: bool = s.relay_cooldown > 0.0 or not ctx.can_spawn() or _warden_first()
	s.view.wake(1.0 if s.started else 0.0 if rests else s.relay_stay / stay_s, relay.progress() if s.started or relay.kept else 0.0)
	# Amber is the goal's, and its lamp is up all the while: the ring is cream until it fills, then the player's own.
	s.view.ring_role("live" if s.started else "cream")
	if not s.started:
		s.view.say(relay.stake_line())
		s.relay_cooldown -= delta
		if rests or not inside or s.relay_stay < stay_s:
			return
		s.started = true
		# One that made way for a Warden goes on with the crew it had left to send.
		if not relay.kept:
			s.relay_credit = relay.pack_credit(relay_pack_cost(s) * int(s.rule["waves"]))
			s.minibosses_sent = 0
		relay.begin()
		s.relay_wave_s = 0.0
		s.relay_gap_s = 0.0
		s.relay_wave_left = 0
		s.relay_shown = -1.0
		ctx.events.event_started.emit(s.id)
	var outcome: String = relay.step(delta, ball, ctx.player.state.velocity)
	if relay.progress() - s.relay_shown >= RELAY_PROGRESS_STEP or (relay.progress() >= 1.0 and s.relay_shown < 1.0):
		s.relay_shown = relay.progress()
		ctx.events.event_progress.emit(s.id, s.relay_shown)
	s.view.say(relay.status())
	_compact_pack(s.pack)
	s.relay_wave_s -= delta
	s.relay_gap_s -= delta
	var cost := relay_pack_cost(s)
	var room := relay_budget(s) - relay_standing(s)
	var due: int = mini(relay_miniboss_count(s), int(floor((relay.progress() - float(s.rule["miniboss_at"])) / float(s.rule["miniboss_step"]))) + 1)
	if s.relay_wave_s <= 0.0 and s.relay_wave_left == 0 and s.relay_credit >= cost - 0.0001:
		s.relay_wave_left = relay.stakes + 1
		s.relay_wave_s = float(s.rule["wave_s"])
	if s.relay_gap_s <= 0.0:
		if s.minibosses_sent < due and room >= 1:
			_relay_miniboss(s)
		elif s.relay_wave_left > 0 and s.relay_credit >= cost - 0.0001 and room >= s.rule["pack"].size():
			_relay_pack(s, ball)
			s.relay_credit -= cost
			s.relay_wave_left -= 1
	if outcome == "won":
		s.stake_post.spent = true
		ctx.events.event_ended.emit(s.id, "won")
		ctx.events.milestone_won.emit(s.id)
		ctx.events.relay_stake_paid.emit(int(relay.stakes))
		_finish_on_surface(s, s.global_position + Vector3(0.0, 0.0, 6.0))
	elif outcome == "lost":
		ctx.events.event_ended.emit(s.id, "lost")
		s.started = false
		s.relay_cooldown = float(s.rule["retry_s"])


func drop_next_span() -> bool:
	for site in sites:
		if is_instance_valid(site.course) and site.course.has_method("drop_next_span"):
			site.course.drop_next_span()
			return true
	return false


func pump_loop(origin: Vector3) -> SurgeCourse.SurgeRun:
	# Continue the mouth around the drum, along the inside of the bank.
	var centre := Vector2(origin.x, origin.z)
	var mouth := Vector2(-26, -22).normalized()
	var route := PackedVector2Array()
	for i in 49:
		route.append(centre + mouth.rotated(-TAU * i / 48.0) * 26.0)
	var surge := SurgeCourse.SurgeRun.new({"route": route, "ring": route[0]}, 24.0)
	return surge


func _build_surge(s: Site, spec: Dictionary) -> void:
	var map = ctx.terrain.map()
	if not "park" in map or map.park.is_empty():
		return
	if spec.has("trough"):
		var ride := TroughCourse.new()
		s.add_child(ride)
		ride.setup(ctx, TroughCourse.Trough.row_in(map.park, spec.trough), ctx.terrain.has_method("worker_builds") and ctx.terrain.worker_builds())
		s.course = ride
		# In the middle of the mouth the sign would stand in front of the way in.
		var beside := ride.trough.beside_mouth(SIGN_BESIDE_M)
		s.view.sign_post.global_position = Vector3(beside.x, ctx.terrain.height(beside.x, beside.z), beside.z)
	elif String(spec.get("route", "")) != "":
		var course := SurgeCourse.new()
		s.add_child(course)
		var ring := Vector2(s.global_position.x, s.global_position.z)
		course.setup({"ring": ring, "route": spec.route}, ctx.tuning.f("cruise"), map.park, Callable(ctx.terrain, "height"))
		if course.model.route.points.size() < 2:
			course.queue_free()
			return
		s.course = course
	else:
		return
	var activity := String(spec.get("row", s.id))
	for row in map.park.get("event_rows", []):
		if row.kind == "sluice_surge" and row.trigger.get("on") == "activity" and row.trigger.get("value") == activity:
			s.surge_row = activity
			break


func _on_world_fact(kind: String, _at: Vector3) -> void:
	if kind == "rogue_downed" and _graph_map != "":
		for spec in _wire_sites():
			if not sites.any(func(s): return s.row_id == spec.row):
				_wire_waiting = spec
	if kind != "sluice_landed":
		return
	for s in sites:
		if is_instance_valid(s) and s.course != null and s.started and not s.surge_live and not s.done:
			_surge_begin(s)


func _surge_begin(s: Site) -> void:
	s.surge_live = true
	s.surge_shown = -1.0
	s.course.settle()
	s.course.model.begin()
	ctx.events.event_started.emit(s.id)


func _watch_surge(s: Site, delta: float, ball: Vector3) -> void:
	if s.course == null:
		return
	var model = s.course.model
	if not s.started:
		s.relay_cooldown -= delta
		var enters: bool = s.course.starts(ball) if s.course is TroughCourse else \
			_planar(ball, s.global_position) <= float(s.rule["ring"]) and absf(ball.y - s.global_position.y) <= RING_HEIGHT
		if s.relay_cooldown > 0.0 or not enters or _warden_first():
			return
		s.started = true
		# Open chutes have no siren to wait for. Score the first downhill pass.
		if s.surge_row.is_empty():
			_surge_begin(s)
			return
		# Down the trough the water comes first and the siren calls it, so no call is ever without its water.
		if s.course is TroughCourse:
			_surge_begin(s)
			sluice_opened.emit(s.surge_row)
			return
		s.surge_wait = float(s.rule["fallback_s"])
		s.view.say(SURGE_WORDS.open)
		sluice_opened.emit(s.surge_row)
		return
	if not s.surge_live:
		s.surge_wait -= delta
		if s.surge_wait <= 0.0:
			_surge_begin(s)
		return
	var velocity: Vector3 = ctx.player.state.velocity
	var outcome: String = model.step(delta, ball, velocity)
	ctx.player.add_external_accel(EventDirector.never_brake(s.course.shove(ball, velocity), velocity))
	s.course.show_live(outcome == "", fmod(model.elapsed * 2.0, 1.0))
	s.view.say(model.status() if not s.course is TroughCourse else "")
	if model.progress() - s.surge_shown >= RELAY_PROGRESS_STEP:
		s.surge_shown = model.progress()
		ctx.events.event_progress.emit(s.id, s.surge_shown)
	if outcome == "won":
		s.surge_live = false
		ctx.events.event_ended.emit(s.id, "won")
		if not s.surge_row.is_empty():
			sluice_closed.emit(s.surge_row)
		_finish(s, ball)
		s.view.say(SURGE_WORDS.won)
		s.inside_pickup = false
	elif outcome == "lost":
		s.surge_live = false
		s.started = false
		s.relay_cooldown = float(s.rule["retry_s"])
		s.course.show_live(false, 0.0)
		s.view.say(SURGE_WORDS.lost)
		ctx.events.event_ended.emit(s.id, "lost")
		if not s.surge_row.is_empty():
			sluice_closed.emit(s.surge_row)


func _relay_pack(s: Site, ball: Vector3) -> void:
	var kinds := muster(s.rule["pack"])
	var entry: Vector3 = ball - s.global_position
	var first := atan2(entry.z, entry.x) + PI + PACK_TURN
	for i in kinds.size():
		var a := first + TAU * float(i) / kinds.size()
		var spot := s.global_position + Vector3(cos(a), 0.0, sin(a)) * float(s.rule["ring"])
		var enemy = PackMuster.send(ctx.spawner, kinds[i], ctx.terrain.drop_point(spot.x, spot.z, SPAWN_CLEARANCE))
		if enemy != null:
			_track_attacker(s.pack, enemy)
	s.relay_gap_s = float(s.rule["pack_gap_s"])


func yard_standing(s: Site) -> int:
	return _alive(s.pack) + s.yard_owed.size()


func _watch_yard(s: Site, delta: float, ball: Vector3) -> void:
	var yard = s.yard
	if not s.started:
		if not ctx.can_spawn() or _warden_first():
			return
		if s.rule.has("siren_s"):
			if not _muster_lands(s, delta, ball):
				return
		elif _planar(ball, s.global_position) > float(s.rule["ring"]) or absf(ball.y - s.global_position.y) > RING_HEIGHT:
			return
		s.started = true
		var going: Vector3 = ctx.player.planar_velocity()
		var landed := Vector2(s.global_position.x, s.global_position.z)
		var heading := Vector2(going.x, going.z)
		yard.begin(landed, heading, func(lap: PackedVector2Array) -> bool: return clear_ground(lap, float(s.rule["ring"]), s))
		_yard_owe(s)
		ctx.events.event_started.emit(s.id)
	elif s.rule.has("siren_s"):
		var ground: Vector2 = yard.ground()
		var at: Vector3 = ctx.terrain.drop_point(ground.x, ground.y, 0.0)
		if not s.global_position.is_equal_approx(at):
			s.global_position = at
			s.view.ring.seat(ctx.terrain.height)
	var inside := _planar(ball, s.global_position) <= float(s.rule["ring"])
	_compact_pack(s.pack)
	s.yard_wait -= delta
	if s.yard_wait <= 0.0 and not s.yard_owed.is_empty():
		_yard_arrive(s, ball)
	match yard.step(delta, yard_standing(s)):
		"gate":
			s.view.ring_role("live")
		"count":
			s.view.ring_role("amber")
			s.yard_may_bank = false
			_yard_owe(s)
		"pile":
			_yard_owe(s)
	s.view.say("%s %d" % [s.rule.cue.word, yard.count])
	if s.yard_dress != null:
		s.yard_dress.step(delta, yard.gate_open, [ball] + s.pack.map(func(enemy): return enemy.global_position))
	if inside:
		s.yard_out = 0.0
		s.yard_may_bank = yard.gate_open
	elif yard.gate_open:
		if s.yard_may_bank:
			_yard_pay(s, yard.leave(), ball)
	else:
		s.yard_out += delta
		if s.yard_out >= float(s.rule["out_s"]):
			_yard_forfeit(s)


func _muster_lands(s: Site, delta: float, ball: Vector3) -> bool:
	if ctx.flow.engaged():
		return false
	if not s.yard_called:
		var close: bool = _planar(ball, s.global_position) <= float(s.rule["call_m"])
		if not close:
			s.yard_stood = false
			s.yard_check_wait = 0.0
			return false
		if s.yard_stood:
			return false
		if s.yard_check_wait > 0.0:
			s.yard_check_wait -= delta
			if s.yard_check_wait > 0.0:
				return false
		var siren_s := float(s.rule["siren_s"])
		var now := Vector2(ball.x, ball.z)
		var vel := Vector3.ZERO
		if ctx != null and ctx.player != null and ctx.player.state != null:
			vel = ctx.player.state.velocity
		var projected := now + Vector2(vel.x, vel.z) * siren_s
		s.yard_check_wait = MUSTER_CHECK_S
		s.yard_checks += 1
		if _high(ball) or not clear_ground(PackedVector2Array([now, projected]), float(s.rule["ring"]), s):
			return false
		s.yard_called = true
		s.yard_siren = siren_s
		s.yard_check_wait = 0.0
		s.yard_seeks = 0
		ctx.events.event_announced.emit(s.id, s.yard_siren, Vector3.INF)
		return false
	s.yard_siren -= delta
	if s.yard_siren > 0.0:
		return false
	var over := Vector2.INF
	s.yard_check_wait -= delta
	if s.yard_check_wait <= 0.0 or (s.yard_recall > 0.0 and s.yard_recall <= delta):
		s.yard_check_wait = MUSTER_SEEK_S
		over = _muster_place(s, ball)
	var lands := over != Vector2.INF
	var recalled := false
	if s.yard_recall > 0.0:
		s.yard_recall -= delta
		if s.yard_recall > 0.0:
			return false
		recalled = true
	if lands and not recalled and s.yard_siren < -MUSTER_LATE_S:
		lands = false
		var going: Vector3 = ctx.player.planar_velocity() * MUSTER_RECALL_S
		if clear_ground(PackedVector2Array([over + Vector2(going.x, going.z)]), float(s.rule["ring"]), s):
			s.yard_recall = MUSTER_RECALL_S
			ctx.events.event_announced.emit(s.id, MUSTER_RECALL_S, Vector3.INF)
			return false
	if not lands:
		if s.yard_siren < -MUSTER_WAIT_S:
			s.yard_called = false
			s.yard_stood = true
			s.yard_check_wait = 0.0
			ctx.events.event_ended.emit(s.id, "canceled")
		return false
	s.global_position = ctx.terrain.drop_point(over.x, over.y, 0.0)
	s.view.ring.seat(ctx.terrain.height)
	s.visible = true
	return true


func _high(ball: Vector3) -> bool:
	return ball.y - ctx.terrain.height(ball.x, ball.z) > RING_HEIGHT


# Where the ring comes down: under the ball, or else at a free place beside it that still holds it, or at last a short
# roll away. One distance is tried each time, ahead of the ball first.
func _muster_place(s: Site, ball: Vector3) -> Vector2:
	if _high(ball):
		return Vector2.INF
	var ring := float(s.rule["ring"])
	var under := Vector2(ball.x, ball.z)
	if clear_ground(PackedVector2Array([under]), ring, s):
		return under
	var rolls: Vector3 = ctx.player.planar_velocity()
	var ahead := atan2(rolls.z, rolls.x)
	var offs: Array = MUSTER_WIDE_M if s.yard_siren < -MUSTER_WIDEN_S else MUSTER_NEAR_M
	var off: float = offs[s.yard_seeks % offs.size()]
	s.yard_seeks += 1
	for k in [0, 1, -1, 2, -2, 3, -3, 4]:
		var at := under + Vector2.from_angle(ahead + PI * 0.25 * k) * off
		if absf(ctx.terrain.height(at.x, at.y) - ball.y) <= RING_HEIGHT and clear_ground(PackedVector2Array([at]), ring, s):
			return at
	return Vector2.INF


func clear_ground(points: PackedVector2Array, ring: float, but: Site = null) -> bool:
	return ground_fault(points, ring, but) == ""


func ground_fault(points: PackedVector2Array, ring: float, but: Site = null) -> String:
	var map = ctx.terrain.map()
	var keep := _keep_off(map)
	for other in sites:
		if other != but and is_instance_valid(other) and other.visible:
			keep.append({"at": Vector2(other.global_position.x, other.global_position.z), "r": float(other.rule.get("ring", 0.0)) + SITE_PAD_M})
	var inside: Rect2 = map.play_rect.grow(-ring)
	var reads := PackedVector2Array()
	# Check the same ground under a landing and every point of its lap.
	# Radial spokes can straddle a narrow ledge between terrain vertices.
	var cells := floori(ring / ParkTerrain.STEP)
	for z in cells + 1:
		for x in range(1 if z == 0 else -cells, cells + 1):
			var read := Vector2(x, z) * ParkTerrain.STEP
			if read.length() < RING_MIN_RUN_M or read.length() > ring:
				continue
			reads.append(read)
			reads.append(-read)
	var centres: PackedFloat64Array = ctx.terrain.heights(points)
	var under := PackedVector2Array()
	under.resize(reads.size())
	for i in points.size():
		var p := points[i]
		if not inside.has_point(p):
			return "edge"
		for row in keep:
			var local: Vector2 = p - row["at"]
			var reach: float = float(row["r"]) + ring
			if row.has("half"):
				local = local.rotated(deg_to_rad(float(row["yaw_deg"])))
				var half: Vector2 = row["half"]
				local = Vector2(maxf(0.0, absf(local.x) - half.x), maxf(0.0, absf(local.y) - half.y))
			if local.length() < reach:
				return "taken"
		for k in reads.size():
			under[k] = p + reads[k]
		var across: PackedFloat64Array = ctx.terrain.heights(under)
		for k in range(0, across.size(), 2):
			var lump: float = absf(across[k] + across[k + 1] - 2.0 * centres[i])
			var slope: float = absf(across[k] - across[k + 1]) / (2.0 * reads[k].length())
			if lump > RING_RISE_M or slope > RING_SLOPE:
				return "rise"
		if not GroundRoom.clear(get_world_3d().direct_space_state, ctx.terrain, p, minf(ring, MUSTER_PATH_M), MUSTER_ROOM_M):
			return "solid"
	return ""


func _keep_off(map) -> Array:
	if map != _keep_map:
		_keep_map = map
		_keep_rows = []
		for fight in (map.fight_sites() if map.has_method("fight_sites") else []):
			if fight.has("half"):
				_keep_rows.append({"at": fight["at"], "half": fight["half"], "yaw_deg": float(fight.get("yaw_deg", 0.0)), "r": 0.0})
			else:
				_keep_rows.append({"at": fight["at"], "r": float((fight["ring"] as Vector2).y)})
		for row in (map.park.get("contraption_rows", []) if "park" in map else []):
			var wide := CONTRAPTION_M
			for part in [row] + row.values().filter(func(v): return v is Dictionary):
				for n in (part.get("size", []) as Array) + [2.0 * float(part.get("radius", 0.0))]:
					wide = maxf(wide, float(n) * 0.5)
			for part in [row] + row.values().filter(func(v): return v is Dictionary):
				for key in ["at", "from", "to", "target"]:
					if part.get(key) is Array:
						_keep_rows.append({"at": Vector2(float(part[key][0]), float(part[key][-1])), "r": wide})
	return _keep_rows.duplicate()


func _yard_owe(s: Site) -> void:
	var strength: float = s.yard.strength(s.yard.count)
	for rank in muster(s.yard.pack(s.yard.count)):
		s.yard_owed.append([rank, strength])


func _yard_arrive(s: Site, ball: Vector3) -> void:
	var owed: Array = s.yard_owed.pop_front()
	var spot := _muster_side(s, ball) if s.rule.has("siren_s") else _yard_side(s, ball, s.yard_owed.size() % 5 - 2)
	var enemy = PackMuster.send(ctx.spawner, owed[0], ctx.terrain.drop_point(spot.x, spot.z, SPAWN_CLEARANCE), owed[1])
	if enemy != null:
		_track_attacker(s.pack, enemy)
	s.yard_wait = float(s.rule["arrive_s"])


# Opposite the ball across the ring.
func _yard_side(s: Site, ball: Vector3, turn: int) -> Vector3:
	var entry: Vector3 = ball - s.global_position
	var a := atan2(entry.z, entry.x) + PI + PACK_TURN * float(turn)
	return s.global_position + Vector3(cos(a), 0.0, sin(a)) * float(s.rule["ring"])


# The first count lands behind the ball, never on its way; later ones opposite it across the ring. Each stands on the
# ball's level and on nothing solid.
func _muster_side(s: Site, ball: Vector3) -> Vector3:
	var middle := Vector2(s.global_position.x, s.global_position.z)
	var from := Vector2(ball.x, ball.z)
	var rolls: Vector3 = ctx.player.planar_velocity()
	var side := middle - from
	if (s.yard.count == 1 and rolls.length() > MUSTER_ROLLS_MPS) or side.length() < RING_MIN_RUN_M:
		side = -Vector2(rolls.x, rolls.z)
		middle = from
	var turn: float = PACK_TURN * [-1, 1, 0][s.yard_owed.size() % 3]
	var best := middle + Vector2.from_angle(side.angle() + turn) * float(s.rule["ring"])
	for k in MUSTER_SIDES:
		var step: float = TAU / MUSTER_SIDES * ceilf(k * 0.5) * (1.0 if k % 2 == 0 else -1.0)
		var at := middle + Vector2.from_angle(side.angle() + turn + step) * float(s.rule["ring"])
		if absf(ctx.terrain.height(at.x, at.y) - ball.y) <= RING_HEIGHT and GroundRoom.clear(get_world_3d().direct_space_state, ctx.terrain, at, MACHINE_ROOM_M, MUSTER_ROOM_M):
			best = at
			break
	return Vector3(best.x, 0.0, best.y)


func _yard_pay(s: Site, pay: Dictionary, ball: Vector3) -> void:
	s.reward_parts = []
	var rarities: Array = pay.get("rarities", [])
	for i in rarities.size():
		var rng := RandomNumberGenerator.new()
		rng.seed = Interact.luck_seed(ctx.rng.seed, ctx.run.run_id, ctx.run.stage, "%s:%d" % [s.id, i])
		s.reward_parts.append_array(Parts.roll(rng, [rarities[i]], ctx.run.class_id(), ctx.run.parts + s.reward_parts, 1, s.reward_parts))
	var out: Vector3 = ball - s.global_position
	out.y = 0.0
	var at: Vector3 = ball + out.normalized() * float(s.rule["pay_ahead_m"])
	at = ctx.terrain.drop_point(at.x, at.z, 1.0)
	for i in int(pay.get("cores", 0)):
		ctx.run.add_core(String(s.rule["pay"]["source"]), at)
	var scrap := int(pay.get("scrap", 0))
	if scrap > 0:
		if s.reward_parts.is_empty():
			ctx.run.add_scrap(scrap, at)
		ctx.run.add_cogs(scrap)
	ctx.events.event_ended.emit(s.id, "won")
	if s.yard_dress != null:
		s.yard_dress.stand_down()
	_finish(s, at)


func _yard_forfeit(s: Site) -> void:
	s.yard.forfeit()
	s.yard_owed = []
	s.done = true
	if s.yard_dress != null:
		s.yard_dress.stand_down()
	s.view.finish()
	_remember(s, false, s.global_position)
	ctx.events.event_ended.emit(s.id, "lost")


func _forfeit_yards() -> void:
	for s in sites:
		if is_instance_valid(s) and s.yard != null and s.started and not s.done:
			_yard_forfeit(s)


static func miniboss_kind_for_world(world_num: int) -> String:
	return ParkDefs.MINIBOSSES[clampi(world_num, 1, 3)]


func carve_near(at: Vector3, reach: float) -> int:
	var carved := 0
	for s in sites:
		if not is_instance_valid(s) or s.wall == null or s.done:
			continue
		if Vector2(s.global_position.x - at.x, s.global_position.z - at.z).length() <= reach:
			_break_wall(s)
			carved += 1
	return carved


func _relay_miniboss(s: Site) -> void:
	var zone: Array = s.relay.miniboss_zone()
	var rng := RandomNumberGenerator.new()
	rng.seed = Interact.luck_seed(ctx.rng.seed, ctx.run.run_id, ctx.run.stage, "%s_miniboss_%d" % [s.id, s.minibosses_sent])
	var angle := rng.randf() * TAU
	var dist := rng.randf_range(zone[1].x, zone[1].y)
	var at: Vector2 = (zone[0] as Vector2) + Vector2(cos(angle), sin(angle)) * dist
	var world_num := int(ctx.stages.world_of(ctx.run.stage)) if ctx.stages != null and ctx.run != null else 1
	var mb_kind := miniboss_kind_for_world(world_num)
	var enemy = ctx.spawner.spawn_enemy(mb_kind, ctx.terrain.drop_point(at.x, at.y, BRUTE_DROP))
	if enemy == null and mb_kind != "miniboss":
		enemy = ctx.spawner.spawn_enemy("miniboss", ctx.terrain.drop_point(at.x, at.y, BRUTE_DROP))
	s.minibosses_sent += 1
	if enemy != null:
		s.minibosses.append(enemy)
	s.relay_gap_s = float(s.rule["pack_gap_s"])


# Nothing at a cache can answer a ball this far away: no gate moves, no part lies near it and no reward waits to drop.
func _far_from_cache(s: Site, ball: Vector3) -> bool:
	if s.rule["finishes"] != "wall_broken" or not s.gate_layers.is_empty() or s.pending_drop != Vector3.INF or not s.hazards.is_empty():
		return false
	var velocity: Vector3 = ctx.player.state.velocity
	var far := FAR_M + velocity.length() * FAR_S
	return _planar(ball, s.global_position) > far and (s.pickup == null or _planar(ball, s.pickup.global_position) > far)


# Only what runs on by itself: the clocks of its lock, and where the ball is for the step in which it comes near.
func _pass_cache_by(s: Site, delta: float, ball: Vector3) -> void:
	if s.lock != null:
		s.lock.step(delta, ball, ctx.player.state.velocity, ctx.player.kit.sprinting)
	s.far_ball = ball
	if s.pickup != null and not s.pickup_taken:
		s.pickup_ball = ball
		s.inside_pickup = false


func _watch_wall(s: Site, ball: Vector3) -> void:
	var v: Vector3 = ctx.player.state.velocity
	var toward := -(v.x * s.global_basis.z.x + v.z * s.global_basis.z.z)
	var local := s.to_local(ball)
	var half_w := WALL_HALF_W
	var tall := WALL_HEIGHT
	var front_z := 0.5
	if s.has_meta("front_state"):
		var fsz: Vector3 = (s.get_meta("front_state") as Dictionary).get("size", Vector3(WALL_HALF_W * 2.0, WALL_HEIGHT, 1.0))
		half_w = fsz.x * 0.5
		tall = fsz.y
		front_z = fsz.z * 0.5
	var ahead := local.z - front_z
	if s.far_ball.is_finite():
		s.was_ahead = s.to_local(s.far_ball).z - front_z
		s.far_ball = Vector3.INF
	var came := maxf(ahead, s.was_ahead)
	s.was_ahead = ahead
	# A blink crosses the front between two ticks.
	# A boost can lift the ball high over the whole cache, and the sign asked for it: it opens the wall from up there too.
	var high := INF if s.lock != null and s.lock.armed() else tall + 2.0
	if (came if s.rule.has("boost_only") else ahead) < -1.0 or ahead > WALL_REACH + maxf(0.0, toward) / 30.0 or absf(local.x) > half_w + 1.0 or local.y > high:
		return
	if _boost_opens(s, toward) if s.rule.has("boost_only") else toward >= ram_bar():
		_break_wall(s)
	elif ahead <= WALL_CONTACT and local.y < tall and s.gate_layers.is_empty():
		_refuse_ram(s, toward)


func _watch_gate(s: Site, ball: Vector3, delta: float) -> void:
	if s.wall == null or s.back_wall == null:
		return
	var shut := s.gate_layers.is_empty()
	var comes := _rolls_through(s, ball, GATE_LEAD_S)
	if shut and not comes and not _in_cache(s, ball, 0.0):
		return
	var walls: Array[StaticBody3D] = [s.wall]
	if bool(s.rule.get("through", false)):
		walls.append(s.back_wall)
	if shut:
		for wall in walls:
			s.gate_layers[wall] = wall.collision_layer
			wall.collision_layer = 0
		_gate_sound(s, GATE_CLUNK, GATE_DOWN_PITCH)
		_gate_sound(s, GATE_GRIND, GATE_DOWN_PITCH)
		if comes:
			_refuse_ram(s, ctx.player.planar_velocity().length())
	var was := s.gate_down
	s.gate_rising = not comes and not _in_cache(s, ball, GATE_BACK_M if s.gate_rising else GATE_CLEAR_M)
	if not s.gate_rising:
		s.gate_down = minf(1.0, was + delta / GATE_DROP_S)
	else:
		s.gate_down = maxf(0.0, was - delta / GATE_RISE_S)
	for wall in walls:
		wall.position.y += (was - s.gate_down) * GATE_SINK_M
	if walls.size() > 1:
		_show_back_wall(s, s.gate_down)
	if s.gate_down <= 0.0:
		for wall in walls:
			wall.collision_layer = s.gate_layers[wall]
		s.gate_layers = {}
		s.gate_rising = false
		_gate_sound(s, GATE_CLUNK, GATE_SHUT_PITCH)


func _gate_sound(s: Site, sound: String, pitch: float) -> void:
	var presentation: Node = ctx.root.get_node_or_null("Presentation")
	if presentation != null and presentation.get("audio") != null:
		presentation.audio.play_at("world_fact", s.global_position, 0.0, pitch, "SFX", sound)


# Whether the ball is between the cache's walls, or within `margin` of its front or back opening.
func _in_cache(s: Site, ball: Vector3, margin: float) -> bool:
	var local := s.to_local(ball)
	var ends := -0.5 if margin <= 0.0 else 0.5 + margin
	# The back wall is as wide as the cache with its side walls, and a wall must not rise into a ball beside the lane.
	var side := WALL_HALF_W if margin <= 0.0 else WALL_HALF_W + 1.0 + Tuning.RADIUS
	return absf(local.x) < side and local.z < ends and local.z > -WALL_DEPTH - ends \
			and local.y < WALL_HEIGHT + Tuning.RADIUS and local.y > -WALL_SINK


func _boost_locks() -> void:
	for s in sites:
		if is_instance_valid(s) and s.lock != null:
			s.lock.boost()


# A boost that counts opens the wall at any speed, also from a stand against it, but not on the way back from it.
func _boost_opens(s: Site, toward: float) -> bool:
	return s.lock != null and s.lock.counts() and toward > -GATE_LEAD_MS


# Whether the ball is within `lead` seconds of a wall of a cache for a boost that gives way to it, and will not break it.
func _rolls_through(s: Site, ball: Vector3, lead: float) -> bool:
	if s.lock == null:
		return false
	var local := s.to_local(ball)
	var way: Vector3 = s.global_basis.inverse() * ctx.player.state.velocity
	var middle := -WALL_DEPTH * 0.5
	var in_front := local.z > middle
	var closing := -way.z if in_front else way.z
	if closing < GATE_LEAD_MS or (s.lock.armed() if in_front else not bool(s.rule.get("through", false))):
		return false
	var after := maxf(0.0, absf(local.z - middle) - WALL_DEPTH * 0.5 - 1.0 - Tuning.RADIUS) / closing
	return after < lead and absf(local.x + way.x * after) < WALL_HALF_W + Tuning.RADIUS \
			and minf(local.y, local.y + way.y * after) < WALL_HEIGHT + Tuning.RADIUS


func _rattle(s: Site) -> void:
	if s.lock != null and s.lock.refuse(s.global_basis.inverse() * ctx.player.state.velocity):
		_gate_sound(s, LOCK_RATTLE, LOCK_PITCH)


func _refuse_ram(s: Site, toward: float) -> void:
	_rattle(s)
	var cue: Dictionary = s.rule.get("refused", {})
	if cue.is_empty() or toward < ctx.tuning.f("cruise") * float(cue["floor"]):
		return
	if not int(ctx.stages.world_of(ctx.run.stage)) in cue["worlds"]:
		return
	var frame := Engine.get_physics_frames()
	if s.refused_frame >= 0 and frame - s.refused_frame < int(float(cue["gap_s"]) * Engine.physics_ticks_per_second):
		return
	s.refused_frame = frame
	ctx.events.verb_failed.emit("roll", "under_bar", ctx.player.ball_position())


# The least speed of a ram that breaks a cache's wall.
func ram_bar() -> float:
	return ctx.tuning.f("cruise") * RAM_MIN_PER_CRUISE


func _slammed(at: Vector3, strength: float) -> void:
	if strength < ctx.player.slam_strength(ctx.tuning.f("cruise")) * SLAM_MIN_PER_CRUISE:
		return
	for s in sites:
		if s.wall == null or s.done or s.rule.has("boost_only"):
			continue
		var local: Vector3 = s.to_local(at)
		if local.z > 0.5 and local.z < 0.5 + SLAM_REACH and absf(local.x) <= WALL_HALF_W + 1.0:
			_break_wall(s)


func _open_back_wall(s: Site) -> void:
	if not bool(s.rule.get("through", false)):
		return
	if s.back_wall != null and s.back_wall.visible:
		s.back_wall.position += Vector3.DOWN * 400.0
		s.back_wall.visible = false
		s.back_wall.collision_layer = 0
	_show_back_wall(s, 1.0)


# The back wall is drawn in the shell: its Open shape sinks it into the ground.
func _show_back_wall(s: Site, open: float) -> void:
	if s.shell == null:
		return
	var idx := s.shell.find_blend_shape_by_name("Open")
	if idx >= 0:
		s.shell.set_blend_shape_value(idx, open)


func _break_wall(s: Site) -> void:
	if s.done:
		return
	s.wall.position += Vector3.DOWN * 400.0
	s.wall.visible = false
	_open_back_wall(s)
	if s.lock != null:
		s.lock.give()
	if s.has_meta("front_state"):
		var rolling: bool = ctx != null and ctx.player != null and ctx.player.state != null
		var ball_v: Vector3 = ctx.player.state.velocity if rolling else Vector3.ZERO
		var ball_at: Vector3 = ctx.player.ball_position() if rolling else Vector3.INF
		SecretFronts.break_open(s, s.get_meta("front_state"), s, Callable(SfxBank, "stream"), ball_v, ball_at)
	if s.fired_glow != null:
		s.fired_glow.emission_enabled = true
		s.fired_glow.emission = Palette.COPPER.lerp(Palette.SAND, 0.25)
		s.fired_glow.emission_energy_multiplier = FlashGuard.emit(CACHE_FIRED_GLOW.energy)
		var glow := s.fired_glow
		var pulse := s.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		pulse.tween_property(glow, "emission_energy_multiplier", 0.0, float(CACHE_FIRED_GLOW.fade_s)) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		pulse.tween_callback(func() -> void: glow.emission_enabled = false)
	ctx.events.world_fact.emit("wall_crumbled", s.global_position)
	if s.has_meta("find"):
		_found(s)
	elif s.has_meta("door") and ctx.get("codex") != null:
		ctx.codex.mark_discovered(String(Secrets.DOOR["codex"]["id"]), s.pedestal)
	_finish(s, s.pedestal)


func _found(s: Site) -> void:
	var tell: Node = s.wall.get_node_or_null("FindTell")
	if tell != null:
		tell.queue_free()
	WorldFx.fire("secret_found", s.pedestal + Vector3.UP)
	var wire := PilotStory.is_wire(s.row_id)
	if ctx.get("codex") != null:
		ctx.codex.mark_discovered(s.row_id if wire else Secrets.find_entry(s.row_id).codex.id, s.pedestal)
	if wire:
		var game: Object = ctx
		var was_free := PilotStory.patch_is_free(game.get("profile"))
		ctx.events.world_fact.emit(s.row_id, s.pedestal)
		if not was_free and PilotStory.patch_is_free(game.get("profile")):
			_wake_sleeper(s)


# The last of the wire rooms: whoever lay in it comes out to the ball, as from a cage. A body that is still being read
# from disk gets up once it is there: the ball does not wait for it.
func _wake_sleeper(s: Site) -> void:
	var root: Node = ctx.root
	var presentation := root.get_node_or_null("Presentation")
	var people: Node = presentation.get("neighbours") if presentation != null else null
	var woken := FindKit.wake(s) if people != null else {}
	if woken.is_empty():
		s.set_meta("wakes_late", true)
	else:
		var room := SecretFronts.room_of(s.get_meta("front_state", {}))
		var half_wide := room.x * 0.5 if room != Vector3.ZERO else WALL_HALF_W
		people.call("let_out_in_room", woken.body, woken.animator, "patch", s.global_position, -s.global_basis.z, half_wide)


func _spawn_bounty(s: Site) -> void:
	var at: Vector3 = ctx.terrain.drop_point(s.global_position.x, s.global_position.z, BRUTE_DROP)
	var hauler: Dictionary = muster([s.rule["kind"]])[0]
	var brute = PackMuster.send(ctx.spawner, hauler, at)
	if brute == null or not brute.has_method("carry_bounty"):
		return
	brute.carry_bounty(s.global_position, _bounty_crate(brute, EventKinds.activity_color(s.id)))
	brute.bounty_wake = float(s.rule["wake"])
	brute.bounty_leash = float(s.rule["leash"])
	brute.bounty_return_speed = float(s.rule["return_speed"])
	brute.died.connect(func(where: Vector3, _scrap: int): _bounty_died(s, where))
	s.brute = brute
	s.started = true


func _bounty_crate(hauler: Node3D, color: Color) -> MeshInstance3D:
	var crate := CrackedCache.painted_chest(hauler, color)
	crate.transform = Transform3D(Basis.from_scale(Vector3(0.7, 0.73, 0.95)), Vector3.ZERO)
	return crate


func _bounty_died(s: Site, where: Vector3) -> void:
	if not is_instance_valid(s) or s.done:
		return
	var over_the_edge: bool = s.brute.ringed_out
	s.brute = null
	_finish_on_surface(s, _kept_from_the_gap(s, where) if over_the_edge else where)


# A carrier thrown over an edge lets go of its crate on the ground it left, a ball's room in from the rim. It is lower
# than that ground by the time it is lost.
func _kept_from_the_gap(s: Site, where: Vector3) -> Vector3:
	var back := Vector2(s.global_position.x - where.x, s.global_position.z - where.z)
	var way := back.normalized()
	var gone := 0.0
	while gone < back.length() and ctx.terrain.height(where.x + way.x * gone, where.z + way.y * gone) < where.y:
		gone += RIM_STEP_M
	gone = minf(gone + CRATE_IN_M, back.length())
	var x := where.x + way.x * gone
	var z := where.z + way.y * gone
	return Vector3(x, ctx.terrain.height(x, z) + BRUTE_DROP, z)


func _finish_on_surface(s: Site, at: Vector3) -> void:
	# The crate falls from its carrier, even on a ramp beneath another deck. Over open sky it lands on the nearest deck.
	var from_y := INF
	if s.rule.pay.where == "fall":
		if ctx.terrain.has_method("loot_point"):
			var deck: Vector3 = ctx.terrain.loot_point(at, ctx.player.ball_position())
			if deck != at:
				at = deck + Vector3.UP
		from_y = at.y
	var seat: Dictionary = ctx.terrain.top_surface(at.x, at.z, 0.0, from_y)
	if seat.is_empty():
		# The collision rows are still settling. Keep the winning position until the floor is ready.
		s.pending_drop = at
		return
	s.pending_drop = Vector3.INF
	_finish(s, seat.point)


func pay_table(s: Site) -> Dictionary:
	var pay: Dictionary = s.rule["pay"]
	if pay.has("named"):
		var named := String(pay["named"])
		if (Parts.rows().has(named) or Parts.is_burden(named)) and ctx.stages.part_in_play(named):
			return {"named": named, "rarities": [Parts.rarity_of(named)]}
	var rarities := ItemGen.resolve_rarities(pay.get("rarities", ["common"]))
	if pay.get("reward_kind") in ["curse", "offense"] and "rare" in rarities:
		rarities.erase("common")
	return {"named": "", "rarities": rarities}


func stand_odds(s: Site) -> Dictionary:
	var table := pay_table(s)
	var odds: Array = ItemGen.odds(table["rarities"]) if table["named"] != "" \
			else OddsReadout.odds_for(table["rarities"], ctx.run.class_id())
	var result := {"named": table["named"], "rarities": table["rarities"], "odds": odds, "text": OddsReadout.text(odds)}
	if s.rule.has("bundle"):
		var picks: Array = s.reward_parts
		var rung := 0
		var descriptions := []
		var rarity := "common"
		for part in picks:
			var part_rarity := Parts.rarity_of(part)
			if int(ItemGen.RARITY[part_rarity].rung) >= rung:
				rung = int(ItemGen.RARITY[part_rarity].rung)
				rarity = part_rarity
			if not part_rarity in descriptions:
				descriptions.append(part_rarity)
		result["tier"] = picks.size() + rung
		result["parts"] = picks.size()
		result["reward_rarity"] = rarity
		result["reward_text"] = Parts.display_name(String(table.named)) if table.named != "" else "%d %s parts" % [picks.size(), "/".join(descriptions)]
	return result

func _finish(s: Site, at: Vector3) -> void:
	if s.done:
		return
	assert(s.rule.has("pay"), "activities: rule missing pay for '%s'" % s.id)
	s.done = true
	# Reserve the bonus on completion. Two crates may be picked up in either order.
	s.double_cogs = job_pays.is_valid() and job_pays.call(s.id)
	for hazard in s.hazards:
		hazard.stop()
	if s.rule.has("bundle"):
		_heal(s)
		if s.id != "round_arena":
			_cue(s, "clear")
	s.view.finish(true)
	if s.cap != null:
		s.cap.visible = false
	if s.id == "round_arena":
		_remember(s, true, at)
		_pay_piece()
		ctx.events.activity_done.emit(s.id, at)
		return
	var table := pay_table(s)
	if table["named"] != "":
		s.pickup_part = table["named"]
		if s.rule.has("bundle"):
			s.pickup_parts = [s.pickup_part]
	else:
		if s.rule.has("bundle"):
			s.pickup_parts = s.reward_parts.duplicate()
			s.pickup_part = String(s.pickup_parts[0]) if not s.pickup_parts.is_empty() else ""
		elif s.yard != null:
			s.pickup_parts = s.reward_parts.duplicate()
			s.pickup_part = String(s.pickup_parts[0]) if not s.pickup_parts.is_empty() else ""
		elif s.rule.pay.has("reward_kind"):
			s.pickup_parts = _route_parts(s, table.rarities)
			s.pickup_part = String(s.pickup_parts[0]) if not s.pickup_parts.is_empty() else ""
		elif far_rung(s):
			s.pickup_part = _far_roll(s)
		else:
			s.pickup_part = _roll(_luck_id(s), table["rarities"])
	if s.stakes != null and not s.rule.pay.has("curse"):
		s.stakes.set_parts("")
	if s.pickup_part != "":
		_lay_pickup(s, at + Vector3.UP * _pickup_lift(s))
		if far_rung(s):
			WorldFx.fire("secret_found", at + Vector3.UP)
		s.inside_pickup = _planar(ctx.player.ball_position(), at) <= PICKUP_REACH
	else:
		pay_scrap(s, at)
	_remember(s, true, s.pickup.global_position if s.pickup != null else at)
	_pay_piece()
	ctx.events.activity_done.emit(s.id, at)


# A camp's prize hangs over its wreck.
func _pickup_lift(s: Site) -> float:
	return EnemyCampBodies.remains_height(s.camp_enemy_kind) + 0.5 if s.id == "enemy_camp" and s.camp_piece_id != "" else 0.0


func _pay_piece() -> void:
	if piece_owner != null:
		piece_owner._pay_piece()
		return
	if _piece_paid or _given() != null and _given().taken(ParkGiven.COMPANION_PIECE):
		return
	var id := Companion.next_drop(ctx.run.companion)
	if id == "":
		return
	ctx.run.companion = Companion.with_piece(ctx.run.companion, id)
	if ctx.run.companion.get("sockets", []).size() < Companion.SOCKETS:
		ctx.run.companion = Companion.reseat(ctx.run.companion, id)
	_piece_paid = true
	if _given() != null:
		_given().take(ParkGiven.COMPANION_PIECE)


func _route_parts(s: Site, rarities: Array) -> Array:
	var pay: Dictionary = s.rule.pay
	var run = ctx.run
	var count: int = s.relay.rewards() if s.relay != null else 1
	if pay.reward_kind in ["starter", "curse"]:
		return _roll_many(_luck_id(s), rarities, count)
	var pool := Parts.offer_pool(run.class_id(), rarities).filter(func(key): return not Parts.stacked_out(key, run.parts))
	if pay.get("maker_policy") == "target":
		var maker: String = ctx.build.maker_target()
		if maker != "":
			pool = pool.filter(func(key): return Parts.maker_of(key) == maker)
	elif pay.reward_kind == "offense":
		pool = pool.filter(func(key): return Parts.bucket_of(key) == "weapon" and Parts.is_high_impact(key))
	elif pay.reward_kind == "movement":
		pool = pool.filter(func(key): return Parts.bucket_of(key) == "movement" or "heat" in Parts.tags_of(key))
	var rng := RandomNumberGenerator.new()
	rng.seed = Interact.luck_seed(ctx.rng.seed, run.run_id, run.stage, _luck_id(s))
	var picks := []
	if not pool.is_empty():
		pool.sort()
		picks.append(pool[rng.randi_range(0, pool.size() - 1)])
	if picks.size() < count:
		var fallback: Array = pay.fallback_rarities if picks.is_empty() else rarities
		picks.append_array(Parts.roll(rng, fallback, run.class_id(), run.parts, count - picks.size(), picks))
	return picks


func pay_scrap(s: Site, at: Vector3) -> void:
	var pay: Dictionary = s.rule.pay
	var amount := int(pay.get("scrap", 0))
	# A job pays in parts and cogs. Only one that has no part left to give pays its scrap.
	if amount > 0 and s.pickup_part == "" and s.pickup_parts.is_empty():
		ctx.run.add_scrap(amount, at)
	var cogs := int(pay.get("cogs", amount))
	if pay.has("speed_bonus") and s.course != null:
		var model = s.course.model
		# Keep more than the starting lead over the flood.
		if model.gate_distances[-1] - model.front > -model.front_start:
			cogs += int(pay.speed_bonus)
	ctx.run.add_cogs(cogs * 2 if s.double_cogs else cogs)
	if s.stakes != null:
		s.stakes.set_parts("")
	if pay.has("curse") and s.pickup_taken:
		ctx.run.add_curse("altar_%d_%s" % [ctx.run.stage, s.row_id], int(pay.curse), "trade_pocket")


func _luck_id(s: Site) -> String:
	if s.has_meta("find"):
		return "%s:%s" % [s.id, s.get_meta("find")]
	if s.has_meta("room"):
		return "%s:%s" % [s.id, s.get_meta("room")]
	if s.has_meta("door"):
		return "%s:timed_door" % s.id
	if s.has_meta("extra"):
		return "%s:%s" % [s.id, s.get_meta("extra")]
	if s.has_meta("sealed"):
		return "%s:%s" % [s.id, s.get_meta("sealed")]
	if s.drawn:
		return "%s:%s" % [s.id, s.interior.id]
	return s.id


# The glints of a find, where something small was won.
func cheer(at: Vector3) -> void:
	WorldFx.fire("find_taken", at)


# Pays for a thing found out in the park that has no site of its own.
func pay_find(id: String, at: Vector3, rarities: Array) -> void:
	if _given() != null:
		if _given().taken("find/" + id):
			return
		_given().take("find/" + id)
	var part := _roll(id, rarities)
	if part != "":
		ctx.run.add_part(part, "activity_cache")
	WorldFx.fire("find_taken", at)


func _roll(id: String, rarities: Array) -> String:
	var picks := _roll_many(id, rarities, 1)
	return String(picks[0]) if not picks.is_empty() else ""


func _roll_many(id: String, rarities: Array, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = Interact.luck_seed(ctx.rng.seed, ctx.run.run_id, ctx.run.stage, id)
	return Parts.roll(rng, rarities, ctx.run.class_id(), ctx.run.parts, count)


# A prize is dealt when its place wakes and stays unnamed until taken: a hunt opened since may withhold it.
# A prize that lay there while the ball filled up on it gives way to another of its rarity, or if there is none to one
# of those this place pays. One that the site names stays.
func _paid(s: Site, part_id: String) -> String:
	var pilot: String = ctx.run.class_id()
	var luck := hash([ctx.run.run_seed, ctx.run.stage, _luck_id(s)])
	var part := String(Parts.without_withheld([part_id], pilot, ctx.run.parts, luck)[0])
	var table := pay_table(s)
	if not Parts.stacked_out(part, ctx.run.parts) or table["named"] != "":
		return part
	var rng := RandomNumberGenerator.new()
	rng.seed = luck
	for rarities: Array in [[Parts.rarity_of(part)], table["rarities"]]:
		var others := Parts.roll(rng, rarities, pilot, ctx.run.parts, 1)
		if not others.is_empty():
			return String(others[0])
	return part


func _watch_pickup(s: Site, ball: Vector3) -> void:
	if s.pickup == null or s.pickup_taken:
		return
	var at: Vector3 = s.pickup.global_position
	# Over a tall wreck the reach goes down to the ground the ball rolls on.
	var down := maxf(PICKUP_HEIGHT, _pickup_lift(s))
	var comes := s.rule.has("comes_m")
	var reach: float = s.rule.get("comes_m", PICKUP_REACH)
	var now := _planar(ball, at) <= reach and ball.y < at.y + PICKUP_HEIGHT and ball.y > at.y - down
	var passed := _rolled_past_part(s, s.pickup_ball, ball)
	s.pickup_ball = ball
	if passed or (now and (comes or not s.inside_pickup)):
		s.pickup_taken = true
		var parts: Array = s.pickup_parts if s.rule.has("bundle") or not s.pickup_parts.is_empty() else [s.pickup_part]
		if (comes or _open_through(s)) and not parts.is_empty():
			PartFlight.new().fly(s, _paid(s, parts[0]), at, ctx)
			ctx.events.part_on_its_way_s = PartFlight.FLY_S
		s.pickup.queue_free()
		s.pickup = null
		for part in parts:
			ctx.run.add_part(_paid(s, part), String(s.rule.pay.source))
		ctx.events.part_on_its_way_s = 0.0
		pay_scrap(s, at)
		_remember(s, true, at)
		if s.rule.has("bundle"):
			_cue(s, "pay")
		return
	s.inside_pickup = now


# A cache open at both ends: a ball rolls through it and is gone, so its part is taken across the whole lane.
func _open_through(s: Site) -> bool:
	return s.done and s.back_wall != null and bool(s.rule.get("through", false))


# Whether the ball's way since the last tick crossed the line through the part, between the side walls and
# below their top. A longer step than half the lane is a ball put down elsewhere, not a roll.
func _rolled_past_part(s: Site, was: Vector3, ball: Vector3) -> bool:
	if not _open_through(s) or not BallStep.rolled(was, ball, WALL_DEPTH * 0.5):
		return false
	var line := s.to_local(s.pickup.global_position).z
	var from := s.to_local(was)
	var to := s.to_local(ball)
	if (from.z > line) == (to.z > line):
		return false
	var cross := from.lerp(to, (from.z - line) / (from.z - to.z))
	var over := s.to_global(cross)
	return absf(cross.x) < WALL_HALF_W and cross.y < WALL_HEIGHT and over.y > ctx.terrain.height(over.x, over.z)


const FAR_RUNG := ["rare"]


func far_rung(s: Site) -> bool:
	if s.id != "cracked_cache" or s.drawn or s.has_meta("find") or s.has_meta("room") or s.has_meta("door"):
		return false
	var table := pay_table(s)
	return table["named"] == "" and table["rarities"] == FAR_RUNG


static func far_pool(class_id: String, held: Array) -> Array:
	var weapons: Array = Parts.offer_pool(class_id, FAR_RUNG).filter(func(key) -> bool:
		var r: Dictionary = Parts.rows().get(key, {})
		return String(r.get("family", "")) == "weapon" and String(r.get("rarity", "")) == FAR_RUNG[0] and not Parts.stacked_out(key, held))
	weapons.sort()
	var kit: Array = weapons.filter(func(key) -> bool: return Parts.in_kit(class_id, key))
	# A kit with one weapon would pay that one in every cache.
	return kit if kit.size() > 1 else weapons


func _far_roll(s: Site) -> String:
	return _far_pick(s, far_pool(ctx.run.class_id(), ctx.run.parts))


func _far_pick(s: Site, pool: Array) -> String:
	var stream := s.row_id if s.row_id != "" else _luck_id(s)
	if pool.is_empty():
		return _roll(stream, FAR_RUNG)
	var rng := RandomNumberGenerator.new()
	rng.seed = Interact.luck_seed(ctx.rng.seed, ctx.run.run_id, ctx.run.stage, stream)
	return String(pool[rng.randi_range(0, pool.size() - 1)])


const WARD_POST := Vector3(0.9, 2.4, 0.9)
const WARD_MODEL := "res://assets/models/world_one/mend_ward_post.glb"
const WARD_RING_H := 0.08
const PLATE_RADIUS := 1.1
const PLATE_H := 0.1
const PLATE_FACE_RADIUS := 0.78
const PLATE_FACE_RAISE := 0.06
const PLATE_GLOW := 0.6
# How far a piece of a trade stall may settle from the stall's height; further is a deck, not a slope.
const SEAT_M := 4.0
const COUNTER_OUT_M := 4.0
# Closer than 3.2 m the stall's own sign turns into a counter.
const COUNTER_REACH_M := [4.0, 3.3, 5.5, 7.0]
const COUNTER_APART_M := 3.0
const COUNTER_FOOT_M := 1.2


func _build_housing_props() -> void:
	for row: Dictionary in ParkDefs.HOUSING_PROPS.get(_graph_map, []):
		var at_arr: Array = row["at"]
		var x := float(at_arr[0])
		var z := float(at_arr[1])
		var pos := Vector3(x, ctx.terrain.height(x, z), z)
		var prop := SecretFronts.place_housing_prop(self, String(row["housing"]), pos, float(row.get("face_yaw_deg", 0.0)))
		if prop != null:
			_housing_props.append(prop)


func _build_wards_and_plates(map) -> void:
	for spec in Secrets.ward_sites(map.park):
		wards.append(_build_ward(spec))
	for spec in Secrets.plate_sites(map.park):
		plates.append(_build_plate(spec))


func _build_ward(spec: Dictionary) -> MendWard:
	var w := MendWard.new()
	w.name = "Ward_" + String(spec["id"])
	w.ward_id = String(spec["id"])
	add_child(w)
	var at: Vector2 = spec["at"]
	w.global_position = ctx.terrain.drop_point(at.x, at.y, 0.0)
	var ward_view := ModelKit.whole(WARD_MODEL, w) if AlphaDefs.ACTIVITY_KITS[ctx.stages.world_of(ctx.run.stage)].finish == "sluice" else null
	if ward_view == null:
		var post := MeshInstance3D.new()
		post.mesh = PropMeshes.mend_ward_monolith(WARD_POST)
		post.material_override = PropMeshes.weathered_material(Palette.VERDIGRIS.lerp(Palette.SLATE, 0.45), 0.72, 0.28, 0.0, "ward_post")
		post.position = Vector3.UP * WARD_POST.y * 0.5
		w.add_child(post)
	else:
		PropMeshes.weather_node_materials(ward_view, 2.8)
	# The post stands upright; the ring and its filling lie on the slope they stand on.
	var pad := Node3D.new()
	var rise_x: float = ctx.terrain.height(at.x + MendWard.RING_M, at.y) - ctx.terrain.height(at.x - MendWard.RING_M, at.y)
	var rise_z: float = ctx.terrain.height(at.x, at.y + MendWard.RING_M) - ctx.terrain.height(at.x, at.y - MendWard.RING_M)
	pad.basis = Basis(Quaternion(Vector3.UP, Vector3(-rise_x, 2.0 * MendWard.RING_M, -rise_z).normalized()))
	w.add_child(pad)
	var ring := MeshInstance3D.new()
	ring.mesh = PropMeshes.mend_ward_ring(MendWard.RING_M, WARD_RING_H)
	ring.material_override = PropMeshes.weathered_material(Palette.VERDIGRIS.lerp(Palette.SLATE, 0.7), 0.74, 0.1, 0.0, "ward_ring")
	ring.position = Vector3.UP * WARD_RING_H * 0.5
	pad.add_child(ring)
	w.fill = MeshInstance3D.new()
	w.fill.mesh = PropMeshes.mend_ward_fill(MendWard.RING_M, WARD_RING_H)
	w.fill.material_override = PropMeshes.weathered_material(Palette.OLD_VERDIGRIS, 0.56, 0.24, 0.75, "ward_fill")
	w.fill.position = Vector3.UP * WARD_RING_H * 1.5
	w.fill.scale = Vector3(0.001, 1.0, 0.001)
	pad.add_child(w.fill)
	if _given() != null and _given().taken("ward/" + w.ward_id):
		w.paid = true
		w.charge = MendWard.CHARGE_S
	_range_tree(w, PROP_VIEW_END_M)
	return w


func _build_plate(spec: Dictionary) -> LorePlate:
	var p := LorePlate.new()
	p.name = "Plate_" + String(spec["fragment"])
	p.note = String(spec["note"])
	p.at = spec["at"]
	add_child(p)
	p.global_position = Vector3(p.at.x, ctx.terrain.height(p.at.x, p.at.y), p.at.y)
	p.visible = false
	var rim := MeshInstance3D.new()
	rim.mesh = PropMeshes.lore_plate_rim(PLATE_RADIUS, PLATE_H)
	rim.material_override = PropMeshes.weathered_material(Palette.CHARCOAL, 0.72, 0.35, 0.0, "plate_rim")
	rim.position = Vector3.UP * PLATE_H * 0.5
	p.add_child(rim)
	p.face = MeshInstance3D.new()
	p.face.mesh = PropMeshes.lore_plate_face(PLATE_FACE_RADIUS, PLATE_H)
	p.add_child(p.face)
	p.read = ctx.get("codex") != null and ctx.codex.known(p.note)
	_show_plate(p)
	_seat_plate(p)
	_range_tree(p, PROP_VIEW_END_M)
	return p


func _seat_plate(p: LorePlate) -> void:
	var seat: Dictionary = ctx.terrain.top_surface(p.at.x, p.at.y, PLATE_RADIUS * 1.08)
	if seat.is_empty():
		return
	p.seated = true
	p.reseat = false
	p.visible = true
	p.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, seat.normal)), seat.point)


func _on_surface_changed() -> void:
	for p in plates:
		if is_instance_valid(p):
			p.reseat = true


func _show_plate(p: LorePlate) -> void:
	if p.read:
		p.face.material_override = PropMeshes.weathered_material(Palette.COPPER, 0.62, 0.48, 0.0, "plate_read")
		p.face.position = Vector3.UP * (PLATE_H * 0.5 + 0.005)
		return
	if not _parts.has("plate_glow"):
		_parts["plate_glow"] = PropMeshes.weathered_material(Palette.AMBER, 0.56, 0.34, PLATE_GLOW, "plate_glow")
	p.face.material_override = _parts["plate_glow"]
	p.face.position = Vector3.UP * (PLATE_H * 0.5 + PLATE_FACE_RAISE)


func _watch_ward(w: MendWard, delta: float, ball: Vector3) -> void:
	if not is_instance_valid(w):
		return
	var inside := _planar(ball, w.global_position) <= MendWard.RING_M and absf(ball.y - w.global_position.y) < PICKUP_HEIGHT
	match w.step(delta, inside):
		"wake":
			_raise_guard(w, ball)
			_ward_cue("event_announced")
		"mend":
			ctx.run.heal(ctx.run.max_hp * MendWard.HEAL_SHARE)
			if _given() != null:
				_given().take("ward/" + w.ward_id)
			_ward_cue("event_ended")
	var s := maxf(w.share(), 0.001)
	w.fill.scale = Vector3(s, 1.0, s)


func _raise_guard(w: MendWard, ball: Vector3) -> void:
	if ctx.calm or ctx.spawner == null:
		return
	var entry: Vector3 = ball - w.global_position
	var first := atan2(entry.z, entry.x) + PI
	var guard := muster(MendWard.PACK)
	for i in guard.size():
		var a := first + TAU * float(i) / guard.size()
		var spot := w.global_position + Vector3(cos(a), 0.0, sin(a)) * MendWard.GUARD_M
		var enemy = PackMuster.send(ctx.spawner, guard[i], ctx.terrain.drop_point(spot.x, spot.z, SPAWN_CLEARANCE))
		if enemy != null:
			_track_attacker(w.guard, enemy)


func _ward_cue(kind: String) -> void:
	var presentation: Node = ctx.root.get_node_or_null("Presentation")
	if presentation != null:
		presentation.audio.play(kind)


func _watch_plate(p: LorePlate, ball: Vector3) -> void:
	if not is_instance_valid(p):
		return
	if not p.seated or p.reseat:
		_seat_plate(p)
	if p.read or not p.seated:
		return
	var offset := ball - p.global_position
	var up := p.global_basis.y.normalized()
	var rise := offset.dot(up)
	if (offset - up * rise).length() > LorePlate.REACH_M or rise < -LorePlate.BELOW_M or rise > LorePlate.HEIGHT_M:
		return
	read_plate(p)


func read_plate(p: LorePlate) -> bool:
	if not p.touch():
		return false
	_show_plate(p)
	var codex = ctx.get("codex")
	if codex == null or not codex.file_note(p.note):
		return false
	var presentation: Node = ctx.root.get_node_or_null("Presentation")
	if presentation != null:
		presentation.audio.play("interaction_found", 0.0, 1.0, "SFX", "lore_found")
	return true

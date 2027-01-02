extends CharacterBody3D

const CampWork := preload("res://src/combat/camp_work.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Palette := preload("res://src/core/palette.gd")
const BakeLook := preload("res://src/presentation/bake_look.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const _TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const _AttackBudget := preload("res://src/combat/attack_budget.gd")
const _LandingBook := preload("res://src/combat/landing_book.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const _Chase := preload("res://src/movement/chase_camera.gd")
const Contact := preload("res://src/movement/contact.gd")
const BallRules := preload("res://src/movement/ball_rules.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const StruckCream := preload("res://src/combat/struck_cream.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const _EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const EnemyClips := preload("res://src/presentation/enemy_clips.gd")
const ShellQueue := preload("res://src/combat/shell_queue.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")
const BodyPixels := preload("res://src/core/body_pixels.gd")
const WindupPoses := preload("res://src/presentation/windup_poses.gd")
const EnemyGait := preload("res://src/presentation/enemy_gait.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const HordePool := preload("res://src/combat/horde_pool.gd")
const _Sight := preload("res://src/combat/sight.gd")
const _Roster := preload("res://src/combat/roster.gd")
const _EliteAffixes := preload("res://src/combat/elite_affixes.gd")
const Thunder := preload("res://src/core/thunder.gd")
const MachineShadow := preload("res://src/core/machine_shadow.gd")
const IronExit := preload("res://src/combat/iron_exit.gd")
# A body built of this many parts at most casts a shadow like a machine in one piece.
const FEW_PARTS := 7

enum LodTier { NEAR = 0, MID = 1, FAR = 2 }
enum LodStepMode { NATIVE = 0, BATCHED = 1, MANUAL_TICK = 2 }

const SOA_FLAG_ALIVE := 1 << 0
const SOA_FLAG_PRIORITY := 1 << 1
const SOA_FLAG_STD_FAR := 1 << 2
const SOA_FLAG_CHASER := 1 << 3
const SOA_FLAG_SWARM := 1 << 4
const SOA_FLAG_CROWD_STEER := 1 << 5
const SOA_FLAG_STEERS_MESH := 1 << 6
const SOA_FLAG_FLAT_PARENT := 1 << 7
const SOA_FLAG_FLANKER := 1 << 8
const SOA_FLAG_BATCHED := 1 << 9
const SOA_FLAG_CLIPS_READY := 1 << 10
const SOA_FLAG_CAN_FAST := 1 << 11
const SOA_FLAG_PROXIED := 1 << 12
const SOA_FLAG_BAITED := 1 << 13
const SOA_FLAG_SOAKED := 1 << 14
const SOA_FLAG_FROZEN := 1 << 15
const SOA_FLAG_CHASER_CHASE := 1 << 16
const SOA_FLAG_CHASER_LUNGE := 1 << 17
const SOA_FLAG_CAN_RALLY := 1 << 18
const SOA_FLAG_CUSTOM_PROXY_XF := 1 << 19
const SOA_FLAG_HAS_TERRAIN := 1 << 20
const SOA_FLAG_ON_FLOOR := 1 << 21
const SOA_FLAG_PLAYER_TARGET := 1 << 22
const SOA_FLAG_FLOW_LIVE := 1 << 23
const SOA_FLAG_HAS_MOVE_IDX := 1 << 24
const SOA_FLAG_CUSTOM_MID := 1 << 25
const SOA_FLAG_HOVER_FAR := 1 << 26
const ARRIVAL_RAY_INTERVAL_TICKS := 6
# At most so much time counts between two looks, as one far off goes without a step for that long.
const ARRIVAL_STEP_S := 0.3
const STAND_LOOK_TICKS := 6
# From so far from the ball on, a pose lasts so long in a crowd.
const POSE_M := 12.0
const POSE_S := 0.0223
const POSE_FAR_M := 30.0
const POSE_FAR_S := 0.0334
const OUTLINE_CULL_DIST_M := 70.0

const GRAVITY := 26.0
const KNOCK_DECAY := 16.0
const FAR_DOWN := 8
# A hit shows on a machine that thinks this seldom in every third step.
const HIT_SHOWN_STEPS := 3
# How far ahead of its hull one in the middle rank sees a wall, and how long one that takes every step keeps to it.
# It is asked every tenth step.
const WALL_SEEN_M := 2.0
const WALL_KEPT_M := 3.0
const WALL_UP := 0.5
# Between two times it is asked it goes no farther than this. Whoever is farther off was put there.
const UNASKED_M := 4.0
# So far from the ground's own height a floor is a built one. On a steep slope a round hull stands up to half of it off.
const BUILT_M := 0.8
# A floor so much higher than the ground under it is a built one. It is looked for from so far over a head, this far ahead.
const FLOOR_OVER_M := 0.3
const FLOOR_LOOK_M := 1.0
const FLOOR_AHEAD_M := 1.5
# A machine that is bowled over comes back up with this many radians per second in the mean.
const ROLL_BACK_RATE := 16.0
const FLOOR_RESCUE := 30.0
const RALLY_ARRIVE := 0.5
# This near the middle of another a machine hides it: a player sees one and is struck by two.
const SAME_PLACE_M := 0.8
# The longest a machine waits with its attack until it stands clear, and how fast it steps out.
const PART_MOST_S := 0.5
const PART_MPS := 4.0
const RALLY_MAX_SPEED := 48.0
const RALLY_MIN_SPEED := 8.0
const RALLY_INTERRUPT_KNOCK := 5.0
const RING_OUT_WORLD := 3
const RING_OUT_DROP := 6.0
# A machine that walks square into something solid keeps to one side along it for so long, and longer each time it
# meets it again.
const SKIRT_S := Vector2(0.6, 4.0)
# move_and_slide() stops a body this square to a wall. Any flatter and it slides along by itself.
const SQUARE_ON := 0.95
# How far before its own edge a machine that walks stops at open sky.
const EDGE_KEEP_M := 1.5
# A deck's side reaches the sky within this.
const CLIFF_SIDE_M := 3.0
# It steps down onto a bridge from as high as this.
const LEDGE_DOWN_M := 12.0
# CELL_SIZE of horde_soa.gd, which tells a machine when it comes into another square.
const FIRM_SQUARE_M := 8.0
const PLAYER_BAIT_WINDOW := 4.0
const ARRIVAL_LEAD_S := 0.68
# One that is near the ball so long without having been in view makes itself heard, and may strike this long after. Those
# beside it that waited as long come with it on the same call.
const CALL_AFTER_S := 4.0
const CALL_NEAR_M := 40.0
const CALL_LEAD_S := 1.0
const CALL_GAP_S := 0.6
const CALL_TOGETHER_M := 8.0
static var _last_call := {}
const RING_OUT_KEPT := ["warden", "vault", "miniboss", "reactor_relic", "swarm_remnant", "mind_hand",
	"foreman", "dispatcher", "splitter", "linker", "rogue_crane", "rogue_skip", "rogue_tender"]
static var _ring_out_kept := _as_set(RING_OUT_KEPT)
const _NON_ORDINARY := {"warden": true, "vault": true, "miniboss": true, "rogue_crane": true, "rogue_skip": true, "rogue_tender": true}
const PLATE_CLOSED := Color("3b403d")
const PLATE_GLOW_LIVE := 1.8
const PLATE_GLOW_SLATE := 0.5
const PULSE_DEPTH := 0.14
const PULSE_HZ := 2.0
const GLANCE_SECONDS := 0.9
const GLANCE_BEATS := 2.0
const GLANCE_PEAK := 4.0
const RIM_CELL := 8
const RIM_EDGE := 2
static var rim_color := Palette.ARC

# The amount only says whether a blow hurts: combat sizes it by the damage rule.
signal hit_player(amount: float, shove: Vector3)
signal died(at: Vector3, scrap_value: int)
signal noticed(cause: String)
signal attack_phase(facts: Dictionary)
signal lens_left(share: float)

const LAUNCH_SHOVE := 14.0

# Above 0 while a marked blow is being dealt.
var big_scale := 0.0
# Whoever takes the blow being dealt clears this to refuse it.
var blow_landed := true

const PHASE_WINDUP := _TelegraphRecord.PHASE_STARTUP
const PHASE_STRIKE := _TelegraphRecord.PHASE_ACTIVE
const STRIKE_FRAMES := 2
const DEFAULT_HIT_FLASH_SECONDS := 0.12
# How a machine goes whose master has fallen: down, a moment on the ground, then into it. Under a second in all.
const DROP_S := 0.4
const DROP_LIES_S := 0.2
const DROP_SINK_S := 0.3
const DROP_TILT := 0.6
const STRIKE_DONE := -1
const STRIKE_TINT := 0.85
const OWN_PAINT := ["albedo_color", "emission_enabled", "emission", "emission_energy_multiplier"]
const STRIKE_GLOW := 1.6
# The light that stays on whoever cost the ball something: so little that paint, light and shadow stay readable.
const HELD_TINT := 0.25
const PHASE_RECOVER := _TelegraphRecord.PHASE_RECOVERY
const PHASE_CANCELLED := _TelegraphRecord.PHASE_CANCELLED
const FACTS_UNMAPPED := {}
# The scripts with a move of their own that a body far from the ball needs too. Asking the engine for a script's functions
# costs up to 50 ms a script, in the middle of play. enemy_far_moves_test keeps this list right.
const OWN_FAR_MOVES := [
	"res://src/combat/ballast_heavy.gd", "res://src/combat/burrower.gd", "res://src/combat/cable_crew.gd",
	"res://src/combat/dispatcher.gd", "res://src/combat/kite_drone.gd", "res://src/combat/pit_jaw.gd",
	"res://src/combat/rogue.gd", "res://src/combat/swarm_remnant.gd", "res://src/combat/vault.gd",
	"res://src/combat/winch_drone.gd",
]
# These hover or live in the ground. All others stand on what is built.
const OFF_THE_GROUND := [
	"res://src/combat/burrower.gd", "res://src/combat/kite_drone.gd", "res://src/combat/pit_jaw.gd",
	"res://src/combat/swarm_remnant.gd", "res://src/combat/winch_drone.gd",
]
static var _attack_serial := 0
# More machines stand here than crowd_pace.gd counts as a few. Told by combat.gd with every step.
static var crowded := false
static var _variables_by_script := {}
static var _facts_row_cache := {}
static var _crack_mat: StandardMaterial3D = null
static var _ink_70m: ShaderMaterial = null
static var _horde_tag_frame := -1
static var _next_unit_serial := 0

var _unit_serial := 0
var spawn_epoch := 0

var kind := "chaser":
	set(value):
		kind = value
		# Several rigs choose their final identity after common setup.
		_refresh_priority()
var faction := "fleet"
var target
var terrain
var world_root: Node3D
var live := Callable()
var spec := {}
var hp := 40.0
var max_hp := 40.0
var plating := 0.0
var scrap_value := 3
var last_damage_source := ""
var _impact_look := {}
var ringed_out := false
# at, velocity, radius: what a shoved wreck of this machine does to a pack.
var shove_body := Callable()
var _shed_parts: Array[Node3D] = []
var _ring_from := INF
# Ground lower than this is open sky. -INF where there is none.
var _sky_line := -INF
# The last deck it stood on, for the kinds that are never rung out.
var _last_deck := Vector3.INF
var _in_tube_cb := Callable()
var _firm_cb := Callable()
var _skirt := Vector3.ZERO
var _skirt_left := 0.0
var _skirt_next := SKIRT_S.x
var weight := 1.0
var accepts_crowd_steering := true
var threat_level := 1.0


func anchor_point(point: Vector3, _from = null) -> Vector3:
	return point


func anchor_velocity() -> Vector3:
	return velocity


func lod_slot_id() -> int:
	return _unit_serial
var radius := 1.0
var half_height := 1.5
var iron_exit := IronExit.new()
# Turned near since its last sweep: a machine that stands still sweeps once as well, in case it stands in something.
var _fresh_near := false
# The wide low parts from enemy_footprint.gd in the body's own space, which of them are round, and how far they reach
# from the middle, 0 without any. Shots and blasts meet them; radius stays what pushes, rams and spacing go by.
var part_boxes: Array[AABB] = []
var part_drums: Array[bool] = []
var body_reach := 0.0
var _part_reach := 0.0
# Too near to the lens to be drawn. It fights and is hit as ever, but no mark may hang on it.
var gone_at_lens := false
# How much of it is drawn there, from 1 to 0.
var left_at_lens := 1.0:
	set(share):
		if left_at_lens != share:
			left_at_lens = share
			lens_left.emit(share)
# A ranked body is scaled whole, so its hull, hit shape and far batch agree.
var body_size := 1.0
var mark_size := 1.0
var leads_pack := false
var tint_state := ""
var knocks := 0
var wall_slams := 0
var _walled_knock := -1

var _knock := Vector3.ZERO
var _field_vel := Vector3.ZERO
var _field_lift := 0.0
var _field_spin := 0.0
var _field_left := 0.0
var _press := Vector3.ZERO
var _press_until := 0
var _reel_left := 0.0
var _slow_left := 0.0
var _slow := 0.0
var _knockdown_left := 0.0
# Tipped over towards what is down for it now, as it is drawn: which way, how long still, and how far over it is.
var _tip_way := Vector3.ZERO
var _tip_left := 0.0
var _gone_over := 0.0
var _rally_left := 0.0
# A spot a fight wants nobody standing by, how near is too near, and the pace of walking out of it.
const WALK_OFF := 9.0
var _shunned := Vector3.INF
var _shun_reach := 0.0
# In the quiet after a win it backs out of the stall's room without haste: how fast, how much faster in a second, how
# far before the edge it slows, and from how near the ball it makes a bow round it.
const BACKS_OFF := 5.0
const BACKS_OFF_MPS2 := 10.0
const SLOWS_M := 3.0
const ROUND_BALL_M := 12.0
# Past the edge it stands: over so many metres its own way fades in again. Two of them leave so much between their hulls.
const EDGE_M := 8.0
const APART_M := 1.0
const APART_LOOK_M := 9.0
var _stall := Vector3.INF
var _stall_room := 0.0
var _backs := Vector3.ZERO
var _backing := false
# Whether the ball passes through this body, because it came down on it.
var _off_ball := false
var _rides_past := false
# The face of the wall that stopped it on its way off the ball, or the middle between two.
var _off_ball_wall := Vector3.ZERO
# The ball came at ram speed, and its ram lands once, when the two hulls really meet.
var _ram_owed := false
# How far the feet may stand below the ball's middle while the body still lies on the ball and not beside it.
const ON_BALL_M := 0.5
# Rise over run from the ball's middle to the body's, from which on the body lies on the ball: 30 degrees.
const OVER_BALL_SLOPE := 0.58
var _rally_target := Vector3.ZERO
# Duration, paint mix and time to peak in seconds. All hits respond on
# contact. A sweep rolls the highlights along the line without delaying damage.
const SOLO_HIT := Vector3(DEFAULT_HIT_FLASH_SECONDS, 1.0, 0.0)
# Metres round the place struck that a hit turns cream: at least this, and more on a big body, or the ball that
# struck it stands in front of the whole patch.
const HIT_CREAM_M := 1.6
const HIT_CREAM_MOST_M := 3.1
const CROWD_HITS := [
	Vector3(0.15, 0.38, 0.046), Vector3(0.085, 0.52, 0.0),
	Vector3(0.125, 0.42, 0.032), Vector3(0.105, 0.48, 0.016),
]
var _hit_profile := SOLO_HIT
var _flash := 0.0
# Where the last hit's cream sits, in this body's own space.
var _flash_spot := Vector3.ZERO
var _struck_cream := StruckCream.new()
var _strike_frames := 0
# How long the strike's red light still burns after its blow cost the ball something.
var _strike_held := 0.0
var _strike_held_for := 1.0
# How red the strike paints it now, and whether it glows with it.
var _strike_tint := STRIKE_TINT
# What a big body wore before a strike's red went over it. Empty while no red lies on it.
var _own_paint := {}
var _strike_glow := STRIKE_GLOW
var _dead := false
var _material: StandardMaterial3D
var _base_color := Palette.RUST
var _telegraph: Node3D
var _tint_materials: Array = []
# Godot BaseMaterial3D frees its shader when its last material is freed (~12-15 ms compile hitch on stage swap).
static var _plate_shaders: Array[Material] = []
var _cracks: Array = []
var _rim_clock := 0.0
var _glance_left := 0.0
var _atk := {}
var _bait_clock := 0.0
var _player_bait_at := -INF
var _player_bait_cause := ""
var _hand_at := -INF
var affix_attacks := 0
var _elite_attack := {}
var _elite_warn: Node3D
var _elite_rest := 0.0
var _elite_cue: Node3D = null
var _status_active := {}
var _status_external := {}
var _status_dense := false
var _status_clock := 0.0
var _status_arc_tick := 0.0
var _status_droop := 0.0
var _status_rig: Node3D = null
var _status_parts := {}
var _status_arc_mesh: ImmediateMesh = null
var _status_arc_rng := RandomNumberGenerator.new()
var _status_caps_checked := false
var _has_stun_prop := false
var _has_staggered_method := false
static var _status_mats := {}

const STATUS_DROOP_PITCH_DEG := 24.0
const STATUS_DROOP_DROP_SHARE := 0.22
const STATUS_DROOP_RATE := 7.0
const STATUS_SHIVER_HZ := 38.0
const STATUS_SHIVER_AMP := 0.035
const STATUS_TWITCH_HZ := 23.0
const STATUS_ARC_STEP_S := 0.075
static var _crack_fracture_mesh_cache: ArrayMesh = null
static var _frost_collar_mesh_cache: ArrayMesh = null
static var _frost_glaze_mesh_cache: ArrayMesh = null
static var _arc_horns_mesh_cache: ArrayMesh = null
static var _slag_seams_mesh_cache: ArrayMesh = null
static var _target_chevron_mesh_cache: ArrayMesh = null
static var _heat_wisp_mesh_cache: ArrayMesh = null


var reactions_enabled := true
var reaction_pivot: Node3D
var _reaction_bus: Node
var _react_row := {}
var _react_time := 0.0
var _react_duration := 0.0
var _react_start := Quaternion.IDENTITY
var _react_pose := Quaternion.IDENTITY
var _react_rise := 0.0
var _react_direction := Vector3.FORWARD
var _react_speed := 0.0
var _react_twist := 0.0
var _react_lean := 1.0
var _reeling := false
var _reaction_handed := false
var _line_lean := 0.0
var _line_lean_goal := 0.0
var _line_lean_from := 0.0
var _line_lean_time := LINE_EASE
const LINE_LEAN := 10.0
const LINE_EASE := 0.15
const TIP_S := 0.22
const TIP_UP_S := 0.35
const TIP_DEG := 82.0
var idle_offset := Vector3.ZERO
var _idle_pose := Basis.IDENTITY
const IDLE_FADE_OUT := 0.12
const IDLE_FADE_IN := 0.15
const POSE_EASE := 0.12
var _idle_mix := 1.0
var _idle_held := Vector3.ZERO
var _was_winding := false
var _wind_pose := Basis.IDENTITY
var _eased_from := Basis.IDENTITY
var _ease_age := -1.0
var _posed := ""
var _posing := false
var _posed_struck := false
var _posed_instance := -1
var _release_age := -1.0
var _idle_clock := -1.0
var _idle_period := 0.0
var _clips: Node
# The crew machine that is this enemy's body, for the kinds that have one.
var machine: Node3D
var _clips_tried := false
var _spec_armour := ""
var _gait: EnemyGait
var _work: CampWork
var _turns_back := false
var _arrival_ready := true
var _arrival_seen_s := 0.0
var _arrival_tick := 0.0
var _arrival_was_visible := false
var _unseen_s := 0.0
var _called_left := -1.0
var _arrival_points := PackedVector3Array()
var _arrival_point := 0
var _arrival_look_tick := -ARRIVAL_RAY_INTERVAL_TICKS

const SPATIAL_UNSET := 0x7FFFFFFF

var lod_tier := LodTier.NEAR
var pooled_archetype := false
var has_combat_mark := false
var is_swarm := false
# True while something holds this machine in the air. It neither walks nor strikes, and a line on it bears a ball's weight.
var hangs := false
# True while it carries something the player must tell from afar: the crowd's stand-in never takes its place.
var stands_out := false
# Let go in the air and not down yet, and how hard it came down until that is told.
var _falls := false
var _fell_mps := 0.0
var _is_priority := false
# Far from the ball one that is drawn in full takes every third step, and that one three times as long.
var _afar := false
# How many steps the sweep of this one covers.
var _strides := 1.0
# What is left of its last move: so many steps, each so far.
var _glides := 0
var _glide := Vector3.ZERO
# The tick in which it went far.
var _afar_from := -1
var _movement_index: RefCounted
var _spatial_cx := SPATIAL_UNSET
var _spatial_cz := SPATIAL_UNSET
var _spatial_inv_cell := 0.125
var _standard_far_move := true
var _built_floors := true
var _steers_far_mesh: Node3D = null
var _lod_mode := LodStepMode.NATIVE
# Compatibility getters for subclasses (kite_drone.gd).
var _lod_physics_paused: bool:
	get:
		return _lod_mode != LodStepMode.NATIVE
var _lod_manual_tick: bool:
	get:
		return _lod_mode == LodStepMode.MANUAL_TICK
var _lod_steer := Vector3.ZERO
var _has_phys_proc := false
var _lod_geo_cached := false
var _lod_geos: Array[GeometryInstance3D] = []
var _hull_parts: Array[GeometryInstance3D] = []
var _few_parts := false
# In the machine's own space, measured once at the first shot that lands on it.
var _shown_box := AABB()
const ARMOUR_REACH := 3.0
var _lod_colliders: Array[CollisionShape3D] = []
var _lod_separation := Vector3.ZERO
var _shoulder_push := Vector3.ZERO
var _shoulder_tick := -1
var _parting_since := -1
var _lod_horde_rank := 0
var _lod_horde_active := false
# In the middle rank though it stands close: it is drawn as itself, limbs and all.
var _whole := false
var _asked_at := Vector3.ZERO
var _lod_shadow_state := -1
var _lod_last_step_tick := -1
var _lod_manual_frame := -1
var _lod_pending_dt := 0.0
# How much of that its picture has had already.
var _shown_dt := 0.0
var _lod_motion_dt := 0.0
var _hitstop_frozen := false
var _proxy: InstanceBuffer
var proxy_slot := -1
var _has_proxy_transform_method := false
var _has_custom_mid_stride := false
var _flat_parent := false
var _far_yaw_cached := INF
var soa_dirty := true:
	set(v):
		soa_dirty = v
		if v and _soa_owner != null and _soa_idx >= 0:
			_soa_owner.call("mark_dirty", _soa_idx)
var _soa_owner: RefCounted = null
var _soa_idx := -1
static var soa_syncing := false
static var _soa_scratch: RefCounted = null
var _shader_instances: Array[GeometryInstance3D] = []
var _shader_rest_emit: Dictionary = {}
var _masked_hulls: Array[GeometryInstance3D] = []
var _shader_sync_dirty := true
var _last_inst_spot := Vector4.ZERO
# Parts that came or went since the lists of parts were last right, by instance id. Only these are looked at then:
# a Warden has over two hundred, and a scrape hung on it for a moment is no reason to search them all.
var _parts_in := {}
var _parts_out := {}
## How many parts were looked at so far to know what the body is made of.
var parts_looked_at := 0
var _last_inst_flash := Vector4(-1.0, -1.0, -1.0, -1.0)
var _last_inst_emit := Color(-1.0, -1.0, -1.0, -1.0)
var _last_inst_energy := -1.0
var _dressed := false


# "" when it is not attacking.
func attack_phase_now() -> String:
	return String(_atk.get("phase", ""))


# How far the wind-up has come, 0 to 1.
func attack_progress() -> float:
	var tele = _atk.get("tele")
	return float(tele.progress) if tele != null and is_instance_valid(tele) else float(_atk.get("progress", 1.0))


func seated_clips() -> Node:
	return _clips


# The way its wreck flies, for one that has not come apart yet. Those go before the ones that only fall.
var _flies := {}


func follow_hulk(hulk: Dictionary) -> void:
	if ShellQueue.goes_first(self):
		_flies = hulk
		return
	var clips := seated_clips()
	if is_instance_valid(clips):
		@warning_ignore("unsafe_method_access")
		clips.follow_hulk(hulk)


func set_windup_fact_progress(progress: float) -> void:
	_flush_soa_clocks()
	_atk = {"instance": 0, "row": "", "owner": kind, "phase": _TelegraphRecord.PHASE_STARTUP,
		"progress": progress, "tele": null, "geometry": {}, "managed": true}
	soa_dirty = true


func idle_pose_basis() -> Basis:
	return _idle_pose


func _visual_parent() -> Node3D:
	if reaction_pivot == null:
		reaction_pivot = Node3D.new()
		reaction_pivot.name = "ReactionPivot"
		add_child(reaction_pivot)
		_watch_shader_subtree(reaction_pivot)
	return reaction_pivot


func visual_root() -> Node3D:
	return _visual_parent()


# The nodes that hold what the player sees of it.
func figure() -> Array:
	return [visual_root()]


func crowd_model_root() -> Node3D:
	return reaction_pivot


var _ordinary_kind := ""
var _ordinary_cached := true


static func is_ordinary_kind(enemy_kind: String) -> bool:
	return not _NON_ORDINARY.has(enemy_kind) and not _Roster.is_boss_piece(enemy_kind)


# Ends a throw that is still in the machine, for a claw that holds it.
func end_throw() -> void:
	_knock = Vector3.ZERO


# Whether a pilot who runs through machines runs through this one.
func lets_through() -> bool:
	return is_ordinary_kind(kind)


func is_fleet_husk_eligible() -> bool:
	if ringed_out or is_in_group("spectator"):
		return false
	if not is_ordinary_kind(kind):
		return false
	return _Roster.has(kind) and _Roster.faction_of(kind) == _Roster.FLEET


func _ordinary_reaction() -> bool:
	if kind != _ordinary_kind:
		_ordinary_kind = kind
		_ordinary_cached = is_ordinary_kind(kind)
	return _ordinary_cached


static func _as_set(names: Array) -> Dictionary:
	var out := {}
	for entry in names:
		out[entry] = true
	return out


func react(reaction: String, direction: Vector3, handed := false, struck := true) -> void:
	_reaction_handed = handed
	if not reactions_enabled or _dead or not _ordinary_reaction():
		return
	_react_row = EventKinds.REACTIONS[reaction]
	_react_start = _react_pose
	_react_direction = Vector3(direction.x, 0.0, direction.z).normalized()
	_react_speed = _knocked_speed()
	_react_time = 0.0
	# What it has waited for its next thought was before this hit.
	_shown_dt = _lod_pending_dt
	_react_twist = 0.0
	_react_lean = 1.0
	_reeling = reaction == "reel"
	if struck and is_instance_valid(_clips):
		_clips.hit()
	# A small blow that finds it bowled over does not snap it upright: it rolls back.
	_react_rise = maxf(float(_react_row["rise"]), _react_start.angle_to(Quaternion.IDENTITY) / ROLL_BACK_RATE)
	_react_duration = _react_rise + float(_react_row["hold"]) + float(_react_row["recover"])
	if float(_react_row["tumble"]) > 0.0:
		_react_duration = minf(float(_react_row["limit"]), maxf(_react_duration, _react_speed / KNOCK_DECAY + float(_react_row["recover"])))
	_visual_parent()


# Of the many that one blow strikes only the first is dented at once, the others in their own next step.
static var _dent_tick := -1


func on_reaction_hit(hit: String, _force: float) -> void:
	note_player_bait(hit)
	if is_instance_valid(_clips) and _impact_look.has("beat"):
		_clips.hold_contact(_impact_look.beat.hold)
		if Thunder.on and Thunder.is_ball(hit) and _impact_look.through and int(_impact_look.beat.rank) >= 2 and _clips.has_method("dent"):
			var tick := Engine.get_physics_frames()
			if tick == _dent_tick:
				@warning_ignore("unsafe_method_access")
				_clips.dent_soon(_impact_look.at, global_position - _reaction_ball(), radius)
			else:
				@warning_ignore("unsafe_method_access")
				_clips.dent(_impact_look.at, global_position - _reaction_ball(), radius)
			_dent_tick = tick
	if _reaction_handed:
		_reaction_handed = false
		return
	var away := _knock if _knocked_speed() > 0.0 else global_position - _reaction_ball()
	react(String(EventKinds.impact(hit)["react"]), away)


func _on_reaction_hit(enemy: Node3D, hit: String, force: float) -> void:
	if enemy != self:
		return
	on_reaction_hit(hit, force)


func _reaction_ball() -> Vector3:
	var player = target.get("player") if is_instance_valid(target) and "player" in target else target
	return player.ball_position() if is_instance_valid(player) else global_position


func faced_ball() -> Vector3:
	return _reaction_ball()


func on_reaction_line(state: String, held: Node3D, _at: Vector3, _cause: String) -> void:
	if state.begins_with("chain_"):
		return
	if held == self and state in ["latched_body", "smash_committed", "fling", "tether_fling"]:
		note_player_bait(state)
	if not reactions_enabled or _dead or not _ordinary_reaction():
		return
	if state == "latched_body":
		_set_line_lean(1.0 if held == self else 0.0)
	elif state == "smash_committed":
		if _line_lean_goal != 0.0:
			_set_line_lean(-1.0)
	else:
		_set_line_lean(0.0)


func _on_reaction_line(state: String, held: Node3D, at: Vector3, cause: String) -> void:
	on_reaction_line(state, held, at, cause)


func _set_line_lean(goal: float) -> void:
	if goal == _line_lean_goal:
		return
	_line_lean_from = _line_lean
	_line_lean_goal = goal
	_line_lean_time = 0.0


func _reaction_axis(direction: Vector3) -> Vector3:
	var local := global_basis.inverse() * direction
	var axis := Vector3.UP.cross(local)
	return axis.normalized() if axis.length_squared() > 0.0001 else Vector3.RIGHT


func _update_reaction(delta: float) -> void:
	if not reactions_enabled or not _ordinary_reaction():
		_react_row = {}
		_react_pose = Quaternion.IDENTITY
		_line_lean = 0.0
		_line_lean_goal = 0.0
		_line_lean_from = 0.0
	if not _react_row.is_empty():
		_react_time += delta * (EventKinds.REEL_CATCH if _reeling and _braced() else 1.0)
		var rise := _react_rise
		var scale_angle := 1.0 / sqrt(maxf(weight, 1.0))
		var axis := _reaction_axis(_react_direction)
		var peak := deg_to_rad(float(_react_row["angle"])) * scale_angle * _react_lean
		var twist := deg_to_rad(_react_twist)
		if _react_time >= _react_duration:
			_react_pose = Quaternion.IDENTITY
			_react_row = {}
		elif _react_time < rise:
			_react_pose = _react_start.slerp(Quaternion(axis, peak) * Quaternion(Vector3.UP, twist), smoothstep(0.0, rise, _react_time))
		else:
			var recovery := rise + float(_react_row["hold"])
			var progress := clampf((_react_time - recovery) / (_react_duration - recovery), 0.0, 1.0)
			var angle := peak * (1.0 - smoothstep(0.0, 1.0, progress))
			if float(_react_row["tumble"]) > 0.0:
				var knock_share := clampf(_knocked_speed() / maxf(_react_speed, 0.001), 0.0, 1.0)
				angle *= knock_share
				angle += deg_to_rad(float(_react_row["tumble"])) * scale_angle * sin(PI * progress) * knock_share
			elif float(_react_row["overshoot"]) > 0.0:
				var overshoot := -peak * float(_react_row["overshoot"])
				angle = lerpf(peak, overshoot, smoothstep(0.0, 0.72, progress)) if progress < 0.72 else lerpf(overshoot, 0.0, smoothstep(0.72, 1.0, progress))
			_react_pose = Quaternion(axis, angle) * Quaternion(Vector3.UP, twist * clampf(angle / peak, -1.0, 1.0))
	_line_lean_time = minf(LINE_EASE, _line_lean_time + delta)
	_line_lean = _line_lean_goal if _line_lean_time >= LINE_EASE else lerpf(_line_lean_from, _line_lean_goal, smoothstep(0.0, LINE_EASE, _line_lean_time))
	if reaction_pivot == null and (_line_lean != 0.0 or not _react_row.is_empty()):
		_visual_parent()
	_update_idle(delta)
	var tilt := Transform3D.IDENTITY
	var turn := Transform3D.IDENTITY
	if _gait != null and reaction_pivot != null and not _dead:
		var walking := _on_its_feet() and _knocked_speed() < 1.0
		# A crew machine lays itself on the slope.
		_gait.step(delta, self, velocity, half_height / body_size, walking, _footing_normal() if walking and machine == null else Vector3.UP, radius / body_size)
		tilt = _gait.tilt
		turn = _gait.turn
	if reaction_pivot != null and not _dead:
		var lean_pose := Quaternion.IDENTITY
		if _line_lean != 0.0 and is_instance_valid(target):
			lean_pose = Quaternion(_reaction_axis(_reaction_ball() - global_position), deg_to_rad(LINE_LEAN) * _line_lean)
		var status_xform := _status_pose_transform()
		var next_xform := _over_pose(delta) * tilt * Transform3D(Basis(lean_pose * _react_pose), Vector3.ZERO) * turn * status_xform * Transform3D(_idle_pose, idle_offset)
		if reaction_pivot.transform != next_xform:
			reaction_pivot.transform = next_xform


func _update_idle(delta: float) -> void:
	idle_offset = Vector3.ZERO
	_idle_pose = Basis.IDENTITY
	if reaction_pivot == null or _dead or not EnemyMotion.active():
		return
	var row: Dictionary = WindupRows.ROWS.get(kind, {})
	if winding_up():
		if is_instance_valid(_clips):
			_posing = false
			_posed_struck = false
			_was_winding = false
			_ease_age = -1.0
			_release_age = -1.0
			_posed = ""
			_idle_mix = move_toward(_idle_mix, 0.0, delta / IDLE_FADE_OUT)
			idle_offset = _idle_held * _idle_mix
			_wind_pose = Basis.IDENTITY
			return
		_was_winding = true
		_ease_age = -1.0
		_idle_mix = move_toward(_idle_mix, 0.0, delta / IDLE_FADE_OUT)
		idle_offset = _idle_held * _idle_mix
		_idle_pose = EnemyMotion.pose_basis(row)
		if row.get("pose", {}).is_empty():
			_idle_pose = _attack_pose()
		else:
			_idle_pose = Transform3D(Basis.IDENTITY, Vector3.ZERO).interpolate_with(Transform3D(_idle_pose, Vector3.ZERO), 1.0 - _idle_mix).basis
		_wind_pose = _idle_pose
		return
	if _posing:
		_posing = false
		_release_age = 0.0 if _posed_struck else -1.0
		_posed_struck = false
		if _release_age < 0.0:
			_posed = ""
	if _was_winding:
		_was_winding = false
		_eased_from = _wind_pose
		_ease_age = 0.0 if _release_age < 0.0 else -1.0
	if _ease_age >= 0.0:
		_ease_age += delta
		var home := smoothstep(0.0, 1.0, _ease_age / POSE_EASE)
		_idle_pose = Transform3D(_eased_from, Vector3.ZERO).interpolate_with(Transform3D.IDENTITY, home).basis
		if _ease_age >= POSE_EASE:
			_ease_age = -1.0
	if _release_age >= 0.0:
		_idle_pose = WindupPoses.release(_posed, _release_age, EnemyMotion.motion_scale)
		_release_age += delta
		if _release_age >= WindupPoses.RELEASE_SECONDS:
			_release_age = -1.0
			_posed = ""
	var idle: Dictionary = row.get("idle", EnemyMotion.REST_SWAY)
	if _idle_clock < 0.0:
		_idle_period = float(idle.beats) * EnemyMotion.attack_clock(kind, self)
		_idle_clock = float(absi(hash(Vector3i(global_position.round()))) % 97) / 97.0 * _idle_period
	_idle_clock += delta
	_idle_held = EnemyMotion.idle_offset(idle, _idle_clock, _idle_period)
	_idle_mix = move_toward(_idle_mix, 1.0, delta / IDLE_FADE_IN)
	idle_offset = _idle_held * _idle_mix


func _attack_pose() -> Basis:
	if is_instance_valid(_clips) or _atk.is_empty():
		return Basis.IDENTITY
	var pose := EventKinds.attack_pose(String(_atk["row"]))
	if not WindupPoses.has_pose(pose):
		return Basis.IDENTITY
	if int(_atk["instance"]) != _posed_instance:
		_posed_instance = int(_atk["instance"])
		_posed_struck = false
	_posed = pose
	_posing = true
	_release_age = -1.0
	var tele = _atk.get("tele")
	var live := tele != null and is_instance_valid(tele)
	var progress: float = tele.progress if live else float(_atk["progress"])
	_posed_struck = _posed_struck or String(_atk["phase"]) != PHASE_WINDUP or progress >= 1.0
	return WindupPoses.windup(pose, progress, tele.age if live else 0.0, EnemyMotion.motion_scale)


func winding_up() -> bool:
	if not _atk.is_empty() or telegraph() != null:
		return true
	if not WindupRows.has_state_facts(kind):
		return false
	return not WindupRows.state_facts(self).is_empty()


# How far the wind-up is, 0 to 1, or -1 when there is none. The blow itself is no wind-up any more.
func windup_share() -> float:
	if _dead or not winding_up():
		return -1.0
	var phase := attack_phase_now()
	if phase != "" and phase != PHASE_WINDUP:
		return -1.0
	var mark := telegraph()
	# Some marks lie there as a standing hazard and have no progress.
	var shown: Variant = mark.get("progress") if is_instance_valid(mark) else null
	var progress: float = attack_progress() if shown == null else float(shown)
	return progress if progress < 1.0 else -1.0


func wreck_direction() -> Vector3:
	return _death_direction()


func _death_direction() -> Vector3:
	var away := Vector3(_knock.x, 0.0, _knock.z)
	if away.length_squared() < 0.01:
		away = global_position - _reaction_ball()
		away.y = 0.0
	return away.normalized() if away.length_squared() > 0.0001 else Vector3.ZERO


var _terrain_height_cb: Callable


static func _claim_slot(root: Node) -> int:
	var pool := HordePool.for_root(root) as HordePool
	if pool != null:
		return pool.next_unit_slot()
	_next_unit_serial += 1
	return _next_unit_serial


func _setup_common(target_ref, terrain_ref, root_ref, live_ref: Callable, spec_ref := {}) -> void:
	if _unit_serial == 0 or world_root != root_ref:
		_unit_serial = _claim_slot(root_ref)
	if spawn_epoch == 0:
		_has_phys_proc = has_method("_physics_process")
		_has_proxy_transform_method = has_method("proxy_transform")
		_has_custom_mid_stride = _is_custom_mid_script(get_script())
		_standard_far_move = is_standard_far_script(get_script())
		_built_floors = not _is_one_of(get_script(), OFF_THE_GROUND)
	spawn_epoch += 1
	_dead = false
	_hitstop_frozen = false
	_lod_mode = LodStepMode.NATIVE
	soa_dirty = true
	_soa_owner = null
	_soa_idx = -1
	visible = true
	set_physics_process(true)
	lod_tier = LodTier.NEAR
	_lod_last_step_tick = -1
	_lod_manual_frame = -1
	_lod_pending_dt = 0.0
	_shown_dt = 0.0
	_lod_motion_dt = 0.0
	_lod_steer = Vector3.ZERO
	_lod_separation = Vector3.ZERO
	_shoulder_tick = -1
	_parting_since = -1
	_shoulder_push = Vector3.ZERO
	target = target_ref
	terrain = terrain_ref
	_terrain_height_cb = Callable(terrain, "height") if terrain != null else Callable()
	_sky_line = terrain.sky_below() if terrain != null and terrain.has_method("sky_below") else -INF
	var land: Object = terrain
	_firm_cb = Callable(land, "firm_square") if land != null and land.has_method("firm_square") else Callable()
	_last_deck = Vector3.INF
	_skirt_left = 0.0
	_skirt_next = SKIRT_S.x
	_in_tube_cb = Callable(terrain, "in_tube") if terrain != null and terrain.has_method("has_tubes") and terrain.has_tubes() else Callable()
	world_root = root_ref
	live = live_ref
	spec = spec_ref
	hangs = false
	stands_out = false
	_falls = false
	_fell_mps = 0.0
	_clear_rank()
	_spec_armour = String(spec_ref.get("armour", ""))
	_refresh_priority()
	_reaction_bus = world_root.get_node_or_null("GameEvents") if world_root != null else null
	if _reaction_bus != null and not world_root.has_meta("combat_reaction_dispatch"):
		if not _reaction_bus.line_state_changed.is_connected(_on_reaction_line):
			_reaction_bus.line_state_changed.connect(_on_reaction_line)
		if not _reaction_bus.enemy_struck.is_connected(_on_reaction_hit):
			_reaction_bus.enemy_struck.connect(_on_reaction_hit)
	if not is_in_group("enemy"):
		add_to_group("enemy")
	if kind == "warden" or kind == "swarm_remnant":
		add_to_group("windup_subject")
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(3, true)
	set_collision_mask_value(1, true)
	# Nothing rubs along a machine: a ball that grazes one pays for its turn and no more.
	PhysicsServer3D.body_set_param(get_rid(), PhysicsServer3D.BODY_PARAM_FRICTION, 0.0)
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = false
	floor_max_angle = deg_to_rad(60.0)
	_init_arrival_gate()
	if has_signal("released") and not is_connected("released", _facts_on_released):
		connect("released", _facts_on_released)


func _arrival_calm() -> bool:
	for candidate in [world_root, world_root.get_parent() if world_root != null else null]:
		if candidate != null and "ctx" in candidate and candidate.ctx != null and bool(candidate.ctx.get("calm")):
			return true
	return false


func _init_arrival_gate() -> void:
	_arrival_seen_s = 0.0
	_arrival_tick = _LandingBook.now()
	_arrival_was_visible = false
	_unseen_s = 0.0
	_called_left = -1.0
	remove_meta("arrival_heard")
	_arrival_points = PackedVector3Array()
	_arrival_look_tick = -ARRIVAL_RAY_INTERVAL_TICKS
	if _arrival_calm():
		_arrival_ready = true
		set_meta("arrival_state", "live")
		return
	_arrival_ready = false
	set_meta("arrival_state", "entering")


# Its clock is its own, whoever asks: one that changes rank between two looks loses none of its time. It stands still
# while the game is paused, and runs slowly in slow motion.
func _step_arrival() -> void:
	if _arrival_ready or _dead:
		return
	var now := _LandingBook.now()
	var dt := clampf(_LandingBook.seconds(now - _arrival_tick), 0.0, ARRIVAL_STEP_S)
	_arrival_tick = now
	if kind in ["warden", "vault"] or _arrival_calm():
		_arrival_ready = true
		set_meta("arrival_state", "live")
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		_arrival_ready = true
		set_meta("arrival_state", "live")
		return
	if _arrival_was_visible:
		_arrival_seen_s += dt
	_arrival_was_visible = _arrival_visible(_Chase.sight_view(cam), cam)
	if _arrival_seen_s >= ARRIVAL_LEAD_S or _heard(dt):
		_arrival_ready = true
		set_meta("arrival_state", "live")
		return
	set_meta("arrival_state", "entering")


# In the crowd's rank a decision spans many steps. One that is still on its way in is asked here between them, as often as
# a near one looks.
func watch_arrival(tick: int) -> void:
	if (tick + _unit_serial) % ARRIVAL_RAY_INTERVAL_TICKS == 0:
		_step_arrival()


func is_arriving() -> bool:
	return not _arrival_ready and not _dead


# True once the player has heard this one, from its side, and had time to turn.
func _heard(dt: float) -> bool:
	if _called_left >= 0.0:
		_called_left -= dt
		return _called_left < 0.0
	# One that still comes out of iron counts too: it may not strike yet, and it can be heard.
	if _arrival_was_visible or not _blows_live() or not is_instance_valid(target) or global_position.distance_to(_ball()) > CALL_NEAR_M:
		return false
	_unseen_s += dt
	if _unseen_s < CALL_AFTER_S:
		return false
	var since: float = float(Engine.get_physics_frames() - int(_last_call.get("tick", -Engine.physics_ticks_per_second * 60))) / Engine.physics_ticks_per_second
	if since < CALL_LEAD_S and global_position.distance_to(_last_call.at) <= CALL_TOGETHER_M:
		_called_left = CALL_LEAD_S
	elif since >= CALL_GAP_S and is_instance_valid(_reaction_bus):
		_last_call = {"tick": Engine.get_physics_frames(), "at": global_position}
		_called_left = CALL_LEAD_S
		_reaction_bus.world_fact.emit("machine_calls", global_position)
	set_meta("arrival_heard", _called_left >= 0.0)
	return false


# Each machine asks for itself. One that comes from behind or over a hill has not been seen because its pack has.
# The sight line starts metres behind the picture and is wider beside the ball, so what counts lies in the `picture` too.
func _arrival_visible(cam: Camera3D, picture: Camera3D) -> bool:
	if not is_visible_in_tree():
		return false
	if _arrival_points.is_empty():
		var h := maxf(half_height / body_size, 0.5)
		var r := maxf(radius / body_size, 0.5)
		_arrival_points = PackedVector3Array([
			Vector3.ZERO,
			Vector3(0.0, h, 0.0),
			Vector3(0.0, -h * 0.8, 0.0),
			Vector3(r, 0.0, 0.0),
			Vector3(-r, 0.0, 0.0),
			Vector3(0.0, 0.0, r),
			Vector3(0.0, 0.0, -r),
		])
	var tick := Engine.get_physics_frames()
	if tick - _arrival_look_tick < ARRIVAL_RAY_INTERVAL_TICKS:
		return _arrival_was_visible
	_arrival_look_tick = tick
	var world := cam.get_world_3d()
	if world == null or world.direct_space_state == null:
		return false
	for i in _arrival_points.size():
		var at := (_arrival_point + i) % _arrival_points.size()
		var point := to_global(_arrival_points[at])
		if cam.is_position_in_frustum(point) and picture.is_position_in_frustum(point):
			var ray := PhysicsRayQueryParameters3D.create(cam.global_position, point, 1)
			ray.hit_from_inside = true
			_arrival_point = (at + 1) % _arrival_points.size()
			return world.direct_space_state.intersect_ray(ray).is_empty()
	return false


func _set_health(value: float) -> void:
	hp = value
	max_hp = value


# Marks take half the body's growth. A ball that keeps rolling at 14 m/s still
# leaves the widest of them inside its warning.
const MARK_GROWTH := 0.5


func grown(metres: float) -> float:
	return metres * mark_size


# Call after setup. The pack's muster shares health and pay between a big
# leader and its crew; the body, hull and marks follow the same rank.
func take_rank(rank: Dictionary) -> void:
	var next := float(rank.get("size", 1.0))
	var share := float(rank.get("share", 1.0))
	leads_pack = bool(rank.get("lead", false))
	if leads_pack:
		set_meta("pack_lead", true)
	global_position.y += half_height * (next - body_size)
	radius *= next / body_size
	half_height *= next / body_size
	body_size = next
	mark_size = 1.0 + (body_size - 1.0) * MARK_GROWTH
	scale = Vector3.ONE * body_size
	_tell_reach()
	_set_health(max_hp * share)
	if scrap_value > 0:
		scrap_value = maxi(1, roundi(scrap_value * share))
	_arrival_points = PackedVector3Array()
	_refresh_priority()
	soa_dirty = true


func _clear_rank() -> void:
	leads_pack = false
	body_size = 1.0
	mark_size = 1.0
	_tell_reach()
	if scale != Vector3.ONE:
		scale = Vector3.ONE


func knockdown(seconds: float, direction := Vector3.UP, force := 14.0) -> void:
	if _dead:
		return
	_knockdown_left = maxf(_knockdown_left, seconds)
	var push := direction if direction.length_squared() > 0.0001 else Vector3.UP
	knock(push, force)
	react("stagger", push, false, true)


# It tips over its edge towards `way`, all of it at once, and lies so until `seconds` after the last call.
func tip_over(way: Vector3, seconds: float) -> void:
	if _dead:
		return
	if way.dot(_tip_way) < 0.9:
		_gone_over = 0.0
	_tip_way = way
	_tip_left = seconds
	_knockdown_left = maxf(_knockdown_left, seconds)
	var _pivot := _visual_parent()
	_wake_struck()


func _over_pose(delta: float) -> Transform3D:
	_tip_left = maxf(0.0, _tip_left - delta)
	_gone_over = move_toward(_gone_over, 1.0 if _tip_left > 0.0 else 0.0, delta / (TIP_S if _tip_left > 0.0 else TIP_UP_S))
	if _gone_over <= 0.0:
		return Transform3D.IDENTITY
	# Slow off its feet, then faster: that is a fall and not a push.
	var over := _gone_over * _gone_over if _tip_left > 0.0 else smoothstep(0.0, 1.0, _gone_over)
	var edge := ((global_basis.inverse() * _tip_way).slide(Vector3.UP).normalized() * radius + Vector3.DOWN * half_height) / body_size
	return Transform3D(Basis.IDENTITY, edge) * Transform3D(Basis(Quaternion(_reaction_axis(_tip_way), deg_to_rad(TIP_DEG) * over)), -edge)


func is_knocked_down() -> bool:
	return _knockdown_left > 0.0


func knockdown_left() -> float:
	return _knockdown_left


func knock(direction: Vector3, force: float) -> void:
	notice("hit")
	if _dead or direction.length_squared() < 0.0001:
		return
	_flush_soa_clocks()
	knocks += 1
	_apply_knock(direction, force)
	soa_dirty = true
	_wake_struck()


# Struck or thrown it takes every step again, walls and all, from this one on.
func _wake_struck() -> void:
	if _whole and lod_tier == LodTier.MID:
		set_lod_tier(LodTier.NEAR)
	if _lod_mode == LodStepMode.BATCHED and lod_tier == LodTier.NEAR and not _hitstop_frozen and not is_physics_processing():
		_resume_lod_physics()


func _apply_knock(direction: Vector3, force: float) -> void:
	var push := direction.normalized() * force / weight
	if push.length() > Vector3(_knock.x, 0.0, _knock.z).length():
		_knock = Vector3(push.x, _knock.y, push.z)
	_knock.y = maxf(_knock.y, maxf(push.y, force * 0.2 / weight))
	_track_knocked()


func knocked_speed() -> float:
	return _knocked_speed()


# Redirects an already-knocked body cleanly on kinetic chain rebounds while re-arming wall-slam and bowling counters.
func redirect_knock(direction: Vector3, speed: float, lift := 0.0) -> void:
	notice("hit")
	if _dead or direction.length_squared() < 0.0001:
		return
	_flush_soa_clocks()
	knocks += 1
	var flat := Vector3(direction.x, 0.0, direction.z)
	var dir := flat.normalized() if flat.length_squared() > 0.0001 else direction.normalized()
	_knock = Vector3(dir.x * speed, maxf(_knock.y, maxf(lift, speed * 0.2)), dir.z * speed)
	_track_knocked()
	soa_dirty = true
	_wake_struck()


func apply_field_velocity(planar_vel: Vector3, lift_vel := 0.0, spin_rad_s := 0.0, hold_s := 0.12) -> void:
	if _dead or not planar_vel.is_finite():
		return
	_field_vel = Vector3(planar_vel.x, 0.0, planar_vel.z)
	_field_lift = lift_vel
	_field_spin = spin_rad_s
	_field_left = maxf(_field_left, hold_s)
	soa_dirty = true
	_wake_struck()


func clear_field_velocity() -> void:
	_field_vel = Vector3.ZERO
	_field_lift = 0.0
	_field_spin = 0.0
	_field_left = 0.0


# A weapon's hit beyond its shove (EventKinds.SHOT_FORCE): quick shots add up until a light machine walks
# backwards, a heavy one rocks and slows or reels on its feet, and the body turns toward the side it was hit on. None of it counts
# as knock speed, so it never breaks an attack or bowls a body.
func take_shot(hit: String, direction: Vector3, contact := Vector3.INF, share := 1.0) -> void:
	var row: Dictionary = EventKinds.SHOT_FORCE.get(hit, {})
	# A machine on the hook answers to the rope alone.
	if row.is_empty() or _dead or not _ordinary_reaction() or _line_lean_goal != 0.0:
		return
	var body: Dictionary = EventKinds.force_class(weight)
	var along := Vector3(direction.x, 0.0, direction.z).normalized()
	_knock.y *= float(body["hop"])
	var side := 0.4 if knocks % 2 == 0 else -0.4
	if contact.is_finite():
		side = clampf((contact - global_position).cross(along).y / maxf(radius, 0.1) + 0.5 * side, -1.0, 1.0)
	if float(row["reel_s"]) > 0.0 and bool(body["reels"]):
		_reel_left = maxf(_reel_left, float(row["reel_s"]))
		react("reel", along, true, false)
	elif row["react"] != "":
		if body["rocks"] != "":
			react(body["rocks"], along.rotated(Vector3.UP, deg_to_rad(float(body["sway"])) * signf(side)), true, false)
		else:
			react(row["react"], along, true, false)
	if float(row["slow"]) > 0.0 and bool(body["slows"]):
		_slow = float(row["slow"])
		_slow_left = EventKinds.SLOW_S
		soa_dirty = true
	_react_twist = float(body["blast_twist" if float(row["reel_s"]) > 0.0 else "twist"]) * side
	var push := float(row["press"]) * float(body["press"]) * clampf(share, 0.0, 1.0)
	if push <= 0.0 or _braced():
		return
	_press = ((_press if is_pressed() else Vector3.ZERO) + along * push).limit_length(EventKinds.PRESS_CAP * float(body["press"]))
	_press_until = Engine.get_physics_frames() + ceili(_press.length() / EventKinds.PRESS_DECAY * Engine.physics_ticks_per_second) + 1
	soa_dirty = true


# The shot that just landed was held first: `charge` 0 to 1.
func deepen_shot(charge: float) -> void:
	if _dead or _react_row.is_empty() or _line_lean_goal != 0.0:
		return
	_react_lean = lerpf(1.0, EventKinds.CHARGED_LEAN, clampf(charge, 0.0, 1.0))
	_react_twist *= _react_lean


func is_pressed() -> bool:
	return _press != Vector3.ZERO and Engine.get_physics_frames() < _press_until


# A charge has just taken its step from it.
func is_reeling() -> bool:
	return _reel_left > 0.0


# An attack in progress plants its feet: its warning on the ground stays true.
func _braced() -> bool:
	return is_telegraphing() or winding_up()


func _step_press(delta: float) -> Vector3:
	if not is_pressed():
		_press = Vector3.ZERO
		return Vector3.ZERO
	var now := _press
	_press = _press.move_toward(Vector3.ZERO, EventKinds.PRESS_DECAY * delta)
	return Vector3.ZERO if _braced() else now


# How much of its walk the guns leave a heavy machine right now. An attack is never slowed.
func walk_share() -> float:
	if _slow_left <= 0.0 or _braced():
		return 1.0
	return 1.0 - _slow * minf(1.0, _slow_left / EventKinds.SLOW_EASE)


func _forced_stride(stride: Vector3, pressed: Vector3) -> Vector3:
	if _reel_left > 0.0 and not _braced():
		stride = Vector3.ZERO
	if stride.length() < EventKinds.SLOW_UPTO:
		stride *= walk_share()
	return stride * (1.0 - minf(1.0, pressed.length() / EventKinds.PRESS_STOPS_WALK)) + pressed


# What feels nothing does not light up either, whoever asks for it: the ball does at the contact, before the hit is judged.
func flash() -> void:
	if hit_is_futile({}):
		return
	_flush_soa_clocks()
	var profile: Vector3 = CROWD_HITS[_unit_serial % CROWD_HITS.size()] if _lod_horde_active else SOLO_HIT
	if _lod_horde_active and _flash == 1.0 and _hit_profile == profile and not _shader_sync_dirty and _parts_in.is_empty():
		return
	_hit_profile = profile
	_flash = 1.0
	soa_dirty = true
	_flash_spot = _struck_spot()
	_paint_flash()


# The blow it lit up for turned out to cost it nothing.
func put_out() -> void:
	if _flash <= 0.0:
		return
	_flush_soa_clocks()
	_flash = 0.0
	soa_dirty = true
	_paint_flash()


# Where the blow being told of landed, or else the side the ball is on, in this body's own space.
func _struck_spot() -> Vector3:
	var at: Vector3 = _impact_look.get("at", Vector3.INF)
	if not at.is_finite():
		var player = target.get("player") if is_instance_valid(target) and "player" in target else target
		if not is_inside_tree() or not is_instance_valid(player) or not player.has_method("shown_position"):
			return Vector3.ZERO
		at = ImpactLook.contact_point(self, player.shown_position())
	return to_local(at)


func _hit_light() -> float:
	if _flash <= 0.0:
		return 0.0
	var peak := _hit_profile.z
	if peak == 0.0:
		return _flash * _hit_profile.y
	var elapsed := (1.0 - _flash) * _hit_profile.x
	if elapsed < peak:
		return _hit_profile.y * lerpf(0.45, 1.0, elapsed / peak)
	return _hit_profile.y * (_flash * _hit_profile.x) / (_hit_profile.x - peak)


# How white a hit turns it, 0 to 1.
func crowd_flash() -> float:
	return FlashGuard.whiten(_hit_light())


func crowd_tint() -> Color:
	# Modulate baked enamel instead of bleaching every material in the batch.
	var lift := FlashGuard.whiten(_hit_light())
	return Color(1.0 + lift * 2.0, 1.0 + lift * 1.7, 1.0 + lift)


func is_dead() -> bool:
	return _dead


func plating_now() -> float:
	return plating


func armour_class() -> String:
	if _spec_armour == "" and _soaked_left > 0.0:
		return "wet"
	return _spec_armour


var _soaked_left := 0.0


func soak(seconds: float) -> void:
	_flush_soa_clocks()
	_soaked_left = maxf(_soaked_left, seconds)
	soa_dirty = true


func wet() -> bool:
	return armour_class() == "wet"


func plating_for(_kind: String, _part: String) -> float:
	return plating_now()


func hit_mult(_kind: String, _part: String) -> float:
	return 1.0


func set_parts(boxes: Array[AABB], drums: Array[bool], reach: float) -> void:
	part_boxes = boxes
	part_drums = drums
	_part_reach = reach
	_tell_reach()


func _tell_reach() -> void:
	body_reach = _part_reach * body_size
	if _movement_index != null and _movement_index.has_method("note_reach"):
		_movement_index.note_reach(self)


func weak_points() -> Array:
	return []


func contact_part(_ball: Vector3, _kind: String) -> String:
	return ""


func on_struck(hit_kind: String, _part: String, _result: Dictionary) -> void:
	note_player_bait(hit_kind)


func note_player_bait(cause_tag := "hit") -> void:
	_flush_soa_clocks()
	_player_bait_at = _bait_clock
	_player_bait_cause = cause_tag
	soa_dirty = true


func is_player_baited(window := PLAYER_BAIT_WINDOW) -> bool:
	_flush_soa_clocks()
	return _player_bait_at >= 0.0 and (_bait_clock - _player_bait_at) <= window


func player_bait_cause() -> String:
	return _player_bait_cause if is_player_baited() else ""


func player_bait_age() -> float:
	_flush_soa_clocks()
	return _bait_clock - _player_bait_at if _player_bait_at >= 0.0 else INF


# The ball, the line, a shot the player fired or something they set off has just touched this machine.
func note_hand() -> void:
	_flush_soa_clocks()
	_hand_at = _bait_clock


func had_hand(window := PLAYER_BAIT_WINDOW) -> bool:
	_flush_soa_clocks()
	return _bait_clock - _hand_at <= window


func advance_bait_clock(delta: float) -> void:
	_flush_soa_clocks()
	_bait_clock += maxf(0.0, delta)


func fight() -> String:
	return ""


func absorbs_hit(_result: Dictionary) -> bool:
	return false


# An absorbed hit may still take a plate or throw a machine off its hold. This one changes nothing at all.
# Asked without a result: whether the machine feels nothing at all just now.
func hit_is_futile(result: Dictionary) -> bool:
	return result.get("futile", false)


func apply_elite_cue(affix_id: String, tier := 1) -> void:
	_clear_elite_cue()
	if not affix_id.is_empty():
		if kind != "plated_brute":
			_elite_attack = _EliteAffixes.row(affix_id)
			_elite_rest = 0.35
		_elite_cue = _EliteAffixes.attach_affix_rig(_visual_parent(), affix_id, tier, radius / body_size, half_height / body_size, FlashGuard.on, _EliteAffixes.mount_y_for(kind, half_height / body_size))
		_lod_geo_cached = false
	_refresh_priority()
	# The director attaches the affix after spawn, sometimes to an already
	# batched body. Show the crown and its rig before the first drawn frame.
	if _is_priority and lod_tier != LodTier.NEAR:
		set_lod_tier(LodTier.NEAR)


func _clear_elite_cue() -> void:
	_elite_attack = {}
	affix_attacks = 0
	_clear_elite_warning()
	if is_instance_valid(_elite_cue):
		_elite_cue.queue_free()
	_elite_cue = null


static func _oct_ring(center: Vector3, hx: float, hz: float, ch: float, basis: Basis) -> Array[Vector3]:
	var cx := minf(ch, hx * 0.48)
	var cz := minf(ch, hz * 0.48)
	var local: Array[Vector3] = [
		Vector3(hx, 0.0, hz - cz),
		Vector3(hx - cx, 0.0, hz),
		Vector3(-hx + cx, 0.0, hz),
		Vector3(-hx, 0.0, hz - cz),
		Vector3(-hx, 0.0, -hz + cz),
		Vector3(-hx + cx, 0.0, -hz),
		Vector3(hx - cx, 0.0, -hz),
		Vector3(hx, 0.0, -hz + cz),
	]
	var out: Array[Vector3] = []
	for p in local:
		out.append(center + basis * p)
	return out


static func _ring_center(ring: Array[Vector3]) -> Vector3:
	var sum := Vector3.ZERO
	for p in ring:
		sum += p
	return sum / float(maxi(1, ring.size()))


static func _append_loft(st: SurfaceTool, rings: Array, cap_bottom := true, cap_top := true) -> void:
	if rings.size() < 2:
		return
	var centers: Array[Vector3] = []
	for r in rings:
		centers.append(_ring_center(r))
	var n: int = (rings[0] as Array).size()
	for i in range(rings.size() - 1):
		var r0: Array[Vector3] = rings[i]
		var r1: Array[Vector3] = rings[i + 1]
		var seg_mid := (centers[i] + centers[i + 1]) * 0.5
		for k in n:
			var k1 := (k + 1) % n
			var a := r0[k]
			var b := r0[k1]
			var c := r1[k1]
			var d := r1[k]
			var quad_mid := (a + b + c + d) * 0.25
			var outward := quad_mid - seg_mid
			_append_tri(st, a, d, c, outward)
			_append_tri(st, a, c, b, outward)
	if cap_bottom:
		var r_bot: Array[Vector3] = rings[0]
		var c_bot := centers[0]
		var bot_out := c_bot - centers[1]
		for k in n:
			_append_tri(st, c_bot, r_bot[k], r_bot[(k + 1) % n], bot_out)
	if cap_top:
		var r_top: Array[Vector3] = rings[rings.size() - 1]
		var c_top := centers[rings.size() - 1]
		var top_out := c_top - centers[rings.size() - 2]
		for k in n:
			_append_tri(st, c_top, r_top[(k + 1) % n], r_top[k], top_out)


static func _append_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var norm := (c - a).cross(b - a)
	if norm.length_squared() <= 1e-10:
		return
	if norm.dot(outward) < 0.0:
		var tmp := b
		b = c
		c = tmp
		norm = -norm
	st.set_normal(norm.normalized())
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func elite_cue() -> Node3D:
	return _elite_cue if is_instance_valid(_elite_cue) else null


func set_tint(state: String) -> void:
	if state == tint_state:
		return
	tint_state = state
	_glance_left = 0.0
	var now := state == "amber"
	for mat in _tint_materials:
		_paint_plate(mat as StandardMaterial3D, state)
	for crack in _cracks:
		if is_instance_valid(crack):
			crack.visible = now
	_rim_clock = 0.0
	if _flash <= 0.0:
		_apply_rest_look()


func damage_scale() -> float:
	return 1.0


# A reaction may synchronously strike this same target again. Restore the
# earlier strike when the inner hit finishes, including on a pooled body.
func exchange_impact(next: Dictionary) -> Dictionary:
	var previous := _impact_look
	_impact_look = next
	return previous


func impact_look() -> Dictionary:
	return _impact_look


func take_damage(amount: float) -> float:
	if _dead:
		return 0.0
	if amount > 0.0:
		notice("hit")
	var removed := minf(amount, hp)
	hp -= amount
	if hp <= 0.0:
		_die()
	else:
		flash()
		_wake_struck()
	return removed


func telegraph() -> Node3D:
	return _telegraph if is_instance_valid(_telegraph) else null


# What a body that stays needs to know once this node is gone.
func off_shift_facts() -> Dictionary:
	var player = target.player if is_instance_valid(target) and "player" in target else target
	if ringed_out or OffShift.manner_of(kind) == "" or not is_instance_valid(player) or not player.has_method("shown_position"):
		return {}
	var bus := _reaction_bus
	var shove := shove_body
	return {"kind": kind, "radius": radius, "half_height": half_height, "player": player,
		"number": int(machine.number) if is_instance_valid(machine) else -1,
		"arrived": func(machine_kind: String, at: Vector3) -> void:
			if is_instance_valid(bus) and bus.has_signal("pack_offshift"):
				bus.pack_offshift.emit(machine_kind, at),
		"report": func(at: Vector3, velocity: Vector3, size: float) -> void:
			if shove.is_valid():
				shove.call(at, velocity, size)
			if is_instance_valid(bus) and bus.has_signal("world_fact"):
				bus.world_fact.emit("off_shift_bumped", at)}


# Throws one named part off this machine, alive or not. A crew machine lists its
# own (Part_Disc). An older body takes a row of its clip parts ("claws",
# "harpoon") or any node of the model.
func shed_part(part_name: String, direction := Vector3.ZERO) -> bool:
	if is_instance_valid(machine):
		return shed_machine_parts([part_name], direction)
	if not is_instance_valid(_clips) or not _clips.has_method("part_named"):
		return false
	var part: Node3D = _clips.part_named(part_name)
	if part == null or not part.is_visible_in_tree():
		return false
	if EnemyMotion.fling(part, get_parent(), _shed_way(direction), _shed_floor()) == null:
		return false
	part.visible = false
	_shed_parts.append(part)
	return true


# Several parts of a crew machine at once, each on its own way. `speed` is how fast what tore them off was going.
func shed_machine_parts(part_names: Array, direction := Vector3.ZERO, speed := 0.0) -> bool:
	var loose := []
	for row in machine.parts():
		if row.name in part_names:
			loose.append({"node": machine.take_off(row.name), "weight": row.weight, "rolls": row.rolls})
	return EnemyMotion.fling_parts(loose, get_parent(), _shed_way(direction), _shed_floor(), speed) != null


func _shed_way(direction: Vector3) -> Vector3:
	return direction if direction.length_squared() > 0.0001 else global_position - _reaction_ball()


func _shed_floor() -> Callable:
	return _terrain_height_cb if terrain != null else Callable()


# A recalled machine leaves without a kill, wreck, split or scrap award.
func withdraw() -> void:
	if _dead:
		return
	_recall()
	visible = false
	queue_free()


# The same in view: its light goes out, it drops where it stands and sinks into the ground.
func drop_out() -> void:
	if _dead:
		return
	_recall()
	_go_dark()
	var floor_y: float = terrain.height(global_position.x, global_position.z) if terrain != null else global_position.y - half_height
	var fall := create_tween()
	fall.tween_property(self, "global_position:y", floor_y + half_height * 0.6, DROP_S).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fall.parallel().tween_property(self, "rotation:z", DROP_TILT, DROP_S).set_ease(Tween.EASE_IN)
	fall.tween_interval(DROP_LIES_S)
	fall.tween_property(self, "global_position:y", floor_y - half_height * 2.0, DROP_SINK_S)
	fall.tween_callback(queue_free)


func _go_dark() -> void:
	if is_instance_valid(machine):
		machine.go_dark()


func _recall() -> void:
	_leave_combat()
	_AttackBudget.forget(self)
	if _movement_index != null:
		_movement_index.remove(self)
		track_movement(null)
	set_physics_process(false)


func _leave_combat() -> void:
	_leave_work()
	_clear_elite_warning()
	_dead = true
	soa_dirty = true
	set_proxy_rendered(false)
	_hitstop_frozen = false
	_lod_mode = LodStepMode.NATIVE
	_rally_left = 0.0
	_settle_look()
	_facts_end(true)
	collision_layer = 0
	collision_mask = 0
	_clear_telegraph()
	remove_from_group("enemy")
	if kind == "warden" or kind == "swarm_remnant":
		remove_from_group("windup_subject")


func _die() -> void:
	_leave_combat()
	var horde := dies_in_crowd() and not keeps_body and world_root != null and bool(world_root.get_meta("horde_active", false))
	var pool := HordePool.for_root(world_root) as HordePool if horde else null
	if pool != null and (ringed_out or OffShift.manner_of(kind) == ""):
		visible = false
		set_physics_process(false)
		var dir := _death_direction()
		var land := _terrain_height_cb if not ringed_out and terrain != null else Callable()
		var wreck := _wreck()
		var death_pos := global_position
		died.emit(death_pos, scrap_value)
		if not ringed_out:
			_dent_now()
			EnemyMotion.scatter_crowd(pool, self, kind, dir, land, _base_color, wreck)
			var tick := Engine.get_physics_frames()
			if tick - _horde_tag_frame >= 24 and is_ordinary_kind(kind) and EnemyMotion.live_tag_count() < EnemyMotion.tag_cap():
				_horde_tag_frame = tick
				EnemyMotion.pop_shift_tag(self, kind, dir, land)
		if pooled_archetype:
			pool.recycle_enemy.call_deferred(kind, self)
		else:
			queue_free()
		return
	if _goes_at_once() or not ShellQueue.waits(self, _come_apart.bind(_death_direction(), _wreck())):
		shed_shell()
		died.emit(global_position, scrap_value)
		queue_free()
		return
	set_physics_process(false)
	died.emit(global_position, scrap_value)


# Only a crew machine that nobody has hold of may stand a few ticks longer: it keeps still at the start of its last second.
func _goes_at_once() -> bool:
	return keeps_body or ringed_out or not is_instance_valid(machine) or not EnemyClips.active() or not is_ordinary_kind(kind)


func _come_apart(late: float, dir: Vector3, wreck: Dictionary) -> void:
	_come_open(dir, wreck, late)
	if not _flies.is_empty():
		follow_hulk(_flies)
	queue_free()


func _wreck() -> Dictionary:
	var finish: Dictionary = _impact_look.get("finish", {})
	if finish.is_empty():
		finish = ImpactLook.FINISH[ImpactLook.family(self, last_damage_source)]
	var affix := String(get_meta("elite_affix", ""))
	var elite := bool(get_meta("elite_pack", false)) or is_instance_valid(_elite_cue) or affix != ""
	return {"finish": finish, "elite": elite, "weight": ImpactLook.death(kind, elite, _impact_look),
		"crest": _EliteAffixes.crown_mesh(affix) if _EliteAffixes.ROWS.has(affix) else null}


# The player has it in hand, so its body stays in one piece even in a crowd.
var keeps_body := false


# With many machines about, a dead one leaves two shared splinters in place of its own wreck.
func dies_in_crowd() -> bool:
	return true


# A falling roof keeps its crew node alive until the danger has passed.
# The pieces leave the body immediately in either case.
func shed_shell() -> void:
	_come_open(_death_direction(), _wreck(), 0.0)


func _dent_now() -> void:
	if is_instance_valid(_clips) and _clips.has_method("dent_now"):
		@warning_ignore("unsafe_method_access")
		_clips.dent_now()


func _come_open(dir: Vector3, wreck: Dictionary, late: float) -> void:
	_dent_now()
	var land := _terrain_height_cb if not ringed_out and terrain != null else Callable()
	if is_instance_valid(machine) and not ringed_out:
		_clips = EnemyClips.last_second(self)
	if ringed_out or not (is_instance_valid(_clips) and _clips.die(dir, land, wreck, late)):
		EnemyMotion.scatter(self, kind, dir, land, 0.0, wreck)
	if not ringed_out and is_ordinary_kind(kind):
		EnemyMotion.pop_shift_tag(self, kind, dir, land)


func _exit_tree() -> void:
	# Its parts have left the tree already, so the glow of a hit is not painted on them now. It goes on if they come back.
	var glow := _flash
	_flash = 0.0
	set_proxy_rendered(false)
	_flash = glow
	# The paint of a hit must not outlive the plates it lies on.
	_struck_cream.lift()
	if is_instance_valid(_reaction_bus) and _reaction_bus.line_state_changed.is_connected(_on_reaction_line):
		_reaction_bus.line_state_changed.disconnect(_on_reaction_line)
	if is_instance_valid(_reaction_bus) and _reaction_bus.enemy_struck.is_connected(_on_reaction_hit):
		_reaction_bus.enemy_struck.disconnect(_on_reaction_hit)
	_facts_end(true)
	_clear_telegraph()
	_clear_elite_cue()
	_release_status_rig_to_pool()


func _release_status_rig_to_pool() -> void:
	if is_instance_valid(_status_rig):
		var pool: HordePool = HordePool.for_root(world_root) as HordePool
		if pool != null and _status_parts.size() >= 7 and pool.release_status_rig(_status_rig):
			_status_rig = null
			_status_parts.clear()
			_status_arc_mesh = null
			return
		_status_rig.queue_free()
	_status_rig = null
	_status_parts.clear()
	_status_arc_mesh = null


const LIFE_TAGS: Array[StringName] = [
	&"elite_affix", &"elite_stat", &"elite_shove", &"elite_pack", &"affix_world", &"affix_biome", &"affix_shape_carrier", &"affix_caption_px",
	&"yard_crew", &"pack_seq", &"home_id", &"hazard_struck", &"armour_read", &"panel_reel_at", &"clocked_out_until", &"_juice_number_key", &"pack_lead",
	&"called_by", &"dispatched_by", &"foreman", &"overtime_boosted", &"enemy_name", &"_syn_num_ms",
]


func reset_for_pool() -> void:
	keeps_body = false
	_leave_work()
	for part in _shed_parts:
		if is_instance_valid(part):
			part.visible = true
	_shed_parts.clear()
	_dead = true
	# A new life starts with the same pose as a freshly built hull.
	basis = Basis.IDENTITY
	_clear_rank()
	_knockdown_left = 0.0
	_tip_left = 0.0
	_gone_over = 0.0
	_shunned = Vector3.INF
	stand_back(Vector3.INF, 0.0)
	_lod_shadow_state = -1
	_status_dense = false
	_far_yaw_cached = INF
	visible = false
	set_physics_process(false)
	set_process(false)
	collision_layer = 0
	collision_mask = 0
	if _lod_geo_cached:
		_settle_parts()
		for col in _lod_colliders:
			if is_instance_valid(col):
				col.disabled = true
	else:
		for child in get_children():
			if child is CollisionShape3D:
				(child as CollisionShape3D).disabled = true
	_land_owed_ram()
	remove_from_group("enemy")
	remove_from_group("windup_subject")
	_AttackBudget.forget(self)
	if is_instance_valid(_reaction_bus):
		if _reaction_bus.line_state_changed.is_connected(_on_reaction_line):
			_reaction_bus.line_state_changed.disconnect(_on_reaction_line)
		if _reaction_bus.enemy_struck.is_connected(_on_reaction_hit):
			_reaction_bus.enemy_struck.disconnect(_on_reaction_hit)
	_reaction_bus = null
	_clear_telegraph()
	_release_status_rig_to_pool()
	_clear_elite_cue()
	for meta_key in LIFE_TAGS:
		if has_meta(meta_key):
			remove_meta(meta_key)
	if has_combat_mark:
		has_combat_mark = false
		for mark_name in ["CannonExposure", "ArcMark"]:
			for parent_node in [self, _visual_parent()]:
				if is_instance_valid(parent_node):
					var mark: Node = (parent_node as Node).get_node_or_null(mark_name)
					if is_instance_valid(mark):
						mark.free()
	set_proxy_rendered(false)
	clear_spatial_cell()
	_lod_mode = LodStepMode.NATIVE
	soa_dirty = true
	_hitstop_frozen = false
	_knock = Vector3.ZERO
	_field_vel = Vector3.ZERO
	_field_lift = 0.0
	_field_spin = 0.0
	_field_left = 0.0
	_press = Vector3.ZERO
	_reel_left = 0.0
	_slow_left = 0.0
	velocity = Vector3.ZERO
	_rally_left = 0.0
	_flash = 0.0
	_hit_profile = SOLO_HIT
	_strike_frames = 0
	_strike_held = 0.0
	_last_inst_energy = -1.0
	_soaked_left = 0.0
	iron_exit.stop(self)
	_spec_armour = ""
	_bait_clock = 0.0
	_player_bait_at = -INF
	_player_bait_cause = ""
	_hand_at = -INF
	_react_row = {}
	_react_pose = Quaternion.IDENTITY
	_line_lean = 0.0
	_line_lean_goal = 0.0
	_status_active.clear()
	_status_external.clear()
	_status_droop = 0.0
	_atk.clear()
	knocks = 0
	wall_slams = 0
	_walled_knock = -1
	ringed_out = false
	_ring_from = INF
	last_damage_source = ""
	_impact_look = {}
	_lod_last_step_tick = -1
	_lod_manual_frame = -1
	_lod_pending_dt = 0.0
	_shown_dt = 0.0
	_lod_motion_dt = 0.0
	_lod_steer = Vector3.ZERO
	_soa_owner = null
	_soa_idx = -1
	soa_dirty = true
	_lod_separation = Vector3.ZERO
	_lod_horde_rank = 0
	_lod_horde_active = false
	_whole = false
	if is_instance_valid(_clips):
		_clips.set_physics_process(false)
	_disconnect_dynamic_signals()


const _DYN_SIGNALS: Array[StringName] = [&"hit_player", &"died", &"attack_phase", &"pressure_cue", &"fired", &"released", &"counter_hit"]


func _disconnect_dynamic_signals() -> void:
	for sig_name in _DYN_SIGNALS:
		if not has_signal(sig_name):
			continue
		for conn in get_signal_connection_list(sig_name):
			var cb: Callable = conn["callable"]
			if cb.is_valid():
				disconnect(sig_name, cb)
	for conn in get_signal_connection_list(&"tree_exiting"):
		var cb: Callable = conn["callable"]
		if cb.is_valid() and cb.get_object() != self and cb.get_method() == &"_forget":
			disconnect(&"tree_exiting", cb)


func _clear_telegraph() -> void:
	_flush_soa_clocks()
	_facts_end(false)
	if is_instance_valid(_telegraph):
		_telegraph.queue_free()
	_telegraph = null
	_lod_steer = Vector3.ZERO
	soa_dirty = true


func _commit_ring(threat_type: int, at: Vector3, ring_radius: float, reach := 3.5, tint := Palette.HAZARD) -> Node3D:
	_clear_telegraph()
	_telegraph = Telegraph.ring(world_root, terrain, threat_type, at, grown(ring_radius), reach, tint)
	_telegraph.struck_by = kind
	_facts_begin(_telegraph)
	soa_dirty = true
	return _telegraph


func _commit_lane(threat_type: int, from: Vector3, heading: Vector3, lane_length: float, lane_width: float,
		reach := 3.5, rush_warn := 0.0) -> Node3D:
	_clear_telegraph()
	_telegraph = Telegraph.lane(world_root, terrain, threat_type, from, heading, lane_length, grown(lane_width), reach, rush_warn)
	_telegraph.struck_by = kind
	_facts_begin(_telegraph)
	soa_dirty = true
	return _telegraph


# A launch off a mount throws a body back and breaks whatever it was about to do.
func shoved_off(from: Vector3) -> void:
	var away := global_position - from
	away.y = 0.0
	knock(away.normalized() if away.length() > 0.1 else Vector3.FORWARD, LAUNCH_SHOVE)
	drop_everything()


# Whatever it was about to do ends now, and its warning goes out with it.
func drop_everything() -> void:
	if _dead:
		return
	notice("hit")
	break_attack()
	_clear_elite_warning()
	_AttackBudget.forget(self)


# Something else holds it in place from now on, until let_go.
func hold_still() -> void:
	drop_everything()


func let_go() -> void:
	pass


# A machine's marked blow. No attacker says how much it costs: the stage's row
# does (core/alpha_defs.gd). `dial` names a harder-run setting other than the
# body's own. False when the blow was refused, so nothing that goes with it
# happens either. Bosses without a body call RunState.big_hit instead.
func deal_big_hit(shove: Vector3, dial := "") -> bool:
	var harder := _harder(dial)
	blow_landed = harder > 0.0
	if not blow_landed:
		return false
	big_scale = harder
	hit_player.emit(DamageRule.marked(harder), shove)
	big_scale = 0.0
	return blow_landed


# What a harder run multiplies this body's marked blows by.
func _harder(_dial: String) -> float:
	return 1.0


func break_attack() -> void:
	pass


func in_play() -> bool:
	return _in_play()


# Nothing begins to fight out of the iron it stands in.
func _in_play() -> bool:
	return not iron_exit.waits and _blows_live()


func _blows_live() -> bool:
	return not live.is_valid() or live.call()


func _ball() -> Vector3:
	return target.ball_position()


func _flat_to_ball() -> Vector3:
	var to: Vector3 = _ball() - global_position
	to.y = 0.0
	return to


# Where the mark of an elite's trick is laid. Ask once for each mark: it looks for walls round the ball.
func _trick_laid(row: Dictionary, drawn_m: float) -> Dictionary:
	@warning_ignore("unsafe_method_access")
	return _EliteAffixes.laid(row, global_position, _ball(), drawn_m, target.can_roll if target.has_method("can_roll") else Callable(),
		target.planar_velocity() if target.has_method("planar_velocity") else Vector3.ZERO,
		target.room_past if target.has_method("room_past") else Callable(),
		(func(at: Vector3) -> float: return Telegraph.ground_under(terrain, at)) if terrain != null else Callable())


# Something a pack does at its nest until one of them notices the ball. The
# scene moves the body; nothing here does while it lasts.
func can_work() -> bool:
	return _work == null and not _dead and not is_telegraphing() and _elite_attack.is_empty()


func start_work(scene: CampWork) -> void:
	_work = scene
	_refresh_priority()
	soa_dirty = true
	set_lod_tier(LodTier.NEAR)
	_sync_step_rate()


func at_work() -> bool:
	return is_instance_valid(_work) and _work.working(self)


func is_at_work() -> bool:
	return at_work()


# "seen", "heard", "hit" or "told".
func notice(cause: String) -> void:
	if at_work():
		_work.wake(self, cause)


# Each kind turns to the ball about this fast by itself, so the turn it was
# left with runs out at the same pace and the body never jerks.
const WORK_TURN_RATE := 14.0


func end_work() -> void:
	_work = null
	_turns_back = true
	velocity = Vector3.ZERO
	_refresh_priority()
	_sync_step_rate()


func _leave_work() -> void:
	if is_instance_valid(_work):
		_work.leave(self)
	_work = null
	_turns_back = false
	rotation = Vector3.ZERO


func can_rally() -> bool:
	return not _dead and not winding_up() and _knocked_speed() < RALLY_INTERRUPT_KNOCK


func rally_to(spot: Vector3, seconds: float) -> bool:
	if seconds <= 0.0 or not can_rally():
		return false
	_rally_target = spot
	_rally_left = seconds
	soa_dirty = true
	return true


# Where it stands, or will stand once it has walked where it was sent.
func stands_at() -> Vector3:
	return _rally_target if is_rallying() else global_position


func is_rallying() -> bool:
	return _rally_left > 0.0 and not _dead


func cancel_rally() -> void:
	_rally_left = 0.0
	soa_dirty = true


func _rally_velocity(delta: float, desired: Vector3) -> Vector3:
	if _rally_left <= 0.0:
		return desired
	_rally_left = maxf(0.0, _rally_left - delta)
	if winding_up():
		_rally_left = 0.0
		return desired
	var to_slot := Vector3(_rally_target.x - global_position.x, 0.0, _rally_target.z - global_position.z)
	var dist := to_slot.length()
	if dist <= RALLY_ARRIVE:
		_rally_left = 0.0
		return desired
	var rem := maxf(delta, _rally_left)
	var speed := clampf(dist / rem, maxf(desired.length(), RALLY_MIN_SPEED), RALLY_MAX_SPEED)
	return to_slot / dist * speed


# Jolt assigns the whole change of basis to one physics tick, even
# when the steering decision covers several ticks at a distance.
func _turn_body(yaw: float, half_turn_seconds: float) -> void:
	if _turns_back:
		_turns_back = false
		rotation = Vector3(0.0, rotation.y, 0.0)
	var step := get_physics_process_delta_time()
	rotation.y = rotate_toward(rotation.y, yaw, PI * step / half_turn_seconds)


# Stand no nearer than `reach` to a spot; Vector3.INF for none. A walker goes straight out.
func keep_off(spot: Vector3, reach: float) -> void:
	_shunned = spot
	_shun_reach = reach


func _clear_of(desired: Vector3) -> Vector3:
	var out := (global_position - _shunned) * Vector3(1, 0, 1)
	var far := out.length()
	if far >= _shun_reach + 1.0:
		return desired
	var away := out / far if far > 0.1 else Vector3.BACK
	if far < _shun_reach:
		return away * WALK_OFF
	return desired - away * minf(0.0, desired.dot(away))


# Leave `room` metres round a stall free, Vector3.INF for none. It faces the ball and drives backwards away from it.
func stand_back(stall: Vector3, room: float) -> void:
	_stall = stall
	_stall_room = room
	_backing = _backing and stall.is_finite()


func _backs_off(desired: Vector3, delta: float) -> Vector3:
	var out := (global_position - _stall) * Vector3(1, 0, 1)
	var far := out.length()
	var away := out / far if far > 0.1 else Vector3.BACK
	var want := (desired - away * minf(0.0, desired.dot(away))) * clampf((far - _stall_room) / EDGE_M - 0.25, 0.0, 1.0)
	if far < _stall_room:
		want = _way_back(away) * BACKS_OFF * clampf((_stall_room + 0.5 - far) / SLOWS_M, 0.0, 1.0)
	want = (want + _own_place(away)).limit_length(BACKS_OFF)
	if not _backing:
		_backing = true
		# A lunge that the quiet broke off is not carried on.
		_backs = Vector3(velocity.x, 0.0, velocity.z).limit_length(BACKS_OFF)
	_backs = _backs.move_toward(want, BACKS_OFF_MPS2 * delta)
	return _backs


# How far its hull reaches from its middle.
func quiet_hull() -> float:
	return maxf(body_reach, radius)


# Out of the hulls beside it, never towards the stall or a ball nearby. Nothing once each has its place.
func _own_place(away: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for near: Node3D in _AttackBudget.nearby_units(global_position, APART_LOOK_M, get_tree()):
		if near == self or not near.has_method("quiet_hull") or near.call("is_dead"):
			continue
		var hull: float = near.call("quiet_hull")
		var serial: int = near.call("lod_slot_id")
		var off := (global_position - near.global_position) * Vector3(1, 0, 1)
		var gap := off.length()
		var least := quiet_hull() + hull + APART_M
		if gap >= least:
			continue
		var side := off / gap if gap > 0.1 else away.cross(Vector3.UP) * (1.0 if _unit_serial > serial else -1.0)
		push += side * (least - gap) * BACKS_OFF / APART_M
	var inward := minf(0.0, push.dot(away))
	push -= away * inward
	# Pushed straight towards the stall it goes round, or it would stand in the other one until chance sets it free.
	push -= push.normalized() * inward
	var ball := (global_position - _ball()) * Vector3(1, 0, 1)
	if ball.length() < ROUND_BALL_M:
		push -= ball.normalized() * minf(0.0, push.dot(ball.normalized()))
	return push


# Away from the stall, and the nearer the ball is, the more away from it. Never nearer to the ball: it goes round.
func _way_back(away: Vector3) -> Vector3:
	var off := (global_position - _ball()) * Vector3(1, 0, 1)
	var gap := off.length()
	if gap < 0.1 or gap >= ROUND_BALL_M:
		return away
	off /= gap
	var way := away + off * (1.0 - gap / ROUND_BALL_M) * 2.0
	way -= off * minf(0.0, way.dot(off))
	if way.length() < 0.2:
		way = off.cross(Vector3.UP) * (1.0 if _unit_serial % 2 == 0 else -1.0)
	return way.normalized()


# Asked before an attack begins. True while it stands in another machine and has not waited its most.
func waits_to_part() -> bool:
	if not drawn_near() or _shares_place_with() == null:
		_parting_since = -1
		return false
	if _parting_since < 0:
		_parting_since = Engine.get_physics_frames()
	return Engine.get_physics_frames() - _parting_since < PART_MOST_S * Engine.physics_ticks_per_second


func _shares_place_with() -> Node3D:
	if is_swarm:
		return null
	for other in _AttackBudget.nearby_units(global_position, SAME_PLACE_M, get_tree()):
		if other != self and other.has_method("waits_to_part") and not other.is_dead() and not other.is_swarm and absf(other.global_position.y - global_position.y) < 2.0:
			return other
	return null


# The later of two in one place walks out of it, or the one that can while the other strikes.
func _step_off() -> Vector3:
	var other := _shares_place_with()
	if other == null:
		_parting_since = -1
		return Vector3.ZERO
	if _unit_serial < int(other.lod_slot_id()) and not other.is_telegraphing():
		return Vector3.ZERO
	var off := Vector3(global_position.x - other.global_position.x, 0.0, global_position.z - other.global_position.z)
	return (off.normalized() if off.length() > 0.05 else global_basis.x.slide(Vector3.UP).normalized()) * PART_MPS


func _move(delta: float, desired: Vector3) -> void:
	if _parting_since >= 0 and desired == Vector3.ZERO and not is_telegraphing():
		desired = _step_off()
	if _shunned.is_finite():
		desired = _clear_of(desired)
	if _stall.is_finite():
		desired = _backs_off(desired, delta)
	if lod_tier != LodTier.FAR:
		_lod_steer = desired
		if _lod_horde_active and lod_tier == LodTier.MID and desired == Vector3.ZERO:
			clear_lod_separation()
		# A steering decision can span several ticks. move_and_slide advances one.
		if _lod_motion_dt > 0.0:
			delta = _lod_motion_dt
			_lod_motion_dt = 0.0
	_move_body(delta, desired)


func _move_body(delta: float, desired: Vector3) -> void:
	_tell_fall()
	_land_owed_ram()
	if _sky_line > -INF and _back_on_deck():
		return
	# While it owes the ball its ram it stays on its way: stepping aside, it would dodge a blow that lands.
	if _off_ball and not _keeps_charging() and (not _ram_owed or _ball_is_slow()):
		desired = _way_off_ball() * WALK_OFF
	var pressed := _step_press(delta)
	if lod_tier != LodTier.NEAR and _knock == Vector3.ZERO and _field_left <= 0.0 and _rally_left <= 0.0 and pressed == Vector3.ZERO and _reel_left <= 0.0 and _slow_left <= 0.0:
		_move_distant(delta, _short_of_sky(desired + _lod_separation, delta) if accepts_crowd_steering else Vector3.ZERO)
		return
	if _knocked_speed() >= RALLY_INTERRUPT_KNOCK:
		_rally_left = 0.0
	var horizontal := Vector3(_knock.x, 0.0, _knock.z)
	if _field_left > 0.0:
		_field_left = maxf(0.0, _field_left - delta)
		horizontal = _field_vel
		if _field_lift > 0.0:
			velocity.y = maxf(velocity.y, _field_lift)
		if absf(_field_spin) > 0.01:
			rotate_y(_field_spin * delta)
	elif horizontal.length() < maxf(1.0, pressed.length()):
		# Sent out of a door it walks on however far the ball is, or the next one comes out into it.
		if accepts_crowd_steering or lod_tier == LodTier.NEAR or _rally_left > 0.0:
			horizontal = _forced_stride(_rally_velocity(delta, desired) + _lod_separation, pressed)
		else:
			horizontal = Vector3.ZERO
		horizontal = _short_of_sky(_round_block(horizontal, delta), delta)
	elif _rally_left > 0.0:
		_rally_left = maxf(0.0, _rally_left - delta)
	_reel_left = maxf(0.0, _reel_left - delta)
	_slow_left = maxf(0.0, _slow_left - delta)
	if _knock.y > 0.0:
		velocity.y = _knock.y
		_knock.y = 0.0
	if lod_tier != LodTier.NEAR:
		_move_distant(delta, horizontal)
		_knock = _knock.move_toward(Vector3.ZERO, KNOCK_DECAY * delta)
		return
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	var stationary_on_floor := not _fresh_near and not iron_exit.inside and (_lod_horde_active or _stands_in_crowd()) and horizontal == Vector3.ZERO and _knock.length_squared() < 0.0025 and velocity.y <= 0.0 and is_on_floor()
	if stationary_on_floor:
		_knock = Vector3.ZERO
		return
	if _walk_on_plane(delta):
		return
	velocity.y -= GRAVITY * delta
	var grounded := is_on_floor()
	var falling := -velocity.y
	_sweep()
	if _off_ball and is_on_wall() and get_wall_normal().dot(horizontal) < -0.5 * horizontal.length():
		var face := get_wall_normal().slide(Vector3.UP).normalized()
		# In a corner it keeps both walls in mind and walks out between them.
		_off_ball_wall = (_off_ball_wall + face).normalized() if _off_ball_wall.dot(face) > -0.5 else face
	if _falls and is_on_floor():
		_come_down(falling)
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = 0.0
	_wall_slam()
	_knock = _knock.move_toward(Vector3.ZERO, KNOCK_DECAY * delta)
	if _rings_out(grounded):
		return
	_rescue()


# In a crowd one that stands still asks for its floor only now and then. On a floor that moves it rides with every step.
func _stands_in_crowd() -> bool:
	return crowded and (Engine.get_physics_frames() + _unit_serial) % STAND_LOOK_TICKS != 0 and get_platform_velocity() == Vector3.ZERO


# Only the near tier sweeps a collision shape. Overriding the sweep
# leaves the distant movement eligible for the shared horde step.
func _slide_body() -> void:
	_step_clear_of_iron()


func _step_clear_of_iron() -> void:
	var from := global_position
	# The engine's sweep always takes one step's time.
	velocity *= _strides
	var before := velocity
	move_and_slide()
	velocity /= _strides
	_note_plane()
	# A step that a landing's push alone may take holds no shove, however fast the machine was: nearly every step ends here.
	var least := IronExit.SHOVE_MPS * get_physics_process_delta_time()
	if _fresh_near or iron_exit.inside or from.distance_squared_to(global_position) > least * least:
		_settle_in_iron(from, before)


# After its own step from `from`, with the speed `before` it.
func _settle_in_iron(from: Vector3, before: Vector3) -> void:
	var was_inside := iron_exit.inside
	# A step no longer than its own speed and a landing's push holds no shove.
	if not was_inside and not _fresh_near:
		var most := (before.length() + IronExit.SHOVE_MPS) * get_physics_process_delta_time()
		if from.distance_squared_to(global_position) <= most * most:
			return
	# With no ball there is none to leave room for.
	var ball := _reaction_ball() if is_instance_valid(target) else Vector3.INF
	iron_exit.settle(self, from, before.length(), ball, _fresh_near)
	_fresh_near = false
	# What it began among the outer ranks it ends: a warning that stood still until it is out would strike late.
	if iron_exit.waits and is_telegraphing():
		iron_exit.waits = false
	if iron_exit.inside != was_inside:
		soa_dirty = true


# A machine that no sweep has moved yet has met no floor: it stands upright.
func _footing_normal() -> Vector3:
	var up := get_floor_normal()
	return up if up != Vector3.ZERO else Vector3.UP


# The outer ranks are moved without a sweep, so is_on_floor() still tells what the last sweep found, or nothing at all.
func _on_its_feet() -> bool:
	return is_on_floor() if lod_tier == LodTier.NEAR else is_zero_approx(velocity.y) and not _falls


func on_its_feet() -> bool:
	return _on_its_feet()


# How many steps one pose of its body may last. Only in a crowd more than one, and never in an attack, near the ball or
# in the air: one that falls is a hand deeper with every step.
func pose_ticks() -> int:
	if not crowded or _is_priority or is_telegraphing() or is_in_group(_AttackBudget.ATTACKING) or _knocked_speed() >= 1.0 or not _on_its_feet() or not is_instance_valid(target):
		return 1
	var far := global_position.distance_squared_to(_ball())
	var lasts := POSE_FAR_S if far > POSE_FAR_M * POSE_FAR_M else (POSE_S if far > POSE_M * POSE_M else 0.0)
	return maxi(1, floori(lasts * Engine.physics_ticks_per_second + 0.001))


# The sweep only sees the world, and the solver gives a body that moves itself unlimited force: a ball between it and
# the ground is pressed through the ground. So a body that comes down on the ball lets it pass.
func _sweep() -> void:
	_land_owed_ram()
	var from := global_position.y
	_slide_body()
	if global_position.y < from:
		_come_onto_ball()


# A scene that places this body itself does it here, so that it gives way to the ball there too. From the side a ball at
# ram speed still rams it.
func place_in_scene(at: Transform3D) -> void:
	_land_owed_ram()
	velocity = Vector3.ZERO
	global_transform = at
	if _ball_is_slow() or _over_ball():
		_let_ball_pass()


# Not on the hook, where touching is the landing, and not beside a ball fast enough to ram: that contact is the ram.
func _come_onto_ball() -> void:
	var player = _ball_owner()
	if _off_ball or collision_layer == 0 or _line_lean_goal != 0.0 or player == null or player.exceptions.holding(self):
		return
	var off: Vector3 = global_position - player.ball_position()
	var rams: bool = player.rolls_to_ram()
	if off.y - half_height < -ON_BALL_M or (rams and off.slide(Vector3.UP).length() > radius and not _over_ball()):
		return
	if not player.exceptions.clear_of(self):
		_off_ball = true
		player.exceptions.hold_until_clear(self)
		_ram_owed = rams and not player.touches(self)


# Beaten, its body lies down where it is and later leaves. All others fly apart.
func body_stays() -> bool:
	return OffShift.manner_of(kind) != ""


# Whether it stays solid where a common machine would let the ball pass (fast_solids.gd).
func is_big_body() -> bool:
	return _Roster.is_warden_or_boss(kind)


# It passed through the ball at speed (fast_solids.gd) and has come to stand in it: from here on it walks out of it.
func steps_off_ball() -> void:
	var player = _ball_owner()
	if not _off_ball and player != null:
		_off_ball = true
		player.exceptions.hold_until_clear(self)


func _let_ball_pass() -> void:
	var player = _ball_owner()
	if _off_ball or collision_layer == 0 or player == null or player.exceptions.holding(self) or player.exceptions.clear_of(self):
		return
	_off_ball = true
	player.exceptions.hold_until_clear(self)


# A claw or a tow carries it faster than a solid may meet the ball, so it passes the ball from the first step on.
# Let go, it is solid again as soon as it is clear.
func ride_past_ball(on: bool) -> void:
	_rides_past = on
	var player = _ball_owner()
	if player == null:
		return
	if on:
		_off_ball = true
		player.exceptions.hold(self)
	elif _off_ball:
		player.exceptions.let_go(self)


func ball_is_clear() -> void:
	_off_ball = false
	_off_ball_wall = Vector3.ZERO
	_ram_owed = false


func _ball_is_slow() -> bool:
	var player = _ball_owner()
	return player != null and not player.rolls_to_ram()


# Whether a touch now would press the ball down more than push it aside.
func _over_ball() -> bool:
	var player = _ball_owner()
	if player == null:
		return false
	var off: Vector3 = global_position - player.ball_position()
	return off.y > off.slide(Vector3.UP).length() * OVER_BALL_SLOPE


# Whether it keeps to its own way while the ball passes through it.
func _keeps_charging() -> bool:
	return false


# The ram it owes lands while the two hulls meet. The hold itself ends on the ball's side (exception_hold.gd), for every
# kind alike, whatever way it moves.
func _land_owed_ram() -> void:
	if not _ram_owed or _rides_past:
		return
	var player = _ball_owner()
	var out: Vector3 = player.exceptions.way_out_of(self) if player != null else Vector3.ZERO
	if out != Vector3.ZERO:
		_ram_owed = false
		player.ram_in_passing.call_deferred(self, out)


# Straight away from a resting ball, and out of the way of a rolling one: never on ahead of it. From between the ball and
# a wall it comes out past the ball, which it passes through.
func _way_off_ball() -> Vector3:
	var player = _ball_owner()
	var out: Vector3 = (global_position - player.ball_position()) * Vector3(1, 0, 1)
	var rolls: Vector3 = player.planar_velocity()
	if rolls.length() > 1.0:
		out = out.slide(rolls.normalized())
	if out.length() < 0.1:
		out = Vector3.UP.cross(rolls) if rolls.length() > 1.0 else Vector3.BACK
	if out.dot(_off_ball_wall) < 0.0:
		out = out.normalized().slide(_off_ball_wall) + _off_ball_wall
	return out.normalized()


func _ball_owner() -> Variant:
	var player = target.get("player") if is_instance_valid(target) and "player" in target else target
	return player if is_instance_valid(player) and player.get("exceptions") != null else null


func _move_distant(delta: float, horizontal: Vector3) -> void:
	var pos := global_position
	var next_velocity := Vector3(horizontal.x, velocity.y, horizontal.z)
	pos.x += next_velocity.x * delta
	pos.z += next_velocity.z * delta
	var floor_y: float = _ground_below(pos) + half_height if terrain != null else pos.y
	# Under a bridge's ends the deck's side is far below, yet over the sky line.
	if _sky_line > -INF and floor_y < pos.y - 0.05:
		floor_y = maxf(floor_y, _bridge_under(pos) + half_height)
	if next_velocity.y > 0.0 or pos.y > floor_y + 0.05:
		next_velocity.y -= GRAVITY * delta
		pos.y += next_velocity.y * delta
		if pos.y <= floor_y:
			if _falls:
				_come_down(-next_velocity.y)
			pos.y = floor_y
			next_velocity.y = 0.0
	else:
		_falls = false
		pos.y = floor_y
		next_velocity.y = 0.0
	velocity = next_velocity
	global_position = pos


# An attack that has begun goes where its warning says, wall or no wall.
func _committed() -> bool:
	return is_in_group(_AttackBudget.ATTACKING) or _braced()


# Its way with something solid square in front of it: along that, always to the same side, until it is past.
# While the ball passes through it, it keeps the way that takes it off the ball.
# In a quiet stall's room that side is the one that leads out. At the room's edge only its neighbours push it, and it gives way.
func _round_block(way: Vector3, delta: float) -> Vector3:
	var pace := Vector2(way.x, way.z).length()
	var out := (global_position - _stall) * Vector3(1, 0, 1) if _stall.is_finite() else Vector3.ZERO
	# One that steps off the ball walks the short way out, though a wall stands there.
	if pace < 0.5 or _committed() or _off_ball or out.length() > _stall_room:
		_skirt_left = 0.0
		return way
	_skirt_left -= delta
	if _skirt_left < -SKIRT_S.x:
		_skirt_next = SKIRT_S.x
	if _skirt_left <= 0.0:
		for i in get_slide_collision_count():
			var hit := get_slide_collision(i)
			var wall := Vector3(hit.get_normal().x, 0.0, hit.get_normal().z)
			if hit.get_normal().y < 0.5 and hit.get_collider() is StaticBody3D and -way.dot(wall.normalized()) > pace * SQUARE_ON:
				_skirt = wall.normalized().cross(Vector3.UP if _unit_serial % 2 == 0 else Vector3.DOWN)
				if _skirt.dot(out) < 0.0:
					_skirt = -_skirt
				_skirt_left = _skirt_next
				_skirt_next = minf(_skirt_next * 2.0, SKIRT_S.y)
				break
	return _skirt * pace if _skirt_left > 0.0 else way


# It walks as far as the deck or the bridge goes. An attack under way and a knock still carry it over the rim.
func _short_of_sky(way: Vector3, delta: float) -> Vector3:
	if _sky_line == -INF or (way.x == 0.0 and way.z == 0.0) or is_in_group(_AttackBudget.ATTACKING):
		return way
	var flat := Vector3(way.x, 0.0, way.z)
	var reach := radius + maxf(EDGE_KEEP_M, flat.length() * delta)
	var dir := flat.normalized()
	if _carried_at(dir * reach, reach):
		return way
	# Others beside it or a circle round the ball lead it over the side: then straight at the ball. One that
	# keeps away from the ball stands.
	var straight := _flat_to_ball().normalized()
	return straight * flat.length() if straight.dot(dir) > -0.5 and _carried_at(straight * reach, reach) else Vector3.ZERO


# Whether a deck or a bridge lies there. A bridge may climb as steeply as a machine can walk, 45 degrees.
func _carried_at(off: Vector3, climb: float) -> bool:
	var at := global_position + off
	return (_land_height(at) >= _sky_line and not _is_cliff_side(at, off, climb)) or _bridge_under(at, climb) > -INF


# A deck's side falls to the sky over a metre or two, and the upper part of it lies over the sky line. Whoever steps on it
# slides off the park. A ledge with deck below it is none, nor is one with a bridge.
func _is_cliff_side(at: Vector3, off: Vector3, climb: float) -> bool:
	if _land_height(at) > global_position.y - half_height - climb:
		return false
	var past := off + off.normalized() * CLIFF_SIDE_M
	var there := global_position + past
	return _land_height(there) < _sky_line and _bridge_under(there, climb, LEDGE_DOWN_M) == -INF


func _land_height(at: Vector3) -> float:
	return terrain.height(at.x, at.z)


# The height of something solid close under its feet at that place, or up to `climb` over them, or -INF.
func _bridge_under(at: Vector3, climb := 0.0, down := RING_OUT_DROP * 0.5) -> float:
	if not is_inside_tree():
		return -INF
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * climb, at + Vector3.DOWN * (half_height + down), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return (hit["position"] as Vector3).y if not hit.is_empty() else -INF


# The kinds that are never rung out would live on under the net, where no ball can go. They come back up.
func _back_on_deck() -> bool:
	if ring_outs_here():
		return false
	var at := global_position
	if at.y < _sky_line and _last_deck.is_finite():
		global_position = _last_deck + Vector3.UP * 0.5
		velocity = Vector3.ZERO
		_knock = Vector3.ZERO
		reset_physics_interpolation()
		return true
	if terrain.height(at.x, at.z) >= _sky_line and at.y >= _sky_line:
		_last_deck = at
	return false


static var _knocked_watch: Array = []


func _track_knocked() -> void:
	if not _knocked_watch.has(self):
		_knocked_watch.append(self)


static func knocked_candidates() -> Array:
	var i := _knocked_watch.size() - 1
	while i >= 0:
		var eb = _knocked_watch[i]
		if not is_instance_valid(eb) or eb._dead or (eb._knock.x == 0.0 and eb._knock.z == 0.0):
			_knocked_watch.remove_at(i)
		i -= 1
	return _knocked_watch


func is_knocked() -> bool:
	return _knock.x != 0.0 or _knock.z != 0.0


func _knocked_speed() -> float:
	if _knock.x == 0.0 and _knock.z == 0.0:
		return 0.0
	return Vector2(_knock.x, _knock.z).length()


func _wall_slam() -> void:
	if _dead or iron_exit.inside or _walled_knock == knocks or _knocked_speed() < Contact.WALL_SLAM_SPEED:
		return
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if not BallRules.world_face(hit.get_collider()):
			continue
		var n := hit.get_normal()
		if n.angle_to(Vector3.UP) <= floor_max_angle:
			continue
		n.y = 0.0
		if n.length_squared() < 0.01:
			continue
		n = n.normalized()
		var into := -Vector3(_knock.x, 0.0, _knock.z).dot(n)
		if into < Contact.WALL_SLAM_SPEED:
			continue
		_walled_knock = knocks
		wall_slams += 1
		react("stagger", n)
		if _reaction_bus != null and _reaction_bus.has_signal("enemy_walled"):
			_reaction_bus.enemy_walled.emit(self, hit.get_position(), n, into)
		return


func _rings_out(grounded: bool) -> bool:
	if _dead or not ring_outs_here():
		_ring_from = INF
		return false
	var knocked := _knocked_speed() >= 1.0
	if _ring_from == INF:
		if knocked and grounded:
			_ring_from = global_position.y
		return false
	var floor_line := _ring_from - RING_OUT_DROP
	if not is_on_floor() and global_position.y < floor_line \
			and terrain.height(global_position.x, global_position.z) + half_height < floor_line:
		ring_out()
		return true
	if is_on_floor() and not knocked:
		_ring_from = INF
	return false


func open_ring_out() -> void:
	if _ring_from == INF and is_on_floor():
		_ring_from = global_position.y


func ring_outs_here() -> bool:
	if terrain == null or not terrain.has_method("world") or terrain.world() != RING_OUT_WORLD:
		return false
	return not _ring_out_kept.has(kind) and not _Roster.is_boss_piece(kind)


func ring_out() -> void:
	if _dead:
		return
	ringed_out = true
	last_damage_source = "ring_out"
	if _reaction_bus != null and _reaction_bus.has_signal("enemy_ringed_out"):
		_reaction_bus.enemy_ringed_out.emit(kind, global_position)
	hp = 0.0
	_die()


var _rescue_cell := Vector2i(1 << 20, 1 << 20)
var _rescue_ground := -INF
var _rescue_terrain_id := 0


# In a closed tube the ground is the tube's own wall, not the rock over it.
func _ground_below(point: Vector3) -> float:
	return terrain.ground_below(point) if terrain.has_method("ground_below") else terrain.height(point.x, point.z)


func _rescue() -> void:
	if terrain == null:
		return
	var terrain_id: int = terrain.get_instance_id()
	var cell := Vector2i(floori(global_position.x * 0.5), floori(global_position.z * 0.5))
	if is_on_floor() and terrain_id == _rescue_terrain_id and cell == _rescue_cell \
			and global_position.y >= _rescue_ground - FLOOR_RESCUE * 0.5:
		return
	var ground: float = _ground_below(global_position)
	_rescue_terrain_id = terrain_id
	_rescue_cell = cell
	_rescue_ground = ground
	if global_position.y < ground - FLOOR_RESCUE:
		global_position = terrain.drop_point(global_position.x, global_position.z, half_height + 0.5)
		velocity = Vector3.ZERO


static func _is_archetype_shader_material(mat: Material) -> bool:
	return mat is ShaderMaterial and _EnemyModelKit.uses_sightline((mat as ShaderMaterial).shader)


static func _mesh_uses_archetype_shader(mi: MeshInstance3D) -> bool:
	if _is_archetype_shader_material(mi.material_override):
		return true
	if mi.mesh == null:
		return false
	for s in mi.mesh.get_surface_count():
		var override_mat := mi.get_surface_override_material(s)
		if _is_archetype_shader_material(override_mat):
			return true
		if override_mat == null and _is_archetype_shader_material(mi.mesh.surface_get_material(s)):
			return true
	return false


func _on_part_in(part: Node) -> void:
	var id := part.get_instance_id()
	if not _parts_out.erase(id):
		_parts_in[id] = true


func _on_part_out(part: Node) -> void:
	var id := part.get_instance_id()
	if not _parts_in.erase(id):
		_parts_out[id] = true


# Brings the lists of parts up to date with what came and went.
func _settle_parts() -> void:
	if _shader_sync_dirty:
		sync_shader_instances(true)
		return
	if not _parts_out.is_empty():
		_shader_instances.assign(_shader_instances.filter(_is_whole))
		_masked_hulls.assign(_masked_hulls.filter(_is_whole))
		_lod_geos.assign(_lod_geos.filter(_is_carried))
		_hull_parts.assign(_hull_parts.filter(_is_carried))
		_lod_colliders.assign(_lod_colliders.filter(_is_carried))
		_parts_out.clear()
	if _parts_in.is_empty():
		return
	var fresh := _parts_in.keys()
	_parts_in.clear()
	for id: int in fresh:
		var part := instance_from_id(id) as Node
		if part == null or not is_ancestor_of(part):
			continue
		_take_part(part)
		for below in part.find_children("*", "Node3D", true, false):
			_take_part(below)


func _is_whole(part: Variant) -> bool:
	return is_instance_valid(part)


func _is_carried(part: Variant) -> bool:
	return is_instance_valid(part) and not _parts_out.has(part.get_instance_id())


func _take_part(part: Node) -> void:
	parts_looked_at += 1
	if not part is Node3D:
		return
	_watch_shader_subtree(part)
	if part is MeshInstance3D and _mesh_uses_archetype_shader(part as MeshInstance3D):
		register_shader_instance(part as MeshInstance3D)
	if not _lod_geo_cached:
		return
	if part is GeometryInstance3D and not _lod_geos.has(part):
		_list_drawn(part as GeometryInstance3D)
	elif part is CollisionShape3D and part.get_parent() == self and not _lod_colliders.has(part):
		_lod_colliders.append(part as CollisionShape3D)


func _list_drawn(part: GeometryInstance3D) -> void:
	BodyPixels.mark_part(part)
	_lod_geos.append(part)
	if part is MultiMeshInstance3D or (part is MeshInstance3D and not _shader_instances.has(part)):
		_hull_parts.append(part)


func _watch_shader_subtree(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not node.child_entered_tree.is_connected(_on_part_in):
		node.child_entered_tree.connect(_on_part_in)
		node.child_exiting_tree.connect(_on_part_out)


func sync_shader_instances(force := false) -> void:
	if not force and not _shader_sync_dirty:
		_settle_parts()
		return
	_shader_sync_dirty = false
	if not _parts_in.is_empty() or not _parts_out.is_empty():
		_lod_geo_cached = false
	_parts_in.clear()
	var write := 0
	for i in _shader_instances.size():
		var existing := _shader_instances[i]
		if is_instance_valid(existing):
			if write != i:
				_shader_instances[write] = existing
			write += 1
	_shader_instances.resize(write)
	_masked_hulls.clear()
	for gi in _shader_instances:
		_cache_reaction_mask(gi)
	_watch_shader_subtree(self)
	if reaction_pivot != null and is_instance_valid(reaction_pivot):
		_watch_shader_subtree(reaction_pivot)
	for node in find_children("*", "Node3D", true, false):
		parts_looked_at += 1
		_watch_shader_subtree(node)
		if node is MeshInstance3D and _mesh_uses_archetype_shader(node as MeshInstance3D):
			register_shader_instance(node as MeshInstance3D)


func _cache_reaction_mask(gi: GeometryInstance3D) -> void:
	if gi is MeshInstance3D and gi.mesh != null and gi.mesh.get_surface_count() > 0:
		var mat := gi.get_active_material(0) as ShaderMaterial
		if mat != null and mat.get_shader_parameter("mask_reaction") == true:
			_masked_hulls.append(gi)


func register_shader_instance(gi: GeometryInstance3D) -> void:
	if gi != null and not _shader_instances.has(gi):
		_shader_instances.append(gi)
		_cache_reaction_mask(gi)
		var rest_e = gi.get_instance_shader_parameter(&"inst_emit_energy")
		if rest_e is float and float(rest_e) > 0.0:
			var rest_c = gi.get_instance_shader_parameter(&"inst_emit_color")
			_shader_rest_emit[gi.get_instance_id()] = {
				"color": rest_c if rest_c is Color else Color.BLACK,
				"energy": float(rest_e),
			}
		_last_inst_energy = -1.0


func shader_instances() -> Array[GeometryInstance3D]:
	_settle_parts()
	return _shader_instances.duplicate()


# `spot` is the place struck and how far round it a hit's cream reaches; no reach paints the whole body.
func _push_instance_shader(flash_col: Color, flash_mix: float, emit_col: Color, emit_energy: float, spot := Vector4.ZERO) -> void:
	_settle_parts()
	if _shader_instances.is_empty():
		return
	var fv := Vector4(flash_col.r, flash_col.g, flash_col.b, flash_mix)
	if fv == _last_inst_flash and spot == _last_inst_spot and emit_col == _last_inst_emit and is_equal_approx(emit_energy, _last_inst_energy):
		return
	_last_inst_spot = spot
	_last_inst_flash = fv
	_last_inst_emit = emit_col
	_last_inst_energy = emit_energy
	for gi in _shader_instances:
		if is_instance_valid(gi) and gi.is_inside_tree():
			var part_fv := fv
			var part_energy := emit_energy
			# Keep ears and claws dim beside a hull whose visor carries the warning.
			if emit_energy > 0.0 and not _masked_hulls.is_empty() and gi is MeshInstance3D and not _masked_hulls.has(gi):
				if flash_mix <= 0.0:
					part_energy = 0.0
				else:
					part_fv.w *= 0.65
					part_energy *= 0.22
			gi.set_instance_shader_parameter("inst_flash_albedo", part_fv)
			gi.set_instance_shader_parameter("inst_flash_spot", spot)
			var gid := gi.get_instance_id()
			if emit_energy <= 0.0 and _shader_rest_emit.has(gid):
				var rest: Dictionary = _shader_rest_emit[gid]
				gi.set_instance_shader_parameter("inst_emit_color", rest["color"])
				gi.set_instance_shader_parameter("inst_emit_energy", rest["energy"])
			else:
				gi.set_instance_shader_parameter("inst_emit_color", emit_col)
				gi.set_instance_shader_parameter("inst_emit_energy", part_energy)


func _fade_hit(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta / _hit_profile.x)
	_paint_flash()


func _paint_flash() -> void:
	if is_proxy_rendered():
		_proxy.refresh_color(proxy_slot)
		return
	if _flash <= 0.0:
		_apply_rest_look()
		return
	var light := _hit_light()
	var w := FlashGuard.whiten(light)
	var energy := FlashGuard.spike(0.0, light * 2.0 * _hit_profile.y)
	var emit_c := EventKinds.role_color("neutral")
	var spot := cream_spot()
	var reach_m := hit_cream_reach()
	_push_instance_shader(Color(1.0, 1.0, 0.85), w, emit_c, energy, Vector4(spot.x, spot.y, spot.z, reach_m))
	if _too_big_to_repaint():
		_struck_cream.paint(self, spot, reach_m, Color(1.0, 1.0, 0.85), w, emit_c, energy)
	elif _material != null:
		_material.albedo_color = _base_color.lerp(Color(1.0, 1.0, 0.85), w)
		_material.emission_enabled = true
		_material.emission = emit_c
		_material.emission_energy_multiplier = energy


# The middle of a hit's cream, in the world.
func cream_spot() -> Vector3:
	return to_global(_flash_spot) if is_inside_tree() else _flash_spot


func hit_cream_reach() -> float:
	return clampf(radius * 1.3, HIT_CREAM_M, HIT_CREAM_MOST_M) if _too_big_to_repaint() else HIT_CREAM_M


# A body wider than the cream's reach takes it on the struck part only, and its own paint, which need
# not be its plain base colour, is never written: not by the hit and not on the way back to rest.
func _too_big_to_repaint() -> bool:
	return radius > HIT_CREAM_M


func _update_flash(delta: float) -> void:
	if _flash > 0.0 and not _lod_manual_tick:
		_fade_hit(delta)
	_settle_parts()
	if _material == null and _shader_instances.is_empty():
		return
	if _strike_held > 0.0:
		_strike_held = 0.0 if _is_open() else maxf(0.0, _strike_held - delta)
		if _strike_frames <= 0:
			_strike_frames = 0
			if _flash <= 0.0:
				if _strike_held > 0.0:
					_show_held()
				else:
					_apply_rest_look()
			return
	if _strike_frames > 0:
		_strike_frames -= 1
		_strike_tint = STRIKE_TINT
		_strike_glow = STRIKE_GLOW
		if _flash <= 0.0:
			_show_strike()
		if _strike_frames == 0:
			_strike_frames = STRIKE_DONE
	elif _strike_frames == STRIKE_DONE:
		_strike_frames = 0
		if _flash <= 0.0:
			_apply_rest_look()


# Its blow cost the ball something: a trace of the strike's red stays and fades, so the eye finds who it was.
# Not on a machine that lies open: there its posture speaks.
func hold_strike_light(seconds: float) -> void:
	if _is_open():
		return
	_strike_held = seconds
	_strike_held_for = maxf(seconds, 0.001)
	if _flash <= 0.0 and _strike_frames <= 0 and not is_proxy_rendered():
		_show_held()


func _show_held() -> void:
	_strike_tint = HELD_TINT * _strike_held / _strike_held_for
	_strike_glow = 0.0
	_show_strike()


# Whether it lies open for the ball just now. Most machines never do.
func _is_open() -> bool:
	return false


# One tick of its light alone, for whoever steps it by hand.
func show_light(delta: float) -> void:
	_update_flash(delta)


# How much of the strike's red lies on it now.
func strike_tint() -> float:
	return _strike_tint if strike_flashing() else 0.0


func _show_strike(mat: StandardMaterial3D = null, base := Color.WHITE) -> void:
	# A machine's blow is told by its pose and its lamp.
	if machine != null:
		return
	var mix_amt := FlashGuard.info(_strike_tint)
	var energy := FlashGuard.spike(0.0, _strike_glow)
	if mat == null:
		_push_instance_shader(Palette.HAZARD, mix_amt, Palette.HAZARD, energy)
		mat = _material
		base = _base_color
		if mat != null and _too_big_to_repaint():
			_keep_own_paint()
			base = _own_paint["albedo_color"]
	if mat == null:
		return
	mat.albedo_color = base.lerp(Palette.HAZARD, mix_amt)
	mat.emission_enabled = true
	mat.emission = Palette.HAZARD
	mat.emission_energy_multiplier = energy


func flash_amount() -> float:
	return _flash


# The flash a whole body may be washed with: none on one that takes its cream on the struck part only.
func whole_flash_amount() -> float:
	return 0.0 if _too_big_to_repaint() else _flash


func strike_flashing() -> bool:
	return _flash <= 0.0 and (_strike_held > 0.0 or _strike_frames == STRIKE_DONE or (_strike_frames > 0 and _strike_frames < STRIKE_FRAMES))


# For a picture that stands still: drawn as itself and not in a crowd's batch, without the flash of a blow.
func stand_clear() -> void:
	set_proxy_rendered(false)
	_settle_look()


func _settle_look() -> void:
	_flash = 0.0
	_strike_held = 0.0
	_strike_frames = STRIKE_DONE
	_update_flash(0.0)


# A strike's red does write a big body's paint, so what it wore before is kept and given back.
func _keep_own_paint() -> void:
	if not _own_paint.is_empty():
		return
	for part in OWN_PAINT:
		_own_paint[part] = _material.get(part)


func _give_back_own_paint() -> void:
	if _material != null:
		for part in _own_paint:
			_material.set(part, _own_paint[part])
	_own_paint.clear()


func _apply_rest_look() -> void:
	_push_instance_shader(Color(1.0, 1.0, 0.85), 0.0, Color.BLACK, 0.0)
	_struck_cream.lift()
	_give_back_own_paint()
	if _material == null or _too_big_to_repaint():
		return
	_material.albedo_color = _base_color
	_material.emission_enabled = false


func _add_capsule(capsule_radius: float, capsule_height: float, color: Color) -> MeshInstance3D:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = capsule_radius
	capsule.height = capsule_height
	shape.shape = capsule
	add_child(shape)
	_base_color = color
	_material = Palette.solid(color)
	Palette.machine_grain(_material)
	# Lit as well: the small parts of a plain crew glow, and most kinds throw that crew away at once.
	PaintKeep.hold_lit_and_unlit(_material)
	var mesh := MeshInstance3D.new()
	var capsule_mesh := CapsuleMesh.new()
	capsule_mesh.radius = capsule_radius
	capsule_mesh.height = capsule_height
	mesh.mesh = capsule_mesh
	mesh.material_override = _material
	_visual_parent().add_child(mesh)
	return mesh


func _accent(mesh: Mesh, color: Color, energy: float, at: Vector3, parent: Node3D = self) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = Palette.solid(color, energy)
	instance.position = at
	(_visual_parent() if parent == self else parent).add_child(instance)
	return instance


func make_plate_material(rim_mask: Texture2D = null) -> StandardMaterial3D:
	return _plate_material(rim_mask)


func _plate_material(rim_mask: Texture2D = null) -> StandardMaterial3D:
	if rim_mask == null and not _plates_are_round():
		rim_mask = rim_frame_mask()
	var mat := Palette.solid(PLATE_CLOSED, 0.0, false)
	mat.metallic = 0.6
	mat.roughness = 0.4
	mat.emission_texture = rim_mask if rim_mask != null else mask_texture([Color.BLACK], 1)
	mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_paint_plate(mat, "")
	_tint_materials.append(mat)
	if _plate_shaders.is_empty():
		for lit in [false, true]:
			var held: StandardMaterial3D = mat.duplicate()
			held.emission_enabled = lit
			held.get_rid()
			_plate_shaders.append(held)
	return mat


func _plates_are_round() -> bool:
	var script := get_script() as Script
	return script != null and script.resource_path.get_file() == "mind_hand.gd"


static func _paint_plate(mat: StandardMaterial3D, state: String) -> void:
	mat.albedo_color = PLATE_CLOSED
	mat.emission_enabled = state == "amber" or state == "slate"
	if state == "amber":
		mat.emission = EventKinds.state_color("will_break")
		mat.emission_energy_multiplier = FlashGuard.emit(PLATE_GLOW_LIVE)
	elif state == "slate":
		mat.emission = EventKinds.state_color("glancing")
		mat.emission_energy_multiplier = FlashGuard.emit(PLATE_GLOW_SLATE)
	else:
		mat.emission = PLATE_CLOSED
		mat.emission_energy_multiplier = 0.0


static func _pulses() -> bool:
	return String(EventKinds.state_row("will_break").get("motion", "none")) == "pulse"


func _pulse_rim(delta: float) -> void:
	_rim_clock += delta
	var swing := 1.0 + PULSE_DEPTH * sin(TAU * PULSE_HZ * _rim_clock)
	for mat in _tint_materials:
		(mat as StandardMaterial3D).emission_energy_multiplier = FlashGuard.spike(PLATE_GLOW_LIVE, PLATE_GLOW_LIVE * swing)


func flare_glance() -> void:
	if tint_state == "slate" and not _tint_materials.is_empty() and _glance_left <= 0.0:
		_glance_left = GLANCE_SECONDS


func _beat_glance(delta: float) -> void:
	_glance_left = maxf(0.0, _glance_left - delta)
	var beat := absf(sin(PI * GLANCE_BEATS * (1.0 - _glance_left / GLANCE_SECONDS)))
	var energy := FlashGuard.spike(PLATE_GLOW_SLATE, PLATE_GLOW_SLATE * lerpf(1.0, GLANCE_PEAK, beat))
	for mat in _tint_materials:
		(mat as StandardMaterial3D).emission_energy_multiplier = energy


static func mask_texture(texels: Array, width: int, height := 1) -> ImageTexture:
	var img := Image.create_empty(width, height, false, Image.FORMAT_RGB8)
	for i in texels.size():
		img.set_pixel(i % width, i / width, texels[i])
	return ImageTexture.create_from_image(img)


static var _frame_mask: ImageTexture
static func rim_frame_mask() -> ImageTexture:
	if _frame_mask == null:
		var w := RIM_CELL * 3
		var h := RIM_CELL * 2
		var texels := []
		for y in h:
			for x in w:
				var cx := x % RIM_CELL
				var cy := y % RIM_CELL
				var edge := cx < RIM_EDGE or cx >= RIM_CELL - RIM_EDGE or cy < RIM_EDGE or cy >= RIM_CELL - RIM_EDGE
				texels.append(Color.WHITE if edge else Color.BLACK)
		_frame_mask = mask_texture(texels, w, h)
	return _frame_mask


static func crack_view() -> MeshInstance3D:
	var bolt := MeshInstance3D.new()
	bolt.mesh = _crack_fracture_mesh()
	bolt.material_override = Palette.unshaded(EventKinds.state_color("will_break"))
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return bolt


func add_crack(parent: Node3D, at: Vector3, size := 0.9) -> Node3D:
	return _add_crack(parent, at, size)


func remove_cracks(cracks: Array) -> void:
	for crack in cracks:
		_cracks.erase(crack)


func _add_crack(parent: Node3D, at: Vector3, size := 0.9) -> Node3D:
	var glyph := Node3D.new()
	glyph.position = at
	if _crack_mat == null:
		_crack_mat = Palette.unshaded(EventKinds.state_color("will_break"))
	var mat := _crack_mat
	var bolt := MeshInstance3D.new()
	bolt.name = "FractureChevron"
	bolt.mesh = _crack_fracture_mesh()
	bolt.scale = Vector3.ONE * size
	bolt.material_override = mat
	bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bolt.set_meta("no_shadow", true)
	glyph.add_child(bolt)
	glyph.visible = tint_state == "amber"
	parent.add_child(glyph)
	_cracks.append(glyph)
	return glyph


# The same crack on a leaf of armour that a bone swings: `at` from the bone at rest, `out` the way the leaf looks.
func _crack_leaf(rig: Skeleton3D, bone: String, at: Vector3, out: Vector3, size: float) -> void:
	var leaf := BoneAttachment3D.new()
	leaf.name = "Cracked" + bone
	rig.add_child(leaf)
	leaf.bone_name = bone
	var crack := _add_crack(leaf, at, size)
	crack.basis = Basis.looking_at(-out)
	_EnemyModelKit.dress_plate((crack.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D)


func is_tracking_movement(index: RefCounted) -> bool:
	return _movement_index == index


func set_spatial_cell(cx: int, cz: int) -> void:
	_spatial_cx = cx
	_spatial_cz = cz


func clear_spatial_cell() -> void:
	_spatial_cx = SPATIAL_UNSET
	_spatial_cz = SPATIAL_UNSET


func track_movement(index: RefCounted) -> void:
	_movement_index = index
	if index != null:
		_spatial_inv_cell = 1.0 / float(index.cell_size)
		if index.has_method("sync_tracked_cell"):
			index.sync_tracked_cell(self)
		else:
			clear_spatial_cell()
	else:
		clear_spatial_cell()
	set_notify_local_transform(index != null or is_instance_valid(_proxy) or _lod_mode == LodStepMode.BATCHED)


func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED:
		if soa_syncing:
			return
		if _lod_mode == LodStepMode.BATCHED:
			soa_dirty = true
		if is_inside_tree():
			if _movement_index != null and _spatial_cx != SPATIAL_UNSET:
				var gp := position if _flat_parent else global_position
				if floori(gp.x * _spatial_inv_cell) != _spatial_cx or floori(gp.z * _spatial_inv_cell) != _spatial_cz:
					_movement_index.relocate(self)
			if is_instance_valid(_proxy):
				if proxy_slot >= 0 and (_steers_far_mesh != null or not _has_proxy_transform_method):
					var base_xf := transform if _flat_parent else global_transform
					var xf := (base_xf * _steers_far_mesh.transform) if (_steers_far_mesh != null and is_instance_valid(_steers_far_mesh)) else base_xf
					_proxy.follow_slot(proxy_slot, xf)
				else:
					_proxy.follow(self)
	elif what == NOTIFICATION_CHILD_ORDER_CHANGED:
		# In the tree every part says itself when it comes or goes.
		if not is_inside_tree():
			_shader_sync_dirty = true
			_lod_geo_cached = false
	elif what == NOTIFICATION_ENTER_TREE or what == NOTIFICATION_PARENTED:
		var p := get_parent()
		_flat_parent = p != null and (not (p is Node3D) or ((p as Node3D).is_inside_tree() and (p as Node3D).global_transform == Transform3D.IDENTITY))
		soa_dirty = true
	elif what == NOTIFICATION_EXIT_TREE:
		_flat_parent = false
		soa_dirty = true
	elif what == NOTIFICATION_READY:
		_dress_bake.call_deferred()
	elif what == NOTIFICATION_PHYSICS_PROCESS:
		var frame := Engine.get_physics_frames()
		if _dead or _hitstop_frozen or _lod_manual_frame == frame:
			return
		_lod_last_step_tick = frame
		var dt := get_physics_process_delta_time()
		_advance_lod_clocks(dt)
		_lod_base_step(dt)


func _advance_lod_clocks(dt: float) -> void:
	_bait_clock += dt
	if _knockdown_left > 0.0:
		_knockdown_left = maxf(0.0, _knockdown_left - dt)
	if _soaked_left > 0.0:
		_soaked_left = maxf(0.0, _soaked_left - dt)


func _lod_base_step(dt: float, shown := 0.0) -> void:
	if not _elite_attack.is_empty() and _in_play() and is_instance_valid(target):
		_step_elite_attack(dt)
	if not _clips_tried:
		_clips_tried = true
		_clips = EnemyClips.seat(self)
		if is_instance_valid(_clips):
			_sync_step_rate()
	if _work != null:
		if is_instance_valid(_work):
			return
		end_work()
	if _turns_back and not _dead:
		rotation.y = lerp_angle(rotation.y, 0.0, 1.0 - exp(-WORK_TURN_RATE * dt))
		if absf(rotation.y) < 0.01:
			_turns_back = false
			rotation = Vector3.ZERO
	if lod_tier == LodTier.FAR:
		return
	_step_arrival()
	if lod_tier == LodTier.MID and not _whole:
		if is_telegraphing() or kind == "lobber":
			_facts_poll()
		return
	if _lod_horde_active and _lod_mode == LodStepMode.NATIVE and lod_tier == LodTier.NEAR and not _is_priority and _react_row.is_empty() and _line_lean == 0.0 and _gone_over == 0.0 and not is_telegraphing() and not _needs_active_physics():
		var stride := 6 if _lod_horde_rank >= 6 else 3
		var slot := (Engine.get_physics_frames() + _unit_serial) % stride
		if slot == 0:
			var step_dt := dt * float(stride)
			_update_status_visuals(step_dt)
			_update_reaction(step_dt)
			step_affix_rig(step_dt)
			_facts_poll()
	else:
		_update_status_visuals(dt)
		_update_reaction(maxf(0.0, dt - shown))
		step_affix_rig(dt)
		_facts_poll()
	if tint_state == "amber" and _pulses():
		_pulse_rim(dt)
	elif _glance_left > 0.0:
		_beat_glance(dt)


func step_affix_rig(dt: float) -> void:
	if _elite_cue != null:
		if machine != null and is_instance_valid(machine) and machine.has_method("chassis_tilt_transform"):
			var bone := _EliteAffixes.mount_bone_for(kind)
			var seat_y := float(_elite_cue.get_meta("mount_y", half_height / body_size))
			var xform: Transform3D = machine.bone_mount_transform(bone, seat_y, half_height / body_size) if not bone.is_empty() and machine.has_method("bone_mount_transform") else machine.chassis_tilt_transform()
			_EliteAffixes.sync_rig_to_machine(_elite_cue, xform, half_height / body_size)
		_EliteAffixes.step_affix_rig(_elite_cue, dt, _affix_progress(), EnemyMotion.motion_scale <= 0.0, FlashGuard.on, _reaction_ball())


func _affix_progress() -> float:
	return _elite_warn.progress if is_instance_valid(_elite_warn) else 0.0


func elite_warning() -> bool:
	return is_instance_valid(_elite_warn)


func elite_mark() -> Node3D:
	return _elite_warn if elite_warning() else null


func _clear_elite_warning() -> void:
	if is_instance_valid(_elite_warn):
		_elite_warn.queue_free()
	_elite_warn = null


func _step_elite_attack(dt: float) -> void:
	var row := _elite_attack
	if is_instance_valid(_elite_warn):
		_elite_warn.step(dt)
		if _elite_warn.progress >= 1.0:
			affix_attacks += 1
			_elite_rest = 4.0
			var caught: bool = _elite_warn.contains(_ball())
			_clear_elite_warning()
			if caught:
				hit_player.emit(row.damage, _flat_to_ball().normalized() * float(get_meta("elite_shove", 7.0)) + Vector3.UP * 2.0)
		return
	_elite_rest -= dt
	var heading := _flat_to_ball()
	if _elite_rest > 0.0 or heading.length() > _EliteAffixes.range_of(row) or not _AttackBudget.ask_elite(self, float(row.warn_seconds)):
		return
	heading = heading.normalized() if heading.length_squared() > 0.01 else -global_basis.z
	var at := global_position
	if row.telegraph == Threat.Type.LANE:
		if row.behaviour == "arc_fence":
			var fence := _trick_laid(row, float(row.width) * 0.5)
			heading = fence.along
			at = fence.at
		_elite_warn = Telegraph.lane(world_root, terrain, row.telegraph, at, heading, row.length, row.width, row.reach)
	else:
		at = at - heading * float(row.offset) if row.has("offset") else _trick_laid(row, row.radius).at
		_elite_warn = Telegraph.ring(world_root, terrain, row.telegraph, at, row.radius, row.reach)
	_elite_warn.mechanic_tag = row.mechanic_tag
	_elite_warn.warn_seconds = row.warn_seconds


func _dress_bake() -> void:
	if is_inside_tree() and not _dressed:
		_dressed = true
		sync_shader_instances(true)
		var owned := owned_materials()
		for paint in owned:
			BodyPixels.mark(paint)
			PaintKeep.hold(paint)
		BakeLook.dress(self, owned)
		for paint in owned:
			PaintKeep.hold_lit_and_unlit(paint)
		var role := "warden" if kind in ["warden", "miniboss"] else "enemy"
		var use_single_pass := bool(_EnemyModelKit.single_pass_outline_enabled)
		if role == "warden" or not use_single_pass:
			InkOutline.apply(self, role, owned)
		_cache_lod_nodes()
		# What it hangs up later, such as a net, doesn't count.
		_few_parts = _casting_parts() <= FEW_PARTS
		apply_shadow_lod(_casts_shadow() and lod_tier == LodTier.NEAR)
		apply_outline_lod(lod_tier == LodTier.NEAR)


func _refresh_priority() -> void:
	# Vaults and site rogues use their fitted distance models. Only
	# active boss rigs and elite emblems need full-time animation.
	_is_priority = hangs or stands_out or _work != null or kind in ["warden", "miniboss"] \
		or leads_pack or kind in _Roster.PACK_LEADERS or _spec_armour == _EliteAffixes.PLATED \
		or not String(spec.get("affix", "")).is_empty() or _elite_cue != null
	# The roster says anew how far off it is. Until then it takes every step, or nobody would step it.
	if _afar:
		_leave_afar()


# The crowd's roster says how far off it is. One that hangs, works in a scene, guards a part or is a boss takes every step.
func set_afar(far_off: bool) -> void:
	far_off = far_off and _is_priority and lod_tier == LodTier.NEAR and _may_stand_afar()
	if far_off == _afar:
		return
	if not far_off:
		_leave_afar()
		return
	_afar = true
	_glides = 0
	soa_dirty = true
	# Its own step in this tick may still be to come. The roster takes over with the next.
	_afar_from = Engine.get_physics_frames()
	_lod_last_step_tick = -1


# It has missed no step: one that has not moved in this tick does so now, before its drawing looks where it is.
func _leave_afar() -> void:
	_afar = false
	_glides = 0
	soa_dirty = true
	_wake_in_step()


func _wake_in_step() -> void:
	var slept := not is_physics_processing()
	_sync_step_rate()
	if slept and is_physics_processing() and Engine.is_in_physics_frame():
		var frame := Engine.get_physics_frames()
		_finish_lod_wake(frame)
		_lod_manual_frame = frame


func is_afar() -> bool:
	return _afar


func _may_stand_afar() -> bool:
	return not hangs and not stands_out and _work == null and kind not in ["warden", "miniboss"]


func is_horde_throttled_clip() -> bool:
	return _lod_horde_active and not _is_priority


# Always drawn in full, never as one of the distant crowd.
func is_shadow_caster_kind() -> bool:
	return _is_priority


# A machine is one mesh, so its shadow costs one draw. A body of twenty parts has to earn it. Without a shadow on the
# ground nobody sees how high a body hovers.
func _casts_shadow() -> bool:
	return _is_priority or machine != null or _few_parts


func _casting_parts() -> int:
	return _hull_parts.filter(func(part: GeometryInstance3D) -> bool:
		var view := part as MeshInstance3D
		return not part.get_meta("no_shadow", false) and (view == null or (view.mesh != null and not view.mesh is ImmediateMesh))).size()


func is_telegraphing() -> bool:
	return is_instance_valid(_telegraph) or not _atk.is_empty()


# It warns of something now, whatever its body shows of it.
func gives_warning() -> bool:
	return is_telegraphing()


func cache_lod_nodes() -> void:
	_cache_lod_nodes()


func _cache_lod_nodes() -> void:
	if _lod_geo_cached:
		_settle_parts()
		return
	sync_shader_instances(true)
	_parts_out.clear()
	_lod_geo_cached = true
	_lod_geos.clear()
	_hull_parts.clear()
	_lod_colliders.clear()
	for node in find_children("*", "GeometryInstance3D", true, false):
		_list_drawn(node as GeometryInstance3D)
	for child in get_children():
		if child is CollisionShape3D:
			_lod_colliders.append(child as CollisionShape3D)


func hull_reach() -> float:
	return maxf(radius, half_height) + 5.0


# Where a shot on its way to `point` meets what one sees of this machine: the box round its parts, which stands
# further out than the body the shot is tested against.
func armour_at(point: Vector3, dir: Vector3) -> Vector3:
	if not _shown_box.has_volume():
		_shown_box = _measure_shown()
	var met = _shown_box.intersects_segment(to_local(point - dir * ARMOUR_REACH), to_local(point + dir * 0.1))
	return to_global(met) if met != null else point - dir * radius


func _measure_shown() -> AABB:
	_cache_lod_nodes()
	var out := AABB(Vector3(-radius, -half_height, -radius), Vector3(radius, half_height, radius) * 2.0)
	var most := out.grow(ARMOUR_REACH * 0.5)
	for part in _lod_geos:
		var view := part as MeshInstance3D
		if is_instance_valid(view) and view.mesh != null and view.is_visible_in_tree() and not view.top_level:
			var box := (global_transform.affine_inverse() * view.global_transform) * view.get_aabb()
			if most.encloses(box):
				out = out.merge(box)
	return out


# A large part it has laid down away from its body, such as a ramp plate. Null while it carries everything.
func part_apart() -> Node3D:
	return null


func hull_parts() -> Array[GeometryInstance3D]:
	_cache_lod_nodes()
	return _hull_parts


# All that makes up its body: the hull and what opens for the ball by itself.
func whole_body() -> Array[GeometryInstance3D]:
	_cache_lod_nodes()
	return _hull_parts + _shader_instances


# Everything of it that is drawn, with the parts that open for the ball by themselves.
func drawn_parts() -> Array[GeometryInstance3D]:
	_cache_lod_nodes()
	return _lod_geos


func apply_shadow_lod(cast_shadows: bool) -> void:
	var want := 1 if cast_shadows else 0
	if _lod_shadow_state == want:
		return
	_lod_shadow_state = want
	_cache_lod_nodes()
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for gi in _lod_geos:
		if is_instance_valid(gi):
			if not MachineShadow.turn(gi, cast_shadows):
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if (cast_shadows and gi.get_meta("no_shadow", false)) else mode


func apply_outline_lod(near_outline: bool) -> void:
	if kind in ["warden", "miniboss"]:
		return
	if _EnemyModelKit.single_pass_outline_enabled:
		return
	_cache_lod_nodes()
	if _material != null and _material.next_pass != null and _material.next_pass.has_meta("ink_role"):
		if not near_outline:
			_material.next_pass = null
		elif _ink_70m == null:
			_ink_70m = InkOutline.ink("enemy").duplicate() as ShaderMaterial
			_ink_70m.set_shader_parameter("fade_from", 48.0)
			_ink_70m.set_shader_parameter("fade_to", OUTLINE_CULL_DIST_M)
			_ink_70m.set_meta("ink_role", "enemy")
		if near_outline and _material.next_pass != _ink_70m:
			_material.next_pass = _ink_70m


func is_whole() -> bool:
	return _whole


# Close enough to be seen in full, also if it takes the crowd's steps: its limbs, its shadow and its attacks are all there.
func drawn_near() -> bool:
	return lod_tier == LodTier.NEAR or _whole


func stay_whole(on: bool) -> void:
	if _whole == on:
		return
	_whole = on
	if on and lod_tier != LodTier.NEAR:
		set_proxy_rendered(false)
	if lod_tier == LodTier.MID:
		_apply_near_looks()
		_animate_clips(on)


# What the middle rank leaves out and nobody near the ball may lack: a wall, a tube, a throw, a fall, an attack,
# its own way in.
func needs_whole_step() -> bool:
	return is_telegraphing() or is_in_group(_AttackBudget.ATTACKING) or _needs_active_physics() or is_big_body() or (not _arrival_ready and _arrival_was_visible) or hangs or _falls or _knocked_speed() >= 1.0 or _in_tube() or _off_the_ground() or _wall_ahead()


func _in_tube() -> bool:
	return _in_tube_cb.is_valid() and _in_tube_cb.call(global_position)


# The crowd's step knows only the ground's height. On a deck, a roof or under the ground a machine finds its own floor.
func _off_the_ground() -> bool:
	return _built_floors and terrain != null and absf(global_position.y - half_height - _ground_below(global_position)) > BUILT_M


# On a bank it still stands on the ground, and the ground would take it down through the deck that begins there.
func _floor_ahead(way: Vector3) -> bool:
	if not _built_floors or terrain == null:
		return false
	for ahead: float in [0.0, FLOOR_AHEAD_M]:
		var at := global_position + way * ahead
		var ground := _ground_below(at)
		var from := maxf(at.y, ground) + half_height + FLOOR_LOOK_M
		if from <= ground + FLOOR_OVER_M:
			continue
		var down := PhysicsRayQueryParameters3D.create(Vector3(at.x, from, at.z), Vector3(at.x, ground + FLOOR_OVER_M, at.z), 1)
		if not get_world_3d().direct_space_state.intersect_ray(down).is_empty():
			return true
	return false


func _wall_ahead() -> bool:
	var at := global_position
	# One a wall holds goes nowhere, but it knows where it wants to go. In the middle rank only the table knows that.
	var way := _lod_steer if lod_tier == LodTier.NEAR else at - _asked_at
	var from := _asked_at
	_asked_at = at
	way.y = 0.0
	# It was asked at `from` as well, and no step since then has looked for walls.
	if _whole and lod_tier == LodTier.MID and from.distance_to(at) < UNASKED_M and _wall_between(from, at):
		global_position = from
		_asked_at = from
		soa_dirty = true
		return true
	# Along a wall there is none ahead, but the next step may turn to the ball.
	if target != null and _wall_between(at, at + _flat_to_ball().normalized() * _sees_walls_m()):
		return true
	if way.length_squared() < 0.0001:
		return _floor_ahead(Vector3.ZERO)
	return _floor_ahead(way.normalized()) or not _met(at, at + way.normalized() * _sees_walls_m()).is_empty()


# The height of a built floor under one that hovers, or -INF over bare ground. The crowd's step knows only the ground.
func _over_deck(at: Vector3) -> float:
	if terrain == null:
		return -INF
	var low := _ground_below(at) + FLOOR_OVER_M
	var down := PhysicsRayQueryParameters3D.create(Vector3(at.x, maxf(at.y, low) + FLOOR_LOOK_M, at.z), Vector3(at.x, low, at.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(down)
	# What it finds over the drone is a ceiling.
	return hit["position"].y if not hit.is_empty() and hit["position"].y <= at.y else -INF


func _sees_walls_m() -> float:
	return radius + (WALL_KEPT_M if lod_tier == LodTier.NEAR else WALL_SEEN_M)


# A slope it can walk up is none.
func _wall_between(from: Vector3, to: Vector3) -> bool:
	var hit := _met(from, to)
	var up: Vector3 = hit.get("normal", Vector3.UP)
	return up.y < WALL_UP


func _met(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _apply_near_looks() -> void:
	var near := drawn_near()
	apply_shadow_lod(near and _casts_shadow() and (not _lod_horde_active or _lod_horde_rank < 2))
	apply_outline_lod(near and (not _lod_horde_active or _lod_horde_rank < 3))


func set_lod_tier(next_tier: int) -> void:
	if next_tier == lod_tier:
		return
	_flush_soa_clocks()
	soa_dirty = true
	_far_yaw_cached = INF
	_shoulder_tick = -1
	_parting_since = -1
	if lod_tier == LodTier.FAR:
		# Reacquire a heading as soon as the distant proxy returns.
		_lod_last_step_tick = -1
	lod_tier = next_tier
	iron_exit.stop(self)
	_fresh_near = next_tier == LodTier.NEAR
	if next_tier == LodTier.FAR:
		_lod_last_step_tick = Engine.get_physics_frames()
		_lod_steer = Vector3.ZERO
	_cache_lod_nodes()
	var near := lod_tier == LodTier.NEAR
	var far := lod_tier == LodTier.FAR
	set_proxy_rendered(not (near or _whole or _is_priority or is_telegraphing()))
	if far and is_instance_valid(_status_rig):
		_status_rig.visible = false
	collision_layer = 0
	collision_mask = 0
	if not far:
		set_collision_layer_value(3, true)
	if near:
		set_collision_mask_value(1, true)
	for col in _lod_colliders:
		if is_instance_valid(col):
			col.disabled = far
	_apply_near_looks()
	_sync_step_rate()


func set_hitstop_frozen(frozen: bool, restore_physics := true) -> void:
	_flush_soa_clocks()
	_hitstop_frozen = frozen
	soa_dirty = true
	if frozen or _dead:
		set_physics_process(false)
	elif restore_physics or _lod_mode != LodStepMode.NATIVE:
		var frame := Engine.get_physics_frames()
		if _lod_last_step_tick != frame:
			_lod_last_step_tick = frame if lod_tier == LodTier.FAR else -1
		_sync_step_rate(true)


func is_hitstop_frozen() -> bool:
	return _hitstop_frozen


func _needs_airborne_wake() -> bool:
	return not is_on_floor()


func _needs_active_physics() -> bool:
	return false


# Behind the eight that matter most a machine thinks in every tenth step, and in every one it still moves: what a shot gives
# it to walk it walks in full.
func _far_down_the_crowd() -> bool:
	return _lod_horde_rank >= FAR_DOWN


func _sync_step_rate(resume := false) -> void:
	if _dead:
		return
	var attacking := is_telegraphing()
	var near := lod_tier == LodTier.NEAR
	var animate := attacking or _is_priority or (near and (not _lod_horde_active or _lod_horde_rank < 3))
	_animate_clips(animate or ((near or _whole) and not _lod_horde_active))
	if _afar and near and not attacking and _afar_from != Engine.get_physics_frames():
		animate = false
	if attacking and is_proxy_rendered():
		set_proxy_rendered(false)
	if _hitstop_frozen:
		return
	var full_rate := animate or _needs_active_physics() or (near and (_needs_airborne_wake() or (is_pressed() and not _far_down_the_crowd()) or _knocked_speed() >= (3.0 if _far_down_the_crowd() else 1.0)))
	if not resume and _lod_mode == LodStepMode.NATIVE and not is_physics_processing():
		return
	if is_physics_processing() != full_rate or resume:
		if full_rate:
			_resume_lod_physics()
		else:
			_lod_mode = LodStepMode.BATCHED
			soa_dirty = true
			set_notify_local_transform(true)
			set_physics_process(false)


# A crew machine that is drawn whole never stands frozen among others that move.
func _animate_clips(wanted: bool) -> void:
	var animate := wanted or (machine != null and drawn_near() and not is_proxy_rendered())
	if is_instance_valid(_clips) and _clips.is_physics_processing() != animate:
		_clips.set_physics_process(animate)


func _resume_lod_physics() -> void:
	_glides = 0
	_flush_soa_clocks()
	_lod_mode = LodStepMode.NATIVE
	soa_dirty = true
	set_notify_local_transform(_movement_index != null or is_instance_valid(_proxy))
	set_physics_process(true)
	var frame := Engine.get_physics_frames()
	if Engine.is_in_physics_frame() and _lod_last_step_tick != frame and _lod_manual_frame != frame:
		_finish_lod_wake.call_deferred(frame)


func _finish_lod_wake(frame: int) -> void:
	# Enabling a node while the tree visits its physics list can miss the current pass.
	if _dead or _hitstop_frozen or not is_inside_tree() or not is_physics_processing() or not can_process() or is_queued_for_deletion():
		return
	if Engine.get_physics_frames() == frame and _lod_last_step_tick != frame and _lod_manual_frame != frame:
		notification(NOTIFICATION_PHYSICS_PROCESS)


func set_lod_horde_context(rank: int, horde_active: bool, force := false) -> void:
	if not force and _lod_horde_rank == rank and _lod_horde_active == horde_active:
		return
	soa_dirty = true
	_lod_horde_rank = rank
	_lod_horde_active = horde_active
	_status_dense = horde_active
	if lod_tier == LodTier.FAR:
		return
	if drawn_near():
		_apply_near_looks()
	_sync_step_rate()


func step_near_due(tick_dt: float, slot_tick: int) -> void:
	if _dead or _hitstop_frozen or lod_tier != LodTier.NEAR:
		return
	_flush_soa_clocks()
	if _afar:
		if _lod_mode == LodStepMode.BATCHED and _glides > 0 and not is_telegraphing() and _knocked_speed() < 1.0:
			_glides -= 1
			_lod_last_step_tick = slot_tick
			_lod_manual_frame = slot_tick
			global_position += _glide
			return
		_wake_in_step()
		if _lod_mode == LodStepMode.BATCHED:
			_stride_ahead(tick_dt, slot_tick)
		return
	var due := (slot_tick + 1) % 10 == _unit_serial % 10 if _far_down_the_crowd() else slot_tick % 5 == _unit_serial % 5
	if due or _needs_airborne_wake() or is_telegraphing():
		_sync_step_rate()
	if _lod_mode == LodStepMode.BATCHED:
		_step_scheduled(tick_dt, slot_tick, due)


# Walks the way up to its next turn at once, walls and all, and is then moved along it evenly.
func _stride_ahead(tick_dt: float, slot_tick: int) -> void:
	if slot_tick == _lod_last_step_tick or slot_tick == _lod_manual_frame:
		return
	var from := global_position
	var steps := AFAR_EVERY - (slot_tick + _unit_serial) % AFAR_EVERY
	_lod_last_step_tick = slot_tick - 1
	_step_scheduled(tick_dt * steps, slot_tick, true)
	var way := global_position - from
	if _dead or not _afar or _lod_mode != LodStepMode.BATCHED or steps == 1 or way.length_squared() > GLIDES_AT_MOST * GLIDES_AT_MOST:
		return
	_glide = way / steps
	_glides = steps - 1
	global_position = from + _glide


func step_lod_due(tick_dt: float, slot_tick: int) -> void:
	if _dead or _hitstop_frozen or lod_tier == LodTier.NEAR or _is_priority:
		return
	_flush_soa_clocks()
	if is_telegraphing() or is_physics_processing():
		_sync_step_rate()
	if _lod_mode == LodStepMode.BATCHED:
		var due := lod_tier == LodTier.FAR or (slot_tick + 2) % 16 == _unit_serial % 16
		_step_scheduled(tick_dt, slot_tick, due)


const AFAR_EVERY := 3
# Metres. A longer way is no walk: it was put somewhere else.
const GLIDES_AT_MOST := 2.0


static func step_lod_batch_fast(candidates: Array, tick_dt: float, slot_tick: int,
		horde_on: bool, player_ref, ball_pos: Vector3, flow_cb: Callable, flow_live: bool,
		uncloaked: bool, ground_ref) -> void:
	if _soa_scratch == null:
		var soa_script := load("res://src/combat/horde_soa.gd") as Script
		_soa_scratch = soa_script.new()
	_soa_scratch.call("step_batch_direct", candidates, tick_dt, slot_tick, horde_on, player_ref, ball_pos, flow_cb, flow_live, uncloaked, ground_ref)


func _continue_stride(_dt: float) -> Vector3:
	return _lod_steer


func _batch_stride(dt: float, playing: bool) -> Vector3:
	if not playing:
		_lod_steer = Vector3.ZERO
		return Vector3.ZERO
	return _continue_stride(dt)


func _far_approach(desired: Vector3, tick: int) -> Vector3:
	return _spaced_approach(desired, tick)


# Bend only an existing approach. A post, a committed attack or a formation
# slot owns its position. The middle rank reuses the push between updates.
func _spaced_approach(desired: Vector3, tick: int) -> Vector3:
	if desired == Vector3.ZERO or _movement_index == null or not accepts_crowd_steering or _rally_left > 0.0:
		return desired
	var side := Vector3(-desired.z, 0.0, desired.x).normalized()
	if _shoulder_tick < 0 or tick - _shoulder_tick >= 8 or (tick + _unit_serial) % 8 == 0:
		var span := clampf(radius * 2.0 + 1.0, 2.1, 3.6)
		_shoulder_push = _movement_index.separation_for(global_position, span, 0.0, self, side)
		_shoulder_tick = tick
	if _shoulder_push == Vector3.ZERO:
		return desired
	var speed := desired.length()
	var forward := desired / speed
	var across := clampf(_shoulder_push.dot(side), -speed * 0.64, speed * 0.64)
	var yield_to_front := clampf(-_shoulder_push.dot(forward), 0.0, speed * 0.9)
	return (desired - forward * yield_to_front + side * across).limit_length(speed)


# The crowd's bulk step knows the ground by its height alone. Near open sky and in a tube a machine takes its own steps.
func _floor_is_height() -> bool:
	return not _moves_own_way() and (_sky_line == -INF or on_firm_ground()) and not _in_tube()


# Whether right now it moves as only its own script knows. One whose own way is a dive or a tow walks like all others in
# between. Who begins one in the middle of its walk marks itself with soa_dirty.
func _moves_own_way() -> bool:
	return not _standard_far_move


# In a park over open sky: far enough from every edge that its step cannot reach one. The bulk step asks again whenever
# it comes into another square, and it can only be told of that with a place in the index.
func on_firm_ground() -> bool:
	if _movement_index == null or not _firm_cb.is_valid():
		return false
	var at := global_position
	return at.y >= _sky_line and _firm_cb.call(floori(at.x / FIRM_SQUARE_M), floori(at.z / FIRM_SQUARE_M), FIRM_SQUARE_M, _sky_line)


func over_open_sky() -> bool:
	return _sky_line > -INF


func soa_pack_flags(player_ref: Variant, flow_cb: Callable, uncloaked: bool) -> int:
	var f := 0
	if not _dead:
		f |= SOA_FLAG_ALIVE
	if _is_priority:
		f |= SOA_FLAG_PRIORITY
	if not _moves_own_way():
		f |= SOA_FLAG_STD_FAR
	if kind == "chaser":
		var st_var: Variant = get("state")
		if st_var is int:
			f |= SOA_FLAG_CHASER
			var st: int = st_var
			if st == 0:
				f |= SOA_FLAG_CHASER_CHASE
			elif st == 2:
				f |= SOA_FLAG_CHASER_LUNGE
			if bool(spec.get("pressure", {}).get("flanker", false)):
				f |= SOA_FLAG_FLANKER
	if is_swarm:
		f |= SOA_FLAG_SWARM
	if accepts_crowd_steering:
		f |= SOA_FLAG_CROWD_STEER
	if _steers_far_mesh != null and is_instance_valid(_steers_far_mesh):
		f |= SOA_FLAG_STEERS_MESH
	# The batch step writes a bare yaw for flat bodies and would drop the scale.
	if _flat_parent and body_size == 1.0:
		f |= SOA_FLAG_FLAT_PARENT
	if _lod_mode == LodStepMode.BATCHED:
		f |= SOA_FLAG_BATCHED
	if _clips_tried:
		f |= SOA_FLAG_CLIPS_READY
	if not _dead and not _hitstop_frozen and not _is_priority and not is_telegraphing() and _lod_mode == LodStepMode.BATCHED \
			and _clips_tried and _knock == Vector3.ZERO and not is_pressed() and _reel_left <= 0.0 and _slow_left <= 0.0 and _knockdown_left <= 0.0 and _rally_left <= 0.0 and (_floor_is_height() or is_swarm):
		f |= SOA_FLAG_CAN_FAST
	if is_instance_valid(_proxy) and proxy_slot >= 0:
		f |= SOA_FLAG_PROXIED
	if _player_bait_at >= 0.0:
		f |= SOA_FLAG_BAITED
	if _soaked_left > 0.0:
		f |= SOA_FLAG_SOAKED
	if _hitstop_frozen:
		f |= SOA_FLAG_FROZEN
	if can_rally():
		f |= SOA_FLAG_CAN_RALLY
	if _has_proxy_transform_method:
		f |= SOA_FLAG_CUSTOM_PROXY_XF
	if terrain != null:
		f |= SOA_FLAG_HAS_TERRAIN
	if is_on_floor():
		f |= SOA_FLAG_ON_FLOOR
	if target != null and (target == player_ref or (uncloaked and target is _Sight and target.player == player_ref)):
		f |= SOA_FLAG_PLAYER_TARGET
	if live == flow_cb:
		f |= SOA_FLAG_FLOW_LIVE
	if _movement_index != null:
		f |= SOA_FLAG_HAS_MOVE_IDX
	if _has_custom_mid_stride and gathers_pace():
		f |= SOA_FLAG_CUSTOM_MID
	if not _dead and not _hitstop_frozen and not _is_priority and not is_telegraphing() and _lod_mode == LodStepMode.BATCHED \
			and _clips_tried and _knock == Vector3.ZERO and _rally_left <= 0.0 and kind == "winch_drone" \
			and get_script() != null and (get_script() as Script).resource_path == "res://src/combat/winch_drone.gd":
		f |= SOA_FLAG_HOVER_FAR
	return f


func _flush_soa_clocks() -> void:
	if _soa_owner != null and _soa_idx >= 0:
		_soa_owner.call("flush_clocks_to", _soa_idx, self)


func soa_unbind() -> void:
	_soa_owner = null
	_soa_idx = -1


func soa_rebind_idx(idx: int) -> void:
	_soa_idx = idx


func soa_apply_clocks(last_t: int, pend: float, bait_d: float, fl: float, has_fl: bool,
		vx: float, vy: float, vz: float, stx: float, stz: float, shx: float, shz: float, sh_t: int) -> void:
	if last_t >= 0:
		_lod_last_step_tick = last_t
		_lod_manual_frame = last_t
	if pend > 0.0:
		_lod_pending_dt += pend
	if bait_d > 0.0:
		_bait_clock += bait_d
	if has_fl:
		_flash = fl
	velocity = Vector3(vx, vy, vz)
	_lod_steer = Vector3(stx, 0.0, stz)
	if sh_t >= 0:
		_shoulder_push = Vector3(shx, 0.0, shz)
		_shoulder_tick = sh_t


func soa_tick_soaked(elapsed: float) -> bool:
	if _soaked_left > 0.0:
		_soaked_left = maxf(0.0, _soaked_left - elapsed)
	return _soaked_left > 0.0


func soa_is_soaked() -> bool:
	return _soaked_left > 0.0


func soa_pull_into(soa: Variant, i: int, player_ref: Variant, flow_cb: Callable, uncloaked: bool) -> int:
	_flush_soa_clocks()
	var f := soa_pack_flags(player_ref, flow_cb, uncloaked)
	soa.flags[i] = f
	var p := position if _flat_parent else global_position
	soa.pos_x[i] = p.x
	soa.pos_y[i] = p.y
	soa.pos_z[i] = p.z
	soa.vel_x[i] = velocity.x
	soa.vel_y[i] = velocity.y
	soa.vel_z[i] = velocity.z
	soa.steer_x[i] = _lod_steer.x
	soa.steer_z[i] = _lod_steer.z
	soa.sep_x[i] = _lod_separation.x
	soa.sep_z[i] = _lod_separation.z
	soa.shoulder_x[i] = _shoulder_push.x
	soa.shoulder_z[i] = _shoulder_push.z
	soa.half_h[i] = half_height
	soa.radius[i] = radius
	soa.yaw[i] = _far_yaw_cached
	soa.flash[i] = _flash
	soa.flash_dur[i] = _hit_profile.x
	soa.flash_mix[i] = _hit_profile.y
	soa.flash_peak[i] = _hit_profile.z
	soa.tier[i] = lod_tier
	soa.serial[i] = _unit_serial
	soa.rank[i] = _lod_horde_rank
	soa.last_tick[i] = _lod_last_step_tick
	soa.manual_frame[i] = _lod_manual_frame
	soa.shoulder_tick[i] = _shoulder_tick
	soa.proxy_slot[i] = proxy_slot
	soa.spatial_cx[i] = _spatial_cx
	soa.spatial_cz[i] = _spatial_cz
	soa.pending_acc[i] = 0.0
	soa.bait_acc[i] = 0.0
	_soa_owner = soa
	_soa_idx = i
	soa_dirty = false
	return f


func soa_sync_rate() -> void:
	_sync_step_rate()


func soa_last_step_tick() -> int:
	return _lod_last_step_tick


func soa_pending_dt() -> float:
	return _lod_pending_dt


func soa_set_steer(v: Vector3) -> void:
	_lod_steer = v


func soa_separation() -> Vector3:
	return _lod_separation


func soa_shoulder_push() -> Vector3:
	return _shoulder_push


func soa_set_shoulder(push: Vector3, tick: int) -> void:
	_shoulder_push = push
	_shoulder_tick = tick


func soa_set_separation_clean(push: Vector3) -> void:
	_lod_separation = push


func soa_far_yaw() -> float:
	return _far_yaw_cached


func soa_set_far_yaw(yaw_val: float) -> void:
	_far_yaw_cached = yaw_val


func soa_steers_mesh() -> Node3D:
	return _steers_far_mesh


func soa_proxy_buffer() -> InstanceBuffer:
	return _proxy


func soa_set_flash_raw(val: float) -> void:
	_flash = val


func soa_set_flash_and_paint(val: float) -> void:
	_flash = val
	_paint_flash()


func soa_in_play_direct() -> bool:
	return _in_play()


func soa_ball_direct() -> Vector3:
	return _ball()


func soa_record_step(slot_tick: int, elapsed: float, add_pending: bool) -> void:
	_lod_last_step_tick = slot_tick
	_lod_manual_frame = slot_tick
	if add_pending:
		_lod_pending_dt += elapsed
	_bait_clock += elapsed
	if _soaked_left > 0.0:
		_soaked_left = maxf(0.0, _soaked_left - elapsed)


func soa_step_swarm_stride(move_dt: float, playing: bool) -> Vector3:
	return _batch_stride(move_dt, playing)


func soa_swarm_state() -> int:
	return -1


func soa_swarm_flight() -> Vector3:
	return Vector3.ZERO


func soa_apply_swarm_flight(_flight_v: Vector3, _ws: int) -> void:
	pass


# Whether its stride still changes between two decisions. One at full pace goes straight on, and the bulk step knows that.
func gathers_pace() -> bool:
	return false


func soa_step_mid_stride(move_dt: float) -> Vector3:
	return _continue_stride(move_dt)


func soa_fallback_near_slide(move_dt: float, desired: Vector3) -> void:
	_lod_motion_dt = 0.0
	_move(move_dt, desired)


func _step_scheduled(tick_dt: float, slot_tick: int, due: bool) -> void:
	if slot_tick == _lod_last_step_tick or slot_tick == _lod_manual_frame:
		return
	if _lod_last_step_tick < 0:
		due = true
	# Only fill gaps for callers that skip slots. Observed ticks keep their own duration.
	var ticks := maxi(1, slot_tick - _lod_last_step_tick) if _lod_last_step_tick >= 0 else 1
	_lod_last_step_tick = slot_tick
	_lod_manual_frame = slot_tick
	var elapsed := minf(float(ticks) * tick_dt, 0.70 if lod_tier == LodTier.FAR else 0.30)
	_advance_lod_clocks(elapsed)
	# A manual decision spans several ticks. Fade once per observed tick
	# even while the far batch is the only thing being drawn.
	if _flash > 0.0:
		_fade_hit(elapsed)
	if lod_tier == LodTier.FAR:
		_lod_base_step(elapsed)
		var to_ball := _flat_to_ball() if target != null and _in_play() else Vector3.ZERO
		var desired := to_ball.normalized() * 4.5 if to_ball.length_squared() > 1.0 else Vector3.ZERO
		if _lod_horde_active and desired != Vector3.ZERO:
			desired = _far_approach(desired, slot_tick)
		_move(elapsed, desired)
		return
	_lod_pending_dt += elapsed
	if not due:
		if not _react_row.is_empty() and (slot_tick + _unit_serial) % HIT_SHOWN_STEPS == 0 and drawn_near():
			_update_reaction(maxf(0.0, _lod_pending_dt - _shown_dt))
			_shown_dt = _lod_pending_dt
		_lod_motion_dt = 0.0
		_move(tick_dt, _continue_stride(tick_dt) if _in_play() else Vector3.ZERO)
		return
	var step_dt := _lod_pending_dt
	var shown := _shown_dt
	_lod_pending_dt = 0.0
	_shown_dt = 0.0
	_lod_steer = Vector3.ZERO
	_lod_base_step(step_dt, shown)
	if _has_phys_proc:
		var prev_mode := _lod_mode
		_lod_mode = LodStepMode.MANUAL_TICK
		_lod_motion_dt = step_dt if _afar else tick_dt
		_strides = maxf(1.0, step_dt / get_physics_process_delta_time()) if _afar else 1.0
		call("_physics_process", step_dt)
		_lod_motion_dt = 0.0
		_strides = 1.0
		if _lod_mode == LodStepMode.MANUAL_TICK:
			_lod_mode = prev_mode
		if is_telegraphing():
			_sync_step_rate()


func stand_out(on: bool) -> void:
	stands_out = on
	soa_dirty = true
	_refresh_priority()
	if on and lod_tier != LodTier.NEAR:
		set_lod_tier(LodTier.NEAR)


# Whoever holds it calls this every tick. `velocity` tells how fast it is carried.
func hang(at: Vector3, lean: Basis, delta: float) -> void:
	if _dead:
		return
	if not hangs:
		_leave_work()
		hangs = true
		_refresh_priority()
		set_lod_tier(LodTier.NEAR)
		_sync_step_rate()
	velocity = (at - global_position) / delta if delta > 0.0 else Vector3.ZERO
	_knock = Vector3.ZERO
	global_transform = Transform3D(lean, at)
	_dangle(delta)


func unhang(thrown: Vector3) -> void:
	if not hangs:
		return
	hangs = false
	_falls = true
	global_basis = Basis.IDENTITY
	velocity = thrown
	_refresh_priority()


func _come_down(speed: float) -> void:
	_falls = false
	_fell_mps = speed


# Told one step after the touch: a machine that dies on it takes no more steps, and only its end is heard.
func _tell_fall() -> void:
	if _fell_mps <= 0.0:
		return
	if _reaction_bus != null and _reaction_bus.has_signal("enemy_fell"):
		_reaction_bus.enemy_fell.emit(global_position - Vector3.UP * half_height, _fell_mps)
	_fell_mps = 0.0


func _dangle(_delta: float) -> void:
	pass


func should_step_lod(delta: float) -> float:
	if _hitstop_frozen or _dead or hangs:
		return 0.0
	if at_work():
		if is_rallying():
			_move_body(delta, Vector3.ZERO)
		# The scene holds it, on a barrel or in the air. Whatever it fell with ends here, and it is let go at rest.
		velocity = Vector3.ZERO
		return 0.0
	_flush_soa_clocks()
	if _lod_mode == LodStepMode.MANUAL_TICK:
		return delta
	if _lod_mode == LodStepMode.BATCHED or _lod_manual_frame == Engine.get_physics_frames():
		return 0.0
	if _afar:
		_lod_manual_frame = Engine.get_physics_frames()
	# A wake-up consumes the unfinished stride, but moves the hull just once.
	_lod_motion_dt = delta if _lod_pending_dt > 0.0 else 0.0
	var elapsed := delta + _lod_pending_dt
	_lod_pending_dt = 0.0
	_shown_dt = 0.0
	return elapsed


func space_mid_rank(tick: int) -> void:
	if _lod_steer == Vector3.ZERO or is_telegraphing() or _hitstop_frozen:
		clear_lod_separation()
	else:
		_lod_separation = _spaced_approach(_lod_steer, tick) - _lod_steer
		soa_dirty = true


func set_lod_separation(push: Vector3) -> void:
	_lod_separation = push
	soa_dirty = true


func clear_lod_separation() -> void:
	if _lod_separation != Vector3.ZERO:
		_lod_separation = Vector3.ZERO
		soa_dirty = true


func set_proxy_rendered(proxied: bool) -> void:
	if proxied == is_proxy_rendered():
		return
	soa_dirty = true
	if proxied:
		var pool := HordePool.for_root(world_root) as HordePool
		if pool == null or _dead:
			return
		_proxy = pool.attach_proxy(kind, self)
		if _proxy == null:
			return
		if _flash > 0.0:
			_apply_rest_look()
	else:
		_proxy.detach(self)
		_proxy = null
		proxy_slot = -1
		if _flash > 0.0:
			_paint_flash()
	if machine != null and not _dead:
		_animate_clips(is_telegraphing())
	var want_vis := not proxied
	if reaction_pivot != null and is_instance_valid(reaction_pivot):
		if reaction_pivot.visible != want_vis:
			reaction_pivot.visible = want_vis
	for extra_name in [&"ArmourIcon", &"InkTick", &"CannonExposure", &"ArcMark"]:
		var extra := get_node_or_null(NodePath(extra_name)) as Node3D
		if extra != null and is_instance_valid(extra) and extra.visible != want_vis:
			extra.visible = want_vis
	if proxied and is_instance_valid(_status_rig) and _status_rig.visible:
		_status_rig.visible = false
	if is_instance_valid(_elite_cue) and _elite_cue.visible != want_vis:
		_elite_cue.visible = want_vis
	set_notify_local_transform(_movement_index != null or is_instance_valid(_proxy) or _lod_mode == LodStepMode.BATCHED)


static func _is_custom_mid_script(script: Script) -> bool:
	var cur := script
	while cur != null:
		if cur.resource_path == "res://src/combat/counter.gd":
			return true
		cur = cur.get_base_script()
	return false


## Whether a body far from the ball may go by the shared far move: no script of its own changes how it moves.
static func is_standard_far_script(script: Script) -> bool:
	return not _is_one_of(script, OWN_FAR_MOVES)


# It hovers or lives in the ground, so it sets its own height in every step.
func keeps_height() -> bool:
	return _is_one_of(get_script(), OFF_THE_GROUND)


static func _is_one_of(script: Script, paths: Array) -> bool:
	var cur := script
	while cur != null:
		if cur.resource_path in paths:
			return true
		cur = cur.get_base_script()
	return false


func is_proxy_rendered() -> bool:
	return is_instance_valid(_proxy)


func owned_materials() -> Array:
	var out: Array = []
	for prop_name in _script_variables():
		var value = get(prop_name)
		if typeof(value) == TYPE_OBJECT and not is_instance_valid(value):
			continue
		if value is StandardMaterial3D:
			out.append(value)
		elif value is Array:
			for item in value:
				if typeof(item) == TYPE_OBJECT and not is_instance_valid(item):
					continue
				if item is StandardMaterial3D:
					out.append(item)
	return out


# Godot get_property_list() walks every engine property (~0.4-0.6 ms/spawn), so cache per script.
func _script_variables() -> PackedStringArray:
	var script: Script = get_script()
	if not _variables_by_script.has(script):
		var names := PackedStringArray()
		for prop in get_property_list():
			if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE != 0:
				names.append(prop.name)
		_variables_by_script[script] = names
	return _variables_by_script[script]


func attack_facts() -> Dictionary:
	if _atk.is_empty():
		return {}
	return _facts_dict(String(_atk["phase"]))


func _facts_row(is_lane: bool) -> String:
	if FACTS_UNMAPPED.has(kind):
		return ""
	var faction_val = get("family")
	if faction_val == null or String(faction_val) == "":
		faction_val = get("faction")
	var fac := String(faction_val) if faction_val != null else ""
	var cache_key := "%s|%s|%d" % [kind, fac, 1 if is_lane else 0]
	if _facts_row_cache.has(cache_key):
		return String(_facts_row_cache[cache_key])
	var found: Array = []
	for id in EventKinds.ATTACK_ROWS:
		var row: Dictionary = EventKinds.ATTACK_ROWS[id]
		if row["group"] == "enemy" and row["owner_kind"] in ["roster", "rogue"] and row["owner"] == kind:
			found.append(id)
		elif kind == "warden" and row["owner_kind"] == "faction" and fac != "" and row["owner"] == fac and String(row["threat"]) != "":
			found.append(id)
	var chosen := ""
	if found.size() == 1:
		chosen = String(found[0])
	elif found.size() > 1:
		for id in found:
			if (EventKinds.ATTACK_ROWS[id]["threat"] == "threat_lane") == is_lane:
				chosen = String(id)
				break
	_facts_row_cache[cache_key] = chosen
	return chosen


func _facts_begin(tele: Node3D, managed := false) -> void:
	_facts_end(false)
	var row := _facts_row(tele.shape == Telegraph.Shape.LANE)
	if row == "":
		return
	_attack_serial += 1
	_atk = {"instance": _attack_serial, "row": row, "phase": PHASE_WINDUP, "managed": managed, "tele": tele,
		"geometry": tele.descriptor(), "progress": tele.progress}
	soa_dirty = true
	_sync_step_rate()
	attack_phase.emit(_facts_dict(PHASE_WINDUP))


func _facts_manage(tele: Node3D) -> void:
	if _atk.is_empty():
		_facts_begin(tele, true)
	else:
		_atk["managed"] = true


func _facts_phase(phase: String) -> void:
	if _atk.is_empty() or _atk["phase"] == phase:
		return
	_facts_refresh()
	_atk["phase"] = phase
	if phase == PHASE_STRIKE and not _dead:
		_strike_frames = STRIKE_FRAMES
	attack_phase.emit(_facts_dict(phase))


func _facts_end(cancel: bool) -> void:
	if _atk.is_empty():
		return
	if not cancel and not _dead:
		_facts_poll()
		if _atk.is_empty():
			return
	var closing := PHASE_CANCELLED if (cancel or _dead or _atk["phase"] == PHASE_WINDUP) else PHASE_RECOVER
	_facts_refresh()
	var facts := _facts_dict(closing)
	_atk = {}
	soa_dirty = true
	attack_phase.emit(facts)


func _facts_refresh() -> void:
	var tele = _atk.get("tele")
	if tele != null and is_instance_valid(tele):
		_atk["geometry"] = tele.descriptor()
		_atk["progress"] = tele.progress


func _facts_dict(phase: String) -> Dictionary:
	if String(_atk["phase"]) == phase:
		_facts_refresh()
	var geometry: Dictionary = _atk["geometry"]
	return {"instance": _atk["instance"], "row": _atk["row"], "owner": kind, "phase": phase,
		"committed": not geometry.is_empty(), "progress": _atk["progress"], "geometry": geometry.duplicate(),
		"at": global_position}


func _facts_poll() -> void:
	if _dead:
		return
	if kind == "lobber":
		_facts_poll_lobber()
		return
	if _atk.is_empty() or _atk["managed"] or _atk["phase"] != PHASE_WINDUP:
		return
	var tele = _atk.get("tele")
	if tele != null and is_instance_valid(tele) and tele.progress >= 1.0:
		_facts_phase(PHASE_STRIKE)


func _facts_poll_lobber() -> void:
	var charge: float = get("charge")
	if _atk.is_empty():
		if charge > 0.0 and _in_play():
			_facts_begin_lobber(charge)
	elif _atk["phase"] == PHASE_WINDUP:
		if charge <= 0.0:
			_facts_end(true)
		else:
			_atk["progress"] = clampf(charge, 0.0, 1.0)


func _facts_begin_lobber(charge: float) -> void:
	var row := _facts_row(false)
	if row == "":
		return
	_attack_serial += 1
	_atk = {"instance": _attack_serial, "row": row, "phase": PHASE_WINDUP, "managed": true, "tele": null,
		"geometry": {}, "progress": clampf(charge, 0.0, 1.0)}
	soa_dirty = true
	_sync_step_rate()
	attack_phase.emit(_facts_dict(PHASE_WINDUP))


func _facts_on_released(ring: Dictionary) -> void:
	if _dead:
		return
	if _atk.is_empty():
		_facts_begin_lobber(1.0)
	if _atk.is_empty():
		return
	_atk["progress"] = 0.0
	_atk["geometry"] = ring.duplicate()
	_facts_phase(PHASE_STRIKE)
	_facts_end(false)


func set_diegetic_status(status_id: String, active: bool) -> void:
	if active:
		_status_external[status_id] = true
	else:
		_status_external.erase(status_id)
	_sync_diegetic_statuses(0.0)


func set_diegetic_statuses(statuses: Dictionary, dense := false) -> void:
	_status_external = statuses.duplicate()
	_status_dense = dense
	_sync_diegetic_statuses(0.0)


func is_line_held() -> bool:
	return not is_zero_approx(_line_lean)


func diegetic_status_active(status_id: String) -> bool:
	return bool(_status_active.get(status_id, false))


func active_diegetic_statuses() -> Dictionary:
	return _status_active.duplicate()


func status_rig() -> Node3D:
	return _status_rig if is_instance_valid(_status_rig) else null


func _own_status_flags() -> Dictionary:
	if not _status_caps_checked:
		_status_caps_checked = true
		_has_stun_prop = "stun_left" in self
		_has_staggered_method = has_method("staggered")
	var out := {}
	if _soaked_left > 0.0:
		out["frost"] = true
	var stun_on := _has_stun_prop and float(get("stun_left")) > 0.0
	# One that lies over shows it by lying over.
	if (stun_on or _knockdown_left > 0.0) and _tip_left <= 0.0 or (_has_staggered_method and bool(call("staggered"))) or _line_lean != 0.0:
		out["stagger"] = true
	return out


# How far the body hangs without a mark over it, 0 to 1.
func _hang_share() -> float:
	return 0.0


func _update_status_visuals(dt: float) -> void:
	if _dead:
		if is_instance_valid(_status_rig):
			_status_rig.visible = false
		_status_droop = 0.0
		return
	if not _status_caps_checked:
		_status_caps_checked = true
		_has_stun_prop = "stun_left" in self
		_has_staggered_method = has_method("staggered")
	if _status_external.is_empty() and _soaked_left <= 0.0 and _knockdown_left <= 0.0 and _line_lean == 0.0 \
			and (not _has_stun_prop or float(get("stun_left")) <= 0.0) \
			and (not _has_staggered_method or not bool(call("staggered"))):
		if _status_active.is_empty() and _status_droop <= 0.0 and _hang_share() <= 0.0:
			return
	_sync_diegetic_statuses(dt)


func _sync_diegetic_statuses(dt: float) -> void:
	var merged := _status_external.duplicate()
	for k in _own_status_flags():
		merged[k] = true
	_status_active = merged
	var line_held := not is_zero_approx(_line_lean)
	var want_droop := 0.0 if line_held else (1.0 if bool(_status_active.get("stagger", false)) else _hang_share())
	if line_held or dt <= 0.0:
		_status_droop = want_droop
		if dt > 0.0:
			_status_clock += dt
	else:
		_status_droop = move_toward(_status_droop, want_droop, dt * STATUS_DROOP_RATE)
		_status_clock += dt
	if _status_active.is_empty():
		if is_instance_valid(_status_rig):
			_status_rig.visible = false
			if _status_arc_mesh != null:
				_status_arc_mesh.clear_surfaces()
		return
	if is_proxy_rendered() or not drawn_near() or (_status_dense and _lod_horde_active and not _is_priority and _lod_horde_rank >= 10):
		if is_instance_valid(_status_rig):
			_status_rig.visible = false
		return
	var frost_on := bool(_status_active.get("frost", false))
	var arc_on := bool(_status_active.get("arc", false))
	var slag_on := bool(_status_active.get("slag", false))
	var stagger_on := bool(_status_active.get("stagger", false))
	_ensure_status_rig(frost_on, arc_on, slag_on, stagger_on)
	_status_rig.visible = true
	var dense := _status_dense
	var energy_scale := FlashGuard.info(1.0)
	var motion_on := EnemyMotion.active()

	var frost_collar: MeshInstance3D = _status_parts.get("frost_collar")
	var frost_glaze: MeshInstance3D = _status_parts.get("frost_glaze")
	if frost_collar != null:
		frost_collar.visible = frost_on
		if frost_on:
			var fmat := frost_collar.material_override as StandardMaterial3D
			if fmat != null:
				fmat.emission_energy_multiplier = FlashGuard.info(0.75)
	if frost_glaze != null:
		frost_glaze.visible = frost_on and not dense
		if frost_glaze.visible:
			var gmat := frost_glaze.material_override as StandardMaterial3D
			if gmat != null:
				gmat.emission_energy_multiplier = FlashGuard.info(0.65)

	var arc_horns: MeshInstance3D = _status_parts.get("arc_horns")
	var arc_lines: MeshInstance3D = _status_parts.get("arc_lines")
	if arc_horns != null:
		arc_horns.visible = arc_on
		if arc_on:
			var amat := arc_horns.material_override as StandardMaterial3D
			if amat != null:
				amat.emission_energy_multiplier = FlashGuard.info(1.8)
	var arc_lines_on := arc_on and not (dense and _lod_horde_active and not _is_priority and _lod_horde_rank >= 3)
	if arc_lines != null:
		arc_lines.visible = arc_lines_on
		if arc_lines_on:
			var step_s := FlashGuard.period(STATUS_ARC_STEP_S)
			_status_arc_tick += dt
			var need_init := _status_arc_mesh != null and _status_arc_mesh.get_surface_count() == 0
			if need_init or (dt > 0.0 and _status_arc_tick >= step_s):
				_status_arc_tick = 0.0
				_rebuild_arc_filaments(dense, motion_on, energy_scale)
		elif _status_arc_mesh != null and _status_arc_mesh.get_surface_count() > 0:
			_status_arc_mesh.clear_surfaces()

	var slag_seams: MeshInstance3D = _status_parts.get("slag_seams")
	var target_chevron: MeshInstance3D = _status_parts.get("target_chevron")
	var heat_wisp: MeshInstance3D = _status_parts.get("heat_wisp")
	if slag_seams != null:
		slag_seams.visible = slag_on
		if slag_on:
			var pulse := 1.0 + (0.16 * sin(_status_clock * 5.2) if motion_on and not FlashGuard.on else 0.0)
			var smat := slag_seams.material_override as StandardMaterial3D
			if smat != null:
				smat.emission_energy_multiplier = FlashGuard.spike(0.8, 2.0 * energy_scale * pulse)
	if target_chevron != null:
		var show_chev := slag_on and not (dense and _lod_horde_active and not _is_priority and _lod_horde_rank >= 4)
		target_chevron.visible = show_chev
		if show_chev:
			var bob := 0.10 * sin(_status_clock * 4.4) if motion_on else 0.0
			target_chevron.position.y = half_height / body_size + 0.78 + bob
			if motion_on:
				target_chevron.rotation.y = _status_clock * 1.4
	if heat_wisp != null:
		heat_wisp.visible = slag_on and not dense
		if heat_wisp.visible:
			var rise := fmod(_status_clock * 0.55, 0.35) if motion_on else 0.12
			heat_wisp.position.y = half_height / body_size * 0.55 + rise
			heat_wisp.rotation.y = _status_clock * 0.9 if motion_on else 0.0

	var stagger_fracture: MeshInstance3D = _status_parts.get("stagger_fracture")
	if stagger_fracture != null:
		stagger_fracture.visible = stagger_on


func _status_pose_transform() -> Transform3D:
	if _status_active.is_empty() and _status_droop <= 0.001:
		return Transform3D.IDENTITY
	var offset := Vector3.ZERO
	var rot := Basis.IDENTITY
	var motion_on := EnemyMotion.active()
	if _status_droop > 0.001:
		var pitch := deg_to_rad(STATUS_DROOP_PITCH_DEG) * _status_droop
		var sway := deg_to_rad(5.5) * sin(_status_clock * 3.6) * _status_droop if motion_on else 0.0
		rot = Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, sway)
		offset.y -= half_height / body_size * STATUS_DROOP_DROP_SHARE * _status_droop
	if motion_on and bool(_status_active.get("frost", false)):
		offset.x += sin(_status_clock * STATUS_SHIVER_HZ) * STATUS_SHIVER_AMP
		offset.z += cos(_status_clock * STATUS_SHIVER_HZ * 1.27) * STATUS_SHIVER_AMP * 0.65
	if motion_on and bool(_status_active.get("arc", false)):
		var pulse := sin(_status_clock * STATUS_TWITCH_HZ)
		if absf(pulse) > 0.82:
			var twitch := signf(pulse) * deg_to_rad(4.2)
			rot = rot * Basis(Vector3.UP, twitch) * Basis(Vector3.FORWARD, twitch * 0.55)
	return Transform3D(rot, offset)


static func _status_mat(key: String) -> StandardMaterial3D:
	if _status_mats.has(key):
		return _status_mats[key]
	var mat: StandardMaterial3D
	match key:
		"frost_collar":
			mat = StandardMaterial3D.new()
			mat.albedo_color = Palette.ICE.lerp(Palette.LEDGER_CREAM, 0.32)
			mat.roughness = 0.24
			mat.metallic = 0.14
			mat.emission_enabled = true
			mat.emission = Palette.ICE
			mat.emission_energy_multiplier = 0.75
		"frost_glaze":
			mat = StandardMaterial3D.new()
			mat.albedo_color = Color(Palette.ICE.r, Palette.ICE.g, Palette.ICE.b, 0.28)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.roughness = 0.15
			mat.emission_enabled = true
			mat.emission = Palette.ICE
			mat.emission_energy_multiplier = 0.65
		"arc_horns":
			mat = StandardMaterial3D.new()
			mat.albedo_color = Palette.ARC.lerp(Palette.ANCIENT, 0.35)
			mat.roughness = 0.25
			mat.emission_enabled = true
			mat.emission = Palette.ARC.lerp(Palette.ANCIENT, 0.45)
			mat.emission_energy_multiplier = FlashGuard.emit(1.8)
		"arc_lines":
			mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = true
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		"slag_seams":
			mat = StandardMaterial3D.new()
			mat.albedo_color = Palette.HAZARD.lerp(Palette.AMBER, 0.30)
			mat.roughness = 0.28
			mat.emission_enabled = true
			mat.emission = Palette.HAZARD.lerp(Palette.AMBER, 0.45)
			mat.emission_energy_multiplier = FlashGuard.emit(2.0)
		"target_chevron":
			mat = Palette.unshaded(Palette.SODIUM.lerp(Palette.AMBER, 0.35))
		"heat_wisp":
			mat = StandardMaterial3D.new()
			mat.albedo_color = Color(Palette.AMBER.r, Palette.AMBER.g, Palette.AMBER.b, 0.42)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.emission_enabled = true
			mat.emission = Palette.AMBER
			mat.emission_energy_multiplier = 0.9
		"stagger_fracture":
			mat = Palette.unshaded(EventKinds.state_color("will_break"))
		_:
			mat = StandardMaterial3D.new()
	BodyPixels.mark(mat)
	_status_mats[key] = mat
	return mat


static func warm_status_views() -> Array[Node3D]:
	var specs := [
		[_frost_collar_mesh(), "frost_collar"],
		[_frost_glaze_mesh(), "frost_glaze"],
		[_arc_horns_mesh(), "arc_horns"],
		[_slag_seams_mesh(), "slag_seams"],
		[_target_chevron_mesh(), "target_chevron"],
		[_heat_wisp_mesh(), "heat_wisp"],
		[_crack_fracture_mesh(), "stagger_fracture"],
	]
	var out: Array[Node3D] = []
	for s in specs:
		var mi := MeshInstance3D.new()
		mi.mesh = s[0]
		mi.material_override = _status_mat(String(s[1]))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("no_shadow", true)
		out.append(mi)
	var lines := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_set_color(Palette.ARC)
	im.surface_add_vertex(Vector3.ZERO)
	im.surface_set_color(Palette.ARC)
	im.surface_add_vertex(Vector3.UP)
	im.surface_end()
	lines.mesh = im
	lines.material_override = _status_mat("arc_lines")
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lines.set_meta("no_shadow", true)
	out.append(lines)
	return out


func _ensure_status_rig(frost_on := false, arc_on := false, slag_on := false, stagger_on := false) -> void:
	var pool := HordePool.for_root(world_root) as HordePool if pooled_archetype and _lod_horde_active else null
	if not is_instance_valid(_status_rig):
		_status_arc_rng.seed = 0x57A7 + int(radius * 100.0)
		var pooled_rig: Node3D = pool.acquire_status_rig() if pool != null else null
		if pooled_rig != null:
			_status_rig = pooled_rig
			_visual_parent().add_child(pooled_rig)
			_status_parts = {
				"frost_collar": pooled_rig.get_node_or_null("FrostRimeCollar"),
				"frost_glaze": pooled_rig.get_node_or_null("FrostRimGlaze"),
				"arc_horns": pooled_rig.get_node_or_null("GalvanicSparks"),
				"arc_lines": pooled_rig.get_node_or_null("ArcFilaments"),
				"slag_seams": pooled_rig.get_node_or_null("SlagMoltenSeams"),
				"target_chevron": pooled_rig.get_node_or_null("ExposedTargetChevron"),
				"heat_wisp": pooled_rig.get_node_or_null("SlagHeatWisp"),
				"stagger_fracture": pooled_rig.get_node_or_null("StaggerFractureChevron"),
			}
			var arc_node := _status_parts.get("arc_lines") as MeshInstance3D
			_status_arc_mesh = arc_node.mesh as ImmediateMesh if arc_node != null else null
			_rescale_status_rig()
		else:
			var rig := Node3D.new()
			rig.name = "DiegeticStatusRig"
			_visual_parent().add_child(rig)
			_status_rig = rig
			_status_parts = {}
			_status_arc_mesh = null
	var r := maxf(radius / body_size, 0.7)
	var h := maxf(half_height / body_size, 0.9)

	if (frost_on or pool != null) and not _status_parts.has("frost_collar"):
		var frost_collar := MeshInstance3D.new()
		frost_collar.name = "FrostRimeCollar"
		frost_collar.mesh = _frost_collar_mesh()
		frost_collar.scale = Vector3(r * 1.06, h * 0.72, r * 1.06)
		frost_collar.position = Vector3(0.0, h * 0.34, 0.0)
		frost_collar.material_override = _status_mat("frost_collar")
		frost_collar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frost_collar.set_meta("no_shadow", true)
		frost_collar.visible = false
		_status_rig.add_child(frost_collar)

		var frost_glaze := MeshInstance3D.new()
		frost_glaze.name = "FrostRimGlaze"
		frost_glaze.mesh = _frost_glaze_mesh()
		frost_glaze.scale = Vector3(r * 1.14, h * 0.96, r * 1.14)
		frost_glaze.position = Vector3(0.0, 0.0, 0.0)
		frost_glaze.material_override = _status_mat("frost_glaze")
		frost_glaze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		frost_glaze.set_meta("no_shadow", true)
		frost_glaze.visible = false
		_status_rig.add_child(frost_glaze)
		_status_parts["frost_collar"] = frost_collar
		_status_parts["frost_glaze"] = frost_glaze

	if (arc_on or pool != null) and not _status_parts.has("arc_horns"):
		var arc_horns := MeshInstance3D.new()
		arc_horns.name = "GalvanicSparks"
		arc_horns.mesh = _arc_horns_mesh()
		arc_horns.scale = Vector3(r * 1.05, h * 0.85, r * 1.05)
		arc_horns.position = Vector3(0.0, h * 0.12, 0.0)
		arc_horns.material_override = _status_mat("arc_horns")
		arc_horns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arc_horns.set_meta("no_shadow", true)
		arc_horns.visible = false
		_status_rig.add_child(arc_horns)

		var arc_lines := MeshInstance3D.new()
		arc_lines.name = "ArcFilaments"
		_status_arc_mesh = ImmediateMesh.new()
		arc_lines.mesh = _status_arc_mesh
		arc_lines.material_override = _status_mat("arc_lines")
		arc_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arc_lines.set_meta("no_shadow", true)
		arc_lines.visible = false
		_status_rig.add_child(arc_lines)
		_status_parts["arc_horns"] = arc_horns
		_status_parts["arc_lines"] = arc_lines

	if (slag_on or pool != null) and not _status_parts.has("slag_seams"):
		var slag_seams := MeshInstance3D.new()
		slag_seams.name = "SlagMoltenSeams"
		slag_seams.mesh = _slag_seams_mesh()
		slag_seams.scale = Vector3(r * 0.98, h * 0.88, r * 0.98)
		slag_seams.position = Vector3(0.0, 0.0, 0.0)
		slag_seams.material_override = _status_mat("slag_seams")
		slag_seams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slag_seams.set_meta("no_shadow", true)
		slag_seams.visible = false
		_status_rig.add_child(slag_seams)

		var target_chevron := MeshInstance3D.new()
		target_chevron.name = "ExposedTargetChevron"
		target_chevron.mesh = _target_chevron_mesh()
		target_chevron.scale = Vector3.ONE * clampf(r * 0.72, 0.65, 1.35)
		target_chevron.position = Vector3(0.0, h + 0.78, 0.0)
		target_chevron.material_override = _status_mat("target_chevron")
		target_chevron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		target_chevron.set_meta("no_shadow", true)
		target_chevron.visible = false
		_status_rig.add_child(target_chevron)

		var heat_wisp := MeshInstance3D.new()
		heat_wisp.name = "SlagHeatWisp"
		heat_wisp.mesh = _heat_wisp_mesh()
		heat_wisp.scale = Vector3(r * 0.85, h * 0.65, r * 0.85)
		heat_wisp.position = Vector3(0.0, h * 0.55, 0.0)
		heat_wisp.material_override = _status_mat("heat_wisp")
		heat_wisp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		heat_wisp.set_meta("no_shadow", true)
		heat_wisp.visible = false
		_status_rig.add_child(heat_wisp)
		_status_parts["slag_seams"] = slag_seams
		_status_parts["target_chevron"] = target_chevron
		_status_parts["heat_wisp"] = heat_wisp

	if (stagger_on or pool != null) and not _status_parts.has("stagger_fracture"):
		var stagger_fracture := MeshInstance3D.new()
		stagger_fracture.name = "StaggerFractureChevron"
		stagger_fracture.mesh = _crack_fracture_mesh()
		stagger_fracture.scale = Vector3.ONE * clampf(r * 1.15, 0.95, 1.75)
		stagger_fracture.position = Vector3(0.0, h * 0.95, -r * 0.65)
		stagger_fracture.material_override = _status_mat("stagger_fracture")
		stagger_fracture.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stagger_fracture.set_meta("no_shadow", true)
		stagger_fracture.visible = false
		_status_rig.add_child(stagger_fracture)
		_status_parts["stagger_fracture"] = stagger_fracture


func _rescale_status_rig() -> void:
	var r := maxf(radius / body_size, 0.7)
	var h := maxf(half_height / body_size, 0.9)
	var fc := _status_parts.get("frost_collar") as Node3D
	if fc != null:
		fc.scale = Vector3(r * 1.06, h * 0.72, r * 1.06)
		fc.position = Vector3(0.0, h * 0.34, 0.0)
	var fg := _status_parts.get("frost_glaze") as Node3D
	if fg != null:
		fg.scale = Vector3(r * 1.14, h * 0.96, r * 1.14)
	var ah := _status_parts.get("arc_horns") as Node3D
	if ah != null:
		ah.scale = Vector3(r * 1.05, h * 0.85, r * 1.05)
		ah.position = Vector3(0.0, h * 0.12, 0.0)
	var ss := _status_parts.get("slag_seams") as Node3D
	if ss != null:
		ss.scale = Vector3(r * 0.98, h * 0.88, r * 0.98)
	var tc := _status_parts.get("target_chevron") as Node3D
	if tc != null:
		tc.scale = Vector3.ONE * clampf(r * 0.72, 0.65, 1.35)
		tc.position = Vector3(0.0, h + 0.78, 0.0)
	var hw := _status_parts.get("heat_wisp") as Node3D
	if hw != null:
		hw.scale = Vector3(r * 0.85, h * 0.65, r * 0.85)
		hw.position = Vector3(0.0, h * 0.55, 0.0)
	var sf := _status_parts.get("stagger_fracture") as Node3D
	if sf != null:
		sf.scale = Vector3.ONE * clampf(r * 1.15, 0.95, 1.75)
		sf.position = Vector3(0.0, h * 0.95, -r * 0.65)


func _rebuild_arc_filaments(dense: bool, motion_on: bool, energy_scale: float) -> void:
	if _status_arc_mesh == null:
		return
	_status_arc_mesh.clear_surfaces()
	var strands := 2 if dense else 4
	var r := maxf(radius / body_size, 0.7) * 1.16
	var h := maxf(half_height / body_size, 0.9) * 0.82
	if not motion_on:
		_status_arc_rng.seed = 0x57A7 + int(radius * 100.0)
	_status_arc_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for s in strands:
		var a0 := TAU * float(s) / float(strands) + (_status_arc_rng.randf_range(-0.35, 0.35) if motion_on else 0.0)
		var a1 := a0 + PI * 0.72 + (_status_arc_rng.randf_range(-0.25, 0.25) if motion_on else 0.0)
		var y0 := lerpf(-h * 0.45, h * 0.55, float(s) / float(maxi(1, strands - 1)))
		var y1 := -y0 * 0.65 + h * 0.25
		var col := (Palette.ARC if s % 2 == 0 else Palette.ANCIENT)
		var c := Color(col.r, col.g, col.b, clampf(0.95 * energy_scale, 0.25, 1.0))
		var prev := Vector3(cos(a0) * r, y0, sin(a0) * r)
		var steps := 5
		for k in range(1, steps + 1):
			var t := float(k) / float(steps)
			var ang := lerpf(a0, a1, t)
			var rad := r * (1.0 + (0.22 * sin(t * PI) if k < steps else 0.0))
			var pt := Vector3(cos(ang) * rad, lerpf(y0, y1, t), sin(ang) * rad)
			if k < steps:
				pt += Vector3(
					_status_arc_rng.randf_range(-0.18, 0.18),
					_status_arc_rng.randf_range(-0.18, 0.18),
					_status_arc_rng.randf_range(-0.18, 0.18)
				) * r
			_status_arc_mesh.surface_set_color(c)
			_status_arc_mesh.surface_add_vertex(prev)
			_status_arc_mesh.surface_set_color(c)
			_status_arc_mesh.surface_add_vertex(pt)
			prev = pt
	_status_arc_mesh.surface_end()


static func _append_jagged_ribbon(st: SurfaceTool, points: Array[Vector3], widths: Array[float], half_depth := 0.032, plane_normal := Vector3.BACK) -> void:
	var n := plane_normal.normalized()
	for i in range(points.size() - 1):
		var p0 := points[i]
		var p1 := points[i + 1]
		var seg := p1 - p0
		if seg.length_squared() <= 1e-8:
			continue
		var dir := seg.normalized()
		var perp := n.cross(dir)
		if perp.length_squared() <= 1e-8:
			perp = Vector3.UP.cross(dir)
		perp = perp.normalized()
		var w0 := widths[i]
		var w1 := widths[i + 1]
		var depth_vec := n * half_depth
		var f0a := p0 + perp * w0 + depth_vec
		var f0b := p0 - perp * w0 + depth_vec
		var f1a := p1 + perp * w1 + depth_vec
		var f1b := p1 - perp * w1 + depth_vec
		var b0a := p0 + perp * w0 - depth_vec
		var b0b := p0 - perp * w0 - depth_vec
		var b1a := p1 + perp * w1 - depth_vec
		var b1b := p1 - perp * w1 - depth_vec
		_append_tri(st, f0a, f1a, f1b, n)
		_append_tri(st, f0a, f1b, f0b, n)
		_append_tri(st, b0a, b1b, b1a, -n)
		_append_tri(st, b0a, b0b, b1b, -n)
		_append_tri(st, f0a, b0a, b1a, perp)
		_append_tri(st, f0a, b1a, f1a, perp)
		_append_tri(st, f0b, f1b, b1b, -perp)
		_append_tri(st, f0b, b1b, b0b, -perp)


static func _crack_fracture_mesh() -> ArrayMesh:
	if _crack_fracture_mesh_cache != null:
		return _crack_fracture_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spine: Array[Vector3] = [
		Vector3(-0.46, 0.46, 0.0),
		Vector3(-0.04, 0.16, 0.0),
		Vector3(-0.28, -0.02, 0.0),
		Vector3(0.18, -0.24, 0.0),
		Vector3(0.46, -0.48, 0.0),
	]
	var spine_w: Array[float] = [0.022, 0.072, 0.068, 0.058, 0.018]
	_append_jagged_ribbon(st, spine, spine_w, 0.036)
	var spur_a: Array[Vector3] = [
		Vector3(-0.04, 0.16, 0.0),
		Vector3(0.20, 0.24, 0.0),
		Vector3(0.40, 0.40, 0.0),
	]
	_append_jagged_ribbon(st, spur_a, [0.044, 0.032, 0.012], 0.028)
	var spur_b: Array[Vector3] = [
		Vector3(-0.28, -0.02, 0.0),
		Vector3(-0.42, -0.18, 0.0),
		Vector3(-0.56, -0.34, 0.0),
	]
	_append_jagged_ribbon(st, spur_b, [0.042, 0.028, 0.012], 0.028)
	_crack_fracture_mesh_cache = st.commit()
	return _crack_fracture_mesh_cache


static func _frost_collar_mesh() -> ArrayMesh:
	if _frost_collar_mesh_cache != null:
		return _frost_collar_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var ang := TAU * float(i) / 8.0
		var tall := i % 2 == 0
		var tilt_deg := 26.0 if tall else 44.0
		var length := 0.68 if tall else 0.44
		var width := 0.18 if tall else 0.14
		var dir_x := cos(ang)
		var dir_z := sin(ang)
		var radial := Vector3(dir_x, 0.0, dir_z)
		var tangent := Vector3(-dir_z, 0.0, dir_x)
		var basis := Basis(Vector3.UP, -ang) * Basis(Vector3.FORWARD, deg_to_rad(-tilt_deg))
		var base := radial * 0.94
		_append_loft(st, [
			_oct_ring(base, width * 0.72, width * 0.72, width * 0.28, basis),
			_oct_ring(base + basis * Vector3(0.0, length * 0.42, 0.0), width, width * 0.85, width * 0.32, basis),
			_oct_ring(base + basis * Vector3(0.0, length * 0.82, 0.0), width * 0.46, width * 0.42, width * 0.16, basis),
			_oct_ring(base + basis * Vector3(0.0, length, 0.0), 0.02, 0.02, 0.008, basis),
		])
		var next_ang := TAU * float(i + 1) / 8.0
		var p_a := radial * 0.92 + Vector3(0.0, 0.08, 0.0)
		var p_b := Vector3(cos(next_ang), 0.0, sin(next_ang)) * 0.92 + Vector3(0.0, 0.08, 0.0)
		var mid := (p_a + p_b) * 0.5
		_append_tri(st, p_a, p_b, mid + Vector3(0.0, -0.14, 0.0) + mid.normalized() * 0.08, mid.normalized() + tangent * 0.01)
	_frost_collar_mesh_cache = st.commit()
	return _frost_collar_mesh_cache


static func _frost_glaze_mesh() -> ArrayMesh:
	if _frost_glaze_mesh_cache != null:
		return _frost_glaze_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_loft(st, [
		_oct_ring(Vector3(0.0, -0.45, 0.0), 0.96, 0.96, 0.28, Basis.IDENTITY),
		_oct_ring(Vector3(0.0, 0.0, 0.0), 1.06, 1.06, 0.32, Basis.IDENTITY),
		_oct_ring(Vector3(0.0, 0.48, 0.0), 0.98, 0.98, 0.28, Basis.IDENTITY),
	], false, false)
	_frost_glaze_mesh_cache = st.commit()
	return _frost_glaze_mesh_cache


static func _arc_horns_mesh() -> ArrayMesh:
	if _arc_horns_mesh_cache != null:
		return _arc_horns_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var pts: Array[Vector3] = [
			Vector3(side * 0.92, -0.22, 0.0),
			Vector3(side * 1.24, 0.08, 0.08),
			Vector3(side * 1.04, 0.32, -0.06),
			Vector3(side * 1.38, 0.66, 0.04),
		]
		_append_jagged_ribbon(st, pts, [0.055, 0.072, 0.055, 0.016], 0.04)
	_arc_horns_mesh_cache = st.commit()
	return _arc_horns_mesh_cache


static func _slag_seams_mesh() -> ArrayMesh:
	if _slag_seams_mesh_cache != null:
		return _slag_seams_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		var ang := TAU * float(i) / 6.0
		var tilt := Basis(Vector3.UP, ang) * Basis(Vector3.FORWARD, deg_to_rad(14.0 if i % 2 == 0 else -14.0))
		var base := Vector3(cos(ang), 0.0, sin(ang)) * 0.92
		_append_loft(st, [
			_oct_ring(base + tilt * Vector3(0.0, -0.42, 0.0), 0.038, 0.038, 0.012, tilt),
			_oct_ring(base + tilt * Vector3(0.0, 0.0, 0.0), 0.068, 0.062, 0.022, tilt),
			_oct_ring(base + tilt * Vector3(0.0, 0.42, 0.0), 0.032, 0.032, 0.010, tilt),
		])
	_slag_seams_mesh_cache = st.commit()
	return _slag_seams_mesh_cache


static func _target_chevron_mesh() -> ArrayMesh:
	if _target_chevron_mesh_cache != null:
		return _target_chevron_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for entry in [[0.0, Vector3.BACK], [PI * 0.5, Vector3.RIGHT]]:
		var rot := Basis(Vector3.UP, float(entry[0]))
		var normal: Vector3 = entry[1]
		for tier in [0.0, 0.30]:
			var pts: Array[Vector3] = [
				rot * Vector3(-0.46, 0.34 + tier, 0.0),
				rot * Vector3(0.0, 0.0 + tier, 0.0),
				rot * Vector3(0.46, 0.34 + tier, 0.0),
			]
			_append_jagged_ribbon(st, pts, [0.048, 0.068, 0.048], 0.032, normal)
	_target_chevron_mesh_cache = st.commit()
	return _target_chevron_mesh_cache


static func _heat_wisp_mesh() -> ArrayMesh:
	if _heat_wisp_mesh_cache != null:
		return _heat_wisp_mesh_cache
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var ang := TAU * float(i) / 3.0 + 0.4
		var base := Vector3(cos(ang) * 0.56, 0.0, sin(ang) * 0.56)
		_append_loft(st, [
			_oct_ring(base + Vector3(0.0, 0.0, 0.0), 0.14, 0.14, 0.04, Basis.IDENTITY),
			_oct_ring(base + Vector3(cos(ang + 0.6) * 0.12, 0.34, sin(ang + 0.6) * 0.12), 0.11, 0.11, 0.03, Basis.IDENTITY),
			_oct_ring(base + Vector3(cos(ang + 1.4) * 0.18, 0.72, sin(ang + 1.4) * 0.18), 0.06, 0.06, 0.02, Basis.IDENTITY),
			_oct_ring(base + Vector3(cos(ang + 2.1) * 0.12, 1.02, sin(ang + 2.1) * 0.12), 0.015, 0.015, 0.005, Basis.IDENTITY),
		])
	_heat_wisp_mesh_cache = st.commit()
	return _heat_wisp_mesh_cache


static func reset_for_tests() -> void:
	_knocked_watch.clear()
	_dent_tick = -1
	_crack_fracture_mesh_cache = null
	_frost_collar_mesh_cache = null
	_frost_glaze_mesh_cache = null
	_arc_horns_mesh_cache = null
	_slag_seams_mesh_cache = null
	_target_chevron_mesh_cache = null
	_heat_wisp_mesh_cache = null
	_attack_serial = 0
	crowded = false
	_variables_by_script.clear()
	_facts_row_cache.clear()
	soa_syncing = false
	_soa_scratch = null
	_plate_shaders.clear()
	_status_mats.clear()
	_frame_mask = null
	_last_call = {}
	_crack_mat = null
	_ink_70m = null
	_horde_tag_frame = -1
	_next_unit_serial = 0


# ROUGH VERSION, not for play yet. On bare ground that is one plane under the whole machine the engine's sweep ends
# where the height map says, within 3 mm. So there only walls and iron are swept: 1 to 2 microseconds and not 10 to 45
# for each look.
const PLANE_M := 0.02
static var _plane_query: PhysicsTestMotionParameters3D = null
static var _plane_result: PhysicsTestMotionResult3D = null
# The ground's own body while the last sweep stood on nothing else.
var _plane_body := RID()
var _ground_body := RID()
# How high it stands over the height map there, and how the plane rises along x and z.
var _plane_rest := 0.0
var _plane_rise := Vector2.ZERO


# Looks at what the whole sweep has just found.
func _note_plane() -> void:
	_plane_body = RID()
	if terrain == null or not is_on_floor() or is_on_wall() or is_on_ceiling():
		return
	var met := get_slide_collision_count()
	for i in met:
		var hit := get_slide_collision(i)
		var body := hit.get_collider() as Node
		if body == null or body.name != &"TileAll":
			return
		_ground_body = hit.get_collider_rid()
	var at := global_position
	var ground := _ground_below(at)
	var rest := at.y - ground
	# It met nothing and was only held down: then it is the ground it stood on before, at the same height.
	if not _ground_body.is_valid() or met == 0 and absf(rest - _plane_rest) > 0.05:
		return
	var wide := _plane_wide()
	_plane_rise = Vector2(_ground_below(at + Vector3(wide, 0.0, 0.0)) - ground, _ground_below(at + Vector3(0.0, 0.0, wide)) - ground) / wide
	if _off_plane(at, ground, wide) > PLANE_M:
		return
	_plane_rest = rest
	_plane_body = _ground_body


# One step on the plane. False: the whole sweep has to decide.
func _walk_on_plane(delta: float) -> bool:
	if not _plane_body.is_valid() or _knock != Vector3.ZERO or _fresh_near or iron_exit.inside or _strides != 1.0 or velocity.y > 0.0 or _falls or _off_ball or not is_on_floor():
		return false
	var at := global_position
	var way := Vector3.ZERO
	var heading := Vector3(velocity.x, 0.0, velocity.z).normalized()
	if heading != Vector3.ZERO:
		# The engine lets the step slide along the plane and keeps its heading.
		var slid := ((velocity + Vector3.DOWN * GRAVITY * delta) * delta).slide(Vector3(-_plane_rise.x, 1.0, -_plane_rise.y).normalized())
		way = heading * slid.dot(heading)
		var ground := _ground_below(at + way)
		if _off_plane(at + way, ground, _plane_wide()) > PLANE_M:
			return false
		way.y = ground + _plane_rest - at.y
	if _plane_query == null:
		_plane_query = PhysicsTestMotionParameters3D.new()
		_plane_result = PhysicsTestMotionResult3D.new()
	_plane_query.from = global_transform
	_plane_query.motion = way
	_plane_query.margin = safe_margin
	_plane_query.exclude_bodies = [_plane_body]
	if PhysicsServer3D.body_test_motion(get_rid(), _plane_query, _plane_result):
		return false
	global_position = at + way
	velocity.y = 0.0
	return true


# How far the ground at the machine's four sides lies off the plane, in metres.
func _off_plane(at: Vector3, ground: float, wide: float) -> float:
	var x := _plane_rise.x * wide
	var z := _plane_rise.y * wide
	return maxf(maxf(absf(_ground_below(at + Vector3(wide, 0.0, 0.0)) - ground - x), absf(_ground_below(at - Vector3(wide, 0.0, 0.0)) - ground + x)),
		maxf(absf(_ground_below(at + Vector3(0.0, 0.0, wide)) - ground - z), absf(_ground_below(at - Vector3(0.0, 0.0, wide)) - ground + z)))


# A chaser's back is no part of its own sweep.
func _plane_wide() -> float:
	return radius if kind == "chaser" else maxf(radius, body_reach)
